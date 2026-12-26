# Log

- 2026-12-25 21:30 Repo started. Contract written in docs/architecture.md and docs/edit.md before any building, so native, core, engine and window work can run side by side.
- 2026-12-25 21:30 The permission stub in /Applications had not been approved yet: ScreenCaptureKit answered "declined".
- 2026-12-25 21:33 T3 gives workers a checkout only for this thread's project, so Shatter was added to the HQ project's tracked folders for the night. Set it back to none at the end.
- 2026-12-25 21:45 Shane allowed Screen Recording for si.wlkr.shatter. ScreenCaptureKit lists one display and twelve windows from the signed app. This replaces the 21:30 note.
- 2026-12-25 22:30 The first agent trial proved capture through MCP and local sharing. Added targeted help, one-command preparation and a compact OCR option. See first-trial.md for counts and gaps.
- 2026-12-25 — #21 routes capture output through outgoing, reads the visible words and keeps original search data private. Replacement previews and original source details require an explicit request.
- 2026-12-25 22:44 #17 keeps the frozen display in memory, reads large searches in parallel and sleeps between events. See [speed.md](speed.md) for the measurements and how to repeat them with `shatter bench`.
- 2026-12-25 23:25 #26 attacked Shatter with hostile files, replies, backups and links. Picture bombs, movies that point at other files and XML replies were the serious holes. See [threats.md](threats.md).
- 2026-12-25 23:40 Found 28 stacked macOS dialogs from development copies capturing the screen. Live capture from development builds stopped. See macos-picker-dialog.md.
- 2026-12-26 [#30](https://github.com/wlkr-si/shatter/issues/30) reviewed the Blood packages and native bridge together. See [requests and timers](requests.md), [library changes](library.md) and [transfer recovery](transfers.md) for reproductions, fixes, checks and limits.

- 2026-12-26: Restore now journals its moves and recovers before the resident opens its socket. See [transfers](transfers.md).
- 2026-12-26 04:00 Wrote the list of known gaps. New building stops at 05:00, reviews at 05:20, then the final install.
- 2026-12-26 [#15](https://github.com/wlkr-si/shatter/issues/15) checked the command catalog with sample files, fixed keyboard focus and recording-control output paths, and refreshed the guide figures. The pass used a signed development resident with screen capture disabled.
- 2026-12-26 05:55 Night run finished. 32 issues closed, #34 stays open for the remaining ShareX options. Test checkouts, homes, Keychain items and build output removed. Final install is f1c40b6.
- 2026-12-26 08:20 Second wave started for the remaining Gap rows. See [second-wave.md](second-wave.md). Removed the development override that allowed live capture.
- 2026-12-26 08:40 Checkouts sharing one Cargo folder could be given each other's window helper (found in #40). `app/bundle` now locks the shared cache, always recompiles the window itself and keeps the finished helper in the checkout. Two different checkouts built at the same time each got their own.
- 2026-12-26 08:50 Each rebuilt development app registers with LaunchServices, and macOS then re-indexes Shortcuts (`siriactionsd` and `linkd`), which is most of the load seen during this run. Development copies also claimed Shatter's links, Services and file types, so macOS could have picked one over the installed app. `tools/bundle` now leaves those claims out of development builds. Unregister leftover copies with `lsregister -u` when a checkout goes.
- 2026-12-26 09:10 Fed the effect importer 160 hostile or damaged packages and eight damaged cubes: parent and absolute paths, picture bombs, wrong digests, deep nesting, unknown settings and 120 random mutations. All were refused, nothing was written outside the home and the resident stayed up. An oversized package now says so.
- 2026-12-26 09:15 Treating every unclear uploader prompt as a secret made Shatter drop the link whenever it held the answer, such as an album name. Prompts that name or feed a credential still never reach a link or receipt. Other prompts stay masked and are left out of errors, and their link is kept. Tried with form and JSON bodies on loopback.
- 2026-12-26 09:33 A temporary development wrapper lost SHATTER_HOME. Two requests reached the installed resident, changed five settings and imported a sample receipt. The prior settings were restored from a snapshot taken 13 seconds earlier.
- 2026-12-26 [#50](https://github.com/wlkr-si/shatter/issues/50) now refuses an uninstalled command or window helper without an explicit, separate absolute home. Check `tools/dev home` first and run checkout commands through `tools/dev`.
