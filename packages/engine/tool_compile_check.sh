#!/usr/bin/env bash
# Generates every shipped example project and compiles it with arduino-cli (Uno, AVR).
# Requires: arduino-cli with the arduino:avr core installed (see README).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
export PATH="$HOME/dart-sdk/bin:$PATH"
CLI="${ARDUINO_CLI:-/home/user/tools/arduino-cli}"
OUT="$ROOT/../../out"
for name in blink_uno lm35_fan_uno if_math_uno; do
  dir="$OUT/$name"; mkdir -p "$dir"
  (cd "$ROOT" && dart run bin/mbgen.dart "../../projects/$name.json" "$dir/$name.ino" >/dev/null)
  cp "$dir/$name.ino" "$dir/$name/$name.ino" 2>/dev/null || { mkdir -p "$dir/$name"; cp "$dir/$name.ino" "$dir/$name/$name.ino"; }
  echo "== $name"
  "$CLI" compile --fqbn arduino:avr:uno "$dir/$name" | tail -2
done
