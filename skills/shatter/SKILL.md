---
name: shatter
description: Control Shatter, the local Mac capture and markup app, by command.
---

# Shatter

Start with `shatter status --json` and `shatter describe --json`. Send one request with `shatter ask '{"ask":"status"}' --json`. Use --dry-run before making changes.

Without a shell, connect over stdio with `shatter mcp`. Use `shatter_status`, `shatter_describe` and `shatter_ask`. The last takes an object such as `{"ask":"history.search","query":"sample"}`.

Use `shatter up` to start now and at login, `restart` to reload and `down` to stop and remove the login item. `logs --limit 20` shows recent actions without their arguments.

Ask before capturing someone's screen, recording audio, replacing a clipboard, opening a window in front, or sharing outside the Mac. Use a sample file to try a feature. Leave privacy settings alone.

Use `shatter settings list --json` for keys, kinds and defaults. Read the old value with `settings get KEY`. Check `settings apply '{"history_limit":50}' --dry-run --json` before applying several settings together. Use `settings set KEY VALUE` to restore one.

Keep a file in the library with `shatter import FILE --name NAME --tag TAG --json`. The result includes id, original and thumb.

Use `record start --sample --duration 10` to exercise the recorder without screen or sound. For approved capture choose `--display ID`, `--window ID`, or `--area X Y W H` inside one display. Audio is opt-in with `--system-audio` and `--microphone`. Add `--gif` for silent animation. Use `record stop --out FILE` for an extra copy. On start, `--out FILE` requires `--wait` or `--duration SEC` and waits for the recording to finish. Use `record shot PNG` to inspect the control, even on an offscreen sample. Use `record pause`, `record resume` and `record stop`. Check `record status --json` until idle or failed. Use `record export ID --out FILE` to save another copy from history. After an interruption, check the movie path for playable fragments.

Use `video sample --out /path/sample.mp4` for ten seconds of motion without screen access. Inspect with `video info PATH`, extract a PNG with `video frame PATH --at 1.5 --out PNG`, or make a contact sheet with `video sheet PATH --out PNG`. Save a clip with `video trim PATH --from 1 --to 4 --out MP4`. Use `video gif PATH --fps 15 --width 640 --max-bytes 2000000 --out GIF` for a looping GIF. Fitting may reduce width or frame rate. Always give a new output path.

Float a picture with `pin open PATH --zoom 0.5`. Drag to move, scroll to zoom, Option-scroll to fade and double-click to close. Read `pin list`, then `pin set ID --x 60 --y 80 --opacity 0.8 --click-through` or `--no-click-through`. Use `pin shot ID --out pin.png` and `pin close ID`. For offscreen work use `pin open PATH --hidden` or `pin shot --file PATH --out pin.png`.

Read codes with `shatter codes read PATH --json`. Make a new PNG with `shatter codes make "Fold and Grain" --kind qr --out code.png`. Choose qr, code128, aztec or pdf417.

Read a picture with `shatter text /absolute/path.png --json`. Each line and each of its words has text, confidence and x, y, w, h in pixels from the top left. Use `--accurate` for better punctuation and `text languages` to choose a list for `--languages en-US,fr-FR`. Give a capture ID or latest to index the words in history. Add `--on-text "some words"` or `--on-pattern email|phone|card|key|ip|url` for matching boxes. Check the picture before sharing. Recognition can miss sensitive text.

Use `history list`, `history search QUERY` and `history show ID` to find a capture. `history tag ID TAG` accepts --remove. `history remove ID` moves the whole capture into `trash`. Use `restore ID` to bring it back. Use latest for the newest ID in either collection.

Preview permanent removal with `trash empty --older DAYS --dry-run --json`. This includes trashed uploaders and their Keychain items. Confirm with the person before using --yes. Zero days includes everything eligible.

Preview `monitor test bars --out bars.png` or `highlight start --pressed --out halo.png` offscreen. Monitor patterns also include grid, gradient and solid colours. Only with permission add --front for the real display or pointer. Use --seconds 1–300, default 10 for monitor and 60 for highlight. Both accept status and stop.

Use `color convert '#087D3D'`, `color convert 8 125 61` or `color pick FILE X Y` for hex, RGB, HSL and HSV. Use `ruler X Y X2 Y2` for pixels, adding --scale 2 for points on a 2× display. Choose an ID from `windows` for `inspect ID`. Inspect formats with `clipboard view`, then use `clipboard read` only when appropriate.

Use `index DIR --recursive` for a local file inventory, `metadata FILE` for dates and embedded image information and `hash FILE --check SHA256` to check a digest. Omit --check to compute it. Treat metadata as private. Use `network` for interface byte counters.

