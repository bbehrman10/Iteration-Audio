#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
build="${1:-.build/release}"
app="dist/Echo Relay.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$build/EchoRelay.iconset"
"$build/View" "$build/EchoRelay.iconset" icons
iconutil -c icns "$build/EchoRelay.iconset" -o "$app/Contents/Resources/EchoRelay.icns"
# Replace executables by rename. A launched copy can finish using its own image.
cp -p "$build/IterApp" "$app/Contents/MacOS/Echo Relay.new"
mv -f "$app/Contents/MacOS/Echo Relay.new" "$app/Contents/MacOS/Echo Relay"
cp Resources/App.plist "$app/Contents/Info.plist"
for file in Keys.wav Orbit.wav Relay.wav Kick.wav; do
    [[ -f "Resources/$file" ]] || continue
    cp "Resources/$file" "$app/Contents/Resources/$file.new"
    mv -f "$app/Contents/Resources/$file.new" "$app/Contents/Resources/$file"
done
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --strict --verbose "$app"
