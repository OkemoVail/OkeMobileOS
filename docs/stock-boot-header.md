# Measured Pixel 4 stock boot header

The checksum-verified official `flame` Android 11 `RQ3A.211001.001` factory
bundle was inspected offline on 2026-12-15. No vendor scripts were executed,
images extracted to disk, devices accessed, or firmware flashed.

`scripts/inspect-stock-boot.py` rechecks the factory ZIP SHA-256, opens its
stored nested image ZIP through seekable archive streams, and reads only the
1660-byte `boot.img` header. A first attempt using a temporary nested ZIP copy
hit the `/tmp/opencode` disk quota; the automatically closed temporary file
was removed. The implementation now avoids that multi-gigabyte copy entirely.

Report: `artifacts/recovery/stock-boot-header.json`.

| Field | Measured value |
| --- | --- |
| Header version | 2 |
| Header size | 1660 bytes |
| Page size | 4096 bytes |
| Boot image size | 67,108,864 bytes |
| Kernel size | 20,686,849 bytes |
| Kernel address field | `0x8000` |
| Ramdisk size | 12,236,313 bytes |
| Ramdisk address field | `0x1000000` |
| Tags address field | `0x100` |
| DTB size | 1,040,576 bytes |
| DTB address field | `0x1f00000` |
| DTB file offset | 32,931,840 bytes |
| Recovery DTBO size | 0 |

These are raw stock header fields, **not independently verified effective RAM
placement** and not instructions to reuse them for U-Boot or mainline Linux.
The stock command line contains Android and UFS-specific settings; it must not
be copied into a storage-inert Linux probe. Bootloader relocation behavior and
temporary image acceptance remain unproven. The header does not establish AVB
validity or current handset firmware/slot health.

The four parser tests cover a synthetic v2 layout, invalid page size, component
truncation, and wrong magic. The inspector supports legacy v0/v1/v2 only and
fails closed for unsupported image types, unexpected component layouts, or
checksum mismatch. It is not a general AVB/image authenticator.

The user has authorized unattended **host-side** progress toward native Linux.
No boot, flashing, slot changes, or persistent phone writes are authorized by
this report. The Android bundle remains private recovery material, not okemOS.
