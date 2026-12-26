# How Shatter fits together

```
agents ── MCP ──┐
you ── command ─┼── shatter.sock ── resident (Shatter.app) ── engine ──┬── core     decisions, no side effects
the window ─────┘                        │                              ├── native   Apple frameworks, one JSON door
hotkeys, menu bar, overlay, pins ────────┘                              └── ~/.shatter
```

| Folder | Package | What it holds |
| --- | --- | --- |
| `core/` | `shatter` | Pure Blood: settings schema, edit document, name patterns, selection geometry, workflows, uploader files, refusal codes. No files, clock, network or processes |
| `native/` | `shatter.native` | `bridge.blood` and one Objective-C file for each Apple area |
| `engine/` | `shatter.engine` | Files, history, state and answers to requests |
| `cli/` | `shatter.cli` | `cli/main.blood` is the one executable: command, resident, MCP server, login setup |
| `app/` | Rust, Rune | The window: library, editor, settings, workflows, uploaders and tools. Its own process, built as `Contents/Helpers/Shatter Window.app` |

## One executable, two ways to run

`Shatter.app/Contents/MacOS/Shatter` is the Blood program. `shatter` on the path is a link to it. Run as `Shatter serve` by launchd (label `si.wlkr.shatter`) or opened from Finder, it is the resident: Blood forks the server onto its own thread and gives the main thread to `shatter_app_run`, which runs AppKit as an accessory app. Run as `shatter COMMAND`, it handles help, descriptions, logs, skill text, lifecycle commands and agent settings locally. It also stages files and can publish outputs for the caller. Engine requests, including file rendering, use the resident socket. On a missing connection the installed CLI can start the resident for look, wait, since, workflow runs, capture requests, opening the overlay and starting recording or scrolling. Development and dry runs skip that retry.

Only the installed executable and its window helper can use the default home. Other copies require an absolute `SHATTER_HOME` outside any `.shatter` directory. They use the resolved home for the life of the process, check for linked run and socket paths and verify the peer’s bound socket before sending requests. This includes MCP and background workers. Live capture also requires the installed executable. Use `tools/dev home` to check the checkout’s private directory and `tools/dev` for commands.

Use `up --no-keys` for one start without global shortcuts, or `restart --no-keys` when Shatter is already running. The command holds an exclusive lock on `run/no-keys` during launch. After taking the home lock, the resident consumes that file once and remembers the choice in its own environment snapshot. An unlocked file left by an interrupted command has no effect. The login job and saved settings stay unchanged. Shortcut changes still validate, including workflow shortcuts and restores. The menu leaves out the shortcut hints. Both `status` and `keys list` report `no_keys`. The next start, including recovery after a crash, uses the saved shortcuts.

After taking the home lock and recovering any restore, startup checks abandoned settings and receipt writes before opening the socket. For a dead writer, a valid finished settings file or confirmed receipt lets Shatter discard the temporary copy. Otherwise it moves that copy to private trash without replacing an earlier recovery. It skips links, other owners, live writers and unrecognized names. Empty recording files must be over an hour old. Every nonempty take stays available through `record status`. A private `run/outbox/.shatter-UUID` image left over an hour goes to trash because its final destination is unknown. The small `native/stage.c` helper checks the owner, link count and file identity relative to the open home. Only startup can move a file into recovery. `trash` lists captures and reports a separate `recovered_files` count. `trash empty --older DAYS` counts eligible recoveries in the preview and confirmed reply. Their age starts when the file enters trash and resets on later metadata changes. Purging rechecks ownership, identity and link count. Capture retention leaves these files alone.

Long requests must not hold up short ones. The resident polls unfinished lines together before dispatch. Ten workers take up to eight ordinary requests at once, with room for controls. One more worker handles small status requests. Capture, rendering and network transfer run outside the library lock. The [request notes](../wiki/requests.md) list the separate locks and waits. A wait releases its request slot when the socket closes after an in-flight frame or read finishes. Vision readers retry within the wait deadline when both reading slots are busy.

Timed captures, scrolling and recording each have one active session. Start with `capture screen --every SECONDS --limit COUNT`, `scroll start` or `record start`. Use the same command family with `status` or `stop`. The resident holds the timed session in memory. Its mutex covers only state changes. A tick carries the session ID and releases the mutex before reading a frame or writing to the library. A restart leaves no active timer. Recording controls use the recording ID. A late event must never control a later session.

A failed scroll join keeps one private set of up to 256 frames and 256 MiB under the Shatter run folder. `scroll status` gives one-based frame numbers and failed pairs. Run `scroll retry --skip FRAME` to drop a bad frame, or give `--step PX` (negative for upward scrolling) or `--overlap PX` (downward) when a match needs an estimate. Repeat `--skip` for more frames. Use `--dry-run` to check the plan. Saving the page, starting another scroll, restarting the resident or running `scroll discard` clears the frames. They expire after one day. Only the finished page enters the Library. Use `scroll start --frame FIRST --frame SECOND ...` to follow the same path with ordered pictures.

The scroll preview shows a check for a joined frame, a tilde for an estimated join and a cross for a failed join. Drag or scroll the preview to pan it. `scroll pan POINTS` moves down for positive points and up for negative points. `scroll shot FILE.png` pictures that view. File samples include their picture pixels. Shots of live runs show frame positions and states while the actual live pixels stay in Shatter. The failed preview accepts a signed step in pixels and offers Retry and Discard.

After saving, the preview lists each frame and its join result. The list still pans after the frame images are released. Hover over a truncated failure reason for its full text.

