# ShareX parity on macOS

On 26 December 2026 this pass recorded **1078 option and action rows** across **46 public guides**, release notes, gallery examples, recipes and demonstration posts. Counts include individual controls and do not measure a percentage of product parity.

| Status | Rows | Evidence |
| --- | ---: | --- |
| Ran | 877 | A Shatter command ran on the signed installed app, a file, generated frames, an isolated setting, a named pasteboard or a loopback host. Each row describes the behavior exercised. |
| Pending | 41 | A command or a related interaction needs a check, often on the signed installed app. |
| Gap | 0 | A useful behavior or option is missing or incomplete. |
| Out of scope | 78 | Shatter is a capture app. |
| Windows | 31 | The exact Windows mechanism has no macOS counterpart. |
| Access | 51 | A provider, potential charge, additional permission or control of another app is involved. |

## Reproduce the file work

Use `tools/dev` before each command in this checkout or `shatter` for an installed command. Add `--json` for the recorded fields. Replace uppercase names with local paths, IDs or profile names. Choose fresh destinations. The source stills were [dashboard](../examples/dashboard.png), [receipt](../examples/receipt.png), [code](../examples/code.png) and [QR](../examples/qr.png). The mark fixture is [marks.json](../examples/marks.json). For the three-picture sheet, use `image thumb` on code, receipt and dashboard at maximum sizes 280, 220 and 260 respectively.

