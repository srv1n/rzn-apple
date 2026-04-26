#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

BUMP="${1:-patch}"
BUMP="${BUMP:-patch}"
DRY_RUN="${RZN_RELEASE_DRY_RUN:-0}"
YES="${RZN_RELEASE_YES:-0}"
NOTES_AGENT="${RZN_RELEASE_NOTES_AGENT:-auto}"

fail() {
  printf 'release-new: %s\n' "$*" >&2
  exit 1
}

need() {
  command -v "$1" >/dev/null 2>&1 || fail "missing required command: $1"
}

current_version() {
  tr -d '[:space:]' < "$ROOT/VERSION"
}

validate_version() {
  [[ "$1" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "invalid semver version: $1"
}

bump_version() {
  local version="$1"
  local bump="$2"
  local major minor patch
  IFS=. read -r major minor patch <<< "$version"

  case "$bump" in
    patch|"")
      patch=$((patch + 1))
      ;;
    minor)
      minor=$((minor + 1))
      patch=0
      ;;
    major)
      major=$((major + 1))
      minor=0
      patch=0
      ;;
    [0-9]*.[0-9]*.[0-9]*)
      validate_version "$bump"
      printf '%s\n' "$bump"
      return
      ;;
    *)
      fail "BUMP must be patch, minor, major, or an explicit version like 0.2.3"
      ;;
  esac

  printf '%s.%s.%s\n' "$major" "$minor" "$patch"
}

replace_version() {
  local old="$1"
  local new="$2"

  printf '%s\n' "$new" > "$ROOT/VERSION"
  perl -0pi -e "s/rznAppleVersion = \"\\Q$old\\E\"/rznAppleVersion = \"$new\"/" "$ROOT/Sources/RznAppleFoundationCore/SidecarProtocol.swift"
  perl -0pi -e "s/v\\Q$old\\E/v$new/g; s/\\Q$old\\E/$new/g" "$ROOT/README.md"
}

last_tag() {
  git describe --tags --abbrev=0 --match 'v[0-9]*' 2>/dev/null || true
}

release_log() {
  local previous="$1"
  if [[ -n "$previous" ]]; then
    git log --pretty=format:'- %s (%h)' "$previous"..HEAD
  else
    git log --pretty=format:'- %s (%h)'
  fi
}

fallback_notes() {
  local tag="$1"
  local previous="$2"
  {
    printf '# %s\n\n' "$tag"
    printf '## Changes\n\n'
    release_log "$previous"
    printf '\n'
  }
}

agent_prompt() {
  local tag="$1"
  local previous="$2"
  local log
  log="$(release_log "$previous")"
  cat <<EOF
Write concise GitHub release notes for rzn-apple $tag.

Audience: developers installing a tiny Swift CLI that exposes Apple Intelligence / Foundation Models and NaturalLanguage embeddings from the terminal.

Style:
- factual, short, high signal
- Markdown
- no marketing fluff
- mention install impact only when relevant
- do not invent changes

Commits since ${previous:-the beginning}:
$log
EOF
}

write_notes_with_agent() {
  local tag="$1"
  local previous="$2"
  local output="$3"
  local prompt_file
  prompt_file="$(mktemp)"
  agent_prompt "$tag" "$previous" > "$prompt_file"

  if [[ -n "${RZN_RELEASE_NOTES_CMD:-}" ]]; then
    if "$SHELL" -c "$RZN_RELEASE_NOTES_CMD" < "$prompt_file" > "$output"; then
      rm -f "$prompt_file"
      return 0
    fi
  fi

  if [[ "$NOTES_AGENT" == "auto" || "$NOTES_AGENT" == "claude" ]]; then
    if command -v claude >/dev/null 2>&1 && claude -p "$(cat "$prompt_file")" > "$output"; then
      rm -f "$prompt_file"
      return 0
    fi
    [[ "$NOTES_AGENT" == "claude" ]] && fail "Claude release note generation failed"
  fi

  if [[ "$NOTES_AGENT" == "auto" || "$NOTES_AGENT" == "codex" ]]; then
    if command -v codex >/dev/null 2>&1 && codex exec --cd "$ROOT" --sandbox read-only --output-last-message "$output" - < "$prompt_file" >/dev/null; then
      rm -f "$prompt_file"
      return 0
    fi
    [[ "$NOTES_AGENT" == "codex" ]] && fail "Codex release note generation failed"
  fi

  rm -f "$prompt_file"
  return 1
}

need git
need perl
need swift

git rev-parse --is-inside-work-tree >/dev/null 2>&1 || fail "must be run inside a git repository"
[[ -z "$(git status --porcelain)" ]] || fail "working tree is dirty; commit or stash changes before cutting a release"

OLD_VERSION="$(current_version)"
validate_version "$OLD_VERSION"
NEW_VERSION="$(bump_version "$OLD_VERSION" "$BUMP")"
TAG="v$NEW_VERSION"

git fetch --tags --quiet
git rev-parse "$TAG" >/dev/null 2>&1 && fail "tag already exists: $TAG"

PREVIOUS_TAG="$(last_tag)"

printf 'Preparing %s -> %s\n' "$OLD_VERSION" "$NEW_VERSION"
replace_version "$OLD_VERSION" "$NEW_VERSION"

make test
make package

NOTES_DIR="$ROOT/dist/release-notes"
NOTES_FILE="$NOTES_DIR/$TAG.md"
mkdir -p "$NOTES_DIR"

if ! write_notes_with_agent "$TAG" "$PREVIOUS_TAG" "$NOTES_FILE"; then
  fallback_notes "$TAG" "$PREVIOUS_TAG" > "$NOTES_FILE"
fi

if [[ "$YES" != "1" && -t 0 && -t 1 ]]; then
  "${EDITOR:-vi}" "$NOTES_FILE"
fi

git add VERSION README.md Sources/RznAppleFoundationCore/SidecarProtocol.swift
git commit -m "Release $TAG"
git tag -a "$TAG" -F "$NOTES_FILE"

if [[ "$DRY_RUN" == "1" ]]; then
  printf 'Dry run complete. Created local commit and tag %s; not pushing.\n' "$TAG"
  exit 0
fi

CURRENT_BRANCH="$(git branch --show-current)"
[[ -n "$CURRENT_BRANCH" ]] || fail "not on a branch; push the release commit and tag manually"

git push origin "$CURRENT_BRANCH"
git push origin "$TAG"

printf 'Pushed %s. GitHub Actions will build and publish the release asset.\n' "$TAG"
