"""Authenticated guest VT probe over an owned UNIX QMP socket only."""
import base64
import json
import os
import re
from pathlib import Path
import socket
import time
from .console import ConsoleSession


SCRIPT = '''#!/bin/sh
exec > /data/home/okemo/vt-probe.log 2>&1
printf 'OKEMOS_VT_USER_%s\\n' "$(id -u)"
test "$(id -u)" = 1000 || exit 1
printf 'OKEMOS_VT_SEAT_%s\\n' "$(loginctl show-session "$XDG_SESSION_ID" -p Seat --value)"
printf 'output * bg #204060 solid_color\\n' > /data/home/okemo/vt-sway.conf
LIBGL_ALWAYS_SOFTWARE=1 WLR_RENDERER=pixman LIBSEAT_BACKEND=logind sway -d -c /data/home/okemo/vt-sway.conf &
p=$!
sleep 8
export SWAYSOCK=$(find "$XDG_RUNTIME_DIR" -name 'sway-ipc*.sock' | head -n 1)
swaymsg -t get_outputs
printf 'OKEMOS_VT_CAPTURE_READY\\n'
sleep 20
swaymsg exit
wait "$p"
printf 'OKEMOS_VT_DONE\\n'
'''

APP_SCRIPT = SCRIPT.replace("printf 'OKEMOS_VT_CAPTURE_READY\\n'", '''export WAYLAND_DISPLAY=wayland-1
QT_QPA_PLATFORM=wayland QT_QUICK_BACKEND=software okem-ui --page home --quit-after 20000 > /data/home/okemo/qt-home.log 2>&1 &
a=$!
QT_QPA_PLATFORM=wayland QT_QUICK_BACKEND=software okem-ui --page notes --quit-after 20000 > /data/home/okemo/qt-notes.log 2>&1 &
b=$!
sleep 4
swaymsg -t get_tree
printf 'OKEMOS_VT_CAPTURE_READY\\n' ''').replace('sleep 20', 'sleep 20\nwait "$a"; printf "OKEMOS_HOME_EXIT_%s\\n" "$?"\nwait "$b"; printf "OKEMOS_NOTES_EXIT_%s\\n" "$?"\ncat /data/home/okemo/qt-home.log /data/home/okemo/qt-notes.log')


LOCK_SCRIPT = SCRIPT.replace("printf 'OKEMOS_VT_CAPTURE_READY\\n'\nsleep 20", '''export WAYLAND_DISPLAY=wayland-1
swaylock -d --color 102030 --ready-fd 3 3> /data/home/okemo/lock-ready > /data/home/okemo/lock.log 2>&1 &
l=$!
for i in $(seq 1 30); do test -s /data/home/okemo/lock-ready && break; sleep 1; done
test -s /data/home/okemo/lock-ready || exit 1
printf '%s\\n' "$l" > /data/home/okemo/locker-pid
printf 'OKEMOS_LOCK_READY\\n'
for i in $(seq 1 30); do grep -q 'pam_authenticate failed' /data/home/okemo/lock.log && break; sleep 1; done
grep -q 'pam_authenticate failed' /data/home/okemo/lock.log && kill -0 "$l" && printf 'OKEMOS_WRONG_REJECTED\\n'
wait "$l"; printf 'OKEMOS_UNLOCK_EXIT_%s\\n' "$?"
swaylock -d --color 102030 --ready-fd 3 3> /data/home/okemo/crash-ready > /data/home/okemo/crash-lock.log 2>&1 &
l=$!
for i in $(seq 1 30); do test -s /data/home/okemo/crash-ready && break; sleep 1; done
test -s /data/home/okemo/crash-ready || exit 1
printf 'OKEMOS_CRASH_READY\\n'
for i in $(seq 1 30); do test -e /data/home/okemo/kill-lock && break; sleep 1; done
kill -9 "$l"
wait "$l"
sleep 3
printf 'OKEMOS_CRASH_DONE\\n'
sleep 15''')


def ppm_pixels(data: bytes, width: int, height: int) -> bytes:
    match = re.match(rb'P6\n([0-9]+) ([0-9]+)\n255\n', data)
    if not match or (int(match[1]), int(match[2])) != (width, height):
        raise ValueError('Unexpected scanout dimensions or PPM format')
    pixels = data[match.end():]
    if len(pixels) != width * height * 3:
        raise ValueError('Truncated or extra PPM pixels')
    return pixels


def app_pixels(data: bytes, width: int = 1280, height: int = 800) -> bool:
    pixels = ppm_pixels(data, width, height)
    background = b'\x20\x40\x60'
    return sum(pixels[i:i+3] != background for i in range(0, len(pixels), 3)) > width * height // 4


