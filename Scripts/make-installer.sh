#!/bin/bash
# Build a local installer without touching installed plug-ins or opening an installer.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ $# -gt 1 || ( $# -eq 1 && "$1" != "--reveal" ) ]]; then
    echo "Usage: Scripts/make-installer.sh [--reveal]" >&2
    exit 2
fi
if [[ "$(uname -s)" != Darwin ]]; then
    echo "Build the Mac installer on macOS 13 or later." >&2
    exit 1
fi
missing=()
for tool in xcrun git cmake ninja python3 codesign plutil iconutil pkgbuild productbuild pkgutil shasum; do
    command -v "$tool" >/dev/null || missing+=("$tool")
done
if [[ -n "${missing[*]:-}" ]]; then
    echo "Missing tools: ${missing[*]}. See docs/Build.md for setup." >&2
    exit 1
fi
xcrun --sdk macosx --show-sdk-path >/dev/null
python3 -c 'import sys; sys.exit(0 if sys.version_info >= (3,9) else "Python 3.9 or newer is required.")'
python3 Scripts/catalog.py check
Scripts/build.sh
python3 Scripts/package.py
python3 Scripts/test-installer.py
(cd out/local && shasum -a 256 -c SHA256SUMS.txt)
pkg="$PWD/out/local/Iteration-Mac.pkg"
printf '\nReady for this Mac: %s\n' "$pkg"
echo "Save your work, quit your audio apps and open the package. Use Customize to select effects."
if [[ "${1:-}" == "--reveal" ]]; then
    open -R "$pkg"
fi
