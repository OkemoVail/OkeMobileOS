#!/usr/bin/env python3
"""Read stock boot metadata without extracting images or running vendor scripts."""
import argparse
import hashlib
import json
from pathlib import Path
import struct
import zipfile


def parse_header(data, image_size):
    if len(data) < 48 or data[:8] != b"ANDROID!":
        raise ValueError("Not a legacy Android boot image")
    fields = struct.unpack_from("<10I", data, 8)
    kernel_size, kernel_addr, ramdisk_size, ramdisk_addr, second_size, second_addr, tags_addr, page_size, version, os_version = fields
    if version not in (0, 1, 2):
        raise ValueError(f"Unsupported legacy header version: {version}")
    needed = (1632, 1648, 1660)[version]
    if len(data) < needed or image_size < needed:
        raise ValueError("Truncated header")
    if page_size < needed or page_size > 65536 or page_size & (page_size - 1):
        raise ValueError("Invalid page size")
    align = lambda n: (n + page_size - 1) // page_size * page_size
    kernel_offset = page_size
    ramdisk_offset = kernel_offset + align(kernel_size)
    second_offset = ramdisk_offset + align(ramdisk_size)
    end = second_offset + align(second_size)
    result = {
        "header_version": version, "page_size": page_size,
        "kernel_size": kernel_size, "kernel_address": hex(kernel_addr),
        "ramdisk_size": ramdisk_size, "ramdisk_address": hex(ramdisk_addr),
        "second_size": second_size, "second_address": hex(second_addr),
        "tags_address": hex(tags_addr), "os_version_raw": os_version,
        "kernel_file_offset": kernel_offset, "ramdisk_file_offset": ramdisk_offset,
        "second_file_offset": second_offset, "image_bytes": image_size,
        "board_name": data[48:64].split(b"\0", 1)[0].decode("ascii", "replace"),
        "cmdline": (data[64:576].split(b"\0", 1)[0] + data[608:1632].split(b"\0", 1)[0]).decode("ascii", "replace"),
    }
    if version >= 1:
        recovery_size, recovery_offset, header_size = struct.unpack_from("<IQI", data, 1632)
        if header_size != needed:
            raise ValueError("Unexpected header size")
        if recovery_size and recovery_offset != end:
            raise ValueError("Unexpected recovery DTBO offset")
        result.update(recovery_dtbo_size=recovery_size, recovery_dtbo_offset=recovery_offset, header_size=header_size)
        end += align(recovery_size)
    if version == 2:
        dtb_size, dtb_addr = struct.unpack_from("<IQ", data, 1648)
        result.update(dtb_size=dtb_size, dtb_address=hex(dtb_addr), dtb_file_offset=end)
        end += align(dtb_size)
    if end > image_size:
        raise ValueError("Declared components exceed image length")
    result["declared_aligned_end"] = end
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[1]
    manifest = json.loads((root / "manifests/recovery.json").read_text())
    archive = root / manifest["local_file"]
    digest = hashlib.sha256()
    with archive.open("rb") as stream:
        while chunk := stream.read(4 * 1024 * 1024):
            digest.update(chunk)
    if digest.hexdigest() != manifest["published_sha256"]:
        raise ValueError("Factory archive checksum mismatch")
    with zipfile.ZipFile(archive) as outer:
        expected = f"flame-rq3a.211001.001/image-flame-rq3a.211001.001.zip"
        info = outer.getinfo(expected)
        if info.file_size > 8 * 1024**3:
            raise ValueError("Nested archive too large")
        if info.compress_type != zipfile.ZIP_STORED:
            raise ValueError("Nested ZIP must be stored for bounded seekable inspection")
        # ZipExtFile supplies seekable access to the stored nested ZIP, without
        # a multi-gigabyte temporary copy or extracting any member to disk.
        with outer.open(info) as nested:
            with zipfile.ZipFile(nested) as images:
                boot = images.getinfo("boot.img")
                with images.open(boot) as stream:
                    header = stream.read(1660)
                report = parse_header(header, boot.file_size)
                report.update(factory_archive_sha256=digest.hexdigest(), nested_archive=expected,
                              member="boot.img", phone_accessed=False, hardware_compatibility_proven=False)
    with args.output.open("x") as stream:
        json.dump(report, stream, indent=2)
        stream.write("\n")
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
