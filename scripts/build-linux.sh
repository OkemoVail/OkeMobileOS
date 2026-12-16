#!/usr/bin/env bash
# Host-only compiler/source validation. Outputs MUST NOT be booted or flashed.
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
src="$root/sources/linux-sm8150"
base="$root/build/linux-sm8150"
pin=8e126dbc4044ef2cec3ebe5754ddb05faa554af6
mode=${1:-minimal}
jobs=${JOBS:-4}
seconds=${BUILD_SECONDS:-900}
[[ "$jobs" =~ ^[1-4]$ ]] || { echo 'JOBS must be 1..4' >&2; exit 2; }
[[ "$seconds" =~ ^[0-9]+$ ]] && (( seconds >= 1 && seconds <= 900 )) || exit 2
[[ $(git -C "$src" rev-parse HEAD) == "$pin" ]] || exit 2
[[ -z $(git -C "$src" status --porcelain --untracked-files=no) ]] || {
    echo 'Tracked source changes require a separately recorded build.' >&2; exit 2;
}
export PATH="$base/host-tools/local/bin:$PATH"
export KBUILD_BUILD_USER=okemos KBUILD_BUILD_HOST=host-validation
export KBUILD_BUILD_TIMESTAMP='Tue Dec 15 00:00:00 UTC 2026'
export KBUILD_BUILD_VERSION=1
unset LDFLAGS
for tool in clang ld.lld llvm-ar llvm-nm llvm-objcopy llvm-objdump llvm-readelf llvm-strip bc; do
    command -v "$tool" >/dev/null
done
case "$mode" in
    baseline-config)
        out="$base/baseline"
        mkdir -p "$out"
        cp "$base/config-postmarketos-qcom-sm8150.aarch64" "$out/.config"
        timeout --signal=TERM --kill-after=10s 120s make -C "$src" O="$out" ARCH=arm64 LLVM=1 -j"$jobs" olddefconfig
        ;;
    minimal)
        out="$base/minimal"
        mkdir -p "$out"
        timeout --signal=TERM --kill-after=10s 120s make -C "$src" O="$out" ARCH=arm64 LLVM=1 -j"$jobs" tinyconfig
        "$src/scripts/config" --file "$out/.config" --enable ARCH_QCOM
        timeout --signal=TERM --kill-after=10s 120s make -C "$src" O="$out" ARCH=arm64 LLVM=1 -j"$jobs" olddefconfig
        sha256sum "$out/.config"
        timeout --signal=TERM --kill-after=10s "${seconds}s" make -C "$src" O="$out" ARCH=arm64 LLVM=1 -j"$jobs" Image qcom/sm8150-google-flame.dtb
        ;;
    *) echo 'Usage: build-linux.sh [minimal|baseline-config]' >&2; exit 2 ;;
esac
sha256sum "$out/.config"
echo 'HOST VALIDATION ONLY: artifacts are not approved for phone use.'
