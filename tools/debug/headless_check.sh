#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
LOG_DIR="$PROJECT_ROOT/.logs"
LOG_FILE="$LOG_DIR/headless_check.latest.log"
STDOUT_FILE="$LOG_DIR/headless_check.stdout.log"
GODOT_BIN="${GODOT_BIN:-godot4}"
VERBOSE="${VERBOSE:-0}"

mkdir -p "$LOG_DIR"

if ! command -v "$GODOT_BIN" >/dev/null 2>&1; then
  printf 'Godot binary not found: %s\n' "$GODOT_BIN" >&2
  exit 127
fi

CMD=(
  "$GODOT_BIN"
  --headless
  --path "$PROJECT_ROOT"
  --quit-after 5
  --log-file "$LOG_FILE"
)

if [[ "$VERBOSE" == "1" ]]; then
  CMD+=(--verbose)
fi

rm -f "$LOG_FILE" "$STDOUT_FILE"

printf 'Running headless smoke test with %s\n' "$GODOT_BIN"
"${CMD[@]}" >"$STDOUT_FILE" 2>&1

if rg -n "SCRIPT ERROR|ERROR:" "$LOG_FILE" "$STDOUT_FILE" >/dev/null 2>&1; then
  printf 'Headless smoke test failed. See:\n  %s\n  %s\n' "$LOG_FILE" "$STDOUT_FILE" >&2
  rg -n "SCRIPT ERROR|ERROR:" "$LOG_FILE" "$STDOUT_FILE" || true
  exit 1
fi

printf 'Headless smoke test passed.\n'
printf 'Log: %s\n' "$LOG_FILE"
printf 'Stdout: %s\n' "$STDOUT_FILE"

