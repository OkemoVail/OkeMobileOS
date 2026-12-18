# okemOS: source-built working system

Date: 2026-12-18
Status: Design approved by the user's instruction to continue on 2026-12-18.
Implementation planning is authorized. Resource and hardware gates remain in force.

## Intent and agreed direction

Build our own complete Linux system, not an Alpine or Arch installation with a
shell added. Reuse established open-source foundations and own the image,
configuration, integration, and build process. Deliver a working VM first,
then adapt the system to Google Pixel 4 (`flame`). The user wants both responsive
interaction and high power efficiency. Animation refinement is deferred.

The first release includes the existing apps, a maintained browser, and a file
manager. Its purpose is to establish a genuinely usable, persistent system and a
repeatable integration baseline before depending on unresolved phone hardware.

After the native OS milestones, the user approved an Android compatibility
milestone: run selected APKs, then investigate Google Play separately without
promising certification or universal compatibility. Arbitrary iOS IPA execution
and the Apple App Store are not release requirements.

## Current state and implications

- `ui/` is a C++/Qt 6/QML host application, not a compositor or secure lockscreen.
  Existing built-in apps share the shell process. Network, brightness, volume,
  and several status controls are demonstrations. Live reload preserves selected
  state only within the running process, not across reboot.
- `vm/run.py` boots a separate x86_64 Alpine live guest to a verified serial login.
  It has no persistent disk or verified graphical shell. Preserve this runner as
  a separate historical smoke target rather than relabeling it as okemOS.
- The compiled SM8150 kernel and minimal initramfs are host-built artifacts, not
  evidence of a phone boot or a working OS. The existing storage-inert kernel
  configuration is unsuitable for a persistent full system without a separately
  reviewed change of scope.
- Existing UI changes are uncommitted user work. Preserve them and do not use
  this project as a reason to rewrite animation or discard changes.
- Prior research documents contain dated snapshots and some superseded stop
  states. Reconcile artifacts and current evidence before relying on them.

## Goals

1. Boot an identifiable okemOS x86_64 image into its own graphical session.
2. Run the session as an unprivileged user and launch/switch real applications.
3. Persist user files, notes, calendar events, alarms, home layout, and settings.
4. Provide real network status/connectivity, audio, time, shutdown, and reboot.
5. Provide authenticated session locking, crash recovery, logs, and a rescue console.
6. Build the kernel, userspace, shell, and selected applications from pinned sources
   with a recorded toolchain and a clean build path.
7. Avoid wasted background work without deliberately degrading foreground response.
8. Preserve a path to a later ARM64 Pixel build with shared userspace interfaces.

## Non-goals and anti-goals

- No new kernel, browser engine, graphics driver, or compositor written from scratch.
- No full conventional desktop environment underneath the mobile shell.
- No arbitrary package store or user-managed package installation in the first release.
- No Android runtime or Google Play dependency in native v1. No iOS runtime or
  promise to execute arbitrary IPAs.
- No perfect external-app card animations, UI redesign, or animation tuning.
- Later visual phase: exiting/closing an app must not add decorative bounce to
  the surrounding apps sheet, deck, or home grid. Exit motion must not propagate
  into the container. Intentional finger-tracking during gestures is distinct
  from prohibited exit-triggered bounce. Do not tune this during native milestones.
- No claims of phone readiness, cellular/camera support, secure app sandboxing, or
  measured phone battery life based on VM results.
- No trading correctness or safety for apparent efficiency: do not disable thermal
  protection, silently lose user data, or kill legitimate background jobs.
- A boot marker, screenshot, or running host window alone is not OS acceptance.

## Approaches

The user selected **Buildroot** after considering:

1. Buildroot: selected source-built root filesystem and images with relatively
   small build/integration machinery. Best fit for a curated first release;
   updates are whole-image oriented rather than a desktop package workflow.
2. Yocto: extensive custom-distribution and package infrastructure, with greater
   initial complexity and maintenance cost. Not needed for the first milestone.
3. Handwritten dependency/toolchain/image build system: full manual control but
   substantial avoidable integration and security maintenance, without an inherent
   power-efficiency advantage.

Buildroot is build machinery, not the product identity. No Alpine or Arch base
is included in the new target image. Existing Alpine work remains separate.

## Proposed architecture (builder calls, subject to approval)

### Source and build ownership

- Use a pinned supported Buildroot release and an okemOS `BR2_EXTERNAL` tree for
  defconfigs, board/image definitions, package recipes, rootfs overlays, and tests.
- Keep sources, downloads, toolchains, and generated images in owned project paths;
  do not modify Buildroot's vendor tree as the normal customization mechanism.
- Build a dedicated target toolchain. Propose glibc for the initial GUI target to
  reduce browser/application compatibility risk; do not copy host Arch binaries.
- Retain source URLs, revisions, checksums, configuration, patches, license output,
  and tool versions. Keep a component inventory for security maintenance.
- A repeatable clean build is required. Bit-identical entire images are a separate
  measured objective, not a claim inferred from pinned sources alone.

