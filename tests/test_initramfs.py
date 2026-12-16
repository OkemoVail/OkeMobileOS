import importlib.util
import json
from pathlib import Path
import shutil
import stat
import struct
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location(
    "initramfs", ROOT / "scripts/build-initramfs.py")
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


def fixture_elf():
    data = bytearray(121)
    data[:16] = b"\x7fELF\x02\x01\x01" + bytes(9)
    struct.pack_into("<HHIQQQIHHHHHH", data, 16,
                     2, 183, 1, 0x400078, 64, 0, 0, 64, 56, 1, 0, 0, 0)
    struct.pack_into("<IIQQQQQQ", data, 64,
                     1, 5, 120, 0x400078, 0x400078, 1, 1, 4096)
    return bytes(data)


class ArchiveTests(unittest.TestCase):
    def setUp(self):
        self.elf = fixture_elf()
        self.archive = module.make_archive(self.elf)

    def test_deterministic_metadata_and_payload(self):
        self.assertEqual(self.archive, module.make_archive(self.elf))
        self.assertEqual(len(self.archive) % 512, 0)
        entries = module.validate_archive(self.archive)
        self.assertEqual([entry["name"] for entry in entries],
                         [".", "init", "dev", "dev/console"])
        self.assertEqual(entries[1]["payload"], self.elf)
        self.assertEqual(entries[1]["mode"], stat.S_IFREG | 0o755)
        for entry in entries:
            self.assertEqual((entry["uid"], entry["gid"], entry["mtime"]), (0, 0, 0))
            self.assertEqual((entry["devmajor"], entry["devminor"]), (0, 0))
        self.assertEqual(entries[0]["nlink"], 3)
        self.assertEqual(entries[2]["mode"], stat.S_IFDIR | 0o755)
        console = entries[3]
        self.assertEqual(console["mode"], stat.S_IFCHR | 0o600)
        self.assertEqual((console["rdevmajor"], console["rdevminor"]), (5, 1))
        self.assertEqual(console["payload"], b"")

    def test_device_metadata_allowlist(self):
        def archive(console_mode=stat.S_IFCHR | 0o600, major=5, minor=1,
                    payload=b"", name="dev/console", extra=b""):
            return (module._entry(".", b"", 1, stat.S_IFDIR | 0o755, 3)
                    + module._entry("init", self.elf, 2, stat.S_IFREG | 0o755)
                    + module._entry("dev", b"", 3, stat.S_IFDIR | 0o755, 2)
                    + module._entry(name, payload, 4, console_mode,
                                    rdevmajor=major, rdevminor=minor)
                    + extra + module._entry("TRAILER!!!", b"", 0, 0))
        cases = ({"major": 0}, {"minor": 0}, {"major": 8},
                 {"console_mode": stat.S_IFBLK | 0o600},
                 {"console_mode": stat.S_IFREG | 0o600},
                 {"console_mode": stat.S_IFCHR | 0o666},
                 {"payload": b"x"}, {"name": "dev/sda"},
                 {"extra": module._entry("dev/null", b"", 5,
                     stat.S_IFCHR | 0o600, rdevmajor=1, rdevminor=3)},
                 {"extra": module._entry("storage", b"", 5, stat.S_IFREG | 0o600)})
        for kwargs in cases:
            with self.subTest(kwargs=kwargs), self.assertRaises(ValueError):
                module.validate_archive(archive(**kwargs))
        # Non-device entries must not carry rdev, even when their type is valid.
        for name in (".", "init", "dev"):
            data = bytearray(self.archive)
            start = data.index(name.encode() + b"\0", 110) - 110
            data[start + 78:start + 86] = b"00000005"
            with self.subTest(name=name), self.assertRaises(ValueError):
                module.validate_archive(data)
        # c_devmajor/c_devminor are not substitutes for console c_rdev*.
        start = self.archive.index(b"dev/console\0") - 110
        for field in (62, 70):
            data = bytearray(self.archive)
            data[start + field:start + field + 8] = b"00000005"
            with self.subTest(field=field), self.assertRaises(ValueError):
                module.validate_archive(data)

    def test_every_truncation_before_complete_trailer(self):
        trailer_end = self.archive.index(b"TRAILER!!!\0") + len(b"TRAILER!!!\0")
        trailer_end = (trailer_end + 3) & ~3
        for size in range(trailer_end):
            with self.subTest(size=size), self.assertRaises(ValueError):
                module.parse_newc(self.archive[:size])

    def test_unsafe_names(self):
        for name in ("", "/init", "../init", "a/../init", "a//init", "a/./init"):
            with self.subTest(name=name), self.assertRaises(ValueError):
                module.parse_newc(module._entry(name, b"", 1, 0))

    def test_duplicate_names(self):
        entry = module._entry("init", b"", 1, 0)
        with self.assertRaises(ValueError):
            module.parse_newc(entry + entry + module._entry("TRAILER!!!", b"", 0, 0))

    def test_bounds_and_invalid_fields(self):
        mutations = ((0, b"070702"), (6, b"zzzzzzzz"),
                     (54, b"ffffffff"), (94, b"00000000"),
                     (94, b"ffffffff"), (102, b"00000001"), (111, b"x"))
        for offset, value in mutations:
            data = bytearray(self.archive)
            data[offset:offset + len(value)] = value
            with self.subTest(offset=offset, value=value), self.assertRaises(ValueError):
                module.parse_newc(data)

    def test_padding_and_trailing_junk(self):
        for offset in (112, len(self.archive) - 1):
            data = bytearray(self.archive)
            data[offset] = 1
            with self.subTest(offset=offset), self.assertRaises(ValueError):
                module.parse_newc(data)

    def test_entry_and_archive_size_limits(self):
        entries = b"".join(module._entry(f"file{i}", b"", i, 0)
                           for i in range(module.MAX_ENTRIES))
        with self.assertRaises(ValueError):
            module.parse_newc(entries + module._entry("TRAILER!!!", b"", 0, 0))
        old_limit = module.MAX_ARCHIVE_SIZE
        try:
            module.MAX_ARCHIVE_SIZE = len(self.archive) - 1
            with self.assertRaises(ValueError):
                module.parse_newc(self.archive)
        finally:
            module.MAX_ARCHIVE_SIZE = old_limit

    def test_wrong_metadata_or_extra_files(self):
        for field in (14, 22, 30, 46):  # mode, uid, gid, mtime
            data = bytearray(self.archive)
            data[field:field + 8] = b"00000001"
            with self.subTest(field=field), self.assertRaises(ValueError):
                module.validate_archive(data)
        with self.assertRaises(ValueError):
            module.validate_archive(module._entry("extra", b"", 1, 0) + self.archive)


