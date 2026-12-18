import hashlib
from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scripts'))


class UIInputTests(unittest.TestCase):
    def fixture(self, source):
        (source / 'ui/qml').mkdir(parents=True)
        (source / 'scripts').mkdir()
        for name in ('CMakeLists.txt', 'main.cpp', 'shellprocess.h', 'shellprocess.cpp'):
            (source / 'ui' / name).write_text(name)
        (source / 'scripts/generate-icons.py').write_text('generator')
        (source / 'ui/qml/Shell.qml').write_text('current bounce input')
        (source / 'ui/build').mkdir()
        (source / 'ui/build/backup').write_text('exclude')

    def test_snapshot_is_exclusive_readonly_hashed_and_allowlisted(self):
        from okemos_build.ui_input import stage_ui
        with tempfile.TemporaryDirectory(dir='/tmp/opencode') as tmp:
            source, dest = Path(tmp) / 'source', Path(tmp) / 'dest'
            self.fixture(source)
            records = stage_ui(source, dest)
            self.assertFalse((dest / 'ui/build').exists())
            for record in records:
                p = dest / record['path']
                self.assertEqual(hashlib.sha256(p.read_bytes()).hexdigest(), record['sha256'])
                self.assertEqual(p.stat().st_mode & 0o222, 0)
                self.assertEqual(p.read_bytes(), (source / record['path']).read_bytes())
            with self.assertRaises(FileExistsError):
                stage_ui(source, dest)

    def test_symlink_input_is_rejected_without_modifying_sentinel(self):
        from okemos_build.ui_input import stage_ui
        with tempfile.TemporaryDirectory(dir='/tmp/opencode') as tmp:
            source, dest = Path(tmp) / 'source', Path(tmp) / 'dest'
            self.fixture(source)
            sentinel = Path(tmp) / 'sentinel'
            sentinel.write_text('safe')
            (source / 'ui/qml/link.qml').symlink_to(sentinel)
            with self.assertRaises((ValueError, OSError)):
                stage_ui(source, dest)
            self.assertEqual(sentinel.read_text(), 'safe')
