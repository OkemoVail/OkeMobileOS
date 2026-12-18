# Native shell development

See [UI rendering guidelines](ui-rendering-guidelines.md) for the required
semi-transparent backdrop materials and shared spring-animation rules.
Home-item arrival is restrained (spread 0.12, growth 0.08, response 0.42,
damping 0.94); the destination remains pinned during app landing. `GlassSurface`
shares padded, rounded backdrop blur across search, keyboard, quick menus,
gallery, banners, control-center tiles, sliders, and media panels.

## Shared icon rendering

`IconSurface.qml` owns artwork, live Calendar text, and the canonical press mask
for home, search, and app-transition faces. All copies use the same SVG cache key
and a stable, device-pixel-aware raster size (512–2048 pixels), rather than a
192-pixel texture enlarged during launches. Resolution does not follow animated
size, avoiding per-frame SVG reloads; cached textures use smooth mipmapped
scaling. Existing source capture and gesture physics remain unchanged.

## Design direction

**Widget/app consistency:** `AppStyle.js` shares Clock surfaces/accents,
Calendar accents, and condition-based Weather gradients. `WeatherGlyph.qml`
renders the same forecast symbols in the app and widgets. Weather widgets now
consume the app's hourly forecast directly, rather than approximating it with a
different temperature curve and placeholder circles. All widget locations
(home, Today, gallery) receive this data and Notes' actual shell colors.

**Icon refinement (2026-12-17):** the seven app icons now share an original
iOS-inspired continuous rounded-square outline, with straight sides and smooth
cubic corners (not an exact iOS 27 system mask). `scripts/generate-icons.py`
exports both SVG artwork and `assets/icons/icon-shape.js`; the shell uses that
same outline for pressed states and its 22.37% circular-equivalent radius for
app-card transitions. Artwork uses a cohesive palette, centered symbols, and
clearer small-size details. Calendar retains its live weekday/date overlay.

The simulator screen is a full rectangle (no outer phone-display mask).
App corners grow with the opening card and flatten smoothly only over the final
10% of the launch. Fully opened app cards have zero corner radius and fill the
shell; rounded corners return as a gesture shrinks the card.

Reference refinement: the user-provided iOS 26 DB6 clip in Downloads is 886×1920,
30 fps, 6.83 s. Frame inspection shows early tall-card proportions and roughly
200–250 ms of main opening expansion. App aspect now resolves rapidly, then
content scales uniformly with centered clipping. Non-gesture cards stay within
the display, preserving top/bottom corners. Launch response is 0.32 s, closing
0.34 s (critically damped) in that reference pass; later close tuning below supersedes it. Icon
landing bounce is restrained. These are approximations, not a 1:1 match or
Apple's private spring parameters. Rounded-body clipping remains active until
the radius reaches zero, including spring overshoot at full-screen size.

Icon handoff uses complementary icon/app opacity over one shared reveal range.
The original continuous-corner SVG sits outside the app-body circular mask so
its corners are not trimmed. Aspect expansion begins after the initial icon
pose and completes with the content reveal, rather than stretching instantly.

Gesture close preserves physics when baking the release rectangle: translation
and zoom velocities are converted to independent center and size spring units
before transforms reset. Closing uses response 0.38 s / damping 0.88, retaining
momentum and a restrained spring response rather than a critically damped stop.

Shrink-before-placement refinement: closing size uses 0.65× the close response
(0.247 s), while position uses 1.15× (0.437 s), critically damped. Both begin
immediately with independent gesture velocities: the card gets small first,
then settles onto its icon without a timer, pause, or velocity reset. Regression
coverage requires size progress to lead position by over 0.15 at 120 ms.
Apple's WWDC23 “Animate with springs” (10158) describes independent springs and
timings in app launches and continuous gesture velocity; these chosen close
parameters implement the requested behavior, not Apple's private constants.

The wallpaper also blurs with home depth during app opening and sharpens during
closing, including interactive gestures. Only the wallpaper gets this app blur;
icons and app content stay sharp. Existing control-center blur is combined with
it using the stronger reveal, not stacked as a second effect.

