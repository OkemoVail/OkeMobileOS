# Linux SM8150 host build progress

**2026-12-15: real LLVM ARM64 build succeeded. Host-only; DO NOT boot or flash these artifacts.** No phone, USB, firmware, drive, mount, partition or privileged operation was performed. In particular the Passport was not accessed. Neither this baseline nor the minimal configuration has been approved for hardware use.

## Exact sources and host tools

- Full kernel checkout: `sources/linux-sm8150/`, ordinary HTTPS Git from `https://gitlab.nura.eco/soc/qualcomm-sm8150/linux.git`, detached at **`8e126dbc4044ef2cec3ebe5754ddb05faa554af6`**. `rev-list --count HEAD` = 1; `--is-shallow-repository` = true. No default-HEAD substitution, filtered/partial source checkout, huge history, archive or firmware download.
- Kernel Makefile: version **7.0.0**; resulting Git build release **`7.0.0+`**. Makefile SHA-256 `1d96ad64640b8c57af88de577b7be0c822efff6a3eb9bacb3fcb6ccf0ee0dc17`; flame DTS SHA-256 `12d8c7aa02815ec42a0a9e87868d964d6fb507c00c96060332dfc079d046b6ad`, both matching the earlier provenance manifest.
- Original pmaports config and APKBUILD recovered with ordinary `git show` from the preserved cache at **`e7cd2512e0039f544cfc2f2cec44ae22b2095fff`**, path `device/testing/linux-postmarketos-qcom-sm8150/`. Copies in `build/linux-sm8150/`. Original config SHA-256 **`01a3f5d964b6e58547c8ba4a2b823051e474565014c74ef242da339d4864dd2d`**.
- Target compiler `/usr/bin/clang` **23.1.5**, linker `/usr/bin/ld.lld` **23.1.5**; system LLVM ar/nm/objcopy/objdump/readelf/strip. `LLVM=1` uses integrated assembler. Host compiler GCC **16.2.1 20260810**, GNU Make **4.4.1**, pahole **1.32**, libelf **0.197**, OpenSSL **4.1.1**. These are observed tool versions, not a hermetic toolchain lock.
- Missing `bc` solved with genuine **GNU bc 1.08.2**, HTTPS release archive `https://ftp.gnu.org/gnu/bc/bc-1.08.2.tar.gz`; downloaded bytes SHA-256 **`ae470fec429775653e042015edc928d07c8c3b2fc59765172a330d3d87785f86`**. Release-version and content pin, not independent signature authentication. Local executable SHA-256 `22b3ed8bf3d1f349989dc47e91f595f52a65b9b651ee8d6b776bb92079d639f8`. No fake calculator or system installation.

## Commands and results

Run from project root unless otherwise noted. Logs are retained under `build/linux-sm8150/`.

```sh
git init sources/linux-sm8150
git -C sources/linux-sm8150 remote add origin https://gitlab.nura.eco/soc/qualcomm-sm8150/linux.git
# The first identical fetch timed out at 300s, leaving a 161,232,414-byte temporary pack.
# Retry succeeded with a 900s timeout; no server protection challenge was encountered.
timeout --signal=TERM --kill-after=10s 900s git -C sources/linux-sm8150 \
  -c protocol.version=2 fetch --depth=1 --no-tags origin \
  8e126dbc4044ef2cec3ebe5754ddb05faa554af6
git -C sources/linux-sm8150 checkout --detach 8e126dbc4044ef2cec3ebe5754ddb05faa554af6
git --git-dir=/tmp/opencode/okemos-pmaports-provenance show \
  e7cd2512e0039f544cfc2f2cec44ae22b2095fff:device/testing/linux-postmarketos-qcom-sm8150/config-postmarketos-qcom-sm8150.aarch64 \
  > build/linux-sm8150/config-postmarketos-qcom-sm8150.aarch64
bash scripts/build-linux.sh baseline-config
bash scripts/build-linux.sh minimal
```

Fetch processes had a per-file `ulimit -f 8388608` guard. Both completed or were terminated and awaited; no detached background work remains. Git caches from provenance were preserved. The interrupted pack is retained rather than deleting unfamiliar files; Git reports it as garbage, not an object-integrity failure.

Local bc build, working directory `build/linux-sm8150/host-tools/`:

```sh
curl --fail --location --proto '=https' --max-time 60 --max-filesize 10485760 \
  --output bc-1.08.2.tar.gz https://ftp.gnu.org/gnu/bc/bc-1.08.2.tar.gz
tar -xzf bc-1.08.2.tar.gz
./bc-1.08.2/configure \
  --prefix=/home/okemo/Desktop/Projects/okemOS/build/linux-sm8150/host-tools/local \
  --without-readline
timeout --signal=TERM --kill-after=10s 90s make -j4
mkdir -p local/bin
cp bc/bc local/bin/bc
local/bin/bc --version
```

Configure intentionally ran out-of-source. An initial `make -C bc-1.08.2 -j4` failed because the generated Makefile is in the working directory; corrected `make -j4` succeeded. No `make install` was run.

