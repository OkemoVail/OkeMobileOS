# Pixel 4 U-Boot configuration review

Date: 2026-12-15. **EXPERIMENTAL, host-only; no built or approved boot artifact.**
This supplements `docs/ram-boot-safety-audit.md`, not its hardware stop conditions.
No phone, USB device, external drive, mount, privileged operation, firmware
download, boot, or flash operation was performed. All paths and line references
below are relative to `sources/u-boot-audit/` unless explicitly stated otherwise.

## Source and host evidence

- Repository: <https://gitlab.com/andrewgigena/u-boot.git>.
- Exact detached HEAD: `0c42ac323aea8368b0624e405ded403351022df2`.
- Ordinary Git fetch of that object with `--depth=1 --no-tags`; no history or
  partial-clone filter. The checkout plus Git files occupied 306,482,338 logical
  bytes immediately after retrieval, below the requested 3 GiB allowance.
  A 3 GiB per-file process limit guarded retrieval, followed by a total-size
  check; this was not a filesystem-wide quota. Host configuration adds only small
  generated files. No unrelated checkout was changed.
- Git identity establishes content provenance, not publisher-signature trust.
- `Licenses/README:1-16` describes GPLv2 and file-specific exceptions; retained
  `Licenses/gpl-2.0.txt` and individual SPDX notices apply. This is not a complete
  redistribution/license clearing report.
- Available host tools: GNU Make 4.4.1, GCC 16.2.1 (20260810), Bison 3.8.2,
  Flex 2.7.15, Clang. `aarch64-linux-gnu-gcc` is absent. Host Kconfig programs
  compiled successfully; no target compiler/build was needed or attempted.
- Resolved in `audit-build/.config`; `baseline.log`, `merge.log`,
  `olddefconfig.log`, and `fragment-check.txt` preserve host configuration evidence.
  Configuration SHA-256:
  `aadcf7086f2d5cbeb4fb28d49b6d22005f22a844cabf91ecf739d5246b333aad`.
- `audit-check.py` verifies exact HEAD, every fragment symbol's definition,
  exact resolution of requested settings, selected negative gates, the ACM
  environment, and the enabled `CMD_*` inventory. All requested symbols are
  defined and all requested values resolve without disagreement.
  This checks symbol names and resolved values, not every runtime call path.

## Baseline hazards: more than menu commands

