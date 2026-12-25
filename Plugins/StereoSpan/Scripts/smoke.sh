#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
build=.build/release
mkdir -p .build/qa
ctest --test-dir "$build" --output-on-failure
for f in "dist/Stereo Span.component" "dist/Stereo Span.vst3" "dist/Stereo Span.app"; do
    codesign --verify --strict "$f"
    arches="$(lipo -archs "$f/Contents/MacOS/Stereo Span")"
    for arch in arm64 x86_64; do
        [[ " $arches " == *" $arch "* ]] || { echo "Missing $arch in $f" >&2; exit 1; }
    done
done
"$build/Host" "$PWD/dist" "$PWD/.build/qa"
"dist/Stereo Span.app/Contents/MacOS/Stereo Span" --smoke "$PWD/.build/qa"
echo "Stereo Span passed"

