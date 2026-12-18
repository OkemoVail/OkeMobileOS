# Machine handoff — 2026-12-18

## Latest Windows UI handoff

- Switcher uses centered overlapping cards with older apps on the left. Focused app returns solid to its Home icon; other cards fade independently.
- Sharpie supports pause/resume preserving velocity and per-operation frame timing.
- Completed card dismissal destroys app content and releases captures; reopening starts fresh. Home navigation retains content; Notes and calendar data remain shell-owned.
- Latest Windows source build succeeded; full software-rendered QML suite: 142 passed, zero failures. Native GPU captures inspected for Settings/Clock switcher and icon return; full GPU suite previously showed seven failures and is not certified clean.
- Terminal Loader destruction calls ShellProcess cleanup, but descendant-process termination remains unverified on Linux. Verify this before claiming every app background process quits.
- User will continue on another Linux machine. No WSL installation or VM boot happened on this Windows host. See `docs/vm-readiness-windows.md` and the app-quit/VM readiness plan.
- Refresh the guest UI from these sources; prior guest snapshots do not include this work.

All work is combined on `main`: current UI work, Sharpie engine and animation
tests, plus Buildroot source preparation, bounded builds and VM probes.

Sharpie: native UI build passed; latest full UI run 127 passed, zero failures.
Python baseline on the UI checkout: 73/74 passed; packaging fails on the existing
initramfs checksum mismatch. Clock redesign is pending clarification: Clock app
or lock screen, iOS-inspired layout and soft blur without Liquid Glass.

OS: source-built authenticated guest runs Home and Notes side by side on
Sway/Pixman. Secure locking fails PAM authentication; browser/file manager,
persistent apps, recovery and updates remain unfinished. Latest agent reports
101/101 focused tests and 201/203 full tests; two missing generated artifacts.
Only about 1.75 GiB remained under the approved 40 GiB workspace allowance.
Review `docs/os-foundation.md` before resuming.

Build directories, private QEMU binaries, source archives, VM images, logs and
generated credentials are intentionally not pushed. Manifest paths refer to the
previous machine's local evidence; do not represent them as present after cloning.
The OS build's UI snapshot predates Sharpie; refresh deliberately with
hash verification rather than assuming latest UI is in the guest.

No physical phone/drive operations are authorized. Protect the WD My Passport
backup drive: never use it as an install/flash target or write without separate
approval. Reconfirm exact Linux identity before any read-only access.
