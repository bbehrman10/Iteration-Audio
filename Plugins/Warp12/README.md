# Warp 12

Iteration · Plug-in version 1.2.1 · VST3 · macOS 13 or later

One knob controls filtering, pitch, echo and reverb across twelve modes. Pick a mode, raise **Build** over the phrase, then return it to **0%** on the downbeat. The dry signal comes back on that sample. The delay, pitch and reverb buffers clear so a previous build cannot spill into the next one.

The [Mac installer](https://iteration.wtf/install/) is signed with Developer ID and notarized by Apple. Choose **Customize** to install just **Warp 12**.

![Warp 12 in the third bar of a Climb build](Documentation/Warp12.png)

## Install and verify

If you downloaded the earlier beta, [check your copy](https://iteration.wtf/install/#blocked) first. Both installers use the same filename. Quit your audio apps, open the signed **Iteration-Mac.pkg** and follow the prompts.

The installer puts `Warp 12.vst3` in `~/Library/Audio/Plug-Ins/VST3/Iteration/`. In Live, open **Plug-Ins** and search for **Warp 12**. If it’s missing, enable **Use VST3 Plug-In System Folders** in Live’s plug-in settings and click **Rescan**. [Rescan or remove a plug-in](../../docs/Install.md#if-a-plug-in-does-not-appear) · [Ableton browser troubleshooting](https://help.ableton.com/hc/en-us/articles/115000349184-VST-AU-plug-in-doesn-t-appear-in-Live-s-Browser)

Version 1.2.1 groups Warp 12 under **Iteration** and preserves mode order, audio and automation in existing sessions.

[Hear Warp 12 on a loop](https://iteration.wtf/audio/#Warp12) or [try it in a session](#use-it-in-a-session).

## Use it in a session

1. Search your effects for **Warp 12** under **Iteration**. Insert the VST3 on a drum group, music bus or master. Leave some headroom before it.
2. Start with **HORIZON** on a full mix or **CLIMB** on a synth group. Play the loudest part and check how it sounds around 30% and 75%.
3. Draw a ramp on **Build** from 0% at the start to your chosen peak just before the drop. Place the next point at 0% on the drop. For a gentler transition, taper to zero over the last few milliseconds. A hard cut in a sustained waveform can click.
4. Move the effect before your final limiter if you are using one. The level follower aims to maintain loudness through the sweep. Its soft peak control leaves the dry signal untouched.

The plug-ins follow host tempo. **LOCAL** means the host hasn't supplied tempo yet and the delay uses 128 BPM. The standalone player's bar selector and **Auto Build** are for preview and file export. In a DAW the automation lane sets the length and shape.

### Controls

| Action | Gesture |
| --- | --- |
| Change Build | Drag the dial vertically, scroll over it, or use ↑ and ↓ with the panel focused. Hold Shift for smaller steps. |
| Enter a value | Click the percentage or press Return. Enter a value from 0 to 100. |
| Return to dry | Double-click or Option-click the dial, or press Escape. |
| Compare dry and wet | Click the power button. Bypass keeps your setting and clears the tails. |
| Switch mode | Click a key, or use ← and →. A short fade smooths the change. |
| Pause the animation | Right-click the panel and uncheck **Animate starfield**. The player and VST3 also offer zoom choices where the host allows resizing. |

Some hosts intercept keyboard shortcuts. The panel also provides mouse and accessibility controls.

### Pick the shape of the build

| Index | Mode | Character | Echo |
| --- | --- | --- | --- |
| 0 | HORIZON | Wide wash that opens up the stereo field | ¼ + ½ |
| 1 | FLARE | Short bright reflections with octave sparkle | ⅛ + ¼ |
| 2 | FLYBY | Panning echoes that move across the speakers | ¼ |
| 3 | ECLIPSE | Dark, low-pitched space with a long decay | ½ |
| 4 | DIVE | Pitch falls as the filter rises | ¼ |
| 5 | JETWASH | A moving flanger with a metallic edge | ⅛ + ½ |
| 6 | CLIMB | Repeats climb toward an octave above the source | ⅛ |
| 7 | AURORA | Sustained hall with an octave in the feedback | ½ |
| 8 | ROTOR | A gate that moves from eighths toward sixteenths | ⅛ + ¼ |
| 9 | GLINT | Rapid left-right repeats with a short room | ⅛ |
| 10 | AIRLOCK | Narrow, resonant sweep that pulls out the body | ¼ + ½ |
| 11 | IGNITION | Driven pitch climb with a gate that accelerates to thirty-seconds | ⅛ + ¼ |

## Build from source

The standalone player and Audio Unit are available as source builds. The commands below sign development copies locally. Apple notarization is a separate [release step](../../docs/Release.md#sign-and-verify).

Use current Xcode command-line tools with the macOS SDK, Git, CMake 3.25+ and Ninja. The first build fetches pinned public versions of Steinberg's VST3 SDK and Apple's AudioUnitSDK into `.build`. The SDK licenses are included in their respective bundles.

```sh
Scripts/build.sh
Scripts/install-plugin.sh
auval -v aufx Wb12 Fldk
```

`Scripts/install-plugin.sh` installs the locally built VST3 and Audio Unit. It checks signatures and backs up previous Warp 12 builds under `.build/install-*/previous`. The Audio Unit goes in `~/Library/Audio/Plug-Ins/Components/Warp 12.component`. In Live, enable **Use Audio Units v2** to load the local Audio Unit. To remove it, quit your DAW and move that bundle out of Components.

The build runs Steinberg's validator and `Scripts/smoke.sh`. The native test host loads both formats, drives their actual Cocoa views, tests state restoration and compares their automated audio with the C++ engine. The standalone check renders through AVAudioEngine in offline mode. UI captures and test WAVs go to `.build/qa`. `Scripts/test-media.sh` adds codec and file checks with Python 3 and FFmpeg. `Scripts/package.sh` uses FFmpeg with libmp3lame to refresh the examples and create a verified macOS ZIP.

The processor accepts rates from 8 to 768 kHz. The VST3 validator logs messages when its 1,234.568 Hz and 1,234,567.8 Hz probes are rejected. Those two rates are outside this range. The suite reports 537 passes and zero failures on both architectures.

For an additional check after installation, run `swift Tests/InstalledAU.swift` from the project root. This loads Warp 12 through Apple's Audio Unit registry and plays the Orbit loop through all twelve modes in AVAudioEngine's offline mode. It verifies that each build changes the audio and that the dry samples on both sides match the source exactly.

The CLI uses the mode indices in the table and refuses to overwrite a file. These examples create a rise plus one dry bar, a full track with a specified drop and a fixed 40% setting, respectively.

```sh
.build/release/Render Resources/Orbit.wav rise.wav 128 4 6
.build/release/Render Resources/Orbit.wav track.wav 128 2 6 --drop 5.5
.build/release/Render Resources/Relay.wav echo.wav 174 8 2 0.4
```

### Implementation and assets

The shared [C++ engine](Source/DSP/Processor.cpp) processes mono or stereo input with no added latency. It combines a swept high-pass, filtered tempo delays, two overlapping pitch heads, an eight-line feedback reverb, stereo movement and linked gain correction. A fourth-order high-pass at 200 Hz or higher keeps sub-bass out of the echo send. A change in tempo crossfades between delay taps. The audio callback uses preallocated buffers.

The [two demo loops](Resources) were generated with Sound and edited for length, level and loop seams. The cockpit [illustration](Resources/Horizon.png) was made using the built-in image generator. See the [artwork notes](Documentation/Artwork.md). AppKit and Core Graphics draw the faceplate, controls, meters and star trails.

### Standalone player demos

To hear the built-in demos, build the standalone app and open **dist/Warp 12.app**. Choose **CLIMB** and press **B**. The house loop builds for four bars. Listen for the first kick when the pitch and echoes cut away. Press **⌘2**, choose **IGNITION** and press **B** again to hear an eight-bar build at 174 BPM.

After building, run `Scripts/examples.sh` with FFmpeg installed to render WAV and MP3 examples in **dist/Listen**. Both 128 BPM examples start with the same loop. Each one includes a dry bar after the build. The WAVs preserve the engine output. The MP3 copies have 1.8 dB of extra headroom for encoding.

| Mode | Timing | Listen |
| --- | --- | --- |
| HORIZON | 4 bars at 128 BPM, drop at 7.500 s | WAV and MP3 · HORIZON-128 |
| CLIMB | 4 bars at 128 BPM, drop at 7.500 s | WAV and MP3 · CLIMB-128 |
| IGNITION | 8 bars at 174 BPM, drop at 11.034 s | WAV and MP3 · IGNITION-174 |

### Build into a specific moment in a file

1. Drag a local audio file onto the app or press **⌘O**. Check the BPM. A filename with a label like `128 BPM` takes precedence over the onset estimate. Click the tempo to correct it. Changing BPM changes the effect timing and leaves playback speed alone.
2. Choose 1, 2, 4, 8, 16 or 32 bars in 4/4. Press **⌘D** and type the desired drop time in seconds or as minutes and seconds, such as `1:30.250`. Warp 12 works backward from that time. At 128 BPM a four-bar build lasts 7.5 seconds.
3. Alternatively, press **⌘K** to set the start, click the waveform or Shift-click to snap to the nearest bar measured from the start of the file. Hover over the waveform to see start and drop times. A cyan marker shows your cue and an amber marker shows an upcoming drop within the file.
4. Press **B** to audition the build. Press **B** during the rise to drop early and continue dry. Moving the dial takes over manually. Space plays or pauses, **⌘R** stops and clears the cue. **⌘1** and **⌘2** reload the two demos.
5. Press **⌘E** and select the export range. **Whole file** applies the build between the cue and drop, preserving the decoded audio on both sides. It is available when the entire build fits inside the source. **Build only** and **build + 1 dry bar** loop the input as needed. **Current setting** holds the dial value from the cue to the end and respects bypass. Automated builds enable the effect and start at zero.

Exports are stereo 32-bit float WAVs at the source rate. Pick a new destination. The app protects the loaded source and its demo files. Mono files feed both sides. Files are decoded in memory with a 67,108,864-frame limit, about 23 minutes at 48 kHz. For longer material, use the plug-in in your DAW.
