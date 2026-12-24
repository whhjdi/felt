#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="${FELT_APP_PATH:-$PWD/.build/local/Build/Products/Release/Felt.app}"
[[ -d "$app" ]] || { echo "请先运行 Scripts/install-local.sh --build-only" >&2; exit 1; }
app=$(cd "$app" && pwd)
codesign --verify --deep --strict -R '=identifier "com.signcl.felt"' "$app"
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
[[ "$version" =~ ^[0-9.]+$ ]]
mkdir -p .build/packages
work=$(mktemp -d "$PWD/.build/packages/dmg.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
out="$PWD/.build/packages/Felt-$version-arm64.dmg"
swift Scripts/DiskBackground.swift 1 "$work/background.png"
swift Scripts/DiskBackground.swift 2 "$work/background@2x.png"
cat > "$work/settings.py" <<'PY'
format = "UDZO"
files = [defines["app"]]
symlinks = {"Applications": "/Applications"}
icon = defines["app"] + "/Contents/Resources/AppIcon.icns"
background = defines["background"]
window_rect = ((240, 150), (640, 400))
icon_size = 112
text_size = 14
icon_locations = {"Felt.app": (156, 207), "Applications": (484, 207)}
PY
"${UV_BIN:-$HOME/.local/bin/uv}" run --no-project --with dmgbuild==2.0.0 dmgbuild \
  -s "$work/settings.py" -Dapp="$app" -Dbackground="$work/background.png" Felt "$work/Felt.dmg"
hdiutil verify -quiet "$work/Felt.dmg"
mv "$work/Felt.dmg" "$out"
echo "$out"
