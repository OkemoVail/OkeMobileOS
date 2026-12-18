# Native Session and Apps Implementation Plan

> **For agentic workers:** Use executing-plans inline and test-driven-development. No agents or commits. User explicitly requested continued probes/builds within the approved design.

**Goal:** Close runtime reboot evidence, enable target PAM, establish a private graphics-capable emulator, and probe the current immutable Qt UI before expensive application builds.

**Architecture:** Preserve accepted console images before regeneration. Build target PAM and private host-QEMU using the existing bounded Buildroot wrapper; install only under owned Buildroot host/target directories. Probe Sway/wlroots plus software Mesa and Qt Wayland as a maintained multiwindow candidate; authenticated compositor-owned locking is a separate acceptance gate, not the UI's prototype lockscreen.

**Tech Stack:** Buildroot 2026.11, Linux 6.18.7, Linux-PAM 1.7.2, QEMU recipe, candidate Sway 1.12/wlroots, Qt 6.11.3.

**Spec:** `docs/superpowers/specs/2026-12-18-working-os-design.md` and latest user request.

## Constraints

- Only this worktree is writable. Original UI/QEMU inputs explicitly authorized read-only; no broad checkout copying, backup/build/screenshot inclusion, UI edits or parent bounce work.
- 5 GiB cumulative transfers, 40 GiB apparent sources/build/artifacts, 4 jobs, 7200 seconds/build; retain 6 GiB available RAM and 20 GiB free workspace. No host installs/devices/mounts/Passport/network ports/shares/agents/commits.
- Target PAM is permitted; host PAM changes are not. Keep no SSH, autologin or unrestricted sudo.
- Initial kernel/rootfs remain preserved. Preserve accepted console image and logs before replacing active images; evidence manifests cannot point at mutable replacements.
- No browser-engine build until dependency/source/workspace estimate is recorded. Budget monitoring is sampled, not hard isolation.

## Review Focus

1. A reboot marker alone is insufficient: require distinct boot IDs, second authenticated user/rescue cycle, nonce readback and clean final poweroff.
2. UI snapshot must reject symlinks/nonregular inputs and exclude unrelated artifacts; hash source before and after copying, publish exclusively, remove write permission.
3. PAM library presence is not login/lock acceptance: verify rebuilt systemd feature flag, actual guest authentication and rejected bad credentials.
4. QEMU help advertising GTK/SDL is not runtime capability: inspect available displays/devices/dependencies. No host GPU/device access to bypass this.
5. Browser/file manager must be practical: Cog is chromeless; PCManFM requires XWayland. No placeholder or example browser counted as a usable app.

### Task 1 — Reboot and rescue reconciliation
- [x] Add failing reboot state-machine test; implement two cycles and changed boot-ID requirement.
- [x] Extend fixed CLI with `--reboot`, remove `-no-reboot` only for this acceptance mode.
- [x] Run focused suite and actual `--acceptance --readback --reboot --seconds 180`; require two boot IDs, accepted=true, host_terminated=false, returncode=0.
- [x] Update manifests/boot plan with actual evidence and preserve accepted console images.

### Task 2 — Immutable current UI input
**Files:** `scripts/okemos_build/ui_input.py`, `tests/test_okemos_ui_input.py`, `manifests/okemos-ui-input.json`.
**Interface:** `stage_ui(source: Path, destination: Path) -> list[dict]` copies only `ui/{CMakeLists.txt,main.cpp,shellprocess.h,shellprocess.cpp}`, regular source/resource files under `ui/qml`, and `scripts/generate-icons.py`.
- [x] RED: assert only allowlisted paths included, destination exclusive, symlink sentinel unchanged, files read-only, hashes match current source.
- [x] Implement no-follow reads/exclusive writes, 64 MiB total cap, stable source checks and manifest.
- [x] GREEN then stage actual current original UI; inspect QML imports, CMake version, icon generator and licenses from this snapshot, not committed HEAD.

### Task 3 — Target PAM and private emulator
**Files:** `configs/buildroot/configs/okemos_x86_64_defconfig`, `tests/test_okemos_build.py`.
- [x] RED: real Kconfig must retain `BR2_PACKAGE_LINUX_PAM=y`, host QEMU system mode, existing glibc/systemd, root locked.
- [x] Enable these options, configure and record estimated small-stage resource envelope: up to 512 MiB transfers and 6 GiB additional workspace, existing wrapper enforces global limits.
- [ ] Run bounded build; package rebuild dependencies may require systemd reconfiguration. Do not delete unknown work/stamps or claim PAM enabled from Kconfig alone.
- [ ] Inspect actual systemd version output and QEMU display/device capabilities using owned absolute paths. Hash binaries/source inputs; rerun authenticated guest probes as feasible.
- [x] First PAM/QEMU stage build exit0; actual `console-vcehftcj` reports +PAM and passes two authenticated boots/poweroff. New QEMU none/curses display but virtio-gpu exists; `gpu-enumeration-q_v2wq2o` guest initialized DRM scanout and powered off. Not secure lock/PAM-login acceptance.

### Task 4 — Graphics/UI dependency assessment before large builds
- [x] Resolve a separate probe config without changing accepted console config: Mesa softpipe (no LLVM), EGL/GLES/GBM, Sway/wlroots, Qt Quick/Controls/ShaderTools/SVG/Wayland.
- [ ] Obtain actual Buildroot dependency list and source metadata; record exact unresolved options, missing source sizes, and available global budget. No giant browser engine implicitly enabled.
- [ ] If private QEMU has usable emulated display, plan a guest-only DRM or headless compositor test; no host GPU. Screenshots may use owned file/UNIX socket QMP only after fixed safe runner tests.
- [ ] Browser candidate: QtWebEngine has chrome only if implemented; WebKitGTK MiniBrowser is an example. Investigate maintained frontend availability before selection. File candidate: native Qt file manager or GTK Wayland alternative; XWayland/PCManFM only with explicit added dependencies.
- [ ] Build only assessed stages that fit limits. Otherwise record exact evidence and ask for the specific budget or architectural choice; no invented exact build-size guarantee.
- [x] Assessed smaller graphics core (no Qt/browser/LLVM),139 dependency nodes/167458935 known uncached source bytes9 unknown lengths; configure retained Sway/Mesa/logind/Bash. Bounded build launched, result pending.

