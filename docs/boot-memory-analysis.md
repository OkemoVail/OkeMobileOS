# Pixel 4 boot-memory analysis — host only

2026-12-15. **No approved load addresses, new boot image, or hardware procedure.**
Machine-readable companion: `manifests/boot-memory-constraints.json`.
Only these two files are owned by this investigation. Existing kernels, DTB,
packager, reports and pinned source checkouts were read only; no pending
initramfs work was inspected. No phone, USB, external drive or privileged access.

## Result

The stock Android-v2 fields are not a usable physical memory plan for either
current native kernel. Their literal interpretation contradicts the native Image
alignment requirement and causes a kernel/external-ramdisk overlap. This does
**not** establish that Google ABL treats them literally, nor that adding an
assumed RAM base fixes them. Effective ABL placement and temporary-image
acceptance remain unknown. There is no verified flashable address in this report.

Embedding the internal CPIO removes one external payload, its placement and its
DT initrd handoff from the proposed Linux path. It does not remove the kernel's
effective memory reservation, DTB requirements, ABL parsing/decompression rules,
or platform safety gates; it is a packaging advantage, **not RAM-acceptance proof**.

## Three different address namespaces

1. **Android-v2 container fields.** Pinned AOSP `bootimg.h:80–94,175–215`
   explicitly calls kernel/ramdisk/DTB fields physical load addresses. Pinned
   `mkbootimg.py:192–218` serializes `base + kernel_offset`, and similarly the
   other nonempty payloads. There is no separate RAM-base field in the resulting
   v2 header. A serializer option named `offset` does not make the serialized
   number an ABI-defined relative address. File component offsets and 4096-byte
   container padding are yet another namespace, not RAM placement/alignment.
2. **ARM64 Image header.** `text_offset` is relative to a **2 MiB-aligned base
   in usable RAM**, not relative to the Android container or necessarily to its
   address fields. The Image entry is `K = B + text_offset`; reserve
   `[K, K + image_size)`. Flag bit 3 permits an appropriate aligned base away
   from the bottom of RAM, not arbitrary byte alignment. See pinned Linux
   `Documentation/arch/arm64/booting.rst:78–150`.
3. **U-Boot link/runtime addresses.** Flame config explicitly sets
   `CONFIG_TEXT_BASE=0x80080000` with a bootloader-limitations comment
   (`board/qualcomm/sm8150-google-flame.config:5–6`). The audited configuration
   also has `POSITION_INDEPENDENT=y`, `LINUX_KERNEL_IMAGE_HEADER=y`, and
   `LNX_KRNL_IMG_TEXT_OFFSET_BASE=0x80000000`. The U-Boot source generates its
   own Image `text_offset = TEXT_BASE - LNX_KRNL_IMG_TEXT_OFFSET_BASE`, hence
   **0x80000**, not the measured native kernel's zero. Its image-size expression
   includes code/data plus BSS/initial-stack allowance. There is no target
   U-Boot binary here to measure. `start.S:61–104` handles a runtime/link delta
   for PIE, requiring 4 KiB runtime alignment. Later relocation is a separate
   allocation/initialization stage. TEXT_BASE is neither an Android-v2 field
   nor a pinned final Linux runtime address.

Sources for item 3: pinned U-Boot
`arch/arm/cpu/armv8/linux-kernel-image-header-vars.h:48–83`,
`arch/arm/include/asm/boot0-linux-kernel-header.h:34–46`,
`arch/arm/mach-snapdragon/Kconfig:29–30`,
`arch/arm/cpu/armv8/start.S:19–38,61–104`, and the existing
`docs/uboot-configuration-review.md` / `audit-build/.config`.

### What is, and is not, reconciled

The indexed flame wiki recipe uses base zero / kernel offset `0x8000`, whereas
the U-Boot link address is `0x80080000`. Generic pinned U-Boot docs describe ABL
loading an Android container with a compressed U-Boot payload and appended DT,
and populating memory/KASLR data (`doc/board/qualcomm/board.rst:16–20,35–39`).
They do not specify the exact flame ABL transform. Their SDM845 base example is
not flame proof. The flame wiki was Anubis-blocked on direct retrieval; indexed
text is weaker community evidence and its installation instructions do not
establish a successful temporary U-Boot boot on this handset. Targeted searches
found no independently verified flame temporary-U-Boot log, artifact digest,
firmware identity and effective memory map together. Generic phone docs discuss
temporary boot diagnostics (`doc/board/qualcomm/phones.rst:78–115`) and warn
about bogus ABL memory entries; this is not a per-device acceptance guarantee.

