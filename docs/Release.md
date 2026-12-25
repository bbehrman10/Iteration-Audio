# Prepare a Mac release

Use a single downloadable file named **Iteration-Mac.pkg**. Keep the collection version in [VERSION](../VERSION). The release tag should carry the version, for example `v1.2.0`. Avoid encoding a product count in the repo, installer or link. Give each updated plug-in a new version while preserving its existing identity.

## Local checklist

1. Review the source, artwork, SDK notices and redistribution terms. Only include files required to build, test, document or package the plug-ins.
2. Update the collection version and changed plug-in metadata. Run the [catalog refresh and tests](Adding.md#refresh-and-verify) from a clean checkout. Always rebuild all projects for a release.
3. Review the editor screenshots and instructions. Confirm each proposed first preset exists. Test a saved session made with the prior version. Check the release notes for any changes in compatibility.
4. Test the unsigned installer locally. Check selected and default components, update behavior and the user VST3 folder. Leave the development installer in `out/local`.

## Sign and verify

For public distribution obtain your own Developer ID Application and Developer ID Installer identities. Use a Mac that can access both through Keychain. Set the shell variables below to their full names. Omit private keys and credentials from the project.

```sh
python3 Scripts/package.py --application "$APPLICATION_IDENTITY" --installer "$INSTALLER_IDENTITY"
python3 Scripts/test-installer.py out/signed/Iteration-Mac.pkg
pkgutil --check-signature out/signed/Iteration-Mac.pkg
```

The packaging script signs copies of the VST3s with hardened runtime and a timestamp. It builds a Developer ID Installer package, expands it, and checks the signatures and payload. Signing does not submit a package to Apple.

Use [Apple’s notarization process](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution) with an authorized account for the final signed package. Wait for acceptance, staple the ticket and validate it. After stapling, regenerate the checksum because the package bytes have changed.

```sh
cd out/signed
xcrun stapler validate Iteration-Mac.pkg
spctl --assess --type install --verbose=4 Iteration-Mac.pkg
shasum -a 256 Iteration-Mac.pkg > SHA256SUMS.txt
shasum -a 256 -c SHA256SUMS.txt
```

Download and test the stapled file on another Mac with normal security settings. Check a clean install, a selected subset, an upgrade and an uninstall. Verify both architectures on appropriate hardware. Check Ableton Live can find the devices and reopen a saved set.

## Publish the release

Attach **Iteration-Mac.pkg** and **SHA256SUMS.txt** as assets on the stable GitHub release. Explain the Mac and VST3 requirements, what changed and how to install. Check that the downloaded installer matches the published digest.

After the first stable release exists, put its actual GitHub owner and repo, separated by a single slash, in `packaging/repository.txt`. Run `python3 Scripts/catalog.py update` and `python3 Scripts/catalog.py check` from the root. Confirm the download works in a signed-out browser before including it in the announcement.

The generated README and gallery use [GitHub’s latest-release download format](https://docs.github.com/en/repositories/releasing-projects-on-github/linking-to-releases). Before the repository is configured they link to local installation guidance. No script in this checkout uploads a release or creates a repository.

[Collection](../README.md)
