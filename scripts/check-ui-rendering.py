#!/usr/bin/env python3
"""Bounded, stdout-only diagnostics of an existing local Qt Quick binary.

Does not build, capture screens, send input, or signal existing UI processes.
Exit zero means smoke success, NOT smoothness or software visual parity.
"""

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import selectors
import signal
import subprocess
import sys
import time
import unittest

ROOT = Path(__file__).resolve().parents[1]
LOG_LIMIT = 512 * 1024  # Two runs together retain at most 1 MiB.
ENV_KEYS = (
    "DISPLAY", "WAYLAND_DISPLAY", "XDG_SESSION_TYPE", "QT_QPA_PLATFORM",
    "QSG_RHI_BACKEND", "QT_QUICK_BACKEND", "QSG_RENDER_LOOP",
    "QT_SCALE_FACTOR", "QT_SCREEN_SCALE_FACTORS", "QT_AUTO_SCREEN_SCALE_FACTOR",
    "QT_ENABLE_HIGHDPI_SCALING", "QSG_RHI_PREFER_SOFTWARE_RENDERER",
)
RULES = ("qt.scenegraph.general=true;qt.scenegraph.time.renderloop=true;"
         "qt.rhi.general=true;qt.qpa.wayland=true")
FRAME = re.compile(r"frame rendered in (\d+)ms, sync=(\d+), render=(\d+), swap=(\d+)")
SOFTWARE_FRAME = re.compile(r"Frame rendered with 'software' renderloop in (\d+)ms, polish=(\d+), sync=(\d+), render=(\d+), swap=(\d+), frameDelta=(\d+)")
STAMP = re.compile(r"^\[\s*(\d+\.\d+)\]")


