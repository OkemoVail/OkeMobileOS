# Working OS foundation

## Current status

Implementation is isolated in the OpenCode-managed `working-os-foundation`
worktree. The original checkout's UI changes and generated artifacts are untouched.
No commits, agent-performed host package installations or hardware operations
have been performed. The user installed the approved three missing tools and
their executables were verified. The source archive is verified, real Kconfig
configuration has run, and the minimal console target build and legal-info actions
both exited zero. Kernel/rootfs artifacts have been identified and hashed. Guest
boot to a serial login has now been observed under verified private QEMU/TCG.
An authenticated development console image also passed non-root login, serial
rescue, data across poweroff/new boot, and clean guest poweroff. This is not full
OS/graphical acceptance.

## Implemented checks

- Owned build directories refuse unmarked existing paths, owner mismatch,
  symlink traversal, and paths outside the explicit source/build/artifact allowlist.
- Resource preflight validates the approved ceilings/reserves. The build wrapper
  checks memory/free disk during execution and samples regular-file apparent
  workspace usage with a 256 MiB stop margin. These checks are monitoring, not
  hard memory/filesystem reservations; fast writes can outrun a sample.
- A serialized HTTPS wget-backend replacement records aggregate received bytes,
  including failed transfers, before payload writes and refuses HTTP downgrades.
  New invocations fail closed for unsupported Git/SVN/CVS/BZR/HG/CURL/SCP/SFTP
  acquisition backends; the completed console build predates that wrapper change.
  Four-job configuration is explicit, not a universal
  scheduler cap on every upstream build tool.
- Source helpers check SHA-256 and an expected GPG signer, verify clearsigned
  release statements, bound downloads, publish only after verification, and reject
  unsafe archive members before extraction. Source links retain their exact targets.
  Payload writes use anchored directory descriptors; links are created last in a
  private staging tree, then published atomically without replacing an existing tree.
- `python3 scripts/prepare-buildroot.py` reports provenance without downloading
  or creating directories. It exits nonzero while provenance is unverified.
  Explicit `--extract --budget configs/buildroot/foundation-budget.json`
  reverifies existing signed archive inputs and reuses the published tree.
  New acquisition orchestration (`--download`) remains blocked.

## Source selection gate

The official download page inspected on 2026-12-18 lists 2026.11 as stable
(supported until March 2027) and 2025.02.21 as LTS (supported until March 2028).
The 2026.11 package recipe specifies Qt 6.11.3, meeting the shell's declared
Qt 6.5 minimum, but that is source review only, not target-build compatibility.

The attempted adjacent `.tar.xz.sha256` URL returned 404. The actual `.sign`
file is a clearsigned checksum statement, not a detached signature over the tarball.
`gpgv` verified it with the release key retrieved from the official HTTPS endpoint
`https://buildroot.org/~jacmet/pubkey.gpg`; the fingerprint is
`AB07D806D2CE741FB886EE50B025BA8B59C36319`. This trust basis is the official HTTPS
site, not independent out-of-band corroboration. The downloaded archive matches
its signed SHA-256 `55ca95e9c864403ebd87e346110a68d8c079644e9922cd886872674e4797d616`.

After independent safety review, extraction now accepts confined internal links,
dangling links only in reviewed skeleton namespaces, and the single inventoried
absolute target link `/etc/init.d/sysv-rcs`. It refuses payloads beneath links,
file-as-parent conflicts, and source mutation. The source tree was successfully
published at `sources/buildroot-2026.11/tree`. Publication is atomic visibility,
not a crash-durability claim or a build sandbox. Later tools must not follow target
skeleton links into host paths. The CLI now reverifies/reuses existing source
inputs; new-acquisition orchestration remains unfinished. Its statement/keyring
evidence currently lives in `/tmp/opencode`, a retention/reproducibility limitation.

## Build and compatibility gate

