# Windows VM readiness — 2026-12-18

## Observed on this host
- WSL executable exists but reports Windows Subsystem for Linux is not installed.
- `qemu-system-x86_64` is not on PATH.
- No bzImage, rootfs.ext2/rootfs.ext4, or qcow2 guest artifact found in this checkout.
- C: has approximately 16.4 GiB free; this is below the previous source-build workspace allowance of 40 GiB, before provisioning a Linux distribution.
- Prior-machine private QEMU binaries and guest build artifacts are intentionally not in Git; `docs/machine-handoff.md` explicitly warns against treating them as present.

## Recommended next gate
Use a Linux build host with sufficient free storage, or provision WSL2 only after obtaining approval and ensuring enough space on an explicitly approved internal location. Do not install into or use the WD My Passport backup drive. Windows QEMU alone would not provide the Linux Buildroot build environment or recover missing source-built guest artifacts.

## Boot acceptance
1. Build source guest artifacts through repository Buildroot tooling with a bounded storage allowance.
2. Verify inputs and boot isolated file-backed guest using repository VM runner.
3. Capture kernel boot, serial login, authenticated commands, and clean guest shutdown evidence.
4. Refresh guest UI from current verified sources; test graphical boot separately.

No installation or guest boot was performed on this host during this readiness check.
