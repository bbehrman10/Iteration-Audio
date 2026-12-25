#!/bin/bash
# Assemble in the workspace. This script never touches the DAW's plug-in folders.
set -euo pipefail
cd "$(dirname "$0")/.."
build="${1:-.build/release}"
tools="$build/bin/Release"
assemble() {
    local kind="$1" suffix="$2" sdk="$3" folder="dist/Warp 12.$2/Contents"
    mkdir -p "$folder/MacOS" "$folder/Resources"
    cp "Resources/$kind.plist" "$folder/Info.plist"
    cp -p "$build/libWarp$kind.so" "$folder/MacOS/Warp 12.new"
    mv -f "$folder/MacOS/Warp 12.new" "$folder/MacOS/Warp 12"
    cp Resources/Horizon.png "$folder/Resources"
    cp ".build/$sdk/LICENSE.txt" "$folder/Resources/$sdk.txt"
    plutil -lint "$folder/Info.plist"
    codesign --force --sign - "dist/Warp 12.$suffix"
}
assemble AU component AudioUnitSDK
assemble VST vst3 vst3sdk
bundle="$PWD/dist/Warp 12.vst3"
snapshots="$bundle/Contents/Resources/Snapshots"
mkdir -p "$snapshots"
id=A3802CE17F4A4D35B41150E876025812
"$build/View" "$snapshots/${id}_snapshot.png" .61 0 1
"$build/View" "$snapshots/${id}_snapshot_2.0x.png" .61 0 2
"$tools/moduleinfotool" -create -version 1.2.0 -path "$bundle" -output "$bundle/Contents/Resources/moduleinfo.json"
codesign --force --sign - "$bundle"
codesign --verify --verbose --strict "$bundle"
codesign --verify --verbose --strict "dist/Warp 12.component"
"$tools/moduleinfotool" -validate -path "$bundle"
"$tools/validator" -e "$bundle" >"$build/vst-validation.log" 2>&1 || {
    tail -n 65 "$build/vst-validation.log" >&2
    exit 1
}
tail -n 4 "$build/vst-validation.log"
