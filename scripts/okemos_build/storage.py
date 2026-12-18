"""Create only newly reserved regular VM data images, never host storage."""
import os
import subprocess
from pathlib import Path
from .source import open_directory


def create_data_image(output: Path, mke2fs: Path) -> None:
    parent = open_directory(output.parent)
    try:
        fd = os.open(output.name, os.O_RDWR | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600, dir_fd=parent)
    finally:
        os.close(parent)
    try:
        os.ftruncate(fd, 64 * 1024**2)
        subprocess.run([str(mke2fs), '-q', '-t', 'ext2', '-L', 'okemos-data',
                        f'/proc/self/fd/{fd}'], pass_fds=(fd,), check=True, timeout=30,
                       capture_output=True)
    finally:
        os.close(fd)