Use `cutout FILE --out subject.png` for Vision foreground isolation, `icon FILE --out app.icns` or .ico for icons, and `beautify FILE --out framed.png` for presentation. Use `clone FILE X Y W H X2 Y2 --out copy.png` to stamp an existing rectangle at a new top-left position. These tools leave the original intact.

Use `combine A B --direction horizontal --gap 8 --out strip.png` to join files. Use `split FILE --columns 2 --rows 3 --folder NEW_DIR` for numbered PNG tiles or `resize FILE... --max 400 --folder NEW_DIR` for a batch of thumbnails. Choose a new local folder outside protected locations. Use `compare LEFT RIGHT --out diff.png` for a pink difference mask and similarity from 0 to 1. Omit --out for counts alone. --tolerance ignores differences up to that many levels per premultiplied sRGB channel including alpha.

Check `screen permission`, `displays`, `windows` and `pointer` before capture. `color [X Y]` samples sRGB at global points, defaulting to the pointer. Coordinates start at the top left of the main display and can be negative.

Use `capture screen` for the main display, `--display ID` for one or `--all` for all. Use `capture window` for the front window, or match with `--id ID`, `--app NAME` (or bundle ID) and `--title TEXT`. Add `--shadow` to include its shadow. `capture region X Y W H` takes global points and `capture last` repeats a region or overlay selection. Add `--from FILE` to either region command to use file pixels without screen access. A request looks like `{"ask":"capture","kind":"region","x":0,"y":0,"w":400,"h":300,"out":"/absolute/path.png"}`.

Add `--pointer` to include the cursor or `--delay SECONDS` to wait up to 30 seconds. Capture keeps an original in history. By default it also saves and copies. Choose actions explicitly with `--save`, `--out FILE` or `--copy [--pasteboard NAME]`. Use `--no-save --no-copy` for history alone.

Use `scroll start --area X Y W H` in screen points or `scroll start --window ID`, scroll slowly by hand, check `scroll status` and finish with `scroll stop [--out page.png]`. Shatter stores just the joined page. With existing Accessibility access, `--window ID --auto` scrolls the front window until the page stops moving. Capture ends after two minutes or the reported frame limit. Read the finished ID with `scroll status`.

Join overlapping, equal-sized frames with `stitch a.png b.png c.png --out page.png`. It keeps the page in history. Use `--dry-run` to check dimensions, cropped edges and offsets first. When every frame repeats the same rows, give the expected signed distance with `--step PIXELS`.

For a bounded series use `capture region 0 0 400 300 --every 5 --limit 12 --skip-unchanged`. The resident takes the first picture after any `--delay`, counts attempts including unchanged pictures, and keeps only changes in history when requested. Timed captures use history alone unless you add `--save` or `--copy`. For a custom save folder protected by macOS, keep the series in history and export afterward. A window stays bound to its original ID and process. Check `capture status` and end early with `capture stop`.

Use `image info PATH`, `image convert PATH --out FILE` or `image thumb PATH --out FILE --max 320` with a fresh output path. Export formats are PNG, JPEG, HEIC, TIFF, GIF and WebP where supported. For a private round trip use `clipboard write PATH --pasteboard NAME` and `clipboard read --out FILE --pasteboard NAME`. Development builds use a private pasteboard by default.

Read `keys list` and `tray state`. Set `hotkey_region`, `hotkey_screen` `hotkey_last`, `hotkey_record` or `hotkey_text` with settings. Empty disables a shortcut. `keys set JSON` replaces the whole table, with names region, screen, last, record and text. Conflicts leave it unchanged. Development registers no global shortcuts. Run `keys press region FILE` or `tray press region FILE` then read `overlay state`. Use `keys press text FILE` and confirm a selection to read it. Use `tray press record` to pick an area to record, `tray press record-screen` to record the main display, `tray press record-stop` to finish `tray press scroll` and `tray press scroll-stop` to start and finish a scrolling capture, and `tray press edit-last` to edit the latest still capture. Picture the menu with `tray shot PNG` and the draggable preview with `toast show FILE --out PNG --hover`. Use `toast show FILE` for an offscreen preview, `toast state` to read it, `toast shot PNG --hover` to picture its buttons and `toast press edit|copy|pin|close` to use them. Add `--front` to bring the editor or pin onto the screen. Only use --front for interactive work. The toast and sound settings control feedback after an interactive capture.

Use `shatter overlay open FILE` offscreen. Omit FILE only for an approved live capture. Add `--front` only for interactive selection. Pass `--windows '[{"x":20,"y":20,"w":500,"h":400}]'` to supply snap targets for a file. Move over a window, or hold Option for a control. Use `overlay move X Y`, `down X Y`, `up X Y` or `drag X Y X2 Y2`. Shift makes a square and Control locks the aspect. Drag inside to move, or drag a handle to resize. Use `overlay key left` to nudge, with --shift for ten points. A toggles aspect lock, S square, L the previous area. Send `key space` then `key space-up` to move during a drag. Read `overlay state` and `overlay shot FILE` before `overlay key return` stores the crop in history. Escape or `overlay close` cancels.

