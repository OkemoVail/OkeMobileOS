"""Console-only, file-backed native guest probes. No host-device access."""
import hashlib
import os
import shutil
import stat
import json
import selectors
import signal
import subprocess
import time
import tempfile
import re
import fcntl
from contextlib import contextmanager
from pathlib import Path
from .source import open_directory
from .paths import owned_path
from .resources import measure_resources, validate_budget
from .build import open_output, tree_bytes


def verify_files(records: list[dict]) -> None:
    for item in records:
        p = Path(item['path'])
        fd = os.open(p, os.O_RDONLY | os.O_NOFOLLOW)
        with os.fdopen(fd, 'rb') as stream:
            if not stat.S_ISREG(os.fstat(stream.fileno()).st_mode):
                raise ValueError('Input must be a regular file')
            if hashlib.file_digest(stream, 'sha256').hexdigest() != item['sha256']:
                raise ValueError(f'Input hash mismatch: {p}')


def copy_disk(source: Path, output: Path) -> Path:
    src = os.open(source, os.O_RDONLY | os.O_NOFOLLOW)
    with os.fdopen(src, 'rb') as stream:
        if not stat.S_ISREG(os.fstat(stream.fileno()).st_mode):
            raise ValueError('Disk source must be regular')
        parent = open_directory(output.parent)
        try:
            dest = os.open(output.name, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600, dir_fd=parent)
        finally:
            os.close(parent)
        with os.fdopen(dest, 'wb') as target:
            shutil.copyfileobj(stream, target)
    return output


def vm_command(qemu: Path, firmware: Path, kernel: Path, disk: Path, data: Path | None = None) -> list[str]:
    command = [str(qemu), '-L', str(firmware), '-bios', str(firmware / 'bios-256k.bin'),
            '-machine', 'pc,accel=tcg', '-m', '1024', '-smp', '2',
            '-nodefaults', '-no-reboot', '-nic', 'none', '-display', 'none',
            '-monitor', 'none', '-serial', 'stdio', '-kernel', str(kernel),
            '-append', 'root=/dev/vda ro rootwait console=ttyS0,115200',
            '-drive', f'file={disk},if=none,id=root,format=raw',
            '-device', 'virtio-blk-pci,drive=root,romfile=']
    if data is not None:
        command.extend(['-drive', f'file={data},if=none,id=data,format=raw',
                        '-device', 'virtio-blk-pci,drive=data,romfile='])
    return command


def boot_observed(transcript: bytes) -> bool:
    return (b'Linux version 6.18.7' in transcript and b'systemd[1]:' in transcript
            and b'okemos login:' in transcript and b'Kernel panic' not in transcript)


def graphics_command(qemu: Path, firmware: Path, kernel: Path, disk: Path,
                     data: Path | None, output: Path) -> list[str]:
    socket = output / 'qmp.sock'
    if socket.exists() or socket.is_symlink():
        raise FileExistsError('Preexisting QMP path')
    if any(c in str(socket) for c in (',', '\n', '\r')):
        raise ValueError('Invalid owned QMP path')
    command = vm_command(qemu, firmware, kernel, disk, data)
    command.extend(['-device', 'virtio-gpu-pci,romfile=',
                    '-qmp', 'unix:qmp.sock,server=on,wait=off'])
    return command


def validate_dependencies(text: str, allowed: set[str]) -> None:
    if 'not found' in text:
        raise ValueError('Unresolved QEMU dependency')
    for p in re.findall(r'=> (\S+) \(', text):
        if str(Path(p).resolve()) not in allowed:
            raise ValueError(f'Unexpected QEMU dependency: {p}')


def runtime_environment(library: Path) -> dict:
    env = os.environ.copy()
    for name in ('LD_PRELOAD', 'LD_AUDIT', 'QEMU_MODULE_DIR', 'QEMU_AUDIO_DRV'):
        env.pop(name, None)
    env['LD_LIBRARY_PATH'] = str(library)
    return env


