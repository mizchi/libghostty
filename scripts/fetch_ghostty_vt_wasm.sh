#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
OUT_DIR="$ROOT_DIR/.runtime"
OUT_WASM="$OUT_DIR/ghostty-vt.wasm"
UPSTREAM_WASM="${LIBGHOSTTY_VT_WASM_SRC:-}"
UPSTREAM_GHOSTTY_DIR="${LIBGHOSTTY_VT_GHOSTTY_SRC:-$ROOT_DIR/../restty/reference/ghostty}"
MOCK_MANIFEST="$ROOT_DIR/tools/mock_ghostty_vt_wasm/Cargo.toml"
MOCK_TARGET_DIR="$OUT_DIR/cargo-target"
MOCK_WASM="$MOCK_TARGET_DIR/wasm32-unknown-unknown/release/mock_ghostty_vt_wasm.wasm"
CARGO_BIN="${CARGO_BIN:-$HOME/.cargo/bin/cargo}"
RUSTC_BIN="${RUSTC_BIN:-$HOME/.cargo/bin/rustc}"
CONTAINER_BIN="${CONTAINER_BIN:-container}"
CONTAINER_IMAGE="${LIBGHOSTTY_VT_CONTAINER_IMAGE:-docker.io/library/debian:bookworm}"
ZIG_VERSION="${LIBGHOSTTY_VT_ZIG_VERSION:-0.15.2}"
HOST_UID="$(id -u)"
HOST_GID="$(id -g)"

case "$(uname -m)" in
  arm64|aarch64)
    ZIG_ARCHIVE_ARCH="aarch64"
    ;;
  x86_64|amd64)
    ZIG_ARCHIVE_ARCH="x86_64"
    ;;
  *)
    ZIG_ARCHIVE_ARCH=""
    ;;
esac

mkdir -p "$OUT_DIR"

if [[ "${1:-}" != "--force" && -f "$OUT_WASM" ]]; then
  echo "using cached wasm: $OUT_WASM"
  exit 0
fi

if [[ -n "$UPSTREAM_WASM" && -f "$UPSTREAM_WASM" ]]; then
  cp "$UPSTREAM_WASM" "$OUT_WASM"
  echo "copied upstream wasm: $UPSTREAM_WASM -> $OUT_WASM"
  exit 0
fi

if \
  [[ -n "$ZIG_ARCHIVE_ARCH" ]] && \
  [[ -d "$UPSTREAM_GHOSTTY_DIR" ]] && \
  command -v "$CONTAINER_BIN" >/dev/null 2>&1
then
  ZIG_ARCHIVE="zig-${ZIG_ARCHIVE_ARCH}-linux-${ZIG_VERSION}.tar.xz"
  ZIG_URL="https://ziglang.org/download/${ZIG_VERSION}/${ZIG_ARCHIVE}"
  echo "building upstream ghostty-vt.wasm with apple/container"
  if "$CONTAINER_BIN" run --rm \
    --cpus 6 \
    --memory 8g \
    --env "DEBIAN_FRONTEND=noninteractive" \
    --volume "$UPSTREAM_GHOSTTY_DIR:/src" \
    --volume "$OUT_DIR:/runtime" \
    "$CONTAINER_IMAGE" \
    bash -lc "set -euxo pipefail
apt-get update
apt-get install -y curl xz-utils ca-certificates
cd /tmp
curl -fL '$ZIG_URL' -o zig.tar.xz
tar -xf zig.tar.xz
export PATH=\"/tmp/zig-${ZIG_ARCHIVE_ARCH}-linux-${ZIG_VERSION}:\$PATH\"
zig version
mkdir -p /runtime/zig-cache/local /runtime/zig-cache/global /runtime/ghostty-prefix
cd /src
zig build -Demit-lib-vt -Dtarget=wasm32-freestanding -Doptimize=ReleaseSmall --cache-dir /runtime/zig-cache/local --global-cache-dir /runtime/zig-cache/global --prefix /runtime/ghostty-prefix
cp /runtime/ghostty-prefix/bin/ghostty-vt.wasm /runtime/ghostty-vt.wasm
chown -R $HOST_UID:$HOST_GID /runtime/ghostty-vt.wasm /runtime/ghostty-prefix /runtime/zig-cache"
  then
    echo "built upstream wasm with apple/container: $OUT_WASM"
    exit 0
  fi
  echo "apple/container build failed; falling back"
fi

if [[ -f "$UPSTREAM_GHOSTTY_DIR/zig-out/bin/ghostty-vt.wasm" ]]; then
  cp "$UPSTREAM_GHOSTTY_DIR/zig-out/bin/ghostty-vt.wasm" "$OUT_WASM"
  echo "copied host-built upstream wasm: $UPSTREAM_GHOSTTY_DIR/zig-out/bin/ghostty-vt.wasm -> $OUT_WASM"
  exit 0
fi

echo "upstream ghostty-vt.wasm not available; building mock fallback"
CARGO_TARGET_DIR="$MOCK_TARGET_DIR" RUSTC="$RUSTC_BIN" "$CARGO_BIN" build \
  --manifest-path "$MOCK_MANIFEST" \
  --target wasm32-unknown-unknown \
  --release

cp "$MOCK_WASM" "$OUT_WASM"
echo "built mock wasm: $OUT_WASM"
