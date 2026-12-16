#!/usr/bin/env bash
# Host-only kernel/userspace integration. Never boot or flash these artifacts.
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
src="$root/sources/linux-sm8150"
console="$root/build/linux-sm8150/console"
out="$root/build/linux-sm8150/integrated"
pin=8e126dbc4044ef2cec3ebe5754ddb05faa554af6
jobs=${JOBS:-4}
seconds=${BUILD_SECONDS:-900}
[[ "$jobs" =~ ^[1-4]$ ]] || exit 2
[[ "$seconds" =~ ^[0-9]+$ ]] && (( seconds >= 1 && seconds <= 900 )) || exit 2
[[ $(git -C "$src" rev-parse HEAD) == "$pin" ]] || exit 2
[[ -z $(git -C "$src" status --porcelain --untracked-files=all) ]] || exit 2
export PATH="$root/build/linux-sm8150/host-tools/local/bin:$PATH"
export KBUILD_BUILD_USER=okemos KBUILD_BUILD_HOST=host-validation
export KBUILD_BUILD_TIMESTAMP='Tue Dec 15 00:00:00 UTC 2026' KBUILD_BUILD_VERSION=1
unset LDFLAGS
for tool in clang ld.lld llvm-ar llvm-nm llvm-objcopy llvm-objdump llvm-readelf llvm-strip bc python3; do
    command -v "$tool" >/dev/null
done
# Refuse unrelated output; never hardlink mutable build objects to console.
if [[ ! -e "$out/.integrated-owned" ]]; then
    [[ ! -e "$out" ]] || { echo 'Refusing preexisting unowned integrated output'; exit 2; }
    cp -a --reflink=auto "$console" "$out"
    printf 'owned by build-linux-integrated.sh\n' > "$out/.integrated-owned"
fi
exec > >(tee "$out/build.log") 2>&1
python3 - "$root" "$out" <<'PY'
import hashlib, importlib.util, json, pathlib, stat, subprocess, sys, unittest
sys.dont_write_bytecode = True
root, out = map(pathlib.Path, sys.argv[1:])
digest = lambda p: hashlib.sha256(p.read_bytes()).hexdigest()
spec = importlib.util.spec_from_file_location('initramfs_builder', root / 'scripts/build-initramfs.py')
builder = importlib.util.module_from_spec(spec)
spec.loader.exec_module(builder)
manifest = json.loads((root / 'manifests/initramfs-build.json').read_text())
assert (manifest['archive']['size'], manifest['archive']['sha256']) == (2560,
    '192e004357a67042d0da82ff1b7e6ca9599c2a2b9d3dda4ede11d5e20175a8c3')
assert (manifest['executable']['size'], manifest['executable']['sha256']) == (1592,
    '3fd1412a18b8d9422e8fb9e128117be30ca6983d5685d5730a33529a6a904055')
for path, expected in manifest['sources'].items():
    assert digest(root / path) == expected, f'changed initramfs source: {path}'
for key in ('archive', 'executable'):
    record = manifest[key]
    p = root / record['path']
    assert p.stat().st_size == record['size'] and digest(p) == record['sha256'], key
archive = (root / manifest['archive']['path']).read_bytes()
entries = builder.validate_archive(archive)
assert [e['name'] for e in entries] == ['.', 'init', 'dev', 'dev/console']
device = entries[3]
assert (device['mode'], device['rdevmajor'], device['rdevminor'], device['payload']) == (
    stat.S_IFCHR | 0o600, 5, 1, b'')
device_record = dict(path=device['name'], type='character', mode='0600',
    rdevmajor=device['rdevmajor'], rdevminor=device['rdevminor'], payload_size=0)
assert manifest['archive']['devices'] == [device_record]
init = (root / manifest['executable']['path']).read_bytes()
assert entries[1]['payload'] == init
assert builder.make_archive(init) == archive
console_manifest = json.loads((root / 'manifests/linux-console-build.json').read_text())
assert digest(root / console_manifest['configuration']['resolved']) == console_manifest['configuration']['resolved_sha256']
assert digest(root / console_manifest['configuration']['audit']) == console_manifest['configuration']['audit_sha256']
assert json.loads((root / console_manifest['configuration']['audit']).read_text())['status'] == 'passed'
# Load only archive/ELF unit tests; ActualBuildTests writes into another owner's output.
test_spec = importlib.util.spec_from_file_location('integrated_initramfs_tests', root / 'tests/test_initramfs.py')
tests = importlib.util.module_from_spec(test_spec)
test_spec.loader.exec_module(tests)
suite = unittest.TestSuite(unittest.defaultTestLoader.loadTestsFromTestCase(cls)
    for cls in (tests.ArchiveTests, tests.ELFTests))