Thus source establishes how AOSP encodes addresses and how U-Boot generates and
can relocate its own Image. It does **not** prove whether this Google ABL ignores,
rebases, replaces or otherwise interprets the measured low address fields.
The stock compressed/payload format and decompressed stock Image header were
not read here: only the existing measured 1660-byte stock header report was used.
Do not infer the stock kernel's effective Image reservation from its serialized
`kernel_size` or pretend the native Image shares its placement semantics.

## Actual native Image measurements

Read both complete existing workspace files for SHA-256, and decode the first
64 bytes using Python `struct.unpack('<IIQQQQQQII', header)`. No build or input
write occurred. The measurements agree with their existing build manifests.

| Field | Console | Integrated internal CPIO |
| --- | --- | --- |
| File bytes | 17,393,672 | 17,393,672 |
| SHA-256 | `c355654c0184e452e37733973c24d5f36d703dc97fd193b65a72d53ccf48389a` | `0ee37e1ed78625b8fb336b91cbb188867c83d4cda517a39b7ce6ab3cebe5ada4` |
| Magic | `0x644d5241` (`ARM\x64`) | same |
| `text_offset` | `0x0` | same |
| Effective `image_size` | `0x1120000` = 17,956,864 bytes | same |
| Flags | `0xa`: LE, 4 KiB kernel pages, bit 3 set | same |
| Three reserved u64 fields / PE offset | zero / zero | same |

`image_size` exceeds file length by **563,192 bytes**. Linux
`arch/arm64/kernel/image.h:50–65` computes it as `_end - _text`, not `stat(Image)`;
`head.S:57–70` emits the zero load offset and these size/flag symbols. Equal file
lengths do not imply equal kernels: the digests differ. Neither size is total
runtime RAM demand; allocator, unpacked rootfs, page tables, stacks and driver
allocations need additional usable RAM. This report measures the current
integrated build, not a future rebuilt archive/kernel.

### Explicit counterexamples, not candidate addresses

Measured stock fields (`artifacts/recovery/stock-boot-header.json`):
kernel `0x8000`, ramdisk `0x1000000`, DTB `0x1f00000`, tags `0x100`.

- **Literal native entry at `0x8000`: invalid.** Since `text_offset=0`, the
  putative base is also `0x8000`, not 2 MiB aligned. Its minimum reservation is
  `[0x8000,0x1128000)`, overlapping an external ramdisk starting `0x1000000`
  by up to `0x128000` bytes. The current 2048-byte external archive would lie
  completely inside that span. Even file bytes alone already reach into it;
  file-only bounds are nevertheless the wrong acceptance test.
- **Simply adding one common base does not fix overlap.** The same translation
  preserves interval distances. Adding a 2 MiB-aligned common base also leaves
  the zero-offset native entry misaligned. Different relocations could change
  this, but have not been established.
- **Copying `0x80080000` as native Linux entry: invalid for these Images.** It
  is not 2 MiB aligned with their zero `text_offset`. It fits U-Boot's generated
  `0x80000` offset from `0x80000000`; that fact is not transferable to Linux.
- **DTB field arithmetic is not placement proof.** Native reservation ends
  below raw DTB `0x1f00000` (gap `0xdd8000`), and the DTB is 109,042 bytes.
  No raw native-kernel/DTB overlap is found. The low DTB field is outside the
  source-declared RAM origin; 8-byte alignment alone cannot establish usable RAM.
- Even stock serialized kernel `[0x8000,0x13c2801)` overlaps stock ramdisk
  `[0x1000000,0x1bab619)` if taken literally. This is an inconsistency with a
  simplistic independent-payload map, **not a measurement of stock decompression
  or proof of a particular ABL relocation algorithm**.

These exclude values only under the stated **effective-entry interpretation**;
they do not forbid the same numbers as host serialization-test fields.

## Physical reservations in the actual flame DTS and built DTB

Pinned Linux commit: `8e126dbc4044ef2cec3ebe5754ddb05faa554af6`.
Flame deletes selected generic SM8150 reservations and replaces them
(`sm8150-google-flame.dts:20–36,210–332`). Keep the inherited reservations too;
using only flame replacements is incomplete. Both built DTBs have the same
109,042-byte content hash `afa58f38778bb80a0611e45c8714bf2710038cebf18ee79a7ccd26da172d0573`.
A read-only Python FDT token walk verified the integrated DTB's `/reserved-memory`
reg tuples against the following list and found an empty FDT memreserve table.
An empty table does not cancel `/reserved-memory` nodes.

All intervals are half-open physical source declarations, **not handset-measured
free RAM**. Sizes below are hexadecimal. All have `no-map` except ramoops.