### Task 5 — Stage verification and ledger
- [ ] Run focused/full suites, retain named baseline missing ARM/initramfs errors.
- [ ] Rehash preserved artifacts, record real guest outcomes separately from compile/static inspection, update legal-info warnings and resources.
- [ ] Continue to secure lock, real external apps/services and update/recovery gates; no whole-OS completion from these stages.

## Self-review

### Next diagnostic — authenticated guest virtual terminal

The rebuilt PAM login registers UID1000 on ttyS0 with runtime /run/user/1000,
but that serial session correctly has no graphics seat. Do not bypass logind.
Add tested ASCII QMP key encoding and a fixed private UNIX QMP client. During
authenticated serial rescue, start guest getty@tty1; inspect guest /dev/vcs1 via
serial to confirm login/password/shell boundaries before typing credentials using
QMP. Root remains prohibited on tty1. Run the diagnostic script as okemo on tty1,
capture UID/session/seat and actual Sway log to owned data, then read it through
serial rescue and guest-poweroff. No host keyboard/device/framebuffer access,
network port, display window or permission grants. Only declare compositor
startup when logind seat0/UID1000 and real compositor output are all observed.
Screenshots and multiwindow/secure lock acceptance remain later gates.

### Verified VT rendering and next integration stages

- [x] Fixed ASCII QMP keys and owned UNIX client; authenticate okemo on tty1,
  observe UID1000/seat0. Script staging split below serial canonical line limit.
- [x] Actual Sway Pixman scanout: `sway-vt-fba0r07g`, accepted=true,1280x800
  QMP PPM with >900000 pixels of configured204060 RGB and clean guest poweroff.
  Softpipe GLES2 crashes in libgallium pipe_get_tile_rgba; not repaired.
- [x] Qt dependency assessment and fixed configure-qt action, no browser/Foot.
  Host/target duplicate archives not counted twice;12GiB additional apparent
  build estimate fits21.6GB remaining, not proven upper bound. Bounded build
  launched; preserve rendering image via existing PAM-image manifest.
- [x] On Qt build completion, hash/preserve new images. Build unchanged UI from
  a separate writable copy of the verified immutable snapshot, using owned Qt
  cross toolchain. Do not restage parent-changing original UI. Disable tests in
  target package; generator may write ONLY the owned build-source copy.
- [x] Run two actual Qt Wayland client windows under UID1000 Sway Pixman with
  QT_QUICK_BACKEND=software; inspect sway tree, rendered scanout and process exits.
  MultiEffect/ShaderEffect may not be supported by software scene graph: report
  real limitations rather than edit parent UI or claim full rendering parity.
- [x] Verified swaylock1.8.6 HTTPS release digest; explicit PAM external recipe
  and policy added/tests green. Source signature trust remains unestablished.
- [ ] After active Qt build, enable lock recipe in fixed config and build within
  assessed128MiB additional envelope. Test actual lock confirmation/wrong password
  rejection/right password unlock/locker crash fail-closed using QMP. Never call
  prototype UI lock page secure. Keep no setuid shadow fallback.

Sway is a probe candidate, not a committed UI architecture. Qt compositor requires custom focus/lock enforcement; Weston requires a shell adapter. Both are higher custom security work than investigating maintained Sway first. Existing UI is unchanged and explicitly not a compositor. No architecture approval is inferred beyond candidate compatibility probes requested by the user.

### Runtime reconciliation

Qt packages compiled after explicit PCRE2-16 reconfigure.192MiB root packing
failed with212850242byte target payload; assessed320MiB root plus small UI/lock
stage compiled successfully. Preserved `manifests/okemos-apps-build.json`.
Actual `qt-apps-l0z2yrai` passed UID1000/seat0/two mapped Qt windows/zero process
exits/readback/rescue/poweroff without host termination. QMP1280x800 pixels have
22064 distinct colors; PNG visually shows Notes and Home side by side.
Earlier `_yn_9g6h` has successful tree/process evidence but background-only
screenshot: do not use it as rendered-app acceptance. Capture now waits for
the ready marker and acceptance rejects background-only pixels.

Secure lock remains **blocked**, not accepted: actual `lock-vt-uvc7d7z5`
confirmed ext-session-lock readiness but both passwords returned authentication
information unavailable. Target unix_chkpwd0755 supports missing PAM helper
privilege hypothesis; guest stat applet missing, not independently guest-verified.
No chmod/setuid/shadow permission changes. Forced crash produced Sway's
abandoned-lock log but screenshot stayed on102030 last frame, not expectedred;
fail-closed visual/input acceptance remains unproved. Clean guest poweroff passed.
First diagnostic timed out and required owned-QEMU termination; retained as failed.

Remaining1.884GB apparent budget after legal-info is too narrow for any unassessed
browser/large app build. Legal-info exits0 but warns missing Linux license hashes,
Buildroot bundle source and unknown UI license files.101/101 focused203/201 full,
same2 baseline errors. Continue only after explicit security decision for PAM
helper privilege (not root locker/world-readable shadow) and measured app/recovery
scope; do not silently expand limits or erase retained evidence.