`scroll_top_first` defaults to false. Override it for one run with `--top` or `--no-top`. Shatter sets a supported vertical scrollbar to its minimum only with existing Accessibility access. A missing permission or unsupported target leaves the page where it is. File samples report `top:"file"`.

From the Shatter menu, use Capture Preview, Recording Setup, Recording Controls or a named Pin to reach the current floating buttons by keyboard. Opening the menu pauses preview expiry. Use the matching `toast press`, `record press` or `pin` command for those actions. Draw their menus with `tray shot FILE --menu preview-controls`, `--menu record-controls` or `--menu pin-ID` while the corresponding view exists. These explicit pictures also work with offscreen fixtures. Only visible panels appear in the Mac menu.

On the frozen picture, Control-Tab moves to the toolbar. Tab, Shift-Tab and the arrows move through enabled tools. Return or Space chooses one. Escape moves back to the selection. Outside the toolbar, Tab keeps its normal selection behavior. Use `overlay state` for tool names, shortcuts, selection, availability and keyboard focus.

Click the picture on a pin opened from the capture preview to use Command-C, Escape, Command-Plus, Command-Minus or Command-0. The pin returns keyboard focus as soon as it handles an action. Command pins remain non-key and expose Copy, Close and zoom through the corresponding `pin` commands.

Record Area and Record Screen start directly after area selection or the menu action. `record setup --front` opens the floating setup bar before starting. `record setup --sample` holds the same controls offscreen. `record shot FILE.png` lists the controls and the current plan. Use `record press KEY` on keys from the picture. Area switches a selection to the screen or opens the area picker. In the sample it chooses a 448 × 270 area. The format button cycles MP4, GIF and M4A. GIF shows the animation rate (`gif_fps`) and has no audio controls. M4A selects one sound source. The setup ID guards presses until Record or Cancel. No stream or writer opens during setup.

The recording bar keeps Stop anchored at the right and leaves the timer visible on pause when enabled. Its shot reports disabled keys in `disabled`. During saving the bar has no actions.

The defaults are `record_area` (an empty array or four display coordinates), `record_system_audio`, `record_microphone`, `record_countdown`, `record_fps`, `record_format`, `record_highlight`, `record_timer` and `record_labels`. Per-take options override them. With automatic countdown (−1), interactive recording counts down three seconds before starting. Command starts default to zero. During an optional `--countdown 0..30`, the recorder reserves its ID and reports `countdown` with seconds remaining. Stop cancels it without creating a capture. While a recording starts, status reports `starting`. Stop cancels that start and reports `stopping` while the stream and writer close. Restart stays busy until they close.

When paused, drag the fixed-size area or use `record move X Y` on the same display. The recorder keeps its writer, discards stale video buffers after moving and subtracts the pause from the recording clock. Generated areas use a 640 × 360 display. The optional pointer halo is drawn into output frames, so it follows drags even when Shatter windows are filtered out.

For MP4 and GIF, Blood gives the writer an ordered list of video encoders. Before writing frames it tries the requested codec first, then the next compatible choice. Check `requested_codec`, `encoder` and `fallback`. Once writing starts, a failure ends the take.

`record start --audio-only` records system sound, or one microphone with `--microphone`. Live M4A uses a system audio tap or the selected microphone through AVFoundation. It creates no screen stream, movie frames or pointer trace. Stop saves the AAC file in `save_folder` and reports `path`. The CLI can also copy it to `--out FILE.m4a`. With `--sample`, all selected sound inputs use generated samples, without opening a device. After an interrupted write or failed save, `record status` lists staged files under `unfinished_files`. A recording interrupted before its first fragment may be unreadable.

For video and GIF, Pause exposes Restart and Move to Trash. Both finish the current writer and publish that take directly to Trash under the library lock. A restart reserves the recorder through publication. Only a start carrying the prior session ID can replace it while saving. The new take gets a fresh ID, its own files and the same capture options. A failed save prevents a restart. Read `discarded` for the recoverable ID.

## Requests

The command sends one line of JSON with `ask` and receives one line of JSON. An incomplete line is discarded. The client requires a JSON object reply. `answer_client` in `engine/dispatch.blood` checks library paths with `visible_request` before dispatch, including waits. GIF output from an edited library video uses the saved plan before sampling frames. `core/protocol.blood` owns JSON field access and refusal codes. `cli/arguments.blood` owns command arguments, including file paths and areas. A refusal is `{"error":"...","code":"not-found"}`. Codes: `usage`, `not-found`, `permission`, `busy`, `conflict`, `refused`, `failed`, `not-running`, `timeout`, each with its own exit code. A changing request takes `dry` and answers `changed`.

Replies that can carry words from a screen, file or server begin with `outside`, added by `core/outside.blood` as the reply leaves the socket. The command prints control and bidirectional characters as `\u` escapes through `visible`.

Agent connections use the calling command's home and run in process. Shatter adds one entry to the agent's user settings, exchanges the settings file atomically, and retries if the agent saved a newer version. It keeps earlier bytes in its private trash until an exact restore or trash empty. Agent settings stay outside Shatter backups. Run the installed command to connect a real agent. These requests are available through the local CLI.

MCP uses one stdio connection for eight concurrent tool calls and admits a ninth for status. A call with an ID that is still in use is refused. UTF-8 JSON lines over 8 MiB get one error. The server resumes at the next line. Cancelling a wait closes its request socket so the resident stops waiting. A canceled call sends no MCP reply. Closing stdin cancels outstanding calls. A capture already underway may finish in history. Shatter publishes the requested output only after the capture completes and while the caller is still waiting.

