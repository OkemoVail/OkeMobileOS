#!/usr/bin/env python3
"""Report provenance or reverify/reuse the explicitly staged pinned source."""
import argparse
import hashlib
import json
from pathlib import Path
from okemos_build.paths import owned_path
from okemos_build.resources import measure_resources, validate_budget
from okemos_build.source import verify_release_statement, stage_source


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--manifest", type=Path, default=Path(__file__).resolve().parents[1] / "manifests/buildroot-source.json")
    parser.add_argument("--budget", type=Path)
    parser.add_argument("--download", action="store_true")
    parser.add_argument("--extract", action="store_true")
    args = parser.parse_args()
    report = json.loads(args.manifest.read_text())
    if args.download:
        parser.error("New acquisition remains blocked; --extract can verify/reuse existing inputs")
    if args.extract:
        if args.budget is None:
            parser.error("Explicit budget required for extraction")
        root = Path(__file__).resolve().parents[1]
        try:
            validate_budget(measure_resources(root), json.loads(args.budget.read_text()))
            owned_path(root, "build/okemos-downloads", "working-os-foundation")
            archive = root / report["archive_path"]
            if archive.is_symlink() or not archive.is_file():
                raise ValueError("Missing regular archive")
            digest = verify_release_statement(Path(report["statement_path"]), Path(report["keyring_path"]),
                                              report["signer_fingerprint"], archive.name)
            with archive.open("rb") as stream:
                if hashlib.file_digest(stream, "sha256").hexdigest() != digest or digest != report["sha256"]:
                    raise ValueError("Archive does not match signed pin")
            container = owned_path(root, "sources/buildroot-" + report["candidate_release"],
                                   "working-os-foundation", create=True)
            tree = container / "tree"
            if tree.is_symlink():
                raise ValueError("Symlinked source tree")
            if not tree.exists():
                stage_source(archive, container, "working-os-foundation", digest,
                             "buildroot-" + report["candidate_release"])
            report = {**report, "operation": "verified-archive-reused-tree"}
        except (OSError, ValueError, KeyError) as exc:
            parser.exit(1, str(exc) + "\n")
    print(json.dumps(report, indent=2))
    return 0 if report.get("status") in ("verified", "official-https-verified-staged") else 1


if __name__ == "__main__":
    raise SystemExit(main())
