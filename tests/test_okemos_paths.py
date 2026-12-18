import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
from okemos_build.paths import owned_path


class OwnedPathsTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="okemos-paths-", dir="/tmp/opencode")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)

    def test_rejects_absolute_and_parent_paths(self):
        for name in ("/tmp/other", "../other", "build/../sources/buildroot-a", "ui", "build/foreign"):
            with self.subTest(name=name), self.assertRaises(ValueError):
                owned_path(self.root, name, "foundation", create=True)

    def test_rejects_symlink_escape(self):
        external = self.root / "sentinel"
        external.mkdir()
        (external / "keep").write_text("unchanged")
        (self.root / "build").symlink_to(external, target_is_directory=True)
        with self.assertRaises(ValueError):
            owned_path(self.root, "build/okemos-test", "foundation", create=True)
        self.assertEqual((external / "keep").read_text(), "unchanged")
        self.assertFalse((external / "okemos-test").exists())

    def test_existing_unowned_directory_is_rejected(self):
        path = self.root / "build/okemos-test"
        path.mkdir(parents=True)
        (path / "keep").write_text("unchanged")
        with self.assertRaises(ValueError):
            owned_path(self.root, "build/okemos-test", "foundation", create=True)
        self.assertEqual((path / "keep").read_text(), "unchanged")
        self.assertFalse((path / ".okemos-owner").exists())

    def test_owner_mismatch_is_rejected(self):
        path = owned_path(self.root, "build/okemos-test", "foundation", create=True)
        with self.assertRaises(ValueError):
            owned_path(self.root, "build/okemos-test", "other", create=True)
        self.assertEqual((path / ".okemos-owner").read_text(), "foundation\n")

    def test_owned_directory_is_reusable(self):
        path = owned_path(self.root, "build/okemos-test", "foundation", create=True)
        (path / "keep").write_text("unchanged")
        self.assertEqual(owned_path(self.root, "build/okemos-test", "foundation"), path)
        self.assertEqual((path / "keep").read_text(), "unchanged")

    def test_missing_check_mode_does_not_create(self):
        with self.assertRaises(ValueError):
            owned_path(self.root, "build/okemos-test", "foundation")
        self.assertFalse((self.root / "build").exists())

    def test_marker_symlink_is_rejected(self):
        path = self.root / "build/okemos-test"
        path.mkdir(parents=True)
        sentinel = self.root / "owner"
        sentinel.write_text("foundation\n")
        (path / ".okemos-owner").symlink_to(sentinel)
        with self.assertRaises(ValueError):
            owned_path(self.root, "build/okemos-test", "foundation")

    def test_nested_destination_not_allowed(self):
        with self.assertRaises(ValueError):
            owned_path(self.root, "build/okemos-test/nested", "foundation", create=True)

    def test_ancestor_swap_does_not_write_outside(self):
        from unittest.mock import patch
        import os
        outside = self.root / "outside"
        outside.mkdir()
        real_mkdir = os.mkdir
        def swapping(name, *args, **kwargs):
            if name == "okemos-test":
                (self.root / "build").rename(self.root / "original-build")
                (self.root / "build").symlink_to(outside, target_is_directory=True)
            return real_mkdir(name, *args, **kwargs)
        with patch("okemos_build.paths.os.mkdir", side_effect=swapping), self.assertRaises(ValueError):
            owned_path(self.root, "build/okemos-test", "foundation", create=True)
        self.assertEqual(list(outside.iterdir()), [])
