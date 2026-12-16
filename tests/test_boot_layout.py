"""Synthetic-only tests; no hardware, artifacts, or other owners' outputs written."""
import copy
import contextlib
import io
import importlib.util
import json
from pathlib import Path
import struct
import tempfile
import unittest

SPEC = importlib.util.spec_from_file_location(
    "boot_layout", Path(__file__).resolve().parents[1] / "scripts/validate-boot-layout.py")
V = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(V)


def image_bytes(offset=0, size=0x400000, flags=10, magic=0x644D5241,
                reserved=(0, 0, 0), pe=0):
    return struct.pack("<IIQQQQQQII", 0, 0, offset, size, flags, *reserved, magic, pe)


def layout():
    return {"address_semantics": "effective-physical-entry-and-base",
            "evidence_kind": "synthetic", "provenance": "unit-test invented RAM only",
            "ram_banks": [{"start": 0x200000, "size": 0x4000000}],
            "reserved_ranges": [], "attribute_regions": [],
            "kernel": {"load_base": 0x200000, "entry": 0x200000},
            "dtb": {"start": 0x800000, "size": 0x1000},
            "integrated_cpio": True, "external_ramdisk": None}


class HeaderTests(unittest.TestCase):
    def test_current_style_header(self):
        header = V.decode_image(image_bytes())
        self.assertEqual(header["text_offset"], 0)
        self.assertEqual(header["image_size"], 0x400000)
        self.assertEqual(header["flags"], 10)
        self.assertEqual(header["kernel_page_bytes"], 4096)

    def test_header_rejections(self):
        cases = [image_bytes()[:63], image_bytes(magic=0), image_bytes(size=0),
                 image_bytes(size=63), image_bytes(flags=16),
                 image_bytes(reserved=(0, 1, 0)), image_bytes(pe=1000)]
        for data in cases:
            with self.subTest(data=data), self.assertRaises(V.Invalid):
                V.decode_image(data)

    def test_flags_decode(self):
        for bits, page in ((0, None), (1, 4096), (2, 16384), (3, 65536)):
            header = V.decode_image(image_bytes(flags=9 | bits << 1))
            self.assertEqual(header["kernel_page_bytes"], page)
            self.assertEqual(header["endianness"], "big")
            self.assertTrue(header["placement_bit_3"])

    def test_nonzero_offset(self):
        candidate = layout()
        candidate["kernel"]["entry"] += 0x80000
        self.assertTrue(V.validate_layout(V.decode_image(image_bytes(offset=0x80000)),
                                        candidate)["layout_arithmetic_passed"])


