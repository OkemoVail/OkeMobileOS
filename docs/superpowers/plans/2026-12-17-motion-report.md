# Tasks 2–3 motion implementation report — 2026-12-17

## Outcome

Implemented the assigned native QML motion and dock integration. Final Windows
Qt 6.8.3 / MinGW build succeeded; final CTest `shell-interactions` passed
(1/1, 72.62 seconds). Changes remain uncommitted. The repository's preview was
closed using `CloseMainWindow` before linking; no unrelated process was stopped
and no persistent preview was relaunched.

## Ownership and scope

Edited `ui/qml/Shell.qml`, `ui/qml/HomeWidget.qml`, `ui/tests/tst_shell.qml` and
`docs/ui-motion.md`, plus this report. No helper registration or CMake edit was
needed. Did not edit `ui/shellprocess.cpp`, Python tests, icon generator or icon
assets. The existing CMake build itself ran the icon generator after the other
worker's edits; its exported interface remains unchanged (`IconShape.path` and
`cornerRadiusRatio`). Did not create worktrees, spawn agents, commit or push.

## Red evidence (before production edits)

Added native animated tests first and ran them with reduced motion disabled.
Command was `qmltestrunner -input ui/tests -o <temp>/motion-red.txt,txt` with the
five `NativeShell::test_continuity...` selectors. Environment used Basic controls,
offscreen platform and software backend. Output: **2 passed, 7 failed**, 1129 ms.
The two passes were test-case setup/cleanup; the data-driven test supplied three
failures.

| Regression | Observed baseline failure |
| --- | --- |
| Diagonal gesture-close reversal | X 24.55 vs expected 152.48: dominant-axis reconstruction lost the other axis |
| Empty icon | Source `assets/icons/.svg` instead of empty; Qt reported `Cannot open` |
| Pressed icon launch | X 149 vs expected 151.46 |
| Pressed home-widget launch | X 26 vs expected 27.98 |
| Pressed Today-widget launch | X 16.19 vs expected 19.36 |
| Reduced motion during widget gesture | Gesture remained `home` instead of empty |
| Widget→icon route switch while closing | X 143.55 vs expected 108.88 |

Baseline evidence is retained at
`C:/Users/fredd/AppData/Local/Temp/opencode/motion-red.txt`.

## Implementation decisions

- `PageMotion.session` captures source identity, rendered shell-space rectangle,
  radius, face and return target. Bounds include press and ancestor transforms.
  The card is opaque at its first source-sized pose.
- Center X/Y and width/height have independent existing `Spring` instances.
  Gesture release folds its rendered pose and separate velocities into those
  channels. Reversal changes targets only; the dominant-axis `unbake()` path was
  removed. Public routing, gesture APIs, morph progress and existing landing
  tests remain compatible.
- Route changes while the same card is visible retain its source metadata;
  return target measurement does not change the visible card's coordinate basis.
- Original icon/widget arrivals are pinned. Missing/unreachable widgets fall
  back to the named icon; an absent home icon is restored for a reachable return.
  Home-order changes during closing re-aim channels without rebasing their pose.
- Home depth reads active session progress. Icon/app blending remains
  complementary, and source hiding follows card ownership. Reduced motion ends
  gestures, clears lock drag, launch-tile ownership and landing speed, settles
  spring channels, releases widget hiding and unpins widget arrivals immediately.
- Home and Today interactive owners use shared `PressMotion`; HomeWidget's
  competing `SpringAnimation` was removed. Press remains 0.16 / 1; release is
  reduced to 0.24 / 0.8 for restrained feedback.
- URL construction is centrally allowlisted against named apps. Empty, unknown
  and path-like identifiers yield an empty source. All seven named images are
  checked for native `Image.Ready` status.
- `homeDock` is now an unpainted Item with its existing ID, geometry and row,
  plus an objectName for tests. Only fill/border/radius/frost decoration was
  removed. App tiles and gesture bar remain.

## Green verification

