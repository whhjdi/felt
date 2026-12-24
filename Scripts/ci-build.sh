#!/bin/bash
# Use the same Release configuration for pull requests and distribution.
set -euo pipefail
cd "$(dirname "$0")/.."
test "$(uname -m)" = arm64
version="${1:-}"
if [[ -n "$version" ]]; then
  version=${version#v}
  if ! [[ "$version" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]]; then
    echo "Expected a version like 0.1.1 or v0.1.1" >&2
    exit 1
  fi
fi

# Only manual builds override the version. A pushed tag must match the project.
args=("SWIFT_COMPILATION_MODE=incremental")
if [[ -n "$version" ]]; then
  args+=("MARKETING_VERSION=$version")
fi
if [[ -n "${GITHUB_RUN_NUMBER:-}" ]]; then
  args+=("CURRENT_PROJECT_VERSION=$GITHUB_RUN_NUMBER")
fi
xcodebuild -quiet -project Felt.xcodeproj -scheme Felt -configuration Release \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath .build/ci \
  UV_BIN="$(command -v uv)" UV_PYTHON=3.12 "${args[@]}" build
app="$PWD/.build/ci/Build/Products/Release/Felt.app"
actual=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
[[ "$actual" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
if [[ -n "$version" && "$actual" != "$version" ]] ||
   [[ "${GITHUB_REF:-}" == refs/tags/* && "$GITHUB_EVENT_NAME" == push && "$GITHUB_REF_NAME" != "v$actual" ]]; then
  echo "Version mismatch: built v$actual" >&2
  exit 1
fi
echo "Built Felt v$actual"
if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
  echo "version=$actual" >> "$GITHUB_OUTPUT"
  echo "FELT_APP_PATH=$app" >> "$GITHUB_ENV"
fi
