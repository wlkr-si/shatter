# Package Shatter for Mac

Use an Apple silicon Mac with the [build tools](../README.md#build-from-source), Python 3.9 or later and `uvx`. The Apple Development and Developer ID Application certificates must belong to the same team. Keep their private keys in Keychain.

1. Set the version in `core/protocol.blood`. Update the README and add notes under `docs/releases`. Commit, run `tools/land` and make the optimized build from that commit with `tools/bundle`. Leave the installed app running.
2. Prepare a copy in a new folder outside the checkout. Inspect the installer at both resolutions.
3. Set `SHATTER_SIGN_IDENTITY` to the Developer ID Application certificate fingerprint and `NOTARY_PROFILE` to a saved notarytool Keychain profile. An isolated signing keychain can be selected with `SHATTER_SIGN_KEYCHAIN`. The packager also accepts the App Store Connect key variables `ASC_KEY_PATH`, `ASC_KEY_ID` and `ASC_ISSUER_ID` in place of the profile. Keep credentials outside the checkout.

```sh
out="$(mktemp -d)"
tools/package "$out" --prepare build/Shatter.app
tools/package "$out"
tools/package "$out" --verify
```

The packager signs from the native library and window helper out to the app. It compares the designated requirements, submits the app to Apple, staples the ticket and creates the final ZIP. It signs, notarizes and staples the disk image separately. It checks Gatekeeper, mounts the image without opening Finder and compares the two apps file by file.

Keep the hidden work directory private. The submission IDs and receipts there let the same command resume after a wait. If submission itself was interrupted, check `notarytool history` before retrying. When checking public downloads, put all three files in a clean directory and run `tools/package DIRECTORY --verify` from the release tag.

Tag the verified commit as `vVERSION`. Attach only the DMG, ZIP and SHA256SUMS to a draft release, compare the uploaded digests and publish. Check the public downloads and run the signed app against the example pictures in an isolated home with shortcuts disabled. Update [Homebrew](https://github.com/wlkr-si/homebrew-tap) with the ZIP checksum and [the download page](https://wlkr.si/shatter) with the DMG and release tag.
