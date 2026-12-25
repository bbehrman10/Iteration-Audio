#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
build=.build/release
mkdir -p .build/qa
ctest --test-dir "$build" --output-on-failure
for f in "dist/Velvet Hall.component" "dist/Velvet Hall.vst3" "dist/Velvet Hall.app"; do
    codesign --verify --strict "$f"
    arches="$(lipo -archs "$f/Contents/MacOS/Velvet Hall")"
    for arch in arm64 x86_64; do
        [[ " $arches " == *" $arch "* ]] || { echo "Missing $arch in $f" >&2; exit 1; }
    done
done
"$build/Host" "$PWD/dist" "$PWD/.build/qa"
"dist/Velvet Hall.app/Contents/MacOS/Velvet Hall" --smoke "$PWD/.build/qa"
echo "Velvet Hall passed"

