#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
build="${1:-.build/release}"
app="dist/Warp 12.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$build/Warp12.iconset"
"$build/View" "$build/Warp12.iconset" icons
iconutil -c icns "$build/Warp12.iconset" -o "$app/Contents/Resources/Warp12.icns"
# Replace executables by rename. A launched copy can finish using its own image.
cp -p "$build/WarpApp" "$app/Contents/MacOS/Warp 12.new"
mv -f "$app/Contents/MacOS/Warp 12.new" "$app/Contents/MacOS/Warp 12"
cp Resources/App.plist "$app/Contents/Info.plist"
for file in Horizon.png Orbit.wav Relay.wav; do
    cp "Resources/$file" "$app/Contents/Resources/$file.new"
    mv -f "$app/Contents/Resources/$file.new" "$app/Contents/Resources/$file"
done
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --strict --verbose "$app"
