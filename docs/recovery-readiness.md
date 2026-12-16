# Pixel 4 flame recovery readiness — host-only preparation

Research date: **2026-12-15**. Companion: [bring-up research](pixel4-bringup-research.md).

## Current outcome: recovery download verified; hardware recovery NOT tested

Update: the user explicitly accepted Google's terms and authorized acquisition.
The matching official Pixel 4 Android 11 `RQ3A.211001.001` factory ZIP was
downloaded into `artifacts/recovery/` (2,157,451,585 bytes). Its SHA-256 matches
Google's published value:
`2e1faa99925a18d0f876baf19e3e7b9c2efdaa2dff2b9b898c51b66f44dd5bba`.
See `manifests/recovery.json`, `artifacts/recovery/verification.json`, and
[acquisition details](recovery-acquisition.md). The outer archive directory was
inspected; no contents were extracted or executed and nothing was flashed.
This resolves the acquisition/checksum blocker only. Hardware restoration,
stock boot-header measurements, firmware compatibility, and slot health remain
unverified. The original research below records the earlier state.

## Original research outcome: NOT recovery-ready

No official recovery ZIP has been acquired or verified by this task. Google's factory and full OTA pages expose their introductory warnings and **Acknowledge** terms gates, but not the flame download catalog in the retrieved response [R1, R2]. No terms were accepted, gate bypass attempted, artifact URL guessed, or image downloaded. Two targeted searches of Google's factory page for flame/build IDs returned no results; search absence does not establish that an image is unavailable.

This task changed only `docs/recovery-readiness.md`. No phone commands (including adb, fastboot or USB enumeration), external-drive access, mounts, privileged installs or partition operations were performed. Everything below is a **future preparation procedure**, not an executed inspection or hardware authorization. Source pinning and `manifests/sources.json` are owned by another task and are not duplicated here.

**Passport boundary:** the user-reported WD My Passport backups are not evidence of phone recovery artifacts. Do not read, write, mount or use that drive as an image target. Recovery files must be acquired into an explicitly approved internal-host directory; do not use symlinks into external storage.

## 1. Official metadata actually established

The ungated AOSP build table directly establishes these mappings [R3]:

| Role | Build ID | Android / AOSP tag | Published SPL | Evidence and limits |
| --- | --- | --- | --- | --- |
| Prior-build matching candidate | `RQ3A.211001.001` | Android 11 / `android-11.0.0_r46` | `2021-10-01` | Pixel 4 is a supported device in the official build table. Prior phone build is handoff information, not a current-device measurement. |
| Latest Android 13 flame candidate identified | `TP1A.221005.002.B2` | Android 13 / `android-13.0.0_r31` | **`2022-10-05`** | Official table specifically lists Pixel 4 and Pixel 4 XL. This is the newest Pixel 4 Android 13 build identified in that table; final flame catalog ordering/variant selection remains to be checked by the user behind the gate. |

The `.B2` build is commonly described as a February 2023 final release in secondary search results. That is **not proof of a February 2023 SPL**: Google's official table says October 5, 2022. Google's image pages explicitly distinguish release date from SPL [R1–R3]. Do not represent this as a currently security-supported Android release.

| Required artifact record | Android 11 candidate | Android 13 candidate |
| --- | --- | --- |
| Official flame factory ZIP URL | **Not accessible/verified** | **Not accessible/verified** |
| Official factory ZIP published SHA-256 | **Not accessible/verified** | **Not accessible/verified** |
| Official flame full OTA ZIP URL | **Not accessible/verified** | **Not accessible/verified** |
| Official full OTA ZIP published SHA-256 | **Not accessible/verified** | **Not accessible/verified** |
| Local complete ZIP / digest match | **Not obtained** | **Not obtained** |
| Stock `boot.img` / actual header | **Not obtained/inspected** | **Not obtained/inspected** |

No download filenames, direct image URLs or shortened hash suffixes from third-party catalogs are promoted to trusted metadata here. A filename suffix is not a complete published SHA-256. A build-table entry proves build identity, not the availability or authenticity of a particular ZIP.

## 2. User action necessary to close the acquisition gate

