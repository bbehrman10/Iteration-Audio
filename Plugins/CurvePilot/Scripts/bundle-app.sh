#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
build="${1:-.build/release}"
app="dist/Curve Pilot.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$build/CurvePilot.iconset"
"$build/View" "$build/CurvePilot.iconset" icons
iconutil -c icns "$build/CurvePilot.iconset" -o "$app/Contents/Resources/CurvePilot.icns"
# Replace executables by rename. A launched copy can finish using its own image.
cp -p "$build/IterApp" "$app/Contents/MacOS/Curve Pilot.new"
mv -f "$app/Contents/MacOS/Curve Pilot.new" "$app/Contents/MacOS/Curve Pilot"
cp Resources/App.plist "$app/Contents/Info.plist"
for file in Keys.wav Orbit.wav Relay.wav Kick.wav; do
    [[ -f "Resources/$file" ]] || continue
    cp "Resources/$file" "$app/Contents/Resources/$file.new"
    mv -f "$app/Contents/Resources/$file.new" "$app/Contents/Resources/$file"
done
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --strict --verbose "$app"
