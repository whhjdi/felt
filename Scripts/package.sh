#!/bin/bash
# Package a signed Release build without installing it on the build machine.
set -euo pipefail
cd "$(dirname "$0")/.."
app="${FELT_APP_PATH:-$PWD/.build/local/Build/Products/Release/Felt.app}"
if [[ ! -d "$app" ]]; then
  echo "请先运行 Scripts/install-local.sh --build-only" >&2
  exit 1
fi
app=$(cd "$app" && pwd)
codesign --verify --deep --strict -R '=identifier "com.signcl.felt"' "$app"
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
build=$(plutil -extract CFBundleVersion raw "$app/Contents/Info.plist")
minimum=$(plutil -extract LSMinimumSystemVersion raw "$app/Contents/Info.plist")
[[ "$version" =~ ^[0-9.]+$ && "$build" =~ ^[0-9.]+$ && "$minimum" =~ ^[0-9.]+$ ]]
mkdir -p .build/packages
work=$(mktemp -d "$PWD/.build/packages/work.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
out="$PWD/.build/packages/Felt-$version-arm64.pkg"
cd "$work"
mkdir -p root/Applications
ditto "$app" root/Applications/Felt.app
pkgbuild --analyze --root root components.plist
plutil -replace 0.BundleIsRelocatable -bool NO components.plist
pkgbuild --root root --component-plist components.plist --install-location / \
  --ownership recommended --identifier com.signcl.felt.pkg --version "$version.$build" FeltCore.pkg
cat > Distribution <<EOF
<?xml version="1.0" encoding="utf-8"?>
<installer-gui-script minSpecVersion="2">
  <title>Felt</title>
  <options customize="never" require-scripts="false" hostArchitectures="arm64"/>
  <domains enable_anywhere="false" enable_currentUserHome="false" enable_localSystem="true"/>
  <volume-check><allowed-os-versions><os-version min="$minimum"/></allowed-os-versions></volume-check>
  <choices-outline><line choice="felt"/></choices-outline>
  <choice id="felt" title="Felt" visible="false"><pkg-ref id="com.signcl.felt.pkg"/></choice>
  <pkg-ref id="com.signcl.felt.pkg" version="$version.$build" onConclusion="none">FeltCore.pkg</pkg-ref>
</installer-gui-script>
EOF
set -- --distribution Distribution --package-path .
if [[ -n "${INSTALLER_IDENTITY:-}" ]]; then
  set -- "$@" --sign "$INSTALLER_IDENTITY"
else
  echo "未指定安装器签名身份，生成未签名的本地测试包。" >&2
fi
productbuild "$@" Felt.pkg
pkgutil --expand-full Felt.pkg expanded
payload=expanded/FeltCore.pkg/Payload/Applications/Felt.app
codesign --verify --deep --strict "$payload"
diff -qr "$app" "$payload"
mv Felt.pkg "$out"
echo "$out"
