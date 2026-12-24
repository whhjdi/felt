#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export GITHUB_REPOSITORY=example/felt
# Exercise the same GitHub lookup as the workflow without network or credentials.
gh() {
  [[ "$*" == "api repos/example/felt/releases/latest --jq .tag_name" ]] || return 1
  echo "$LATEST"
}
export -f gh
export LATEST=v1.9.12
[[ "$(Scripts/release-version.sh)" == 1.9.13 ]]
[[ "$(Scripts/release-version.sh patch)" == 1.9.13 ]]
[[ "$(Scripts/release-version.sh minor)" == 1.10.0 ]]
[[ "$(Scripts/release-version.sh major)" == 2.0.0 ]]
export LATEST=v0.1.0
[[ "$(Scripts/release-version.sh patch)" == 0.1.1 ]]
export LATEST=v1.0.0-rc1
[[ "$(Scripts/release-version.sh custom v2.3.4)" == 2.3.4 ]]
[[ "$(Scripts/release-version.sh custom 0.1.0)" == 0.1.0 ]]
reject() {
  if Scripts/release-version.sh "$@" >/dev/null 2>&1; then
    echo "Unexpectedly accepted: $*" >&2
    exit 1
  fi
}
reject patch
reject unknown
reject custom
reject custom 0.01.2
reject custom v1.2
reject custom 1.2.3-beta
export LATEST=v0.1.0
reject minor 1.0.0
echo "Release version checks passed"
