#!/usr/bin/env bash
# Verify that every committed .txt level matches its levels_src/*.tscn source.
set -euo pipefail

GODOT="${GODOT:-godot}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

cd "$ROOT"

# Ensure imported resources exist (needed to instantiate authored scenes).
"$GODOT" --headless --path . --editor --quit >/dev/null 2>&1 || true

"$GODOT" --headless --path . --script res://tools/level_cli.gd -- check
