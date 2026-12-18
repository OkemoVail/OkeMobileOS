"""Refuse ambiguous ownership and symlink traversal before build writes."""
from pathlib import Path
import os
from .source import open_directory


def owned_path(workspace: Path, relative: str, owner: str, create: bool = False) -> Path:
    workspace = workspace.resolve(strict=True)
    parts = relative.split("/")
    if (len(parts) != 2 or any(p in ("", ".", "..") for p in parts)
            or not owner or "\n" in owner):
        raise ValueError("Invalid owned path or owner")
    parent, name = parts
    allowed = ((parent == "sources" and name.startswith("buildroot-"))
               or (parent in ("build", "artifacts") and name.startswith("okemos-")))
    if not allowed:
        raise ValueError("Destination is not an allowed build path")
    path = workspace / parent / name
    root_fd = open_directory(workspace)
    parent_fd = None
    child_fd = None
    try:
        if create:
            try:
                os.mkdir(parent, 0o755, dir_fd=root_fd)
            except FileExistsError:
                pass
        parent_fd = os.open(parent, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=root_fd)
        created = False
        try:
            child_fd = os.open(name, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=parent_fd)
        except FileNotFoundError:
            if not create:
                raise ValueError("Owned directory is missing")
            os.mkdir(name, 0o755, dir_fd=parent_fd)
            created = True
            child_fd = os.open(name, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=parent_fd)
        if created:
            marker = os.open(".okemos-owner", os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600, dir_fd=child_fd)
            with os.fdopen(marker, "w") as stream:
                stream.write(owner + "\n")
        else:
            marker = os.open(".okemos-owner", os.O_RDONLY | os.O_NOFOLLOW, dir_fd=child_fd)
            with os.fdopen(marker) as stream:
                if stream.read(4096) != owner + "\n":
                    raise ValueError("Directory has no matching ownership marker")
        # The returned pathname is usable only if it still names the opened directory.
        check = open_directory(path)
        try:
            if os.fstat(check) != os.fstat(child_fd):
                raise ValueError("Destination changed during ownership check")
        finally:
            os.close(check)
    except OSError as exc:
        raise ValueError("Invalid or unowned destination") from exc
    finally:
        for fd in (child_fd, parent_fd, root_fd):
            if fd is not None:
                os.close(fd)
    return path
