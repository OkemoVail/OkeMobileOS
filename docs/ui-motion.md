# Native shell motion

Motion is enabled by default. **Settings → Reduced motion** is a session-only
accessibility preference; there is no fabricated platform preference detection.
Enabling it stops and settles active page, stagger, press, pop, color, hint
popup animations, and the swipe-up gesture snaps rather than springs.
Subsequent changes are immediate. Disabling it does not replay old transitions.

## Motion vocabulary

All navigation motion runs on **physics springs** (`Spring` in `Shell.qml`), not
fixed-duration curves: a damped oscillator stepped every frame, described like an
iOS/SwiftUI spring by *response* (seconds per oscillation) and *damping fraction*
(1 = no overshoot). Every property of a page (opacity, offset, zoom, sideways
shift, icon morph) has its own spring and they all start together. Retargeting
keeps the current velocity, so interrupting a launch reverses it smoothly, and
gestures hand their release speed to the springs. Presets live at the top of
`Shell.qml` (`springSmooth`, `springSnappy`, `springBouncy`, `springLaunch`,
`springClose`); `motionSpec()` maps each navigation to targets. Opacity springs
are always critically damped.

| Surface | Motion |
| --- | --- |
| Lock → home (swipe) | Interactive: the lock follows the pointer 1:1 as a near-solid sheet (quadratic fade), its clock trails at 35% and home peeks beneath, zooming 1.15 → 1. Home items converge with the finger. Release past 70 px or a fast upward flick (≥ 32 px) commits and continues from the drag position; otherwise everything springs back (OutBack). Downward pulls rubber-band at 15%. |
| Lock → home (button/keyboard) | Lock lifts away (400 ms) while home settles from 1.15 zoom (520 ms) |
| Home arrival after unlock | **Simultaneous radial fly-in**: clock, date, icons and dock all start together, displaced outward from the screen centre by 40% of their distance from it and scaled up 1.3×, then converge on one shared bouncy spring (response 0.56, damping 0.74) so they land together with a small overshoot |
| Wallpaper | Fixed. It never zooms, shifts or follows the pointer; it only fades with home and dims (up to 45%) behind a launching app. |
| Home gesture (physics-first, iOS/ColorOS-style) | Swipe up from the bottom strip in an app. The card tracks the finger in 2D: its bottom edge stays under the finger and it follows sideways 1:1, shrinking asymptotically with travel (`1 − 0.6·(1 − e^(−d/320))`, never below 40%). Home zooms 1.12 → 1 beneath and its icons converge with the finger. **Release is decided by momentum, not distance**: the gesture projects 0.2 s of the release velocity ahead and commits if that lands past 110 px (or a > 500 px/s flick), unless the finger is moving back down (< −250 px/s), which cancels even after a long drag. On commit the card's exact velocity in every axis (rise, shrink rate, sideways speed) seeds its springs, so it keeps flying with the flick and curves into its icon; the icon then absorbs the landing speed with a bounce. Cancelling springs the card back (response 0.34, damping 0.74), carrying the release speed and returning the sideways offset in proportion. Tapping the strip also goes home. |
| Top bar | Transparent over the wallpaper, black over apps (180 ms cross-fade). Status pill (signal, Wi-Fi, sound, battery) top-left opens quick settings. |
| Back gesture | Swipe inward from either side edge (22 px strips, left or right) in an app. The page follows the finger sideways 1:1 and shrinks into a rounded card (`1 − 0.15·(1 − e^(−d/180))`, never below 85%) while home is revealed beneath. A back indicator, a ColorOS/Meizu-style translucent bulge grown out of the starting edge with a chevron on its crest, sits at the finger's height: it swells out with the rubber-banded distance (`1 − e^(−d/70)`), pops (underdamped spring, response 0.32, damping 0.5) and brightens once the swipe passes 35% of the width, and springs away (response 0.3, critically damped) on release. Release uses the same momentum projection as the home gesture. On commit the card continues from the exact finger pose into its dock/home icon via the same icon-morph close as the home gesture: the release speed seeds a sideways `shiftX` kick (and the shrink rate) that relaxes to 0 while `morph` → 0, so it curves back and lands on the icon with the icon's landing bounce. Otherwise it springs back. |
| Pull-down / dismiss | Swipe down from the top 48 px for the control center: it fades and drops in with the finger while the page under it clears. Swipe up anywhere on the open control center to lift it away. |
| Gesture physics | Forward travel follows 1:1; dragging past the start rubber-bands at 15%. Commits hand the exact finger pose to the page controllers, so nothing jumps on release. Landings use `curveSpring` (0.22, 1.16, 0.36, 1), a small overshoot approximating an iOS spring. Gestures are disabled while locked. |
| App launch (from icon) | The window *is* the icon at first: a 56 px card at the icon position showing the icon face, which grows (geometry interpolated by a `morph` spring, response 0.5, damping 0.84, slight overshoot) into the full screen while the face cross-fades into the content. In parallel, home zooms 1 → 1.12 *around the tapped icon*, the wallpaper zooms at half that rate and dims (up to 45%). |
| Icon physics (iOS-style) | The card's position and size ride separate springs, so the window arcs rather than scaling linearly. Opening, position leads (×0.86 response, +0.08 damping); **closing, size leads** (size ×0.7 response, position ×1.05, +0.08 damping), so the window shrinks to icon size first and then glides into its slot instead of arriving large and snapping down. The hand-off, fade and dock hold wait for both size and position (`closeProgress = max(morph, morphPos)`); its corner radius tracks the icon's continuous corner. The tapped icon is hidden while its card is out and swaps back in only when the card has arrived (see Landing). Every landing gets a guaranteed squish-and-spring: the hand-off happens only once the card has shrunk to exactly icon size and vanished (morph ≈ 0); the icon then continues the card's shrink rate (capped), sinking ~7–10%, springing past 1 (~1.03) and settling (response 0.42, damping 0.34), so there is no size jump between the last card frame and the first icon frame. The card always arrives *on* the icon: any leftover gesture pose (lift, sideways shift, shrink) is folded away over the last 35% of the morph and the position spring is pulled onto the icon in the last 8%, and the dock holds still (skips its radial fly-in) while a card is flying back into it, so the target never moves under the card. Pressing an icon sinks it to 0.9 (critically damped) and darkens it; release springs back with a gentle underdamped return (response 0.42, damping 0.5). |
| Landing (travel, not fade) | Closing, size springs faster than position (response ×0.62 vs ×0.82, position +0.12 damping), and the card stays fully opaque until it is icon-sized and within 16 px of its slot (`landed`: morph ≤ 0.03). In that frame the real icon takes over at the card's exact residual offset, scale and smoothed velocity (capped ±500 px/s), then springs into its slot (response 0.26, damping 0.58, ≈1–3 px overshoot along the direction of travel) with a gentle squash dip (scale ≈0.96–0.98, response 0.36, damping 0.6). The hand-off is continuous and arrives ~110 ms earlier than before. |
| Close shape | The closing card's aspect ratio relaxes from the screen's to square in step with its width (height = width × aspect), so it becomes icon-shaped gradually rather than staying a tall sliver and squashing at the end; spring overshoot past the icon scales it uniformly. The dock icon's reveal (see "Icon physics" above) is already nearly complete by the time the card itself starts fading (morph < 0.025, opacity ramped off `morph × 40`) and shrinks to icon size, so the two never cross-fade as ghosted layers — the icon is solid beneath a card that is itself nearly gone. |
| Blur (frosted glass) | Every translucent surface blurs what is behind it. `Frost` (dock, top-bar status capsule, lock Customize button) samples a live, padded region of the backdrop, blurs it (blurMax 48) with a light saturation lift, masks it to the surface's rounded shape and tints it; the sampled region is re-measured every frame while visible, so it follows zooms and gestures. The control center blurs everything beneath it (wallpaper, home, open apps) in step with its reveal, under a lighter scrim and translucent glass tiles. Blur needs the GPU renderer; the software backend used by tests draws it unblurred. |
| App close to home | The card shrinks back into its home-grid icon (morph spring 1 → 0), the icon face returning, while home zooms back around that icon and the wallpaper brightens. Apps opened another way also fly home into their icon. |
| App ↔ app (keyboard/shortcuts) | Incoming zooms 0.9 → 1; outgoing recedes to 0.94 |
| App open / close | Launch is critically damped (0.44, 1): the card grows from its icon to exactly full screen with no overshoot past the display; corners ease from icon radius to the display radius over the last third of the morph. Close uses 0.4 / 0.9, landing at exactly icon size before the icon takes over with a small dip. |
| Home launcher | On home, swipe down anywhere (below the top edge) for search, swipe up for the app drawer. The finger drives one spring (`launcherSpring`), rubber-banding past full; release projects the flick 0.2 s ahead (commit past 35% of the span), and the spring continues at the finger's speed (open 0.42 / 0.8, close 0.3 critically damped). Home content fades and recedes 6% while the background blurs. Drawer rows settle with an 8% stagger. Escape, a tap outside, a swipe back, or the home bar closes it. |
| Blur | Shared backdrop blur (MultiEffect, blurMax 64, multiplier 0.4, +25% saturation, slight darkening) follows the control center and launcher reveal. Its offscreen layers stay alive 1.5 s after the blur ends so quick reopens never pay for re-creating them. |
| Control center | Drops in from −40 px over a scrim; header, tiles, slider and footer converge simultaneously (18% radial spread). The page beneath recedes to 0.94 and fades. Dismissal lifts 32 px with an accelerating exit. |
| Status/navigation ink | Cross-fades to light on the night home and dark on light pages (180 ms) |
| Lock re-entry | Drops in from −64 px |
| Lock appearance popup | Enter: opacity 200 ms + scale 0.88 → 1 with slight overshoot (380 ms); exit: 170 ms InCubic to 0.94 |
| Action/DemoTile buttons | Press sinks to 0.96 (tiles 0.94) on a stiff critically damped spring; release springs back with bounce (damping 0.5) |
| App icons | Deeper press to 0.88 for a tactile squish |
| DemoTile toggle | 180 ms color interpolation plus a 1.18× icon pop |
| "Swipe up to open" | Quiet 6 px upward nudge every ~3 s while idle on lock |

