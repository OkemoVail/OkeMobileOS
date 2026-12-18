"""Verified source acquisition; extraction accepts regular files/directories only."""
import hashlib
import ctypes
import errno
import os
import posixpath
import re
import shutil
import subprocess
import tarfile
import time
import urllib.request
import uuid
from pathlib import Path, PurePosixPath

MAX_HEADERS = 30000
MAX_PAYLOAD = 256 * 1024 ** 2
MAX_FILE = 32 * 1024 ** 2
MAX_SECONDS = 120
ABSOLUTE_LINKS = {"package/skeleton-init-openrc/skeleton/etc/runlevels/default/sysv-rcs": "/etc/init.d/sysv-rcs"}
SKELETONS = ("system/skeleton/", "package/skeleton-init-openrc/skeleton/", "package/skeleton-init-sysv/skeleton/")


def open_directory(path: Path) -> int:
    """Anchor every ancestor without following symlinks, including the final one."""
    absolute = Path(os.path.abspath(path))
    fd = os.open("/", os.O_RDONLY | os.O_DIRECTORY)
    try:
        for part in absolute.parts[1:]:
            child = os.open(part, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=fd)
            os.close(fd)
            fd = child
        return fd
    except OSError as exc:
        os.close(fd)
        raise ValueError("Symlinked or invalid directory ancestor") from exc


def child_directory(parent: int, parts: tuple) -> int:
    fd = os.dup(parent)
    try:
        for part in parts:
            try:
                os.mkdir(part, 0o755, dir_fd=fd)
            except FileExistsError:
                pass
            child = os.open(part, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=fd)
            os.close(fd)
            fd = child
        return fd
    except BaseException:
        os.close(fd)
        raise


def write_payload(source, member, directory: int, name: str, deadline: float) -> None:
    fd = os.open(name, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, member.mode & 0o755, dir_fd=directory)
    with os.fdopen(fd, "wb") as output, source.extractfile(member) as stream:
        count = 0
        while chunk := stream.read(65536):
            if time.monotonic() > deadline:
                raise ValueError("Extraction deadline exceeded")
            count += len(chunk)
            if count > member.size:
                raise ValueError("Payload exceeds declared size")
            output.write(chunk)
        if count != member.size:
            raise ValueError("Truncated payload")


def publish_tree(parent: int, temporary: str) -> None:
    # Linux renameat2 RENAME_NOREPLACE: no race may replace a concurrent tree.
    libc = ctypes.CDLL(None, use_errno=True)
    rename = libc.renameat2
    rename.argtypes = [ctypes.c_int, ctypes.c_char_p, ctypes.c_int, ctypes.c_char_p, ctypes.c_uint]
    rename.restype = ctypes.c_int
    if rename(parent, temporary.encode(), parent, b"tree", 1):
        error = ctypes.get_errno()
        raise OSError(error, os.strerror(error))


def verify_release_statement(statement: Path, keyring: Path, fingerprint: str, filename: str) -> str:
    if not re.fullmatch(r"[0-9A-F]{40}", fingerprint) or Path(filename).name != filename:
        raise ValueError("Invalid signing identity or release filename")
    result = subprocess.run(["gpgv", "--status-fd", "2", "--output", "-", "--keyring", str(keyring.resolve()), str(statement.resolve())],
                            capture_output=True, text=True, timeout=30, check=False)
    signers = [line.split()[2] for line in result.stderr.splitlines()
               if line.startswith("[GNUPG:] VALIDSIG ") and len(line.split()) >= 3]
    if result.returncode or fingerprint not in signers:
        raise ValueError("Release statement signature failed")
    # gpgv emits the verified plaintext without consulting the user's key database.
    plaintext = result.stdout
    matches = re.findall(r"^SHA256: ([0-9a-f]{64})  " + re.escape(filename) + r"$", plaintext, re.MULTILINE)
    if len(matches) != 1:
        raise ValueError("Release statement has no unique checksum for requested filename")
    return matches[0]


def verify_archive(archive: Path, sha256: str, signature: Path, keyring: Path, fingerprint: str) -> dict:
    if not re.fullmatch(r"[0-9a-f]{64}", sha256) or not re.fullmatch(r"[0-9A-F]{40}", fingerprint):
        raise ValueError("Invalid digest or signer fingerprint")
    for path in (archive, signature, keyring):
        if path.is_symlink() or not path.is_file():
            raise ValueError("Verification input must be a regular file")
    with archive.open("rb") as stream:
        actual = hashlib.file_digest(stream, "sha256").hexdigest()
    if actual != sha256:
        raise ValueError("Archive digest mismatch")
    result = subprocess.run(["gpgv", "--status-fd", "1", "--keyring", str(keyring.resolve()),
                             str(signature.resolve()), str(archive.resolve())],
                            capture_output=True, text=True, timeout=30, check=False)
    signers = [line.split()[2] for line in result.stdout.splitlines()
               if line.startswith("[GNUPG:] VALIDSIG ") and len(line.split()) >= 3]
    if result.returncode or fingerprint not in signers:
        raise ValueError("Signature verification or expected signer failed")
    return {"sha256": actual, "signer_fingerprint": fingerprint}


