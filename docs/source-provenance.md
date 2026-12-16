# okemOS flame source provenance

Verified on **2026-12-15**, host-only. This document and `manifests/sources.json` close source-identification gaps in `docs/pixel4-bringup-research.md`; they do not establish a bootable or storage-inert build. No hardware, USB, external-drive, mount, elevated-privilege, build, install, flash or partition operations were performed. No terms were accepted. Recovery preparation belongs to a separate document.

## Result

- **Current pmaports snapshot verified:** `e7cd2512e0039f544cfc2f2cec44ae22b2095fff`, observed `main`/HEAD at `https://gitlab.nura.eco/nura/pmaports.git`. Exact flame device metadata, kernel recipe/config/patches and firmware recipe/initramfs file list were retrieved by ordinary Git.
- **Packaged kernel source verified:** annotated tag `v7.0.0-sm8150`, tag object `6c8b3f916cff0aec9f43de82d11a2dd196bef9e4`, peeled commit `8e126dbc4044ef2cec3ebe5754ddb05faa554af6`. The flame Linux DTS exists at that commit and was retrieved.
- **U-Boot verified:** `andrew/google-flame` resolves to `0c42ac323aea8368b0624e405ded403351022df2`; flame configuration, phone configuration/environment, generic defconfig and flame DTS were fetched at the immutable commit.
- **AOSP tool verified:** `platform/system/tools/mkbootimg` main resolved to `d2bb0af5ba6d3198a3e99529c97eda1be0b5a093`. The tool, GKI helper, unpacker, build metadata and boot-header definitions were retrieved at that commit. This is a source pin, not a tested flame toolchain selection.

All file SHA-256 values in the manifest were calculated over actual retrieved source bytes. Package source archive SHA-512 values are explicitly **declared but not archive-verified**. No kernel, firmware or boot image archive was downloaded. Git object IDs/content hashes establish identity, not independent maintainer-signature authentication or hardware compatibility.

## Access method and boundaries

The normal GitLab REST API and raw-file web routes on `gitlab.postmarketos.org` and `gitlab.nura.eco` returned Anubis challenge HTML, not source or JSON. No challenge was solved, protection bypassed, authentication forged or alternate protected origin sought.

The documented public HTTPS Git interface worked directly: `git ls-remote` on the Nura pmaports repository returned the snapshot above; the old SM8150 repository URL redirected normally to `https://gitlab.nura.eco/soc/qualcomm-sm8150/linux.git/`. A bare, shallow fetch with protocol v2 and `--filter=tree:0 --depth=1` retrieved commit metadata; Git's normal promisor-object retrieval then fetched only the trees/blobs needed for selected files. No full clone or checkout was made. Temporary caches are under `/tmp/opencode/okemos-pmaports-provenance` and `/tmp/opencode/okemos-kernel-provenance`; the initially inspected object stores were approximately 0.48 MB and 3.26 MB respectively (later selected pmaports files add a small amount). Small raw metadata/source snapshots also remain under `/tmp/opencode/okemos-*`; they are disposable, not permanent project artifacts.

The U-Boot public GitLab.com API and AOSP Gitiles JSON/TEXT interfaces worked without authentication. Gitiles TEXT responses were base64-decoded before hashing. U-Boot local SHA-256 calculations matched the API's `content_sha256` fields.

## Branding: an actual rename, not an unexplained fork

