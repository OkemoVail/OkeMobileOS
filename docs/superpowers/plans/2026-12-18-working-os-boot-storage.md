# Working OS Boot and Storage Implementation Plan

> **For agentic workers:** Use executing-plans inline, with test-driven-development. No further agents or commits are authorized. Steps use checkbox syntax.

**Goal:** Verify the actual source-built console guest, then establish authenticated non-root/rescue access and persistent file-backed storage without host installations.

**Architecture:** Reuse the explicitly authorized private QEMU read-only by absolute path. Keep the original Alpine runner untouched. New Python tooling in this worktree verifies inputs, creates exclusively owned VM copies, and records separate boot/login/persistence/shutdown evidence; graphical compatibility remains a separate blocked gate.

**Tech Stack:** Python unittest, QEMU 11.1.4 TCG, Linux 6.18.7, Buildroot 2026.11 glibc/systemd, ext2, virtio-blk.

**Spec:** `docs/superpowers/specs/2026-12-18-working-os-design.md`, plus the user's explicit private-QEMU read-only authorization.

## Global Constraints

- Work only in the isolated worktree; original project files and generated initial image are read-only inputs.
- No host install, devices (including KVM), mounts, physical storage, Passport access, host shares, network ports, or UI work.
- Use TCG explicitly for this no-device phase, 1024 MiB guest RAM and 2 virtual CPUs, at most 180 seconds per initial boot. Preserve 6 GiB available RAM and 20 GiB workspace free; total budgets remain 5 GiB downloads/40 GiB apparent workspace/4 jobs/7200 seconds per build.
- No root autologin, passwordless remote login, SSH server or unrestricted sudo. Initial boot observation does not require or establish login. Local credentials must be generated outside versioned files and never logged.
- Do not silently expand the graphical build or claim complete OS acceptance from console evidence.

## Verified Inputs

- QEMU: `/home/okemo/Desktop/Projects/okemOS/vm/prefix/usr/bin/qemu-system-x86_64`, SHA256 `30e4df64e659597827b767a67e6442fbab6f76e20040484027c6917b71f8eb08`.
- Library directory: original `vm/prefix/usr/lib`, replacing inherited LD_LIBRARY_PATH and removing LD_PRELOAD. Host libraries remain dependencies; this is not hermetic.
- Firmware directory: original `vm/prefix/usr/share/qemu`. Explicit `bios-256k.bin`, with `linuxboot_dma.bin` and `kvmvapic.bin` verified against signed packages. Evidence: `build/okemos-x86_64/private-qemu-verification.json`.
- Kernel: `build/okemos-x86_64/images/bzImage`; root: `build/okemos-x86_64/images/rootfs.ext2`. Exact hashes/sizes in `manifests/okemos-console-build.json`.
- Linux config has built-in virtio block/PCI and ext2 support. Attach raw root via virtio, guest `root=/dev/vda ro rootwait console=ttyS0,115200`. Guest device names are not host device access.
- Root login disabled; image reports Buildroot 2026.11, hostname okemos. Do not mislabel it as final branded okemOS.

## Review Focus

1. Tampered kernel/runtime inputs: fail before spawning (Task 1).
2. Symlink/preexisting VM disk: never overwrite a sentinel or initial artifact (Task 1).
3. Kernel text alone/panic/timeout: cannot count as login or boot acceptance (Task 2).
4. Interruptions: exact child cleanup and truthful failure result (Task 2).
5. Persistence/reboot/credentials: a shell marker alone cannot pass these tests (Task 3).

### Task 1: Verified inputs and owned VM copy

**Files:** `scripts/okemos_build/vm.py`, `tests/test_okemos_vm.py`, `scripts/run-okemos-vm.py`.

**Interfaces:** `verify_files(records: list[dict]) -> None`; `copy_disk(source: Path, output: Path) -> Path`; `vm_command(qemu: Path, firmware: Path, kernel: Path, disk: Path) -> list[str]`.

