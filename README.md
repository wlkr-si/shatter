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

Before sharing a redacted picture, check the whole export. Shatter fully covered 87% of private values on unseen examples. Check code copied from a picture before using it. [Private words](wiki/private-words.md) · [Copying words](wiki/words.md)

Read [how Shatter fits together](docs/architecture.md), the [edit format](docs/edit.md) and [ShareX parity](docs/parity.md) for more detail.
