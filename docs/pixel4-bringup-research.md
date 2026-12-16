# okemOS: Pixel 4 native Linux bring-up and recovery research

Research date: 2026-12-15. Scope: Google Pixel 4 **flame**, ARM64 Qualcomm Snapdragon 855 / SM8150. This is a preparation document, **not authorization to operate on hardware**.

## Outcome and boundaries

Native Linux is a credible research target: an aarch64 flame device package and SM8150 close-to-mainline kernel package exist, and a maintainer U-Boot branch contains flame-specific configuration and device tree. This does **not** establish that current artifacts boot on this particular phone, that all peripherals work, or that a safe RAM-only chainload is ready.

Recommended first hardware milestone, after separate approval: a **storage-inert, temporary RAM boot to an observable console**, followed by return to Google's bootloader/stock Android. Do not install to userdata or replace persistent boot images as the first experiment. If temporary boot cannot be made to work, stop rather than substitute flashing.

No adb, fastboot, USB/device commands, flashing, erasing, partitioning, mounting, or external-drive access were performed during this research. No kernel repository/image downloads were performed. Only this document is owned by this research task.

The WD My Passport backup drive is outside scope and strictly protected: do not access it, use it as an image target, or infer that its reported backups contain phone recovery artifacts or keys.

## Evidence levels

- **Handoff-verified:** observations supplied by the parent session; not rechecked here.
- **Primary-source verified:** directly retrieved project documentation, package metadata, or source. Source configuration proves intent, not successful execution.
- **Community report:** wiki/search-indexed maintainer or user statements; not independently reproduced. Anubis blocked direct wiki retrieval, so search snippets are weaker and may be stale.
- **Unresolved / proposed:** requires further source inspection or a separately approved test.

### Phone identity: handoff-verified only

| Field | Supplied value |
| --- | --- |
| Product | `flame` (not Pixel 4 XL `coral`, not Pixel 4a `sunfish`) |
| Fastboot serial | `9C161FFAZ00283` |
| Unlock state | `unlocked: yes`; user-approved unlock completed |
| Current slot | `a` |
| Prior Android build | Android 11 `RQ3A.211001.001` |
| Prior security patch | `2021-10-01` |

Google's build table independently maps `RQ3A.211001.001` to Android 11, tag `android-11.0.0_r46`, Pixel 4 among supported devices, SPL 2021-10-01 [S8]. It does not prove the phone's present partition contents or inactive-slot health after unlock. Unlocking normally performs a factory reset [S9]; do not describe pre-unlock app data as preserved.

## 1. Current postmarketOS flame packaging

Directly retrieved package-index snapshot [S1–S3]:

| Package | Version / build timestamp shown | Meaning |
| --- | --- | --- |
| `device-google-flame` | `1-r1`, 2026-03-30 22:10:55 | Google Pixel 4, aarch64, maintainer Andrew Gigena |
| `linux-postmarketos-qcom-sm8150` | `7.0.0-r3`, 2026-11-17 15:05:11 | Described as **Mainline Kernel fork for SM8150 devices**, maintainer Pan Ortiz |
| `firmware-google-flame` | `3-r0`, 2026-12-08 11:17:50 | Proprietary flame firmware, maintainer Andrew Gigena |

The requested `pkgs.postmarketos.org` endpoint currently renders **Nura** branding and links to `wiki.nura.eco`. Record the actual snapshot, rather than assuming old postmarketOS wiki instructions or old package layouts remain current. All three pages show commit `-dirty` with no useful immutable pmaports commit. Consequently these metadata pages are **not sufficient provenance for a reproducible build**.

The device package directly lists dependencies on `linux-postmarketos-qcom-sm8150`, `firmware-google-flame`, `systemd-boot`, `make-dynpart-mappings`, `msm-firmware-loader`, `hexagonrpcd`, `soc-qcom`, `soc-qcom-modem`, `soc-qcom-qbootctl`, `alsa-ucm-conf-qcom-sm7150`, and `postmarketos-base` [S1]. Modem and ALSA dependencies are not proof that calls or audio work.