class LayoutTests(unittest.TestCase):
    def setUp(self):
        self.image = V.decode_image(image_bytes())
        self.layout = layout()

    def reject(self, candidate, message=None, image=None, static=()):
        with self.assertRaises(V.Invalid) as raised:
            V.validate_layout(image or self.image, candidate, static)
        if message:
            self.assertIn(message, str(raised.exception))

    def test_synthetic_pass_never_approval(self):
        result = V.validate_layout(self.image, self.layout)
        self.assertTrue(result["layout_arithmetic_passed"])
        self.assertFalse(result["hardware_approved"])
        self.assertFalse(result["effective_memory_placement_proven"])

    def test_required_map_semantics_and_evidence(self):
        for key in ("ram_banks", "reserved_ranges", "attribute_regions", "kernel",
                    "dtb", "external_ramdisk", "address_semantics", "provenance", "evidence_kind"):
            candidate = copy.deepcopy(self.layout)
            del candidate[key]
            self.reject(candidate)
        self.layout["evidence_kind"] = "hardware-approved"
        self.reject(self.layout)

    def test_empty_or_zero_ram(self):
        for banks in ([], [{"start": 0x80000000, "size": 0}]):
            self.layout["ram_banks"] = banks
            self.reject(self.layout)

    def test_invalid_numbers(self):
        for value in (True, -1, 1 << 64, None, "not-hex", 1.5):
            self.layout["kernel"]["entry"] = value
            self.reject(self.layout)

    def test_literal_entries_and_common_translation(self):
        for entry in (0x8000, 0x80080000, 0x80008000):
            self.layout["kernel"] = {"entry": entry, "load_base": entry}
            self.reject(self.layout, "aligned")

    def test_entry_base_mismatch(self):
        self.layout["kernel"]["entry"] += 8
        self.reject(self.layout, "entry !=")

    def test_entry_offset_underflow_not_inferred(self):
        self.reject(self.layout, "entry !=", V.decode_image(image_bytes(offset=0x80000)))

    def test_overflow_intervals(self):
        for key in ("ram_banks", "reserved_ranges", "attribute_regions"):
            candidate = copy.deepcopy(self.layout)
            candidate[key] = [{"start": (1 << 64) - 8, "size": 16}]
            self.reject(candidate, "overflow")
        self.layout["kernel"] = {"load_base": (1 << 64) - V.M2,
                                  "entry": (1 << 64) - V.M2}
        self.reject(self.layout, "overflow")

    def test_offset_addition_overflow(self):
        self.layout["kernel"] = {"load_base": (1 << 64) - V.M2, "entry": 0}
        self.reject(self.layout, "overflow", V.decode_image(image_bytes(offset=V.M2)))

    def test_exact_bounds_and_adjacent_payload(self):
        self.layout["ram_banks"] = [{"start": 0x200000, "size": 0x401000}]
        self.layout["dtb"]["start"] = 0x600000
        self.assertTrue(V.validate_layout(self.image, self.layout)["layout_arithmetic_passed"])
        self.layout["ram_banks"][0]["size"] -= 1
        self.reject(self.layout, "bounds")

    def test_containment_both_sides(self):
        for start, size in ((0x200008, 0x4000000), (0x200000, 0x3fffff)):
            self.layout["ram_banks"] = [{"start": start, "size": size}]
            self.reject(self.layout)

    def test_discontinuous_banks_rejected_adjacent_accepted(self):
        self.layout["ram_banks"] = [{"start": 0x200000, "size": 0x200000},
                                    {"start": 0x400000, "size": 0x1000000}]
        self.assertTrue(V.validate_layout(self.image, self.layout)["layout_arithmetic_passed"])
        self.layout["ram_banks"][1]["start"] += 8
        self.reject(self.layout, "gap")

    def test_overlapping_banks_rejected(self):
        self.layout["ram_banks"].append({"start": 0x400000, "size": 0x200000})
        self.reject(self.layout, "banks overlap")

    def test_full_effective_size_not_file_length(self):
        self.layout["external_ramdisk"] = {"start": 0x400000, "size": 0x1000}
        self.reject(self.layout, "kernel overlaps external ramdisk")

    def test_reservations_both_sources_and_half_open_edges(self):
        for start in (0x200000, 0x300000, 0x5fffff, 0x800000):
            region = {"start": start, "size": 1}
            self.reject(self.layout, "reserv", static=[region])
            candidate = copy.deepcopy(self.layout)
            candidate["reserved_ranges"] = [region]
            self.reject(candidate, "reserv")
        self.layout["reserved_ranges"] = [{"start": 0x600000, "size": 1}]
        self.assertTrue(V.validate_layout(self.image, self.layout)["layout_arithmetic_passed"])

    def test_dtb_constraints(self):
        for dtb, message in (({"start": 0x800001, "size": 0x1000}, "aligned"),
                             ({"start": 0x800000, "size": V.M2 + 1}, "exceeds"),
                             ({"start": 0x800000, "size": 0}, "nonzero"),
                             ({"start": 0x400000, "size": 0x1000}, "overlaps DTB")):
            self.layout["dtb"] = dtb
            self.reject(self.layout, message)

    def test_dtb_attribute_block_not_just_payload(self):
        self.layout["attribute_regions"] = [{"start": 0x900000, "size": 8}]
        self.reject(self.layout, "attribute")
        self.layout["attribute_regions"] = [{"start": 0xa00000, "size": 8}]
        self.assertTrue(V.validate_layout(self.image, self.layout)["layout_arithmetic_passed"])

    def test_dtb_mapping_crosses_block(self):
        self.layout["dtb"] = {"start": 0x9ffff8, "size": 16}
        self.layout["attribute_regions"] = [{"start": 0xbffff8, "size": 8}]
        self.reject(self.layout, "attribute")

    def test_external_zero_rejected_absent_integrated_allowed(self):
        self.layout["external_ramdisk"] = {"start": 0x1000000, "size": 0}
        self.reject(self.layout, "nonzero")
        self.layout["external_ramdisk"] = None
        self.layout["integrated_cpio"] = False
        self.reject(self.layout, "integrated_cpio")

    def test_external_ramdisk_overlap_dtb_and_reservation(self):
        self.layout["external_ramdisk"] = {"start": 0x800000, "size": 8}
        self.reject(self.layout, "DTB overlaps external")
        self.layout["external_ramdisk"]["start"] = 0x1000000
        self.layout["reserved_ranges"] = [{"start": 0x1000000, "size": 8}]
        self.reject(self.layout, "external ramdisk overlaps reservation")

    def test_external_window_exact_limit_and_over(self):
        self.layout["ram_banks"] = [{"start": 0x200000, "size": 40 * V.G1}]
        self.layout["external_ramdisk"] = {"start": 32 * V.G1 - 8, "size": 8}
        self.assertTrue(V.validate_layout(self.image, self.layout)["layout_arithmetic_passed"])
        self.layout["external_ramdisk"]["size"] += 1
        self.reject(self.layout, "window")

    def test_bit3_physical_range(self):
        base = (1 << 48) - 0x400000
        self.layout["kernel"] = {"entry": base, "load_base": base}
        self.layout["ram_banks"] = [{"start": base, "size": 0x800000}]
        self.layout["dtb"]["start"] = 1 << 48
        self.assertTrue(V.validate_layout(self.image, self.layout)["layout_arithmetic_passed"])
        self.layout["kernel"] = {"entry": base + V.M2, "load_base": base + V.M2}
        self.reject(self.layout, "48-bit")

    def test_bit3_clear_closest_base_and_reserved_skip(self):
        image = V.decode_image(image_bytes(flags=2))
        self.assertTrue(V.validate_layout(image, self.layout)["layout_arithmetic_passed"])
        self.layout["kernel"] = {"entry": 0x400000, "load_base": 0x400000}
        self.reject(self.layout, "closest", image)
        self.layout["reserved_ranges"] = [{"start": 0x200000, "size": 0x200000}]
        self.assertTrue(V.validate_layout(image, self.layout)["layout_arithmetic_passed"])


