#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

configuration="${1:-release}"
architecture="${2:-$(uname -m)}"
if [[ "$configuration" != "release" && "$configuration" != "debug" ]]; then
    echo "Usage: $0 [release|debug] [arm64|x86_64|universal]" >&2
    exit 1
fi
case "$architecture" in
    arm64|x86_64) architectures=("$architecture") ;;
    universal) architectures=(arm64 x86_64) ;;
    *) echo "Unsupported architecture: $architecture" >&2; exit 1 ;;
esac

optimization="-O"
if [[ "$configuration" == "debug" ]]; then optimization="-Onone"; fi

# Compile directly with Apple's compiler; building the app needs no package manager.
binaries=()
for arch in "${architectures[@]}"; do
    build_dir="$PWD/.build/app-$configuration-$arch"
    mkdir -p "$build_dir/module-cache"
    target="$arch-apple-macos14.0"
    xcrun swiftc -swift-version 6 -target "$target" -module-cache-path "$build_dir/module-cache" \
        "$optimization" -whole-module-optimization -parse-as-library -emit-module -emit-object -module-name KioskCore \
        -emit-module-path "$build_dir/KioskCore.swiftmodule" \
        Sources/KioskCore/*.swift -o "$build_dir/KioskCore.o"
    xcrun swiftc -swift-version 6 -target "$target" -module-cache-path "$build_dir/module-cache" \
        "$optimization" -I "$build_dir" Sources/KioskBrowser/*.swift "$build_dir/KioskCore.o" \
        -o "$build_dir/KioskBrowser"
    binaries+=("$build_dir/KioskBrowser")
done
app="$PWD/dist/Tab.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
# Finder's custom icon is mutable presentation metadata, not part of a fresh signed build.
rm -f "$app/"$'Icon\r'
xattr -d com.apple.FinderInfo "$app" 2>/dev/null || true
xattr -d com.apple.ResourceFork "$app" 2>/dev/null || true
if [[ "$architecture" == "universal" ]]; then
    xcrun lipo -create "${binaries[@]}" -output "$app/Contents/MacOS/KioskBrowser"
else
    cp "${binaries[0]}" "$app/Contents/MacOS/KioskBrowser"
fi
cp Resources/Info.plist "$app/Contents/Info.plist"
cp Resources/AppIcon.icns Resources/AppIconPink.icns "$app/Contents/Resources/"
printf 'APPL????' > "$app/Contents/PkgInfo"
codesign --force --sign - "$app"
echo "Built: $app"
