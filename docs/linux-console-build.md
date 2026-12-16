# Experimental ARM64 Linux console build

**Host-only build succeeded; never hardware-approved. No boot or flash procedure.**

Final unchanged script exited **0** with four jobs and a 900-second compile
ceiling. Final incremental make ran **2026-12-15 14:08:42–14:08:50 UTC**
(8 seconds; not clean-build timing). Resolved positive/negative audit passed.
`vmlinux` is ELF64, little-endian, DYN, AArch64; relocatable/KASLR configuration
explains DYN rather than the earlier tiny kernel's EXEC. Tracked source stayed
clean. Console output logical bytes observed: **1,328,218,440**.

| Final artifact relative to `build/linux-sm8150/console/` | Bytes | SHA-256 |
| --- | ---: | --- |
| `.config` | 148229 | `f5c95e7d0f6597a908f7f59c9bfc6c436fa377b1a85d51d8d8d6982271475aaa` |
| `arch/arm64/boot/Image` | 17393672 | `c355654c0184e452e37733973c24d5f36d703dc97fd193b65a72d53ccf48389a` |
| `arch/arm64/boot/dts/qcom/sm8150-google-flame.dtb` | 109042 | `afa58f38778bb80a0611e45c8714bf2710038cebf18ee79a7ccd26da172d0573` |
| `vmlinux` | 164013872 | `b9070a2fc88678d55022a18082a201c25d45868394b4ca807043092a9e9e328e` |

This is a separate, more useful console configuration than the earlier tiny
compiler test. It starts with ARM64 `defconfig` from unmodified Linux source at
`8e126dbc4044ef2cec3ebe5754ddb05faa554af6`, prunes unrelated `ARCH_*`
selections and baseline `m` drivers, then merges
`configs/linux-console-experimental.config` and runs `olddefconfig`.
Baseline modules are disabled before `MODULES=n` to avoid unintentionally
promoting every baseline module into a built-in driver. The overlay explicitly
restores selected QCOM, USB, framebuffer and thermal drivers as built-ins.

## Host reproduction

```sh
bash scripts/build-linux-console.sh
```

`JOBS` is limited to 1–4, `BUILD_SECONDS` to 1–900. Configuration calls each
have a 120-second timeout; the Image/DTB make invocation has the selected
maximum 900-second timeout (with a 10-second forced-termination grace).
The script checks the source pin and clean tracked source, uses existing
system LLVM with `ARCH=arm64 LLVM=1`, adds the already-built genuine local
GNU bc to PATH, and uses the baseline fixed Kbuild identity/timestamp.
There is no source modification, download, firmware, installation or privileged
operation. Outputs are confined to `build/linux-sm8150/console/`.
This is not a hermetic toolchain or reproducibility demonstration.

No external or independently prepared initramfs archive is read or embedded. `BLK_DEV_INITRD=y` and
`INITRAMFS_SOURCE=""` provide support for a separately reviewed initramfs;
the kernel alone has no demonstrated `/init`, shell or root filesystem.
Linux still embeds its own generated default CPIO: `usr/Makefile:24–28`
substitutes `usr/default_cpio_list`, containing only `/dev`, `/dev/console`
(character 5:1), and `/root`. This is not an independently prepared userspace
payload; an empty source string does not mean zero built-in CPIO bytes.

## Actual dependency decisions

- `drivers/usb/typec/tcpm/Kconfig`: `TYPEC_TCPM` depends on `USB`, and
  `TYPEC_QCOM_PMIC` is within that manager's menu. Hence **USB host-side core
  remains compiled**, not a claim that `USB=n`. Host-controller drivers and
  USB storage/UAS are separately disabled and checked in resolved Kconfig.
- `drivers/usb/dwc3/Kconfig`: DWC3 supports a gadget-only choice. QCOM glue
  depends on QCOM/OF and compatible extcon linkage. `USB_DWC3_GADGET=y`
  prevents compiling its host/dual-role mode. `core.c:dwc3_get_dr_mode`
  forces the DTS `otg` request to peripheral for gadget-only configuration.
  This is source behavior, not a verified runtime connection.