Its listed installed files are `/etc/machine-info` and files under `/usr/share/deviceinfo/` [S4]. The package is metadata, not a ready standalone bootable image. Indexed pmaports paths place flame under `device/testing/device-google-flame`; direct APKBUILD/deviceinfo retrieval was blocked. Do not equate repository label `postmarketos` with a stable/community-supported daily-driver tier.

**Blocking source work:** obtain the exact APKBUILD and deviceinfo, immutable pmaports commit, kernel source tag/commit/checksum and config, initramfs hooks, firmware manifest/license, and rootfs/EFI layout. In particular audit dynamic-partition mappings and boot-control services before allowing any disk access.

## 2. Kernel sources: distinguish native Linux from Android downstream

### Close-to-mainline SM8150 path

The original project `https://gitlab.com/sm8150-mainline/linux` is **archived/read-only**. Its project description explicitly points to `https://gitlab.postmarketos.org/soc/qualcomm-sm8150/linux/` [S5]. The old project page displays default branch `sm8150/6.14`; do not use that as the current package's kernel version. The current package advertises `7.0.0-r3` and the moved source URL [S2]. The new source host was Anubis-protected, so its actual branch, flame DTS, patch set and reproducible package source revision remain unresolved.

The community wiki identifies the flame DTS as `sm8150-google-flame.dts` [S12]. A flame DTS was directly obtained from the maintainer's U-Boot fork at commit `0c42ac323aea8368b0624e405ded403351022df2` [S15]. That is useful historical implementation evidence, **not the current Linux package DTS**.

A fetch of that filename from Torvalds' Linux master returned 404. This alone does not prove there is no upstream support under another filename, but there is no basis here to claim complete unmodified upstream flame support. Use the maintained SM8150 fork as the initial baseline and measure upstream delta later.

### Google Android downstream/reference path

Google explicitly classifies Pixel 4/4 XL as **legacy non-GKI**: binary path `device/google/coral-kernel`, kernel manifest branch `android-msm-coral-4.14-android13` [S6]. This shared coral/flame kernel path does not make coral factory images suitable for flame.

Google's modern independent kernel replacement workflow applies to **Pixel 6 and later only**. Pixel 5 and earlier need vendor-partition kernel modules coordinated with the Android platform build [S6]. Do not transplant Pixel 6 `vendor_boot`, `vendor_dlkm`, Kleaf/raviole, Tensor DTB or verification commands to flame. The Android 13 legacy branch is a reference, not automatically compatible with this phone's prior Android 11 vendor image. A downstream Android kernel is also not the same thing as native Linux userspace support.

## 3. Actual device support: conservative matrix

No subsystem has been hardware-tested by this task. The following reports are from the indexed flame wiki [S12]; full retrieval was blocked, and search conversion loses some table cell alignment.

