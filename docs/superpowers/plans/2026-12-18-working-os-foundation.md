# Working OS Foundation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Establish a verified Buildroot source/build foundation and resolve the graphics/application compatibility gate for our custom okemOS VM.

**Architecture:** Keep the existing Alpine runner and host UI intact. Introduce an owned Buildroot source directory, an okemOS external tree, safe build wrappers, and compatibility probes before assembling the full OS. This is the first stage, not a plan claiming to finish the entire OS in one session.

**Tech Stack:** Python 3 unittest, Buildroot, CMake/C++17, Qt 6/QML, Wayland, QEMU x86_64; target glibc and systemd.

**Spec:** `docs/superpowers/specs/2026-12-18-working-os-design.md`

## Global Constraints

- Working VM first, then Pixel 4; animation refinement is deferred.
- No Alpine or Arch base is included in the new target image.
- No full conventional desktop environment underneath the mobile shell.
- No arbitrary package store or user-managed package installation in the first release.
- No Android runtime or Google Play dependency in native v1.
- No physical block-device passthrough, whole-workspace shares, public listeners, bridges, or external drives.
- Do not access the Passport, run hardware tools, use sudo, install host packages, or mount host filesystems.
- Preserve all existing uncommitted UI work. Do not commit or push without separate user permission.
- Download/build resource approval is separate from design approval. Network-free policy/unit tests may run without that approval.
- All planned new source, cache, build, and probe outputs must have explicit ownership; ambiguous existing paths are errors.
- Every implementation task uses red/green tests where behavior exists. Commit steps are conditional on explicit permission.

## Review Focus

1. Symlinked or preexisting output paths must never overwrite unrelated files: Task 1 rejects escaped paths and missing ownership markers.
2. Interrupted/modified downloads must never become trusted inputs: Task 2 tests truncated input, signature failure, digest mismatch, and atomic publication.
3. Host Qt success must not masquerade as guest compatibility: Task 4 rejects host-only evidence as a passing target result.
4. A kiosk compositor must not masquerade as real app management: Task 4 requires two independent client windows and activation/lock enforcement.
5. Budget exhaustion or failed subprocess cleanup must be an explicit failure, not success: Task 3 tests thresholds, timeout, and child-specific termination.

---

## Scope and follow-on plans

The approved design spans several tightly sequenced subsystems. Plan the first compatibility stage now; do not pretend exact graphics recipes are known before examining the selected source release.

After this plan, write separate execution plans against its recorded component decisions:

1. **Boot/storage:** custom kernel/rootfs, non-root session, rescue console, persistent data, safe QEMU runner, reboot/poweroff tests.
2. **Session/apps:** selected compositor, shell autostart, actual external-window activation, browser/file manager, guest input and graphics tests.
3. **Data/services:** persistent built-in apps, deadline-based timers, network/audio/time/notifications, capability reporting, PAM-backed enforced lock, crash recovery.
4. **Updates/efficiency:** authenticated two-slot VM updates and rollback-compatible data, negative update tests, repeatable builds, measured idle and latency budgets.
5. **Pixel:** new hardware-specific plan after native VM acceptance and renewed recovery/source review; all device operations separately approved.
6. **Android:** optional APK compatibility after native milestones; Google Play investigation separately gated.

These are not omitted requirements: they are blocked on the concrete foundation outputs. None of the first-stage artifacts should be described as a complete working OS.

## File map

