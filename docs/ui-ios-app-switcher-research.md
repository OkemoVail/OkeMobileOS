# iPhone App Switcher: evidence and architecture review

Research date: 2026-12-18. Scope: portrait, Face ID iPhone navigation, not iPad multitasking or Home-button navigation. **Research only; no implementation changes.** Reviewed the working-tree versions of `ui/qml/Shell.qml`, `ui/tests/tst_recents.qml`, and `docs/ui-multitasking.md`. Line references below describe those versions, not a fixed commit.

## Bottom line

The current implementation gets the basic actions right—bottom-edge swipe/pause, horizontal browsing, tap to resume, upward preview dismissal—but its interaction architecture is not the one Apple describes. The most important corrections are **motion-based pause recognition, an uninterrupted two-axis gesture session, and a single continuous card presentation**. Changing spring durations or increasing blur cannot repair those differences.

Apple explicitly explained that iPhone X multitasking recognizes the change in finger acceleration rather than waiting for a timer, and that Home, multitasking, and quick switching occupy one redirectable gesture space. [A1, 7:40–11:35] This is historical first-party implementation/design evidence, not proof that every current iOS release has identical internals. Current Support instructions still describe the same basic pause/browse/tap UX. [A2, A3]

## Evidence levels and limitations

- **Documented UX:** Apple Support/User Guide instructions; dependable for the actions a person should perform, not precise recognizer thresholds.
- **First-party design explanation:** WWDC18, presented by the Apple team that worked on the iPhone X gesture interface. Strong evidence for its design and the explicitly described recognition strategy; do not silently extrapolate its private implementation to iOS 18/26/27. [A1]
- **Visual observation:** frames of Apple's Support demonstration linked below. Establishes visible composition and movement in that demonstration, not compositor implementation, physical-device timing, or private constants. [A4]
- **Public lifecycle contract:** UIKit documentation establishes use of background snapshots, not whether every foreground switcher frame is a snapshot. [A5, A6]
- **Code-derived finding/recommendation:** analysis of this repository, distinguished below from an Apple requirement.

The web fetch of the unversioned User Guide currently resolves to a newer guide with additional device-specific material. Use the explicit iOS 18 gesture guide for the stable Face ID baseline; do not import unrelated foldable/split-view behavior into this shell. [A3, A7]

No real iPhone was instrumented, no private SpringBoard code was inspected, and no measured Apple physics model is claimed. The first-party Support video was downloaded to `/tmp/opencode/ios-switcher-research/` and inspected as frame sheets (2 fps for its full sequence, 8 fps for the dismissal segment). Those temporary artifacts are not repository deliverables. The WWDC transcript and its timestamped HTML were read; the full WWDC video was not frame-analyzed.

## Sources (primary, directly fetched)

**A1. Apple, WWDC18 session 803, “Designing Fluid Interfaces” (2018).**