### Original baseline configuration

`baseline-config` copies the original package config to `build/linux-sm8150/baseline/.config` and runs `make ARCH=arm64 LLVM=1 -j4 olddefconfig`. It succeeds, with `.config:3014:warning: symbol value 'm' invalid for TOUCHSCREEN_NT36672_SPI`. Normalized SHA-256 **`3f24a9db506db89844d2546786495e66a25896157eb652ad35b08d573c86f511`**. Only configuration tools were built for this baseline; no baseline Image was built. The original configuration remains write-capable and MUST NOT be booted.

### Minimal build actually performed

`minimal` uses an independent output directory, `build/linux-sm8150/minimal/`, and runs:

```sh
make -C sources/linux-sm8150 O="$PWD/build/linux-sm8150/minimal" ARCH=arm64 LLVM=1 -j4 tinyconfig
sources/linux-sm8150/scripts/config --file build/linux-sm8150/minimal/.config --enable ARCH_QCOM
make -C sources/linux-sm8150 O="$PWD/build/linux-sm8150/minimal" ARCH=arm64 LLVM=1 -j4 olddefconfig
timeout --signal=TERM --kill-after=10s 900s make -C sources/linux-sm8150 \
  O="$PWD/build/linux-sm8150/minimal" ARCH=arm64 LLVM=1 -j4 Image qcom/sm8150-google-flame.dtb
```

Script exports local bc PATH, `KBUILD_BUILD_USER=okemos`, `KBUILD_BUILD_HOST=host-validation`, `KBUILD_BUILD_TIMESTAMP='Tue Dec 15 00:00:00 UTC 2026'`, `KBUILD_BUILD_VERSION=1`, and unsets `LDFLAGS`. Jobs are restricted to 1–4, build timeout to at most 900 seconds; configuration calls each have a 120-second timeout. It verifies the pinned clean tracked source. The script does not download sources or enforce an aggregate disk quota: this session stayed far below the approved budget, and future runs must retain that ceiling.

**Chosen config SHA-256: `5bb43e5fde1cd7967880de8e430190809ebfb21451a1ba967a99ff95eabd6d9e`.** `ARCH_QCOM=y`, `SMP=y`, `OF=y`; `BLOCK`, `MODULES`, `EFI`, `USB_SUPPORT`, `BLK_DEV_INITRD` and `BPF_SYSCALL` disabled. These choices minimize build scope; they do NOT constitute a complete storage-inert audit, functional flame support or boot approval. A tiny kernel lacks the drivers/userspace needed for the intended phone system.

Build returned **0**, with roughly **43 seconds** from output Makefile creation to Image generation (13:55:20–13:56:03 UTC). One host dtc lexer warning reports `dts_version` set but unused; no build error. `llvm-readelf -h vmlinux` confirms **ELF64, little endian, EXEC, AArch64**. `bash -n scripts/build-linux.sh` passes.

| Artifact under `build/linux-sm8150/minimal/` | Bytes | SHA-256 |
| --- | ---: | --- |
| `arch/arm64/boot/Image` | 2291720 | `dbf023a33b27f49ad013017783265f905c7180893586f55fedc713f971254678` |
| `arch/arm64/boot/dts/qcom/sm8150-google-flame.dtb` | 109042 | `afa58f38778bb80a0611e45c8714bf2710038cebf18ee79a7ccd26da172d0573` |
| `vmlinux` | — | `4792bf3b6c865a109d0005dc72de3e87f2981211f6f53202e6d8398cca01bc3b` |

## Budget, deviations and blockers

Observed recursive logical bytes: source **2,027,474,281**, build **67,415,278** including local bc tree **3,893,541**. These are directory-size measurements, not exact allocated blocks or wire-byte counters. Successful Git pack: **283,171,903** bytes; interrupted pack: **161,232,414** bytes; bc archive about 447 KiB. Transfers were two shallow snapshot attempts, far below the 8 GiB download ceiling based on retained transfer payloads; exact HTTP/protocol traffic was not instrumented. Source plus outputs are below 20 GiB; bc extra files are below 100 MiB.

- **Not package reproduction:** no three pmaports recipe patches applied, no Alpine/Nura packaging environment, no EFI/gzip image targets, modules or package installation. Minimal config substituted deliberately to validate compiler/source cheaply; there was no demonstrated baseline compilation blocker beyond its normalization warning. Source remains unmodified.
- Original package source archive checksum was not verified; Git snapshot identity was verified instead. No maintainer signature validation or hermetic/reproducibility test.
- A useful device config, full runtime/initramfs storage audit, boot-header validation, recovery gates and hardware authorization remain unresolved. No boot image, rootfs, firmware bundle or boot/flash procedure was produced.
- Baseline Image/modules and complete flame driver coverage remain untested. Success proves that the exact source can build an ARM64 Image and the flame DTB with these host tools, not that the phone can boot or operate safely.
