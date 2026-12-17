# Motion findings 1–4 and landing observer — scoped re-review

## Final recommendation

- **Scoped spec compliance: PASS. All four findings are ADDRESSED.** The initialization, partial-source fallback, independent geometry derivative, and radius-basis changes satisfy the reviewed requirements by inspection. Findings 2/3 also have reported demonstrated red/green evidence; findings 1/4 do not.
- **Code quality: APPROVE for preview relaunch.** No newly introduced high/medium-severity defect was identified in the reviewed follow-up. The landing-test observer correction is meaningful and preserves the original behavioral assertions.
- **Proceed with the repository's Home/Basic-style native preview relaunch and normal-speed launch/return inspection.** This is not an unconditional declaration of complete native motion/physical-device acceptance. The previously inspected clean Home capture establishes idle dock/icon appearance, not dynamic continuity or GPU performance.

## Scope and evidence boundaries

Read the earlier final review, updated `2026-12-17-motion-report.md`, supplied `C:\Users\fredd\AppData\Local\Temp\opencode\okemos-motion-fixed-review.diff`, and current relevant `ui/qml/Shell.qml` and `ui/tests/tst_shell.qml`. Inspected the final full-run totals and CTest capture already on disk. No builds/tests were rerun, no installations or agents were used, and no product files were edited. This report is the only new file written.

## Finding-by-finding verdicts

### Finding 1 — fresh non-icon geometry initialization: ADDRESSED

**Current code:** `ui/qml/Shell.qml:329-336,848-857`.

Fresh non-continuing entries without an origin explicitly call `fullGeometry()`, initializing both centers, both dimensions, and radius before navigation exposes the new geometry channels. Origin-based entry still captures the rendered source. Continuing cards are not reinitialized, preserving the current pose/velocity on reversal. `prepareReturn()` retains its initialization for non-icon cards (`:311`). This removes dependence on reduced-motion settlement for the reviewed entry path.

**Coverage and honesty:** `ui/tests/tst_shell.qml:61-72` creates an independent fresh shell with default motion enabled, verifies a non-icon entry and an allowed diagonal gesture, and compares both centers and dimensions at release. The worker explicitly reports that this test passed in two pre-fix runs. Therefore the prior source-path concern is now defensively addressed, but its proposed visible jump was **not behaviorally reproduced**. My earlier report's characterization as a confirmed behavioral correctness failure was stronger than the available execution evidence; this re-review supersedes that characterization, without inventing a red result.

### Finding 2 — partial widget destruction/fallback: ADDRESSED

**Current code:** `ui/qml/Shell.qml:308-317,292-305,850`.

`prepareReturn()` now checks captured widget identity and current reachability even below morph 0.98. The identity string survives destruction of the Item reference; missing/changed widget return sources or a missing icon trigger `aimReturn()`. That function restores a missing home icon, selects the reachable target, updates return bounds, and claims `launchTile`, without jumping the independent card geometry. Normal partial reversals into an existing reachable source remain possible.

**Coverage:** `ui/tests/tst_shell.qml:74-88` launches with reduced motion disabled, verifies an intermediate morph, removes widget and app icon, then checks restoration, null widget ownership, icon-sized return bounds, unchanged center/dimensions, and settlement. This is the actual previously missing partial-launch path. The worker reports a pre-fix fallback failure and subsequent success; this is meaningful red/green evidence.

### Finding 3 — transformed geometry derivative: ADDRESSED

**Current code:** `ui/qml/Shell.qml:554-570,576-578,857,970-988`.

Commit snapshots all four channel velocities into a plain numeric object **before** `travelStop()` zeroes them. The bake computes:

```
center' = channelCenter' * zoom + (channelCenter - origin) * zoom' + translation'
size'   = channelSize'   * zoom + channelSize * zoom'
```

Both axes/dimensions are calculated before any channel values are mutated. This avoids QML value-type references reflecting intermediate writes. The resulting derivatives seed the independent center/size springs after folding the current rendered rectangle. Retargeting an already folded return keeps those spring velocities.

**Coverage:** `ui/tests/tst_shell.qml:89-106` interrupts a genuinely growing widget launch, verifies substantial existing channel velocity, independently computes the expected four transformed derivatives, and compares each seeded velocity immediately after commit. It covers the missing terms rather than merely asserting nonzero legacy morph velocity. The report records a pre-fix center-X mismatch and a subsequent width-order error caught and corrected; both are disclosed honestly.

