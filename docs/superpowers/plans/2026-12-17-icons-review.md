# Task 1 — Independent icon spec and code-quality review

## Verdicts

- **Spec compliance: PASS for Task 1's generator, geometry, exports and regression coverage; native visual acceptance remains pending.** The implementation meets the canonical symmetric convex outline and smooth tangent/curvature-join requirements. Do not interpret this verdict as approval of motion, dock integration, icon URL guards or the complete UI acceptance suite.
- **Code quality: APPROVE. No blocking or medium/high-severity defects found in the reviewed changes.** The construction is compact, derived rather than manually duplicated, and backed by meaningful numeric regressions.
- **Verification evidence: accepted as implementer-reported, not independently rerun.** The report records 14 icon tests passing and generator `--check` exiting 0. This review did not run tests, generators, builds or installations.

## Scope and sources

Reviewed the approved `docs/superpowers/specs/2026-12-17-ui-continuity-design.md`, Task 1 in `docs/superpowers/plans/2026-12-17-ui-continuity.md`, `docs/superpowers/plans/2026-12-17-icons-report.md`, and the supplied `C:\Users\fredd\AppData\Local\Temp\opencode\okemos-icons-review.diff`.

Inspected only the Task 1 production generator, `tests/test_icons.py`, `icons.json`, all seven generated SVGs, `icon-shape.js`, and the existing silhouette sheet. No motion-worker files were inspected or changed. The only file created by this review is this report.

## Compliance and correctness assessment

### Canonical smooth convex curve — PASS

`scripts/generate-icons.py:50-73` defines one quarter-corner and rotates it through the four sides, avoiding independently maintained corner coordinates. The diagonal reflection of the first cubic is the third; the middle cubic is itself diagonal-symmetric. This gives both rotational and reflection symmetry, not merely four repeated unequal corners.

The internal join is genuinely geometric G2. At `(91, 2.5)`, the adjoining control-edge tangent vectors are `(4.5, 2.5)` and `(2.7, 1.5)`, a positive factor of `0.6`. For cubic endpoint curvature, the first segment's reduced numerator is `2.5*(86.5-a) = 115/9`; the middle segment's reduced numerator is `2.76`, and dividing by `0.6**3` also gives `115/9`. Thus the shared tangent direction and geometric curvature agree. Reflection supplies the other internal join; rotation supplies all corners. The initial controls are collinear with the straight side, giving zero endpoint curvature and an aligned forward tangent at each side/corner join.

This is **G2, not parameterized C2 or G3**. Different tangent magnitudes are intentional and are not a defect under the approved geometric-smoothness requirement.

Bounds also follow from the Bézier convex hull: every control lies within the 100-unit square. Corner derivative control vectors turn consistently through the quarter-turn; their pairwise cross products are nonnegative, with positive turning in each corner interior. The sides are flat, as specified. The result is a convex rounded-square outline, not a circle-radius approximation presented as an exact mask.

### Public interface and generation — PASS

`scripts/generate-icons.py:47,73,99-115,211-241` retains `CORNER_RADIUS_RATIO`, `OUTLINE`, `SQUIRCLE`, `SQUIRCLE_PATH`, existing generator CLI options and default behavior. `ui/qml/assets/icons/icon-shape.js:1-4` retains `.pragma library`, `path` and `cornerRadiusRatio`; the ratio is still `0.2237`. No interface-breaking change appears in the supplied diff.

All seven SVGs (`about`, `calendar`, `clock`, `notes`, `settings`, `terminal`, `weather`) use the same new background path at line 4. Their gradients and non-band glyph layers are unchanged. The normalized JavaScript path uses the same commands and scaled controls. Twelve significant digits preserve the derived handle sufficiently for the stated numeric tolerances.

`scripts/generate-icons.py:83-96,118-137` continues deriving the QtSvg-compatible band polygons from that same outline. Calendar and notes band changes are expected regeneration, not independently authored silhouettes. Polygon sampling and two-decimal output are existing approximations; the specification does not require these decorative bands to be exact analytic masks.

`icons.json` is unchanged, appropriately preserving glyph and palette footprints in this geometry-only workstream. Palette-to-card cohesion is an integration concern, not verified here.

### Regression tests — PASS

`tests/test_icons.py:18-57` independently evaluates the command stream with de Casteljau interpolation and analytic derivative controls, rather than recycling the generator's band sampler. The new tests at lines 61-123 cover bounds, reflection symmetry, nonstationary derivatives, signed curvature, forward tangent alignment, closure, exact endpoint curvature and near-join behavior, a central 70% supporting-line safe square, and scaled SVG/overlay coordinate agreement at 38/40/62 logical pixels.

The join tests are meaningful regressions against the reported old tangent and curvature discontinuities. The separate committed-assets check at lines 127-128 ties freshly rendered output to disk, so the in-memory SVG/overlay comparison is not the sole stale-asset protection. Existing CLI/output and primitive tests remain intact.

## Findings and limitations

### Actual defects

**None identified in the reviewed Task 1 diff.** No required corrective edit is recommended before integration.

### Low-severity, non-blocking test-hardening opportunity

**`tests/test_icons.py:61-76` — bounds and convexity regressions are sampled, not exhaustive proofs.** The current curve is sound by construction and control-vector analysis, so this is not an observed geometry defect. A future outline with a very narrow excursion or curvature reversal between sample parameters could evade these checks. Optional hardening would add derivative/extremum or Bernstein-sign checks while retaining the readable numeric regressions. The implementer accurately discloses sampling in `docs/superpowers/plans/2026-12-17-icons-report.md:42`.

### Visual acceptance limits — not established defects

- **Native 38/40/62-pixel glyph and edge inspection remains pending.** The existing silhouette sheet shows symmetric softly rounded shapes without an obvious kink and retains the marked safe square, but it contains neither full glyphs nor QtSvg/QML rendering. References: plan Task 1 line 34; implementer report lines 39-40. A mathematical safe region does not by itself establish readability of every glyph.
- **Numerical outline agreement does not establish raster or animated hand-off agreement.** `tests/test_icons.py:107-123` proves command/control agreement after scaling, not identical Qt antialiasing, press-overlay placement or face-to-card transitions. Those remain the integration owner's native acceptance checks.
- **The circular-equivalent card radius is intentionally approximate.** `scripts/generate-icons.py:47` and the implementer report lines 8,43 explicitly distinguish it from the continuous mask. Keeping that stable export is compliant; no exact circular-mask equivalence is claimed.

## Verification boundaries

The implementer reports the expected RED-to-GREEN failures, final 14-test success, current generated assets and a clean scoped diff check at `docs/superpowers/plans/2026-12-17-icons-report.md:15-22`. These results were not rerun, as requested. The reported full-suite Windows/Linux-host and missing-kernel-artifact failures at lines 24-35 are outside this workstream and are not evidence of an icon regression.

**Recommendation:** accept Task 1's code and generated assets for integration. Keep native all-icon readability, Qt overlay alignment and face/card transition inspection explicitly open; do not claim complete UI visual acceptance from this review alone.
