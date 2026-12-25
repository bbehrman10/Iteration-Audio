#!/bin/bash
# Assemble in the workspace. This script never touches the DAW's plug-in folders.
set -euo pipefail
cd "$(dirname "$0")/.."
build="${1:-.build/release}"
tools="$build/bin/Release"
assemble() {
    local kind="$1" suffix="$2" sdk="$3" folder="dist/Echo Relay.$2/Contents"
    mkdir -p "$folder/MacOS" "$folder/Resources"
    cp "Resources/$kind.plist" "$folder/Info.plist"
    cp -p "$build/libIter$kind.so" "$folder/MacOS/Echo Relay.new"
    mv -f "$folder/MacOS/Echo Relay.new" "$folder/MacOS/Echo Relay"
    cp ".build/$sdk/LICENSE.txt" "$folder/Resources/$sdk.txt"
    plutil -lint "$folder/Info.plist"
    codesign --force --sign - "dist/Echo Relay.$suffix"
}
assemble AU component AudioUnitSDK
assemble VST vst3 vst3sdk
bundle="$PWD/dist/Echo Relay.vst3"
snapshots="$bundle/Contents/Resources/Snapshots"
mkdir -p "$snapshots"
id=5CDBC521404D487F8C45C0A3CFE6959C
"$build/View" "$snapshots/${id}_snapshot.png" 0 1
"$build/View" "$snapshots/${id}_snapshot_2.0x.png" 0 2
"$tools/moduleinfotool" -create -version 1.2.0 -path "$bundle" -output "$bundle/Contents/Resources/moduleinfo.json"
codesign --force --sign - "$bundle"
codesign --verify --verbose --strict "$bundle"
codesign --verify --verbose --strict "dist/Echo Relay.component"
"$tools/moduleinfotool" -validate -path "$bundle"
"$tools/validator" -e "$bundle" >"$build/vst-validation.log" 2>&1 || {
    tail -n 65 "$build/vst-validation.log" >&2
    exit 1
}
tail -n 4 "$build/vst-validation.log"
