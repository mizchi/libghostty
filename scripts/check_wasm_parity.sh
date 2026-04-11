#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"

"$ROOT_DIR/scripts/fetch_ghostty_vt_wasm.sh"

cd "$ROOT_DIR"
moon test --target wasm --build-only wasm_integration_wbtest.mbt
moon test --target wasm-gc --build-only wasm_integration_wbtest.mbt
node "$ROOT_DIR/scripts/check_wasm_parity.mjs"