`video render` and MP4 `record export` stop at the next processing step when the requesting socket closes. The server stages the video and publishes only a completed export.

Video frames, contact sheets and GIF exports check the requesting socket before writing. A contact sheet stops between tiles. Sample movie generation and movie trimming also check for cancellation and publish from a staging file. If a library video needs its edit rendered first, that render can also stop when the socket closes.

`hash FILE --job ID` keeps progress in the resident until the request finishes. Status reports the current file number, bytes read and total bytes. Cancel or close the caller socket to end the read at the next checkpoint.

An effects or resize batch stops between pictures when the caller disconnects. A split finishes the current native call. These requests discard the staging folder if the caller has gone before publication. A folder report stops scanning when its caller disconnects and checks again before writing the result. An HTML report can inline a local UTF-8 stylesheet up to 64 KiB and uses a content policy that blocks resource loads.

The resident serializes AppKit pasteboard access. A preview or read that exceeds 750 ms returns `timeout`. The worker keeps the slot until the provider finishes. Other reads wait up to 750 ms before reporting `busy`. When both queues have waiters, readers and writers take turns. A copy or confirmed clear waits up to 150 ms for the slot, then uses a write-only child of this executable. The child checks its parent and both pipes. It receives at most 64 MiB of finished data and uses the change count for conditional writes. The child takes a change count before reading its pipe and checks that count and its 1.5-second deadline immediately before clearing. The parent stops it after two seconds. File cache changes stay with the resident and the writer lock covers both paths. Retraction checks the declared types and current change number in the resident. A blocked retraction reports `retracted:false`.

A failed copy leaves the capture in the library with its ID, `copied:false`, `copy_failed:true` and the error. With previews enabled the corner says “Not copied” and offers Copy. Use `toast show ID --failed-copy --out FILE` to inspect it. An interrupted writer with no reply instead returns `unconfirmed:true` and `copied:null`. The preview says “Copy unconfirmed”. Its file stays available until the next confirmed copy to this pasteboard. A confirmed retry dismisses just that preview. Another failure restarts its timer.

Clipboard format lists carry a change number and leave payloads unread. Read one item and format for a bounded preview. Clipboard clear requires that same change number unless it is a dry run. Concealed and transient boards return no preview or formats. The Clipboard window asks for the change number and available formats. Only when AppKit reports Always Allow may a changed board trigger an automatic preview of the selected format or the first available one. Otherwise choose a format to read its contents. It checks for changes only in the focused window and drops the preview on blur or close. The preview is private in the inspector. Window pictures refuse the live Clipboard page. An offscreen helper uses a private pasteboard. Pass `shot --pasteboard NAME` to drive a named fixture. The Clipboard window confirms a clear against the change number it showed. Shatter logs the operation name and result code only.

`monitor test motion --width 640 --height 360 --speed 240 --at-ms 1000 --out frame.png` draws a test frame from its dimensions and elapsed time. A timed panel in the installed app uses the same bar drawing function. Left and Right cycle patterns. Up, Down and the wheel adjust Motion by 60 pixels per second. Space toggles the panel controls and Escape closes it.

`network watch` starts a separate worker for the default router, a supplied host or both. It sends one ICMP echo per target or attempts a TCP connection to a supplied port. ICMP times are echo round trips. The resident times the TCP connect or ICMP echo on a nonblocking socket after name lookup. Each attempt including lookup has at most 900 ms. A router change ends a router watch. MCP can start a router watch. Choose other targets in the window or a terminal. A round takes at least the requested interval and does not catch up with a burst. Status keeps samples and transition events in memory for one session. The worker waits without a timer between sessions. Development watches accept only 127.0.0.1.

A sprite sheet and its JSON map publish together in a new folder. Splitting a sheet validates the map dimensions, frame names and pixel rectangles before publishing a new folder. Generic archives stage regular files and directories without following links, then run the system ZIP writer or an installed 7z executable. A request is limited to 128 top-level inputs, 4096 entries, 32 folder levels and 2 GiB of input data. Symbolic links inside a folder are skipped. The output path must be new.

The settings schema includes named choices for fixed values. The window adds connected displays and the localized recognition languages reported by Vision. It uses dedicated controls for pointer bindings, selection keys and order, uploader routes and the recording area. Editor shortcuts and toolbar groups open the same panels from Settings and the Editor. List columns are configured in the Library list view.

The menu lists connected displays under Capture Screen and utilities under Tools. `tray state` reports the menu tree, playable actions and available settings choices. Active Stop actions stay at the top even if a saved menu list tries to hide them. `tray shot FILE --menu screen|tools` draws a submenu offscreen. `tray_hidden` takes menu keys, and `ui_spacing` and `appearance` set its spacing and appearance.

Use `toast_corner`, `toast_display`, `toast_size`, `toast_seconds`, `toast_fade_ms`, `toast_buttons` and `toast_clicks` to configure the corner preview. `toast show FILE --out PNG --layout` draws the preview against a plain sample display. `toast press --button right` exercises the assigned action. Omit `--front` for offscreen work and pass a named pasteboard to test Copy.

For picture previews, `toast shot FILE.png --hover` includes the action strip in the reported rectangle. The strip opens toward the center of the display and keeps the picture fixed.

`sound import ACTION FILE` validates the file and stores a mono WAV of up to five seconds in Shatter’s home. For capture, copy, share and error, choose None, a built-in cue or the imported file. `sound render --action ACTION WAV` writes the configured cue at the configured volume. Commands to copy or share stay silent unless given `--sound`. Development residents mute cue playback.

