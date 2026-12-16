# Pixel 4 RAM-boot safety audit

Status: **design audit only; no approved or built boot artifact**.
Date: 2026-12-15.

## Follow-up configuration audit

The pinned full U-Boot source has now been retrieved and host Kconfig generation
tested. See [configuration review](uboot-configuration-review.md) and
`configs/uboot-console-experimental.config`. The resolved configuration disables
the audited storage transports, fastboot, DFU, EFI/capsules, networking,
autoboot, preboot, bootstd and persistent environment saving. Its SHA-256 is
`aadcf7086f2d5cbeb4fb28d49b6d22005f22a844cabf91ecf739d5246b333aad`.

This is configuration-level evidence only, not a target binary or hardware
safety proof. USB ACM requires block infrastructure in this fork; ACM connection
waiting may hang indefinitely, and thermal/watchdog protection is not established.
Board initialization still changes hardware state. The final binary, command
tables, console fallback, effective memory placement and attended recovery path
remain gates before any temporary boot. The stock header has since been measured
offline in [stock boot header](stock-boot-header.md); compatibility is not proven.

## Inspected baseline

The following files were directly retrieved from Andrew Gigena's U-Boot fork
at commit `0c42ac323aea8368b0624e405ded403351022df2`:

- `board/qualcomm/qcom-phone.env`
- `board/qualcomm/qcom-phone.config`
- `board/qualcomm/sm8150-google-flame.config`

Source API base: <https://gitlab.com/api/v4/projects/71978714/repository/files/>.
This verifies these files' contents, not the safety of the whole tree or
successful boot on our handset.

## Concrete hazards

| Source behavior | Why it blocks the first test |
| --- | --- |
| `preboot=scsi scan; usb start` | Discovers UFS/SCSI and USB host storage before an operator can intervene. |
| `bootdelay=0`, `bootcmd=bootefi bootmgr` | Automatically launches an EFI program whose behavior has not been audited. |
| Menu entry `ums 0 scsi 0` | Exports internal storage through USB mass storage. |
| `CONFIG_FASTBOOT_FLASH=y` | Enables a persistent-write interface. Backend limitations are not a safety guarantee. |
| `CONFIG_FASTBOOT_OEM_RUN=y` | Exposes command execution through the temporary bootloader. |
| `CONFIG_CMD_EXT4=y`, host USB and USB keyboard enabled | Adds unnecessary storage-related surfaces to a console-only first test. |
| EFI capsule-on-disk and runtime capsule update options | Adds firmware-update paths unrelated to first light. |

Loading this program with a temporary RAM download does **not** make its
subsequent behavior read-only. Do not use this baseline unmodified.

## Proposed first-light constraints

The first artifact should be a minimal U-Boot console probe, not a persistent
installer and not yet a complete Linux distribution:

1. No preboot storage scan, EFI boot manager, automatic script loading, network
   boot, or automatic kernel launch.
2. No mass-storage export, fastboot flashing/erasing, OEM command execution,
   capsule update, persistent environment saving, or filesystem write commands.
3. Remove UFS/SCSI/MMC/USB-host storage access where the actual dependency graph
   permits; merely removing menu entries is insufficient.
4. Keep only the flame-specific platform support needed for RAM, framebuffer,
   buttons, an audited USB-device console, and reset. Preserve required reserved
   memory and power/thermal behavior rather than replacing the board description
   with a generic SM8150 device tree.
5. Use a deliberately non-autobooting environment. Demonstrate how the console
   starts without invoking host USB discovery or an EFI program.
6. No unreviewed external payloads or proprietary firmware in this first probe.

These are requirements, **not tested Kconfig settings**. Exact symbols must be
checked against the pinned tree; transitive dependencies can re-enable features.
No configuration fragment is supplied until that check is complete.

## Evidence required before an attended hardware test

- Complete source checkout pinned to a verified commit and its applicable license.
- Review of board initialization, relocation, USB gadget setup, default environment,
  command registration, storage drivers, EFI paths, and configuration dependencies.
- Reproducible build command/tool versions; final `.config`, environment, binary
  digest, and enabled-command inventory saved with the artifact.
- Negative evidence that forbidden commands and storage initialization cannot be
  reached, not simply a claim that the operator will avoid them.
- Parsed Android boot-image header and memory-placement comparison with a verified
  stock **flame** image. Do not guess packaging values from another Pixel.
- Verified stock recovery files available locally with official published hashes.
- Reconfirmed handset identity, slot state, and an attended manual exit procedure.
- Separate approval for the exact temporary-boot artifact. Failure must stop the
  experiment, not trigger a fallback to flashing, DTBO erasure, or slot changes.

## Later Linux probe

Only after the console probe and return path are demonstrated, prepare a separate
minimal Linux/initramfs probe. It must exclude internal-storage mounts, automount,
swap, boot-control changes, EFI updates, modem services, and firmware loaders that
read persistent partitions. Audit kernel initialization too: a read-only rootfs is
not proof that the rest of the system cannot write storage.

QEMU can validate generic ARM64 userspace and selected code paths; it cannot prove
Pixel 4 ABL acceptance, physical memory placement, USB behavior, or storage isolation.

## Current stop conditions

No U-Boot checkout has been built or fully audited. No stock image header has been
inspected. No recovery artifact has been verified locally. Therefore **no hardware
boot command or flash command is provided or authorized by this document**.