The test's discovery of the four channels through precision and declaration order is implementation-coupled, but it checks the four actual channels and is adequate for this bounded regression. More explicit test-facing channel access could improve maintainability; this is not a correctness blocker.

### Finding 4 — rendered radius through reversal: ADDRESSED

**Current code:** `ui/qml/Shell.qml:554-556,854-856,902-905,940-943,960,982-983,1000-1001,1030`.

Radius now uses the same Spring primitive as the other channels. Capture initializes the source radius; gesture commit captures the rendered radius before clearing gesture state; bake initializes radius from that snapshot. Ordinary close/reopen only retargets its spring. Clearing `closeBaked` no longer switches the radius interpolation formula. Radius participates in running/stop/reduced-motion settlement, and fully open cards settle to zero.

**Coverage and honesty:** `ui/tests/tst_shell.qml:107-119` samples a nontrivial partial return, compares rendered radius immediately across reopening, and checks final zero radius. The worker reports this test also passed before correction, including a second strengthened pre-fix run. It is useful forward regression coverage and the source formula switch has been removed, but there is **no demonstrated pre-fix behavioral reproduction** for this finding. Do not describe all four findings as red-to-green fixes.

Radius release currently captures its value, not a full gesture-derived radius velocity; the reviewed finding concerned an immediate basis/value jump. This review does not certify every possible radius derivative through all gesture modes. The circular card mask remains an intentionally documented approximation to the generated continuous icon silhouette.

## Landing observer fix: APPROVE

**Current test:** `ui/tests/tst_shell.qml:407-457`.

- Connects to actual `face.scaleChanged` updates, rather than phase-sensitive 16 ms polling. A four-second bound waits for ownership handoff and both card/landing settlement; 4 ms waits service the native event loop, but do not determine which scale samples are recorded.
- Preserves strict `minScale < 1`, `minScale > 0.98`, and `maxScale > 1`. It does not alter production tuning or weaken the overshoot threshold to make a failing test pass.
- Samples ownership at `coverChanged`, requiring the actual landing gate and distance below 16 px. Checks final card opacity after dependent bindings have settled rather than synchronously inside a sibling-binding update callback. This is the appropriate observer-order correction.
- Disconnects both observers before final assertions and retains the sampled trajectory for dip/overshoot diagnosis. The connection is installed in the same synchronous sequence after initiating an animated return, before event-loop waits can advance its landing.

The report's diagnostic observed a real peak of `1.000250941352249` while old polling recorded exactly one. That supports the diagnosed sampling flaw for the reproduced landing-test symptom. It does not prove a perceptually visible overshoot, nor retroactively identify every earlier textless CTest failure as this same cause.

## Existing verification and residual limits

The existing unique captured logs contain:

| Capture in approved temp directory | Observed result |
| --- | --- |
| `landing-full1-a70abb6f-c54e-4231-a34f-f069031b66ba.txt:78` | 73 passed / 0 failed, 75969 ms |
| `landing-full2-308e4c6e-27fa-4d4e-8acf-b7a8e5bf574f.txt:78` | 73 passed / 0 failed, 77183 ms |
| `landing-ctest-786f474d-94e6-42a6-872a-c8219a2f90ca.txt:3-7` | CTest 1/1 passed, 77.89 s |

These support acceptance of the corrected suite, with two consecutive full passes and a CTest pass. They are existing implementer-run evidence, not independent reviewer reruns. Earlier failures remain accurately recorded in the motion report; no claim of permanent immunity to timing failures follows from two green runs. The specific reproduced phase-sampling symptom has a grounded diagnosis and correction.

Native Home appearance was previously inspected clean for dock/icons, as supplied by the integration owner. Still inspect animated pressed-source launch, diagonal/reversal return, widget source removal, reduced-motion transition, and face/card handoff at normal speed in the native preview. Offscreen/software tests cannot establish GPU blur/mask raster quality, sustained FPS, physical Pixel latency, or touch/compositor behavior. Full Python host/artifact errors remain separately reported, not an entirely green repository suite. The protected Windows guard remains outside this follow-up diff.

**Conclusion:** the previously blocking scoped review findings are resolved; approve preview relaunch and final native dynamic inspection, while retaining the evidence and physical/native-rendering limits above.
