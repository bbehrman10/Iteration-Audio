#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
build=.build/release
mkdir -p .build/qa
ctest --test-dir "$build" --output-on-failure
for f in "dist/Kick Loom.vst3" "dist/Kick Loom.app"; do
    codesign --verify --strict "$f"
    arches="$(lipo -archs "$f/Contents/MacOS/Kick Loom")"
    for arch in arm64 x86_64; do
        [[ " $arches " == *" $arch "* ]] || { echo "Missing $arch in $f" >&2; exit 1; }
    done
done
"$build/Host" "$PWD/dist" "$PWD/.build/qa"
"dist/Kick Loom.app/Contents/MacOS/Kick Loom" --smoke "$PWD/.build/qa"
echo "Kick Loom passed"