def observe(command: list[str], env: dict, output: Path, seconds: float, check, session=None) -> dict:
    transcript = bytearray()
    stop_reason = None
    host_terminated = False
    class ProbeInterrupted(RuntimeError):
        pass
    def interrupted(signum, frame):
        # InterruptedError is swallowed/retried by selectors' EINTR handling.
        raise ProbeInterrupted(f'Interrupted by signal {signum}')
    with open_output(output, 'serial.log') as log:
        child = subprocess.Popen(command, stdin=subprocess.PIPE if session else subprocess.DEVNULL, stdout=subprocess.PIPE,
                                 stderr=subprocess.STDOUT, env=env, start_new_session=True, cwd=output)
        handlers = {s: signal.signal(s, interrupted) for s in (signal.SIGTERM, signal.SIGINT)}
        selector = selectors.DefaultSelector()
        selector.register(child.stdout, selectors.EVENT_READ)
        deadline = time.monotonic() + seconds
        try:
            while True:
                check()
                if time.monotonic() >= deadline:
                    stop_reason = 'Console observation timeout'
                    break
                events = selector.select(timeout=0.1)
                for key, _ in events:
                    data = os.read(key.fileobj.fileno(), 65536)
                    if not data:
                        selector.unregister(key.fileobj)
                        continue
                    if session is None:
                        log.write(data)
                        log.flush()
                    transcript.extend(data)
                    if len(transcript) > 8 * 1024**2:
                        raise ValueError('Serial transcript limit reached')
                    if session:
                        reply = session.feed(data)
                        if reply and child.poll() is None:
                            try:
                                child.stdin.write(reply)
                                child.stdin.flush()
                            except BrokenPipeError:
                                pass
                        if session.error:
                            raise ValueError(session.error)
                if session is None and boot_observed(transcript):
                    break
                if child.poll() is not None and not selector.get_map():
                    break
        except (ValueError, ProbeInterrupted) as exc:
            stop_reason = str(exc)
        finally:
            if child.poll() is None:
                host_terminated = True
            try:
                os.killpg(child.pid, signal.SIGTERM)
            except ProcessLookupError:
                pass
            try:
                child.wait(timeout=5)
            except subprocess.TimeoutExpired:
                pass
            try:
                os.killpg(child.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            child.wait()
            selector.close()
            child.stdout.close()
            if session:
                child.stdin.close()
                redacted = bytes(transcript)
                for key in ('user_password', 'rescue_password'):
                    redacted = redacted.replace(session.credentials[key].encode(), b'[REDACTED]')
                log.write(redacted)
            for s, handler in handlers.items():
                signal.signal(s, handler)
    result = {'boot_observed': boot_observed(transcript) and stop_reason is None,
              'login': 'not-run', 'guest_poweroff': 'not-run', 'pid': child.pid,
              'returncode': child.returncode, 'host_terminated': host_terminated,
              'stop_reason': stop_reason, 'command': command}
    if session:
        result.update({'login': 'passed' if session.user_verified else 'failed',
                       'reboot': 'passed' if session.reboot and session.restarted and len(session.boot_ids) == 2 else 'not-run' if not session.reboot else 'failed',
                       'boot_ids': session.boot_ids,
                       'rescue': 'passed' if session.rescue_verified else 'failed',
                       'guest_poweroff': 'passed' if session.powered_off and not host_terminated and child.returncode == 0 else 'failed',
                       'accepted': session.accepted() and not host_terminated and child.returncode == 0 and stop_reason is None})
    with open_output(output, 'result.json') as f:
        f.write((json.dumps(result, indent=2) + '\n').encode())
    return result


@contextmanager
def vm_lock(output: Path):
    parent = open_directory(output)
    try:
        fd = os.open('.vm-lock', os.O_RDWR | os.O_CREAT | os.O_NOFOLLOW, 0o600, dir_fd=parent)
    finally:
        os.close(parent)
    with os.fdopen(fd, 'r+') as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError as exc:
            raise ValueError('VM already running in owned output') from exc
        yield


def probe_inputs(acceptance: bool, session_build: bool) -> tuple[str, str]:
    if session_build:
        if not acceptance:
            raise ValueError('Session build requires acceptance mode')
        return 'okemos-session-build.json', 'session-qemu-verification.json'
    return ('okemos-console-accounts.json' if acceptance else 'okemos-console-build.json',
            'private-qemu-verification.json')


def run_probe(workspace: Path, seconds: int = 180, acceptance=False, readback=False, reboot=False, session_build=False) -> dict:
    owned = owned_path(workspace, 'build/okemos-vm', 'working-os-foundation', create=True)
    with vm_lock(owned):
        return _run_probe(workspace, seconds, acceptance, readback, reboot, session_build)


def _run_probe(workspace: Path, seconds: int = 180, acceptance=False, readback=False, reboot=False, session_build=False) -> dict:
    if not 10 <= seconds <= 180:
        raise ValueError('Console probe seconds must be 10..180')
    budget = json.loads((workspace / 'configs/buildroot/foundation-budget.json').read_text())
    def check():
        validate_budget(measure_resources(workspace), budget)
        if sum(tree_bytes(workspace / n) for n in ('sources', 'build', 'artifacts')) >= budget['workspace_bytes'] - 256 * 1024**2:
            raise ValueError('Workspace reserve reached')
    check()
    manifest, runtime_manifest = probe_inputs(acceptance, session_build)
    build = json.loads((workspace / 'manifests' / manifest).read_text())
    images = [{**a, 'path': str(workspace / a['path'])} for a in build['artifacts']]
    verify_files(images)
    runtime = json.loads((workspace / 'build/okemos-x86_64' / runtime_manifest).read_text())
    verify_files(runtime['files'])
    base = workspace / 'build/okemos-x86_64/host' if session_build else Path('/home/okemo/Desktop/Projects/okemOS/vm/prefix')
    qemu = base / ('bin/qemu-system-x86_64' if session_build else 'usr/bin/qemu-system-x86_64')
    firmware = base / ('share/qemu' if session_build else 'usr/share/qemu')
    env = runtime_environment(base / ('lib' if session_build else 'usr/lib'))
    deps = subprocess.run(['ldd', str(qemu)], env=env,
                          capture_output=True, text=True, timeout=15)
    if deps.returncode or 'not found' in deps.stdout:
        raise ValueError('Private QEMU has unresolved dependencies: ' + deps.stdout + deps.stderr)
    allowed = {str(Path(p).resolve()) for p in re.findall(r'=> (\S+) \(', runtime['ldd'])}
    validate_dependencies(deps.stdout, allowed)
    owned = owned_path(workspace, 'build/okemos-vm', 'working-os-foundation', create=True)
    output = Path(tempfile.mkdtemp(prefix='console-', dir=owned))
    disk = copy_disk(workspace / build['artifacts'][1]['path'], output / 'root.ext2')
    session = None
    data = None
    if acceptance:
        from .console import ConsoleSession
        credentials = owned / 'credentials.json'
        if credentials.is_symlink() or credentials.stat().st_mode & 0o077:
            raise ValueError('Credentials must be private local regular file')
        data = owned / 'data.ext2'
        if data.is_symlink() or not data.is_file():
            raise ValueError('Missing regular owned data disk')
        import secrets
        nonce_file = owned / 'persistence-nonce'
        if readback:
            if nonce_file.is_symlink():
                raise ValueError('Symlinked persistence nonce')
            nonce = nonce_file.read_text().strip()
        else:
            nonce = secrets.token_hex(16)
            fd = os.open(nonce_file, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
            with os.fdopen(fd, 'w') as f:
                f.write(nonce)
        session = ConsoleSession(json.loads(credentials.read_text()), nonce, readback, reboot)
    command = vm_command(qemu, firmware,
                          workspace / build['artifacts'][0]['path'], disk, data)
    if reboot:
        command.remove('-no-reboot')
    result = observe(command, env, output, seconds, check, session)
    verify_files(images)
    return {**result, 'output_path': str(output)}
