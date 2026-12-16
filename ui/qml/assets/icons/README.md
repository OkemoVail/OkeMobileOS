# Icons

## Glyphs (`ui/qml/SignalIcon.qml`)

Path data is copied from the Adwaita icon theme's symbolic icons
(`/usr/share/icons/Adwaita/symbolic/`, adwaita-icon-theme, GNOME Project),
dual-licensed **CC BY-SA 3.0** or **LGPL-3.0**. Only the fixed fill colour is
replaced with the shell's ink colour at runtime. Regenerate from the installed
theme rather than hand-editing paths.

## App icons

App icons are drawn in QML (`AppIcon` in `Shell.qml`): a superellipse
("squircle") tile drawn with Qt Quick Shapes, a two-stop colour gradient and a white Adwaita glyph, defined per app in
`Shell.appIcons`. No bitmap or third-party app artwork is bundled.
