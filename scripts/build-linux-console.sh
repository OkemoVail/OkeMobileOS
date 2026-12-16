#!/usr/bin/env bash
# Host-only experimental compile. Never boot/flash these outputs.
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
src="$root/sources/linux-sm8150"
out="$root/build/linux-sm8150/console"
pin=8e126dbc4044ef2cec3ebe5754ddb05faa554af6
jobs=${JOBS:-4}
seconds=${BUILD_SECONDS:-900}
[[ "$jobs" =~ ^[1-4]$ ]] || exit 2
[[ "$seconds" =~ ^[0-9]+$ ]] && (( seconds >= 1 && seconds <= 900 )) || exit 2
[[ $(git -C "$src" rev-parse HEAD) == "$pin" ]] || exit 2
[[ -z $(git -C "$src" status --porcelain --untracked-files=no) ]] || exit 2
export PATH="$root/build/linux-sm8150/host-tools/local/bin:$PATH"
export KBUILD_BUILD_USER=okemos KBUILD_BUILD_HOST=host-validation
export KBUILD_BUILD_TIMESTAMP='Tue Dec 15 00:00:00 UTC 2026' KBUILD_BUILD_VERSION=1
unset LDFLAGS
for tool in clang ld.lld llvm-ar llvm-nm llvm-objcopy llvm-objdump llvm-readelf llvm-strip bc python3; do
    command -v "$tool" >/dev/null
done
mkdir -p "$out"
exec > >(tee "$out/build.log") 2>&1
make_args=(-C "$src" O="$out" ARCH=arm64 LLVM=1 -j"$jobs")
timeout --signal=TERM --kill-after=10s 120s make "${make_args[@]}" defconfig
cp "$out/.config" "$out/defconfig.resolved"
# Remove unrelated architectures and baseline module selections, not promote
# the hundreds of baseline modules into built-in drivers when MODULES=n.
python3 - "$out/.config" "$src/scripts/config" <<'PY'
import pathlib, re, subprocess, sys
p = pathlib.Path(sys.argv[1])
symbols = []
for line in p.read_text().splitlines():
    m = re.fullmatch(r'CONFIG_(\w+)=(y|m)', line)
    if m and (m[2] == 'm' or (m[1].startswith('ARCH_') and m[1] != 'ARCH_QCOM')):
        symbols += ['--disable', m[1]]
