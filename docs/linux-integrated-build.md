# Integrated native ARM64 kernel/initramfs — host only

**Build succeeded. This is not phone-ready, boot-tested, hardware-approved,
an interactive OS, or an Android boot image.** No hardware procedure is provided.

The unmodified kernel at commit
`8e126dbc4044ef2cec3ebe5754ddb05faa554af6` now embeds the custom native
initramfs through `CONFIG_INITRAMFS_SOURCE="initramfs.cpio"` and
`CONFIG_INITRAMFS_COMPRESSION_NONE=y`. The relative archive path resolves inside
the separate `O=build/linux-sm8150/integrated` directory, avoiding an absolute
host path in the configuration. Existing console and initramfs inputs are read
only; no source or other owners' files were changed.

## Observed result

The four-job build exited **0**, with a 900-second compile ceiling and
10-second termination grace. Compile ran **2026-12-15 14:20:52–14:20:59 UTC**
(7 seconds). This is incremental integration timing, not clean-build timing.
Objects were seeded using `cp -a --reflink=auto` into the owned output, never
hardlinked to mutable console objects. Kbuild regenerated the output Makefile,
assembled the custom initramfs, updated embedded configuration, and relinked
`vmlinux`/`Image`; the unchanged flame DTB was already up to date.

| Artifact below `build/linux-sm8150/integrated/` | Bytes | SHA-256 |
| --- | ---: | --- |
| `.config` | 148661 | `06f7ad3ee3279e7e164d3a40c4f3ef3325e50f899db02df35db881fd9e8b6a5e` |
| `arch/arm64/boot/Image` | 17393672 | `eb255612b13452d55c5b74d46d7cfb22b80308e26a4644c6c4262f5aaae0fb72` |
| `arch/arm64/boot/dts/qcom/sm8150-google-flame.dtb` | 109042 | `afa58f38778bb80a0611e45c8714bf2710038cebf18ee79a7ccd26da172d0573` |
| `vmlinux` | 164014000 | `cfab0a9e8882d8d904fe69d0ab094d18d0d7710d5cbbaf0e3ce9bbeb83c40106` |
| `initramfs.cpio` | 2560 | `192e004357a67042d0da82ff1b7e6ca9599c2a2b9d3dda4ede11d5e20175a8c3` |

`vmlinux` is ELF64, little-endian, DYN, AArch64. `/init` is static AArch64
ET_EXEC (1592 bytes), with SHA-256
`3fd1412a18b8d9422e8fb9e128117be30ca6983d5685d5730a33529a6a904055`.
It has no PT_INTERP/PT_DYNAMIC and no writable-executable load segment.

## Host reproduction and checks

```sh
bash scripts/build-linux-integrated.sh
sha256sum -c build/linux-sm8150/integrated/SHA256SUMS
```

Run from the repository root. `JOBS` accepts 1–4 and `BUILD_SECONDS` accepts
1–900; `olddefconfig` has a separate 120-second timeout. The existing Clang/LLD
23.1.5 and local GNU bc are used without installs/downloads. Fixed Kbuild
user/host/timestamp/version match the console build. This is not a hermetic
toolchain or demonstrated clean-kernel reproducibility result.

The script pins the corrected 2560-byte archive and 1592-byte executable hashes,
requires exactly `.`, `init`, `dev`, `dev/console`, and checks the console's
character-device mode `0600`, `rdevmajor=5`, `rdevminor=1` and empty payload.
It validates source pin and cleanliness including untracked files;
checks console configuration/audit and initramfs source/archive/executable
digests against their manifests; validates the archive and static ELF; copies
the archive into its own output; and runs `olddefconfig`. It refuses a
preexisting integrated output without its ownership marker.

`config-audit.json` reuses every console required/forbidden symbol and the
forbidden storage/EFI/UFS-PHY/USB-HCD family regex. It also checks every resolved
symbol against the console baseline, allowing only initramfs source, root UID/GID
and compression-choice changes. The audit passed: **no unrelated config changes**.
UFS/SCSI, MMC, ATA, NVMe, MTD, loop/RAM/NBD, MD/device-mapper, swap/hibernation,
USB storage/UAS, mass-storage/target gadgets and host-controller selections remain
disabled. Generic `BLOCK=y` and `USB=y` remain; `SCSI_MOD` and `USB_ARCH_HAS_HCD`
retain the console audit's documented hidden/capability exceptions, not storage
or host-controller permissions.