## The native door

The executable links only libSystem. Its home and peer checks run before a command can ask the resident. The resident, private workers and commands that need local Apple operations load `Contents/Frameworks/ShatterNative.dylib` once. The loader resolves the real executable, rejects a linked library path and looks up the versioned table only in that library. Its exported name includes the Mach-O UUID of the matching executable. The running process reads its UUID from memory, so an app replacement cannot make it call a different build’s table. A missing or incompatible library gives `failed`. A resident launched by macOS logs the failure and exits successfully so launchd will leave it stopped. The resident remains the process that talks to ScreenCaptureKit.

`tools/bundle` signs the library with the same Apple Development identity and hardened runtime before it signs and verifies the whole app. Keep the app together when upgrading. The command link, resident identifier and designated requirement stay the same.

`native/bridge.h` is the contract. Blood calls `shatter_call(op, json)` from any thread and gets JSON back. Events that start on the Apple side (hotkey, menu, overlay, pin, recording) queue up and Blood takes them with `shatter_event(seconds)`. A zero timeout waits for the next event. The watch worker waits for a configuration change. It wakes every 1.5 seconds with watched folders, or every minute for enabled retention or a failed size recount. With none of those, it waits indefinitely. No Blood callbacks, no pointers in Blood. Pixels never cross the door. Operations read and write files by path. For the live overlay, ScreenCaptureKit passes its frozen image directly to AppKit inside the native call.

The bridge opens each area once. `ShatterOpenNet` also opens the storage operations declared in `store.h`. `ShatterRegister` runs on the caller's thread and `ShatterRegisterMain` dispatches to the main thread. `ShatterMain` catches Objective-C exceptions where the block runs. A synchronous failure returns `failed`. For later callbacks use `ShatterCallback` or `ShatterAfter`. Failures queue `native.failed` without exception details.

Rectangles for the screen are global points with the origin at the top left of the main display. Rectangles inside an image are pixels with the origin at the top left. Screen and region frames keep the display IDs, intersecting bounds and scales that produced their pixels. Wait and since refuse to cross a change in that layout. Window waits follow the same window ID and process when it moves.

| File | Operations |
| --- | --- |
| `bench.m` | `bench.sample` |
| `history.m` | `history.changes` |
| `capture.m` | `screen.desktop` `screen.permission` `screen.displays` `screen.windows` `screen.capture` `screen.pointer` `screen.color` `screen.timer`, event `capture.tick` |
| `image.m` | `image.info` `image.formats` `image.options` `image.convert` `image.thumb` `file.metadata.strip` `clipboard.read` `clipboard.write` `name.offset` `name.folder` `archive.stage` |
| `tools.m` | `image.compare` `image.combine` `image.split` `image.publish-folder` `image.clone` `image.cutout` `image.icon` `color.convert` `clipboard.view` `clipboard.clear` `file.metadata.links` `display.tool` `network` `file.hash` `file.hash.status` `file.hash.cancel` `saved.stamp` `saved.preserve` `saved.exchange` `saved.schedule` (event `saved.ready`) `file.metadata` `file.download` `link.open` |
| `overlay.m` | `overlay.freeze` `overlay.open` `overlay.lift` `overlay.act` `overlay.state` `overlay.shot` `overlay.close`, events `overlay.input` `overlay.done` |
| `render.m` | `render` `render.kinds` `render.measure` |
| `effects.m` | `history.chart` `effects.apply` `effects.list` `effects.sheet` `effects.cube.check` |
| `text.m` | `text.read` `text.index` `text.index-set` `text.capacity` `codes.read` `codes.make` |
| `pin.m` | `pin.open` `pin.list` `pin.set` `pin.refresh` `pin.shot` `pin.close`, events `pin.input` `pin.closed` |
| `record.m` | `record.inputs` `record.setup` `record.start` `record.move` `record.pause` `record.stop` `record.state` `record.shot` `record.saved` `record.trace`, events `record.control` `record.ended` |
| `video.m` | `video.info` `video.gif` `video.trim` `video.frame` `video.sample` `video.sheet` `video.join` |
| `animation.m` | `video.webp` `video.apng` |
| `cut.m` | `video.keyframes` `video.cut` `cut.join` `cut.tags` `cut.convert` `cut.status` `cut.cancel` |
| `film.m` | `film.still` `film.render` `film.poster` |
| `stitch.m` | `stitch` `scroll.start` `scroll.state` `scroll.stop` `scroll.top` `scroll.expire` `scroll.preview.*`, events `scroll.tick` `scroll.expire` `scroll.control` |
| `motion.m` | `motion.film` `sound.play` `sound.render` `sound.import` |
| `desk.m` | `keys.check` `keys.set` `keys.list` `tray.set` `tray.state` `tray.shot` `desk.press` `toast.show` `toast.state` `toast.shot` `toast.press` `toast.copied` `toast.invalidate` `toast.cancel` `toast.edited` `open.path`, events `desk.ready` `key` `tray` `toast` |
| `system.m` | `system.pick` `system.release` `system.share` `system.space` `system.sizes` `system.size-update` `system.workflow-uses` `system.trash` `system.stop` `saved.terminate`, events `saved.shutdown` `system.files` `system.link` |
| `store.m` | `secret.store-http` `secret.store-ftp` `secret.store-remote` `store.picture` `secret.store-trash` |
| `net.m` | `secret.sftp-start` `secret.sftp-end` `net.send` `net.snapshot` `net.xml` `net.status` `net.cancel` `net.regex` `net.link-rewrite` `net.base64` `net.public-link` `secret.import` `secret.link` `secret.set` `secret.has` `secret.remove` `secret.remove-many`, event `share.progress` |

