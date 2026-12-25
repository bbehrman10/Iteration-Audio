#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
build=.build/release
mkdir -p .build/qa
ctest --test-dir "$build" --output-on-failure
for f in "dist/Curve Pilot.component" "dist/Curve Pilot.vst3" "dist/Curve Pilot.app"; do
    codesign --verify --strict "$f"
    arches="$(lipo -archs "$f/Contents/MacOS/Curve Pilot")"
    for arch in arm64 x86_64; do
        [[ " $arches " == *" $arch "* ]] || { echo "Missing $arch in $f" >&2; exit 1; }
    done
done
"$build/Host" "$PWD/dist" "$PWD/.build/qa"
"dist/Curve Pilot.app/Contents/MacOS/Curve Pilot" --smoke "$PWD/.build/qa"
echo "Curve Pilot passed"