1. Personally open Google's [factory images page](https://developers.google.com/android/images) and [full OTA page](https://developers.google.com/android/ota). Read the terms, restrictions and destructive-operation warnings. **Only the user may decide to acknowledge these terms.** Continuing host research is not acknowledgement on their behalf.
2. If the user agrees, use the page's acknowledgement control and locate **Pixel 4 (`flame`)**, not Pixel 4 XL (`coral`), Pixel 4a (`sunfish`) or a newer Pixel. Confirm the exact two build IDs above and any regional/carrier qualifiers. Check which build is actually the final flame Android 13 entry.
3. Supply a transcription or saved view of each selected official row: device, build, release label/date, complete ZIP filename, official link URL and full **64-hex-character published SHA-256**, plus page URL and capture date. Preserve factory and OTA records separately; they have different hashes.
4. Agree on download scope and internal-host destination/free-space budget before acquiring large files. The user can download through Google's page personally and provide the approved internal path. Alternatively a later agent needs explicit acquisition permission after user acknowledgement; this task has neither downloaded files nor promised to do so automatically.
5. Preserve the original ZIPs unchanged. Keep proprietary artifacts out of public commits/releases. Google restricts use to the user's personal device and prohibits disassembly, decompilation, reverse engineering, modification and redistribution except as allowed by the applicable license [R1, R2]. **Before boot-header extraction or other inspection, confirm that the intended inspection is permitted by the applicable terms; acknowledgement alone does not establish that permission.** Do not infer permission for proprietary code analysis from AOSP tool licensing.

User acknowledgement is required for access, but it is not authorization to flash, sideload, wipe, change slots, relock or operate on the phone.

## 3. Offline verification and archive inspection plan

Perform only after user acquisition, approval of the internal paths and inspection scope. No phone is needed. Treat all archive members as data, never executable instructions.

### A. Authenticate the original download

- Confirm the input is an ordinary complete ZIP in the approved internal directory, not a block device, external-drive path or symlink into one. Verify sufficient space for the ZIP, selected extracted members and reports; do not expand every filesystem image unnecessarily.
- Calculate SHA-256 with the host's existing trusted checksum tool. Compare **all 64 hexadecimal characters** against the independently captured official row for that exact ZIP. For example, `sha256sum -- '/approved/internal/path/exact-selected.zip'` is a future host-only checksum operation, not an instruction executed here.
- Stop for missing published hash, mismatch, partial download, wrong device/build or unverifiable download origin. Recomputing a local digest twice proves consistency, not official authenticity. ZIP CRC checks also do not prove authenticity.
- Record exact filename, byte count, source row/URL, expected and observed digest, verification date and verifier/tool version. Preserve the source-page evidence offline alongside the file so later recovery does not depend on network access.

### B. List and validate before extracting

- List the archive using an existing trusted host ZIP library/tool; reject absolute member paths, `..` path components, symlinks, duplicate names, unusual executable members and unreasonable compressed/uncompressed sizes. Use a fresh internal scratch directory with no automatic execution. Select members explicitly, do not perform blind recursive extraction.
- Test ZIP CRC/integrity with a trusted tool after the official digest matches, subject to disk/CPU limits. Record that CRC is only an additional integrity check.
- For a factory ZIP, expect to inspect an outer bundle containing scripts, bootloader/radio files and an inner `image-…zip`; **actual member names and layout must be discovered, not assumed**. Read any `flash-all.sh`, `.bat` or related files only as escaped/plain text with an existing viewer. Never execute, source, chmod for execution, or run tools supplied in the bundle. Review wipe flags, partition writes, version requirements, reboot/slot behavior and external commands without invoking them.
- Inspect `android-info.txt` in the inner image ZIP if present. Record product and bootloader/radio requirements as declared by that bundle. A shared coral/flame source tree does not authorize using a coral recovery bundle.
- Extract only the selected inner ZIP and its `boot.img` into fresh regular files after validating names and size budgets. Optionally select `dtbo.img`, `vbmeta.img` and `vbmeta_system.img` for permitted metadata inspection; do not mount filesystem images. Hash selected members and link them to the already authenticated parent ZIP. Member hashes are local chain-of-custody records, not separately Google-published hashes.
- For full OTA, inspect `META-INF/com/android/metadata` (or the actually present metadata equivalent) as data, including product, target build, security patch, timestamps and any downgrade/precondition flags. Record `payload_properties.txt` if present. Do not run `update-binary` or payload contents. Payload extraction is a separate audited-tool/resource task; prefer the factory ZIP for obtaining a stock boot-header reference without introducing a payload parser.

## 4. Stock boot-header extraction approach