- [Video and official transcript](https://developer.apple.com/videos/play/wwdc2018/803/)
- [Apple-hosted SD video](https://devstreaming-cdn.apple.com/videos/wwdc/2018/803lpnlacvg2jsndx/803/803_sd_designing_fluid_interfaces.mp4?dl=1)
- [Apple-hosted presentation slides](https://devstreaming-cdn.apple.com/videos/wwdc/2018/803lpnlacvg2jsndx/803/803_designing_fluid_interfaces.pdf?dl=1) (linked resource, not independently inspected here)
- Useful transcript/video landmarks: approximately **7:40–9:05** two-axis/redirection; **9:05–10:40** interrupting launch and layering gestures; **10:40–11:35** pause recognition; **44:30–47:40** momentum projection. Times are navigation landmarks from Apple's timestamped transcript, not motion measurements.
- Exact short pause-recognition excerpt: “instead we look at your finger's acceleration.” Apple explains that a sharp stop produces a spike and can be detected faster, “instead of waiting for some timer.”
- The presenter warns that some demonstration physics are deliberately slowed. Do not derive production spring timing from those demos.

**A2. Apple Support, “Switch apps on your iPhone, iPad, or iPod touch.”**

[https://support.apple.com/en-us/118408](https://support.apple.com/en-us/118408)

Directly fetched page gives bottom-to-middle swipe/hold, left/right browse, tap selection, and background/suspension guidance. Displayed publication date: September 15, 2026.

**A3. Apple iPhone User Guide, iOS 18, “Learn gestures for iPhone models with Face ID.”**

[Versioned guide](https://support.apple.com/guide/iphone/learn-gestures-for-iphone-models-with-face-id-iphfdf164cac/18.0/ios/18.0)

Direct fetch redirected to the English Hong Kong guide at the same iOS 18 version. It distinguishes swipe up to Home from swipe up/pause/lift to open the switcher.

**A4. Apple Support, “Close an app on your iPhone or iPod touch.”**

- [Instructions and embedded first-party video](https://support.apple.com/en-us/109359)
- [Direct embedded MP4](https://cdsassets.apple.com/vid/live/hls/7WUAS350/videos/inline-media/iphone/a603b662_rawasset/VSD0403_iPhone_CloseApp.mp4)

The fetched page says to close an app only if unresponsive; browse left/right and swipe up on its preview. Displayed publication date: October 15, 2026. The embedded asset is a short instructional demonstration, not a timestamp-calibrated device recording.

**A5. Apple UIKit, `UISceneDelegate.sceneDidEnterBackground(_:)`.**

[Documentation](https://developer.apple.com/documentation/uikit/uiscenedelegate/scenedidenterbackground(_:)) · [Direct Markdown fetched](https://developer.apple.com/documentation/uikit/uiscenedelegate/scenedidenterbackground(_:).md)

Explicitly says UIKit takes a snapshot shortly after this method returns for display in the app switcher, and warns against sensitive user information.

**A6. Apple Technical Q&A QA1838, “Preventing Sensitive Information From Appearing In The Task Switcher” (2014).**

[Archived first-party Q&A](https://developer.apple.com/library/archive/qa/qa1838/_index.html)

Describes background snapshot capture and preparing/restoring the application's view hierarchy. Historical lifecycle evidence corroborated by A5; not a current transition-physics specification.

**A7. Apple iPhone User Guide, “Switch between open apps on iPhone.”**

[Unversioned guide](https://support.apple.com/guide/iphone/switch-between-open-apps-iph1a1f981ad/ios)

Describes opening the switcher and quick switching by swiping right along the bottom edge. Version-specific material on this mutable page should be checked before reuse.

## What Apple actually establishes

### Documented gesture UX

1. **Home:** swipe up from the bottom edge. **App Switcher:** swipe up from the bottom edge, pause in the middle/center, then lift; the Support article says hold until the switcher is visible. No exact distance, pause time, or velocity threshold is specified. [A2, A3]
2. **Browse and select:** swipe left/right to find an app, then tap it. The gesture guide summarizes browsing with a right swipe; the Support article explicitly allows both directions. [A2, A3]
3. **Quick switching is a separate supported endpoint of bottom-edge navigation:** swipe right along the bottom edge without first opening the full switcher. [A7; conceptual integration also A1]
4. **Dismissal:** swipe up on the app preview to close it; Apple does not specify an 80-pixel cutoff. Routine “close everything” is not recommended. [A4]
5. **A recent card is not proof of a running app:** apps may become suspended; background tasks have particular allowances. Quitting through the switcher may prevent background checks until reopening. [A2]

### Explicit first-party design/transition explanation

- Apple calls iPhone X navigation a **two-axis** interaction: horizontally between apps, vertically toward Home; people can mix axes and change their mind while moving. It is “not separate gestures.” [A1, approximately 7:40–9:05]
- A multitasking peek can redirect to Home, and navigation can interrupt an app launch. The interface should not require waiting for an animation to finish. [A1, approximately 9:05–10:40]
- Pause recognition uses the **change in acceleration**, explicitly contrasting it with waiting below a velocity threshold for a period. This is the clearest mismatch with the repository's dwell timer. [A1, approximately 10:40–11:35]
- Momentum should carry through release; projection can help choose an intended endpoint. The illustrated projection code is for FaceTime PiP and uses scroll deceleration familiarity—**it is not disclosure of the App Switcher's exact endpoint algorithm**. [A1, approximately 44:30–47:40]
- Springs can be retargeted seamlessly; damping/response are useful design controls. Starting without overshoot is a general recommendation, not a universal system-switcher preset. Music's example damping values are not App Switcher constants. [A1, “Designing with dynamic motion” transcript section]

### Visually observed in Apple's Support clip (not public contracts)

The following observations are from A4's embedded video:

- **Entry from Home, roughly 0–2 seconds:** Home content becomes blurred behind the appearing cards. Rounded app previews overlap; their small app identifiers sit above them. This background visibly includes the Home icons/widgets/dock, not only the wallpaper.
- **Browse, roughly 2–5 seconds:** horizontal movement reveals another overlapping preview while adjacent previews remain visible. This is a spatial card deck rather than isolated fullscreen panels.
- **Dismissal, roughly 5.7–6.5 seconds:** the selected preview moves upward and beyond the display while another preview remains behind it. A geometric fly-out is visibly present; instant removal at the finger's release position would not reproduce that sequence.

These approximate clip locations identify actions, not animation durations. The instructional clip does not establish active-app entry/resume timing, exact card widths, label rules for every iOS release, or whether a moving preview uses a live surface. In particular, **visual continuity cannot prove live rendering**.

### Unknown/private (do not invent)

Current acceleration filtering and thresholds; exact onset region; gesture hysteresis; spring response/damping/mass; release projection law; horizontal snap/deceleration rules; card spacing/scale/depth; dismissal velocity/distance decision; corner-radius interpolation; blur curves; snapshot/live compositor handoff frame; foreground/inactive lifecycle sequencing during every switcher gesture; orientation- and device-specific differences. None is established as an exact current App Switcher constant by the sources above.

## Concrete mismatches in the current code

All implementation references in this section are to `ui/qml/Shell.qml` unless otherwise stated. Distinguish proven differences from risks requiring runtime verification.

| Area | Current implementation | Evidence and consequence |
| --- | --- | --- |
| Pause recognition | `updateHold()` / `holdForRecents` (3487–3505): distance >70, 12-pixel drift window, 220 ms timer. | **Direct conflict with A1's stated iPhone X strategy.** Tremor tolerance fixes timer usability but not latency or intent detection. A slow continued motion within the window can still trigger; a sharp stop cannot trigger sooner. A2/A3 provide no numbers supporting these constants. |
| Gesture continuity | `openRecents()` calls `endGesture()` (300–318); centroid updates require matching `root.gesture` (3468–3480); `gestureAllowed()` rejects gestures while `recentsActive` (649–654). | **Direct conceptual conflict with A1.** Recognition converts the current contact into an automatic settle and stops subsequent finger-driven Home/card motion. The same finger cannot continuously redirect the peek to Home or quick switching. “Open while holding” alone is insufficient. |
| Home entry | `startedOnHome` tracks only `homeTravel`; no interactive switcher geometry; release without pause opens the app drawer (3442–3454, 3473). | Home-to-switcher remains timer-to-overlay, unlike the progressive Home blur/deck entry visible in A4. App Library on an upward Home flick is a shell-specific behavior, not sourced iPhone UX. |
| Global overlay fade | `recents.opacity` is `recentsSpring.value` (3323–3336); all background cards/labels inherit this fade and a shared scale term (3367). | The active live card now moves geometrically, so it is **wrong to describe all current entry as a screenshot fade**. But the rest of the deck is still an independently fading layer rather than a finger-driven shared scene; A1 supports continuous presentation, not this particular independent choreography. |
| Background composition | Recents duplicates the wallpaper image with fixed scale/blur/dim (3329–3336), ignoring the existing wallpaper focus/grade and Home content. | **Observed visual mismatch for Home entry:** A4 shows blurred Home icons/widgets/dock beneath the deck. Wallpaper-only replacement can also change image crop at entry. Other entry origins require device observation before prescribing an identical background. |
| Live-card ownership | Entry captures rendered host bounds and promotes the app above Recents; `taskPose()` jumps four springs, `taskMove()` targets layout bounds with null velocity (272–278, 300–318; card at 1401–1419). | Positive: existing work preserves the immediate entry rectangle and keeps one visible active app. Missing: incoming geometry velocity, continuous finger ownership, and deck-linked geometry while the list moves. Pose continuity is not velocity continuity. Apple does **not** require a literally live card; it requires the continuous perceptual behavior described in A1. |
| Live-to-snapshot handoff | At spring rest `taskTransitionActive` becomes false (270–271); the matching snapshot unhides (3379), while the app returns to ordinary page geometry. | Snapshot use itself is correct in principle [A5/A6]. But completion is not gated on a matching, ready snapshot. `captureRecent()` is asynchronous (285–295), has no generation token, and can finish after navigation/removal. A blank/stale preview or content jump is a **code-derived race risk**, not a verified runtime failure. |
| Content geometry | Live content uses uniform **cover** scale (1483–1489); preview uses a height cap and `Image.PreserveAspectFit` (3377, 3382). | The live surface and static preview do not share a crop/aspect policy. At 360×760, the nominal preview width is 273.6, desired proportional height 577.6, but its height is capped at 539.6 before delegate scaling. Live content therefore crops while the snapshot can letterbox. A rectangle-only test cannot detect this perceptual handoff mismatch. |
| Release velocity | `releaseVelocity()` uses only last-eight stored events, filters by wall-clock age ≤100 ms and compares first/last (750–758, 3480). Recents entry calls `taskMove(..., null velocity)`; Home commit clamps signed forward speed to nonnegative (679). | The existing Home close does seed geometry/motion, which is useful; **not all releases discard velocity**. Recents-specific handoff does discard incoming motion. Sparse samples and pauses can abruptly yield zero; event-sample timing needs deterministic coverage. A1 supports momentum preservation, not the code's comment that `d + v * 0.2` is an Apple projection law (3460–3464). |
| Cancellation | `cancelGesture()` springs the scalar distance back and scales lateral displacement proportionally (731–748). `EdgeSwipe` and `taskDrag` treat `active === false` as release; there is no explicit canceled-grab path in these components. | A scalar return cannot independently preserve lateral release momentum. Grab cancellation may be mistaken for commit/removal: **risk requiring injected cancel tests**. After Recents recognition there is no original gesture left to cancel/redirect. A1 establishes redirectability, not a specific Qt handler implementation. |
| Horizontal paging | A stock horizontal `ListView` with `SnapOneItem`, fixed negative spacing, highlight duration, and independent center scaling (3343–3368). | Basic left/right browsing agrees with A2/A4. No evidence establishes these Qt defaults as Apple's paging physics. The more definite omission is lack of integration with bottom-edge horizontal quick switching and the still-held entry contact [A1/A7]. Do not replace one-item snapping solely on an unsupported claim that Apple always skips multiple cards. |
| Swipe dismissal | `taskLift` directly follows upward translation; on deactivation `< -80` removes the model immediately, otherwise springs back with null velocity; preview opacity falls with lift (3379, 3395–3404). | The gesture direction agrees with A4. **Observed transition mismatch:** no committed fly-out before removal, unlike A4. Decision ignores release velocity/reversal and has no explicit cancellation branch; exact Apple cutoff remains unknown. |
| Task semantics | `removeRecent()` removes history only (336); retained app state/timers/processes deliberately survive (`docs/ui-multitasking.md`, 14–15). | Intentional scope difference from closing/quitting in A2/A4, not permission to kill processes while polishing visuals. Keep “remove from Recents” wording until an explicit lifecycle policy exists. |

### Existing tests: useful, but not iPhone fidelity evidence

`ui/tests/tst_recents.qml` currently verifies:

- Immediate before/after rectangle preservation and live ownership during entry/resume (16–36).
- Tap during entry, one horizontal browse, and a 128-pixel upward removal (38–74).
- A 120-pixel drag followed by roughly 400 ms of tiny movement opens Recents before release (76–95).

These are good shell regression checks. They do not verify sharp-stop recognition, near-miss pause, continuation after recognition, release momentum, snapshot readiness/crop continuity, cancellation, fly-out, quick switching, or per-frame background/deck coordination. They were read, **not run**, for this research-only task. `docs/ui-multitasking.md` correctly disclaims exact Apple curves, but its timer contract describes the current approximation, not Apple's documented detection rationale.

## Prioritized architecture corrections (recommendations, not Apple constants)

### P0 — fix interaction ownership before tuning appearance

1. **Introduce one system-navigation session**, with source app/Home, pointer identity, signed 2D position/velocity, current presentation pose, tentative endpoint, and explicit ended/canceled status. Home, switcher peek, and quick switch should be destinations inside that session, not recognizers that end one another. Keep the same contact in control after recognizing the pause. Retarget on reversal/continued upward movement without resetting visible state. [Motivation: A1]
2. **Separate intent recognition from rendering.** Replace timer-only onset with filtered motion-change/deceleration evidence plus region/travel safeguards and hysteresis. A stationary dwell may be a conservative fallback for sparse simulator events/accessibility, but must be identified as an approximation, not Apple's rule. Calibrate against traces; do not hardcode a purported Apple acceleration threshold. [A1 versus current 3487–3505]
3. **Make presentation a shared card/deck scene.** One card identity and presentation pose should survive fullscreen → interactive shrink → deck → resume/Home. Carry signed velocity into retargets; derive neighbor cards, background depth/blur, and labels from that shared scene. Avoid “gesture ends, overlay starts” and fallback guessed rectangles for unavailable delegates. Snapshot or live texture is an implementation choice behind the same presentation. [A1; A5]
4. **Handle cancellation explicitly.** A canceled pointer/grab must never resume an app, navigate Home, open the drawer, or remove a card merely because a distance threshold was crossed. Define destination rollback and spring retarget from the current 2D pose. Test reversal and system cancellation independently from normal release.

### P1 — make rendering and release behavior trustworthy

5. **Define snapshot ownership/readiness.** Tag capture requests by task/session generation, reject late stale results, retain a valid texture until replacement is ready, and use identical crop/coordinate/mask rules for live and snapshot presentations. Switch representation only at a content-equivalent pose; no capture completion should change task order or resurrect removed history. Allow a privacy-safe preview policy before background capture. [A5/A6]
6. **Unify signed release estimation and endpoint selection.** Use monotonic event timestamps if available, bounded sample history by time, a release sample/idle handling policy, and deterministic tests. Apply projection as a chosen shell behavior, not an Apple constant. Seed all relevant geometry velocities instead of restarting task springs at zero. [A1]
7. **Integrate deck paging with navigation.** Share horizontal deck position with entry/quick-switch interaction. Choose/verify snapping, edge resistance, and release settling against a versioned reference rather than assuming stock `ListView` defaults are sufficient. Preserve existing left/right browsing while changing the ownership model. [A1/A2/A7]
8. **Dismiss geometrically before mutating history.** Keep a committed card until its upward exit has completed; use distance plus signed release intent/momentum, animate neighbors into the vacated position, and restore canceled/short drags from their current pose/velocity. Keep lifecycle semantics separate. [Observed A4; intent principles A1]

### P2 — then validate and tune visual fidelity

9. Match background composition per entry origin, using the existing wallpaper/Home scene so crop/focus/grade do not change at the overlay boundary. Tune card aspect, overlap, labels, masks, dim and blur only after shared ownership works. A4 is a composition reference, not a source of exact geometry.
10. Build a reference matrix pinned to iPhone model, iOS version, orientation, Reduce Motion, entry origin, and gesture trace. Include sharp stop, gentle stop, continuous flick, stop-then-continue, diagonal/quick switch, reverse to app, tap during settle, horizontal edge drag, short dismissal, fast dismissal, canceled dismissal, and delayed snapshot completion. Check pose **and velocity/content continuity** at handoffs; do not rely on final screenshots alone.

**Recommended acceptance gate:** the same held contact can enter a switcher peek and then redirect without a second press; release/cancel preserves intent without accidental actions; live/snapshot handoff has no crop/content jump; committed dismissal exits visibly before removal. Once those pass, visual tuning has a sound foundation. No exact Apple constants are needed to fix these structural failures.
