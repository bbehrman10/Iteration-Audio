# Iteration Audio

Free VST3 plug-ins for **macOS 13 and later**. Apple silicon and Intel. No account, trial period or activation key.

<!-- release:start -->

**[Download for Mac](https://iteration.wtf/downloads/Iteration-Mac.pkg)** · Unsigned beta · [Installation guide](https://iteration.wtf/install/)

Choose all the effects or just your favorites. macOS may block this beta until Apple signing and notarization are complete.

<!-- release:end -->

[Listen to the demos](https://iteration.wtf/audio/) · [See the editors](docs/Editors.md) · [Rescan or uninstall](docs/Install.md#find-or-remove-a-plug-in)

Build a transition, tune a one-shot or turn a word into a reverse reverb swell. Choose a plug-in below for its guide. Each one works independently.

<!-- catalog:start -->

## The collection · 10 plug-ins

| Plug-in | What it does | First preset |
| --- | --- | --- |
| [Warp 12](Plugins/Warp12/README.md) | One knob for filter sweeps, echoes and a clean drop. Appears under Flight Deck. | Climb |
| [Kick Loom](Plugins/KickLoom/README.md) | Keep the attack of a kick and tune a new tail. Export the result as a WAV. | House Knock |
| [Curve Pilot](Plugins/CurvePilot/README.md) | Draw synchronized volume, filter, pan and stutter curves. | Sixteenth Roll |
| [Echo Relay](Plugins/EchoRelay/README.md) | Pitch, accelerate and capture your own delay throws. | Stairway Throw |
| [Reverse Lift](Plugins/ReverseLift/README.md) | Make a reverse reverb swell from a word, hit or chord. | Vocal Bloom |
| [Cloud Rise](Plugins/CloudRise/README.md) | Wash a sound into a transition and choose how the tail returns. | Four Bar Launch |
| [Grain Orbit](Plugins/GrainOrbit/README.md) | Freeze, scatter and pitch small pieces of incoming audio. | Moon Dust |
| [Tape Bloom](Plugins/TapeBloom/README.md) | Add pitch drift, hiss and saturation with six independent sections. | Lost Cassette |
| [Velvet Hall](Plugins/VelvetHall/README.md) | Shape the space around a sound with a modulated reverb. | Cathedral Air |
| [Stereo Span](Plugins/StereoSpan/README.md) | Set the width of three bands and control the bottom end separately. | Open Horizon |

<!-- catalog:end -->

## Try it on a track

- **Reverse Lift** can turn the first syllable of a vocal into a swell. Drag the rendered WAV onto another track and align its right edge with the start of the word.
- **Curve Pilot** can repeat the end of a phrase. Try Sixteenth Roll for the last beat of a bar and automate the effect back to dry on the next beat.
- **Warp 12** runs a transition from one dial. Pick Climb, raise Build over four bars and return it to zero on the downbeat.

## For developers

Each folder under [Plugins](Plugins) is a self-contained project with its own engine, native interface, tests and guide. One [catalog](packaging/instruments.json) supplies the table above, editor gallery, build list and macOS installer choices.

[Build from source](docs/Build.md) · [Add a plug-in](docs/Adding.md) · [Prepare a release](docs/Release.md) · [Credits and SDKs](docs/Credits.md)