1. Full native runner after the initial implementation: 63 passed / 3 failed.
   The old tall-card containment assertion exposed overly fast height growth;
   center/height response ratios were corrected without clamping the visible
   pose (clamping would break diagonal continuity).
2. The other two failures (`test_customization`,
   `test_editModeRemoveAndRestore`) passed in isolation. Setup was retaining
   widget return metadata across tests, so `init()` now clears gesture, widget
   return, launch tile and old app motion. This avoids cross-case contamination.
3. Full runner then passed 67 cases. Additional acceptance cases cover removed
   widget/icon fallback, Today source becoming unreachable and reduced motion
   during return. These supplementary checks passed after implementation; only
   the seven original failures above constitute demonstrated red/green evidence.
4. One intermediate CTest run failed with no test text (Windows GUI runner does
   not emit console output). Its two newly added tests passed in isolation and
   the full runner immediately afterward passed **69 / 0**, 71961 ms, recorded
   in `<temp>/motion-full-final.txt`. The precise intermediate failure was not
   captured; do not treat that run as green or claim its cause is known.
5. Final `cmake --build ui/build --parallel 2`: exit 0; QML compilation and link
   succeeded after the final corner-radius adjustment.
6. Final `ctest --test-dir ui/build --output-on-failure`: exit 0; 1/1 passed,
   72.62 seconds. Expected warning coverage remains the deliberately missing
   wallpaper test (two `missing-wallpaper.png` warnings). No `.svg`/unknown-icon
   warnings appeared in the full captured green runner.

Full Python suite is the integration owner's task; this worker did not run or
claim it green. Linux-host and missing kernel-artifact failures must be reported
by integration separately.

## Motion review and honest limits

| Before | After | Why |
| --- | --- | --- |
| Dominant-axis reopening reconstruction | Independent shell-space channels | Preserves both axes, dimensions and momentum during interruption |
| Layout-size launch source | Rendered pressed face capture | First visible frame matches the actual touched object |
| Independent widget spring feedback | Shared shell PressMotion | Avoids competing clocks and reduced-motion leaks |
| Dock frost, border and rounded decoration | Unpainted Item | Removes only the requested backdrop without removing app affordances |

**Interruptibility/origin/accessibility:** Automated geometry and immediate
settlement checks pass, including existing home/back gestures and landing
handoff. The icon/card radius is a circular approximation during the transition,
not an exact continuous-corner mask or an exact iOS 27 reproduction.

**Performance:** Native Qt Quick card width/height and mask geometry still change
per frame, and the retained JS springs use `FrameAnimation`. This is not a
browser DOM/CSS layout system; web GPU-only prescriptions cannot be applied
literally. The app content stays full-screen laid out and scales inside the card,
but changing masks/offscreen layers/blur can still cost frames. No sustained
60/120 FPS or phone-latency claim is justified by these tests.

**Visual review pending:** This worker did not capture native GPU idle/pressed/
launch/return screenshots or review normal-speed motion. The integration owner
must perform those checks and relaunch the persistent Basic-style preview.
Software/offscreen testing does not validate blur, Pixel touch feel or compositor
behavior. The intermediate unexplained CTest failure also warrants monitoring
on repeat integration runs; final passing evidence does not erase it.

## Follow-up: final-review findings 1–4

Read the exact reproduction paths in `2026-12-17-final-review.md`. Added four
animated checks before follow-up production edits, without changing other
workers' files or the Windows guard.

### Red evidence and limits

`review-red-5a1db462-c837-4064-9ade-48e2abc78306.txt` in the approved temp folder
records two meaningful failures:

- Partial widget launch/removal/immediate close did not restore a reachable icon.
- Independent geometry derivative: center-X velocity 570.80 vs expected 1551.27.

The fresh animated non-icon close and rendered-radius reversal checks **passed
before the fix**. A second pre-fix run,
`review-red-ca823bec-82a5-4d23-b7f2-3b73ce215f03.txt`, also passed those two checks
after making the fresh-shell motion/gesture assertions explicit and changing
the radius sample to a partial return. Thus findings 1 and 4 were addressed
defensively from the source paths; this worker cannot honestly claim a failing
behavioral reproduction for those two findings. Finding 3 and finding 2 have
demonstrated red/green evidence.

