#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
Scripts/dependencies.sh
build=.build/release
cmake -S . -B "$build" -G Ninja -DCMAKE_BUILD_TYPE=Release "-DCMAKE_OSX_ARCHITECTURES=arm64;x86_64"
cmake --build "$build" --parallel 6 --target WarpAU WarpVST WarpApp View EngineTests Measure Render Host validator moduleinfotool
Scripts/bundle-plugins.sh "$build"
Scripts/bundle-app.sh "$build"
Scripts/smoke.sh