Translations and zooms use `Translate`/`Scale` transforms, never animated
Layout geometry. The status and navigation chrome stay outside page transitions
(they only cross-fade against the lock). The wallpaper fades with home instead
of popping off and otherwise stays still.
Gesture strips sit beneath page content (z 0) so taps still reach controls; a
DragHandler above a Button swallows its press, so never put one there. Existing lock wallpaper and masked clock blur, typography,
editor and demo preferences remain. The brightness slider follows native
pointer/keyboard positioning without an extra easing delay; ScrollViews retain
native scrolling. SignalIcon remains a static vector image.

Each page controller retargets from its current values on rapid navigation.
Outgoing pages remain visible until opacity reaches zero, but are disabled as
soon as they are deselected. Navigation clears old keyboard focus, so a retained
Notes editor cannot continue receiving input. Appearance popup close restores
Customize focus only while still locked. Escape, Alt+Home and Ctrl+K do not
bypass a visible appearance popup; repeated Ctrl+K keeps the original return
destination. Existing lock guards still prevent application shortcuts unlocking.

## Verification (Qt 6.12.1, desktop Linux)

Commands:

```sh
cmake --build ui/build --target okem-ui_qmllint -j2
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software /usr/lib/qt6/bin/qmltestrunner -input ui/tests
/usr/lib/qt6/bin/qmltestrunner -input ui/tests
ctest --test-dir ui/build --output-on-failure
ui/build/okem-ui --page lock --quit-after 900
ui/build/okem-ui --page quick --quit-after 900
```