- `drivers/usb/gadget/Kconfig`: configfs ACM needs TTY and selects serial/ACM
  functions, not block storage. The legacy `USB_G_SERIAL` similarly selects
  serial, ACM, OBEX and composite infrastructure, with no mass-storage function.
  **Generic `BLOCK=y` is deliberately retained from defconfig**, not because
  this Linux ACM dependency requires it (unlike the audited U-Boot fork).
  It does not by itself establish storage isolation.
- UFS/SCSI, MMC, ATA, NVMe, MTD, block loop/RAM/NBD, device mapper/MD,
  mass-storage/target gadget functions, modules, networking, EFI/ACPI/PCI,
  swap/hibernation and remoteproc are disabled. The script fails before compile
  if required symbols resolve incorrectly, any audited forbidden symbol is
  enabled, or forbidden storage/EFI/UFS-PHY/USB-HCD symbol families reappear.
  Its machine-readable resolved evidence is `console/config-audit.json`.
  One explicit exception is `SCSI_MOD=y`: this hidden symbol defaults to `y`
  with `BLOCK=y` even when `SCSI=n`. `drivers/scsi/Makefile:22` gates the actual
  SCSI core object on `CONFIG_SCSI`, not `CONFIG_SCSI_MOD`. The exception does
  not permit SCSI transports. `USB_ARCH_HAS_HCD=y` is architecture capability,
  not a selected host-controller driver. GPT (`EFI_PARTITION`) is separately
  disabled with `PARTITION_ADVANCED=y`; it is a parser, not EFI runtime.
  Virtio block and block-SG helpers are also explicitly removed. The resolved
  `BLK_DEV_WRITE_MOUNTED=n` is an extra userspace restriction, not a no-write
  guarantee: the option's own help warns about lower-layer/direct-command paths.
- `drivers/gpu/drm/sysfb/Kconfig` allows simpledrm on ARM64 with DRM/MMU,
  without EFI. `DRM_FBDEV_EMULATION`, default fbdev client and framebuffer
  console supply the intended in-kernel terminal path. Native MSM DRM/GPU
  remains disabled to avoid introducing its firmware needs.
- TSENS needs QFPROM NVMEM; PMIC temperature alarm/ADC thermal monitor need
  OF/SPMI/IIO. These dependencies and ADC5 are kept. NVMEM sysfs is disabled,
  but calibration reads via the kernel remain. Thermal drivers are **not**
  removed or claimed to make this safe.

## Runtime and safety blockers

The exact unmodified flame DTB is built, preserving reserved memory and its
board description. It still describes internal storage, modem/remote processors
and other peripherals even though selected driver families are absent. This is
configuration-level negative evidence, not a complete kernel-init/write audit.

Flame's `/chosen/framebuffer@9C400000` specifies 1080×2280, stride 4320,
`a8r8g8b8`, and a 36 MiB reserved region. Its source calls this a bootloader
framebuffer hack. Simpledrm assumes scanout has already been initialized;
address, handoff, display power and memory placement have not been validated
against the actual handset. Native display initialization is not supplied.

Flame uses a high-speed USB2 PHY and QCOM DWC3 wrapper, despite an earlier
super-speed property overridden in its DTS. The inherited `usb_1_hsphy`
compatible is `qcom,sm8150-usb-hs-phy` / `qcom,usb-snps-hs-7nm-phy`,
matched by `phy-qcom-snps-femto-v2.c`; the selected driver is
`PHY_QCOM_USB_SNPS_FEMTO_V2`, not the older QUSB2 driver. Its PM8150b connector remains
dual-role for both data and power and advertises 5 V/3 A and 9 V/2.2 A sink
profiles. Gadget-only DWC3 does **not** prohibit Type-C power-role changes,
PD negotiation, regulator programming or charging hardware state changes.
Battery fuel-gauge, SMB2 charger and VBUS regulator drivers are retained;
their effectiveness on this exact device, board initialization, charging
limits and emergency shutdown behavior are unresolved. Thermal support
retention is not thermal/charging safety proof.

