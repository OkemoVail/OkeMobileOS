import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scripts'))


class ConsoleTests(unittest.TestCase):
    def test_reboot_needs_second_authenticated_cycle_and_changed_bootid(self):
        from okemos_build.console import ConsoleSession
        s = ConsoleSession({'user_password': 'x', 'rescue_password': 'y'}, 'nonce', True, reboot=True)
        for bootid in ('a' * 32, 'b' * 32):
            s.feed(b'okemos login:'); s.feed(b'Password:'); s.feed(b'/ $ ')
            s.feed(b'\nOKEMOS_USER_1000\nOKEMOS_DATA_nonce\nOKEMOS_ROOT_RO\n')
            s.feed(b'okemos login:'); s.feed(b'Password:')
            cmd = s.feed(b'/ # ')
            self.assertIn(b'boot_id', cmd)
            if bootid.startswith('a'):
                self.assertIn(b'reboot', cmd)
            else:
                self.assertIn(b'poweroff', cmd)
            s.feed(('\nOKEMOS_RESCUE_0\nOKEMOS_PID1_systemd\nOKEMOS_BOOTID_' + bootid + '\n').encode())
            if bootid.startswith('a'):
                s.feed(b'reboot: Restarting system\n')
                self.assertFalse(s.accepted())
        s.feed(b'reboot: Power down\n')
        self.assertTrue(s.accepted())
        self.assertEqual(len(set(s.boot_ids)), 2)

    def test_login_password_only_sent_after_password_prompt(self):
        from okemos_build.console import ConsoleSession
        s = ConsoleSession({'user_password': 'private-user', 'rescue_password': 'private-root'}, 'nonce', False)
        self.assertEqual(s.feed(b'okemos login:'), b'okemo\n')
        self.assertEqual(s.feed(b'Pass'), b'')
        self.assertEqual(s.feed(b'word:'), b'private-user\n')
        self.assertFalse(s.accepted())

    def test_echoed_commands_cannot_pass_identity_checks(self):
        from okemos_build.console import ConsoleSession
        s = ConsoleSession({'user_password': 'x', 'rescue_password': 'y'}, 'nonce', False)
        s.feed(b'okemos login:')
        s.feed(b'Password:')
        s.feed(b'~ $ ')
        self.assertFalse(s.accepted())
        self.assertFalse(s.user_verified)
        s.feed(b'echo OKEMOS_USER_1000; echo OKEMOS_DATA_nonce\r\n')
        self.assertFalse(s.user_verified)

    def test_nonroot_then_rescue_then_real_shutdown_required(self):
        from okemos_build.console import ConsoleSession
        s = ConsoleSession({'user_password': 'x', 'rescue_password': 'y'}, 'nonce', False)
        s.feed(b'okemos login:'); s.feed(b'Password:')
        command = s.feed(b'/ $ ')
        self.assertIn(b'id -u', command)
        self.assertIn(b'nonce', command)
        self.assertIn(b'exit', s.feed(b'\r\nOKEMOS_USER_1000\r\nOKEMOS_DATA_nonce\r\nOKEMOS_ROOT_RO\r\n'))
        self.assertEqual(s.feed(b'okemos login:'), b'root\n')
        self.assertEqual(s.feed(b'Password:'), b'y\n')
        self.assertIn(b'poweroff', s.feed(b'/ # '))
        s.feed(b'\r\nOKEMOS_RESCUE_0\r\nOKEMOS_PID1_systemd\r\n')
        self.assertFalse(s.accepted())
        s.feed(b'reboot: Power down\r\n')
        self.assertTrue(s.accepted())

    def test_wrong_credential_and_missing_data_cannot_pass(self):
        from okemos_build.console import ConsoleSession
        s = ConsoleSession({'user_password': 'x', 'rescue_password': 'y'}, 'nonce', True)
        s.feed(b'okemos login:'); s.feed(b'Password:')
        s.feed(b'Login incorrect')
        self.assertFalse(s.accepted())
        self.assertEqual(s.error, 'Authentication failed')

    def test_reused_bootid_cannot_pass_reboot(self):
        from okemos_build.console import ConsoleSession
        s = ConsoleSession({'user_password': 'x', 'rescue_password': 'y'}, 'nonce', True, reboot=True)
        for _ in range(2):
            s.feed(b'okemos login:'); s.feed(b'Password:'); s.feed(b'/ $ ')
            s.feed(b'\nOKEMOS_USER_1000\nOKEMOS_DATA_nonce\nOKEMOS_ROOT_RO\n')
            s.feed(b'okemos login:'); s.feed(b'Password:'); s.feed(b'/ # ')
            s.feed(b'\nOKEMOS_RESCUE_0\nOKEMOS_PID1_systemd\nOKEMOS_BOOTID_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\n')
            s.feed(b'reboot: Restarting system\n')
        s.feed(b'reboot: Power down\n')
        self.assertFalse(s.accepted())
