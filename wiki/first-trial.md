# First agent trial

The 2026-12-25 trial started with the installed `575a70e` build. The first pass used the installed help, skill, command descriptions and replies. It used an isolated library and named clipboard. Live captures stayed in private scratch and were deleted. A generated picture with a fictional email supplied the saved examples.

| Task | Baseline calls | Replay calls | Result |
| --- | ---: | ---: | --- |
| Capture a window by app name or capture an area | 1 each | 1 each | Finder and a 320 × 120-point region at 2× |
| Read text and locate the email | 2 | 2 | Finder OCR returned 89 lines. The sample gave an email box |
| Redact the email | 1 | 1 | A solid cover hid the address in a flattened image |
| Place an arrow on a word | 2 | 1 | The first build asked for start coordinates |
| Place a numbered step and undo it | 2 | 2 | Step 1 appeared and undo removed that step |
| Export, compare and use Desktop | 1 each | 1 each | Both installed builds wrote a Desktop PNG that matched the folder export |
| Copy a picture and read it back | 2 | 2 | The named board returned a byte-identical image |
| Find the capture by a word | 1 | 1 | Search for Lantern returned the indexed sample |
| Record an area for five seconds and turn it into a GIF | 2 | 2 | Both yielded a 240 × 90 GIF under 250,000 bytes |
| Pin and unpin | 2 | 2 | Both ended with an empty pin list |
| Create a three-step workflow and run it on a file | 2 | 2 | Read, redact and export each returned a result |
| Capture and read over MCP | 2 | 2 | Both operations returned successfully |

Counts exclude discovery, verification and cleanup. The separate import, read, email match, redact, arrow, step and export actions took eight calls with one retry. The replay took seven separately or one with `prepare`. That command also worked on a live, non-activating sample window. The five forced error cases took eleven calls to fail and recover in the first build and ten in the replay. The arrow usage error now lists all four coordinates in one reply.

## Gaps

