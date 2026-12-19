#!/usr/bin/env bash
# Peer Swarm verifier: native + wasm32 from the rules source (sdk/wasm/build.sh).
set -euo pipefail
cd "$(dirname "$0")"
ROOT="$(cd .. && pwd)"
GAME_SRC="$ROOT/core/src/game.cpp $ROOT/core/src/sim.cpp $PWD/spec_entry.cpp" \
GAME_INC="$ROOT/core/src" \
GK="$ROOT/core/gk" \
NAME=peer-swarm \
OUT=${OUT:-$PWD/out} \
  "$ROOT/sdk/wasm/build.sh"