`secret.import` reads an SXCU or storage profile from a file or a pipe and returns a profile with origin-bound Keychain references for detected credentials. `net.send` resolves the references in Objective-C and filters the resolved credentials from the reply before Blood sees it. The protected copy is stored in `uploaders/ID.sxcu`. Receipts keep public links, HTTP status and the capture ID. Deletion links are protected separately in Keychain. A private journal tracks keys until a profile or receipt adopts them. Trash empty calls `purge_uploader(path)` before removing a trashed uploader.

The SXCU editor uses a secure buffer and colours a masked copy. A person can reveal a draft. The tree always omits its contents and Shatter refuses pictures while it is revealed. Leaving Uploaders drops the draft. Text prompts default to private. `PlainInputs` lists exact labels that may be public in ordinary request fields. A protected label or destination takes precedence across every use of that answer. URL, raw body, response and Base64 expressions stay private.

Before a predicted link is copied, the reservation records its pasteboard, text and a random marker. The pasteboard type name includes the marker UUID and the change number from that write. A `prediction-ID.json` file points startup to the outstanding reservation. On interruption the next resident checks the declared type name and change number before clearing the link. It never reads the payload. Older markers remain untouched. It keeps the receipt unconfirmed and drops the prediction details without repeating the upload.

For SXCU uploads, `link_pattern` and `link_replacement` apply to the public receipt URL after the uploader extracts and validates it. The command checks the expression before sending bytes. A rewrite that produces an invalid link keeps the original and adds a warning to the receipt.

With `hide_desktop_icons` on, display filters list Finder’s below-window desktop surfaces as exceptions alongside the excluded Shatter applications. ScreenCaptureKit then omits those surfaces from stills, frozen selections and recordings. Ordinary Finder windows stay in the picture. Finder itself is unchanged.

An explicit window capture with `--app Shatter` or `--app si.wlkr.shatter` targets this resident’s window helper. `status` shows whether it has a capture target. The general window list and automatic window selection omit Shatter.

A fully covered Rune window can keep presenting its last visible frame to ScreenCaptureKit. `window film ID --duration SEC` checks the installed window ID, takes timestamped frames from the same helper as `window shot`, then encodes them with `video.join`. It stores one silent recording in history. The rate depends on snapshot time. The limit is ten frames per second, 30 seconds and 256 MiB of temporary pictures. The window ID is available only with screen access.

The live overlay freezes a desktop at the highest attached scale. Each panel uses its own display coordinates, and a confirmed selection uses the highest scale touched by its rectangle. A display change cancels the live selection and closes its panels. A failed freeze opens no panels. Area capture, recording and text selection resolve `after_select` when the overlay opens. The engine confirms a new rectangle or highlighted target on pointer-up, with Command and Tab each switching the release action for the current gesture. Command-line overlays opt in with `--after-select`.

`share ID --to FOLDER` uses the same folder copy and trash operations, keeping the destination identity with the receipt. Storage profiles share the SXCU list, selection, render, receipt and trash paths. HTTP credentials arrive through the import pipe and are bound to the profile ID, destination type, endpoint and region. Storage HTTP requests use the same ephemeral transfer pool as SXCU uploads and refuse redirects. Receipts keep the object key and profile ID. Signed GET links are reconstructed in memory using the original timestamp, after the receipt is written. FTP and FTPS use `/usr/bin/curl` with a private configuration pipe, no shell, no ambient proxies and no user configuration. Explicit FTPS uses `ftp://` with `--ssl-reqd` to upgrade the connection with AUTH before login. Implicit FTPS starts TLS immediately using `ftps://`. Both verify the certificate, send credentials only inside TLS and require PROT P before transferring data. Passive connections ignore the host in the server reply. Curl starts with `--tls-max 1.2` so the data channel can reuse the control session on servers that require it. Only an initial handshake failure before login gets one attempt without this cap, within the original deadline. Existing profiles without TLSMode remain implicit. The username and password share a Keychain item bound to the profile, protocol, host, port, path and choices. Only the development resident accepts a private CA for FTPS on 127.0.0.1 from `ftps-ca.pem` in its home. SFTP feeds a batch over stdin to the system client with public key authentication. It registers in the transfer pool for status and cancellation, uploads under a temporary name and renames without replacing an existing file. Folders that lead through a link are refused for upload and delete. An unknown or changed host key is refused with a `reason`. Before sending bytes, Shatter reserves an `unconfirmed` receipt. A confirmed result replaces it atomically. A rejected transfer removes the reservation. An interruption can leave only the reservation with no usable link. Check the destination before retrying. The window counts confirmed shares only. The resident clears credentials of interrupted imports when it starts. In development `ssh_config` in the home is passed to the client for a throwaway server. The development-only local pipe runs the system SFTP server directly for a folder inside the development home.

The `remote` commands address paths relative to a storage profile's Endpoint. A listing reads one folder, up to 10,000 visible entries, including S3 continuation pages. Search and sort run before paging. FTP requires MLSD. SFTP checks the resolved directory and lists regular files and folders only. WebDAV uses Depth 1. HTTP reads reject redirects and use an ephemeral session. Downloads stage in the private outbox, validate pictures with ImageIO and publish once to a new path. Previews without an output share the temporary look cache.

