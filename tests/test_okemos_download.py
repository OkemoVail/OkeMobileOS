import io
import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
from okemos_build import downloads


class DownloadTests(unittest.TestCase):
    def test_cumulative_limit_counts_failed_and_successful_transfers(self):
        with tempfile.TemporaryDirectory(dir="/tmp/opencode") as tmp:
            root = Path(tmp)
            with patch("okemos_build.downloads.open_https", return_value=io.BytesIO(b"abc")):
                downloads.fetch("https://example.invalid/source", root / "first", root / "ledger", 5)
            with patch("okemos_build.downloads.open_https", return_value=io.BytesIO(b"def")):
                with self.assertRaisesRegex(ValueError, "budget"):
                    downloads.fetch("https://example.invalid/source", root / "second", root / "ledger", 5)
            self.assertEqual(json.loads((root / "ledger").read_text())["received_bytes"], 5)
            self.assertEqual((root / "first").read_bytes(), b"abc")

    def test_http_rejected_before_creating_output(self):
        with tempfile.TemporaryDirectory(dir="/tmp/opencode") as tmp:
            root = Path(tmp)
            with self.assertRaises(ValueError):
                downloads.fetch("http://example.invalid/source", root / "output", root / "ledger", 5)
            self.assertFalse((root / "output").exists())

    def test_symlink_output_does_not_overwrite_sentinel(self):
        with tempfile.TemporaryDirectory(dir="/tmp/opencode") as tmp:
            root = Path(tmp)
            sentinel = root / "sentinel"
            sentinel.write_text("safe")
            (root / "output").symlink_to(sentinel)
            with self.assertRaises((ValueError, OSError)):
                downloads.fetch("https://example.invalid/source", root / "output", root / "ledger", 5)
            self.assertEqual(sentinel.read_text(), "safe")

    def test_existing_ledger_bytes_are_not_subtracted_twice_on_resume(self):
        from okemos_build.downloads import remaining_limit
        self.assertEqual(remaining_limit(100, 25, 10), 85)
        self.assertEqual(remaining_limit(100, 5, 10), 100)

    def test_redirect_to_http_is_rejected_before_following(self):
        import urllib.request
        request = urllib.request.Request("https://example.invalid/source")
        with self.assertRaises(ValueError):
            downloads.HTTPSRedirect().redirect_request(request, None, 302, "Found", {},
                                                        "http://example.invalid/source")

    def test_read_failure_still_consumes_received_bytes(self):
        class Broken(io.BytesIO):
            def read(self, size):
                if self.tell():
                    raise OSError("interrupted")
                return super().read(size)
        with tempfile.TemporaryDirectory(dir="/tmp/opencode") as tmp:
            root = Path(tmp)
            with patch("okemos_build.downloads.open_https", return_value=Broken(b"abc")):
                with self.assertRaises(OSError):
                    downloads.fetch("https://example.invalid/source", root / "out", root / "ledger", 10)
            self.assertEqual(json.loads((root / "ledger").read_text())["received_bytes"], 3)