The external tree and initial console defconfig are in `configs/buildroot/`.
The wrapper supports configure/build/legal-info and explicit dry runs. Real
Kconfig testing caught a missing custom-header-series setting which silently
dropped glibc/systemd. The corrected resolved config retains glibc, C++, systemd,
Linux 6.18.7, headers >=6.18 and four jobs. Evidence:
`build/okemos-x86_64/.config` and `build/okemos-x86_64/configure.log`.
Kernel/systemd runtime requirements still need guest validation.

The first background build hit the harness's 120-second timeout. Its exact owned
make process group was identified and terminated. A subsequent build uses the
authorized two-hour timeout. New tests cover SIGTERM handling, post-leader
descendant cleanup, stale-artifact rejection, log symlink rejection and
same-output concurrent-build rejection. No hostile-build sandbox or race-free
guarantee is claimed.

Host prerequisite discovery found `rsync`, `wget`, and `bc` missing from PATH.
The user subsequently authorized installing only these three prerequisites.
On 2026-12-18, after confirming the host is Arch Linux, the exact attempt
`sudo -n pacman -S --needed --noconfirm rsync wget bc` exited 1 with
`sudo: a password is required`. No packages were installed and no target build
was started; execution stopped without working around authentication.
The user then reported installation; the child verified all three tools under
`/usr/bin` and an empty missing-prerequisite list. Pre-build resources:
702854295552 bytes workspace free, 14372380672 bytes available RAM, 24 logical
CPUs. No additional host installation is authorized or attempted.

The source release provides Qt 6.11.3, Qt Wayland Compositor facilities, Weston
16.0.0, WPE WebKit 2.50.5 and WebKitGTK 2.52.4. These are candidates, not validated
selections. `docs/os-component-review.md` records why unmodified Cog (no browser
chrome) is insufficient and PCManFM needs XWayland. Lock/window integration
remains an actual go/no-go gate, not satisfied by a fullscreen Qt application.
`manifests/os-compatibility.json` intentionally marks every runtime check not-run.
The validator prevents host screenshots or absent evidence from claiming guest
acceptance. No shell package recipe or boot-storage execution plan is created
before target dependencies and app/window/lock integration are validated.

Task 2 remains partial (new acquisition CLI incomplete; stronger independent key trust
requirement unresolved). Task 3 now has actual console build/legal-info evidence;
Task 4 lacks target graphical probes. Full foundation completion and the next
boot/storage execution plan remain blocked.

### Console artifacts and VM blocker

The console build completed in about 24 minutes, within the authorized timeout.
`manifests/okemos-console-build.json` records exact artifact sizes/hashes and
evidence paths. Outputs are `build/okemos-x86_64/images/bzImage` (Linux x86
6.18.7, 6,718,464 bytes) and `rootfs.ext2` (62,914,560 bytes). Read-only `debugfs`
inspection confirms the image's `/usr/lib/os-release` reports Buildroot 2026.11
and `/sbin/init` links to systemd. Reading `/etc/os-release` directly with
`debugfs cat` produced a short-read error because it is a fast symlink; reading
the actual target succeeded. No mount, repair, or image modification was used.
This is static inspection, not a filesystem-integrity or runtime acceptance test.

Legal-info completed with 14 target and 48 host package rows. Its README flags
Buildroot source packaging as missing; the original archive is retained separately.
The log also warns about missing kernel license-file hashes. Release compliance
is not established. The shared `build-result.json` now records legal-info, not
the earlier build action; the manifest explicitly records that evidence limitation.

After legal-info: 12,615,434,377 apparent workspace bytes, 406,444,177 tracked
transfer bytes, 696,960,176,128 workspace bytes free and 14,415,831,040 memory
bytes available. These are snapshots, not hard reservations.

The initial PATH/worktree-only QEMU check was insufficient. The user explicitly
authorized read-only inspection/use of original project `vm/` tools, which resolved
this blocker without installations. Original files have not been modified.
The existing Alpine runner has not been changed or used as native OS evidence.
The initial target remains preserved with root login disabled under
`artifacts/okemos-console-initial/`; its exact paths/hashes are in the console
manifest. The subsequent console image has a locally generated authenticated
serial-only rescue root password and UID1000 account. Neither image is a final
release or a verified secure graphical session.

### Private QEMU and authenticated console verification

