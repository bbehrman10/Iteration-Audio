#!/bin/bash
# Bundle only the locally built apps, guide and examples. Verify the archived
# copies too, since a damaged bundle can pass checks on the source directory.
set -euo pipefail
cd "$(dirname "$0")/.."
Scripts/examples.sh
stage="$(mktemp -d .build/archive-XXXXXXXX)"
cleanup_stage() {
    if [[ "$stage" == .build/archive-???????? && -d "$stage" && ! -L "$stage" ]]; then
        rm -r -- "$stage"
    fi
}
trap cleanup_stage EXIT
name="Warp 12 - macOS"
base="$stage/$name"
mkdir -p "$base/Listen"
cp "Documentation/Quick Start.txt" "$base/"
cp "Documentation/Quick Start.txt" dist/
for ext in app vst3 component; do
    bundle="Warp 12.$ext"
    codesign --verify --strict "dist/$bundle"
    ditto --norsrc "dist/$bundle" "$base/$bundle"
done
for example in HORIZON-128 CLIMB-128 IGNITION-174; do
    cp "dist/Listen/$example.wav" "dist/Listen/$example.mp3" "$base/Listen/"
done
ditto -c -k --norsrc --keepParent "$base" "$stage/$name.zip"
ditto -x -k --norsrc "$stage/$name.zip" "$stage/review"
diff -qr "$base" "$stage/review/$name"
for ext in app vst3 component; do
    bundle="$stage/review/$name/Warp 12.$ext"
    codesign --verify --strict "$bundle"
    lipo "$bundle/Contents/MacOS/Warp 12" -verify_arch arm64
    lipo "$bundle/Contents/MacOS/Warp 12" -verify_arch x86_64
done
mv "$stage/$name.zip" "dist/$name.zip"
echo "Verified dist/$name.zip"
