# Shatter

Capture, read, mark up, compare and share pictures on macOS. Start with the [guide](docs/guide.md) for the shortcut, Library, editor and settings.

![An offscreen Shatter editor with marks on an example chat](docs/pictures/editor.png)

To try an example in this checkout’s private library without registering shortcuts:

```sh
tools/dev home
tools/dev up --no-keys
tools/dev import examples/dashboard.png
tools/dev down
```

The development build works with files and generated frames. To update the installed app, use [tools/install](tools/install) from the checkout while Shatter is idle. The [guide](docs/guide.md#macos-screen-access) covers live capture with the installed app. Live recording from the menu through Stop Recording still needs a hands-on check.

Shatter covered 57 to 87 in 100 private values by itself on pictures it had not seen. On the latest two sets, it outlined 108 of 119 misses and partial covers for you to check and gave no warning for the other 11. Check every outline and the whole picture before sharing. Check code copied from a picture before using it. [Private words](wiki/private-words.md) · [Copying words](wiki/words.md)

Read [how Shatter fits together](docs/architecture.md), the [edit format](docs/edit.md) and [ShareX parity](docs/parity.md) for more detail.

## Status

Shatter is alpha, version 0.0.1, and there is no download yet. The app only builds on the studio's Mac for now, because `tools/bundle` signs with the certificate of the copy already installed there.

## License

[MIT](LICENSE). Bundled work keeps its own license: [Lucide](app/assets/Lucide-LICENSE) icons (ISC), [Geist](app/assets/fonts/OFL.txt) fonts (OFL 1.1) and [libwebp](native/vendor/libwebp-1.6.0/COPYING) (BSD 3-Clause).

Shatter is a homage to [ShareX](https://getsharex.com). It is an independent project, not affiliated with ShareX, and contains none of its code or artwork.

Found something wrong? [Open an issue](https://github.com/wlkr-si/shatter/issues).