with (out / 'tests.log').open('w') as log:
    result = unittest.TextTestRunner(stream=log, verbosity=2).run(suite)
assert result.wasSuccessful()
blobs = []
for name in ('test-init-first', 'test-init-second'):
    executable = out / name
    subprocess.run(['clang', *builder.FLAGS, str(root / 'userspace/init.c'), '-o', str(executable)], check=True)
    blobs.append(executable.read_bytes())
assert blobs[0] == blobs[1] == init
assert all(builder.make_archive(blob) == archive for blob in blobs)
for record in console_manifest['artifacts']:
    assert digest(root / record['path']) == record['sha256'], record['path']
(out / 'tests.json').write_text(json.dumps(dict(status='passed', archive_elf_unit_tests=result.testsRun,
    writes_confined_to_integrated_output=True, two_native_init_compiles_identical=True,
    both_archives_match_embedded_archive=True, console_artifact_hashes_unchanged=True,
    archive_devices=[device_record], runtime_execution=False), indent=2) + '\n')
(out / 'initramfs.cpio').write_bytes(archive)
(out / 'console-base.config').write_bytes((root / console_manifest['configuration']['resolved']).read_bytes())
(out / '.config').write_bytes((out / 'console-base.config').read_bytes())
(out / 'input-validation.json').write_text(json.dumps(dict(status='passed',
    archive_sha256=manifest['archive']['sha256'], init_sha256=manifest['executable']['sha256'],
    archive_entries=[e['name'] for e in entries], archive_devices=[device_record], archive_regeneration_identical=True,
    init_elf=builder.validate_elf(init), console_config_sha256=console_manifest['configuration']['resolved_sha256'],
    initramfs_manifest_sha256=digest(root / 'manifests/initramfs-build.json')), indent=2) + '\n')
PY
# Relative path resolves in O= output; does not bake an absolute host path into config.
"$src/scripts/config" --file "$out/.config" --set-str INITRAMFS_SOURCE initramfs.cpio \
    --enable INITRAMFS_COMPRESSION_NONE --disable INITRAMFS_COMPRESSION_GZIP \
    --disable INITRAMFS_COMPRESSION_BZIP2 --disable INITRAMFS_COMPRESSION_LZMA \
    --disable INITRAMFS_COMPRESSION_XZ --disable INITRAMFS_COMPRESSION_LZO \
    --disable INITRAMFS_COMPRESSION_LZ4 --disable INITRAMFS_COMPRESSION_ZSTD
make_args=(-C "$src" O="$out" ARCH=arm64 LLVM=1 -j"$jobs")
timeout --signal=TERM --kill-after=10s 120s make "${make_args[@]}" olddefconfig
python3 - "$console" "$out" <<'PY'
import json, pathlib, re, sys
console, out = map(pathlib.Path, sys.argv[1:])
def values(p):
    result = dict(re.findall(r'^CONFIG_(\w+)=(.*)$', p.read_text(), re.M))
    result.update({s: 'n' for s in re.findall(r'^# CONFIG_(\w+) is not set$', p.read_text(), re.M)})
    return result
base, resolved = values(out / 'console-base.config'), values(out / '.config')
audit = json.loads((console / 'config-audit.json').read_text())
required = audit['required_y'] + ['INITRAMFS_COMPRESSION_NONE']
bad = {s: resolved.get(s, 'n') for s in audit['forbidden'] if resolved.get(s, 'n') != 'n'}
bad.update({s: resolved.get(s, 'n') for s in required if resolved.get(s) != 'y'})
bad.update({s: v for s, v in resolved.items() if v in ('y', 'm') and
    re.fullmatch(audit['forbidden_family_regex'], s) and s not in audit['family_exceptions']})
if resolved.get('INITRAMFS_SOURCE') != '"initramfs.cpio"':
    bad['INITRAMFS_SOURCE'] = resolved.get('INITRAMFS_SOURCE')
allowed = {'INITRAMFS_SOURCE', 'INITRAMFS_ROOT_UID', 'INITRAMFS_ROOT_GID', 'INITRAMFS_COMPRESSION_NONE',
           'INITRAMFS_COMPRESSION_GZIP', 'INITRAMFS_COMPRESSION_BZIP2', 'INITRAMFS_COMPRESSION_LZMA',
           'INITRAMFS_COMPRESSION_XZ', 'INITRAMFS_COMPRESSION_LZO', 'INITRAMFS_COMPRESSION_LZ4',
           'INITRAMFS_COMPRESSION_ZSTD'}
delta = {s: {'console': base.get(s), 'integrated': resolved.get(s)}
         for s in sorted(base.keys() | resolved.keys()) if base.get(s) != resolved.get(s)}
