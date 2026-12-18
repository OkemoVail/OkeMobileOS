# Native component gate — source review, not acceptance

Reviewed 2026-12-18 against staged Buildroot 2026.11. No component below
has passed a graphical guest probe. `os-compatibility.json` remains blocked.

## Concrete package findings

| Candidate | Pinned recipe | Finding |
| --- | --- | --- |
| Qt | Qt 6.11.3 (`package/qt6/qt6.mk`) | Shell requires Qt >=6.5, Quick and QuickControls2; recipe version meets declared minimum only. Target QML/shaders remain untested. |
| Qt Wayland Compositor | Qt 6.11.3, `qt6wayland` | Buildroot explicitly enables compositor through `BR2_PACKAGE_QT6WAYLAND_COMPOSITOR`. Needs OpenGL backend and libxkbcommon; GPLv3/commercial compositor licensing differs from LGPL client plugin. |
| Weston | 16.0.0 (`package/weston/weston.mk`) | libweston supports a custom window manager without a conventional DE. Requires an actual shell/window adapter; bundled kiosk is not acceptance. ABI is version-specific. |
| Cog/WPE | WPE WebKit 2.50.5 | Cog is explicitly a single-window launcher **without browser chrome**. Cannot select unmodified Cog as the required usable browser. HTTPS/download/profile/navigation need a real frontend. |
| WebKitGTK | 2.52.4 | Maintained engine recipe supports GTK3/4 Wayland, HTTPS/CA certificates and explicit bubblewrap/xdg-dbus-proxy sandbox. MiniBrowser is an example, not yet an accepted first-release browser. |
| PCManFM | Existing GTK recipe | Explicit X.org/GTK3-X11 requirements; would require XWayland. Not a native-Wayland selection. Evaluate alternatives or record the additional stack before implementation. |

## Compositor comparison

Qt Wayland Compositor provides xdg-shell surface/toplevel APIs and integrates
client content with QML. It is suitable for exploring Qt-native management,
but presentation alone does not enforce locking. A compositor-owned input,
focus and visibility policy plus established authentication must fail closed,
including shell/client crashes. No QML lockscreen should be counted as secure.

Weston/libweston provides the compositor core, input/output management and
shell support independently from the Qt frontend. An okemOS shell plugin and
private, credential-checked control protocol would need to identify real
toplevels, activate them and enforce locking. Bundled desktop/kiosk presentation
does not establish that interface. Version-specific API probe is still required.

No selection is committed yet: external-window activation and fail-closed
authenticated lock are go/no-go requirements, not assumptions. Neither candidate
is being advertised as a verified secure compositor integration.

## Upstream reference context

- <https://doc.qt.io/qt-6/qtwaylandcompositor-index.html>
- <https://doc.qt.io/qt-6/qwaylandcompositor.html>
- <https://wayland.pages.freedesktop.org/weston/toc/libweston.html>

Live documentation returned Qt 6.12 and Weston 16.0.93; treat this as conceptual
API discovery only. Exact target compatibility must be checked against the
pinned 6.11.3/16.0.0 source headers, not inferred from newer documentation.

## Session-stage assessment (2026-12-18)

Console build/login/storage/poweroff and actual in-guest reboot now have evidence.
Reboot run `build/okemos-vm/console-hyuyddzo/result.json` records two distinct boot
IDs and authenticated UID1000/root serial sessions on both boots, same nonce,
guest poweroff and QEMU exit0 without host termination. Root serial access with
no GUI is demonstrated; emergency.target recovery, disk failure recovery and
update rollback are NOT demonstrated by that check.

The retained signed original QEMU common/system-x86/firmware archives contain no
display modules. Verified runtime device help lacks virtio-gpu/virtio-vga;
generic help mentions GTK/SDL but this is not runtime availability. A private
Buildroot host-QEMU11.0.0 build is now in progress, separate from original11.1.4.
No host installation/device access. Target Linux-PAM1.7.2 and explicit systemd
reconfiguration are in the same bounded small-stage build; +PAM is not yet
verified in guest.

Current UI inputs were read from original working files, not git HEAD:38 files,
1102191 bytes, narrow immutable snapshot at
`artifacts/okemos-ui-input/snapshot`, manifest `manifests/okemos-ui-input.json`.
Build/screenshot/backup/test artifacts were excluded. Original files unchanged.
Actual CMake requires C++17/Qt>=6.5 Quick/QuickControls2 and icon generation via
Python. QML additionally imports Shapes, Layouts and Effects with MultiEffect;
font/wallpaper assets and license files are retained. `shellprocess.cpp` invokes
`/bin/bash`, which the current minimal BusyBox guest does not provide: target
Bash must be included for terminal integration. main.cpp explicitly calls this
a prototype, not a compositor or secure lockscreen.

Candidate Sway1.12/wlroots0.20.2 with Mesa26.2.8 softpipe and Qt6.11.3 Wayland
resolves all requested fragment options in a separate configuration-only owned
output.154 package nodes (includes host/virtual/toolchain nodes, NOT154 newly
downloaded packages); exact dependency data:
`build/okemos-session-config/dependencies.json`. No LLVM requested. The stock
wlroots recipe enables DRM/libinput and GLES2 only, not headless/pixman; a
headless test would require a deliberate tested recipe override. Swaylock is
not packaged in this Buildroot: upstream supports ext-session-lock-v1 and PAM,
but a verified release recipe, PAM policy and failure-closed guest lock tests
are still required. Sway is a compatibility candidate, not a final selection.

HEAD probes of major source archives total310324734 bytes with known lengths;
wlroots length absent. This is NOT all dependency downloads, nor an expanded
build-size estimate. Snapshot during small-stage build:13513128907 apparent
bytes,29436544053 bytes global workspace allowance remaining,4949782610 bytes
transfer allowance remaining. Exact metadata and limitations:
`manifests/okemos-session-assessment.json`. Large Qt/graphics/browser builds are
not started on this estimate alone. Current bounded build monitors the global
reserves; no budget increase inferred.

No Qt6WebEngine, Falkon, Epiphany or native Qt file-manager recipe was found in
this staged tree. WebKitGTK/WPE engines are available; a maintained browser
frontend needs a verified external recipe or a scoped frontend implementation.
Do not call chromeless Cog or example MiniBrowser a finished browser. PCManFM's
recipe explicitly selects GTK3-X11 and requires X.org/OpenGL; a Wayland-native
alternative or assessed XWayland stack remains an architectural decision.

Concrete staged plan: `docs/superpowers/plans/2026-12-18-working-os-session-apps.md`.
