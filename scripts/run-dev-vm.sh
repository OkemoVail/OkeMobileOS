#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
export LD_LIBRARY_PATH="$ROOT/vm/prefix/usr/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
exec python3 "$ROOT/vm/run.py" "$@"
