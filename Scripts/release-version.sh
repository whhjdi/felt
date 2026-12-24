#!/bin/bash
# Print the unprefixed marketing version for a manual build.
set -euo pipefail
bump=${1:-patch}
custom=${2:-}
case "$bump" in
  custom) source_version=$custom ;;
  patch|minor|major)
    if [[ -n "$custom" ]]; then
      echo "Select custom to use custom_version." >&2
      exit 1
    fi
    source_version=$(gh api "repos/$GITHUB_REPOSITORY/releases/latest" --jq .tag_name)
    ;;
  *) echo "Unknown version selection: $bump" >&2; exit 1 ;;
esac

version=${source_version#v}
if ! [[ "$version" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]]; then
  echo "Expected a stable version like 0.1.1 or v0.1.1. Use custom for the first release." >&2
  exit 1
fi
IFS=. read -r major minor patch <<< "$version"
case "$bump" in
  patch) echo "$major.$minor.$((patch + 1))" ;;
  minor) echo "$major.$((minor + 1)).0" ;;
  major) echo "$((major + 1)).0.0" ;;
  custom) echo "$version" ;;
esac
