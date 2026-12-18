#!/usr/bin/env python3
"""Explicit, bounded custom OS build entry point."""
import argparse
import json
from pathlib import Path
from okemos_build.build import run_build
from okemos_build.paths import owned_path


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--action", choices=("configure", "build", "legal-info", "rebuild-session", "configure-graphics-core", "rebuild-login", "rebuild-renderer", "configure-qt", "rebuild-qt-deps", "configure-apps"), required=True)
    parser.add_argument("--budget", type=Path, required=True)
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[1]
    try:
        pin = json.loads((root / "manifests/buildroot-source.json").read_text())
        if pin["status"] != "official-https-verified-staged":
            raise ValueError("Buildroot source has not been staged")
        output = owned_path(root, "build/okemos-x86_64", "working-os-foundation", create=not args.dry_run)
        result = run_build(root, root / pin["source_path"], output, root / "configs/buildroot", args.action,
                           json.loads(args.budget.read_text()), args.dry_run)
        print(json.dumps(result, indent=2))
        return 0 if result["status"] in ("passed", "dry-run") else 1
    except (OSError, ValueError, KeyError) as exc:
        parser.exit(1, str(exc) + "\n")


if __name__ == "__main__":
    raise SystemExit(main())
