#!/usr/bin/env python3
"""Host-only freestanding ARM64 init and deterministic uncompressed newc archive."""

import argparse
import hashlib
import json
from pathlib import Path
import shutil
import stat
import struct
import subprocess

ROOT = Path(__file__).resolve().parents[1]
MAX_ARCHIVE_SIZE = 64 * 1024 * 1024
MAX_ENTRIES = 128
MAX_NAME_SIZE = 4096
FLAGS = [
    "--target=aarch64-linux-gnu", "-fuse-ld=lld", "-std=c11", "-O2",
    "-Wall", "-Wextra", "-Werror", "-ffreestanding", "-fno-builtin",
    "-fno-stack-protector", "-fno-pic", "-fno-pie", "-fno-unwind-tables",
    "-fno-asynchronous-unwind-tables", "-nostdlib", "-static",
    "-Wl,-no-pie", "-Wl,--build-id=none", "-Wl,-e,_start",
    "-Wl,-z,max-page-size=4096", "-Wl,-z,noexecstack",
]


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def validate_elf(data):
    """Require bounded ELF64 LE AArch64 ET_EXEC, loadable entry, no loader."""
    if len(data) < 64 or data[:7] != b"\x7fELF\x02\x01\x01":
        raise ValueError("expected ELF64 little-endian version 1")
    header = struct.unpack_from("<HHIQQQIHHHHHH", data, 16)
    kind, machine, version, entry, phoff, _, _, ehsize, phsize, phnum, *_ = header
    if (kind, machine, version, ehsize, phsize) != (2, 183, 1, 64, 56):
        raise ValueError("expected static AArch64 ET_EXEC header")
    if not 1 <= phnum <= 128 or phoff < 64 or phoff + phnum * phsize > len(data):
        raise ValueError("program header bounds")
    executable_entry = False
    loads = 0
    for index in range(phnum):
        kind, flags, offset, address, _, size, memsize, _ = struct.unpack_from(
            "<IIQQQQQQ", data, phoff + index * phsize)
        if kind in (2, 3):  # PT_DYNAMIC, PT_INTERP
            raise ValueError("dynamic linking/interpreter is forbidden")
        if offset > len(data) or size > len(data) - offset:
            raise ValueError("segment file bounds")
        if kind == 1:
            loads += 1
            if size > memsize or flags & 3 == 3:
                raise ValueError("invalid or writable-executable load segment")
            if flags & 1 and address <= entry < address + size:
                executable_entry = True
    if not loads or not executable_entry:
        raise ValueError("entry is not in a file-backed executable load segment")
    return {"class": "ELF64", "endianness": "little", "machine": "AArch64",
            "type": "ET_EXEC", "static": True, "interpreter": None,
            "entry": entry, "load_segments": loads}


def _entry(name, payload, inode, mode, nlink=1, rdevmajor=0, rdevminor=0):
    name_bytes = name.encode("ascii") + b"\0"
    # devmajor/devminor identify the archive filesystem, not the device node.
    # Only rdevmajor/rdevminor encode the character device's major/minor.
    fields = [inode, mode, 0, 0, nlink, 0, len(payload), 0, 0, rdevmajor, rdevminor,
              len(name_bytes), 0]
    header = b"070701" + b"".join(f"{value:08x}".encode("ascii") for value in fields)
    result = header + name_bytes
    result += b"\0" * (-len(result) % 4)
    result += payload
    return result + b"\0" * (-len(payload) % 4)


def make_archive(init):
    validate_elf(init)
    archive = (_entry(".", b"", 1, stat.S_IFDIR | 0o755, 3)
               + _entry("init", init, 2, stat.S_IFREG | 0o755)
               + _entry("dev", b"", 3, stat.S_IFDIR | 0o755, 2)
               + _entry("dev/console", b"", 4, stat.S_IFCHR | 0o600,
                        rdevmajor=5, rdevminor=1)
               + _entry("TRAILER!!!", b"", 0, 0))
    archive += b"\0" * (-len(archive) % 512)
    validate_archive(archive)
    return archive


def parse_newc(data):
    """Bounded parser: reject truncation, unsafe names, duplicates and junk."""
    if len(data) > MAX_ARCHIVE_SIZE:
        raise ValueError("archive size limit")
    offset = 0
    entries = []
    names = set()
    for _ in range(MAX_ENTRIES):
        if len(data) - offset < 110 or data[offset:offset + 6] != b"070701":
            raise ValueError("missing or invalid newc header")
        raw = data[offset + 6:offset + 110]
        if any(byte not in b"0123456789abcdefABCDEF" for byte in raw):
            raise ValueError("invalid hexadecimal field")
        fields = [int(raw[index:index + 8], 16) for index in range(0, 104, 8)]
        inode, mode, uid, gid, nlink, mtime, size, dmaj, dmin, rmaj, rmin, namesize, check = fields
        offset += 110
        if not 1 <= namesize <= MAX_NAME_SIZE or namesize > len(data) - offset:
            raise ValueError("name bounds")
        raw_name = data[offset:offset + namesize]
        if raw_name[-1:] != b"\0" or b"\0" in raw_name[:-1]:
            raise ValueError("invalid name terminator")
        try:
            name = raw_name[:-1].decode("ascii")
        except UnicodeDecodeError as error:
            raise ValueError("non-ASCII name") from error
        if not name or name.startswith("/") or (name != "." and
                any(part in ("", ".", "..") for part in name.split("/"))):
            raise ValueError("unsafe archive path")
        if name in names:
            raise ValueError("duplicate archive path")
        names.add(name)
        offset += namesize
        aligned = (offset + 3) & ~3
        if aligned > len(data) or any(data[offset:aligned]):
            raise ValueError("name padding")
        offset = aligned
        if size > len(data) - offset:
            raise ValueError("payload bounds")
        payload = data[offset:offset + size]
        offset += size
        aligned = (offset + 3) & ~3
        if aligned > len(data) or any(data[offset:aligned]):
            raise ValueError("payload padding")
        offset = aligned
        if check != 0:
            raise ValueError("newc checksum must be zero")
        item = dict(name=name, inode=inode, mode=mode, uid=uid, gid=gid,
                    nlink=nlink, mtime=mtime, devmajor=dmaj, devminor=dmin,
                    rdevmajor=rmaj, rdevminor=rmin, payload=payload)
        if name == "TRAILER!!!":
            if size or any(data[offset:]):
                raise ValueError("invalid trailer or trailing junk")
            return entries
        entries.append(item)
    raise ValueError("archive entry limit or missing trailer")