### Implementation

- Every fresh non-origin entry explicitly initializes full-screen center/size
  channels and zero radius, instead of relying on reduced-motion `settle()`.
- `prepareReturn()` revalidates widget reachability even below morph 0.98.
  Captured widget identity survives destruction of its QML Item reference;
  missing widget/icon sources establish and claim a reachable app-icon return
  without replacing current center/size channels.
- Gesture commit snapshots independent geometry velocities **before**
  `travelStop()` zeros them. Bake uses the full transform derivative:
  `centerVelocity * zoom + (center - origin) * zoomVelocity + translationVelocity`
  and `sizeVelocity * zoom + size * zoomVelocity` on both axes/dimensions.
  All four derivatives are computed before mutating any channel: QML value-type
  references can reflect those mutations, which initially produced a second
  incorrect width derivative and was caught by the new test.
- Radius now has its own existing Spring channel. Capture initializes it;
  release snapshots the **rendered** gesture radius before ending the gesture;
  folding initializes that channel to the rendered value; close/reopen only
  retarget it. This removes the `closeBaked` expression switch as a radius basis.
  Fully open cards settle to zero radius; return radius targets widget/icon
  radius. No exact continuous-mask claim is made.

### Captured verification and remaining intermittent failure

All log names below are unique and located in
`C:/Users/fredd/AppData/Local/Temp/opencode/`:

| Run | Result |
| --- | --- |
| `review-green-656d1665-08bf-4da2-91ac-ecf750b9669d.txt` | 70 pass / 3 fail: width derivative, missed radius sampling window, icon overshoot |
| `review-target-d2f46526-0125-475f-9d5f-fb1637d6ae6c.txt` | Icon overshoot and radius pass; width derivative fails (1031.56 vs 992.17) |
| `review-full-ce718970-40cc-4ebc-b737-aaab63d110b1.txt` | Full runner exit 0 after derivative calculation order fix |
| `review-ctest-16ddd02b-116a-44e4-a595-9e98fd2f2658.txt` | Final CTest 1/1 passed, 78.12 s |
| `review-final-946747f7-df2b-42c2-bb4b-6a697b6a859a.txt` | 72 pass / 1 fail: `test_iconHidesUnderCardAndLandsWithBounce`, sampled max scale exactly 1 |
| `review-confirm-48feb196-0372-403e-a1e8-8584b77a0cac.txt` | All four review-path checks pass, exit 0 |

Final `cmake --build ui/build --parallel 2` succeeded, including QML compilation
and link. No preview was running at the graceful-close check; no persistent
preview was launched. Final CTest passed but the later direct full runner
**was not entirely green**. The earlier unexplained failure now has a reproduced
intermittent symptom by name: the pre-existing icon landing overshoot sampling
assertion sometimes observes max scale 1. Its exact cause is still unproven;
neither isolated passing runs nor one green CTest justify claiming stability.
The four requested correctness paths pass; integration should monitor/resolve
that landing check before an unqualified whole-suite acceptance claim.

Radius sampling now uses 4 ms observations to catch a short partial-return
window rather than QtTest's coarse `tryVerify` polling. No unrelated product
landing tuning was made just to suppress the intermittent overshoot assertion.
Only expected missing-wallpaper warnings remain in captured full runs. Native
normal-speed launch/return review and performance limits remain as above; the
parent's clean Home capture does not establish dynamic continuity or phone FPS.

## Follow-up: diagnosed landing overshoot test failure

The disclosed `test_iconHidesUnderCardAndLandsWithBounce` failure was investigated
without changing production landing behavior. The captured diagnostic run
`landing-diagnose-469619da-9436-4016-9d52-c7748b1b4afc.txt` failed the old assertion
while logging **every** real icon scale update. Its trajectory reached
`1.000250941352249` (velocity `0.007449998582868349`) and then settled to exactly
1 on the next update. The fixed 16 ms polling loop nevertheless recorded max 1.
This directly establishes a **phase-sampling flaw**, not absent production
overshoot. The spring's 0.0005 rest threshold makes this small peak brief.