class FileSafetyTests(unittest.TestCase):
    def test_cli_unavailable_artifact_is_rejected(self):
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            code = V.main(["--image", "/tmp/opencode/nonexistent-layout-test-Image"])
        self.assertEqual(code, 1)
        report = json.loads(output.getvalue())
        self.assertEqual(report["status"], "rejected-no-approved-layout")
        self.assertFalse(report["hardware_approved"])

    def test_cli_manifest_mismatch_and_missing_map(self):
        with tempfile.TemporaryDirectory(dir="/tmp/opencode") as temp:
            root = Path(temp)
            image = root / "Image"
            image.write_bytes(image_bytes())
            dtb = root / "tree.dtb"
            dtb.write_bytes(struct.pack(">II", 0xd00dfeed, 40) + bytes(32))
            manifest = root / "manifest.json"
            constraints = root / "constraints.json"
            records = [{"path": str(image), "bytes": 64, "sha256": "wrong"},
                       {"path": str(dtb), "bytes": 40,
                        "sha256": V.hashlib.sha256(dtb.read_bytes()).hexdigest()}]
            manifest.write_text(json.dumps({"artifacts": records}))
            constraints.write_text(json.dumps({"native_images": [],
                                               "reserved_memory": {"regions": []}}))
            args = ["--image", str(image), "--dtb", str(dtb),
                    "--manifest", str(manifest), "--constraints", str(constraints)]
            output = io.StringIO()
            with contextlib.redirect_stdout(output):
                self.assertEqual(V.main(args), 1)
            self.assertIn("manifest mismatch", json.loads(output.getvalue())["error"])
            records[0]["sha256"] = V.hashlib.sha256(image.read_bytes()).hexdigest()
            manifest.write_text(json.dumps({"artifacts": records}))
            output = io.StringIO()
            with contextlib.redirect_stdout(output):
                self.assertEqual(V.main(args), 2)
            self.assertEqual(json.loads(output.getvalue())["status"], "unresolved-no-approved-layout")
            candidate = layout()
            candidate["dtb"]["size"] = 40
            mapfile = root / "layout.json"
            mapfile.write_text(json.dumps(candidate))
            output = io.StringIO()
            with contextlib.redirect_stdout(output):
                self.assertEqual(V.main(args + ["--layout", str(mapfile)]), 0)
            report = json.loads(output.getvalue())
            self.assertTrue(report["layout_arithmetic_passed"])
            self.assertFalse(report["hardware_approved"])

    def test_exclusive_output_and_regular_input(self):
        with tempfile.TemporaryDirectory(dir="/tmp/opencode") as temp:
            path = Path(temp) / "report.json"
            V.write_report(path, {"hardware_approved": False})
            before = path.read_bytes()
            with self.assertRaises(FileExistsError):
                V.write_report(path, {"overwrite": True})
            self.assertEqual(before, path.read_bytes())
            link = Path(temp) / "link"
            link.symlink_to(path)
            with self.assertRaises(V.Invalid):
                V.read_regular(link)

    def test_duplicate_json_rejected(self):
        with tempfile.TemporaryDirectory(dir="/tmp/opencode") as temp:
            path = Path(temp) / "map.json"
            path.write_text('{"ram_banks": [], "ram_banks": []}')
            with self.assertRaises(V.Invalid):
                V.read_json(path)

    def test_pseudo_paths_rejected_before_access(self):
        for path in ("/dev/nonexistent", "/proc/nonexistent", "/sys/nonexistent"):
            with self.assertRaises(V.Invalid):
                V.read_regular(path)


if __name__ == "__main__":
    unittest.main()
