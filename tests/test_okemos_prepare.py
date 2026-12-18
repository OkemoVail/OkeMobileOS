import importlib.util
import io
import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
spec = importlib.util.spec_from_file_location("prepare_buildroot", ROOT / "scripts/prepare-buildroot.py")
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


class PrepareTests(unittest.TestCase):
    def test_staged_report_is_success_without_mutation_or_network(self):
        with tempfile.TemporaryDirectory(dir="/tmp/opencode") as tmp:
            manifest = Path(tmp) / "manifest.json"
            manifest.write_text(json.dumps({"status": "official-https-verified-staged"}))
            with patch.object(sys, "argv", ["prepare", "--manifest", str(manifest)]), patch("urllib.request.urlopen", side_effect=AssertionError("network")), patch("sys.stdout", new=io.StringIO()):
                self.assertEqual(module.main(), 0)
            self.assertEqual(list(Path(tmp).iterdir()), [manifest])

    def test_explicit_extract_reuses_verified_tree_without_replacing_it(self):
        with patch.object(sys, "argv", ["prepare", "--extract", "--budget", str(ROOT / "configs/buildroot/foundation-budget.json")]), patch("sys.stdout", new=io.StringIO()):
            self.assertEqual(module.main(), 0)
