#!/usr/bin/env bash
# Rules tests (no Qt, no Logos SDK): integers, three lives, replay, give-up.
set -euo pipefail
cd "$(dirname "$0")/.."
NJ=${JSON_INCLUDE:-${TMPDIR:-/tmp}/nlohmann-inc}
if [ ! -f "$NJ/nlohmann/json.hpp" ]; then
  mkdir -p "$NJ/nlohmann"
  curl -fsSL -o "$NJ/nlohmann/json.hpp" https://github.com/nlohmann/json/releases/download/v3.11.3/json.hpp
fi
OUT=${TMPDIR:-/tmp}/fruit_slash_test
g++ -O2 -std=c++17 -Wall -Wextra -Isrc -Igk -I"$NJ" \
    test/game_test.cpp src/fruit_slash.cpp gk/record.cpp \
    -o "$OUT"
"$OUT" "$@"
