"""Local measurements and user-approved first-stage limits, not reservations."""
import os
import shutil
from pathlib import Path

GIB = 1024 ** 3
CEILINGS = {"download_bytes": 5 * GIB, "workspace_bytes": 40 * GIB,
            "jobs": 4, "seconds": 7200}
RESERVES = {"min_memory_bytes": 6 * GIB, "min_free_bytes": 20 * GIB}


def measure_resources(workspace: Path) -> dict:
    memory = {}
    for line in Path("/proc/meminfo").read_text().splitlines():
        key, value = line.split(":", 1)
        memory[key] = value.strip().split()
    return {"free_bytes": shutil.disk_usage(workspace).free,
            "available_memory_bytes": int(memory["MemAvailable"][0]) * 1024,
            "logical_cpus": os.cpu_count() or 1}


def validate_budget(measured: dict, budget: dict) -> None:
    for key in CEILINGS | RESERVES:
        if type(budget.get(key)) is not int or budget[key] <= 0:
            raise ValueError(f"Missing or invalid budget: {key}")
    for key, ceiling in CEILINGS.items():
        if budget[key] > ceiling:
            raise ValueError(f"Budget exceeds approved ceiling: {key}")
    for key, reserve in RESERVES.items():
        if budget[key] < reserve:
            raise ValueError(f"Budget reduces required reserve: {key}")
    if measured["available_memory_bytes"] < budget["min_memory_bytes"]:
        raise ValueError("Insufficient available memory")
    if measured["free_bytes"] < budget["workspace_bytes"] + budget["min_free_bytes"]:
        raise ValueError("Insufficient disk space for budget plus reserve")
    if budget["jobs"] > measured["logical_cpus"]:
        raise ValueError("Concurrency exceeds available CPUs")
