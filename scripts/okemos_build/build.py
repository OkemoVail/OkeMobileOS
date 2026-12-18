"""Bounded, explicit Buildroot actions; never install host prerequisites."""
import datetime
import fcntl
import json
import os
import signal
import shutil
import subprocess
import sys
import time
from pathlib import Path
from .paths import owned_path
from .resources import measure_resources, validate_budget
from .source import open_directory
from .downloads import remaining_limit

ACTIONS = {"configure": "okemos_x86_64_defconfig", "build": "all", "legal-info": "legal-info",
           "rebuild-session": "systemd-reconfigure", "configure-graphics-core": "okemos_graphics_core_defconfig",
           "rebuild-login": "util-linux-reconfigure", "rebuild-renderer": "wlroots-reconfigure",
           "configure-qt": "okemos_qt_defconfig", "rebuild-qt-deps": "pcre2-reconfigure",
           "configure-apps": "okemos_apps_defconfig"}


def tree_bytes(root: Path) -> int:
    """Count regular-file apparent bytes without descending through target links."""
    total = 0
    for base, dirs, files in os.walk(root, followlinks=False):
        dirs[:] = [name for name in dirs if not (Path(base) / name).is_symlink()]
        for name in files:
            path = Path(base) / name
            try:
                if not path.is_symlink():
                    total += path.stat().st_size
            except FileNotFoundError:
                pass  # Temporary files may disappear while a build is running.
    return total


def open_output(output: Path, name: str):
    parent = open_directory(output)
    try:
        fd = os.open(name, os.O_WRONLY | os.O_CREAT | os.O_TRUNC | os.O_NOFOLLOW, 0o600, dir_fd=parent)
    finally:
        os.close(parent)
    return os.fdopen(fd, "wb")


def prerequisites() -> list[str]:
    return [name for name in ("make", "gcc", "g++", "rsync", "wget", "bc", "file", "cpio", "unzip", "perl", "tar")
            if not shutil.which(name)]


def build_command(source: Path, output: Path, external: Path, action: str, jobs: int) -> list[str]:
    if action not in ACTIONS or type(jobs) is not int or not 1 <= jobs <= 4:
        raise ValueError("Invalid action or concurrency")
    command = ["make", "-C", str(source), f"O={output}", f"BR2_EXTERNAL={external}", f"-j{jobs}", ACTIONS[action]]
    if action in ('rebuild-session', 'rebuild-login', 'rebuild-renderer', 'rebuild-qt-deps'):
        command.append('all')
    return command


def run_build(workspace: Path, source: Path, output: Path, external: Path, action: str, budget: dict, dry_run=False) -> dict:
    owned_path(workspace, str(output.relative_to(workspace)), "working-os-foundation")
    if dry_run:
        return _run_build(workspace, source, output, external, action, budget, True)
    parent = open_directory(output)
    try:
        fd = os.open(".build-lock", os.O_RDWR | os.O_CREAT | os.O_NOFOLLOW, 0o600, dir_fd=parent)
    finally:
        os.close(parent)
    with os.fdopen(fd, "r+") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError as exc:
            raise ValueError("Build already running in owned output") from exc
        return _run_build(workspace, source, output, external, action, budget)