| Region | Start | Size | Source, relative to Linux `arch/arm64/boot/dts/qcom/` |
| --- | --- | --- | --- |
| hyp | `0x85700000` | `0x600000` | `sm8150.dtsi:693–696` |
| xbl | `0x85d00000` | `0x140000` | `sm8150.dtsi:698–701` |
| aop | `0x85f00000` | `0x20000` | `sm8150.dtsi:703–706` |
| aop command DB | `0x85f20000` | `0x20000` | `sm8150.dtsi:708–712` |
| smem | `0x86000000` | `0x200000` | `sm8150.dtsi:714–717` |
| tz | `0x86200000` | `0x3f00000` | `sm8150-google-flame.dts:225–228` |
| camera | `0x8b700000` | `0x500000` | `sm8150.dtsi:733–736` |
| wlan | `0x8bc00000` | `0x180000` | `sm8150.dtsi:738–741` |
| npu | `0x8bd80000` | `0x80000` | `sm8150.dtsi:743–746` |
| adsp | `0x8be00000` | `0x1e00000` | `sm8150-google-flame.dts:236–239` |
| mpss | `0x8dc00000` | `0xb400000` | `sm8150-google-flame.dts:241–244` |
| venus | `0x99000000` | `0x500000` | `sm8150-google-flame.dts:246–249` |
| cdsp | `0x99500000` | `0x1400000` | `sm8150-google-flame.dts:276–279` |
| ipa firmware | `0x9a900000` | `0x10000` | `sm8150-google-flame.dts:256–259` |
| ipa gsi | `0x9a910000` | `0x5000` | `sm8150-google-flame.dts:261–264` |
| gpu | `0x9a915000` | `0x2000` | `sm8150-google-flame.dts:266–269` |
| spss | `0x9aa00000` | `0x100000` | `sm8150-google-flame.dts:271–274` |
| slpi | `0x9ab00000` | `0x1800000` | `sm8150-google-flame.dts:251–254` |
| framebuffer | `0x9c400000` | `0x2400000` | `sm8150-google-flame.dts:286–289` |
| qseecom | `0x9e800000` | `0x1400000` | `sm8150-google-flame.dts:281–284` |
| ramoops | `0xa47ff000` | `0x400000` | `sm8150-google-flame.dts:291–299` |
| faceauth firmware | `0xa8800000` | `0x4000000` | `sm8150-google-flame.dts:328–331` |
| rmtfs lower guard | `0xf9800000` | `0x1000` | `sm8150-google-flame.dts:304–307` |
| rmtfs | `0xf9801000` | `0x200000` | `sm8150-google-flame.dts:314–321` |
| rmtfs upper guard | `0xf9a01000` | `0x1000` | `sm8150-google-flame.dts:323–326` |

`sm8150.dtsi:619–623` and the built DTB specify memory start `0x80000000`
with **zero size**, explicitly expecting bootloader fixup. This is not a measured
6 GiB map, nor evidence every gap in the table is accessible. Firmware, hardware
revision, DMA/security ownership, ABL allocations and additional reservations
can restrict it further. Framebuffer placement is documented as a hack based on
bootloader strings (`flame.dts:58–69`), not a live framebuffer observation.

## Separate path constraints

### Direct ABL → integrated Linux, no external ramdisk

- Current Image must enter at a 2 MiB-aligned effective physical address with
  at least 17,956,864 contiguous usable bytes, no live bootloader/DT/DMA carveout
  overlap, and within the ARM64 flag-bit-3 physical range.
- Use the full current `image_size` on each rebuild, not this historical size
  as a permanent pin. Embedded CPIO is already in the Image; do not reserve a
  second external copy or advertise a nonexistent `/chosen/linux,initrd-*`.
- A final DTB must be 8-byte aligned, no larger than 2 MiB, in usable RAM and
  outside conflicting 2 MiB attribute regions; preserve reservations and supply
  real nonzero RAM banks (`booting.rst:48–59,152–155`). Current compiled DTB alone
  is insufficient because its RAM size is zero.
- **Zero external ramdisk remains an ABL acceptance unknown.** The AOSP-v2
  explanatory comment says kernel, ramdisk and DTB are required, while its actual
  serializer writes zero size/address for an absent ramdisk. That shows encoder
  capability, not this bootloader's contract. Existing
  `package-linux-candidate.py:51–57,155–178` deliberately rejects empty payloads
  and pins the console + external archive. Do not repurpose it silently for the
  integrated path. No new image or packager change is proposed in this task.
