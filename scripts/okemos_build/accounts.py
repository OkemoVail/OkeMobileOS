"""Locally generated console credentials; never print secrets or copy host accounts."""
import json
import os
import secrets
import subprocess
from pathlib import Path
from .build import open_output
from .source import open_directory


def prepare_credentials(path: Path, mkpasswd: Path) -> None:
    data = {}
    for name in ('user', 'rescue'):
        password = secrets.token_urlsafe(24)
        result = subprocess.run([str(mkpasswd), '-m', 'sha-512', '-s'], input=password + '\n',
                                capture_output=True, text=True, check=True)
        data[name + '_password'] = password
        data[name + '_hash'] = result.stdout.strip()
    parent = open_directory(path.parent)
    try:
        fd = os.open(path.name, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600, dir_fd=parent)
    finally:
        os.close(parent)
    with os.fdopen(fd, 'w') as f:
        json.dump(data, f)


def apply_accounts(target: Path, data: dict) -> None:
    for name in ('user_hash', 'rescue_hash'):
        value = data[name]
        if not value.startswith('$6$') or any(c in value for c in ':\n\r '):
            raise ValueError('Require salted SHA512 credential hash')
    etc = target / 'etc'
    # Reject links before reading account files; all writes use anchored no-follow opens.
    for name in ('passwd', 'shadow', 'group'):
        if (etc / name).is_symlink():
            raise ValueError('Symlinked account database')
    passwd = [x for x in (etc / 'passwd').read_text().splitlines() if not x.startswith('okemo:')]
    shadow = [x for x in (etc / 'shadow').read_text().splitlines() if not x.startswith(('root:', 'okemo:'))]
    group = [x for x in (etc / 'group').read_text().splitlines() if not x.startswith('okemo:')]
    passwd.append('okemo:x:1000:1000:okemOS user:/data/home/okemo:/bin/sh')
    # Day zero means forced password rotation to PAM; day one avoids that
    # without making image account initialization depend on the host clock.
    shadow.extend(['root:' + data['rescue_hash'] + ':1:0:99999:7:::',
                   'okemo:' + data['user_hash'] + ':1:0:99999:7:::'])
    group.append('okemo:x:1000:')
    for name, text in [('passwd', '\n'.join(passwd) + '\n'), ('shadow', '\n'.join(shadow) + '\n'),
                       ('group', '\n'.join(group) + '\n'), ('securetty', 'ttyS0\n')]:
        with open_output(etc, name) as f:
            os.fchmod(f.fileno(), 0o600 if name == 'shadow' else 0o644)
            f.write(text.encode())
