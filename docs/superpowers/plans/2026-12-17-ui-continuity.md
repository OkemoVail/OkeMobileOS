# UI Continuity Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development to implement this plan task-by-task. Track progress with checkboxes.

**Goal:** Seamless icon/widget launches and returns, consistent iOS-inspired icons, and a backdrop-free bottom app row.

**Architecture:** Retain Qt/QML and the existing spring engine. Centralize captured launch geometry and face ownership, retarget from the current pose, and generate every icon silhouette from one definition. Assign one owner to Shell.qml; icon generation is an independent workstream.

**Tech Stack:** Qt 6.8.3 Windows preview, QML, existing JavaScript springs, Python unittest, CMake/CTest.

**Spec:** `docs/superpowers/specs/2026-12-17-ui-continuity-design.md`

## Global Constraints
- No new dependencies, hardware operations, kernel changes or unrelated terminal work.
- Preserve the uncommitted Windows guard in `ui/shellprocess.cpp`.
- Keep the bottom app row and gesture bar; remove only dock decoration.
- Describe the silhouette as iOS-inspired, not an exact iOS 27 reproduction.
- Keep immediate-settle reduced motion and existing gesture semantics.
- Do not commit or push without authorization.

## Review Focus
- Diagonal gesture reversal preserves both axes and dimensions.
- Launch route changes preserve the visible card's coordinate basis.
- Removed/off-page widget sources fall back without stranded hidden items.
- Reduced motion toggled during press/return releases all ownership.
- Empty and unknown app identifiers never request invalid SVG assets.

## Task 1: Canonical icon geometry (icon subagent)
**Files:** `scripts/generate-icons.py`, `tests/test_icons.py`, generated `ui/qml/assets/icons/*.svg` and `icon-shape.js`; adjust `icons.json` only for palette consistency.
**Interface:** Preserve generator CLI, `OUTLINE`, and exported shape/radius names consumed by Shell.qml. Communicate any necessary changes before altering them.
- [ ] Add numeric tests for symmetry, bounds, convexity, tangent alignment and smooth curvature joins; confirm current geometry fails the targeted smoothness checks.
- [ ] Implement a single normalized outline with smooth convex corners and regenerate assets; retain glyph safe area and shared overlay geometry.
- [ ] Run `python -m unittest discover -s tests -p test_icons.py -v` and generator `--check`; require all tests to pass.
- [ ] Review at 38/40/62 logical pixels and verify outline/overlay agreement. No hand editing generated SVGs.

## Task 2: Unified launch and return (motion subagent, exclusive Shell.qml owner)
**Files:** `ui/qml/Shell.qml`, `ui/qml/HomeWidget.qml`, `ui/tests/tst_shell.qml`, `docs/ui-motion.md`; add a focused motion helper and register it in `ui/CMakeLists.txt` only if necessary.
**Interface:** Preserve public routing and gesture APIs used by existing tests. Share one captured descriptor containing source identity, shell-space rendered rectangle, radius, face and return target. Independent position X/Y and size channels retain their current values/velocities on retarget.
- [ ] Add animated regressions with reduced motion disabled for icon, home-widget and Today-widget launches; assert initial geometry matches rendered pressed bounds.
- [ ] Add regressions for diagonal release/reversal, route switching while closing, source disappearance and mid-transition reduced motion. Confirm targeted tests fail before implementation.
- [ ] Consolidate session geometry/ownership, press feedback, pinning and hand-off around existing springs. Preserve current pose before retargeting or changing source metadata; use a reachable icon fallback.
- [ ] Derive home depth/source hiding/face blending from session state. Remove competing widget press animation. Ensure immediate reduced-motion settlement cancels press, gesture, landing and hidden-source state.
- [ ] Run CMake build and CTest shell-interactions; update motion documentation to describe current behavior without contradictory historical claims.

## Task 3: Icon/dock integration (same Shell.qml owner, after Task 1 geometry contract)
**Files:** `ui/qml/Shell.qml`, `ui/tests/tst_shell.qml`.
- [ ] Add tests for empty/unknown icon sources and readiness of every named icon; assert bottom app row and gesture bar remain available.
- [ ] Guard image URL construction centrally, using an empty source or existing valid fallback for unknown identifiers.
- [ ] Replace dock decoration with an Item, retaining `homeDock` identity, layout, tiles, arrival/return and gesture behavior. Remove only fill, border, radius decoration and frost.
- [ ] Align icon/card hand-off shape and palette with canonical generated geometry without claiming circular corners reproduce its mask exactly.
- [ ] Run CTest and capture idle/pressed/launch/return views to confirm no missing-icon warning or dock backdrop.

## Task 4: Independent review and native relaunch (integration owner + fresh reviewer)
- [ ] Review combined diff against spec and the five review-focus conditions; correct blockers through the owning subagent.
- [ ] Close only the preview executable from this repository, build with the user-local Qt/MinGW toolchain and run `ctest --test-dir ui/build --output-on-failure`.
- [ ] Run full `python -m unittest discover -s tests -v`; report Linux-specific and missing kernel-artifact errors separately.
- [ ] Inspect native captures and normal-speed launch/return sequences; report any limits of automated visual/motion verification.
- [ ] Relaunch on Home with Basic style, confirm a responding window and inspect stderr. Summarize changes and remaining warnings, leaving all changes uncommitted.
