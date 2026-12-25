#!/bin/bash
# Run from the checkout. Building never installs, opens a DAW, or publishes.
set -eu
cd "$(dirname "$0")/.."
if [ "$(uname -s)" != Darwin ]; then echo "These plug-in bundles require macOS." >&2; exit 1; fi
for tool in xcrun git cmake ninja python3 codesign plutil iconutil; do
    command -v "$tool" >/dev/null || { echo "Please install $tool." >&2; exit 1; }
done
catalog="$(python3 Scripts/catalog.py list)"
names=()
while IFS= read -r tag; do names+=("$tag"); done <<< "$catalog"
if [ "$#" = 0 ]; then set -- "${names[@]}"; fi
mkdir -p .build/reports
for tag in "$@"; do
    if ! printf '%s\n' "${names[@]}" | grep -F -x -q -- "$tag"; then
        echo "Choose a project from ${names[*]}" >&2
        exit 1
    fi
    log="$PWD/.build/reports/$tag.log"
    echo "Building and testing $tag"
    if ! (cd "Plugins/$tag" && Scripts/build.sh) >"$log" 2>&1; then
        tail -n 55 "$log" >&2
        exit 1
    fi
    tail -n 3 "Plugins/$tag/.build/release/vst-validation.log"
done
echo "Build and host tests passed. Reports are in .build/reports."

