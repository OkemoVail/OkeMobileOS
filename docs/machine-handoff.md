# Machine handoff — 2026-12-18

Two branches preserve the work:
- `shared-motion-engine`: current UI work, Sharpie engine and animation tests.
- `working-os-foundation`: Buildroot source preparation, bounded builds and VM probes.

Sharpie: native UI build passed; latest full UI run 127 passed, zero failures.
Python baseline on the UI checkout: 73/74 passed; packaging fails on the existing
initramfs checksum mismatch. Clock redesign is pending clarification: Clock app
or lock screen, iOS-inspired layout and soft blur without Liquid Glass.

OS: source-built authenticated guest runs Home and Notes side by side on
Sway/Pixman. Secure locking fails PAM authentication; browser/file manager,
persistent apps, recovery and updates remain unfinished. Latest agent reports
101/101 focused tests and 201/203 full tests; two missing generated artifacts.
Only about 1.75 GiB remained under the approved 40 GiB workspace allowance.
Review `docs/os-foundation.md` on the foundation branch before resuming.

Build directories, private QEMU binaries, source archives, VM images, logs and
generated credentials are intentionally not pushed. Manifest paths refer to the
previous machine's local evidence; do not represent them as present after cloning.
UI snapshot in the foundation branch predates Sharpie; refresh deliberately with
hash verification rather than assuming latest UI is in the guest.

No physical phone/drive operations are authorized. Protect the WD My Passport
backup drive: never use it as an install/flash target or write without separate
approval. Reconfirm exact Linux identity before any read-only access.