The first-party [Project rebrand: Nura announcement](https://postmarketos.org/blog/2026/09/27/nura-rename/), dated **September 27, 2026**, explicitly says that the operating system formerly known as postmarketOS is now Nura. It explains that user-facing string changes will take time. Thus the Nura branding on `pkgs.postmarketos.org` is consistent with the project announcement, not evidence by itself of an unrelated fork or compromised package index.

Preserve literal source identities: this snapshot still calls packages `postmarketos-base`, `linux-postmarketos-qcom-sm8150`, etc.; package recipes still contain postmarketOS URLs. Do not invent renamed packages or mechanically change source URLs. The verified current pmaports Git namespace is `nura/pmaports`. The archived [GitLab.com SM8150 project API](https://gitlab.com/api/v4/projects/sm8150-mainline%2Flinux) explicitly identifies the moved source destination. Old indexed content and old namespaces are not immutable provenance for today's package.

## Exact current flame device package

Paths in the pinned pmaports snapshot:

- `device/testing/device-google-flame/APKBUILD` (855 bytes; blob `2aa9a6c3ffa309e08a9b2a4741300a4894df1b74`).
- `device/testing/device-google-flame/deviceinfo` (845 bytes; blob `8990d4faa9b8062271ee3adcdbfaa3df312b6db5`).

These are **testing** category files. The [binary package index](https://pkgs.postmarketos.org/package/main/postmarketos/aarch64/device-google-flame) is useful discovery metadata, but its `-dirty` commit does not prove which pmaports snapshot built the published binary. Our source snapshot is verified independently; its correspondence to that binary build remains unresolved.

### APKBUILD (verbatim)

```sh
# Reference: <https://postmarketos.org/devicepkg>
# Co-Maintainer: Vladimir Muromskii <vmuromskii@ya.ru>
maintainer="Andrew Gigena <mail@andrewgigena.dev>"
pkgname=device-google-flame
pkgdesc="Google Pixel 4"
pkgver=1
pkgrel=1
url="https://postmarketos.org"
license="MIT"
arch="aarch64"
options="!check !archcheck"
depends="
	alsa-ucm-conf-qcom-sm7150
	firmware-google-flame
	hexagonrpcd
	linux-postmarketos-qcom-sm8150
	make-dynpart-mappings
	msm-firmware-loader
	postmarketos-base
	systemd-boot
	soc-qcom
	soc-qcom-modem
	soc-qcom-qbootctl
"
makedepends="devicepkg-dev"

source="
	deviceinfo
"

build() {
	devicepkg_build $startdir $pkgname
}

package() {
	devicepkg_package $startdir $pkgname
}

sha512sums="
458f238284bbbabaedae4d4176439e1919a20d614062af50acd843287d65312621d3d38432f27782255afd97808b24c756352f1ec56ded2e33ce13e027793c0f  deviceinfo
"
```

### deviceinfo (verbatim; source data, not executable instructions)

```sh
# Reference: <https://postmarketos.org/deviceinfo>
# Please use double quotes only. You can source this file in shell
# scripts.

deviceinfo_format_version="0"
deviceinfo_name="Google Pixel 4"
deviceinfo_manufacturer="Google"
deviceinfo_codename="google-flame"
deviceinfo_year="2019"
deviceinfo_arch="aarch64"

# Device related
deviceinfo_chassis="handset"
deviceinfo_drm="true"

# Bootloader related
deviceinfo_flash_method="fastboot"
deviceinfo_getty="ttyMSM0;115200"
deviceinfo_boot_filesystem="fat32"
deviceinfo_dtb="qcom/sm8150-google-flame"

# Required for devices using UFS as storage (instead of e.g. eMMC)
deviceinfo_rootfs_image_sector_size="4096"

# Load super partitions
deviceinfo_super_partitions="/dev/sda14 /dev/sda14"

# Google Inc. Nexus/Pixel Device (tether)
deviceinfo_usb_idVendor="0x18d1"
deviceinfo_usb_idProduct="0x4ee3"
```

The actual downloaded deviceinfo SHA-512 matches the APKBUILD declaration. `deviceinfo_super_partitions` repeats the same path twice; preserve this observation rather than silently correcting it or guessing A/B partition semantics. These device paths are phone-package assumptions, **not host drive identities**, and were not accessed. FAT32/4096-sector/EFI metadata describes the packaging baseline, not a fully audited rootfs layout. No header/base/kernel-offset/page-size parameters are supplied here, so this package does not validate the earlier indexed U-Boot boot-image recipe.

## Kernel: package revision versus repository default

At the pmaports pin, `device/testing/linux-postmarketos-qcom-sm8150/APKBUILD` sets `pkgver=7.0.0`, `pkgrel=3`, `_tag="v$pkgver-sm8150"` and downloads `linux-v7.0.0-sm8150.tar.gz` from the maintained repository. The [package index](https://pkgs.postmarketos.org/package/main/postmarketos/aarch64/linux-postmarketos-qcom-sm8150) also reports `7.0.0-r3` but no useful build commit.

Normal Git ref advertisement and a filtered tag fetch verified:

| Role | Ref/object | Verified value |
| --- | --- | --- |
| Package source | `v7.0.0-sm8150` annotated tag object | `6c8b3f916cff0aec9f43de82d11a2dd196bef9e4` |
| Package source commit | Peeled tag target | `8e126dbc4044ef2cec3ebe5754ddb05faa554af6` |
| Current repository default | `HEAD -> refs/heads/sm8150/6.17` | `6963e3800a8e8059c5f01b01dd8e2a5e6a28209a` |
| Old GitLab.com/default legacy branch | `sm8150/6.14` | `defb39db31e6e2de8d7319c77ad697f9581070bd` |

**Do not build default HEAD as a substitute for the package tag.** The tag's Makefile declares `VERSION=7`, `PATCHLEVEL=0`, `SUBLEVEL=0`; the tag annotation says “Release based on 7.0.0”. No signed-tag validation was performed.

Retrieved package inputs, each hash-recorded in the manifest:

- `config-postmarketos-qcom-sm8150.aarch64` (252,764 bytes).
- `0001-enable-ufs.patch`: affects **Xiaomi cepheus**, not flame.
- `0002-libbpf-Fix-UAF-in-strset__add_str.patch`: shared host/build-side BPF fix.
- `0003-xiaomi-vayu-fix-otg.patch`: affects **Xiaomi vayu**, not flame.

All four local input SHA-512 calculations matched their APKBUILD declarations. The archive's declared SHA-512 is recorded separately without asserting that downloaded archive bytes match it. Replacing a tag-named archive URL with a commit-named archive may change archive bytes; do not carry the old archive checksum over blindly.

`arch/arm64/boot/dts/qcom/sm8150-google-flame.dts` was retrieved at the package-source commit (34,849 bytes; SHA-256 `12d8c7aa02815ec42a0a9e87868d964d6fb507c00c96060332dfc079d046b6ad`). This closes the current-fork DTS existence gap, not upstream completeness or peripheral validation. It differs from the pinned U-Boot DTS (34,704 bytes); do not assume those trees are interchangeable.

The package config enables `CONFIG_EFI_ZBOOT`, EFI runtime/capsule facilities, UFS drivers and USB configfs mass storage. Its recipe installs EFI/gzip kernel outputs, modules and SM8150 DTBs. These are useful provenance findings and **reasons not to treat the stock package config as storage-inert**. An actual no-write config/initramfs audit remains required; no build or patch application was performed.

## Firmware provenance and limited initramfs evidence

`device/testing/firmware-google-flame/APKBUILD` sets `3-r0`, proprietary license and source commit `f25f967d19a2f5cee5906bfce313ce734007a6be`. Public Git ref advertisement on `https://gitlab.nura.eco/andrewgigena/firmware-google-flame.git` independently returned that exact commit for HEAD/master. Firmware contents and licensing text were **not downloaded or authenticated**; do not redistribute based on the package recipe alone.

The recipe explicitly installs Wi-Fi/Bluetooth/GPU/ADSP/CDSP/modem/SLPI/IPA/Venus/WLAN firmware paths and installs `30-gpu-firmware.files` under `/usr/share/mkinitfs/files/`. The retrieved file lists:

```text
/usr/lib/firmware/qcom/a630_gmu.bin
/usr/lib/firmware/qcom/a630_sqe.fw
/usr/lib/firmware/qcom/a640_gmu.bin
/usr/lib/firmware/qcom/sm8150/google/flame/a640_zap.mbn.zst
```

Its calculated SHA-512 matches the recipe. This establishes a specific GPU firmware initramfs inclusion list, **not** the behavior of `msm-firmware-loader`, `make-dynpart-mappings`, modem services, `soc-qcom-qbootctl`, devicepkg helpers or the complete initramfs. Those dependencies remain an explicit audit blocker before RAM-only Linux boot.

## U-Boot exact source pin

The [public branch API](https://gitlab.com/api/v4/projects/71978714/repository/branches/andrew%2Fgoogle-flame) returned commit `0c42ac323aea8368b0624e405ded403351022df2`, committed 2025-07-31, “Add support for Google Pixel 4 (google-flame)”. Every selected file was then fetched through the public file API with that commit as `ref`, not the mutable branch:

- `configs/qcom_defconfig`.
- `board/qualcomm/qcom-phone.config` (**not** `configs/qcom-phone.config`; that guessed path returned 404).
- `board/qualcomm/sm8150-google-flame.config`.
- `board/qualcomm/qcom-phone.env`.
- `dts/upstream/src/arm64/qcom/sm8150-google-flame.dts`.

The flame config SHA-256 is `3af85fbdd35714d12ef4da48cba316bd822ef302afc69589d8b1cdf4c262c9cc`. It sets `CONFIG_TEXT_BASE=0x80080000`, the flame device tree and phone environment, but also flash, mass-storage and EFI update facilities. The environment SHA-256 is `e8ceb1969aabf7305c1d5c6c402591d7f7c54e47bda4a4a0a660d369b6d30eab`; its storage discovery/autoboot/export paths described in the earlier research remain unacceptable defaults for the proposed storage-inert experiment.

This is an **unmodified source baseline**, not an approved runtime image. No build, RAM-boot acceptance, console test, storage isolation or image-header compatibility was verified.

## AOSP mkbootimg provenance and dependencies

Canonical repository: [platform/system/tools/mkbootimg](https://android.googlesource.com/platform/system/tools/mkbootimg/). Gitiles [main commit JSON](https://android.googlesource.com/platform/system/tools/mkbootimg/+/refs/heads/main?format=JSON) resolved to `d2bb0af5ba6d3198a3e99529c97eda1be0b5a093`; root tree `c45163bf1cdb731e3bdd90d69d54c8e92004d673`. The root listing's `id` is a **tree ID**, not the commit ID. Commit metadata dates this main tip to 2025-03-02; do not invent a 2026 revision from the access date.

Retrieved and locally hashed: `mkbootimg.py`, `unpack_bootimg.py`, `gki/generate_gki_certificate.py`, `Android.bp`, `include/bootimg/bootimg.h`. The script supports legacy header versions and defaults `--header_version` to 0, but the right flame header remains unresolved pending stock-image comparison.

`mkbootimg.py` unconditionally imports `gki.generate_gki_certificate`; copying only the script can therefore fail even for legacy images. `Android.bp` includes that helper in `srcs` and declares `avbtool` as required. The helper shells out to `avbtool` when certificate generation is requested. The Python source otherwise imports standard-library modules. No external AVB source/executable was pinned or installed, and no host tool was overwritten. A future isolated tooling bundle must preserve the package-relative helper and explicitly pin any invoked external tool; this manifest is not a complete toolchain lockfile.

## Manifest semantics and remaining blockers

`manifests/sources.json` contains its own structural and status schema. `verified-source-pin` means an immutable source commit was directly observed, not that a full source archive/build was verified. `verified-ref-observation` is a dated observation of a mutable ref. `declared-not-downloaded` means a recipe checksum was inspected but corresponding archive bytes were not fetched. Unresolved items have no fabricated commit or digest.

Remaining work:

1. Published binary packages still lack a verified build-to-source mapping (`-dirty` index field); use source pins as a new reproducible baseline, not retroactive binary certification.
2. Kernel/firmware source archives and their published recipe SHA-512 values have not been downloaded/compared; full source closure needs a separately scoped resource budget.
3. Complete devicepkg/initramfs/boot-control/dynamic-mapping/firmware-loader behavior remains unaudited.
4. U-Boot and Linux require independently reviewed storage-inert configurations; source presence does not satisfy the RAM-only safety gate.
5. Flame Android boot-header layout, memory offsets and complete toolchain/dependency pins remain unresolved. No boot image was produced.
6. No maintainer signature verification or hardware support testing occurred. Recovery/device-specific readiness remains outside this document's ownership.
