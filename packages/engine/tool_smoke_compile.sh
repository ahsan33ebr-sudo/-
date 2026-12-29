#!/usr/bin/env bash
# Validates, remaps and compiles every smoke project (projects/smoke/*.json) for ONE board.
# Usage: tool_smoke_compile.sh [boardId]        (default: arduino_uno)
# The FQBN comes from boards/<boardId>.json. Needs that board's core installed.
# Output: /tmp/mx_<boardId>/results.json and the per-board summary. Compiles run serially
# unless MX_JOBS is set.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
export PATH="$HOME/dart-sdk/bin:$PATH"
BOARD="${1:-arduino_uno}"
if [ ! -f "$ROOT/boards/$BOARD.json" ]; then
  echo "unknown board: $BOARD (no boards/$BOARD.json)"; exit 2
fi
OUT="/tmp/mx_$BOARD"
rm -rf "$OUT"
(cd "$ROOT" && dart run bin/mbmatrix.dart "$OUT" "$BOARD") || { echo "FAIL generate $BOARD"; exit 1; }
python3 "$ROOT/tool_block_matrix.py" "$OUT" "$BOARD"