- **Verified fixed on 2026-12-26.** The one-input compare gap from [issue #14](https://github.com/wlkr-si/shatter/issues/14) is closed in the CLI. The reply now says `Use shatter compare LEFT RIGHT [--out DIFF.png].`
- OCR returned an empty result on a region with no readable text. OCR can also miss sensitive text. Check a flattened result before sharing. The library keeps the original and its indexed text.
- The command catalog lists every public request name and CLI syntax. Common capture and read requests include targeted JSON examples. Other requests may still need help translating CLI switches into JSON.
- The trial proved an existing Desktop grant on this Mac. It did not exercise a fresh permission grant or public uploads.
- The recorded Shatter walkthrough is still to come.

## Twenty-chore replay

The help-only replay used the command catalog, effect settings and generated examples in an isolated development library. It finished 19 chores in 30 calls without retries. The one window capture call returned the development restriction before ScreenCaptureKit. The file-area capture and the static-file wait qualify those paths on files. A live Shatter window and a changing live source still need proof.

- One redaction call found two emails and one phone number. `prepare --redact private` also found one URL and returned zero for cards, keys and IP addresses. A fresh read showed the visible text with `redacted:true`.
- `text --on-text courier` retried with accurate recognition and returned one box. A miss returned three suggestions. The arrow note appeared below the picture and the image pixels above it matched the same arrow rendered without the note.
- The generated three-second GIF fit under 300 KB. Shatter read its timing, decoded a frame and trimmed a 1.5-second MP4. The QR example decoded to the example URL.
- An edit in a blank corner preserved the workflow reading. A workflow that covered an email superseded the earlier reading. The hidden pin produced an offscreen PNG and closed.
- A folder share saved a receipt. Deleting the receipt’s copy moved it to Trash. A second deletion reported no change, and a replaced file was refused.
- The offscreen capture animation decoded at 768 × 512. A live walkthrough remains open.

## Eight jobs over MCP, 2026-12-26

Using the skill and `shatter_describe`, I ran the jobs through `tools/dev mcp` on 6da73b7 and replayed them after #66. Both used signed development builds, generated pictures and the same isolated Library. A call is one `shatter_ask`. Tokens count the exact text of each returned MCP content block with `o200k_base`, including the outside-data warning, excluding the JSON-RPC wrapper and image data. Discovery, fixture setup and independent verification are separate. The first run returned three JPEGs and the replay none. A wrong turn is a failed or misdirected job call needing a retry. There were zero in either run.

| Job | Calls before | Calls after | Tokens before | Tokens after | Result |
| --- | ---: | ---: | ---: | ---: | --- |
| Check an approved page, ignoring its clock | 1 | 1 | 116 | 47 | Passed on 952,000 compared pixels |
| Find changes in twelve areas | 1 | 1 | 188 | 73 | Three changed, with 1,479, 2,346 and 624 pixels |
| Point an arrow and step at the same words on 20 pictures | 20 | 1 | 6,408 | 123 | 40 marks followed the moving words |
| Redact a folder of five pictures | 5 | 1 | 1,597 | 108 | 10 emails, five phone numbers and five URLs covered |
| Wait for a 300 × 200 area to settle for 0.25 seconds | 1 | 1 | 57 | 57 | Two frames, no OCR reads |
| Report a bug with the before and after files and a marked difference | 1 | 1 | 191 | 78 | 2,970 changed pixels outside the clock, same difference PNG |
| Find last week's receipt by its contents | 1 | 1 | 467 | 467 | `last week notebook` returned the seeded December 17 receipt |
| Locate “winter proofs” without a preview | 1 | 1 | 54 | 54 | Box at 571,168 measuring 133 × 25 pixels |
| **Total** | **31** | **8** | **9,078** | **1,007** | **All 26 exported PNGs matched byte for byte** |

To repeat, use `examples/dashboard.png` as approved. Fill x=1110–1160, y=40–68 with navy for the clock. Add red rectangles at 420–470,265–310 and 970–995,622–645 for the bug, including both endpoints. Compare the clock version and the bug separately against approved, skipping `1100 0 100 80` except for the twelve-area job. That job used three columns and four rows of 400 × 200 pixels. The first run mapped boxes to cells by hand. The replay used `check:true` and named `areas` for exact counts. The named reference is an ordinary PNG or capture ID. No separate approval store is needed.

Roll `examples/chat.png` down by 1 through 20 pixels, naming the files in order. Use the first five again in a separate folder. Send `prepare` with `arrow` and `step` both set to “winter proofs” for the first job and `redact:"private"` for the second. Replace individual `path` and `out` calls with one `paths` array containing the folder and a fresh output `folder`. The originals stay in place. The batch returns counts in place of transcripts. Inspect the pictures before sharing because OCR can miss words.

Separate checks covered both occurrences of “Nora Vale” in each of five pictures. Missing text in the second picture stopped publication with `not-found` and `index:2`. A watch on chart and footer ignored the clock, then reported 2,345 and 624 changed pixels with one chart pixel skipped. A static watch timed out. Changing live window contents and display layouts still need an approved installed-app check.

## First hour with files, 2026-12-26 (#78)

I wrote these jobs down before opening the implementation. The first pass used the no-argument help, skill, describe catalog and replies on f524722. The replay used the same sources on f69d113 in a fresh development home. Both used a generated 720 × 400 inventory table and a silent three-second test pattern. Each invocation counts once, including settings lookup, retries, deliberately bad inputs and the uploader test. Discovery, making the inputs, starting the local server, checking files and cleanup are separate.

| Job | Before | After | Result or wrong turn |
| --- | ---: | ---: | --- |
| Import the table | 1 | 1 | Got a capture ID. The quick help now starts with import and explains latest. |
| Crop and label | 2 | 2 | Cropped to 640 × 360 and added Stock. |
| Hide SAMPLE and export | 2 | 2 | One solid redaction, 18,586-byte PNG. |
| Compare versions | 1 | 1 | Side-by-side picture, 66,305 different pixels. |
| Trim a clip | 1 | 1 | 0.5 to 2 seconds produced 1.5 seconds. |
| Make a GIF under 1 MB | 1 | 1 | 18 frames, 151,072 bytes. |
| Read the visible table | 1 | 1 | Plain text paired Orchid with 32 and Violet with 18. SAMPLE was gone. |
| Find Orchid | 2 | 1 | Zero results immediately after editing, then one. The replay did other jobs before searching. This depends on background indexing. |
| Tag and tidy | 2 | 2 | Tagged stock and set the title to Inventory. |
| Default to GIF recording | 2 | 1 | Needed settings list. The catalog now gives the record_format example. |
| Save and run a workflow | 3 | 2 | Guessed an array and ask text. The old error asked for an object without its shape. The guide now shows steps and text.read with %id. |
| Import and try a local uploader | 4 | 2 | Import worked but guessing /upload and a top-level url gave HTTP 404. I checked the fixture contract after the blind run. The skill now supplies the complete /multipart example. Both successful uploads returned 200 and matched the PNG byte for byte. |
| Back up | 1 | 1 | Six files, one flattened capture. |
| Restore one capture | 2 | 2 | Moved it to Trash and restored the same ID. No whole-library restore. |
| Undo the mistaken label | 2 | 2 | Added Oops, then undid it. The next export matched the earlier PNG byte for byte. |
| Recover from --otu | 2 | 2 | Generic export options became a direct suggestion for --out. Exit 2. |
| Recover from histry list | 2 | 2 | General help became a suggestion for history. Exit 2. |
| Recover from a missing file | 2 | 2 | Import now asks for an existing picture or video instead of suggesting an ID. Exit 3. |
| Recover from history show zzz | 2 | 2 | The reply now names history list as well as latest. Exit 2. |
| Recover from export latest without a path | 2 | 2 | The existing reply already named --out NEW_FILE. Exit 2. |
| Total | 37 | 32 | Five fewer calls, including one due to timing. |

The five intentional refusals still take one bad call and one corrected call each. Suggestions only use published words from the matching command family. They never run the correction.

### A person's first hour

I used a private development home with no global shortcuts and drew both appearances at 940 × 620. An offscreen-only copy of the window supplied sample replies for access on, access off and the macOS shortcut conflict. The resident's live restriction stayed in place. Those sample replies are absent from the shipped code.

- With no grant, the Library pairs the Screen Recording requirement with **Open System Settings**. Refusing and coming back shows the same thing. The access check cannot tell whether the person has been asked before. With a capture already present, the access notice moves above the grid and the picture remains available. A development restriction offers files without sending anyone to System Settings.
- The empty Library offers **Capture**. It only shows the area shortcut when keys are registered. A refused ⇧⌘3 left ⇧⌘2 in place. **Change shortcut** returned focus to the recorder.
- An imported table supplied the first capture. `toast show latest --hover --out FILE` drew Edit, Copy, Pin and Close. The preview stays dark in both themes. A single arrow appeared in the editor and in Layers with Undo available.
- With a selected capture and no uploader, **Add folder…** leads to a local uploader. A profile file can still be imported. The menu bar's **Share Last Capture…** uses macOS sharing independently.
- `record setup --sample --no-microphone --no-system-audio` and `record shot FILE --theme THEME` showed Record. A silent generated take showed Pause and Stop. With the window closed, `tray shot FILE` showed **Library** and a separate **Quit Shatter**.

Live checks remain for the first grant, refusal, revocation and return from System Settings, real shortcut registration and collisions, the corner preview, sharing through macOS, recording the screen and reopening the Library from the menu bar. No system dialog or live screen was used.

A clean rebuild repeated the settings check with no simulated replies. I set Capture area to ⇧⌘8, tried the same keys for Capture screen and used Change shortcut to record ⇧⌘9 instead. `keys list` confirmed both and zero global registrations. Switching Theme from dark to light in the window changed the saved setting. I restored both shortcuts and System appearance. At 720 × 500 the empty Uploaders page fit, and pressing Add folder focused Name.

## Independent twelve-job review

I used the quick help, skill, catalog and replies before opening the implementation. Both runs used the checkout pictures, a private development library and a named pasteboard. Calls include the same wrong guesses and their corrections. Discovery, fixture setup and verification outside each job are excluded.

| Job | Before | After | Result |
| --- | ---: | ---: | --- |
| Create and read a 256-pixel QR | 3 | 3 | I tried `code make`. The refusal now gives the full `codes make` command. The decoded text matched. |
| Split into a 2 × 3 grid | 2 | 2 | I tried `split --out` after using single-picture output. The refusal now gives `--folder`. Six tiles were written. |
| Make a sprite sheet and recover the pictures | 2 | 2 | The sheet and map paths from the first reply fed the next call. Two frames came back. |
| Save a receipt in dated folders | 2 | 2 | Import provided the ID. Save returned the full path under the year and month. |
| Inspect and read private clipboard text | 3 | 3 | The board listed a plain-text format and read back the supplied words. |
| Convert a QR to a small palette PNG | 2 | 2 | The converted PNG decoded to the same URL. |
| Correct one receipt line and copy it | 4 | 4 | The catalog and skill now say to count the JSON lines array from one. The correction returned the new token and the board returned the corrected text. |
| Render a sound cue to a file | 1 | 1 | Wrote a WAV without playback. |
| Picture the Tools submenu | 1 | 1 | The reply named the controls and supplied the PNG path. |
| Rehearse recording setup and cancel | 3 | 3 | The generated setup stayed offscreen. Cancel returned idle. |
| Render a border with PNG compression | 2 | 1 | I tried Convert's `--png-level` on Effects Preview and had to repeat without it. Preview now takes the same encoding flag. The PNG went from 22,490 to 6,783 bytes with identical pixels. |
| Read and strip receipt metadata | 2 | 2 | Metadata found no title tag and strip wrote a fresh PNG. |
| **Total** | **27** | **26** | One retry went away without depending on indexing. |

Separate dry-run refusals suggested workflow approval, upload deletion, capture removal and uninstall before the fix. An unknown option also appeared verbatim in its error. The replay suppressed all of those, rejected an option from a neighboring subcommand, and kept useful corrections for `--otu`, `--men` and `--workflo`. Twenty-three paired successes kept their top-level JSON keys. The refusal shape and exit mapping match 89688d9.

The offscreen Library rendered its empty file-only state and a single receipt in both themes. Settings changed from dark to light and the saved value read back as light. The System Settings request refused without explicit foreground permission and reported no change on a dry run. The live Library now checks access while visible. Grant, refusal, revocation and the installed window's response still need a live check.

## December 27, dragging a screenshot

Three fresh runs tried the selection, Library and editor in separate homes. Three more repeated those paths after repairs. The test pictures came from `examples/`. The Mac kept its foreground app, regular shortcuts and clipboard.

The installed selection panel sent 0 and 1 for modifier keys. The engine expected JSON booleans and refused every mouse down, drag and release before changing the selection. The command already sent booleans, which explains how a command-only check missed this. Sending real AppKit mouse events to the hidden selection view reproduced the fault. Switching just the four values to booleans made the old engine accept the same drag.

After the repair, the Mac view's down, drag and up reached the resident and produced the requested 240 × 150 region. All 36,000 pixels matched a separate crop. Dragging in reverse and selecting a scaled picture worked too. A Command release kept the area open. Choosing Arrow and drawing it with the mouse and then with commands gave identical 760 × 181 pictures. Redact and Copy used a private pasteboard. A separate Mac reader opened a file offered by the draggable preview and all 150,282 pixels matched.

The window trials covered a first drop, multiple pictures, an invalid file followed by a valid one, Details, search, list columns and reopening an edit. A three-line text mark could be moved from its last line and stayed put when dragged outside it. The window export and command export matched. New callouts pointed outside the text even close to a crop edge. The [physical checks](gaps.md#live-checks-still-needed) include a real keyboard, trackpad, full-screen apps and mixed displays.

Dropping a folder initially showed an empty panel. After the repair a folder with two new pictures, a previously dropped picture and a broken file offered exactly the two new pictures. Both arrows skipped the other files. Cancel left the Library at one item. Confirm brought it to three and a repeat after a restart added none. Replacing one input made just that file eligible. An explicit import could still make another copy.