Plan written before runner implementation:
`docs/superpowers/plans/2026-12-18-working-os-boot-storage.md`.
The private QEMU executable is invoked by absolute path from original project
`vm/prefix/usr/bin/qemu-system-x86_64`, with private firmware and an explicit
`LD_LIBRARY_PATH` (the original shell wrapper supplies this). All17 retained
package archive hashes/signatures were rechecked; selected private executable,
firmware and linked libraries matched payloads from those archives. Normal host
libraries remain dependencies, so this is not hermetic. Evidence:
`build/okemos-x86_64/private-qemu-verification.json`. Only display backend `none`
is available; no graphical probe is implied.

`python3 scripts/run-okemos-vm.py --seconds 180` reached Linux6.18.7, systemd262.2
multi-user target and `okemos login:` using TCG, 1GiB RAM/two CPUs, no networking,
host devices/shares/ports, and an exclusive owned rootfs copy. Initial images were
rehashed unchanged. These observation runs were host-terminated, not guest shutdown.

The incremental console rebuild added a separate owned64MiB ext2 data disk,
UID1000 `okemo` home under `/data`, and serial-only root rescue authentication.
Credentials live only in `build/okemos-vm/credentials.json` (mode0600), never in
versioned configuration or serial logs. No SSH or unrestricted sudo is added.
`scripts/okemos-console-accounts.py` applies hashes in owned fakeroot staging;
the default root-login defconfig remains disabled. Image evidence:
`manifests/okemos-console-accounts.json`.

Actual commands:
- `python3 scripts/run-okemos-vm.py --acceptance --seconds 180`: authenticated
  UID1000, wrote nonce, verified root mounted ro, authenticated rescue/PID1,
  guest powered off/QEMU exit0 without host termination. Log directory
  `build/okemos-vm/console-fb_uy013/`.
- `python3 scripts/run-okemos-vm.py --acceptance --readback --seconds 180`:
  same nonce read in a fresh guest, same authentication/poweroff checks passed.
  Latest log directory `build/okemos-vm/console-sscudc_a/`.
- Wrong password rejected in actual guest: `wrong-password-r2qw9oyt/`.
- Missing data disk did not pass: `missing-data-avkrt6z0/`, timed out with failed
  login acceptance. All directories are under `build/okemos-vm/`.

Persistence was first verified across poweroff and a new VM boot. A later actual
`--acceptance --readback --reboot` run now also passed in-guest reboot:
`build/okemos-vm/console-hyuyddzo/result.json` records two distinct boot IDs,
authenticated non-root/rescue sessions on both boots, nonce readback and a clean
final poweroff without host termination. Serial root access is not yet
emergency.target or rollback recovery acceptance.
Guest reports systemd `-PAM`; secure PAM-backed session locking is still unmet.
Read-only system root plus ephemeral runtime paths is not app sandboxing.
An advisory lock rejects overlapping runner instances; pathname/hash checks are
not a hostile concurrent-mutation sandbox. Generated password scan found no
plaintext credentials in serial logs. Full suite169 tests:167 pass and the same
two generated-artifact errors; log `guest-probe-suite.log` in the foundation ledger
directory. Latest resource snapshot:13085394588 apparent bytes,406444177 tracked
transfers,696834605056 workspace free,14366199808 available RAM. Limits preserved.
Legal-info reran successfully; original source-packaging/kernel license-hash
warnings still apply, not release compliance.

### Next native stage in progress

Concrete plan: `docs/superpowers/plans/2026-12-18-working-os-session-apps.md`.
Accepted console images now live under `artifacts/okemos-console-accepted/` and
their manifest hashes were rechecked before active Buildroot regeneration.
Current original UI working files were narrowly snapshotted read-only,38 inputs
1102191bytes; `manifests/okemos-ui-input.json` records hashes. No original/UI edits.
Target PAM and private source-built host QEMU are being built with explicit
systemd reconfiguration under the bounded wrapper. +PAM and new display/device
availability remain unverified until build/runtime probes finish.

