#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"

"$ROOT_DIR/scripts/fetch_ghostty_vt_wasm.sh"

cd "$ROOT_DIR"
moon test --target native native_integration_test.mbt
moon test --target js js_integration_test.mbt

echo "native/js parity checks passed"