| Area | Concrete source evidence and consequence |
| --- | --- |
| Automatic boot | `board/qualcomm/qcom-phone.env:1-12,21-47` sets zero boot delay, one-second retry, storage preboot, EFI boot manager, writable UMS export, fastboot, and button-triggered menu commands. `common/main.c:23-38,51-82` executes preboot, optional early capsules, button commands, autoboot, and optional bootstd program before CLI. |
| Pre-console MMC | `common/board_r.c:413-418,717-726,743-748` calls `mmc_initialize()` when `MMC=y`, before environment and console initialization. Removing `CMD_MMC` does not remove this. `drivers/mmc/Kconfig:3-18` defaults MMC on ARM, selects BLK/DM_MMC, and defaults MMC_WRITE on. |
| UFS/SCSI probe | `drivers/ufs/Kconfig:3-6,29-34` makes UFS depend on SCSI and QCOM_UFS depend on UFS/ARCH_SNAPDRAGON. SCSI selects BLK (`drivers/scsi/Kconfig:1-10`). `drivers/ufs/ufs-qcom.c:625-668` binds a SCSI child and calls `ufshcd_probe`; its device-reset callback toggles the reset GPIO (`:605-622`). `drivers/ufs/ufs.c:1928-2000,2046-2078` initializes the controller, supplies the SCSI execution interface, and permits explicit UFS probing. |
| Raw storage writes | `drivers/scsi/scsi.c:126,257-260,708-709` constructs WRITE10 and registers write/erase callbacks. This is a transport capability independent of the interactive SCSI command. UFS controller register writes include `drivers/ufs/ufs.c:192-197,524-546,862-871`; probing is not passive observation even before logical media writes. |
| Host USB | Baseline `configs/qcom_defconfig:131-140` enables USB, xHCI, download and mass-storage gadget, and UFS. `drivers/usb/host/Kconfig:23-26` has xHCI select USB_HOST; `drivers/usb/Kconfig:93-109` includes storage and keyboard under host support. Removing `CMD_USB` alone is insufficient. |
| UMS export | `cmd/usb_mass_storage.c:31-37,105` registers a sector-write callback calling `blk_dwrite`. `drivers/usb/gadget/f_mass_storage.c:940,1990-2000` handles host write requests. The phone environment offers this interface in `:34`, but deleting that entry alone leaves the implementation available. |
| Fastboot flash/erase | `drivers/fastboot/Kconfig:20-25,91-99,110-120` selects FASTBOOT/download gadget and supports MMC/NAND flashing, not a UFS backend here. `drivers/fastboot/fb_command.c:61-67,340-363` dispatches flash/erase; `fb_mmc.c:139-144,407-430` calls block write/erase and writes image sectors. Lack of the right backend on one handset is not an isolation guarantee. |
| Fastboot execution | `drivers/fastboot/fb_command.c:109-127` exposes OEM run, OEM console, OEM board and UUU commands under distinct gates. `:381,391` calls `run_command`; `:541-549` injects input into the console, so OEM console is not merely output retrieval. `:561-575` permits a weak board hook override. `fb_common.c:143-167` runs an environment boot command or bootm and can reset. The experimental configuration removes all fastboot transports and core, not just flash. |
| Persistent environment | Baseline resolves ENV_IS_NOWHERE already, but also enables CMD_SAVEENV/SAVEENV and broad EFI functionality. `env/Kconfig:71-87` selects nowhere only if no persistent backend is configured. `env/nowhere.c:22-49` loads defaults and registers no save callback. ENV_IS_NOWHERE does not prevent EFI variable files or other storage writes. |
| Capsules at board late init | `arch/arm/mach-snapdragon/board.c:490-522` unconditionally calls `qcom_configure_capsule_updates`. The real implementation, `capsule_update.c:102-152`, scans SCSI, probes all block devices, inspects partitions and constructs a DFU target. Its comments and `uefi_a` choice are rb3gen2-oriented (`:22-34,108`), not a validated Pixel updater. It is still an automatic storage-access path on a capsule-enabled Pixel build. |
| EFI persistent paths | `lib/efi_loader/Kconfig:242-277,313-319` selects capsule infrastructure and DFU writes. `lib/efi_loader/efi_firmware.c:783` invokes `dfu_write_by_alt`; `efi_setup.c:370` launches capsules. `efi_disk.c:136` writes blocks; `efi_file.c:159,400,689` writes/unlinks files; `efi_var_file.c:60-84` writes the nonvolatile variable file. Disabling filesystem menu commands does not remove EFI APIs. |

## Dependency-aware experimental fragment

The owned fragment is `configs/uboot-console-experimental.config`. It is an
overlay, **not a standalone defconfig**. Apply it last after `qcom_defconfig`
and `board/qualcomm/sm8150-google-flame.config`, never append the original phone
configuration after it. The associated owned `audit-console.env` replaces the
phone environment with only console stream assignments. Existing upstream source
files remain unmodified.

### Actual resolved gates