subprocess.run([sys.argv[2], '--file', str(p), *symbols], check=True)
PY
cp "$out/.config" "$out/defconfig.pruned"
bash "$src/scripts/kconfig/merge_config.sh" -m -O "$out" "$out/.config" "$root/configs/linux-console-experimental.config"
timeout --signal=TERM --kill-after=10s 120s make "${make_args[@]}" olddefconfig
python3 - "$out/.config" "$out/config-audit.json" <<'PY'
import json, pathlib, re, sys
values = dict(re.findall(r'^CONFIG_(\w+)=(.*)$', pathlib.Path(sys.argv[1]).read_text(), re.M))
required = '''ARCH_QCOM BLOCK BLK_DEV_INITRD DEVTMPFS TMPFS BINFMT_ELF TTY SERIAL_QCOM_GENI SERIAL_QCOM_GENI_CONSOLE PINCTRL_SM8150 SM_GCC_8150 QCOM_RPMH QCOM_RPMHPD REGULATOR_QCOM_RPMH INTERCONNECT_QCOM_SM8150 THERMAL THERMAL_OF CPU_THERMAL QCOM_TSENS QCOM_SPMI_ADC_TM5 QCOM_SPMI_TEMP_ALARM QCOM_SPMI_ADC5 DRM DRM_SIMPLEDRM DRM_FBDEV_EMULATION FRAMEBUFFER_CONSOLE USB USB_GADGET USB_DWC3 USB_DWC3_QCOM USB_DWC3_GADGET USB_ROLE_SWITCH PHY_QCOM_USB_SNPS_FEMTO_V2 USB_CONFIGFS USB_CONFIGFS_ACM USB_G_SERIAL U_SERIAL_CONSOLE TYPEC TYPEC_TCPM TYPEC_QCOM_PMIC BATTERY_QCOM_FG CHARGER_QCOM_SMB2'''.split()
forbidden = '''MODULES NET EFI ACPI PCI SCSI MMC ATA NVME_CORE BLK_DEV_NVME MTD NVMEM_SYSFS BLK_DEV_LOOP BLK_DEV_RAM BLK_DEV_NBD VIRTIO_BLK BLK_DEV_BSG_COMMON BLK_DEV_BSGLIB BLK_DEV_INTEGRITY BLK_DEV_WRITE_MOUNTED MD BLK_DEV_DM SWAP HIBERNATION REMOTEPROC USB_STORAGE USB_UAS USB_F_MASS_STORAGE USB_CONFIGFS_MASS_STORAGE USB_MASS_STORAGE USB_G_MULTI USB_G_ACM_MS USB_GADGET_TARGET USB_CONFIGFS_F_TCM USB_DWC3_HOST USB_DWC3_DUAL_ROLE'''.split()
forbidden += ['USB_DWC2', 'USB_MUSB_HDRC', 'USB_CHIPIDEA', 'USB_ISP1760']
bad = {s: values.get(s, 'n') for s in forbidden if values.get(s, 'n') != 'n'}
bad.update({s: values.get(s, 'n') for s in required if values.get(s) != 'y'})
# Inspect resolved symbol families too: dependency selects must not defeat n.
family = r'(SCSI.*|MMC.*|ATA|SATA.*|PATA.*|NVME(?:_.*)?|BLK_DEV_NVME.*|EFI.*|PHY_.*UFS.*|USB_.*HCD|USB_.*MASS_STORAGE.*)'
# SCSI_MOD is a hidden tristate defaulting y even for SCSI=n with BLOCK=y.
# drivers/scsi/Makefile gates actual scsi_mod.o on CONFIG_SCSI, not SCSI_MOD.
exceptions = ['USB_ARCH_HAS_HCD', 'SCSI_MOD']
bad.update({s: v for s, v in values.items() if v in ('y', 'm') and re.fullmatch(family, s) and s not in exceptions})
if values.get('INITRAMFS_SOURCE') != '""':
    bad['INITRAMFS_SOURCE'] = values.get('INITRAMFS_SOURCE')
report = dict(status='passed' if not bad else 'failed', required_y=required,
              forbidden=forbidden, forbidden_family_regex=family, family_exceptions=exceptions,
              retained_block=True, embedded_initramfs=False, violations=bad,
              enabled_symbols={s: v for s, v in values.items() if v in ('y', 'm')})
pathlib.Path(sys.argv[2]).write_text(json.dumps(report, indent=2) + '\n')
if bad:
    raise SystemExit('Resolved configuration violations: ' + repr(bad))
print('Resolved configuration negative/positive checks passed; NOT a runtime safety proof.')
PY
sha256sum "$out/.config"
date -u +'%Y-%m-%dT%H:%M:%SZ' > "$out/compile-start.txt"
set +e
timeout --signal=TERM --kill-after=10s "${seconds}s" make "${make_args[@]}" Image qcom/sm8150-google-flame.dtb
status=$?
set -e
date -u +'%Y-%m-%dT%H:%M:%SZ' > "$out/compile-end.txt"
printf '%s\n' "$status" > "$out/compile-status.txt"
(( status == 0 )) || exit "$status"
sha256sum "$out/.config" "$out/arch/arm64/boot/Image" "$out/arch/arm64/boot/dts/qcom/sm8150-google-flame.dtb" "$out/vmlinux" > "$out/SHA256SUMS"
llvm-readelf -h "$out/vmlinux" > "$out/vmlinux-elf-header.txt"
echo 'EXPERIMENTAL HOST BUILD ONLY: no hardware boot approval or runtime safety claim.'
