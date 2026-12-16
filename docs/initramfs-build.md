# Minimal experimental ARM64 initramfs — host only

This is a **host-built candidate, never approved for device use**. It is not an
interactive operating system, recovery environment, installer, Android userspace,
or complete Pixel 4 boot image. It contains no firmware or kernel. No device,
USB, external drive, mount, partition, boot or flash operation is part of this work.

## Build and verify

From the repository root, using the existing Python 3, Clang and LLD:

```sh
python3 scripts/build-initramfs.py
python3 -m unittest discover -s tests -p test_initramfs.py -v
readelf -h -l -s build/initramfs/init
```

No downloads, cross-libc, root privileges or emulator are required. Override an
existing Clang with `--clang /path/to/clang` if necessary. The script writes only
`build/initramfs/init`, `build/initramfs/initramfs.cpio` and
`manifests/initramfs-build.json`. It does not alter or embed kernel artifacts.
Build first before running tests: the integration test verifies the recorded
artifacts and source hashes against two fresh compilations.

## Contents and runtime contract

`userspace/init.c` is our own small freestanding C program, compiled for
`aarch64-linux-gnu` and statically linked without startup objects or libc. Its
assembly `_start` calls a non-returning C function with the kernel-provided,
16-byte-aligned AAPCS64 stack. Linux arm64 syscall numbers go in `x8`, arguments
in `x0`–`x3`, and the raw result is returned in `x0` using `svc #0`. Only `write`
(64), `wait4` (260) and `nanosleep` (101) are used. There is no `exit` path.

PID 1 tries to print a clear experimental message to **inherited descriptors 1
and 2**. Both may reference the same console and produce duplicate output. It
never opens `/dev/console`, any other device or any persistent path. Linux may
provide inherited console descriptors using the archive's console node, but availability,
and visible Pixel 4 display output are **not established**. A missing descriptor
does not terminate init. A blocking console write could delay reaching the idle
loop; no hardware liveness claim is made.

Init creates no children, shell, network or worker process. It polls a bounded
number of nonblocking `wait4` attempts per pass to reap unexpectedly adopted children,
then sleeps for one second, resuming the remaining sleep after `EINTR`. Therefore
no SIGCHLD handler is required. It does not mount proc, sysfs or devtmpfs and
provides no boot-control, firmware, storage, installer or interactive feature.
Short writes advance only by the successful byte count; `write` retries `EINTR`
and stops on zero or any other error. Reaping retries `EINTR` within a 32-attempt
budget, stops on no ready child or another error, and sleeps between passes.
No signal handler or signal-disposition syscall is added. The pinned kernel's
`kernel/signal.c:2943–2961` applies ignored-default and global-init signal rules;
polling does not require SIGCHLD delivery. This is not protection against every
fatal fault, traced execution or externally imposed runtime condition.

The uncompressed `newc` cpio archive contains exactly:

| Entry | Type/mode | uid/gid | mtime | inode | nlink | rdev major/minor |
| --- | --- | --- | --- | --- | --- | --- |
| `.` | directory, 0755 | 0/0 | 0 | 1 | 3 | 0/0 |
| `init` | regular executable, 0755 | 0/0 | 0 | 2 | 1 | 0/0 |
| `dev` | directory, 0755 | 0/0 | 0 | 3 | 2 | 0/0 |
| `dev/console` | character device, 0600 | 0/0 | 0 | 4 | 1 | 5/1 |

The archive path `init` becomes `/init` when unpacked at the initramfs root; it
deliberately has no leading slash. The `dev` parent precedes `dev/console`, so
the kernel can create the console path without mounting devtmpfs. Only the
console's `c_rdevmajor=5` / `c_rdevminor=1` identify a device; `c_devmajor` and
`c_devminor` remain zero for every entry and identify the archive filesystem,
not the character device. Directories and the console have zero payload size.
The root's link count accounts for the added `dev` subdirectory. The trailer is
`TRAILER!!!`; names and payloads have zero four-byte padding, and the final archive
has zero padding to a 512-byte boundary. There are no other device entries,
storage paths, files or symlinks. **The device exists only as cpio metadata on
the host:** the builder does not extract the archive, call `mknod`, create a host
device node, mount anything or require privileges.