- [ ] Write tests for digest mismatch, exclusive disk creation, symlink sentinel preservation, initial source unchanged, and command containing TCG/no networking/no monitor/no display/raw owned virtio disk.
- [ ] Run `python3 -m unittest discover -s tests -p test_okemos_vm.py -v`; observe RED.
- [ ] Implement digest checks and no-follow/exclusive output writes under `build/okemos-vm`, ownership marker `working-os-foundation`; reject source links/non-regular files.
- [ ] Run the same tests; require GREEN. CLI uses fixed known input paths, not arbitrary QEMU argument passthrough.

### Task 2: Bounded serial boot observation

**Interfaces:** `boot_observed(transcript: bytes) -> bool`; `run_probe(workspace: Path, seconds: int = 180) -> dict`. Produces raw serial log/result in a fresh owned VM run directory. This first probe only observes the boot path, not credentials or shutdown acceptance.

- [ ] Tests: kernel banner alone false; Linux6.18.7 + systemd boot + okemos login prompt true; panic false; fixture process exits/timeouts truthfully and cleanup leaves no child.
- [ ] Implement subprocess pipes/selector, no stdin commands, no shell; TCG, private firmware and libraries, `-nodefaults -nic none -monitor none -display none`, explicit raw copy. Stop only exact spawned child with TERM/KILL and wait. Sample resources during the run.
- [ ] Run unit tests, then `python3 scripts/run-okemos-vm.py --seconds 180`. Read actual serial evidence. Record boot observation separately from login/clean shutdown. Rehash initial artifacts afterward.

### Task 3: Authenticated accounts and persistent data (subsequent image)

**Files:** new board overlay/users table and console acceptance service under `configs/buildroot/board/okemos-vm/`; extend VM tests/runner after Task 2 confirms actual boot.

- [ ] Preserve initial image outside the active Buildroot image output before regeneration. Generate local non-root `okemo` and serial-only root rescue credentials in owned mode0600 files, with salted password hashes; no plaintext in source/logs. Keep the default defconfig root locked; a post-fakeroot hook applies explicit authenticated serial-only rescue credentials to a later development image. Keep network absent and root remote login disabled. No autologin shortcut.
- [ ] Write failing configuration tests asserting nonzero user UID, locked default root, authenticated rescue and no SSH/unrestricted sudo.
- [ ] Create a separate owned raw data filesystem using Buildroot host image tools, never host mounts; mount only in the guest at `/data`, immutable system root and explicit writable runtime paths. Test destination exclusivity before writing.
- [ ] Rebuild within current budget and update artifact hashes/legal inventory. Test serial authenticated non-root login (`id -u` nonzero), denied wrong credential, rescue access with GUI absent, real uname/os-release/PID1, and read-only root.
- [x] Write a random nonce as non-root to data, reboot, read same nonce in a second authenticated session. Require successful guest poweroff and QEMU exit0, not host termination. Negative missing-disk/timeout tests cannot pass. Actual reboot evidence: `build/okemos-vm/console-hyuyddzo/result.json`, two distinct boot IDs and authentication cycles.
- [ ] Credentials remain local, never included in transcript; redact password input and never echo it. Do not mark these checks passed before real execution.

## Verification and Handoff

- [ ] Run focused and full suites; report the two existing missing generated ARM/initramfs artifact errors by name rather than suppressing them.
- [ ] Record boot/login/persistence/shutdown separately and update resource snapshots.
- [ ] Maintain legal-info warnings: Buildroot source absent from bundle (archive retained separately), missing Linux license hashes; no release-compliance assertion.
- [ ] Graphical session/browser/compositor locking, updates/two slots, and Pixel remain follow-on gates; this plan is console boot/storage only.

## Self-review / Ruling

The earlier foundation plan gated a boot plan on graphical selections. User now explicitly authorizes independent console verification using existing private QEMU: proceed with console-only boot/storage while keeping every graphical check not-run. TCG is intentional because KVM requires host-device access prohibited in this phase. No new downloads needed. Continue inline as explicitly requested; do not pause for a redundant execution-method selection.