### Boot, storage, and updates

- First target: x86_64 QEMU with virtio storage, network, input, and graphics.
  Preserve KVM-first operation and a TCG fallback for bounded smoke tests.
- Use an immutable/read-only system root with explicit writable runtime paths and
  a separate persistent user-data filesystem. Buildroot assembles the image without
  host mounts or manual host device-node creation.
- Use two system slots for image replacement/rollback, plus persistent data. The
  guest's boot state must select and health-check a candidate; preserve a known-good
  slot until the candidate has passed. This is a VM layout, not a Pixel partition plan.
- Only a narrowly scoped privileged update/power helper may perform these operations.
  No general shell-command execution endpoint or passwordless unrestricted sudo.
- First-release update acceptance: apply a locally supplied authenticated image,
  reject invalid/incompatible images, preserve user data, and fall back after a
  deliberately unhealthy candidate. An online update service is out of scope.
- Keep schema migrations compatible with rollback or refuse unsafe transitions;
  system rollback alone cannot undo user-data migrations.
- Rescue access must not depend on a working GUI. No passwordless remote root access.

### Session, graphics, and application management

- Propose systemd for service supervision, D-Bus integration, logind sessions, and
  bounded crash recovery. Enable only needed services; systemd is not a full desktop.
- Use exactly one maintained Wayland compositor, not a desktop shell plus ours.
  Evaluate an embeddable Qt Wayland Compositor implementation against a maintained
  standalone compositor exposing usable window-management interfaces. Choose based
  on Qt compatibility, real application switching, lock security, and idle behavior.
  Do not write a new compositor core or assume a fullscreen kiosk can manage apps.
- Treat compositor selection and Qt/browser build compatibility as an early go/no-go
  gate before assembling the full image. If no candidate satisfies the requirements,
  report the blocker rather than hide external apps behind an unrelated desktop.
- Add an application registry/launcher and a window-management adapter. Use stable
  app IDs, safe argument handling, activation/close state, and truthful lifecycle status.
  Prefer native Wayland apps; include XWayland only if a selected app requires it.
- Built-in app pages remain integrated initially. External applications are separate
  processes; the switcher must list and activate their actual windows. Beautiful
  snapshots and matching transition geometry are not required for this release.
- Keep development host-preview mode separate from system mode. Mock backends cannot
  be mistaken for working system controls or execute privileged host operations.

### Applications and data

- Proposed minimum built-in app acceptance: Notes supports editing and persistent
  saves; Calendar supports persistent event creation/editing/removal; Clock has
  working alarms, timers, and stopwatch; Terminal executes a real shell; Settings
  reflects real services and unavailable capabilities; About identifies the actual
  system build. These are functional requirements, not a UI redesign.
- Build the existing Qt shell against the target Qt version; validate its shaders,
  QML modules, fonts, and API requirements instead of assuming host compatibility.
- Choose a maintained source-buildable browser and file manager after checking
  Buildroot package availability, security maintenance, memory cost, Wayland support,
  and licenses. A WebKit-based browser is a candidate, not a committed dependency.
  Do not substitute a static web viewer for a usable browser.
- Browser acceptance: HTTPS with valid certificate checking, navigation, text input,
  downloads, and reopening profile data. File manager acceptance: navigate user
  folders, create/rename/delete test files, and open files in registered applications.
- Add a persistence module with atomic writes, schema versions, bounded recovery
  from malformed data, and explicit save/error state. Store user data in standard
  per-user paths, not inside the immutable root or QML source files.
- Persist alarm definitions and compute timers from deadlines, not perpetual UI ticks.
  Timers must remain correct when the shell is hidden or restarted; notifications
  should not require the Clock page to be open. Screen-off alarm wake on Pixel is a
  later hardware requirement, not a VM claim.
- Existing Weather demo data must remain clearly labeled. A live weather provider,
  online calendar sync, and cloud accounts are out of scope.

### Real system services and security

- Use typed, event-driven adapters for network management, audio, system time,
  notifications, power actions, and capabilities. Propose NetworkManager and
  PipeWire with session policy; validate availability in the selected Buildroot release.
- The VM's virtual Ethernet must work and show real state. A Wi-Fi page may be
  unavailable without a Wi-Fi device; it must not display a fabricated SSID.
- Battery, backlight, Bluetooth, and suspend controls must expose unavailable status
  when the virtual machine cannot supply meaningful hardware functionality.
- Session locking must be enforced by the compositor/session mechanism and use
  established authentication (propose PAM). The current QML lock page is presentation
  only and must never be advertised as a security boundary.
- Configure credentials locally, avoid credentials in source/logs, disable remote
  login by default, and keep the browser sandbox enabled where supported.
- Shell crashes must not require reboot or erase data. Bound automatic restart loops
  and leave rescue access available. Do not promise independent crash isolation for
  built-in pages while they share one process.

## Responsiveness and power policy

Optimize wasted work before imposing performance limits:

- Foreground input/rendering remains prioritized; no intentional interaction delays.
- Stationary UI should not continuously submit frames. Hidden views stop rendering
  and visual timers; status updates use subscriptions rather than frequent polling.
