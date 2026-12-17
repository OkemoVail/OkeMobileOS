# Integrated UI continuity — independent final review

## Verdicts

- **Spec compliance: NOT YET PASS.** Canonical icon geometry, guarded image sources, backdrop-only dock removal, pressed-source capture, and settled-card diagonal reversal are compliant. Confirmed interruption/source-fallback defects below violate the broader continuity requirements. Native visual acceptance is also still open.
- **Code quality: CHANGES REQUIRED.** Independent center/size springs are a sound improvement, but initialization and ownership still depend on entry route and duplicated legacy progress channels. Passing current tests does not remove the defects identified by source inspection.
- **Verification: existing evidence only; no independent reruns.** Reviewed the approved spec/plan, progress ledger, motion/icon reports, independent icon review, both supplied review diffs, current relevant QML/source/tests, captured `motion-full-final.txt`, and the current CTest `LastTest.log`. No product edits, installs, builds, test executions, or agent spawning were performed. This report is the only file written.

## Defects requiring correction

### 1. High — fresh animated non-icon app gestures can replace the visible full-screen card with uninitialized geometry

**`ui/qml/Shell.qml:556-561`, `:308-315`, `:936-939`, `:1002-1004`.**

Reproduction by code path: on a fresh shell, unlock with motion enabled; open `clock` through `openPage("clock")` without an origin; let it settle; begin and commit a home/back gesture. This entry route renders the full-screen rectangle because `fromIcon` is false, but never initializes its independent center channels: they retain their default zero values. `aimReturn()` only changes return metadata. `commitGesture()` sets `src.fromIcon = true` before navigation, immediately exposing those center channels; `prepareReturn()` then sees `fromIcon` already true and skips `fullGeometry()`. Baking consequently samples the wrong rectangle, not the pre-release visible pose. The card jumps on both axes. An app reentered by this route after a previous close can expose stale source-sized channels instead.

The new diagonal test opens the app while reduced motion is still true (`ui/tests/tst_shell.qml:92`), so `settle()` initializes its geometry and masks this path. Initialize channels whenever entering a fresh non-icon full-screen route, or fold the rendered gesture pose before changing `fromIcon`.

### 2. High — removal during an unfinished widget launch does not establish a reachable fallback

**`ui/qml/Shell.qml:308-315`, `:1035-1036`, `:1188-1195`.**

Reproduction by code path: launch a home widget with reduced motion disabled, remove that widget while the launch is still below `morph = 0.98`, then go home before the launch finishes. The home-order listener only re-aims cards whose morph target is already zero, so removal during opening does not resolve ownership or the return target. `prepareReturn()` deliberately skips `aimReturn()` for a partial icon/widget launch. The removed `launchItem` becomes null, but `returnRect`/`launchPoint` remain the destroyed widget's captured geometry, and no fallback icon is restored/claimed. The card switches to its icon face and closes to a widget-sized stale target rather than a reachable icon. Removing the app icon too makes the missing fallback especially clear.

Current removal coverage launches under reduced motion first (`ui/tests/tst_shell.qml:121-125`), making morph exactly one and forcing the safe branch. Revalidate source reachability on partial close as well as during an existing return, without replacing current geometry.

### 3. Medium — releasing a gesture during an in-flight launch discards existing independent geometry velocity

**`ui/qml/Shell.qml:556`, `:947`, `:973-982`.**

`travelStop()` invokes `stop()` on every geometry spring and zeros its velocity. The subsequent bake seeds center/width/height solely from gesture zoom/translation rates. If the app is still growing or moving when the gesture begins/releases, the rendered derivative also contains the original center/size channel velocities multiplied by the current zoom. Those terms are lost. Both position axes may remain geometrically continuous, yet velocity is discontinuous, contrary to the approved current-pose-and-velocity contract.

Preserve the geometry-channel velocities before stopping them and apply the full transform derivative when folding the gesture pose. Existing velocity tests assert only legacy `morphVelocity`/`morphPositionVelocity` from a settled app (`ui/tests/tst_shell.qml:375-388`); they do not measure the new channels or this interruption.

### 4. Medium — gesture-close reversal changes the corner-radius basis immediately

**`ui/qml/Shell.qml:896-904`, `:994-995`.**

During a baked gesture close, the visible radius interpolates between the return-source radius and `closeRadius` using morph. Reopening immediately clears `closeBaked`, switching to `openingCornerRadius()` plus the current transform-derived radius, without capturing the current rendered radius. These expressions are not equal for a typical partial return. For example, at morph 0.5 with a roughly 28 px baked radius and a roughly 14 px icon radius, close renders about 21 px; reopening renders about 31 px with identity zoom. The geometry remains in place but the silhouette jumps.

