# Shared Motion Implementation Plan

> **For agentic workers:** Use executing-plans to implement task-by-task.

**Goal:** All project-owned visual movement uses one idle-aware motion engine.
**Architecture:** QML singleton clock, shared analytical JS solver, scalar values,
target followers and frame subscribers. Existing motion presets remain intact.
**Tech Stack:** Qt Quick QML and JavaScript, native Qt CMake build and QtTest.
**Spec:** `docs/superpowers/specs/2026-12-18-shared-motion-design.md`

## Global Constraints
- Preserve user work in this checkout; no commits or host installations.
- No independent decorative animation clock; functional timers stay separate.
- Direct gesture tracking is immediate; reduced motion settles transitions.
- Preserve gentle close depth, no Home bounce, exact landing and reversal.
- Keep OS worktree and agent independent; immutable guest snapshot is not updated.

## Review Focus
- Destruction or unsubscribe during a tick must not leave stale listeners.
- Retarget must preserve velocity; zero-distance transitions must settle safely.
- Shared clock must stop at idle and resume with current frame elapsed time.
- Reduced motion must reach final target with no recurring decorative work.
- Rearranging/dragging must not animate pointer tracking or layout-owned properties.

### Task 1: Scheduler and scalar engine
Files: `ui/qml/Sharpie.qml`, `MotionMath.js`, `MotionValue.qml`,
`MotionFollow.qml`, `MotionPulse.qml`, `qmldir`, `ui/tests/tst_motion.qml`,
`ui/CMakeLists.txt`.
Interfaces: engine subscribe/unsubscribe/tick; values go/jump/stop/advance;
followers destination/animated/reducedMotion; pulses active/frame(seconds).
- [ ] Add failing real-object tests for idle, shared advance, retarget, reduced motion, destruction.
- [ ] Run QtTest, implement scheduler and extracted oscillator, rerun.
- [ ] Register local singleton and bundled resources for tests/live/packaged UI.

### Task 2: Shell migration
Files: `ui/qml/Shell.qml`, `ui/tests/tst_shell.qml`.
- [ ] Replace inline Spring with MotionValue wrapper preserving API and thresholds.
- [ ] Route wiggle, effect sampling and media frames through MotionPulse.
- [ ] Replace Qt spring Behaviors with target followers; retain direct drag response.
- [ ] Remove pause transitions in favor of explicit popup visibility lifetime.
- [ ] Verify close continuity, editing, controls, popup and reduced-motion tests.

### Task 3: Built-in apps and final verification
Files: `ui/qml/ClockView.qml`, `CalendarView.qml`, `MotionColor.qml`,
`ui/tests/tst_motion.qml`, `docs/ui-development.md`.
- [ ] Test Clock/Calendar target following and reduced motion; migrate animations.
- [ ] Audit every QML animation driver; document functional timer exclusions.
- [ ] Run all UI tests, native UI build and git diff --check; report failures explicitly.
