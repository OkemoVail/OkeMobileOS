#!/usr/bin/env python3
"""Buildroot post-fakeroot hook for authenticated, serial-only rescue access."""
import json
import sys
from pathlib import Path
from okemos_build.accounts import apply_accounts
from okemos_build.paths import owned_path

root = Path(__file__).resolve().parents[1]
target = Path(sys.argv[1])
output = owned_path(root, 'build/okemos-x86_64', 'working-os-foundation')
if not target.is_relative_to(output / 'build/buildroot-fs'):
    raise SystemExit('Refusing target outside owned filesystem staging')
credentials = owned_path(root, 'build/okemos-vm', 'working-os-foundation') / 'credentials.json'
if credentials.is_symlink() or credentials.stat().st_mode & 0o077:
    raise SystemExit('Credentials must be local mode0600 regular input')
apply_accounts(target, json.loads(credentials.read_text()))
