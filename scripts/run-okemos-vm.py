#!/usr/bin/env python3
"""Observe a bounded source-built console guest, with no host devices/network."""
import argparse
import json
from pathlib import Path
from okemos_build.vm import run_probe

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--seconds', type=int, default=180)
    parser.add_argument('--acceptance', action='store_true')
    parser.add_argument('--readback', action='store_true')
    parser.add_argument('--reboot', action='store_true')
    parser.add_argument('--session-build', action='store_true')
    args = parser.parse_args()
    try:
        if (args.readback or args.reboot) and not args.acceptance:
            raise ValueError('--readback/--reboot requires --acceptance')
        result = run_probe(Path(__file__).resolve().parents[1], args.seconds, args.acceptance, args.readback, args.reboot, args.session_build)
    except (OSError, ValueError) as exc:
        parser.exit(1, str(exc) + '\n')
    print(json.dumps(result, indent=2))
    return 0 if result.get('accepted', result['boot_observed']) else 1

if __name__ == '__main__':
    raise SystemExit(main())
