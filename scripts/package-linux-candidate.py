#!/usr/bin/env python3
"""Offline ENGINEERING FORMAT TEST ONLY; NOT approved for device use."""

import argparse
import hashlib
import importlib.util
import json
from pathlib import Path
import stat
import struct

ROOT = Path(__file__).resolve().parents[1]
HEADER_SIZE = 1660
MAX_COMPONENT = 64 * 1024 * 1024
MAX_IMAGE = 128 * 1024 * 1024
OUTPUT = "build/packaging/linux-console-v2-NOT-FOR-DEVICE-use.img"
CMDLINE = "console=tty0 rdinit=/init"
# These are independent immutable input pins, not whichever artifacts happen to
# be the newest. In particular, do not select the integrated-kernel build.
PINS = {
    "kernel": ("build/linux-sm8150/console/arch/arm64/boot/Image", 17393672,
               "c355654c0184e452e37733973c24d5f36d703dc97fd193b65a72d53ccf48389a"),
    "ramdisk": ("build/initramfs/initramfs.cpio", 2048,
                "33a822e60233bb7800932ad9233ca954b13c3727a3938859d53d01bac8a3ee8a"),
    "dtb": ("build/linux-sm8150/console/arch/arm64/boot/dts/qcom/sm8150-google-flame.dtb",
            109042, "afa58f38778bb80a0611e45c8714bf2710038cebf18ee79a7ccd26da172d0573"),
}