The native Qt Quick tests sample intermediate values using the actual Qt test
timer/event loop, then await controller completion. Coverage includes every
page entrance, simultaneous radial arrival, wallpaper depth ordering,
drag-driven icon convergence, home dive on app launch, interactive unlock drag (spring-back and commit hand-off),
control-center covering, icon-origin app launch/close, retained lock exit, control-center dismissal direction, rapid
25 ms navigation interruptions, focus removal, keyboard shortcuts, popup
entrance/exit/reversal, press/release and toggle feedback, and immediate reduced
motion cancellation. Existing functional tests continue to cover live clock,
bundled font metrics, swipe unlock, appearance, notes, larger text and slider.

These are animation correctness and bounded desktop smoke checks, **not** a
hardware FPS certificate. The software backend cannot validate GPU blur output;
the desktop run exercises native rendering but does not establish sustained
60/120 FPS, phone latency, touch feel, or compositor behavior. Static screenshots
do not prove smoothness. The software backend also cannot draw the lock
wallpaper's MultiEffect, so lock captures under `QT_QUICK_BACKEND=software`
show a blank lock background; mid-transition frames were reviewed on the real
Wayland GPU renderer. No phone, VM, drive or privileged operations are needed.

## Animation engine

Every motion in the shell runs on one primitive, `Spring` (Shell.qml): a damped harmonic oscillator in the iOS response / damping-fraction form, solved in **closed form** each frame (exact for any frame time; identical at 60/90/120 Hz, no integration drift). Springs retarget from their current value *and velocity*, so any interruption is seamless. `fromBounce(duration, bounce)` gives the WWDC23 parametrisation (response = duration, damping = 1 − bounce). Reduced motion completes any spring in flight. No easing curves remain: colour transitions (`ColorMotion`, critically damped 0.32 s), quick-settings toggle pop (velocity kick 3.2, 0.38/0.55), lock hint nudge (kick −60 px/s every 2.8 s, 0.7/0.45) and the Customize popup (0.38/0.72 in, 0.22/1 out) are all springs.

