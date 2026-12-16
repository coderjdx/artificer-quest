#!/usr/bin/env bash
set -euo pipefail
GODOT_BIN="/Users/michdeleon/Downloads/Godot.app/Contents/MacOS/Godot"
PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
exec "$GODOT_BIN" --path "$PROJECT_DIR" "$@"
