#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

VERSION="$(tr -d '[:space:]' < "$ROOT/VERSION")"

if [[ ! -x "$ROOT/bin/macos/arm64/rzn-apple-foundation" ]]; then
  "$ROOT/scripts/build.sh"
fi

OUT_DIR="$ROOT/dist/plugins/apple-foundation-runtime/$VERSION/macos_arm64"
STAGE="$ROOT/.build/plugin-stage/apple-foundation-runtime"
rm -rf "$STAGE"
mkdir -p "$STAGE/bin/macos/arm64" "$STAGE/resources" "$OUT_DIR"

cp "$ROOT/bin/macos/arm64/rzn-apple-foundation" "$STAGE/bin/macos/arm64/rzn-apple-foundation"
cp -R "$ROOT/resources/llm_providers" "$STAGE/resources/llm_providers"
cp -R "$ROOT/resources/systems" "$STAGE/resources/systems"
cp "$ROOT/README.md" "$STAGE/README.md"

python3 "$ROOT/scripts/render-plugin-manifest.py" "$STAGE" > "$STAGE/plugin.json"

if [[ -f "${RZN_PLUGIN_SIG_FILE:-}" ]]; then
  cp "$RZN_PLUGIN_SIG_FILE" "$STAGE/plugin.sig"
else
  printf '%s\n' "plugin.sig not written. Sign plugin.json with the publisher toolchain before installing in rznapp." >&2
fi

(
  cd "$STAGE"
  zip -qr "$OUT_DIR/apple-foundation-runtime-$VERSION-macos_arm64.zip" .
)

echo "Packaged $OUT_DIR/apple-foundation-runtime-$VERSION-macos_arm64.zip"
