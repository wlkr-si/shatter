# Known gaps, 2026-12-26

This list follows the closeout comments on [#35](https://github.com/wlkr-si/shatter/issues/35) through [#50](https://github.com/wlkr-si/shatter/issues/50). Evidence from files, generated frames, named pasteboards, offscreen pictures and loopback services does not count as a live check.

## Live checks still needed

Use the installed app with approval, disposable content and any required equipment already connected. Stop if macOS asks for access. The [review and command results](https://github.com/wlkr-si/shatter/issues/87) cover what ran offscreen. The [earlier checklist](https://github.com/wlkr-si/shatter/blob/32116a7ab098638d5235a3dd1402e4bff7c0d02f/wiki/gaps.md#live-checks-still-needed) and [Pending rows](../docs/parity.md) retain the other unverified cases.

1. Record a still area with system sound and mic. Speak, pause, move it on the same display, resume, stop and replay. Listen for clicks or missing words.
2. In a full-screen app, press Shift-Command-2, drag and release. Paste there and check the picture, keyboard focus and any repeat dialog.
3. Hold and release the area shortcut, then repeat it mid-drag. Expect one selection. Hold Command on release, bend an arrow and press Return.
4. Select across a Retina and a lower-scale display. Check both edges and the seam, then sample a known color on each side.
5. With pointer restriction on, start a selection on the second display and unplug it. Check that all panels close and the pointer moves freely.
6. Hover over a preview past its timeout. Pin it, click the pin and press Command-C. Click it again, press Escape and check focus.
7. With a Record Area shortcut assigned, press it during a take and use Stop in the menu. Expect one recording and no second picker.
8. Switch Spaces during selection, then lock and unlock during a fresh selection. Check for a leftover panel or an unexpected save.
9. With desktop icons hidden in Shatter, capture a Finder window and the desktop together. Only the icons should be missing.
10. Open the menu over a preview on a second display. Disconnect it, dismiss the menu and check that the preview moves or closes.
11. Sleep and wake during a short recording. Check the interruption notice and try a new area capture after waking.
12. On a Mac without screen access, try Capture Area once. Check `shatter logs --limit 3` for one refusal. Settings should stay closed.

## Known limits from the reviews

- 2026-12-26 [#86](https://github.com/wlkr-si/shatter/issues/86). Version `32116a7` exported a new solid redaction but refused to open or export a covered picture with a new arrow (`Unknown arrow field drawing`). The Library kept the covered render. The original, edit, undo history and settings were unchanged and the newer version reopened it. Before going back, keep an originals backup. The older indexer can replace corrections on edited pictures and missing settings enable automatic saving, copying and indexing again.

- [#35](https://github.com/wlkr-si/shatter/issues/35): A lossless cut can end early at a B-frame dependency. Shatter refuses a range without a usable starting keyframe or whole packets for every audio track. Discontinuous or retimed edit lists need a rendered trim.
- [#36](https://github.com/wlkr-si/shatter/issues/36): Bytes still buffered at interruption can be lost. A take stopped before its first fragment may be unreadable.
- [#37](https://github.com/wlkr-si/shatter/issues/37): The generated overlay checks did not measure physical confinement or native panel lifetime.
- [#38](https://github.com/wlkr-si/shatter/issues/38): Legacy edit documents receive the same new complexity limits. The review did not use live capture.
- [#39](https://github.com/wlkr-si/shatter/issues/39): Effects retain a 64-megapixel limit. The [09:10 run](log.md) refused 160 hostile or damaged packages and eight damaged color cubes. Live capture remains unchecked.
- [#40](https://github.com/wlkr-si/shatter/issues/40): Provider receipt and behavior remain unverified outside loopback fixtures.
- [#41](https://github.com/wlkr-si/shatter/issues/41): Direct GPU texture counts remain unmeasured.
- [#42](https://github.com/wlkr-si/shatter/issues/42): The review did not run adversarial archive tests or live capture.
- [#43](https://github.com/wlkr-si/shatter/issues/43): Generated checks do not establish physical shortcut, pointer or Retina behavior.
- [#44](https://github.com/wlkr-si/shatter/issues/44): An FTPS server requiring both TLS 1.3 and TLS session reuse is incompatible with the system curl behavior observed. FTP rename stays off unless the server enforces no replacement and its owner sets `NoOverwrite`.
- [#45](https://github.com/wlkr-si/shatter/issues/45): A waiting workflow has a shared 60-second default budget. Installed focus and sleep/wake behavior remains unverified.
- [#46](https://github.com/wlkr-si/shatter/issues/46): Very large decoded links are refused. The proof used generated readings and did not verify physical link handoff.
- [#47](https://github.com/wlkr-si/shatter/issues/47): Sound checks rendered files only. Display removal, physical controls, live appearance and picker behavior remain unverified.
- [#48](https://github.com/wlkr-si/shatter/issues/48): Each network lookup and probe has a 900 ms limit. MCP cannot start a chosen-host watch. Browser opening requires focused, unscripted confirmation.
- [#49](https://github.com/wlkr-si/shatter/issues/49): Failed scrolling retains up to 256 frames and 256 MiB for at most one day. Estimates stay marked as guessed. Command pins do not take keyboard focus.
- [#50](https://github.com/wlkr-si/shatter/issues/50): The [file-only rough run](rough.md) completed 11,824 requests with two planned restarts and five loopback uploads. Its duration leaves slow leaks unmeasured. The [five-minute idle runs](speed.md) recorded 1,905–1,920 interrupt wakes on Blood 0.0.21. The experimental parked listener on 0.0.23 recorded 102 wakes and slower file and status requests. Shatter keeps 0.0.21.
- [#52](https://github.com/wlkr-si/shatter/issues/52): The cause of empty display pictures from macOS is unknown. Shatter retries through another capture path and saves nothing if that also fails.
- [#77](https://github.com/wlkr-si/shatter/issues/77): A second start on a volume that is still completely full fails. `settings list` is refused while a restore waits and the settings file is damaged. The interrupted states were made by hand, not by a kill at each step.
- [#61](https://github.com/wlkr-si/shatter/issues/61) An interrupted backup to another volume, or a destination that refuses the link from the private inbox, can leave a hidden temporary file beside the destination. Startup never searches outside the private home for such files. During one interrupted share the private outbox also kept an empty hidden `.receipt.blood-tmp-` file. The interruption came before the pending receipt was published or any transfer started. The [interrupted runs](rough.md) covered 152 restarts. The uninterrupted follow-up is in #85 below.

- [#85](https://github.com/wlkr-si/shatter/issues/85): Accurate foreground readings now run in a helper that is replaced after 25 readings or a minute idle, so the 224 KiB each one kept no longer stays in the resident ([measurements](rough.md#a-paced-working-day)). This needs macOS 27; older systems read in the resident as before. The first reading after a pause takes about 45 ms longer. Forty extra Mach ports after a 75-minute run and one `CRImageReaderError` in an early trial are unexplained; 179 later pairs of readings had no error. Sleep, wake and an update while a reading runs were not tried on the installed app.
- [#91](https://github.com/wlkr-si/shatter/issues/91): Private words are not found reliably. On unseen sets Shatter covered 57 to 87 in 100 by itself, 3 of 200 and 8 of 120 values had exposed ink with no warning at that spot, and 24 of 150 and 10 of 80 clean pictures warned. Check every outline and the whole picture before sharing.

## Left out on purpose

The [second-wave choices](second-wave.md) leave these outside the product: photo-editor layers, slices, tilemaps and sprite timelines; selecting or refreshing background-removal models; writing marks into source pixels; multiple installed copies; icon packs; a browser extension; and translating the whole app. Shatter also leaves the undocumented ShareX `.sxie` format unopened. See the matching [parity rows](../docs/parity.md) for each reason.

## Other open parity rows

The editor-generation chooser is out of scope because Shatter has one editor. See [parity.md](../docs/parity.md) for the remaining checks and limits.
