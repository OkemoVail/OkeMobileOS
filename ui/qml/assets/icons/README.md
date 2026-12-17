# App icons

Original artwork for okemOS, in the iOS idiom (system colours, light vertical
gradients, simple centred symbols). **Do not edit the SVGs by hand**: they are
generated from `icons.json` by `scripts/generate-icons.py`, and the build
regenerates them whenever the spec changes.

Every icon is a 100×100 SVG on an original iOS-inspired continuous rounded
square: straight sides blend into multi-segment cubic corners rather than a
circular `border-radius` or a sampled superellipse. This is not an exact iOS 27
mask; Apple describes a system-applied shape, not a public fixed radius.
The generator also exports `icon-shape.js`, used by `Shell.qml` for the identical
press overlay and the 22.37% circular-equivalent app-transition radius.
The artwork stays vector-sharp, with optically centered symbols, a restrained
palette, and details simplified for the 62 px home icons.

## Adding an app icon

Add an entry under `"icons"` in `icons.json`; the name must match the app's
page name (`AppIcon { app: "<name>" }` loads `<name>.svg`).

```json
"weather": {
  "background": ["#5ac8fa", "#007aff"],
  "layers": [
    {"circle": [42, 40, 16], "fill": "#ffd60a"},
    {"rect": [30, 50, 46, 20], "radius": 10}
  ]
}
```

Or, before real artwork exists, a monogram with a palette colour derived from
the name: `"maps": {"monogram": "M"}`.

Layers draw in order on a 100-unit grid. Kinds: `circle [cx,cy,r]`,
`rect [x,y,w,h]` (+`radius`), `path` (SVG path data), `band [y0,y1]` (strip
clipped to the squircle), `text`. Styling: `fill` (default white), `stroke`,
`width`, `cap`, `opacity`, `rotate` (degrees about the centre), `repeat` n
(n copies 360/n apart, or set `step`). Keep symbols inside roughly 12–88.

Then run `make icons` (or just build). `make icons-check` and
`tests/test_icons.py` fail if a committed SVG is out of date.
