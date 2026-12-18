"""Narrow, stable, read-only snapshot of explicitly authorized current UI inputs."""
import hashlib
import os
from pathlib import Path
import stat
from .source import open_directory


def stage_ui(source: Path, destination: Path) -> list[dict]:
    paths = [Path('ui') / n for n in ('CMakeLists.txt', 'main.cpp', 'shellprocess.h', 'shellprocess.cpp')]
    paths.append(Path('scripts/generate-icons.py'))
    for base, dirs, files in os.walk(source / 'ui/qml', followlinks=False):
        for name in dirs:
            if (Path(base) / name).is_symlink():
                raise ValueError('Symlinked UI directory')
        paths.extend((Path(base) / n).relative_to(source) for n in files)
    payloads = []
    total = 0
    for path in sorted(paths):
        parent = open_directory((source / path).parent)
        try:
            fd = os.open(path.name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=parent)
        finally:
            os.close(parent)
        with os.fdopen(fd, 'rb') as f:
            before = os.fstat(f.fileno())
            if not stat.S_ISREG(before.st_mode) or total + before.st_size > 64 * 1024**2:
                raise ValueError('UI input must be regular and within 64 MiB cap')
            payload = f.read(64 * 1024**2 + 1)
            after = os.fstat(f.fileno())
            if (before.st_size, before.st_mtime_ns, before.st_ctime_ns) != (after.st_size, after.st_mtime_ns, after.st_ctime_ns):
                raise ValueError('UI source changed during snapshot')
            total += len(payload)
            payloads.append((path, payload))
    destination.mkdir(mode=0o700)
    records = []
    for path, payload in payloads:
        output = destination / path
        output.parent.mkdir(parents=True, exist_ok=True)
        fd = os.open(output, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o400)
        with os.fdopen(fd, 'wb') as f:
            f.write(payload)
        digest = hashlib.sha256(payload).hexdigest()
        if hashlib.sha256((source / path).read_bytes()).hexdigest() != digest:
            raise ValueError('UI source changed before publication')
        records.append({'path': str(path), 'bytes': len(payload), 'sha256': digest})
    for base, dirs, files in os.walk(destination, topdown=False):
        os.chmod(base, 0o500)
    return records
