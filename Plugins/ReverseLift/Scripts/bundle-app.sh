#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
build="${1:-.build/release}"
app="dist/Reverse Lift.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$build/ReverseLift.iconset"
"$build/View" "$build/ReverseLift.iconset" icons
iconutil -c icns "$build/ReverseLift.iconset" -o "$app/Contents/Resources/ReverseLift.icns"
# Replace executables by rename. A launched copy can finish using its own image.
cp -p "$build/IterApp" "$app/Contents/MacOS/Reverse Lift.new"
mv -f "$app/Contents/MacOS/Reverse Lift.new" "$app/Contents/MacOS/Reverse Lift"
cp Resources/App.plist "$app/Contents/Info.plist"
for file in Keys.wav Kick.wav; do
    [[ -f "Resources/$file" ]] || continue
    cp "Resources/$file" "$app/Contents/Resources/$file.new"
    mv -f "$app/Contents/Resources/$file.new" "$app/Contents/Resources/$file"
done
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --strict --verbose "$app"
