# Pixel 4 flame USB console: role-provider analysis

**Host-only source/Kconfig investigation, 2026-12-15. Not device-approved or
boot-tested. No kernel/Image/DTB rebuild, source edit, init edit, device access,
USB enumeration, firmware/download, privileged command or drive access.**

## Best route and decision

For the **unchanged flame DTS graph**, use DWC3 **dual-role**, its QCOM glue,
PM8150b TCPM and the SM8150 SNPS FEMTO USB2 PHY, with **configfs ACM as the
single gadget owner**. Keep USB storage/UAS, all mass-storage/target gadgets and
internal-storage transports disabled. The defined-symbol delta is
`configs/linux-usb-role-experimental.config`, merged **after** the console base.
An isolated `olddefconfig` resolution passed the positive/negative checks below.
This resolves the known *compiled-provider omission*, not runtime probe,
electrical safety, console operation or persistent-write safety.

The tradeoff is explicit: this route permits a real xHCI host controller and
Type-C data/power-role changes. If host-mode code/effects are forbidden, there
is **no Kconfig-only fix preserving this graph in this source pin**. A separately
reviewed fixed peripheral/sink board description plus suitable provider/driver
changes would be needed. Merely changing `dr_mode` to `peripheral` still bypasses
`dwc3_drd_init`; merely setting `USB_ROLE_SWITCH=y` supplies a framework, not a
provider. No such DTS/driver changes were made.

The existing console/integrated artifacts remain unchanged and retain their
gadget-only role-provider blocker. Their audit/scripts intentionally forbid
dual-role and xHCI; **do not use this delta with their unchanged build scripts
and claim the old audit passed**. Any later candidate needs its own output and
explicit xHCI exception, plus initramfs coordination and exact-artifact review.

## Source identity and exact stock graph

All source references below are relative to `sources/linux-sm8150/`, whose
observed HEAD is `8e126dbc4044ef2cec3ebe5754ddb05faa554af6`. Tracked source status
was clean before and after config resolution. “Stock” here means this local
unmodified fork's flame DTS, **not** an independently extracted Android DTB.

* `arch/arm64/boot/dts/qcom/pm8150b.dtsi:44–98`: PMIC SPMI USID 2;
  `qcom,pm8150b-typec` at PMIC offsets `0x1500` (Type-C) and `0x1700` (PD PHY),
  named interrupt resources and `vdd-vbus-supply = <&pm8150b_vbus>`. The
  `qcom,pm8150b-vbus-reg` regulator is at offset `0x1100`. These are **SPMI
  register offsets**, not standalone SoC physical MMIO addresses.
* `arch/arm64/boot/dts/qcom/sm8150-google-flame.dts:1003–1055` enables VBUS and
  Type-C, supplies PD PHY from `vreg_l2a_3p1`, and puts `usb-c-connector` beneath
  the PMIC controller. Connector `power-role` and `data-role` are both `dual`.
  Its `port@0/pm8150b_hs_in` points to `usb_1_dwc3_hs`.
* The reverse edge is at flame `:1159–1160`: DWC3 HS endpoint points to
  `pm8150b_hs_in`. This reciprocal HS graph links the **connector consumer** to
  the **DWC3 provider fwnode**; the PMIC does not itself provide the DWC3 data
  role switch. There is no active connector SS mux edge: flame `:1048–1053`
  comments it out. The inherited DWC3 SS endpoint still exists in
  `sm8150.dtsi:3747–3752`; absence of a connector SS route should not be confused
  with removal of every inherited graph node.
* Flame `:1134–1157` enables QCOM USB wrapper, selects UTMI as PIPE clock,
  requests `dr_mode = "otg"`, and marks the DWC3 node `usb-role-switch`.
  The later `maximum-speed = "high-speed"` overrides the earlier super-speed
  assignment, and `phys`/`phy-names` replace the inherited two-PHY list with
  **only** `usb_1_hsphy` / `usb2-phy`.
* `sm8150.dtsi:3512–3523` gives that PHY compatibles
  `qcom,sm8150-usb-hs-phy`, `qcom,usb-snps-hs-7nm-phy`; physical register window
  `0x088e2000`, length `0x400`; RPMH CXO ref clock and GCC primary PHY reset.
  Flame `:1163–1167` enables it with `vdda-pll` (L5A 0.88 V), `vdda18`
  (L12A 1.8 V), `vdda33` (L2A 3.1 V). Correct driver:
  `PHY_QCOM_USB_SNPS_FEMTO_V2`, not QUSB2 or QMP USB3/UFS.

## Probe chain: why gadget-only fails this contract

