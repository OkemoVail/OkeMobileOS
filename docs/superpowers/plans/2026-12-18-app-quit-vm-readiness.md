# True App Quit and VM Readiness Implementation Plan

> **For agentic workers:** Use executing-plans to implement inline, task by task.

**Goal:** Card dismissal really releases an app, then establish a safe route to booting the source-built OS in QEMU.

**Architecture:** Separate retained shell transition geometry from app-content lifetime. Destroy app content only after committed dismissal completes; ordinary Home navigation retains it. Reuse existing Buildroot/QEMU tooling for the VM, but first inventory this host and missing artifacts.

**Tech Stack:** Qt 6.8/QML, QProcess, Python, Buildroot, Linux, QEMU.

**Spec:** User-approved scope in this conversation: true quit first; VM preparation second; installations require separate approval.

## Global Constraints
- Preserve Sharpie transitions and centered cards with previous apps on the left.
- Quit stops app-owned timers and child processes, releases views and captures, and reopens fresh.
- Preserve saved user data; Home navigation is not quit.
- No physical disk, phone, or backup-drive operations.
- Do not assume prior-machine VM artifacts exist locally.
- Work inline; do not commit or push unrelated/local UI changes without authorization.

## Review Focus
- Dismissal interrupted before completion must not destroy content.
- Dismissing the active app must not leave the shell displaying a destroyed view.
- Clock timers must stop and terminal child processes must exit.
- Late capture callbacks must not resurrect dismissed app thumbnails.
- Reopening must recreate content without overwriting saved data.

## Task 1: App content lifecycle
**Files:** `ui/qml/Shell.qml`, `ui/qml/ClockView.qml`, `ui/shellprocess.cpp`, `ui/tests/tst_recents.qml`, and focused lifecycle tests as needed.
**Interfaces:** Add `quitApp(name)` and lazy content ownership while preserving `motionFor(name)` and stable transition surfaces.
- [ ] Inventory each app's transient state, saved data, timers, and child processes before choosing Loader boundaries.
- [ ] Write failing tests for committed dismissal, cancellation, active-app dismissal, timer/process cleanup, late capture invalidation, and fresh reopen.
- [ ] Run tests and confirm expected failures.
- [ ] Implement lazy app content lifetime and completion-triggered cleanup; retain shell geometry and saved data.
- [ ] Run full native QML suite and relevant C++/Python tests; report all failures.
- [ ] Capture native GPU frames for dismissal, return Home, and reopening; inspect them.

## Task 2: VM readiness and approved preparation
**Files:** `docs/os-foundation.md`, `docs/qemu-development.md`, `docs/machine-handoff.md`, `scripts/run-okemos-vm.py`, `scripts/okemos_build/vm.py`; add a current-host readiness report under `docs/`.
**Interfaces:** Existing VM runner remains the entry point; no arbitrary host disk targets or QEMU argument passthrough.
- [ ] Read existing build/boot instructions and artifact manifests.
- [ ] Inventory available virtualization tools, Linux build environment, free space, and existing guest artifacts read-only.
- [ ] Record exact missing prerequisites and recommend a host setup; obtain installation approval separately.
- [ ] After approval, prepare the Linux environment and source-built guest artifacts using repository tooling and bounded storage.
- [ ] Boot an isolated QEMU guest and collect serial kernel/login/shutdown evidence before attempting graphical UI.
- [ ] Refresh the guest UI deliberately from verified current sources; verify graphical boot separately.
- [ ] Report observed boot evidence and remaining blockers, never equating a desktop preview with an OS boot.
