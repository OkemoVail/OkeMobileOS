# Native Linux development VM

## Verified milestone

A real **x86_64 Alpine Linux 3.23.8 guest** boots in privately extracted
**QEMU 11.1.4**, reaches a serial root login, executes `uname -a` and
`cat /etc/alpine-release`, then powers down. Both KVM-first and forced TCG
runs passed. This is a Linux development target separate from the Pixel 4
ARM64 target, not a Pixel hardware emulator or the existing project kernel.

Evidence is in `vm/logs/kvm-output.txt` and `vm/logs/tcg-smoke.log`:

```text
Linux localhost 6.18.60-0-virt #1-Alpine SMP PREEMPT_DYNAMIC 2026-11-01 07:52:36 x86_64 Linux
3.23.8
OKEMOS_VM_LINUX_LOGIN_VERIFIED
reboot: Power down
```

**Guest GUI / Qt/QML has not been installed or verified.** Host Arch Linux
has `qt6-base` and `qt6-declarative` 6.12.1 and `/usr/bin/qml6`; those host
packages are not guest packages (Alpine uses musl rather than glibc).

## Run

From the repository root:

```sh
# Only needed to prepare/recheck the local artifacts:
python3 vm/prepare-local.py

# Automated login/check/shutdown, at most 90 seconds:
scripts/run-dev-vm.sh

# Explicit CPU emulation fallback, no /dev/kvm requirement:
scripts/run-dev-vm.sh --tcg --seconds 120

# Bounded serial session; log in as root, no password:
scripts/run-dev-vm.sh --interactive --seconds 1800
```

The smoke command returns zero only after seeing the guest's standalone
verification marker. Logs are saved in `vm/logs/`; each ordinary smoke run
overwrites `smoke.log`. Interactive sessions also stop at the selected
timeout (maximum 3600 seconds). Ctrl-C stops the exact spawned process.
Cleanup uses its child PID, with TERM then KILL if required, and waits for it;
it does not kill processes by name. The current guest is live/RAM-backed:
changes vanish on shutdown. There is no persistent disk image yet.

## Provenance and local tools

`vm/prepare-local.py` uses **read-only** `pacman -Sp` to resolve official
Arch mirror package URLs, downloads archives/signatures, checks every
archive with `gpgv` against a dearmored copy of the host's official Arch
keyring, and extracts with `bsdtar` into `vm/prefix/`. It never installs
packages or executes package hooks. All package URLs, SHA256 values and
verification results are recorded in `vm/provenance.json`; detailed signer
outputs are beside the downloads. Resolution follows the host's current
package database, so preparing on a later host may resolve different QEMU
packages; existing provenance records the artifacts actually used here.

The Alpine ISO comes from the official versioned v3.23 release directory.
Its SHA256 matches the published checksum and its detached signature is
valid against Natanael Copa's key downloaded from the official Alpine site.
The expected fingerprint is checked against the value published at
`https://www.alpinelinux.org/downloads/`:

```text
0482 D840 22F5 2DF1 C4E7 CD43 293A CD09 07D9 495A
```

ISO SHA256:

```text
5e0879304cfbc433bcafd007f5ef88f6c717020bf739a7636b5d5598fd1b4671
```

The kernel/initramfs are extracted from that verified ISO without mounting
it. `vm/runtime-sha256.json` is checked before every boot for the ISO,
extracted kernel/initramfs, and QEMU executable. These local checks detect
accidental changes, not a hostile rewrite of the checks and artifacts.
QEMU's shared dependencies use the private prefix followed by normal host
libraries; it is a user-local tool, not a fully hermetic distribution.

Measured footprint was about 228 MiB, with about 89 MiB of downloads,
well below the 4 GiB download / 12 GiB workspace limits. Prepare currently
requires Arch `pacman`, `bsdtar`, `gpg`, `gpgv`, Python 3 and HTTPS access.

## Safety boundaries

- No sudo, host installation, chroot, host mount, loop device, formatting,
  phone operation, removable-drive access or physical storage passthrough.
- Only a read-only ISO file under `vm/` is attached. QEMU `-nodefaults`
  removes unrequested default devices. Firmware is explicitly private.
- Networking is QEMU user-mode NAT only. No host forwarding, listener,
  bridge, tap, 9p host share or publicly bound port is configured.
- The runner uses 1 GiB guest RAM and two virtual CPUs. KVM is attempted
  with TCG fallback; `--tcg` forces the verified unprivileged fallback.
- Guest logs may mention guest mounts/loop devices. Those occur **inside
  QEMU**, not as host operations.

## Next milestone: deliver QML assets safely

Do not point the VM at the whole host workspace or external drives. Stage
only the UI assets in a new archive under `vm/`:

```sh
# Once ui/ exists and its owner has prepared the QML assets:
tar -C ui -czf vm/ui-assets.tar.gz .
```

A follow-up runner can attach a separately generated **read-only data ISO**
containing this archive, using a user-local ISO creation tool; extract into
the guest RAM filesystem at `/opt/okemos/ui`. This transport is a design
for the next milestone, **not implemented in this runner**. No shared host
folder, physical media, host rootfs chroot or public SSH port is needed.

Inside the guest, configure DHCP/repositories for the pinned Alpine branch
and obtain Alpine's Qt6/QML runtime plus a guest display stack (for example
Xorg with software rendering or a compatible Wayland compositor). Add a
virtual GPU and an explicitly selected local QEMU GUI backend only after
its private display modules/dependencies are available. Test the UI first
with Qt's offscreen/software backend, then verify an actual displayed
window. Do not report either the current serial login or a host QML run as
guest GUI success. A persistent file-backed qcow2 disk under `vm/` may be
added later without host mounts or storage passthrough.
