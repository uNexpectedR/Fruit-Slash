#!/usr/bin/env bash
# Copy the playable HTML game into qml/web/ so logos-module-builder
# packages it with the QML view (only the view directory is bundled).
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
dest="$root/qml/web"
mkdir -p "$dest"
cp -a "$root/index.html" "$root/game.js" "$root/input.js" "$root/physics.js" "$dest/"
echo "synced HTML game into qml/web/"
