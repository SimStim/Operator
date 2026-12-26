#!/usr/bin/env bash
# Local/CI gate: core + UI tests, level verification, free/paid PCK dry-run
# exports and artifact isolation scans. Works without Android templates.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

GODOT="${GODOT:-godot}"
python3 tools/generate_export_presets.py
mkdir -p build

# Fresh checkouts have no gitignored .godot/imported cache; import textures/fonts
# before loading scripts that preload them (e.g. AssetArt).
"$GODOT" --headless --path . --import

"$GODOT" --headless --path . --script res://tests/run_tests.gd
"$GODOT" --headless --path . --script res://tests/run_ui_tests.gd
"$GODOT" --headless --path . --script res://tools/validate_levels.gd

"$GODOT" --headless --path . --export-pack "Android Free Debug" build/operator-free-dry-run.pck
python3 tools/scan_artifact.py build/operator-free-dry-run.pck --edition free

"$GODOT" --headless --path . --export-pack "Android Paid Debug" build/operator-paid-dry-run.pck
python3 tools/scan_artifact.py build/operator-paid-dry-run.pck --edition paid
