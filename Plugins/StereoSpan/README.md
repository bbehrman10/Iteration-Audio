# Stereo Span

Iteration · Plug-in version 1.2.0 · VST3 · macOS 13 or later

The [Mac installer](https://iteration.wtf/install/) is signed with Developer ID and notarized by Apple. Choose **Customize** to install just **Stereo Span**.

In Ableton Live, search **Plug-Ins** for **Stereo Span**. Group by vendor to see **Iteration**.

![Stereo Span editor](Documentation/Editor.png)

Start with **Open Horizon** on a chord bus. Pull Width down to 35% during the last four bars of a build and return to 128% on the downbeat. Leave the kick and bass centered. **Before the Drop** and **Wide Landing** give you two starting points.

## Shape the field

- **Width** scales all three side bands together. Zero is mono. Choose **Neutral Field** for a clean starting point at 100%. Mix at zero returns the unaltered input at its original level.
- **Low, Mid, High** adjust three complementary bands. Low split and High split set the boundaries. The small meters show side energy before the master width, bass lock and guard.
- **Mono** in the Bass section applies a 24 dB per octave high-pass to the side signal below the chosen cutoff. Try **Anchor the Sub** for a 138 Hz setting.
- **Spread** creates width from the upper part of a mono signal. Diffuse uses two different all-pass paths. Slap adds a short delay. Double combines two offsets. Use a stereo track to hear the difference.
- **Guard** reduces side energy when it begins to outweigh the center. The number by Width shows the reduction. Guard has attack and release, so check the result in mono and watch the output meters. Large widths can raise individual channel peaks.

## Check the result

The scope plots paired samples. A vertical trace is mono. A horizontal one indicates opposite polarity. IN and OUT are short-term correlation measurements. A negative reading is a reason to listen in mono.

Monitor selects the mix, the mono sum, the isolated side channel played in the center or the change from the original before output trim. Set Monitor back to **Stereo** before bouncing. The normal stereo path leaves the mono sum intact at 0 dB output. Spread enters left and right with opposite signs.

## Controls and files

Drag a knob vertically. Hold Shift for finer control, click its number to type a value or double-click to reset it. Choose the preset name for the factory menu, JSON save and load. A and B compare two settings in this editor session. Use the small arrow between them to copy the current settings to the other slot. Power bypasses processing. Right-click for zoom and display options.

In the standalone player included with the [source build](#build-from-source), use Space for play or pause. Stop rewinds. Click the waveform to jump, or Shift-click to snap to the nearest beat. Choose the clip name for three included loops. Drop a file or press Command-O for your own material. Changing tempo adjusts the effect clock and leaves playback speed alone.

Command-E writes a stereo 32-bit float WAV at the source rate. Choose the source length for a loop or add a tail of up to 90 seconds. An added tail fades during its last 45 ms. Export processes the file from the beginning with the current settings. Record in Live to capture automation.

## Factory presets

```text
 0  Open Horizon
 1  Anchor the Sub
 2  Before the Drop
 3  Wide Landing
 4  Cymbal Lift
 5  Double the Lead
 6  Mono to Stereo
 7  Floating Pads
 8  Centered Vocal
 9  Master Touch
10  Mono Check
11  Neutral Field
```

## Build from source

The commands below create local development builds, including `dist/Stereo Span.app`. Apple notarization is a separate [release step](../../docs/Release.md#sign-and-verify).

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
.build/release/Render Resources/Keys.wav Example.wav 6 120 0
```

