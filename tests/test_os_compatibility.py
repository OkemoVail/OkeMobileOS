import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
from okemos_build.compatibility import validate_compatibility


class CompatibilityTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="okemos-compat-", dir="/tmp/opencode")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        (self.root / "evidence.log").write_text("observed result")

    def report(self, name="shell-qml-load", environment="guest", status="passed", evidence="evidence.log"):
        return {"schema_version": 1, "checks": [{"name": name, "status": status,
                "environment": environment, "evidence_path": evidence}], "decision": "ready-for-integration"}

    def test_host_capture_cannot_pass_guest_check(self):
        self.assertIn("shell-qml-load requires guest evidence", validate_compatibility(self.report(environment="host"), self.root))

    def test_missing_evidence_cannot_pass(self):
        self.assertIn("shell-qml-load has no evidence", validate_compatibility(self.report(evidence="missing"), self.root))

    def test_not_run_is_not_success(self):
        self.assertIn("shell-qml-load not passed", validate_compatibility(self.report(status="not-run"), self.root))

    def test_kiosk_without_activation_cannot_be_selected(self):
        self.assertIn("two-client-window-activation missing", validate_compatibility(self.report(), self.root))

    def test_evidence_path_escape_rejected(self):
        self.assertIn("shell-qml-load has no evidence", validate_compatibility(self.report(evidence="../outside"), self.root))

    def test_blocked_report_never_claims_ready(self):
        report = self.report(status="not-run", evidence=None)
        report["decision"] = "blocked"
        self.assertEqual(validate_compatibility(report, self.root), [])