| Subsystem | Evidence / safe interpretation |
| --- | --- |
| Screen / touchscreen | Wiki explicitly reports Works. Fork DTS configures an LG panel, ST FTS SPI touchscreen, and an inherited simple framebuffer [S15]. Still test console visibility, brightness, input and later suspend separately. |
| Wi-Fi / Bluetooth | Wiki explicitly reports Works. DTS configures WCN3990 Bluetooth and Wi-Fi supply nodes. Firmware provisioning is required; package presence does not certify operation. |
| GPU | Wiki component table identifies Adreno 640 and driver availability in both fork/upstream. DTS names `qcom/sm8150/google/flame/a640_zap.mbn`. Do not assume accelerated rendering, GPU recovery or Vulkan is verified. |
| USB | A wiki tester reports USB working. Historical fork DTS deliberately removes the USB3 PHY, caps DWC3 at `high-speed`, and comments that enabling QMP PHY crashes the kernel. Initially target USB2 gadget only. Current kernel behavior is unresolved. |
| Storage | Historical DTS enables UFS; U-Boot environment performs `scsi scan`. This is source intent, not present-device storage validation. Capacity/LUN/partition identity must never be guessed from the DTS's 64GB comment. |
| Battery | Wiki tester reports battery working and identifies MAX17201. DTS contains battery/fuel-gauge nodes. Charge control, thermal accuracy, deep sleep and safe unplugged endurance remain unverified. |
| Cellular calls | Wiki explicitly reports Broken. Modem remoteproc nodes/dependencies are not proof of data, SMS, calls, VoLTE or emergency calls. |
| Cameras / face unlock | Wiki reports Camera Broken, Camera Flash Works; ordinary camera sensors listed without DT/driver support. Historical DTS has placeholders and no functioning camera pipeline. IR sensor driver availability does not establish face unlock. |
| Haptics / proximity | Wiki explicitly reports Broken. Treat unsupported initially. |
| Audio / other sensors | Snippets mention audio but do not unambiguously associate a status cell. Mark unresolved, not Works. Historical DTS disables SLPI and has amplifier/haptics placeholders. |
| Suspend, charging, thermal protection, GPS, NFC, Soli, video codecs | No reliable current flame validation obtained. Out of the initial milestone; do not promise daily-driver support. |

Even the historical DTS contains a warning section “Everything below here is partially/fully broken” and disabled SLPI [S15]. Keep initial tests brief, attended and powered safely; do not remove thermal protection to make a boot succeed.

## 4. U-Boot temporary RAM boot: requirements and risks

### What is directly sourced

U-Boot documents loading itself through Qualcomm ABL as an Android boot image, with U-Boot taking the kernel's place [S10–S11]. Its smartphone guide discusses temporary `fastboot boot` as a diagnostic operation, but does **not** guarantee every phone accepts every image.

The flame-specific maintainer branch `andrew/google-flame` exists and currently resolves to commit **`0c42ac323aea8368b0624e405ded403351022df2`**, titled “Add support for Google Pixel 4 (google-flame)” (committed 2025-07-31) [S13]. Its config is located at **`board/qualcomm/sm8150-google-flame.config`**, not `configs/…`, and directly sets [S14]:

- `CONFIG_DEFAULT_DEVICE_TREE="qcom/sm8150-google-flame"`;
- `CONFIG_TEXT_BASE=0x80080000` (“Required to bypass bootloader limitations”);
- phone menu / panic-hang / USB ACM and fastboot facilities;
- console recording, EFI support, **fastboot flash support**, USB mass storage and raw capsule/runtime update facilities.

The unmodified fork environment has `preboot=scsi scan; usb start`, EFI boot-manager autoboot and a menu entry exporting `ums 0 scsi 0` [S16]. Thus **loading U-Boot from RAM is not automatically a no-write experiment**: it can discover persistent storage, boot another program or export writable disk access. The intended first-test build must remove storage discovery/autoboot, mass-storage export, persistent environment saving, EFI capsule updates and flash/write command paths, or demonstrate equivalently strong storage isolation. Do not run the published userdata blkmap preboot recipe for the first test.

U-Boot's general phone documentation says its fastboot backend currently lacks UFS storage support [S10], while this fork config enables fastboot flashing and its environment probes SCSI/UFS. Do not assume either that UFS flashing works or that unsupported UFS flashing makes the fork safe; inspect its actual implementation.

### Wiki recipe: candidate, not a validated RAM image

Search-indexed flame instructions [S12] name the maintainer fork and configuration sequence `qcom_defconfig qcom-phone.config sm8150-google-flame.config`, then gzip `u-boot-nodtb.bin`, append flame DTB, and package with **base 0, kernel offset 0x8000, page size 4096**. These values differ from the generic SDM845 example's base `0x80000000` [S11]. The wiki culminates in **persistent boot flashing**, not an explicitly proven RAM-only flame test.

Do not promote those indexed packaging parameters into a hardware command until they are compared against the exact flame stock boot header and source entry-point constraints. `CONFIG_TEXT_BASE` and mkbootimg's base/offset serve different purposes; their apparent mismatch must be understood, not corrected by intuition. Image header version, appended versus separate DTB, DTBO interaction, ABL fixups, ramdisk size, download buffer size, and memory placement all need confirmation.

