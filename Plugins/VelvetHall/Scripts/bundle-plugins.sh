#!/bin/bash
# Assemble in the workspace. This script never touches the DAW's plug-in folders.
set -euo pipefail
cd "$(dirname "$0")/.."
build="${1:-.build/release}"
tools="$build/bin/Release"
assemble() {
    local kind="$1" suffix="$2" sdk="$3" folder="dist/Velvet Hall.$2/Contents"
    mkdir -p "$folder/MacOS" "$folder/Resources"
    cp "Resources/$kind.plist" "$folder/Info.plist"
    cp -p "$build/libIter$kind.so" "$folder/MacOS/Velvet Hall.new"
    mv -f "$folder/MacOS/Velvet Hall.new" "$folder/MacOS/Velvet Hall"
    cp ".build/$sdk/LICENSE.txt" "$folder/Resources/$sdk.txt"
    plutil -lint "$folder/Info.plist"
    codesign --force --sign - "dist/Velvet Hall.$suffix"
}
assemble AU component AudioUnitSDK
assemble VST vst3 vst3sdk
bundle="$PWD/dist/Velvet Hall.vst3"
snapshots="$bundle/Contents/Resources/Snapshots"
mkdir -p "$snapshots"
id=16E776BFF602470DA55E26E6B0AADA7F
"$build/View" "$snapshots/${id}_snapshot.png" 0 1
"$build/View" "$snapshots/${id}_snapshot_2.0x.png" 0 2
"$tools/moduleinfotool" -create -version 1.2.0 -path "$bundle" -output "$bundle/Contents/Resources/moduleinfo.json"
codesign --force --sign - "$bundle"
codesign --verify --verbose --strict "$bundle"
codesign --verify --verbose --strict "dist/Velvet Hall.component"
"$tools/moduleinfotool" -validate -path "$bundle"
"$tools/validator" -e "$bundle" >"$build/vst-validation.log" 2>&1 || {
    tail -n 65 "$build/vst-validation.log" >&2
    exit 1
}
tail -n 4 "$build/vst-validation.log"