1. `drivers/usb/dwc3/Makefile:13–23` adds `host.o` for host/dual-role,
   `gadget.o ep0.o` for gadget/dual-role, and **`drd.o` only for dual-role**.
   `drivers/usb/dwc3/core.c:53–108` forces peripheral for the gadget-only choice
   on DRD-capable hardware. `:1610–1647` then initializes the gadget directly;
   only the OTG case calls `dwc3_drd_init`.
2. `drivers/usb/dwc3/drd.c:504–539,546–552` sees `usb-role-switch`, sets an
   initial role (default peripheral if no host default), and registers a switch
   using **`dev_fwnode(dwc->dev)`**. Its callbacks at `:450–473` accept host or
   device, with `NONE` mapped back to the default mode; “none” is therefore not
   a reliable hardware-off command. It also permits userspace control (`:522`).
3. `drivers/usb/typec/tcpm/qcom/qcom_pmic_typec.c:37–117,143–155` matches
   PM8150b, obtains parent regmap, probes both port and real PD PHY, requires a
   named `connector` child (`:91–93`), and calls `tcpm_register_port` before
   starting port/PD PHY. Port probe requires the VBUS regulator and named IRQs
   (`qcom_pmic_typec_port.c:698–765`); PD PHY probe requires `vdd-pdphy` and
   IRQs (`qcom_pmic_typec_pdphy.c:552–614`). Missing supply/interrupt/platform
   providers remain independent probe failures or deferral risks.
4. `drivers/usb/typec/tcpm/tcpm.c:7865–7898` parses connector capabilities and
   calls `fwnode_usb_role_switch_get(connector)`. A **NULL** result triggers the
   fallback device lookup; an **ERR_PTR** does not. Lookup errors abort TCPM.
   `drivers/base/property.c:1343–1375,1419–1436` follows graph connections;
   `drivers/usb/roles/class.c:126–137,190–203` finds the remote `usb-role-switch`
   node and searches the role class by fwnode. A property-bearing remote node
   with **no registered provider yields `-EPROBE_DEFER`**, not harmless NULL.
   Thus this precise graph makes the gadget-only missing provider a concrete
   structural deferral path, not just an unspecified USB uncertainty.

Dual-role includes the missing implementation and permits registration if DWC3
can probe with the expected DRD hardware mode. Actual hardware parameters,
resource ordering, SMMU, supplies, interrupts, clock/reset and board behavior
are not validated by olddefconfig.

## Connector requirements and power consequences

`drivers/usb/typec/class.c:2527–2559` reads power/data roles and optional preferred
power role. TCPM `:7294–7341,7402–7457` parses those capabilities, source/sink PDOs
and operating sink power; PD is supported unless the connector says
`pd-disable`. No Kconfig selection makes the unchanged dual-role connector
sink-only, removes data swaps, or limits its PDOs.

Flame advertises source **5 V/900 mA** with suspend, USB communication, data-swap
and dual-role flags; sink **5 V/3 A** with communication/data-swap/dual-role and
**9 V/2.2 A**; operating sink power **2.5 W** and `self-powered`. These are DTS
advertisements, **not measured or approved charger limits**.
`USB_GADGET_VBUS_DRAW=2` from the base controls gadget descriptor draw; it does
not cap these TCPM PD contracts or PMIC charging currents.

Real runtime writes remain, independent of block-storage drivers:

| Surface | Source evidence / implications |
| --- | --- |
| QCOM wrapper | `sm8150.dtsi:3678–3721`: Qscratch `0x0a6f8800/0x400`, GCC clocks, 19.2 MHz/200 MHz assignments, USB30 primary GDSC, reset, wake IRQs, USB-DDR/apps-USB interconnects. The nested-node compatible `qcom,dwc3` matches **`dwc3-qcom-legacy.c:917`**, not an assumption that the newer flattened glue owns this DT. Its probe `:733–824` asserts/deasserts resets, enables clocks, maps Qscratch, changes UTMI clock selection, registers child core, programs bandwidth and VBUS override. The OTG DTS causes initial device-style VBUS override (`:806–810`); runtime interaction is not tested. |
| DWC3 core/gadget | `sm8150.dtsi:3723–3727`: controller `0x0a600000/0xcd00`, SPI 133, SMMU stream `0x140`. Core writes mode/reset/event-buffer state and uses DMA, even in peripheral mode. `core.c:165–287` tears down/initializes roles and switches PHY mode. |
| Additional host effects | `drivers/usb/dwc3/host.c:29–60,130–158`: host init temporarily maps xHCI registers, clears root-port `PORT_POWER` by MMIO **before** creating the `xhci-hcd` platform device. xHCI adds DMA rings, interrupts, reset/root-hub control and device enumeration when host role becomes active. Disabling xHCI alone does **not** remove these `host.o` MMIO effects. |
| USB2 PHY | `phy-qcom-snps-femto-v2.c:229–267,386–485,499–500,564–610`: role-dependent settings, bulk regulator enable/disable, clocks/reset, register writes and SM8150 match. No USB3 PHY is required by the flame replacement PHY list. |
| Type-C/PD/VBUS | `qcom_pmic_typec_port.c:293–320,533–569,584–677`: regulator-controlled VBUS, VCONN/CC register changes, toggling and interrupt config; startup explicitly writes TRY_SNK, which is **not** fixed sink-only. `qcom_pmic_typec_pdphy.c:454–534`: PD enable/reset registers and PD supply enable. `drivers/regulator/qcom_usb_vbus-regulator.c:28–32,88–94`: current/enable regmap operations and probe changes software OTG enable source. |
| Retained platform/charging | Base retains FG, SMB2 charger, thermal/ADC, SCM, RPMH, GCC, regulator, interconnect and NVMEM calibration providers. As already documented in `docs/linux-console-build.md:130–136`, SMBX probe programs charge/input-current/AICL settings and GCC probe changes non-USB MISC registers. None is storage-inert or electrical-safety proof. |

