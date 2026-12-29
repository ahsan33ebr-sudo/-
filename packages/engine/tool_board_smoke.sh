#!/usr/bin/env bash
# Validates, generates and compiles the per-board smoke projects in projects/smoke_boards/.
# The FQBN comes from the board package (boards/<id>.json). Needs the board's core installed.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
export PATH="$HOME/dart-sdk/bin:$PATH"
CLI="${ARDUINO_CLI:-/home/user/tools/arduino-cli}"
OUT="$ROOT/../../out/smoke_boards"
pass=0; fail=0
for f in "$ROOT"/../../projects/smoke_boards/*.json; do
  name="$(basename "$f" .json)"
  board="$(python3 -c "import json,sys;print(json.load(open(sys.argv[1]))['board'])" "$f")"
  fqbn="$(python3 -c "import json,sys;print(json.load(open(sys.argv[1]))['compiler']['fqbn'])" "$ROOT/boards/$board.json")"
  dir="$OUT/$name"; mkdir -p "$dir"
  if ! (cd "$ROOT" && dart run bin/mbgen.dart "$f" "$dir/$name.ino" > "$dir/validate.txt" 2>&1); then
    echo "FAIL validate $name"; cat "$dir/validate.txt"; fail=$((fail+1)); continue
  fi
  mkdir -p "$dir/sketch/$name"; cp "$dir/$name.ino" "$dir/sketch/$name/$name.ino"
  if "$CLI" compile --fqbn "$fqbn" "$dir/sketch/$name" > "$dir/compile.txt" 2>&1; then
    echo "OK   $name  $(grep -o 'Sketch uses [0-9]* bytes' "$dir/compile.txt")"; pass=$((pass+1))
  else
    echo "FAIL compile $name ($fqbn)"; tail -20 "$dir/compile.txt"; fail=$((fail+1))
  fi
done
echo "passed=$pass failed=$fail"
