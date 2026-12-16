#!/usr/bin/env python3
"""Bounded live Linux boot. No host devices, shares, bridges or public ports."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import selectors
import subprocess
import sys
import time

BASE = Path(__file__).resolve().parent
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--seconds", type=int, default=90)
parser.add_argument("--tcg", action="store_true", help="Do not attempt KVM")
parser.add_argument("--interactive", action="store_true", help="Serial terminal, still time bounded")
args = parser.parse_args()
if not 10 <= args.seconds <= 3600:
    parser.error("--seconds must be between 10 and 3600")
qemu = BASE / "prefix/usr/bin/qemu-system-x86_64"
iso = BASE / "downloads/alpine-virt-3.23.8-x86_64.iso"
for path in [qemu, iso, BASE / "boot/boot/vmlinuz-virt", BASE / "boot/boot/initramfs-virt"]:
    if not path.is_file():
        parser.error(f"Missing {path}; first run python3 vm/prepare-local.py")
for relative, expected in json.loads((BASE / "runtime-sha256.json").read_text()).items():
    if hashlib.sha256((BASE / relative).read_bytes()).hexdigest() != expected:
        parser.error(f"Runtime artifact hash mismatch: {relative}")
cmd = [str(qemu), "-L", str(BASE / "prefix/usr/share/qemu"),
       "-machine", "pc,accel=" + ("tcg" if args.tcg else "kvm:tcg"),
       "-m", "1024", "-smp", "2", "-nodefaults", "-no-reboot",
       "-display", "none", "-monitor", "none", "-serial", "stdio",
       "-kernel", str(BASE / "boot/boot/vmlinuz-virt"),
       "-initrd", str(BASE / "boot/boot/initramfs-virt"),
       "-append", "console=ttyS0,115200 alpine_dev=cdrom modules=loop,squashfs,sd-mod,usb-storage quiet",
       "-drive", f"file={iso},media=cdrom,readonly=on,format=raw",
       "-netdev", "user,id=net0", "-device", "virtio-net-pci,netdev=net0,romfile="]
logs = BASE / "logs"
logs.mkdir(exist_ok=True)
logfile = logs / ("interactive.log" if args.interactive else "smoke.log")
started = time.monotonic()
verified = False
try:
    with logfile.open("wb") as log:
        child = subprocess.Popen(cmd, stdin=None if args.interactive else subprocess.PIPE,
                                 stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        (logs / "last-pid.txt").write_text(str(child.pid) + "\n")
        selector = selectors.DefaultSelector()
        selector.register(child.stdout, selectors.EVENT_READ)
        transcript = b""
        logged_in = False
        commands_sent = False
        try:
            while time.monotonic() - started < args.seconds and child.poll() is None:
                for key, _ in selector.select(timeout=0.5):
                    data = os.read(key.fileobj.fileno(), 65536)
                    if not data:
                        continue
                    log.write(data)
                    log.flush()
                    sys.stdout.buffer.write(data)
                    sys.stdout.buffer.flush()
                    transcript += data
                    if not args.interactive and not logged_in and not commands_sent and b"login:" in transcript:
                        child.stdin.write(b"root\n")
                        child.stdin.flush()
                        logged_in = True
                    if not args.interactive and logged_in and b"localhost:~#" in transcript:
                        child.stdin.write(b"uname -a; cat /etc/alpine-release; echo OKEMOS_VM_LINUX_LOGIN_VERIFIED; poweroff\n")
                        child.stdin.flush()
                        logged_in = False
                        commands_sent = True
                    if b"\r\nOKEMOS_VM_LINUX_LOGIN_VERIFIED\r\n" in transcript:
                        verified = True
        finally:
            # Stop only the exact child spawned here; never a process-name kill.
            if child.poll() is None:
                child.terminate()
                try:
                    child.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    child.kill()
                    child.wait(timeout=5)
            selector.close()
except KeyboardInterrupt:
    print("\nStopped development VM.", file=sys.stderr)
    sys.exit(130)
print(f"\nSerial log: {logfile}")
if not args.interactive:
    print("Linux guest login verified." if verified else "Guest login not verified within timeout.")
    sys.exit(0 if verified else 1)
