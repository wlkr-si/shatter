# Shatter

Capture, read, mark up, compare and share pictures on macOS. Start with the [guide](docs/guide.md) for the hotkey, Library, editor and settings.

To try an example in this checkout’s private library without registering shortcuts:

```sh
tools/dev home
tools/dev up --no-keys
tools/dev import examples/dashboard.png
tools/dev down
```

The development build works with files and generated frames. To update the installed app, run `tools/install` from the checkout while the app is idle.

Read [how Shatter fits together](docs/architecture.md), the [edit format](docs/edit.md) and [ShareX parity](docs/parity.md) for more detail.