- Entry CPU state, x0 DT pointer, x1–x3 zero, caches/MMU, interrupts and DMA
  quiescence remain separate mandatory handoff checks (`booting.rst:157–189`).
  Payload compression and ABL DT selection/fixup/AVB rules are unresolved.

### ABL → U-Boot → Linux

- Requires two contracts and lifetimes: ABL's U-Boot entry/decompression/DT import,
  then U-Boot relocation, stack/heap/LMB/control-DT/source buffers, then Linux's
  final reservation/DT handoff. Linux's source and destination buffers must be
  readable/writable for any relocation and must not destroy live U-Boot state.
- `arch/arm/lib/image.c:31–75` honors nonzero Image size, rounds the base up to
  2 MiB and adds `text_offset`; it may move the input. `cmd/booti.c:75–98` uses
  that size for relocation, OS interval and LMB reservation, not just file length.
  A future reviewed loader must account for the effective-size source read too.
- Snapdragon board memory parsing/fallback and relocation depend on real DT
  banks (`board.c:113–156,205–255`). Late init allocates 128 MiB kernel,
  128 MiB ramdisk, 64 MiB decompression, 4 MiB script, 4 MiB PXE, 2 MiB DT
  buffers, plus optional fastboot (`board.c:480–514`); none is a fixed address.
  Allocation failure/DT copy, actual carveout handling and runtime layout still
  need review. Internal Linux CPIO does not automatically remove these allocations.
- The existing console-only audited U-Boot configuration has `CMD_BOOTI=n` and
  intentionally disables arbitrary image execution. It is **not a Linux chainloader**.
  Do not claim a chainload path without a separately scoped configuration and
  linked-binary/runtime audit; existing ACM wait and thermal/platform blockers
  remain (`docs/uboot-configuration-review.md`).

## Validation and concurrent-build caveat

JSON syntax, arithmetic, the 25 reservation records and fail-closed approval
flags passed host validation. A final read-only Image hash/header comparison
failed after the initial successful measurements during concurrent build work.
No changed artifact was investigated further. Consequently the Image digests and
sizes above are an **initial measured snapshot**, not a claim that current files
still match. Revalidate the finished build before consuming these constraints;
the unknown ABL map remains blocking even if every digest matches.

## Next safe host milestone

Implement, in a separately assigned host-only task, a **fail-closed layout
validator**, not a boot-image generator: decode each current Image and final
provided DTB, require explicit provenance-bearing nonzero RAM banks and effective
entry/DTB placements, subtract static and supplied live reservations, validate
the full Image span, alignment, DTB constraints and pairwise payload/lifetime
overlaps. With today's missing ABL map it must return **unresolved / no approved
layout**, not select an address. Test synthetic boundary/overlap cases including
both rejected literal entries above, common-base translation, zero-size RAM and
external-ramdisk overlap. Recheck digests after the other owner's integrated
initramfs rebuild, without touching that work now.

Resolve flame-specific ABL source/credible measured handoff evidence, compressed
payload acceptance and zero-ramdisk policy separately. Host format success alone
must never promote `hardware_approved` or `effective_memory_placement_proven`.

## Source identities and web evidence

- Linux and U-Boot exact checkout HEADs were read using `git rev-parse HEAD`;
  their commits match the existing provenance/build/review documents. Local file
  references above refer to those pins, not moving upstream documentation.
- AOSP pin `d2bb0af5ba6d3198a3e99529c97eda1be0b5a093`: small official Gitiles
  `include/bootimg/bootimg.h` (17,317 bytes, SHA-256
  `9adba595989e15b3343969cdc508df666e0c05d3b8a38aa362bd9945302c814e`) and
  `mkbootimg.py` (26,667 bytes, SHA-256
  `37d84b3d162e0bc62e36c1f4e1c63c85ea0caa9f29be023eb2f8efe006ad948c`)
  were fetched/decode-hashed in memory and match `manifests/sources.json`.
  [Header](https://android.googlesource.com/platform/system/tools/mkbootimg/+/d2bb0af5ba6d3198a3e99529c97eda1be0b5a093/include/bootimg/bootimg.h),
  [serializer](https://android.googlesource.com/platform/system/tools/mkbootimg/+/d2bb0af5ba6d3198a3e99529c97eda1be0b5a093/mkbootimg.py).
- [Flame community wiki](https://wiki.nura.eco/wiki/Google_Pixel_4_(google-flame)):
  direct retrieval blocked; indexed packaging text reobserved, not executed.
  No reliable flame temporary-U-Boot acceptance proof was found; this limited
  search does not establish that no successful experiment exists anywhere.