**Widgets and springboard (2026-12-17):** the home grid is model-driven:
`root.homeOrder` lists apps and `w:<kind>` widgets, placed first-fit on a
4x6 grid (`homeLayout`; widgets are 2x2 or 4x2). Items that do not fit are
not shown (there is only one home page). Every widget is live and tappable
(`HomeWidget.qml`): analog clock, calendar (date and next events), Up Next,
Notes (the scratchpad text), weather (demo data), a timer that follows the
Clock app, and battery (demo level). New apps: Calendar (`CalendarView.qml`:
month grid, swipe or arrows to change month, add/remove events kept in memory
and shared with the widgets) and Weather (`WeatherView.qml`: deterministic
demo forecast, labelled "DEMO FORECAST · OFFLINE"). Clock is now
`ClockView.qml`, with World Clock, Alarms (session toggles), Stopwatch and
Timers tabs. A finished timer posts a notification and a banner that drops
from the top. Swipe right on home for the Today View page (page dots show
while paging). Long-press an icon or widget for quick actions: app shortcuts,
Edit Home Screen, Remove. Edit (jiggle) mode supports minus to remove, drag
to reorder, "+" to open the widget gallery, and Done, Escape or a tap on
empty space to finish. Hold an app in the App Library (swipe up) to put a
removed app back. Icons show red badges counted from notifications. The lock
screen has a flashlight button (bottom left; demo state only).

**Widget launches close back into the widget:** `openPage(app, origin, source)` records the widget in `widgetReturn` and on the card (`PageMotion.launchItem`). Closing (button, swipe-up or edge-back) aims through `aimReturn()`: the card shrinks to the widget's own rect (`launchSize`), shows a live `ShaderEffectSource` copy of the widget while it is small, and hides the real widget until it has landed pixel-exact. A Today View widget is only targeted while Today is showing; a removed widget falls back to the app icon. Opening the app from its icon, the launcher or a banner clears the widget link.

**Home layout and backdrop:** grid cells are square (`cellH = cellW`), so a small widget is a square and a medium one is the same height at double width. Icons are 62 px with no labels. The home wallpaper is always fully opaque because it is the backdrop of every transition; fading it with home used to let the black window show through mid-transition.

**Home grid update (2026-12-17):** home is an iOS-style springboard: a
4-column grid (cells sized for up to 6 rows of labelled icons) with a 2x2
clock widget and 2x2 calendar widget on top, Clock and About in the grid,
Settings/Notes/Terminal in a full-width frosted dock, and a Search pill above
the dock (same as swiping down). Terminal now always works: if qmltermwidget
is missing it falls back to a built-in line shell (`BasicTerminal.qml` + the
C++ `ShellProcess`, bash on pipes; plain commands, pipes and `cd` work,
full-screen programs like vim need qmltermwidget).

**GNOME update (2026-12-16):** a top bar with the status pill (Adwaita
signal/Wi-Fi/sound/battery glyphs → quick settings) in the top-left corner,
and centred date/time. There is no app drawer: every app is in the dock.
App icons are iOS-style QML icons (`AppIcon` in `Shell.qml`: a superellipse
"squircle" with a gradient, top sheen and white Adwaita glyph, colours in `Shell.appIcons`) in a dock. A **Terminal** app runs a real shell through the optional
`qmltermwidget` QML module (`sudo pacman -S qmltermwidget`); without it the app
uses the built-in line shell. Icon sources and licenses: `ui/qml/assets/icons/README.md`.

**User wallpaper:** the home wallpaper can be any local image, read at runtime
and never copied into the repo:

```bash
ui/build/okem-ui --wallpaper ~/Pictures/wall.png --wallpaper-focus 0.78
```

or persistently in `~/.config/okemos/shell.conf`:

```ini
[wallpaper]
path=/home/you/Desktop/Hoshino-Wallpaper-Dark-2752x2064.png
focus=0.78
```

`focus` (0..1) is the horizontal point kept centred when a landscape image is
cropped to the portrait screen. A missing or unreadable file falls back to the
bundled CC image below. About credits whichever is shown.

**Update:** the home wallpaper is now a third-party CC BY-SA 3.0 image,
"Verträumtes anime girl" by Sandra Höfer from Wikimedia Commons
(`assets/wallpapers/`, attribution in its README and on the About page). It is
cropped and night-graded at render time, with light text and a dark glass dock.
Navigation is gesture-based (no back/home/lock button row); see
`docs/ui-motion.md`. The earlier original night SVGs are retired. The description below of
the sky/sand landscape is historical.