| Resolved state | Meaning and limit |
| --- | --- |
| `MMC=n`, `SCSI=n`, `UFS=n`, `QCOM_UFS=n`, `PHY_QCOM_QMP_UFS=n` | Removes audited internal-storage transports, not merely commands. `drivers/ufs/Makefile:6-8` excludes UFS and Qualcomm UFS objects. The generic MMC init call is compiled out. |
| `USB=y`, `BLK=y` | **Required compromise.** In this pinned tree the final `endif` at `drivers/usb/Kconfig:189` encloses gadget support within `if USB` (`:35,187-189`), despite the generic gadget comment saying it does not depend on host USB. USB selects BLK (`:1-3`). Attempting USB=n causes ACM/DWC3 to resolve off; attempting BLK=n cannot defeat USB's select. This is a no-audited-storage-transport proposal, not an all-block-code-absent proof. |
| `USB_HOST=n`, `USB_STORAGE=n`, xHCI off | Host support and storage enumeration disabled while DWC3 peripheral/ACM remains. `dwc3-generic.c:519-528` binds peripheral for OTG/peripheral when DM_USB_GADGET is present, and only binds host when USB_HOST is enabled. |
| `FASTBOOT=n`, `DFU=n`, mass-storage function off | Removes audited USB and network download/update interfaces, including OEM execution and input injection. ACM still uses USB_GADGET_DOWNLOAD for composite registration; that symbol alone does not mean fastboot/DFU/UMS is enabled. |
| `EFI_LOADER=n`, `EFI_HAVE_CAPSULE_SUPPORT=n` | EFI APIs removed, Qualcomm capsule object excluded by `arch/arm/mach-snapdragon/Makefile:6`, and the late-init call becomes a no-op via `qcom-priv.h:6-10`. Removing only raw-capsule or menu options would not establish this. |
| `ENV_IS_NOWHERE=y`, all ENV_IS_IN_* off, `SAVEENV=n` | Volatile defaults; interactive persistent-environment saving disabled. The environment file contains no preboot, bootcmd, scripts, menu, retry, storage targets, or button commands. |
| `AUTOBOOT=n`, `USE_BOOTCOMMAND=n`, `USE_PREBOOT=n`, `BOOTSTD=n`, retries/button commands off | `include/autoboot.h:51-83` substitutes no-op autoboot functions; main reaches CLI without the original automatic boot paths. No bootdelay value is claimed effective when AUTOBOOT is absent. |
| `NO_NET=y`, `NET=n` | Networking is a mandatory Kconfig choice (`Kconfig:753-781`): explicitly choosing NO_NET is necessary; merely setting NET=n initially resolved back to NET=y. No network boot/download interface is retained. |

Enabled `CMD_*` booleans after resolution are exactly:
`CMD_BDI`, `CMD_CLS`, `CMD_CONSOLE`, `CMD_ECHO`, `CMD_PAUSE`, `CMD_SLEEP`,
`CMD_VIDCONSOLE`. Commands for raw memory modification, arbitrary image execution,
driver binding/probing, storage, filesystem access, network and power manipulation
are removed. Core commands registered outside `CMD_*` gates are not represented by
this list: a binary command table/disassembly audit is still required. Retaining
CLI/environment handling is not a security boundary against arbitrary code or
malicious input. Platform reset support remains selected by ARCH_SNAPDRAGON;
there is no `CMD_RESET` symbol in this tree to pretend to disable.

### How the proposed console starts (source reasoning, not tested)

`common/board_r.c:743-748` adds stdio devices then initializes the console.
`common/stdio.c:358-362` registers the ACM stdio device with
`drv_usbacm_init()`. `f_acm.c:667-682` calls it `usbacm` and supplies a start
callback. Environment-based console initialization calls iomux
(`common/console.c:1104-1120`); `common/iomux.c:94-115` assigns each device.
`f_acm.c:623-656` obtains UDC index 0 and registers `usb_serial_acm`, rather
than running the USB host command or EFI program.

**Console blocker:** ACM start waits in `while (!acm_connected())`, scheduling
until connected or Ctrl-C (`f_acm.c:649-654`). This has no time bound and can
stall before full console setup or later board initialization. Button input may
not provide an effective escape at that exact stage; this was not tested. The
framebuffer is not an independently demonstrated fallback, and early serial
initialization still runs despite REQUIRE_SERIAL_CONSOLE=n. No USB or phone
connection was made to test any of this. The fragment is therefore not ready for
an unattended hardware probe.

## Remaining board writes and platform/thermal limits

Removing storage transports does **not** make the program write-free:

- ARCH_SNAPDRAGON forces GPIO, reset, power-domain, SMEM, SPMI, late-init and
  PSCI reset support (`arch/arm/Kconfig:1108-1129`). Early driver probing, MMIO,
  inherited secure firmware, and board power state need a separate reachable-path
  audit. No claim is made that all PMIC operations are nonpersistent.
- `board.c:205-255` chooses built-in or previous-stage DT and falls back to
  previous-stage memory information; relocation parses/sorts banks (`:113-156`).
  `common/board_f.c:961-1014` reserves memory and prepares relocation. A pinned
  configuration does not verify ABL handoff, accepted image header, RAM placement,
  device identity, or compatibility with the actual handset's memory map.
