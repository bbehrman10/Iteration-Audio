# Reverse Lift

Iteration · Plug-in version 1.2.0 · VST3 · macOS 13 or later

The [Mac installer](https://iteration.wtf/install/) is signed with Developer ID and notarized by Apple. Choose **Customize** to install just **Reverse Lift**.

In Ableton Live, search **Plug-Ins** for **Reverse Lift**. Group by vendor to see **Iteration**.

![Reverse Lift](Documentation/Editor.png)

Make a new WAV from a vocal, chord or drum. Reverse Lift reverses the selected sound, feeds it through a stereo reverb, keeps the wet tail, then reverses that tail. It renders a separate clip. The track passes through with zero reported latency.

## Capture from Live

1. Insert the VST3 on an audio track. Click **Capture**, then play the part once. Recording waits for a signal. Click **Finish** or let it stop after 15 seconds.
2. Drag in the left waveform to select the first word, chord or hit. Drag an end handle to adjust. **Auto** selects about 720 ms at the first onset. **All** selects up to the first 15 seconds.
3. Start with **Vocal Bloom**. Click **Swell** to audition just the new clip. Click **Both** to audition it running into the selected source. Preview temporarily replaces the plug-in output. Live must be processing the track for plug-in preview.
4. Select **Swell only** and drag the orange waveform or **Drag WAV to Live** onto an empty audio track. Align its **right edge** with the beginning of the original sound. Leave enough earlier space for the lead-in.
5. **With source** appends the unprocessed selection. Use that clip in place of the matching original section to avoid doubling.

## Work from a file

Drop a file from Finder onto the editor or use **Open**. If a clip in the Live arrangement doesn’t expose a file to the editor, use Capture.

The [source build](#build-from-source) includes a standalone app with piano and kick examples. Space previews both. Command-E saves a WAV.

Dragging creates a permanent file in ~/Music/Iteration/Reverse Lift/. Each drag gets a unique filename. Save WAV lets you choose a location. Keep referenced WAVs in place or use Collect All and Save in Live before moving a project.

**Save your audio.** The sound stays available when reopening the same editor instance. Captures and source audio are temporary and are not embedded in plug-in state. Save or drag the result before closing the set, removing the device or reloading it.

## Timing and tone

- **Length** follows host tempo when Host is lit. A bar is four beats. At 120 BPM one bar is 2 s. Editing Free Time switches to seconds. Editing BPM switches to manual timing. File BPM recalls the file’s estimate. The tempo range is 40–300 BPM.
- **Gap** reserves silence at the end of that duration, up to 75% of the swell. The dry cue stays on the same frame.
- **Rise** shapes the approach to the hit. **Room** changes decay and movement. Pitch affects the wet source only. Tone, Width and Peak shape the finished swell.
- HIT marks the seam. The small blue portion previews the dry selection. The export selector determines whether it is included.
- The WAV is stereo 32-bit float at the source rate. The appended dry selection keeps its own level.

## Controls

Use the preset name to open the factory list or save and load a JSON patch. The arrows step through presets. A and B hold two settings for this editor session. The copy button copies the active slot to the other one. Power bypasses the device.

Drag knobs up and down. Hold Shift for fine changes. Click a number to type a value or double-click the knob to reset. Right-click the panel or use the menu for zoom and patches. The main parameters support host automation.

## Factory patches

```text
 0  Vocal Bloom
 1  Quick Breath
 2  Cloud Nine
 3  Snare Pickup
 4  Deep Pull
 5  Half Bar
 6  Before Midnight
 7  High Fifth
 8  Dotted Air
 9  Negative Space
10  Tape Ghost
11  Four Bar Lift
```

## Build from source

The commands below create local development builds, including `dist/Reverse Lift.app`. Apple notarization is a separate [release step](../../docs/Release.md#sign-and-verify).

This independent project builds for Apple silicon and Intel. Use Xcode tools, Git, CMake 3.25 or later and Ninja. The build script checks pinned SDK revisions, produces both architectures, signs the products locally, runs Steinberg’s validator and tests the finished bundles in a local host.

```sh
Scripts/build.sh
Scripts/smoke.sh
Scripts/check-memory.sh
```

The build stays inside this folder. Run `Scripts/install-plugin.sh` to install or update the VST3 under `~/Library/Audio/Plug-Ins/VST3/Iteration/`. The script checks the product identifier and saves any earlier version it replaces under `.build`. Reload Live when convenient after updating an active plug-in.

SDK licenses accompany the plug-ins. The examples use original Sound recordings. Audio processing stays local. The reader handles mono and stereo files supported by macOS at 8–384 kHz, up to about 67 million frames per file.

## Offline rendering

Run these commands from this project directory with unused output names.

```sh
.build/release/Render --presets
.build/release/Render Resources/Keys.wav Swell.wav 0 120
.build/release/Render Resources/Keys.wav Preview.wav 0 120 with-source 0 2 -9
```

Command-line preset numbers start at zero. Optional fields after the BPM are whether to include the source, the selection start and end in seconds, and the wet peak in dBFS.

