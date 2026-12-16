# ARM64 boot-layout validation — host only

2026-12-15. **Unresolved: no approved physical layout.** Companion:
`manifests/boot-layout-validation.json`. This task owns only this document, that
manifest, `scripts/validate-boot-layout.py`, and `tests/test_boot_layout.py`.

## Fresh measurements

The corrected integrated Image was read completely, hashed and decoded after
integration finished. No kernel rebuild or artifact write occurred.

| Field | Current integrated Image |
| --- | --- |
| File bytes | 17,393,672 |
| SHA-256 | `eb255612b13452d55c5b74d46d7cfb22b80308e26a4644c6c4262f5aaae0fb72` |
| `text_offset` | `0x0` |
| Effective `image_size` | `0x1120000` = 17,956,864 bytes |
| Flags | `0xa`: little-endian, 4 KiB pages, placement bit 3 set |
| Magic at byte 56 | `0x644d5241` |
| Reserved u64 fields / PE offset | zero / zero |
| Effective size beyond file | 563,192 bytes |

Current Image and DTB bytes/digests match
`manifests/linux-integrated-build.json`; DTB is 109,042 bytes with digest
`afa58f38778bb80a0611e45c8714bf2710038cebf18ee79a7ccd26da172d0573`.
The integrated Image digest in `manifests/boot-memory-constraints.json` and
`docs/boot-memory-analysis.md` is a **stale initial snapshot**, not the corrected
build. Their header sizes/flags still agree with the fresh decode. Those files
were not edited. The constraints' 25 static reservation declarations remain
historical source evidence, not a live usable-RAM map.

## Validator contract

Pinned reference: Linux commit `8e126dbc4044ef2cec3ebe5754ddb05faa554af6`,
`sources/linux-sm8150/Documentation/arch/arm64/booting.rst`:

- Lines 78–107: decode the complete 64-byte little-endian Image header. Reject
  truncation, wrong magic, zero legacy/unbounded effective size, file larger than
  effective size, nonzero reserved u64 fields, out-of-file PE offset.
- Lines 109–143: decode endianness/page flags; reject reserved flag bits. Require
  explicit physical `entry = load_base + text_offset`, a 2 MiB-aligned base in
  usable RAM, and full `[entry, entry + image_size)` containment/reservation.
  Bit 3 set enforces the kernel's 48-bit physical bound. Bit 3 clear uses a
  conservative closest eligible aligned base to the bottom of supplied DRAM;
  this is a host policy implementing “as close as possible”, not ABL behavior.
  The prefix between base and entry need not be free, except the base itself
  must be in usable RAM. The validator never proposes an actual base.
- Lines 53–56: require explicit nonempty DTB placement, 8-byte alignment and
  size at most 2 MiB. Its encompassing 2 MiB mapping blocks must avoid supplied
  specific-attribute regions, even if those do not intersect DTB file bytes.
- Lines 148–155: external initrd, when present, must share a 1 GiB-aligned
  window of at most 32 GiB with the full kernel Image; require full containment
  and no payload/static/live reservation overlap.

All ranges are half-open, with positive size and checked unsigned-64-bit
arithmetic (an end reaching `2**64` is conservatively rejected). Adjacent RAM
banks may form continuous containment; gaps and overlapping banks are rejected.
Reservations can overlap each other, and can lie outside supplied RAM; none
may overlap a payload. Static constraints are always combined with explicit
layout reservations, including live loader/DMA/source-buffer lifetimes supplied
by the caller. Empty explicit reservation/attribute lists are permitted for
synthetic tests, not claimed complete hardware evidence.

The layout must contain:

```text
address_semantics: "effective-physical-entry-and-base"
evidence_kind: "synthetic" or "supplied-unverified"
provenance: nonempty string identifying the map source
ram_banks: nonempty [{start, size}, ...], never zero-sized
reserved_ranges: [{start, size}, ...], explicitly present
attribute_regions: [{start, size}, ...], explicitly present
kernel: {entry, load_base}
dtb: {start, size}   # size must equal the provided DTB artifact
external_ramdisk: {start, size} or null
integrated_cpio: true when external_ramdisk is null
```

Numbers may be integers or `0x` strings; booleans, floats, missing values,
negative numbers, overflow and duplicate JSON keys are rejected. An external
ramdisk object with size zero is rejected. Explicit absence is valid arithmetic
for an integrated CPIO kernel; it **does not prove Google ABL accepts a zero
external ramdisk**, nor generate `/chosen/linux,initrd-*` properties.

## Host use and results

Run from the project root, without privilege:

```sh
PYTHONDONTWRITEBYTECODE=1 python3 scripts/validate-boot-layout.py
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests -p test_boot_layout.py -v
```

The default artifact-only invocation returned **exit 2** and
`unresolved-no-approved-layout`, with current Image/DTB manifest checks passing.
There is no explicit live map, the compiled DTB memory size is a bootloader-fixup
zero placeholder, and ABL entry/placement/acceptance remain unknown. Actual
addresses are deliberately omitted from the report.

Optional `--layout PATH` validates only an explicitly supplied JSON layout.
`--image`, `--dtb`, `--manifest`, and `--constraints` select regular host files.
Default output is stdout; `--output PATH` exclusively creates a new report and
refuses any existing destination, including a symlink. Input and output parent
symlinks and device/pseudo-filesystem paths are rejected; regular files are
opened read-only with no-follow and nonblocking flags. No device or memory
inspection, command execution, downloads, packing, flashing or booting occurs.

Exit **0** means `arithmetic-pass-only-no-approved-layout`; exit **1** means
rejected inputs/layout/output; exit **2** means unresolved without a layout.
**Every report keeps `hardware_approved`, `boot_tested`,
`google_abl_ram_acceptance_proven`, and `effective_memory_placement_proven`
false, even after a synthetic or supplied-unverified arithmetic pass.**

32 tests passed, covering header flags/magic/truncation, nonzero text offset,
literal invalid entries, full-size overlap, overflow, exact bounds, adjacent and
discontinuous banks, both static/live reservations, DTB attributes/alignment,
external-ramdisk absence/zero/overlap/window, bit-3 policy, missing map,
manifest mismatch, duplicate JSON and exclusive output. Temporary fixtures were
confined to `/tmp/opencode`; bytecode writing was disabled.

## Deliberate limitations and remaining gates

The tool checks the DTB header, total size and build-manifest digest, not a full
FDT semantic/token validation or live fixup. It consumes the prior analysis's
static reservation list; it does not independently parse DT reserved-memory,
overlays, memreserve or `/memory`. A provided `dtb.start` is an unverified
placement of those file bytes, not evidence of a final fixed-up handoff DT.
Reservation/map/attribute completeness cannot be established from caller JSON.
No source/destination relocation lifetime is inferred; callers must explicitly
reserve all simultaneously live ranges. Image header/manifest checks are not
an executable, decompressor, EFI or bootloader acceptance audit.

Missing live banks and firmware/security/DMA/ABL allocations remain blocking.
CPU state/x0 handoff, DT selection/fixups, ABL compression/zero-ramdisk policy,
additional rootfs/allocator/driver RAM, USB/console/thermal safety, exact hardware
authorization and recovery readiness remain separate gates. No phone, USB,
drive, Passport, mount, privilege or hardware command was accessed. No other
owner's file or build output was modified.
