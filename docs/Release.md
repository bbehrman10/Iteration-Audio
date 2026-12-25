# Prepare a Mac release

Use a single downloadable file named **Iteration-Mac.pkg**. Keep the collection version in [VERSION](../VERSION). The release tag should carry the version, for example `v1.2.0`. Avoid encoding a product count in the repo, installer or link. Give each updated plug-in a new version while preserving its existing identity.

## Local checklist

1. Review the source, artwork, SDK notices and redistribution terms. Only include files required to build, test, document or package the plug-ins.
2. Update the collection version and changed plug-in metadata. Run the [catalog refresh and tests](Adding.md#refresh-and-verify) from a clean checkout. Always rebuild all projects for a release.
3. Review the editor screenshots and instructions. Confirm each proposed first preset exists. Test a saved session made with the prior version. Check the release notes for any changes in compatibility.
4. Test the unsigned installer locally. Check selected and default components, update behavior and the user VST3 folder. Leave the development installer in `out/local`.

## Preview builds

Keep unsigned builds separate from the public installer. After building and testing all projects, `python3 Scripts/package.py --unsigned-beta` writes a separate package to `out/beta`. Run `python3 Scripts/test-installer.py out/beta/Iteration-Mac.pkg` and verify its SHA-256. Keep the warning next to every beta download. For a stable release, use the signed workflow below.

## Sign and verify

For public distribution obtain your own Developer ID Application and Developer ID Installer identities. Use a Mac that can access both through Keychain. Set the shell variables below to their full names. Omit private keys and credentials from the project.

```sh
python3 Scripts/package.py --application "$APPLICATION_IDENTITY" --installer "$INSTALLER_IDENTITY"
python3 Scripts/test-installer.py out/signed/Iteration-Mac.pkg
pkgutil --check-signature out/signed/Iteration-Mac.pkg
```

The packaging script signs copies of the VST3s with hardened runtime and a timestamp. It builds a Developer ID Installer package, expands it, and checks the signatures and payload. Signing does not submit a package to Apple.

Use [Apple’s notarization process](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution) with an authorized account for the final signed package. Wait for acceptance, staple the ticket and validate it. After stapling, regenerate the checksum because the package bytes have changed.

Submit the signed package using an authorized Keychain profile. The following command sends the package to Apple. Check the result for **Accepted** before continuing.

```sh
xcrun notarytool submit out/signed/Iteration-Mac.pkg --keychain-profile "$NOTARY_PROFILE" --wait
```

Staple the ticket and verify the release from the repository root.

```sh
xcrun stapler staple out/signed/Iteration-Mac.pkg
python3 Scripts/verify-release.py --write-checksum
```

This checks the Developer ID Installer signature, the attached ticket, Gatekeeper and the install choices before writing the final checksum. To verify a download, place both release files in the same folder and run `python3 Scripts/verify-release.py path/to/Iteration-Mac.pkg` without the write option.

Download and test the stapled file on another Mac with normal security settings. Check a clean install, a selected subset, an upgrade and an uninstall. Verify both architectures on appropriate hardware. Check Ableton Live can find the devices and reopen a saved set.

## Publish the release

The collection links to [iteration.wtf](https://iteration.wtf/). Keep the direct download URL stable. Publish the verified `Iteration-Mac.pkg` and its final `SHA256SUMS.txt` together in the site’s `downloads/` directory. Update the site’s version label, download size and local file checker with the new package size and SHA-256 digest. Refresh cache keys on the download links.

Run `python3 Scripts/catalog.py update`, `python3 Scripts/catalog.py check` and `python3 Scripts/test-catalog.py` in the source repository. Keep certificates, signing requests, notarization credentials, and build output out of this repository.

Download the public copy in a fresh browser and repeat `Scripts/verify-release.py` on the retrieved files. Check the site’s file checker against both the new package and an older copy. Confirm the installation guide and audio demos still load.

[Collection](../README.md)