Rename stays within the current folder. WebDAV uses MOVE with Overwrite F, SFTP uses legacy no-replace rename, and compatible S3 servers must support conditional RenameObject. No copy-and-delete fallback is allowed. FTP has no conditional rename command. It stays off unless the server itself enforces no replacement and its owner sets `NoOverwrite`. Importing that choice or plain FTP returns a `warning`. An FTP rename also refuses a name that differs only by case or belongs to an entry the listing leaves out. After an S3 rename the folder is listed again, because a service without RenameObject answers by making an empty file. Only share receipts support deletion. Before sending a rename, Shatter saves the intended key in the receipt under the same lock used for deletion. It checks the folder again even after a timeout. Only the new name moves the receipt and link. Only the original name keeps them in place. Both names, neither name or an unreadable listing leave the receipt unconfirmed. History, another rename and deletion recheck it. Shatter refuses deletion while the name is uncertain.

A `remote` request stops when its caller disconnects, and `share cancel` stops FTP uploads. These stop the curl or sftp process. A canceled upload keeps an unconfirmed receipt. MCP cannot add storage. It can browse only the profiles a person added.

## Files

See [File limits](file-limits.md) for the bounds on media, edits, effect packages and archives, how each writer publishes a result and which refusals to expect.

`~/.shatter`, or `SHATTER_HOME`:

```
settings.json
captures/20261225-213012-4f2a/
  original.png or original.mp4
  meta.json      id, at, kind, w, h, scale, x, y, display, app, bundle, title, source, name, tags, saved, shared
  edit.json      the edit document, absent until edited
  render.png     made from original and edit, safe to delete
  events.json    private movie pointer samples [ms, x, y, click, app index], app names and burned and truncated flags
  text.json      visible words and codes with boxes, absent until read
  thumb.jpg
workflows/  uploaders/  effects/  stickers/  trash/
run/shatter.sock  run/window.sock  run/shatter.log
run/saved/       pending saved picture updates, replayed on startup
run/clipboard/   current clean PNG for each clipboard used by Shatter
run/clipboard.json   which capture each clipboard holds, so an edit can refresh it
```

Picture and video edits stage the document, undo history and new render together in the outbox. Under the state lock the writer compares the original document and undo history, links the unchanged files into the staged folder and atomically swaps the two folders. A pending saved update can match the revision on either side of an interrupted swap. Startup removes the leftover outbox folder.

The saved file record in `meta.json` keeps format, quality, revision and a fingerprint of the last write. The engine checks the pending edit and the file again before an atomic exchange. The next fingerprint is recorded before the exchange so a restart can recognize either side. Files opened through Finder or Services go through the same visibility rule as a path before staging.

The person's own copy is saved to the `save_folder` setting, `~/Pictures/Shatter` by default. The folder names in `captures` are the IDs and sort by time. `latest` works wherever an ID does.

## Search

`index_text` defaults to on. One worker takes new captures first, then older ones at a slower pace. It waits for requests, capture events, workflows and recording to finish and checks CPU activity, thermal state and Low Power Mode before starting Vision. It sleeps on a channel when there is no work, with a deadline while the reader is idle. `status.indexing` reports starting, waiting, reading, idle or off. Turning the setting off cancels the current Vision request and keeps completed readings. The worker retries when disk space returns. A timed-out reading gets one retry for the same picture and edit after other work finishes and the Mac has enough idle time. `status.index_retries` counts these pending or active retries. Existing timeout records qualify. A second timeout stays final until an edit, replacement or manual read. An unreadable picture gets a failure marker for its current edit so restarts do not keep reading the same picture.

The resident starts its own executable as `--index-reader` with private pipes. The child verifies its parent, lowers its priority and watches for parent exit. It only reads the supplied pictures with Vision. The resident sends one JSON path at a time and receives one line of JSON. It stops the child after 25 pictures, a minute idle or a change to the indexing setting. If a reused reader disappears, the picture returns to the queue for a fresh process. Interactive text requests still run in the resident.

Pictures with edits are rendered to a private transfer file. Videos supply one frame, using the video compositor for edited posters. Before writing, the worker checks the capture directory and edit identity again under the state lock.

`history.search` matches the visible history record and words from `text.json`. The resident keeps a disposable in-memory copy, refreshing changed entries before ranking the next query. Publishing an edit leaves the earlier reading out of the new directory. An edited capture accepts only a reading tied to the identity and contents of its current edit file. Earlier readings also need to have been written after the edit file last changed. A render that predates a change to the edit is left out until the picture is rendered again. Source labels stay hidden. The window shows the matching line and word boxes in rendered pixel coordinates only while the capture directory still matches the search result. Exact matches inside unspaced Japanese and Chinese text use character boxes.

Each entry uses 64 bits to record which adjacent byte pairs occur in its lowercased text. A word of five or more bytes keeps at least its first or last pair after a single typo, including a swap. The scorer can skip that word only if both pairs are absent. Words of two or three bytes require an exact match, so the first pair alone is necessary. A possible match still goes through the usual scorer.

History pages use that same visible metadata in descending capture ID order. A cursor seeks to the first smaller ID. Queries with only filters use the same order and stop at the requested number of matches. Text queries still rank all candidates. The resident checks the captures folder identity, reconciles membership when its change time moves and asks one FSEvents stream for changes before reading the catalog. The stream has no polling timer. A restart, restore, replaced root, dropped events, unavailable stream or a flush that takes over 20 ms makes Blood read the folders again. Trash reads its own folder directly.

