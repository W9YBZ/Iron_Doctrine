#!/usr/bin/env bash
set -euo pipefail

GODOT_BIN="${GODOT_BIN:-godot4}"

if ! command -v "$GODOT_BIN" >/dev/null 2>&1; then
  printf 'Godot binary not found: %s\n' "$GODOT_BIN" >&2
  exit 127
fi

"$GODOT_BIN" --version

