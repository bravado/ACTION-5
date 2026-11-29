#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
workspace="$(mktemp -d)"
trap 'rm -rf "$workspace"' EXIT
mkdir -p "$workspace/addons"
if [[ -n "${ADDON_ARCHIVE:-}" ]]; then
    unzip -q "$ADDON_ARCHIVE" -d "$workspace"
else
    cp -R "$root/addons/action5" "$workspace/addons/action5"
fi
cp "$root/tests/fixtures/blank_project/project.godot" "$workspace/project.godot"
cp "$root/tests/fixtures/blank_project/"{smoke.gd,example.gd,example.tscn} "$workspace/"
godot_bin="${GODOT:-godot}"
python_bin="${PYTHON:-python3}"
"$godot_bin" --headless --path "$workspace" --import >"$workspace/import.log" 2>&1 || { cat "$workspace/import.log"; exit 1; }
"$python_bin" "$root/tools/check_godot_log.py" "$workspace/import.log"
"$godot_bin" --headless --path "$workspace" --script res://smoke.gd >"$workspace/smoke.log" 2>&1 || { cat "$workspace/smoke.log"; exit 1; }
"$python_bin" "$root/tools/check_godot_log.py" "$workspace/smoke.log"
grep -q ACTION5_BLANK_ADDON_OK "$workspace/smoke.log"
echo ACTION5_BLANK_ADDON_OK
