# Shatter

Capture, read, mark up, compare and share pictures on macOS. [Try a selection](https://wlkr.si/shatter) or start with the [guide](docs/guide.md).

Press **Command–Shift–2** and drag. Press **F** to draw a freehand outline. Want to point something out? Press **A** while selecting, draw your arrow and hit **Return**.

![Changing an arrow on a dashboard before capturing it](docs/pictures/move-arrow.png)

Need the window behind a floating panel? Point at the panel, press **W** to [reveal the window](docs/guide.md#capture-a-window) and click. You can also drag around just the part you want.

Drop a file into the Library to edit a copy. Compare two versions, put them side by side or turn them into a looping GIF. Open an animation to scrub through it, keep a frame as a still or edit the whole sequence. You can also [drive Shatter by command](skills/shatter/SKILL.md).

## Install

[Download Shatter for Mac](https://wlkr.si/release/shatter/desktop/stable/macos-arm64-dmg) · [Release notes and checksums](https://github.com/wlkr-si/shatter/releases/latest)

Shatter is in alpha. You need an Apple silicon Mac running macOS 15 or later. Open the disk image, drag Shatter to **Applications** and open it there. Look for the broken bone in your menu bar. The first capture asks for [Screen Recording access](docs/guide.md#macos-screen-access).

To install both the app and the `shatter` command with Homebrew, run:

```sh
brew install --cask wlkr-si/tap/shatter
```

The disk image includes the same command at `/Applications/Shatter.app/Contents/MacOS/Shatter`.

Shatter looks for new versions and [updates itself](docs/guide.md#updates) when you ask. A Homebrew copy tells you the command to run.

### Build from source

Use [Blood 0.0.26](https://github.com/anomalyco/blood/releases/tag/v0.0.26), Xcode 26 or later and [rustup](https://rustup.rs).

```sh
git clone https://github.com/wlkr-si/shatter && cd shatter
tools/install
```

That puts Shatter in Applications, links the `shatter` command into `~/.local/bin` and starts it. Run it again to update, while Shatter is idle. `shatter uninstall --dry-run` shows what removing it would move to the Trash.

The local build signs with your Apple Development certificate, which Xcode makes for any Apple account. Without one it still works, but macOS asks for access again after every update.

To try it without installing, use a private library and no shortcuts:

```sh
tools/dev up --no-keys
tools/dev import examples/dashboard.png
tools/dev shot library.png --page library
tools/dev down
```

This copy works with files and generated frames. You can [drive a whole session offscreen](docs/guide.md#try-shatter-offscreen) without putting a window on your desktop.

## Limits

Live recording from the menu through Stop Recording still needs a hands-on check.

Shatter covered 57 to 87 in 100 private values by itself on pictures it had not seen. On the latest two sets, it outlined 108 of 119 misses and partial covers for you to check and gave no warning for the other 11. Check every outline and the whole picture before sharing. Check code copied from a picture before using it. [Private words](wiki/private-words.md) · [Copying words](wiki/words.md)

Read [how to package a release](docs/release.md), [how Shatter fits together](docs/architecture.md), the [edit format](docs/edit.md) and [ShareX parity](docs/parity.md) for more detail.

## License

[MIT](LICENSE). Bundled work keeps its own license: [Lucide](app/assets/Lucide-LICENSE) icons (ISC), [Geist](app/assets/fonts/OFL.txt) fonts (OFL 1.1) [libwebp](native/vendor/libwebp-1.6.0/COPYING) (BSD 3-Clause) and the [updater](vendor/README.md) (MIT).

Shatter is a homage to [ShareX](https://getsharex.com). It is an independent project, not affiliated with ShareX, and contains none of its code or artwork.

Found something wrong? [Open an issue](https://github.com/wlkr-si/shatter/issues).