- Audio/downloads/explicit jobs may continue. Do not blanket-freeze processes or stop
  a browser mid-download merely because it loses focus.
- Start only required services. Use hardware graphics where verified, with an explicit
  software fallback for diagnostic use, not an efficiency success claim.
- Measure a fixed idle-home, app-interaction, browser, and background-task workload.
  Record host/guest CPU conditions, CPU use, wakeups, frame activity, input-to-frame
  latency, memory, and rendering backend. Separate KVM and TCG evidence.
- Initial VM gate: a settled home screen with no active clock animation should cease
  continuous rendering, idle work should be attributable, and sustained-input tests
  must show no hangs. Establish numeric latency/CPU budgets from the first measured
  baseline and document them before declaring performance acceptance; do not invent
  battery or latency results now.
- Pixel acceptance later requires measured screen-on and screen-off drain, successful
  repeated suspend/resume, and safe thermal/charging behavior. Compare matched
  workloads rather than claiming that minimal disk size implies efficiency.

## Delivery sequence and acceptance

1. **Compatibility gate:** pin Buildroot, verify host prerequisites/resource needs,
   target Qt, compositor/window management, browser, and file manager. Report any
   package/API gaps before a full build. No large downloads until budget approval.
2. **Bootable custom VM:** boot our kernel/rootfs, confirm identity, unprivileged
   session/rescue access, persistent test data, clean poweroff, and reboot.
3. **Graphical integration:** launch our shell automatically, use virtual input,
   launch and switch browser/file-manager windows, and retain crash diagnostics.
4. **Functional release:** verify saved app state after reboot, network/HTTPS/download,
   file operations, audio playback/volume, timers/notifications, authenticated lock,
   shell crash recovery, and unavailable-capability states.
5. **Image maintenance and efficiency:** verify update rejection, healthy update,
   failed-candidate rollback/data preservation, clean-build reproduction, and the
   measured responsiveness/idle-work gates. Complete these before calling v1 working.
6. **Pixel phase:** refresh source and recovery evidence; review the exact boot
   strategy; propose a separately approved attended temporary test; then validate
   console, display/touch, graphics, storage, network, audio, thermal/charging, and
   suspend incrementally. Persistent installation requires its own approved layout.
7. **Android compatibility, after the native milestones:** evaluate Waydroid or an
   equivalent maintained Android container against the actual kernel and graphics
   stack. Select and document legally obtained test APKs, verify launch/input,
   audio/network/storage integration, and measure idle/background consumption.
   The runtime must be optional and stoppable; native okemOS must work without it.
   An Android image is an explicit compatibility subsystem, not the base OS.
   Google Play is a separate feasibility/licensing investigation covering Google
   services, certification, Play Integrity, and app-specific limits. No promise of
   banking, DRM, game, or universal Play compatibility. Do not bypass signing, DRM,
   or certification checks. Do not redistribute proprietary components without rights.

Automated acceptance should use guest-observed results and bounded process cleanup,
not screenshots alone. Test negative paths (disk full/corrupt state, missing service,
app exit, failed authentication, invalid update) as well as normal paths. A release
report distinguishes implemented, tested, unavailable, and deferred capabilities.

## Safety, resources, and authorization

- Design approval is not permission to flash, erase, repartition, change phone slots,
  install host packages, use sudo, mount host filesystems, or access physical drives.
- All VM writes go to explicitly owned file-backed images. No physical block-device
  passthrough, whole-workspace shares, public listeners, bridges, or external drives.
  Network access is user-mode NAT; source and browser network requests are expected.
- The Passport remains completely out of scope. Do not enumerate or access it for
  this work; all existing protections remain in force.
- A source-built GUI/browser is substantially larger than the previous VM. Before
  downloads/builds, measure available workspace space and host memory/CPU through
  safe local checks, then request approval for an explicit download, disk, concurrency,
  and build-time budget. Do not inherit the old 4 GiB/12 GiB limits silently.
- Keep caches and interrupted builds restartable; refuse ambiguous output ownership.
- No commit, push, dependency installation, or implementation is authorized by writing
  this draft. Preserve all unrelated changes.

## Left to the builder

Within these requirements, select exact supported component revisions, compositor,
browser, file manager, bootloader, image-signing/update mechanism, disk sizes,
rootfs/runtime-path details, service policies, and internal module boundaries.
Document choices and compatibility evidence. Return to the user if a choice changes
the agreed application set, security/persistence guarantees, safety scope, budgets,
or the VM-first then Pixel sequence.

## Approved firmware policy

The user approved allowing legally usable proprietary device firmware when
necessary for Pixel hardware, while keeping our OS and applications source-built.
Proprietary Android userspace libraries are not implicitly approved and would
require a separate decision.
The optional Android runtime's proprietary Google services likewise require a
separate licensing/feasibility decision. This draft does not establish permission
to redistribute proprietary components or perform hardware operations. Acquisition
must respect licensing, terms, and the separately approved resource budget.
