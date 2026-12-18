"""Prepare writable target-build inputs from a verified immutable snapshot."""
import hashlib
import os
from pathlib import Path


def copy_snapshot(workspace: Path, manifest: dict, destination: Path) -> None:
    if destination.exists() or destination.is_symlink():
        raise FileExistsError('Build source destination exists')
    source = workspace / manifest['snapshot']
    payload = []
    for item in manifest['files']:
        rel = Path(item['path'])
        if rel.is_absolute() or '..' in rel.parts:
            raise ValueError('Invalid snapshot path')
        path = source
        for part in rel.parts:
            path = path / part
            if path.is_symlink():
                raise ValueError('Snapshot link refused')
        fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)
        with os.fdopen(fd, 'rb') as f:
            data = f.read(64 * 1024**2 + 1)
        if len(data) > 64 * 1024**2 or hashlib.sha256(data).hexdigest() != item['sha256']:
            raise ValueError('Snapshot hash mismatch')
        payload.append((rel, data))
    destination.mkdir(mode=0o700)
    for rel, data in payload:
        path = destination / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        with path.open('xb') as f:
            f.write(data)
