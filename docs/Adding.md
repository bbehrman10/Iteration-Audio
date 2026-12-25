# Add a plug-in

The public collection name and the asset name `Iteration-Mac.pkg` stay the same as the collection grows. A project can be built on its own before joining the catalog.

## Create the project

Create `Plugins/YourProject/` alongside the existing devices. Keep its engine, native editor, tests, assets and dependencies inside its own folder. Provide a `README.md`, an editor image in `Documentation`, `CMakeLists.txt`, `Resources/VST.plist`, `Source/Plugin/VST.mm` and an executable `Scripts/build.sh`. Follow an existing project’s build and test contracts.

Choose fresh macOS bundle IDs, a VST3 processor class ID and unique Objective-C class names. If you also build an AU, give it a new component identity. Verify the names in source, plists, build scripts and host tests. Keep IDs stable after release so a saved session can find the right effect.

## Register it once

Add an object to [packaging/instruments.json](../packaging/instruments.json). Its position sets the display and build order.

| Field | Meaning |
| --- | --- |
| `project` | Directory name in `Plugins`. Used as the installer choice and in its package receipt identifier. |
| `name` | Visible plug-in name, executable name and bundle stem. |
| `id` | The VST3 bundle’s `CFBundleIdentifier`. |
| `cid` | VST3 processor class ID, exactly 32 uppercase hexadecimal digits. |
| `vendor` | Vendor as reported to the VST3 host. |
| `folder` | Single directory below the user VST3 folder, normally `Iteration`. The empty string preserves a root install. |
| `version` | Device version with three numeric parts. Match the VST3 plist and module metadata. |
| `image` | PNG filename inside the project’s `Documentation` folder. |
| `description` | Short summary shown in the installer and catalog. |
| `try` | A real first preset or mode to select. |

The device build should produce `dist/<name>.vst3` with a license notice, module metadata and both VST3 snapshot sizes. It must record a passing validator report under `.build/release/vst-validation.log`. If your plug-in requires an additional runtime file, review the packaging allowlist in `Scripts/package.py` and extend it narrowly for the new resource.

## Refresh and verify

```sh
python3 Scripts/catalog.py update
python3 Scripts/catalog.py check
python3 Scripts/test-catalog.py
Scripts/build.sh
python3 Scripts/package.py
python3 Scripts/test-installer.py
```

The update command regenerates the README sections and the offline gallery. The build driver, installer choices and package verifier read the same catalog. The catalog test creates a temporary next entry and checks for duplicate identifiers. No example plug-in is installed.

Bump the collection’s `VERSION` when preparing a release and refresh again. Bump a device’s own version when its binary changes. Unchanged projects can keep their versions. Test older saved sessions, automation and state. Check a single-device install, an update and a fresh full install.

[Build and test](Build.md) · [Collection](../README.md)
