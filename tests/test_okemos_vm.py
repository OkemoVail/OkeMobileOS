import sys
import tempfile
import unittest
from unittest.mock import patch
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scripts'))
from okemos_build import vm


class VMTests(unittest.TestCase):
    def test_fixed_session_inputs_do_not_replace_accepted_console(self):
        self.assertEqual(vm.probe_inputs(False, False), ('okemos-console-build.json', 'private-qemu-verification.json'))
        self.assertEqual(vm.probe_inputs(True, False), ('okemos-console-accounts.json', 'private-qemu-verification.json'))
        self.assertEqual(vm.probe_inputs(True, True), ('okemos-session-build.json', 'session-qemu-verification.json'))
        with self.assertRaises(ValueError):
            vm.probe_inputs(False, True)

    def test_graphics_command_only_uses_emulated_gpu_and_owned_unix_socket(self):
        with tempfile.TemporaryDirectory(dir='/tmp/opencode') as tmp:
            output = Path(tmp)
            cmd = vm.graphics_command(Path('/private/qemu'), Path('/firmware'), Path('/kernel'),
                                      output / 'root.ext2', output / 'data.ext2', output)
            self.assertIn('virtio-gpu-pci,romfile=', cmd)
            self.assertIn('unix:qmp.sock,server=on,wait=off', cmd)
            self.assertIn('none', cmd)
            self.assertNotIn('/dev/dri', ' '.join(cmd))
            self.assertNotIn('tcp:', ' '.join(cmd))
            self.assertNotIn('accel=kvm', ' '.join(cmd))

    def test_preexisting_qmp_socket_path_cannot_be_overwritten(self):
        with tempfile.TemporaryDirectory(dir='/tmp/opencode') as tmp:
            output = Path(tmp)
            (output / 'qmp.sock').write_text('safe')
            with self.assertRaises(FileExistsError):
                vm.graphics_command(Path('/q'), Path('/fw'), Path('/k'), output / 'root.ext2', None, output)
            self.assertEqual((output / 'qmp.sock').read_text(), 'safe')
    def test_digest_mismatch_rejected(self):
        with tempfile.TemporaryDirectory(dir='/tmp/opencode') as tmp:
            p = Path(tmp) / 'file'
            p.write_bytes(b'changed')
            with self.assertRaisesRegex(ValueError, 'hash'):
                vm.verify_files([{'path': str(p), 'sha256': '0' * 64}])

    def test_copy_is_exclusive_and_preserves_source(self):
        with tempfile.TemporaryDirectory(dir='/tmp/opencode') as tmp:
            source, out = Path(tmp) / 'source', Path(tmp) / 'out'
            source.write_bytes(b'rootfs')
            self.assertEqual(vm.copy_disk(source, out).read_bytes(), b'rootfs')
            out.write_bytes(b'changed')
            with self.assertRaises(FileExistsError):
                vm.copy_disk(source, out)
            self.assertEqual(source.read_bytes(), b'rootfs')
            self.assertEqual(out.read_bytes(), b'changed')

    def test_symlink_copy_does_not_overwrite_sentinel(self):
        with tempfile.TemporaryDirectory(dir='/tmp/opencode') as tmp:
            source, sentinel, out = (Path(tmp) / n for n in ('source', 'sentinel', 'out'))
            source.write_bytes(b'rootfs')
            sentinel.write_bytes(b'safe')
            out.symlink_to(sentinel)
            with self.assertRaises(OSError):
                vm.copy_disk(source, out)
            self.assertEqual(sentinel.read_bytes(), b'safe')

    def test_source_symlink_is_rejected(self):
        with tempfile.TemporaryDirectory(dir='/tmp/opencode') as tmp:
            p = Path(tmp) / 'source'
            p.symlink_to('/etc/hostname')
            with self.assertRaises((OSError, ValueError)):
                vm.copy_disk(p, Path(tmp) / 'out')

    def test_command_has_no_devices_network_shares_or_ports(self):
        cmd = vm.vm_command(Path('/private/qemu'), Path('/private/firmware'), Path('/owned/kernel'), Path('/owned/root.ext2'))
        self.assertIn('pc,accel=tcg', cmd)
        for key, value in [('-nic', 'none'), ('-monitor', 'none'), ('-display', 'none')]:
            self.assertEqual(cmd[cmd.index(key) + 1], value)
        self.assertIn('-nodefaults', cmd)
        self.assertIn('virtio-blk-pci,drive=root,romfile=', cmd)
        self.assertIn('file=/owned/root.ext2,if=none,id=root,format=raw', cmd)
        self.assertFalse(any(x in ' '.join(cmd) for x in ('/dev/kvm', 'hostfwd', 'virtfs', 'netdev', 'init=/bin/sh')))

    def test_boot_requires_userspace_prompt_and_no_panic(self):
        self.assertFalse(vm.boot_observed(b'Linux version 6.18.7'))
        good = b'Linux version 6.18.7\r\nsystemd[1]: systemd 259.3 running\r\nokemos login:'
        self.assertTrue(vm.boot_observed(good))
        self.assertFalse(vm.boot_observed(good + b'Kernel panic'))

    def test_timeout_cleans_exact_child_and_cannot_pass(self):
        with tempfile.TemporaryDirectory(dir='/tmp/opencode') as tmp:
            out = Path(tmp)
            result = vm.observe([sys.executable, '-c', 'import time; print("Linux version 6.18.7",flush=True); time.sleep(30)'], {}, out, 0.1, lambda: None)
            self.assertFalse(result['boot_observed'])
            self.assertTrue(result['host_terminated'])
            self.assertIn(b'Linux version', (out / 'serial.log').read_bytes())
            self.assertFalse(Path(f"/proc/{result['pid']}").exists())

    def test_fixture_boot_is_not_login_or_shutdown_acceptance(self):
        with tempfile.TemporaryDirectory(dir='/tmp/opencode') as tmp:
            text = 'Linux version 6.18.7\nsystemd[1]: running\nokemos login:'
            result = vm.observe([sys.executable, '-c', f'print({text!r})'], {}, Path(tmp), 2, lambda: None)
            self.assertTrue(result['boot_observed'])
            self.assertEqual(result['login'], 'not-run')
            self.assertEqual(result['guest_poweroff'], 'not-run')

    def test_resource_loss_records_failure(self):
        with tempfile.TemporaryDirectory(dir='/tmp/opencode') as tmp:
            def low():
                raise ValueError('memory reserve lost')
            result = vm.observe([sys.executable, '-c', 'import time; time.sleep(30)'], {}, Path(tmp), 2, low)
            self.assertIn('memory reserve', result['stop_reason'])
            self.assertFalse(result['boot_observed'])

    def test_interrupt_cleans_child_and_records_failure(self):
        import json
        import signal
        import subprocess
        import time
        with tempfile.TemporaryDirectory(dir='/tmp/opencode') as tmp:
            out = Path(tmp)
            script = (f"import sys; sys.path.insert(0, {str(Path(__file__).resolve().parents[1] / 'scripts')!r}); "
                      "from pathlib import Path; from okemos_build.vm import observe; "
                      f"observe([sys.executable,'-c','import time; print(\"ready\",flush=True); time.sleep(30)'],{{}},Path({tmp!r}),30,lambda:None)")
            runner = subprocess.Popen([sys.executable, '-c', script])
            try:
                for _ in range(200):
                    if (out / 'serial.log').exists() and (out / 'serial.log').stat().st_size:
                        break
                    time.sleep(0.01)
                self.assertTrue((out / 'serial.log').stat().st_size)
                runner.send_signal(signal.SIGTERM)
                runner.wait(timeout=7)
                result = json.loads((out / 'result.json').read_text())
                self.assertIn('Interrupted', result['stop_reason'])
                self.assertFalse(Path(f"/proc/{result['pid']}").exists())
            finally:
                if runner.poll() is None:
                    runner.kill()
                    runner.wait()

    def test_noop_exit_is_not_a_guest_boot(self):
        with tempfile.TemporaryDirectory(dir='/tmp/opencode') as tmp:
            result = vm.observe([sys.executable, '-c', 'pass'], {}, Path(tmp), 2, lambda: None)
            self.assertFalse(result['boot_observed'])
            self.assertFalse(result['host_terminated'])

    def test_unexpected_qemu_dependency_is_rejected(self):
        with self.assertRaisesRegex(ValueError, 'dependency'):
            vm.validate_dependencies('libx => /unverified/libx.so (0x123)', {'/verified/libx.so'})
        vm.validate_dependencies('libx => /verified/libx.so (0x123)', {'/verified/libx.so'})

    def test_runtime_environment_replaces_loader_and_module_overrides(self):
        with patch.dict('os.environ', {'LD_PRELOAD': '/bad.so', 'LD_LIBRARY_PATH': '/bad', 'QEMU_MODULE_DIR': '/bad', 'QEMU_AUDIO_DRV': 'pa'}):
            env = vm.runtime_environment(Path('/private/lib'))
        self.assertEqual(env['LD_LIBRARY_PATH'], '/private/lib')
        self.assertNotIn('LD_PRELOAD', env)
        self.assertNotIn('QEMU_MODULE_DIR', env)
        self.assertNotIn('QEMU_AUDIO_DRV', env)

    def test_console_probe_redacts_secret_and_requires_clean_poweroff(self):
        from okemos_build.console import ConsoleSession
        with tempfile.TemporaryDirectory(dir='/tmp/opencode') as tmp:
            s = ConsoleSession({'user_password': 'private-secret', 'rescue_password': 'other'}, 'nonce', False)
            script = 'print("private-secret\\nLinux version 6.18.7\\nsystemd[1]: boot\\nokemos login:",flush=True)'
            result = vm.observe([sys.executable, '-c', script], {}, Path(tmp), 2, lambda: None, session=s)
            self.assertNotIn(b'private-secret', (Path(tmp) / 'serial.log').read_bytes())
            self.assertFalse(result['accepted'])

    def test_data_disk_attached_as_second_regular_raw_drive(self):
        cmd = vm.vm_command(Path('/private/qemu'), Path('/fw'), Path('/kernel'), Path('/root'), Path('/data'))
        self.assertIn('file=/data,if=none,id=data,format=raw', cmd)
        self.assertIn('virtio-blk-pci,drive=data,romfile=', cmd)

    def test_concurrent_vm_data_access_is_rejected(self):
        import fcntl
        with tempfile.TemporaryDirectory(dir='/tmp/opencode') as tmp:
            out = Path(tmp)
            with (out / '.vm-lock').open('w') as f:
                fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB)
                with self.assertRaisesRegex(ValueError, 'already running'):
                    with vm.vm_lock(out):
                        self.fail('must not enter')


if __name__ == '__main__':
    unittest.main()
