import json
from pathlib import Path
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))


class AccountTests(unittest.TestCase):
    def test_local_credentials_are_exclusive_private_and_salted(self):
        from okemos_build.accounts import prepare_credentials
        with tempfile.TemporaryDirectory(dir='/tmp/opencode') as tmp:
            p = Path(tmp) / 'credentials.json'
            prepare_credentials(p, ROOT / 'build/okemos-x86_64/host/bin/mkpasswd')
            data = json.loads(p.read_text())
            self.assertEqual(p.stat().st_mode & 0o777, 0o600)
            self.assertTrue(data['user_hash'].startswith('$6$'))
            self.assertNotEqual(data['user_password'], data['rescue_password'])
            self.assertNotEqual(data['user_hash'], data['rescue_hash'])
            with self.assertRaises(FileExistsError):
                prepare_credentials(p, ROOT / 'build/okemos-x86_64/host/bin/mkpasswd')

    def test_image_accounts_no_remote_root_no_unrestricted_sudo(self):
        from okemos_build.accounts import apply_accounts
        with tempfile.TemporaryDirectory(dir='/tmp/opencode') as tmp:
            target = Path(tmp)
            (target / 'etc').mkdir()
            (target / 'etc/passwd').write_text('root:x:0:0:root:/root:/bin/sh\n')
            (target / 'etc/shadow').write_text('root:*:::::::\n')
            (target / 'etc/group').write_text('root:x:0:\n')
            data = {'user_hash': '$6$salt$hash', 'rescue_hash': '$6$other$hash'}
            apply_accounts(target, data)
            self.assertIn('okemo:x:1000:1000:', (target / 'etc/passwd').read_text())
            self.assertEqual((target / 'etc/securetty').read_text(), 'ttyS0\n')
            root = next(x for x in (target / 'etc/shadow').read_text().splitlines() if x.startswith('root:'))
            self.assertTrue(root.split(':')[1].startswith('$6$'))
            for name in ('root', 'okemo'):
                entry = next(x for x in (target / 'etc/shadow').read_text().splitlines() if x.startswith(name + ':'))
                self.assertGreater(int(entry.split(':')[2]), 0, 'PAM must not require password rotation at first login')
            self.assertFalse((target / 'etc/sudoers').exists())
            self.assertFalse((target / 'etc/ssh').exists())
            self.assertEqual((target / 'etc/shadow').stat().st_mode & 0o777, 0o600)

    def test_empty_credential_and_symlink_shadow_rejected(self):
        from okemos_build.accounts import apply_accounts
        with tempfile.TemporaryDirectory(dir='/tmp/opencode') as tmp:
            target = Path(tmp)
            (target / 'etc').mkdir()
            sentinel = target / 'sentinel'
            sentinel.write_text('safe')
            (target / 'etc/shadow').symlink_to(sentinel)
            with self.assertRaises((ValueError, OSError)):
                apply_accounts(target, {'user_hash': '', 'rescue_hash': ''})
            self.assertEqual(sentinel.read_text(), 'safe')

    def test_valid_hash_cannot_follow_shadow_symlink(self):
        from okemos_build.accounts import apply_accounts
        with tempfile.TemporaryDirectory(dir='/tmp/opencode') as tmp:
            target = Path(tmp)
            (target / 'etc').mkdir()
            sentinel = target / 'sentinel'
            sentinel.write_text('safe')
            (target / 'etc/shadow').symlink_to(sentinel)
            with self.assertRaisesRegex(ValueError, 'Symlinked'):
                apply_accounts(target, {'user_hash': '$6$salt$hash', 'rescue_hash': '$6$salt$hash'})
            self.assertEqual(sentinel.read_text(), 'safe')
