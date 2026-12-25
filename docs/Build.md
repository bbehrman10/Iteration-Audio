# Build and test

Use macOS 13 or later with Xcode command line tools, the macOS SDK, Git, CMake 3.25 or newer, Ninja and Python 3.9 or newer. Run these commands from the repository root in a logged-in graphical session. The tests instantiate real Cocoa editors. The first build fetches pinned SDK revisions over the network. Build products are signed locally.

## Start with one device

```sh
python3 Scripts/catalog.py check
python3 Scripts/test-catalog.py
Scripts/build.sh ReverseLift
```

Open `Plugins/ReverseLift/dist/Reverse Lift.app` to try the result. The VST3 sits next to it. Multiple project names are supported, for example `Scripts/build.sh Warp12 CurvePilot`. Use `python3 Scripts/catalog.py list` for the current names.

## Test and package everything

```sh
Scripts/build.sh
python3 Scripts/package.py
python3 Scripts/test-installer.py
```

The root driver calls each project’s `Scripts/build.sh` in its own directory. The build runs the engine, VST3 validator, host and application checks. Reports are kept under `.build/reports/`. Each device keeps its SDK, intermediate outputs and QA files in its own `.build/` and puts bundles in `dist/`. The executables include arm64 and x86_64. Run the tests on the intended hardware as well.

The default package command builds `out/local/Iteration-Mac.pkg`. It unpacks the installer again to check the contents and destinations. The choice test uses the macOS Installer service without changing plug-in folders. It exercises the default selection and each single-device selection. These steps leave your DAW and installed plug-ins alone. Local packages are unsigned and intended for development.

## Work inside a single project

Each `Plugins` folder includes independent source, resources, tests and a README with controls, optional renders and extra test commands. Run its scripts from that project directory. A project’s `Scripts/install-plugin.sh` is a separate, explicit action for a local developer install. Warp 12 also installs its Audio Unit via that script. The suite package only includes VST3s.

The extra Warp 12 media tests and listening examples need FFmpeg with MP3 encoding. The main build and suite installer do not need FFmpeg.

[Add a plug-in](Adding.md) · [Prepare a release](Release.md) · [Collection](../README.md)
