"""Bounded non-root compositor diagnostic; never grants device permissions."""
from .console import ConsoleSession


class SwaySession(ConsoleSession):
    def __init__(self, credentials: dict, nonce: str):
        super().__init__(credentials, nonce, True)
        self.sway_started = False
        self.probe_output = b''

    def feed(self, data: bytes) -> bytes:
        self.probe_output += data
        lines = self.probe_output.replace(b'\r', b'').split(b'\n')
        if b'OKEMOS_SWAY_PROBE_BEGIN' in lines and b'Running compositor on wayland display' in self.probe_output:
            self.sway_started = True
        was = self.state
        command = super().feed(data)
        if was == 'user-shell' and self.state == 'user-check':
            command = (b"printf '\\nOKEMOS_SWAY_PROBE_BEGIN\\n'; id; sway --version; "
                       b"printf 'SESSION=%s RUNTIME=%s\\n' \"$XDG_SESSION_ID\" \"$XDG_RUNTIME_DIR\"; loginctl list-sessions --no-pager; "
                       b"printf 'output * bg #202020 solid_color\\n' > /data/home/okemo/probe-sway.conf; "
                       b"LIBGL_ALWAYS_SOFTWARE=1 WLR_RENDERER_ALLOW_SOFTWARE=1 LIBSEAT_BACKEND=logind "
                       b"sway -d -c /data/home/okemo/probe-sway.conf & p=$!; (sleep 12; kill \"$p\" 2>/dev/null) & timer=$!; wait \"$p\"; rc=$?; kill \"$timer\" 2>/dev/null; "
                       b"printf '\\nOKEMOS_SWAY_PROBE_END_%s\\n' \"$rc\"; " + command)
        return command

    def accepted(self) -> bool:
        return self.sway_started and super().accepted()