The shell now uses an **original HyperOS-inspired mobile visual language**, not
the former dark dashboard design: a luminous muted sky-blue/sand landscape,
oversized light-weight clocks, a four-column app grid, colorful rounded-square
icons, a translucent dock and a light control center. The lock screen now takes
its own direction: original dark blue-mist mountains with airy, thin condensed,
centered stacked live hour/minute digits and a small date above. The clock's
162-pixel layout is at most 45% of the 360-pixel logical width; actual digit
outlines occupy about 40%. This is a stylistic interpretation of
the user-provided reference, not a pixel copy. Home retains its top-left clock.
This changes the native UI
only; it does not change the OS base, hardware target or Android support. The
okemOS brand is retained. No Xiaomi logos, proprietary fonts or scraped artwork
are used. The bundled open-license clock font is documented below.

`ui/` contains a real C++ / Qt 6 / QML application, not a website. It is a
**host-window shell prototype**, not a compositor, secure lockscreen, or completed
Linux desktop. No phone, USB, drives, mounts, privileged commands, or system
settings are used. The separate VM work is not integrated by this UI component.

## Run

Requirements: CMake 3.21+, a C++17 compiler, Qt 6.5+ development packages for
Quick and QuickControls2, and the Qt Quick / Controls / Layouts QML modules.
The development host already provided Qt 6.12.1; no Qt dependencies were downloaded.
Noto Sans is selected when available, with Qt's normal system font fallback.
No proprietary fonts are bundled.
The lock clock embeds **Barlow Condensed ExtraLight (weight 200)**, downloaded
unmodified from Google Fonts' authoritative `google/fonts/ofl/barlowcondensed`
repository (101,172 bytes). `FontLoader` loads the actual family, at 190 logical
pixels, with Qt's smooth text rendering and **no geometric scaling/stretching**.
`fc-scan` verified the family/style, and tests require the bundled font to load.
The SIL Open Font License 1.1 is verified and included in
`ui/qml/assets/fonts/OFL.txt`, also embedded in Qt resources. Exact source links
and the font's SHA-256 are in `ui/qml/assets/fonts/README.md`. No system fonts
were installed or modified.

```bash
./scripts/run-ui.sh
./scripts/run-ui.sh --scale 3
./scripts/run-ui.sh --page settings
```

The default window is 360×760. `--scale 3` requests 1080×2280, corresponding to
the Pixel 4's pixel dimensions, **not device support or a boot image**. Resize
preserves the logical aspect ratio and letterboxes. Host window managers may
limit very large window sizes. `UI_BUILD_JOBS=2` is the default parallel build
limit. The build and executable stay in `ui/build/`.

Do not launch an unbounded window in automation. Bounded, display-independent
smoke run:

```bash
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software \
  ./scripts/run-ui.sh --quit-after 1500
```

## Behaviors

- The demo lock screen has a subtle **Swipe up to open** affordance: swipe upward,
  click, or focus and activate it to enter. It provides no authentication.
- Its translucent **Customize** pill opens a modal, in-place appearance panel
  without leaving the lock screen or entering home. Ice blue/white minute color
  and mist-blue/twilight mountain lighting update immediately. Return to lock,
  Escape or an outside click dismisses the panel and restores button focus.
  These preferences last only for the session; the separate subtle open
  affordance retains the `unlockButton` test/accessibility hook.
- Dock icons open built-in Settings, About, Notes, Clock and Terminal
  pages. Only Terminal starts a process: your login shell in a pty (via
  qmltermwidget), started the first time Terminal opens; typing `exit` closes
  the app. While it runs, Escape, Ctrl+L and Ctrl+K go to the shell, not the
  shell UI; Ctrl+Shift+C/V copy and paste. Alt+Home or the home gesture leave.
- Quick settings change in-memory Wi-Fi, Bluetooth, quiet and sound demo flags.
  They **never control hardware**. Battery and network are explicitly not
  connected; there are no invented telemetry readings.
- Control center brightness is also an in-memory demo slider. It has no display
  brightness adapter and does not dim the actual host display or wallpaper.
- Local time/date are refreshed from the host clock every second.
- Settings offer cyan/white accent, larger body text and reduced motion. Reduced
  motion is off by default; see `docs/ui-motion.md` for the motion vocabulary.
  Cyan/white is a personalization swatch (also used by Clock/Notes selection),
  separate from the contrast-safe blue control-center active color.
