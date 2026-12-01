#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"

"$ROOT_DIR/scripts/fetch_ghostty_vt_wasm.sh"

cd "$ROOT_DIR"
case "$(uname -s)" in
  Darwin) library=.runtime/libghostty-vt.dylib; native_flags=(-dynamiclib) ;;
  Linux) library=.runtime/libghostty-vt.so; native_flags=(-shared -fPIC) ;;
  *) echo "Unsupported native parity platform: $(uname -s)" >&2; exit 1 ;;
esac
"${CC:-cc}" "${native_flags[@]}" mock_libghostty_vt.c -o "$library"
LIBGHOSTTY_VT_TEST_LIBRARY="$library" moon test --target native native_integration_test.mbt
moon test --target js js_integration_test.mbt

echo "native/js parity checks passed"
