#!/usr/bin/env bash
# Local Arcade gate for this standalone repo (not games/NAME inside gamekit).
# 1. rules tests (replay, score hook)
# 2. verifier native + wasm32
# 3. native vs wasm on a short recorded vector (sdk/wasm/compare.js)
# Does not run sdk/vendor.sh --check (that needs a gamekit checkout).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
N="${1:-6}"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
echo "== peer-swarm: tests"
WRITE_VECTORS="$TMP/vectors.json" "$ROOT/core/test/run.sh" "$N"
echo "== peer-swarm: verifier"
OUT="$TMP/out" "$ROOT/verifier/build.sh" | tail -5
echo "== peer-swarm: native vs wasm"
NODE="${NODE:-node}"
"$NODE" "$ROOT/sdk/wasm/compare.js" \
  "$TMP/out/peer-swarm-verifier.wasm" \
  "$TMP/out/peer-swarm-verify-native" \
  "$TMP/vectors.json"
if [ -f "$ROOT/verifier/vectors.json" ]; then
  echo "== peer-swarm: native vs wasm (committed vectors)"
  "$NODE" "$ROOT/sdk/wasm/compare.js" \
    "$TMP/out/peer-swarm-verifier.wasm" \
    "$TMP/out/peer-swarm-verify-native" \
    "$ROOT/verifier/vectors.json" | tail -1
fi
echo "== peer-swarm: local checks passed"