def lock_evidence(data: bytes) -> bool:
    lines = data.replace(b'\r', b'').split(b'\n')
    required = (b'OKEMOS_LOCK_READY', b'OKEMOS_WRONG_REJECTED', b'OKEMOS_UNLOCK_EXIT_0', b'OKEMOS_CRASH_READY')
    return (b'authentication information unavailable' not in data
            and all(x in lines for x in required) and data.count(b'session unlocked') == 1
            and b'session lock abandoned' in data)


def keys(text: str) -> list[str]:
    special = {'_': 'shift-minus', '-': 'minus', '\n': 'ret', ' ': 'spc', '/': 'slash', '.': 'dot'}
    result = []
    for c in text:
        if c in special:
            result.append(special[c])
        elif 'a' <= c <= 'z' or '0' <= c <= '9':
            result.append(c)
        elif 'A' <= c <= 'Z':
            result.append('shift-' + c.lower())
        else:
            raise ValueError('Unsupported guest key')
    return result


class QMP:
    def __init__(self, output: Path):
        self.socket = socket.socket(socket.AF_UNIX)
        self.socket.settimeout(5)
        fd = os.open(output, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
        try:
            self.socket.connect(f'/proc/self/fd/{fd}/qmp.sock')
        finally:
            os.close(fd)
        self.stream = self.socket.makefile('rwb')
        self.receive()
        self.call('qmp_capabilities')

    def receive(self):
        while True:
            line = self.stream.readline(1024 * 1024)
            if not line:
                raise ValueError('QMP closed')
            obj = json.loads(line)
            if 'event' not in obj:
                return obj

    def call(self, name, arguments=None):
        self.stream.write((json.dumps({'execute': name, 'arguments': arguments or {}}) + '\n').encode())
        self.stream.flush()
        result = self.receive()
        if 'error' in result:
            raise ValueError('QMP command failed: ' + str(result['error']))
        return result.get('return')

    def type(self, text):
        for key in keys(text):
            self.call('human-monitor-command', {'command-line': 'sendkey ' + key + ' 1'})
            time.sleep(0.02)

    def close(self):
        self.stream.close()
        self.socket.close()


class VTSession(ConsoleSession):
    script = SCRIPT
    def __init__(self, credentials: dict, nonce: str, output: Path):
        super().__init__(credentials, nonce, True)
        self.output = output
        self.qmp = None
        self.vt_state = 'prepare'
        self.attempts = 0
        self.rendered = False

    def feed(self, data: bytes) -> bytes:
        if self.state != 'vt':
            was = self.state
            cmd = super().feed(data)
            if was == 'rescue-shell' and self.state == 'shutdown':
                self.state = 'vt'
                encoded = base64.b64encode(self.script.encode()).decode()
                staging = ': > /data/home/okemo/vt-probe.b64\n'
                staging += ''.join(f"printf %s '{encoded[i:i+256]}' >> /data/home/okemo/vt-probe.b64\n" for i in range(0, len(encoded), 256))
                return (cmd.rsplit(b'poweroff\n', 1)[0] +
                        staging.encode() + b"base64 -d /data/home/okemo/vt-probe.b64 > /data/home/okemo/vt-probe.sh; chown 1000:1000 /data/home/okemo/vt-probe.sh; systemctl start getty@tty1; sleep 2; printf '\\nOKEMOS_VTDUMP_BEGIN\\n'; cat /dev/vcs1; printf '\\nOKEMOS_VTDUMP_END\\n'\n")
            return cmd
        self.buffer += data
        lines = self.buffer.replace(b'\r', b'').split(b'\n')
        if b'OKEMOS_RESCUE_0' in lines and b'OKEMOS_PID1_systemd' in lines:
            self.rescue_verified = True
        if b'OKEMOS_VTDUMP_END' not in lines:
            return b''
        text = self.buffer
        self.buffer = b''
        if self.qmp is None:
            self.qmp = QMP(self.output)
        if self.vt_state == 'prepare' and b'login:' in text:
            self.qmp.type('okemo\n')
            self.vt_state = 'password'
        elif self.vt_state == 'password' and b'Password:' in text:
            self.qmp.type(self.credentials['user_password'] + '\n')
            self.vt_state = 'shell'
        elif self.vt_state == 'shell' and b'$' in text:
            self.qmp.type('sh /data/home/okemo/vt-probe.sh\n')
            self.vt_state = 'capture'
            return b"sleep 10; printf '\nOKEMOS_VTDUMP_BEGIN\n'; cat /data/home/okemo/vt-probe.log; printf '\nOKEMOS_VTDUMP_END\n'\n"
        elif self.vt_state == 'capture':
            self.rendered = (b'OKEMOS_VT_USER_1000' in lines and b'OKEMOS_VT_SEAT_seat0' in lines
                             and b'Starting backend on wayland display' in text and b'"active": true' in text)
            return self.capture(text)
        self.attempts += 1
        if self.attempts > 12:
            self.error = 'Guest VT authentication boundary timeout'
            return b''
        return b"sleep 1; printf '\nOKEMOS_VTDUMP_BEGIN\n'; cat /dev/vcs1; printf '\nOKEMOS_VTDUMP_END\n'\n"

    def accepted(self):
        return self.rendered and super().accepted()

    def capture(self, text):
        self.qmp.call('screendump', {'filename': 'guest-vt.ppm'})
        self.qmp.close()
        self.qmp = None
        self.state = 'shutdown'
        return b"sleep 22; cat /data/home/okemo/vt-probe.log; poweroff\n"


class AppSession(VTSession):
    script = APP_SCRIPT

    def __init__(self, credentials, nonce, output):
        super().__init__(credentials, nonce, output)
        self.app_evidence = b''

    def feed(self, data):
        self.app_evidence += data
        return super().feed(data)

    def capture(self, text):
        if b'OKEMOS_VT_CAPTURE_READY' not in text.replace(b'\r', b'').split(b'\n'):
            return b"sleep 2; printf '\nOKEMOS_VTDUMP_BEGIN\n'; cat /data/home/okemo/vt-probe.log; printf '\nOKEMOS_VTDUMP_END\n'\n"
        return super().capture(text)

    def accepted(self):
        lines = self.app_evidence.replace(b'\r', b'').split(b'\n')
        screenshot = self.output / 'guest-vt.ppm'
        return (super().accepted() and b'OKEMOS_HOME_EXIT_0' in lines
                and b'OKEMOS_NOTES_EXIT_0' in lines and self.app_evidence.count(b'"app_id": "okem-ui"') >= 2
                and screenshot.is_file() and not screenshot.is_symlink() and app_pixels(screenshot.read_bytes()))


class LockSession(AppSession):
    script = LOCK_SCRIPT

    def __init__(self, credentials, nonce, output):
        super().__init__(credentials, nonce, output)
        self.lock_phase = 'ready'
        self.polls = 0

    def capture(self, text):
        lines = text.replace(b'\r', b'').split(b'\n')
        if self.lock_phase == 'crash-ready' and self.polls >= 8 and b'OKEMOS_CRASH_READY' not in lines:
            self.lock_phase = 'diagnostic-crash'
            return b"cat /data/home/okemo/lock.log; busybox stat -c '%a %u %g %n' /usr/bin/unix_chkpwd /etc/shadow /usr/bin/swaylock; kill -9 $(cat /data/home/okemo/locker-pid); sleep 8; printf '\nOKEMOS_VTDUMP_BEGIN\n'; cat /data/home/okemo/vt-probe.log; printf '\nOKEMOS_VTDUMP_END\n'\n"
        if self.lock_phase == 'diagnostic-crash':
            self.qmp.call('screendump', {'filename': 'diagnostic-abandoned.ppm'})
            self.qmp.close()
            self.qmp = None
            self.state = 'shutdown'
            return b'cat /data/home/okemo/lock.log; cat /data/home/okemo/vt-probe.log; poweroff\n'
        if self.lock_phase == 'ready' and b'OKEMOS_LOCK_READY' in lines:
            self.qmp.call('screendump', {'filename': 'locked.ppm'})
            self.qmp.type('wrong-password\n')
            self.lock_phase = 'wrong'
        elif self.lock_phase == 'wrong' and b'OKEMOS_WRONG_REJECTED' in lines:
            self.qmp.call('screendump', {'filename': 'wrong-password.ppm'})
            self.qmp.type(self.credentials['user_password'] + '\n')
            self.lock_phase = 'crash-ready'
        elif self.lock_phase == 'crash-ready' and b'OKEMOS_CRASH_READY' in lines:
            self.lock_phase = 'crash'
            return b"touch /data/home/okemo/kill-lock; sleep 4; printf '\nOKEMOS_VTDUMP_BEGIN\n'; cat /data/home/okemo/vt-probe.log; printf '\nOKEMOS_VTDUMP_END\n'\n"
        elif self.lock_phase == 'crash' and b'OKEMOS_CRASH_DONE' in lines:
            self.qmp.call('screendump', {'filename': 'abandoned.ppm'})
            self.qmp.close()
            self.qmp = None
            self.state = 'shutdown'
            return b"cat /data/home/okemo/lock.log; sleep 18; cat /data/home/okemo/vt-probe.log; poweroff\n"
        self.polls += 1
        if self.polls > 35:
            self.error = 'Guest lock evidence timeout'
            self.state = 'shutdown'
            self.qmp.close()
            self.qmp = None
            return b'cat /data/home/okemo/lock.log; poweroff\n'
        return b"sleep 2; printf '\nOKEMOS_VTDUMP_BEGIN\n'; cat /data/home/okemo/vt-probe.log; printf '\nOKEMOS_VTDUMP_END\n'\n"

    def accepted(self):
        # VT acceptance plus full lock evidence; AppSession's two-window gate is separate.
        return VTSession.accepted(self) and lock_evidence(self.buffer)
