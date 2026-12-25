# Tape Bloom

Iteration · Plug-in version 1.2.0 · VST3 · macOS 13 or later

The [Mac installer](https://iteration.wtf/install/) is signed with Developer ID and notarized by Apple. Choose **Customize** to install just **Tape Bloom**.

In Ableton Live, search **Plug-Ins** for **Tape Bloom**. Group by vendor to see **Iteration**.

![Tape Bloom](Documentation/Editor.png)

Try **Golden Hour** on keys, **Drum Glue** on percussion or **Lost Cassette** for a pronounced effect. Wear scales the treatment. Mix blends it with the dry signal. At 0% Mix the output matches the latency-aligned input, even with output trim set.

- **Texture** mixes tape hiss and vinyl dust. Choose Cassette, Vinyl or Blend. With Follow on, noise falls away when the input stops.
- **Wobble** varies playback speed with adjustable wow rate.
- **Drive** selects tape, tube or console saturation. The distortion path works at four times the session rate.
- **Digital** reduces the sample rate and bit depth. Clock chooses the reduced rate.
- **Space** sets the amount of stereo ambience. Time controls decay.
- **Magnet** introduces brief losses of level and high frequencies. Flutter adds quicker pitch instability.

Each colored switch bypasses its section. Tone and Width shape the overall result. The needles show input and output peak levels, with 0 at −12 dBFS. The right meter shows stereo output.

The plug-in reports approximately 8 ms of delay to the host for pitch movement on either side of the dry sound. The standalone bounce removes that delay. Turn Follow off only for a continuous noise bed.

## Standalone player

The [source build](#build-from-source) includes a standalone player.

Press Space to play or pause. The square stops and rewinds. Click the waveform to cue, or hold Shift to snap to a beat. The clip name opens three demo loops. Use Command-O, the folder icon or a file drop to try your own audio. The tempo control changes the effect clock. The source keeps its original speed. Check the estimate for unlabeled files.

Command-E renders a stereo 32-bit float WAV at the original rate. Export begins at the start of the file with fresh effect memory and compensates the effect latency. Record the live output in your DAW to preserve an evolving performance. You can include six seconds for the tail.

## Controls

Use the preset name to open the factory list or save and load a JSON patch. The arrows step through presets. A and B hold two settings for this editor session. The copy button copies the active slot to the other one. Power bypasses the device.

Drag knobs up and down. Hold Shift for fine changes. Click a number to type a value or double-click the knob to reset. Right-click the panel or use the menu for zoom and patches. The main parameters support host automation.

## Factory patches

```text
 0  Golden Hour
 1  Pressed Vinyl
 2  Home Video
 3  Reel Bus
 4  Tube Console
 5  Lost Cassette
 6  8-Bit Camera
 7  Piano Room
 8  Amber Wash
 9  Broken Capstan
10  Drum Glue
11  After Midnight
```

## Build from source

The commands below create local development builds, including `dist/Tape Bloom.app`. Apple notarization is a separate [release step](../../docs/Release.md#sign-and-verify).

This independent project builds for Apple silicon and Intel. Use Xcode tools, Git, CMake 3.25 or later and Ninja. Python 3 packs both noise recordings into the binary. The build script checks pinned SDK revisions, produces both architectures, signs the products locally, runs Steinberg’s validator and tests the finished bundles in a local host.

```sh
Scripts/build.sh
Scripts/smoke.sh
Scripts/check-memory.sh
```

The build stays inside this folder. Run `Scripts/install-plugin.sh` to install or update the VST3 under `~/Library/Audio/Plug-Ins/VST3/Iteration/`. The script checks the product identifier and saves any earlier version it replaces under `.build`. Reload Live when convenient after updating an active plug-in. The optional AUv2 bundle in **dist/Tape Bloom.component** is tested locally. The script leaves it in `dist` to avoid duplicate entries.

SDK licenses accompany the plug-ins. The examples use original Sound recordings. Audio processing stays local. The reader handles mono and stereo files supported by macOS at 8–384 kHz, up to about 67 million frames per file.

## Offline rendering

Run these commands from this project directory with unused output names.

```sh
.build/release/Render --presets
.build/release/Render Resources/Keys.wav Example.wav 0 120
```

Command-line preset numbers start at zero.

