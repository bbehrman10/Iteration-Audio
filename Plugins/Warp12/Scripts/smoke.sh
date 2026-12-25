#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
build=.build/release
mkdir -p .build/qa
"$build/EngineTests"
"$build/Host" "$PWD/dist" "$PWD/.build/qa"
"dist/Warp 12.app/Contents/MacOS/Warp 12" --smoke "$PWD/.build/qa"
