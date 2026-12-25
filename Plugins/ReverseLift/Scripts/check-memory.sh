#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/sanitize
src=(Source/DSP/Engine.cpp Source/DSP/Settings.cpp Source/DSP/Preview.cpp Tests/Engine.cpp)
xcrun clang++ -std=c++20 -O1 -g -fno-omit-frame-pointer -fsanitize=address,undefined \
    -fno-sanitize-recover=all -Wall -Wextra -ISource/DSP "${src[@]}" -o .build/sanitize/check
.build/sanitize/check
