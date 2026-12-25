#!/usr/bin/env bash
# Build an Operator edition flavor and scan its artifact for compile-time
# free/paid isolation. Requires a Godot 4.8 binary and Android templates for
# Android exports.
#
# Usage:
#   GODOT=/path/to/godot tools/build_release.sh android-free [debug|release] [output]
#   GODOT=/path/to/godot tools/build_release.sh android-paid [debug|release] [output]
#
# Release keystore secrets are injected from environment variables:
#   OPERATOR_KEYSTORE_RELEASE, OPERATOR_KEYSTORE_RELEASE_USER,
#   OPERATOR_KEYSTORE_RELEASE_PASSWORD
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

GODOT="${GODOT:-godot}"
FLAVOR="${1:-}"
BUILD_KIND="${2:-debug}"
OUTPUT_PATH="${3:-}"

if [ "$FLAVOR" != "android-free" ] && [ "$FLAVOR" != "android-paid" ]; then
  echo "usage: $0 <android-free|android-paid> [debug|release] [output]" >&2
  exit 2
fi
if [ "$BUILD_KIND" != "debug" ] && [ "$BUILD_KIND" != "release" ]; then
  echo "build kind must be debug or release" >&2
  exit 2
fi

if [ "$FLAVOR" = "android-free" ]; then
  EDITION="free"
  if [ "$BUILD_KIND" = "debug" ]; then PRESET="Android Free Debug"; else PRESET="Android Free Release"; fi
  DEFAULT_OUT="build/operator-free-${BUILD_KIND}.apk"
else
  EDITION="paid"
  if [ "$BUILD_KIND" = "debug" ]; then PRESET="Android Paid Debug"; else PRESET="Android Paid Release"; fi
  DEFAULT_OUT="build/operator-paid-${BUILD_KIND}.apk"
fi
OUT="${OUTPUT_PATH:-$DEFAULT_OUT}"

python3 tools/generate_export_presets.py
mkdir -p "$(dirname "$OUT")"

if [ "$BUILD_KIND" = "debug" ]; then
  "$GODOT" --headless --path . --export-debug "$PRESET" "$OUT"
else
  "$GODOT" --headless --path . --export-release "$PRESET" "$OUT"
fi

python3 tools/scan_artifact.py "$OUT" --edition "$EDITION"
echo "Built $FLAVOR $BUILD_KIND -> $OUT"
