#!/bin/bash
# Render the three examples through the same processor and automation as the app.
set -euo pipefail
cd "$(dirname "$0")/.."
stage="$(mktemp -d .build/previews-XXXXXXXX)"
mkdir -p dist/Listen
preview() {
    local name="$1" loop="$2" bpm="$3" bars="$4" mode="$5"
    .build/release/Render "Resources/$loop.wav" "$stage/$name.wav" "$bpm" "$bars" "$mode"
    # Leave headroom for peaks created during lossy encoding. Preserve the
    # float WAV unaltered for sample-accurate comparison against the dry loop.
    ffmpeg -nostdin -v error -n -i "$stage/$name.wav" -map_metadata -1 -af volume=-1.8dB -c:a libmp3lame -q:a 1 \
        -metadata title="Warp 12 • $name" "$stage/$name.mp3"
    ffmpeg -nostdin -v error -xerror -i "$stage/$name.mp3" -f null -
    mv "$stage/$name.wav" "$stage/$name.mp3" dist/Listen/
}
preview HORIZON-128 Orbit 128 4 0
preview CLIMB-128 Orbit 128 4 6
preview IGNITION-174 Relay 174 8 11
rmdir "$stage"