- `manifests/buildroot-source.json`: verified Buildroot release, source URL/hash/signature evidence, signer identity, and retrieval date.
- `scripts/okemos_build/paths.py`: enforce workspace-local owned paths.
- `scripts/okemos_build/resources.py`: safe resource measurement and approved ceilings.
- `scripts/okemos_build/source.py`: source verification and atomic staging; no implicit network fetch.
- `scripts/prepare-buildroot.py`: explicit preparation entry point.
- `scripts/build-okemos.py`: bounded build action wrapper, separate from old host checker.
- `configs/buildroot/external.desc`, `external.mk`, `Config.in`: okemOS external-tree entry points.
- `configs/buildroot/configs/okemos_x86_64_defconfig`: initial console foundation configuration.
- `configs/buildroot/package/okem-ui/{Config.in,okem-ui.mk}`: target shell package recipe, only after target API checks.
- `configs/buildroot/board/okemos-vm/`: image overlays/configuration, added with the later boot plan rather than empty scaffolding.
- `tests/test_okemos_paths.py`, `test_okemos_resources.py`, `test_buildroot_source.py`, `test_okemos_build.py`, `test_os_compatibility.py`: focused unittest modules.
- `manifests/os-compatibility.json`: structured component/evidence decisions, never synthesized success.
- `docs/os-foundation.md`: operation, provenance, prerequisite, and compatibility findings.

### Task 1: Owned paths and resource preflight

**Files:** Create `scripts/okemos_build/__init__.py`, `paths.py`, `resources.py`, `tests/test_okemos_paths.py`, `tests/test_okemos_resources.py`.

**Interfaces:**
- Produces `owned_path(workspace: Path, relative: str, owner: str, create: bool = False) -> Path`.
- Produces `measure_resources(workspace: Path) -> dict` with `free_bytes`, `available_memory_bytes`, `logical_cpus`.
- Produces `validate_budget(measured: dict, budget: dict) -> None`, raising `ValueError` for unsafe/incomplete budgets.
- Owned directories carry `.okemos-owner` containing the exact owner string. Allowed top-level destinations: `sources/buildroot-*`, `build/okemos-*`, `artifacts/okemos-*`, and `build/okemos-downloads`.

- [ ] Write tests `test_rejects_absolute_and_parent_paths`, `test_rejects_symlink_escape`, `test_existing_unowned_directory_is_rejected`, `test_owner_mismatch_is_rejected`, `test_owned_directory_is_reusable`, and resource tests using injected/mocked host values. Assert no sentinel files are changed.
- [ ] Run `python3 -m unittest discover -s tests -p 'test_okemos_*.py' -v`; confirm failure from absent modules, not an unrelated error.
- [ ] Implement the exact interfaces. Resolve paths before use, refuse symlink traversal, and recheck ownership before mutation. Measure only the workspace filesystem and `/proc/meminfo`; never enumerate drives.
- [ ] Test budget rejection when available memory/free disk falls below approved thresholds and rejection of zero/negative concurrency/time ceilings. Run the same command; require PASS.
- [ ] If authorized, commit only this task's files. Otherwise leave them uncommitted and report test evidence.

### Task 2: Verified, pinned Buildroot source preparation

**Files:** Create `scripts/okemos_build/source.py`, `scripts/prepare-buildroot.py`, `tests/test_buildroot_source.py`, `manifests/buildroot-source.json`; start `docs/os-foundation.md`.

**Interfaces:**
- Consumes Task 1 ownership/resource validation.
- Produces `verify_archive(archive: Path, sha256: str, signature: Path, keyring: Path, fingerprint: str) -> dict`.
- Produces `stage_source(archive: Path, destination: Path, owner: str) -> Path`.
- CLI: `python3 scripts/prepare-buildroot.py --manifest PATH --budget PATH`; default is check/report only. An explicit `--download` enables approved network acquisition; an explicit `--extract` enables owned source staging.

- [ ] Write tests `test_digest_mismatch_rejected`, `test_signature_failure_rejected`, `test_wrong_signer_rejected`, `test_truncated_archive_rejected`, `test_archive_traversal_and_links_rejected`, `test_partial_download_not_published`, and `test_check_mode_has_no_network_or_mutation`. Use small fixture archives and mocked verifier/network calls, not large downloads.
- [ ] Run `python3 -m unittest discover -s tests -p test_buildroot_source.py -v`; confirm RED.
- [ ] Consult official release metadata and select a supported pinned release after checking target Qt/package versions. The official download page currently lists 2026.11 stable and 2025.02.21 LTS; this is discovery evidence, not an approved immutable hash. Record actual URL, SHA-256, signature, and independently established signer fingerprint; never invent a checksum or trust an archive's adjacent key alone.
- [ ] Implement verification before extraction, bounded streaming downloads to a partial file, and safe extraction into an owned staging directory. Atomically publish only verified complete inputs. If provenance cannot be established, stop with a documented blocker.
- [ ] Run the fixture suite and CLI check mode; require PASS and no source download in check mode. Actual acquisition waits for budget approval.
- [ ] Record release choice, provenance, and prerequisite gaps in `docs/os-foundation.md`. Commit only if explicitly authorized.

