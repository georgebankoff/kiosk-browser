#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

./scripts/build-app.sh release universal
version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
filename="Kiosk-Browser-$version-universal.dmg"
stage="$(mktemp -d "$PWD/.build/dmg-stage.XXXXXX")"
trap 'rm -rf "$stage"' EXIT

ditto "dist/Kiosk Browser.app" "$stage/Kiosk Browser.app"
ln -s /Applications "$stage/Applications"
cp Resources/Install.txt "$stage/Install.txt"
codesign --verify --deep --strict "$stage/Kiosk Browser.app"
xcrun lipo "$stage/Kiosk Browser.app/Contents/MacOS/KioskBrowser" -verify_arch arm64
xcrun lipo "$stage/Kiosk Browser.app/Contents/MacOS/KioskBrowser" -verify_arch x86_64
hdiutil create -volname "Kiosk Browser" -srcfolder "$stage" -ov -format UDZO "dist/$filename"
hdiutil verify "dist/$filename"
(
    cd dist
    shasum -a 256 "$filename" > SHA256SUMS.txt
)
echo "Built: $PWD/dist/$filename"
