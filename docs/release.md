# Package Shatter for Mac

Use an Apple silicon Mac with the [build tools](../README.md#build-from-source), Python 3.9 or later and `uvx`. The Apple Development and Developer ID Application certificates must belong to the same team. Keep their private keys in Keychain.

1. Set the version in `core/protocol.blood` and add notes under `docs/releases`. Commit, run `tools/land` and make the optimized build from that commit with `tools/bundle`. Leave the installed app running.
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

Run the signed app against the example pictures in an isolated home with shortcuts disabled. Then publish from the same folder.

```sh
tools/release "$out" --dry-run
tools/release "$out"
```

This needs GitHub access and, beside this checkout or at `WLKR_RELEASE`, a checkout of the studio release service with its own access. It publishes the tag and the three files on GitHub, downloads them again and compares them, updates the version and checksum in [Homebrew](https://github.com/wlkr-si/homebrew-tap), then publishes and checks the [update feed](https://wlkr.si/release/shatter/desktop/stable.json). Every step can be repeated, so run the same command again after a failure. [The download page](https://wlkr.si/shatter) and the README follow the feed.

Building Shatter needs none of this.

## Rehearse an update

Use a disposable copy with its own home and launchd label. Only a copy outside Applications reads `updates/trial.json`. Set `feed` to `https://wlkr.si/release` or to a local server on `http://127.0.0.1:PORT/release`, and `method` to `direct`, `brew` or `unknown`.

```sh
trial="$(cd "$(mktemp -d)" && pwd -P)"
export SHATTER_DEV=1 SHATTER_HOME="$trial/home" SHATTER_LABEL=si.wlkr.shatter.dev.trial
mkdir -p -m 700 "$trial/home" "$trial/home/updates"
ditto build/Shatter.app "$trial/Shatter.app"
echo '{"feed":"https://wlkr.si/release","method":"direct"}' > "$trial/home/updates/trial.json"
shatter="$trial/Shatter.app/Contents/MacOS/Shatter"
"$shatter" up --no-keys --json
"$shatter" update check --json
"$shatter" update install --json
"$shatter" update restart --json
"$shatter" down --json
```

To see an offer, build the copy with a lower version than the feed. The exchange needs a signed and notarized ZIP on the feed even for a rehearsal.