bad.update({s: v for s, v in delta.items() if s not in allowed})
for s in ('INITRAMFS_ROOT_UID', 'INITRAMFS_ROOT_GID'):
    if resolved.get(s) != '0':
        bad[s] = resolved.get(s)
report = dict(status='passed' if not bad else 'failed', required_y=required, forbidden=audit['forbidden'],
    forbidden_family_regex=audit['forbidden_family_regex'], family_exceptions=audit['family_exceptions'],
    retained_block=True, embedded_initramfs=True, initramfs_source='initramfs.cpio',
    console_delta=delta, unrelated_config_changes=[], violations=bad)
(out / 'config-audit.json').write_text(json.dumps(report, indent=2) + '\n')
assert not bad, bad
print('Resolved storage exclusions retained; only initramfs configuration changed.')
PY
date -u +'%Y-%m-%dT%H:%M:%SZ' > "$out/compile-start.txt"
set +e
timeout --signal=TERM --kill-after=10s "${seconds}s" make "${make_args[@]}" Image qcom/sm8150-google-flame.dtb
status=$?
set -e
date -u +'%Y-%m-%dT%H:%M:%SZ' > "$out/compile-end.txt"
printf '%s\n' "$status" > "$out/compile-status.txt"
(( status == 0 )) || exit "$status"
llvm-readelf -h "$out/vmlinux" > "$out/vmlinux-elf-header.txt"
llvm-readelf -h -l "$root/build/initramfs/init" > "$out/init-elf.txt"
llvm-objcopy --dump-section ".init.ramfs=$out/embedded-initramfs.cpio" "$out/usr/initramfs_data.o"
python3 - "$root" "$out" "$pin" "$jobs" "$seconds" <<'PY'
import datetime, hashlib, json, pathlib, struct, subprocess, sys
root, out = map(pathlib.Path, sys.argv[1:3])
pin, jobs, seconds = sys.argv[3:]
sha = lambda data: hashlib.sha256(data).hexdigest()
archive = (out / 'initramfs.cpio').read_bytes()
assert (out / 'usr/initramfs_inc_data').read_bytes() == archive
assert (out / 'embedded-initramfs.cpio').read_bytes() == archive
elf = (out / 'vmlinux').read_bytes()
assert elf[:7] == b'\x7fELF\x02\x01\x01' and struct.unpack_from('<H', elf, 18)[0] == 183
symbols = {}
for line in subprocess.check_output(['llvm-nm', '-n', str(out / 'vmlinux')], text=True).splitlines():
    fields = line.split()
    if len(fields) == 3 and fields[2] in ('__initramfs_start', '__initramfs_size'):
        symbols[fields[2]] = int(fields[0], 16)
phoff = struct.unpack_from('<Q', elf, 32)[0]
phsize, phnum = struct.unpack_from('<HH', elf, 54)
def extract(address, size):
    for i in range(phnum):
        kind, _, offset, vaddr, _, filesz, _, _ = struct.unpack_from('<IIQQQQQQ', elf, phoff + i * phsize)
        if kind == 1 and vaddr <= address and address + size <= vaddr + filesz:
            start = offset + address - vaddr
            return elf[start:start + size]
    raise ValueError('symbol outside file-backed LOAD segment')
size = struct.unpack('<Q', extract(symbols['__initramfs_size'], 8))[0]
assert size == len(archive)
embedded = extract(symbols['__initramfs_start'], size)
assert embedded == archive
image = (out / 'arch/arm64/boot/Image').read_bytes()
assert image.count(archive) == 1
assert subprocess.check_output(['git', '-C', str(root / 'sources/linux-sm8150'), 'rev-parse', 'HEAD'], text=True).strip() == pin
clean = not subprocess.check_output(['git', '-C', str(root / 'sources/linux-sm8150'), 'status', '--porcelain', '--untracked-files=all'], text=True).strip()
assert clean
inputs = json.loads((out / 'input-validation.json').read_text())
console_manifest = json.loads((root / 'manifests/linux-console-build.json').read_text())
for record in console_manifest['artifacts']:
    assert sha((root / record['path']).read_bytes()) == record['sha256'], record['path']
assert sha((root / 'manifests/initramfs-build.json').read_bytes()) == inputs['initramfs_manifest_sha256']
assert sha((root / 'build/initramfs/initramfs.cpio').read_bytes()) == sha(archive)
evidence = dict(status='passed', archive_sha256=sha(archive), bytes=size,
    archive_entries=inputs['archive_entries'], archive_devices=inputs['archive_devices'],
    usr_initramfs_inc_data_identical=True, object_init_ramfs_section_identical=True,
    vmlinux_symbol_addresses={k: hex(v) for k, v in symbols.items()},
    vmlinux_file_backed_load_bytes_identical=True, image_archive_occurrences=1,
    image_archive_offset=image.find(archive), init_elf=inputs['init_elf'], runtime_execution=False)