Separate Sway/wlroots/Mesa-softpipe/Qt-Wayland configuration probe retained all
requested options. Detailed dependencies, source HEAD sizes and limitations are
in `manifests/okemos-session-assessment.json` and `docs/os-component-review.md`.
No large Qt/graphics/browser build started. No budget increase requested or
silently assumed. Full suite174 tests172 pass with the same two baseline errors
in `session-full-suite.log`; latest stage build completion is still pending.

### PAM/private emulator runtime milestone

The first bounded session rebuild completed exit0 at06:26:58Z in249seconds.
Systemd Meson found Linux-PAM1.7.2 and enabled it. The new actual guest run
`build/okemos-vm/console-vcehftcj/result.json` passed authentication, persistent
nonce, in-guest reboot with distinct boot IDs and final poweroff exit0 without
host termination. Serial output reports systemd262.2 `+PAM` on both boots.
This proves PAM support, not PAM-backed BusyBox authentication or secure locking.
Logind was disabled in that image. Preserved images/evidence:
`manifests/okemos-session-build.json`, `artifacts/okemos-pam-console/`.

Source-built private host QEMU11.0.0 now exposes virtio-gpu/VGA devices; display
backends only none/curses. Hashes, firmware, private-library hashes, ldd and
capability outputs are in `build/okemos-x86_64/session-qemu-verification.json`.
No host installation. A tested fixed GPU command uses emulated virtio-gpu only,
display none and an owned relative UNIX QMP socket. First probe failed because
the absolute worktree socket path exceeded UNIX limits; relative socket/cwd fix
passed tests and actual rerun. `build/okemos-vm/gpu-enumeration-q_v2wq2o/serial.log`
shows DRM initialized virtio_gpu with one scanout, no virgl, followed by successful
authentication and guest poweroff. This is device initialization, not a rendered
desktop/screenshot or multiwindow acceptance.

Next small graphics core configuration is separate:
`configs/buildroot/configs/okemos_graphics_core_defconfig` enables Sway/Mesa
softpipe/logind/Bash, no Qt/browser/LLVM. It retained required options and the
dependency assessment recorded139 package nodes,167458935 known uncached source
bytes and9 unknown HEAD lengths. Planning envelope1GiB extra transfer/8GiB
additional workspace is an estimate, not a hard guarantee. Existing global
limits still govern. Build is running under the bounded wrapper. Exact assessment
`build/okemos-x86_64/graphics-core-assessment.json`. PAM legal-info reran exit0;
original license/source-packaging warnings remain.

Latest tests76/76 focused; full178/176 with same2 missing-generated-artifact
errors. Resource snapshot:17300088739 apparent bytes,577846238 tracked transfer
bytes,695469170688 free workspace,13998096384 available memory. No scope expansion.

### Graphics core built; real PAM login verified

The core build passed at06:41:34Z. Real Sway probes exposed two separate login
integration problems: BusyBox was compiled without PAM; enabling util-linux login
required explicit `util-linux-reconfigure all` because Buildroot retained old
configuration stamps. New tested `rebuild-login` action handles that explicitly.
The existing shadow day0 forced password rotation under PAM; tested deterministic
day1 initialization fixes this without bypassing authentication.

Latest actual guest `build/okemos-vm/sway-pam-4c43l3_9/result.json` passes UID1000
login, nonce/rootRO, authenticated serial root rescue and clean guest poweroff
exit0 without host termination. It reports PAM session c1,/run/user/1000 and
logind registration. Sway still fails: ttyS0 is correctly seatless. The overall
probe is accepted=false, not a working desktop. Preserved current images and
exact limitation: `manifests/okemos-graphics-pam-login.json`.

Next is an authenticated guest tty1 probe through owned UNIX QMP and serial
rescue; no root Sway/device permission grants/host GPU access. Plan records the
evidence gates. Legal-info passed again; existing release-compliance warnings
remain. Latest focused80/80; full182/180 with same2 known baseline errors.
Current snapshot20558672941 apparent bytes,746970824 tracked transfer bytes;
6GiB RAM and20GiB free-disk reserves satisfied. No active background build.

### Actual authenticated VT rendering

