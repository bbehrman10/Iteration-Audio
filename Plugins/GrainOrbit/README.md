# Grain Orbit

Iteration · Plug-in version 1.2.0 · VST3 · macOS 13 or later

The [Mac installer](https://iteration.wtf/install/) is signed with Developer ID and notarized by Apple. Choose **Customize** to install just **Grain Orbit**.

In Ableton Live, search **Plug-Ins** for **Grain Orbit**. Group by vendor to see **Iteration**.

![Grain Orbit](Documentation/Editor.png)

Start with **Moon Dust** on a sustained chord or use **Micro Chorus** for subtle movement. Automate **Mix** to 0% to return to the dry sound.

- Drag left on the waveform to reach farther back in the last four seconds. Drag vertically to set pitch in semitones. The knob and number field allow fractional pitch. The small marks show active grains.
- Size controls each grain’s duration. Density sets the trigger rate in Free mode. Choose a note value in Grid to clock grains to the session. Envelope shapes their edges.
- Spray scatters reads across time. Scan moves the center. Detune spreads pitch. Reverse sets the chance of a backwards grain. Scatter adds octave or fifth offsets.
- Spread moves grains across the stereo field. Feedback sends them back through the buffer. Tone and Space filter and diffuse the result.
- Freeze holds the recording. Enable it after the sound arrives. Starting with Freeze on collects about 450 ms before holding. The recording lives in memory and clears when processing resets. Print a favorite texture to audio before closing the project.

Try **Glass Garden** on a vocal, freeze a vowel, drag down an octave and automate Mix. Leave a little dry sound for intelligibility.

## Standalone player

The [source build](#build-from-source) includes a standalone player.

Press Space to play or pause. The square stops and rewinds. Click the waveform to cue, or hold Shift to snap to a beat. The clip name opens three demo loops. Use Command-O, the folder icon or a file drop to try your own audio. The tempo control changes the effect clock. The source keeps its original speed. Check the estimate for unlabeled files.

Command-E renders a stereo 32-bit float WAV at the original rate. Export begins at the start of the file with fresh effect memory and compensates the effect latency. Record the live output in your DAW to preserve an evolving performance. You can include six seconds for the tail.

## Controls

Use the preset name to open the factory list or save and load a JSON patch. The arrows step through presets. A and B hold two settings for this editor session. The copy button copies the active slot to the other one. Power bypasses the device.

Drag knobs up and down. Hold Shift for fine changes. Click a number to type a value or double-click the knob to reset. Right-click the panel or use the menu for zoom and patches. The main parameters support host automation.

## Factory patches

```text
 0  Moon Dust
 1  Glass Garden
 2  Half Speed
 3  Reverse Echo
 4  Star Shower
 5  Dusty Eighths
 6  Broken Clock
 7  Night Swell
 8  Magnetic Choir
 9  Micro Chorus
10  Red Giant
11  Crystal Rain
```

## Build from source

The commands below create local development builds, including `dist/Grain Orbit.app`. Apple notarization is a separate [release step](../../docs/Release.md#sign-and-verify).

This independent project builds for Apple silicon and Intel. Use Xcode tools, Git, CMake 3.25 or later and Ninja. The build script checks pinned SDK revisions, produces both architectures, signs the products locally, runs Steinberg’s validator and tests the finished bundles in a local host.

```sh
Scripts/build.sh
Scripts/smoke.sh
Scripts/check-memory.sh
```

The build stays inside this folder. Run `Scripts/install-plugin.sh` to install or update the VST3 under `~/Library/Audio/Plug-Ins/VST3/Iteration/`. The script checks the product identifier and saves any earlier version it replaces under `.build`. Reload Live when convenient after updating an active plug-in. The optional AUv2 bundle in **dist/Grain Orbit.component** is tested locally. The script leaves it in `dist` to avoid duplicate entries.

SDK licenses accompany the plug-ins. The examples use original Sound recordings. Audio processing stays local. The reader handles mono and stereo files supported by macOS at 8–384 kHz, up to about 67 million frames per file.

## Offline rendering

Run these commands from this project directory with unused output names.

```sh
.build/release/Render --presets
.build/release/Render Resources/Keys.wav Example.wav 0 120
```

Command-line preset numbers start at zero.

