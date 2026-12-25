#!/bin/bash
# User-only plug-in installation. Do not close a DAW or reset any of its caches.
set -euo pipefail
cd "$(dirname "$0")/.."
base="$HOME/Library/Audio/Plug-Ins"
mkdir -p "$base/VST3/Iteration" "$base/Components" .build
stage="$(mktemp -d .build/install-XXXXXXXX)"
sourceNames=("Warp 12.vst3" "Warp 12.component")
targets=("VST3/Iteration" "Components")
ids=("local.flightdeck.warp12.vst3" "local.flightdeck.warp12.au")
for i in 0 1; do
    name="${sourceNames[$i]}"
    dest="$base/${targets[$i]}/$name"
    plist="Contents/Info.plist"
    codesign --verify --strict "dist/$name"
    [[ "$(plutil -extract CFBundleIdentifier raw "dist/$name/$plist")" == "${ids[$i]}" ]]
    if [[ -L "$dest" ]] || { [[ -e "$dest" ]] && [[ "$(plutil -extract CFBundleIdentifier raw "$dest/$plist" 2>/dev/null || true)" != "${ids[$i]}" ]]; }; then
        echo "Existing plug-in at $dest is unrelated. Leaving it in place." >&2
        exit 1
    fi
    ditto "dist/$name" "$stage/$name"
    codesign --verify --strict "$stage/$name"
done
for i in 0 1; do
    name="${sourceNames[$i]}"
    dest="$base/${targets[$i]}/$name"
    if [[ -d "$dest" ]]; then
        if diff -qr "dist/$name" "$dest" >/dev/null; then
            echo "Current: $dest"
            continue
        fi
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
    echo "Installed $dest"
done

# Retire only a matching older Warp build outside this collection.
legacy="$base/VST3/Warp 12.vst3"
if [[ -d "$legacy" && ! -L "$legacy" ]] &&
   [[ "$(plutil -extract CFBundleIdentifier raw "$legacy/Contents/Info.plist" 2>/dev/null || true)" == "local.flightdeck.warp12.vst3" ]] &&
   grep -q 'A3802CE17F4A4D35B41150E876025812' "$legacy/Contents/Resources/moduleinfo.json" &&
   codesign --verify --strict "$legacy"; then
    mkdir -p "$stage/legacy"
    mv "$legacy" "$stage/legacy/"
    echo "Previous Warp 12 backed up in $stage/legacy"
fi
