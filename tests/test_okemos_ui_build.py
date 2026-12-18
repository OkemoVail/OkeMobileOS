import hashlib
import json
from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scripts'))


class UIBuildTests(unittest.TestCase):
    def test_target_recipe_uses_only_verified_copy_and_owned_qt_tools(self):
        root = Path(__file__).resolve().parents[1]
        recipe = (root / 'configs/buildroot/package/okemos-ui/okemos-ui.mk').read_text()
        self.assertIn('okemos-ui-target/source', recipe)
        self.assertIn('qt6declarative', recipe)
        self.assertIn('-DBUILD_TESTING=OFF', recipe)
        self.assertIn('QT_HOST_PATH', recipe)
        self.assertNotIn('/Desktop/', recipe)

    def test_copy_is_exclusive_hash_verified_and_writable_not_original(self):
        from okemos_build.ui_build import copy_snapshot
        with tempfile.TemporaryDirectory(dir='/tmp/opencode') as tmp:
            root = Path(tmp); source = root / 'snapshot'; source.mkdir()
            (source / 'main.cpp').write_text('source')
            manifest = {'snapshot': 'snapshot', 'files': [{'path': 'main.cpp', 'sha256': hashlib.sha256(b'source').hexdigest()}]}
            copy_snapshot(root, manifest, root / 'copy')
            (root / 'copy/main.cpp').write_text('generated')
            self.assertEqual((source / 'main.cpp').read_text(), 'source')
            with self.assertRaises(FileExistsError):
                copy_snapshot(root, manifest, root / 'copy')

    def test_changed_snapshot_rejected_before_publication(self):
        from okemos_build.ui_build import copy_snapshot
        with tempfile.TemporaryDirectory(dir='/tmp/opencode') as tmp:
            root = Path(tmp); (root / 'snapshot').mkdir(); (root / 'snapshot/a').write_text('changed')
            with self.assertRaises(ValueError):
                copy_snapshot(root, {'snapshot':'snapshot', 'files':[{'path':'a','sha256':'bad'}]}, root / 'copy')
            self.assertFalse((root / 'copy').exists())