The historical DTS reserves a framebuffer at `0x9c400000` (1080×2280, 4-byte stride, `a8r8g8b8`), rewrites SM8150 reserved memory and reserves GPIO 130 to avoid TrustZone/Titan M interference [S15]. Do not replace it with a generic SM8150 DTB or transplant Pixel 3 addresses. U-Boot documents bogus ABL RAM entries, pre-relocation probe failures and SMMU/pinctrl crashes as bring-up hazards [S10].

The indexed wiki suggests replacing `/usr/bin/mkbootimg` with a downloaded script for a missing Python `gki` module. **Reject that shortcut**: use a pinned complete AOSP tool checkout or isolated host environment, inspect dependencies and never overwrite the host's system tool from an unreviewed URL.

### Proposed temporary-boot acceptance gate

Before a later authorized RAM test, all must be satisfied:

1. Verified official recovery bundle and recovery instructions available on an approved internal workspace; no Passport involvement.
2. Exact phone identity and bootloader/slot state reconfirmed in the later session; no assumptions that slot B is a working backup.
3. Immutable U-Boot commit, config, DTB and image digest; parsed boot header compared with known-good flame stock boot image and expected ABL format.
4. Attended hardware exit path and visible framebuffer or audited USB console. No UART enable/config commands borrowed from newer Pixels.
5. Storage-inert environment and disabled write-capable paths. First RAM-loaded Linux/initramfs must likewise avoid internal-storage mounting, automount, swap, boot-control updates, remoteproc persistence services and firmware-loader partition access.
6. Confirm temporary boot support without falling back to boot flashing, DTBO erase, verification disable or firmware updates.
7. Success means visible U-Boot/kernel output or initramfs shell, stable short-duration execution, captured diagnostics and return to stock bootloader/Android. It does not mean installed Linux.

## 5. Official Google recovery and pitfalls

Official starting points are the **flame** sections of Google's factory image [S7] and full OTA [S17] pages. No terms were accepted and no image was downloaded here. The retrieved pages show the terms gate, so exact official artifact URLs and published SHA-256 values were **not directly verified**.

### Candidates to verify through Google's page later

- Match the handoff build first: Android 11 `RQ3A.211001.001`, SPL 2021-10-01. Search-indexed third-party catalogs point to factory filename `flame-rq3a.211001.001-factory-2e1faa99.zip` and OTA filename `flame-ota-rq3a.211001.001-a34d9183.zip`. These are discovery hints only, not trusted download/hash records.
- Google officially lists Android 13 `TP1A.221005.002.B2` for Pixel 4/4 XL, tag `android-13.0.0_r31`, SPL **2022-10-05** [S8]. An indexed third-party filename is `flame-tp1a.221005.002.b2-factory-38e4f49a.zip`. Whether to advance firmware is a separate compatibility/risk decision, not an automatic preparation step. Do not confuse release date or build suffix with a newer SPL.

### Recovery hierarchy (future, separately authorized)

1. **After a storage-inert temporary boot:** exit/reset to Google's bootloader; try normal stock boot without changing slots or partitions. Official powered-off flame bootloader keys are hold Volume Down, then hold Power [S18]. A hung-device forced-reset timing was not established here; do not borrow a Pixel 6-specific one-minute recipe as flame fact.
2. **Stock recovery remains usable:** Google describes full OTA sideload as generally easier/safer, restoring firmware without requiring unlock or a wipe [S7, S17]. It still writes firmware and must be approved. Validate image/device/SPL and recovery availability; it cannot recover data already erased by unlock and is not a guarantee against custom-layout problems.
3. **Persistent partitions changed / recovery unavailable:** use a complete matching official flame factory bundle with verified published SHA-256 and inspected included scripts/requirements. Google's warning says installing a factory image erases all data [S7]. Treat this as destructive restoration, not a data-preserving fix.
4. **Google bootloader inaccessible:** stop and escalate. No tested flame EDL/firehose/service recovery path was established. Do not experiment with low-level firmware, critical partition unlocks or downloaded programmer binaries.