There is a concrete USB integration conflict to resolve before hardware:
`drivers/usb/dwc3/Makefile` only includes `drd.o` with dual-role enabled,
and its `drd.c` registers the DWC3 role-switch provider. Gadget-only mode
instead goes directly through `dwc3_core_init_mode` to gadget initialization.
TCPM obtains the connector's role switch in `tcpm.c:7892` and returns errors
(potentially deferred probe) if the provider cannot be obtained. Thus merely
enabling `USB_ROLE_SWITCH` does **not** prove that PM8150b TCPM can probe in
this gadget-only build. The unchanged dual-role connector graph may prevent
Type-C setup/USB enumeration. Enabling host-controller/dual-role functionality
or editing the device tree is not an authorized fallback here.

`qcom_smbx.c` matches `qcom,pm8150b-charger` and programs battery voltage,
fast-charge/input-current/AICL settings during probe. `qcom_fg.c` matches
`qcom,pm8150b-fg`. These are positive driver matches, not evidence that their
initialization is harmless; retained charging drivers have real write effects
on PMIC hardware even with all internal-storage transports absent.
GCC SM8150 also changes NPU/GPU MISC registers during clock-controller probe;
retaining required QCOM platform clocks must not be described as hardware-inert.

Built-in legacy `g_serial` defaults to CDC ACM (`use_acm=true`,
`use_obex=false`) and registers through `usb_composite_probe` during init.
It may claim the UDC before a configfs gadget does; **do not assume both can
bind simultaneously**. Configfs ACM capability is present, not configured by
this build. USB enumeration, role-switch interaction, console availability,
`ttyGS0` userspace setup and failure/deferred-probe behavior are untested.
`U_SERIAL_CONSOLE` does not prove early console output or an interactive shell.
The DT stdout alias remains board-defined serial; no handset console command
line or hardware access was attempted.

The standalone Image is not an Android boot image. Packaging, boot-header
compatibility, offsets, initramfs behavior, recovery gates, attended return path
and separate approval for exact hardware artifacts remain mandatory. No
phone, ADB, fastboot, USB-device, drive, mount or partition operation was used;
the Passport was not accessed. **Successful compilation is not boot evidence.**

Residual defconfig surfaces remain: `DEVMEM`, firmware-loader interfaces,
autofs, ext4/FAT and pstore core (without RAM/block backends). Their presence
does not imply automount or firmware access occurred, but this is not a
fully minimized or runtime-inert kernel. DWARF debug information also remains:
the baseline debug-info choice overrides a direct `DEBUG_INFO=n` request;
no claim is made that debug information was successfully removed. None of these
are treated as negative requirements that passed the enforced transport audit.

See `manifests/linux-console-build.json` for exact observed build outcome,
artifact sizes and SHA-256 values, and `docs/linux-build-progress.md` for
source/compiler provenance. No baseline packaging patches are applied.

## Build iteration record

The first configuration check stopped before compilation: the initial family
regex incorrectly treated calibration `NVMEM*` as NVMe, and flagged the hidden
`SCSI_MOD` default and GPT parser. The regex, explicit documented exception and
partition configuration were corrected using actual Kconfig/Makefile evidence.
An intermediate configuration compiled both requested targets, but concurrent
edits to its running shell script changed the shell's read position and broke
post-build bookkeeping (`-signal=TERM: command not found`, exit 127). That
intermediate snapshot is not the final candidate. The final run must use the
unchanged final script/overlay, including the actual SM8150 USB PHY and extra
block-driver exclusions; only its successful exit and hashes count as final
artifact evidence.
The next build succeeded with the corrected PHY/block exclusions. Reviewing
its compile inventory then found baseline `USB_DWC2=y`, which includes host
code despite not matching `USB_*HCD`; this was explicitly disabled and added
to the enforced checks. The final incremental rebuild above exited 0. Generic
USB core still compiles `core/hcd.o` as infrastructure for TCPM's required
`USB=y`; this is not a hardware host-controller driver or proof of USB silence.
