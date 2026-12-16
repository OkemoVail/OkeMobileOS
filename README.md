# okemOS — Pixel 4 native Linux preparation

The objective is **native Linux replacing Android on the Google Pixel 4 (`flame`)**, not an Android app or a Linux environment hosted inside Android. This workspace currently contains a safe local preparation scaffold, not an operating system image.

## Current status

- The phone was previously reported verified as unlocked, device `flame`, active slot `a`. This scaffold does not recheck or access it.
- The SM8150 Linux source and Pixel 4 U-Boot baseline are pinned in `manifests/sources.json`. Native ARM64 Linux compilation and a console-only bootloader configuration audit are underway. The final boot strategy is not validated.
- A genuine ARM64 Linux kernel and Pixel 4 DTB have been compiled from the pinned source with Clang/LLD 23.1.5. This minimal `tinyconfig` + `ARCH_QCOM` build validates the source/toolchain only: it is not a functional phone kernel or an approved boot image. No native Linux phone boot has been demonstrated.
- Official Android platform-tools 37.0.4 were previously installed in `~/.local/share/okemos-android-tools/platform-tools`; the host checker only locates these files and never runs them.
- An official Android 11 factory bundle matching the prior phone build is locally checksum-verified **only as a recovery fallback**, not the intended OS. Its stock boot header has been measured offline; see `docs/stock-boot-header.md`.

## Safe local checks

```sh
make help
make check
# Equivalent without make; JSON is optional:
python3 scripts/check-host.py
python3 scripts/check-host.py --json
```

The checker reports host identity, allowlisted local tool versions, host library metadata, executable paths, and free space on the workspace filesystem. Missing prerequisites are informational, so an exit status of zero means the **report ran**, not that a build is ready. It performs no installations, downloads, builds, privilege escalation, device-tool invocation, partition inspection, mounts, or external-drive enumeration. pmbootstrap and QEMU are located but not executed or initialized.

Only `help` and `check` Makefile targets exist. There is deliberately no placeholder build, boot, or flashing target. Parser tests run with `python3 -m unittest discover -s tests -v`.

## Gates before proceeding

1. **Choose and validate the software route:** review kernel/device-source research, exact `flame` compatibility, maintained source revisions, configuration, firmware licensing/availability, and realistic peripheral limitations. Agree on a build route and reproducible toolchain before installing dependencies or downloading substantial source trees.
2. **Approve local setup separately:** resolve missing prerequisites, permission requirements, and storage budget. The host requires a sudo password; this scaffold never asks for it or attempts sudo. Kernel and pmbootstrap requirements depend on the chosen route.
3. **Establish recovery independently:** obtain and validate phone-specific recovery material and original boot images as appropriate; document the partition/slot layout and how to return to a working state. A backup drive's existence is not proof of a usable phone recovery plan, Windows recovery media, or BitLocker keys.
4. **Agree on the boot/image strategy:** verify image formats, boot-chain constraints, firmware dependencies, and any proposed nonpersistent test method. Do not assume that an unlocked bootloader implies a generic Linux image can boot.
5. **Require explicit approval for hardware operations:** before any later boot, write, flash, erase, repartition, or slot change, identify the exact phone and intended operation, risks, rollback, and expected artifacts. No such operation is authorized by this scaffold.

### Protected Passport drive

The connected WD My Passport contains user-reported backups and is **not** an OS-install, staging, or USB-flash target. Do not erase, repartition, format, repair, trim, delete, overwrite, or mount it as part of this preparation. Do not guess its Linux device path. Any future read-only access requires reconfirming the exact Linux model, serial, capacity, and by-id identity; any write requires separate explicit approval. Previously reported Windows identity: WD My Passport 2626, serial `WX32DC2R9XZK`, capacity `5,000,947,302,400` bytes. These facts are not a Linux identity check.

## Documentation

- [Host readiness and actual blockers](docs/host-readiness.md)
- [Pixel 4 bring-up research](docs/pixel4-bringup-research.md) — maintained separately; if not yet present, research is pending.
- [Source provenance](docs/source-provenance.md)
- [Recovery acquisition](docs/recovery-acquisition.md)
- [Measured stock boot header](docs/stock-boot-header.md)
- [RAM boot safety requirements](docs/ram-boot-safety-audit.md)
- [Experimental U-Boot configuration review](docs/uboot-configuration-review.md)
- [Linux compilation results and limitations](docs/linux-build-progress.md)