### Critical pitfalls

- A/B slot `a` is only the observed selection, not proof of slot health. AOSP explicitly says the other slot may contain old, new or invalid data [S19]. Do not blindly switch slots, overwrite both, or treat shared userdata as duplicated.
- Google's page currently has anti-rollback warnings for Pixel 6/8 (May 2025) and Pixel 10 (May 2026) [S7]. These are **not flame instructions**. Their absence for flame does not prove all flame downgrades safe; obtain actual bootloader/radio/SPL constraints before changing versions.
- Do not run generic U-Boot instructions that erase DTBO [S11]. A temporary image mismatch is not justification to erase a persistent partition.
- Do not disable AVB/verity, wipe userdata, alter `super`, change boot metadata, replace ABL/XBL/radio, or lock the bootloader merely to try to make Linux start.
- Google recommends relocking after complete factory restoration [S7], but AOSP locking itself resets the device [S9]. Keep unlocked throughout development. Relock only in a separate approved restoration session after complete stock firmware and stock boot have been verified; never relock over custom images.
- Archive exact official URLs, hashes, build/SPL, platform-tool versions and script contents. A locally calculated checksum alone proves consistency, not authenticity.
- Factory images and firmware have license restrictions [S3, S7, S17]; do not redistribute proprietary recovery images as okemOS project artifacts.

## 6. Staged implementation plan

| Stage | Deliverable / exit criterion | Hardware permission |
| --- | --- | --- |
| 0 — completed research | This evidence inventory, conservative support matrix, recovery hierarchy and unresolved list | None; no hardware operations |
| 1 — source/provenance closure | Pin pmaports/kernel/U-Boot/tool commits; retrieve actual current deviceinfo and initramfs hooks; audit storage/write paths; confirm firmware license and manifest | Host-only, no mounts or external drives |
| 2 — recovery closure | Verify official flame factory/OTA choices and published hashes; approved local recovery bundle; review stock image layout/header; document rollback constraints and manual exit procedure | Host-only; large image download only with parent/user scope approval |
| 3 — offline artifact build | Storage-inert U-Boot and tiny ARM64 Linux initramfs, exact flame DTS and audited memory map; digest/header/config reports; no automatic installed-rootfs boot | Host-only; kernel downloads/build resource budget agreed first |
| 4 — temporary console test | One attended RAM-only boot, observable output, no internal storage access, successful return to stock bootloader/Android | **STOP: requires separate explicit approval** |
| 5 — RAM Linux baseline | Initramfs shell; conservative USB2 console, CPU/memory sanity, thermal/battery observation; no modem or disk services | Separate approved test scope |
| 6 — selected peripherals | Display/touch, firmware-backed Wi-Fi/GPU one at a time; evidence log with kernel/config/firmware versions and failure recovery | Separate approved test scope |
| 7 — persistent OS proposal | Only after repeated recovery success: explicit partition/layout plan, shared-data loss analysis, boot/slot strategy, official restoration rehearsal and user decision | **Not authorized by autonomous preparation** |

Use postmarketOS/Nura as a hardware-enablement baseline before adding okemOS userspace. A custom userspace does not supply missing camera, modem, charger or suspend drivers. Keep the Android downstream kernel as a recovery/reference path rather than starting a new SM8150 mainlining effort from an empty project.

## Remaining blockers

1. Current maintained kernel/pmaports raw source and immutable package provenance blocked by Anubis; package pages show `-dirty`.
2. Exact current flame deviceinfo, EFI/rootfs layout and firmware/initramfs side effects not audited.
3. RAM-only flame U-Boot packaging/acceptance not proven. A real flame config exists, but the indexed installation recipe flashes boot.
4. Official recovery image URLs/hashes hidden behind terms acknowledgement; no recovery artifacts acquired.
5. Current bootloader/radio versions, stock boot header, inactive-slot health, storage variant and reset-from-hang procedure unknown.
6. No hardware-tested support, especially charging/thermal/suspend/audio/modem. Camera/calls/haptics limitations make a daily-driver claim inappropriate.

