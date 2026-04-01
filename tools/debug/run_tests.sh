#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
LOG_DIR="$PROJECT_ROOT/.logs"
LOG_FILE="$LOG_DIR/test_runner.latest.log"
STDOUT_FILE="$LOG_DIR/test_runner.stdout.log"
REPORT_FILE="$LOG_DIR/test_results.json"
GODOT_BIN="${GODOT_BIN:-godot4}"

mkdir -p "$LOG_DIR"

if ! command -v "$GODOT_BIN" >/dev/null 2>&1; then
  printf 'Godot binary not found: %s\n' "$GODOT_BIN" >&2
  exit 127
fi

rm -f "$LOG_FILE" "$STDOUT_FILE"

printf 'Running GDScript tests with %s\n' "$GODOT_BIN"
"$GODOT_BIN" \
  --headless \
  --path "$PROJECT_ROOT" \
  --script "$PROJECT_ROOT/tools/debug/run_tests.gd" \
  --log-file "$LOG_FILE" \
  >"$STDOUT_FILE" 2>&1

if rg -n "SCRIPT ERROR|ERROR:" "$LOG_FILE" "$STDOUT_FILE" >/dev/null 2>&1; then
  printf 'GDScript tests failed. See:\n  %s\n  %s\n' "$LOG_FILE" "$STDOUT_FILE" >&2
  rg -n "SCRIPT ERROR|ERROR:" "$LOG_FILE" "$STDOUT_FILE" || true
  exit 1
fi

printf 'GDScript tests passed.\n'
printf 'Log: %s\n' "$LOG_FILE"
printf 'Stdout: %s\n' "$STDOUT_FILE"
printf 'Report: %s\n' "$REPORT_FILE"
