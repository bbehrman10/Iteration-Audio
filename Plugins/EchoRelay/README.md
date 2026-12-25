# Echo Relay

Iteration · Plug-in version 1.2.0 · VST3 · macOS 13 or later

The [Mac installer](https://iteration.wtf/install/) is signed with Developer ID and notarized by Apple. Choose **Customize** to install just **Echo Relay**.

In Ableton Live, search **Plug-Ins** for **Echo Relay**. Group by vendor to see **Iteration**.

![Echo Relay editor](Documentation/Editor.png)

Put **Stairway Throw** on a vocal. Automate Feed on for just the last word, then off. The eight repeats climb two semitones at a time and arrive closer together. Switch Cut on at the downbeat and back off before the next throw.

## Capture a throw in Live

1. Press **Rec Wet** before the phrase and start playback. Stop the recorder after the last repeat. The 30-second limit keeps the take in memory. This records only the echoes before Mix and Output, including the initial delay. A bypassed section records silence.
2. Drag **Drag WAV** onto an audio track, or click it to save elsewhere. Each drag creates a new stereo float WAV at the current sample rate in **~/Music/Iteration/Echo Relay/**. A dragged file can be referenced by your project, so keep it or use Live’s Collect All and Save.
3. Line the start of the capture up with the point you started recording. Trim silence if needed. Save a take before starting another one, replacing the plug-in or closing the project. Raw capture preserves your levels and the exact start and stop, so allow space for the tail.

## Build your own pattern

- **Feed** accepts new audio. Closing it lets the existing repeats play out. **Hold** cycles the most recent division of input. Engage it after a sound has entered the delay. **Cut** clears the audio immediately and keeps the echo path silent until released.
- Drag across the columns to set eight repeat levels. The horizontal handle is the drawn level. The bright portion includes the Sustain falloff. The white meter follows the audio. Raising an unused column increases Repeats.
- **Division** syncs to project tempo. Choose Free to use the millisecond slider. The first interval spans 25 ms to 2 s. **Speed up** shortens each following gap as you turn right. Turning it left spreads repeats further apart. The line under the columns shows their relative timing.
- **First** sets the first transposition and **Step** adds semitones per repeat. The total is limited to two octaves in either direction. Each pitched repeat uses overlapping slices, so short transients can spread around the indicated time.
- **Clean**, **Tape** and **Radio** shape the tone and saturation of the repeats. Duck holds the echoes back under a strong input. Route and Width determine stereo movement.
- **Mix** keeps dry at unity through 50%, then brings dry down to zero at 100%. Use **Dotted Send** or **Print the Climb** on a return. Leave headroom when aligning a lot of repeats.

## Controls and files

Drag a knob vertically. Hold Shift for finer control, click its number to type a value or double-click to reset it. Choose the preset name for the factory menu, JSON save and load. A and B compare two settings in this editor session. Use the small arrow between them to copy the current settings to the other slot. Power bypasses processing. Right-click for zoom and display options.

In the standalone player included with the [source build](#build-from-source), use Space for play or pause. Stop rewinds. Click the waveform to jump, or Shift-click to snap to the nearest beat. Choose the clip name for three included loops. Drop a file or press Command-O for your own material. Changing tempo adjusts the effect clock and leaves playback speed alone.

Command-E writes a stereo 32-bit float WAV at the source rate. Choose the source length for a loop or add a tail of up to 90 seconds. An added tail fades during its last 45 ms. Export processes the file from the beginning with the current settings. Record in Live to capture automation.

## Factory presets

```text
 0  Night Train
 1  Stairway Throw
 2  Falling Triplets
 3  Answer the Voice
 4  Reel Slap
 5  Glass Octave
 6  Radio Chops
 7  Run to the Drop
 8  Octave Shadow
 9  Power Down
10  Dotted Send
11  Print the Climb
```

## Build from source

The commands below create local development builds, including `dist/Echo Relay.app`. Apple notarization is a separate [release step](../../docs/Release.md#sign-and-verify).

Use Xcode command line tools, Git, CMake 3.25 or later and Ninja. Each project builds independently. The scripts check the pinned SDK revisions and produce universal Apple silicon and Intel binaries. The VST3, Audio Unit and standalone app are locally signed for this Mac.

```sh
Scripts/build.sh
Scripts/smoke.sh
Scripts/check-memory.sh
Scripts/install-plugin.sh
```

`Scripts/install-plugin.sh` copies the local VST3 into `~/Library/Audio/Plug-Ins/VST3/Iteration/` and backs up an earlier version of this product under `.build`. The optional Audio Unit stays in dist so Live has one listing. Rescan in Live after installing an update. The local host tests use no speakers or microphone. SDK licenses accompany the builds. Demo clips are original Sound recordings. Processing stays on your Mac.

The command-line renderer uses a zero-based preset number, BPM and optional extra seconds. Use an unused output filename.

```sh
.build/release/Render --presets
.build/release/Render Resources/Keys.wav Example.wav 11 120 4
```

