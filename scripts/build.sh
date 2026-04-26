#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

swift build -c release

mkdir -p "$ROOT/bin/macos/arm64"
cp "$ROOT/.build/release/rzn-apple-foundation" "$ROOT/bin/macos/arm64/rzn-apple-foundation"
chmod 755 "$ROOT/bin/macos/arm64/rzn-apple-foundation"

echo "Built $ROOT/bin/macos/arm64/rzn-apple-foundation"