Use a private pasteboard with `--pasteboard NAME`. Use [the local host](../tools/mock-host) for upload fixtures. File and folder uploads send original bytes. Share a capture ID for the visible edit. See [output rules](edit.md#which-version-leaves-the-library).

The signed installed app ran the live commands listed below on one 2× display. A small synthetic window supplied the readable content and changed by itself for scroll and recording. Window OCR and QR each matched the fixture. `wait window ID` found its changed label after three frames and two reads. `since ID` and `compare A B` each found 4,790 changed pixels in the same pair of fixture states. Live media was deleted after readback. The picker log stayed at zero new dialogs. Physical input, sound playback and printing were excluded.

The live selection overlay opened and closed in 0.029 seconds after the open command returned. The installed window, the menu, the corner preview and a visible pin left foreground focus with the existing app. During muted playback, a named button press could hit a stale window revision. `window key space` paused the generated clip at 1.47 seconds and Right advanced it to 1.55.

## Coverage boundaries

The [overview](https://getsharex.com/), linked guides, [action recipes](https://getsharex.com/actions), [gallery captions](https://getsharex.com/screenshots) and [changelog](https://getsharex.com/changelog) describe overlapping versions. A repeated action has one answer within each tool. Older guide options can differ from current releases, especially for OCR and the legacy editor. The command-line page refers to a source enum. Source, forks, downloads and packaged media were excluded. The gallery maps all 29 captions in page order, including the repeated theme view. These labels identify screens but cannot establish every visible setting. The legacy shortcut reference maps actions to command evidence, without claiming that the Windows keystroke works on macOS. A separate [item index](parity-changelog.md) maps all 2,135 historical list entries to their own rows. Public text was also checked for [65 linked posts](#public-demonstration-posts), along with the labels of [57 effect packages](#published-effect-examples). Video-only interactions remain open. See [issue 34](https://github.com/wlkr-si/shatter/issues/34) for run evidence.

[Capture and selection](#capture-and-selection) · [After a capture and history](#after-a-capture-and-history) · [Editor and keyboard actions](#editor-and-keyboard-actions) · [Image effects and watermarks](#image-effects-and-watermarks) · [Photo and pixel editors](#photo-and-pixel-editors) · [Prepare, convert and compare pictures](#prepare-convert-and-compare-pictures) · [Read, search and translate](#read-search-and-translate) · [Pointer, color and pins](#pointer-color-and-pins) · [Movies and animation](#movies-and-animation) · [Files and system tools](#files-and-system-tools) · [Upload, links and storage](#upload-links-and-storage) · [Launch, automation and preferences](#launch-automation-and-preferences) · [Legacy shortcut reference](#legacy-shortcut-reference) · [Published gallery by screen](#published-gallery-by-screen) · [Published action recipes](#published-action-recipes) · [Published effect examples](#published-effect-examples) · [Public demonstration posts](#public-demonstration-posts) · [Additional choices from release notes](#additional-choices-from-release-notes) · [Changelog index](#changelog-index) · [Changelog by item](parity-changelog.md)


## Capture and selection

[Overview](https://getsharex.com/) · [Region capture](https://getsharex.com/docs/region-capture) · [Scrolling screenshot](https://getsharex.com/docs/scrolling-screenshot) · [Keybinds](https://getsharex.com/docs/keybinds)

| ShareX option or action | Status | Shatter command or limit |
| --- | --- | --- |
| All displays | Ran | `capture screen --all --no-pointer --no-save --no-copy` returned 3456 × 2234 on one attached 2× display. Multiple attached displays remain unchecked. |
| Front window | Ran | `capture window --no-shadow --no-save --no-copy` selected the 672 × 432 fixture window. It kept foreground focus with the existing app. |
| Window list | Ran | `windows` listed the fixture. `capture window --id ID`, `--app APP` and `--title TITLE` each found it. |
| Active display | Ran | `pointer` reported display 1. `capture screen --display 1 --pointer --no-save --no-copy` returned 3456 × 2234. |
| Display menu | Ran | `tray shot FILE --menu screen` listed the connected display under Capture Screen. Check selection across two displays in the installed menu. |
| Previous region | Ran | `capture last --no-pointer --no-save --no-copy` returned the previous 656 × 416 crop. |
| Delayed grab | Ran | `capture region X Y W H --delay 1.2 --no-save --no-copy` returned a 656 × 416 frame in 1.30 seconds. |
| One-use delay | Ran | The next capture of that region took 0.06 seconds with no delay option. |
| Pointer inclusion | Ran | `capture screen --display ID --pointer` reported `pointer:true`, and `--no-pointer` reported false. Pointer appearance was not inspected. |
| Window shadow | Ran | The fixture capture without a shadow measured 672 × 432. `--shadow` expanded it to 764 × 524. |
| Timed series | Ran | `capture window ID --every 0.5 --limit 3 --skip-unchanged --no-save --no-copy` went from waiting to done on the installed resident. |
| Skip unchanged | Ran | The timed run on a static fixture stored one frame and skipped the next two. |
| Count limit | Ran | `capture status` reported three attempts, limit three, and no active timer. |
| Saved capture coordinates | Ran | `workflow set NAME FILE` with a 328 × 208 point region and a tag step. `workflow run NAME` returned 656 × 416 and the tag, with no clipboard copy. |
| Exact rectangle | Ran | `capture region 10 20 400 300 --from examples/dashboard.png --no-copy --no-save` gave 400 × 300. A 328 × 208 point live rectangle returned 656 × 416 on a 2× display. |
| Selection on a frozen picture | Ran | `overlay open FILE --after-select adjust`, then `overlay drag 30 40 330 240`. The session reported `front:false`. |
| Fixed dimensions | Ran | `overlay size 300 200`, `overlay size save`, `overlay size off`. |
| Remember dimensions | Ran | `overlay size 300 200`, `overlay size save`, `overlay size off`. |
| Rectangle | Ran | `overlay shape ellipse` or `rectangle` before a drag. For `freehand` use down, move and up. |
| Ellipse | Ran | `overlay shape ellipse` or `rectangle` before a drag. For `freehand` use down, move and up. |
| Freehand | Ran | Redraw a marked rectangle with F. Delete restored the rectangle and step, and a finished outline kept the step in the PNG. Resizing a freehand outline back to its original bounds reproduced the same pixels. |
| Multiple areas | Ran | `overlay area 1` and a click inside the first area both preserved the other area and its arrow. Tested a nested oval, a label correction and a four-area export. |
| Joined output choice | Ran | `overlay combine joined` kept two dashboard cards and the arrow in a 1123 × 169 PNG. Four steps kept their drawing order after switching areas and Undo. |
| Separate output choice | Ran | `overlay combine separate` exported three areas in creation order. Steps restarted at 1. L restored the same rectangles and ellipse. |
| Pre-capture arrow | Ran | `overlay tool arrow`, drag, `overlay shot FILE`, `overlay undo`. |
| Undo last mark | Ran | `overlay tool arrow`, drag, `overlay shot FILE`, `overlay undo`. |
| Dismiss selection | Ran | `overlay close`. |
| Quick release | Ran | `overlay open examples/dashboard.png --after-select capture` then `overlay drag 40 50 440 300` stored a 400 × 250 image from the file. |
| Invert release | Ran | Add `--command` to that drag to leave the selection open. With `--after-select adjust`, the same modified drag captured the selection instead. |
| Toggle release during selection | Ran | With capture on release, use `overlay down 40 50`, `overlay move 440 300`, `overlay key tab`, then `overlay up 440 300`. The file selection stayed open. |
| Nudge region | Ran | `overlay key right` moved an offscreen selection from x=35 to x=36. |
| Switch selection and markup | Ran | `overlay tool box` then `overlay tool select` on a file. |
| Pre-capture box | Ran | Select a file area, use `overlay tool box`, `highlight`, `pixelate` or `cover`, then `overlay drag X Y X2 Y2`. Verified with `overlay shot OUT.png`. |
| Highlighter | Ran | Select a file area, use `overlay tool box`, `highlight`, `pixelate` or `cover`, then `overlay drag X Y X2 Y2`. Verified with `overlay shot OUT.png`. |
| Pixelation | Ran | Select a file area, use `overlay tool box`, `highlight`, `pixelate` or `cover`, then `overlay drag X Y X2 Y2`. Verified with `overlay shot OUT.png`. |
| Solid cover | Ran | Select a file area, use `overlay tool box`, `highlight`, `pixelate` or `cover`, then `overlay drag X Y X2 Y2`. Verified with `overlay shot OUT.png`. |
| Pre-capture text | Ran | `overlay tool text`, `overlay click 85 382`, then set the label through the JSON equivalent of `overlay type TEXT` and commit. Only offscreen data was used. |
| Pre-capture ellipse mark | Ran | `overlay open FILE --after-select adjust`, select, then `overlay key o --shift`, `l` or `b` with Shift and drag. Commit with `overlay key return`. All three stayed editable on export. |
| Line | Ran | `overlay open FILE --after-select adjust`, select, then `overlay key o --shift`, `l` or `b` with Shift and drag. Commit with `overlay key return`. All three stayed editable on export. |
| Blur | Ran | `overlay open FILE --after-select adjust`, select, then `overlay key o --shift`, `l` or `b` with Shift and drag. Commit with `overlay key return`. All three stayed editable on export. |
| Pre-capture step | Ran | Select an area. `overlay key s --shift` then two `overlay click X Y` actions saved steps 1 and 2. Shift+C placed a pointer. Undo and replacement at scale 2 kept step 1. |
| Pointer stamp | Ran | Select an area. `overlay key s --shift` then two `overlay click X Y` actions saved steps 1 and 2. Shift+C placed a pointer. Undo and replacement at scale 2 kept step 1. |
| Pre-capture pen | Ran | `overlay tool pen`, down, moves and up saved four points. A single click left no pen mark. Also checked scaled coordinates. |
| Pre-capture clone | Ran | `overlay tool clone` or `magnify`, then `overlay drag 470 306 580 306`. The 72 × 48 copied patch had zero pixel error. The saved edit used zoom 1 for clone and 2 for magnify. |
| Pre-capture magnify | Ran | `overlay tool clone` or `magnify`, then `overlay drag 470 306 580 306`. The 72 × 48 copied patch had zero pixel error. The saved edit used zoom 1 for clone and 2 for magnify. |
| Pre-capture smart eraser | Ran | `overlay tool erase` or `spotlight` and drag a box. Two spotlights shared one dimming. With the pointer outside, a 1050 × 450 interior matched the exported pixels. |
| Pre-capture spotlight | Ran | `overlay tool erase` or `spotlight` and drag a box. Two spotlights shared one dimming. With the pointer outside, a 1050 × 450 interior matched the exported pixels. |
| Pre-capture callout | Ran | `overlay tool callout`, drag from label to tip, then `overlay type TEXT` and `overlay key return`. Use `overlay tool emoji` with a click instead of a drag. Tested through JSON on a file. The tip and star were retained as editable marks. |
| Pre-capture emoji | Ran | `overlay tool callout`, drag from label to tip, then `overlay type TEXT` and `overlay key return`. Use `overlay tool emoji` with a click instead of a drag. Tested through JSON on a file. The tip and star were retained as editable marks. |
| Pre-capture picture stamp | Ran | `overlay stamp FILE 730 270 260 260` and `overlay stamp ID 65 195 600 400` placed a QR image and a covered receipt. Removing the source edit did not change the stamped copy. Both stayed editable on acceptance. |
| Remap mouse buttons | Ran | With `overlay_buttons` set to `{"back":"undo","forward":"hide"}` and `overlay_allow_hide` on, `overlay click 300 317 --button forward` hid the tools, `overlay press hide` restored them and Back undid one mark. |
| Reorder selection toolbar | Ran | `settings set overlay_order '["cover","arrow"]'` put Redact and Arrow first in `overlay state` and `overlay shot` after selection. |
| Compact toolbar | Ran | `overlay toolbar compact` drew 24-point buttons in one row on a 400-point file. |
| Toolbar size | Ran | `overlay toolbar large` drew 36-point controls. Backtick cycles compact, large and normal sizes. The choice lasts until the overlay closes. |
| Alternate tool shortcuts | Ran | With `overlay_shortcuts` set to `{"redact":"shift+w","rect":"w"}`, `overlay key w --shift` chose Redact, W chose Rectangle, and duplicates returned `usage`. |
| Scroll wheel action | Ran | `overlay wheel 3` enlarged the grid. Shift changes dimming, Option changes magnification and the ruler changes tolerance. No mouse remapping. |
| Live scroll | Ran | `scroll start --window ID` watched an independently scrolling fixture. `scroll status` reported 13 distinct frames from 13 samples. No scroll input was sent to macOS. |
| Stop scroll | Ran | `scroll stop` added a final frame and joined 14 overlapping frames into 672 × 978. The initial frame was 672 × 432. No row match was ambiguous. |
| Automatic scrolling | Access | `scroll start --window ID --auto` needs approval for control of another app. |
| Join overlapping sections | Ran | `stitch A B --step 220 --out long.png` joined two 600 × 500 crops into 600 × 720. [Generated pages](../wiki/scroll.md) gave 43 exact automatic joins, including 720 × 60,000. Six more matched after `scroll retry` with a known distance. The independent set rose from 22 to 34 exact automatic joins out of 41. `stitch A B … --partial gaps` kept 69 stretches with 56 labeled breaks on all 13 incomplete pages across both sets. No wrong saves. |
| Per-frame scrolling success colors | Ran | `scroll status` and `scroll shot FILE.png` showed joined, guessed and failed frame states from two generated scroll runs. |
| Interactive scroll troubleshooting | Ran | Four generated frames failed at pairs 1–2 and 2–3. `scroll retry --skip 2 --out repaired.png` produced a pixel-exact 256 × 400 page from the kept frames and cleared them. `scroll key up`, `right` and `return` aligned two different steps. `compare` found 0 changed pixels out of 376,320. `scroll retry --partial longest` kept 394 × 911 and `--partial separate` returned four Library IDs. |

## After a capture and history

[Overview](https://getsharex.com/) · [Screenshots](https://getsharex.com/screenshots) · [Actions](https://getsharex.com/actions)

| ShareX option or action | Status | Shatter command or limit |
| --- | --- | --- |
| Task menu listing | Ran | `tray state` and `tray shot FILE` listed 13 items. |
| After-capture preview | Ran | `toast show FILE --out PNG --hover` renders offscreen. |
| Hover buttons | Ran | `toast show FILE --out PNG --hover` renders offscreen. |
| Quick task chooser | Ran | The installed corner preview exposed Edit, Copy, Pin and Close. `toast press` exercised all four actions on a synthetic picture. |
| Preview click actions | Ran | The visible preview kept foreground focus with the existing app. `toast press edit` opened the editor, Copy used a named pasteboard, Pin created an offscreen pin and Close cleared the preview. The physical click remains unchecked. |
| Open an image for editing | Ran | `import FILE --tag demo` followed by `edit latest apply examples/marks.json`. |
| Beautify | Ran | `beautify FILE --out framed.png`. |
| Append preset | Ran | `effects add latest --preset FrameDemo` on a saved capture. |
| Copy picture | Ran | `clipboard write ID --pasteboard NAME` kept 320 × 180 pixels at 160 × 90 points, Display P3 and transparency. The covered PNG and TIFF both hid every marked pixel. |
| Copy file representation | Ran | `clipboard write ID GIF VIDEO --pasteboard NAME` gave three finished file URLs in order. `clipboard drag ID GIF VIDEO` kept the files readable after quit. |
| Pin output | Ran | `pin open FILE --hidden` and `pin close ID`. Hidden session only. |
| Print | Access | `print FILE --yes --dry-run` returned `changed:false`. Paper output requires an approved printer run. |
| Named save | Ran | `name preview '%pn-%t-%y-%mo-%d-%wy-%h-%mi-%s-%ms-%ra{10}-%id' --id latest`, `save latest --folder DIR --format jpeg --quality 88`. |
| Application, title, time, random and ID tokens | Ran | `name preview '%pn-%t-%y-%mo-%d-%wy-%h-%mi-%s-%ms-%ra{10}-%id' --id latest`, `save latest --folder DIR --format jpeg --quality 88`. |
| Save as | Ran | `export latest --out result.png` rendered a fresh copy. |
| Thumbnail | Ran | `image thumb FILE --max 200 --out thumb.jpg`. |
| Ordered tasks | Ran | `workflow set ReadDemo '{"steps":[{"ask":"text.read","id":"%id","single_line":true}]}'`, then `workflow check ReadDemo` and `workflow run ReadDemo FILE`. |
| External executable | Access | `workflow check NAME FILE` recognized the program step and reported `allowed:false`. Running an external executable needs approval for the exact workflow. |
| Argument list | Access | `workflow check` accepted the argument array for a fixture program. Actual argument delivery needs a run of that approved workflow. |
| Input path | Access | `workflow check` accepted the `%input` argument. Run the approved program to verify the path to the flattened file it receives. |
| Output extension | Ran | `workflow run NAME FILE` used an approved program with `output_extension: jpg` and `%output`. `workflow runs RUN` showed the derived JPEG and the next steps read 160 × 120 and saved it. |
| Hide console window | Windows | Win32 process visibility flags apply to Windows executables. |
| Copy file path | Ran | `copy path FILE --pasteboard NAME` and `copy folder FILE --pasteboard NAME`. Read back both paths with `clipboard read --pasteboard NAME`. |
| Copy containing folder | Ran | `copy path FILE --pasteboard NAME` and `copy folder FILE --pasteboard NAME`. Read back both paths with `clipboard read --pasteboard NAME`. |
| Explorer selection | Windows | Explorer is the Windows shell. The Finder command is `reveal FILE --front`. |
| Before-upload confirmation | Ran | On the Uploaders page, `window press share` showed Upload and Cancel for a synthetic file and loopback destination. The host received zero requests before or after Cancel. |
| Local sharing | Ran | `share latest --to DIR` wrote a rendered file and receipt. |
| Recent captures | Ran | `history list`, `history show latest`, `history tag latest sample`, `history search tag:demo` and `history search Total`. |
| Capture details | Ran | `history list`, `history show latest`, `history tag latest sample`, `history search tag:demo` and `history search Total`. |
| Tags | Ran | `history list`, `history show latest`, `history tag latest sample`, `history search tag:demo` and `history search Total`. |
| Filter by tag | Ran | `history list`, `history show latest`, `history tag latest sample`, `history search tag:demo` and `history search Total`. |
| Search recognized words | Ran | `history list`, `history show latest`, `history tag latest sample`, `history search tag:demo` and `history search Total`. |
| History statistics | Ran | `history stats` counted 19 captures, 14 edited, matching `history list --limit 1000`. `history stats app:dem*34` fell from one to zero after redaction hid the fixture app. |
| Statistics by application | Ran | `history stats` counted 19 captures, 14 edited, matching `history list --limit 1000`. `history stats app:dem*34` fell from one to zero after redaction hid the fixture app. |
| Filtered totals | Ran | `history stats` counted 19 captures, 14 edited, matching `history list --limit 1000`. `history stats app:dem*34` fell from one to zero after redaction hid the fixture app. |
| History statistics picture | Ran | `history stats today --out counts.png` wrote a 960 × 988 overview for 21 captures. The PNG shows visible app names and tags, up to eight per group. It omits titles and filenames. Use the JSON for all groups. |
| History wildcard patterns | Ran | `history search 'name:"Caf? slip ?4.png"'`, `history search 'title:"*receipt 3?"'` and `history stats app:dem*34` matched the test import. All three gave zero after editing. |
| Filter by filename | Ran | `history search 'name:"Caf? slip ?4.png"'`, `history search 'title:"*receipt 3?"'` and `history stats app:dem*34` matched the test import. All three gave zero after editing. |
| Filter by title | Ran | `history search 'name:"Caf? slip ?4.png"'`, `history search 'title:"*receipt 3?"'` and `history stats app:dem*34` matched the test import. All three gave zero after editing. |
| Filter by process | Ran | `history search 'name:"Caf? slip ?4.png"'`, `history search 'title:"*receipt 3?"'` and `history stats app:dem*34` matched the test import. All three gave zero after editing. |
| Remove local capture | Ran | `history remove ID`, `restore ID`. |
| Restore from trash | Ran | `history remove ID`, `restore ID`. |
| Preview retention | Ran | `keep --dry-run`. No retention policy enabled. |
| Flattened backup | Ran | `backup make FILE --captures --flattened` and `--originals` both named the linked ID and kept the other capture. `backup check FILE` read four files in each. `backup restore FILE --dry-run` also ran. |
| Inspect backup | Ran | `backup make FILE --captures --flattened`, `backup check FILE`, `backup restore FILE --dry-run`. |
| Preview restore | Ran | `backup make FILE --captures --flattened`, `backup check FILE`, `backup restore FILE --dry-run`. |
| Goal-based after-capture chooser | Pending | `capture region X Y W H --from FILE` returned a goal run with the setting on. `shot FILE --page workflows --do 'press goal-keep'` saved that capture. Send reached the loopback host and showed the after-send choices. Check chooser presentation and focus on the installed capture shortcut. |
| Animated thumbnails across all previews | Pending | `settings set library_animation true` and `shot --page Library` displayed the imported ten-frame GIF. The command does not accept `--prefer reduce-motion`. Check playback and Reduce Motion in the installed Library and previews. |
| Task display modes | Ran | `shot --do "press show-list"` switched six example pictures to rows. Both views rendered at 720 and 1120 points in both themes. |
| Preview placement | Ran | `toast show FILE --out PNG --hover --layout` placed the picture in each of the four corners at all three sizes. |
| Scrollbar width | Ran | `settings set library_scrollbar 9` showed the Scroll captures slider in the narrow list. Zero restores the default. |
| Toast monitor preference | Pending | `settings set toast_display main` and `toast show FILE` reported the main display ID. Check capture, pointer and explicit display placement with two displays connected. |

## Editor and keyboard actions

[Image editor](https://getsharex.com/docs/image-editor) · [Keybinds](https://getsharex.com/docs/keybinds) · [Image beautifier](https://getsharex.com/docs/image-beautifier)

| ShareX option or action | Status | Shatter command or limit |
| --- | --- | --- |
| Reset document | Ran | `edit ID reset` cleared the mark fixture in the development library. |
| Move | Ran | `edit latest move m2 20 10`, `edit latest set m2 --size 160`, `edit latest order m2 back`. |
| Change properties | Ran | `edit latest move m2 20 10`, `edit latest set m2 --size 160`, `edit latest order m2 back`. |
| Change stacking order | Ran | `edit latest move m2 20 10`, `edit latest set m2 --size 160`, `edit latest order m2 back`. |
| Step letter styles | Ran | `edit ID add step --x 80 --y 80 --n 4 --style roman` draws IV. File edits also displayed Z, AA, c, ix and 0. |
| Roman step numbering | Ran | `edit ID add step --x 80 --y 80 --n 4 --style roman` draws IV. File edits also displayed Z, AA, c, ix and 0. |
| Decimal zero | Ran | `edit ID add step --x 80 --y 80 --n 4 --style roman` draws IV. File edits also displayed Z, AA, c, ix and 0. |
| Text underline | Ran | `edit ID add text --x 170 --y 620 --text Detail --underline`. Callout rendered with `tail:false`, `radius:4` and no explicit width or height. |
| Callout tail toggle | Ran | `edit ID add text --x 170 --y 620 --text Detail --underline`. Callout rendered with `tail:false`, `radius:4` and no explicit width or height. |
| Bubble radius | Ran | `edit ID add text --x 170 --y 620 --text Detail --underline`. Callout rendered with `tail:false`, `radius:4` and no explicit width or height. |
| Automatic bubble bounds | Ran | `edit ID add text --x 170 --y 620 --text Detail --underline`. Callout rendered with `tail:false`, `radius:4` and no explicit width or height. |
| Magnifier border controls | Ran | `edit ID apply FILE` with a magnifier using `shape:"ellipse"`, `width:7` and `color:"#166653"`. See [mark fields](edit.md). |
| Elliptical magnifier | Ran | `edit ID apply FILE` with a magnifier using `shape:"ellipse"`, `width:7` and `color:"#166653"`. See [mark fields](edit.md). |
| Dash-dot strokes | Ran | `edit ID apply FILE` with a pen and `dash:[8,12,1,12]`. The array gives alternating stroke and gap lengths. |
| Undo | Ran | `edit latest undo`, `edit latest redo`. |
| Redo | Ran | `edit latest undo`, `edit latest redo`. |
| Crop | Ran | `edit latest apply examples/marks.json` then `export latest --out result.png` gave 1312 × 912. |
| Gradient | Ran | `edit latest apply examples/marks.json` then `export latest --out result.png` gave 1312 × 912. |
| Padding | Ran | `edit latest apply examples/marks.json` then `export latest --out result.png` gave 1312 × 912. |
| Corner rounding | Ran | `edit latest apply examples/marks.json` then `export latest --out result.png` gave 1312 × 912. |
| Shadow | Ran | `edit latest apply examples/marks.json` then `export latest --out result.png` gave 1312 × 912. |
| Clone rectangle | Ran | `clone FILE 25 25 50 50 95 95 --out clone.png` creates a separate file. |
| Redact matching words | Ran | `shot review.png --page Editor --theme THEME --pasteboard shatter-91-proof --do 'press tool-redact' --do 'press redact-private' --do 'wait Check 1 of 2' --do 'press review-next' --do 'wait Check 2 of 2' --do 'press redact-place' --do 'wait Check 1 of 1'` in both themes moved to the second outline, added one solid mark and left one place. `edit latest undo` took two marks back to one. |
| Pan | Ran | In the installed editor, zoom in, send `window key h`, then `window drag`. The capture viewport moved. A before-and-after comparison found 1,684,230 changed pixels. |
| Cursor zoom | Ran | A virtual Control-wheel over a marker enlarged it from 53 to 67 pixels. Its center stayed at the same pixel in the installed editor. |
| Fit | Ran | `window key cmd+0` restored Fit in the installed editor. |
| Tool selection | Ran | `window key b` followed by a virtual drag created one editable rectangle. `window press tool-crop` selected the crop tool. |
| Cancel | Ran | Escape with Pan selected kept the editor open and canceled the tool. A second Escape returned to Library. |
| Confirm crop | Ran | `window press tool-crop` and a virtual drag saved a 229.6 × 168.4 pixel crop. `window key cmd+z` removed it. |
| Clear selection | Ran | After `window press layer-m1`, the Remove action and mark options were visible. `window key escape` hid both while leaving the rectangle in Layers. |
| Smart padding | Ran | `edit latest pad` on a 300 × 200 graphic with 20/10/40/30 px margins gave 320 × 240 with 40 px on every side. |
| Auto-grow canvas | Ran | `settings set auto_grow_canvas true`, then `edit latest add triangle --x -45 --y -20 --w 120 --h 120 --width 6 --shadow false` added 48 px left and 23 above. Undo restored the canvas. |
| Draggable editor toolbar | Ran | In a 1120 × 760 editor, `shot --do 'drag 43 112 1064 366'` moved the grip from left to right. `settings get editor_edge` returned right. |
| Compact layout | Ran | `shot --do 'press arrange-tools' --do 'press editor_compact' --do 'press dock-top'` put 24-point tools in one row. |
| Reset toolbar | Ran | `press arrange-tools` then `press reset-tools` restored the left rail, full size and default Shapes group. |
| Custom grouping | Ran | `press up-2` then `press join-1` in Arrange tools put Select and Arrow on the same button. `settings get editor_groups` returned a first group of `["select","arrow"]`. |
| Secondary tool keys | Ran | `press key-arrow-1` then `key 9` in Shortcuts saved A and 9. `shot --page editor --do 'key 9' --tree` showed Arrow. |
| Right-click deletion preference | Ran | `settings set editor_right_delete true` enabled one-click removal. With false, right-click opened a mark menu. |
| Auto-fit window preference | Ran | `settings set editor_auto_fit true` then `shot --page editor --size 1120x760 --scale 1 --tree` fit the 1200 × 800 dashboard in 1536 × 946. Fit window gave the same size. |
| Freehand arrowhead | Ran | `edit ID add pen --points '[[50,60],[130,30],[220,90]]' --heads end --radius 2`. Start and both also rendered. |
| Arrow corner rounding | Ran | `edit ID add arrow --x 870 --y 160 --x2 900 --y2 335 --heads both --radius 9 --width 12`. |
| Editable clone stamp | Ran | `edit ID add magnify --x 60 --y 250 --w 220 --h 90 --to '{"x":695,"y":185}' --zoom 1 --shadow false`. The source and copied patch had zero differing pixels on the dashboard. |
| Legacy annotation accelerators | Ran | On two arrows, `key end`, `key pageup`, `key pagedown` and `key home` moved m2 to back, front, back and front in successive editor shots. |
| Context menu parity | Ran | `shot --page editor --do 'click 561 244 right' --do 'press menu-duplicate'` copied a bent arrow. A blank area offered picture actions. |
| Flatten into source | Out of scope | Marks stay beside the original; Shatter never writes an edit into source pixels. |
| Rectangle | Ran | `edit latest apply examples/marks.json` → `m8` (x, y, w, h, width, radius). |
| Ellipse | Ran | `edit latest apply examples/marks.json` → `m9` (x, y, w, h, width). |
| Line | Ran | `tools/probe render` on a 3 px horizontal line at y=960.3 gave three solid rows after snapping, without a fringe. |
| Arrow | Ran | `edit ID apply FILE` and `export ID --out NEW.png` drew short, bent and long arrows on eight pictures, 480 × 320 through 5120 × 2880. |
| Pen | Ran | `edit ID apply FILE` followed by `export ID --out NEW.png` smoothed 320 slow samples along a wave on eight pictures. |
| Highlighter | Ran | `tools/probe render` on two crossing strokes gave identical RGB (252, 244, 170) across each stroke and their intersection. |
| Text | Ran | `edit ID apply FILE` and `export ID --out NEW.png` put English and Arabic labels on contrasting plates. Default sizes were 14, 27, 53 and 96 px. |
| Speech bubble | Ran | `tools/probe render` drew twelve semitransparent callouts with tips at 30° intervals, including fully rounded sides. |
| Numbered step | Ran | `edit ID apply FILE` and `export ID --out NEW.png` centered 1, 17 and 128 at 24, 44, 88 and 158 px diameters. |
| Opaque cover | Ran | `render ID --edit FILE --out NEW.png` and `text NEW.png --accurate` read 0 of 20 words through solid Redact. |
| Pixelation | Ran | `render ID --edit FILE --out NEW.png` and `text NEW.png --accurate` read 0 of 20 words at default and 9 at size 8. [Sizes](edit.md#what-survived-blur-and-pixelate). |
| Blur | Ran | `render ID --edit FILE --out NEW.png` and `text NEW.png --accurate` read 0 of 20 words at the new default, down from 10. [Sizes](edit.md#what-survived-blur-and-pixelate). |
| Spotlight | Ran | `edit ID apply FILE` and `export ID --out NEW.png` showed a soft edge across four pixels at 1200 × 800. |
| Magnifier | Ran | `edit ID apply FILE` and `export ID --out NEW.png` showed rounded default lenses and soft shadows on eight backgrounds. |
| Smart erase | Ran | `edit latest apply examples/marks.json` → `m1` (x, y, w, h). |
| Image stamp | Ran | `edit latest apply examples/marks.json` → `m16` (x, y, w, h, path, shadow). |
| Cursor | Ran | `edit latest apply examples/marks.json` → `m17` (x, y, size). |
| Emoji | Ran | `edit latest add emoji --x 260 --y 180 --text 🌲 --size 200`. |
| Cut out | Ran | `edit latest add cut --y 270 --h 20 --edge straight`. Torn and waved boundaries are listed in [edit](edit.md). |

## Image effects and watermarks

[Image effects](https://getsharex.com/docs/image-effects) · [Image effects](https://getsharex.com/image-effects) · [Image watermark](https://getsharex.com/docs/image-watermark)

| ShareX option or action | Status | Shatter command or limit |
| --- | --- | --- |
| List kinds and parameters | Ran | `effects list`, then `effects sheet FILE --out effects.png` drew 46 samples. |
| Render catalog | Ran | `effects list`, then `effects sheet FILE --out effects.png` drew 46 samples. |
| Save ordered preset | Ran | `effects preset save FrameDemo --effects '[{"kind":"border","size":3,"color":"#006699"},{"kind":"invert","enabled":false}]'`, then save Another with `--preset FrameDemo` and run `effects preset list`. |
| Disable an effect | Ran | `effects preset save FrameDemo --effects '[{"kind":"border","size":3,"color":"#006699"},{"kind":"invert","enabled":false}]'`, then save Another with `--preset FrameDemo` and run `effects preset list`. |
| Clone preset | Ran | `effects preset save FrameDemo --effects '[{"kind":"border","size":3,"color":"#006699"},{"kind":"invert","enabled":false}]'`, then save Another with `--preset FrameDemo` and run `effects preset list`. |
| List presets | Ran | `effects preset save FrameDemo --effects '[{"kind":"border","size":3,"color":"#006699"},{"kind":"invert","enabled":false}]'`, then save Another with `--preset FrameDemo` and run `effects preset list`. |
| Preview | Ran | `effects preview FILE --preset FrameDemo --out preview.png` and `effects apply FILE --preset FrameDemo --out applied.png` both produced 1206 × 806. |
| Apply | Ran | `effects preview FILE --preset FrameDemo --out preview.png` and `effects apply FILE --preset FrameDemo --out applied.png` both produced 1206 × 806. |
| Import SXIE | Out of scope | ShareX's private package format is undocumented and its files and artwork stay unopened. |
| Package SXIE with images | Out of scope | ShareX's private package format is undocumented and its files and artwork stay unopened. |
| Random preset | Ran | `effects preset random 39 --favorites` selected Studio colors. `effects apply FILE --random 39` rendered a 1200 × 800 PNG. |
| Region-only toggle | Ran | `effects apply FILE` with `region:[0,0,60,80]` changed the selected rectangle. Both areas outside it matched the original pixel for pixel. |
| Preset sort order | Ran | `effects preset list --sort favorite` put Studio colors first after it was favorited and renamed. |
| Search ranking | Ran | `effects preset list --query "studio colrs"` ranked Studio colors above Studio contrast. |
| Individual custom effect names | Ran | `effects preset save NAME` kept the label Cube detail on the lookup table through export and import. |
| Watermark anchor grid | Ran | `effects apply FILE --effects '[{"kind":"watermark-image","path":"LOGO","scale":0.2,"margin":10,"degrees":90,"position":"top-left"}]' --out OUT.png` placed a 42 × 84 logo at 10,10. Verified all nine positions. |
| Watermark rotation | Ran | `effects apply FILE --effects '[{"kind":"watermark-image","path":"LOGO","scale":0.2,"margin":10,"degrees":90,"position":"top-left"}]' --out OUT.png` placed a 42 × 84 logo at 10,10. Verified all nine positions. |
| Watermark scale | Ran | `effects apply FILE --effects '[{"kind":"watermark-image","path":"LOGO","scale":0.2,"margin":10,"degrees":90,"position":"top-left"}]' --out OUT.png` placed a 42 × 84 logo at 10,10. Verified all nine positions. |
| Watermark margin | Ran | `effects apply FILE --effects '[{"kind":"watermark-image","path":"LOGO","scale":0.2,"margin":10,"degrees":90,"position":"top-left"}]' --out OUT.png` placed a 42 × 84 logo at 10,10. Verified all nine positions. |
| Watermark text opacity | Ran | `effects preview FILE --effects '[{"kind":"watermark-text","text":"Draft","size":48,"position":"center","degrees":-30,"opacity":0.6,"color":"#133A81"}]' --out OUT.png` matched apply. Opacity zero left the pixels unchanged. |
| Watermark preview | Ran | `effects preview FILE --effects '[{"kind":"watermark-text","text":"Draft","size":48,"position":"center","degrees":-30,"opacity":0.6,"color":"#133A81"}]' --out OUT.png` matched apply. Opacity zero left the pixels unchanged. |
| Batch watermark filename substitution | Ran | `effects batch FILE FILE2 latest --folder DIR --preset DemoMark --dry-run` listed three paths. Removing the dry flag wrote three pictures. The edited capture matched its individual output. |
| Batch output folder | Ran | `effects batch FILE FILE2 latest --folder DIR --preset DemoMark --dry-run` listed three paths. Removing the dry flag wrote three pictures. The edited capture matched its individual output. |
| Batch PNG | Ran | `effects batch FILE FILE2 latest --folder DIR --preset DemoMark --dry-run` listed three paths. Removing the dry flag wrote three pictures. The edited capture matched its individual output. |
| Preview batch names | Ran | `effects batch FILE FILE2 latest --folder DIR --preset DemoMark --dry-run` listed three paths. Removing the dry flag wrote three pictures. The edited capture matched its individual output. |
| Numbered batch names | Ran | `effects batch A B --folder DIR --preset DemoMark --format jpeg --quality 88 --fill '#AABBCC' --pattern '$index-$filename'`. Repeated inputs also worked with numbered WebP. Duplicate names without a number returned conflict and no output folder. |
| JPEG quality and matte | Ran | `effects batch A B --folder DIR --preset DemoMark --format jpeg --quality 88 --fill '#AABBCC' --pattern '$index-$filename'`. Repeated inputs also worked with numbered WebP. Duplicate names without a number returned conflict and no output folder. |
| WebP batch | Ran | `effects batch A B --folder DIR --preset DemoMark --format jpeg --quality 88 --fill '#AABBCC' --pattern '$index-$filename'`. Repeated inputs also worked with numbered WebP. Duplicate names without a number returned conflict and no output folder. |
| Background | Ran | Sample in `effects sheet FILE --out effects.png`. Settings from `effects list` include color. |
| Background image | Ran | Sample in `effects sheet FILE --out effects.png`. Settings from `effects list` include opacity, path. |
| Border | Ran | Sample in `effects sheet FILE --out effects.png`. Settings from `effects list` include color, size. |
| Checkerboard | Ran | Sample in `effects sheet FILE --out effects.png`. Settings from `effects list` include color, opacity, other, size. |
| Particles | Ran | Sample in `effects sheet FILE --out effects.png`. Settings from `effects list` include color, count, seed, size. |
| Watermark text | Ran | Sample in `effects sheet FILE --out effects.png`. Settings from `effects list` include margin, position, color, size, text, degrees, opacity. |
| Watermark image | Ran | Sample in `effects sheet FILE --out effects.png`. Settings from `effects list` include margin, position, degrees, path, opacity, scale. |
| Auto crop | Ran | Sample in `effects sheet FILE --out effects.png`. Settings from `effects list` include tolerance, transparent. |
| Canvas | Ran | Sample in `effects sheet FILE --out effects.png`. Settings from `effects list` include color, height, pad, width. |
| Crop | Ran | Sample in `effects sheet FILE --out effects.png`. Settings from `effects list` include height, width, x, y. |
| Flip | Ran | Sample in `effects sheet FILE --out effects.png`. Settings from `effects list` include horizontal, vertical. |
| Force proportions | Ran | Sample in `effects sheet FILE --out effects.png`. Settings from `effects list` include color, height, width. |
| Resize | Ran | Sample in `effects sheet FILE --out effects.png`. Settings from `effects list` include height, width. |
| Rotate | Ran | Sample in `effects sheet FILE --out effects.png`. Settings from `effects list` include degrees. |
| Rounded corners | Ran | Sample in `effects sheet FILE --out effects.png`. Settings from `effects list` include radius. |
| Scale | Ran | Sample in `effects sheet FILE --out effects.png`. Settings from `effects list` include x, y. |
| Skew | Ran | Sample in `effects sheet FILE --out effects.png`. Settings from `effects list` include x, y. |
| Opacity | Ran | Sample in `effects sheet FILE --out effects.png`. Settings from `effects list` include amount. |
| Brightness | Ran | Sample in `effects sheet FILE --out effects.png`. Settings from `effects list` include amount. |
| Contrast | Ran | Sample in `effects sheet FILE --out effects.png`. Settings from `effects list` include amount. |
| Gamma | Ran | Sample in `effects sheet FILE --out effects.png`. Settings from `effects list` include amount. |
| Hue | Ran | Sample in `effects sheet FILE --out effects.png`. Settings from `effects list` include degrees. |
| Saturation | Ran | Sample in `effects sheet FILE --out effects.png`. Settings from `effects list` include amount. |
| Grayscale | Ran | Sample in `effects sheet FILE --out effects.png`. Enable or disable. |
| Sepia | Ran | Sample in `effects sheet FILE --out effects.png`. Settings from `effects list` include amount. |
| Invert | Ran | Sample in `effects sheet FILE --out effects.png`. Enable or disable. |
| Replace color | Ran | Sample in `effects sheet FILE --out effects.png`. Settings from `effects list` include source-color, target-color, tolerance. |
| Blur | Ran | Sample in `effects sheet FILE --out effects.png`. Settings from `effects list` include radius. |
| Color depth | Ran | Sample in `effects sheet FILE --out effects.png`. Settings from `effects list` include levels. |
| Edge detection | Ran | Sample in `effects sheet FILE --out effects.png`. Settings from `effects list` include intensity. |
| Emboss | Ran | Sample in `effects sheet FILE --out effects.png`. Settings from `effects list` include amount. |
| Glow | Ran | Sample in `effects sheet FILE --out effects.png`. Settings from `effects list` include color, radius. |
| Outline | Ran | Sample in `effects sheet FILE --out effects.png`. Settings from `effects list` include color, size. |
| Pixelate | Ran | Sample in `effects sheet FILE --out effects.png`. Settings from `effects list` include size. |
| Reflection | Ran | Sample in `effects sheet FILE --out effects.png`. Settings from `effects list` include fraction, gap, opacity. |
| Rgb split | Ran | Sample in `effects sheet FILE --out effects.png`. Settings from `effects list` include offset. |
| Shadow | Ran | Sample in `effects sheet FILE --out effects.png`. Settings from `effects list` include color, radius, x, y. |
| Sharpen | Ran | Sample in `effects sheet FILE --out effects.png`. Settings from `effects list` include amount. |
| Smooth | Ran | Sample in `effects sheet FILE --out effects.png`. Settings from `effects list` include noise, sharpness. |
| Torn edge | Ran | Sample in `effects sheet FILE --out effects.png`. Settings from `effects list` include depth, seed, spacing. |
| Wave edge | Ran | Sample in `effects sheet FILE --out effects.png`. Settings from `effects list` include depth, spacing. |

## Photo and pixel editors

[Photo editor](https://getsharex.com/docs/photo-editor) · [Changelog#v22.5.0](https://getsharex.com/changelog#v22.5.0)

| ShareX option or action | Status | Shatter command or limit |
| --- | --- | --- |
| Blank layered document | Out of scope | Shatter is a capture app. |
| Document tabs | Out of scope | Shatter is a capture app. |
| Recent list | Out of scope | Shatter is a capture app. |
| Artboards | Out of scope | Shatter is a capture app. |
| Frames | Out of scope | Shatter is a capture app. |
| Guides | Out of scope | Shatter is a capture app. |
| Two-column tool palette | Out of scope | Shatter is a capture app. |
| Custom tool placement | Out of scope | Shatter is a capture app. |
| SXPE projects | Out of scope | Shatter is a capture app. |
| Row or column marquee | Out of scope | Shatter is a capture app. |
| Lasso | Out of scope | Shatter is a capture app. |
| Polygonal lasso | Out of scope | Shatter is a capture app. |
| Magnetic lasso | Out of scope | Shatter is a capture app. |
| Quick selection | Out of scope | Shatter is a capture app. |
| Magic wand | Out of scope | Shatter is a capture app. |
| Selection brush | Out of scope | Shatter is a capture app. |
| Select by color | Out of scope | Shatter is a capture app. |
| Edge refinement | Out of scope | Shatter is a capture app. |
| Selection transforms | Out of scope | Shatter is a capture app. |
| Grow and similar | Out of scope | Shatter is a capture app. |
| Feathering | Out of scope | Shatter is a capture app. |
| Quick mask | Out of scope | Shatter is a capture app. |
| Saved selection paths | Out of scope | Shatter is a capture app. |
| Perspective crop | Ran | `edit latest crop '{"points":[[80,30],[400,30],[460,310],[20,310]]}'` straightened a 480 × 340 trapezoid to 440 × 394. Crossed corners returned usage. |
| Slices | Out of scope | Slice editing is outside Shatter's capture and annotation work. |
| Slice export | Out of scope | Slice editing is outside Shatter's capture and annotation work. |
| Layers to files | Out of scope | Shatter is a capture app. |
| Editable layer groups | Out of scope | Shatter is a capture app. |
| Fill layers | Out of scope | Shatter is a capture app. |
| Adjustment layers | Out of scope | Shatter is a capture app. |
| Layer masks | Out of scope | Shatter is a capture app. |
| Clipping masks | Out of scope | Shatter is a capture app. |
| Smart objects | Out of scope | Shatter is a capture app. |
| Smart filters | Out of scope | Shatter is a capture app. |
| Layer styles | Out of scope | Shatter is a capture app. |
| Link and merge | Out of scope | Shatter is a capture app. |
| Align layers | Out of scope | Shatter is a capture app. |
| Spot healing | Out of scope | Shatter is a capture app. |
| Healing brush | Out of scope | Shatter is a capture app. |
| Patch | Out of scope | Shatter is a capture app. |
| Content-aware move and fill | Out of scope | Shatter is a capture app. |
| Red-eye repair | Out of scope | Shatter is a capture app. |
| Pattern stamp | Out of scope | Shatter is a capture app. |
| History brushes | Out of scope | Shatter is a capture app. |
| Paint bucket | Out of scope | Shatter is a capture app. |
| Pencil | Out of scope | Shatter is a capture app. |
| Mixer brush | Out of scope | Shatter is a capture app. |
| Adjustment brush | Out of scope | Shatter is a capture app. |
| Background eraser | Out of scope | Shatter is a capture app. |
| Magic eraser | Out of scope | Shatter is a capture app. |
| Smudge | Out of scope | Shatter is a capture app. |
| Dodge | Out of scope | Shatter is a capture app. |
| Burn | Out of scope | Shatter is a capture app. |
| Sponge | Out of scope | Shatter is a capture app. |
| Bézier handles | Out of scope | Shatter is a capture app. |
| Curvature pen | Out of scope | Shatter is a capture app. |
| Path selection | Out of scope | Shatter is a capture app. |
| Vertical text | Ran | `edit latest apply MARKS.json` on the [#38 sample](https://github.com/wlkr-si/shatter/issues/38) → m4 stacked seven upright letters. |
| Type masks | Out of scope | Shatter is a capture app. |
| Triangle | Ran | `edit latest apply MARKS.json` on the [#38 sample](https://github.com/wlkr-si/shatter/issues/38) → m5 drew an outlined, filled triangle. |
| Custom shapes | Ran | `edit latest apply MARKS.json` on the [#38 sample](https://github.com/wlkr-si/shatter/issues/38) → m6–m8 drew a six-sided polygon, star and closed freeform path. |
| Rotate view | Ran | `shot --page editor --do 'key shift+r' --do 'press layer-m1'` turned the dashboard and handles clockwise. `edit latest show` stayed at revision 4 with the same coordinates. |
| Levels | Ran | `effects apply FILE --effects '[{"kind":"levels","black-point":0.25,"white-point":0.75,"gamma":2}]' --out OUT.png`. The offscreen editor added Levels and exposed all three values. |
| Curves | Ran | `effects sheet examples/dashboard.png --out adjustments.png` rendered a labeled sample on the 1284 × 2730 sheet. |
| Exposure | Ran | `effects sheet examples/dashboard.png --out adjustments.png` rendered a labeled sample on the 1284 × 2730 sheet. |
| Vibrance | Ran | `effects sheet examples/dashboard.png --out adjustments.png` rendered a labeled sample on the 1284 × 2730 sheet. |
| Color balance | Ran | `effects apply FILE --effects '[{"kind":"color-balance","green":0.2}]' --out OUT.png`. A neutral pixel went from RGB 128,128,128 to 128,179,128. The capture edit matched the file output. |
| Photo filters | Ran | `effects sheet examples/dashboard.png --out adjustments.png` rendered a labeled sample on the 1284 × 2730 sheet. |
| Channel mixer | Ran | `effects sheet examples/dashboard.png --out adjustments.png` rendered a labeled sample on the 1284 × 2730 sheet. |
| Lookup tables | Ran | `effects apply FILE --preset Swap --out OUT.png` matched the direct 3D .cube render byte for byte at 1200 × 800. |
| Threshold | Ran | `effects sheet examples/dashboard.png --out adjustments.png` rendered a labeled sample on the 1284 × 2730 sheet. |
| Gradient map | Ran | `effects sheet examples/dashboard.png --out adjustments.png` rendered a labeled sample on the 1284 × 2730 sheet. |
| Selective color | Ran | `effects apply FILE --effects '[{"kind":"selective-color","source-color":"#BB5533","tolerance":0.25,"green":0.2}]' --out OUT.png`. Shifted the chosen patch and kept the blue and neutral patches. |
| Shadows and highlights | Ran | `effects sheet examples/dashboard.png --out adjustments.png` rendered a labeled sample on the 1284 × 2730 sheet. |
| HDR toning | Ran | `effects sheet examples/dashboard.png --out adjustments.png` rendered a labeled sample on the 1284 × 2730 sheet. |
| Match color | Ran | `effects sheet examples/dashboard.png --out adjustments.png` rendered a labeled sample on the 1284 × 2730 sheet. |
| Equalize | Ran | `effects sheet examples/dashboard.png --out adjustments.png` rendered a labeled sample on the 1284 × 2730 sheet. |
| Auto tone | Ran | `effects sheet examples/dashboard.png --out adjustments.png` rendered a labeled sample on the 1284 × 2730 sheet. |
| Auto contrast | Ran | `effects apply FILE --effects '[{"kind":"auto-contrast"}]' --out OUT.png`. Stretched a gray ramp from 64–192 to 0–255 with alpha preserved. |
| Auto color | Ran | `effects sheet examples/dashboard.png --out adjustments.png` rendered a labeled sample on the 1284 × 2730 sheet. |
| Sprite timeline | Out of scope | Shatter handles sprite sheets as flattened pictures, not animation projects. |
| Tilemaps | Out of scope | Shatter handles sprite sheets as flattened pictures, not tilemap projects. |
| Sprite slices | Out of scope | Shatter handles sprite sheets as flattened pictures, not slice projects. |
| Layered pixel painting | Out of scope | Shatter is a capture app. |
| Sprite sheet import and export | Ran | `sprite make FRAMES --folder SHEET --columns 2` wrote a 74 × 52 PNG and JSON map. `sprite split SHEET MAP --folder FRAMES` recovered all three frames with identical decoded RGBA hashes and refused a map with traversal. |

## Prepare, convert and compare pictures

[Background remover](https://getsharex.com/docs/background-remover) · [Icon converter](https://getsharex.com/docs/icon-converter) · [Image combiner](https://getsharex.com/docs/image-combiner) · [Image comparer](https://getsharex.com/docs/image-comparer) · [Image converter](https://getsharex.com/docs/image-converter) · [Image resizer](https://getsharex.com/docs/image-resizer) · [Image splitter](https://getsharex.com/docs/image-splitter) · [Image thumbnailer](https://getsharex.com/docs/image-thumbnailer) · [Image viewer](https://getsharex.com/docs/image-viewer)

| ShareX option or action | Status | Shatter command or limit |
| --- | --- | --- |
| Local foreground extraction | Ran | `cutout FILE --out subject.png` found one subject on the edited fixture. A plain receipt returned `not-found`. |
| Transparent PNG | Ran | `cutout FILE --out subject.png` found one subject on the edited fixture. A plain receipt returned `not-found`. |
| ONNX model selection | Out of scope | Shatter uses macOS Vision and does not manage third-party background-removal models. |
| Force CPU | Out of scope | Shatter uses macOS Vision and does not choose its compute device. |
| Force GPU | Out of scope | Shatter uses macOS Vision and does not choose its compute device. |
| Model refresh | Out of scope | Shatter uses macOS Vision and does not manage third-party background-removal models. |
| Live foreground slider | Ran | On a generated ball, `shot --do "press details-ID" --do "press compare-cutout" --do "wait Close comparison" --do "drag 560 420 685 420"` moved the divider to x 685 over the original and its Vision cutout. |
| DirectML | Windows | A Windows acceleration API. |
| ICO export | Ran | `icon FILE --out icon.ico`. |
| Pick ICO resolutions | Ran | `icon FILE --sizes 1,24,48,73,256 --out icon.ico` wrote five PNG frames with exactly those dimensions. The Workflows form exposes Sizes. |
| 8-bit palette ICO | Ran | `icon FILE --out FILE.ico --depth 8 --sizes 16,48,256` produced three 8-bit DIB frames checked by Python. |
| Order inputs | Ran | `combine A B C --direction horizontal --gap 12 --wrap 2 --align bottom --fill '#C1DCFF' --out rows.png` produced 512 × 372. |
| Pixel spacing | Ran | `combine A B C --direction horizontal --gap 12 --wrap 2 --align bottom --fill '#C1DCFF' --out rows.png` produced 512 × 372. |
| Wrap into rows | Ran | `combine A B C --direction horizontal --gap 12 --wrap 2 --align bottom --fill '#C1DCFF' --out rows.png` produced 512 × 372. |
| Bottom alignment | Ran | `combine A B C --direction horizontal --gap 12 --wrap 2 --align bottom --fill '#C1DCFF' --out rows.png` produced 512 × 372. |
| Solid background | Ran | `combine A B C --direction horizontal --gap 12 --wrap 2 --align bottom --fill '#C1DCFF' --out rows.png` produced 512 × 372. |
| Wrap into columns | Ran | `image.combine` with `paths:[A,B,C]`, `wrap:2`, `align:"center"` and `out` produced 540 × 334. |
| Center alignment | Ran | `image.combine` with `paths:[A,B,C]`, `wrap:2`, `align:"center"` and `out` produced 540 × 334. |
| Transparent gaps | Ran | `image.combine` with `paths:[A,B,C]`, `wrap:2`, `align:"center"` and `out` produced 540 × 334. |
| Vertical stack | Ran | `combine A B --align right --out stack.png` placed two images in the default vertical direction. |
| Right alignment | Ran | `combine A B --align right --out stack.png` placed two images in the default vertical direction. |
| Horizontal strip | Ran | `combine A B --direction horizontal --align top --out strip.png` placed two images side by side. |
| Top alignment | Ran | `combine A B --direction horizontal --align top --out strip.png` placed two images side by side. |
| Preview combined size | Ran | Add `--dry-run`. Checked width and height against the actual file. |
| Matching pixels | Ran | `compare A B --view mask --out mask.png` reported 957731 matching and 2269 changed out of 960000. Shatter counts the union of image pixels. |
| Different pixels | Ran | `compare A B --view mask --out mask.png` reported 957731 matching and 2269 changed out of 960000. Shatter counts the union of image pixels. |
| Similarity | Ran | `compare A B --view mask --out mask.png` reported 957731 matching and 2269 changed out of 960000. Shatter counts the union of image pixels. |
| Exact black and white difference | Ran | `compare A B --view mask --out mask.png` reported 957731 matching and 2269 changed out of 960000. Shatter counts the union of image pixels. |
| Reveal position | Ran | `compare A B --view reveal --divider 35 --out reveal.png`. Values are percentages. The direct request also ran at the default midpoint. |
| Side by side | Ran | `compare A B --view side --out side.png` joined two pictures. In the Library, `shot --do "press compare" --do "press compare-changes" --do "wait Export…" --do "key right"` framed a 34 px move in both pictures. Left from the first change wrapped to the fourth. |
| Overlay | Ran | `compare A B --view side --out side.png`, repeat with `overlay` or `changes`. |
| Highlight differences | Ran | `compare A B --explain --out total.png` framed the changed total and reported 553 different pixels. [Sixty pairs](../wiki/compare.md) also covered movement, scale and smoothing. |
| Live draggable comparison divider | Ran | `shot --size 720x540 --do "press compare" --do "drag 360 320 470 320"` on two selected pictures moved the split to 66%. |
| PNG | Ran | `image convert FILE --out clean.png`, `--out converted.jpg --quality 80`, or `--out converted.webp --lossless`. |
| JPEG quality | Ran | `image convert FILE --out clean.png`, `--out converted.jpg --quality 80`, or `--out converted.webp --lossless`. |
| Lossless WebP | Ran | `image convert FILE --out clean.png`, `--out converted.jpg --quality 80`, or `--out converted.webp --lossless`. |
| Batch fit | Ran | `resize A B --width 220 --height 220 --mode fit --fill '#C1DCFF' --folder DIR`. Omit fill to keep transparency. |
| Exact canvas | Ran | `resize A B --width 220 --height 220 --mode fit --fill '#C1DCFF' --folder DIR`. Omit fill to keep transparency. |
| Transparent or colored padding | Ran | `resize A B --width 220 --height 220 --mode fit --fill '#C1DCFF' --folder DIR`. Omit fill to keep transparency. |
| Fill and center crop | Ran | `resize FILE --width 220 --height 220 --mode fill --format jpeg --quality 85 --folder DIR`. |
| Fixed JPEG thumbnail | Ran | `resize FILE --width 220 --height 220 --mode fill --format jpeg --quality 85 --folder DIR`. |
| Thumbnail quality | Ran | `resize FILE --width 220 --height 220 --mode fill --format jpeg --quality 85 --folder DIR`. |
| Stretch | Ran | `image.resize` with `paths:[FILE]`, `mode:"stretch"`, `width:220`, `height:220`, `format:"webp"` and a new folder. |
| Batch WebP encoder | Ran | `image.resize` with `paths:[FILE]`, `mode:"stretch"`, `width:220`, `height:220`, `format:"webp"` and a new folder. |
| Shrink without enlarging | Ran | `resize FILE --max 250 --folder DIR` produced 250 × 167. |
| Source-name output pattern | Ran | `resize FILE latest --folder DIR --pattern '$index-$filename' --format jpeg` gave the previewed names with a neutral ID for the capture. Duplicate names were refused. |
| Live batch preview | Ran | `effects batch A B --folder DIR --preset NAME --preview FIRST.png` created only the preview. It matched the first output of the completed batch byte for byte. |
| Auto-select first output in Finder | Pending | `effects batch A B --folder DIR` reported its first path. Finder selection with `--reveal --front` needs the installed app. |
| Tile rows | Ran | `split FILE --columns 3 --rows 2 --folder DIR` split a 257 × 257 image into six PNG files. |
| Tile columns | Ran | `split FILE --columns 3 --rows 2 --folder DIR` split a 257 × 257 image into six PNG files. |
| Reading order | Ran | `split FILE --columns 3 --rows 2 --folder DIR` split a 257 × 257 image into six PNG files. |
| Odd-size grid | Ran | `split FILE --columns 3 --rows 2 --folder DIR` split a 257 × 257 image into six PNG files. |
| Full-screen folder viewer | Pending | `shot` opened dashboard.png fitted to the viewer and exposed Toggle full screen. Check entry and exit in a live window. |
| Adjacent file browsing | Ran | `view FILE --next` and `--previous` followed filename order and skipped links, hidden files and non-pictures. The offscreen Library viewer moved both ways with arrows. |
| Scroll to change picture | Ran | `shot` on examples/code.png with `--do "scroll 150"` advanced to dashboard.png. |
| Reset zoom on image change | Ran | `shot --do "press zoom-in" --do "scroll 150"` reset to 100% by default and kept 125% with `viewer_keep_zoom`. |

## Read, search and translate

[Ocr](https://getsharex.com/docs/ocr) · [Analyze image](https://getsharex.com/docs/analyze-image) · [Qr code](https://getsharex.com/docs/qr-code)

| ShareX option or action | Status | Shatter command or limit |
| --- | --- | --- |
| Read a file | Ran | `text examples/receipt.png --accurate --on-pattern email` returned matching boxes. |
| Accurate recognition | Ran | `text examples/receipt.png --accurate --on-pattern email` returned matching boxes. |
| Match sensitive patterns | Ran | `prepare batch FILE --redact private --folder NEW --json` at `c23e299` fully covered 133/200 new invented values and outlined all exposed ink on 64 of the remaining 67. Three went unwarned and 24/150 clean pictures raised warnings. Check the whole export. See [private words](../wiki/private-words.md). |
| Language list | Ran | `text languages` reports the available Vision recognizers. |
| Single line | Ran | `text FILE --accurate --plain --single-line` or `--paragraphs`. Both returned 16 observations on the sample. Paragraph spacing is an estimate. |
| Separate paragraphs | Ran | `text FILE --accurate --plain --single-line` or `--paragraphs`. Both returned 16 observations on the sample. Paragraph spacing is an estimate. |
| Compact text without boxes | Ran | `text FILE --accurate --plain --single-line` or `--paragraphs`. Both returned 16 observations on the sample. Paragraph spacing is an estimate. |
| Locate text | Ran | `look examples/receipt.png --find Total` returned a 77 × 33 box. `history search Total` returned one hit. |
| Searchable capture history | Ran | `look examples/receipt.png --find Total` returned a 77 × 33 box. `history search Total` returned one hit. |
| Explicit languages | Ran | `text FILE --languages en-US --accurate --plain` on the receipt. |
| Background indexing switch | Ran | `settings set index_text false` then `settings set index_text true` both reported a change. |
| Silent OCR shortcut | Ran | `keys press text FILE`, a virtual area drag and `overlay key return` returned 19 text rows in an offscreen session. The system shortcut and general pasteboard stayed untouched. |
| Adjacent text file | Ran | `text FILE --accurate --plain --single-line --out receipt.txt` saved 184 bytes matching the returned text. After covering an email in a library item, `text ID --out visible.txt` omitted it. Supply a fresh path explicitly. |
| Interactive correction | Ran | `text correct ID 1 'Juniper Ledger'` and `shot --do 'press words-edit-1'` saved corrected lines. `text correct ID 1 --restore` brought back the recognized line. `history search 'Offscreen Orchard'` found the window correction. Adding a solid Redact removed the hit, and copying with the old reading token refused with `conflict`. |
| Click OCR regions to copy | Ran | `shot --do 'click 215 250'` copied one line. `shot --do 'drag 215 250 245 340'` copied three touched lines. `clipboard read --pasteboard shatter-words-offscreen` returned the words. |
| OCR scale preference | Ran | `settings set text_scale 150` and `text examples/receipt.png --scale 100` produced different Vision boxes in the same 1200 × 800 picture coordinates. `--scale 49` returned `usage`. |
| Default OCR language | Ran | `settings get text_language` returned `en-US`. `text examples/receipt.png` read the receipt using that setting with no language flag. |
| Auto-copy switch | Ran | `settings set text_auto_copy true`, then opening Words with `shot`, copied the reading to the named offscreen pasteboard. |
| Custom search and translation URL templates | Ran | `text link search 'café & tea / 1'` and `text link translate 'café & tea / 1'` returned the full configured addresses with an encoded query. `shot --do 'press words-search'` displayed the complete search address before Open. |
| Close after search | Pending | `text link search TEXT` reported `close_after_open:true` with the setting on. Confirm the Words view closes after a successful browser handoff in the installed app. |
| Install OCR Windows language packs | Windows | Microsoft language feature packages are specific to Windows. |
| OpenAI image analysis | Access | Requires a provider and approval to send images. API usage may cost money. Local OCR does not answer image questions. |
| Gemini image analysis | Access | Requires a provider and approval to send images. API usage may cost money. Local OCR does not answer image questions. |
| OpenRouter image analysis | Access | Requires a provider and approval to send images. API usage may cost money. Local OCR does not answer image questions. |
| Custom compatibility endpoint | Access | Requires a provider and approval to send images. API usage may cost money. Local OCR does not answer image questions. |
| Model listing and connection check | Access | Requires a provider and approval to send images. API usage may cost money. Local OCR does not answer image questions. |
| Generate QR | Ran | `codes make Shatter --size 257 --out qr.png`, `codes read qr.png`. Also decoded a 513-pixel code. |
| Exact QR dimensions | Ran | `codes make Shatter --size 257 --out qr.png`, `codes read qr.png`. Also decoded a 513-pixel code. |
| Read a QR file | Ran | `codes make Shatter --size 257 --out qr.png`, `codes read qr.png`. Also decoded a 513-pixel code. |
| Generate Aztec | Ran | `codes make Example --kind aztec --out FILE.png`, or use `pdf417` or `code128`. Read back Code 128 at scale 3. |
| Generate PDF417 | Ran | `codes make Example --kind aztec --out FILE.png`, or use `pdf417` or `code128`. Read back Code 128 at scale 3. |
| Code 128 round trip | Ran | `codes make Example --kind aztec --out FILE.png`, or use `pdf417` or `code128`. Read back Code 128 at scale 3. |
| Scan desktop | Pending | A full-display capture returned the expected dimensions. Other windows covered the fixture, so it supplied no known desktop QR to verify. |
| Scan selected region | Pending | `capture region ... --from FILE` cropped a live capture of the fixture window to 640 × 380. OCR and QR both matched there. Confirm the direct desktop-region path on an unobstructed test target. |
| Multiple results | Ran | `combine A.png B.png --gap 36 --fill '#FFFFFF' --out pair.png`, then `codes read pair.png` returned two QR payloads and their separate boxes. |
| Seed QR from clipboard | Ran | `codes make --clipboard --pasteboard NAME --size 257 --out OUT.png` matched explicit text pixel for pixel and decoded back to the same text. |
| Fit QR to live preview | Ran | `shot --do 'press words-qr-make'` and Copy QR produced 402 × 402 and 582 × 582 PNGs at two window sizes. `codes read` decoded both to the same words. |
| Click a decoded link | Pending | `shot --do 'press words-code-1'` showed the full URL and Open link. `text link code file:///etc/hosts` and MCP opening refused. Confirm the browser handoff by pressing Open link in the installed app. |

## Pointer, color and pins

[Color picker](https://getsharex.com/docs/color-picker) · [Screen color picker](https://getsharex.com/docs/screen-color-picker) · [Ruler](https://getsharex.com/docs/ruler) · [Mouse highlighter](https://getsharex.com/docs/mouse-highlighter) · [Pin to screen](https://getsharex.com/docs/pin-to-screen)

| ShareX option or action | Status | Shatter command or limit |
| --- | --- | --- |
| Hex | Ran | `color convert '#0000FF80'` gave RGB 0,0,255, decimal 255 and CMYK 100,100,0,0. HSB is named hsv. Black gave 0,0,0,100. CMYK has no print profile. |
| RGB | Ran | `color convert '#0000FF80'` gave RGB 0,0,255, decimal 255 and CMYK 100,100,0,0. HSB is named hsv. Black gave 0,0,0,100. CMYK has no print profile. |
| HSB | Ran | `color convert '#0000FF80'` gave RGB 0,0,255, decimal 255 and CMYK 100,100,0,0. HSB is named hsv. Black gave 0,0,0,100. CMYK has no print profile. |
| Alpha | Ran | `color convert '#0000FF80'` gave RGB 0,0,255, decimal 255 and CMYK 100,100,0,0. HSB is named hsv. Black gave 0,0,0,100. CMYK has no print profile. |
| Decimal | Ran | `color convert '#0000FF80'` gave RGB 0,0,255, decimal 255 and CMYK 100,100,0,0. HSB is named hsv. Black gave 0,0,0,100. CMYK has no print profile. |
| CMYK estimate | Ran | `color convert '#0000FF80'` gave RGB 0,0,255, decimal 255 and CMYK 100,100,0,0. HSB is named hsv. Black gave 0,0,0,100. CMYK has no print profile. |
| Sample a pixel | Ran | `color pick FILE 500 308` returned #C1DCFF. `color copy 21 25 --path FILE --pasteboard NAME` used a private board. |
| Copy hex | Ran | `color pick FILE 500 308` returned #C1DCFF. `color copy 21 25 --path FILE --pasteboard NAME` used a private board. |
| Picker on frozen file | Ran | `overlay mode picker`, `overlay format oklch`, `overlay pick 20 20 --pasteboard NAME`. |
| Choose copy format | Ran | `overlay mode picker`, `overlay format oklch`, `overlay pick 20 20 --pasteboard NAME`. |
| Screen eyedropper | Ran | `color X Y` sampled an opaque screen point and returned an sRGB hex value through the installed app. |
| Cursor pixel | Pending | The installed app refused a transparent pixel at the stationary system pointer. Sampling under a pointer over an opaque test surface still needs a hand. |
| Palette history | Ran | `overlay mode picker` restored the recent list after closing and reopening. `overlay press swatch-1 --pasteboard NAME` copied #9876AB. History keeps eight distinct colors. |
| Standard swatches | Ran | `overlay press palette` showed eight standard swatches. `overlay press swatch-3 --pasteboard NAME` copied red in OKLCH. |
| Previous color | Ran | `overlay key backspace` recalled #F3F6F4 after picking white. Changing to OKLCH kept that sample. |
| Color slider modes | Ran | `overlay sliders rgb` and `overlay slide r 0` gave #00F6F4, HSL L 50 gave #00FFFD, HSV 180/100/100 gave #00FFFF, CMYK K 50 gave #008080. K 101 returned `usage`. |
| Paste a color | Ran | `overlay key cmd+v --pasteboard NAME` previewed #9876AB. Copy in RGB returned `rgb(152, 118, 171)`. Paste accepts #RRGGBB. |
| Format template | Ran | With `overlay_format_template` set to `{r},{g},{b}`, `overlay format template` and `overlay pick 220 225 --pasteboard NAME` copied `243,246,244` from dashboard.png. Read the named board back. |
| Alternate click format | Ran | `overlay pick 500 308 --option --pasteboard NAME` copied RGB from hex and hex from OKLCH without changing the selected format. |
| Info template | Ran | With `overlay_info_template` set to `{x},{y}  {value}`, `overlay state` and `overlay shot` showed `220,225  243,246,244` while the named pasteboard held only the RGB numbers. |
| Magnifier visibility setting | Ran | `overlay press loupe` hid the picker grid. Slash toggles visibility in each mode for this overlay. |
| Two-point measurement | Ran | `ruler 20 20 23 24 --scale 2` gave 6 × 8 pixels and distance 10. |
| Angle | Ran | `ruler 20 20 23 24 --scale 2` gave 6 × 8 pixels and distance 10. |
| Area | Ran | `ruler 20 20 23 24 --scale 2` gave 6 × 8 pixels and distance 10. |
| Scale | Ran | `ruler 20 20 23 24 --scale 2` gave 6 × 8 pixels and distance 10. |
| Measure overlay selection | Ran | `overlay mode ruler`, `overlay drag 20 20 120 70` on the file. |
| Automatic horizontal run | Ran | `overlay open FILE --scale 2`, `overlay ruler horizontal --tolerance 2`, `overlay click 120 80` measured 331 pixels vs 301 at zero. Space switched axis and measured 182 pixels. |
| Automatic vertical run | Ran | `overlay open FILE --scale 2`, `overlay ruler horizontal --tolerance 2`, `overlay click 120 80` measured 331 pixels vs 301 at zero. Space switched axis and measured 182 pixels. |
| Edge tolerance | Ran | `overlay open FILE --scale 2`, `overlay ruler horizontal --tolerance 2`, `overlay click 120 80` measured 331 pixels vs 301 at zero. Space switched axis and measured 182 pixels. |
| Retain multiple measurements | Ran | 35 clicks kept the last 32. `overlay key right --shift` moved ten points, `overlay press copy --pasteboard NAME` copied 182 px. Backspace restored the previous line and Delete cleared all via `overlay key`. |
| Nudge retained lines | Ran | 35 clicks kept the last 32. `overlay key right --shift` moved ten points, `overlay press copy --pasteboard NAME` copied 182 px. Backspace restored the previous line and Delete cleared all via `overlay key`. |
| Copy last measure | Ran | 35 clicks kept the last 32. `overlay key right --shift` moved ten points, `overlay press copy --pasteboard NAME` copied 182 px. Backspace restored the previous line and Delete cleared all via `overlay key`. |
| Remove last reading | Ran | 35 clicks kept the last 32. `overlay key right --shift` moved ten points, `overlay press copy --pasteboard NAME` copied 182 px. Backspace restored the previous line and Delete cleared all via `overlay key`. |
| Clear readings | Ran | 35 clicks kept the last 32. `overlay key right --shift` moved ten points, `overlay press copy --pasteboard NAME` copied 182 px. Backspace restored the previous line and Delete cleared all via `overlay key`. |
| Preview run on hover | Ran | `overlay move 120 80` previewed 331 px at 2% tolerance with zero retained readings. A subsequent click measured the same length. |
| Middle-click axis | Ran | `overlay press axis` switched the preview from horizontal (331 px) to vertical (182 px). The middle button sends that action. Hardware input is unverified. |
| Mouse wheel tolerance | Ran | `overlay mode ruler` and `overlay wheel 2` set tolerance to two percent. Hardware input is unverified. |
| Right-click individual line | Ran | `overlay remove-line 85 80` removed the earlier horizontal reading and kept the 182 px vertical line. A second attempt returned `not-found`. Physical right-click is unverified. |
| Snap dragged area to content | Ran | `overlay press fit-content` (Shift-Q) tightened a 423 × 95 point rectangle to 284 × 33. Shift-Q again restored it. Requires a plain margin on all four sides before marking. |
| Pointer highlight preview | Ran | `highlight start --out highlight.png --pressed` wrote a file. |
| Radius | Ran | `highlight start --radius 32 --out halo.png` rendered a 72 × 72 halo with four points of padding. |
| Per-button colors | Ran | `--button left`, `right` and `middle` produced the configured #FF3300, #217EFF and #10EF40 strokes in three file previews. |
| Follow during drag | Ran | With `record_highlight` on, `record start --sample --area 0 0 448 270 --fps 15 --clicks --duration 4` drew a moving pressed ring from 2 to 3 seconds. Checked generated frames with `video sheet`. Hardware drag remains a live check. |
| Fade delay | Ran | `--fade-after 1000 --fade-ms 300` gave the same stroke alpha at 0 and 1000 ms in file previews. |
| Fade duration | Ran | At 1150 ms the stroke was half as opaque and at 1300 ms it was transparent. Checked via `--at-ms`, without a live pointer. |
| Ripple size | Ran | `--radius 32 --ripple 40 --button right --at-ms 200 --ripple-ms 400` put the ripple at radius 52 in a 152 × 152 preview. |
| Ripple intensity | Ran | `--intensity 80` gave a measured alpha of 0.4 halfway through the ripple. |
| Ripple duration | Ran | `--ripple-ms 400` expanded the ring between 100 and 250 ms. At 400 ms only the pressed halo remained. |
| Start on login | Pending | `settings set highlight_on_login true` and reset ran. Installed startup shows the pointer halo for up to a day or until `highlight stop`. Development skips it. |
| Make a hidden pin | Ran | `pin open FILE --hidden --click-through --zoom 1 --opacity 0.8`, `pin set ID --x 20 --y 10 --zoom 0.8 --opacity 0.75 --hidden`, `pin close ID`. |
| Initial position and size controls | Ran | `pin open FILE --hidden --click-through --zoom 1 --opacity 0.8`, `pin set ID --x 20 --y 10 --zoom 0.8 --opacity 0.75 --hidden`, `pin close ID`. |
| Change zoom | Ran | `pin open FILE --hidden --click-through --zoom 1 --opacity 0.8`, `pin set ID --x 20 --y 10 --zoom 0.8 --opacity 0.75 --hidden`, `pin close ID`. |
| Change opacity | Ran | `pin open FILE --hidden --click-through --zoom 1 --opacity 0.8`, `pin set ID --x 20 --y 10 --zoom 0.8 --opacity 0.75 --hidden`, `pin close ID`. |
| Click through | Ran | `pin open FILE --hidden --click-through --zoom 1 --opacity 0.8`, `pin set ID --x 20 --y 10 --zoom 0.8 --opacity 0.75 --hidden`, `pin close ID`. |
| Close | Ran | `pin open FILE --hidden --click-through --zoom 1 --opacity 0.8`, `pin set ID --x 20 --y 10 --zoom 0.8 --opacity 0.75 --hidden`, `pin close ID`. |
| Picture a pin without showing it | Ran | `pin shot --file FILE --out pin.png`. |
| On-screen dragging | Pending | `pin set ID --x X --y Y` moved the visible pin while `key:false` stayed unchanged. Mouse dragging still needs a hand. |
| Double-click collapse | Ran | On a visible pin, `pin collapse ID` showed a 96 × 64 thumbnail and `pin expand ID` restored 648 × 432. Both reported `key:false`. The hardware gesture remains unchecked. |
| Hover controls | Ran | `pin shot ID --hover --out FILE` showed Copy, Collapse and Close at 384 × 256. The 96 × 64 version kept Copy and Close. Actual hover remains unverified. |
| Mouse wheel zoom | Ran | `pin wheel ID 1` on a visible 600 × 400 pin raised zoom from 0.50 to 0.54 and returned 648 × 432. The hardware gesture remains unchecked. |
| Reset | Ran | `pin reset ID` returned zoom and opacity to 1 on a hidden pin. |
| Copy | Ran | `pin copy ID --pasteboard NAME` restored the full 1200 × 800 image from a collapsed, faded file pin. After adding a redact to a library pin the clipboard image matched the saved edit pixel for pixel. |
| Zoom step | Ran | `pin open FILE --hidden --zoom-step 10` and `pin wheel ID 1` raised the width by ten percent. |
| Opacity step | Ran | `pin open FILE --hidden --opacity-step 5` and `pin wheel ID -2 --option` faded to 90 percent. |
| Smoothing choice | Ran | `pin open FILE --hidden --no-smooth`, then `pin shot ID --out FILE` drew the thumbnail. `pin set ID --smooth` restored filtering. |
| Default anchor | Ran | `pin open FILE --hidden --anchor top-right` placed the new pin in the usable screen. `pin set ID --anchor bottom-left` and `--anchor center` moved it. Per pin only. |
| Edge inset | Ran | `--inset 24` to `--inset 64` with the top-right anchor moved the hidden pin from 1544,57 to 1504,97. |
| Preserve center switch | Ran | `pin wheel ID 1` preserved the center at 400,350. `pin set ID --no-center --zoom 0.5` kept the upper left. |
| Shadow switch | Ran | `pin open FILE --hidden --no-shadow` then `pin set ID --shadow` changed the panel property. No live picture. |
| Border width | Ran | `--border 4` framed a 152 × 152 picture at 160 × 160. `pin collapse` kept the frame within 96 × 96. |
| Border color | Ran | `pin shot ID --out FILE` showed #EE66AA at 3,3 with `--border 4 --border-color #EE66AA`. |
| Background color | Ran | `--background #112233` showed that color through transparent pixels. `pin copy ID --pasteboard NAME` kept all original pixels including transparency. |
| Minimized dimensions | Ran | `pin open FILE --hidden --collapsed-size 120` and `pin collapse ID` fit a 120 × 80 thumbnail. |
| Close-all shortcut | Ran | `pin close --all --dry-run` counted two hidden pins. `pin close --all` closed them. The Option-double-click gesture was not exercised. |

## Movies and animation

[Animated gif maker](https://getsharex.com/docs/animated-gif-maker) · [Animated gif trimmer](https://getsharex.com/docs/animated-gif-trimmer) · [Video converter](https://getsharex.com/docs/video-converter) · [Video trimmer](https://getsharex.com/docs/video-trimmer) · [Video player](https://getsharex.com/docs/video-player) · [Video thumbnailer](https://getsharex.com/docs/video-thumbnailer)

| ShareX option or action | Status | Shatter command or limit |
| --- | --- | --- |
| Display recording | Ran | `record start --display ID --duration 1 --fps 8 --no-controls --no-pointer --wait` completed an eight-frame recording. |
| Window recording | Ran | `record start --window ID --fps 12` on a changing fixture and `tray press record-stop` produced a 672 × 432 H.264 file. Independent readback counted seven frames in this short take. |
| Region recording | Ran | `record start --area X Y W H --duration 1.5 --system-audio --fps 10 --wait` gave a 656 × 416 H.264 track with 15 frames. Area pixel content was not independently established. |
| Capture to GIF | Ran | `record start --area X Y W H --duration 1.5 --gif --fps 12 --gif-fps 8 --wait` produced a 656 × 416 GIF. `video info PATH` reported 12 frames over 1.5 seconds. `record start --sample --gif --width 48 --area 0 0 96 64 --duration 1 --fps 5 --gif-fps 5 --max-bytes 2871 --wait` produced exactly 2,871 bytes. A one-byte limit kept the MP4 in history. |
| Pause | Ran | `record pause` paused the live window at nine frames and 0.69 seconds. `record status` returned the same frame count and time 0.3 seconds later. |
| Resume | Ran | `record resume` resumed the same window recording. It finished with 17 frames and 1.41 seconds of recorded time. |
| Stop | Ran | `record stop --wait` finished the paused and resumed take. `tray press record-stop` finished a separate seven-frame live take and cleared the controls. After `record stop` on a generated GIF, `record shot saving.png` showed Saving with no actions until the GIF was ready. |
| Cursor visibility | Pending | The installed app recorded with and without `--no-pointer`. Comparing cursor pixels requires a known pointer position on the fixture. |
| Click effects | Ran | `record start --sample --clicks --duration 3 --fps 12 --no-controls --wait` stored 36 frames. `video edit ID show` counted one generated click. A physical click during a live recording remains unchecked. |
| Capture duration | Ran | The generated countdown case ran. A 1.5-second live region recording also completed automatically with 15 frames at 10 fps. `record start --sample --gif --duration 3600 --dry-run` reported 5 fps. 3600.01 seconds returned `usage`. The generated writer in [#81](https://github.com/wlkr-si/shatter/issues/81) finished a 3,600-second GIF and a sparse 86,400-second MP4. |
| Recording controls | Ran | `tray state` exposed Stop Recording during a live window take, `record shot FILE` rendered the controls, and `tray press record-stop` cleared them. The generated countdown also canceled before capture. |
| Capture rate | Ran | The installed app's window recording reported 12 fps and its audio-region recording measured 10 fps. The GIF re-encoded at eight fps. |
| System audio | Ran | The live region MP4 contained one AAC system-audio track, no microphone track and 15 H.264 frames. Decoded audio peaked at −91 dB in the quiet run. |
| Microphone input | Access | `record inputs` reported one device with access off. `record start --microphone-id ID` needs existing consent. A disconnected ID returned `not-found` in a dry run. |
| Recorder state | Ran | `record status` was idle. After a failed GIF or M4A save, `tray press quit` and a development restart left `record status` idle with `last_failure` and the retained path. It listed four interrupted test files under `unfinished_files`. A subsequent successful save cleared the error. |
| Generated AVC | Ran | `video sample --out FILE.mp4 --duration 2 --fps 10`, also with `--codec hevc`. `video info FILE` read avc1 and hvc1, 640 × 360, no audio tracks. |
| Generated HEVC | Ran | `video sample --out FILE.mp4 --duration 2 --fps 10`, also with `--codec hevc`. `video info FILE` read avc1 and hvc1, 640 × 360, no audio tracks. |
| Frame rate | Ran | `video sample --out FILE.mp4 --duration 2 --fps 10`, also with `--codec hevc`. `video info FILE` read avc1 and hvc1, 640 × 360, no audio tracks. |
| Video properties | Ran | `video info FILE` read avc1 at 8 bits, hvc1 at 10 bits, ProRes apcn at 10 bits and ap4h at 12 bits with alpha after `video render FILE --for editing --out edit.mov`. |
| Silent MP4 conversion | Ran | `video render FILE --mute --width 320 --out export.mp4`. |
| Width limit | Ran | `video render FILE --mute --width 320 --out export.mp4`. |
| Trim video | Ran | `video trim FILE --from 0.5 --to 1.5 --out trim.mp4`. |
| Sequence of stills | Ran | `video join A B --width 320 --height 200 --still 1 --out movie.mp4` produced a silent movie. |
| Frame order | Ran | `video join A B --width 320 --height 200 --still 1 --out movie.mp4` produced a silent movie. |
| Hold duration | Ran | `video join A B --width 320 --height 200 --still 1 --out movie.mp4` produced a silent movie. |
| Animated GIF from video | Ran | `video gif FILE --from 0.5 --to 1.5 --fps 8 --width 260 --out short.gif`. |
| Trim at GIF export | Ran | `video gif FILE --from 0.5 --to 1.5 --fps 8 --width 260 --out short.gif`. |
| GIF frame rate | Ran | `video gif FILE --from 0.5 --to 1.5 --fps 8 --width 260 --out short.gif`. |
| Animated WebP | Ran | `video webp FILE --fps 6 --width 280 --out short.webp`, or `video apng` with an APNG destination. |
| APNG | Ran | `video webp FILE --fps 6 --width 280 --out short.webp`, or `video apng` with an APNG destination. |
| Direct stills to GIF | Ran | `video join A B C --delay-ms 350 --plays 3 --out three.gif` wrote three frames. `video info three.gif` and independent decoding agreed on timing and playback count. |
| Delay in milliseconds | Ran | `video join A B C --delay-ms 350 --plays 3 --out three.gif` wrote three frames. `video info three.gif` and independent decoding agreed on timing and playback count. |
| Repeat count | Ran | `video join A B C --delay-ms 350 --plays 3 --out three.gif` wrote three frames. `video info three.gif` and independent decoding agreed on timing and playback count. |
| Non-looping GIF | Ran | `video.join` with `plays:1`, `width:245`, `height:193` and two stills. Use `--plays 0` for continuous looping. |
| Custom dimensions | Ran | `video.join` with `plays:1`, `width:245`, `height:193` and two stills. Use `--plays 0` for continuous looping. |
| Re-encoded GIF trim | Ran | `video trim three.gif --from 0.35 --to 1.05 --out two.gif` kept two 350 ms frames with three plays. Whole overlapping frames are retained. Colors can change. |
| Seek a GIF | Ran | `video frame two.gif --at 0.15 --out frame.png`, `video sheet three.gif --columns 3 --rows 1 --out sheet.png` and `video trim three.gif --out movie.mp4`. |
| GIF contact sheet | Ran | `video frame two.gif --at 0.15 --out frame.png`, `video sheet three.gif --columns 3 --rows 1 --out sheet.png` and `video trim three.gif --out movie.mp4`. |
| GIF to MP4 | Ran | `video frame two.gif --at 0.15 --out frame.png`, `video sheet three.gif --columns 3 --rows 1 --out sheet.png` and `video trim three.gif --out movie.mp4`. |
| GIF frame stepping | Ran | `video frame three.gif --index 1 --out second.png` matched the frame at 0.35 seconds exactly. A second sample used a partial update. ImageIO matched the independently composited frame. |
| Resize after animated crop | Ran | `video trim three.gif --first 1 --last 2 --crop 10 15 120 90 --width 80 --out smaller.gif` yielded 80 × 60, two frames of 350 ms, three plays. Specifying width and height of 140 produced a 140 × 140 canvas. |
| Fit on a fixed GIF canvas | Ran | `video trim three.gif --first 1 --last 2 --crop 10 15 120 90 --width 80 --out smaller.gif` yielded 80 × 60, two frames of 350 ms, three plays. Specifying width and height of 140 produced a 140 × 140 canvas. |
| GIF crop | Ran | `video trim three.gif --first 1 --last 2 --crop 10 15 120 90 --out cropped.gif` retained two frames at 350 ms each and 3 plays. |
| Inclusive frame range | Ran | `video trim three.gif --first 1 --last 2 --crop 10 15 120 90 --out cropped.gif` retained two frames at 350 ms each and 3 plays. |
| Lossless GIF trim | Ran | `video trim FILE.gif --first 0 --last 5 --lossless --out six.gif` kept six frames and 0.53 s, with zero changed pixels. Frames 1–2 from a full-frame GIF kept 100 and 200 ms and three plays. A dependent start was refused. |
| VP8 | Ran | `video convert latest --preset vp8-vorbis --out covered.webm` gave VP8 in FFprobe. |
| VP9 | Ran | `video convert latest --preset vp9-vorbis --two-pass --out covered.mkv` gave VP9 in FFprobe. |
| AV1 | Ran | `video convert latest --preset av1-opus --out covered-av1.webm` gave AV1 in FFprobe. |
| MPEG-4 Part 2 | Ran | `video convert base.mp4 --codec mpeg4 --out mpeg4.avi` gave MPEG-4 Part 2 with FMP4 and two MP3 tracks. |
| WebM | Ran | `ffprobe covered.webm` found VP8 and Vorbis. All 144 decoded frames kept the cover black. |
| MKV | Ran | `ffprobe covered.mkv` found VP9 and Vorbis. All 144 decoded frames kept the cover black. |
| AVI | Ran | `ffprobe covered.avi` found XVID and MP3. All 144 decoded frames kept the cover black. |
| Manual GPU selection | Ran | `video convert latest --hardware hardware --out covered-hw.mp4` used VideoToolbox. `--hardware software` used libx264. macOS picks the physical encoder. |
| Target bitrate | Ran | `video sample --bitrate 96000` and `--bitrate 2000000` produced 109499 and 1767981 bps at 640 × 360. `video render --bitrate 180000` gave 184691 bps. `record start --sample --codec hevc --bitrate 260000 --out FILE.mp4` preserved the encoded HEVC stream. Targets are averages. `video convert FILE --codec hevc --bitrate 180000 --out clip.mp4` wrote 60,415 bytes. Choosing `--quality 15` or `90` instead wrote 22,588 or 152,631 bytes. |
| HDR tone-mapping control | Ran | `video convert hdr.mp4 --tone-map hable --out hable.mp4` converted HEVC BT.2020 PQ to H.264 BT.709 primaries, matrix and transfer per FFprobe. |
| FFmpeg arguments | Ran | `video convert latest --args '["-cpu-used","5"]' --two-pass --out covered.mkv` wrote VP9. `-i` was refused and `workflow check` required approval. |
| Lossless trim selector | Ran | `video trim rotated.mov --lossless --from 2.4 --to 5 --out cut.mov` kept 2–5 s and 90° rotation. MP4 and MOV each matched 73 source video and 2 × 143 audio packet digests. A saved cover rendered before trimming. In the window, `shot --page Editor --do "press trim" --do "press video-lossless"` offered 2.00–4.50 s for a 2.40–4.50 s selection. After `press video-save`, all 30 video packet digests matched the source. `video join last.mp4 first.mp4 --lossless --out swap.mp4` kept all 24 video and 92 audio packets in the requested order. |
| Keyframe seek | Ran | `video keyframes rotated.mov` returned 0, 2 and 4 seconds, matching the sync packets in FFprobe. |
| Twelve-frame scrub preview | Ran | `shot FILE --page Editor --do "wait Playhead"` showed twelve samples across the timeline of a generated video. Two `press timeline-in` steps centered twelve samples on a typed 3.00 s playhead at 4×. |
| Play | Ran | `shot FILE --page Editor --tree --do "wait Playhead" --do "press play"` changed Play to Pause on a silent sample. |
| Pause | Ran | `shot FILE --page Editor --tree --do "wait Playhead" --do "press play" --do "wait Pause" --do "press Pause"` returned to Play. Three play and pause cycles worked in one shot, as did Space. |
| Seek | Ran | `shot FILE --page Editor --tree --do "wait Playhead" --do "click 560 680"` moved to 0.29 of 0.57 seconds at the default size. |
| Playback volume | Pending | `shot --page Editor --do 'wait Playhead' --do 'press player-sound'` moved the preview from muted to 50%. A slider drag set 80%. Offscreen output stays silent. Check the sound on the installed app. |
| Full-screen player | Ran | `shot --page Library --do "press capture-ID" --do "wait Playhead" --do "press movie-full-size"` enlarged an imported video and hid the editing tools. Adding `--do "key esc"` restored them. |
| Frame-step keys | Ran | With a generated video, `shot FILE --page Editor --tree --do "wait Playhead" --do "key right"` gave 0.03 s, a second Right 0.07 and Left 0.03. Steps use nominal frame rate. `shot --page Editor --do "key [" --do "key right" --do "key ]" --do "key left"` changed the selection on a five-second 12 fps video to 0.08–4.92 s. |
| Frame by time | Ran | `video frame FILE --at 0.5 --width 280 --out still.png` and `video sheet FILE --columns 3 --rows 2 --width 180 --out sheet.png`. |
| Frame width | Ran | `video frame FILE --at 0.5 --width 280 --out still.png` and `video sheet FILE --columns 3 --rows 2 --width 180 --out sheet.png`. |
| Contact sheet grid | Ran | `video frame FILE --at 0.5 --width 280 --out still.png` and `video sheet FILE --columns 3 --rows 2 --width 180 --out sheet.png`. |
| Random sampling | Ran | `video sheet FILE --columns 3 --rows 2 --width 200 --margin 20 --gap 12 --header --border 1 --shadow --random --seed 42 --out grid.jpg --quality 90` made a 670 × 364 sheet. Seeded times matched the dry run. |
| Contact sheet margins | Ran | `video sheet FILE --columns 3 --rows 2 --width 200 --margin 20 --gap 12 --header --border 1 --shadow --random --seed 42 --out grid.jpg --quality 90` made a 670 × 364 sheet. Seeded times matched the dry run. |
| Frame spacing | Ran | `video sheet FILE --columns 3 --rows 2 --width 200 --margin 20 --gap 12 --header --border 1 --shadow --random --seed 42 --out grid.jpg --quality 90` made a 670 × 364 sheet. Seeded times matched the dry run. |
| Metadata header switch | Ran | `video sheet FILE --columns 3 --rows 2 --width 200 --margin 20 --gap 12 --header --border 1 --shadow --random --seed 42 --out grid.jpg --quality 90` made a 670 × 364 sheet. Seeded times matched the dry run. |
| Tile shadow | Ran | `video sheet FILE --columns 3 --rows 2 --width 200 --margin 20 --gap 12 --header --border 1 --shadow --random --seed 42 --out grid.jpg --quality 90` made a 670 × 364 sheet. Seeded times matched the dry run. |
| Tile border | Ran | `video sheet FILE --columns 3 --rows 2 --width 200 --margin 20 --gap 12 --header --border 1 --shadow --random --seed 42 --out grid.jpg --quality 90` made a 670 × 364 sheet. Seeded times matched the dry run. |
| JPEG sheet | Ran | `video sheet FILE --columns 3 --rows 2 --width 200 --margin 20 --gap 12 --header --border 1 --shadow --random --seed 42 --out grid.jpg --quality 90` made a 670 × 364 sheet. Seeded times matched the dry run. |
| Timestamp switch | Ran | `video sheet three.gif --columns 3 --rows 1 --width 0 --margin 5 --gap 10 --no-times --out grid.png` made an 870 × 197 strip. |
| Native frame width | Ran | `video sheet three.gif --columns 3 --rows 1 --width 0 --margin 5 --gap 10 --no-times --out grid.png` made an 870 × 197 strip. |
| Single JPEG frame | Ran | `video frame FILE --at 0.5 --out still.jpg --quality 85` produced a 640 × 360 JPEG. |
| Keep separate files switch | Ran | `video sheet latest --columns 2 --rows 2 --width 128 --random --seed 7 --suffix -grid --keep-separate --out proof.jpg --quality 95` wrote the sheet and four numbered JPEGs. The cover appeared in both. On a second volume, `video sheet sample.mp4 --columns 2 --rows 2 --width 128 --keep-separate --out proof.jpg` wrote four 128 × 72 JPEGs and refused a repeat. |
| Filename suffix | Ran | `video frame latest --at 1 --suffix -still --out proof.png` wrote proof-still.png. The same option named proof-grid.jpg and its frame folder. |

## Files and system tools

[Hash checker](https://getsharex.com/docs/hash-checker) · [Index folder](https://getsharex.com/docs/index-folder) · [Metadata](https://getsharex.com/docs/metadata) · [Clipboard viewer](https://getsharex.com/docs/clipboard-viewer) · [Borderless window](https://getsharex.com/docs/borderless-window) · [Inspect window](https://getsharex.com/docs/inspect-window) · [Monitor test](https://getsharex.com/docs/monitor-test) · [Network monitor](https://getsharex.com/docs/network-monitor)

| ShareX option or action | Status | Shatter command or limit |
| --- | --- | --- |
| Hash one file | Ran | `hash FILE` then `hash FILE --check SHA256` against an independent digest. |
| Check reference digest | Ran | `hash FILE` then `hash FILE --check SHA256` against an independent digest. |
| Two-file hash comparison | Ran | `hash FILE --compare OTHER` matched a renamed copy and rejected a different picture with `match:false`. |
| CRC-32 | Ran | `hash FILE --algorithm crc32 --check HEX` matched the independent digest of the bytes `abc` (352441c2…). |
| MD5 | Ran | `hash FILE --algorithm md5 --check HEX` matched the independent digest of the bytes `abc` (90015098…). |
| SHA-1 | Ran | `hash FILE --algorithm sha1 --check HEX` matched the independent digest of the bytes `abc` (a9993e36…). |
| SHA-384 | Ran | `hash FILE --algorithm sha384 --check HEX` matched the independent digest of the bytes `abc` (cb00753f…). |
| SHA-512 | Ran | `hash FILE --algorithm sha512 --check HEX` matched the independent digest of the bytes `abc` (ddaf35a1…). |
| Hash progress | Ran | `hash FILE --job Check` and `hash status Check` reported byte progress and file count while the job ran. |
| Hash cancellation | Ran | `hash cancel Check` ended a running hash with exit 7. A disconnected caller also cleared its job. |
| Recursive index | Ran | `index DIR --recursive` on a local output directory. Hidden entries and links are skipped. |
| Relative names | Ran | `index DIR --recursive` on a local output directory. Hidden entries and links are skipped. |
| File sizes | Ran | `index DIR --recursive` on a local output directory. Hidden entries and links are skipped. |
| JSON | Ran | `index DIR --recursive` on a local output directory. Hidden entries and links are skipped. |
| Depth limit | Ran | `index DIR --depth 2 --folders` listed five entries totaling seven bytes. Depth zero scanned all levels. |
| Folders only | Ran | `index DIR --recursive --folders-only` reported 12, 7 and 0 bytes for three folder rows, with 14 bytes across the tree including root files. Totals include only scanned files. |
| Aggregate folder sizes | Ran | `index DIR --recursive --folders-only` reported 12, 7 and 0 bytes for three folder rows, with 14 bytes across the tree including root files. Totals include only scanned files. |
| Include hidden files | Ran | `index DIR --recursive --hidden-folders --hidden-files --folders` increased the total from 14 to 21 bytes. A symlink stayed excluded. |
| Include hidden folders | Ran | `index DIR --recursive --hidden-folders --hidden-files --folders` increased the total from 14 to 21 bytes. A symlink stayed excluded. |
| Footer | Ran | `index DIR --recursive --format text --indent 3 --blank-lines --footer` returned the indented tree and UTC generation time. |
| Tree indentation | Ran | `index DIR --recursive --format text --indent 3 --blank-lines --footer` returned the indented tree and UTC generation time. |
| Blank lines | Ran | `index DIR --recursive --format text --indent 3 --blank-lines --footer` returned the indented tree and UTC generation time. |
| HTML | Ran | `index DIR --recursive --folders --out table.html --footer` or `table.xml`. Parsed both, including names with ampersands and angle brackets. All paths are relative. |
| XML | Ran | `index DIR --recursive --folders --out table.html --footer` or `table.xml`. Parsed both, including names with ampersands and angle brackets. All paths are relative. |
| Relative folder paths | Ran | `index DIR --recursive --folders --out table.html --footer` or `table.xml`. Parsed both, including names with ampersands and angle brackets. All paths are relative. |
| XML attributes | Ran | `index DIR --recursive --folders --out table.html --footer` or `table.xml`. Parsed both, including names with ampersands and angle brackets. All paths are relative. |
| Compact index | Ran | `index DIR --recursive --folders --format compact --out pairs.json` returned six pairs of names and byte counts. |
| Save structured JSON | Ran | `index DIR --recursive --folders --out table.json` wrote 6 entries totaling 14 bytes. |
| Absolute path display | Ran | `index DIR --recursive --folders --absolute --format html` displayed full paths and escaped markup. Relative names remain the default. |
| Custom CSS | Ran | `index DIR --css theme.css --out report.html` wrote one row and an inline stylesheet. Offscreen WebKit applied the CSS, rendered one entry, and loaded zero resources. |
| Metadata report | Ran | `metadata FILE` and `image convert FILE --out clean.png`. Check the destination. This does not inspect visible content. |
| Freshly encoded PNG | Ran | `metadata FILE` and `image convert FILE --out clean.png`. Check the destination. This does not inspect visible content. |
| Filter by group | Ran | `metadata examples/receipt.png --find ExiF` returned the two image dimensions. |
| Tag filter | Ran | `metadata examples/receipt.png --find pixelwidth` returned 1200. |
| Filter by value | Ran | `metadata examples/receipt.png --find IEC61966` returned the color profile. |
| Movie properties | Ran | `metadata FILE.mp4 --find AVC1` matched the codec. The full report included size, duration, frame rate and audio track count. |
| Extended movie tags | Ran | `metadata rotated.mov --find title` and the MP4 equivalent returned Cut example. |
| AVI and ASF tags | Ran | `metadata tag.avi --find title` and `metadata tag.asf --find title` returned the matching Studio sample title. |
| Matroska tags | Ran | `metadata tag.mkv --find title` found Studio sample mkv. |
| Open metadata links | Pending | `metadata links tagged.jpg` returned the full HTTPS address. `metadata open tagged.jpg --url ADDRESS --front --dry-run` made no change and refused an unlisted address. Browser handoff needs the installed app. |
| Lossless tag removal | Ran | `metadata strip FILE --out NEW.png` or `NEW.jpg` removed author, GPS, XMP and comments. PNG chunks and JPEG scans matched byte for byte. A two-frame APNG kept both frames and their timing. |
| Container-specific video tag removal | Ran | `metadata strip tag.mkv --out clean-tag.mkv` left zero title matches. Also checked MP4, MOV, AVI and ASF copies. The source files retained their titles. |
| Clipboard formats | Ran | `clipboard view --pasteboard NAME` listed PNG, TIFF, GIF, MP4 and file URLs by item. [Seven named-board readers](clipboard.md) also read text, TSV, native color and a shared link. |
| Read text | Ran | `clipboard view --pasteboard NAME`, `clipboard read --pasteboard NAME` and add `--out FILE` to save a picture. Named board only. |
| Read image | Ran | `clipboard view --pasteboard NAME`, `clipboard read --pasteboard NAME` and add `--out FILE` to save a picture. Named board only. |
| Clipboard auto-refresh | Ran | `shot --page tools --pasteboard NAME` opened Clipboard on a named pasteboard. A CLI write replaced text with a PNG. The open viewer picked up the new formats and dropped the old preview. |
| Format-by-format viewer | Ran | `clipboard view --pasteboard NAME --item 0 --type public.utf8-plain-text` read the selected format on a named board. |
| Clear all clipboard formats | Ran | `clipboard clear --pasteboard NAME --dry-run` preserved the named board. Clearing it emptied the items and formats and advanced the change number. |
| DIB and DIBV5 | Windows | These use Windows clipboard formats, HWND, Windows styles or the Windows shell. |
| Win32 class and handle | Windows | These use Windows clipboard formats, HWND, Windows styles or the Windows shell. |
| Window styles | Windows | These use Windows clipboard formats, HWND, Windows styles or the Windows shell. |
| Extended styles | Windows | These use Windows clipboard formats, HWND, Windows styles or the Windows shell. |
| Taskbar exclusion | Windows | These use Windows clipboard formats, HWND, Windows styles or the Windows shell. |
| Restyle third-party Win32 borders | Windows | These use Windows clipboard formats, HWND, Windows styles or the Windows shell. |
| Top-level window bounds | Ran | `windows` listed the fixture, and `inspect ID` returned its 336 × 216 point bounds. |
| Process and title | Ran | `inspect ID` on the fixture returned its owner process and the expected synthetic window title. |
| Pick a child control | Access | Would need Accessibility or the app’s cooperation. |
| Manipulate another app’s window | Access | Would need Accessibility or the app’s cooperation. |
| Color bars | Ran | `monitor test bars --out bars.png` and repeat with grid, black, white, red, green, blue and gradient. All rendered to files. |
| Grid | Ran | `monitor test bars --out bars.png` and repeat with grid, black, white, red, green, blue and gradient. All rendered to files. |
| Grayscale endpoints | Ran | `monitor test bars --out bars.png` and repeat with grid, black, white, red, green, blue and gradient. All rendered to files. |
| Red | Ran | `monitor test bars --out bars.png` and repeat with grid, black, white, red, green, blue and gradient. All rendered to files. |
| Green | Ran | `monitor test bars --out bars.png` and repeat with grid, black, white, red, green, blue and gradient. All rendered to files. |
| Blue | Ran | `monitor test bars --out bars.png` and repeat with grid, black, white, red, green, blue and gradient. All rendered to files. |
| Gradient | Ran | `monitor test bars --out bars.png` and repeat with grid, black, white, red, green, blue and gradient. All rendered to files. |
| Solid RGB | Ran | `monitor test solid --color '#087D3D' --out solid.png` gave 8, 125, 61. `monitor test gray --gray 173 --out gray.png` gave 173 in all channels. |
| Solid gray | Ran | `monitor test solid --color '#087D3D' --out solid.png` gave 8, 125, 61. `monitor test gray --gray 173 --out gray.png` gave 173 in all channels. |
| Gradient endpoints | Ran | `monitor test gradient --color '#103060' --other '#FAC080' --direction diagonal --out diag.png` matched both endpoints. The default ramp matched its old output. |
| Horizontal gradient | Ran | `monitor test gradient --color '#103060' --other '#FAC080' --direction diagonal --out diag.png` matched both endpoints. The default ramp matched its old output. |
| Vertical gradient | Ran | `monitor test gradient --color '#103060' --other '#FAC080' --direction diagonal --out diag.png` matched both endpoints. The default ramp matched its old output. |
| Diagonal gradient | Ran | `monitor test gradient --color '#103060' --other '#FAC080' --direction diagonal --out diag.png` matched both endpoints. The default ramp matched its old output. |
| Vertical lines | Ran | `monitor test lines --direction vertical --cell 3 --out vlines.png`, horizontal at 2 and `monitor test checker --cell 1 --out checker.png` changed color at the expected boundaries. |
| Horizontal lines | Ran | `monitor test lines --direction vertical --cell 3 --out vlines.png`, horizontal at 2 and `monitor test checker --cell 1 --out checker.png` changed color at the expected boundaries. |
| Adjustable cell size | Ran | `monitor test lines --direction vertical --cell 3 --out vlines.png`, horizontal at 2 and `monitor test checker --cell 1 --out checker.png` changed color at the expected boundaries. |
| One-pixel checker | Ran | `monitor test lines --direction vertical --cell 3 --out vlines.png`, horizontal at 2 and `monitor test checker --cell 1 --out checker.png` changed color at the expected boundaries. |
| Motion speed | Ran | `monitor test motion --width 640 --height 360 --speed 240 --at-ms 1000 --out motion.png` put the bar at x=213. At 480 px/s it moved to x=453. |
| Wheel adjustment | Ran | `shot --page tools --do 'press tool-patterns'` selected Motion. Up and `scroll -120` raised its speed from 240 to 360 px/s. |
| Hide controls | Ran | `shot --page tools --do 'press tool-patterns' --do 'press pattern-controls'` left the picture and Show controls action visible. |
| Cycle patterns from keyboard | Ran | `shot --page tools --do 'press tool-patterns' --do 'key left' --do 'key left'` cycled Color bars through Black to Motion and rendered the preview. |
| Timed full-screen monitor test | Ran | `monitor test grid --display 1 --seconds 1 --front` showed the pattern at 3456 × 2234. `monitor status` changed from `visible:true` to false after expiry, with foreground focus preserved. |
| Automatic target | Pending | `network watch` chooses the default router. Router probes need the installed app. The development resident refused the router and accepted loopback. |
| Per-target ping | Ran | `network watch --host 127.0.0.1 --seconds 2` returned two ICMP round trips and stopped at the limit. |
| Poll interval | Ran | `network watch --host 127.0.0.1 --port PORT --interval-ms 1000` sampled the loopback host once per second. |
| Time range | Ran | `network status --range 2` returned the last two seconds and recalculated availability. |
| Latency chart | Ran | `shot --page tools` drew seven loopback samples and shaded the interval from the first failed probe until reconnection. A short watch hid longer range choices. |
| Availability | Ran | `network status` reported 71.4% across seven TCP samples with the loopback port closed for two attempts. |
| Outage log | Ran | `network status` reported an outage when the loopback port closed at 3.006 seconds. |
| Reconnection events | Ran | `network status` reported a reconnection at 5.008 seconds after the loopback port reopened. |

## Upload, links and storage

[Overview](https://getsharex.com/) · [Custom uploader](https://getsharex.com/docs/custom-uploader) · [Remote storage browser](https://getsharex.com/docs/remote-storage-browser) · [Amazon s3](https://getsharex.com/docs/amazon-s3) · [Google cloud storage](https://getsharex.com/docs/google-cloud-storage) · [Cloudflare r2](https://getsharex.com/docs/cloudflare-r2)

| ShareX option or action | Status | Shatter command or limit |
| --- | --- | --- |
| Choose local destination | Ran | `uploader import FILE --id localfolder` using a folder profile, `share browse localfolder`, `uploader set localfolder`, `share latest`. |
| Browse a folder profile | Ran | `uploader import FILE --id localfolder` using a folder profile, `share browse localfolder`, `uploader set localfolder`, `share latest`. |
| Send to default | Ran | `uploader import FILE --id localfolder` using a folder profile, `share browse localfolder`, `uploader set localfolder`, `share latest`. |
| Upload a file | Ran | `uploader test localdemo --file FILE` and `share latest --uploader localdemo` sent PNGs only to `tools/mock-host`. |
| Upload a rendered capture | Ran | `uploader test localdemo --file FILE` and `share latest --uploader localdemo` sent PNGs only to `tools/mock-host`. |
| Folder preview | Ran | `share folder DIR --uploader localdemo --dry-run`. Up to 100 visible regular files, no recursion. |
| Upload folder | Ran | `share folder DIR --uploader ID --yes` sent one synthetic PNG to a loopback receiver. Received bytes matched the original file. |
| Upload clipboard image | Ran | `clipboard read --out FILE --pasteboard NAME` followed by `uploader test ID --file FILE` sent a 1200 × 800 PNG. The loopback receiver read those exact bytes. |
| Upload from URL | Access | `share fetch URL_FILE --uploader ID --name FILE` needs an approved direct HTTPS source and a destination. No remote source was fetched in the installed check. |
| Drag and drop | Pending | The command route sends the file. Dragging a file from Finder to an upload target still needs a hand. |
| Watch directory | Ran | `watch add DIR WORKFLOW` imported and tagged one fixture after it stopped changing. A configured provider upload from a watch workflow remains unchecked. |
| URL shortening | Ran | A loopback URLShortener profile returned HTTP 200 and a short link. The receiver verified the exact long URL supplied with `uploader test ID --input-file FILE`. |
| Share URL | Ran | `share link RECEIPT copy --pasteboard NAME` copied the loopback result. The named pasteboard read back the same URL. |
| Open result | Pending | `share link RECEIPT show` resolved the fixture URL. `share link RECEIPT open --front` requires putting a browser in the foreground. |
| After-upload results | Ran | `share history`, `share link ID show`, `share link ID copy --pasteboard NAME`, `share link ID qr --out FILE`. QR requires a web link. A local file receipt was refused. |
| Link lookup | Ran | `share history`, `share link ID show`, `share link ID copy --pasteboard NAME`, `share link ID qr --out FILE`. QR requires a web link. A local file receipt was refused. |
| Copy URL | Ran | `share history`, `share link ID show`, `share link ID copy --pasteboard NAME`, `share link ID qr --out FILE`. QR requires a web link. A local file receipt was refused. |
| QR of URL | Ran | `share history`, `share link ID show`, `share link ID copy --pasteboard NAME`, `share link ID qr --out FILE`. QR requires a web link. A local file receipt was refused. |
| Cancel transfer | Ran | `uploader test slow34 --input-file FILE --transfer parity34slow` against `/slow`. `share status parity34slow` reported 32 bytes sent. `share cancel parity34slow` stopped the wait with exit 7. |
| Progress by transfer ID | Ran | `uploader test slow34 --input-file FILE --transfer parity34slow` against `/slow`. `share status parity34slow` reported 32 bytes sent. `share cancel parity34slow` stopped the wait with exit 7. |
| Send deletion request | Access | `share delete ID --yes` requires a receipt with a deletion link and approval to remove that hosted item. |
| SXCU import | Ran | `uploader import FILE --id localdemo`, `uploader show localdemo`, `uploader list`. Fixture contained no credentials. |
| Profile name | Ran | `uploader import FILE --id localdemo`, `uploader show localdemo`, `uploader list`. Fixture contained no credentials. |
| Image destination | Ran | `uploader import FILE --id localdemo`, `uploader show localdemo`, `uploader list`. Fixture contained no credentials. |
| Endpoint | Ran | `uploader import FILE --id localdemo`, `uploader show localdemo`, `uploader list`. Fixture contained no credentials. |
| Show profile | Ran | `uploader import FILE --id localdemo`, `uploader show localdemo`, `uploader list`. Fixture contained no credentials. |
| List profiles | Ran | `uploader import FILE --id localdemo`, `uploader show localdemo`, `uploader list`. Fixture contained no credentials. |
| PUT | Ran | `uploader test localdemo --file FILE` to the local binary route returned HTTP 201 and a Location URL. |
| Binary body | Ran | `uploader test localdemo --file FILE` to the local binary route returned HTTP 201 and a Location URL. |
| Header result | Ran | `uploader test localdemo --file FILE` to the local binary route returned HTTP 201 and a Location URL. |
| POST | Ran | `uploader test localform --file sample.png` sent field file and title from filename. HTTP 200 returned image and thumbnail URLs. Received bytes matched. |
| Multipart form | Ran | `uploader test localform --file sample.png` sent field file and title from filename. HTTP 200 returned image and thumbnail URLs. Received bytes matched. |
| File field | Ran | `uploader test localform --file sample.png` sent field file and title from filename. HTTP 200 returned image and thumbnail URLs. Received bytes matched. |
| Filename argument | Ran | `uploader test localform --file sample.png` sent field file and title from filename. HTTP 200 returned image and thumbnail URLs. Received bytes matched. |
| JSON array path | Ran | `uploader test localform --file sample.png` sent field file and title from filename. HTTP 200 returned image and thumbnail URLs. Received bytes matched. |
| Thumbnail URL | Ran | `uploader test localform --file sample.png` sent field file and title from filename. HTTP 200 returned image and thumbnail URLs. Received bytes matched. |
| Version | Ran | `uploader test json34 --file sample.png` on `/json` returned a URL extracted from the reply. `uploader show json34` retained version 18.0.0. |
| File destination | Ran | `uploader test json34 --file sample.png` on `/json` returned a URL extracted from the reply. `uploader show json34` retained version 18.0.0. |
| PATCH | Ran | `uploader test json34 --file sample.png` on `/json` returned a URL extracted from the reply. `uploader show json34` retained version 18.0.0. |
| JSON body | Ran | `uploader test json34 --file sample.png` on `/json` returned a URL extracted from the reply. `uploader show json34` retained version 18.0.0. |
| Regex | Ran | `uploader test json34 --file sample.png` on `/json` returned a URL extracted from the reply. `uploader show json34` retained version 18.0.0. |
| Custom headers | Ran | `uploader show json34` preserved X-Demo. The fixture did not check its value on the wire. |
| Text destination | Ran | `uploader test form34 --input-file FILE` posted spaces, punctuation and accented text to `/form` and returned the response URL as text. |
| Upload text | Ran | `uploader test form34 --input-file FILE` posted spaces, punctuation and accented text to `/form` and returned the response URL as text. |
| Form encoding | Ran | `uploader test form34 --input-file FILE` posted spaces, punctuation and accented text to `/form` and returned the response URL as text. |
| Response text | Ran | `uploader test form34 --input-file FILE` posted spaces, punctuation and accented text to `/form` and returned the response URL as text. |
| Input text | Ran | `uploader test form34 --input-file FILE` posted spaces, punctuation and accented text to `/form` and returned the response URL as text. |
| GET | Ran | `uploader test query34 --input-file FILE` sent the same text via `/query` and reported the final URL after a redirect. |
| Query parameters | Ran | `uploader test query34 --input-file FILE` sent the same text via `/query` and reported the final URL after a redirect. |
| No body | Ran | `uploader test query34 --input-file FILE` sent the same text via `/query` and reported the final URL after a redirect. |
| Response URL | Ran | `uploader test query34 --input-file FILE` sent the same text via `/query` and reported the final URL after a redirect. |
| XML body | Ran | `uploader test xml34 --file sample.png` sent the filename in XML to `/xml` and extracted the file URL with XPath. |
| XML lookup | Ran | `uploader test xml34 --file sample.png` sent the filename in XML to `/xml` and extracted the file URL with XPath. |
| Shortener destination | Ran | An installed `uploader test` with a URLShortener profile used the loopback endpoint and returned the fixture's short URL. |
| Link destination | Ran | The combined URLShortener and URLSharingService profile accepted a URL input and returned its hosted response URL. Only loopback was exercised. |
| DELETE | Access | `share delete ID --yes --method DELETE` needs the host's deletion link and approval to perform the request. |
| Random choice | Ran | `uploader test choice34 --input-file FILE --choice 1 --value-file VALUE` on `/form` returned output with the supplied value, second option, random option and encoded demo. No interactive prompts. |
| Selection | Ran | `uploader test choice34 --input-file FILE --choice 1 --value-file VALUE` on `/form` returned output with the supplied value, second option, random option and encoded demo. No interactive prompts. |
| Input prompt | Ran | `uploader test choice34 --input-file FILE --choice 1 --value-file VALUE` on `/form` returned output with the supplied value, second option, random option and encoded demo. No interactive prompts. |
| Output prompt | Ran | `uploader test choice34 --input-file FILE --choice 1 --value-file VALUE` on `/form` returned output with the supplied value, second option, random option and encoded demo. No interactive prompts. |
| Base64 | Ran | `uploader test choice34 --input-file FILE --choice 1 --value-file VALUE` on `/form` returned output with the supplied value, second option, random option and encoded demo. No interactive prompts. |
| Error mapping | Ran | `uploader test error34 --file sample.png` on `/error` surfaced the mock refusal from JSON and HTTP 422. |
| Deletion link | Access | The loopback receipts did not include a deletion link. Verifying a provider's deletion endpoint needs an approved receipt and host. |
| Full JSONPath queries | Ran | `uploader test query0` selected `/files/path.png` with a compound filter. Reverse and forward slices, descendants, root comparisons, length, count, match and OR returned the same link. A 25000-item query stopped with a warning. |
| Interactive prompt windows | Ran | `shot --page Uploaders --do "press more-echo-proof" --do "press test-echo-proof" --tree` showed Title, Value and Pass. Typing into all three left only Title readable. `uploader test echo-proof --answers-stdin` returned HTTP 200 with both private answers redacted. |
| Recursive folder upload | Ran | `share folder DIR --recursive --dry-run` listed 2 pictures, 187700 bytes, skipping a link and a cycle. `--yes` returned 2 receipts. |
| Post-upload action chooser | Ran | `uploader test binary --file examples/code.png --after ask` returned five choices. `shot --page Uploaders --do "press actions-ID" --do "press after-qr"` displayed the receipt’s QR code. |
| Public profile catalog | Ran | `uploader presets` listed two profiles, both marked unverified. Neither was contacted. |
| Amazon S3 | Access | Requires a configured destination and authorization. See [storage profiles](../skills/shatter/REFERENCE.md). No provider account, DNS or access policy was changed. |
| Custom bucket domain | Access | Requires a configured destination and authorization. See [storage profiles](../skills/shatter/REFERENCE.md). No provider account, DNS or access policy was changed. |
| Signed link lifetime | Access | Requires a configured destination and authorization. See [storage profiles](../skills/shatter/REFERENCE.md). No provider account, DNS or access policy was changed. |
| R2 endpoint and auto region | Access | Requires a configured destination and authorization. See [storage profiles](../skills/shatter/REFERENCE.md). No provider account, DNS or access policy was changed. |
| Google Cloud interoperability keys | Access | Requires a configured destination and authorization. See [storage profiles](../skills/shatter/REFERENCE.md). No provider account, DNS or access policy was changed. |
| WebDAV | Access | Requires a configured destination and authorization. See [storage profiles](../skills/shatter/REFERENCE.md). No provider account, DNS or access policy was changed. |
| SFTP | Access | Requires a configured destination and authorization. See [storage profiles](../skills/shatter/REFERENCE.md). No provider account, DNS or access policy was changed. |
| Imgur account | Access | Needs a separately approved provider account. No provider-specific success inferred from SXCU support. |
| OAuth destinations | Access | Needs a separately approved provider account. No provider-specific success inferred from SXCU support. |
| Commercial hosting | Access | Needs a separately approved provider account. No provider-specific success inferred from SXCU support. |
| FTP | Ran | `uploader test ftp --file examples/code.png` returned a loopback receipt. Missing AllowInsecure was refused, a wrong password returned permission, and receipt deletion removed the upload. |
| FTPS | Ran | `uploader test ftps --file examples/code.png` refused the untrusted loopback certificate and uploaded with the test CA. `remote list explicitneed` and `remote list implicitneed` both returned a.png with TLS session reuse. Refused AUTH stopped before login. Refused PROT and plaintext data left no download. Both modes transferred 111499 bytes over TLS. |
| S3 listing | Ran | `remote list s3` returned six entries across two signed loopback pages. The continuation token included +, / and =. |
| Remote search | Ran | `remote list sftp --search CODE --sort size --desc --limit 1` found code.png. Search matched inside the current folder on all five servers. |
| Sort controls | Ran | `remote list sftp Archive --sort name --offset 12 --limit 12` returned photos 13–16 of 16. Name, Kind and Size also sort in the window. |
| Remote download | Ran | `remote download dav "Review copy.png" --out dav.png` matched the 111499-byte original, as did all five servers. A repeat conflicted. Broken pictures and dropped transfers left no file. |
| Remote folder creation | Ran | `remote mkdir ftps Proof` made the folder. Repeating returned changed false on all five loopback servers. |
| Rename | Ran | `remote rename ftp summer.png "Review copy.png"` worked. An occupied name conflicted on all five servers. FTP requires server-enforced no replacement and S3 requires conditional RenameObject. `remote rename explicit KEY hang.png` recovered after a 45-second timeout. `share delete ID --yes` used the new key and refused ambiguous names. |
| Remote image preview | Ran | `remote preview s3 code.png --out s3-small.png` wrote a 960 × 640 PNG. The same picture opened from a search in the offscreen window. |

## Launch, automation and preferences

[Command line arguments](https://getsharex.com/docs/command-line-arguments) · [Dev builds](https://getsharex.com/docs/dev-builds) · [Actions](https://getsharex.com/actions) · [Screenshots](https://getsharex.com/screenshots)

| ShareX option or action | Status | Shatter command or limit |
| --- | --- | --- |
| Silent isolated development instance | Ran | `SHATTER_WINDOW=0 tools/dev up --built` and `tools/dev status --json`. Development registers no global shortcuts. |
| Check status | Ran | `SHATTER_WINDOW=0 tools/dev up --built` and `tools/dev status --json`. Development registers no global shortcuts. |
| Read shortcuts | Ran | `keys list` returned zero registered. `keys press region FILE` opened an offscreen file selection, closed with `overlay close`. |
| File-backed shortcut | Ran | `keys list` returned zero registered. `keys press region FILE` opened an offscreen file selection, closed with `overlay close`. |
| Settings schema | Ran | `settings list`, `settings get after_select`, `settings apply '{"save_after_capture":false,"copy_after_capture":false,"toast":false,"sound":false}'` in the development home. |
| Read one key | Ran | `settings list`, `settings get after_select`, `settings apply '{"save_after_capture":false,"copy_after_capture":false,"toast":false,"sound":false}'` in the development home. |
| Apply settings together | Ran | `settings list`, `settings get after_select`, `settings apply '{"save_after_capture":false,"copy_after_capture":false,"toast":false,"sound":false}'` in the development home. |
| Task CLI alias | Ran | `examples/receipt.png -task ReadDemo` imported the receipt and ran the named workflow. |
| Hotkey assignment | Ran | The installed resident reported one registered shortcut before the test and two after a temporary workflow binding was assigned. No physical key was sent. |
| Custom workflow binding | Ran | `workflow set NAME FILE` with a hotkey registered it. `keys press workflow.NAME` ran the bound 200 × 100 file-region workflow and tagged the second capture. |
| Workflow CLI alias | Ran | `-workflow NAME` ran a configured file-region workflow and returned 200 × 100. `FILE -task NAME` imported a synthetic picture and ran the tag step. |
| Startup | Ran | `up --dry-run` reported the existing login item. `restart` gave a different PID. Launchd reported that same PID under the installed login item. A fresh user login remains unverified. |
| Notification sounds | Pending | Playback requires a hand or approval for an audible check. The installed run kept sound disabled. |
| Multiple simultaneous installed instances | Out of scope | Shatter supports one installed instance; development checkouts use isolated homes. |
| Portable configuration precedence | Out of scope | Shatter supports one installed instance and has no portable mode. |
| Per-launch shortcut suppression | Pending | `up --no-keys` and `keys list` showed `no_keys:true` and zero registered. `tray shot` hid the saved shortcut. Restart and crash recovery restored the normal mode. Verify global registration on the installed app. |
| Install development build from preferences | Out of scope | Shatter supports one installed instance and has no in-app release channel switch. |
| Registry policy for updates | Windows | Windows registry, Explorer and Windows setup switches are platform specific. Mac installation uses `tools/install`. |
| Registry upload policy | Windows | Windows registry, Explorer and Windows setup switches are platform specific. Mac installation uses `tools/install`. |
| Registry logging policy | Windows | Windows registry, Explorer and Windows setup switches are platform specific. Mac installation uses `tools/install`. |
| Registry personal path | Windows | Windows registry, Explorer and Windows setup switches are platform specific. Mac installation uses `tools/install`. |
| Explorer shell commands | Windows | Windows registry, Explorer and Windows setup switches are platform specific. Mac installation uses `tools/install`. |
| Silent installer | Windows | Windows registry, Explorer and Windows setup switches are platform specific. Mac installation uses `tools/install`. |
| Very silent installer | Windows | Windows registry, Explorer and Windows setup switches are platform specific. Mac installation uses `tools/install`. |
| Skip launch installer flag | Windows | Windows registry, Explorer and Windows setup switches are platform specific. Mac installation uses `tools/install`. |
| Installer update flag | Windows | Windows registry, Explorer and Windows setup switches are platform specific. Mac installation uses `tools/install`. |
| Remappable editor shortcuts | Ran | In Shortcuts, `press key-arrow-0` then `key 8` replaced A and kept 9. `settings set editor_shortcuts '{"pen":["a"]}'` refused the clash with Arrow by name. |
| Theme icon packs | Out of scope | Shatter uses its own macOS icon set and has no icon-pack system. |
| Menu spacing | Ran | `tray shot FILE` drew the compact menu at 488 × 708 pixels and the roomy menu at 498 × 852 pixels. Check the live status menu's spacing. |
| Sidebar spacing | Out of scope | Shatter uses title-bar tabs. Its spacing setting changes menu and window controls. |
| Custom accent | Ran | `settings set accent '#6F54C8'` and `shot --page Settings` showed the adjusted accent in light and dark. `magick compare -metric AE` found zero changed preview pixels across two accents. |
| Full UI translations | Out of scope | Shatter is translated as one product, not through per-screen language packs. |
| Cross-platform build selector | Out of scope | Shatter is a macOS app and has no platform build selector. |

## Legacy shortcut reference

[Keybinds](https://getsharex.com/docs/keybinds)

| ShareX option or action | Status | Shatter command or limit |
| --- | --- | --- |
| Press or Insert to begin | Ran | `overlay down 45 45` on a frozen file. No Insert key tested. |
| Delete a mark | Ran | `edit ID remove m2` on the mark fixture. |
| Shift+Delete all marks | Ran | `shot --page editor --do 'key shift+delete'` took two arrows to zero. `key cmd+z` restored both together. |
| Ctrl+C geometry | Ran | `overlay key cmd+c --pasteboard NAME` during a drag wrote `30 40 190 130` in points. After release use `overlay press geometry` or Shift-Command-C. |
| Ctrl+V stamp or label | Pending | Named pasteboard reads and picture stamps ran. Test the editor's physical paste gesture with a disposable clipboard. |
| Ctrl+D duplicate | Ran | `shot --page editor --do 'press layer-m1' --do 'key ctrl+d'` selected the new arrow m2 above m1. |
| Ctrl+Z and Ctrl+Y history | Ran | `edit ID undo` and `edit ID redo` on the file document. |
| Arrows to move | Ran | `overlay key right` nudged a file selection one point. Use `edit ID move MARK DX DY` for a mark. |
| Ctrl+arrows lower corner | Ran | `overlay key down --control` grew the selection by one point. |
| Alt+arrows upper corner | Ran | `overlay key left --option --shift` moved the left edge ten points. |
| Shift+arrows larger move | Ran | `overlay key right --shift` moved the file rectangle ten points. |
| Home to top | Ran | `edit ID order m2 front`, `back`, `up` and `down` all changed the stack. |
| End to bottom | Ran | `edit ID order m2 front`, `back`, `up` and `down` all changed the stack. |
| Page Up one layer | Ran | `edit ID order m2 front`, `back`, `up` and `down` all changed the stack. |
| Page Down one layer | Ran | `edit ID order m2 front`, `back`, `up` and `down` all changed the stack. |
| Wheel to size the loupe | Ran | `overlay wheel 3` changed 13 columns to 19 in a file overlay. Hardware input is unverified. |
| Ctrl to draw over existing shapes | Ran | In Select, `overlay drag 90 292 330 350 --command` drew the last tool over a redaction and returned to Select. `overlay click 300 317 --button right` removed just the new mark. |
| Release or Insert to finish | Ran | `overlay up 230 170` after down and move produced 185 × 125. |
| Right button or Delete during a drag | Ran | `overlay key delete` restored the previous area and its redaction. Releasing a canceled quick drag kept the overlay open. Right-click during the drag uses the same action. Physical gestures remain unchecked. |
| Ctrl-drag reposition | Ran | `overlay key space` during a drag, move and `overlay key space-up` translated a 270 × 270 selection without resizing it. |
| Shift-drag equal dimensions | Ran | `overlay key square` then dragged a 270 × 270 square on a file. |
| Alt-drag preset snap | Ran | After `overlay size save`, `overlay drag 400 422 490 500 --option` snapped to 740 × 290 at 400,422. |
| Click to select a mark | Ran | In the installed editor, `window click` hit the rectangle's edge. The next drag moved the existing mark. |
| Drag a selected mark | Ran | A 19 × 20 point virtual drag moved the existing rectangle from about (508, 177) to (537, 207) in image pixels. |
| Right-click mark removal | Ran | With `editor_right_delete` on, `shot --page editor --do 'click 558 221 right'` removed m2 and left m1. |
| Escape or secondary click to dismiss | Ran | `overlay key escape` ended the offscreen session. A subsequent `overlay close` returned unchanged. |
| Tab or middle click to toggle tools | Ran | `overlay key tab` switched Redact to Select. `overlay click 300 300 --button middle` restored Redact. During a quick drag Tab still switched release behavior. |
| Space for all displays | Ran | `overlay key space` captured 1200 × 800 across two simulated displays on dashboard.png. |
| Number for one display | Ran | `overlay key 1` captured 600 × 800 at x 0. Key 3 returned `not-found` on a two-display file. |
| Tilde for active display | Ran | `overlay move 811 261` then `overlay key tilde` captured 600 × 800 at x 600 on a two-display file. |
| Return or double click for several areas | Ran | Two offscreen selections joined on virtual Return into one 430 × 180 capture with the alpha mask retained. Physical double-click remains unchecked. |
| Middle-button pan | Ran | At 720 × 500 and 125%, `shot --do 'key cmd+=' --do 'drag 320 261 390 300 middle'` moved the arrow tip right by 51 points without changing tools. |
| Ctrl-wheel anchored zoom | Ran | A virtual Control-wheel on the installed editor kept the test marker centered at (1517, 848) as it grew from 53 to 67 pixels. No physical wheel input was sent. |
| Ctrl+plus to enlarge | Ran | The installed editor's `window key cmd+=` enlarged the image to 125%. |
| Ctrl+minus to shrink | Ran | The installed editor accepted `window key cmd+-` and zoomed down. |
| Ctrl+0 reset | Ran | The installed editor's `window key cmd+0` restored Fit. |
| Ctrl+Alt+0 fit | Ran | Fit is the installed editor's `cmd+0` action. The accessibility tree read Fit after invoking it. |
| Enter to continue | Ran | `workflow next RUN` and `shot FILE --page workflows --do 'key return'` completed the waiting step and reached the next prompt. |
| Space or secondary click to skip | Ran | `workflow skip RUN` and offscreen `shot --do 'key space'` and `shot --do 'click 555 150 right'` each advanced with the skipped step unchanged. |
| Escape to stop workflow | Ran | `workflow stop RUN` and offscreen `shot --do 'key escape'` stopped at the waiting step and preserved earlier tags. A command stop also ended the running program and its child. |
| Ctrl+S write | Ran | `save latest --folder DIR --pattern '%yy-%i{4}'` and `export latest --out FILE.png` wrote new files. |
| Ctrl+Shift+S choose path | Ran | `save latest --folder DIR --pattern '%yy-%i{4}'` and `export latest --out FILE.png` wrote new files. |
| Ctrl+C image | Ran | `clipboard write latest --pasteboard NAME` used an isolated board. |
| Ctrl+U send | Ran | `share latest --uploader localdemo` reached the local mock host only. |
| Ctrl+P paper output | Access | `print FILE --yes --dry-run` validated a fixture without sending it. Paper output requires an approved printer run. |
| M select | Ran | `overlay tool select` on a file. The shared Mac selection key is V. |
| O outlined text | Ran | `edit latest add text --x 90 --y 240 --text Test --outline --size 80`. |
| T backed text | Ran | `edit latest add text --x 350 --y 240 --text Fill --fill '#FFFFFF' --size 80`. |
| C crop | Ran | `edit ID crop 60 70 400 230`. |
| X strip removal | Ran | `edit latest add cut --y 270 --h 20 --edge straight`. X is a cover in the Mac editor. |
| Pin primary drag | Ran | `pin set ID --x 20 --y 10 --zoom 0.8 --opacity 0.75 --hidden` changed hidden pin state. The Mac fade modifier is Option. |
| Pin wheel or plus and minus | Ran | `pin wheel ID 1` grew a hidden 600 × 400 pin to 660 × 440 at a ten percent step. Hardware input remains unverified. |
| Pin Ctrl-wheel fade | Ran | `pin wheel ID -2 --option` faded a hidden pin to 90 percent at a five percent step. Hardware input remains unverified. |
| Pin Escape or secondary click | Ran | `pin close ID` closed a hidden pin. No physical click. |
| Pin middle-button reset | Ran | `pin reset ID` restored 100 percent. Hardware input was excluded. |
| Pin Ctrl+C | Pending | macOS uses Command-C on a clicked pin from the capture preview. `pin copy ID --pasteboard NAME` copied the full picture from a hidden command pin with `key:false`. Verify keyboard input and focus return on the installed app. |
| Pin double-click collapse | Ran | `pin collapse ID` and `pin expand ID` exercised the two thumbnail states without physical input. |
| R tool, rect | Ran | `edit ID apply examples/marks.json` rendered `m8`. See [mark controls](edit.md). |
| E tool, ellipse | Ran | `edit ID apply examples/marks.json` rendered `m9`. See [mark controls](edit.md). |
| F tool, pen | Ran | `edit ID apply examples/marks.json` rendered `m7`. See [mark controls](edit.md). |
| L tool, line | Ran | `edit ID apply examples/marks.json` rendered `m12`. See [mark controls](edit.md). |
| A tool, arrow | Ran | `edit ID apply examples/marks.json` rendered `m14`. See [mark controls](edit.md). |
| S tool, callout | Ran | `edit ID apply examples/marks.json` rendered `m13`. See [mark controls](edit.md). |
| I tool, step | Ran | `edit ID apply examples/marks.json` rendered `m10`. See [mark controls](edit.md). |
| B tool, blur | Ran | `edit ID apply examples/marks.json` rendered `m4`. See [mark controls](edit.md). |
| P tool, pixelate | Ran | `edit ID apply examples/marks.json` rendered `m3`. See [mark controls](edit.md). |
| H tool, marker | Ran | `edit ID apply examples/marks.json` rendered `m6`. See [mark controls](edit.md). |

## Published gallery by screen

[Screenshots](https://getsharex.com/screenshots)

| ShareX option or action | Status | Shatter command or limit |
| --- | --- | --- |
| 01 Library | Ran | `tray press library` opened the installed Library with foreground focus preserved. The accessibility tree reported the Library and its synthetic tile. |
| 02 Context actions | Ran | A virtual secondary click on the synthetic Library tile opened its menu. Selecting Tag from that offscreen menu opened the Tag name field. |
| 03 Capture choices | Ran | `tray state` and `tray shot FILE` showed area, screen and last selection. No capture performed. |
| 04 Send choices | Ran | `system share ID` enumerated eight installed services. The Uploaders confirmation showed Upload and Cancel without making a request. |
| 05 Send clipboard image | Ran | A named pasteboard image went through `clipboard read --out FILE` and `uploader test ID --file FILE`. The loopback receiver got the exact PNG. |
| 06 Tools collection | Ran | `tray shot FILE --menu tools` listed Open Tools, text, pointer highlight and display test. `tray press text FILE` opened the text selection offscreen. `window show tools --dry-run` and `shot FILE --page Tools` passed with the #48 page in place. |
| 07 Color conversion | Ran | `color convert '#087D3D'`. |
| 08 Display eyedropper | Ran | `color X Y` read an opaque screen point on the installed app. Transparent screen pixels returned a named refusal. |
| 09 Video export | Ran | `video render FILE --mute --width 320 --out export.mp4` on generated frames. |
| 10 Picture marks | Ran | `edit ID apply examples/marks.json` then `export ID --out FILE.png`. |
| 11 Effects panel | Ran | `effects sheet FILE --out effects.png` rendered the samples. |
| 12 Sheet composer | Ran | `combine A B C --direction horizontal --wrap 2 --out rows.png` exercised the layout. |
| 13 Follow-up tasks | Ran | `workflow check ReadDemo` then `workflow run ReadDemo FILE` executed a read step. |
| 14 After sending | Ran | `share finish ID --after markdown --pasteboard shatter40` copied a Markdown link. HTML and plain copies read back correctly. QR produced a 312 × 312 PNG. Open refused without explicit focus. |
| 15 Imgur profile | Access | Provider setup requires account access. No credentials used. |
| 16 S3 profile | Access | Provider setup requires account access. No credentials used. |
| 17 Uploader profile | Ran | `uploader show json34` and `uploader test json34 --file sample.png` used loopback. |
| 18 General preferences | Ran | `settings list` and `settings get after_select` read local settings. |
| 19 Theme view | Ran | `shot FILE --page Settings --size 1120x3670 --scale 1` drew all groups in light compact mode, including Theme. |
| 20 Alternate theme view | Ran | `settings set appearance dark` and `shot FILE --page Settings --size 1120x4400 --scale 1` drew all groups in dark roomy mode. |
| 21 Notification settings | Ran | `settings apply '{"toast":false,"sound":false}'` kept file runs quiet. |
| 22 Image settings | Ran | `image formats` listed encoders. Per-format settings are compared above. |
| 23 Capture defaults | Ran | `settings apply '{"copy_after_capture":false,"save_after_capture":false}'` in development. |
| 24 Selection behavior | Ran | `overlay open FILE --after-select adjust` kept the selected rectangle adjustable. |
| 25 Recording defaults | Ran | `record start --sample --duration 1 --no-controls --wait` used default size 640 × 360, 30 fps and H.264 with no audio. The legacy preferences screen has no matched readback. |
| 26 Recording details | Ran | Live `record status` reported active, paused and idle states, duration and frame counts. A separately rendered control image showed the active controls. |
| 27 Shortcut table | Ran | `keys list` was inspected in development with no registrations. |
| 28 Capture log | Ran | `history list` and `history search tag:demo`. |
| 29 Picture grid | Ran | An offscreen library render from the installed app showed a synthetic capture tile at 2240 × 1520. The tile also opened from the real Library window. |

## Published action recipes

[Actions](https://getsharex.com/actions)

| ShareX option or action | Status | Shatter command or limit |
| --- | --- | --- |
| WebP quality 75 | Ran | `image convert FILE --quality 75 --out act.webp` returned WebP and 22,806 bytes. |
| Palette-quantized PNG | Ran | `image convert FILE --out FILE.png --png-colors 32 --dither` wrote an indexed PNG with 32 PLTE entries. Dither changed the indexed pixels. |
| Lossless PNG optimization | Ran | `image convert FILE --optimize-png --out act.png` gave 55,784 bytes and no changed pixels. |
| JPEG at 90 | Ran | `image convert FILE --quality 90 --out act90.jpg` and quality 85 returned 114,156 and 109,744 bytes. External engines and exact chroma settings are separate. |
| JPEG at 85 | Ran | `image convert FILE --quality 90 --out act90.jpg` and quality 85 returned 114,156 and 109,744 bytes. External engines and exact chroma settings are separate. |
| AVC conversion | Ran | `video render FILE --mute --width 320 --out export.mp4`. File conversion only. Encoder flags and AAC settings differ. |
| HEVC transcoding preset | Ran | `video convert latest --preset hevc --out covered-hevc.mp4` used Apple’s encoder. FFprobe reported hvc1 and AAC. |
| VP8 with Vorbis | Ran | `video convert latest --preset vp8-vorbis --out covered.webm` wrote both tracks, verified with FFprobe. |
| VP9 with Vorbis | Ran | `video convert latest --preset vp9-vorbis --two-pass --out covered.mkv` wrote both tracks, verified with FFprobe. |
| AV1 with Opus | Ran | `video convert latest --preset av1-opus --out covered-av1.webm` wrote both tracks, verified with FFprobe. |
| Xvid with MP3 | Ran | `video convert latest --preset xvid-mp3 --out covered.avi` used FFmpeg’s MPEG-4 Part 2 encoder with XVID tag and MP3 audio. |
| Animated GIF recipe | Ran | `video gif FILE --fps 8 --width 260 --out short.gif`, `video webp FILE --fps 6 --width 280 --out short.webp` or `video apng`. These exercise the output types. |
| Animated WebP recipe | Ran | `video gif FILE --fps 8 --width 260 --out short.gif`, `video webp FILE --fps 6 --width 280 --out short.webp` or `video apng`. These exercise the output types. |
| Animated PNG recipe | Ran | `video gif FILE --fps 8 --width 260 --out short.gif`, `video webp FILE --fps 6 --width 280 --out short.webp` or `video apng`. These exercise the output types. |
| Generic ZIP compression | Ran | `archive DIR FILE --out FILE.zip` and an approved `file.archive` workflow step wrote ZIPs. Python and bsdtar read the payloads. Links were omitted and an existing output was refused. |
| Generic 7z compression | Ran | `archive DIR FILE --out FILE.7z` used installed 7zz. bsdtar listed the members and read both files with matching contents. The symlink was omitted. |

## Published effect examples

The [preset gallery](https://getsharex.com/image-effects) lists 57 packages. These are the visible examples in gallery order. All 57 would require an SXIE importer for direct use. The equivalents below are starting tools for original work. No package, artwork or branded replica was used. These examples repeat the import gap and do not add 57 more gaps to the count.

| # | Example | Available starting point |
| ---: | --- | --- |
| 1 | Region capture | File-backed region selection |
| 2 | macOS Big Sur | Canvas and a supplied background |
| 3 | Background gradient | Gradient backdrop |
| 4 | Windows 11 taskbar | Canvas and a supplied background |
| 5 | Gold waves border | Border, rounded corners and canvas |
| 6 | Crimson border | Border, rounded corners and canvas |
| 7 | Snow 2 | Seeded particles and individual emoji marks |
| 8 | Mac OS 9 | Canvas and a supplied background |
| 9 | Windows 3.1 | Canvas and a supplied background |
| 10 | Sunset glow | Glow, opacity and shadow |
| 11 | Neon rainbow glow | Glow, opacity and shadow |
| 12 | Bloody border | Border, rounded corners and canvas |
| 13 | Twitch live | Custom sequence or a supplied image |
| 14 | Steam chat | Custom sequence or a supplied image |
| 15 | Candy cane border | Border, rounded corners and canvas |
| 16 | screenshot] | Custom sequence or a supplied image |
| 17 | Simple green border | Border, rounded corners and canvas |
| 18 | Green glow | Glow, opacity and shadow |
| 19 | Discord spoiler | Blur or opaque redaction |
| 20 | Windows 11 | Canvas and a supplied background |
| 21 | screenshot] | Custom sequence or a supplied image |
| 22 | Fake cursor | Editable cursor mark |
| 23 | Discord particles | Seeded particles and individual emoji marks |
| 24 | Discord border | Border, rounded corners and canvas |
| 25 | screenshot] | Custom sequence or a supplied image |
| 26 | screenshot] | Custom sequence or a supplied image |
| 27 | Silver border | Border, rounded corners and canvas |
| 28 | Gold border | Border, rounded corners and canvas |
| 29 | Minecraft grass | Custom sequence or a supplied image |
| 30 | screenshot] | Custom sequence or a supplied image |
| 31 | screenshot] | Custom sequence or a supplied image |
| 32 | Windows Vista Basic | Canvas and a supplied background |
| 33 | CRT screen | RGB separation and color adjustments |
| 34 | CRT terminal | RGB separation and color adjustments |
| 35 | ShareX border curly | Border, rounded corners and canvas |
| 36 | ShareX corners | Border, rounded corners and canvas |
| 37 | screenshot] | Custom sequence or a supplied image |
| 38 | screenshot] | Custom sequence or a supplied image |
| 39 | Discord window | Custom sequence or a supplied image |
| 40 | Windows 10 | Canvas and a supplied background |
| 41 | RTX OFF | Custom sequence or a supplied image |
| 42 | RTX ON | Custom sequence or a supplied image |
| 43 | Super Mario Bros. 3 | Custom sequence or a supplied image |
| 44 | ShareX border circle | Border, rounded corners and canvas |
| 45 | ShareX border rectangle 2 | Border, rounded corners and canvas |
| 46 | ShareX border rectangle | Border, rounded corners and canvas |
| 47 | ShareX border rounded 3 | Border, rounded corners and canvas |
| 48 | ShareX border rounded 2 | Border, rounded corners and canvas |
| 49 | ShareX border rounded | Border, rounded corners and canvas |
| 50 | Activate Windows | Canvas and a supplied background |
| 51 | Fake hair | Custom sequence or a supplied image |
| 52 | Discord video play | Custom sequence or a supplied image |
| 53 | Blob emoji bomb | Seeded particles and individual emoji marks |
| 54 | Wumpus confetti | Seeded particles and individual emoji marks |
| 55 | Windows XP | Canvas and a supplied background |
| 56 | Windows Vista | Canvas and a supplied background |
| 57 | Windows 98 | Canvas and a supplied background |

## Public demonstration posts

The [release page](https://getsharex.com/changelog) links to 65 distinct public posts, including the site notice. The public embed text was checked for each one. The links below identify the originals. Status refers only to the behavior described in text. The posts repeat topics covered above and are counted separately. There were no embedded video players in the fetched guide HTML. Individual frames, screenshots and audio were not reviewed.

| Post | Status | Described behavior |
| --- | --- | --- |
| [Post 1](https://x.com/ShareX/status/2124036420159369578) | Note | Classic release notice |
| [Post 2](https://x.com/ShareX/status/2120342150281937144) | Ran | Local OCR via `text`. The Mac language list differs. |
| [Post 3](https://x.com/ShareX/status/2118463384874279315) | Ran | WebP via `image convert` |
| [Post 4](https://x.com/ShareX/status/2116491626273280239) | Out of scope | Layered photo editor. Shatter is a capture app. |
| [Post 5](https://x.com/ShareX/status/2115021425107202191) | Ran | Local statistics and PNG via `history stats today --out counts.png` |
| [Post 6](https://x.com/ShareX/status/2108596557125910733) | Ran | `record setup --sample` and `record press KEY` changed area, sound, microphone, countdown, frame rate, format and highlight. `record shot` showed MP4, GIF and M4A controls. Start produced one MP4 with both generated audio tracks. |
| [Post 7](https://x.com/ShareX/status/2107940507393613826) | Access | Camera overlay needs consent |
| [Post 8](https://x.com/ShareX/status/2107861375238434984) | Ran | `effects sheet examples/dashboard.png` rendered a CRT sample with scanlines. |
| [Post 9](https://x.com/ShareX/status/2107454339803414603) | Access | Simultaneous system and microphone audio needs consent |
| [Post 10](https://x.com/ShareX/status/2105598038114746418) | Ran | GIF ranges via `video trim` |
| [Post 11](https://x.com/ShareX/status/2105296998295380345) | Ran | `shot --page Settings --do 'press setting-appearance' --do 'press choose-appearance-dark'` switched the saved theme from Settings. |
| [Post 12](https://x.com/ShareX/status/2102223097982066712) | Access | Storage operations require servers and credentials |
| [Post 13](https://x.com/ShareX/status/2101522182975193434) | Ran | Batch resize, conversion and watermark via `resize` and `effects batch` |
| [Post 14](https://x.com/ShareX/status/2100333297788129433) | Ran | `settings set tray_hidden '["monitor","share-last"]'` removed Test Display and Share Last Capture from `tray state`. Pressing Test Display in the Settings list restored it. |
| [Post 15](https://x.com/ShareX/status/2099996175860461577) | Ran | `settings set record_highlight true` added a visible halo to the generated MP4 without a per-take switch. |
| [Post 16](https://x.com/ShareX/status/2096602597134110879) | Ran | Time selection via `video trim` |
| [Post 17](https://x.com/ShareX/status/2093938295751291024) | Ran | `network status` showed an outage followed by a reconnection when a loopback listener stopped and restarted. |
| [Post 18](https://x.com/ShareX/status/2091345454017503610) | Note | Anniversary |
| [Post 19](https://x.com/ShareX/status/2086892296524415378) | Ran | `overlay press fit-content` trimmed a plain margin. The next press restored the dragged rectangle. |
| [Post 20](https://x.com/ShareX/status/2072210469838864497) | Note | Milestone |
| [Post 21](https://x.com/ShareX/status/2070997583984492789) | Ran | Foreground isolation via `cutout` |
| [Post 22](https://x.com/ShareX/status/2069905786566770876) | Ran | Comparison via `compare` |
| [Post 23](https://x.com/ShareX/status/2069111712028979210) | Ran | `press up-2` reordered Arrow in Arrange tools. `press key-arrow-1` and `key 9` added a shortcut that worked on reopening. |
| [Post 24](https://x.com/ShareX/status/2061155932155895879) | Ran | `shot --page editor --do 'key \'` hid the rail, action bar and inspector. `press show-tools` restored them. |
| [Post 25](https://x.com/ShareX/status/2060915206973276617) | Pending | No rotation gesture was sent to the installed editor. This still needs an interactive check. |
| [Post 26](https://x.com/ShareX/status/2057462804118995010) | Ran | `settings set accent '#6F54C8'` and `shot --page Settings` showed the custom accent in both themes. |
| [Post 27](https://x.com/ShareX/status/2051684934868234331) | Out of scope | Shatter has one editor. |
| [Post 28](https://x.com/ShareX/status/2051268896234029473) | Ran | `press layer-m1`, `drag 614 297 561 244`, `press arrow-classic` and `press arrow-open` set a bend at (709,129) with endpoints fixed at (966,154) and (614,266). |
| [Post 29](https://x.com/ShareX/status/2041953520706875831) | Ran | Platform glyph via `edit ID add emoji`. No Windows artwork. |
| [Post 30](https://x.com/ShareX/status/1972233757844525370) | Ran | Spotlight via `overlay tool spotlight` |
| [Post 31](https://x.com/ShareX/status/1954367725108609092) | Ran | `history folder examples --dry-run` found six and left history empty. `history progress` reported 12 of 32 during a second folder import. All 32 succeeded. |
| [Post 32](https://x.com/ShareX/status/1948417914949763484) | Ran | A virtual secondary click and offscreen menu selection opened the Tag name field on a synthetic Library tile. |
| [Post 33](https://x.com/ShareX/status/1944475051455369299) | Ran | Favorite via `history tag latest favorite` |
| [Post 34](https://x.com/ShareX/status/1942946957145563286) | Ran | `history edit latest --title Lighthouse --source Studio --notes "Notes for review"` updated all three fields. Search found one match. |
| [Post 35](https://x.com/ShareX/status/1938432188464152825) | Note | Distribution packaging |
| [Post 36](https://x.com/ShareX/status/1933237028709179609) | Pending | `settings set hide_desktop_icons true` excludes Finder desktop windows from the display filter. Check an installed recording with an ordinary Finder window open. |
| [Post 37](https://x.com/ShareX/status/1927066634470011177) | Pending | A cropped area from an independently captured live window returned the fixture QR. A direct desktop selection still needs an unobstructed target. |
| [Post 38](https://x.com/ShareX/status/1920392978343833909) | Ran | Read via `metadata` and re-encode via `image convert` |
| [Post 39](https://x.com/ShareX/status/1918243985883029785) | Pending | Scrollbar contrast needs a visual check on the dark Library while scrolling. |
| [Post 40](https://x.com/ShareX/status/1868484159284392302) | Note | Obsolete profile syntax |
| [Post 41](https://x.com/ShareX/status/1809810873847828676) | Ran | `sound render --action ACTION WAV` wrote a separate result for capture, copy, share and error. The four selections returned custom, confirm, refuse and refuse in the sample. Choosing None muted the error cue without writing a file. |
| [Post 42](https://x.com/ShareX/status/1739498279048536202) | Pending | The installed app joined 14 frames from a self-scrolling window by command. The interactive scrolling controls still need a hand. |
| [Post 43](https://x.com/ShareX/status/1739156529612198280) | Pending | `codes make` and `codes read` ran by command. A dedicated QR-controls window was not exercised. |
| [Post 44](https://x.com/ShareX/status/1738778687363833873) | Pending | Capture options were verified by command. A matching recorder preferences screen remains unchecked. |
| [Post 45](https://x.com/ShareX/status/1738465768424010021) | Pending | Hash results, progress and cancellation have command evidence. The interactive hash-result controls remain unchecked. |
| [Post 46](https://x.com/ShareX/status/1737300998865961232) | Pending | `inspect ID` reported known fixture bounds, process and title. A separate inspection panel was not exercised. |
| [Post 47](https://x.com/ShareX/status/1730456717182259618) | Ran | `effects apply FILE` with particles seed 39 and bleed 30 produced a 1260 × 860 output. |
| [Post 48](https://x.com/ShareX/status/1711255752470405319) | Ran | Pin adjustment via `pin set` on a hidden fixture |
| [Post 49](https://x.com/ShareX/status/1703405451755348381) | Windows | Desktop Duplication with NVIDIA encoding |
| [Post 50](https://x.com/ShareX/status/1703405447821009408) | Windows | GPU path specific to Windows |
| [Post 51](https://x.com/ShareX/status/1566471627000479745) | Ran | `record pause`, `record move 120 70` and `record resume` changed the sample crop under the same recording ID. Drag the outline on the installed app to check physical movement. |
| [Post 52](https://x.com/ShareX/status/1566154367887183873) | Ran | Live window recording paused at nine frames, held that count, resumed, and finished at 17 frames. |
| [Post 53](https://x.com/ShareX/status/1558720652768694273) | Ran | `shot FILE --page Settings --do 'press settings-search' --do 'type Theme' --do 'press setting-appearance' --do 'press choose-appearance-light'` switched the dark window to light at 720 × 500. `settings get appearance` returned light. Check the installed window with System appearance. |
| [Post 54](https://x.com/ShareX/status/1553798642523316224) | Pending | `shot FILE --page Settings --do 'press settings-search' --do 'type Capture area shortcut' --do 'press setting-hotkey_region' --do 'key cmd+shift+8'` saved ⇧⌘8. After a duplicate, Change shortcut accepted ⇧⌘9 for Capture screen. `keys list` confirmed both with zero global registrations in development. Real macOS shortcut conflicts still need an installed check. |
| [Post 55](https://x.com/ShareX/status/1552138814973480962) | Pending | A visible pin opened by command and the corner preview created a pin. Every listed source surface still needs individual verification. |
| [Post 56](https://x.com/ShareX/status/1550406179003813894) | Ran | Pin via `pin open --hidden` |
| [Post 57](https://x.com/ShareX/status/1428506941777715201) | Ran | Basic glow via `effects sheet`. Gradient controls differ. |
| [Post 58](https://x.com/ShareX/status/1404424993660936193) | Pending | Multiple images can be combined by command. Quick combine from a Library multi-selection remains unchecked. |
| [Post 59](https://x.com/ShareX/status/1300199776126996481) | Note | Community gallery |
| [Post 60](https://x.com/ShareX/status/1295347012775358465) | Access | Verify paste into another application |
| [Post 61](https://x.com/ShareX/status/1289192041398726659) | Ran | `effects preset pack` and `effects preset unpack` moved a lookup table and two pictures between isolated homes. The renders matched byte for byte. |
| [Post 62](https://x.com/ShareX/status/1288114777181437956) | Ran | `shot --page Editor` opened a named gradient preset, added a fourth stop at 65%, and showed its controls offscreen. |
| [Post 63](https://x.com/ShareX/status/1285734759251968001) | Ran | Draw text via `effects apply` |
| [Post 64](https://x.com/ShareX/status/1239899819910541313) | Ran | Repair via `overlay tool erase`. Use opaque redaction for secrets. |
| [Post 65](https://x.com/ShareX/status/1207023568854360066) | Ran | `effects apply FILE` used `scatter-images` with seed 71 and six placements. The packed preset produced the same pixels in another home. |

## Additional choices from release notes

[Changelog](https://getsharex.com/changelog)

| ShareX option or action | Status | Shatter command or limit |
| --- | --- | --- |
| Camera overlay | Access | Camera permission and explicit consent are required. No camera was used. |
| Restart recording | Ran | `record start --sample --countdown 1`, `record restart` and `record status` showed a new ID and countdown. `record discard ID` rejected a stale ID. Restored a discarded MP4 and GIF from Trash. |
| Move paused area | Ran | `record start --sample --area 0 0 448 270 --fps 15 --clicks --duration 4`, pause, `record move 120 70` and resume kept one 448 × 270 file with 60 decoded frames in 4 seconds. Repeating the move returned unchanged. |
| Timer visibility switch | Ran | `settings apply` with `record_timer` false hid elapsed time in `record shot` and kept the countdown. Reset to true showed 0:00. |
| Button label switch | Ran | `record_labels` true showed Sound, Mic and Highlight on the setup bar, Pause and Stop during recording, then Restart, Trash, Resume and Stop when paused. Verified in light and dark `record shot` pictures. |
| Automatic codec fallback | Ran | `record start --sample --codec av1 --duration 1 --out codec.mp4` reported fallback to HEVC. `ffprobe` decoded 30 HEVC frames. |
| GIF palette selection | Ran | `video gif FILE --colors 16 --palette adaptive --out FILE.gif` limited colors across the animation. Gray palettes of two, four and eight colors decoded as requested. `record start --sample --gif --colors 32` also ran. |
| Dither mode | Ran | `video gif FILE --colors 16 --dither none` wrote 69,203 bytes versus 82,662 with `ordered`. The Export GIF bar also switches dithering. |
| Two-pass recording | Ran | `video convert latest --two-pass --out covered.mkv` encoded a finished clip in two passes. `video convert status run35` reported pass 2 during a separate conversion. The second pass requires a completed recording. |
| Audio-only capture | Ran | `record start --sample --audio-only --duration 2 --out take.m4a` wrote one 48 kHz stereo AAC track and no video. Live sound remains unverified. |
| Opus audio | Ran | `video convert latest --out sound.opus` wrote Opus in Ogg. `--preset av1-opus` also produced Opus in WebM. |
| Preflight device menu | Ran | `tray shot FILE` showed Record Screen with Sound. `tray press record-audio` and `record inputs` found one default input. `record start --microphone-id ID --system-audio --dry-run` selected both. No audio was recorded. Physical menu choice needs a live check. |
| Hide desktop icons | Pending | `hide_desktop_icons` also applies to display captures and frozen selections. Check icons against the installed app. |
| Capture crosshair setting | Ran | `overlay key c` extended the guide lines for this overlay. See `overlay shot FILE`. |
| Restrict cursor to monitor | Pending | `settings set overlay_restrict_pointer true` clamped `overlay move 34 360` to x 600 on the right file display. Close cleared the limit. Verify physical confinement and release on the installed app. |
| Region FPS cap | Pending | `settings set overlay_fps 24` read back 24 in `overlay state`, 241 returned `usage`. Measure live redraws on the installed app. |
| Per-tool magnifier size | Ran | `overlay wheel 1 --option` changed capture cells to 12 points. The picker kept 10. Choices last for this overlay. |
| Per-tool magnifier pixel count | Ran | `overlay wheel 3`, then `overlay mode picker` and `overlay wheel -2` gave 19 and 9 columns respectively. |
| Selection animation switch | Pending | `settings set overlay_animation false` read back false in `overlay state`. Verify the opening and capture transitions live. |
| Region dim strength | Ran | `overlay wheel 3 --shift` changed the surrounding shade from 40 to 55 percent. Increase Contrast sets a 54 percent minimum. |
| Active monitor toolbar following | Ran | With `overlay_follow_pointer` on, `overlay move 220 225` then `overlay move 811 261` moved the only toolbar from x 198 to 798 in `overlay shot` on a split file. |
| Scroll to top before start | Pending | `settings get scroll_top_first` reported a false default. `scroll start --file FILE --height 180 --top --dry-run` reported the option without touching the screen. Verify a supported area with existing Accessibility access on the installed app. |
| Scrolling start delay | Ran | `scroll start --file examples/dashboard.png --height 500 --delay-ms 1100` began with zero frames. Stopping a second run during its delay cancelled it. |
| Scroll amount | Ran | `--amount 180` took three 500-row samples of the 800-row picture. The joined page matched every pixel. Automatic wheel input still needs access. |
| Scroll interval | Ran | `--interval-ms 400` sampled once, twice and then three times after the delay. The third frame finished the file run. |
| Ignored bottom edge setting | Ran | `stitch A B --ignore-bottom 35` excluded different footers and produced a pixel-exact 600 × 685 page. The same flag on `scroll start --file` gave 1200 × 765. |
| Live preview panning | Ran | `scroll pan 250` moved the generated capture preview from 42.84 to 292.84 points. Offscreen pictures showed different frames. Verify pointer dragging on the installed app. |
| Toolbar lock | Ran | `press editor_locked` in Arrange tools locked the top rail. `drag 19 116 440 732` left `editor_edge` at top. |
| Insert picture below | Ran | `edit latest insert below skew.png` added a 480 × 340 image at (0,200) and grew a 300 × 200 canvas to 480 × 540. |
| Insert picture to the right | Ran | `edit latest insert right margins.png` placed a 300 × 200 image at (480,0). Export gave 780 × 540. |
| Font search | Ran | `press fonts`, `type menl` and `press font-menlo` on text m3 saved Menlo. `edit latest show` returned that font. |
| Step tail | Ran | `edit latest apply MARKS.json` on the [#38 sample](https://github.com/wlkr-si/shatter/issues/38) → m10 pointed from (127,629) to (228,547). |
| Gradient lettering | Ran | `edit latest apply MARKS.json` on the [#38 sample](https://github.com/wlkr-si/shatter/issues/38) → m3 used three colors across the title and m4 shaded down the column. |
| Sawtooth cut | Ran | `edit latest apply MARKS.json` on the [#38 sample](https://github.com/wlkr-si/shatter/issues/38) → m9 removed 30 rows and drew a zigzag seam, leaving 1200 × 770. |
| Favorite effects | Ran | `effects preset favorite NAME on` persisted across rename and limited `effects preset random 39 --favorites` to Studio colors. |
| Classic arrow selector | Ran | `edit latest apply MARKS.json` on the [#38 sample](https://github.com/wlkr-si/shatter/issues/38) → m11 and m14 drew classic shafts with open and filled heads next to tapered arrows. |
| Shadow per-mark offsets | Ran | `edit latest apply MARKS.json` on the [#38 sample](https://github.com/wlkr-si/shatter/issues/38) → m5 cast a blue shadow 12 px right and 14 px down with blur 2. |
| Sticker browser | Ran | `stickers add NAME FILE` and `stickers list` share a folder with the editor’s Picture tool. Saving and selecting a sticker offscreen produced an editable picture mark. |
| Individual gradient stop positions | Ran | `effects apply FILE` rendered stops at 0, 0.3 and 1 to a 1200 × 800 PNG. |
| Reverse stops | Ran | `effects apply FILE` rendered the three-stop gradient with `reverse:true`. |
| Interpolation choice | Ran | `effects apply FILE --effects '[{"kind":"gradient-map","space":"linear-srgb","stops":[[0,"#30445C"],[0.5,"#96D0BF"],[1,"#FFE7AC"]]}' --out gradient.png` rendered a three-stop gradient. |
| Compositing mode | Ran | `effects apply FILE` rendered the three-stop gradient using `multiply`. |
| Auto-crop padding | Ran | `effects sheet examples/dashboard.png --out adjustments.png` rendered a labeled sample on the 1284 × 2730 sheet. |
| Pixelation border | Ran | `effects sheet examples/dashboard.png --out adjustments.png` rendered a labeled sample on the 1284 × 2730 sheet. |
| Particles beyond edge | Ran | `effects apply FILE` with particles seed 39 and bleed 30 added 30 pixels on each side. Repeat output matched byte for byte. |
| Tile effect | Ran | `effects sheet examples/dashboard.png --out adjustments.png` rendered a labeled sample on the 1284 × 2730 sheet. |
| Slice effect | Ran | `effects apply FILE` with `slice` seed 39 and particles seed 39 produced byte-identical repeats. |
| Random watermark | Ran | `effects apply FILE` used `random-watermark` with seed 39 and two pictures. The packed preset produced the same pixels in another home. |
| Multicolor border | Ran | `effects sheet examples/dashboard.png --out adjustments.png` rendered a labeled sample on the 1284 × 2730 sheet. |
| Selective color palette | Ran | `effects apply FILE --effects '[{"kind":"palette","colors":5}]' --out OUT.png` produced five colors. Two and sixteen colors also matched the requested count, with alpha preserved. |
| JPEG chroma subsampling | Ran | `image convert FILE --out FILE.jpg --jpeg-chroma 4:4:4|4:2:2|4:2:0` with installed ffmpeg yielded yuvj444p, yuvj422p and yuvj420p in ffprobe. An explicit ffmpeg_path worked and a missing executable returned not-found. |
| PNG compression level | Ran | `image convert FILE --out FILE.png --png-filter none --png-level 0|9` produced different sizes and identical decoded RGBA. |
| PNG filter picker | Ran | `image convert FILE --out FILE.png --png-filter FILTER` produced PNG scanline filters 0 through 4 as requested. Decoded RGBA matched across all five. |
| BMP bit depth | Ran | `image convert FILE --out FILE.bmp --bmp-depth BITS` produced BMP headers at 1, 4, 8, 16, 24 and 32 bits in file. |
| Auto-switch PNG to JPEG | Ran | `save ID --jpeg-above-kb 1` saved JPEG and `--jpeg-above-kb 1024` saved PNG for the same capture. file confirmed both. |
| GIF quantizer control | Ran | Movie GIF export and generated GIF recording accept `--palette adaptive` for sampled median cut or `gray` for grayscale with `--colors 2..256`. No still GIF encoder controls claimed. |
| Column widths | Ran | `shot --do "press columns" --do "press column-source"` added Source. `--do "drag 702 167 722 167"` at 1120 points gave Name 20 more points and saved Size at 90 from 110. |
| Dedicated favorite button | Ran | `shot --do "press favorite-ID"` added the favorite tag in `history show` and changed the button to Remove favorite. |
| Rename source file | Ran | `history rename latest Review.png` renamed the saved picture only. An occupied name conflicted. After edit and flush its bytes matched the render. |
| History autocomplete | Ran | `history complete tag:de` returned design. `shot --do "press search" --do "type se" --do "press complete-0"` narrowed to settings.png. |
| Bulk link copy | Ran | `history links ID ID --pasteboard shatter-41` copied both confirmed loopback links. The private board returned two lines. |
| Thumbnail click mapping | Ran | `settings set library_click preview` then `shot --do "press capture-ID"` opened the preview with a Close preview button. |
| Thumbnail title location | Ran | `settings set library_title above` and `shot` placed the name above each picture. Below remains the default. |
| Automatic preview visibility | Ran | `settings set library_preview true` then `shot --do "press select-ID"` showed a preview beside the grid at both sizes. |
| Two-digit year token | Ran | `name preview '%yy-%i{4}-%radjective-%ranimal-%remoji{2}-%rn{4}-%rna{4}-%rf{FILE.txt}' --id latest` read a local two-line list. |
| Random words | Ran | `name preview '%yy-%i{4}-%radjective-%ranimal-%remoji{2}-%rn{4}-%rna{4}-%rf{FILE.txt}' --id latest` read a local two-line list. |
| Random emoji | Ran | `name preview '%yy-%i{4}-%radjective-%ranimal-%remoji{2}-%rn{4}-%rna{4}-%rf{FILE.txt}' --id latest` read a local two-line list. |
| Random line from file | Ran | `name preview '%yy-%i{4}-%radjective-%ranimal-%remoji{2}-%rn{4}-%rna{4}-%rf{FILE.txt}' --id latest` read a local two-line list. |
| Random digits | Ran | `name preview '%yy-%i{4}-%radjective-%ranimal-%remoji{2}-%rn{4}-%rna{4}-%rf{FILE.txt}' --id latest` read a local two-line list. |
| Unambiguous random text | Ran | `name preview '%yy-%i{4}-%radjective-%ranimal-%remoji{2}-%rn{4}-%rna{4}-%rf{FILE.txt}' --id latest` read a local two-line list. |
| Auto-incrementing counter | Ran | `save latest --folder DIR --pattern '%yy-%i{4}'` twice wrote 26-0001.png and 26-0002.png. Preview left the counter unchanged. |
| Favorite by tag | Ran | `history tag latest favorite` then `history search tag:favorite` returned the marked capture. |
| Time-zone override | Ran | `name.preview` with America/Chicago returned 19:02 for 01:02 UTC in January and 20:02 in July. |
| Custom subfolder token pattern | Ran | `save ID --subfolder "%y/%mo" --time-zone UTC` wrote a 1200 × 800 PNG under year/month. `name preview` refused traversal and a symlink. |
| Per-action sounds | Ran | Settings exposes Capture, Copy, Share and Errors when sounds are on. `sound play --action copy --dry-run` reported the cue and action mute state. The offscreen toggle persisted and reversed. Playback stays unchecked. |
| Custom sound files | Ran | `sound import capture FILE.m4a` saved an 84 ms cue. `sound render --action capture WAV` still wrote it after the source moved. A six-second WAV and a PNG returned usage. |
| Notification fade timing | Pending | `toast state` reported 7 seconds and a 220 ms fade from settings. Check dismissal timing and hover extension in the installed preview. |
| Toast button sizing | Ran | `toast show FILE --out PNG --hover` pictured small, standard and large previews with scaled hover buttons. Widths were 170, 212 and 297 points on the fixture. |
| Pointer-specific toast actions | Ran | `toast press --button` exercised right Copy to a named pasteboard, middle Pin offscreen, forward None and back Close. Physical clicks remain to be checked. |
| Toast placement | Ran | `toast show FILE --out PNG --layout` drew all four corners and returned the display-local frame for each. |
| Always-on-top library switch | Pending | `settings set library_on_top true` followed by `shot` and reset to false worked offscreen. Check level changes and preserved focus on the installed app. |
| UI spacing | Ran | `shot FILE --page Settings` drew compact at 720 points and roomy at 1120 points. `tray state` reported the respective menu spacing. |
| Cross-platform browser extension | Out of scope | Shatter is a macOS app and has no browser extension. |
| Hidden tools in menu | Ran | `settings set tray_hidden '["monitor"]'` removed Test Display from the Tools submenu. A generated recording kept Stop Recording first even when its key was in the hidden list. |
| Secondary uploader | Ran | `uploader test dead --file examples/code.png --fallback binary` returned HTTP 201 on attempt 2. A timeout on /slow stayed unconfirmed after one request. |
| Route by extension | Ran | `settings set upload_routes '{"png":"binary"}'` routed both .png and nested .PNG to binary in a recursive share. |
| Pre-copy predicted URL | Ran | `uploader test predict --file examples/code.png --pre-copy --pasteboard shatter40-final-crash` retracted its link after a forced restart. A later copy of the same URL survived. `--timeout 1` also retracted an unchanged link. |
| Regex rewrite of final link | Ran | `share ID --uploader NAME --link-pattern REGEX --link-replacement TEXT` rewrote the loopback URL. Receipt readback and its decoded QR gave the same result. An invalid replacement kept the original link. |
| Built-in transfer retries | Ran | `uploader test flaky --file examples/code.png --retries 2` received 429 twice then 201 on loopback with attempts 3. |
| Uploader export | Ran | `uploader export omit` replaced two protected values with placeholders. Neither the synthetic credential nor any Keychain reference appeared. `uploader export prompt --out NEW.sxcu` wrote a formatted copy. |
| SXCU editor with syntax highlighting | Ran | `shot --page Uploaders --do "press new-sxcu" --tree` with a dummy draft masked Authorization, Cookie and X-Key. Format and Save copy stored three Keychain references. MCP refused Show credentials. |
| XML and JSON pretty printing | Ran | `uploader format -` indented piped XML and JSON. `shot --page Uploaders --do 'press new-sxcu'` and Format showed the indented XML in place. |
| Old template migration | Ran | `uploader import - --id prompt` migrated dollar-style prompt, select and response templates. `uploader test prompt --answers-stdin` received HTTP 200 and `/files/prompt.png`. |
| Desktop Duplication | Windows | Specific to Windows APIs, shell behavior or packaging. |
| Windows taskbar progress | Windows | Specific to Windows APIs, shell behavior or packaging. |
| Print Screen takeover | Windows | Specific to Windows APIs, shell behavior or packaging. |
| UWP window filtering | Windows | Specific to Windows APIs, shell behavior or packaging. |
| Aero disable | Windows | Specific to Windows APIs, shell behavior or packaging. |
| Win modifier | Windows | Specific to Windows APIs, shell behavior or packaging. |
| Windows Store auto-start | Windows | Specific to Windows APIs, shell behavior or packaging. |
| DPAPI configuration | Windows | Specific to Windows APIs, shell behavior or packaging. |
| Send To shell extension | Windows | Specific to Windows APIs, shell behavior or packaging. |
| AppData migration | Windows | Specific to Windows APIs, shell behavior or packaging. |
| S3 multipart and concurrent parts | Access | These involve outside destinations. Some also need new adapters. No access or parity inferred from generic profile support. |
| S3 custom ACL | Access | These involve outside destinations. Some also need new adapters. No access or parity inferred from generic profile support. |
| Azure containers | Access | These involve outside destinations. Some also need new adapters. No access or parity inferred from generic profile support. |
| Google Drive shared folders | Access | These involve outside destinations. Some also need new adapters. No access or parity inferred from generic profile support. |
| Dropbox direct links | Access | These involve outside destinations. Some also need new adapters. No access or parity inferred from generic profile support. |
| YouTube metadata | Access | These involve outside destinations. Some also need new adapters. No access or parity inferred from generic profile support. |
| OneDrive sharing | Access | These involve outside destinations. Some also need new adapters. No access or parity inferred from generic profile support. |
| Imgur album selection | Access | These involve outside destinations. Some also need new adapters. No access or parity inferred from generic profile support. |
| Box access levels | Access | These involve outside destinations. Some also need new adapters. No access or parity inferred from generic profile support. |
| Nextcloud expiration | Access | These involve outside destinations. Some also need new adapters. No access or parity inferred from generic profile support. |
| PrivateBin | Access | These involve outside destinations. Some also need new adapters. No access or parity inferred from generic profile support. |
| Immich | Access | These involve outside destinations. Some also need new adapters. No access or parity inferred from generic profile support. |
| MEGA | Access | These involve outside destinations. Some also need new adapters. No access or parity inferred from generic profile support. |
| GitHub Gist | Access | These involve outside destinations. Some also need new adapters. No access or parity inferred from generic profile support. |
| Backblaze B2 | Access | These involve outside destinations. Some also need new adapters. No access or parity inferred from generic profile support. |
| Custom URL shortener service | Access | These involve outside destinations. Some also need new adapters. No access or parity inferred from generic profile support. |

## Changelog index

The [public changelog](https://getsharex.com/changelog) has 121 dated headings from March 2010 through November 2026. Each link points to the original notes. The middle column counts HTML list entries, including nested choices, maintenance and section labels. A release can list the same action more than once. These counts stay separate from the option totals. The [item tables](parity-changelog.md) are in a separate document.

| Release | Entries | What carries over |
| --- | ---: | --- |
| [ShareX 22.5.0](https://getsharex.com/changelog#v22.5.0) | 52 | OCR paragraph grouping and history search ran. Selection toolbar size ran. GIF crops re-encode frames. Independent GIF ranges support lossless trimming. Pixel art, toolbar order, animated previews and diagnostics need work. |
| [ShareX 22.4.0](https://getsharex.com/changelog#v22.4.0) | 20 | Ruler and one-shot delay have command routes. Task layout, compact icons, expanding canvas and HDR options are gaps. |
| [ShareX 22.3.0](https://getsharex.com/changelog#v22.3.0) | 8 | Multiple regions ran on files. Live transparent capture and toolbar placement remain unchecked. |
| [ShareX 22.2.0](https://getsharex.com/changelog#v22.2.0) | 11 | Lossless WebP ran. Separate photo projects are out of scope. Translations and remembered export choices are gaps. |
| [ShareX 22.1.0](https://getsharex.com/changelog#v22.1.0) | 10 | Editable rectangular clones and local statistics ran. Customizable toolbars remain open. |
| [ShareX 22.0.0](https://getsharex.com/changelog#v22.0.0) | 101 | See the tool tables. Camera overlay, per-codec controls and selectable notification actions need separate work. |
| [ShareX 21.0.0](https://getsharex.com/changelog#v21.0.0) | 54 | Cutout and comparison ran. Shape styles, marker numbering and toolbar customization have finer settings here. |
| [ShareX 20.2.0](https://getsharex.com/changelog#v20.2.0) | 27 | Images, arrows, numbered marks and print routes exist. Legacy mode and insert-dialog choices are gaps. |
| [ShareX 20.1.0](https://getsharex.com/changelog#v20.1.0) | 19 | Curved arrows and lines have mark fields. Image insertion anchors, quick crop and editor selection are separate choices. |
| [ShareX 20.0.4](https://getsharex.com/changelog#v20.0.4) | 1 | Maintenance. |
| [ShareX 20.0.2](https://getsharex.com/changelog#v20.0.2) | 83 | Editor and key tables cover the actions. The historical effect count includes variants beyond the 41 Shatter samples. |
| [ShareX 19.0.2](https://getsharex.com/changelog#v19.0.2) | 1 | Maintenance. |
| [ShareX 19.0.1](https://getsharex.com/changelog#v19.0.1) | 21 | Spotlight ran. AI requires a provider. History sizing, sticker shortcuts and machine-specific profile choices are gaps. |
| [ShareX 18.0.1](https://getsharex.com/changelog#v18.0.1) | 1 | Maintenance. |
| [ShareX 18.0.0](https://getsharex.com/changelog#v18.0.0) | 35 | Tags and history ran. Bulk folder import, favorites, rename, desktop icon hiding and scroll methods need review. |
| [ShareX 17.1.0](https://getsharex.com/changelog#v17.1.0) | 20 | Metadata, file utilities and hidden pins ran. Pin keyboard nudging and sound notifications remain unverified. |
| [ShareX 17.0.0](https://getsharex.com/changelog#v17.0.0) | 28 | File stitching with footer exclusion and `pin close --all` ran. `stitch` detected a fixed footer and kept it once at 1× and 2× in the [page measurements](../wiki/scroll.md). Retired providers are historical. |
| [ShareX 16.1.0](https://getsharex.com/changelog#v16.1.0) | 20 | Status and update-channel choices differ. Google Drive folder selection requires an account. |
| [ShareX 16.0.1](https://getsharex.com/changelog#v16.0.1) | 1 | Maintenance. |
| [ShareX 16.0.0](https://getsharex.com/changelog#v16.0.0) | 143 | QR sizes, framing, file stitching, effects and movie conversion ran. Desktop Duplication is Windows-specific. AVC target bitrate ran. Additional encoders remain open. |
| [ShareX 15.0.0](https://getsharex.com/changelog#v15.0.0) | 57 | Pin settings, strip cuts and wrap ran. Repositioning a paused region and sawtooth cuts are gaps. Cloud sign-in needs access. |
| [ShareX 14.1.0](https://getsharex.com/changelog#v14.1.0) | 20 | Single-line text ran. RTL and CJK behavior, service buttons and nested uploader expressions need separate checks. |
| [ShareX 14.0.1](https://getsharex.com/changelog#v14.0.1) | 1 | Maintenance. |
| [ShareX 14.0.0](https://getsharex.com/changelog#v14.0.0) | 57 | Offline OCR and capture search ran. Full-screen image navigation, cursor restrictions and template migration need review. |
| [ShareX 13.7.0](https://getsharex.com/changelog#v13.7.0) | 36 | Process statistics, name tokens and replacement color ran. Thumbnail click mapping and printer override remain open. |
| [ShareX 13.6.1](https://getsharex.com/changelog#v13.6.1) | 1 | Translation maintenance. |
| [ShareX 13.6.0](https://getsharex.com/changelog#v13.6.0) | 45 | Glow, combining and search ran. Wildcards, history shortcuts, image search and remembered history layout remain open. |
| [ShareX 13.5.0](https://getsharex.com/changelog#v13.5.0) | 20 | Copy actions, fill and rotation ran. Clipboard compatibility, action syntax and notification drag behavior differ. |
| [ShareX 13.4.0](https://getsharex.com/changelog#v13.4.0) | 9 | Color reporting ran. Custom themes, tile effect and border patterns are incomplete. |
| [ShareX 13.3.0](https://getsharex.com/changelog#v13.3.0) | 31 | Arrow direction has a field. Folder cleanup, alternate copy formatting, naming effects and package controls differ. |
| [ShareX 13.2.1](https://getsharex.com/changelog#v13.2.1) | 2 | Maintenance and recorder download changes. |
| [ShareX 13.2.0](https://getsharex.com/changelog#v13.2.0) | 68 | Erase, alignment, effects and folder output ran. Gradient stop tools, SXIE, interpolation and clipboard fallbacks differ. |
| [ShareX 13.1.0](https://getsharex.com/changelog#v13.1.0) | 39 | Week numbering, particles, splitting and animation ran. Watermark randomization, bulk copy and history selection shortcuts remain open. |
| [ShareX 13.0.1](https://getsharex.com/changelog#v13.0.1) | 2 | Maintenance and a retired provider. |
| [ShareX 13.0.0](https://getsharex.com/changelog#v13.0.0) | 36 | Magnification ran. Thumbnail title layout, shell dragging, wildcard search and foreground-specific shortcut suppression differ. |
| [ShareX 12.4.1](https://getsharex.com/changelog#v12.4.1) | 1 | Maintenance. |
| [ShareX 12.4.0](https://getsharex.com/changelog#v12.4.0) | 62 | Binary and multipart requests ran. Other body types, editor prompts, early link copying and unattended QR scanning need checks. |
| [ShareX 12.3.1](https://getsharex.com/changelog#v12.3.1) | 1 | Maintenance. |
| [ShareX 12.3.0](https://getsharex.com/changelog#v12.3.0) | 44 | Random filenames, WebP and APNG ran. Text sidecars ran. Two-pass capture, URL filters and legacy syntax differ. |
| [ShareX 12.2.0](https://getsharex.com/changelog#v12.2.0) | 66 | See keyboard controls and uploader tables. Cloud permissions depend on each account. DNS replacement is outside capture. |
| [ShareX 12.1.1](https://getsharex.com/changelog#v12.1.1) | 1 | Maintenance. |
| [ShareX 12.1.0](https://getsharex.com/changelog#v12.1.0) | 58 | Auto crop and QR commands ran. Sticker packs, sharing syntax and generated word tokens are incomplete. |
| [ShareX 12.0.0](https://getsharex.com/changelog#v12.0.0) | 59 | Resize, rotate and flip ran. Initial editor state, website sharing and legacy uploader placeholder conversion differ. |
| [ShareX 11.9.1](https://getsharex.com/changelog#v11.9.1) | 1 | Maintenance. |
| [ShareX 11.9.0](https://getsharex.com/changelog#v11.9.0) | 10 | Pointer stamps and batch thumbnails ran. Multiple line control points and custom cloud domains need review. |
| [ShareX 11.8.0](https://getsharex.com/changelog#v11.8.0) | 24 | Multi-region and picker ran on files. Tray progress, selection animation, personal path and bootstrap choices differ. |
| [ShareX 11.7.0](https://getsharex.com/changelog#v11.7.0) | 25 | Workflow execution ran. Post-edit continuation, S3 path styles and account services need separate checks. |
| [ShareX 11.6.0](https://getsharex.com/changelog#v11.6.0) | 23 | Text marks and upload routes exist. Browser extensions and external service activation were excluded. |
| [ShareX 11.5.0](https://getsharex.com/changelog#v11.5.0) | 31 | Undo, stacking and SXCU ran. Configurable action bars, external host profiles and recorder hardware choices differ. |
| [ShareX 11.4.1](https://getsharex.com/changelog#v11.4.1) | 1 | Maintenance. |
| [ShareX 11.4.0](https://getsharex.com/changelog#v11.4.0) | 9 | File overlay ran. Dragging curve handles, extension routing and filtering UWP windows require other surfaces. |
| [ShareX 11.3.0](https://getsharex.com/changelog#v11.3.0) | 23 | Speech bubbles ran. Transparent colors, automatic text sizing and secondary save paths differ. |
| [ShareX 11.2.1](https://getsharex.com/changelog#v11.2.1) | 1 | Maintenance. |
| [ShareX 11.2.0](https://getsharex.com/changelog#v11.2.0) | 27 | Freehand marks and selections ran. Alternate modifier behavior, JPEG fallback and recorder abort require more work. |
| [ShareX 11.1.0](https://getsharex.com/changelog#v11.1.0) | 27 | The file selector has modifier options. Persisted drawing modes, mouse mapping and upload collisions need checks. |
| [ShareX 11.0.1](https://getsharex.com/changelog#v11.0.1) | 1 | Maintenance. |
| [ShareX 11.0.0](https://getsharex.com/changelog#v11.0.0) | 71 | See selection, markup and picker tables. Speech output, tray details, magnifier sizing and fade controls are gaps. |
| [ShareX 10.9.1](https://getsharex.com/changelog#v10.9.1) | 1 | Maintenance. |
| [ShareX 10.9.0](https://getsharex.com/changelog#v10.9.0) | 8 | Single-resident and naming behavior differ. No certificate bypass is proposed. |
| [ShareX 10.8.0](https://getsharex.com/changelog#v10.8.0) | 8 | History filters ran. Quick-task continuation and recent-item customization remain open. |
| [ShareX 10.7.0](https://getsharex.com/changelog#v10.7.0) | 10 | Backup, HTML and JSON indexing ran. Configurable task columns are missing. |
| [ShareX 10.6.1](https://getsharex.com/changelog#v10.6.1) | 5 | QR scanning ran. Clipboard compatibility and special folder variables differ. |
| [ShareX 10.6.0](https://getsharex.com/changelog#v10.6.0) | 11 | Custom profiles ran. Early URL copy, hash text conversion and IRC integration remain open. |
| [ShareX 10.5.0](https://getsharex.com/changelog#v10.5.0) | 13 | GIF and JSON response handling ran. XML and tray state ran. Fallback hosts remain open. |
| [ShareX 10.4.0](https://getsharex.com/changelog#v10.4.0) | 24 | Header extraction ran. Scroll close behavior, hotkey disable and automatic retry differ. |
| [ShareX 10.3.0](https://getsharex.com/changelog#v10.3.0) | 8 | Stitching and combining ran. Hidden Windows action windows do not transfer directly. |
| [ShareX 10.2.5](https://getsharex.com/changelog#v10.2.5) | 5 | Recorder timer controls need live proof. Taskbar attention is Windows-specific. |
| [ShareX 10.2.0](https://getsharex.com/changelog#v10.2.0) | 23 | Movie sheets ran. Browser text selection, recording prompts, snapping presets and cursor preferences differ. |
| [ShareX 10.1.0](https://getsharex.com/changelog#v10.1.0) | 14 | Region files and generated QR ran. Portable installer, Win modifier and profile migration differ. |
| [ShareX 10.0.0](https://getsharex.com/changelog#v10.0.0) | 19 | HEVC and GIF files ran. Microphone selection ran in a dry run. Recording from that device needs consent. Web-page capture and thumbnail testing remain open. |
| [ShareX 9.10.1](https://getsharex.com/changelog#v9.10.1) | 1 | Maintenance. |
| [ShareX 9.10.0](https://getsharex.com/changelog#v9.10.0) | 15 | Capture position data exists. Physical monitor shortcuts, WebM settings and service credentials were not exercised. |
| [ShareX 9.9.0](https://getsharex.com/changelog#v9.9.0) | 6 | File transparency is supported. Time-zone naming, clipboard effects and live capture need review. |
| [ShareX 9.8.0](https://getsharex.com/changelog#v9.8.0) | 7 | File workflows exist. Script automation, text editor uploads and historical host choices differ. |
| [ShareX 9.7.0](https://getsharex.com/changelog#v9.7.0) | 6 | Picker and receipt history ran. Simultaneous live recording behavior remains unverified. |
| [ShareX 9.6.1](https://getsharex.com/changelog#v9.6.1) | 1 | Maintenance. |
| [ShareX 9.6.0](https://getsharex.com/changelog#v9.6.0) | 6 | Language packs, browser override and hourly updater choices differ. |
| [ShareX 9.5.0](https://getsharex.com/changelog#v9.5.0) | 8 | Workflows and resize ran. Last-region recording, auto-capture hotkeys and account destinations need checks. |
| [ShareX 9.4.2](https://getsharex.com/changelog#v9.4.2) | 5 | Watermark and shortcut listing ran. The installed resident stays up when a command exits. |
| [ShareX 9.4.1](https://getsharex.com/changelog#v9.4.1) | 2 | Mock text upload succeeded. Canceling a slow transfer exited with a refusal. |
| [ShareX 9.4.0](https://getsharex.com/changelog#v9.4.0) | 13 | Effects and speech bubbles ran. Extension filters and manual recording start need confirmation. |
| [ShareX 9.3.1](https://getsharex.com/changelog#v9.3.1) | 2 | Completion sounds and live object selection unverified. |
| [ShareX 9.3.0](https://getsharex.com/changelog#v9.3.0) | 22 | Gradient backdrops ran. Two-digit year, audio-only capture and provider choices differ. |
| [ShareX 9.2.1](https://getsharex.com/changelog#v9.2.1) | 1 | Maintenance. |
| [ShareX 9.2.0](https://getsharex.com/changelog#v9.2.0) | 17 | Link actions have command routes. Aero is Windows-specific. Post formatting and shortener accounts need review. |
| [ShareX 9.1.0](https://getsharex.com/changelog#v9.1.0) | 17 | QR generation ran. OAuth, custom recorder arguments and FTP profiles differ. |
| [ShareX 9.0.0](https://getsharex.com/changelog#v9.0.0) | 7 | File conversion ran. Recording audio and clipboard URLs need approval or a direct check. |
| [ShareX 8.8.0](https://getsharex.com/changelog#v8.8.0) | 8 | Thumbnails and ruler ran. Secondary uploaders, Dropbox URL choice and FTP paths remain open. |
| [ShareX 8.7.1](https://getsharex.com/changelog#v8.7.1) | 1 | Maintenance. |
| [ShareX 8.7.0](https://getsharex.com/changelog#v8.7.0) | 8 | Process tokens and toast preview ran. Cloud profiles need accounts. No DNS settings changed. |
| [ShareX 8.6.1](https://getsharex.com/changelog#v8.6.1) | 2 | Google Drive visibility requires a configured account. |
| [ShareX 8.6.0](https://getsharex.com/changelog#v8.6.0) | 6 | Explicit URL inputs exist. Automatic shortening, toast position and conflict wizard differ. |
| [ShareX 8.5.0](https://getsharex.com/changelog#v8.5.0) | 6 | Offscreen notification and black monitor image ran. Provider account choices remain external. |
| [ShareX 8.4.1](https://getsharex.com/changelog#v8.4.1) | 5 | Profile import, watermark and torn edge samples ran. Profile export remains open. |
| [ShareX 8.4.0](https://getsharex.com/changelog#v8.4.0) | 10 | Effect categories ran. FTP and Jira require separate integrations. |
| [ShareX 8.3.0](https://getsharex.com/changelog#v8.3.0) | 5 | Color conversion ran. Live transfer progress in a menu icon remains unchecked. |
| [ShareX 8.2.0.655](https://getsharex.com/changelog#sharex-820655---2013-09-26) | 6 | Recursive JSON and HTML indexing ran. Clipboard templates and region performance switches differ. |
| [ShareX 8.1.0.573](https://getsharex.com/changelog#sharex-810573---2013-09-04) | 5 | Shortcuts and recorder have command routes. Proxy and clipboard templates are not equivalent. |
| [ShareX 8.0.0.463](https://getsharex.com/changelog#sharex-800463---2013-08-12) | 7 | Display selection and auto capture require live proof. Windows taskbar integration is platform-specific. |
| [ShareX 7.0.0.350](https://getsharex.com/changelog#sharex-700350---2013-04-05) | 10 | Editable capture files ran. Hosted albums, search, social and mail depend on accounts. |
| [ShareX 6.7.0.311](https://getsharex.com/changelog#sharex-670311---2013-03-19) | 6 | Hashing ran. Text requests, cursor capture and cross-scale targeting need more proof. |
| [ShareX 6.6.2.293](https://getsharex.com/changelog#sharex-662293---2013-02-01) | 6 | Filename arguments ran. Updater and FTP maintenance are historical. |
| [ShareX 6.6.1.283](https://getsharex.com/changelog#sharex-661283---2013-01-21) | 1 | Windows runtime maintenance. |
| [ShareX 6.6.0.280](https://getsharex.com/changelog#sharex-660280---2013-01-20) | 7 | File clipboard, GIF and custom uploads ran. AVI is a gap. |
| [ShareX 6.5.0.248](https://getsharex.com/changelog#sharex-650248---2012-09-19) | 11 | Post-processing, names and borders ran. History window state and remote errors differ. |
| [ShareX 6.4.0.220](https://getsharex.com/changelog#sharex-640220---2012-08-10) | 4 | Offscreen notification ran. Provider, updater and clear-list behavior differ. |
| [ShareX 6.3.0.212](https://getsharex.com/changelog#sharex-630212---2012-08-03) | 15 | History and shadow output ran. Auto numbering, active-window details and history keyboard actions differ. |
| [ShareX 6.2.0.195](https://getsharex.com/changelog#sharex-620195---2012-07-15) | 6 | Picker and filenames ran. Watch listing exists. Bulk link copy and global keys remain unchecked. |
| [ShareX 6.1.0.180](https://getsharex.com/changelog#sharex-610180---2012-06-23) | 6 | Workflows ran. Social sharing, printer and retry need external or interactive checks. |
| [ShareX 6.0.0.161](https://getsharex.com/changelog#sharex-600161---2012-06-09) | 13 | Local workflows and preview ran. Last region is live. Send To is Windows-specific. |
| [ZUploader 5.5.0](https://getsharex.com/changelog#zuploader-550---2012-03-07) | 8 | Clipboard and resizing ran. Email, legacy photo hosting and update behavior differ. |
| [ZUploader 5.0.0](https://getsharex.com/changelog#zuploader-500---2012-01-10) | 3 | Saving ran. Other-app controls and hosted storage need access. |
| [ZUploader 4.7.2](https://getsharex.com/changelog#zuploader-472---2011-10-31) | 3 | Text input is available. Sound and transparent live capture were excluded. |
| [ZUploader 4.6.0](https://getsharex.com/changelog#zuploader-460---2011-10-07) | 2 | Key list and history ran. No registered system shortcut was triggered. |
| [ZUploader 4.4.0](https://getsharex.com/changelog#zuploader-440---2011-09-27) | 6 | File selections ran. Tray and provider integrations differ. |
| [ZUploader 3.12](https://getsharex.com/changelog#zuploader-312---2011-05-28) | 4 | Profile and clipboard inspection ran. No third-party plug-in runtime. |
| [ZUploader 3.8](https://getsharex.com/changelog#zuploader-38---2011-01-02) | 2 | No global clipboard upload shortcut or equivalent queue UI verified. |
| [ZUploader 3.6](https://getsharex.com/changelog#zuploader-36---2010-12-15) | 19 | History, CLI and output format ran. Transfer queue, encoding and portable controls differ. |
| [ZUploader 1.2](https://getsharex.com/changelog#zuploader-12---2010-05-13) | 1 | Windows shell extension. Finder uses services instead. |
| [ZUploader 1.1](https://getsharex.com/changelog#zuploader-11---2010-04-06) | 1 | Proxy and legacy UI choices differ. |
| [ZUploader 1.0](https://getsharex.com/changelog#zuploader-10---2010-03-28) | 1 | Initial release. No independent capability listed. |
