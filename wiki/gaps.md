# Known gaps, 2026-12-26

This list follows the closeout comments on [#35](https://github.com/wlkr-si/shatter/issues/35) through [#50](https://github.com/wlkr-si/shatter/issues/50). Evidence from files, generated frames, named pasteboards, offscreen pictures and loopback services does not count as a live check.

## Live checks still needed

- [#35](https://github.com/wlkr-si/shatter/issues/35): On the installed app, check muted playback, volume changes, full-size exit and Escape, then confirm closing the window stops playback.
- [#36](https://github.com/wlkr-si/shatter/issues/36): Check the default recording hotkey and menu action, same-display movement, cross-display refusal, resumed frame timing and audio sync, and stream cleanup after an error. Try system sound and microphone separately. With desktop icons hidden, check stills, frozen selections and recordings across a Finder relaunch while regular Finder windows remain. Check the opt-in login halo and Stop.
- [#37](https://github.com/wlkr-si/shatter/issues/37): Check activation and focus return, real keyboard and mouse input on mixed-scale displays, slider drags, redraw pacing and the animation switch. Check pointer confinement and release after confirmation, Escape, display change, failure and process exit.
- [#38](https://github.com/wlkr-si/shatter/issues/38): Check the arrow midpoint and head, duplicate and clear shortcuts with undo, and a covered capture against its export after live capture is approved.
- [#39](https://github.com/wlkr-si/shatter/issues/39): Check a capture through a preset, gradient stop editing and selecting the finished file in Finder.
- [#40](https://github.com/wlkr-si/shatter/issues/40): The reviewed upload and credential paths used loopback fixtures. No outside host was used.
- [#41](https://github.com/wlkr-si/shatter/issues/41): Check full-screen navigation, the foreground comparison divider, Finder drag-out of a covered picture, playback while the window is hidden, and preview level changes in both directions while another app has focus.
- [#42](https://github.com/wlkr-si/shatter/issues/42): Check a dated threshold save and an approved archive workflow after covering part of a capture.
- [#43](https://github.com/wlkr-si/shatter/issues/43): Check physical Tab and Escape in fields and menus, middle drag, secondary click, reassigned keys, and automatic fit on Retina and an external display.
- [#44](https://github.com/wlkr-si/shatter/issues/44): Check trusted explicit and implicit FTPS hosts, and a rename followed by deletion on a real WebDAV or S3 service.
- [#45](https://github.com/wlkr-si/shatter/issues/45): Check physical shortcuts, focus, close and sleep/wake across the deadline, Mark up and visible Pin.
- [#46](https://github.com/wlkr-si/shatter/issues/46): Confirm link and search open the address shown, Close works after search, and opening Words on a focused window leaves the general clipboard alone with auto-copy enabled. A person still needs to check live scrolling smoothness.
- [#47](https://github.com/wlkr-si/shatter/issues/47): Check macOS shortcut refusal and rollback, display removal while menu and preview are open, physical clicks and focus, hover and drag timing, live appearance changes, the file picker and approved audible playback.
- [#48](https://github.com/wlkr-si/shatter/issues/48): Check router and chosen-host probes through name failure, silent hosts, sleep/wake and network changes. Check live clipboard focus, blur and stale confirmation with disposable content. Check real refresh-rate motion, wheel, hidden controls, Escape and display removal, then manually confirm a browser address.
- [#49](https://github.com/wlkr-si/shatter/issues/49): Check live scroll preview drag, wheel, Retry and Discard, top with existing Accessibility access and no prompt when unavailable, and interruption by hand or focus change. Check real pin keys and focus return after edit, Escape, close and outside click, and confirm command pins stay non-key.
- [#50](https://github.com/wlkr-si/shatter/issues/50): Check the installed CLI link and default home, Finder and launchd starts, shortcuts across restarts, display removal, sleep and wake, drag and Services. With approval, check region, screen, window and last capture while Clipboard is open. Confirm retry with a slow provider on the general clipboard, and watch for permission dialogs.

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
- [#61](https://github.com/wlkr-si/shatter/issues/61) An interrupted backup to another volume, or a destination that refuses the link from the private inbox, can leave a hidden temporary file beside the destination. Startup never searches outside the private home for such files. During one interrupted share the private outbox also kept an empty hidden `.receipt.blood-tmp-` file. The interruption came before the pending receipt was published or any transfer started. The [interrupted runs](rough.md) covered 152 restarts. Long-term memory and Mach port growth still need a longer uninterrupted run.

## Left out on purpose

The [second-wave choices](second-wave.md) leave these outside the product: photo-editor layers, slices, tilemaps and sprite timelines; selecting or refreshing background-removal models; writing marks into source pixels; multiple installed copies; icon packs; a browser extension; and translating the whole app. Shatter also leaves the undocumented ShareX `.sxie` format unopened. See the matching [parity rows](../docs/parity.md) for each reason.

## Other open parity rows

The editor-generation chooser is out of scope because Shatter has one editor. See [parity.md](../docs/parity.md) for the remaining checks and limits.