### Pinned kernel console-path semantics

In `sources/linux-sm8150/init/main.c` at commit
`8e126dbc4044ef2cec3ebe5754ddb05faa554af6`, `console_init()` at line 1147 is
earlier console-driver initialization. The relevant pathname operation is
`console_on_rootfs()` at lines 1648–1660: it calls
`filp_open("/dev/console", O_RDWR, 0)`, without `O_CREAT`, warns and returns on
failure, or calls `init_dup(file)` three times on success. At lines 1696–1697,
`kernel_init_freeable()` waits for initramfs population before this open; it
then checks `/init` and later executes it at lines 1607–1612. The old archive's
missing pathname prevented that open unless supplied by some other mechanism.
The new node removes that specific missing-path defect, not all open failures.
This source-level reasoning is **not observed runtime execution**.

Neither a `tty0` console selection nor `ttyGS0` selection establishes framebuffer
visibility, gadget readiness, USB enumeration or physical console output. The
native init neither configures these endpoints nor opens replacement descriptors.

## Validation and reproducibility

The builder checks ELF64 little-endian AArch64 `ET_EXEC`, bounded program headers
and segments, a file-backed executable entry point, and absence of both
`PT_INTERP` and `PT_DYNAMIC`. Writable-executable load segments are rejected.
The archive parser bounds total size, entry count, name lengths, payload ranges
and padding; it rejects unsafe/duplicate paths, truncation and trailing junk.
Archive validation requires exactly the above four ordered entries and fixed
metadata, including console type, 0600 permissions, 5/1 rdev and zero payload.
Wrong device numbers, filesystem dev fields, block devices, extra character
devices, extra files and rdev metadata on non-device entries are rejected.

The **13 tests passed** after this revision. Tests exercise these checks with malformed input and every truncation before a
complete trailer. The real-build test compiles twice to different output names,
requires identical executable and archive bytes, and compares the build artifacts
and source digests to the manifest. Reproducibility is claimed with the recorded
compiler/linker and flags, not across arbitrary toolchain versions. Host file
mtimes are not archive metadata and do not affect the cpio bytes. A separate
host-compiled test includes the same PID 1 control flow with mocked syscalls;
it covers partial/interrupted/zero/error writes, interrupted and bounded child
reaping, and remaining-time sleep retries. It does not run the ARM64 executable
or test actual Linux signal delivery. `readelf -h -l -s` independently confirmed
AArch64 ET_EXEC, two R/RX LOAD segments, no interpreter/dynamic segment, and an
RW (non-executable) GNU_STACK.

## Revised hashes and stale integrated kernel

| Current artifact | Bytes | SHA-256 |
| --- | ---: | --- |
| `build/initramfs/init` | 1592 | `3fd1412a18b8d9422e8fb9e128117be30ca6983d5685d5730a33529a6a904055` |
| `build/initramfs/initramfs.cpio` | 2560 | `192e004357a67042d0da82ff1b7e6ca9599c2a2b9d3dda4ede11d5e20175a8c3` |

The preceding integrated build report and `manifests/linux-integrated-build.json`
refer to the **old** archive
`33a822e60233bb7800932ad9233ca954b13c3727a3938859d53d01bac8a3ee8a`
and old init
`bc62ad23a91ef5b621b1a6a5ae365d118abc4d1dae4e35fdf4b9ffe3868b8e5b`.
That integrated kernel is stale relative to this revision and does **not** gain
the console entry or PID 1 fix merely because these inputs changed. Kernel
outputs, kernel scripts and other owners' reports/manifests were not modified;
reintegration and fresh embedding verification belong to their owner. The new
initramfs manifest explicitly records the mismatch with the preceding build.

`manifests/initramfs-build.json` records exact Clang/LLD versions and binary SHA256,
source/builder SHA256, flags, ELF inspection results and executable/archive SHA256.
There are no timestamp-dependent fields in the manifest. Tests and this document
are not inputs to the archive. No AArch64 runtime execution or hardware validation
has been performed; `qemu-aarch64` was not available on the host. Successful host
validation does not establish kernel compatibility, console output, bootability,
recovery readiness, or authorization for a device experiment.
