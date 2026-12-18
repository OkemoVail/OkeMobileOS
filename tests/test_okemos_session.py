from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scripts'))


class SessionTests(unittest.TestCase):
    def test_guest_login_registers_pam_session_and_rejects_empty_root(self):
        root = Path(__file__).resolve().parents[1]
        text = (root / 'configs/buildroot/configs/okemos_graphics_core_defconfig').read_text()
        self.assertIn('BR2_PACKAGE_UTIL_LINUX_LOGIN=y', text)
        policy = (root / 'configs/buildroot/board/okemos-vm/overlay/etc/pam.d/login').read_text()
        self.assertIn('pam_securetty.so', policy)
        self.assertIn('pam_systemd.so', policy)
        self.assertNotIn('nullok', policy)
        self.assertNotIn('pam_permit', policy)
    def test_probe_runs_as_user_and_requires_real_output(self):
        from okemos_build.session import SwaySession
        s = SwaySession({'user_password': 'x', 'rescue_password': 'y'}, 'nonce')
        s.feed(b'okemos login:'); s.feed(b'Password:')
        cmd = s.feed(b'/ $ ')
        self.assertIn(b'sleep 12; kill', cmd)
        self.assertIn(b'LIBGL_ALWAYS_SOFTWARE=1', cmd)
        self.assertNotIn(b'chmod', cmd)
        s.feed(cmd)
        self.assertFalse(s.sway_started)
        s.feed(b'\nOKEMOS_SWAY_PROBE_BEGIN\nRunning compositor on wayland display\n')
        self.assertTrue(s.sway_started)
        self.assertFalse(s.accepted())

    def test_probe_reports_logind_boundary_without_fake_runtime_directory(self):
        from okemos_build.session import SwaySession
        s = SwaySession({'user_password': 'x', 'rescue_password': 'y'}, 'nonce')
        s.feed(b'okemos login:'); s.feed(b'Password:')
        cmd = s.feed(b'/ $ ')
        self.assertIn(b'loginctl list-sessions', cmd)
        self.assertIn(b'XDG_SESSION_ID', cmd)
        self.assertNotIn(b'export XDG_RUNTIME_DIR=/data', cmd)