**Stop state:** research-only complete; no device changes. Resolve host-only evidence blockers before proposing the attended temporary-boot gate.

## Sources

All retrieved or searched on 2026-12-15. “Indexed” means search-result text only, not a successfully retrieved full source page.

- **S1:** [flame package metadata](https://pkgs.postmarketos.org/package/main/postmarketos/aarch64/device-google-flame) (HTML dependency list inspected).
- **S2:** [SM8150 kernel package metadata](https://pkgs.postmarketos.org/package/main/postmarketos/aarch64/linux-postmarketos-qcom-sm8150).
- **S3:** [flame firmware package metadata](https://pkgs.postmarketos.org/package/main/postmarketos/aarch64/firmware-google-flame).
- **S4:** [flame installed file index](https://pkgs.postmarketos.org/contents?name=device-google-flame&repo=postmarketos&branch=main&arch=aarch64).
- **S5:** [archived SM8150 Linux project / move notice](https://gitlab.com/sm8150-mainline/linux); [current destination](https://gitlab.postmarketos.org/soc/qualcomm-sm8150/linux/) (Anubis blocked).
- **S6:** [Google: Building Pixel kernels, including Legacy Pixel kernels](https://source.android.com/docs/setup/build/building-pixel-kernels).
- **S7:** [Google: Factory Images](https://developers.google.com/android/images) (terms gate; introductory warnings verified).
- **S8:** [AOSP: Codenames, tags, and build numbers](https://source.android.com/docs/setup/reference/build-numbers).
- **S9:** [AOSP: Lock and unlock the bootloader](https://source.android.com/docs/core/architecture/bootloader/locking_unlocking).
- **S10:** [U-Boot: Booting on Qualcomm smartphones](https://docs.u-boot.org/en/latest/board/qualcomm/phones.html).
- **S11:** [U-Boot: Qualcomm generic boards](https://docs.u-boot.org/en/latest/board/qualcomm/board.html) (generic examples, **not** flame-specific authorization).
- **S12:** [flame community wiki](https://wiki.nura.eco/wiki/Google_Pixel_4_(google-flame)) (indexed snippets only; direct fetch blocked by Anubis). Search queries included exact page title plus U-Boot, boot recipe, camera, battery and haptics.
- **S13:** [flame U-Boot branch API / exact tip](https://gitlab.com/api/v4/projects/71978714/repository/branches/andrew%2Fgoogle-flame); [commit](https://gitlab.com/andrewgigena/u-boot/-/commit/0c42ac323aea8368b0624e405ded403351022df2).
- **S14:** [flame U-Boot configuration source API](https://gitlab.com/api/v4/projects/71978714/repository/files/board%2Fqualcomm%2Fsm8150-google-flame.config/raw?ref=andrew%2Fgoogle-flame).
- **S15:** [flame DTS in U-Boot fork, pinned commit](https://gitlab.com/api/v4/projects/71978714/repository/files/dts%2Fupstream%2Fsrc%2Farm64%2Fqcom%2Fsm8150-google-flame.dts/raw?ref=0c42ac323aea8368b0624e405ded403351022df2).
- **S16:** [fork phone environment source API](https://gitlab.com/api/v4/projects/71978714/repository/files/board%2Fqualcomm%2Fqcom-phone.env/raw?ref=andrew%2Fgoogle-flame).
- **S17:** [Google: Full OTA Images](https://developers.google.com/android/ota) (terms gate; introductory recovery behavior verified).
- **S18:** [AOSP: Fastboot key combinations](https://source.android.com/docs/setup/reference/fastboot-keys).
- **S19:** [AOSP: A/B system updates and slot semantics](https://source.android.com/docs/core/ota/ab) (generic A/B semantics, not a complete flame partition inventory).
