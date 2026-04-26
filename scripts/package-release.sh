#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

BIN="$ROOT/bin/macos/arm64/rzn-apple-foundation"
if [[ ! -x "$BIN" ]]; then
  "$ROOT/scripts/build.sh"
fi

OUT_DIR="$ROOT/dist/release"
STAGE="$ROOT/.build/release-package/rzn-apple"
ASSET="rzn-apple-macos-arm64.tar.gz"

rm -rf "$STAGE"
mkdir -p "$STAGE" "$OUT_DIR"

cp "$BIN" "$STAGE/rzn-apple-foundation"
ln -s rzn-apple-foundation "$STAGE/rzn-apple"
cp "$ROOT/README.md" "$STAGE/README.md"
cp "$ROOT/LICENSE" "$STAGE/LICENSE"

(
  cd "$STAGE"
  tar -czf "$OUT_DIR/$ASSET" .
)

(
  cd "$OUT_DIR"
  shasum -a 256 "$ASSET" > "$ASSET.sha256"
)

echo "Packaged $OUT_DIR/$ASSET"
echo "Wrote $OUT_DIR/$ASSET.sha256"