def _run_build(workspace: Path, source: Path, output: Path, external: Path, action: str, budget: dict, dry_run=False) -> dict:
    owned_path(workspace, str(output.relative_to(workspace)), "working-os-foundation")
    command = build_command(source, output, external, action, budget["jobs"])
    validate_budget(measure_resources(workspace), budget)
    if dry_run:
        return {"status": "dry-run", "command": command, "missing_prerequisites": prerequisites()}
    missing = prerequisites()
    if missing:
        raise ValueError("Missing host prerequisites: " + ", ".join(missing))
    env = os.environ.copy()
    env.pop("MAKEFLAGS", None)
    env.pop("MFLAGS", None)
    if action not in ('configure', 'configure-graphics-core', 'configure-qt', 'configure-apps'):
        cache = owned_path(workspace, "build/okemos-downloads", "working-os-foundation", create=True)
        packages = cache / "packages"
        if packages.is_symlink():
            raise ValueError("Symlinked download cache")
        packages.mkdir(exist_ok=True)
        env["OKEMOS_DOWNLOAD_LEDGER"] = str(cache / "transfer-ledger.json")
        ledger = cache / "transfer-ledger.json"
        if ledger.is_symlink():
            raise ValueError("Symlinked transfer ledger")
        received = json.loads(ledger.read_text())["received_bytes"] if ledger.exists() else 0
        env["OKEMOS_DOWNLOAD_LIMIT"] = str(remaining_limit(budget["download_bytes"], tree_bytes(cache), received))
        env["PYTHONPATH"] = str(Path(__file__).resolve().parents[1])
        command[4:4] = [f"BR2_JLEVEL={budget['jobs']}", f"BR2_DL_DIR={packages}",
                        f"BR2_WGET={sys.executable} -m okemos_build.downloads",
                        *[f"BR2_{name}={sys.executable} -m okemos_build.downloads --unsupported-backend"
                          for name in ("GIT", "SVN", "CVS", "BZR", "HG", "CURL", "SCP", "SFTP")]]
    log = output / (action + ".log")
    expected = {"configure": output / ".config", "build": output / "images/rootfs.ext2",
                "configure-graphics-core": output / ".config",
                "configure-qt": output / ".config",
                "configure-apps": output / ".config",
                "rebuild-session": output / "images/rootfs.ext2",
                "rebuild-login": output / "images/rootfs.ext2",
                "rebuild-renderer": output / "images/rootfs.ext2",
                "rebuild-qt-deps": output / "images/rootfs.ext2",
                "legal-info": output / "legal-info/manifest.csv"}[action]
    before = expected.stat() if expected.is_file() else None
    started = datetime.datetime.now(datetime.timezone.utc).isoformat()
    timed_out = False
    stop_reason = None
    def interrupted(signum, frame):
        raise InterruptedError(f"Interrupted by signal {signum}")
    handlers = {signum: signal.signal(signum, interrupted) for signum in (signal.SIGTERM, signal.SIGINT)}
    with open_output(output, log.name) as stream:
        child = subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=stream, stderr=subprocess.STDOUT,
                                 start_new_session=True, env=env)
        try:
            deadline = time.monotonic() + budget["seconds"]
            disk_check = 0
            while child.poll() is None:
                try:
                    validate_budget(measure_resources(workspace), budget)
                except ValueError as exc:
                    stop_reason = str(exc)
                    break
                if time.monotonic() >= disk_check:
                    used = sum(tree_bytes(workspace / name) for name in ("sources", "build", "artifacts"))
                    if used >= budget["workspace_bytes"] - 256 * 1024 ** 2:
                        stop_reason = "Owned workspace budget reached (256 MiB stop margin)"
                        break
                    disk_check = time.monotonic() + 2
                remaining = deadline - time.monotonic()
                if remaining <= 0:
                    timed_out = True
                    break
                try:
                    child.wait(timeout=min(0.25, remaining))
                except subprocess.TimeoutExpired:
                    pass
        except InterruptedError as exc:
            stop_reason = str(exc)
        finally:
            for signum, handler in handlers.items():
                signal.signal(signum, handler)
            # The group can outlive its leader. Clean it even when make has
            # already exited; never signal the harness or unrelated processes.
            try:
                os.killpg(child.pid, signal.SIGTERM)
            except ProcessLookupError:
                pass
            if child.poll() is None:
                try:
                    child.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    pass
            try:
                os.killpg(child.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            if child.poll() is None:
                child.wait()
    after = expected.stat() if expected.is_file() else None
    fresh = after is not None and (before is None or after.st_mtime_ns != before.st_mtime_ns or after.st_ino != before.st_ino)
    result = {"status": "passed" if child.returncode == 0 and not timed_out and not stop_reason and fresh else "failed",
              "action": action, "command": command, "started_at": started,
              "finished_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
              "returncode": child.returncode, "timed_out": timed_out, "stop_reason": stop_reason, "log_path": str(log)}
    with open_output(output, "build-result.json") as stream:
        stream.write((json.dumps(result, indent=2) + "\n").encode())
    return result
