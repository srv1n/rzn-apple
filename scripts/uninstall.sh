#!/usr/bin/env bash
set -euo pipefail

PREFIX="${PREFIX:-}"

fail() {
  printf 'rzn-apple uninstall: %s\n' "$*" >&2
  exit 1
}

default_prefix() {
  if [[ -e /opt/homebrew/bin/rzn-apple || -e /opt/homebrew/bin/rzn-apple-foundation ]]; then
    printf /opt/homebrew
  elif [[ -e /usr/local/bin/rzn-apple || -e /usr/local/bin/rzn-apple-foundation ]]; then
    printf /usr/local
  elif [[ -e "$HOME/.local/bin/rzn-apple" || -e "$HOME/.local/bin/rzn-apple-foundation" ]]; then
    printf '%s/.local' "$HOME"
  elif [[ -d /opt/homebrew/bin ]]; then
    printf /opt/homebrew
  else
    printf /usr/local
  fi
}

remove_cmd() {
  if [[ ! -e "$BINDIR" ]]; then
    "$@"
  elif [[ -w "$BINDIR" ]]; then
    "$@"
  else
    command -v sudo >/dev/null 2>&1 || fail "$BINDIR is not writable and sudo is unavailable"
    sudo "$@"
  fi
}

if [[ -z "$PREFIX" ]]; then
  PREFIX="$(default_prefix)"
fi
BINDIR="$PREFIX/bin"

remove_cmd rm -f "$BINDIR/rzn-apple" "$BINDIR/rzn-apple-foundation"

printf 'Removed rzn-apple from %s\n' "$BINDIR"
