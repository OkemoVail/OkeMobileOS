# SDD ledger — plan: docs/superpowers/plans/2026-12-17-ui-continuity.md

## Preflight
| Tasks | Shared surface | Resolution |
| --- | --- | --- |
| 1 / 2–3 | Generated shape exports consumed by Shell.qml | Preserve export names; icon worker owns generator/assets, motion worker owns Shell.qml. |
| 2 / 3 | Shell.qml and QML tests | One motion/integration implementer owns both cohesive tasks. |
| 1 | Numeric geometry tests vs canonical generated curve | Add failing smoothness regressions then regenerate assets. |
| 2 | Animated continuity tests vs shared session | Disable reduced motion in continuity tests; preserve existing routing API. |
| 3 | Dock removal vs retained layout/navigation | Remove decoration only, never app row or gesture bar. |
| 4 | Review and preview vs active build | Only motion worker builds initially; controller verifies after both finish. |

Ruling: Execute in the existing approved native-preview workspace, preserve all prior local work and leave changes uncommitted — user approved this plan and requested subagents for the active preview — isolation would require transferring local Windows guard/build paths and delay testing; cost if wrong is local rework, mitigated by exclusive file ownership.
Ruling: Run two implementation agents concurrently with non-overlapping file ownership — user explicitly requested parallel subagent work and approved this split — cost if wrong is integration rework; shared shape export names remain stable and only one agent builds.

## Status
- Task 1: complete; independent spec PASS and quality APPROVE, no blockers. Changes uncommitted. Worker ses_d7c9e7f4dffeif6LV8ndzt8Kou; reviewer ses_d7c9a18edffeP7u4A8yQuL45bc. Evidence: 14 icon tests and generator check pass; native raster/hand-off verification pending integration.
- Task 1: minor (deferred): exhaustive analytic bounds/convexity checks could supplement sampled checks; optional hardening, no demonstrated defect.
- Tasks 2–3: implementation delivered; independent review changes required, four open findings. Motion owner ses_d7c9e4a9fffeiJKzL2xNAOUPqn resumed for one combined fix wave: fresh non-icon gesture geometry, partial-widget removal fallback, in-flight release velocity, reversal radius continuity. Targeted animated red/green regressions and captured diagnostics required.
- Task 4: pending fresh independent review, verification and native relaunch.
- Existing ui/shellprocess.cpp Windows guard protected.
- Controller evidence before fix wave: build no work needed; CTest 1/1 pass (73.13s); native 360x760 Home capture shows bare bottom app row and no missing-icon warnings; Python 65 passed, 6 existing Linux-host/artifact errors, 2 skipped.
- Tasks 2–3: complete for preview; independent scoped re-review marks all four findings ADDRESSED and quality APPROVE. Two findings have demonstrated red/green tests, two are defensive corrections (tests passed beforehand). Landing observer fixed sampling without reducing dip/overshoot requirements; worker reports two full 73/0 runs and CTest pass.
- Task 4: native preview relaunched on Home/Basic, PID 18960, responding window with clean startup stderr. Build succeeds and captured controller QML suite has 73 passed/0 failed (77452ms).
- Task 4 limitation: controller CTest failed at 74.97s with empty output; subsequent explicitly captured QML runner passed. Intermittent CTest stability remains unresolved, not claimed green. Normal-speed subjective motion/GPU/physical Pixel performance remain manual acceptance.
