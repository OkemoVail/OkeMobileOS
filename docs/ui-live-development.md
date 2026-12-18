# Live UI development

Run from the repository root:

```sh
./ui/build/okem-ui --page home --live
```

`--live` loads `ui/qml/Main.qml` from disk and watches QML/JavaScript files and
directories. Saves are debounced for 180 ms; the QML tree is replaced without
restarting the process. Use `--qml-dir /absolute/path` for another source tree.

Reload preserves window position/size, current page, notes, calendar events,
Home arrangement, and recent-app order. It does not preserve active gestures,
animations, timer/stopwatch state, terminal sessions, or preview snapshots.
Invalid QML retains the old window and logs the error; saving a correction
retries. C++ and bundled-resource changes still require a rebuild and restart.
Normal launches continue to use the bundled, compiled QML.
