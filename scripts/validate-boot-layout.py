#!/usr/bin/env python3
"""Read-only ARM64 Image/layout arithmetic; never a hardware approval tool."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import stat
import struct
import sys

U64 = 1 << 64
M2 = 1 << 21
G1 = 1 << 30


class Invalid(ValueError):
    pass


def require(condition, message):
    if not condition:
        raise Invalid(message)


def number(value, label):
    require(type(value) in (int, str), label + " must be an integer or hex string")
    try:
        result = int(value, 0) if isinstance(value, str) else value
    except ValueError as exc:
        raise Invalid(label + " is not an integer") from exc
    require(0 <= result < U64, label + " outside unsigned 64-bit range")
    return result


def interval(item, label):
    require(isinstance(item, dict), label + " must be an object")
    start = number(item.get("start"), label + " start")
    size = number(item.get("size"), label + " size")
    require(size > 0, label + " size must be nonzero")
    require(start + size < U64, label + " end overflows unsigned 64-bit")
    return start, start + size


def overlap(a, b):
    return a[0] < b[1] and b[0] < a[1]


def contained(span, banks):
    # Adjacent banks are a continuous span; holes must never be bridged.
    cursor = span[0]
    for start, end in sorted(banks):
        if start <= cursor < end:
            cursor = end
            if cursor >= span[1]:
                return True
    return False


def decode_image(data):
    require(len(data) >= 64, "truncated 64-byte Image header")
    fields = struct.unpack_from("<IIQQQQQQII", data)
    _, _, offset, size, flags, r2, r3, r4, magic, pe = fields
    require(magic == 0x644D5241, "wrong Image magic at byte 56")
    require(size > 0, "zero image_size: legacy unbounded reservation unsupported")
    require(size >= len(data), "Image file exceeds effective image_size")
    require(flags & ~15 == 0, "reserved Image flag bits are nonzero")
    require((r2, r3, r4) == (0, 0, 0), "reserved Image u64 fields are nonzero")
    require(pe == 0 or 64 <= pe <= len(data) - 4, "PE offset outside Image")
    pages = {0: None, 1: 4096, 2: 16384, 3: 65536}
    return {"file_bytes": len(data), "sha256": hashlib.sha256(data).hexdigest(),
            "text_offset": offset, "image_size": size, "flags": flags,
            "magic": "0x644d5241", "reserved_u64": [r2, r3, r4],
            "pe_offset": pe, "endianness": "big" if flags & 1 else "little",
            "kernel_page_bytes": pages[(flags >> 1) & 3],
            "placement_bit_3": bool(flags & 8),
            "effective_size_minus_file_bytes": size - len(data)}


def validate_layout(image, layout, static_reserved=()):
    require(isinstance(layout, dict), "layout must be an object")
    require(layout.get("address_semantics") == "effective-physical-entry-and-base",
            "explicit effective physical entry/load-base semantics required")
    require(layout.get("evidence_kind") in ("synthetic", "supplied-unverified"),
            "evidence_kind must be synthetic or supplied-unverified; hardware proof unsupported")
    require(isinstance(layout.get("provenance"), str) and layout["provenance"].strip(),
            "map provenance required")
    require(isinstance(layout.get("ram_banks"), list) and layout["ram_banks"],
            "nonzero explicit RAM banks required; no inferred map")
    banks = sorted(interval(b, "RAM bank") for b in layout["ram_banks"])
    require(all(not overlap(a, b) for a, b in zip(banks, banks[1:])),
            "RAM banks overlap")
    require(isinstance(layout.get("reserved_ranges"), list),
            "explicit reserved_ranges required, even if empty")
    reserved = [interval(r, "reservation") for r in
                list(static_reserved) + layout["reserved_ranges"]]
    require(isinstance(layout.get("attribute_regions"), list),
            "explicit DTB conflicting attribute_regions required, even if empty")
    attributes = [interval(r, "attribute region") for r in layout["attribute_regions"]]
    kernel = layout.get("kernel")
    require(isinstance(kernel, dict), "kernel entry and load_base required")
    base = number(kernel.get("load_base"), "kernel load_base")
    entry = number(kernel.get("entry"), "kernel entry")
    require(base % M2 == 0, "kernel load_base is not 2 MiB aligned")
    require(base + image["text_offset"] < U64, "kernel entry arithmetic overflow")
    require(entry == base + image["text_offset"], "entry != load_base + text_offset")
    span = interval({"start": entry, "size": image["image_size"]}, "kernel")
    require(contained((base, base + 1), banks), "kernel base outside usable RAM banks")
    require(not any(overlap((base, base + 1), r) for r in reserved),
            "kernel base falls in reserved memory")
    if image["placement_bit_3"]:
        require(span[1] <= 1 << 48, "kernel exceeds flag-bit-3 48-bit physical range")
    else:
        # Conservative modern-header bit-3=0 policy: closest aligned usable base.
        candidates = []
        for start, end in banks:
            candidate = (start + M2 - 1) // M2 * M2
            while candidate < end:
                trial = (candidate + image["text_offset"],
                         candidate + image["text_offset"] + image["image_size"])
                conflicts = [r for r in reserved if overlap(trial, r) or
                             overlap((candidate, candidate + 1), r)]
                if not conflicts and contained(trial, banks):
                    candidates.append(candidate)
                    break
                if conflicts:
                    candidate = max(candidate + M2,
                                    max(r[1] for r in conflicts) // M2 * M2)
                else:
                    break
        require(candidates and base == min(candidates),
                "flag bit 3 clear requires closest eligible aligned base to DRAM")
    payloads = [("kernel", span)]
    dtb = layout.get("dtb")
    require(isinstance(dtb, dict), "explicit final DTB placement required")
    dtspan = interval(dtb, "DTB")
    require(dtspan[0] % 8 == 0, "DTB is not 8-byte aligned")
    require(dtspan[1] - dtspan[0] <= M2, "DTB exceeds 2 MiB")
    mapped = (dtspan[0] // M2 * M2, (dtspan[1] + M2 - 1) // M2 * M2)
    require(not any(overlap(mapped, r) for r in attributes),
            "DTB 2 MiB mapping conflicts with specific-attribute region")
    payloads.append(("DTB", dtspan))
    require("external_ramdisk" in layout, "explicit external_ramdisk (object or null) required")
    ramdisk = layout["external_ramdisk"]
    if ramdisk is None:
        require(layout.get("integrated_cpio") is True,
                "absent external ramdisk requires explicit integrated_cpio=true")
    else:
        rdspan = interval(ramdisk, "external ramdisk")
        low = min(span[0], rdspan[0]) // G1 * G1
        high = max(span[1], rdspan[1])
        require(high - low <= 32 * G1, "kernel/initrd exceed shared 1 GiB-aligned 32 GiB window")
        payloads.append(("external ramdisk", rdspan))
    for name, region in payloads:
        require(contained(region, banks), name + " not contained in continuous RAM (gap or bounds)")
        require(not any(overlap(region, r) for r in reserved), name + " overlaps reservation")
    for index, (name, region) in enumerate(payloads):
        for other, other_region in payloads[index + 1:]:
            require(not overlap(region, other_region), name + " overlaps " + other)
    return {"layout_arithmetic_passed": True, "evidence_kind": layout["evidence_kind"],
            "payload_intervals": {name: {"start": r[0], "end_exclusive": r[1]}
                                  for name, r in payloads},
            "hardware_approved": False, "effective_memory_placement_proven": False}


def read_regular(path):
    # No device nodes, FIFOs, symlinks, /proc or /sys access.
    path = Path(path)
    require(not any(part in ("proc", "sys", "dev") for part in path.absolute().parts),
            "device/pseudo-filesystem paths forbidden")
    require(not path.is_symlink(), "symlink input forbidden")
    require(path.resolve() == path.absolute(), "symlink parent or noncanonical input forbidden")
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    with os.fdopen(fd, "rb") as stream:
        require(stat.S_ISREG(os.fstat(stream.fileno()).st_mode), "regular artifact file required")
        return stream.read()


def read_json(path):
    def unique(pairs):
        result = {}
        for key, value in pairs:
            require(key not in result, "duplicate JSON key: " + key)
            result[key] = value
        return result
    return json.loads(read_regular(path), object_pairs_hook=unique)


def write_report(path, report):
    # Exclusive creation: an unknown existing output is never overwritten.
    path = Path(path)
    require(path.parent.resolve() == path.parent.absolute(), "symlink output parent forbidden")
    require(not any(part in ("proc", "sys", "dev") for part in path.absolute().parts),
            "device/pseudo-filesystem output forbidden")
    with path.open("x", encoding="utf-8") as stream:
        json.dump(report, stream, indent=2)
        stream.write("\n")


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--image", default="build/linux-sm8150/integrated/arch/arm64/boot/Image")
    parser.add_argument("--manifest", default="manifests/linux-integrated-build.json")
    parser.add_argument("--constraints", default="manifests/boot-memory-constraints.json")
    parser.add_argument("--dtb", default="build/linux-sm8150/integrated/arch/arm64/boot/dts/qcom/sm8150-google-flame.dtb")
    parser.add_argument("--layout", help="explicit JSON physical layout, never inferred")
    parser.add_argument("--output", help="new JSON report; exclusive create only")
    args = parser.parse_args(argv)
    report = {"schema_version": 1, "status": "unresolved-no-approved-layout",
              "hardware_approved": False, "boot_tested": False,
              "effective_memory_placement_proven": False,
              "google_abl_ram_acceptance_proven": False,
              "layout_arithmetic_passed": False,
              "unresolved": ["No verified live RAM map or ABL placement/acceptance evidence",
                             "CPU handoff, DT fixups, runtime RAM demand and hardware safety unproven"]}
    exit_code = 2
    try:
        image = decode_image(read_regular(args.image))
        image["path"] = args.image
        report["image"] = image
        manifest = read_json(args.manifest)
        constraints = read_json(args.constraints)
        report["constraints"] = {"path": args.constraints,
                                 "sha256": hashlib.sha256(read_regular(args.constraints)).hexdigest(),
                                 "static_reservation_count": len(constraints["reserved_memory"]["regions"]),
                                 "evidence_level": "historical source declarations, not live RAM map"}
        for path, measurement in ((args.image, image),):
            record = next((a for a in manifest["artifacts"] if a["path"] == path), None)
            require(record is not None, "Image missing from current manifest")
            require(record["sha256"] == measurement["sha256"] and
                    record["bytes"] == measurement["file_bytes"], "current Image manifest mismatch")
        report["current_manifest_checksum_match"] = True
        report["manifest"] = {"path": args.manifest,
                              "sha256": hashlib.sha256(read_regular(args.manifest)).hexdigest()}
        old = next((a for a in constraints["native_images"] if a["path"] == args.image), None)
        report["historical_constraints_image_checksum_match"] = bool(
            old and old["sha256"] == image["sha256"])
        dtb = read_regular(args.dtb)
        require(len(dtb) >= 40, "truncated DTB header")
        magic, total = struct.unpack_from(">II", dtb)
        require(magic == 0xD00DFEED and total == len(dtb) and total <= M2,
                "invalid DTB header magic/total size")
        dt_record = next((a for a in manifest["artifacts"] if a["path"] == args.dtb), None)
        digest = hashlib.sha256(dtb).hexdigest()
        require(dt_record is not None and dt_record["sha256"] == digest and
                dt_record["bytes"] == len(dtb), "current DTB manifest mismatch")
        report["dtb"] = {"path": args.dtb, "bytes": len(dtb), "sha256": digest,
                         "current_manifest_checksum_match": True,
                         "final_memory_fixups_proven": False}
        if args.layout:
            layout = read_json(args.layout)
            require(isinstance(layout, dict) and isinstance(layout.get("dtb"), dict),
                    "layout and DTB placement must be objects")
            require(number(layout.get("dtb", {}).get("size"), "DTB size") == len(dtb),
                    "layout DTB size differs from artifact")
            report.update(validate_layout(image, layout, constraints["reserved_memory"]["regions"]))
            report["status"] = "arithmetic-pass-only-no-approved-layout"
            exit_code = 0
        else:
            report["unresolved"].append("No explicit layout supplied; compiled DTB RAM size is a zero placeholder")
    except (Invalid, OSError, ValueError, KeyError, TypeError, StopIteration) as exc:
        report["status"] = "rejected-no-approved-layout"
        report["error"] = str(exc)
        exit_code = 1
    if args.output:
        try:
            write_report(args.output, report)
        except (Invalid, OSError) as exc:
            print("report not written: " + str(exc), file=sys.stderr)
            return 1
    else:
        print(json.dumps(report, indent=2))
    return exit_code


if __name__ == "__main__":
    sys.exit(main())
