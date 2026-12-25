#!/bin/bash
# Local, user-only VST3 install. Keep earlier releases outside the audio plug-in tree.
set -euo pipefail
cd "$(dirname "$0")/.."
folder="$HOME/Library/Audio/Plug-Ins/VST3/Iteration"
name="Reverse Lift.vst3"
identifier="local.iteration.reverselift.vst3"
dest="$folder/$name"
plist=Contents/Info.plist
codesign --verify --strict "dist/$name"
[[ "$(plutil -extract CFBundleIdentifier raw "dist/$name/$plist")" == "$identifier" ]]
if [[ -L "$dest" ]] || { [[ -e "$dest" ]] && [[ "$(plutil -extract CFBundleIdentifier raw "$dest/$plist" 2>/dev/null || true)" != "$identifier" ]]; }; then
    echo "Another product occupies $dest. Leaving it in place." >&2
    exit 1
fi
if [[ -d "$dest" ]] && diff -qr "dist/$name" "$dest" >/dev/null; then
    echo "Up to date at $dest"
    exit 0
fi
mkdir -p "$folder" .build
stage="$(mktemp -d .build/install-XXXXXXXX)"
ditto "dist/$name" "$stage/$name"
codesign --verify --strict "$stage/$name"
if [[ -d "$dest" ]]; then
    mkdir -p "$stage/previous"
    mv "$dest" "$stage/previous/$name"
    echo "Backed up $dest to $stage/previous"
fi
if ! mv "$stage/$name" "$dest"; then
    if [[ -d "$stage/previous/$name" && ! -e "$dest" ]]; then
        mv "$stage/previous/$name" "$dest"
    fi
    exit 1
fi
codesign --verify --strict "$dest"
diff -qr "dist/$name" "$dest"
echo "Installed $dest"
