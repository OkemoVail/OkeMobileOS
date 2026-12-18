"""Serial authentication state machine; marker lines must be actual output."""
import re


class ConsoleSession:
    def __init__(self, credentials: dict, nonce: str, readback: bool, reboot: bool = False):
        if not re.fullmatch(r'[a-zA-Z0-9_-]+', nonce):
            raise ValueError('Invalid data nonce')
        self.credentials = credentials
        self.nonce = nonce
        self.readback = readback
        self.state = 'user-login'
        self.buffer = b''
        self.user_verified = False
        self.rescue_verified = False
        self.powered_off = False
        self.error = None
        self.reboot = reboot
        self.restarted = False
        self.boot_ids = []

    def feed(self, data: bytes) -> bytes:
        self.buffer += data
        text = self.buffer
        if b'Login incorrect' in text or b'Kernel panic' in text:
            self.error = 'Authentication failed' if b'Login incorrect' in text else 'Kernel panic'
            return b''
        lines = text.replace(b'\r', b'').split(b'\n')
        if b'OKEMOS_USER_1000' in lines and ('OKEMOS_DATA_' + self.nonce).encode() in lines and b'OKEMOS_ROOT_RO' in lines:
            self.user_verified = True
        if b'OKEMOS_RESCUE_0' in lines and b'OKEMOS_PID1_systemd' in lines:
            self.rescue_verified = True
            for line in lines:
                match = re.fullmatch(rb'OKEMOS_BOOTID_([a-f0-9-]{32,36})', line)
                if match and match[1].decode() not in self.boot_ids:
                    self.boot_ids.append(match[1].decode())
        if self.reboot and not self.restarted and self.state == 'restart' and b'reboot: Restarting system' in text:
            self.restarted = True
            self.readback = True
            self.user_verified = False
            self.rescue_verified = False
            self.state = 'user-login'
            self.buffer = b''
            return b''
        if b'reboot: Power down' in text:
            self.powered_off = True
        command = b''
        if self.state in ('user-login', 'rescue-login') and b'login:' in text:
            rescue = self.state == 'rescue-login'
            self.state = 'rescue-password' if rescue else 'user-password'
            command = b'root\n' if rescue else b'okemo\n'
        elif self.state in ('user-password', 'rescue-password') and b'Password:' in text:
            rescue = self.state == 'rescue-password'
            self.state = 'rescue-shell' if rescue else 'user-shell'
            command = (self.credentials['rescue_password' if rescue else 'user_password'] + '\n').encode()
        elif self.state == 'user-shell' and re.search(rb'\$\s*$', text):
            self.state = 'user-check'
            data_cmd = (f'test "$(cat /data/home/okemo/probe-nonce)" = "{self.nonce}"' if self.readback else
                        f'printf "%s\\n" "{self.nonce}" > /data/home/okemo/probe-nonce && sync')
            command = ("printf '\\nOKEMOS_USER_%s\\n' \"$(id -u)\"; " + data_cmd +
                       f" && printf '\\nOKEMOS_DATA_%s\\n' '{self.nonce}'; "
                       "awk '$2==\"/\" && $4 ~ /(^|,)ro(,|$)/ {print \"OKEMOS_ROOT_RO\"}' /proc/mounts\n").encode()
        elif self.state == 'user-check' and self.user_verified:
            self.state = 'rescue-login'
            command = b'exit\n'
        elif self.state == 'rescue-shell' and re.search(rb'#\s*$', text):
            restarting = self.reboot and not self.restarted
            self.state = 'restart' if restarting else 'shutdown'
            command = b"printf '\\nOKEMOS_RESCUE_%s\\n' \"$(id -u)\"; printf 'OKEMOS_PID1_%s\\n' \"$(cat /proc/1/comm)\"; printf 'OKEMOS_BOOTID_%s\\n' \"$(cat /proc/sys/kernel/random/boot_id)\"; uname -a; cat /etc/os-release; "
            command += b'reboot\n' if restarting else b'poweroff\n'
        if command:
            self.buffer = b''
        return command

    def accepted(self) -> bool:
        return (self.user_verified and self.rescue_verified and self.powered_off and self.error is None
                and (not self.reboot or self.restarted and len(self.boot_ids) == 2))
