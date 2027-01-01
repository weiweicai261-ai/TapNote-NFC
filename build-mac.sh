#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
if ! command -v xcodebuild >/dev/null 2>&1; then
  echo '请在安装 Xcode 的 Mac 上运行此脚本。' >&2
  exit 1
fi
out="$(mktemp -d "${TMPDIR:-/tmp}/TapNote.XXXXXXXX")"
MACOSX_DEPLOYMENT_TARGET=14.0 xcrun --sdk macosx swiftc -swift-version 5 TapNote/Models.swift TapNote/ReaderPhoto.swift Tests/main.swift -o "$out/TapNoteTests"
"$out/TapNoteTests"
xcodebuild -project TapNote.xcodeproj -scheme TapNote -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath "$out/Build" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build
app="$out/Build/Build/Products/Release-iphoneos/TapNote.app"
test -x "$app/TapNote"
xcrun strip -S "$app/TapNote"
xcrun lipo "$app/TapNote" -verify_arch arm64
mkdir "$out/Payload"
ditto "$app" "$out/Payload/TapNote.app"
cp TapNote/TapNote.entitlements "$out/"
(cd "$out" && zip -qry TapNote-unsigned.ipa Payload && unzip -tq TapNote-unsigned.ipa)
echo "未签名 IPA 与权限声明文件保存在 $out"
open -R "$out/TapNote-unsigned.ipa" || true