Shatter writers mark changed IDs under the state lock. A read that crossed a write retries before replying. macOS can report an external write after the flush returns, so each result checks the capture folder and record change times again. Matches also check the reading and edit files. A new match from an external write can take until the next file event to appear. Only the folders and records survive a restart.

Use `text view PATH|ID` for the picture’s lines and codes. A library reading supplies a token for `text correct` and `text copy`. Correction changes the search index immediately. Its box stays with the line, and the reading is dropped when a picture edit is published. Use `text copy ID --pasteboard NAME` for a private copy. `text_language` and `text_scale` set the interactive Vision defaults. Scale is a percentage of the raster size and boxes always use original picture coordinates. Background indexing keeps its existing automatic language and scale so a preference change never triggers a library rescan.

`text link search|translate|code TEXT` resolves the full HTTP or HTTPS address without opening it. Search and translation use the configured URL template with the selected words percent-encoded in `{query}`. Opening requires confirmation of the displayed address. MCP permits preview and refuses opening. Development builds leave browser links closed.

## Picture output

Conversions, rendered edits and effect output share one writer. ImageIO reports available formats at runtime, and libwebp is built into the native package for WebP. `image formats` supplies the command, export menu and settings. AVIF is a still format. Unedited animated PNG, GIF and WebP files retain their frames when converted to animated PNG or WebP. The still editor flattens a marked-up picture. Videos can be exported as looping GIF, WebP or animated PNG through the video path.

`--max-kb` sets a limit in 1024-byte units, and `--max-bytes` accepts a byte count. A still tries the requested quality first, lowers it where the codec supports it, then reduces dimensions if the result still exceeds the limit. The reply gives the dimensions and the selected quality for lossy encoders. Lossless encoders preserve the pixels at the reported dimensions. `optimize_png` tries extra PNG filters and stronger compression and keeps the smallest result. It is off by default and can also be enabled with `--optimize-png`.

`metadata strip FILE --out NEW` writes a new PNG or JPEG in the source format. It copies the JPEG scans and PNG image chunks without decoding or recompressing pixels. It drops comments, previews, descriptive tags and trailing data. It keeps orientation, PNG transparency and animation. Embedded ICC profiles must match a macOS system color profile byte for byte. Shatter replaces the PNG profile name and refuses custom or multipart profiles because they can carry personal information. For a flattened export from a capture edit, use `export`.

`view FILE` finds the picture and its neighbors in filename order. It skips hidden files and symlinks. The command lists the folder of an explicitly chosen file with the caller’s access, then sends just the selected picture to the resident for `image.view.file`. The Library viewer uses this route for its fitted preview. Direct `image.view` requests use the resident’s file access.

## Movie files

`video keyframes` reads sync samples in presentation time. `video trim --lossless` starts at the last sync sample at or before the requested start. The reply gives the actual playback interval. A cut can end earlier if a later video packet is needed to decode the requested last frame. Only whole audio packets inside the kept range are copied. A range without a usable keyframe or without packets for every audio track is refused. Discontinuous or retimed edit lists need a rendered trim. The engine renders edited captures before cutting or converting and checks the revision again before publication.

`video join A B --lossless --out joined.mov` uses an Apple passthrough composition. It keeps video and audio samples from 2 to 128 matching MP4, MOV or M4V files. Clips must agree on track formats, orientation and dimensions. Use MOV for ProRes and PCM. Clips with library edit history need an explicit export first. A regular join still fits pictures and videos into a silent MP4. Passthrough can write edit lists for reordered video or audio priming. Use `ffprobe -ignore_editlist 1 -show_packets -show_data_hash sha256` to compare stored packets and decode normally to check playback order.

If an edit has no rendered movie yet, a dry run checks the edit and requested times and reports `render_required`. It leaves the cache untouched. Exact keyframes and sample times are available after rendering.

Use `--suffix TEXT` to insert text before a frame or contact sheet extension. A sheet with `--keep-separate` also saves the same samples without labels or borders. The reply names their `folder` and `files` in time order. An existing sheet or frame folder stops the export.

