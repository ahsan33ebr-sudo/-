#!/usr/bin/env bash
# Copies the single source-of-truth block/board/example files into the Flutter app's assets.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
A="$ROOT/app/assets"
mkdir -p "$A/blocks" "$A/boards" "$A/projects"
rm -f "$A/blocks/"*.json "$A/boards/"*.json "$A/projects/"*.json
cp "$ROOT/packages/engine/blocks/"*.json "$A/blocks/"
cp "$ROOT/packages/engine/boards/"*.json "$A/boards/"
cp "$ROOT/projects/blink_uno.json" "$ROOT/projects/lm35_fan_uno.json" "$ROOT/projects/if_math_uno.json" "$A/projects/"
python3 - "$A" <<'PY'
import json, os, sys
a = sys.argv[1]
json.dump(sorted(f for f in os.listdir(f"{a}/blocks") if f != "index.json"), open(f"{a}/blocks/index.json", "w"))
json.dump(sorted(f for f in os.listdir(f"{a}/boards") if f != "index.json"), open(f"{a}/boards/index.json", "w"))
names = {
  "blink_uno.json": ("چشمک‌زن روی پایه ۱۳", "Blink on pin 13"),
  "lm35_fan_uno.json": ("LM35 و فن (مقایسه با آستانه)", "LM35 fan (threshold)"),
  "if_math_uno.json": ("دکمه، If و ضرب", "Button, If and multiply"),
}
ex = [{"file": f, "name_fa": names[f][0], "name_en": names[f][1]} for f in sorted(names)]
json.dump(ex, open(f"{a}/projects/index.json", "w"), ensure_ascii=False)
PY
echo "synced: $(ls "$A/blocks" | wc -l) blocks, $(ls "$A/boards" | grep -vc "^index.json$") boards, $(ls "$A/projects" | wc -l) project files"
