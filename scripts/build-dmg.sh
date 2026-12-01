#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

./scripts/build-app.sh release universal
version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
filename="Tab-$version-universal.dmg"
stage="$(mktemp -d "$PWD/.build/dmg-stage.XXXXXX")"
trap 'rm -rf "$stage"' EXIT

ditto "dist/Tab.app" "$stage/Tab.app"
ln -s /Applications "$stage/Applications"
cp Resources/Install.txt "$stage/Install.txt"
codesign --verify --deep --strict "$stage/Tab.app"
xcrun lipo "$stage/Tab.app/Contents/MacOS/KioskBrowser" -verify_arch arm64
xcrun lipo "$stage/Tab.app/Contents/MacOS/KioskBrowser" -verify_arch x86_64
xcrun lipo "$stage/Tab.app/Contents/PlugIns/TabDockTile.docktileplugin/Contents/MacOS/TabDockTile" -verify_arch arm64
xcrun lipo "$stage/Tab.app/Contents/PlugIns/TabDockTile.docktileplugin/Contents/MacOS/TabDockTile" -verify_arch x86_64
hdiutil create -volname "Tab" -srcfolder "$stage" -ov -format UDZO "dist/$filename"
hdiutil verify "dist/$filename"
(
    cd dist
    shasum -a 256 "$filename" > SHA256SUMS.txt
)
echo "Built: $PWD/dist/$filename"
