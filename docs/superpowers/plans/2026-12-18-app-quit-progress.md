# Progress — 2026-12-18-app-quit-vm-readiness.md

- Task 1 in progress: inventory completed. AppCard content currently eager; Clock timers belong to ClockView, terminal already uses Loader with ShellProcess destruction cleanup. Notes/calendar data belong to Shell and must survive destruction.
- Ruling: retain stable AppCard motion hosts and move content into a Loader; initially preserve eager compatibility, release on quit and recreate on launch. Home widgets require model fallbacks after content destruction.
- Task 2 blocked on approval of exact Linux prerequisites; WSL not installed, QEMU not on PATH, old-machine guest artifacts absent from Git.
- Task 1: initial true-quit regression RED→GREEN; full QML run 141 passed. Follow-up Home retention and saved Notes coverage added. Terminal process-tree cleanup on Linux remains unverified; do not claim full lifecycle completion.
- Task 2 readiness: C: approximately 16.4 GiB free, below previous 40 GiB source-build allowance. See `docs/vm-readiness-windows.md`. Installation/boot not attempted.
- Latest source build passed; final full QML suite 142 passed, zero failures. User requested push and will continue on another Linux machine. Terminal descendant-process verification, additional cancellation/late-capture coverage, and VM boot remain unfinished.
- Pre-flight: VM consumes current UI sources, not lifecycle APIs. No conflicting shared interfaces.
