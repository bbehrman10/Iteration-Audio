#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
build=.build/release
mkdir -p .build/qa
ctest --test-dir "$build" --output-on-failure
for f in "dist/Echo Relay.component" "dist/Echo Relay.vst3" "dist/Echo Relay.app"; do
    codesign --verify --strict "$f"
    arches="$(lipo -archs "$f/Contents/MacOS/Echo Relay")"
    for arch in arm64 x86_64; do
        [[ " $arches " == *" $arch "* ]] || { echo "Missing $arch in $f" >&2; exit 1; }
    done
done
"$build/Host" "$PWD/dist" "$PWD/.build/qa"
"dist/Echo Relay.app/Contents/MacOS/Echo Relay" --smoke "$PWD/.build/qa"
echo "Echo Relay passed"

