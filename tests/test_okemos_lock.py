from pathlib import Path
import unittest


class LockRecipeTests(unittest.TestCase):
    def test_recipe_requires_pam_and_has_pinned_hash(self):
        root = Path(__file__).resolve().parents[1]
        recipe = (root / 'configs/buildroot/package/okemos-swaylock/okemos-swaylock.mk').read_text()
        self.assertIn('-Dpam=enabled', recipe)
        self.assertIn('linux-pam', recipe)
        self.assertNotIn('chmod', recipe)
        hashes = (root / 'configs/buildroot/package/okemos-swaylock/okemos-swaylock.hash').read_text()
        self.assertIn('a15154348fef852fdb224112d137c393c826478b777f63479beb15e8d3812eaf', hashes)
        policy = (root / 'configs/buildroot/board/okemos-vm/overlay/etc/pam.d/swaylock').read_text()
        self.assertIn('auth required pam_unix.so', policy)
        self.assertNotIn('nullok', policy)
        self.assertNotIn('pam_securetty', policy)