`video convert` uses Apple export sessions for standard MP4, MOV and M4A presets. With `--for`, ProRes, a quality level or a bitrate, it uses the [video renderer](edit.md#videos) and its output size limits. Both paths honor the conversion job name, cancellation and timeout. WebM and MKV default to VP9 with Vorbis, AVI to MPEG-4 Part 2 with an XVID tag and MP3. Use `--preset vp8-vorbis`, `vp9-vorbis`, `av1-opus`, `xvid-mp3`, `h264` or `hevc`. An OGG, Opus, MP3 or M4A filename selects audio only. Two passes work on finished files with VP8, VP9 or MPEG-4 Part 2. Choose `--hardware hardware` for VideoToolbox or `software` for a software encoder. macOS chooses the device. `--tone-map hable`, `reinhard` and `clip` convert HDR to BT.709. These controls apply only to the new copy.

FFmpeg and FFprobe are optional local executables. Set `ffmpeg_path` to the full path of ffmpeg or leave it empty for the Homebrew, MacPorts and system paths. The tools must support seekable fd input. The bridge starts them directly with a single open file, a fixed demuxer and only the fd input protocol enabled. The encoder writes into a private transfer directory. Pass logs stay there. `--args '["-cpu-used","5"]'` accepts only the encoder pairs listed in `describe video.convert`. Use the local command for extra arguments. A workflow needs explicit approval for this step. The job name defaults to `convert`. Status reports progress until completion. Cancel, a disconnected client or the time limit stops the job before publication.

`metadata` reads descriptive tags with AVFoundation for MP4 and MOV and FFprobe for MKV, WebM, ASF and AVI. `metadata strip` writes only a new copy, preserving encoded video and audio. New container and track information such as encoder and creation time may remain.

## Backups

Check `skipped_count`, `skipped_ids` and `skipped_files` after making, checking or restoring a backup. One unreadable capture leaves the other captures available. A skipped ID never replaces a local capture. Bad archive paths, unsupported file types, digest mismatches and size violations stop the operation. Version 1 backups remain readable. Above 32768 files the writer uses [version 2 manifest pages](file-limits.md#backups).

`backup make FILE [--captures --originals|--flattened]` writes a tar archive with a versioned manifest and a digest for each file. On the same volume it packs inside the private inbox, closes the archive, reads back the manifest and links the finished file into place without replacement. Another volume or a refused link needs a temporary file beside the destination. `backup check FILE` validates the archive in a private staging directory. Restore checks paths, file types and the manifest before writing to the library. It rewrites capture and asset paths for the destination library. Before changing the library, restore writes a private journal with the identities of the incoming and live entries. Each replacement uses an atomic exchange. One final rename commits the restore and publishes replaced entries under `trash/backup-…`. After a process stop, startup rolls back an uncommitted restore or keeps the committed result before accepting requests or sweeping transfers. A file error triggers rollback. If rollback cannot finish, writes stay blocked until startup can complete recovery.

Backups include settings, imported sounds, workflows, uploader profiles and effect presets with their assets. Captures need one of two choices, and `--captures` alone is refused because each choice loses something the other keeps. `--captures --flattened` writes PNG pictures, MP4 videos and fresh thumbnails. The reply says how many captures had edits, in `flattened` and in `note`. Animated images become a single frame. Edited videos go through the same compositor as export. `--captures --originals` is for the person's own library and can be edited after a restore. It includes original media and metadata, indexed text, thumbnails, private recording events and edit history. Cached renders, save paths, share links, transfer receipts and workflow approvals stay out of the archive. A profile that needs credentials is listed under `credentials_needed`. Import the original profile again with the same uploader ID to enter the credentials.

## Retention and removal

`status` reports logical bytes for the library, its capture folder and its trash. The totals exclude the run directory. Shatter caches them and measures the library outside the state lock. It counts at startup and updates the cache as captures change. While watches or retention are active it reconciles the totals every 15 minutes. When idle it waits for another wake or restart to discover external file changes. `keep_days` and `keep_bytes` default to zero. An enabled limit checks at startup, when its setting changes and about once a minute. `keep --dry-run` previews the current limits. Retention moves captures to Shatter’s trash, where `restore ID` can recover them. It keeps the newest capture, captures under an hour old, captures tagged `keep` and captures in use.

`uninstall --dry-run` lists the bundle, login item and CLI link that belong to this copy of Shatter. `uninstall` stops its resident and moves those items to macOS Trash. Add `--library` to move the Shatter library too and remove its Keychain items after the move.

## After a capture

Capture sources publish to the same library. A still capture uses the selected after-capture workflow or the save and copy settings, which are on by default. Ordinary file imports and finished MP4 and GIF recordings go straight to the library. An import can choose a workflow with `--workflow NAME`, and a watched folder runs its configured workflow.

Turn on `ask_after_capture` to replace the default still workflow, save and copy with a chooser. It offers Send to the configured uploader, Mark up in the editor, Keep in the save folder, Read with text recognition and Pin. The chooser expires after 60 seconds and keeps the capture in the library. Explicit capture actions take precedence. Use `workflow goal ID|FILE` to rehearse the same chooser and `workflow choose RUN GOAL` to drive it by command.

A step with `"wait":true` pauses before it runs. The workflow shares a total waiting budget across its steps. Set `wait_timeout` to 1–300 seconds or accept the 60-second default. `workflow runs` lists recent runs and `workflow runs RUN` reads one result. Use `workflow next RUN`, `workflow skip RUN` or `workflow stop RUN`. The Workflows pane accepts Return, Space or secondary click, and Escape. It reuses the same action panel as the after-send chooser. `shot FILE --page workflows --tree` draws and drives the current prompt offscreen. A command-started run leaves the window alone when it pauses.

Workflows with a waiting step or program run on one of two resident workers and return a run ID when queued. Other workflows return their result directly. Stopping prevents later steps, ends a running program's process group and keeps the capture and completed steps. A program with `output_extension` and `%output` in its arguments writes a new image or video into a private workspace. Shatter checks the file and makes it the current capture for later steps. Approval is tied to the saved workflow version and is granted by the person in the window or in Terminal.

Confirming a marked selection prepares its editable marks, rendered picture and thumbnail in the private import stage before publishing the capture. History, indexing, and after-capture actions see the new capture with its covers already applied. If preparing the edit fails, Shatter leaves the unedited selection in its own Trash and returns its ID for explicit recovery.

`prepare` takes a window, region or picture file, keeps the original in the library and reads it for history. It resolves the requested marks together, applies them as one undoable edit and exports a flattened PNG. It bypasses the default after-capture actions. A missing match stops before export and returns the capture ID. Its reply reports the text read from the exported picture.

## The window

The Rune helper sends requests to `shatter.sock` and exposes its inspector at `run/window.sock`. `shatter window` drives that helper. `shatter shot` starts a separate offscreen helper with a temporary socket in the same private run directory. Both use the same library. Press resolves a label or key in the current tree. Rune locates the visible center of that key or its full path when it handles the click. Playback and other animations can advance between those steps. The editor shows pictures made by `render`, so the screen, the file and the upload are always the same pixels.