Guarantees: every `go()` ends in exactly one `rested` signal, even when the spring is already at its target or reduced motion completes it, so nothing waiting on a spring (gesture end, dismissals) can hang. A card reopened while it is still closing from a gesture first re-expresses its on-screen rect and speed against the full screen (`unbake()`), then grows from where it is. Verified with a seeded fuzz run (about 960 random, interrupted swipes, taps and keys): every page settled fully shown or fully hidden. Regression tests: `test_reopenDuringGestureClose`, `test_tinyCancelEndsGesture`.

| Feature | Motion |
| --- | --- |
| App close (straight path) | At release the card's on-screen rect (gesture zoom, lift, shift) is baked into its geometry and the pose springs reset, so it travels in a straight line from where it is into its icon and never rises first; flick speed only speeds it up (`kick.morph`). Size 0.7× / position 0.8× of the close response; icon landing damping 0.72 (≈2 px overshoot). |
| Top bar | Full width, transparent; status icons on the left (quick-settings target), weekday + date + time on the right. Ink springs between light (home, terminal) and dark (light apps). |
| Home bar | 96 × 4 px, 9 px from the bottom; stretches 20 px with the home gesture and 12% while Circle to Search is open. |
| Circle to search | Long-press the home bar (0.45 s): screen freezes and recedes 3% (0.42/0.82), glowing frame. Circle/scribble: stroke drawn live; on lift the bounding box (+10 px) is selected, the rest dims, selection pops (kick 2.5, 0.4/0.62), sheet springs up (0.46/0.8) and the frozen screen rides up if the selection would be covered. On-device search (apps + note text); results open the app from its icon. Tap above the sheet or Escape closes (0.3, critically damped). |
| Control center | Neutral grey scrim over the blurred page; the window base is dark so the first frame, while the blur layers start, never flashes white. One spring (`ccSpring`, open 0.5/0.72, close 0.28 critically damped) drives the panel; row r reads it with a 7%·r lag, so rows drop in top to bottom (from −(30+18r) px, scale 0.94→1) and land together with a small overshoot. The finger drives the same value during pull/dismiss. Layout on a 4-column grid: edit / close chevron / lock; airplane and Bluetooth circles plus a wide Wi-Fi pill; a now-playing card (art, transport, progress); wide Quiet/Sound pills; circles flanking tall volume/brightness fill sliders; wide Flashlight/Settings pills; page dots. Press 0.9 (bare glyphs 0.82); state pop kick 3.2; slider fill springs 0.32/0.86 and the slider swells 4% while held. |
| Notification cover sheet | Top edge split: left 40% (status icons) pulls the control center; the rest pulls the lock screen down over the current page as a solid sheet, 1:1 with the finger (span = screen height, commit 140 px or projected flick; release continues with the flick velocity). Swiping it back up returns to the covered page, not home. Notifications: collapsed stack (front card + 2 peeking, 8 px apart, 5% smaller each); tap fans them into a list (0.42/0.74) while the minutes fade; swipe sideways to dismiss (projected 0.2 s, 40% width; flies off critically damped 0.3, else springs back 0.32/0.7); tap opens the app; "Clear all" when expanded. New cards arrive from +30 px (0.45/0.72). |