## Does dual-role imply storage paths?

**Not a kernel mass-storage class/block transport.** DWC3 and xHCI neither
select SCSI nor USB storage/UAS. DWC3 Kconfig `:3–8,25–50,130–140` defines the
mode choice and selects `USB_XHCI_PLATFORM` **if** `USB_XHCI_HCD` is enabled;
the overlay explicitly enables both for a coherent usable host branch.
`drivers/usb/host/Kconfig:20–62` has no SCSI/storage selection.
`drivers/usb/storage/Kconfig:8–20,188–190` makes USB storage depend on SCSI and
UAS depend on **both SCSI and USB_STORAGE**. Configfs ACM selects serial/ACM
functions, not storage (`drivers/usb/gadget/Kconfig:228–254`); storage functions
have separate symbols (`:345–349`, legacy `Kconfig:262–283`).

**But no storage driver is not “cannot send disk writes”.** USB core compiles
`devio.o` unconditionally with `USB=y` (`drivers/usb/core/Makefile:9–12,23`).
Its usbfs ioctls support raw control, bulk and submitted URBs
(`drivers/usb/core/devio.c:1169–1379,2643–2702`). With an active host controller,
suitably privileged userspace could implement a mass-storage protocol and send
write commands without `usb-storage`/UAS or a block device. `USB_MON=n` only
removes monitoring, **not usbfs**; host `USB_ACM=n` is unrelated to gadget ACM.
Hubs/HID and generic device-control traffic can remain. Therefore claim only
**absent in-kernel storage transports**, not no USB traffic, no connected-disk
write capability, or a complete isolation boundary.

Internal UFS transport/QCOM UFS and UFS PHYs, SCSI, MMC, ATA, NVMe, MTD, PCI and
modules resolve absent; unchanged DT nodes do not instantiate those missing
drivers. `BLOCK=y` remains. `SCSI_MOD=y` is a hidden default, but actual core
`scsi_mod.o` is gated by `SCSI`, not `SCSI_MOD`
(`drivers/scsi/Makefile:22`; see base audit). NVMEM calibration is not NVMe;
`NVMEM_SYSFS=n` disables that user-facing path but preserves calibration reads.
The overlay also removes `DEVMEM`; this is defense in depth, not a complete
PMIC/MMIO/raw-I/O/security audit. Filesystems and firmware interfaces inherited
from the base remain outside this focused negative proof.

## Single-owner init strategy (handoff, no init changes here)

Choose **configfs ACM only**: `USB_G_SERIAL=n`, `USB_CONFIGFS_ACM=y`, generic
serial/OBEX/FunctionFS configfs functions disabled. Legacy g_serial defaults
ACM (`drivers/usb/gadget/legacy/serial.c:89–99`) and registers itself at init
(`:316–318`), so retaining it would race/compete with configfs for the UDC.
UDC driver matching/binding is exclusive, not two concurrent gadget owners
(`drivers/usb/gadget/udc/core.c:1588–1633`).

The initramfs owner should separately provide an idempotent one-ACM-function
configuration, validate its intended UDC, then bind once; handle missing UDC,
deferred probe, role changes and failed binding visibly rather than pretending
the serial console exists. Only then arrange `/dev/ttyGS0` terminal/session
I/O. `U_SERIAL_CONSOLE=y` alone is neither early printk nor an interactive shell.
No automatic role forcing, PD policy edits, host USB discovery, or initramfs
modifications were performed for this analysis. The graph has a default
peripheral role, but the connector can subsequently request host role.

## Isolated resolution evidence

