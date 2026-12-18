from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scripts'))


class VTTests(unittest.TestCase):
    def test_ascii_qmp_keys(self):
        from okemos_build.vt import keys
        self.assertEqual(keys('aA_0-/ .\n'), ['a', 'shift-a', 'shift-minus', '0', 'minus', 'slash', 'spc', 'dot', 'ret'])
        with self.assertRaises(ValueError):
            keys('é')

    def test_early_compositor_text_cannot_pass_vt_gate(self):
        from okemos_build.vt import VTSession
        s = VTSession({'user_password': 'x', 'rescue_password': 'y'}, 'nonce', Path('/owned'))
        s.feed(b'Running compositor on wayland display\n')
        self.assertFalse(s.rendered)
        self.assertFalse(s.accepted())

    def test_lock_gate_requires_rejection_unlock_and_abandon_evidence(self):
        from okemos_build.vt import lock_evidence
        good = b'\nOKEMOS_LOCK_READY\nOKEMOS_WRONG_REJECTED\nOKEMOS_UNLOCK_EXIT_0\nOKEMOS_CRASH_READY\nsession unlocked\nsession lock abandoned\n'
        self.assertTrue(lock_evidence(good))
        for marker in (b'OKEMOS_LOCK_READY', b'OKEMOS_WRONG_REJECTED', b'OKEMOS_UNLOCK_EXIT_0', b'OKEMOS_CRASH_READY', b'session lock abandoned'):
            self.assertFalse(lock_evidence(good.replace(marker, b'missing')))
        self.assertFalse(lock_evidence(good + b'session unlocked\n'))

    def test_lock_probe_uses_protocol_ready_and_no_password_in_script(self):
        from okemos_build.vt import LockSession, LOCK_SCRIPT
        self.assertIn('--ready-fd 3', LOCK_SCRIPT)
        self.assertIn('kill -9', LOCK_SCRIPT)
        self.assertIn('pam_authenticate failed', LOCK_SCRIPT)
        s = LockSession({'user_password':'private-secret','rescue_password':'other'}, 'nonce', Path('/owned'))
        self.assertNotIn('private-secret', s.script)
        self.assertFalse(s.accepted())

    def test_lock_correct_password_timeout_collects_guest_diagnostics(self):
        from okemos_build.vt import LockSession
        s = LockSession({'user_password':'private-secret','rescue_password':'other'}, 'nonce', Path('/owned'))
        s.lock_phase = 'crash-ready'
        s.polls = 8
        # No QMP command is needed: diagnostics stay on authenticated rescue tty.
        command = s.capture(b'OKEMOS_WRONG_REJECTED\n')
        self.assertIn(b'stat', command)
        self.assertIn(b'lock.log', command)
        self.assertNotIn(b'private-secret', command)
        self.assertEqual(s.lock_phase, 'diagnostic-crash')

    def test_ppm_requires_full_scanout_not_console_or_truncated_pixels(self):
        from okemos_build.vt import ppm_pixels
        self.assertEqual(ppm_pixels(b'P6\n2 1\n255\n'+b'\xff\x00\x00'*2, 2, 1), b'\xff\x00\x00'*2)
        for data in (b'P6\n640 480\n255\n', b'P6\n2 1\n255\n\xff'):
            with self.assertRaises(ValueError):
                ppm_pixels(data, 2, 1)

    def test_app_pixels_reject_plain_compositor_background(self):
        from okemos_build.vt import app_pixels
        self.assertFalse(app_pixels(b'P6\n2 1\n255\n'+b'\x20\x40\x60'*2, 2, 1))
        self.assertTrue(app_pixels(b'P6\n2 1\n255\n'+b'\x00\x00\x00\xff\xff\xff', 2, 1))

    def test_script_requires_user_seat_and_software_renderer(self):
        from okemos_build.vt import SCRIPT
        self.assertIn('id -u', SCRIPT)
        self.assertIn('loginctl show-session', SCRIPT)
        self.assertIn('LIBGL_ALWAYS_SOFTWARE=1', SCRIPT)
        self.assertNotIn('chmod', SCRIPT)
        self.assertNotIn('sudo', SCRIPT)

    def test_staging_commands_fit_serial_canonical_line_limit(self):
        from okemos_build.vt import VTSession
        s = VTSession({'user_password': 'x', 'rescue_password': 'y'}, 'nonce', Path('/owned'))
        s.state = 'rescue-shell'
        cmd = s.feed(b'# ')
        self.assertLess(max(map(len, cmd.splitlines())), 1000)

    def test_rescue_evidence_survives_vt_diagnostic_phase(self):
        from okemos_build.vt import VTSession
        s = VTSession({'user_password': 'x', 'rescue_password': 'y'}, 'nonce', Path('/owned'))
        s.state = 'vt'
        s.feed(b'\nOKEMOS_RESCUE_0\nOKEMOS_PID1_systemd\n')
        self.assertTrue(s.rescue_verified)

    def test_app_probe_runs_two_nonroot_software_wayland_windows(self):
        from okemos_build.vt import AppSession, APP_SCRIPT
        self.assertIn('QT_QUICK_BACKEND=software', APP_SCRIPT)
        self.assertIn('--page home', APP_SCRIPT)
        self.assertIn('--page notes', APP_SCRIPT)
        self.assertIn('get_tree', APP_SCRIPT)
        s = AppSession({'user_password':'x','rescue_password':'y'}, 'nonce', Path('/owned'))
        self.assertFalse(s.accepted())

    def test_app_capture_waits_for_mapped_windows_marker(self):
        from okemos_build.vt import AppSession
        s = AppSession({'user_password':'x','rescue_password':'y'}, 'nonce', Path('/owned'))
        command = s.capture(b'"active": true\n')
        self.assertEqual(s.state, 'user-login')
        self.assertIn(b'OKEMOS_VTDUMP_END', command)

    def test_lock_unavailable_credentials_cannot_count_as_wrong_rejection(self):
        from okemos_build.vt import lock_evidence
        data = b'\nOKEMOS_LOCK_READY\nOKEMOS_WRONG_REJECTED\nOKEMOS_UNLOCK_EXIT_0\nOKEMOS_CRASH_READY\nsession unlocked\nsession lock abandoned\npam_authenticate failed: authentication information unavailable\n'
        self.assertFalse(lock_evidence(data))
