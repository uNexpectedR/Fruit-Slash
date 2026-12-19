#!/usr/bin/env bash
# Rules tests (no Qt, no Logos SDK): integers, replay, give-up, score hook.
set -euo pipefail
cd "$(dirname "$0")/.."
NJ=${JSON_INCLUDE:-${TMPDIR:-/tmp}/nlohmann-inc}
if [ ! -f "$NJ/nlohmann/json.hpp" ]; then
  mkdir -p "$NJ/nlohmann"
  curl -fsSL -o "$NJ/nlohmann/json.hpp" https://github.com/nlohmann/json/releases/download/v3.11.3/json.hpp
fi
OUT=${TMPDIR:-/tmp}/peer_swarm_test
g++ -O2 -std=c++17 -Wall -Wextra -pthread -Isrc -Igk -I"$NJ" \
    test/game_test.cpp src/game.cpp src/sim.cpp src/view.cpp src/duo.cpp gk/record.cpp \
    -o "$OUT"
"$OUT" "$@"