### Task 3: Minimal custom target and bounded build wrapper

**Files:** Create external-tree entry points, `okemos_x86_64_defconfig`, `scripts/build-okemos.py`, `tests/test_okemos_build.py`; update `docs/os-foundation.md`.

**Interfaces:**
- Consumes Task 2 verified source and Task 1 ownership/budget policy.
- Produces `build_command(source: Path, output: Path, external: Path, action: str, jobs: int) -> list[str]`.
- Allowed actions: `configure`, `build`, `legal-info`. Configuration uses `okemos_x86_64_defconfig`; no arbitrary make target or shell command passthrough.
- CLI: `python3 scripts/build-okemos.py --action configure|build|legal-info --budget PATH`, with `--dry-run` rendering the command without execution.
- Outputs a `build-result.json` containing action, timestamps, return code, timeout status, source/config identity, and log path. Success requires both exit zero and expected action artifacts.

- [ ] Write tests `test_uses_external_tree_and_owned_output`, `test_rejects_unknown_action`, `test_dry_run_does_not_spawn`, `test_budget_rechecked_before_spawn`, `test_timeout_is_failure_and_stops_only_child`, and `test_zero_exit_without_artifact_is_failure`.
- [ ] Run `python3 -m unittest discover -s tests -p test_okemos_build.py -v`; confirm RED.
- [ ] Implement external-tree structure and wrapper using argument arrays, no sudo/chroot/mount/device access. Select actual supported Kconfig symbols from the pinned tree: x86_64, Buildroot-generated glibc toolchain, Linux, systemd, serial console, and rootfs output. Disable remote root login. Do not guess symbols from a different release.
- [ ] Implement bounded child-process-group cleanup for build descendants, logs in owned output, concurrency/resource rechecks, and explicit failed-artifact handling. Do not delete entire build trees on failure.
- [ ] Run unit tests and `--dry-run`; require PASS. With separately approved resources, configure and build the minimal target, save resolved config and legal-info, and validate artifact architecture. No VM boot success is claimed in this task.
- [ ] Document exact command, tools, resource use, and artifact limitations. Commit only if authorized.

### Task 4: Graphics, Qt, browser, and app-management compatibility gate

**Files:** Create `tests/test_os_compatibility.py`, `manifests/os-compatibility.json`, shell package recipe; update external `Config.in` and `docs/os-foundation.md`. Probe sources belong under owned `artifacts/okemos-compatibility/` until a candidate is selected.

**Interfaces:**
- Manifest schema: `schema_version: 1`, `buildroot_release`, `target_arch`, `components`, `checks`, `decision`.
- Each check records `name`, `status` (`passed|failed|not-run`), `environment` (`host|guest|source-review`), and `evidence_path`.
- Required checks: `target-qt-api`, `shell-qml-load`, `accelerated-rendering`, `two-client-window-activation`, `enforced-session-lock`, `browser-https-download`, `file-manager-open`, `stationary-frame-submission`.
- `decision` is `blocked|ready-for-integration`. A source/config review is not runtime evidence. This gate may select components while reporting not-yet-run guest checks; it cannot mark integration acceptance ready prematurely.

