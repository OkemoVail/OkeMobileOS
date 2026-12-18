import hashlib
import io
import sys
import tarfile
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
from types import SimpleNamespace

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
from okemos_build.source import verify_archive, stage_source, download_verified
from okemos_build.source import verify_release_statement
from okemos_build.paths import owned_path

FINGERPRINT = "A" * 40


class SourceTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="okemos-source-", dir="/tmp/opencode")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.archive = self.root / "source.tar.xz"
        self.make_archive("buildroot-test/Makefile")
        self.signature = self.root / "source.sign"
        self.signature.write_bytes(b"fixture-signature")
        self.keyring = self.root / "trusted.gpg"
        self.keyring.write_bytes(b"fixture-keyring")
        self.sha = hashlib.sha256(self.archive.read_bytes()).hexdigest()

    def make_archive(self, name, link=False):
        with tarfile.open(self.archive, "w:xz") as archive:
            member = tarfile.TarInfo(name)
            if link:
                member.type = tarfile.SYMTYPE
                member.linkname = "/outside"
                archive.addfile(member)
            else:
                member.size = 4
                archive.addfile(member, io.BytesIO(b"test"))

    def stage(self, destination):
        return stage_source(self.archive, destination, "source", hashlib.sha256(self.archive.read_bytes()).hexdigest(), "buildroot-test")

    def verify(self):
        return verify_archive(self.archive, self.sha, self.signature, self.keyring, FINGERPRINT)

    def test_digest_mismatch_rejected(self):
        self.archive.write_bytes(b"changed")
        with self.assertRaises(ValueError):
            self.verify()

    def test_signature_failure_rejected(self):
        with patch("okemos_build.source.subprocess.run", return_value=SimpleNamespace(returncode=1, stdout="", stderr="bad")), self.assertRaises(ValueError):
            self.verify()

    def test_wrong_signer_rejected(self):
        with patch("okemos_build.source.subprocess.run", return_value=SimpleNamespace(returncode=0, stdout="[GNUPG:] VALIDSIG " + "B" * 40 + " 0 0 0 0 0 0 0 0\n", stderr="")), self.assertRaises(ValueError):
            self.verify()

    def test_verified_digest_and_signer_returned(self):
        status = "[GNUPG:] VALIDSIG " + FINGERPRINT + " 0 0 0 0 0 0 0 0\n"
        with patch("okemos_build.source.subprocess.run", return_value=SimpleNamespace(returncode=0, stdout=status, stderr="")):
            self.assertEqual(self.verify()["sha256"], self.sha)

    def test_truncated_archive_rejected(self):
        self.archive.write_bytes(self.archive.read_bytes()[:10])
        destination = owned_path(self.root, "sources/buildroot-test", "source", create=True)
        with self.assertRaises(ValueError):
            self.stage(destination)
        self.assertEqual(list(destination.iterdir()), [destination / ".okemos-owner"])

    def test_archive_traversal_and_links_rejected(self):
        destination = owned_path(self.root, "sources/buildroot-test", "source", create=True)
        for name, link in (("../outside", False), ("/outside", False), ("buildroot-test/link", True)):
            self.make_archive(name, link)
            with self.subTest(name=name), self.assertRaises(ValueError):
                self.stage(destination)
            self.assertEqual(list(destination.iterdir()), [destination / ".okemos-owner"])

    def test_safe_staging_and_no_overwrite(self):
        destination = owned_path(self.root, "sources/buildroot-test", "source", create=True)
        self.assertEqual(self.stage(destination), destination / "tree")
        self.assertEqual((destination / "tree/Makefile").read_bytes(), b"test")
        with self.assertRaises(ValueError):
            self.stage(destination)

    def test_internal_file_link_preserved_without_duplication(self):
        with tarfile.open(self.archive, "w:xz") as archive:
            member = tarfile.TarInfo("buildroot-test/linux/hash")
            member.size = 4
            archive.addfile(member, io.BytesIO(b"test"))
            member = tarfile.TarInfo("buildroot-test/headers/hash")
            member.type = tarfile.SYMTYPE
            member.linkname = "../linux/hash"
            archive.addfile(member)
        destination = owned_path(self.root, "sources/buildroot-test", "source", create=True)
        self.stage(destination)
        self.assertEqual((destination / "tree/headers/hash").read_bytes(), b"test")
        self.assertEqual((destination / "tree/headers/hash").readlink(), Path("../linux/hash"))

    def test_repeated_directory_headers_allowed(self):
        with tarfile.open(self.archive, "w:xz") as archive:
            for _ in range(2):
                member = tarfile.TarInfo("buildroot-test")
                member.type = tarfile.DIRTYPE
                archive.addfile(member)
        destination = owned_path(self.root, "sources/buildroot-test", "source", create=True)
        self.stage(destination)

    def test_internal_directory_link_preserved_safely(self):
        with tarfile.open(self.archive, "w:xz") as archive:
            member = tarfile.TarInfo("buildroot-test/linux")
            member.type = tarfile.DIRTYPE
            archive.addfile(member)
            member = tarfile.TarInfo("buildroot-test/linux/hash")
            member.size = 4
            archive.addfile(member, io.BytesIO(b"test"))
            member = tarfile.TarInfo("buildroot-test/headers")
            member.type = tarfile.SYMTYPE
            member.linkname = "linux"
            archive.addfile(member)
        destination = owned_path(self.root, "sources/buildroot-test", "source", create=True)
        self.stage(destination)
        self.assertEqual((destination / "tree/headers/hash").read_bytes(), b"test")

    def test_symlinked_destination_ancestor_is_rejected(self):
        outside = self.root / "outside"
        outside.mkdir()
        (outside / ".okemos-owner").write_text("source\n")
        alias = self.root / "alias"
        alias.symlink_to(outside, target_is_directory=True)
        with self.assertRaises(ValueError):
            self.stage(alias)
        self.assertEqual(list(outside.iterdir()), [outside / ".okemos-owner"])

    def test_file_as_parent_conflicts_do_not_publish(self):
        destination = owned_path(self.root, "sources/buildroot-test", "source", create=True)
        for names in (("buildroot-test/a", "buildroot-test/a/b"), ("buildroot-test/a/b", "buildroot-test/a")):
            with tarfile.open(self.archive, "w:xz") as archive:
                for name in names:
                    member = tarfile.TarInfo(name)
                    member.size = 4
                    archive.addfile(member, io.BytesIO(b"test"))
            with self.assertRaises(ValueError):
                self.stage(destination)
            self.assertFalse((destination / "tree").exists())

    def test_failed_write_never_publishes(self):
        destination = owned_path(self.root, "sources/buildroot-test", "source", create=True)
        with patch("okemos_build.source.write_payload", side_effect=OSError("disk full")), self.assertRaises(ValueError):
            self.stage(destination)
        self.assertFalse((destination / "tree").exists())

    def test_archive_changed_after_pin_rejected(self):
        destination = owned_path(self.root, "sources/buildroot-test", "source", create=True)
        self.archive.write_bytes(b"changed")
        with self.assertRaises(ValueError):
            stage_source(self.archive, destination, "source", self.sha, "buildroot-test")
        self.assertFalse((destination / "tree").exists())

    def test_absolute_target_link_only_allowed_in_reviewed_inventory(self):
        name = "buildroot-test/package/skeleton-init-openrc/skeleton/etc/runlevels/default/sysv-rcs"
        self.make_archive(name, link=True)
        destination = owned_path(self.root, "sources/buildroot-test", "source", create=True)
        with self.assertRaises(ValueError):
            self.stage(destination)
        with tarfile.open(self.archive, "w:xz") as archive:
            member = tarfile.TarInfo(name)
            member.type = tarfile.SYMTYPE
            member.linkname = "/etc/init.d/sysv-rcs"
            archive.addfile(member)
        self.stage(destination)
        self.assertEqual((destination / "tree/package/skeleton-init-openrc/skeleton/etc/runlevels/default/sysv-rcs").readlink(), Path("/etc/init.d/sysv-rcs"))

    def test_header_limit_counts_repeated_directories(self):
        destination = owned_path(self.root, "sources/buildroot-test", "source", create=True)
        with tarfile.open(self.archive, "w:xz") as archive:
            for _ in range(4):
                member = tarfile.TarInfo("buildroot-test")
                member.type = tarfile.DIRTYPE
                archive.addfile(member)
        with patch("okemos_build.source.MAX_HEADERS", 3), self.assertRaises(ValueError):
            self.stage(destination)
        self.assertFalse((destination / "tree").exists())

    def test_download_parent_symlink_rejected(self):
        outside = self.root / "outside"
        outside.mkdir()
        alias = self.root / "alias"
        alias.symlink_to(outside, target_is_directory=True)
        with self.assertRaises(ValueError):
            download_verified("https://example.org/source", alias / "download", 100, lambda path: {})
        self.assertEqual(list(outside.iterdir()), [])

    def test_partial_download_not_published(self):
        target = self.root / "download.tar.xz"
        with patch("okemos_build.source.urllib.request.urlopen", return_value=io.BytesIO(b"bad")), self.assertRaises(ValueError):
            download_verified("https://example.org/source", target, 100, lambda path: (_ for _ in ()).throw(ValueError("bad signature")))
        self.assertFalse(target.exists())
        self.assertFalse(target.with_suffix(target.suffix + ".partial").exists())

    def test_download_budget_rejected(self):
        target = self.root / "download.tar.xz"
        with patch("okemos_build.source.urllib.request.urlopen", return_value=io.BytesIO(b"too large")), self.assertRaises(ValueError):
            download_verified("https://example.org/source", target, 2, lambda path: {})
        self.assertFalse(target.exists())

    def test_clearsigned_statement_checks_signed_filename_and_hash(self):
        status = "[GNUPG:] VALIDSIG " + FINGERPRINT + " 0 0 0 0 0 0 0 0\n"
        with patch("okemos_build.source.subprocess.run", return_value=SimpleNamespace(returncode=0, stderr=status, stdout=f"SHA256: {self.sha}  source.tar.xz\n")):
            self.assertEqual(verify_release_statement(self.signature, self.keyring, FINGERPRINT, "source.tar.xz"), self.sha)
            with self.assertRaises(ValueError):
                verify_release_statement(self.signature, self.keyring, FINGERPRINT, "different.tar.xz")

    def test_statement_bad_signature_rejected_before_digest(self):
        with patch("okemos_build.source.subprocess.run", return_value=SimpleNamespace(returncode=1, stdout="", stderr="")), self.assertRaises(ValueError):
            verify_release_statement(self.signature, self.keyring, FINGERPRINT, "source.tar.xz")

    def test_check_mode_has_no_network_or_mutation(self):
        import subprocess
        import json
        manifest = self.root / "manifest.json"
        manifest.write_text(json.dumps({"status": "unverified", "release": "2026.11"}))
        before = sorted(p.name for p in self.root.iterdir())
        result = subprocess.run([sys.executable, str(Path(__file__).resolve().parents[1] / "scripts/prepare-buildroot.py"), "--manifest", str(manifest)], capture_output=True, text=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("unverified", result.stdout)
        self.assertEqual(sorted(p.name for p in self.root.iterdir()), before)
