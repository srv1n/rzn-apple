#!/usr/bin/env bash
set -euo pipefail

REPO="${RZN_APPLE_REPO:-srv1n/rzn-apple}"
VERSION="${RZN_APPLE_VERSION:-latest}"
ASSET_URL="${RZN_APPLE_ASSET_URL:-}"
PREFIX="${PREFIX:-}"
SKIP_AVAILABILITY="${RZN_APPLE_SKIP_AVAILABILITY:-0}"
REQUIRE_LLM="${RZN_APPLE_REQUIRE_LLM:-0}"
ASSET="rzn-apple-macos-arm64.tar.gz"

say() {
  printf '%s\n' "$*"
}

fail() {
  printf 'rzn-apple install: %s\n' "$*" >&2
  exit 1
}

need() {
  command -v "$1" >/dev/null 2>&1 || fail "missing required command: $1"
}

version_major() {
  printf '%s' "$1" | cut -d. -f1
}

default_prefix() {
  if [[ -d /opt/homebrew/bin ]]; then
    printf /opt/homebrew
  else
    printf /usr/local
  fi
}

download_url() {
  if [[ -n "$ASSET_URL" ]]; then
    printf '%s' "$ASSET_URL"
    return
  fi
  if [[ "$VERSION" == "latest" ]]; then
    printf 'https://github.com/%s/releases/latest/download/%s' "$REPO" "$ASSET"
  else
    printf 'https://github.com/%s/releases/download/%s/%s' "$REPO" "$VERSION" "$ASSET"
  fi
}

install_cmd() {
  if [[ -d "$BINDIR" && -w "$BINDIR" ]]; then
    "$@"
  elif [[ ! -e "$BINDIR" && -w "$(dirname "$BINDIR")" ]]; then
    "$@"
  else
    command -v sudo >/dev/null 2>&1 || fail "$BINDIR is not writable and sudo is unavailable"
    sudo "$@"
  fi
}

ensure_bindir() {
  local existing="$BINDIR"
  while [[ ! -d "$existing" ]]; do
    existing="$(dirname "$existing")"
  done

  if [[ -w "$existing" ]]; then
    mkdir -p "$BINDIR"
  else
    command -v sudo >/dev/null 2>&1 || fail "$BINDIR is not writable and sudo is unavailable"
    sudo mkdir -p "$BINDIR"
  fi
}

need curl
need tar
need shasum

[[ "$(uname -s)" == "Darwin" ]] || fail "macOS is required"
[[ "$(uname -m)" == "arm64" ]] || fail "Apple Silicon is required"

MACOS_VERSION="$(sw_vers -productVersion)"
MACOS_MAJOR="$(version_major "$MACOS_VERSION")"
if [[ "$MACOS_MAJOR" -lt 26 ]]; then
  fail "macOS 26 or newer is required; found macOS $MACOS_VERSION"
fi

if [[ -z "$PREFIX" ]]; then
  PREFIX="$(default_prefix)"
fi
BINDIR="$PREFIX/bin"

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

URL="$(download_url)"
say "Downloading rzn-apple from $URL"
curl -fsSL "$URL" -o "$TMP_DIR/$ASSET"

CHECKSUM_URL="$URL.sha256"
if curl -fsSL "$CHECKSUM_URL" -o "$TMP_DIR/$ASSET.sha256"; then
  (
    cd "$TMP_DIR"
    shasum -a 256 -c "$ASSET.sha256" >/dev/null
  )
  say "Checksum verified."
else
  say "Checksum file not found; continuing without checksum verification."
fi

tar -xzf "$TMP_DIR/$ASSET" -C "$TMP_DIR"
BIN="$TMP_DIR/rzn-apple-foundation"
[[ -x "$BIN" ]] || fail "release archive did not contain rzn-apple-foundation"

if [[ "$SKIP_AVAILABILITY" != "1" ]]; then
  say "Checking Apple Intelligence availability..."
  set +e
  AVAILABILITY="$("$BIN" availability 2>&1)"
  STATUS=$?
  set -e
  if [[ $STATUS -ne 0 ]]; then
    printf '%s\n' "$AVAILABILITY" >&2
    if [[ "$REQUIRE_LLM" == "1" ]]; then
      fail "availability check failed"
    fi
    say "Apple Intelligence availability check failed; continuing because RZN_APPLE_REQUIRE_LLM is not set."
  elif [[ "$AVAILABILITY" != *'"ok":true'* ]]; then
    REASON="$(printf '%s' "$AVAILABILITY" | sed -n 's/.*"reason":"\([^"]*\)".*/\1/p')"
    [[ -n "$REASON" ]] || REASON="not_available"
    if [[ "$REQUIRE_LLM" == "1" ]]; then
      cat >&2 <<EOF
rzn-apple was not installed because Apple Intelligence is not ready: $REASON

Open System Settings -> Apple Intelligence & Siri, enable Apple Intelligence,
and wait for the local model to finish downloading. Then rerun this installer.
EOF
      exit 1
    fi
    cat >&2 <<EOF
Apple Intelligence LLM is not ready, so ask/chat may not work yet: $REASON
Embedding commands are still available if NaturalLanguage sentence embeddings exist.
EOF
  else
    say "Apple Intelligence is ready."
  fi
fi

say "Checking local embedding availability..."
set +e
EMBED_INFO="$("$BIN" embed-info 2>&1)"
STATUS=$?
set -e
if [[ $STATUS -ne 0 ]]; then
  printf '%s\n' "$EMBED_INFO" >&2
  say "Embedding availability check failed; continuing."
elif [[ "$EMBED_INFO" != *'"available":true'* ]]; then
  say "No NaturalLanguage sentence embeddings were reported; embedding commands may not work on this Mac."
else
  say "NaturalLanguage embeddings are available."
fi

ensure_bindir
install_cmd install -m 755 "$BIN" "$BINDIR/rzn-apple-foundation"
install_cmd ln -sf rzn-apple-foundation "$BINDIR/rzn-apple"

say "Installed:"
say "  $BINDIR/rzn-apple-foundation"
say "  $BINDIR/rzn-apple"
say ""
say "Try:"
say "  rzn-apple \"Summarize Apple Intelligence in one sentence.\""
