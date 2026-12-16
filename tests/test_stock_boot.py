import importlib.util
from pathlib import Path
import struct
import unittest

spec = importlib.util.spec_from_file_location("stock_boot", Path(__file__).resolve().parents[1] / "scripts/inspect-stock-boot.py")
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


class HeaderTests(unittest.TestCase):
    def header(self):
        data = bytearray(1660)
        data[:8] = b"ANDROID!"
        struct.pack_into("<10I", data, 8, 100, 0x80008000, 100, 0x81000000, 0, 0, 0x80000100, 4096, 2, 0)
        struct.pack_into("<IQI", data, 1632, 0, 0, 1660)
        struct.pack_into("<IQ", data, 1648, 100, 0x82000000)
        return data

    def test_v2_layout(self):
        result = module.parse_header(self.header(), 16384)
        self.assertEqual(result["dtb_file_offset"], 12288)
        self.assertEqual(result["header_version"], 2)

    def test_invalid_page(self):
        data = self.header()
        struct.pack_into("<I", data, 36, 1234)
        with self.assertRaises(ValueError):
            module.parse_header(data, 16384)

    def test_truncated_components(self):
        with self.assertRaises(ValueError):
            module.parse_header(self.header(), 4096)

    def test_wrong_magic(self):
        with self.assertRaises(ValueError):
            module.parse_header(bytes(1660), 16384)


if __name__ == "__main__":
    unittest.main()
