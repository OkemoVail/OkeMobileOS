# Native shell motion

Motion is enabled by default. Settings → Reduced motion is a session-only
preference, not fabricated platform detection. Enabling it immediately settles
page and feedback springs, ends gestures, clears lock drag and landing speed,
releases launch-tile ownership, unpins widget arrivals and stops hiding widget
sources. Disabling it does not replay completed motion.

## Launch-session contract

`PageMotion` captures a source identity, shell-space rendered rectangle, radius,
face and return target. The first visible card uses the **rendered pressed
face**, including its press scale and ancestor transforms, not its layout box.
Icons, home widgets and Today widgets use the same `PressMotion` primitive;
`HomeWidget.qml` does not run a competing scale animation.

The existing closed-form `Spring` oscillator drives center X, center Y, width
and height independently. Retargeting changes destinations without changing
current values or velocities. A diagonal gesture release folds the current
transform and its separate X/Y/size velocities into these shell-space channels.
Reopening simply retargets them to the screen; it does not reconstruct position
from a dominant-axis fraction. Public morph/position progress remains available
for trajectory inspection. Rendered size, rather than an independent progress
clock, drives the face/content blend.
The blend finishes within the first 25% of expansion rather than lasting until
fullscreen. Widget artwork is uniformly fitted using its source aspect ratio
and rendered inside the shared card mask; it never stretches to fill the card.

Fresh non-icon entries initialize the same full-screen geometry channels.
Gesture folding preserves their velocities before stopping the drivers, then
applies both channel and transform terms of the rendered derivative. Corner
radius has its own spring: gesture release captures its rendered value and
close retargets it without switching interpolation formulas. Fresh expansion
holds the captured source radius through the first 85% of rendered-width
expansion, then smoothly flattens over the final 15% (smoothstep). Closing and
reopening retain the current rendered radius before retargeting, avoiding a
silhouette jump. Icons use enlarged continuous corners (34% side extent,
25.35% circular-equivalent radius), shared by SVGs and press overlays.

Changing launch route while a card remains visible keeps that card's captured
face and geometry. Return metadata never rebases the visible pose. Original
home-widget arrivals and launching icons stay pinned. A removed or unreachable
widget returns to its named app icon; if that icon was removed from home, it is
restored to make the return reachable. Today sources are reachable only while
Today is the active pager side. Source capture uses shell coordinates; return
measurement uses home's resting coordinate system so home depth cannot move
the destination under the card.

Reachability is checked on partial close too, including when a destroyed QML
source reference has become null but its captured widget identity remains.

## Coordinated rendering

The icon/widget face and app content have complementary opacity over an opaque
surface. The owner-selected iOS 18 (left-hand) reference guides launch: inward
travel leads growth with a 0.8 position-response multiplier, while width/height
share one response. Above/below and left/right sources mirror naturally; no
screen-edge clamping alters the trajectory or gesture derivative. Baked gesture
reversals retain their shell-space pose.
A returning card stays opaque until all channels settle and position and size
match the source within 0.5 pixels. The real icon then replaces the surface
without residual movement, fading or a second landing bounce. Widget source
The app surface itself is inside the content mask, eliminating an unmasked
background rectangle. Near icon size, the mask blends into the canonical icon
outline; icon artwork fades into the moving card without stretching.
The mask container is an unpainted `Item`: an opaque `Rectangle` underneath
the mask shapes would fill their transparent corners and defeat the radius.
An isolated pixel regression checks the corner against a black backdrop.
hiding uses the same card ownership state and is disabled under reduced motion.
Home zoom and wallpaper depth read active session progress rather than an
unrelated app-launch clock. Wallpaper remains fixed and dims/blurs with depth.

The continuous rounded-square SVG and press overlay share the generated shape.
Floating app content still uses a circular-radius mask: that radius is a
compatible transition approximation, **not** an exact continuous-corner mask
or an exact iOS reproduction. The style is iOS-inspired.

Personal icon packs can be loaded with `--icon-pack <directory>` containing
`notes.png`, `clock.png`, `settings.png`, `weather.png`, etc. Missing files use
the bundled icons. Both the home icon and moving artwork use the same override.
Downloaded Flyme assets from `https://github.com/4nopea/meizuicons` are stored
outside this repository in the owner's local personal-icon directory, not
bundled or licensed as project assets. The uploader restricts them to personal
use and disclaims copyright ownership.

## Shared-element ownership

Home Search and expanded Search are one persistent field hosted above Home.
Its geometry and typography follow the same launcher progress on open, close,
and reversal; the old pill is a geometry anchor only, not a competing visual.
Launching a search suggestion captures the actual tapped item, not the Home
tile. An external-icon session uses a live source surface with source hiding;
regular Home launches retain the existing canonical icon face and ownership.
Widget launches retain their original live source inside the common card mask.
This is shared-surface continuity, not automatic matching of every internal
label across widget/app layouts. Those labels still use the content blend.

The bottom app row is an unpainted `Item` named `homeDock`: no fill, border or
frost. Its dimensions, row, tiles, arrival behavior and gesture bar remain.
Image URLs are centrally allowlisted against named apps; empty or unknown
identifiers have an empty source and never request `assets/icons/.svg`.

## Existing gesture and spring vocabulary

The existing home/back momentum thresholds, rubber-banding, cancellation,
control-center gestures, notification cover sheet, Circle to Search and
launcher semantics remain. Press uses a stiff critically damped response of
0.16 s; release uses 0.24 / 0.8. Launch uses response 0.32 / damping 1; close
uses 0.38 / 1, with one response for size and placement. Default incidental
motion is critically damped. The analytical driver consumes real elapsed time,
including missed frames, rather than dropping time above 50 ms. Spring response
is an oscillator parameter, **not** a guaranteed total duration.

App content is laid out at screen size and scaled; card geometry and masks
still change each frame. This is native Qt Quick, not CSS compositor animation:
the JS `FrameAnimation` springs, changing masks, offscreen layers and GPU blur
can carry frame cost. No new dependency or web rendering stack was introduced.

## Verification and limits

Windows preview uses Qt 6.8.3 / MinGW and `QT_QUICK_CONTROLS_STYLE=Basic`:

```powershell
cmake --build ui/build --parallel 2
ctest --test-dir ui/build --output-on-failure
```

Tests run the native event loop and sample intermediate animated geometry with
reduced motion disabled, including icon/home/Today pressed bounds, diagonal
release/reversal, visible route switches, source disappearance and immediate
reduced-motion settlement. Existing navigation, focus, gesture and live-data
tests remain. The deliberately missing wallpaper test emits expected warnings.

Software/offscreen tests cannot verify GPU blur or establish sustained FPS,
physical-phone latency, touch feel or compositor behavior. Native captures and
normal-speed review are separate integration checks; static screenshots alone
do not prove smoothness. See the dated motion report for measured results and
remaining verification limits.