`build/okemos-vm/sway-vt-fba0r07g/result.json` passed authenticated okemo on guest
tty1/seat0, Sway Pixman rendering, nonce/rootRO, serial rescue and poweroff exit0
without host termination. Owned UNIX QMP keyboard only, no root compositor or
permission grants. QMP1280x800 PPM pixels verify configured204060 background;
`manifests/okemos-rendering.json`. GLES2 softpipe instead crashes in libgallium
pipe_get_tile_rgba; unresolved, not concealed by Pixman success. Pixman is built
unconditionally by wlroots0.20.2, not a new unsupported Meson renderer option.

Qt host/target Quick/SVG/Wayland build is now running after recorded assessment
in `build/okemos-qt-assessment/assessment.json`; no browser/LLVM/Foot. Foot's recipe
uses prohibited Git acquisition.12GiB extra workspace is a planning estimate,
global monitored ceiling still binding. Current immutable UI hashes verified and
copied exclusively to `build/okemos-ui-target/source`; no parent UI restaging or
edits. Qt software scene graph may lack MultiEffect parity: actual tests pending.

Pinned swaylock1.8.6 PAM recipe/policy prepared and tested, not enabled or built
yet. Official HTTPS digest matched; signature trust still unresolved. Secure lock,
multiwindow apps, recovery and updates remain unaccepted. Latest90/90 focused,
190/192 full with same2 baseline errors. Resource snapshot22.64GB apparent,
808.6MB tracked transfers; reserves satisfied. Qt background resumes automatically.

### Qt client runtime evidence and locking blocker

The small apps stage built successfully with a measured320MiB root filesystem;
`manifests/okemos-apps-build.json` preserves hashes/images/build result.
`build/okemos-vm/qt-apps-l0z2yrai/` proves authenticated UID1000/seat0 Sway Pixman
with two Qt Wayland software-rendered windows and clean process exits/poweroff.
`guest-vt.png` visibly shows Notes and Home;1280x800 PPM contains22064 colors.
Original UI and immutable snapshot remain unchanged. Notes are explicitly
in-memory demo content, not persistence acceptance. Locale/font warnings remain.

`manifests/okemos-apps-runtime.json` records **failed secure-lock acceptance**:
ext-session-lock readiness succeeded, but both password attempts got PAM
authentication information unavailable. Built unix_chkpwd0755 indicates missing
non-root helper privilege; guest stat applet unavailable. No permission bypass
or privilege changes made. Forced locker crash logged abandonment, but capture
remained last lock frame, so fail-closed rendering/input acceptance is not proven.
Latest diagnostic guest powered off cleanly; first timed-out run retained as failed.

No background build remains.101/101 focused201/203 full, two named baseline
missing initramfs/ARM-kernel artifacts.41,065,666,298 apparent bytes leaves
1,884,006,662 under40GiB;851,902,543 tracked transfer bytes. Legal-info exit0 is
not release compliance: missing Linux hashes/Buildroot bundled source/UI licenses.
Browser/file manager, persistent apps, secure lock, recovery and update/rollback
are still unaccepted; no broad cleanup or silent budget expansion is authorized.

Prior foundation suite: 142 tests, 140 passed, the same two known missing-generated-
artifact errors. Log:
`.superpowers/sdd/2026-12-18-working-os-foundation/resume-latest-suite.log`.
Prior focused results: okemos40/40, source22/22, compatibility6/6; logs
`resume-foundation-tests.log`, `resume-source-tests.log` and
`resume-compatibility-tests.log` in the same directory. No test results here
establish guest acceptance.

After console work, latest focused okemos suite67/67 passed
(`guest-focused-suite.log`); full suite169/167 with the same two errors
(`guest-probe-suite.log`). Guest evidence is recorded separately below.

## Baseline limitations

The isolated initial suite ran 74 tests: 72 passed and two failed because generated
artifacts are not carried into a worktree:

- `test_initramfs.ActualBuildTests.test_real_build_is_reproducible_and_manifest_matches`
- `test_linux_package.PackagingTests.test_existing_pinned_payload_validation_and_packaging`

These are not silently skipped or reclassified as passing.