def bounded_run(command, env, timeout=8, log_limit=LOG_LIMIT):
    """Drain pipes with a hard cap/deadline; clean up only our child group."""
    start = time.monotonic()
    output = bytearray()
    failure = None
    child = subprocess.Popen(command, env=env, cwd=ROOT, stdin=subprocess.DEVNULL,
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                             start_new_session=True)
    selector = selectors.DefaultSelector()
    try:
        selector.register(child.stdout, selectors.EVENT_READ)
        while selector.get_map():
            remaining = timeout - (time.monotonic() - start)
            if remaining <= 0:
                failure = "timeout"
                break
            for key, _ in selector.select(min(0.1, remaining)):
                chunk = os.read(key.fd, 65536)
                if not chunk:
                    selector.unregister(key.fileobj)
                elif len(output) + len(chunk) > log_limit:
                    output.extend(chunk[:log_limit - len(output)])
                    failure = "log_limit"
                    break
                else:
                    output.extend(chunk)
            if failure:
                break
        if not failure:
            try:
                child.wait(timeout=max(0.001, timeout - (time.monotonic() - start)))
            except subprocess.TimeoutExpired:
                failure = "timeout"
    finally:
        if failure or child.poll() is None:
            try:
                os.killpg(child.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
        child.wait()
        selector.close()
        child.stdout.close()
    return {
        "exit_code": child.returncode, "failure": failure,
        "process_lifetime_ms": round((time.monotonic() - start) * 1000, 3),
        "log_bytes": len(output), "log": output.decode(errors="replace"),
    }


def parse_log(log):
    frames = []
    evidence = []
    backends = []
    sizes = []
    for line in log.splitlines():
        match = FRAME.search(line)
        stamp = STAMP.search(line)
        if match:
            frames.append(dict(zip(("total_ms", "sync_ms", "render_ms", "swap_ms"),
                                   map(int, match.groups())),
                               qt_process_timestamp_ms=float(stamp[1]) * 1000 if stamp else None))
        software = SOFTWARE_FRAME.search(line)
        if software:
            frames.append(dict(zip(("total_ms", "polish_ms", "sync_ms", "render_ms", "swap_ms", "frame_delta_ms"),
                                   map(int, software.groups())),
                               qt_process_timestamp_ms=float(stamp[1]) * 1000 if stamp else None))
        backend = re.search(r"Creating QRhi with backend (\w+)", line)
        if backend and backend[1] not in backends:
            backends.append(backend[1])
        size = re.search(r"Applied pending xdg_toplevel configure event: QSize\((\d+), (\d+)\)", line)
        if size:
            sizes.append(list(map(int, size.groups())))
        if any(token in line for token in (
                "shell integration", "Wayland-EGL", "render loop", "vsync:",
                "Creating QRhi", "OpenGL VENDOR:", "software", "Software",
                "xdg_toplevel configure event", "frame rendered in", "ShaderEffect",
                "failed", "Failed", "error", "Error", "not supported")):
            evidence.append(line[:2048])
    nonzero = next((frame for frame in frames if frame["total_ms"] > 0), None)
    return {
        "rhi_backends_reported": backends,
        "wayland_configured_window_sizes": sizes,
        "frame_sample_count": len(frames), "frame_samples": frames[:256],
        "frame_samples_truncated": len(frames) > 256,
        "first_nonzero_frame_log_timestamp_ms": nonzero["qt_process_timestamp_ms"] if nonzero else None,
        "timing_caveat": "Qt integer-ms CPU/render-loop logs include swap wait, not GPU timestamps or presentation latency. Zero may be rounding or an empty startup frame. No FPS/mean inferred from idle samples.",
        "selected_log_evidence": evidence[:128],
    }


def process_identity(pid):
    """Read selected /proc metadata, never signal/attach/open device files."""
    proc = Path("/proc") / str(pid)
    try:
        raw = (proc / "environ").read_bytes()
        env = dict(part.decode(errors="replace").split("=", 1)
                   for part in raw.split(b"\0") if b"=" in part)
        mappings = (proc / "maps").read_text()
        libraries = sorted(set(line.split()[-1] for line in mappings.splitlines()
                               if "/usr/lib/qt6/plugins/platforms/" in line))
        return {"pid": pid, "executable": os.readlink(proc / "exe"),
                "command": (proc / "cmdline").read_bytes().decode(errors="replace").replace("\0", " ").strip(),
                "environment": {key: env.get(key) for key in ENV_KEYS},
                "mapped_platform_plugins": libraries,
                "limitation": "Mappings/environment do not independently establish the live process RHI backend or GPU renderer."}
    except OSError as error:
        return {"pid": pid, "unavailable": str(error)}


class SelfTests(unittest.TestCase):
    def test_empty(self):
        self.assertEqual(parse_log("")["frame_sample_count"], 0)
        self.assertIsNone(parse_log("")["first_nonzero_frame_log_timestamp_ms"])

    def test_timing_not_interval(self):
        data = parse_log("[ 0.206] qt.scenegraph.general: Creating QRhi with backend OpenGL\n"
                         "[ 0.206] x: frame rendered in 0ms, sync=0, render=0, swap=0\n"
                         "[ 0.271] x: frame rendered in 65ms, sync=5, render=5, swap=53\n"
                         "[ 1.300] x: start, elapsed since last call: 1000 ms\n"
                         "[ 0.363] x: Applied pending xdg_toplevel configure event: QSize(861, 656)")
        self.assertEqual(data["frame_sample_count"], 2)
        self.assertEqual(data["first_nonzero_frame_log_timestamp_ms"], 271)
        self.assertEqual(data["frame_samples"][1]["swap_ms"], 53)
        self.assertEqual(data["rhi_backends_reported"], ["OpenGL"])
        self.assertEqual(data["wayland_configured_window_sizes"], [[861, 656]])

    def test_child_cleanup(self):
        result = bounded_run([sys.executable, "-B", "-c", "import time; time.sleep(2)"], os.environ.copy(), timeout=0.1)
        self.assertEqual(result["failure"], "timeout")
        self.assertIsNotNone(result["exit_code"])

    def test_software_timing(self):
        data = parse_log("[ 0.041] x: Frame rendered with 'software' renderloop in 6ms, polish=0, sync=5, render=0, swap=0, frameDelta=0")
        self.assertEqual(data["frame_sample_count"], 1)
        self.assertEqual(data["frame_samples"][0]["sync_ms"], 5)
        self.assertEqual(data["rhi_backends_reported"], [])

    def test_log_limit(self):
        result = bounded_run([sys.executable, "-B", "-c", "print('x'*4096)"], os.environ.copy(), log_limit=100)
        self.assertEqual(result["failure"], "log_limit")
        self.assertEqual(result["log_bytes"], 100)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--binary", default="ui/build/okem-ui")
    parser.add_argument("--page", choices=("lock", "home", "quick", "settings", "about", "notes", "clock"), default="lock")
    parser.add_argument("--scale", type=float, default=1)
    parser.add_argument("--compare-software", action="store_true", help="Additional offscreen/software smoke; NOT a GPU parity benchmark")
    parser.add_argument("--existing-pid", type=int, help="Optional read-only /proc identity of existing UI")
    parser.add_argument("--selftest", action="store_true")
    args = parser.parse_args()
    if args.selftest:
        result = unittest.TextTestRunner(verbosity=2).run(unittest.defaultTestLoader.loadTestsFromTestCase(SelfTests))
        return 0 if result.wasSuccessful() else 1
    if not 0.5 <= args.scale <= 4:
        parser.error("--scale must be 0.5..4")
    if args.existing_pid is not None and args.existing_pid < 1:
        parser.error("--existing-pid must be positive")
    binary = (ROOT / args.binary).resolve()
    if not binary.is_relative_to(ROOT) or not binary.is_file() or not os.access(binary, os.X_OK):
        parser.error("--binary must be an existing executable file inside this repository")
    if binary.stat().st_size > 64 * 1024 * 1024:
        parser.error("binary exceeds 64 MiB diagnostic read limit")
    before = hashlib.sha256(binary.read_bytes()).hexdigest()
    report = {
        "schema_version": 1, "binary": str(binary.relative_to(ROOT)), "binary_sha256_before": before,
        "host_environment": {key: os.environ.get(key) for key in ENV_KEYS},
        "requested_window_logical_size": [round(360 * args.scale), round(760 * args.scale)],
        "scope": "Existing binary only, 1500ms idle smoke per run; no rebuild, input, screen capture, hardware benchmark or smoothness certification.",
        "diagnostic_overrides": {"QSG_INFO": "1", "QSG_RENDER_TIMING": "1", "QT_FORCE_STDERR_LOGGING": "1",
                                 "QT_LOGGING_RULES": RULES, "QSG_RHI_DISABLE_DISK_CACHE": "1", "QT_DISABLE_SHADER_DISK_CACHE": "1"},
        "runs": [],
    }
    if args.existing_pid:
        report["existing_process"] = process_identity(args.existing_pid)
    for mode in (["host-default", "offscreen-software"] if args.compare_software else ["host-default"]):
        env = os.environ.copy()
        env.update(report["diagnostic_overrides"])
        env["QT_MESSAGE_PATTERN"] = "[%{time process}] %{category}: %{message}"
        if mode == "offscreen-software":
            env.update(QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software")
            env.pop("QSG_RHI_BACKEND", None)
        command = [str(binary), "--page", args.page, "--scale", str(args.scale), "--quit-after", "1500"]
        try:
            run = bounded_run(command, env)
        except OSError as error:
            run = {"exit_code": None, "failure": str(error), "log": ""}
        log = run.pop("log")
        run.update(parse_log(log), mode=mode, command=command,
                   effective_environment={key: env.get(key) for key in ENV_KEYS})
        report["runs"].append(run)
    report["binary_sha256_after"] = hashlib.sha256(binary.read_bytes()).hexdigest()
    report["binary_changed_during_probe"] = report["binary_sha256_after"] != before
    print(json.dumps(report, indent=2))
    return int(report["binary_changed_during_probe"] or any(run["failure"] or run["exit_code"] != 0 for run in report["runs"]))


if __name__ == "__main__":
    sys.exit(main())
