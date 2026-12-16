# Linux legacy-v2 packaging: ENGINEERING FORMAT TEST ONLY

**NOT approved for device use.** This is deterministic, offline serialization
of existing host artifacts, not a bootable-on-Pixel claim. No phone interaction,
external-drive access, privileged operation, firmware addition, or input change
is performed. U-Boot is not built and is not packaged. The separate integrated
kernel effort is deliberately excluded.

## Deliverables

- Tool: `scripts/package-linux-candidate.py` (Python standard library only).
- Tests: `tests/test_linux_package.py`.
- Image: `build/packaging/linux-console-v2-NOT-FOR-DEVICE-use.img`.
- Evidence: `manifests/linux-packaging.json`, including input/output SHA-256,
  input lengths, tool digests, parsed header, actual host checks, stock-field
  comparisons, and `hardware_approved: false`.

The three input paths, lengths and SHA-256 values are explicitly pinned in the
tool to the existing console build and custom initramfs manifests. A missing,
changed, empty or oversized input stops packaging; the tool does not rebuild,
fetch, select newer integrated artifacts, or silently substitute inputs. Existing
outputs may be reused only when byte-identical; differing files are not overwritten.
No timestamps, random data, host paths or metadata are embedded in the image.

## Format justification

The immutable AOSP source pin in `manifests/sources.json`, source ID
`aosp-mkbootimg-baseline`, is commit
`d2bb0af5ba6d3198a3e99529c97eda1be0b5a093`:

- [bootimg.h](https://android.googlesource.com/platform/system/tools/mkbootimg/+/d2bb0af5ba6d3198a3e99529c97eda1be0b5a093/include/bootimg/bootimg.h),
  lines 34–38, 80–127, 169–215: packed v0 base, v1 extension, v2 DTB
  extension, two asciiz command-line fields, and page-aligned component order.
  Exact decoded bytes: 17,317; SHA-256
  `9adba595989e15b3343969cdc508df666e0c05d3b8a38aa362bd9945302c814e`.
- [mkbootimg.py](https://android.googlesource.com/platform/system/tools/mkbootimg/+/d2bb0af5ba6d3198a3e99529c97eda1be0b5a093/mkbootimg.py),
  lines 77–88, 192–270, 489–494 and 572–575: sizes, addresses, checksum,
  header extension, padding and command-line split.
  Exact decoded bytes: 26,667; SHA-256
  `37d84b3d162e0bc62e36c1f4e1c63c85ea0caa9f29be023eb2f8efe006ad948c`.

Both small public Gitiles files were retrieved, decoded, and rehashed during
implementation; hashes match the existing source manifest. They are not executed
or copied into the artifact. The packager itself makes no network requests.
The manifest's source-recheck flag records that implementation-time observation,
not an online check on every packaging invocation.

The 1660-byte little-endian header is padded to one page, followed by the
uncompressed Linux Image, uncompressed newc initramfs, and a single flame DTB,
each zero-padded to a page boundary. Second stage and recovery DTBO have zero
size/address/offset. OS version/patch metadata is zero, not an Android security
claim. There is no AVB footer, signing, or stock partition-size tail padding.

The legacy ID is SHA-1 over each **un-padded payload followed by its little-endian
32-bit size**, in order: kernel, ramdisk, empty second stage, empty recovery DTBO,
DTB. The digest is zero-extended from 20 to 32 bytes. Empty optional components
still contribute their four-byte zero sizes. This is only the legacy format
checksum, not cryptographic authentication or AVB validity.

Command-line fields split at 511 bytes; each has a NUL terminator. The combined
printable ASCII maximum is 1534 bytes, not 1535. The actual image includes only
`console=tty0 rdinit=/init`; no Android stock command line is copied. `tty0`
framebuffer availability is unproven. `ttyGS0` is intentionally omitted: a
kernel gadget option does not prove UDC binding or a working USB console.

## Explicit test fields, not memory placement

The host invocation below reproduces the measured stock fields in
`docs/stock-boot-header.md` as **serialization test parameters only**:

| Field | Test value |
| --- | --- |
| Header version / size | 2 / 1660 |
| Page | 4096 |
| Kernel address field | `0x8000` |
| Ramdisk address field | `0x1000000` |
| Tags address field | `0x100` |
| DTB address field | `0x1f00000` |

The tool requires all address/page arguments explicitly; there is no inferred
RAM base. Its stock report comparison is numeric equality, **not validation of
physical RAM addresses**. Header fields may be interpreted or relocated by ABL;
that behavior is unknown here.

In particular, the pinned Image file is 17,393,672 bytes, while its ARM64 header
declares an effective memory span of 17,956,864 bytes. Linux's pinned
`Documentation/arch/arm64/booting.rst:78–89,138–150` distinguishes this effective
span from serialized length and requires usable RAM and appropriate handoff.
If these raw test fields were interpreted literally, the kernel span would end
at `0x1128000`, overlapping the ramdisk at `0x1000000`. This is an explicit
counterexample to treating stock field reuse as a safe memory plan. The image is
retained solely for host format testing; no relocation fix or device use is implied.

## Host reproduction and validation

From the workspace root, using existing host Python only:

```sh
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests -p test_linux_package.py -v
PYTHONDONTWRITEBYTECODE=1 python3 scripts/package-linux-candidate.py --page 4096 --kernel-address 0x8000 --ramdisk-address 0x1000000 --tags-address 0x100 --dtb-address 0x1f00000
```

Validation checks pinned hashes before serialization, ARM64 Image magic and
bounded effective size, the existing initramfs parser's complete narrow newc
metadata/static AArch64 ELF checks, and DTB magic/version/length/block bounds.
DTB semantic correctness is **not** established. The independent existing stock
parser then round-trips the result; the packager separately checks exact payload
bytes, sizes, all page padding, ID, and no trailing bytes. Two in-memory builds
must match; the saved image is read back and hashed.

Tests cover split boundaries, explicit address integer widths, allowed legacy
pages, empty/oversized components, total-size bounds without giant allocations,
aligned and unaligned payloads, independent checksum computation, determinism,
payload/header/ID/padding corruption, truncation, extra tails, pin mismatches,
regular-file/symlink checks and refusal to overwrite differing outputs. One
integration test uses the existing pinned real artifacts without modifying them.

## Unchanged hardware gates

The U-Boot review and console-kernel audit remain applicable; format success
does not resolve them. Google ABL temporary-image acceptance, effective RAM and
reserved-memory placement, ARM64 entry/DT fixups, external-initramfs handoff,
framebuffer/USB console, platform/PMIC initialization, power/thermal safety and
storage isolation are untested. Recovery presence is not an attended return-path
proof. No modem/firmware inclusion, inactive-slot assumptions, hardware command
recipes, or permission for any device test is supplied.
