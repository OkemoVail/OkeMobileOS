# Shared motion engine

Approved direction: one shared frame clock and analytical spring solver for all
project-owned shell and built-in-app animation. Different interactions retain
their presets; this is not one identical curve for all movement.

Create a local QML singleton scheduler, scalar motion values, target-following
values, color interpolation and frame subscribers. Extract the existing exact
damped oscillator without changing its rest thresholds or velocity semantics.
The scheduler runs only while subscribed motion exists, distributes the same
elapsed time to each subscriber, and tolerates removal/retargeting during ticks.
Destroyed objects unsubscribe. Reduced motion completes decorative transitions.

Migrate shell springs, icon/widget rearrangement, scale feedback, Clock alarm
controls and Calendar month slides. Frame-driven effects and repeating decorative
motion share the clock. Functional wall-clock, alarm, stopwatch, dismissal and
cooldown timers remain functional timers. Direct gesture tracking remains direct.
External application/toolkit internals are outside the engine's control.

Preserve gentle continuously velocity-driven icon closing, no upward throw,
bounce-free Home, exact source/card handoffs and original uncommitted user work.
No host installs, commits, phone or disk operations. The OS subagent owns its
separate worktree and existing immutable input snapshot.

Alternatives: shared presets around independent Qt animators would be smaller but
would not satisfy one engine; a new C++ runtime would add host/target integration
cost unnecessarily. Use QML/JavaScript and the existing analytical oscillator.

Acceptance: one frame driver, no project-owned parallel Qt animation drivers;
engine tests for elapsed time, retarget, destruction and idle shutdown; built-in
apps/reduced-motion tests; complete UI suite and native UI build. This establishes
software continuity, not device frame-rate or external toolkit coverage.
