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
# DiskImages can briefly hold the image after creating it. Retry that transient
# lock only; a damaged or invalid image must still fail the release.
for verify_attempt in 1 2 3; do
    if hdiutil verify "dist/$filename" > "$stage/verify.log" 2>&1; then
        cat "$stage/verify.log"
        break
    fi
    cat "$stage/verify.log" >&2
    if [[ "$verify_attempt" == 3 || "$(< "$stage/verify.log")" != *"Resource temporarily unavailable"* ]]; then
        exit 1
    fi
    sleep 2
done
(
    cd dist
    shasum -a 256 "$filename" > SHA256SUMS.txt
)
echo "Built: $PWD/dist/$filename"