- Notes are an editable scratchpad, retained only until the application closes.
- No network service, data collection, persistent preferences or disk notes.

## Keyboard and accessibility

All interactive targets are at least 48 logical pixels tall. Buttons expose
accessible names; icon-only navigation has explicit names, not emoji. Tab / Shift
Tab moves focus; Enter and Space activate buttons. Focus has a contrasting border.
Escape goes back, Alt+Home goes home, Ctrl+K opens quick settings, and Ctrl+L shows
the demo lock. Home/back intentionally cannot leave the lock screen; this is demo
navigation, **not security enforcement**. Settings/About scroll when necessary.
Larger text increases body/control type from 15 to 18 logical pixels. Full
screen-reader behavior, multilingual layout, arbitrary large system font sizes,
and physical touch/HiDPI hardware remain unvalidated.

## Validate

```bash
cmake -S ui -B ui/build -DCMAKE_BUILD_TYPE=RelWithDebInfo
cmake --build ui/build --parallel 2
/usr/lib/qt6/bin/qmllint ui/qml/*.qml
ctest --test-dir ui/build --output-on-failure
```

On other distributions locate `qmllint` and `qmltestrunner` in your Qt installation.
CTest discovers Qt's QML test runner and uses offscreen/software rendering. If it
is unavailable, CMake does not register the interaction test; verify test discovery
rather than interpreting an empty test run as a pass. Tests are in
`ui/tests/tst_shell.qml` and exercise unlock, navigation, demo toggles, keyboard,
customization, larger text and clock formatting.
The redesign retains those tests and adds keyboard adjustment and navigation
retention of the memory-only brightness slider. Mountain-lock tests cover live
split hours/minutes including leading zeroes, date formatting, changing both
appearance controls without leaving lock, returning to lock, keyboard dismissal
and focus restoration, and Space activation of the separate demo entry button.
Popup controls wait for Qt's layout polish before automated clicks. Refined-lock
tests also require the bundled ExtraLight font, no text transforms, narrow bounds
that fit all 60 minute pairs and all hours, and actual upward-swipe navigation.

Capture a PNG and exit:

```bash
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software \
  ui/build/okem-ui --page home --capture ui/screenshots/home.png --quit-after 5000
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software \
  ui/build/okem-ui --scale 3 --page lock \
  --capture ui/screenshots/lock-1080x2280.png --quit-after 5000
```

Reviewed redesign captures (all 1080×2280, offscreen/software):

- `ui/screenshots/hyperos-home-1080x2280.png`
- `ui/screenshots/hyperos-quick-1080x2280.png`
- `ui/screenshots/hyperos-lock-1080x2280.png`
- `ui/screenshots/hyperos-settings-1080x2280.png`
- `ui/screenshots/mountain-lock-1080x2280.png` (superseded thick/angular direction)
- `ui/screenshots/misty-lock-refined-1080x2280.png` (current refined lock)
- `ui/screenshots/misty-lock-refined-360x760.png` (native-size refined lock)
- `ui/screenshots/night-home-1080x2280.png` (night anime-style home)

Use `--scale 3 --page home|quick|lock|settings` and `--capture` to regenerate one.
Previous captures are preserved for comparison. These PNGs were opened for visual
review, not just generated. Large compact navigation icons were centered and
Canvas icons replaced with higher-resolution SVG rendering after the first pass.

`--capture` waits 700 ms, checks for an image/save failure, and exits. The optional
5-second timeout bounds unexpected hangs. Supported initial pages: lock, home,
quick, settings, about, notes, clock, terminal. Captures contain actual host time, not fixed
mock timestamps. Screenshot PNGs live in `ui/screenshots/`; they are not proof of
QEMU integration or physical device operation.

## Editing guide

