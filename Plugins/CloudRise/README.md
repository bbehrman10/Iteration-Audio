# Cloud Rise

Iteration · Plug-in version 1.2.0 · VST3 · macOS 13 or later

The [Mac installer](https://iteration.wtf/install/) is signed with Developer ID and notarized by Apple. Choose **Customize** to install just **Cloud Rise**.

In Ableton Live, search **Plug-Ins** for **Cloud Rise**. Group by vendor to see **Iteration**.

![Cloud Rise editor](Documentation/Editor.png)

Start with **Clean Start** on a chord or vocal bus. In Live automate **Rise** from 0% to 100% over the buildup, then put a point at 0% on the downbeat. **Cut** clears the wash and restores the dry signal on that sample. Choose **Spill** to let echoes and reverb overlap the next phrase.

## One control for a build

**Rise** drives the low cut, reverb send, harmony, echo and dry level. **Curve** changes the response. A positive setting saves the steepest movement for the end. The Shaped display shows the resulting amount after Curve. The little traces at the bottom show the incoming signal and the wet return.

For a hands-free test choose **Four Bar Launch**. In a timed Ramp, Rise sets the maximum and the rise repeats on a grid of four beats per bar. The display shows the ramp position. The grid follows Live’s musical position when supplied. Use Manual when the start of the build falls off that grid or the song uses a different meter.

- **Low cut** sets how much bottom end leaves during a build. Lower it or try **Keep the Kick** to preserve dry weight. A particularly clean option is to keep the drums and sub on their own bus.
- **Wash** drives the diffuse space. Decay determines how long it rings. Echo time follows host BPM. Echo controls the delayed return and its feedback.
- **Harmony** chooses an octave above, fifth, octave below or slight detune. **Shimmer** blends that voice into the wet signal. It never transposes your dry signal.
- **Width** changes the wet stereo field. **Light** sets the high-frequency content of the wash. **Mix** blends the whole effect. Zero passes the original sample through at unity. Output trims the effect when active.
- **Cut** clears the buffers at zero. For a smoother audible fade, use Spill and let the effect decay. A new active ramp can begin even while an old tail is fading. In Live record automation or resample the track to preserve the timing of a custom sweep.

## Controls and files

Drag a knob vertically. Hold Shift for finer control, click its number to type a value or double-click to reset it. Choose the preset name for the factory menu, JSON save and load. A and B compare two settings in this editor session. Use the small arrow between them to copy the current settings to the other slot. Power bypasses processing. Right-click for zoom and display options.

In the standalone player included with the [source build](#build-from-source), use Space for play or pause. Stop rewinds. Click the waveform to jump, or Shift-click to snap to the nearest beat. Choose the clip name for three included loops. Drop a file or press Command-O for your own material. Changing tempo adjusts the effect clock and leaves playback speed alone.

Command-E writes a stereo 32-bit float WAV at the source rate. Choose the source length for a loop or add a tail of up to 90 seconds. An added tail fades during its last 45 ms. Export processes the file from the beginning with the current settings. Record in Live to capture automation.

## Factory presets

```text
 0  Daybreak
 1  Four Bar Launch
 2  Triplet Rush
 3  Silk Clouds
 4  Night Tide
 5  Keep the Kick
 6  Jet Stream
 7  Delay Throw
 8  Fifth Heaven
 9  Eight Bar Build
10  One Bar Fill
11  Clean Start
```

## Build from source

The commands below create local development builds, including `dist/Cloud Rise.app`. Apple notarization is a separate [release step](../../docs/Release.md#sign-and-verify).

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
.build/release/Render Resources/Keys.wav Example.wav 1 120 0
```

