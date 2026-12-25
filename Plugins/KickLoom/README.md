# Kick Loom

Iteration · Plug-in version 1.2.0 · VST3 · macOS 13 or later

The [Mac installer](https://iteration.wtf/install/) is signed with Developer ID and notarized by Apple. Choose **Customize** to install just **Kick Loom**.

In Ableton Live, search **Plug-Ins** for **Kick Loom**. Group by vendor to see **Iteration**.

Kick Loom is a one-shot designer. For a playable MIDI kit, drag the finished WAV into Simpler or a Drum Rack pad.

![Kick Loom editor](Documentation/Editor.png)

## Make a kick

1. Try **House Knock** with the built-in studio kick. Press **Kick** for a single hit and **4 Beats** to check the spacing. Host tempo is used when the button beside Tempo is lit. Editing Tempo switches to a manual rate.
2. For a different attack, drop a file from Finder or click **Open**. In Live you can also insert the effect on a track, press **Capture**, play a sound and press **Finish**. Capture waits for signal and records up to 15 seconds. In the app, **Demos** offers a studio kick, a recorded kick and a piano attack.
3. On the left, click the start of a hit or drag across it. Move either handle to refine the region, up to 550 ms. **Auto** finds the first onset and selects about 425 ms. **Source** previews the selection.
4. Set **Note** by ear against your bass, or click **Match** to adopt the estimated note and cent offset. The left readout describes the source. The right readout shows the new tail. The detector looks for a steady low tone in the body of the hit. With very short, noisy or layered sounds the estimate can be unreliable. Below 52% confidence, Match leaves your tuning alone.
5. Choose **Full kick** and drag **Drag WAV to Live** to a pad or audio track. **Save WAV** lets you pick a location. The exported file is a single stereo 32-bit float WAV at the source sample rate, even if you just auditioned four beats.

The VST3 normally passes the track through unchanged. Preview temporarily replaces the sound at the plug-in output. The host needs to be processing the track for preview. The [source build](#build-from-source) includes a standalone app for designing sounds away from the set.

## Shape the layers

- **Click**, **Trim** and **High pass** set the level, length (2–160 ms) and low cut of the original attack. **Flip** reverses its polarity. **Nudge** shifts the layers by up to 8 ms. Positive values delay the bass and negative values delay the click. Compare in mono and keep the alignment that hits hardest.
- **Body** controls the synthesized mono bass. **Length** sets the whole hit to 65–1800 ms. Shorten it until there is space before the next bass note.
- **Drop** controls how far above the target note the synthesized pitch starts, in semitones. **Sweep** sets how fast it falls. Choose **Level** or **Pitch** and draw across the 13 handles. The pitch view zooms into the sweep. The last endpoint stays fixed at silence or the target note. **Reset** restores the selected curve.
- **Harmonics** and **Drive** add bite. **Peak** sets the final sample peak. For layering, choose **Click** or **Body** before previewing and exporting. Each export is leveled to Peak, so lower the individual layers when mixing them back together.

![Pitch envelope](Documentation/Pitch.png)

## Recall and files

The VST3 stores the selected portion of the source and the sound settings with the set. Keep your original recording to reselect a different hit later. JSON presets store sound settings only. A and B let you compare two sets of controls on the same source.

Dragged WAVs stay in `~/Music/Iteration/Kick Loom/` with unique filenames including the pitch and layer. Keep them in place or use Live’s **Collect All and Save** before moving your project.

Click the preset name to open the list, load a patch or save one. Use the arrows to move between presets. Drag knobs vertically, Shift-drag for finer control, click a number to type or double-click to reset. The menu includes zoom and display options. In the app use Space for a kick, Command-R for four beats, Command-O to open a file and Command-E to save a WAV.

## Factory sounds

| Number in editor | Sound | Number in editor | Sound |
| --- | --- | --- | --- |
| 01 | Solid Floor | 07 | Redline |
| 02 | House Knock | 08 | Keep the Attack |
| 03 | Deep Room | 09 | Snap Back |
| 04 | Break Punch | 10 | Warehouse |
| 05 | Long Eight | 11 | Pure Sine |
| 06 | Round Analog | 12 | Short Pocket |

## Build from source

The commands below create local development builds, including `dist/Kick Loom.app`. Apple notarization is a separate [release step](../../docs/Release.md#sign-and-verify).

This independent project builds a universal Apple silicon and Intel VST3 and app. Use the Xcode command line tools, Git, Ninja and CMake 3.25 or later. The scripts check the pinned SDK revision, sign the products locally, validate the plug-in and run the engine and host tests.

```sh
Scripts/build.sh
Scripts/smoke.sh
Scripts/check-memory.sh
Scripts/install-plugin.sh
```

`Scripts/install-plugin.sh` places the local VST3 in `~/Library/Audio/Plug-Ins/VST3/Iteration/` and backs up a previous build of this product under `.build`. SDK license files accompany the bundles. The starter kick is synthesized locally. The two recorded demos use original Sound recordings.

The offline renderer accepts a file or --studio, an unused WAV destination, zero-based preset, target Hz, start time in seconds, mode and BPM. Use auto for the preset pitch or first onset. Modes are full, click, body, source and four.

```sh
.build/release/Render --presets
.build/release/Render --studio House.wav 1
.build/release/Render Resources/Kick.wav Tuned.wav 3 43.65 auto full 128
.build/release/Render --studio Check.wav 4 auto auto four 128
```