| Path | Responsibility |
| --- | --- |
| `ui/qml/Shell.qml` | Palette/type tokens, demo state, pages and reusable controls |
| `ui/qml/SignalIcon.qml` | Adwaita symbolic glyphs (16-unit grid) re-inked at runtime, data-URI rendered by Qt |
| `ui/qml/TerminalView.qml` | qmltermwidget terminal, loaded at runtime (a resource, not compiled, so builds work without the module) |
| `ui/qml/HomeWidget.qml` | Every home/Today widget face (clock, calendar, upnext, notes, weather, timer, battery) |
| `ui/qml/ClockView.qml`, `CalendarView.qml`, `WeatherView.qml` | Clock (world/alarms/stopwatch/timer), Calendar and Weather (demo data) apps |
| `ui/qml/BasicTerminal.qml`, `ui/shellprocess.{h,cpp}` | Fallback terminal when qmltermwidget is missing: bash on pipes, ANSI stripped, Ctrl+C interrupts the running command |
| `ui/qml/assets/icons/` | Icon license/source README (glyphs live in `SignalIcon.qml`) |
| `ui/qml/assets/landscape.svg` | Original curved sky, ridge, water and sand wallpaper (no longer displayed) |
| `ui/qml/assets/wallpapers/dreamy-manga-girl.jpg` | Home wallpaper, unmodified 750×1000 file, CC BY-SA 3.0 (Sandra Höfer); see the README beside it before replacing or editing |
| `ui/qml/assets/mountain-mist.svg` | Original dark blue sky, irregular cubic-curve mountain silhouettes and gradient valley mist |
| `ui/qml/assets/mountain-clock-ridge.svg` | Retained previous artwork, no longer displayed over the clock |
| `ui/qml/assets/fonts/` | Bundled Barlow Condensed ExtraLight, OFL 1.1 and source/hash record |
| `ui/qml/Main.qml` | Native window and logical-grid scaling |
| `ui/main.cpp` | QML loading, validated CLI flags, capture and bounded quit |
| `ui/CMakeLists.txt` | Qt executable/QML resources and interaction test registration |
| `scripts/run-ui.sh` | Local build then launch, forwards all application flags |

Change `blue`, `backgroundColor`, `panelColor`, `foreground`, `muted`, or
`typeface` in `Shell.qml` to customize the design. The shared controls are `Action`,
`DemoTile` (tall connectivity or shorter toggle) and `AppTile` (with a `dock` mode).
Home has a clock/date widget, an intentional open wallpaper area, a four-column
app row and a dock. Tune each app's `iconColor` individually; keep icons as vector
paths, never emoji. Edit the SVG's gradients and Bézier paths to change the
landscape. Light panels are alpha-composited, not a claimed live backdrop blur.
Keep the explicit demo-only footer in Control center, the small demo label on
Lock and the fuller security limitation on About until real, separately reviewed
adapters/session management exist. The layered mountains are original local SVG
artwork, not a photograph; fog and translucency use alpha/gradient compositing,
not live blur. A few smooth, asymmetric ridges replace the former repeated angular
polygons. No foreground mountain is painted over the digits. The date and both digit
rows use the live host clock rather than the reference image's example time.

Add pages to the `openPage()` routing and launcher `AppTile` list; extend the
`--page` allowlist in `main.cpp` if a new initial page is needed. Add QML files to
`qt_add_qml_module` in CMake. QML is embedded at build time, so rebuild after edits.
SVG glyphs render at three times their logical dimensions for crisp scale-3
captures. New symbols belong in `SignalIcon.qml`'s artwork switch.

## Integration limits

The executable dynamically links to host Qt/system libraries. Installing only
`okem-ui` into a minimal guest is insufficient: a compatible architecture/libc,
Qt libraries, QML plugins, fonts and display platform (Wayland/X11 or a separately
validated direct-display arrangement) must be supplied. The UI agent has not
modified the VM or claimed a bootable native GUI guest. No persistence or secure
session management should be inferred from this demo.

## Sharpie shared motion engine

Project-owned transitions use **Sharpie** (`Sharpie.qml`), the sole QML frame-animation
driver. `MotionValue` keeps the analytical damped oscillator and retarget velocity;
`MotionFollow` follows scalar destinations, `MotionColor` interpolates feedback,
and `MotionPulse` subscribes repeating visual work to the same clock. The clock
stops when there are no subscribers. Clock/stopwatch, notification expiration and
cooldown timers remain functional timers; pointer tracking is immediate.

Run `QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software
/usr/lib/qt6/bin/qmltestrunner -input ui/tests` to check engine and interactions.
External toolkit/app internals are not controlled by this engine. Guest OS builds
retain a separately verified UI snapshot until it is deliberately updated.
