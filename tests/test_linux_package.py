import hashlib
import importlib.util
from pathlib import Path
import struct
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("linux_package", ROOT / "scripts/package-linux-candidate.py")
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)
PARAMS = dict(page=4096, kernel_address=0x8000, ramdisk_address=0x1000000,
              tags_address=0x100, dtb_address=0x1f00000)


class PackagingTests(unittest.TestCase):
    def setUp(self):
        self.inputs = dict(kernel=b"K" * 4097, ramdisk=b"R" * 17, dtb=b"D" * 99)

    def image(self, **kwargs):
        return module.make_image(**self.inputs, **PARAMS, **kwargs)

    def test_independent_parser_round_trip(self):
        image = self.image()
        result = module.verify_image(image, **self.inputs, params=PARAMS)
        self.assertEqual(result["kernel_file_offset"], 4096)
        self.assertEqual(result["ramdisk_file_offset"], 12288)
        self.assertEqual(result["dtb_file_offset"], 16384)
        self.assertEqual(len(image), 20480)
        self.assertEqual(result["cmdline"], "console=tty0 rdinit=/init")

    def test_sha1_id_independent_recipe(self):
        digest = hashlib.sha1()
        for label in ("kernel", "ramdisk", "second", "recovery", "dtb"):
            data = self.inputs.get(label, b"")
            digest.update(data)
            digest.update(len(data).to_bytes(4, "little"))
        self.assertEqual(self.image()[576:608], digest.digest() + bytes(12))

    def test_determinism_and_input_output_hashes(self):
        first = self.image()
        self.assertEqual(first, self.image())
        changed = dict(self.inputs, dtb=b"E" * 99)
        second = module.make_image(**changed, **PARAMS)
        self.assertNotEqual(module.sha256(first), module.sha256(second))
        self.assertNotEqual(first[576:608], second[576:608])

    def test_cmdline_split_boundaries(self):
        for size in (0, 510, 511, 512, 1533, 1534):
            with self.subTest(size=size):
                text = "x" * size
                image = self.image(cmdline=text)
                result = module.verify_image(image, **self.inputs, params=PARAMS, cmdline=text)
                self.assertEqual(result["cmdline"], text)
                self.assertEqual(image[575], 0)
                self.assertEqual(image[1631], 0)
        for text in ("x" * 1535, "bad\0arg", "bad\narg", "bad\targ", "caf\u00e9"):
            with self.subTest(text=text[:20]), self.assertRaises(ValueError):
                module.encode_cmdline(text)

    def test_pages_and_exact_alignment(self):
        for page in (2048, 4096, 8192, 16384):
            params = dict(PARAMS, page=page)
            inputs = dict(kernel=b"k" * page, ramdisk=b"r" * page, dtb=b"d" * page)
            image = module.make_image(**inputs, **params)
            self.assertEqual(len(image), page * 4)
            module.verify_image(image, **inputs, params=params)
        for page in (0, -1, 1024, 1660, 3000, 32768, 65536, True):
            with self.subTest(page=page), self.assertRaises(ValueError):
                module.validate_sizes((1, 1, 1), page)

    def test_component_and_total_bounds_without_large_allocations(self):
        self.assertEqual(module.validate_sizes((module.MAX_COMPONENT, 1, 1), 4096),
                         module.MAX_COMPONENT + 12288)
        for sizes in ((0, 1, 1), (1, 0, 1), (1, 1, 0), (-1, 1, 1),
                      (2**32, 1, 1), (module.MAX_COMPONENT + 1, 1, 1),
                      (module.MAX_COMPONENT,) * 3, (True, 1, 1)):
            with self.subTest(sizes=sizes), self.assertRaises(ValueError):
                module.validate_sizes(sizes, 4096)

    def test_address_bounds(self):
        for label in ("kernel_address", "ramdisk_address", "tags_address", "dtb_address"):
            bits = 64 if label == "dtb_address" else 32
            for value in (-1, 1 << bits, True):
                with self.subTest(label=label, value=value), self.assertRaises(ValueError):
                    module.make_image(**self.inputs, **dict(PARAMS, **{label: value}))
            module.make_image(**self.inputs, **dict(PARAMS, **{label: (1 << bits) - 1}))

    def test_tampering_truncation_and_trailing_bytes(self):
        image = self.image()
        for offset in (40, 48, 64, 576, 1632, 1648, 1660, 4096, 8193, 12288, 12305, 16384, 16483):
            tampered = bytearray(image)
            tampered[offset] ^= 1
            with self.subTest(offset=offset), self.assertRaises(ValueError):
                module.verify_image(tampered, **self.inputs, params=PARAMS)
        for data in (image[:1000], image[:-1], image + bytes(4096)):
            with self.assertRaises(ValueError):
                module.verify_image(data, **self.inputs, params=PARAMS)

    def test_pinned_regular_files_and_no_overwrite(self):
        with tempfile.TemporaryDirectory(dir="/tmp/opencode") as directory:
            root = Path(directory)
            with patch.object(module, "ROOT", root):
                (root / "input").write_bytes(b"pinned")
                digest = module.sha256(b"pinned")
                self.assertEqual(module.read_pinned("input", 6, digest), b"pinned")
                for size, checksum in ((7, digest), (6, "0" * 64)):
                    with self.assertRaises(ValueError):
                        module.read_pinned("input", size, checksum)
                with self.assertRaises(ValueError):
                    module.read_regular("input", 5)
                (root / "link").symlink_to(root / "input")
                with self.assertRaises(ValueError):
                    module.read_regular("link", 100)
                module.save_identical_or_new("output", b"same")
                module.save_identical_or_new("output", b"same")
                with self.assertRaises(ValueError):
                    module.save_identical_or_new("output", b"different")
                self.assertEqual((root / "output").read_bytes(), b"same")
                with self.assertRaises(ValueError):
                    module.save_identical_or_new("../escape", b"no")

    def test_existing_pinned_payload_validation_and_packaging(self):
        inputs = {label: module.read_pinned(*pin) for label, pin in module.PINS.items()}
        checks = module.validate_payloads(**inputs)
        self.assertEqual(checks["ramdisk_entries"], [".", "init"])
        image = module.make_image(**inputs, **PARAMS)
        module.verify_image(image, **inputs, params=PARAMS)
        self.assertEqual(image, module.make_image(**inputs, **PARAMS))
        for label in inputs:
            invalid = dict(inputs, **{label: bytes(len(inputs[label]))})
            with self.subTest(label=label), self.assertRaises(ValueError):
                module.validate_payloads(**invalid)


if __name__ == "__main__":
    unittest.main()