def stage_source(archive: Path, destination: Path, owner: str, sha256: str, expected_root: str) -> Path:
    """Publish a verified tree in an owned container, never write through links."""
    parent = open_directory(destination)
    temporary = ".staging-" + uuid.uuid4().hex
    created = False
    deadline = time.monotonic() + MAX_SECONDS
    try:
        marker = os.open(".okemos-owner", os.O_RDONLY | os.O_NOFOLLOW, dir_fd=parent)
        with os.fdopen(marker) as stream:
            if stream.read(4096) != owner + "\n":
                raise ValueError("Source destination is not owned")
        if os.listdir(parent) != [".okemos-owner"]:
            raise ValueError("Source destination is not empty")
        archive_parent = open_directory(archive.parent)
        try:
            archive_fd = os.open(archive.name, os.O_RDONLY | os.O_NOFOLLOW, dir_fd=archive_parent)
        finally:
            os.close(archive_parent)
        with os.fdopen(archive_fd, "rb") as blob:
            if hashlib.file_digest(blob, "sha256").hexdigest() != sha256:
                raise ValueError("Source archive changed from verified pin")
            blob.seek(0)
            with tarfile.open(fileobj=blob, mode="r:*") as source:
                namespace = {}
                members = []
                total = 0
                for count, member in enumerate(source, 1):
                    if count > MAX_HEADERS or time.monotonic() > deadline:
                        raise ValueError("Archive parsing bound exceeded")
                    name = PurePosixPath(member.name)
                    if (len(member.name) > 4096 or len(member.linkname) > 4096
                            or name.is_absolute() or ".." in name.parts or not name.parts
                            or name.parts[0] != expected_root
                            or not (member.isfile() or member.isdir() or member.issym())):
                        raise ValueError("Unsafe archive member")
                    if len(name.parts) == 1 and not member.isdir():
                        raise ValueError("Source root is not a directory")
                    if len(name.parts) > 1 and name.parts[1] == ".okemos-owner":
                        raise ValueError("Archive ownership collision")
                    if name in namespace and not (member.isdir() and namespace[name].isdir()):
                        raise ValueError("Incompatible duplicate member")
                    namespace[name] = member
                    members.append(member)
                    total += member.size
                    if member.size < 0 or member.size > MAX_FILE or total > MAX_PAYLOAD:
                        raise ValueError("Archive payload bound exceeded")
                for name, member in namespace.items():
                    if any(p in namespace and not namespace[p].isdir() for p in name.parents):
                        raise ValueError("Member beneath a file or link")
                    if member.issym():
                        relative = "/".join(name.parts[1:])
                        if member.linkname.startswith("/"):
                            if ABSOLUTE_LINKS.get(relative) != member.linkname:
                                raise ValueError("Unreviewed absolute source link")
                        else:
                            linked = PurePosixPath(posixpath.normpath(posixpath.join(str(name.parent), member.linkname)))
                            if not linked.parts or linked.parts[0] != expected_root:
                                raise ValueError("Source link escapes tree")
                            if linked not in namespace and not relative.startswith(SKELETONS):
                                raise ValueError("Unreviewed dangling source link")
                os.mkdir(temporary, 0o700, dir_fd=parent)
                created = True
                tree = os.open(temporary, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=parent)
                try:
                    for member in members:
                        parts = PurePosixPath(member.name).parts[1:]
                        if not parts or member.issym():
                            continue
                        fd = child_directory(tree, parts if member.isdir() else parts[:-1])
                        try:
                            if member.isfile():
                                write_payload(source, member, fd, parts[-1], deadline)
                        finally:
                            os.close(fd)
                    # No payload writes or recursive attribute changes after links.
                    for member in members:
                        if member.issym():
                            parts = PurePosixPath(member.name).parts[1:]
                            fd = child_directory(tree, parts[:-1])
                            try:
                                os.symlink(member.linkname, parts[-1], dir_fd=fd)
                            finally:
                                os.close(fd)
                    blob.seek(0)
                    if hashlib.file_digest(blob, "sha256").hexdigest() != sha256:
                        raise ValueError("Archive mutated during staging")
                    publish_tree(parent, temporary)
                    created = False
                finally:
                    os.close(tree)
    except (tarfile.TarError, EOFError, OSError) as exc:
        raise ValueError(f"Source staging failed: {exc}") from exc
    finally:
        if created:
            shutil.rmtree(temporary, dir_fd=parent)  # fd-based, symlink-resistant cleanup.
        os.close(parent)
    return destination / "tree"


def download_verified(url: str, target: Path, limit: int, verifier) -> dict:
    if not url.startswith("https://") or type(limit) is not int or limit <= 0:
        raise ValueError("HTTPS and positive download limit required")
    parent = open_directory(target.parent)
    partial = target.name + ".partial"
    created = False
    deadline = time.monotonic() + 120
    try:
        fd = os.open(partial, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600, dir_fd=parent)
        with os.fdopen(fd, "wb") as stream:
            created = True
            with urllib.request.urlopen(url, timeout=30) as response:
                if hasattr(response, "geturl") and not response.geturl().startswith("https://"):
                    raise ValueError("Non-HTTPS redirect refused")
                size = 0
                while chunk := response.read(65536):
                    if time.monotonic() > deadline:
                        raise ValueError("Download deadline exceeded")
                    size += len(chunk)
                    if size > limit:
                        raise ValueError("Download exceeds approved budget")
                    stream.write(chunk)
        evidence = verifier(Path(f"/proc/self/fd/{parent}") / partial)
        # Hardlink publication refuses concurrent replacement of the destination.
        os.link(partial, target.name, src_dir_fd=parent, dst_dir_fd=parent, follow_symlinks=False)
        return evidence
    finally:
        if created:
            os.unlink(partial, dir_fd=parent)
        os.close(parent)