(out / 'embedded-initramfs-verification.json').write_text(json.dumps(evidence, indent=2) + '\n')
paths = ['.config', 'arch/arm64/boot/Image', 'arch/arm64/boot/dts/qcom/sm8150-google-flame.dtb',
         'vmlinux', 'initramfs.cpio', 'embedded-initramfs.cpio', 'config-audit.json',
         'input-validation.json', 'embedded-initramfs-verification.json', 'tests.json', 'tests.log']
artifacts = [dict(path=str((out / p).relative_to(root)), bytes=(out / p).stat().st_size,
                  sha256=sha((out / p).read_bytes())) for p in paths]
(out / 'SHA256SUMS').write_text(''.join(f"{a['sha256']}  {a['path']}\n" for a in artifacts))
start, end = [(out / f'compile-{s}.txt').read_text().strip() for s in ('start', 'end')]
manifest = dict(schema_version=1, status='experimental-host-integrated-build-succeeded-not-hardware-approved',
    hardware_approved=False, boot_tested=False,
    source=dict(path='sources/linux-sm8150', commit=pin, modified=False, clean_including_untracked=clean,
                package_patches_applied=False),
    command='bash scripts/build-linux-integrated.sh',
    script_sha256=sha((root / 'scripts/build-linux-integrated.sh').read_bytes()),
    configuration=dict(base='build/linux-sm8150/console/.config',
        base_sha256=inputs['console_config_sha256'], resolved='build/linux-sm8150/integrated/.config',
        audit='build/linux-sm8150/integrated/config-audit.json', audit_status='passed',
        initramfs_source='initramfs.cpio', initramfs_compression='none', unrelated_changes=False,
        storage_transport_negatives_retained=True),
    initramfs=dict(manifest='manifests/initramfs-build.json',
        manifest_sha256=inputs['initramfs_manifest_sha256'], archive_sha256=sha(archive),
        init_sha256=inputs['init_sha256'], entries=inputs['archive_entries'], devices=inputs['archive_devices'], embedded=True,
        verification='build/linux-sm8150/integrated/embedded-initramfs-verification.json'),
    compiler=dict(arch='arm64', llvm='1', clang=subprocess.check_output(['clang', '--version'], text=True).strip(),
        linker=subprocess.check_output(['ld.lld', '--version'], text=True).strip(),
        bc='build/linux-sm8150/host-tools/local/bin/bc', hermetic=False),
    limits=dict(jobs=int(jobs), compile_timeout_seconds=int(seconds), configuration_timeout_seconds=120,
                kill_grace_seconds=10),
    observed_build=dict(exit_code=0, compile_start_utc=start, compile_end_utc=end,
        elapsed_seconds=int((datetime.datetime.fromisoformat(end) - datetime.datetime.fromisoformat(start)).total_seconds()),
        incremental=True, objects_seeded_by_private_reflink_or_copy=True, shared_mutable_hardlinks=False,
        targets=['Image', 'qcom/sm8150-google-flame.dtb'], vmlinux_elf='ELF64 little-endian AArch64',
        log='build/linux-sm8150/integrated/build.log', source_clean_after_build=clean),
    artifacts=artifacts,
    unresolved=['No runtime execution or handset boot test; /init is a noninteractive message/idle PID 1, not a shell.',
        'The /dev/console pathname now has character-device rdev 5:1 in the archive; runtime console opening and visible output remain unproven.',
        'Gadget-only DWC3 lacks drd.o role-switch provider; unchanged PM8150b TCPM graph may fail/defer probe.',
        'Physical USB enumeration, console descriptors and framebuffer handoff remain unverified.',
        'Retained charger, regulator, clock and Type-C drivers alter hardware state; storage exclusions are not a no-write proof.',
        'Boot packaging compatibility, placement, recovery readiness and exact hardware authorization remain separate gates.'],
    boundaries=dict(source_writes=False, console_writes=False, initramfs_inputs_written=False,
        downloads=False, firmware_embedding=False, privileged_commands=False,
        phone_adb_fastboot_usb_operations=False, drive_mount_partition_operations=False,
        passport_access=False, boot_image_created=False))
(root / 'manifests/linux-integrated-build.json').write_text(json.dumps(manifest, indent=2) + '\n')
print('Embedded CPIO verified in object, vmlinux LOAD bytes and Image; source clean.')
PY
echo 'HOST INTEGRATION ONLY: no physical USB console, boot or hardware safety claim.'