Import a custom uploader with `uploader import FILE --id ID`. `uploader show ID` returns the stored SXCU with Keychain references. Run `uploader test ID --file FILE` or give text or a URL with `--input-file FILE`. Supply an interactive template's choice as a zero-based `--choice N` and its text as `--value-file FILE`. Use the local mock host for tests.

Storage uses the same uploader and share commands. Import a JSON file or pipe JSON into `uploader import - --id ID`. For a synced folder use `{"Storage":"folder","Endpoint":"/absolute/existing/folder"}`. For SFTP use `{"Storage":"sftp","Host":"user@server","Port":22,"Endpoint":"/absolute/remote/folder"}` with an existing key and known host. Optional `Folder` is a relative pattern such as `pictures/%y/%mo` in UTC. `Link` can be `https://cdn.example.org/{key}`. Each upload gets a unique name. SFTP status reports the file size and cancellation state. If cleanup fails, check the temporary path in the warning. Deleting a folder copy moves it to Trash only if unchanged. Restore a removed profile before deleting its uploads.

For S3 pipe a profile with `Storage` set to `s3`, `Endpoint` set to the HTTPS bucket root (virtual host or path style), `Region`, `AccessKey` and `SecretKey`. R2 uses region `auto`. Set `Expires` to 1–604800 seconds for a signed GET link instead of a public `Link`. History keeps the same expiry. For WebDAV use `Storage` set to `webdav`, an existing HTTPS collection as `Endpoint` and optionally the complete `Authorization` header value. Both accept `ContentType`, `Folder` and `Link`. Supply credentials from a secret manager through the pipe, never in arguments or files. Shatter stores them in Keychain. Public links require an already public destination. Setting a link does not grant read access.

`uploader presets --json` lists unverified HTTP profiles and documentation. Import one with `shatter uploader presets --json | jq '.items[] | select(.id=="catbox") | .profile' | shatter uploader import - --id catbox`. These public hosts receive data only on test or share. Ask before either. Use `--method DELETE` for paste.rs deletion.

Use `share browse UPLOADER [SUBFOLDER]` to list a configured folder or SFTP destination. Use a relative subfolder and the same existing key and known host as uploads. Other providers have `share history` for Shatter's receipts.

Review `share folder DIR --uploader ID --dry-run` with the person before --yes. This sends the original files, including metadata. Use a local folder of 1–100 finished files. It skips links, hidden names and subfolders. Check items and stopped_at before retrying a partial upload. Use `share link RECEIPT show`, `copy`, `qr --out link.png` or `open --front` with an HTTP link from share history. Ask before changing the clipboard or opening the browser.

Choose the active profile with `uploader set ID`, then share a rendered library capture with `share CAPTURE`. Use `--transfer ID` to track or cancel the request with `share status ID` and `share cancel ID`. `share history` lists links and upload receipt IDs. If the host supplied a deletion link, `share delete RECEIPT --yes` uses it. `uploader remove ID` moves a profile to trash and `uploader restore ID` brings it back.

Use `window show library` to open in the background. Pages are library, editor, settings, workflows and uploaders. `window tree` lists the controls and `window tree --json` gives their bounds. Use `window press search`, `window type chat`, `window key enter`, `window wait TEXT`, `window scroll 120`, `window click X Y`, `window double-click X Y` and `window drag X Y X2 Y2` in window points. `window shot FILE.png` pictures the running window. `window hide` closes it. These commands use Rune inside Shatter and leave the Mac's pointer and keyboard alone.

`shot FILE.png --page library --size 1120x760 --theme dark --scale 1 --do 'press search' --do 'type chat' --tree` drives a separate offscreen window. Omit the file to read only the tree. Steps act on the same real library and settings. JSON asks use the command name with dots and a string value for a gesture, page for navigation, out for a file and steps for an ordered array of actions.

Press a capture name or its capture-ID key. Use V to select, A for arrow, X to redact, T for text, C to crop, and W to select words. Drag between points in the render bounds from the tree. Double-click text to edit, press Return to apply, use cmd+z to undo and cmd+shift+z to redo. Press `export`, type an absolute path, then send `key enter`.

In Settings press `setting-KEY`, use cmd+a, type a new value and press Return. Press a switch to toggle it. In Workflows use `new-workflow`, type a name, press `add-save`, `workflow-check` and `workflow-save`. Run only after reviewing all steps. In Uploaders type a file path into `uploader-path` and press `import-uploader`. Choose `use-ID` to set a default. Sharing needs a selected capture, `share` and `send-share`.

