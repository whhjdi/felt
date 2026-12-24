#!/bin/bash
# Rebuild and test before touching the currently installed copy.
set -euo pipefail
cd "$(dirname "$0")/.."
case "${1:-}" in
  ""|--build-only|--settings|--trial) ;;
  *) echo "Usage: $0 [--build-only|--settings|--trial]" >&2; exit 2 ;;
esac
login="$HOME/Library/Keychains/login.keychain-db"
pin="$HOME/Library/Application Support/Felt/Signing/identity.sha1"
if [[ ! -s "$pin" ]]; then
  echo "未找到 Felt 签名指纹。首次安装请运行 Scripts/create-local-identity.sh，更新时请恢复原签名。" >&2
  exit 1
fi
identity=$(cat "$pin")
if ! [[ "$identity" =~ ^[0-9A-F]{40}$ ]] || ! /usr/bin/security find-identity -p codesigning "$login" | grep -F "$identity" >/dev/null; then
  echo "登录钥匙串中的 Felt 签名身份不可用，已停止更新。" >&2
  exit 1
fi
build="$PWD/.build/local"
app="$build/Build/Products/Release/Felt.app"
installed=/Applications/Felt.app
requirement="identifier \"com.signcl.felt\" and certificate leaf = H\"$identity\""
verify_app() {
  [[ ! -L "$1" && -d "$1" ]] || return 1
  /usr/bin/codesign --verify --strict --deep -R "=$requirement" "$1" || return 1
}
designated_requirement() {
  /usr/bin/codesign -dr - "$1" 2>&1 | sed -n 's/^designated => //p'
}
mode=install
if [[ -e "$installed" || -L "$installed" ]]; then
  mode=replace
  verify_app "$installed" || { echo "现有 Felt 与预期身份不符，已停止更新。" >&2; exit 1; }
fi
xcodegen generate
xcodebuild -quiet -project Felt.xcodeproj -scheme Felt -configuration Release \
  -destination "platform=macOS,arch=$(uname -m)" -derivedDataPath "$build" \
  'SWIFT_ACTIVE_COMPILATION_CONDITIONS=$(inherited) FELT_LOCAL_SIGNING' build
# Sign the keychain client independently so app-only changes leave its code hash intact.
service="$app/Contents/XPCServices/FeltKeyAccess.xpc"
mkdir -p "$service/Contents/MacOS"
cp Helper/KeyService.plist "$service/Contents/Info.plist"
xcrun swiftc -swift-version 6 -O -target "$(uname -m)-apple-macos14.0" \
  -module-name FeltKeyAccess Felt/Services/KeyAccess.swift Helper/KeyService.swift \
  -o "$service/Contents/MacOS/FeltKeyAccess"
/usr/bin/codesign --force --options runtime --timestamp=none --keychain "$login" --sign "$identity" "$service"
/usr/bin/codesign --verify --strict -R "=identifier com.signcl.felt.KeyAccess and certificate leaf = H\"$identity\"" "$service"
for target in "$app/Contents/Frameworks/"*.dylib "$app/Contents/Helpers/felt-asr" "$app"; do
  /usr/bin/codesign --force --timestamp=none --keychain "$login" --sign "$identity" "$target"
done
verify_app "$app"
"$app/Contents/MacOS/Felt" --check-key-service || {
  echo "Felt 钥匙串组件连接或登录会话检查失败，已停止安装。" >&2
  exit 1
}
if [[ "$mode" == replace ]]; then
  # Enforce continuity even if a future change adds custom signing requirements.
  previous=$(designated_requirement "$installed")
  current=$(designated_requirement "$app")
  if [[ -z "$current" || "$current" != "$previous" ]]; then
    echo "新版签名规则已变化，已停止更新。" >&2
    exit 1
  fi
fi
FELT_APP_PATH="$app" Scripts/test.sh
if [[ "${1:-}" == --build-only ]]; then
  echo "已构建并验证 $app"
  exit 0
fi

# Keep the old bundle until the new one has passed verification and launched.
stage=$(mktemp -d /Applications/.Felt.XXXXXXXX)
next="$stage/Felt.app"
ditto "$app" "$next"
verify_app "$next"
if [[ "$mode" == replace ]]; then
  verify_app "$installed"
fi
xcrun swift Scripts/Install.swift "$next" "$mode" "${1:-}"
verify_app "$installed"
if [[ "$mode" == replace ]]; then
  verify_app "$next"
  xcrun swift -e 'import Foundation
    try FileManager.default.trashItem(at: URL(fileURLWithPath: CommandLine.arguments[1]), resultingItemURL: nil)' "$next"
fi
rmdir "$stage"
echo "已安装并启动 $installed"
