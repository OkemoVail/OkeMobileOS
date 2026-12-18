import sys
import unittest
from pathlib import Path
from unittest.mock import patch
from types import SimpleNamespace

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
from okemos_build.resources import measure_resources, validate_budget

GiB = 1024 ** 3
BUDGET = {"download_bytes": 5 * GiB, "workspace_bytes": 40 * GiB,
          "jobs": 4, "seconds": 7200, "min_memory_bytes": 6 * GiB,
          "min_free_bytes": 20 * GiB}


class ResourceTests(unittest.TestCase):
    def test_safe_local_measurement(self):
        with patch("okemos_build.resources.shutil.disk_usage", return_value=SimpleNamespace(free=100 * GiB)), \
             patch("okemos_build.resources.os.cpu_count", return_value=24), \
             patch.object(Path, "read_text", return_value="MemTotal: 999 kB\nMemAvailable: 123 kB\n"):
            self.assertEqual(measure_resources(Path.cwd()), {
                "free_bytes": 100 * GiB, "available_memory_bytes": 123 * 1024, "logical_cpus": 24})

    def test_valid_budget(self):
        validate_budget({"free_bytes": 100 * GiB, "available_memory_bytes": 10 * GiB, "logical_cpus": 24}, BUDGET)

    def test_low_memory_and_disk_rejected(self):
        for field, value in (("available_memory_bytes", 6 * GiB - 1), ("free_bytes", 60 * GiB - 1)):
            measured = {"free_bytes": 100 * GiB, "available_memory_bytes": 10 * GiB, "logical_cpus": 24}
            measured[field] = value
            with self.subTest(field=field), self.assertRaises(ValueError):
                validate_budget(measured, BUDGET)

    def test_incomplete_noninteger_and_nonpositive_rejected(self):
        measured = {"free_bytes": 100 * GiB, "available_memory_bytes": 10 * GiB, "logical_cpus": 24}
        for key in BUDGET:
            for value in (None, 0, -1, True, "4"):
                budget = dict(BUDGET)
                if value is None:
                    del budget[key]
                else:
                    budget[key] = value
                with self.subTest(key=key, value=value), self.assertRaises(ValueError):
                    validate_budget(measured, budget)

    def test_unapproved_ceiling_rejected(self):
        measured = {"free_bytes": 100 * GiB, "available_memory_bytes": 10 * GiB, "logical_cpus": 24}
        for key in ("jobs", "seconds", "download_bytes", "workspace_bytes"):
            with self.subTest(key=key), self.assertRaises(ValueError):
                validate_budget(measured, {**BUDGET, key: BUDGET[key] + 1})

    def test_lower_safety_reserve_rejected(self):
        for key in ("min_memory_bytes", "min_free_bytes"):
            with self.subTest(key=key), self.assertRaises(ValueError):
                validate_budget({"free_bytes": 100 * GiB, "available_memory_bytes": 10 * GiB, "logical_cpus": 24},
                                {**BUDGET, key: BUDGET[key] - 1})