**Not yet performed; actual stock header values are unknown.** Use the authenticated matching Android 11 factory `boot.img` as the first comparison baseline. Keep Android 13 separate, not a replacement justified solely by being newer.

Google's tagged Android 11 shared coral/flame `BoardConfig-common.mk` specifies base `0x00000000`, page size `4096`, `BOARD_BOOT_HEADER_VERSION := 2`, DTB inclusion in boot, recovery-as-boot and A/B OTA [R6]. These are **source configuration expectations**, not measured values in an official factory image or on this phone. This evidence supports inspecting legacy header v2 first, rather than assuming header v3/v4 merely because the installed OS is Android 11/13. It does not establish every offset or prove a U-Boot payload acceptable.

After terms/inspection approval:

1. Read only the initial bytes of `boot.img`; require Android boot magic `ANDROID!` and sufficient length. Decode little-endian integers explicitly; do not use host-native endianness/alignment. Header version is the 32-bit field at byte offset **40** in the Android boot layouts [R4, R5]. Reject unsupported/truncated layouts rather than guessing.
2. Select the layout from the actual version. For v0–v2 record kernel/ramdisk/second sizes and load addresses, tags address, page size, combined command-line fields, product name and encoded OS version/patch field. For v1/v2 also record header size and recovery-DTBO size/file offset; for v2 record DTB size/load address [R4]. Do not interpret v3/v4 fields with the v2 layout.
3. Validate every calculated file range against the actual file length before copying components. For legacy layouts the header occupies a page; component ranges use page-aligned sizes. Explicitly validate page size, header-size bounds, all additions and declared recovery-DTBO offsets. Report trailing padding/AVB metadata rather than treating it as kernel data or stripping it silently.
4. Prefer a small bounds-checked reader for a **metadata-only** report, or a separately obtained, audited and pinned AOSP `unpack_bootimg.py` tool. Never execute an unpacking/flashing script from the recovery archive. R5 is an Android 11 reference implementation, not a blanket endorsement for untrusted inputs: review its bounds checks, version support, dependencies and endian handling before any use. Tool provenance/pinning belongs to the source-provenance owner.
5. Preserve raw header bytes and a human-readable report, with source ZIP/boot-image hashes and parser identity. If components are extracted, preserve the original boot image and hash each extracted component; do not decompress or execute proprietary code to obtain the header report.
6. The header's encoded patch field provides **year and month**, not the day; use the official build table/OTA metadata for exact SPL [R3, R5]. Header load addresses encode base-plus-offset relationships; they do not independently recover a unique original `mkbootimg --base` choice.
7. Compare any later RAM candidate's header, component layout, DTB packaging, size, load addresses and entry assumptions with stock and the audited flame boot chain. A match is evidence for packaging, **not proof of temporary-boot acceptance or storage isolation**. In particular, U-Boot link address and Android header load address are distinct quantities. Do not fix an apparent mismatch by intuition, flash boot, erase DTBO or disable verification.

## 5. Version/SPL and rollback uncertainty

- Handoff reports prior `RQ3A.211001.001`, unlocked bootloader and slot `a`; none were rechecked here. Current bootloader/radio versions, post-unlock partition state, rollback indices and inactive-slot health remain unknown. A matching old build may still be rejected after intervening firmware changes.
- AOSP describes rollback protection as tracking versions in tamper-evident storage, typically per partition [R7]. SPL, build ID, OTA timestamp, AVB rollback index and bootloader/radio version are related but **not interchangeable**. An unlocked bootloader is not evidence that every firmware downgrade or OTA precondition will be allowed.
- Google's current special rollback instructions name Pixel 6/8 and Pixel 10, not flame [R1]. Do not apply their inactive-slot bootloader procedures to Pixel 4. Absence of a flame warning is not proof of safe downgrades.
- Installing Android 13 can change bootloader, radio, vendor/kernel-module compatibility and rollback state. Do not advance firmware just to prepare a Linux experiment, mix Android 11 boot with Android 13 vendor casually, or promise a return to Android 11 afterward.
- Before approving either restoration version, inspect the acquired bundle's declared requirements and OTA preconditions; obtain authoritative flame-specific rollback constraints if available, then compare them with later separately authorized device observations. **No safe downgrade determination has been made.**

## 6. Recovery hierarchy and hard gates

### Planned hierarchy (hardware actions require separate approval)

