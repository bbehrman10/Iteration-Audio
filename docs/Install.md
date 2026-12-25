# Install Iteration Audio on a Mac

Use a VST3 host on **macOS 13 or later**, on Apple silicon or Intel. Installation is for your Mac user account. The effects run offline. The VST3 installer includes the plug-ins only. Standalone apps and optional Audio Units are available to build from source.

## One installer for the collection

[Download for Mac](https://iteration.wtf/downloads/Iteration-Mac.pkg) · [Installation guide](https://iteration.wtf/install/) · [Listen to the collection](https://iteration.wtf/audio/)

**Unsigned beta.** The package hasn’t been signed with Developer ID or notarized by Apple. If macOS blocks it, leave your security settings on and wait for the signed version. The GitHub source archive is for developers.

1. Save your current song and quit the apps that use your plug-ins.
2. Open **Iteration-Mac.pkg** in Finder. Click **Continue**. To install only some effects, choose **Customize** and leave the ones you want checked.
3. Finish installation. Reopen your music app and give it time to scan the new files.
4. In **Ableton Live**, open **Plug-Ins** and type a name such as **Reverse Lift**. Look under **Iteration** when grouping by vendor. **Warp 12** is listed under **Flight Deck** for compatibility.

You can run the installer again to add effects. Deselecting a previously installed plug-in leaves it in place. Keep a copy of older builds outside your scanned folders if you expect to roll back.

## If a plug-in does not appear

- Open **Live → Settings → Plug-Ins**. Turn on **Use VST3 Plug-In System Folders** and click **Rescan**. Wait for Live to finish and search the full **Plug-Ins** category again. See [Ableton’s Mac plug-in guide](https://help.ableton.com/hc/en-us/articles/209068929-Using-AU-and-VST-plug-ins-on-macOS).
- Check the locations below in Finder. Avoid keeping duplicate copies in multiple plug-in folders.
- After updating a plug-in while it was in use, save and restart your music app to load the new copy.
- If the installer is missing, damaged or flagged by macOS, check the release page and publisher. Leave macOS security settings enabled. For an official download you can compare its checksum with `SHA256SUMS.txt` in the same release.
- This installer targets VST3. A host that only loads Audio Units needs a separate compatible build.

## Find or remove a plug-in

Quit your music apps. In Finder, press **Shift-Command-G**, paste `~/Library/Audio/Plug-Ins/VST3/` and press Return.

| Plug-in | Where to look |
| --- | --- |
| Warp 12 | `Warp 12.vst3` in this folder |
| Other Iteration effects | `Iteration/`, one `.vst3` per effect |

Move just the plug-ins you want to remove to a folder outside the VST3 tree. Restart your host. Saved projects need their plug-ins to play back as before. Keep any WAVs or presets used in projects.

[Back to the collection](../README.md)
