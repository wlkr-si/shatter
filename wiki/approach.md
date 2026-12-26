# Approach

- On 2026-12-25 the resident became the app's main executable and is written in Blood, because macOS gives screen permission to the signed app that calls ScreenCaptureKit. The early description of the command as a pure client is superseded. See [requests and timers](requests.md) for local actions and file staging.
- On 2026-12-25 the window was given to Rust and Rune in its own process. Shane approved this. Body already proves that Rune can be driven and pictured by command without taking focus, which Blood's own `ui` package cannot do yet.
- On 2026-12-25 Apple frameworks were put behind one JSON door with a pull queue for events, so Blood needs no unsafe code and file operations can be tried with `tools/probe`. ScreenCaptureKit belongs only to the signed resident. [Development builds use files and generated frames](macos-picker-dialog.md).
- On 2026-12-25 Blood was pinned at 0.0.21, the version installed on this Mac and in use by Body. 0.0.23 came out the same day.
- Later that night Shatter compared both Blood releases and kept 0.0.21 because 0.0.23 woke the idle resident more often and slowed cached builds. [Measurements](speed.md#blood-0023-trial).
- On 2026-12-25 one renderer was chosen for the editor, the command and uploads, so what is seen is what is shared.
- On 2026-12-25 the clean-room rule was set: ShareX's public documentation and visible behaviour only.

## Recording and editing on 2026-12-26

The proposed move to `native/video.m` is superseded. `native/record.m` still owns the live stream, recording queue, controls, writer, generated frames, GIF and movie operations including joins. `native/film.m` draws movie edits and posters. `native/animation.m` exports animated WebP and PNG. Blood chooses the plan and publishes the result.

## What a caller can rely on

- [Requests and timers](requests.md) documents message boundaries, lock waits, exception handling and the signed resident checks.
- [Library](library.md) follows a capture through editing, saved copies and visibility checks. A picture or movie edit publishes one directory at a time.
- [Transfers](transfers.md) covers interrupted restores and why a share may need confirmation at the destination.
- [Rough use](rough.md) describes the independent file workload and its measurement limits.