- Late-init still allocates hundreds of MiB for kernel/ramdisk/decompression,
  sets volatile environment values and copies the DT (`board.c:490-517`), even
  though this probe does not boot a kernel. Allocation failures and the DT copy
  target need review; fastboot allocation alone is gated off. This is not a
  genuinely tiny board-init implementation.
- `of_fixup.c:35-113,116-157` modifies the live DT to limit USB to high speed
  and removes power-controller references. That is not equivalent to preserving
  Linux's runtime power-management implementation. The original flame DT is
  retained; no generic SM8150 replacement is used.
- ACM/DWC3 still manipulates USB PHY, clocks and resets:
  `dwc3-generic.c:441-484,567-614,617-678` writes QSCRATCH/VBUS/UTMI state and
  asserts/deasserts resets. Qualcomm regulator support can issue RPMh requests
  (`drivers/power/regulator/qcom-rpmh-regulator.c:201-203`). These are hardware
  writes, not evidence of a logical storage write, but they can destabilize power
  or inherited hardware state. Shared clocks may affect other peripherals.
- Video output writes framebuffer RAM. The flame DT hardcodes a prior-bootloader
  framebuffer address/dimensions (`dts/upstream/src/arm64/qcom/sm8150-google-flame.dts:58-69`);
  these are source assumptions, not values measured on this phone.
  `CONFIG_NO_FB_CLEAR=y` avoids clearing the framebuffer, not all video writes.
- Reset can write PSHOLD (`drivers/sysreset/sysreset_qcom-pshold.c:21-28`)
  or invoke PSCI. Neither the attended exit path nor downstream firmware behavior
  has been established by this host-only work.
- The flame DT retains reserved memory (`:210-334`) and enabled UFS nodes
  (`:1492-1518`), but the audited UFS drivers are disabled. DT presence alone does
  not invoke a missing driver and does not establish isolation from firmware or
  other masters. The board's extra speculative-access carveout routine is only
  invoked for QCS404, **not flame** (`board.c:689-695`); exact SM8150 memory
  protection must not be assumed from that routine.
- Resolved `THERMAL=n`, `WDT=n`, `WATCHDOG=n`. DT thermal-zone declarations
  (`flame.dts:72-208`, including 125000 m°C passive trips) do not implement a
  U-Boot thermal policy. Existing secure-firmware/PMIC protection, charger control,
  cooling, watchdog ownership and safe dwell time are unknown. PANIC_HANG and
  ACM's unbounded connection wait make this especially unsuitable for unattended
  hardware use. No fabricated temperature/time limit is offered.

## Reproducing host configuration only

From `sources/u-boot-audit/`, these commands configure host files only; they do
not build a target image or interact with any device:

```sh
make O=audit-build LLVM=1 qcom_defconfig
scripts/kconfig/merge_config.sh -m -O audit-build audit-build/.config board/qualcomm/sm8150-google-flame.config ../../configs/uboot-console-experimental.config
make O=audit-build LLVM=1 olddefconfig
python3 audit-check.py
```

`LLVM=1` was accepted for these host-only configuration targets; this is not a
claim that a Clang target build or target-tool dependency set is validated.

## Required next evidence / stop conditions

1. Pin a target toolchain and produce a reviewed build in a separate authorized
   phase. Check resulting environment bytes, binary commands (including ungated
   registrations), linked transport/EFI objects, and reachable probe callbacks.
2. Audit remaining platform init, USB/PMIC/clock shared-resource writes, allocation
   failure handling, previous-stage DT/memory import, framebuffer bounds and the
   lack of SM8150-specific speculative-memory carveouts.
3. Resolve the ACM wait/fallback and establish actual thermal/watchdog ownership
   before approving any attended hardware artifact. A config fragment cannot fix
   those code/platform limits.
4. Existing safety-audit requirements remain: verified flame stock header/memory
   comparison, verified recovery artifacts, handset/slot identity and an attended
   exit plan, plus separate approval of the exact temporary artifact. No stock
   firmware was acquired in this task; no packaging values or phone/flash recipes
   are supplied.

**Conclusion:** a dependency-resolved experimental console overlay and concrete
source review now exist. They reduce known U-Boot storage/execution surfaces but
do not establish a storage-inert binary, safe physical boot, reliable console,
thermal protection, or permission to test a device.
