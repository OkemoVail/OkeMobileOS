# okemOS rendering and animation requirements

## Semi-transparent surfaces must blur their backdrop

Every semi-transparent UI surface must use backdrop blur. This includes search
fields, menus, sheets, notifications, keyboards, control-center tiles, and
translucent buttons. Transparency alone is not a glass material.

- Use `GlassSurface` in `ui/qml/Shell.qml`, or its underlying `Frost` material.
- Blur the content behind the surface, never its foreground text or icons.
- Apply tint once, preserve the surface's corner mask, and sample with padding
  so blurred edges do not turn dark.
- Choose an explicit, non-recursive backdrop. Never capture a surface into itself.
- Keep sampling aligned while the surface moves, scales, or follows a gesture.
- Skip unused blur work for fully transparent or opaque surfaces where possible.
- Translucent text, borders, separators, artwork, shadows, and dimming scrims are
  not independent glass surfaces. They belong to their enclosing material; do
  not blur glyphs or create a blur pass for every decorative alpha value.

## Seamless transitions require the shared animation engine

All UI transitions must use the shared spring-based animation engine. Do not
introduce independent timers or disconnected animations for parts of one move.

- Preserve position, scale, and velocity when gestures release or reverse.
- Use `PageMotion` for app geometry and `Spring` for continuous, retargetable
  motion. Use `Arrival` for restrained home-item fly-in.
- Closing must shrink the app before the small surface finishes settling onto
  its icon, without pausing between artificial phases.
- Pin the destination icon during app landing. Avoid a second fly-in or bounce
  owner competing with the app surface.
- Render icons through `IconSurface.qml`: identical artwork, masks, resolution,
  live overlays, and cache keys across home, search, and transition faces.
- Keep the icon-to-app handoff continuous: no duplicated icon, flash, sudden
  corner change, texture reload, or geometry jump.
- Shared surfaces such as the Home/Search field must retain identity and opacity
  across mode changes and reversals. Morph geometry with the shared controller;
  fade only for actual page coverage, never to replace a surface at spring rest.
- Search and App Library are modal touch surfaces. Disable underlying Home
  controls and retain the input shield through dismissal until the shared spring
  settles. Visual opacity must not determine whether taps reach another page.
- Preserve the entire widget canvas and its aspect ratio during launch and
  return. Do not apply icon-style cover cropping to clocks or forecasts. Use a
  longer geometry-driven crossfade for widgets, and uniformly cover the card
  with app content so changing aspect ratios do not reveal empty bands.
- Fast widget exits must retain a readable canvas: do not amplify their size
  impulse like an icon. Use critically damped, monotonic size convergence by
  bounding the release impulse, not rendered geometry. Never clamp the card to
  a size floor that creates a stationary plateau followed by a snap.
- Respect reduced motion and settle all active controllers consistently.

## Acceptance

Build the native simulator, run UI and icon tests, inspect rendered launch/close
and translucent panels, and relaunch the latest simulator for manual testing.
Geometry tests alone do not prove visual seamlessness. These are okemOS design
requirements, not a claim of exact reproduction of Apple's private engine.
