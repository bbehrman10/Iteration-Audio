#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
build="${1:-.build/release}"
app="dist/Kick Loom.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$build/KickLoom.iconset"
"$build/View" "$build/KickLoom.iconset" icons
iconutil -c icns "$build/KickLoom.iconset" -o "$app/Contents/Resources/KickLoom.icns"
# Replace executables by rename. A launched copy can finish using its own image.
cp -p "$build/IterApp" "$app/Contents/MacOS/Kick Loom.new"
mv -f "$app/Contents/MacOS/Kick Loom.new" "$app/Contents/MacOS/Kick Loom"
cp Resources/App.plist "$app/Contents/Info.plist"
for file in Keys.wav Kick.wav; do
    [[ -f "Resources/$file" ]] || continue
    cp "Resources/$file" "$app/Contents/Resources/$file.new"
    mv -f "$app/Contents/Resources/$file.new" "$app/Contents/Resources/$file"
done
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --strict --verbose "$app"