`embedded-initramfs-verification.json` records three stronger checks than a
configuration string alone:

1. Kbuild's `usr/initramfs_inc_data` is identical to the pinned custom archive.
2. The extracted `.init.ramfs` section of `usr/initramfs_data.o` is identical.
3. `vmlinux`'s `__initramfs_start` and `__initramfs_size` symbols map to
   file-backed ELF LOAD bytes containing the identical archive. The same bytes
   occur exactly once in the final ARM64 `Image`.

The 11 archive/ELF unit tests passed, including the device-metadata allowlist.
Two fresh native-init compilations to
different filenames **inside the integrated output** produced identical ELF and
CPIO bytes matching the pinned archive. The original `ActualBuildTests` were
not invoked because they create temporary files inside another owner's
`build/initramfs`; equivalent compile/hash checks were performed in our output.
Evidence is `tests.json` and `tests.log`. All recorded console artifact hashes
were checked unchanged. Source remained entirely clean after compilation.

## What the kernel would do with `/init`

The pinned `usr/Makefile:30–36` directly consumes a single `.cpio` file;
`usr/initramfs_data.S:25–35` embeds its bytes and size. Archive entries are only
`.`, executable `init`, directory `dev`, and character device `dev/console`,
with reproducible zero UID/GID/mtime metadata. Once unpacked into rootfs,
`init` is `/init` and the device pathname is `/dev/console`. The archive uses
`c_rdevmajor=5`, `c_rdevminor=1`; `c_devmajor/c_devminor` remain zero. No host
device nodes were created.

In `init/main.c:165`, `ramdisk_execute_command` defaults to `/init`.
`kernel_init_freeable` waits for initramfs population, attempts console setup,
then checks executable access to `/init` (`1696–1710`). If it is accessible,
the ordinary `prepare_namespace()` root-device path is skipped. Later
`kernel_init` calls `run_init_process("/init")` (`1607–1612`), which invokes
`kernel_execve` (`1491–1503`). This is a source-level expected flow, not observed
execution; command-line overrides, unpack/exec failures or earlier driver failure
can change or prevent it. Initcalls and hardware initialization occur before
this userspace handoff.

The native PID 1 prints to inherited descriptors 1/2, reaps unexpected adopted
children and sleeps. It never mounts filesystems, opens devices or launches a
shell. The corrected archive now supplies **`/dev/console` as character device
5:1, mode `0600`**. This fixes the previously missing pathname, not runtime
console behavior: the kernel's open still depends on a working console driver.
`DEVTMPFS=y` does not establish an automatic mount on this early-init path.
Consequently even successful execution does not imply visible text or usable
stdin/stdout. The initramfs owner's corrected inputs were consumed read-only;
this integration did not change their scripts, files or manifest. That manifest's
`integration.previous_*` fields describe the older build, not this refreshed
kernel; the current matching evidence is in `manifests/linux-integrated-build.json`.

## Unresolved physical integration and safety

The gadget-only DWC3 configuration excludes `drd.o`, which normally supplies
the role-switch provider. PM8150b TCPM's unchanged dual-role connector graph
may fail or defer probe without it. Neither embedded `/init` nor
`USB_ROLE_SWITCH=y` resolves this. Legacy `g_serial` may claim the UDC before
configfs ACM; the native init does not configure configfs or `ttyGS0`.
**Physical USB console/enumeration is unresolved and untested.**

Separate USB-role analysis remains pending. No pending role configuration,
source patch or package image was incorporated into this rebuild.

Framebuffer handoff, handset memory placement, charging/thermal behavior,
boot-header/offset compatibility, recovery readiness and an attended return path
remain unverified. Retained charger, regulator, Type-C/PD and clock drivers can
alter hardware state. Storage exclusions are configuration evidence, not a
complete kernel-init/persistent-write audit or guarantee. Residual console-build
surfaces described in `docs/linux-console-build.md` remain unchanged.

No sudo, install, download, firmware, phone, ADB, fastboot, USB-device, drive,
mount, partition, boot or flash operation was performed. The Passport was not
accessed. Host packaging is separate; this script creates no Android boot image.
See `manifests/linux-integrated-build.json` for machine-readable evidence.
