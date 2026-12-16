#!/usr/bin/env python3
"""Report local preparation dependencies; never install, build, or access devices."""

import argparse
import datetime
import json
import os
from pathlib import Path
import platform
import shutil
import subprocess


WORKSPACE = Path(__file__).resolve().parent.parent
# Only these version-only invocations are allowed. Device tools are NOT in this list.
PROBES = {
    "git": ["--version"],
    "make": ["--version"],
    "gcc": ["--version"],
    "g++": ["--version"],
    "clang": ["--version"],
    "ld.lld": ["--version"],
    "aarch64-linux-gnu-gcc": ["--version"],
    "aarch64-linux-gnu-ld": ["--version"],
    "aarch64-linux-gnu-as": ["--version"],
    "aarch64-linux-gnu-objcopy": ["--version"],
    "aarch64-linux-gnu-strip": ["--version"],
    "bison": ["--version"],
    "flex": ["--version"],
    "bc": ["--version"],
    "perl": ["-e", "print qq(perl $^V\\n)"],
    "pkg-config": ["--version"],
    "openssl": ["version"],
    "rsync": ["--version"],
    "cpio": ["--version"],
    "tar": ["--version"],
    "xz": ["--version"],
    "zstd": ["--version"],
    "lz4": ["--version"],
    "gzip": ["--version"],
    "patch": ["--version"],
    "curl": ["--version"],
    "wget": ["--version"],
}
LOCATE_ONLY = ("pmbootstrap", "qemu-aarch64-static", "qemu-aarch64", "sudo")


def run_probe(path, args):
    try:
        result = subprocess.run(
            [path, *args], cwd=WORKSPACE, stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
            text=True, timeout=5, check=False,
        )
        lines = result.stdout.strip().splitlines()
        return {
            "status": "ok" if result.returncode == 0 else "probe-failed",
            "version": lines[0] if lines else "(no output)",
            "returncode": result.returncode,
        }
    except (OSError, subprocess.TimeoutExpired) as exc:
        return {"status": "probe-failed", "error": str(exc)}


def report():
    tools = {}
    for name, args in PROBES.items():
        path = shutil.which(name)
        tools[name] = {"path": path, **(run_probe(path, args) if path else {"status": "missing"})}
    for name in LOCATE_ONLY:
        path = shutil.which(name)
        tools[name] = {"path": path, "status": "located-not-invoked" if path else "missing"}

    # Merely locate these executables, including the previously supplied official directory.
    # Never invoke adb or fastboot, even with --version.
    android_dir = Path.home() / ".local/share/okemos-android-tools/platform-tools"
    for name in ("adb", "fastboot"):
        known = android_dir / name
        known_path = str(known) if known.is_file() and os.access(known, os.X_OK) else None
        tools[name] = {
            "path": shutil.which(name), "known_install_path": known_path,
            "status": "located-not-invoked" if known_path or shutil.which(name) else "missing",
        }

    libraries = {}
    pkg_config = shutil.which("pkg-config")
    for name in ("openssl", "libelf"):
        libraries[name] = run_probe(pkg_config, ["--modversion", name]) if pkg_config else {
            "status": "not-checked", "reason": "pkg-config missing",
        }
    usage = shutil.disk_usage(WORKSPACE)
    os_release = platform.freedesktop_os_release() if Path("/etc/os-release").is_file() else {}
    return {
        "checked_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "host": {
            "os": os_release.get("PRETTY_NAME", platform.system()),
            "machine": platform.machine(), "kernel": platform.release(),
            "uid": os.getuid(), "python": platform.python_version(),
            "python_path": os.sys.executable, "home": str(Path.home()),
        },
        "workspace": {
            "path": str(WORKSPACE), "free_bytes": usage.free,
            "total_bytes": usage.total, "free_gib": round(usage.free / 2**30, 2),
        },
        "tools": tools,
        "host_library_metadata": libraries,
        "scope": "Report only; no installs, downloads, builds, device commands, mounts, or drive inspection.",
        "limitations": [
            "Tool presence does not prove a working cross-build or kernel compatibility.",
            "Library metadata does not prove all required development headers are usable.",
            "pmbootstrap and QEMU are located only; their functionality is untested.",
            "No source tree, sysroot, boot image, recovery plan, or device state is validated.",
            "Free space applies only to the workspace filesystem; no external drives are enumerated.",
            "The required toolchain and storage budget depend on the unchosen kernel/build route.",
        ],
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--json", action="store_true", help="print the report as JSON")
    args = parser.parse_args()
    data = report()
    if args.json:
        print(json.dumps(data, indent=2))
        return
    host = data["host"]
    print(f"Host: {host['os']} {host['machine']}, uid={host['uid']}, kernel={host['kernel']}")
    print(f"Python: {host['python']} ({host['python_path']})")
    print(f"Home: {host['home']}")
    print(f"Workspace: {WORKSPACE}")
    print(f"Workspace free space: {data['workspace']['free_gib']} GiB")
    print(f"Checked: {data['checked_at']}")
    for name, item in data["tools"].items():
        paths = item.get("path") or item.get("known_install_path") or "not found"
        print(f"  {name}: {item['status']} | {paths} | {item.get('version', '')}")
        if item.get("known_install_path") and item.get("path") != item["known_install_path"]:
            print(f"    known installation: {item['known_install_path']}")
    for name, item in data["host_library_metadata"].items():
        print(f"  host library metadata {name}: {item['status']} | {item.get('version', '')}")
    print(data["scope"])
    for limitation in data["limitations"]:
        print(f"Note: {limitation}")
    print("Missing tools are informational; successful reporting is not build readiness.")


if __name__ == "__main__":
    main()