class ELFTests(unittest.TestCase):
    def test_static_aarch64(self):
        self.assertEqual(module.validate_elf(fixture_elf())["machine"], "AArch64")

    def test_reject_invalid_or_dynamic_elf(self):
        for offset, value in ((0, b"bad!"), (4, b"\x01"), (5, b"\x02"),
                              (16, struct.pack("<H", 3)), (18, struct.pack("<H", 62)),
                              (24, struct.pack("<Q", 0)), (32, struct.pack("<Q", 999)),
                              (54, struct.pack("<H", 1)), (56, struct.pack("<H", 0)),
                              (64, struct.pack("<I", 2)), (64, struct.pack("<I", 3)),
                              (68, struct.pack("<I", 7)), (72, struct.pack("<Q", 999)),
                              (104, struct.pack("<Q", 0))):
            data = bytearray(fixture_elf())
            data[offset:offset + len(value)] = value
            with self.subTest(offset=offset, value=value), self.assertRaises(ValueError):
                module.validate_elf(data)
        for size in range(len(fixture_elf())):
            with self.subTest(size=size), self.assertRaises(ValueError):
                module.validate_elf(fixture_elf()[:size])


class ActualBuildTests(unittest.TestCase):
    @unittest.skipUnless(shutil.which("clang"), "existing host clang required")
    def test_pid1_control_flow_with_mock_syscalls(self):
        # Execute only host-compiled mock control flow, never the AArch64 PID 1.
        source = r'''
#define OKEMOS_INIT_TEST
#include "userspace/init.c"
#include <assert.h>
static long results[64];
static unsigned int count, calls;
static long expected_number;
static const char *base;
static long sizes[64], offsets[64];
long syscall4(long number, long a, long b, long c, long d) {
    assert(number == expected_number);
    assert(calls < count);
    if (number == 64) {
        assert(a == 1 && d == 0);
        offsets[calls] = (const char *)b - base;
        sizes[calls] = c;
    } else if (number == 260) {
        assert(a == -1 && b == 0 && c == 1 && d == 0);
    } else {
        struct timespec64 *request = (struct timespec64 *)a;
        struct timespec64 *remaining = (struct timespec64 *)b;
        assert(c == 0 && d == 0);
        assert(request->seconds == (calls == 0 ? 1 : 0));
        assert(request->nanoseconds == (calls == 0 ? 0 : 123));
        remaining->seconds = 0;
        remaining->nanoseconds = 123;
    }
    return results[calls++];
}
static void reset(long number, unsigned int n) {
    expected_number = number; count = n; calls = 0;
}
int main(void) {
    base = "abcd";
    reset(64, 4);
    results[0] = -4; results[1] = 1; results[2] = 2; results[3] = 1;
    write_message(1, base, 4);
    assert(calls == 4 && offsets[0] == 0 && offsets[1] == 0);
    assert(offsets[2] == 1 && offsets[3] == 3);
    assert(sizes[0] == 4 && sizes[1] == 4 && sizes[2] == 3 && sizes[3] == 1);
    long stops[] = {0, -9, -5, -32};
    for (unsigned int i = 0; i < 4; ++i) {
        reset(64, 1); results[0] = stops[i];
        write_message(1, base, 4); assert(calls == 1);
    }
    reset(64, 0); write_message(1, base, 0); assert(calls == 0);
    reset(260, 3); results[0] = -4; results[1] = 42; results[2] = 0;
    reap_children(); assert(calls == 3);
    reset(260, 1); results[0] = -10; reap_children(); assert(calls == 1);
    for (unsigned int i = 0; i < 32; ++i) results[i] = -4;
    reset(260, 32); reap_children(); assert(calls == 32);
    for (unsigned int i = 0; i < 32; ++i) results[i] = 42;
    reset(260, 32); reap_children(); assert(calls == 32);
    reset(101, 3); results[0] = -4; results[1] = -4; results[2] = 0;
    sleep_once(); assert(calls == 3);
    reset(101, 1); results[0] = -22; sleep_once(); assert(calls == 1);
    return 0;
}
'''
        output = ROOT / "build/initramfs"
        output.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(prefix="mock-", dir=output) as directory:
            path = Path(directory) / "mock.c"
            executable = Path(directory) / "mock"
            path.write_text(source)
            subprocess.run([shutil.which("clang"), "-std=c11", "-O2", "-Wall",
                            "-Wextra", "-Werror", "-I", str(ROOT), str(path),
                            "-o", str(executable)], check=True, capture_output=True)
            subprocess.run([str(executable)], check=True, capture_output=True)

    @unittest.skipUnless(shutil.which("clang") and shutil.which("ld.lld"),
                         "existing clang/lld required; no downloads")
    def test_real_build_is_reproducible_and_manifest_matches(self):
        output = ROOT / "build/initramfs"
        output.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(prefix="test-", dir=output) as directory:
            blobs = []
            for name in ("first", "second"):
                executable = Path(directory) / name
                subprocess.run([shutil.which("clang"), *module.FLAGS,
                                str(ROOT / "userspace/init.c"), "-o", str(executable)],
                               check=True, capture_output=True)
                blobs.append(executable.read_bytes())
            self.assertEqual(blobs[0], blobs[1])
            module.validate_elf(blobs[0])
            self.assertIn(b"okemOS experimental ARM64 init is alive.", blobs[0])
            archives = [module.make_archive(blob) for blob in blobs]
            self.assertEqual(archives[0], archives[1])
            module.validate_archive(archives[0])
            manifest = json.loads((ROOT / "manifests/initramfs-build.json").read_text())
            self.assertEqual((output / "init").read_bytes(), blobs[0])
            self.assertEqual((output / "initramfs.cpio").read_bytes(), archives[0])
            self.assertEqual(manifest["executable"]["sha256"], module.sha256(blobs[0]))
            self.assertEqual(manifest["archive"]["sha256"], module.sha256(archives[0]))
            for name, digest in manifest["sources"].items():
                self.assertEqual(digest, module.sha256((ROOT / name).read_bytes()))
            self.assertFalse(manifest["device_approval"])
            self.assertFalse(manifest["archive"]["host_device_nodes_created"])
            self.assertEqual(manifest["archive"]["devices"], [{
                "path": "dev/console", "type": "character", "mode": "0600",
                "rdevmajor": 5, "rdevminor": 1, "payload_size": 0}])
            self.assertFalse(manifest["integration"]["previous_kernel_matches_this_revision"])


if __name__ == "__main__":
    unittest.main()