def validate_archive(data):
    entries = parse_newc(data)
    if [item["name"] for item in entries] != [".", "init", "dev", "dev/console"]:
        raise ValueError("archive must contain only root, init, dev and dev/console")
    for item, mode, inode, nlink, rdev in zip(entries,
            (stat.S_IFDIR | 0o755, stat.S_IFREG | 0o755,
             stat.S_IFDIR | 0o755, stat.S_IFCHR | 0o600),
            (1, 2, 3, 4), (3, 1, 2, 1), ((0, 0), (0, 0), (0, 0), (5, 1))):
        if (item["mode"], item["inode"], item["nlink"]) != (mode, inode, nlink):
            raise ValueError("unexpected mode/inode/link count")
        if any(item[key] for key in ("uid", "gid", "mtime", "devmajor", "devminor")):
            raise ValueError("non-deterministic archive metadata")
        if (item["rdevmajor"], item["rdevminor"]) != rdev:
            raise ValueError("unexpected device rdev metadata")
        if item["name"] != "init" and item["payload"]:
            raise ValueError("directory/device payload")
    validate_elf(entries[1]["payload"])
    return entries


def build(compiler="clang"):
    clang = shutil.which(compiler)
    if clang is None:
        raise ValueError("clang not found; no tools will be downloaded")
    source = ROOT / "userspace/init.c"
    output = ROOT / "build/initramfs"
    output.mkdir(parents=True, exist_ok=True)
    executable = output / "init"
    version = subprocess.check_output([clang, "--version"], text=True).strip()
    linker_name = subprocess.check_output(
        [clang, "--print-prog-name=ld.lld"], text=True).strip()
    linker = shutil.which(linker_name)
    if linker is None:
        raise ValueError("ld.lld not found; no tools will be downloaded")
    subprocess.run([clang, *FLAGS, str(source), "-o", str(executable)], check=True)
    init = executable.read_bytes()
    elf_info = validate_elf(init)
    archive = make_archive(init)
    archive_path = output / "initramfs.cpio"
    archive_path.write_bytes(archive)
    manifest = {
        "schema_version": 1,
        "status": "host-built experimental candidate; NOT approved for device use",
        "target": "Linux AArch64; intended experimental okemOS Pixel 4 userspace",
        "compiler": {"path": clang, "version": version,
                     "sha256": sha256(Path(clang).read_bytes())},
        "linker": {"path": linker, "version": subprocess.check_output(
            [linker, "--version"], text=True).strip(),
            "sha256": sha256(Path(linker).read_bytes())},
        "flags": FLAGS,
        "sources": {"userspace/init.c": sha256(source.read_bytes()),
                    "scripts/build-initramfs.py": sha256(Path(__file__).read_bytes())},
        "executable": {"path": "build/initramfs/init", "size": len(init),
                       "sha256": sha256(init), "elf": elf_info},
        "archive": {"path": "build/initramfs/initramfs.cpio", "format": "newc",
                    "compression": "none", "size": len(archive),
                     "sha256": sha256(archive),
                     "entries": [".", "init", "dev", "dev/console"],
                     "devices": [{"path": "dev/console", "type": "character",
                                  "mode": "0600", "rdevmajor": 5, "rdevminor": 1,
                                  "payload_size": 0}],
                     "host_device_nodes_created": False,
                    "uid": 0, "gid": 0, "mtime": 0, "block_alignment": 512},
        "runtime_validation": "not performed; host ELF/archive validation only",
        "integration": {
            "previous_archive_sha256": "33a822e60233bb7800932ad9233ca954b13c3727a3938859d53d01bac8a3ee8a",
            "previous_init_sha256": "bc62ad23a91ef5b621b1a6a5ae365d118abc4d1dae4e35fdf4b9ffe3868b8e5b",
            "previous_kernel_manifest": "manifests/linux-integrated-build.json",
            "previous_kernel_matches_this_revision": False,
            "note": "Previous integrated kernel embeds the old console-less archive; kernel outputs were not rebuilt or modified by this builder.",
        },
        "external_downloads": False,
        "device_approval": False,
    }
    (ROOT / "manifests/initramfs-build.json").write_text(
        json.dumps(manifest, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    print(f"Built {archive_path.relative_to(ROOT)} ({len(archive)} bytes)")
    print(f"SHA256 {sha256(archive)}")
    return manifest


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--clang", default="clang", help="existing host clang executable")
    args = parser.parse_args()
    build(args.clang)


if __name__ == "__main__":
    main()
