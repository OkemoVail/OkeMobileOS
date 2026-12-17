# Cohesive native UI motion and icons

## Intent
Make app and widget launch/return feel like one continuous transformation, with consistent iOS-inspired icons. Keep the native Qt/QML preview and existing spring implementation. This is not an exact iOS 27 reproduction.

## User requirements
- Seamless app and widget opening and closing, with one shared motion system.
- Consistent softly curved, continuous rounded-square app icons.
- Remove only the bottom dock backdrop; retain the bottom app row and gesture navigation.
- Use subagents for implementation and review; judge the result in the native preview, not browser mockups.

## Motion design
Use a shared launch-session contract for icons and widgets: source identity, captured rendered bounds and radius, face, destination, current pose and velocity. Capture source bounds in shell coordinates including press and ancestor transforms. Preserve active geometry during reversals and route changes rather than replacing the coordinate basis mid-flight.

Retarget the existing springs from the current pose for open, close, gesture release and reversal. Track center X/Y independently so diagonal release cannot jump an axis. Derive background depth, source visibility and face blending from the same session. Pin the original source until a single ownership hand-off returns the face; use a safe app-icon fallback if the original source disappears or becomes unreachable. Shared press feedback must respect reduced motion. Keep the existing immediate-settle reduced-motion policy and ensure it clears source ownership and all residual motion without replay.

Builder choices: exact spring tuning and internal component boundaries may be settled during implementation, preserving existing gesture semantics and keeping frequently used interactions responsive. Avoid an unrelated rewrite or new animation dependency.

## Icon and dock design
Refine the generator's single normalized, symmetric continuous rounded-square outline, with smooth convex corners, aligned tangents and smooth curvature joins. Generate all SVGs and the press-overlay geometry from that definition. Maintain readable glyph safe areas and align app/icon palette metadata where needed for transition cohesion. Use compatible silhouettes through the face-to-card hand-off; do not imply a circular radius exactly represents the continuous curve.

Empty/unknown app identifiers must never produce assets/icons/.svg; use a valid fallback or empty source. Remove dock fill, border and frost only, retaining its ID/layout, app tiles, arrival and return behavior, and gesture bar.

## Scope and protections
No hardware operations, OS/kernel changes, new dependencies, or unrelated terminal work. Preserve the existing uncommitted Windows guard in ui/shellprocess.cpp. Do not commit or push without user authorization. Subagents own non-overlapping files; one integration owner edits Shell.qml to avoid collisions.

## Acceptance
- First visible launch pose agrees with the rendered pressed icon/widget bounds.
- Open/close/reopen and diagonal gesture release preserve both position axes and size without a discontinuous restart.
- Animated widget launches are tested with reduced motion disabled, including Today widgets and return pinning.
- Source removal or route changes never leave hidden/ghost sources or a stranded card.
- Mid-transition reduced motion settles cleanly.
- All named icons load, empty icons do not request invalid SVGs, and generated geometry tests cover symmetry, bounds, convexity and join smoothness.
- Bottom app row and gesture bar remain usable with no dock decoration.
- Build and UI interaction suite pass; inspect native captures and launch/return sequences at normal speed. Report performance limits honestly; desktop testing is not physical Pixel validation.
- Run Python tests and report known Linux-host/missing-artifact failures separately rather than claiming an entirely green suite.

## Execution split
Motion subagent: shared motion components and animated regression tests, coordinated with integration owner for Shell.qml edits.
Icon subagent: generator, generated icon assets and Python geometry tests only.
Integration owner: Shell.qml motion wiring, icon source guard and dock decoration removal, build and native relaunch.
Independent review: check interruption, source ownership, reduced motion, icon/dock consistency and verification evidence.