- [ ] Write `test_host_capture_cannot_pass_guest_check`, `test_missing_evidence_cannot_pass`, `test_not_run_is_not_success`, and `test_kiosk_without_activation_cannot_be_selected` against the manifest validator introduced in `scripts/okemos_build/compatibility.py` as `validate_compatibility(report: dict, evidence_root: Path) -> list[str]`.
- [ ] Run `python3 -m unittest discover -s tests -p test_os_compatibility.py -v`; confirm RED.
- [ ] Inspect pinned Qt/Wayland/browser/file-manager packages. Compare maintained Qt Wayland Compositor facilities with one maintained standalone candidate. Record how independent windows are identified/activated and how a separate client cannot bypass locking; a fullscreen shell alone is insufficient.
- [ ] Choose package candidates and add the target shell recipe only against validated Qt requirements. Keep host CMake/QML changes minimal and preserve unrelated work. If current Qt APIs exceed the chosen release, record a patch/version strategy and return for approval if it changes scope or budget.
- [ ] Within the approved budget, build focused probes for target Qt, selected compositor, browser, and file manager. Record real failures and outputs. Guest functional probes move into the next integration plan if no safe graphical guest runner exists yet; mark them `not-run`, not passed.
- [ ] Implement the validator, run tests to PASS, and record a concrete component selection or a blocker. The following plan must use these recorded names/versions/interfaces rather than reopen the choice without evidence.
- [ ] Commit only if authorized.

### Task 5: Foundation verification and next-stage handoff

**Files:** Update `docs/os-foundation.md`, source/compatibility manifests, and create `docs/superpowers/plans/2026-12-18-working-os-boot-storage.md` only once earlier outputs are known.

**Interfaces:** Consumes actual Task 1–4 reports; produces an evidence-backed handoff, not a new product architecture.

- [ ] Run each focused unittest module from Tasks 1–4. Run existing parser tests separately and report preexisting missing-artifact/platform failures without masking them.
- [ ] Verify every success claim against its log/artifact; distinguish unit-test, source-review, host, build, and guest evidence. Ensure no Android/device/Passport/host-install operation entered the command history.
- [ ] Reconcile selected package versions with the approved design. List unresolved runtime checks, security maintenance obligations, source-built firmware exceptions, and resource consumption.
- [ ] Write the boot/storage plan using the selected kernel/toolchain/image tooling and exact VM artifact paths. Include failing tests for owned file-backed disks only, boot identity, non-root session, data across reboot, guest poweroff, and bounded TCG fallback. Do not define Pixel partition layouts here.
- [ ] Present the foundation result and the next-stage plan for review. If compatibility is blocked, present the blocker and alternatives instead of proceeding to a full image.
- [ ] Commit only if authorized.

## Resource approval proposal (not yet granted)

Read-only measurement during planning: approximately 655 GiB workspace free,
24 logical CPUs, 30.7 GiB total RAM, and 13.7 GiB currently available RAM. These
are snapshots, not reservations or permission to use all resources.

Propose a first-stage ceiling of **5 GiB downloads, 40 GiB owned build/cache space,
4 parallel jobs, and 2 hours per build invocation**. Recheck at execution time,
retain at least **6 GiB available memory and 20 GiB workspace free**, and stop
before starting the next build when those thresholds fail. Concurrent compiler
jobs can exceed predicted memory; use supported process limits where feasible and
monitor, rather than treating free-memory checks as a hard reservation.

The complete browser/GUI build may require more. If estimates exceed these limits,
ask for an increased budget before proceeding; do not quietly reduce required
features or expand downloads. Host prerequisite installation remains a separate
approval even if it fits the disk/download budget.

## Self-review

- Scope coverage: this plan covers delivery stage 1 and safe build foundations.
  Stages 2–7 are explicitly mapped to follow-on plans; it does not claim v1 completion.
- Failure classes: each Review Focus item has an owning task and negative tests.
- Interface consistency: path/resource/source/build/report interfaces are defined
  where introduced; subsequent tasks consume those interfaces.
- Unknown package versions are discovery outputs, not fabricated plan constants.
- No source download, implementation, build, commit, or hardware operation occurred
  as part of writing this plan.
