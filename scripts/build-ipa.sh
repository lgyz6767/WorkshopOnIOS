#!/usr/bin/env bash
# 在 macOS 上编译未签名 IPA（可配合 ldid / TrollStore / AppSync 安装）。
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG=${CONFIG:-Release}
ARCHIVE=build/WorkshopOnIOS.xcarchive
APP="$ARCHIVE/Products/Applications/WorkshopOnIOS.app"

rm -rf build/DerivedData "$ARCHIVE" build/Payload build/WorkshopOnIOS.ipa

xcodebuild \
  -project WorkshopOnIOS.xcodeproj \
  -scheme WorkshopOnIOS \
  -configuration "$CONFIG" \
  -sdk iphoneos \
  -derivedDataPath build/DerivedData \
  -archivePath "$ARCHIVE" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  archive

# 越狱安装用伪签名（有 ldid 时）
if command -v ldid >/dev/null 2>&1; then
  ldid -S "$APP/WorkshopOnIOS"
fi

mkdir -p build/Payload
cp -R "$APP" build/Payload/
(cd build && zip -qry WorkshopOnIOS.ipa Payload)

echo "IPA: $(pwd)/build/WorkshopOnIOS.ipa"
unzip -l build/WorkshopOnIOS.ipa | tail -3
