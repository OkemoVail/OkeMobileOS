"""Prevent source/host observations from becoming false guest acceptance."""
from pathlib import Path

REQUIRED = ("target-qt-api", "shell-qml-load", "accelerated-rendering", "two-client-window-activation",
            "enforced-session-lock", "browser-https-download", "file-manager-open", "stationary-frame-submission")


def validate_compatibility(report: dict, evidence_root: Path) -> list[str]:
    errors = []
    if report.get("schema_version") != 1 or report.get("decision") not in ("blocked", "ready-for-integration"):
        return ["Invalid compatibility schema or decision"]
    checks = report.get("checks", [])
    names = set()
    for check in checks:
        name = check.get("name")
        if name in names or name not in REQUIRED:
            errors.append("Invalid or duplicate check")
        names.add(name)
        status = check.get("status")
        if status not in ("passed", "failed", "not-run"):
            errors.append(f"{name} invalid status")
        if status == "passed":
            if check.get("environment") != "guest":
                errors.append(f"{name} requires guest evidence")
            relative = check.get("evidence_path")
            path = evidence_root / relative if isinstance(relative, str) else None
            if (path is None or Path(relative).is_absolute() or ".." in Path(relative).parts
                    or not path.resolve().is_relative_to(evidence_root.resolve())
                    or not path.is_file() or path.stat().st_size == 0):
                errors.append(f"{name} has no evidence")
        elif report["decision"] == "ready-for-integration":
            errors.append(f"{name} not passed")
    if report["decision"] == "ready-for-integration":
        errors.extend(f"{name} missing" for name in REQUIRED if name not in names)
    return errors
