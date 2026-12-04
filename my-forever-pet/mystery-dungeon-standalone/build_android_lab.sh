#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
GODOT_BIN="${GODOT_BIN:-godot}"
OUT="${1:-$ROOT/Kindria-Dungeon-Lab-V06-arm64.apk}"
python3 "$ROOT/verify_real_wall_assets.py" "$ROOT"
"$GODOT_BIN" --headless --path "$ROOT" --editor --import --quit 2>&1 | tee "$ROOT/import.log"
if grep -Ei 'SCRIPT ERROR|Parse Error|Failed to import|Error importing|^ERROR:' "$ROOT/import.log"; then exit 1; fi
"$GODOT_BIN" --headless --path "$ROOT" --script res://test_playable_lab.gd 2>&1 | tee "$ROOT/real-gameplay.log"
grep -E 'KINDRIA_LAB_REAL_ASSETS_PASS checks=[1-9][0-9]* REAL_ASSETS=true' "$ROOT/real-gameplay.log"
if grep -Ei 'SCRIPT ERROR|Parse Error|^ERROR:' "$ROOT/real-gameplay.log"; then exit 1; fi
"$GODOT_BIN" --headless --path "$ROOT" --export-debug 'Android Standalone Lab' "$OUT" 2>&1 | tee "$ROOT/export.log"
test -s "$OUT"
python3 - "$OUT" <<'PY'
import sys,zipfile
with zipfile.ZipFile(sys.argv[1]) as z:
 names=z.namelist(); assert any(n.startswith('lib/arm64-v8a/') and n.endswith('.so') for n in names)
 assert not any(n.startswith(('lib/armeabi-v7a/','lib/x86/','lib/x86_64/')) for n in names)
 assert z.testzip() is None
print('KINDRIA_APK_ARM64_CONTAINER_PASS')
PY
