# Credits and dependencies

The plug-ins use C++ processing engines and native macOS editors. The controls and meters are drawn in code.

| Dependency | How it is used | License in build |
| --- | --- | --- |
| [Steinberg VST3 SDK](https://github.com/steinbergmedia/vst3sdk/tree/3cdf9ca5d1f5b1b21e0a86832aa4abe55607bd96) | VST3 interface, metadata tool and validator | `Contents/Resources/vst3sdk.txt` in each VST3 |
| [Apple AudioUnitSDK](https://github.com/apple/AudioUnitSDK/tree/bd98b31feff57a15989fcfab4cd86dc63382b1ac) | Optional Audio Unit builds | `Contents/Resources/AudioUnitSDK.txt` in each component |

Each project’s `Scripts/dependencies.sh` checks pinned SDK revisions. SDK checkouts stay in ignored build folders. The SDKs retain their own license terms.

## Assets

The demonstration recordings use original material generated with Sound. The demo loops were edited for playback. Kick Loom also synthesizes its studio kick locally. Tape Bloom uses two noise recordings for its texture controls. Warp 12 includes an original [illustration and artwork credits](../Plugins/Warp12/Documentation/Artwork.md). The editor images come from the native views.

The collection installer contains the VST3s and their runtime assets. Demo applications, optional Audio Units, rendered examples and promotional material are separate.

[Collection](../README.md)