Final output: **`/tmp/opencode/okemos-usb-config/final/`**. The parent was created
with `exist_ok=False`; a first resolution is preserved separately, not overwritten
by the final revision removing inherited FunctionFS. Total logical bytes under
the parent after both resolutions: **2,651,385**, below the authorized 200 MiB.
No existing `build/` output was written. A per-file 200 MiB process limit and
aggregate size checks bounded this configuration-only work; this is not a
filesystem quota. Kconfig host utilities were built as needed, **not kernel
objects, Image or DTB**.

Read the existing console `.config`, verify its hash, copy it to a fresh isolated
output, merge the delta with `scripts/kconfig/merge_config.sh -m`, then run
`timeout --signal=TERM --kill-after=10s 120s make -C <source> O=<fresh-output>
ARCH=arm64 LLVM=1 -j2 olddefconfig`. Temporary files were confined to the owned
output via `TMPDIR`; no downloads or source edits were needed. All symbols
requested in the delta were checked against actual Kconfig definitions.

| File | SHA-256 |
| --- | --- |
| Base `build/linux-sm8150/console/.config` / `console-base.config` | `f5c95e7d0f6597a908f7f59c9bfc6c436fa377b1a85d51d8d8d6982271475aaa` |
| Final delta / `final/role-overlay.config` | `b55e49f6c359f5076b9b634cf2caffb193143fe8179db548bce231f59723eda9` |
| `final/.config` | `0d906cc342face7e85802b6695364f5bc95e356b9f13ad900fa8bc611a6a81ca` |
| `final/audit.json` | `4dd45320f883978a9e738b8ae74583736a51809c50593c96d815789c840b1d84` |

Exact positive resolution (`CONFIG_` prefix omitted):

```text
USB=USB_GADGET=USB_DWC3=USB_DWC3_QCOM=USB_DWC3_DUAL_ROLE=y
USB_ROLE_SWITCH=USB_XHCI_HCD=USB_XHCI_PLATFORM=y
TYPEC=TYPEC_TCPM=TYPEC_QCOM_PMIC=PHY_QCOM_USB_SNPS_FEMTO_V2=y
USB_CONFIGFS=USB_CONFIGFS_ACM=USB_U_SERIAL=USB_F_ACM=y
USB_LIBCOMPOSITE=CONFIGFS_FS=U_SERIAL_CONSOLE=y
```

Every following symbol resolved **n** (disabled or invisible under disabled
parents, normalized to n in the machine-readable audit):

```text
MODULES SCSI SCSI_UFSHCD SCSI_UFS_QCOM MMC ATA NVME_CORE BLK_DEV_NVME
MTD PHY_QCOM_QMP_UFS PHY_SAMSUNG_UFS PCI NVMEM_SYSFS
USB_STORAGE USB_UAS USB_F_MASS_STORAGE USB_CONFIGFS_MASS_STORAGE
USB_MASS_STORAGE USB_G_MULTI USB_G_ACM_MS USB_F_TCM USB_CONFIGFS_F_TCM
USB_GADGET_TARGET TARGET_CORE USB_DWC3_HOST USB_DWC3_GADGET USB_G_SERIAL
USB_RAW_GADGET USB_MON USB_SERIAL USB_ACM DEVMEM
USB_CONFIGFS_F_FS USB_F_FS USB_CONFIGFS_SERIAL USB_CONFIGFS_OBEX
USB_F_SERIAL USB_F_OBEX
BLK_DEV_LOOP BLK_DEV_RAM BLK_DEV_NBD VIRTIO_BLK BLK_DEV_BSG_COMMON
BLK_DEV_BSGLIB MD BLK_DEV_DM SWAP HIBERNATION EFI ACPI NET REMOTEPROC
```

Enabled-family scan found no forbidden storage/EFI/UFS-PHY/other HCD symbol;
exceptions are `SCSI_MOD`, `USB_ARCH_HAS_HCD` and deliberately permitted
`USB_XHCI_HCD`. Only **13** normalized symbols differ from the base:
dual-role/xHCI core/platform turn on; gadget-only, g_serial, configfs generic
serial/OBEX/FunctionFS and their functions, DEVMEM/STRICT_DEVMEM turn off.
`STRICT_DEVMEM=n` follows removal of DEVMEM, not opening that interface.

Residual enabled USB surfaces are recorded in `final/audit.json`: HID, core
hub/usbfs, OTG, ULPI helpers, GPIO connector, DWC3 OF_SIMPLE/GENERIC_PLAT,
USB3503 hub support and other built-in UDCs (SNP and BDC) remain from the base.
They were not silently reported as removed. Their board matches and all
runtime init effects require a broader audit before any hardware proposal.

**Next concrete blockers:** separate candidate build/audit ownership;
configfs-capable init implementation (not just a symbol); runtime DWC3/PMIC
probe and role/UDC lifecycle; USB power/PD/charger review; USB raw-userspace
boundary; full persistent-write/init review; exact packaging/recovery/return-path
and hardware approval. None of this result authorizes a boot, flash or connection.