def load_script(name):
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"),
                                                ROOT / "scripts" / (name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def uint(value, bits, label):
    if type(value) is not int or not 0 <= value < 1 << bits:
        raise ValueError(f"{label} must fit uint{bits}")


def align(size, page):
    return (size + page - 1) // page * page


def validate_sizes(sizes, page):
    if type(page) is not int or page not in (2048, 4096, 8192, 16384):
        raise ValueError("page must be an AOSP legacy size: 2048/4096/8192/16384")
    for label, size in zip(("kernel", "ramdisk", "dtb"), sizes):
        uint(size, 32, label + " size")
        if not 0 < size <= MAX_COMPONENT:
            raise ValueError(label + " size limit (1..64 MiB)")
    total = page + sum(align(size, page) for size in sizes)
    if total > MAX_IMAGE:
        raise ValueError("image size limit (128 MiB)")
    return total


def encode_cmdline(cmdline):
    try:
        data = cmdline.encode("ascii")
    except UnicodeEncodeError as error:
        raise ValueError("command line must be ASCII") from error
    if any(byte < 32 or byte > 126 for byte in data):
        raise ValueError("command line must be printable, without NUL/newline")
    # AOSP splits at 511, terminating both independent asciiz fields.
    if len(data) > 1534:
        raise ValueError("command line exceeds 1534 bytes")
    return (data[:511] + b"\0").ljust(512, b"\0"), (data[511:] + b"\0").ljust(1024, b"\0")


def image_id(kernel, ramdisk, dtb):
    digest = hashlib.sha1()  # Legacy format checksum only, not authentication.
    for component in (kernel, ramdisk, b"", b"", dtb):
        digest.update(component)
        digest.update(struct.pack("<I", len(component)))
    return digest.digest() + bytes(12)


def make_image(kernel, ramdisk, dtb, *, page, kernel_address,
               ramdisk_address, tags_address, dtb_address, cmdline=CMDLINE):
    validate_sizes((len(kernel), len(ramdisk), len(dtb)), page)
    for label, value in (("kernel", kernel_address), ("ramdisk", ramdisk_address),
                         ("tags", tags_address)):
        uint(value, 32, label + " address")
    uint(dtb_address, 64, "DTB address")
    primary, extra = encode_cmdline(cmdline)
    header = bytearray(HEADER_SIZE)
    header[:8] = b"ANDROID!"
    struct.pack_into("<10I", header, 8, len(kernel), kernel_address,
                     len(ramdisk), ramdisk_address, 0, 0, tags_address, page, 2, 0)
    header[48:64] = b"okemOS-TEST\0".ljust(16, b"\0")
    header[64:576] = primary
    header[576:608] = image_id(kernel, ramdisk, dtb)
    header[608:1632] = extra
    struct.pack_into("<IQI", header, 1632, 0, 0, HEADER_SIZE)
    struct.pack_into("<IQ", header, 1648, len(dtb), dtb_address)
    return bytes(header).ljust(page, b"\0") + b"".join(
        data + bytes(-len(data) % page) for data in (kernel, ramdisk, dtb))


def verify_image(image, kernel, ramdisk, dtb, params, cmdline=CMDLINE):
    """Round-trip using the existing independently implemented stock parser."""
    parsed = load_script("inspect-stock-boot").parse_header(image[:HEADER_SIZE], len(image))
    expected = {"header_version": 2, "header_size": HEADER_SIZE,
                "page_size": params["page"], "cmdline": cmdline,
                "board_name": "okemOS-TEST", "os_version_raw": 0,
                "second_size": 0, "second_address": "0x0",
                "recovery_dtbo_size": 0, "recovery_dtbo_offset": 0}
    for label in ("kernel", "ramdisk", "tags", "dtb"):
        expected[label + "_address"] = hex(params[label + "_address"])
    if any(parsed[key] != value for key, value in expected.items()):
        raise ValueError("round-trip header mismatch")
    if parsed["declared_aligned_end"] != len(image):
        raise ValueError("unexpected trailing bytes")
    if any(image[HEADER_SIZE:params["page"]]):
        raise ValueError("nonzero header padding")
    for label, data in (("kernel", kernel), ("ramdisk", ramdisk), ("dtb", dtb)):
        offset = parsed[label + "_file_offset"]
        if parsed[label + "_size"] != len(data) or image[offset:offset + len(data)] != data:
            raise ValueError(label + " payload mismatch")
        if any(image[offset + len(data):offset + align(len(data), params["page"])]):
            raise ValueError(label + " padding mismatch")
    if image[576:608] != image_id(kernel, ramdisk, dtb):
        raise ValueError("legacy SHA1 ID mismatch")
    return parsed


def read_regular(relative, limit):
    path = ROOT / relative
    if path.is_symlink() or not path.resolve().is_relative_to(ROOT):
        raise ValueError("input must be a non-symlink workspace file")
    info = path.stat()
    if not stat.S_ISREG(info.st_mode) or not 0 < info.st_size <= limit:
        raise ValueError("input must be a bounded nonempty regular file")
    with path.open("rb") as stream:
        data = stream.read(limit + 1)
    if len(data) != info.st_size or len(data) > limit:
        raise ValueError("input changed size or exceeded limit")
    return data


def read_pinned(relative, size, digest):
    data = read_regular(relative, MAX_COMPONENT)
    if len(data) != size or sha256(data) != digest:
        raise ValueError("pinned input size/SHA256 mismatch: " + relative)
    return data


def validate_payloads(kernel, ramdisk, dtb):
    if len(kernel) < 64 or kernel[56:60] != b"ARM\x64":
        raise ValueError("expected uncompressed ARM64 Linux Image header")
    declared_size = struct.unpack_from("<Q", kernel, 16)[0]
    # image_size is the effective in-memory span, including BSS, not the
    # serialized file length (Documentation/arch/arm64/booting.rst).
    if not len(kernel) <= declared_size <= MAX_IMAGE:
        raise ValueError("ARM64 Image effective-size field bounds")
    entries = load_script("build-initramfs").validate_archive(ramdisk)
    if len(dtb) < 40:
        raise ValueError("truncated FDT header")
    magic, total, structure, strings, reserve, version, compatible, _, string_size, structure_size = struct.unpack_from(
        ">10I", dtb)
    if magic != 0xd00dfeed or total != len(dtb) or version != 17 or compatible > 17:
        raise ValueError("expected exact-length FDT v17")
    if (structure < 40 or structure % 4 or structure + structure_size > total
            or strings < 40 or strings + string_size > total
            or reserve < 40 or reserve % 8 or reserve + 16 > total):
        raise ValueError("FDT block bounds/alignment")
    return {"kernel": "ARM64 Image magic and effective-size bounds passed; no placement proof",
            "kernel_effective_image_bytes": declared_size,
            "ramdisk": "newc metadata and static AArch64 /init ELF validation passed",
            "ramdisk_entries": [item["name"] for item in entries],
            "dtb": "FDT v17 magic, exact total size and block bounds passed (not full DT semantic validation)"}


def save_identical_or_new(relative, data):
    path = ROOT / relative
    if not path.resolve().is_relative_to(ROOT) or path.is_symlink():
        raise ValueError("output must remain a non-symlink workspace file")
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.exists():
        if read_regular(relative, MAX_IMAGE) != data:
            raise ValueError("refusing to overwrite differing output: " + relative)
    else:
        with path.open("xb") as stream:
            stream.write(data)


def package(params):
    inputs = {label: read_pinned(*pin) for label, pin in PINS.items()}
    checks = validate_payloads(**inputs)
    image = make_image(**inputs, **params)
    parsed = verify_image(image, **inputs, params=params)
    repeated = make_image(**inputs, **params)
    if repeated != image:
        raise ValueError("determinism check failed")
    stock_path = "artifacts/recovery/stock-boot-header.json"
    stock_data = read_regular(stock_path, MAX_COMPONENT)
    stock = json.loads(stock_data)
    stock_matches = {key: value == (stock["page_size"] if key == "page" else int(stock[key], 16))
                     for key, value in params.items()}
    # Arithmetic observations only. ABL may relocate; neither this calculation
    # nor copying stock fields demonstrates effective physical placement.
    kernel_end = params["kernel_address"] + checks["kernel_effective_image_bytes"]
    ramdisk_end = params["ramdisk_address"] + len(inputs["ramdisk"])
    raw_overlap = (params["kernel_address"] < ramdisk_end
                   and params["ramdisk_address"] < kernel_end)
    manifest = {
        "schema_version": 1, "status": "ENGINEERING FORMAT TEST ONLY",
        "hardware_approved": False, "boot_tested": False,
        "google_abl_ram_acceptance_proven": False,
        "effective_memory_placement_proven": False,
        "inputs": {label: {"path": pin[0], "bytes": pin[1], "sha256": pin[2]}
                   for label, pin in PINS.items()},
        "input_provenance": ["manifests/linux-console-build.json", "manifests/initramfs-build.json"],
        "output": {"path": OUTPUT, "bytes": len(image), "sha256": sha256(image)},
        "parameters": params, "parameters_meaning": "Explicit serialization test fields only; NOT verified effective physical RAM addresses",
        "stock_field_comparison": {"path": stock_path, "sha256": sha256(stock_data),
                                   "matches": stock_matches, "memory_proof": False},
        "raw_address_arithmetic": {"kernel_effective_end_exclusive": hex(kernel_end),
                                   "ramdisk_end_exclusive": hex(ramdisk_end),
                                   "kernel_ramdisk_overlap_if_fields_used_literally": raw_overlap,
                                   "effective_placement_verified": False},
        "command_line": CMDLINE, "stock_command_line_copied": False,
        "usb_console": "ttyGS0 omitted; gadget binding and console availability unverified",
        "legacy_sha1_id_hex": image[576:608].hex(),
        "legacy_sha1_id_meaning": "SHA1(payload + LE uint32 size for kernel, ramdisk, empty second, empty recovery DTBO, DTB), zero-extended to 32 bytes; not signing",
        "parsed_header": parsed,
        "checks": {"pinned_input_sizes_and_sha256": True,
                   "payload_validation": checks, "independent_parser_round_trip": True,
                   "exact_payloads_and_zero_padding": True, "legacy_sha1_id": True,
                   "two_in_memory_builds_identical": True,
                   "output_readback_sha256": True},
        "tooling_sha256": {name: sha256(read_regular(name, MAX_COMPONENT)) for name in
                           ("scripts/package-linux-candidate.py", "scripts/inspect-stock-boot.py", "scripts/build-initramfs.py")},
        "format_sources": {"manifest": "manifests/sources.json", "source_id": "aosp-mkbootimg-baseline",
                           "commit": "d2bb0af5ba6d3198a3e99529c97eda1be0b5a093",
                           "header": "include/bootimg/bootimg.h", "serializer": "mkbootimg.py",
                           "definition_and_serializer_hashes_rechecked": True},
        "exclusions": ["AVB footer/signing", "stock partition-size padding", "second stage/U-Boot",
                       "recovery DTBO", "firmware", "modem payload", "slot/return-path assumptions"],
        "boundaries": {"offline_packager": True, "phone_operations": False,
                       "drive_access": False, "privileged_operations": False,
                       "input_writes": False},
        "unresolved": ["Google ABL acceptance and relocation", "ARM64 entry/handoff and DT fixups",
                       "Actual memory/reserved-memory safety", "External initramfs handoff",
                       "Framebuffer/USB console functionality", "Platform initialization, storage isolation and power/thermal safety",
                       "Exact hardware approval and attended recovery path"],
    }
    save_identical_or_new(OUTPUT, image)
    if sha256(read_regular(OUTPUT, MAX_IMAGE)) != manifest["output"]["sha256"]:
        raise ValueError("output readback failed")
    save_identical_or_new("manifests/linux-packaging.json",
                          (json.dumps(manifest, indent=2, sort_keys=True) + "\n").encode())
    print(json.dumps(manifest["output"], indent=2))
    return manifest


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for option in ("page", "kernel-address", "ramdisk-address", "tags-address", "dtb-address"):
        parser.add_argument("--" + option, type=lambda value: int(value, 0), required=True)
    args = parser.parse_args()
    try:
        package(vars(args))
    except (ValueError, OSError) as error:
        parser.exit(1, "Packaging stopped: " + str(error) + "\n")


if __name__ == "__main__":
    main()
