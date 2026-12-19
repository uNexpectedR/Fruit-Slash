#!/usr/bin/env bash
# Build a game's verifier natively and to wasm32 (no imports), from the same rules source.
# usage: GAME_SRC="rules.cpp spec_entry.cpp" GAME_INC=dir NAME=mygame ./build.sh
# GK defaults to sdk/gk (gamekit layout). Standalone Peer Swarm sets GK=core/gk.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
SDK="$HERE/.."
GK=${GK:-$SDK/gk}
if [ ! -f "$GK/record.cpp" ]; then
  echo "gk/record.cpp not under GK=$GK (set GK to the vendored sdk/gk or core/gk)" >&2
  exit 1
fi
NJ=${JSON_INCLUDE:-}
if [ -z "$NJ" ] || [ ! -f "$NJ/nlohmann/json.hpp" ]; then
  NJ=${TMPDIR:-/tmp}/nlohmann-inc
  if [ ! -f "$NJ/nlohmann/json.hpp" ]; then
    mkdir -p "$NJ/nlohmann"
    curl -fsSL -o "$NJ/nlohmann/json.hpp" https://github.com/nlohmann/json/releases/download/v3.11.3/json.hpp
  fi
fi
WCC=${WASM_CXX:-$(nix build --no-link --print-out-paths nixpkgs#pkgsCross.wasi32.stdenv.cc)/bin/wasm32-unknown-wasip1-clang++}
LLD=${LLD_BIN:-$(nix build --no-link --print-out-paths nixpkgs#lld_21)/bin}
export PATH="$LLD:$PATH"
CXXLIB=${WASM_CXXLIB:-$(nix build --no-link --print-out-paths nixpkgs#pkgsCross.wasi32.llvmPackages_21.libcxx)/lib}
OUT=${OUT:-out}
mkdir -p "$OUT"
SRC="$HERE/verify_json.cpp $GK/record.cpp $GAME_SRC"
INC="-I$GK -I$HERE -I$GAME_INC -I$NJ"
g++ -O2 -std=c++17 -Wall $INC $SRC "$HERE/native_main.cpp" -o "$OUT/$NAME-verify-native"
"$WCC" -O2 -std=c++17 -fno-exceptions -DJSON_NOEXCEPTION -DNDEBUG $INC \
    -mexec-model=reactor -L"$CXXLIB" -Wl,--no-entry -Wl,--strip-all -Wl,--initial-memory=1048576 -Wl,--max-memory=67108864 \
    $SRC "$HERE/abi.cpp" -o "$OUT/$NAME-verifier.wasm"
if command -v sha256sum >/dev/null 2>&1; then sha256sum "$OUT/$NAME-verifier.wasm"
else shasum -a 256 "$OUT/$NAME-verifier.wasm"
fi
