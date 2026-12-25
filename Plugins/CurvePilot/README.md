# Curve Pilot

Iteration · Plug-in version 1.2.0 · VST3 · macOS 13 or later

The [Mac installer](https://iteration.wtf/install/) is signed with Developer ID and notarized by Apple. Choose **Customize** to install just **Curve Pilot**.

In Ableton Live, search **Plug-Ins** for **Curve Pilot**. Group by vendor to see **Iteration**.

![Curve Pilot](Documentation/Editor.png)

Put Curve Pilot on a bass, pad or chord track. Try **House Pump** for a steady pulse and **Tight Kick** for a quicker recovery. For a build, draw the shape you want and automate **Mix** down to 0% at the drop. That point restores the original signal and level.

## Edit a curve

- Select Volume, Filter, Pan or Stutter. Its small lamp switches the lane on and off. Selecting a tab preserves that switch. Drawing or choosing a shape enables the lane.
- Drag through the 17 nodes to draw. Depth and Bend belong to the selected lane. Smooth affects all four. Increase Smooth if a fast gate clicks.
- The grid spans one cycle. The dim trace shows input peaks and the bright trace shows processed audio. The vertical line is the playhead.
- On the Filter lane, a high node opens the filter. Edge sets where the closed end lands. For a build, try High pass and draw a descending line. Use **Enable** below Filter Type to hear it.
- Change Cycle for straight, dotted, triplet or multi-bar timing. Phase offsets the whole shape.

## Repeat actual audio

![Stutter lane](Documentation/Stutter.png)

Choose **Sixteenth Roll** and select the pink **Stutter** tab. At 120 BPM, a quarter-note cycle plays the first 125 ms of the main input live, then repeats that slice three times. Choose a shorter Slice than Cycle. The readout under Direction gives the number of divisions per cycle, including the original. No audio recorded before you turn the lane on is needed.

- Draw the blend between live audio at the bottom and the captured slice at the top. The other three lanes process the result. Depth scales the curve. Phase moves the automation curve while capture stays on the cycle.
- Shorten Gate for gaps between repeats. Pick Forward, Reverse or Ping pong for the playback direction. Switching direction or slice length starts a fresh capture.
- **Last Beat Fill** brings in rapid repeats toward the end of a bar. **Mirror Slice** alternates playback direction. **Backspin Key** records a new slice on each external trigger.
- Clock captures on the cycle. Input and Sidechain capture on a detected transient. In all modes, the sample comes from the main input.
- To create a build, automate Stutter depth up over the last bar. Return Mix to 0% right on the drop for a dry signal.

Version 1.1 preserves 1.0's VST3 parameter IDs and loads its VST3 states and JSON patches with Stutter disabled.

## Follow a kick in Live

1. Insert the VST3 on the track you want to duck. Choose **Follow the Kick**.
2. Open the sidechain section of the device in Live and select the kick track under Audio From. Only the main input goes to the output.
3. Start with **Low**. **Full** follows the whole key signal. Lower Threshold if hits don’t trigger. Raise Retrigger if a kick triggers twice.
4. The envelope plays once per hit, then rests at its final node. Leave the rightmost Volume point at 100% for unity between hits.

**Clock** follows transport. **Input** triggers from this track. **Sidechain** uses an external key. The standalone player includes a tempo-following kick. Choose a custom file in the Sidechain menu or drop one onto that button. Custom keys play at their recorded speed and loop independently.

## Standalone player

The [source build](#build-from-source) includes a standalone player.

Press Space to play or pause. The square stops and rewinds. Click the waveform to cue, or hold Shift to snap to a beat. The clip name opens three demo loops. Use Command-O, the folder icon or a file drop to try your own audio. The tempo control changes the effect clock. The source keeps its original speed. Check the estimate for unlabeled files.

Command-E renders a stereo 32-bit float WAV at the original rate. Export begins at the start of the file with fresh effect memory and compensates the effect latency. Record the live output in your DAW to preserve an evolving performance.

## Controls

Use the preset name to open the factory list or save and load a JSON patch. The arrows step through presets. A and B hold two settings for this editor session. The copy button copies the active slot to the other one. Power bypasses the device.

Drag knobs up and down. Hold Shift for fine changes. Click a number to type a value or double-click the knob to reset. Right-click the panel or use the menu for zoom and patches. The main parameters support host automation.

## Factory patches

```text
 0  House Pump
 1  Tight Kick
 2  Soft Knees
 3  Follow the Kick
 4  Self Duck
 5  Trance Steps
 6  Double Dip
 7  Velvet Sweep
 8  Bass Lift
 9  Wide Pendulum
10  Cross Traffic
11  Night Signal
12  Sixteenth Roll
13  Last Beat Fill
14  Mirror Slice
15  Backspin Key
```

## Build from source

The commands below create local development builds, including `dist/Curve Pilot.app`. Apple notarization is a separate [release step](../../docs/Release.md#sign-and-verify).

This independent project builds for Apple silicon and Intel. Use Xcode tools, Git, CMake 3.25 or later and Ninja. The build script checks pinned SDK revisions, produces both architectures, signs the products locally, runs Steinberg’s validator and tests the finished bundles in a local host.

```sh
Scripts/build.sh
Scripts/smoke.sh
Scripts/check-memory.sh
```

The build stays inside this folder. Run `Scripts/install-plugin.sh` to install or update the VST3 under `~/Library/Audio/Plug-Ins/VST3/Iteration/`. The script checks the product identifier and saves any earlier version it replaces under `.build`. Reload Live when convenient after updating an active plug-in. The optional AUv2 bundle in **dist/Curve Pilot.component** is tested locally. The script leaves it in `dist` to avoid duplicate entries.

SDK licenses accompany the plug-ins. The examples use original Sound recordings. Audio processing stays local. The reader handles mono and stereo files supported by macOS at 8–384 kHz, up to about 67 million frames per file.

## Offline rendering

Run these commands from this project directory with unused output names.

```sh
.build/release/Render --presets
.build/release/Render Resources/Keys.wav Example.wav 0 120
.build/release/Render Resources/Keys.wav Sidechain.wav 3 120 Resources/Kick.wav
```

Command-line preset numbers start at zero.

