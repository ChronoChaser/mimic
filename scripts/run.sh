#!/usr/bin/env bash
# Run the Mimic build from the repository root.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
exe="${MIMIC_EXE:-$root/build/mimic}"
if [[ ! -x "$exe" ]]; then
  echo "Mimic executable not found: $exe" >&2
  echo "Build it with: cmake -S \"$root\" -B \"$root/build\" -G Ninja && cmake --build \"$root/build\" -j" >&2
  exit 1
fi
exec "$exe" "$@"
