# Approach

- On 2026-12-25 the resident became the app's main executable and is written in Blood, because macOS gives screen permission to the signed app that calls ScreenCaptureKit. The command only asks it.
- On 2026-12-25 the window was given to Rust and Rune in its own process. Shane approved this. Body already proves that Rune can be driven and pictured by command without taking focus, which Blood's own `ui` package cannot do yet.
- On 2026-12-25 Apple frameworks were put behind one JSON door with a pull queue for events, so Blood needs no unsafe code and each native file can be built and tried alone with `tools/probe`.
- On 2026-12-25 Blood was pinned at 0.0.21, the version installed on this Mac and in use by Body. 0.0.23 came out the same day.
- Later that night Shatter compared both Blood releases and kept 0.0.21 because 0.0.23 woke the idle resident more often and slowed cached builds. [Measurements](speed.md#blood-0023-trial).
- On 2026-12-25 one renderer was chosen for the editor, the command and uploads, so what is seen is what is shared.
- On 2026-12-25 the clean-room rule was set: ShareX's public documentation and visible behaviour only.

## Proposed recording split

Keep the live stream, controls, trace, session queue and completion event in `native/record.m`. Move the `video.*` file operations, sample frames, GIF encoder and movie writer into `native/video.m`. Declare the writer and shared movie helpers in `video.h`. Let both paths use the same encoder and keep the existing request names. This split waits for the recording work to settle.