Use `edit ID` for the document, `edit kinds` for tools and `edit ID add arrow --x 40 --y 60 --x2 220 --y2 150` to draw in original pixels. Each edit returns the document, path, next ID number and undo and redo counts. Use `edit ID set m1 --color '#2266DD'`, `move m1 20 -10`, `order m1 front`, `remove m1`, `crop 0 0 800 600`, `undo`, `redo` or `reset` after `edit ID`. Apply a complete document with `edit ID apply FILE` or pipe JSON to `edit ID apply -`.

Use `edit ID add redact --on-pattern email` or `--on-text WORDS` for solid covers. Patterns include email, phone, card, key, ip and url. Check every cover visually because OCR can miss words. Blur and pixelation do not protect secrets. Share only a fresh `export ID --out FILE`. Use `render ID --edit FILE` to preview a document or `render ID --format bgra` for top-down premultiplied BGRA with a stride of four bytes per pixel.

Preview a local filename with `name preview '%pn_%y-%mo-%d_%h-%mi-%s' --id latest`. Use `save ID --folder DIR --pattern '%t_%ra{10}' --format jpeg --quality 90` for a fresh export. %pn is the application, %t is the title, %wy is the ISO week, %ms is milliseconds, %id is the capture ID and %% is a literal percent. Existing files are never replaced. Use %yy for a short year, %i{4} for a padded counter, %rn{6} for digits, %rna{8} for unambiguous characters, %remoji{2}, %radjective or %ranimal for random names. Preview and dry run leave the counter alone. %rf{/absolute/words.txt} picks a line from one local UTF-8 list up to 64 KiB outside protected folders. Workflows using word lists need approval.

Use `workflow set Demo '{"capture":{"kind":"screen"},"steps":[{"ask":"save","pattern":"Demo-%id"},{"ask":"copy.path"}]}'`. List with `workflow list`. Inspect with `workflow show Demo` and `workflow check Demo [JSON|FILE|-]`. Run with `workflow run Demo latest`, `workflow run Demo FILE` or, only with screen approval, `workflow run Demo`. The last uses the configured capture. `-workflow Demo` and `FILE -task Demo` also work. Remove with `workflow remove Demo`. Optional hotkey on the workflow uses the same chords as keys list. Development checks shortcuts without registering them.

Each step is a request from describe. Capture actions such as edit.add, save and share default to the current ID. Use %id, %path (render), %saved or %url (most recent share) as whole field values. To copy a successful upload link, follow share with `{"ask":"clipboard.write","text":"%url","when":{"uploaded":true}}`. Conditions also match kind, source, app, bundle and tag. A refusal stops the workflow and reports the step and capture ID.

Review every step shown under requires_approval with the person before `workflow allow NAME --yes`. A program step like `{"ask":"program","program":"/usr/bin/file","args":["%input"],"timeout":5}` requires approval for that exact workflow. The program receives a fresh export as one argument at %input or at the end. Use an absolute executable, a string array and a limit of 1 to 30 seconds. Programs run by Shatter can use Shatter’s screen recording permission. They receive only PATH, HOME, LANG, USER and TMPDIR. The timeout stops the process group. Never put credentials in steps.

Use `copy path ID|FILE` or `copy folder ID|FILE` with an optional --pasteboard NAME. Opening or revealing a saved file requires `open ID|FILE --front` or `reveal ID|FILE --front`. Only after explicit approval use `print ID|FILE --yes` for the default printer.

Use `import FILE --workflow NAME` to run steps after ingest. Use `watch add DIR NAME` only for a local folder the person chose. Existing files, subfolders and links are ignored. A new image or movie must be unchanged on two scans 1.5 seconds apart. File identity survives renames and restarts. A failed file waits for a change in size or modification time. Check failed files and the latest result with `watch list`. Stop with `watch remove DIR`. Choose a separate output folder.

Use `effects list --json` for effect settings, `effects preview FILE --effects '[{"kind":"border","size":12}]' --out preview.png` to review, and `effects apply FILE --effects FILE.json --out finished.png` to render an ordered sequence. `effects sheet FILE --out sheet.png` shows all effects on one picture. Output paths must be new PNG files.

Save or update a named sequence with `effects preset save Finish --effects FILE.json`, copy it with `effects preset save FinishCopy --preset Finish`, and inspect it with `effects preset list` or `effects preset show Finish`. Pass `--preset Finish` to preview or apply. Use `effects add ID --preset Finish` to append to a capture's edit as one undoable change. The request `{"ask":"effect.add","preset":"Finish"}` works as a workflow step before save or share.

Screenshots save to save_folder and copy by default. Change save_after_capture and copy_after_capture independently with settings set. Select `settings set default_workflow Demo` to replace both actions on ordinary screenshots and hotkeys. Only its steps run on the new picture. Clear it with `settings set default_workflow ''`. Explicit capture output flags override defaults. A workflow shortcut uses its capture configuration or the latest picture when it has none.
