import importlib.util
import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
from okemos_build.build import build_command, run_build
from okemos_build.paths import owned_path
from okemos_build.resources import GIB

BUDGET = {"download_bytes": 5 * GIB, "workspace_bytes": 40 * GIB, "jobs": 4,
          "seconds": 7200, "min_memory_bytes": 6 * GIB, "min_free_bytes": 20 * GIB}


class BuildTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="okemos-build-", dir="/tmp/opencode")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.source = self.root / "source"
        self.external = self.root / "external"
        self.source.mkdir()
        self.external.mkdir()
        self.output = owned_path(self.root, "build/okemos-x86_64", "working-os-foundation", create=True)
        measurement = patch("okemos_build.build.measure_resources", return_value={
            "free_bytes": 100 * GIB, "available_memory_bytes": 10 * GIB, "logical_cpus": 24})
        measurement.start()
        self.addCleanup(measurement.stop)

    def test_uses_external_tree_and_owned_output(self):
        self.assertEqual(build_command(self.source, self.output, self.external, "configure", 4),
                         ["make", "-C", str(self.source), f"O={self.output}", f"BR2_EXTERNAL={self.external}", "-j4", "okemos_x86_64_defconfig"])

    def test_rejects_unknown_action(self):
        with self.assertRaises(ValueError):
            build_command(self.source, self.output, self.external, "shell", 4)

    def test_session_rebuild_explicitly_reconfigures_systemd(self):
        cmd = build_command(self.source, self.output, self.external, 'rebuild-session', 4)
        self.assertEqual(cmd[-2:], ['systemd-reconfigure', 'all'])

    def test_login_rebuild_invalidates_old_util_linux_configuration(self):
        cmd = build_command(self.source, self.output, self.external, 'rebuild-login', 4)
        self.assertEqual(cmd[-2:], ['util-linux-reconfigure', 'all'])

    def test_renderer_rebuild_is_explicit_and_does_not_add_invalid_option(self):
        cmd = build_command(self.source, self.output, self.external, 'rebuild-renderer', 4)
        self.assertEqual(cmd[-2:], ['wlroots-reconfigure', 'all'])
        root = Path(__file__).resolve().parents[1]
        text = (root / 'configs/buildroot/external.mk').read_text()
        self.assertNotIn('-Drenderers=gles2,pixman', text)

    def test_qt_configuration_excludes_git_terminal_and_browser(self):
        cmd = build_command(self.source, self.output, self.external, 'configure-qt', 4)
        self.assertEqual(cmd[-1], 'okemos_qt_defconfig')
        root = Path(__file__).resolve().parents[1]
        text = (root / 'configs/buildroot/configs/okemos_qt_defconfig').read_text()
        self.assertIn('BR2_PACKAGE_QT6DECLARATIVE_QUICK=y', text)
        self.assertNotIn('BR2_PACKAGE_FOOT=y', text)
        self.assertNotIn('BR2_PACKAGE_WEBKITGTK=y', text)
        self.assertIn('BR2_PACKAGE_PCRE2_16=y', text)

    def test_qt_dependency_rebuild_invalidates_pcre_configuration(self):
        cmd = build_command(self.source, self.output, self.external, 'rebuild-qt-deps', 4)
        self.assertEqual(cmd[-2:], ['pcre2-reconfigure', 'all'])

    def test_apps_configuration_is_small_and_has_lock_and_ui(self):
        cmd = build_command(self.source, self.output, self.external, 'configure-apps', 4)
        self.assertEqual(cmd[-1], 'okemos_apps_defconfig')
        root = Path(__file__).resolve().parents[1]
        text = (root / 'configs/buildroot/configs/okemos_apps_defconfig').read_text()
        for option in ('BR2_PACKAGE_OKEMOS_UI=y', 'BR2_PACKAGE_OKEMOS_SWAYLOCK=y', 'BR2_TARGET_ROOTFS_EXT2_SIZE="320M"'):
            self.assertIn(option, text)

    def test_graphics_core_has_fixed_config_and_no_browser(self):
        self.assertEqual(build_command(self.source, self.output, self.external, 'configure-graphics-core', 4)[-1],
                         'okemos_graphics_core_defconfig')
        root = Path(__file__).resolve().parents[1]
        config = (root / 'configs/buildroot/configs/okemos_graphics_core_defconfig').read_text()
        for option in ('BR2_PACKAGE_SWAY=y', 'BR2_PACKAGE_MESA3D_GALLIUM_DRIVER_SOFTPIPE=y',
                       'BR2_PACKAGE_SYSTEMD_LOGIND=y', 'BR2_PACKAGE_BASH=y'):
            self.assertIn(option, config)
        self.assertNotIn('BR2_PACKAGE_QT6=y', config)
        self.assertNotIn('BR2_PACKAGE_WEBKITGTK=y', config)

    def test_dry_run_does_not_spawn(self):
        result = run_build(self.root, self.source, self.output, self.external, "configure", BUDGET, dry_run=True)
        self.assertEqual(result["status"], "dry-run")
        self.assertFalse((self.output / "build-result.json").exists())

    def test_budget_rechecked_before_spawn(self):
        with patch("okemos_build.build.measure_resources", return_value={"free_bytes": 0, "available_memory_bytes": 0, "logical_cpus": 1}), self.assertRaises(ValueError):
            run_build(self.root, self.source, self.output, self.external, "configure", BUDGET)
        self.assertFalse((self.output / "build-result.json").exists())

    def test_zero_exit_without_artifact_is_failure(self):
        (self.source / "Makefile").write_text("okemos_x86_64_defconfig:\n\t@true\n")
        with patch("okemos_build.build.prerequisites", return_value=[]):
            result = run_build(self.root, self.source, self.output, self.external, "configure", BUDGET)
        self.assertEqual(result["returncode"], 0)
        self.assertEqual(result["status"], "failed")

    def test_success_requires_artifact(self):
        (self.source / "Makefile").write_text("okemos_x86_64_defconfig:\n\t@echo configured > $(O)/.config\n")
        with patch("okemos_build.build.prerequisites", return_value=[]):
            result = run_build(self.root, self.source, self.output, self.external, "configure", BUDGET)
        self.assertEqual(result["status"], "passed")
        self.assertEqual(json.loads((self.output / "build-result.json").read_text())["status"], "passed")

    def test_timeout_is_failure_and_stops_only_child(self):
        import subprocess
        sentinel = subprocess.Popen([sys.executable, "-c", "import time; time.sleep(10)"])
        self.addCleanup(lambda: (sentinel.terminate(), sentinel.wait()))
        (self.source / "Makefile").write_text("okemos_x86_64_defconfig:\n\t@sleep 10\n")
        with patch("okemos_build.build.prerequisites", return_value=[]):
            result = run_build(self.root, self.source, self.output, self.external, "configure", {**BUDGET, "seconds": 1})
        self.assertEqual(result["status"], "failed")
        self.assertTrue(result["timed_out"])
        self.assertIsNone(sentinel.poll())

    def test_missing_prerequisite_is_explicit_failure(self):
        with patch("okemos_build.build.prerequisites", return_value=["rsync"]), self.assertRaisesRegex(ValueError, "rsync"):
            run_build(self.root, self.source, self.output, self.external, "build", BUDGET)

    def test_real_defconfig_retains_required_toolchain_and_init(self):
        repo = Path(__file__).resolve().parents[1]
        source = repo / "sources/buildroot-2026.11/tree"
        if not source.is_dir():
            self.skipTest("Verified Buildroot source not staged")
        result = run_build(self.root, source, self.output, repo / "configs/buildroot", "configure", BUDGET)
        self.assertEqual(result["status"], "passed")
        config = (self.output / ".config").read_text().splitlines()
        for option in ("BR2_TOOLCHAIN_BUILDROOT_GLIBC=y", "BR2_INIT_SYSTEMD=y",
                       "BR2_TOOLCHAIN_BUILDROOT_CXX=y", "BR2_TOOLCHAIN_HEADERS_AT_LEAST_6_18=y",
                       "BR2_PACKAGE_LINUX_PAM=y", "BR2_PACKAGE_HOST_QEMU_SYSTEM_MODE=y"):
            self.assertTrue(option in config, f"Missing resolved option: {option}")

    def test_stale_artifact_does_not_make_noop_successful(self):
        (self.output / ".config").write_text("old config")
        (self.source / "Makefile").write_text("okemos_x86_64_defconfig:\n\t@true\n")
        result = run_build(self.root, self.source, self.output, self.external, "configure", BUDGET)
        self.assertEqual(result["status"], "failed")

    def test_memory_reserve_loss_stops_running_build(self):
        good = {"free_bytes": 100 * GIB, "available_memory_bytes": 10 * GIB, "logical_cpus": 24}
        low = {**good, "available_memory_bytes": 5 * GIB}
        (self.source / "Makefile").write_text("okemos_x86_64_defconfig:\n\t@sleep 2; echo unsafe > $(O)/.config\n")
        with patch("okemos_build.build.measure_resources", side_effect=[good, low, low]):
            result = run_build(self.root, self.source, self.output, self.external, "configure", BUDGET)
        self.assertEqual(result["status"], "failed")
        self.assertEqual(result["stop_reason"], "Insufficient available memory")
        self.assertFalse((self.output / ".config").exists())

    def test_log_symlink_does_not_overwrite_unrelated_file(self):
        sentinel = self.root / "sentinel"
        sentinel.write_text("safe")
        (self.output / "configure.log").symlink_to(sentinel)
        (self.source / "Makefile").write_text("okemos_x86_64_defconfig:\n\t@true\n")
        with self.assertRaises((OSError, ValueError)):
            run_build(self.root, self.source, self.output, self.external, "configure", BUDGET)
        self.assertEqual(sentinel.read_text(), "safe")

    def test_build_uses_bounded_downloader_and_owned_cache(self):
        (self.source / "Makefile").write_text("all:\n\t@echo '$(BR2_WGET)' > $(O)/downloader\n\t@mkdir -p $(O)/images; echo rootfs > $(O)/images/rootfs.ext2\n")
        result = run_build(self.root, self.source, self.output, self.external, "build", BUDGET)
        self.assertEqual(result["status"], "passed")
        self.assertIn("okemos_build.downloads", (self.output / "downloader").read_text())
        self.assertTrue((self.root / "build/okemos-downloads/.okemos-owner").is_file())

    def test_exited_make_does_not_leave_background_descendant(self):
        import os
        import time
        script = self.source / "spawn.py"
        script.write_text("import subprocess,sys\np=subprocess.Popen(['sleep','15'],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)\nopen(sys.argv[1],'w').write(str(p.pid))\n")
        (self.source / "Makefile").write_text(f"okemos_x86_64_defconfig:\n\t@{sys.executable} {script} $(O)/pid\n\t@echo config > $(O)/.config\n")
        result = run_build(self.root, self.source, self.output, self.external, "configure", BUDGET)
        pid = int((self.output / "pid").read_text())
        try:
            time.sleep(0.05)
            stat = Path(f"/proc/{pid}/stat")
            alive = stat.exists() and stat.read_text().split(') ')[1].split()[0] != 'Z'
            self.assertFalse(alive, "Build descendant still running after make exited")
        finally:
            try:
                os.kill(pid, 15)
            except ProcessLookupError:
                pass

    def test_interrupt_stops_owned_build_and_records_failure(self):
        import os
        import signal
        import subprocess
        import time
        (self.source / "Makefile").write_text("okemos_x86_64_defconfig:\n\t@echo $$$$ > $(O)/pid; sleep 15\n")
        runner = self.root / "runner.py"
        runner.write_text(f"import sys\nsys.path.insert(0,{str(Path(__file__).resolve().parents[1] / 'scripts')!r})\nfrom pathlib import Path\nfrom okemos_build import build\nbuild.measure_resources=lambda _:dict(free_bytes={100 * GIB},available_memory_bytes={10 * GIB},logical_cpus=24)\nbuild.run_build(Path({str(self.root)!r}),Path({str(self.source)!r}),Path({str(self.output)!r}),Path({str(self.external)!r}),'configure',{BUDGET!r})\n")
        child = subprocess.Popen([sys.executable, str(runner)])
        try:
            for _ in range(100):
                if (self.output / "pid").exists():
                    break
                time.sleep(0.01)
            self.assertTrue((self.output / "pid").exists())
            child.send_signal(signal.SIGTERM)
            child.wait(timeout=6)
            report = json.loads((self.output / "build-result.json").read_text())
            self.assertEqual(report["status"], "failed")
            self.assertIn("Interrupted", report["stop_reason"])
        finally:
            if child.poll() is None:
                child.terminate()
                child.wait()

    def test_concurrent_owned_output_is_rejected_before_spawn(self):
        import fcntl
        (self.source / "Makefile").write_text("okemos_x86_64_defconfig:\n\t@echo config > $(O)/.config\n")
        with (self.output / ".build-lock").open("w") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            with self.assertRaisesRegex(ValueError, "already running"):
                run_build(self.root, self.source, self.output, self.external, "configure", BUDGET)
        self.assertFalse((self.output / ".config").exists())

    def test_unsupported_download_backend_fails_closed(self):
        (self.source / "Makefile").write_text("all:\n\t@$(BR2_GIT) clone https://example.invalid/repo\n\t@mkdir -p $(O)/images; echo rootfs > $(O)/images/rootfs.ext2\n")
        result = run_build(self.root, self.source, self.output, self.external, "build", BUDGET)
        self.assertEqual(result["status"], "failed")
        self.assertIn("unsupported", (self.output / "build.log").read_text())
