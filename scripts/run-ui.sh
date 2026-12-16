#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
if ! command -v cmake >/dev/null 2>&1; then
    echo 'cmake and Qt 6.5+ Quick/QuickControls2 development packages are required.' >&2
    exit 1
fi
cmake -S "$ROOT/ui" -B "$ROOT/ui/build" -DCMAKE_BUILD_TYPE=RelWithDebInfo
cmake --build "$ROOT/ui/build" --parallel "${UI_BUILD_JOBS:-2}"
exec "$ROOT/ui/build/okem-ui" "$@"