Preserve and retarget the rendered radius alongside the card pose, or use a continuous shared radius basis. The diagonal reversal test compares only X/Y/width/height (`ui/tests/tst_shell.qml:61-66,91-99`) and cannot detect this.

## Compliance that is established by inspection

- **Pressed source geometry:** `capture()` uses shell-space mapped bounds rather than layout dimensions. The icon/home/Today data-driven tests disable reduced motion before pressing and immediately compare all four rendered bounds. These are meaningful animated regressions, not merely final-state checks. Rotation during edit mode is outside normal launch paths, which reject edit-mode taps.
- **Settled-card diagonal release/reopen and visible route switching:** independent center X/Y and width/height targets retain values on ordinary retargeting. The obsolete dominant-axis reconstruction is removed. The route-switch test checks a genuinely animated return, although its initial widget launch is immediate. Different response ratios for placement/width/height are acceptable: the user asked for a cohesive system, not identical timing.
- **Normal source ownership:** icon cover and widget `hideSource` prevent duplicate visible faces during an ordinary launch/return. Original icon arrivals and home-widget arrivals are pinned; widget return geometry is measured in home's resting coordinate system. Reachable fallback restoration works on the fully-open removal path. The interrupted path in finding 2 remains a correctness defect.
- **Reduced motion:** root cleanup ends gestures and lock drag and clears launch-tile/landing speed; page springs settle and shared press springs jump to one. Widget hiding/pinning is gated off. Existing return and gesture tests check useful immediate state. These checks do not replace native observation of re-enabling motion or all source-ownership sequences.
- **Icons:** the supplied generator diff constructs one rotated/reflected G2-convex rounded-square outline, and all seven SVG backgrounds plus the normalized press-overlay path derive from it. Independent numeric tests cover joins, symmetry, bounds, convexity, and supporting-line safe area. I agree with the prior icon review's Task 1 approval; sampled convexity/bounds are an optional hardening opportunity, not a demonstrated defect. The card's circular mask is honestly documented as approximate, and icon artwork is outside that app-body mask rather than falsely claiming exact silhouette equivalence.
- **Icon guards and dock:** `iconSource()` allowlists all seven app names, returning empty for unknown/empty/path-like identifiers. `homeDock` is an unpainted Item with unchanged layout/Row/app tiles, and the gesture bar remains separate. Search/status frost remains appropriately outside the requested dock-decoration removal. The source-readiness/bare-dock test checks actual Image readiness and retained affordances.
- **Protected source:** `ui/shellprocess.cpp:5-8,67-78` retains the Linux-only include/interrupt guard required for the Windows preview. Neither supplied workstream diff modifies it; this review did not edit it.

## Evidence, intermittent failure risk, and native limits

- Captured `C:\Users\fredd\AppData\Local\Temp\opencode\motion-full-final.txt` records **69 passed, 0 failed**, 71.961 s; only the two deliberately missing-wallpaper warnings appear. Current `ui/build/Testing/Temporary/LastTest.log` records a further **CTest pass**, 73.12 s, with no GUI-runner test text. The motion report also records its final build/CTest pass; these are accepted existing evidence, not reviewer-run validation.
- The motion report explicitly records an intermediate unexplained CTest failure. **Intermittent failure risk remains unresolved.** Isolated tests and later green full runs do not establish its cause. Repeated integration runs should capture runner output to a file and retain the failing case before claiming stability. Existing fixed-wait intermediate assertions and shared Shell state are plausible risks, not a proven diagnosis.
- Full Python evidence in the icon report is **73 tests: 65 passed, 6 errors, 2 skipped**, with Windows/Linux-host assumptions (`/tmp/opencode`, `os.O_NOFOLLOW`) and a missing pinned kernel image reported separately. It is not an entirely green repository suite.
- No native GPU idle/pressed/launch/return captures or normal-speed sequences were provided to this review. The silhouette sheet is not QtSvg/QML output. Native all-icon readability at 38/40/62 px, raster overlay agreement, dynamic face/card handoff, backdrop-free appearance, and persistent Home/Basic-style relaunch still require the integration owner's inspection. Software/offscreen event-loop tests establish useful behavior, not GPU blur quality, sustained 60/120 FPS, physical Pixel touch latency, or compositor performance.

**Recommendation:** correct findings 1–4 through the motion owner, add animated regressions for their actual entry/interruption paths (including geometry velocity and radius), then perform captured integration verification and native normal-speed review. Do not mark complete UI acceptance green solely from the existing passing suite.
