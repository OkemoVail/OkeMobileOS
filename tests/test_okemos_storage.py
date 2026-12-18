import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))


class StorageTests(unittest.TestCase):
    def test_data_image_is_exclusive_and_never_overwrites_symlink(self):
        from okemos_build.storage import create_data_image
        with tempfile.TemporaryDirectory(dir='/tmp/opencode') as tmp:
            p = Path(tmp) / 'data.ext2'
            sentinel = Path(tmp) / 'sentinel'
            sentinel.write_bytes(b'safe')
            p.symlink_to(sentinel)
            with self.assertRaises(OSError):
                create_data_image(p, ROOT / 'build/okemos-x86_64/host/sbin/mke2fs')
            self.assertEqual(sentinel.read_bytes(), b'safe')

    def test_real_owned_data_image_has_ext2_magic(self):
        from okemos_build.storage import create_data_image
        with tempfile.TemporaryDirectory(dir='/tmp/opencode') as tmp:
            p = Path(tmp) / 'data.ext2'
            create_data_image(p, ROOT / 'build/okemos-x86_64/host/sbin/mke2fs')
            self.assertEqual(p.stat().st_size, 64 * 1024**2)
            with p.open('rb') as f:
                f.seek(1080)
                self.assertEqual(f.read(2), b'\x53\xef')
            with self.assertRaises(FileExistsError):
                create_data_image(p, ROOT / 'build/okemos-x86_64/host/sbin/mke2fs')

    def test_overlay_requires_data_before_nonroot_home_setup(self):
        overlay = ROOT / 'configs/buildroot/board/okemos-vm/overlay'
        mount = (overlay / 'usr/lib/systemd/system/data.mount').read_text()
        self.assertIn('What=/dev/vdb', mount)
        self.assertIn('Where=/data', mount)
        self.assertIn('Type=ext2', mount)
        service = (overlay / 'usr/lib/systemd/system/okemos-data.service').read_text()
        self.assertIn('Requires=data.mount', service)
        self.assertIn('After=data.mount', service)
        self.assertIn('1000', (overlay / 'usr/lib/tmpfiles.d/okemos-data.conf').read_text())
        self.assertIn('BR2_ROOTFS_OVERLAY=', (ROOT / 'configs/buildroot/configs/okemos_x86_64_defconfig').read_text())
