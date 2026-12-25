# Velvet Hall

Iteration · Plug-in version 1.2.0 · VST3 · macOS 13 or later

The [Mac installer](https://iteration.wtf/install/) is signed with Developer ID and notarized by Apple. Choose **Customize** to install just **Velvet Hall**.

In Ableton Live, search **Plug-Ins** for **Velvet Hall**. Group by vendor to see **Iteration**.

![Velvet Hall editor](Documentation/Editor.png)

For a lead vocal, try **Vocal Plate**. For a return track, use **Hall Send** or **Deep Return** at 100% Mix. Automate your send up on just the last word of the phrase. The reverb rings after the word. Reverse Lift can create a swell leading into it.

## Set the room

- **Hall, Plate, Chamber and Cathedral** change the internal path lengths, early reflections and diffusion. Size adjusts the path lengths. Automating Size can bend the pitch of a ringing tail.
- **Silk** rounds the top, **Bright** lets more high frequencies through, and **Copper** darkens and softens the input.
- **Decay** sets the target midrange decay. Bass time scales it in the low range. Damping makes the high end disappear faster on each pass. Low cut and High cut filter the send and return.
- **Diffusion** increases the density of the initial reflections. Early shifts the balance toward nearby reflections.
- **Sync** selects a rhythmic pre-delay. Free follows the Pre-delay knob. The screen gives the effective delay in milliseconds. Increase it to keep consonants or a drum attack clear.
- **Drift** and **Rate** move the individual delay paths. **Width** changes only the wet stereo field. **Duck** reduces the wet signal while the input is loud.
- **Freeze** holds the current reverb and closes the input to the late reflections. Engage it after the sound starts. Release to return to the current decay. Stop or reset transport to clear the effect memory when the host deactivates processing.
- **Mix** uses an equal-power crossfade. Zero returns the untouched input. At 100% only the reverb remains.

The upper display illustrates how frequencies decay. The lower strips show three seconds of actual input and reverb peaks, with a separate readout for ducking. Choose sufficient extra time on export for the tail you want.

## Controls and files

Drag a knob vertically. Hold Shift for finer control, click its number to type a value or double-click to reset it. Choose the preset name for the factory menu, JSON save and load. A and B compare two settings in this editor session. Use the small arrow between them to copy the current settings to the other slot. Power bypasses processing. Right-click for zoom and display options.

In the standalone player included with the [source build](#build-from-source), use Space for play or pause. Stop rewinds. Click the waveform to jump, or Shift-click to snap to the nearest beat. Choose the clip name for three included loops. Drop a file or press Command-O for your own material. Changing tempo adjusts the effect clock and leaves playback speed alone.

Command-E writes a stereo 32-bit float WAV at the source rate. Choose the source length for a loop or add a tail of up to 90 seconds. An added tail fades during its last 45 ms. Export processes the file from the beginning with the current settings. Record in Live to capture automation.

## Factory presets

```text
 0  Velvet Sky
 1  Vocal Plate
 2  Cathedral Air
 3  Drum Room
 4  Copper Dusk
 5  Chrome Splash
 6  Midnight Float
 7  Wooden Stage
 8  Vocal Afterglow
 9  Liquid Alloy
10  Hall Send
11  Deep Return
```

## Build from source

The commands below create local development builds, including `dist/Velvet Hall.app`. Apple notarization is a separate [release step](../../docs/Release.md#sign-and-verify).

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
.build/release/Render Resources/Keys.wav Example.wav 2 120 14
```

