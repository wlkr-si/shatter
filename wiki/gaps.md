# Known gaps, 26 December 2026

What the night's build could not prove or did not build. Take a line out when it is proven or built, with the date in log.md.

## Only a person's hands can prove these

- Pressing the hotkey on a real keyboard, dragging with a real mouse or trackpad, pinch and momentum, and the feel at the display's own refresh rate. Everything was driven by command and filmed offscreen.
- Focus going back to the app in front after the selection screen was used by hand, full-screen apps, and other Spaces.
- Sounds. They were made, measured and never played.
- Dragging a preview, a pin or a tile into another app, dropping files on the menu bar icon, the Services menu, the share sheet with a real app, printing, and System Settings opening from the button.
- A second display, displays of different scale, unplugging one, sleep and wake, logging out and in, Low Power Mode, VoiceOver.
- The microphone, and system sound that is not silent.

## Not tried outside this Mac

- A real upload host, S3, WebDAV or SFTP server. All of it ran against local ones.
- A power cut and a really full system disk.

## Not built, on purpose

- Scrolling a page by itself needs Accessibility, which Shatter never asks for. The person scrolls and Shatter joins.
- A photo editor with layers, masks and brushes. Shatter is a capture app.
- ShareX's .sxie effect files: their format is not in the public documentation.
- Uploaders that need an account with one company, and JSONPath filters, slices and scripts in .sxcu files.

## Not built yet

- The rows marked Gap in [parity.md](../docs/parity.md). Most are single options.
- More video encoders, and cutting an MP4 without encoding it again.
- Updates come from the repository with `tools/install`. There is no notarized download.
- The idle program is woken about six times a second by the Blood runtime.

## Accepted

- Any program running as the same person, outside a sandbox, can ask Shatter for the screen. See [threats.md](threats.md).
- macOS asks a second time about direct screen access, and again now and then. See [macos-picker-dialog.md](macos-picker-dialog.md).
