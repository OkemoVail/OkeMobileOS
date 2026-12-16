# Host readiness — preparation only

## Actual check

Run on **2026-12-15 at 12:50 UTC**, using `make check` in `/home/okemo/Desktop/Projects/okemOS`. This is a local dependency report, not a kernel build or phone test. Re-run to refresh paths, versions, and available space:

```sh
make check
python3 scripts/check-host.py --json
```

| Property | Observed value |
| --- | --- |
| Host | Arch Linux, x86_64 |
| Kernel | `7.3.7-arch1-1` |
| UID | `1000` |
| Python | `3.14.10`, `/usr/bin/python3` |
| Home | `/home/okemo` |
| Workspace | `/home/okemo/Desktop/Projects/okemOS` |
| Workspace filesystem free space | **659.83 GiB** at check time |
| sudo | `/usr/bin/sudo` located, never executed; password requirement supplied by coordinating session |

The free-space check uses only the workspace filesystem. It does not enumerate disks, inspect partitions, identify an external drive, or reserve space. There is substantial currently available space, but no validated storage budget until sources and the build route are selected.

## Available tooling

The following executables were found under `/usr/bin` and returned successful version-only probes:

| Tool | Reported version |
| --- | --- |
| Git | 2.56.1 |
| GNU Make | 4.4.1 |
| Host GCC / G++ | 16.2.1 (20260810) |
| Clang / LLD | 23.1.5 |
| Bison | 3.8.2 |
| Flex | 2.7.15 |
| Perl | 5.44.0 |
| pkg-config | 3.0.11 |
| OpenSSL | 4.1.1 |
| cpio | 2.15 |
| tar | 1.35 |
| xz | 5.8.5 |
| zstd | 1.6.0 |
| lz4 | 1.11.1 |
| gzip | 1.15 |
| patch | 2.8.1 |
| curl | 8.23.0 |

`pkg-config --modversion` also successfully reported host OpenSSL `4.1.1` and libelf `0.197`. This checks library metadata only, not a compiler/linker test or complete development headers. Host libraries must not be treated as an AArch64 userspace sysroot.

`adb` and `fastboot` were found as executable files in `~/.local/share/okemos-android-tools/platform-tools`. Version **37.0.4** is supplied by the coordinating session, not independently checked here. Neither executable was invoked, including for version reporting.

## Missing tools and conditional prerequisites

“Missing” means **not found on the current PATH**, not proof the tool does not exist anywhere on disk.

| Not found | Consequence / decision needed |
| --- | --- |
| `pmbootstrap` | No available PATH installation for a proposed postmarketOS route. Do not install or initialize before selecting that route and reviewing its current host requirements. |
| `aarch64-linux-gnu-gcc` | A GNU AArch64 kernel cross-build is not ready with this conventional prefix. |
| `aarch64-linux-gnu-ld`, `-as`, `-objcopy`, `-strip` | Conventional GNU AArch64 binutils not available on PATH. Confirm the required toolchain/prefix for the chosen source tree. |
| `bc` | Common kernel build prerequisite absent; selected kernel requirements must be checked. |
| `rsync` | Common packaging/build workflow dependency absent; confirm selected route requirements. |
| `qemu-aarch64-static`, `qemu-aarch64` | No PATH executables for these AArch64 userspace emulators. Needed only if the chosen workflow requires them; no binfmt or emulation test was performed. |
| `wget` | Absent; curl is available. Only a blocker if selected tooling explicitly requires wget. |

Clang/LLD being installed does **not** establish a working LLVM AArch64 build: target support, the remaining LLVM utilities, kernel version compatibility, configuration, and any vendor-specific compiler requirement remain unvalidated. No dependency installation or source download was attempted.

## Blocking decisions and next approval gates

1. **Kernel/device sources and boot strategy remain unchosen.** Follow [Pixel 4 bring-up research](pixel4-bringup-research.md), maintained by a separate agent, rather than treating this generic tooling inventory as evidence of `flame` support. The link may be pending while that work completes.
2. **Choose the route before completing dependencies.** Native kernel cross-building and pmbootstrap have different requirements. Some missing tools are route-specific, not universal blockers. Confirm source revisions, required compiler versions, firmware handling, host package requirements, and storage budget.
3. **Privilege setup is not authorized here.** The host's supplied sudo password requirement would prevent unattended privileged setup; sudo was only located. Any later installs, pmbootstrap initialization/chroots, mounts, or large downloads need separate scope approval.
4. **Recovery and hardware-write approval are outstanding.** The supplied phone identity/unlocked state/slot information was not revalidated. Do not boot, flash, erase, repartition, or change slots on the strength of this report. Review the [README safety gates](../README.md#gates-before-proceeding).
5. **Passport remains protected and untouched.** No external-drive access, identity lookup, mount, or write was performed. Its user-reported backups do not prove phone recovery readiness or Windows recovery media/BitLocker keys.

## Scaffold verification

- `make help`: passed; advertises only `help` and `check`.
- `make check`: passed; printed actual host/dependency report without installations, downloads, builds, device commands, or drive access.
- Python syntax parsed successfully using `ast.parse` without writing bytecode.
- The JSON report was parsed successfully using Python's JSON parser.

The checker intentionally returns success when reporting missing dependencies: **successful reporting is not successful preparation for a build**. It uses a fixed allowlist of safe local version commands and host `pkg-config` metadata probes. pmbootstrap, QEMU, sudo, adb, and fastboot are never invoked. No kernel was built, and no phone boot was attempted or demonstrated.
