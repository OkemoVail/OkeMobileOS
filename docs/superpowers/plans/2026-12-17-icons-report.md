# Task 1 — Canonical icon geometry report

## Status and changes

Implemented the Task 1 geometry and generated assets. All 14 icon tests pass and the generator's `--check` exits 0. Native Qt inspection remains an integration-owner acceptance step.

- `scripts/generate-icons.py`: construct one convex quarter-corner and rotate it for the full outline. The three cubics per corner have aligned forward tangents and matched geometric curvature (G2); curvature reaches zero where each corner meets a straight side. The internal controls use a derived handle length rather than rounded tangent approximations.
- Preserve `OUTLINE`, `SQUIRCLE`, `SQUIRCLE_PATH`, `CORNER_RADIUS_RATIO`, generator CLI and generated JavaScript `path` / `cornerRadiusRatio`. The ratio remains `0.2237`; it is only a circular equivalent for the card, not the exact continuous mask.
- Increase emitted outline coordinate precision to 12 significant digits so the derived controls survive serialization and normalization.
- Regenerate all seven SVGs and `icon-shape.js` through the generator. Band polygons regenerate from that same outline. No hand-edited SVGs; no palette, layer, or glyph changes in `icons.json`.
- `tests/test_icons.py`: independent command-stream evaluation tests bounds, four-way symmetry, nonstationary derivatives, sampled signed curvature/convexity, tangent alignment, exact and near-join curvature continuity, central 70% glyph safe square, and emitted SVG/normalized overlay agreement at 38, 40 and 62 logical pixels.

## RED → GREEN evidence

Tests were added before changing production geometry.

1. `python -m unittest discover -s tests -p test_icons.py -v` initially failed at eight internal curvature joins and eight tangent joins. The old curvature changed from `0.06719587727` to `0.04029441561`, a jump of approximately `0.02690146166` per 100-unit coordinate. Tangent normalized cross product was about `0.00008490166` instead of zero.
2. The initial symmetry assertion used rounded-set membership, which falsely rejected a half-rounding boundary. It was corrected to actual nearest-point distance (`< 1e-8`), not relaxed geometry expectations.
3. `python -m unittest discover -s tests -p test_icons.py -k continuous -v` confirmed the targeted old-geometry failure again: eight curvature-join failures.
4. After the derived quarter-corner construction and regeneration, final `python -m unittest discover -s tests -p test_icons.py -v`: **14 tests, OK**.
5. `python scripts/generate-icons.py --check`: **exit 0**, no stale assets.
6. `git diff --check -- scripts/generate-icons.py tests/test_icons.py ui/qml/assets/icons`: **exit 0**, only repository CRLF conversion notices.

## Whole Python suite

`python -m unittest discover -s tests -v` ran **73 tests: 65 passed, 6 errors, 2 skipped**. These errors are outside this workstream and were not changed:

- `test_boot_layout.FileSafetyTests.test_cli_manifest_mismatch_and_missing_map`: Linux `/tmp/opencode` directory unavailable on Windows.
- `test_boot_layout.FileSafetyTests.test_cli_unavailable_artifact_is_rejected`: Windows Python lacks `os.O_NOFOLLOW`.
- `test_boot_layout.FileSafetyTests.test_duplicate_json_rejected`: `/tmp/opencode` unavailable.
- `test_boot_layout.FileSafetyTests.test_exclusive_output_and_regular_input`: `/tmp/opencode` unavailable.
- `test_linux_package.PackagingTests.test_existing_pinned_payload_validation_and_packaging`: missing `build/linux-sm8150/console/arch/arm64/boot/Image`.
- `test_linux_package.PackagingTests.test_pinned_regular_files_and_no_overwrite`: `/tmp/opencode` unavailable.

Skipped `test_initramfs.ActualBuildTests.test_pid1_control_flow_with_mock_syscalls` (existing host clang required) and `test_real_build_is_reproducible_and_manifest_matches` (existing clang/lld required).

## Visual review, limitations and integration concerns

- Reviewed a Windows System.Drawing antialiased silhouette sheet at 38, 40 and 62 pixels, with the central safe square marked. Corners remain softly rounded, symmetric, and without obvious corner kinks at those sizes; the safe square is retained. Sheet: `C:\Users\fredd\AppData\Local\Temp\opencode\ui-continuity-icon-silhouettes.png`.
- This sheet uses the generator's sampled outline; it is **not QtSvg/QML rendering** and does not prove full glyph readability, press-overlay raster alignment, or native animated hand-off. No new rendering dependency was installed. Native captures of all icons and overlay/face transitions remain necessary after the integration owner builds.
- SVG background and overlay command/control coordinates agree numerically within `1e-8` logical pixels at all three sizes; both consume the same canonical geometry. This is stronger than string-only agreement but not a raster screenshot comparison.
- Convexity is densely sampled (129 evaluations per segment); join tangent/curvature values are evaluated analytically from the cubic derivatives. G2 does not imply identical parameter speed or curvature derivatives (G3).
- Shape is an original **iOS-inspired** continuous rounded square, not an exact iOS 27 reproduction. The card's circular-equivalent radius cannot exactly reproduce the icon mask.
- No Shell.qml, other QML, CMake, or shellprocess.cpp edits; no build or CTest run, no subagents, no commits/pushes. Existing user changes and the Windows shellprocess guard were left untouched.

## Rulings

- Keep palette metadata unchanged: Task 1 requires geometry refinement, existing glyph/colour footprints remain intact, and changing colours would create unnecessary cross-worker coupling. Cost if wrong: the integration owner may still need a narrowly scoped palette adjustment for card cohesion.
- Use sampled Windows silhouettes for this worker's size review, while explicitly leaving native Qt acceptance to integration: no installed Python SVG renderer was available and concurrent build/CTest was forbidden. Cost if wrong: Qt-specific edge/glyph rendering issues can only be discovered in the final native review.