1. After a storage-inert RAM experiment, exit to Google's bootloader and attempt normal stock boot without partition or slot changes. Official powered-off flame key sequence: hold **Volume Down**, then hold **Power** [R8]. This is documented, not tested here; a reliable reset-from-hang timing remains unresolved.
2. If stock recovery is usable and persistent firmware repair is approved, Google's full OTA route is described as restoring corresponding firmware without requiring a wipe or bootloader unlock [R1, R2]. It still writes firmware, requires valid version/product/preconditions and is not guaranteed to repair arbitrary custom layouts or preserve previously erased data.
3. If factory restoration is necessary, treat it as destructive: Google warns that factory-image installation erases all device data [R1]. The entire appropriate flame bundle, verified hash and reviewed instructions must be available first. Reading bundled scripts is not approval to execute them.
4. If Google's bootloader is inaccessible, stop and escalate. No verified flame low-level service/EDL recovery path is established. Do not use unknown programmer binaries or critical-partition experiments.

### Exit criteria before calling recovery preparation complete

- [ ] User personally reviewed/acknowledged applicable terms and approved acquisition/inspection scope.
- [ ] Correct official flame factory bundle and suitable full OTA fallback acquired completely on approved internal storage; official rows/URLs/full SHA-256 evidence retained offline.
- [ ] Original ZIPs match official SHA-256; archive integrity/member checks pass; selected recovery version explicitly chosen rather than silently upgraded.
- [ ] Bundle requirements and bundled scripts reviewed as data; tool provenance and later recovery instructions reviewed without executing bundle scripts.
- [ ] Stock boot-header report obtained from authenticated matching image; candidate packaging and storage-inert behavior independently audited.
- [ ] Version/SPL/rollback uncertainty resolved enough for the selected recovery path; no presumed healthy slot B, unconditional downgrade, or mixed-firmware fallback.
- [ ] Later approved session reconfirms phone identity, bootloader access/version, slot state, recovery access and an attended exit/reset procedure; host platform-tools/cable/power readiness verified then, not by this task.
- [ ] Separate explicit approval for the exact attended temporary test. No flashing fallback if RAM boot fails.

**Current gate state: blocked at acquisition, authenticity verification, stock-header inspection, rollback compatibility and hardware exit-path validation.** Host research completion is not recovery readiness; verified local artifacts alone would establish artifact readiness, not a tested hardware restoration path.

Do not relock over custom images, switch slots speculatively, erase DTBO, alter `super`, disable AVB/verity or wipe userdata to make the first experiment work. Any persistent repair or relock requires a new approved restoration plan; Google's generic relock recommendation is not authorization to relock during development.

## Sources

Retrieved/searched 2026-12-15. Official gated pages were read only up to the acknowledgement boundary.

- **R1:** [Google factory images](https://developers.google.com/android/images): terms gate, licensing restrictions, factory wipe warning, preference for full OTA, release-date/SPL distinction and device-specific rollback notices.
- **R2:** [Google full OTA images](https://developers.google.com/android/ota): terms gate, licensing restrictions and no-wipe/no-unlock restoration description.
- **R3:** [AOSP build numbers](https://source.android.com/docs/setup/reference/build-numbers): directly retrieved rows for `RQ3A.211001.001` and `TP1A.221005.002.B2` with tags, device lists and exact SPL.
- **R4:** [AOSP boot image header](https://source.android.com/docs/core/architecture/bootloader/boot-image-header): version-specific structures and physical load-address semantics.
- **R5:** [AOSP Android 11 unpacking reference](https://android.googlesource.com/platform/system/tools/mkbootimg/+/refs/tags/android-11.0.0_r46/unpack_bootimg.py): source read, not executed; header/version selection, page-aligned component ranges and month-only patch decoding.
- **R6:** [AOSP Android 11 coral/flame common board configuration](https://android.googlesource.com/device/google/coral/+/refs/tags/android-11.0.0_r46/BoardConfig-common.mk): retrieved source (Gitiles response was base64 text), not executed; header v2, base 0, 4096-byte pages, DTB-in-boot and recovery-as-boot expectations. Not an official ZIP measurement or source-manifest pin.
- **R7:** [AOSP verified boot / rollback protection](https://source.android.com/docs/security/features/verifiedboot/verified-boot): cryptographic verification and per-partition rollback protection background, not a flame-specific rollback policy.
- **R8:** [AOSP bootloader key combinations](https://source.android.com/docs/setup/reference/fastboot-keys): powered-off flame keys, not a tested hung-device reset recipe.
