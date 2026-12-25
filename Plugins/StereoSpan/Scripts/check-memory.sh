#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/sanitize
src=(Source/DSP/Engine.cpp Source/DSP/Settings.cpp Source/DSP/Preview.cpp Tests/Engine.cpp)
if [[ -f Tools/Pack.py ]]; then
    python3 Tools/Pack.py Resources .build/sanitize/Textures.cpp
    src+=(.build/sanitize/Textures.cpp)
fi
xcrun clang++ -std=c++20 -O1 -g -fno-omit-frame-pointer -fsanitize=address,undefined \
    -fno-sanitize-recover=all -Wall -Wextra -ISource/DSP "${src[@]}" -o .build/sanitize/check
.build/sanitize/check
