#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
fetch() {
    local name="$1" tag="$2" url="$3" sha="$4"
    if [[ ! -d ".build/$name/.git" ]]; then
        git -c advice.detachedHead=false clone --branch "$tag" --depth 1 "$url" ".build/$name"
    fi
    if [[ "$(git -C ".build/$name" rev-parse HEAD)" != "$sha" ]]; then
        echo "Expected $name at $sha. Check .build/$name." >&2
        exit 1
    fi
}
fetch vst3sdk v3.8.1_build_84 https://github.com/steinbergmedia/vst3sdk.git 3cdf9ca5d1f5b1b21e0a86832aa4abe55607bd96
git -C .build/vst3sdk submodule update --init --depth 1 --jobs 4 base cmake pluginterfaces public.sdk
fetch AudioUnitSDK AudioUnitSDK-1.4.0 https://github.com/apple/AudioUnitSDK.git bd98b31feff57a15989fcfab4cd86dc63382b1ac