The test now connects to native `scaleChanged` updates for its full trajectory,
and waits at most four seconds for source handoff plus both return/landing
completion. It retains the original strict assertions `minScale < 1`,
`minScale > 0.98` and `maxScale > 1`, and adds proof that source ownership changes
only at the landing gate within 16 px of the target, that the card relinquishes
opacity, and that all motion settles. Thus the assertions were not weakened or
removed, and production spring tuning was not adjusted merely to pass a test.
Connections are disconnected before the final assertions; failures retain the
trajectory for diagnosis.

An intermediate test-edit run,
`landing-fixed-acec34fa-451d-4ae9-a60f-904728a959d4.txt`, failed a newly added
`cardOpacity === 0` assertion made synchronously inside `coverChanged`.
This was an observer-order mistake: sibling dependent bindings had not all
updated inside that signal callback. The opacity assertion was moved to the
bounded completed-state checks, while landing/position handoff checks remain
at the source ownership event. This failure is recorded, not omitted.

Final verification under Qt 6.8.3 / Basic / native offscreen software runner:

| Unique log in approved temp folder | Exact result |
| --- | --- |
| `landing-full1-a70abb6f-c54e-4231-a34f-f069031b66ba.txt` | 73 passed, 0 failed, 75969 ms, exit 0 |
| `landing-full2-308e4c6e-27fa-4d4e-8acf-b7a8e5bf574f.txt` | 73 passed, 0 failed, 77183 ms, exit 0 |
| `landing-ctest-786f474d-94e6-42a6-872a-c8219a2f90ca.txt` | CTest 1/1 passed, 77.89 s, exit 0 |

Only the two deliberately missing-wallpaper warnings appeared in either full
runner. This follow-up changed only the assigned QML test and this report;
no build was necessary for a test-only change, no protected/product/icon files
were changed, no commits were made, and no preview was launched. The full QML
suite now has two consecutive captured green runs plus green CTest. Native GPU
motion/physical-phone performance acceptance remains separate as documented.

## User-approved fixed-pixel expansion radius correction

Opening now holds the captured icon/widget corner radius fixed in pixels until
all fullscreen card channels settle; fullscreen handoff alone makes it zero.
It neither scales proportionally with card size nor interpolates toward zero
during expansion. Close still uses the shared radius spring. A close reversal
holds its current rendered radius through the resumed expansion, avoiding a
jump back to the original source radius. The public opening-radius helper and
its existing test now describe the newly approved fixed-pixel behavior.

Added animated icon/widget data-driven regressions first: initial, mid (morph
≥0.4), near-full (≥0.95 while running) and fullscreen radius are checked. Baseline
`radius-red-76ccbe64-a6c5-4698-a25b-6bfac786e2e7.txt` records **2 failures**:
icon radius 7.82021 vs 13.8694 at morph 0.4353, and widget radius 11.50908 vs 22
at morph 0.4764. This demonstrates the old expansion shrank the pixel radius.

Verification logs in the approved temp folder:

- `radius-focus-bad757ce-08dd-4a55-9f7c-9a7bf8e9c0d2.txt`: **7 passed / 0 failed**,
  including existing close/reopen rendered-radius continuity and app handoff.
- `cmake --build ui/build --parallel 2`: exit 0; QML compile and link succeeded.
- `radius-full-1b5caf16-2acb-497b-90b8-fe45e73b04dd.txt`: **75 passed / 0 failed**,
  76498 ms, exit 0. Only the two expected missing-wallpaper warnings appeared.

The repository preview was gracefully closed with `CloseMainWindow` before
rebuild and not relaunched. No icon geometry, dock, protected Windows guard,
dependencies, commits or subagents changed. Native visual review/relaunch
remains with the parent; fixed-pixel tests do not certify GPU/phone performance.
