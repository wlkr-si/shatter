# ShareX parity on macOS

On 26 December 2026 this pass recorded **1019 option and action rows** across **46 public guides**. Counts include individual controls and do not measure a percentage of product parity.

| Status | Rows | Evidence |
| --- | ---: | --- |
| Ran | 488 | A Shatter command ran on a file, generated frames, an isolated setting, a named pasteboard or a loopback host. Only the behavior in the last column was exercised. |
| Pending | 110 | A command or a related interaction needs a check, often on the signed installed app. |
| Gap | 354 | A useful behavior or option is missing or incomplete. |
| Windows | 29 | The exact Windows mechanism has no macOS counterpart. |
| Access | 38 | A provider, potential charge, additional permission or control of another app is involved. |

## Reproduce the file work

Use `tools/dev` before each command in this checkout or `shatter` for an installed command. Add `--json` for the recorded fields. Replace uppercase names with local paths, IDs or profile names. Choose fresh destinations. The source stills were [dashboard](../examples/dashboard.png), [receipt](../examples/receipt.png), [code](../examples/code.png) and [QR](../examples/qr.png). The mark fixture is [marks.json](../examples/marks.json). For the three-picture sheet, use `image thumb` on code, receipt and dashboard at maximum sizes 280, 220 and 260 respectively.

Use a private pasteboard with `--pasteboard NAME`. Use [the local host](../tools/mock-host) for upload fixtures. File and folder uploads send original bytes. Share a capture ID for the visible edit. See [output rules](edit.md#which-version-leaves-the-library). Live capture, real keyboard and mouse input, sound playback, printing and public uploads were excluded.

## Coverage boundaries

The [overview](https://getsharex.com/), linked guides, [action recipes](https://getsharex.com/actions), [gallery captions](https://getsharex.com/screenshots) and [changelog](https://getsharex.com/changelog) describe overlapping versions. A repeated action has one answer within each tool. Older guide options can differ from current releases, especially for OCR and the legacy editor. The command-line page refers to a source enum. Source, forks, downloads and packaged media were excluded. The gallery maps all 29 captions in page order, including the repeated theme view. These labels identify screens but cannot establish every visible setting. The legacy shortcut reference maps actions to command evidence, without claiming that the Windows keystroke works on macOS. A separate [item index](#changelog-by-item) maps all 2,135 historical list entries to their own rows. Public text was also checked for [65 linked posts](#public-demonstration-posts), along with the labels of [57 effect packages](#published-effect-examples). Video-only interactions remain open. See [issue 34](https://github.com/wlkr-si/shatter/issues/34) for run evidence.

[Capture and selection](#capture-and-selection) · [After a capture and history](#after-a-capture-and-history) · [Editor and keyboard actions](#editor-and-keyboard-actions) · [Image effects and watermarks](#image-effects-and-watermarks) · [Photo and pixel editors](#photo-and-pixel-editors) · [Prepare, convert and compare pictures](#prepare-convert-and-compare-pictures) · [Read, search and translate](#read-search-and-translate) · [Pointer, color and pins](#pointer-color-and-pins) · [Movies and animation](#movies-and-animation) · [Files and system tools](#files-and-system-tools) · [Upload, links and storage](#upload-links-and-storage) · [Launch, automation and preferences](#launch-automation-and-preferences) · [Legacy shortcut reference](#legacy-shortcut-reference) · [Published gallery by screen](#published-gallery-by-screen) · [Published action recipes](#published-action-recipes) · [Published effect examples](#published-effect-examples) · [Public demonstration posts](#public-demonstration-posts) · [Additional choices from release notes](#additional-choices-from-release-notes) · [Changelog index](#changelog-index) · [Changelog by item](#changelog-by-item)


## Capture and selection

[Overview](https://getsharex.com/) · [Region capture](https://getsharex.com/docs/region-capture) · [Scrolling screenshot](https://getsharex.com/docs/scrolling-screenshot) · [Keybinds](https://getsharex.com/docs/keybinds)

| ShareX option or action | Status | Shatter command or limit |
| --- | --- | --- |
| All displays | Pending | `capture screen --all` needs the installed resident. |
| Front window | Pending | `capture window` or `windows` then `capture window --id ID`. |
| Window list | Pending | `capture window` or `windows` then `capture window --id ID`. |
| Active display | Pending | `pointer` or `displays`, then `capture screen --display ID`. |
| Display menu | Pending | `pointer` or `displays`, then `capture screen --display ID`. |
| Previous region | Pending | `capture last`. |
| Delayed grab | Pending | `capture screen --delay 3`. |
| One-use delay | Pending | `capture screen --delay 3`. |
| Pointer inclusion | Pending | See `describe capture` for target-specific options. |
| Window shadow | Pending | See `describe capture` for target-specific options. |
| Timed series | Pending | `capture screen --every 5 --limit 12 --skip-unchanged`, then `capture status` or `capture stop`. |
| Skip unchanged | Pending | `capture screen --every 5 --limit 12 --skip-unchanged`, then `capture status` or `capture stop`. |
| Count limit | Pending | `capture screen --every 5 --limit 12 --skip-unchanged`, then `capture status` or `capture stop`. |
| Saved capture coordinates | Pending | `workflow set NAME FILE` with a region source. |
| Exact rectangle | Ran | `capture region 10 20 400 300 --from examples/dashboard.png --no-copy --no-save` gave 400 × 300. |
| Selection on a frozen picture | Ran | `overlay open FILE --after-select adjust`, then `overlay drag 30 40 330 240`. The session reported `front:false`. |
| Fixed dimensions | Ran | `overlay size 300 200`, `overlay size save`, `overlay size off`. |
| Remember dimensions | Ran | `overlay size 300 200`, `overlay size save`, `overlay size off`. |
| Rectangle | Ran | `overlay shape ellipse` or `rectangle` before a drag. For `freehand` use down, move and up. |
| Ellipse | Ran | `overlay shape ellipse` or `rectangle` before a drag. For `freehand` use down, move and up. |
| Freehand | Ran | `overlay shape ellipse` or `rectangle` before a drag. For `freehand` use down, move and up. |
| Multiple areas | Ran | `overlay area add`, draw again and set `overlay combine joined` or `separate`. Checked state only. |
| Joined output choice | Ran | `overlay area add`, draw again and set `overlay combine joined` or `separate`. Checked state only. |
| Separate output choice | Ran | `overlay area add`, draw again and set `overlay combine joined` or `separate`. Checked state only. |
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
| Remap mouse buttons | Gap | No corresponding user setting in the checked schema. |
| Reorder selection toolbar | Gap | No corresponding user setting in the checked schema. |
| Compact toolbar | Gap | No corresponding user setting in the checked schema. |
| Toolbar size | Gap | No corresponding user setting in the checked schema. |
| Alternate tool shortcuts | Gap | No corresponding user setting in the checked schema. |
| Scroll wheel action | Gap | No corresponding user setting in the checked schema. |
| Live scroll | Pending | `scroll start --area X Y W H`, `scroll status`, `scroll stop --out FILE.png`. |
| Stop scroll | Pending | `scroll start --area X Y W H`, `scroll status`, `scroll stop --out FILE.png`. |
| Automatic scrolling | Access | `scroll start --window ID --auto` needs approval for control of another app. |
| Join overlapping sections | Ran | `stitch A B --step 220 --out long.png` joined two 600 × 500 crops into 600 × 720. |
| Per-frame scrolling success colors | Gap | The file run reports dimensions. It does not demonstrate live indicators. |
| Interactive scroll troubleshooting | Gap | The file run reports dimensions. It does not demonstrate live indicators. |

## After a capture and history

[Overview](https://getsharex.com/) · [Screenshots](https://getsharex.com/screenshots) · [Actions](https://getsharex.com/actions)

| ShareX option or action | Status | Shatter command or limit |
| --- | --- | --- |
| Task menu listing | Ran | `tray state` and `tray shot FILE` listed 13 items. |
| After-capture preview | Ran | `toast show FILE --out PNG --hover` renders offscreen. |
| Hover buttons | Ran | `toast show FILE --out PNG --hover` renders offscreen. |
| Quick task chooser | Pending | `toast press edit`, `copy`, `pin` or `close`. No live click was made. |
| Preview click actions | Pending | `toast press edit`, `copy`, `pin` or `close`. No live click was made. |
| Open an image for editing | Ran | `import FILE --tag demo` followed by `edit latest apply examples/marks.json`. |
| Beautify | Ran | `beautify FILE --out framed.png`. |
| Append preset | Ran | `effects add latest --preset FrameDemo` on a saved capture. |
| Copy picture | Ran | `clipboard write latest --pasteboard NAME`. Used a private board. |
| Copy file representation | Ran | `clipboard write latest --pasteboard NAME`. Used a private board. |
| Pin output | Ran | `pin open FILE --hidden` and `pin close ID`. Hidden session only. |
| Print | Pending | `print ID --yes` sends to a printer. |
| Named save | Ran | `name preview '%pn-%t-%y-%mo-%d-%wy-%h-%mi-%s-%ms-%ra{10}-%id' --id latest`, `save latest --folder DIR --format jpeg --quality 88`. |
| Application, title, time, random and ID tokens | Ran | `name preview '%pn-%t-%y-%mo-%d-%wy-%h-%mi-%s-%ms-%ra{10}-%id' --id latest`, `save latest --folder DIR --format jpeg --quality 88`. |
| Save as | Ran | `export latest --out result.png` rendered a fresh copy. |
| Thumbnail | Ran | `image thumb FILE --max 200 --out thumb.jpg`. |
| Ordered tasks | Ran | `workflow set ReadDemo '{"steps":[{"ask":"text.read","id":"%id","single_line":true}]}'`, then `workflow check ReadDemo` and `workflow run ReadDemo FILE`. |
| External executable | Pending | Review `workflow check NAME` before `workflow allow NAME --yes`. No external executable was authorized. |
| Argument list | Pending | Review `workflow check NAME` before `workflow allow NAME --yes`. No external executable was authorized. |
| Input path | Pending | Review `workflow check NAME` before `workflow allow NAME --yes`. No external executable was authorized. |
| Output extension | Pending | Review `workflow check NAME` before `workflow allow NAME --yes`. No external executable was authorized. |
| Hide console window | Windows | Win32 process visibility flags apply to Windows executables. |
| Copy file path | Ran | `copy path FILE --pasteboard NAME` and `copy folder FILE --pasteboard NAME`. Read back both paths with `clipboard read --pasteboard NAME`. |
| Copy containing folder | Ran | `copy path FILE --pasteboard NAME` and `copy folder FILE --pasteboard NAME`. Read back both paths with `clipboard read --pasteboard NAME`. |
| Explorer selection | Windows | Explorer is the Windows shell. The Finder command is `reveal FILE --front`. |
| Before-upload confirmation | Pending | `window press share` previews the destination, then `window press send-share` sends it. |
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
| Flattened backup | Ran | `backup make FILE --captures --flattened`, `backup check FILE`, `backup restore FILE --dry-run`. |
| Inspect backup | Ran | `backup make FILE --captures --flattened`, `backup check FILE`, `backup restore FILE --dry-run`. |
| Preview restore | Ran | `backup make FILE --captures --flattened`, `backup check FILE`, `backup restore FILE --dry-run`. |
| Goal-based after-capture chooser | Gap | No equivalent per-user choices established. |
| Animated thumbnails across all previews | Gap | No equivalent per-user choices established. |
| Task display modes | Gap | No equivalent per-user choices established. |
| Preview placement | Gap | No equivalent per-user choices established. |
| Scrollbar width | Gap | No equivalent per-user choices established. |
| Toast monitor preference | Gap | No equivalent per-user choices established. |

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
| Redact matching words | Ran | `edit latest add redact --on-pattern email`. Visually review OCR matches. |
| Pan | Pending | See `window tree`, `window key CHORD` and `edit ID remove MARK` or `reset`. Shortcut parity needs a window run. |
| Cursor zoom | Pending | See `window tree`, `window key CHORD` and `edit ID remove MARK` or `reset`. Shortcut parity needs a window run. |
| Fit | Pending | See `window tree`, `window key CHORD` and `edit ID remove MARK` or `reset`. Shortcut parity needs a window run. |
| Tool selection | Pending | See `window tree`, `window key CHORD` and `edit ID remove MARK` or `reset`. Shortcut parity needs a window run. |
| Cancel | Pending | See `window tree`, `window key CHORD` and `edit ID remove MARK` or `reset`. Shortcut parity needs a window run. |
| Confirm crop | Pending | See `window tree`, `window key CHORD` and `edit ID remove MARK` or `reset`. Shortcut parity needs a window run. |
| Clear selection | Pending | See `window tree`, `window key CHORD` and `edit ID remove MARK` or `reset`. Shortcut parity needs a window run. |
| Smart padding | Gap | No matching setting found in the checked schema. |
| Auto-grow canvas | Gap | No matching setting found in the checked schema. |
| Draggable editor toolbar | Gap | No matching setting found in the checked schema. |
| Compact layout | Gap | No matching setting found in the checked schema. |
| Reset toolbar | Gap | No matching setting found in the checked schema. |
| Custom grouping | Gap | No matching setting found in the checked schema. |
| Secondary tool keys | Gap | No matching setting found in the checked schema. |
| Right-click deletion preference | Gap | No matching setting found in the checked schema. |
| Auto-fit window preference | Gap | No matching setting found in the checked schema. |
| Freehand arrowhead | Ran | `edit ID add pen --points '[[50,60],[130,30],[220,90]]' --heads end --radius 2`. Start and both also rendered. |
| Arrow corner rounding | Ran | `edit ID add arrow --x 870 --y 160 --x2 900 --y2 335 --heads both --radius 9 --width 12`. |
| Editable clone stamp | Ran | `edit ID add magnify --x 60 --y 250 --w 220 --h 90 --to '{"x":695,"y":185}' --zoom 1 --shadow false`. The source and copied patch had zero differing pixels on the dashboard. |
| Legacy annotation accelerators | Gap | Only some actions have the corresponding shortcut or menu entry. See the [shortcut table](#legacy-shortcut-reference). |
| Context menu parity | Gap | Only some actions have the corresponding shortcut or menu entry. See the [shortcut table](#legacy-shortcut-reference). |
| Flatten into source | Gap | Export a flattened copy. Originals stay intact. |
| Rectangle | Ran | `edit latest apply examples/marks.json` → `m8` (x, y, w, h, width, radius). |
| Ellipse | Ran | `edit latest apply examples/marks.json` → `m9` (x, y, w, h, width). |
| Line | Ran | `edit latest apply examples/marks.json` → `m12` (x, y, x2, y2, width, color, shadow). |
| Arrow | Ran | `edit latest apply examples/marks.json` → `m14` (x, y, x2, y2, bend, width). |
| Pen | Ran | `edit latest apply examples/marks.json` → `m7` (points, width, color). |
| Highlighter | Ran | `edit latest apply examples/marks.json` → `m6` (x, y, w, h). |
| Text | Ran | `edit latest apply examples/marks.json` → `m11` (x, y, text, size, bold, color, shadow). |
| Speech bubble | Ran | `edit latest apply examples/marks.json` → `m13` (x, y, w, h, text, tip, color, size, bold). |
| Numbered step | Ran | `edit latest apply examples/marks.json` → `m10` (x, y, size). |
| Opaque cover | Ran | `edit latest apply examples/marks.json` → `m2` (x, y, w, h). |
| Pixelation | Ran | `edit latest apply examples/marks.json` → `m3` (x, y, w, h). |
| Blur | Ran | `edit latest apply examples/marks.json` → `m4` (x, y, w, h, size). |
| Spotlight | Ran | `edit latest apply examples/marks.json` → `m5` (x, y, w, h, radius, dim). |
| Magnifier | Ran | `edit latest apply examples/marks.json` → `m15` (x, y, w, h, zoom, to, shadow). |
| Smart erase | Ran | `edit latest apply examples/marks.json` → `m1` (x, y, w, h). |
| Image stamp | Ran | `edit latest apply examples/marks.json` → `m16` (x, y, w, h, path, shadow). |
| Cursor | Ran | `edit latest apply examples/marks.json` → `m17` (x, y, size). |
| Emoji | Ran | `edit latest add emoji --x 260 --y 180 --text 🌲 --size 200`. |
| Cut out | Ran | `edit latest add cut --y 270 --h 20 --edge straight`. Torn and waved boundaries are listed in [edit](edit.md). |

## Image effects and watermarks

[Image effects](https://getsharex.com/docs/image-effects) · [Image effects](https://getsharex.com/image-effects) · [Image watermark](https://getsharex.com/docs/image-watermark)

| ShareX option or action | Status | Shatter command or limit |
| --- | --- | --- |
| List kinds and parameters | Ran | `effects list`, then `effects sheet FILE --out effects.png` drew 41 samples. |
| Render catalog | Ran | `effects list`, then `effects sheet FILE --out effects.png` drew 41 samples. |
| Save ordered preset | Ran | `effects preset save FrameDemo --effects '[{"kind":"border","size":3,"color":"#006699"},{"kind":"invert","enabled":false}]'`, then save Another with `--preset FrameDemo` and run `effects preset list`. |
| Disable an effect | Ran | `effects preset save FrameDemo --effects '[{"kind":"border","size":3,"color":"#006699"},{"kind":"invert","enabled":false}]'`, then save Another with `--preset FrameDemo` and run `effects preset list`. |
| Clone preset | Ran | `effects preset save FrameDemo --effects '[{"kind":"border","size":3,"color":"#006699"},{"kind":"invert","enabled":false}]'`, then save Another with `--preset FrameDemo` and run `effects preset list`. |
| List presets | Ran | `effects preset save FrameDemo --effects '[{"kind":"border","size":3,"color":"#006699"},{"kind":"invert","enabled":false}]'`, then save Another with `--preset FrameDemo` and run `effects preset list`. |
| Preview | Ran | `effects preview FILE --preset FrameDemo --out preview.png` and `effects apply FILE --preset FrameDemo --out applied.png` both produced 1206 × 806. |
| Apply | Ran | `effects preview FILE --preset FrameDemo --out preview.png` and `effects apply FILE --preset FrameDemo --out applied.png` both produced 1206 × 806. |
| Import SXIE | Gap | The public page describes a package, without a full schema. The gallery files and artwork stayed closed. Shatter accepts effect JSON. |
| Package SXIE with images | Gap | The public page describes a package, without a full schema. The gallery files and artwork stayed closed. Shatter accepts effect JSON. |
| Random preset | Gap | Choose an explicit preset and workflow per use. |
| Region-only toggle | Gap | Choose an explicit preset and workflow per use. |
| Preset sort order | Gap | Choose an explicit preset and workflow per use. |
| Search ranking | Gap | Choose an explicit preset and workflow per use. |
| Individual custom effect names | Gap | Choose an explicit preset and workflow per use. |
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
| Blank layered document | Gap | A capture has an original and an edit document. No full photo project workspace. |
| Document tabs | Gap | A capture has an original and an edit document. No full photo project workspace. |
| Recent list | Gap | A capture has an original and an edit document. No full photo project workspace. |
| Artboards | Gap | A capture has an original and an edit document. No full photo project workspace. |
| Frames | Gap | A capture has an original and an edit document. No full photo project workspace. |
| Guides | Gap | A capture has an original and an edit document. No full photo project workspace. |
| Two-column tool palette | Gap | A capture has an original and an edit document. No full photo project workspace. |
| Custom tool placement | Gap | A capture has an original and an edit document. No full photo project workspace. |
| SXPE projects | Gap | A capture has an original and an edit document. No full photo project workspace. |
| Row or column marquee | Gap | Rectangle, ellipse and freehand capture areas do not provide editable photo selections. |
| Lasso | Gap | Rectangle, ellipse and freehand capture areas do not provide editable photo selections. |
| Polygonal lasso | Gap | Rectangle, ellipse and freehand capture areas do not provide editable photo selections. |
| Magnetic lasso | Gap | Rectangle, ellipse and freehand capture areas do not provide editable photo selections. |
| Quick selection | Gap | Rectangle, ellipse and freehand capture areas do not provide editable photo selections. |
| Magic wand | Gap | Rectangle, ellipse and freehand capture areas do not provide editable photo selections. |
| Selection brush | Gap | Rectangle, ellipse and freehand capture areas do not provide editable photo selections. |
| Select by color | Gap | Rectangle, ellipse and freehand capture areas do not provide editable photo selections. |
| Edge refinement | Gap | Rectangle, ellipse and freehand capture areas do not provide editable photo selections. |
| Selection transforms | Gap | Rectangle, ellipse and freehand capture areas do not provide editable photo selections. |
| Grow and similar | Gap | Rectangle, ellipse and freehand capture areas do not provide editable photo selections. |
| Feathering | Gap | Rectangle, ellipse and freehand capture areas do not provide editable photo selections. |
| Quick mask | Gap | Rectangle, ellipse and freehand capture areas do not provide editable photo selections. |
| Saved selection paths | Gap | Rectangle, ellipse and freehand capture areas do not provide editable photo selections. |
| Perspective crop | Gap | Mark order, image stamps and ordered filters cover simpler composition. |
| Slices | Gap | Mark order, image stamps and ordered filters cover simpler composition. |
| Slice export | Gap | Mark order, image stamps and ordered filters cover simpler composition. |
| Layers to files | Gap | Mark order, image stamps and ordered filters cover simpler composition. |
| Editable layer groups | Gap | Mark order, image stamps and ordered filters cover simpler composition. |
| Fill layers | Gap | Mark order, image stamps and ordered filters cover simpler composition. |
| Adjustment layers | Gap | Mark order, image stamps and ordered filters cover simpler composition. |
| Layer masks | Gap | Mark order, image stamps and ordered filters cover simpler composition. |
| Clipping masks | Gap | Mark order, image stamps and ordered filters cover simpler composition. |
| Smart objects | Gap | Mark order, image stamps and ordered filters cover simpler composition. |
| Smart filters | Gap | Mark order, image stamps and ordered filters cover simpler composition. |
| Layer styles | Gap | Mark order, image stamps and ordered filters cover simpler composition. |
| Link and merge | Gap | Mark order, image stamps and ordered filters cover simpler composition. |
| Align layers | Gap | Mark order, image stamps and ordered filters cover simpler composition. |
| Spot healing | Gap | Local rectangular erasing and cloning cover smaller repairs. |
| Healing brush | Gap | Local rectangular erasing and cloning cover smaller repairs. |
| Patch | Gap | Local rectangular erasing and cloning cover smaller repairs. |
| Content-aware move and fill | Gap | Local rectangular erasing and cloning cover smaller repairs. |
| Red-eye repair | Gap | Local rectangular erasing and cloning cover smaller repairs. |
| Pattern stamp | Gap | Local rectangular erasing and cloning cover smaller repairs. |
| History brushes | Gap | Local rectangular erasing and cloning cover smaller repairs. |
| Paint bucket | Gap | Local rectangular erasing and cloning cover smaller repairs. |
| Pencil | Gap | Local rectangular erasing and cloning cover smaller repairs. |
| Mixer brush | Gap | Local rectangular erasing and cloning cover smaller repairs. |
| Adjustment brush | Gap | Local rectangular erasing and cloning cover smaller repairs. |
| Background eraser | Gap | Local rectangular erasing and cloning cover smaller repairs. |
| Magic eraser | Gap | Local rectangular erasing and cloning cover smaller repairs. |
| Smudge | Gap | Local rectangular erasing and cloning cover smaller repairs. |
| Dodge | Gap | Local rectangular erasing and cloning cover smaller repairs. |
| Burn | Gap | Local rectangular erasing and cloning cover smaller repairs. |
| Sponge | Gap | Local rectangular erasing and cloning cover smaller repairs. |
| Bézier handles | Gap | No equivalent editable paths or type masks. |
| Curvature pen | Gap | No equivalent editable paths or type masks. |
| Path selection | Gap | No equivalent editable paths or type masks. |
| Vertical text | Gap | No equivalent editable paths or type masks. |
| Type masks | Gap | No equivalent editable paths or type masks. |
| Triangle | Gap | No equivalent editable paths or type masks. |
| Custom shapes | Gap | No equivalent editable paths or type masks. |
| Rotate view | Gap | No equivalent editable paths or type masks. |
| Levels | Gap | See the effect samples above for supported adjustments. |
| Curves | Gap | See the effect samples above for supported adjustments. |
| Exposure | Gap | See the effect samples above for supported adjustments. |
| Vibrance | Gap | See the effect samples above for supported adjustments. |
| Color balance | Gap | See the effect samples above for supported adjustments. |
| Photo filters | Gap | See the effect samples above for supported adjustments. |
| Channel mixer | Gap | See the effect samples above for supported adjustments. |
| Lookup tables | Gap | See the effect samples above for supported adjustments. |
| Threshold | Gap | See the effect samples above for supported adjustments. |
| Gradient map | Gap | See the effect samples above for supported adjustments. |
| Selective color | Gap | See the effect samples above for supported adjustments. |
| Shadows and highlights | Gap | See the effect samples above for supported adjustments. |
| HDR toning | Gap | See the effect samples above for supported adjustments. |
| Match color | Gap | See the effect samples above for supported adjustments. |
| Equalize | Gap | See the effect samples above for supported adjustments. |
| Auto tone | Gap | See the effect samples above for supported adjustments. |
| Auto contrast | Gap | See the effect samples above for supported adjustments. |
| Auto color | Gap | See the effect samples above for supported adjustments. |
| Sprite timeline | Gap | Grid split and image combination work on flattened files only. |
| Tilemaps | Gap | Grid split and image combination work on flattened files only. |
| Sprite slices | Gap | Grid split and image combination work on flattened files only. |
| Layered pixel painting | Gap | Grid split and image combination work on flattened files only. |
| Sprite sheet import and export | Gap | Grid split and image combination work on flattened files only. |

## Prepare, convert and compare pictures

[Background remover](https://getsharex.com/docs/background-remover) · [Icon converter](https://getsharex.com/docs/icon-converter) · [Image combiner](https://getsharex.com/docs/image-combiner) · [Image comparer](https://getsharex.com/docs/image-comparer) · [Image converter](https://getsharex.com/docs/image-converter) · [Image resizer](https://getsharex.com/docs/image-resizer) · [Image splitter](https://getsharex.com/docs/image-splitter) · [Image thumbnailer](https://getsharex.com/docs/image-thumbnailer) · [Image viewer](https://getsharex.com/docs/image-viewer)

| ShareX option or action | Status | Shatter command or limit |
| --- | --- | --- |
| Local foreground extraction | Ran | `cutout FILE --out subject.png` found one subject on the edited fixture. A plain receipt returned `not-found`. |
| Transparent PNG | Ran | `cutout FILE --out subject.png` found one subject on the edited fixture. A plain receipt returned `not-found`. |
| ONNX model selection | Gap | The Mac uses Vision. Use two files with the reveal view for comparison. |
| Force CPU | Gap | The Mac uses Vision. Use two files with the reveal view for comparison. |
| Force GPU | Gap | The Mac uses Vision. Use two files with the reveal view for comparison. |
| Model refresh | Gap | The Mac uses Vision. Use two files with the reveal view for comparison. |
| Live foreground slider | Gap | The Mac uses Vision. Use two files with the reveal view for comparison. |
| DirectML | Windows | A Windows acceleration API. |
| ICO export | Ran | `icon FILE --out icon.ico`. |
| Pick ICO resolutions | Gap | No icon depth or custom size list in the command. |
| 8-bit palette ICO | Gap | No icon depth or custom size list in the command. |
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
| Side by side | Ran | `compare A B --view side --out side.png`, repeat with `overlay` or `changes`. |
| Overlay | Ran | `compare A B --view side --out side.png`, repeat with `overlay` or `changes`. |
| Highlight differences | Ran | `compare A B --view side --out side.png`, repeat with `overlay` or `changes`. |
| Live draggable comparison divider | Gap | The command writes a static view. |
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
| Live batch preview | Gap | A dry run lists output paths. A completed batch returns the new files. |
| Auto-select first output in Finder | Gap | A dry run lists output paths. A completed batch returns the new files. |
| Tile rows | Ran | `split FILE --columns 3 --rows 2 --folder DIR` split a 257 × 257 image into six PNG files. |
| Tile columns | Ran | `split FILE --columns 3 --rows 2 --folder DIR` split a 257 × 257 image into six PNG files. |
| Reading order | Ran | `split FILE --columns 3 --rows 2 --folder DIR` split a 257 × 257 image into six PNG files. |
| Odd-size grid | Ran | `split FILE --columns 3 --rows 2 --folder DIR` split a 257 × 257 image into six PNG files. |
| Full-screen folder viewer | Gap | Use history for imported captures. The default system viewer is separate. |
| Adjacent file browsing | Gap | Use history for imported captures. The default system viewer is separate. |
| Scroll to change picture | Gap | Use history for imported captures. The default system viewer is separate. |
| Reset zoom on image change | Gap | Use history for imported captures. The default system viewer is separate. |

## Read, search and translate

[Ocr](https://getsharex.com/docs/ocr) · [Analyze image](https://getsharex.com/docs/analyze-image) · [Qr code](https://getsharex.com/docs/qr-code)

| ShareX option or action | Status | Shatter command or limit |
| --- | --- | --- |
| Read a file | Ran | `text examples/receipt.png --accurate --on-pattern email` returned matching boxes. |
| Accurate recognition | Ran | `text examples/receipt.png --accurate --on-pattern email` returned matching boxes. |
| Match sensitive patterns | Ran | `text examples/receipt.png --accurate --on-pattern email` returned matching boxes. |
| Language list | Ran | `text languages` reports the available Vision recognizers. |
| Single line | Ran | `text FILE --accurate --plain --single-line` or `--paragraphs`. Both returned 16 observations on the sample. Paragraph spacing is an estimate. |
| Separate paragraphs | Ran | `text FILE --accurate --plain --single-line` or `--paragraphs`. Both returned 16 observations on the sample. Paragraph spacing is an estimate. |
| Compact text without boxes | Ran | `text FILE --accurate --plain --single-line` or `--paragraphs`. Both returned 16 observations on the sample. Paragraph spacing is an estimate. |
| Locate text | Ran | `look examples/receipt.png --find Total` returned a 77 × 33 box. `history search Total` returned one hit. |
| Searchable capture history | Ran | `look examples/receipt.png --find Total` returned a 77 × 33 box. `history search Total` returned one hit. |
| Explicit languages | Ran | `text FILE --languages en-US --accurate --plain` on the receipt. |
| Background indexing switch | Ran | `settings set index_text false` then `settings set index_text true` both reported a change. |
| Silent OCR shortcut | Pending | `text FILE --languages en-US`, `settings set index_text true`, `keys press text FILE`. No live shortcut registered. |
| Adjacent text file | Ran | `text FILE --accurate --plain --single-line --out receipt.txt` saved 184 bytes matching the returned text. After covering an email in a library item, `text ID --out visible.txt` omitted it. Supply a fresh path explicitly. |
| Interactive correction | Gap | The guide describes earlier language and scaling options. The 22.5 release replaces that recognizer. Shatter returns Vision text and positions. |
| Click OCR regions to copy | Gap | The guide describes earlier language and scaling options. The 22.5 release replaces that recognizer. Shatter returns Vision text and positions. |
| OCR scale preference | Gap | The guide describes earlier language and scaling options. The 22.5 release replaces that recognizer. Shatter returns Vision text and positions. |
| Default OCR language | Gap | The guide describes earlier language and scaling options. The 22.5 release replaces that recognizer. Shatter returns Vision text and positions. |
| Auto-copy switch | Gap | The guide describes earlier language and scaling options. The 22.5 release replaces that recognizer. Shatter returns Vision text and positions. |
| Custom search and translation URL templates | Gap | The guide describes earlier language and scaling options. The 22.5 release replaces that recognizer. Shatter returns Vision text and positions. |
| Close after search | Gap | The guide describes earlier language and scaling options. The 22.5 release replaces that recognizer. Shatter returns Vision text and positions. |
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
| Scan desktop | Pending | Capture first, then `codes read ID`. No desktop scan. |
| Scan selected region | Pending | Capture first, then `codes read ID`. No desktop scan. |
| Multiple results | Ran | `combine A.png B.png --gap 36 --fill '#FFFFFF' --out pair.png`, then `codes read pair.png` returned two QR payloads and their separate boxes. |
| Seed QR from clipboard | Gap | The command needs explicit text and leaves decoded links inert. |
| Fit QR to live preview | Gap | The command needs explicit text and leaves decoded links inert. |
| Click a decoded link | Gap | The command needs explicit text and leaves decoded links inert. |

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
| Screen eyedropper | Pending | `color X Y` or `color` with permission. |
| Cursor pixel | Pending | `color X Y` or `color` with permission. |
| Palette history | Gap | Only a subset of output formats is selectable in the file overlay. |
| Standard swatches | Gap | Only a subset of output formats is selectable in the file overlay. |
| Previous color | Gap | Only a subset of output formats is selectable in the file overlay. |
| Color slider modes | Gap | Only a subset of output formats is selectable in the file overlay. |
| Paste a color | Gap | Only a subset of output formats is selectable in the file overlay. |
| Format template | Gap | Only a subset of output formats is selectable in the file overlay. |
| Alternate click format | Gap | Only a subset of output formats is selectable in the file overlay. |
| Info template | Gap | Only a subset of output formats is selectable in the file overlay. |
| Magnifier visibility setting | Gap | Only a subset of output formats is selectable in the file overlay. |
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
| Preview run on hover | Gap | Use a click to measure, Space to switch axis, explicit tolerance and Backspace to remove the latest reading. Drag measures the given endpoints. |
| Middle-click axis | Gap | Use a click to measure, Space to switch axis, explicit tolerance and Backspace to remove the latest reading. Drag measures the given endpoints. |
| Mouse wheel tolerance | Gap | Use a click to measure, Space to switch axis, explicit tolerance and Backspace to remove the latest reading. Drag measures the given endpoints. |
| Right-click individual line | Gap | Use a click to measure, Space to switch axis, explicit tolerance and Backspace to remove the latest reading. Drag measures the given endpoints. |
| Snap dragged area to content | Gap | Use a click to measure, Space to switch axis, explicit tolerance and Backspace to remove the latest reading. Drag measures the given endpoints. |
| Pointer highlight preview | Ran | `highlight start --out highlight.png --pressed` wrote a file. |
| Radius | Gap | No such per-user highlight controls in the current schema. |
| Per-button colors | Gap | No such per-user highlight controls in the current schema. |
| Follow during drag | Gap | No such per-user highlight controls in the current schema. |
| Fade delay | Gap | No such per-user highlight controls in the current schema. |
| Fade duration | Gap | No such per-user highlight controls in the current schema. |
| Ripple size | Gap | No such per-user highlight controls in the current schema. |
| Ripple intensity | Gap | No such per-user highlight controls in the current schema. |
| Ripple duration | Gap | No such per-user highlight controls in the current schema. |
| Start on login | Gap | No such per-user highlight controls in the current schema. |
| Make a hidden pin | Ran | `pin open FILE --hidden --click-through --zoom 1 --opacity 0.8`, `pin set ID --x 20 --y 10 --zoom 0.8 --opacity 0.75 --hidden`, `pin close ID`. |
| Initial position and size controls | Ran | `pin open FILE --hidden --click-through --zoom 1 --opacity 0.8`, `pin set ID --x 20 --y 10 --zoom 0.8 --opacity 0.75 --hidden`, `pin close ID`. |
| Change zoom | Ran | `pin open FILE --hidden --click-through --zoom 1 --opacity 0.8`, `pin set ID --x 20 --y 10 --zoom 0.8 --opacity 0.75 --hidden`, `pin close ID`. |
| Change opacity | Ran | `pin open FILE --hidden --click-through --zoom 1 --opacity 0.8`, `pin set ID --x 20 --y 10 --zoom 0.8 --opacity 0.75 --hidden`, `pin close ID`. |
| Click through | Ran | `pin open FILE --hidden --click-through --zoom 1 --opacity 0.8`, `pin set ID --x 20 --y 10 --zoom 0.8 --opacity 0.75 --hidden`, `pin close ID`. |
| Close | Ran | `pin open FILE --hidden --click-through --zoom 1 --opacity 0.8`, `pin set ID --x 20 --y 10 --zoom 0.8 --opacity 0.75 --hidden`, `pin close ID`. |
| Picture a pin without showing it | Ran | `pin shot --file FILE --out pin.png`. |
| On-screen dragging | Pending | Live interaction was excluded. See `describe pin` for state commands. |
| Double-click collapse | Pending | Live interaction was excluded. See `describe pin` for state commands. |
| Hover controls | Pending | Live interaction was excluded. See `describe pin` for state commands. |
| Mouse wheel zoom | Pending | Live interaction was excluded. See `describe pin` for state commands. |
| Reset | Pending | Live interaction was excluded. See `describe pin` for state commands. |
| Copy | Pending | Live interaction was excluded. See `describe pin` for state commands. |
| Zoom step | Gap | No matching user preference in the schema. |
| Opacity step | Gap | No matching user preference in the schema. |
| Smoothing choice | Gap | No matching user preference in the schema. |
| Default anchor | Gap | No matching user preference in the schema. |
| Edge inset | Gap | No matching user preference in the schema. |
| Preserve center switch | Gap | No matching user preference in the schema. |
| Shadow switch | Gap | No matching user preference in the schema. |
| Border width | Gap | No matching user preference in the schema. |
| Border color | Gap | No matching user preference in the schema. |
| Background color | Gap | No matching user preference in the schema. |
| Minimized dimensions | Gap | No matching user preference in the schema. |
| Close-all shortcut | Gap | No matching user preference in the schema. |

## Movies and animation

[Animated gif maker](https://getsharex.com/docs/animated-gif-maker) · [Animated gif trimmer](https://getsharex.com/docs/animated-gif-trimmer) · [Video converter](https://getsharex.com/docs/video-converter) · [Video trimmer](https://getsharex.com/docs/video-trimmer) · [Video player](https://getsharex.com/docs/video-player) · [Video thumbnailer](https://getsharex.com/docs/video-thumbnailer)

| ShareX option or action | Status | Shatter command or limit |
| --- | --- | --- |
| Display recording | Pending | `record start` with `--display`, `--window` or `--area`, optionally `--gif`. Controls are `record pause`, `record resume`, `record stop`. No live frames. |
| Window recording | Pending | `record start` with `--display`, `--window` or `--area`, optionally `--gif`. Controls are `record pause`, `record resume`, `record stop`. No live frames. |
| Region recording | Pending | `record start` with `--display`, `--window` or `--area`, optionally `--gif`. Controls are `record pause`, `record resume`, `record stop`. No live frames. |
| Capture to GIF | Pending | `record start` with `--display`, `--window` or `--area`, optionally `--gif`. Controls are `record pause`, `record resume`, `record stop`. No live frames. |
| Pause | Pending | `record start` with `--display`, `--window` or `--area`, optionally `--gif`. Controls are `record pause`, `record resume`, `record stop`. No live frames. |
| Resume | Pending | `record start` with `--display`, `--window` or `--area`, optionally `--gif`. Controls are `record pause`, `record resume`, `record stop`. No live frames. |
| Stop | Pending | `record start` with `--display`, `--window` or `--area`, optionally `--gif`. Controls are `record pause`, `record resume`, `record stop`. No live frames. |
| Cursor visibility | Pending | `describe record start` lists per-run choices. No sound or live recording used. |
| Click effects | Pending | `describe record start` lists per-run choices. No sound or live recording used. |
| Capture duration | Pending | `describe record start` lists per-run choices. No sound or live recording used. |
| Recording controls | Pending | `describe record start` lists per-run choices. No sound or live recording used. |
| Capture rate | Pending | `describe record start` lists per-run choices. No sound or live recording used. |
| System audio | Pending | `describe record start` lists per-run choices. No sound or live recording used. |
| Microphone input | Access | `record start --microphone` needs separate consent. |
| Recorder state | Ran | `record status` was idle. |
| Generated AVC | Ran | `video sample --out FILE.mp4 --duration 2 --fps 10`, also with `--codec hevc`. `video info FILE` read avc1 and hvc1, 640 × 360, no audio tracks. |
| Generated HEVC | Ran | `video sample --out FILE.mp4 --duration 2 --fps 10`, also with `--codec hevc`. `video info FILE` read avc1 and hvc1, 640 × 360, no audio tracks. |
| Frame rate | Ran | `video sample --out FILE.mp4 --duration 2 --fps 10`, also with `--codec hevc`. `video info FILE` read avc1 and hvc1, 640 × 360, no audio tracks. |
| Video properties | Ran | `video sample --out FILE.mp4 --duration 2 --fps 10`, also with `--codec hevc`. `video info FILE` read avc1 and hvc1, 640 × 360, no audio tracks. |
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
| Lossless GIF trim | Gap | The current trim re-encodes GIF frames. |
| VP8 | Gap | No matching encoder choice in `describe video`. |
| VP9 | Gap | No matching encoder choice in `describe video`. |
| AV1 | Gap | No matching encoder choice in `describe video`. |
| MPEG-4 Part 2 | Gap | No matching encoder choice in `describe video`. |
| WebM | Gap | No matching encoder choice in `describe video`. |
| MKV | Gap | No matching encoder choice in `describe video`. |
| AVI | Gap | No matching encoder choice in `describe video`. |
| Manual GPU selection | Gap | No matching encoder choice in `describe video`. |
| Target bitrate | Gap | No matching encoder choice in `describe video`. |
| HDR tone-mapping control | Gap | No matching encoder choice in `describe video`. |
| FFmpeg arguments | Gap | No matching encoder choice in `describe video`. |
| Lossless trim selector | Gap | The trimming command takes times. It does not promise packet-level lossless cuts. |
| Keyframe seek | Gap | The trimming command takes times. It does not promise packet-level lossless cuts. |
| Twelve-frame scrub preview | Gap | The trimming command takes times. It does not promise packet-level lossless cuts. |
| Play | Pending | See [video edits](edit.md#videos) for the muted editor preview. |
| Pause | Pending | See [video edits](edit.md#videos) for the muted editor preview. |
| Seek | Pending | See [video edits](edit.md#videos) for the muted editor preview. |
| Playback volume | Gap | The editor is a muted preview. |
| Full-screen player | Gap | The editor is a muted preview. |
| Frame-step keys | Gap | The editor is a muted preview. |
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
| Keep separate files switch | Gap | Frame and sheet exports are separate commands. |
| Filename suffix | Gap | Frame and sheet exports are separate commands. |

## Files and system tools

[Hash checker](https://getsharex.com/docs/hash-checker) · [Index folder](https://getsharex.com/docs/index-folder) · [Metadata](https://getsharex.com/docs/metadata) · [Clipboard viewer](https://getsharex.com/docs/clipboard-viewer) · [Borderless window](https://getsharex.com/docs/borderless-window) · [Inspect window](https://getsharex.com/docs/inspect-window) · [Monitor test](https://getsharex.com/docs/monitor-test) · [Network monitor](https://getsharex.com/docs/network-monitor)

| ShareX option or action | Status | Shatter command or limit |
| --- | --- | --- |
| Hash one file | Ran | `hash FILE` then `hash FILE --check SHA256` against an independent digest. |
| Check reference digest | Ran | `hash FILE` then `hash FILE --check SHA256` against an independent digest. |
| Two-file hash comparison | Ran | `hash FILE --compare OTHER` matched a renamed copy and rejected a different picture with `match:false`. |
| CRC-32 | Gap | Only synchronous SHA-256 is exposed. |
| MD5 | Gap | Only synchronous SHA-256 is exposed. |
| SHA-1 | Gap | Only synchronous SHA-256 is exposed. |
| SHA-384 | Gap | Only synchronous SHA-256 is exposed. |
| SHA-512 | Gap | Only synchronous SHA-256 is exposed. |
| Hash progress | Gap | Only synchronous SHA-256 is exposed. |
| Hash cancellation | Gap | Only synchronous SHA-256 is exposed. |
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
| Custom CSS | Gap | HTML uses a fixed stylesheet. |
| Metadata report | Ran | `metadata FILE` and `image convert FILE --out clean.png`. Check the destination. This does not inspect visible content. |
| Freshly encoded PNG | Ran | `metadata FILE` and `image convert FILE --out clean.png`. Check the destination. This does not inspect visible content. |
| Filter by group | Ran | `metadata examples/receipt.png --find ExiF` returned the two image dimensions. |
| Tag filter | Ran | `metadata examples/receipt.png --find pixelwidth` returned 1200. |
| Filter by value | Ran | `metadata examples/receipt.png --find IEC61966` returned the color profile. |
| Movie properties | Ran | `metadata FILE.mp4 --find AVC1` matched the codec. The full report included size, duration, frame rate and audio track count. |
| Extended movie tags | Gap | Shatter reports basic properties on supported movies. |
| AVI and ASF tags | Gap | Shatter reports basic properties on supported movies. |
| Matroska tags | Gap | Shatter reports basic properties on supported movies. |
| Open metadata links | Gap | Tag values are data. Shatter does not launch embedded addresses. |
| Lossless tag removal | Gap | No in-place modification of originals. |
| Container-specific video tag removal | Gap | No in-place modification of originals. |
| Clipboard formats | Ran | `clipboard view --pasteboard NAME`, `clipboard read --pasteboard NAME` and add `--out FILE` to save a picture. Named board only. |
| Read text | Ran | `clipboard view --pasteboard NAME`, `clipboard read --pasteboard NAME` and add `--out FILE` to save a picture. Named board only. |
| Read image | Ran | `clipboard view --pasteboard NAME`, `clipboard read --pasteboard NAME` and add `--out FILE` to save a picture. Named board only. |
| Clipboard auto-refresh | Gap | Only explicit inspection and writes. |
| Format-by-format viewer | Gap | Only explicit inspection and writes. |
| Clear all clipboard formats | Gap | Only explicit inspection and writes. |
| DIB and DIBV5 | Windows | These use Windows clipboard formats, HWND, Windows styles or the Windows shell. |
| Win32 class and handle | Windows | These use Windows clipboard formats, HWND, Windows styles or the Windows shell. |
| Window styles | Windows | These use Windows clipboard formats, HWND, Windows styles or the Windows shell. |
| Extended styles | Windows | These use Windows clipboard formats, HWND, Windows styles or the Windows shell. |
| Taskbar exclusion | Windows | These use Windows clipboard formats, HWND, Windows styles or the Windows shell. |
| Restyle third-party Win32 borders | Windows | These use Windows clipboard formats, HWND, Windows styles or the Windows shell. |
| Top-level window bounds | Pending | `windows`, `inspect ID`. No inspection of the real desktop. |
| Process and title | Pending | `windows`, `inspect ID`. No inspection of the real desktop. |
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
| Motion speed | Gap | Static file previews and a timed panel only. |
| Wheel adjustment | Gap | Static file previews and a timed panel only. |
| Hide controls | Gap | Static file previews and a timed panel only. |
| Cycle patterns from keyboard | Gap | Static file previews and a timed panel only. |
| Timed full-screen monitor test | Pending | `monitor test grid --display ID --seconds 10 --front`, `monitor status`, `monitor stop`. Excluded from proof. |
| Automatic target | Gap | `network` supplies interface counters. These do not measure reachability. |
| Per-target ping | Gap | `network` supplies interface counters. These do not measure reachability. |
| Poll interval | Gap | `network` supplies interface counters. These do not measure reachability. |
| Time range | Gap | `network` supplies interface counters. These do not measure reachability. |
| Latency chart | Gap | `network` supplies interface counters. These do not measure reachability. |
| Availability | Gap | `network` supplies interface counters. These do not measure reachability. |
| Outage log | Gap | `network` supplies interface counters. These do not measure reachability. |
| Reconnection events | Gap | `network` supplies interface counters. These do not measure reachability. |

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
| Upload folder | Pending | Use `share folder DIR --uploader ID --yes`, `clipboard read --out FILE` then file upload, `uploader test ID --input-file FILE`, `share fetch URL_FILE --uploader ID --name FILE --yes`, `system open FILE upload` or `watch add DIR WORKFLOW`. Review originals before sending. |
| Upload clipboard image | Pending | Use `share folder DIR --uploader ID --yes`, `clipboard read --out FILE` then file upload, `uploader test ID --input-file FILE`, `share fetch URL_FILE --uploader ID --name FILE --yes`, `system open FILE upload` or `watch add DIR WORKFLOW`. Review originals before sending. |
| Upload from URL | Pending | Use `share folder DIR --uploader ID --yes`, `clipboard read --out FILE` then file upload, `uploader test ID --input-file FILE`, `share fetch URL_FILE --uploader ID --name FILE --yes`, `system open FILE upload` or `watch add DIR WORKFLOW`. Review originals before sending. |
| Drag and drop | Pending | Use `share folder DIR --uploader ID --yes`, `clipboard read --out FILE` then file upload, `uploader test ID --input-file FILE`, `share fetch URL_FILE --uploader ID --name FILE --yes`, `system open FILE upload` or `watch add DIR WORKFLOW`. Review originals before sending. |
| Watch directory | Pending | Use `share folder DIR --uploader ID --yes`, `clipboard read --out FILE` then file upload, `uploader test ID --input-file FILE`, `share fetch URL_FILE --uploader ID --name FILE --yes`, `system open FILE upload` or `watch add DIR WORKFLOW`. Review originals before sending. |
| URL shortening | Pending | Use a configured URL profile, `system share ID` or `share link ID open --front`. |
| Share URL | Pending | Use a configured URL profile, `system share ID` or `share link ID open --front`. |
| Open result | Pending | Use a configured URL profile, `system share ID` or `share link ID open --front`. |
| After-upload results | Ran | `share history`, `share link ID show`, `share link ID copy --pasteboard NAME`, `share link ID qr --out FILE`. QR requires a web link. A local file receipt was refused. |
| Link lookup | Ran | `share history`, `share link ID show`, `share link ID copy --pasteboard NAME`, `share link ID qr --out FILE`. QR requires a web link. A local file receipt was refused. |
| Copy URL | Ran | `share history`, `share link ID show`, `share link ID copy --pasteboard NAME`, `share link ID qr --out FILE`. QR requires a web link. A local file receipt was refused. |
| QR of URL | Ran | `share history`, `share link ID show`, `share link ID copy --pasteboard NAME`, `share link ID qr --out FILE`. QR requires a web link. A local file receipt was refused. |
| Cancel transfer | Ran | `uploader test slow34 --input-file FILE --transfer parity34slow` against `/slow`. `share status parity34slow` reported 32 bytes sent. `share cancel parity34slow` stopped the wait with exit 7. |
| Progress by transfer ID | Ran | `uploader test slow34 --input-file FILE --transfer parity34slow` against `/slow`. `share status parity34slow` reported 32 bytes sent. `share cancel parity34slow` stopped the wait with exit 7. |
| Send deletion request | Pending | `share delete ID --yes`. No deletion request made. |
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
| Shortener destination | Pending | See [uploader profiles](../skills/shatter/REFERENCE.md). No deletion requests. |
| Link destination | Pending | See [uploader profiles](../skills/shatter/REFERENCE.md). No deletion requests. |
| DELETE | Pending | See [uploader profiles](../skills/shatter/REFERENCE.md). No deletion requests. |
| Random choice | Ran | `uploader test choice34 --input-file FILE --choice 1 --value-file VALUE` on `/form` returned output with the supplied value, second option, random option and encoded demo. No interactive prompts. |
| Selection | Ran | `uploader test choice34 --input-file FILE --choice 1 --value-file VALUE` on `/form` returned output with the supplied value, second option, random option and encoded demo. No interactive prompts. |
| Input prompt | Ran | `uploader test choice34 --input-file FILE --choice 1 --value-file VALUE` on `/form` returned output with the supplied value, second option, random option and encoded demo. No interactive prompts. |
| Output prompt | Ran | `uploader test choice34 --input-file FILE --choice 1 --value-file VALUE` on `/form` returned output with the supplied value, second option, random option and encoded demo. No interactive prompts. |
| Base64 | Ran | `uploader test choice34 --input-file FILE --choice 1 --value-file VALUE` on `/form` returned output with the supplied value, second option, random option and encoded demo. No interactive prompts. |
| Error mapping | Ran | `uploader test error34 --file sample.png` on `/error` surfaced the mock refusal from JSON and HTTP 422. |
| Deletion link | Pending | No deletion link stored or used. |
| Full JSONPath queries | Gap | Use keys and array indices. Requests take explicit choices and return results. |
| Interactive prompt windows | Gap | Use keys and array indices. Requests take explicit choices and return results. |
| Recursive folder upload | Gap | Use keys and array indices. Requests take explicit choices and return results. |
| Post-upload action chooser | Gap | Use keys and array indices. Requests take explicit choices and return results. |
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
| FTP | Gap | `share browse` covers local folders and configured SFTP. Receipts only cover Shatter’s own transfers. |
| FTPS | Gap | `share browse` covers local folders and configured SFTP. Receipts only cover Shatter’s own transfers. |
| S3 listing | Gap | `share browse` covers local folders and configured SFTP. Receipts only cover Shatter’s own transfers. |
| Remote search | Gap | `share browse` covers local folders and configured SFTP. Receipts only cover Shatter’s own transfers. |
| Sort controls | Gap | `share browse` covers local folders and configured SFTP. Receipts only cover Shatter’s own transfers. |
| Remote download | Gap | `share browse` covers local folders and configured SFTP. Receipts only cover Shatter’s own transfers. |
| Remote folder creation | Gap | `share browse` covers local folders and configured SFTP. Receipts only cover Shatter’s own transfers. |
| Rename | Gap | `share browse` covers local folders and configured SFTP. Receipts only cover Shatter’s own transfers. |
| Remote image preview | Gap | `share browse` covers local folders and configured SFTP. Receipts only cover Shatter’s own transfers. |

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
| Hotkey assignment | Pending | See `keys set JSON`, `workflow set NAME FILE`, `FILE -task NAME`, `-workflow NAME`, `up`, `settings set sound true`. No system bindings or sound changes tested. |
| Custom workflow binding | Pending | See `keys set JSON`, `workflow set NAME FILE`, `FILE -task NAME`, `-workflow NAME`, `up`, `settings set sound true`. No system bindings or sound changes tested. |
| Workflow CLI alias | Pending | See `keys set JSON`, `workflow set NAME FILE`, `FILE -task NAME`, `-workflow NAME`, `up`, `settings set sound true`. No system bindings or sound changes tested. |
| Startup | Pending | See `keys set JSON`, `workflow set NAME FILE`, `FILE -task NAME`, `-workflow NAME`, `up`, `settings set sound true`. No system bindings or sound changes tested. |
| Notification sounds | Pending | See `keys set JSON`, `workflow set NAME FILE`, `FILE -task NAME`, `-workflow NAME`, `up`, `settings set sound true`. No system bindings or sound changes tested. |
| Multiple simultaneous installed instances | Gap | Shatter has one signed resident per home. Development tools isolate a checkout. No in-app release channel switch. |
| Portable configuration precedence | Gap | Shatter has one signed resident per home. Development tools isolate a checkout. No in-app release channel switch. |
| Per-launch shortcut suppression | Gap | Shatter has one signed resident per home. Development tools isolate a checkout. No in-app release channel switch. |
| Install development build from preferences | Gap | Shatter has one signed resident per home. Development tools isolate a checkout. No in-app release channel switch. |
| Registry policy for updates | Windows | Windows registry, Explorer and Windows setup switches are platform specific. Mac installation uses `tools/install`. |
| Registry upload policy | Windows | Windows registry, Explorer and Windows setup switches are platform specific. Mac installation uses `tools/install`. |
| Registry logging policy | Windows | Windows registry, Explorer and Windows setup switches are platform specific. Mac installation uses `tools/install`. |
| Registry personal path | Windows | Windows registry, Explorer and Windows setup switches are platform specific. Mac installation uses `tools/install`. |
| Explorer shell commands | Windows | Windows registry, Explorer and Windows setup switches are platform specific. Mac installation uses `tools/install`. |
| Silent installer | Windows | Windows registry, Explorer and Windows setup switches are platform specific. Mac installation uses `tools/install`. |
| Very silent installer | Windows | Windows registry, Explorer and Windows setup switches are platform specific. Mac installation uses `tools/install`. |
| Skip launch installer flag | Windows | Windows registry, Explorer and Windows setup switches are platform specific. Mac installation uses `tools/install`. |
| Installer update flag | Windows | Windows registry, Explorer and Windows setup switches are platform specific. Mac installation uses `tools/install`. |
| Remappable editor shortcuts | Gap | No matching keys in the checked schema. Shatter targets macOS. |
| Theme icon packs | Gap | No matching keys in the checked schema. Shatter targets macOS. |
| Menu spacing | Gap | No matching keys in the checked schema. Shatter targets macOS. |
| Sidebar spacing | Gap | No matching keys in the checked schema. Shatter targets macOS. |
| Custom accent | Gap | No matching keys in the checked schema. Shatter targets macOS. |
| Full UI translations | Gap | No matching keys in the checked schema. Shatter targets macOS. |
| Cross-platform build selector | Gap | No matching keys in the checked schema. Shatter targets macOS. |

## Legacy shortcut reference

[Keybinds](https://getsharex.com/docs/keybinds)

| ShareX option or action | Status | Shatter command or limit |
| --- | --- | --- |
| Press or Insert to begin | Ran | `overlay down 45 45` on a frozen file. No Insert key tested. |
| Delete a mark | Ran | `edit ID remove m2` on the mark fixture. |
| Shift+Delete all marks | Gap | `edit ID reset` also resets the document. There is no marks-only shortcut established here. |
| Ctrl+C geometry | Gap | `overlay state` reports a rectangle. A geometry-copy shortcut remains open. |
| Ctrl+V stamp or label | Pending | A named pasteboard read and an image mark ran separately. Direct paste in the editor needs a window run. |
| Ctrl+D duplicate | Gap | Adding a new mark is possible. A dedicated duplicate operation was not found. |
| Ctrl+Z and Ctrl+Y history | Ran | `edit ID undo` and `edit ID redo` on the file document. |
| Arrows to move | Ran | `overlay key right` nudged a file selection one point. Use `edit ID move MARK DX DY` for a mark. |
| Ctrl+arrows lower corner | Gap | Exact corner accelerators are missing. Change mark bounds with `edit ID set MARK`. |
| Alt+arrows upper corner | Gap | Exact corner accelerators are missing. Change mark bounds with `edit ID set MARK`. |
| Shift+arrows larger move | Ran | `overlay key right --shift` moved the file rectangle ten points. |
| Home to top | Ran | `edit ID order m2 front`, `back`, `up` and `down` all changed the stack. |
| End to bottom | Ran | `edit ID order m2 front`, `back`, `up` and `down` all changed the stack. |
| Page Up one layer | Ran | `edit ID order m2 front`, `back`, `up` and `down` all changed the stack. |
| Page Down one layer | Ran | `edit ID order m2 front`, `back`, `up` and `down` all changed the stack. |
| Wheel to size the loupe | Gap | No matching bindings verified in the selection tool. |
| Ctrl to draw over existing shapes | Gap | No matching bindings verified in the selection tool. |
| Release or Insert to finish | Ran | `overlay up 230 170` after down and move produced 185 × 125. |
| Right button or Delete during a drag | Pending | Check the cancellation gesture separately from dismissing the overlay. |
| Ctrl-drag reposition | Ran | `overlay key space` during a drag, move and `overlay key space-up` translated a 270 × 270 selection without resizing it. |
| Shift-drag equal dimensions | Ran | `overlay key square` then dragged a 270 × 270 square on a file. |
| Alt-drag preset snap | Pending | Saved size ran separately. Snapping gestures need a window run. |
| Click to select a mark | Pending | File edit commands cover move and removal. Check the hit targets on a real editor. |
| Drag a selected mark | Pending | File edit commands cover move and removal. Check the hit targets on a real editor. |
| Right-click mark removal | Pending | File edit commands cover move and removal. Check the hit targets on a real editor. |
| Escape or secondary click to dismiss | Ran | `overlay key escape` ended the offscreen session. A subsequent `overlay close` returned unchanged. |
| Tab or middle click to toggle tools | Pending | `overlay tool select` ran. The exact accelerator is a separate check. |
| Space for all displays | Pending | The file run did not capture a display. See [capture](#capture-and-selection) for command routes. |
| Number for one display | Pending | The file run did not capture a display. See [capture](#capture-and-selection) for command routes. |
| Tilde for active display | Pending | The file run did not capture a display. See [capture](#capture-and-selection) for command routes. |
| Return or double click for several areas | Pending | The file run did not capture a display. See [capture](#capture-and-selection) for command routes. |
| Middle-button pan | Pending | Check viewport behavior in the editor window. |
| Ctrl-wheel anchored zoom | Pending | Check viewport behavior in the editor window. |
| Ctrl+plus to enlarge | Pending | Check viewport behavior in the editor window. |
| Ctrl+minus to shrink | Pending | Check viewport behavior in the editor window. |
| Ctrl+0 reset | Pending | Check viewport behavior in the editor window. |
| Ctrl+Alt+0 fit | Pending | Check viewport behavior in the editor window. |
| Enter to continue | Pending | The legacy task continuation keys need interactive proof. |
| Space or secondary click to skip | Pending | The legacy task continuation keys need interactive proof. |
| Escape to stop workflow | Pending | The legacy task continuation keys need interactive proof. |
| Ctrl+S write | Ran | `save latest --folder DIR --pattern '%yy-%i{4}'` and `export latest --out FILE.png` wrote new files. |
| Ctrl+Shift+S choose path | Ran | `save latest --folder DIR --pattern '%yy-%i{4}'` and `export latest --out FILE.png` wrote new files. |
| Ctrl+C image | Ran | `clipboard write latest --pasteboard NAME` used an isolated board. |
| Ctrl+U send | Ran | `share latest --uploader localdemo` reached the local mock host only. |
| Ctrl+P paper output | Pending | `print ID --yes` was excluded. |
| M select | Ran | `overlay tool select` on a file. The shared Mac selection key is V. |
| O outlined text | Ran | `edit latest add text --x 90 --y 240 --text Test --outline --size 80`. |
| T backed text | Ran | `edit latest add text --x 350 --y 240 --text Fill --fill '#FFFFFF' --size 80`. |
| C crop | Ran | `edit ID crop 60 70 400 230`. |
| X strip removal | Ran | `edit latest add cut --y 270 --h 20 --edge straight`. X is a cover in the Mac editor. |
| Pin primary drag | Ran | `pin set ID --x 20 --y 10 --zoom 0.8 --opacity 0.75 --hidden` changed hidden pin state. The Mac fade modifier is Option. |
| Pin wheel or plus and minus | Ran | `pin set ID --x 20 --y 10 --zoom 0.8 --opacity 0.75 --hidden` changed hidden pin state. The Mac fade modifier is Option. |
| Pin Ctrl-wheel fade | Ran | `pin set ID --x 20 --y 10 --zoom 0.8 --opacity 0.75 --hidden` changed hidden pin state. The Mac fade modifier is Option. |
| Pin Escape or secondary click | Ran | `pin close ID` closed a hidden pin. No physical click. |
| Pin middle-button reset | Pending | Reset and copy shortcuts need verification. |
| Pin Ctrl+C | Pending | Reset and copy shortcuts need verification. |
| Pin double-click collapse | Gap | The documented Mac double click closes the pin. |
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
| 01 Library | Pending | `history list` ran. The window and its secondary menu need a visual pass. |
| 02 Context actions | Pending | `history list` ran. The window and its secondary menu need a visual pass. |
| 03 Capture choices | Ran | `tray state` and `tray shot FILE` showed area, screen and last selection. No capture performed. |
| 04 Send choices | Pending | A named board and mock host ran separately. No live menu selection. |
| 05 Send clipboard image | Pending | A named board and mock host ran separately. No live menu selection. |
| 06 Tools collection | Gap | `tray state` lists capture, text and scrolling actions but lacks the full toolbox menu. |
| 07 Color conversion | Ran | `color convert '#087D3D'`. |
| 08 Display eyedropper | Pending | `color pick FILE X Y` only sampled a file. |
| 09 Video export | Ran | `video render FILE --mute --width 320 --out export.mp4` on generated frames. |
| 10 Picture marks | Ran | `edit ID apply examples/marks.json` then `export ID --out FILE.png`. |
| 11 Effects panel | Ran | `effects sheet FILE --out effects.png` rendered the samples. |
| 12 Sheet composer | Ran | `combine A B C --direction horizontal --wrap 2 --out rows.png` exercised the layout. |
| 13 Follow-up tasks | Ran | `workflow check ReadDemo` then `workflow run ReadDemo FILE` executed a read step. |
| 14 After sending | Gap | Receipt commands exist. No equivalent configurable post-upload menu. |
| 15 Imgur profile | Access | Provider setup requires account access. No credentials used. |
| 16 S3 profile | Access | Provider setup requires account access. No credentials used. |
| 17 Uploader profile | Ran | `uploader show json34` and `uploader test json34 --file sample.png` used loopback. |
| 18 General preferences | Ran | `settings list` and `settings get after_select` read local settings. |
| 19 Theme view | Gap | The settings list lacks equivalent theme configuration. |
| 20 Alternate theme view | Gap | The settings list lacks equivalent theme configuration. |
| 21 Notification settings | Ran | `settings apply '{"toast":false,"sound":false}'` kept file runs quiet. |
| 22 Image settings | Ran | `image formats` listed encoders. Per-format settings are compared above. |
| 23 Capture defaults | Ran | `settings apply '{"copy_after_capture":false,"save_after_capture":false}'` in development. |
| 24 Selection behavior | Ran | `overlay open FILE --after-select adjust` kept the selected rectangle adjustable. |
| 25 Recording defaults | Pending | Only generated videos were exercised. |
| 26 Recording details | Pending | Only generated videos were exercised. |
| 27 Shortcut table | Ran | `keys list` was inspected in development with no registrations. |
| 28 Capture log | Ran | `history list` and `history search tag:demo`. |
| 29 Picture grid | Pending | The gallery view needs a visual check. |

## Published action recipes

[Actions](https://getsharex.com/actions)

| ShareX option or action | Status | Shatter command or limit |
| --- | --- | --- |
| WebP quality 75 | Ran | `image convert FILE --quality 75 --out act.webp` returned WebP and 22,806 bytes. |
| Palette-quantized PNG | Gap | The PNG optimizer preserves pixels. It does not expose a lossy palette selector. |
| Lossless PNG optimization | Ran | `image convert FILE --optimize-png --out act.png` gave 55,784 bytes and no changed pixels. |
| JPEG at 90 | Ran | `image convert FILE --quality 90 --out act90.jpg` and quality 85 returned 114,156 and 109,744 bytes. External engines and exact chroma settings are separate. |
| JPEG at 85 | Ran | `image convert FILE --quality 90 --out act90.jpg` and quality 85 returned 114,156 and 109,744 bytes. External engines and exact chroma settings are separate. |
| AVC conversion | Ran | `video render FILE --mute --width 320 --out export.mp4`. File conversion only. Encoder flags and AAC settings differ. |
| HEVC transcoding preset | Gap | HEVC samples worked. Shatter has no native equivalent for these exact transcode recipes. |
| VP8 with Vorbis | Gap | HEVC samples worked. Shatter has no native equivalent for these exact transcode recipes. |
| VP9 with Vorbis | Gap | HEVC samples worked. Shatter has no native equivalent for these exact transcode recipes. |
| AV1 with Opus | Gap | HEVC samples worked. Shatter has no native equivalent for these exact transcode recipes. |
| Xvid with MP3 | Gap | HEVC samples worked. Shatter has no native equivalent for these exact transcode recipes. |
| Animated GIF recipe | Ran | `video gif FILE --fps 8 --width 260 --out short.gif`, `video webp FILE --fps 6 --width 280 --out short.webp` or `video apng`. These exercise the output types. |
| Animated WebP recipe | Ran | `video gif FILE --fps 8 --width 260 --out short.gif`, `video webp FILE --fps 6 --width 280 --out short.webp` or `video apng`. These exercise the output types. |
| Animated PNG recipe | Ran | `video gif FILE --fps 8 --width 260 --out short.gif`, `video webp FILE --fps 6 --width 280 --out short.webp` or `video apng`. These exercise the output types. |
| Generic ZIP compression | Gap | The library backup utility packages captures. No general-purpose archive action was established. |
| Generic 7z compression | Gap | The library backup utility packages captures. No general-purpose archive action was established. |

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
| [Post 4](https://x.com/ShareX/status/2116491626273280239) | Gap | Layered photo editor |
| [Post 5](https://x.com/ShareX/status/2115021425107202191) | Ran | Local statistics and PNG via `history stats today --out counts.png` |
| [Post 6](https://x.com/ShareX/status/2108596557125910733) | Gap | Full recorder setup on a floating bar |
| [Post 7](https://x.com/ShareX/status/2107940507393613826) | Access | Camera overlay needs consent |
| [Post 8](https://x.com/ShareX/status/2107861375238434984) | Gap | CRT preset |
| [Post 9](https://x.com/ShareX/status/2107454339803414603) | Access | Simultaneous system and microphone audio needs consent |
| [Post 10](https://x.com/ShareX/status/2105598038114746418) | Ran | GIF ranges via `video trim` |
| [Post 11](https://x.com/ShareX/status/2105296998295380345) | Gap | Theme switch in the title bar |
| [Post 12](https://x.com/ShareX/status/2102223097982066712) | Access | Storage operations require servers and credentials |
| [Post 13](https://x.com/ShareX/status/2101522182975193434) | Ran | Batch resize, conversion and watermark via `resize` and `effects batch` |
| [Post 14](https://x.com/ShareX/status/2100333297788129433) | Gap | Hide individual utilities |
| [Post 15](https://x.com/ShareX/status/2099996175860461577) | Gap | Automatically highlight the pointer during recording |
| [Post 16](https://x.com/ShareX/status/2096602597134110879) | Ran | Time selection via `video trim` |
| [Post 17](https://x.com/ShareX/status/2093938295751291024) | Gap | Detect disconnects in network history |
| [Post 18](https://x.com/ShareX/status/2091345454017503610) | Note | Anniversary |
| [Post 19](https://x.com/ShareX/status/2086892296524415378) | Gap | Snap a measured rectangle to content. `overlay ruler` measures a color run. |
| [Post 20](https://x.com/ShareX/status/2072210469838864497) | Note | Milestone |
| [Post 21](https://x.com/ShareX/status/2070997583984492789) | Ran | Foreground isolation via `cutout` |
| [Post 22](https://x.com/ShareX/status/2069905786566770876) | Ran | Comparison via `compare` |
| [Post 23](https://x.com/ShareX/status/2069111712028979210) | Gap | Reconfigure tools and shortcuts |
| [Post 24](https://x.com/ShareX/status/2061155932155895879) | Gap | Temporarily hide toolbars |
| [Post 25](https://x.com/ShareX/status/2060915206973276617) | Pending | Circle rotation gesture |
| [Post 26](https://x.com/ShareX/status/2057462804118995010) | Gap | Custom application accent |
| [Post 27](https://x.com/ShareX/status/2051684934868234331) | Gap | Choose between editor generations |
| [Post 28](https://x.com/ShareX/status/2051268896234029473) | Gap | Arrow selector and interactive center handle |
| [Post 29](https://x.com/ShareX/status/2041953520706875831) | Ran | Platform glyph via `edit ID add emoji`. No Windows artwork. |
| [Post 30](https://x.com/ShareX/status/1972233757844525370) | Ran | Spotlight via `overlay tool spotlight` |
| [Post 31](https://x.com/ShareX/status/1954367725108609092) | Gap | Import an entire image directory at once |
| [Post 32](https://x.com/ShareX/status/1948417914949763484) | Pending | History context controls |
| [Post 33](https://x.com/ShareX/status/1944475051455369299) | Ran | Favorite via `history tag latest favorite` |
| [Post 34](https://x.com/ShareX/status/1942946957145563286) | Gap | Free editing of history metadata. Storage migration is product-specific. |
| [Post 35](https://x.com/ShareX/status/1938432188464152825) | Note | Distribution packaging |
| [Post 36](https://x.com/ShareX/status/1933237028709179609) | Gap | Automatically hide desktop icons |
| [Post 37](https://x.com/ShareX/status/1927066634470011177) | Pending | Live QR selection |
| [Post 38](https://x.com/ShareX/status/1920392978343833909) | Ran | Read via `metadata` and re-encode via `image convert` |
| [Post 39](https://x.com/ShareX/status/1918243985883029785) | Pending | Dark scrollbar visibility |
| [Post 40](https://x.com/ShareX/status/1868484159284392302) | Note | Obsolete profile syntax |
| [Post 41](https://x.com/ShareX/status/1809810873847828676) | Gap | Sounds per action |
| [Post 42](https://x.com/ShareX/status/1739498279048536202) | Pending | Live scrolling UI |
| [Post 43](https://x.com/ShareX/status/1739156529612198280) | Pending | QR controls in a window |
| [Post 44](https://x.com/ShareX/status/1738778687363833873) | Pending | Recorder preferences window |
| [Post 45](https://x.com/ShareX/status/1738465768424010021) | Pending | Hash result controls |
| [Post 46](https://x.com/ShareX/status/1737300998865961232) | Pending | Inspection panel |
| [Post 47](https://x.com/ShareX/status/1730456717182259618) | Gap | Particle backgrounds and edge overlap |
| [Post 48](https://x.com/ShareX/status/1711255752470405319) | Ran | Pin adjustment via `pin set` on a hidden fixture |
| [Post 49](https://x.com/ShareX/status/1703405451755348381) | Windows | Desktop Duplication with NVIDIA encoding |
| [Post 50](https://x.com/ShareX/status/1703405447821009408) | Windows | GPU path specific to Windows |
| [Post 51](https://x.com/ShareX/status/1566471627000479745) | Gap | Move a paused selection |
| [Post 52](https://x.com/ShareX/status/1566154367887183873) | Pending | Pause in a live recording |
| [Post 53](https://x.com/ShareX/status/1558720652768694273) | Pending | Appearance switching |
| [Post 54](https://x.com/ShareX/status/1553798642523316224) | Pending | Change shortcuts from the primary window |
| [Post 55](https://x.com/ShareX/status/1552138814973480962) | Pending | Launch pin from every listed surface |
| [Post 56](https://x.com/ShareX/status/1550406179003813894) | Ran | Pin via `pin open --hidden` |
| [Post 57](https://x.com/ShareX/status/1428506941777715201) | Ran | Basic glow via `effects sheet`. Gradient controls differ. |
| [Post 58](https://x.com/ShareX/status/1404424993660936193) | Pending | Quick combine from a multi-selection |
| [Post 59](https://x.com/ShareX/status/1300199776126996481) | Note | Community gallery |
| [Post 60](https://x.com/ShareX/status/1295347012775358465) | Access | Verify paste into another application |
| [Post 61](https://x.com/ShareX/status/1289192041398726659) | Gap | Portable effect packages |
| [Post 62](https://x.com/ShareX/status/1288114777181437956) | Gap | Gradient preset editor |
| [Post 63](https://x.com/ShareX/status/1285734759251968001) | Ran | Draw text via `effects apply` |
| [Post 64](https://x.com/ShareX/status/1239899819910541313) | Ran | Repair via `overlay tool erase`. Use opaque redaction for secrets. |
| [Post 65](https://x.com/ShareX/status/1207023568854360066) | Gap | Scatter images chosen from a directory |

## Additional choices from release notes

[Changelog](https://getsharex.com/changelog)

| ShareX option or action | Status | Shatter command or limit |
| --- | --- | --- |
| Camera overlay | Access | Camera permission and explicit consent are required. No camera was used. |
| Restart recording | Gap | Recording is session-based with a limited set of per-run controls. |
| Move paused area | Gap | Recording is session-based with a limited set of per-run controls. |
| Timer visibility switch | Gap | Recording is session-based with a limited set of per-run controls. |
| Button label switch | Gap | Recording is session-based with a limited set of per-run controls. |
| Automatic codec fallback | Gap | Recording is session-based with a limited set of per-run controls. |
| GIF palette selection | Gap | Recording is session-based with a limited set of per-run controls. |
| Dither mode | Gap | Recording is session-based with a limited set of per-run controls. |
| Two-pass recording | Gap | Recording is session-based with a limited set of per-run controls. |
| Audio-only capture | Gap | Recording is session-based with a limited set of per-run controls. |
| Opus audio | Gap | Recording is session-based with a limited set of per-run controls. |
| Preflight device menu | Gap | Recording is session-based with a limited set of per-run controls. |
| Hide desktop icons | Gap | No equivalent keys in the settings schema. |
| Capture crosshair setting | Gap | No equivalent keys in the settings schema. |
| Restrict cursor to monitor | Gap | No equivalent keys in the settings schema. |
| Region FPS cap | Gap | No equivalent keys in the settings schema. |
| Per-tool magnifier size | Gap | No equivalent keys in the settings schema. |
| Per-tool magnifier pixel count | Gap | No equivalent keys in the settings schema. |
| Selection animation switch | Gap | No equivalent keys in the settings schema. |
| Region dim strength | Gap | No equivalent keys in the settings schema. |
| Active monitor toolbar following | Gap | No equivalent keys in the settings schema. |
| Scroll to top before start | Gap | Still-image stitching accepts a known step. Live scrolling has fewer overrides. |
| Scrolling start delay | Gap | Still-image stitching accepts a known step. Live scrolling has fewer overrides. |
| Scroll amount | Gap | Still-image stitching accepts a known step. Live scrolling has fewer overrides. |
| Scroll interval | Gap | Still-image stitching accepts a known step. Live scrolling has fewer overrides. |
| Ignored bottom edge setting | Gap | Still-image stitching accepts a known step. Live scrolling has fewer overrides. |
| Live preview panning | Gap | Still-image stitching accepts a known step. Live scrolling has fewer overrides. |
| Toolbar lock | Gap | The file edit schema exposes a smaller set of controls. See [marks](edit.md). |
| Insert picture below | Gap | The file edit schema exposes a smaller set of controls. See [marks](edit.md). |
| Insert picture to the right | Gap | The file edit schema exposes a smaller set of controls. See [marks](edit.md). |
| Font search | Gap | The file edit schema exposes a smaller set of controls. See [marks](edit.md). |
| Step tail | Gap | The file edit schema exposes a smaller set of controls. See [marks](edit.md). |
| Gradient lettering | Gap | The file edit schema exposes a smaller set of controls. See [marks](edit.md). |
| Sawtooth cut | Gap | The file edit schema exposes a smaller set of controls. See [marks](edit.md). |
| Favorite effects | Gap | The file edit schema exposes a smaller set of controls. See [marks](edit.md). |
| Classic arrow selector | Gap | The file edit schema exposes a smaller set of controls. See [marks](edit.md). |
| Shadow per-mark offsets | Gap | The file edit schema exposes a smaller set of controls. See [marks](edit.md). |
| Sticker browser | Gap | The file edit schema exposes a smaller set of controls. See [marks](edit.md). |
| Individual gradient stop positions | Gap | None is a dedicated parameter in the effect catalog. |
| Reverse stops | Gap | None is a dedicated parameter in the effect catalog. |
| Interpolation choice | Gap | None is a dedicated parameter in the effect catalog. |
| Compositing mode | Gap | None is a dedicated parameter in the effect catalog. |
| Auto-crop padding | Gap | None is a dedicated parameter in the effect catalog. |
| Pixelation border | Gap | None is a dedicated parameter in the effect catalog. |
| Particles beyond edge | Gap | None is a dedicated parameter in the effect catalog. |
| Tile effect | Gap | None is a dedicated parameter in the effect catalog. |
| Slice effect | Gap | None is a dedicated parameter in the effect catalog. |
| Random watermark | Gap | None is a dedicated parameter in the effect catalog. |
| Multicolor border | Gap | None is a dedicated parameter in the effect catalog. |
| Selective color palette | Gap | None is a dedicated parameter in the effect catalog. |
| JPEG chroma subsampling | Gap | See `image formats` for actual encoder choices. PNG optimization does not expose a manual filter selector. |
| PNG compression level | Gap | See `image formats` for actual encoder choices. PNG optimization does not expose a manual filter selector. |
| PNG filter picker | Gap | See `image formats` for actual encoder choices. PNG optimization does not expose a manual filter selector. |
| BMP bit depth | Gap | See `image formats` for actual encoder choices. PNG optimization does not expose a manual filter selector. |
| Auto-switch PNG to JPEG | Gap | See `image formats` for actual encoder choices. PNG optimization does not expose a manual filter selector. |
| GIF quantizer control | Gap | See `image formats` for actual encoder choices. PNG optimization does not expose a manual filter selector. |
| Column widths | Gap | The CLI supports search, tagging and capture details. |
| Dedicated favorite button | Gap | The CLI supports search, tagging and capture details. |
| Rename source file | Gap | The CLI supports search, tagging and capture details. |
| History autocomplete | Gap | The CLI supports search, tagging and capture details. |
| Bulk link copy | Gap | The CLI supports search, tagging and capture details. |
| Thumbnail click mapping | Gap | The CLI supports search, tagging and capture details. |
| Thumbnail title location | Gap | The CLI supports search, tagging and capture details. |
| Automatic preview visibility | Gap | The CLI supports search, tagging and capture details. |
| Two-digit year token | Ran | `name preview '%yy-%i{4}-%radjective-%ranimal-%remoji{2}-%rn{4}-%rna{4}-%rf{FILE.txt}' --id latest` read a local two-line list. |
| Random words | Ran | `name preview '%yy-%i{4}-%radjective-%ranimal-%remoji{2}-%rn{4}-%rna{4}-%rf{FILE.txt}' --id latest` read a local two-line list. |
| Random emoji | Ran | `name preview '%yy-%i{4}-%radjective-%ranimal-%remoji{2}-%rn{4}-%rna{4}-%rf{FILE.txt}' --id latest` read a local two-line list. |
| Random line from file | Ran | `name preview '%yy-%i{4}-%radjective-%ranimal-%remoji{2}-%rn{4}-%rna{4}-%rf{FILE.txt}' --id latest` read a local two-line list. |
| Random digits | Ran | `name preview '%yy-%i{4}-%radjective-%ranimal-%remoji{2}-%rn{4}-%rna{4}-%rf{FILE.txt}' --id latest` read a local two-line list. |
| Unambiguous random text | Ran | `name preview '%yy-%i{4}-%radjective-%ranimal-%remoji{2}-%rn{4}-%rna{4}-%rf{FILE.txt}' --id latest` read a local two-line list. |
| Auto-incrementing counter | Ran | `save latest --folder DIR --pattern '%yy-%i{4}'` twice wrote 26-0001.png and 26-0002.png. Preview left the counter unchanged. |
| Favorite by tag | Ran | `history tag latest favorite` then `history search tag:favorite` returned the marked capture. |
| Time-zone override | Gap | Use `name preview PATTERN` to check actual supported tokens. |
| Custom subfolder token pattern | Gap | Use `name preview PATTERN` to check actual supported tokens. |
| Per-action sounds | Gap | No equivalent options in the app settings returned by the resident. |
| Custom sound files | Gap | No equivalent options in the app settings returned by the resident. |
| Notification fade timing | Gap | No equivalent options in the app settings returned by the resident. |
| Toast button sizing | Gap | No equivalent options in the app settings returned by the resident. |
| Pointer-specific toast actions | Gap | No equivalent options in the app settings returned by the resident. |
| Toast placement | Gap | No equivalent options in the app settings returned by the resident. |
| Always-on-top library switch | Gap | No equivalent options in the app settings returned by the resident. |
| UI spacing | Gap | No equivalent options in the app settings returned by the resident. |
| Cross-platform browser extension | Gap | No equivalent options in the app settings returned by the resident. |
| Hidden tools in menu | Gap | No equivalent options in the app settings returned by the resident. |
| Secondary uploader | Gap | The tested path uses one explicit JSON profile and a confirmed receipt. |
| Route by extension | Gap | The tested path uses one explicit JSON profile and a confirmed receipt. |
| Pre-copy predicted URL | Gap | The tested path uses one explicit JSON profile and a confirmed receipt. |
| Regex rewrite of final link | Gap | The tested path uses one explicit JSON profile and a confirmed receipt. |
| Built-in transfer retries | Gap | The tested path uses one explicit JSON profile and a confirmed receipt. |
| Uploader export | Gap | The tested path uses one explicit JSON profile and a confirmed receipt. |
| SXCU editor with syntax highlighting | Gap | The tested path uses one explicit JSON profile and a confirmed receipt. |
| XML and JSON pretty printing | Gap | The tested path uses one explicit JSON profile and a confirmed receipt. |
| Old template migration | Gap | The tested path uses one explicit JSON profile and a confirmed receipt. |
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

The [public changelog](https://getsharex.com/changelog) has 121 dated headings from March 2010 through November 2026. Each link points to the original notes. The middle column counts HTML list entries, including nested choices, maintenance and section labels. A release can list the same action more than once. These counts stay separate from the option totals. The [item tables](#changelog-by-item) follow the release summaries.

| Release | Entries | What carries over |
| --- | ---: | --- |
| [ShareX 22.5.0](https://getsharex.com/changelog#v22.5.0) | 52 | OCR paragraph grouping and history search ran. GIF crops re-encode frames. Pixel art, toolbar preferences, animated previews and diagnostics need work. |
| [ShareX 22.4.0](https://getsharex.com/changelog#v22.4.0) | 20 | Ruler and one-shot delay have command routes. Task layout, compact icons, expanding canvas and HDR options are gaps. |
| [ShareX 22.3.0](https://getsharex.com/changelog#v22.3.0) | 8 | Multiple regions ran on files. Live transparent capture and toolbar placement remain unchecked. |
| [ShareX 22.2.0](https://getsharex.com/changelog#v22.2.0) | 11 | Lossless WebP ran. Separate photo project editing, translations and remembered export choices are gaps. |
| [ShareX 22.1.0](https://getsharex.com/changelog#v22.1.0) | 10 | Editable rectangular clones and local statistics ran. Customizable toolbars remain open. |
| [ShareX 22.0.0](https://getsharex.com/changelog#v22.0.0) | 101 | See the tool tables. Recorder restart, camera overlay, per-codec controls and selectable notification actions need separate work. |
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
| [ShareX 17.0.0](https://getsharex.com/changelog#v17.0.0) | 28 | Stitching ran. Scroll-edge options, pin-all dismissal and action-specific sounds need review. Retired providers are historical. |
| [ShareX 16.1.0](https://getsharex.com/changelog#v16.1.0) | 20 | Status and update-channel choices differ. Google Drive folder selection requires an account. |
| [ShareX 16.0.1](https://getsharex.com/changelog#v16.0.1) | 1 | Maintenance. |
| [ShareX 16.0.0](https://getsharex.com/changelog#v16.0.0) | 143 | QR sizes, framing, file stitching, effects and movie conversion ran. Desktop Duplication is Windows-specific. Encoder tuning remains open. |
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
| [ShareX 10.0.0](https://getsharex.com/changelog#v10.0.0) | 19 | HEVC and GIF files ran. Web-page capture, audio device choice and thumbnail testing remain open. |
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

## Changelog by item

The tables below cover all 2,135 HTML list entries in 121 releases. Numbers follow the [public changelog](https://getsharex.com/changelog) in reading order within each release. Count a parent bullet before its children. A note marks a heading, dependency, retirement or other historical context. A row about a tool covers the named action only. Command names here are shorthand. The tool tables above give examples, fixtures and remaining options. For complete arguments run `shatter describe COMMAND`. An entry containing several clauses has a single primary disposition. The same capability can recur across releases, so these counts are separate.

Ran **313** · Pending **588** · Gap **561** · Access **204** · Windows **80** · Note **389**

<details>
<summary>22.5.0 · 52 entries</summary>

[Original notes](https://getsharex.com/changelog#v22.5.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | OCR group |
| 2 | Pending | Local recognition ran with Apple Vision. No claim for the listed language count. |
| 3 | Gap | Clickable word outlines and preview zoom |
| 4 | Ran | Paragraph grouping, `text FILE --paragraphs` |
| 5 | Ran | Searchable text, `settings set index_text true` and `history search Total` |
| 6 | Note | Retired language and scale preferences |
| 7 | Gap | Layered sprite editor |
| 8 | Note | Editor group |
| 9 | Gap | Reposition and reset toolbar |
| 10 | Gap | Compact layout |
| 11 | Gap | Right-click removal preference |
| 12 | Gap | Automatic window sizing |
| 13 | Pending | Opening zoom on small files |
| 14 | Pending | Start a live grab from the editor |
| 15 | Pending | Automatic callout sizing |
| 16 | Ran | Lens border, `edit ID add magnify` with width |
| 17 | Pending | Fractional type sizes through 1000 |
| 18 | Pending | Live crop coordinates |
| 19 | Pending | Eraser rotation |
| 20 | Pending | Shift-constrained pen segments |
| 21 | Pending | Image aspect while dragging |
| 22 | Pending | Shift Return in labels |
| 23 | Gap | Color history in the editor palette |
| 24 | Gap | Reorder both toolbars |
| 25 | Note | Selection group |
| 26 | Pending | Live startup time |
| 27 | Ran | Ellipse and freehand, `overlay shape` |
| 28 | Gap | Assign confirmation to a mouse button |
| 29 | Pending | Confirm hovered window with Return |
| 30 | Gap | Wheel action choice |
| 31 | Gap | Toolbar scale |
| 32 | Gap | Toolbar follows pointer between screens |
| 33 | Pending | Editor display placement |
| 34 | Gap | Animated previews throughout the library |
| 35 | Gap | Preview location |
| 36 | Gap | Scrollbar thickness |
| 37 | Gap | Display choice for notifications |
| 38 | Note | Photo workspace group |
| 39 | Gap | Promote background to layer |
| 40 | Gap | Drop a layer into trash |
| 41 | Gap | Paste editable type layers |
| 42 | Ran | Animated crop and resize via `video trim FILE --crop X Y W H --width 80` |
| 43 | Pending | Export dialog format coverage |
| 44 | Gap | Open QR links by modifier click |
| 45 | Pending | Video conversion estimates |
| 46 | Gap | Effect result ranking |
| 47 | Pending | Scaling of utility windows |
| 48 | Pending | Keyboard and screen reader navigation |
| 49 | Gap | Display diagnostics report |
| 50 | Note | Clipboard goal withdrawn |
| 51 | Note | Runtime upgrade |
| 52 | Note | Development channel withdrawn |

</details>

<details>
<summary>22.4.0 · 20 entries</summary>

[Original notes](https://getsharex.com/changelog#v22.4.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Gap | List and tile preference |
| 2 | Gap | Preview visibility preference |
| 3 | Gap | Live spacing preview |
| 4 | Gap | Icon pack prompt |
| 5 | Gap | Legacy icons throughout |
| 6 | Ran | Measure color runs via `overlay ruler`. See remaining ruler interactions above. |
| 7 | Note | Editor group |
| 8 | Gap | Drag to resize canvas |
| 9 | Gap | Automatic canvas expansion |
| 10 | Ran | Pen arrowheads via `edit ID add pen --heads end` |
| 11 | Ran | Rounded arrows via `edit ID add arrow --radius` |
| 12 | Gap | Alternate tool shortcuts |
| 13 | Pending | Hover geometry |
| 14 | Note | Recorder group |
| 15 | Gap | HDR conversion toggle |
| 16 | Gap | Pre-recording device bar |
| 17 | Gap | Automatic fallback from AVC to HEVC |
| 18 | Gap | Clipboard goal chooser |
| 19 | Pending | One-off delay on live capture |
| 20 | Gap | Remember deletion prompt choice |

</details>

<details>
<summary>22.3.0 · 8 entries</summary>

[Original notes](https://getsharex.com/changelog#v22.3.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Gap | Legacy icon set |
| 2 | Note | Selection group |
| 3 | Ran | Several areas, `overlay area add` |
| 4 | Gap | Compact layout |
| 5 | Gap | Movable toolbar |
| 6 | Pending | Live transparent capture |
| 7 | Pending | Editor opening display |
| 8 | Pending | Time to first capture |

</details>

<details>
<summary>22.2.0 · 11 entries</summary>

[Original notes](https://getsharex.com/changelog#v22.2.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Product icon redesign |
| 2 | Ran | `image convert FILE --out OUT.webp --lossless` for WebP. Separate compression effort remains open. |
| 3 | Note | Photo workspace group |
| 4 | Gap | Full translation coverage |
| 5 | Gap | Open layered workspace automatically |
| 6 | Gap | Open layered workspace from library |
| 7 | Windows | Explorer extension is Windows-specific |
| 8 | Gap | Custom title bar for photo documents |
| 9 | Ran | WebP via `image convert FILE --out OUT.webp --lossless` |
| 10 | Gap | Saved export preferences |
| 11 | Gap | Clear recent photo documents |

</details>

<details>
<summary>22.1.0 · 10 entries</summary>

[Original notes](https://getsharex.com/changelog#v22.1.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Gap | Layered photo workspace |
| 2 | Pending | Native GIF recording |
| 3 | Gap | Custom selection toolbar |
| 4 | Ran | Clone via `overlay tool clone` |
| 5 | Ran | Local totals via `history stats` |
| 6 | Note | Annotation icon redesign |
| 7 | Gap | Searchable typeface chooser |
| 8 | Pending | Dimming outside the region |
| 9 | Pending | Rectangle gesture details |
| 10 | Pending | Legacy crop gesture |

</details>

<details>
<summary>22.0.0 · 101 entries</summary>

[Original notes](https://getsharex.com/changelog#v22.0.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Recorder group |
| 2 | Pending | Native recording |
| 3 | Pending | System sound during recording |
| 4 | Access | Microphone consent |
| 5 | Access | Camera consent |
| 6 | Gap | Preflight device bar |
| 7 | Pending | Recording delay |
| 8 | Pending | Per-session sound |
| 9 | Access | Microphone choice |
| 10 | Access | Camera choice |
| 11 | Pending | Cursor inclusion |
| 12 | Pending | Mouse highlight while recording |
| 13 | Pending | Maximum recording rate |
| 14 | Gap | Automatic highlight preference |
| 15 | Gap | Restart within recording |
| 16 | Gap | Timer switch |
| 17 | Gap | Button labels switch |
| 18 | Note | Retired recorder dependencies |
| 19 | Gap | HDR screenshot adjustment |
| 20 | Windows | Windows installer signing |
| 21 | Windows | Windows executable warning |
| 22 | Note | Utility redesign |
| 23 | Note | Screen tools group |
| 24 | Ran | `color convert` |
| 25 | Ran | `highlight start --out` preview |
| 26 | Ran | `pin open FILE --hidden` |
| 27 | Ran | `overlay ruler` |
| 28 | Ran | `overlay pick` on file |
| 29 | Note | Image group |
| 30 | Ran | `cutout` |
| 31 | Ran | `icon` |
| 32 | Ran | `beautify` |
| 33 | Ran | `combine` |
| 34 | Ran | `compare` |
| 35 | Ran | `image convert` |
| 36 | Ran | `edit ID apply` |
| 37 | Ran | `effects sheet` |
| 38 | Ran | `resize` |
| 39 | Ran | `split` |
| 40 | Ran | `image thumb` |
| 41 | Gap | Dedicated viewer |
| 42 | Ran | `effects batch` with watermark |
| 43 | Note | Video group |
| 44 | Ran | `video join` to GIF |
| 45 | Ran | `video trim` on GIF |
| 46 | Ran | `video render` |
| 47 | Gap | Standalone player |
| 48 | Ran | `video sheet` |
| 49 | Ran | `video trim` |
| 50 | Note | Data group |
| 51 | Access | AI provider |
| 52 | Ran | `hash FILE --check` |
| 53 | Ran | `index` |
| 54 | Ran | `metadata` |
| 55 | Ran | `text` |
| 56 | Ran | `codes read` |
| 57 | Access | Remote storage accounts |
| 58 | Note | System group |
| 59 | Access | Control another app’s window |
| 60 | Ran | `clipboard view` on a named board |
| 61 | Pending | Window inspection |
| 62 | Pending | Display patterns |
| 63 | Pending | Network activity view |
| 64 | Gap | Categorized tool grid |
| 65 | Gap | Hide individual tools |
| 66 | Pending | Video in image history |
| 67 | Pending | Trim video from history menu |
| 68 | Pending | Trim GIF from history menu |
| 69 | Pending | Drop target for sharing |
| 70 | Gap | Toast actions |
| 71 | Gap | Notification sizing |
| 72 | Pending | Search across settings |
| 73 | Note | Runtime update |
| 74 | Note | Encoder dependency update |
| 75 | Gap | Czech localization |
| 76 | Gap | Swedish localization |
| 77 | Gap | Hindi localization |
| 78 | Gap | Thai localization |
| 79 | Gap | Danish localization |
| 80 | Gap | Full window translation |
| 81 | Pending | Eraser edge blending |
| 82 | Note | About novelty |
| 83 | Note | Editor novelty |
| 84 | Access | S3 multipart transfer |
| 85 | Access | S3 parallel parts |
| 86 | Access | S3 removal rights |
| 87 | Access | img.fish account or service |
| 88 | Access | Immich server |
| 89 | Access | MEGA account |
| 90 | Access | uPaste service change |
| 91 | Note | Vault.ooo adapter removed |
| 92 | Pending | First launch experience |
| 93 | Gap | Always-on-top switch |
| 94 | Gap | Title-bar theme switch |
| 95 | Gap | Viewer zoom pivot |
| 96 | Gap | Reset zoom by middle click |
| 97 | Gap | PNG compression level |
| 98 | Gap | PNG filter selector |
| 99 | Gap | JPEG sampling |
| 100 | Gap | GIF quantizer |
| 101 | Gap | BMP depth |

</details>

<details>
<summary>21.0.0 · 54 entries</summary>

[Original notes](https://getsharex.com/changelog#v21.0.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Ran | `cutout` |
| 2 | Ran | `compare` |
| 3 | Gap | Full localization |
| 4 | Note | Editor group |
| 5 | Gap | Toolbar customization |
| 6 | Pending | Color sampling from the editor |
| 7 | Pending | Editor notifications |
| 8 | Gap | Notification setting in editor |
| 9 | Ran | Cursor stamp via `edit ID apply` |
| 10 | Gap | Blur behind spotlight |
| 11 | Gap | Double-click emoji chooser |
| 12 | Gap | Double-click image chooser |
| 13 | Gap | Hide all editor bars |
| 14 | Ran | Step formats via `edit ID apply` |
| 15 | Ran | Numeric steps via `edit ID apply` |
| 16 | Ran | Uppercase letters via `edit ID apply` |
| 17 | Ran | Lowercase letters via `edit ID apply` |
| 18 | Ran | Uppercase Roman via `edit ID apply` |
| 19 | Ran | Lowercase Roman via `edit ID apply` |
| 20 | Note | Label alignment |
| 21 | Pending | Left alignment in both tools |
| 22 | Pending | Centered alignment in both tools |
| 23 | Pending | Right alignment in both tools |
| 24 | Pending | Bold for both callouts and steps |
| 25 | Pending | Italic callouts |
| 26 | Gap | Switchable tails on steps and callouts |
| 27 | Gap | Save automatically on exit confirmation |
| 28 | Note | Stroke patterns |
| 29 | Ran | Solid stroke via `edit ID apply` |
| 30 | Pending | Dashed stroke on every listed tool |
| 31 | Pending | Dotted stroke on every listed tool |
| 32 | Gap | Named dash-dot style |
| 33 | Gap | Named dash-dot-dot style |
| 34 | Note | Rotation group |
| 35 | Pending | Rotate box |
| 36 | Pending | Rotate ellipse |
| 37 | Pending | Rotate callout |
| 38 | Pending | Rotate marker |
| 39 | Pending | Rotate blur |
| 40 | Pending | Rotate pixelation |
| 41 | Pending | Rotate lens |
| 42 | Pending | Modifier to bypass picking |
| 43 | Pending | Modifier to constrain creation |
| 44 | Gap | Favorite effects menu |
| 45 | Pending | Elliptical spotlight and lens |
| 46 | Pending | Interactive gradient stops |
| 47 | Note | Shadow controls |
| 48 | Gap | Individual shadow color |
| 49 | Gap | Individual shadow blur |
| 50 | Gap | Individual shadow opacity |
| 51 | Gap | Individual shadow X offset |
| 52 | Gap | Individual shadow Y offset |
| 53 | Note | Novelty |
| 54 | Windows | GeForce overlay filtering targets Windows gaming software |

</details>

<details>
<summary>20.2.0 · 27 entries</summary>

[Original notes](https://getsharex.com/changelog#v20.2.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Editor group |
| 2 | Ran | Picture mark via `edit ID apply` |
| 3 | Note | Arrow choices |
| 4 | Ran | Double head via `edit ID add arrow --heads both` |
| 5 | Pending | Basic arrow style |
| 6 | Ran | Plain line via `edit ID apply` |
| 7 | Gap | Arrow preview menu |
| 8 | Ran | Starting number via `edit ID add step` |
| 9 | Pending | Printing shortcut |
| 10 | Pending | Draw from beyond bounds |
| 11 | Note | Editor menu group |
| 12 | Pending | System appearance |
| 13 | Pending | Theme selector |
| 14 | Pending | System accent |
| 15 | Gap | Custom accent |
| 16 | Pending | Persistent window position |
| 17 | Gap | Exit preference |
| 18 | Gap | Fit on open preference |
| 19 | Gap | Quick crop preference |
| 20 | Gap | Auto-close after task |
| 21 | Gap | Editor auto-copy preference |
| 22 | Gap | Insert dialog preference |
| 23 | Note | Editor settings tab removed |
| 24 | Gap | Legacy editor switch |
| 25 | Pending | Middle-drag panning |
| 26 | Gap | Insertion dialog placement |
| 27 | Note | Encoder dependency update |

</details>

<details>
<summary>20.1.0 · 19 entries</summary>

[Original notes](https://getsharex.com/changelog#v20.1.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Editor group |
| 2 | Gap | Choose legacy editor |
| 3 | Pending | High-density display behavior |
| 4 | Pending | Insert line break via shortcut |
| 5 | Pending | Font selection in labels |
| 6 | Note | Arrow style group |
| 7 | Gap | Classic selector |
| 8 | Gap | Modern selector |
| 9 | Pending | Bend control for lines |
| 10 | Gap | Pasted picture placement dialog |
| 11 | Gap | Insert centered |
| 12 | Gap | Append below |
| 13 | Gap | Append to right |
| 14 | Gap | Quick crop mode |
| 15 | Pending | Copy and task shortcuts |
| 16 | Pending | Pen hit testing |
| 17 | Ran | Save new file via `export` |
| 18 | Pending | Open latest from notification |
| 19 | Pending | Recent local file links |

</details>

<details>
<summary>20.0.4 · 1 entries</summary>

[Original notes](https://getsharex.com/changelog#v20.0.4)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Maintenance |

</details>

<details>
<summary>20.0.2 · 83 entries</summary>

[Original notes](https://getsharex.com/changelog#v20.0.2)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Windows | Microsoft Store architecture |
| 2 | Note | Editor rewrite |
| 3 | Note | Annotation group |
| 4 | Pending | Select with V |
| 5 | Ran | Box via `edit ID apply` |
| 6 | Ran | Ellipse via `edit ID apply` |
| 7 | Ran | Line via `edit ID apply` |
| 8 | Ran | Arrow via `edit ID apply` |
| 9 | Ran | Pen via `edit ID apply` |
| 10 | Ran | Label via `edit ID apply` |
| 11 | Ran | Emoji via `edit ID add emoji` with platform glyphs |
| 12 | Ran | Callout via `edit ID apply` |
| 13 | Ran | Step via `edit ID apply` |
| 14 | Ran | Marker via `edit ID apply` |
| 15 | Ran | Erase via `edit ID apply` |
| 16 | Ran | Blur via `edit ID apply` |
| 17 | Ran | Pixelation via `edit ID apply` |
| 18 | Ran | Magnifier via `edit ID apply` |
| 19 | Ran | Spotlight via `edit ID apply` |
| 20 | Pending | Interactive crop |
| 21 | Ran | Remove strip via `edit ID add cut` |
| 22 | Note | Background group |
| 23 | Pending | Margin and padding separately |
| 24 | Pending | Backdrop padding |
| 25 | Gap | Smart padding |
| 26 | Pending | Backdrop corners |
| 27 | Pending | Shadow radius |
| 28 | Pending | Aspect presets |
| 29 | Pending | All backdrop modes |
| 30 | Note | Effect families |
| 31 | Gap | Complete geometry set |
| 32 | Gap | Complete adjustment set |
| 33 | Gap | Complete filter set |
| 34 | Gap | Complete drawing set |
| 35 | Note | File shortcuts |
| 36 | Pending | New document |
| 37 | Pending | Open document |
| 38 | Ran | `save` to folder |
| 39 | Ran | `export` to named path |
| 40 | Pending | Editor exit |
| 41 | Note | Task shortcuts |
| 42 | Pending | Run tasks from editor |
| 43 | Pending | Cancel from editor |
| 44 | Ran | `clipboard write` on named board |
| 45 | Ran | `save` to folder |
| 46 | Ran | `export` with path |
| 47 | Ran | `pin open FILE --hidden` |
| 48 | Ran | `uploader test` on loopback |
| 49 | Note | Editing shortcuts |
| 50 | Ran | `edit ID undo` |
| 51 | Ran | `edit ID redo` |
| 52 | Pending | Remove one mark |
| 53 | Pending | Remove all marks |
| 54 | Gap | Flatten into the original |
| 55 | Pending | Cut mark |
| 56 | Pending | Copy mark |
| 57 | Pending | Paste mark |
| 58 | Pending | Duplicate mark |
| 59 | Pending | Move to front |
| 60 | Pending | Move forward |
| 61 | Pending | Move backward |
| 62 | Ran | `edit ID order` to back |
| 63 | Note | Editor preferences |
| 64 | Gap | Legacy mode |
| 65 | Pending | Follow appearance |
| 66 | Pending | System accent |
| 67 | Pending | Remember location |
| 68 | Gap | Exit dialog preference |
| 69 | Gap | Fit on open preference |
| 70 | Gap | Close on task preference |
| 71 | Gap | Copy on edit preference |
| 72 | Gap | Crosshair preference |
| 73 | Access | PrivateBin server |
| 74 | Note | Historic MEGA retirement |
| 75 | Access | AI model discovery |
| 76 | Gap | Hash result icons |
| 77 | Pending | Curve smoothing |
| 78 | Access | SFTP performance with a server |
| 79 | Windows | Filtering non-activatable Win32 windows |
| 80 | Access | Compatible model endpoint |
| 81 | Note | Custom AI selection replaced |
| 82 | Note | Emoji asset change |
| 83 | Ran | `copy folder` on named board |

</details>

<details>
<summary>19.0.2 · 1 entries</summary>

[Original notes](https://getsharex.com/changelog#v19.0.2)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Maintenance |

</details>

<details>
<summary>19.0.1 · 21 entries</summary>

[Original notes](https://getsharex.com/changelog#v19.0.1)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Pending | Initial sharing default on a fresh install |
| 2 | Access | Opt-in AI analysis |
| 3 | Access | Provider credentials |
| 4 | Note | Provider list |
| 5 | Access | OpenAI access |
| 6 | Access | Gemini access |
| 7 | Access | OpenRouter access |
| 8 | Access | Custom model endpoint |
| 9 | Note | Encoder dependency update |
| 10 | Ran | Spotlight via `overlay tool spotlight` |
| 11 | Pending | Center guide on a region |
| 12 | Pending | Light and transparent gesture performance |
| 13 | Pending | Automatic history paging |
| 14 | Gap | Thumbnail height preference |
| 15 | Pending | Stop timer via global shortcut |
| 16 | Gap | Machine name in exported filename |
| 17 | Gap | Sticker manipulation controls |
| 18 | Gap | Per-machine destination profiles |
| 19 | Ran | Directory-only reports via `index DIR --folders-only` |
| 20 | Gap | Pin zoom increment |
| 21 | Note | Storage dependency |

</details>

<details>
<summary>18.0.1 · 1 entries</summary>

[Original notes](https://getsharex.com/changelog#v18.0.1)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Maintenance |

</details>

<details>
<summary>18.0.0 · 35 entries</summary>

[Original notes](https://getsharex.com/changelog#v18.0.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Runtime change |
| 2 | Note | Installer size |
| 3 | Windows | Windows 7 requirements |
| 4 | Note | History group |
| 5 | Note | Storage implementation |
| 6 | Note | Migration of legacy data |
| 7 | Gap | Bulk folder import |
| 8 | Ran | Favorite via `history tag latest favorite` |
| 9 | Ran | Tag via `history tag` |
| 10 | Gap | Edit metadata freely |
| 11 | Gap | Rename underlying file |
| 12 | Ran | `history remove` to trash |
| 13 | Pending | Delete file and record as a pair |
| 14 | Note | Details button removed. Shatter still exposes `history show ID`. |
| 15 | Pending | Dedicated image-only history |
| 16 | Ran | Totals via `history stats` |
| 17 | Note | Menu artwork |
| 18 | Pending | Dark appearance |
| 19 | Pending | Quick QR workflow |
| 20 | Pending | QR sound |
| 21 | Pending | QR shortcut |
| 22 | Pending | Video thumbnails |
| 23 | Pending | Play overlay |
| 24 | Windows | Windows associations for the two custom extensions |
| 25 | Gap | Scrolling method selector |
| 26 | Gap | Separate copy sound |
| 27 | Pending | Metadata drop target |
| 28 | Gap | Hide desktop icons |
| 29 | Pending | Restore off-screen window |
| 30 | Note | Destination page move |
| 31 | Note | About layout |
| 32 | Note | About links |
| 33 | Gap | Delete from notification |
| 34 | Note | Retired Twitter integration |
| 35 | Note | Retired Jira integration |

</details>

<details>
<summary>17.1.0 · 20 entries</summary>

[Original notes](https://getsharex.com/changelog#v17.1.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Ran | Inspect via `metadata` and re-encode via `image convert`. Lossless stripping is open. |
| 2 | Pending | Metadata shortcut |
| 3 | Pending | Dark scrollbars |
| 4 | Note | Encoder dependency |
| 5 | Ran | HEVC via `video sample --codec hevc` |
| 6 | Note | Workflow artwork |
| 7 | Note | Command group |
| 8 | Ran | Pin path via `pin open FILE --hidden` |
| 9 | Ran | File pin via `pin open FILE --hidden` |
| 10 | Ran | Conversion via `video render` |
| 11 | Ran | OCR via `text` |
| 12 | Ran | QR via `codes read` |
| 13 | Ran | Checksum via `hash` |
| 14 | Ran | Upload via local `uploader test` |
| 15 | Ran | Properties via `metadata` |
| 16 | Ran | Metadata-free re-encode via `image convert` |
| 17 | Gap | Separate checksum sound |
| 18 | Note | DNS utility retired |
| 19 | Pending | Arrow keys on focused pin |
| 20 | Note | Retired appearance toggle |

</details>

<details>
<summary>17.0.0 · 28 entries</summary>

[Original notes](https://getsharex.com/changelog#v17.0.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Scrolling group |
| 2 | Gap | Ignore last 50 pixels |
| 3 | Gap | Detect persistent footer |
| 4 | Pending | Copy after live scroll |
| 5 | Note | Action sound group |
| 6 | Gap | Recorder sounds |
| 7 | Gap | Scroll sound |
| 8 | Gap | Pin sound |
| 9 | Gap | Picker sound |
| 10 | Gap | Window styling sound |
| 11 | Gap | Browser action sound |
| 12 | Gap | OCR sound |
| 13 | Gap | Shortcut toggle sound |
| 14 | Gap | Play on completion preference |
| 15 | Gap | Custom completion file |
| 16 | Note | Silent OCR toast removed |
| 17 | Note | Notification master switch removed |
| 18 | Gap | Arabic localization |
| 19 | Windows | Registry controls |
| 20 | Pending | History on task failure |
| 21 | Access | Restore third-party frame |
| 22 | Access | Change active window frame |
| 23 | Access | Change third-party window stacking |
| 24 | Gap | Close all pins shortcut |
| 25 | Note | Logo retirement |
| 26 | Note | Photos retirement |
| 27 | Note | Shortener retirement |
| 28 | Note | Old uploader syntax retired |

</details>

<details>
<summary>16.1.0 · 20 entries</summary>

[Original notes](https://getsharex.com/changelog#v16.1.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Release channel group |
| 2 | Gap | Release selector |
| 3 | Gap | Prerelease selector |
| 4 | Gap | Development selector |
| 5 | Gap | Region shade preference |
| 6 | Note | Scroll group |
| 7 | Pending | Progress indicator |
| 8 | Pending | Automatic stop |
| 9 | Pending | Stitching throughput |
| 10 | Pending | Wheel isolation |
| 11 | Gap | Scrolling help shortcut |
| 12 | Note | Encoder dependency |
| 13 | Pending | Escape release action |
| 14 | Gap | Quick action icon detection |
| 15 | Pending | Cut backdrop |
| 16 | Windows | Browser host registration in Windows |
| 17 | Gap | Installer progress wording |
| 18 | Gap | Extension setup choice |
| 19 | Access | Drive permissions |
| 20 | Access | Drive folder selection |

</details>

<details>
<summary>16.0.1 · 1 entries</summary>

[Original notes](https://getsharex.com/changelog#v16.0.1)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Maintenance |

</details>

<details>
<summary>16.0.0 · 143 entries</summary>

[Original notes](https://getsharex.com/changelog#v16.0.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Recording group |
| 2 | Note | Encoder dependency |
| 3 | Windows | Desktop Duplication API |
| 4 | Windows | Windows GPU duplication route |
| 5 | Pending | Pause through menu |
| 6 | Pending | Recorder control layout |
| 7 | Windows | NVIDIA preset on unsupported Mac hardware |
| 8 | Windows | NVIDIA tuning on unsupported Mac hardware |
| 9 | Windows | AMF usage on Windows |
| 10 | Windows | AMF bitrate on Windows |
| 11 | Gap | GIF palette and dither selectors |
| 12 | Gap | Reset recording choices |
| 13 | Pending | Actual frame-rate ceiling |
| 14 | Note | Scrolling rewrite |
| 15 | Pending | Live scroll interface |
| 16 | Pending | Overlap detection quality |
| 17 | Note | Obsolete scroll choices |
| 18 | Pending | Stitch throughput |
| 19 | Pending | Stitch between snapshots |
| 20 | Gap | Pan scroll preview |
| 21 | Note | Scrolling options |
| 22 | Gap | Start delay |
| 23 | Gap | Return to top |
| 24 | Gap | Inter-scroll delay |
| 25 | Gap | Scroll distance |
| 26 | Gap | Automatic scroll destination |
| 27 | Pending | Active region indicator |
| 28 | Pending | Toggle scroll hotkey |
| 29 | Note | Editor group |
| 30 | Ran | `edit ID undo` and `edit ID redo` |
| 31 | Pending | Unsaved edit detection |
| 32 | Access | Load remote picture |
| 33 | Pending | Copy shortcut |
| 34 | Note | Framing group |
| 35 | Pending | Frame action in context menu |
| 36 | Pending | Frame after capture |
| 37 | Pending | Frame shortcut |
| 38 | Note | Framing options |
| 39 | Pending | Margin value |
| 40 | Pending | Padding value |
| 41 | Gap | Smart padding |
| 42 | Pending | Corner radius |
| 43 | Pending | Shadow radius |
| 44 | Pending | Shadow opacity |
| 45 | Gap | Shadow distance |
| 46 | Gap | Shadow direction |
| 47 | Gap | Shadow color |
| 48 | Note | Background modes |
| 49 | Pending | Gradient backdrop |
| 50 | Ran | Solid via `effects sheet` |
| 51 | Ran | Image via `effects sheet` |
| 52 | Access | Desktop picture access |
| 53 | Pending | Transparent backdrop |
| 54 | Note | Pin group |
| 55 | Note | Pin toolbar |
| 56 | Pending | Copy from pin |
| 57 | Ran | Scale via `pin set ID --zoom` |
| 58 | Pending | Pin options popover |
| 59 | Ran | Close via `pin close` |
| 60 | Gap | Auto-hide toolbar rule |
| 61 | Note | Pin settings |
| 62 | Ran | Position via `pin set ID --x --y` |
| 63 | Gap | Pin offset preference |
| 64 | Pending | Pin stacking |
| 65 | Pending | Zoom origin |
| 66 | Gap | Pin shadow switch |
| 67 | Gap | Border switch |
| 68 | Gap | Pin border thickness |
| 69 | Gap | Pin outline color |
| 70 | Gap | Minimized pin size |
| 71 | Pending | Pin menus and popovers |
| 72 | Windows | Windows corner policy |
| 73 | Note | Pin worker implementation |
| 74 | Note | Conversion group |
| 75 | Gap | AV1 encoder |
| 76 | Windows | NVIDIA encoders unavailable on Apple silicon |
| 77 | Windows | Intel Quick Sync unavailable on Apple silicon |
| 78 | Windows | AMF encoders unavailable on Apple silicon |
| 79 | Gap | Target video bitrate |
| 80 | Gap | Custom encoder argument box |
| 81 | Gap | Output extension override |
| 82 | Pending | Silent input handling across animation formats |
| 83 | Note | QR group |
| 84 | Note | QR form layout |
| 85 | Ran | `codes make TEXT --size 257` |
| 86 | Pending | Combined QR actions |
| 87 | Note | Inspection group |
| 88 | Note | Inspector layout |
| 89 | Pending | Window listing |
| 90 | Access | Set another window’s stacking |
| 91 | Access | Set another window’s opacity |
| 92 | Note | Checksum rename |
| 93 | Note | Checksum interface change |
| 94 | Note | OCR group |
| 95 | Gap | OCR scaling preference |
| 96 | Pending | Korean spacing |
| 97 | Gap | Close OCR after service link |
| 98 | Gap | Stored target window shortcut |
| 99 | Note | Shortcut artwork |
| 100 | Gap | Search autocomplete |
| 101 | Note | Browser extension group |
| 102 | Access | Browser link shortening |
| 103 | Note | Extension wording |
| 104 | Gap | Browser image upload |
| 105 | Gap | Browser video upload |
| 106 | Gap | Browser audio upload |
| 107 | Gap | Browser text upload |
| 108 | Gap | Data URLs in extension |
| 109 | Gap | Extension after-capture actions |
| 110 | Gap | Gradient preset library |
| 111 | Gap | Gradient grid |
| 112 | Note | Effect group |
| 113 | Gap | Random effect selection |
| 114 | Gap | Effect summaries |
| 115 | Ran | Image backdrop via `effects sheet` |
| 116 | Gap | Pixelation border |
| 117 | Gap | Crop padding |
| 118 | Gap | Automatic shadow expansion |
| 119 | Gap | Particle edge controls |
| 120 | Pending | Radius values for Gaussian blur |
| 121 | Gap | Hebrew localization |
| 122 | Access | Azure cache metadata |
| 123 | Access | OneDrive links |
| 124 | Access | Dropbox link style |
| 125 | Note | Retired Gfycat |
| 126 | Note | Retired Teknik |
| 127 | Gap | Retry prompt for clipboard uploads |
| 128 | Pending | Exit safeguard while recording |
| 129 | Note | Profile editor width |
| 130 | Pending | Output prompt mapping |
| 131 | Note | Input prompt rename |
| 132 | Note | Tray animation |
| 133 | Pending | Escape in all windows |
| 134 | Access | Google Lens service |
| 135 | Note | Social name change |
| 136 | Note | Update preference move |
| 137 | Pending | Failed shortcut retry |
| 138 | Pending | Hex channels |
| 139 | Note | Configuration serialization |
| 140 | Pending | Live progress in the main window |
| 141 | Windows | Windows installer destination |
| 142 | Windows | Windows named pipes |
| 143 | Windows | Windows Snipping Tool shortcut |

</details>

<details>
<summary>15.0.0 · 57 entries</summary>

[Original notes](https://getsharex.com/changelog#v15.0.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Theme rename |
| 2 | Pending | Default theme migration |
| 3 | Note | Public site appearance |
| 4 | Note | Pin group |
| 5 | Note | Pin launch methods |
| 6 | Pending | Tools menu pin |
| 7 | Pending | Context pin |
| 8 | Pending | History pin |
| 9 | Pending | After-capture pin |
| 10 | Pending | Toast pin |
| 11 | Pending | Pin shortcut creation |
| 12 | Note | Pin shortcut group |
| 13 | Pending | General pin shortcut |
| 14 | Pending | Live region pin |
| 15 | Pending | Clipboard pin |
| 16 | Ran | File pin via `pin open FILE --hidden` |
| 17 | Note | Pin keyboard group |
| 18 | Pending | Drag pin |
| 19 | Pending | Secondary click or Escape |
| 20 | Gap | Middle-click reset |
| 21 | Gap | Double-click minimize |
| 22 | Pending | Wheel scale |
| 23 | Pending | Wheel opacity |
| 24 | Pending | Copy shortcut on pin |
| 25 | Note | Shortcut appearance |
| 26 | Pending | Change task binding |
| 27 | Pending | Task overrides |
| 28 | Pending | Combine selected pictures |
| 29 | Note | Recording appearance |
| 30 | Pending | Pause recording |
| 31 | Pending | Pause shortcut |
| 32 | Gap | Move paused region |
| 33 | Note | Encoder bundling |
| 34 | Note | Encoder downloader retirement |
| 35 | Ran | Freehand arrow via `edit ID add pen` |
| 36 | Ran | Strip via `edit ID add cut` |
| 37 | Note | Cut edges |
| 38 | Ran | Straight via `edit ID add cut --edge straight` |
| 39 | Gap | Sawtooth edge |
| 40 | Pending | Torn strip |
| 41 | Pending | Wave strip |
| 42 | Pending | Cut shortcut |
| 43 | Pending | Modifier selection |
| 44 | Pending | Maximum text size |
| 45 | Ran | Wave via `effects sheet` |
| 46 | Gap | Automatic protocol prefix |
| 47 | Gap | Response filename on reupload |
| 48 | Windows | Registry logging switch |
| 49 | Windows | Administrative registry policy |
| 50 | Note | Build pipeline |
| 51 | Gap | Development update prompt |
| 52 | Gap | Skip update prompt |
| 53 | Pending | Escape from OCR |
| 54 | Pending | Drag second hash input |
| 55 | Ran | Wrap via `combine A B --wrap` |
| 56 | Pending | Destination name in progress |
| 57 | Access | Cloud account sign-in |

</details>

<details>
<summary>14.1.0 · 20 entries</summary>

[Original notes](https://getsharex.com/changelog#v14.1.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Gap | Polish localization |
| 2 | Note | OCR group |
| 3 | Note | OCR layout |
| 4 | Gap | Language installation help |
| 5 | Pending | Language sorting |
| 6 | Pending | CJK word spacing |
| 7 | Pending | RTL word order |
| 8 | Ran | `text FILE --single-line` |
| 9 | Pending | Automatic text selection |
| 10 | Note | OCR services |
| 11 | Access | Google Images service |
| 12 | Access | DuckDuckGo service |
| 13 | Access | DeepL service |
| 14 | Pending | Copy all OCR |
| 15 | Ran | Input text via `uploader test form34` |
| 16 | Pending | Nested JSON path argument |
| 17 | Pending | Nested XML argument |
| 18 | Pending | Nested regex group |
| 19 | Gap | Suppress toast during task switching |
| 20 | Gap | Portable development updates |

</details>

<details>
<summary>14.0.1 · 1 entries</summary>

[Original notes](https://getsharex.com/changelog#v14.0.1)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Maintenance |

</details>

<details>
<summary>14.0.0 · 57 entries</summary>

[Original notes](https://getsharex.com/changelog#v14.0.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Social link |
| 2 | Pending | Large cursor capture |
| 3 | Gap | Romanian localization |
| 4 | Note | Zoom group |
| 5 | Pending | Wheel pivot |
| 6 | Pending | Zoom in |
| 7 | Pending | Zoom out |
| 8 | Pending | Reset zoom |
| 9 | Pending | Fit to window |
| 10 | Gap | Fit preference |
| 11 | Gap | Canvas color preference |
| 12 | Gap | Restrict cursor to one display |
| 13 | Gap | Selection FPS ceiling |
| 14 | Ran | Zero numbering via `edit ID add step --n 0` |
| 15 | Note | OCR group |
| 16 | Windows | Windows OCR runtime |
| 17 | Windows | Windows language pack warning |
| 18 | Note | OCR menu move |
| 19 | Gap | Scale before recognition |
| 20 | Gap | Custom service shortcuts |
| 21 | Pending | Repeat region OCR |
| 22 | Note | Preview group |
| 23 | Gap | Navigate adjacent files |
| 24 | Gap | Viewer information overlay |
| 25 | Gap | Dedicated image viewer |
| 26 | Gap | Standalone viewer command |
| 27 | Gap | Viewer shortcut |
| 28 | Note | History group |
| 29 | Pending | Virtualized history list |
| 30 | Pending | Live search |
| 31 | Pending | Filters while typing |
| 32 | Pending | Select first hit automatically |
| 33 | Note | History cap removed in this release. Shatter still accepts `history list --limit`. |
| 34 | Note | History layout |
| 35 | Note | Notifications group |
| 36 | Pending | Hide inactive notifications |
| 37 | Gap | Last notification preference |
| 38 | Note | Encoder banner |
| 39 | Gap | Fractional notification duration |
| 40 | Windows | Controlled folder access message |
| 41 | Note | PortableApps distribution ended |
| 42 | Gap | Themed update prompt |
| 43 | Gap | Disable update prompt |
| 44 | Gap | AVC target bitrate |
| 45 | Pending | Refresh recording devices |
| 46 | Note | Uploader group |
| 47 | Note | Profile syntax rewrite |
| 48 | Note | Retired regex list |
| 49 | Note | Retired parsing pane |
| 50 | Gap | Automatic syntax migration |
| 51 | Gap | Syntax tester in profile editor |
| 52 | Ran | Text via `uploader test form34` |
| 53 | Note | Service rename |
| 54 | Access | Pin third-party window |
| 55 | Gap | Custom effect names |
| 56 | Note | Retired anonymous Streamable |
| 57 | Note | Retired VideoBin |

</details>

<details>
<summary>13.7.0 · 36 entries</summary>

[Original notes](https://getsharex.com/changelog#v13.7.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Settings reorganization |
| 2 | Note | Thumbnail actions |
| 3 | Gap | Default action preference |
| 4 | Gap | Select then open preference |
| 5 | Gap | Preview action preference |
| 6 | Gap | Open file preference |
| 7 | Gap | Open directory preference |
| 8 | Gap | Open link preference |
| 9 | Gap | Edit preference |
| 10 | Pending | Window data during recording |
| 11 | Gap | Subfolder pattern |
| 12 | Gap | Automatic copy in editor |
| 13 | Windows | Registry controls |
| 14 | Windows | Registry update switch |
| 15 | Windows | Registry upload switch |
| 16 | Windows | Registry data path |
| 17 | Access | External frame control |
| 18 | Pending | Drag movie into conversion |
| 19 | Gap | Click maps to last region |
| 20 | Pending | Stop recording shortcut |
| 21 | Pending | Menu shortcut |
| 22 | Gap | Remember picker mode |
| 23 | Pending | Move and resize keys |
| 24 | Note | External links |
| 25 | Pending | Printer override |
| 26 | Ran | `history stats` |
| 27 | Ran | `history stats` by app |
| 28 | Note | History artwork |
| 29 | Ran | Replacement via `effects sheet` |
| 30 | Note | Retry menu move |
| 31 | Gap | External site selector |
| 32 | Access | ownCloud links |
| 33 | Note | Distribution artifacts |
| 34 | Pending | Shortcut descriptions |
| 35 | Access | YouTube metadata |
| 36 | Gap | Browser text upload |

</details>

<details>
<summary>13.6.1 · 1 entries</summary>

[Original notes](https://getsharex.com/changelog#v13.6.1)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Translation maintenance |

</details>

<details>
<summary>13.6.0 · 45 entries</summary>

[Original notes](https://getsharex.com/changelog#v13.6.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Windows | .NET Framework installer |
| 2 | Windows | Inno Setup appearance |
| 3 | Windows | Windows prerequisite installer |
| 4 | Ran | Glow via `effects sheet` |
| 5 | Note | Sidebar links |
| 6 | Note | Twitter link |
| 7 | Note | Discord link |
| 8 | Gap | Application menu font |
| 9 | Access | Bing visual search |
| 10 | Pending | Combine shortcut in main window |
| 11 | Pending | Multi-selection workflow |
| 12 | Pending | Live application and title capture |
| 13 | Ran | Match app and title via `history search` |
| 14 | Pending | Automatic JPEG size adjustment |
| 15 | Note | Tools grouping |
| 16 | Note | Tweet entry moved |
| 17 | Gap | Remember initial upload choice |
| 18 | Ran | Custom error via `uploader test error34` |
| 19 | Pending | Multiline profile arguments |
| 20 | Pending | Empty multipart fields |
| 21 | Pending | Separate result copy buttons |
| 22 | Ran | Wildcard name, title and app via `history search` |
| 23 | Ran | Filtered history via `history search` |
| 24 | Pending | Advanced search panel |
| 25 | Pending | History preview fit |
| 26 | Gap | Copy statistics control |
| 27 | Pending | Detailed history toggle |
| 28 | Note | History shortcuts |
| 29 | Pending | Open link or file |
| 30 | Pending | Open file |
| 31 | Pending | Open folder |
| 32 | Ran | Link via `share link ID copy` |
| 33 | Ran | File via `clipboard write` |
| 34 | Ran | Image via `clipboard write` |
| 35 | Ran | Path via `copy path` |
| 36 | Ran | File via local `uploader test` |
| 37 | Ran | Edit via `edit ID apply` |
| 38 | Note | History preferences |
| 39 | Ran | `history list --limit` |
| 40 | Gap | Retain search terms |
| 41 | Pending | Retain history position |
| 42 | Gap | Development shortcut |
| 43 | Gap | Development title indicator |
| 44 | Note | Retired ge.tt |
| 45 | Pending | Delete after capture |

</details>

<details>
<summary>13.5.0 · 20 entries</summary>

[Original notes](https://getsharex.com/changelog#v13.5.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Notification menu move |
| 2 | Pending | Drag from toast |
| 3 | Pending | Notification copy commands |
| 4 | Note | Shortcut UI |
| 5 | Gap | Old backup cleanup |
| 6 | Note | Test tab removed. Shatter uses `uploader test`. |
| 7 | Note | Response tab removed |
| 8 | Pending | Inspect shortcut |
| 9 | Gap | Automatic combine fill |
| 10 | Pending | Rotate and flip nested effect image |
| 11 | Gap | Patterned border effect |
| 12 | Access | Shortener endpoint |
| 13 | Pending | External action syntax |
| 14 | Note | Action examples |
| 15 | Windows | Alternative Windows clipboard API |
| 16 | Ran | Roman via `edit ID add step` |
| 17 | Ran | Lowercase letters and Roman via step styles |
| 18 | Access | Vault.ooo service |
| 19 | Pending | Enable shortcuts from tray |
| 20 | Windows | Windows uninstaller |

</details>

<details>
<summary>13.4.0 · 9 entries</summary>

[Original notes](https://getsharex.com/changelog#v13.4.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Gap | Thumbnail size menu |
| 2 | Gap | Nord presets |
| 3 | Gap | Dracula preset |
| 4 | Note | Settings visuals |
| 5 | Pending | Per-shape line patterns |
| 6 | Gap | Tile image effect |
| 7 | Gap | SXIE drop target |
| 8 | Ran | CMYK estimate via `color convert` |
| 9 | Note | Historical Gfycat title |

</details>

<details>
<summary>13.3.0 · 31 entries</summary>

[Original notes](https://getsharex.com/changelog#v13.3.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Pending | Preset choice after capture |
| 2 | Gap | Selection icon size |
| 3 | Gap | Toolbar lock |
| 4 | Pending | Duplicate annotation |
| 5 | Pending | Toolbar tips |
| 6 | Gap | Swap Return and Shift Return |
| 7 | Ran | Head direction via `edit ID add pen --heads` |
| 8 | Gap | Bayer scale |
| 9 | Pending | Encoding progress |
| 10 | Pending | Watch move handling |
| 11 | Gap | Regex rewrite of result URL |
| 12 | Ran | Compare two files via `hash FILE --compare OTHER` |
| 13 | Ran | `clipboard view` on named board |
| 14 | Note | Effects reference |
| 15 | Gap | SXIE enable prompt |
| 16 | Note | Import and export buttons removed |
| 17 | Ran | Depth via `effects sheet` |
| 18 | Gap | Absolute off-canvas effect placement |
| 19 | Pending | Canvas margins |
| 20 | Gap | Menu font |
| 21 | Note | Shortcut tip artwork |
| 22 | Ran | Service failure via `uploader test error34` |
| 23 | Gap | Japanese localization |
| 24 | Note | Removed selection shortcut |
| 25 | Gap | Normalized RGB template |
| 26 | Gap | Alternate click color |
| 27 | Gap | Picker annotation template |
| 28 | Ran | `history list --limit` |
| 29 | Gap | Custom notification content |
| 30 | Gap | First minimize notification |
| 31 | Gap | Development mode preference |

</details>

<details>
<summary>13.2.1 · 2 entries</summary>

[Original notes](https://getsharex.com/changelog#v13.2.1)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Maintenance |
| 2 | Note | Encoder source change |

</details>

<details>
<summary>13.2.0 · 68 entries</summary>

[Original notes](https://getsharex.com/changelog#v13.2.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Windows | .NET Framework on Windows |
| 2 | Ran | Erase via `edit ID apply` |
| 3 | Ran | Alignment via `combine A B --align` |
| 4 | Windows | Alternate Windows clipboard writer |
| 5 | Windows | Windows bitmap flavor |
| 6 | Pending | PNG clipboard representation |
| 7 | Windows | Premultiplied DIB representation |
| 8 | Windows | Windows HTML clipboard format |
| 9 | Pending | Transparent recording selection |
| 10 | Note | Icon contrast |
| 11 | Gap | Region theme colors |
| 12 | Pending | Move and resize gestures |
| 13 | Pending | Splitter shortcuts |
| 14 | Pending | Output folder override per key |
| 15 | Note | Hotkey artwork |
| 16 | Gap | Disable checks via theme |
| 17 | Gap | Selection animation switch |
| 18 | Access | Seafile links |
| 19 | Access | S3 storage class |
| 20 | Access | Drive shared drives |
| 21 | Gap | Portuguese localization |
| 22 | Access | Box sharing |
| 23 | Pending | Immediate appearance change |
| 24 | Note | Theme toggle retired |
| 25 | Note | Settings storage change |
| 26 | Windows | Windows filesystem cache policy |
| 27 | Note | Current settings file |
| 28 | Note | Temporary copy |
| 29 | Note | Previous copy |
| 30 | Note | Weekly backup |
| 31 | Windows | Windows password protection |
| 32 | Note | Backup instructions |
| 33 | Gap | Gradient editor |
| 34 | Gap | Gradient library |
| 35 | Gap | Generate evenly spaced gradient stops |
| 36 | Gap | Stop ordering controls |
| 37 | Gap | Reverse stops |
| 38 | Gap | Color icons by stop |
| 39 | Note | Effects group |
| 40 | Note | Effects layout |
| 41 | Windows | Shell association for SXIE |
| 42 | Gap | SXIE launch argument |
| 43 | Gap | Package assets as SXIE |
| 44 | Note | Example link |
| 45 | Gap | Managed external effect asset folder |
| 46 | Gap | Effect folder variable |
| 47 | Gap | Preview resampling selector |
| 48 | Gap | Layer blending selector |
| 49 | Pending | Image opacity within nested effect |
| 50 | Pending | Effect image dimensions and ratio |
| 51 | Gap | Text rasterization mode |
| 52 | Ran | Text via `effects sheet` |
| 53 | Ran | RGB separation via `effects sheet` |
| 54 | Ran | Force aspect via `effects sheet` |
| 55 | Gap | Palette size |
| 56 | Gap | Outline padding controls |
| 57 | Note | Effect compatibility change |
| 58 | Gap | Perimeter. Area ran via `ruler`. |
| 59 | Pending | Effects from task menu |
| 60 | Ran | Apply effects via `effects apply` |
| 61 | Pending | Progress on thumbnails |
| 62 | Gap | Paste color into picker |
| 63 | Gap | Clipboard color detection |
| 64 | Access | Kutt domain |
| 65 | Access | YouTube extension handling |
| 66 | Pending | Default tray action |
| 67 | Gap | Path display preference |
| 68 | Pending | Alpha-aware editor crop |

</details>

<details>
<summary>13.1.0 · 39 entries</summary>

[Original notes](https://getsharex.com/changelog#v13.1.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Gap | Theme editor |
| 2 | Gap | Application-wide custom theme |
| 3 | Gap | Window-only theme |
| 4 | Pending | Thumbnail multi-selection |
| 5 | Pending | Thumbnail shortcut support |
| 6 | Gap | Thumbnail title position |
| 7 | Pending | Action submenu |
| 8 | Gap | Leader on step |
| 9 | Ran | Week via `name preview` |
| 10 | Ran | Random emoji via `name preview` |
| 11 | Gap | Preserve emoji in URL preference |
| 12 | Gap | Persian localization |
| 13 | Ran | Particles via `effects sheet` |
| 14 | Note | Random watermark placement removed |
| 15 | Gap | Gradient border |
| 16 | Pending | Effects preview resizing |
| 17 | Note | Social icons |
| 18 | Ran | Video conversion via `video render` |
| 19 | Ran | AVC via `video sample` |
| 20 | Ran | HEVC via `video sample --codec hevc` |
| 21 | Gap | VP8 output |
| 22 | Gap | VP9 output |
| 23 | Gap | Xvid output |
| 24 | Ran | `video gif` |
| 25 | Ran | `video webp` |
| 26 | Ran | `video apng` |
| 27 | Ran | `split` |
| 28 | Gap | Nearest named color |
| 29 | Gap | Special folder action variables |
| 30 | Gap | Opus encoder |
| 31 | Gap | VP9 recording |
| 32 | Pending | Select history in backup |
| 33 | Note | History format change |
| 34 | Pending | Recording encoding progress |
| 35 | Gap | Copy many links from history |
| 36 | Pending | Picker dialog within screen sampling |
| 37 | Gap | Click-through QR links |
| 38 | Pending | File conflict keyboard handling |
| 39 | Note | Retired Google Plus |

</details>

<details>
<summary>13.0.1 · 2 entries</summary>

[Original notes](https://getsharex.com/changelog#v13.0.1)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Maintenance |
| 2 | Note | TinyPic retirement |

</details>

<details>
<summary>13.0.0 · 36 entries</summary>

[Original notes](https://getsharex.com/changelog#v13.0.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Pending | Library thumbnail mode |
| 2 | Gap | List toggle from context menu |
| 3 | Gap | Dedicated viewer on click |
| 4 | Pending | Non-image icons |
| 5 | Pending | Open source by title |
| 6 | Gap | Hide thumbnail title |
| 7 | Gap | Thumbnail progress glow |
| 8 | Pending | Drag thumbnails |
| 9 | Pending | Default dark appearance |
| 10 | Pending | Appearance toggle |
| 11 | Pending | Main-only dark theme |
| 12 | Windows | Windows title bar |
| 13 | Note | Icon preference move |
| 14 | Gap | Size in full-screen viewer |
| 15 | Pending | Selection and movement by shortcut |
| 16 | Gap | Automatic return to drawing |
| 17 | Ran | Lens via `edit ID apply` |
| 18 | Access | Shortener service |
| 19 | Access | Imgur video service |
| 20 | Note | Historical Gfycat audio |
| 21 | Gap | FTP URL template |
| 22 | Pending | Raw response details |
| 23 | Gap | Update prompt in About |
| 24 | Gap | Clipboard reset on failed early link |
| 25 | Note | Historical Teknik expiry |
| 26 | Windows | Intel Quick Sync route on unsupported hardware |
| 27 | Gap | Fullscreen toast suppression |
| 28 | Gap | Fullscreen shortcut suppression |
| 29 | Pending | Save warning for settings |
| 30 | Access | Public ACL on Cloud Storage |
| 31 | Ran | Name glob via `history search` |
| 32 | Ran | Unambiguous random via `name preview` |
| 33 | Ran | Statistics via `history stats` |
| 34 | Gap | Refresh effects button |
| 35 | Gap | Slice effect |
| 36 | Gap | Random watermark |

</details>

<details>
<summary>12.4.1 · 1 entries</summary>

[Original notes](https://getsharex.com/changelog#v12.4.1)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Maintenance |

</details>

<details>
<summary>12.4.0 · 62 entries</summary>

[Original notes](https://getsharex.com/changelog#v12.4.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Pending | Delay shortcut |
| 2 | Gap | White tray icon choice |
| 3 | Note | Uploader group |
| 4 | Note | Profile editor relocation |
| 5 | Gap | Request and response editor tabs |
| 6 | Ran | Query fields via `uploader test query34` |
| 7 | Pending | Existing query parsing |
| 8 | Note | Request bodies |
| 9 | Ran | GET via `uploader test query34` |
| 10 | Ran | Multipart via `uploader test localform` |
| 11 | Ran | Form via `uploader test form34` |
| 12 | Ran | JSON via `uploader test json34` |
| 13 | Ran | XML via `uploader test xml34` |
| 14 | Ran | Binary via `uploader test localdemo` |
| 15 | Gap | Legacy body migration |
| 16 | Pending | Header override rules |
| 17 | Gap | JSON and XML format controls |
| 18 | Gap | Syntax highlighting |
| 19 | Gap | Result expression menu |
| 20 | Ran | Filename via `uploader test localform` |
| 21 | Ran | Version via `uploader show json34` |
| 22 | Gap | Profile batch editing |
| 23 | Gap | Response formatting |
| 24 | Note | Response type removed |
| 25 | Ran | Redirect via `uploader test query34` |
| 26 | Gap | Migrate redirect rule |
| 27 | Ran | Header via `uploader test localdemo` |
| 28 | Gap | Migrate location rule |
| 29 | Gap | Drop profiles |
| 30 | Gap | Editable parameter grid |
| 31 | Pending | Watermark auto-name |
| 32 | Note | OCR tasks |
| 33 | Ran | Silent reading via `text` |
| 34 | Pending | Keep result view open |
| 35 | Pending | Automatic text copy |
| 36 | Note | Historical first-use prompt |
| 37 | Windows | Windows long-path flag |
| 38 | Gap | Filter missing history files |
| 39 | Access | S3 signed requests |
| 40 | Pending | Remove action input on completion |
| 41 | Gap | Retain last save directory |
| 42 | Access | Google Photos service |
| 43 | Ran | Blur via `effects sheet` |
| 44 | Note | Historical Teknik service |
| 45 | Gap | FTP directory option |
| 46 | Pending | Proportional resize gesture |
| 47 | Gap | Copy dimensions action |
| 48 | Ran | Multi-code output via `codes read` |
| 49 | Note | Internet Explorer capture retired |
| 50 | Gap | Custom notification mouse actions |
| 51 | Gap | Optional removal of color profile |
| 52 | Note | About novelty |
| 53 | Pending | Close selection toolbar |
| 54 | Ran | JPEG quality via `resize FILE --quality` |
| 55 | Gap | Standard swatches |
| 56 | Gap | Double-click color acceptance |
| 57 | Pending | Portable path precedence |
| 58 | Pending | Change initial counter |
| 59 | Gap | Copy predicted URL |
| 60 | Access | Cloud Storage prediction |
| 61 | Pending | Error diagnostics |
| 62 | Note | Retired FTP browser |

</details>

<details>
<summary>12.3.1 · 1 entries</summary>

[Original notes](https://getsharex.com/changelog#v12.3.1)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Maintenance |

</details>

<details>
<summary>12.3.0 · 44 entries</summary>

[Original notes](https://getsharex.com/changelog#v12.3.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Gap | Two-pass recording |
| 2 | Pending | Live WebP recording |
| 3 | Pending | Live APNG recording |
| 4 | Windows | AMF hardware route |
| 5 | Note | Redundant recording argument retired |
| 6 | Access | Kutt service |
| 7 | Access | B2 service |
| 8 | Gap | Mexican Spanish localization |
| 9 | Pending | Save task buttons |
| 10 | Gap | Filter by result link |
| 11 | Ran | Search via `history search` |
| 12 | Note | History toolbar move |
| 13 | Ran | Filtered counts via `history stats` |
| 14 | Pending | Save OCR automatically in a workflow |
| 15 | Gap | Light resize handle preference |
| 16 | Note | Personal folder resolution |
| 17 | Note | Default filename change |
| 18 | Gap | Folder name pattern |
| 19 | Ran | Process via `name preview` |
| 20 | Ran | Step start via `edit ID add step` |
| 21 | Pending | Text editing focus |
| 22 | Ran | Regex via `uploader test json34` |
| 23 | Note | Retired legacy expression |
| 24 | Ran | Choice via `uploader test choice34` |
| 25 | Ran | Supplied prompt value via `uploader test choice34` |
| 26 | Ran | Base64 via `uploader test choice34` |
| 27 | Pending | Nested expression evaluation |
| 28 | Pending | Escape syntax |
| 29 | Note | Random generator change |
| 30 | Gap | Auto-select last completed |
| 31 | Pending | Transfer details in log |
| 32 | Gap | Remember column widths |
| 33 | Gap | Dedicated fullscreen viewer |
| 34 | Pending | Toast preview |
| 35 | Access | Cloud Storage extension policy |
| 36 | Access | Nextcloud expiration |
| 37 | Access | Imgur album paging |
| 38 | Note | Legacy FTPS behavior |
| 39 | Pending | Launch at login reliability |
| 40 | Windows | Start after Windows update |
| 41 | Windows | Windows shutdown blocking |
| 42 | Pending | Clipboard viewer cache handling |
| 43 | Pending | Filename control character handling |
| 44 | Gap | Permanent dev install button |

</details>

<details>
<summary>12.2.0 · 66 entries</summary>

[Original notes](https://getsharex.com/changelog#v12.2.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Shortcut group |
| 2 | Note | Editor group |
| 3 | Ran | `save` |
| 4 | Ran | `export` |
| 5 | Ran | `clipboard write` on named board |
| 6 | Ran | `uploader test` on loopback |
| 7 | Pending | Print |
| 8 | Note | Drawing group |
| 9 | Ran | Box via `edit ID apply` |
| 10 | Ran | Ellipse via `edit ID apply` |
| 11 | Ran | Freehand via `edit ID apply` |
| 12 | Ran | Line via `edit ID apply` |
| 13 | Ran | Arrow via `edit ID apply` |
| 14 | Pending | Outlined label |
| 15 | Pending | Backed label |
| 16 | Ran | Callout via `edit ID apply` |
| 17 | Ran | Step via `edit ID apply` |
| 18 | Ran | Blur via `edit ID apply` |
| 19 | Ran | Pixelate via `edit ID apply` |
| 20 | Note | Other tools |
| 21 | Pending | Crop shortcut |
| 22 | Note | Shortcut reference |
| 23 | Pending | Modifier to ignore marks |
| 24 | Pending | Scrollbar dragging |
| 25 | Gap | Gradient type |
| 26 | Pending | Unsaved confirmation |
| 27 | Pending | Paste and insert images |
| 28 | Gap | Hide magnifier by binding |
| 29 | Pending | Stop idle redraw |
| 30 | Pending | Return and Escape in dialogs |
| 31 | Pending | Recent swatches in region picker |
| 32 | Pending | Live sampling readout |
| 33 | Pending | Editor picking |
| 34 | Gap | Ukrainian localization |
| 35 | Gap | Indonesian localization |
| 36 | Windows | Explorer context menu |
| 37 | Pending | Uploader escape rules |
| 38 | Pending | Referrer and user agent |
| 39 | Note | Legacy DNS tool |
| 40 | Access | Firebase link service |
| 41 | Access | YouTube account |
| 42 | Note | Routing tip |
| 43 | Access | Google Cloud Storage |
| 44 | Access | OneDrive account |
| 45 | Access | OneDrive reconnection |
| 46 | Access | Wasabi bucket |
| 47 | Access | Azure directory |
| 48 | Access | Azure root container |
| 49 | Access | Azure path shape |
| 50 | Note | Automatic Azure container creation removed |
| 51 | Access | Azure URL preview |
| 52 | Note | Anonymous Gist retired |
| 53 | Note | Google shortener retired |
| 54 | Note | Retired hosts |
| 55 | Pending | Automatic QR scan |
| 56 | Pending | Abort recording confirmation |
| 57 | Pending | Share from effects window |
| 58 | Gap | Selective color filter |
| 59 | Ran | Canvas via `effects sheet` |
| 60 | Gap | Choose auto-crop edges |
| 61 | Pending | High-density layout |
| 62 | Windows | Windows installer update flag |
| 63 | Gap | URL character replacement |
| 64 | Gap | Prerelease channel |
| 65 | Pending | Upload and edit in context menu |
| 66 | Gap | Shortcut repeat limit |

</details>

<details>
<summary>12.1.1 · 1 entries</summary>

[Original notes](https://getsharex.com/changelog#v12.1.1)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Maintenance |

</details>

<details>
<summary>12.1.0 · 58 entries</summary>

[Original notes](https://getsharex.com/changelog#v12.1.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Windows | Windows framework dependency |
| 2 | Note | Community invite |
| 3 | Gap | Auto-size editor preference |
| 4 | Gap | Sticker library |
| 5 | Note | Retired sticker collection |
| 6 | Note | Editor actions |
| 7 | Gap | Blank canvas command |
| 8 | Pending | Open in focused editor |
| 9 | Ran | Picture mark via `edit ID apply` |
| 10 | Ran | Frozen copy via `overlay tool clone` |
| 11 | Pending | Interactive cropping |
| 12 | Ran | Automatic crop via `effects sheet` |
| 13 | Ran | Effect sequence via `effects apply` |
| 14 | Pending | Clipboard pasting |
| 15 | Pending | Scrollbars for panning |
| 16 | Gap | Resampling method selector |
| 17 | Ran | Step size via `edit ID add step` |
| 18 | Ran | Letter steps via `edit ID apply` |
| 19 | Pending | Confirm and cancel in editor |
| 20 | Pending | Crop measurement label |
| 21 | Gap | Interpolation selector |
| 22 | Gap | Shadow color control |
| 23 | Gap | Auto-close after task |
| 24 | Pending | Paste position |
| 25 | Pending | Repeated sticker placement |
| 26 | Pending | Repeated picture placement |
| 27 | Pending | Startup dialog |
| 28 | Note | Legacy external editor retired |
| 29 | Access | Authorization credentials |
| 30 | Access | S3 China region |
| 31 | Access | Spaces endpoint |
| 32 | Access | S3 ACL |
| 33 | Access | S3 domain selection |
| 34 | Access | S3 extension choice |
| 35 | Pending | JPEG orientation tags |
| 36 | Pending | Quick cursor setting |
| 37 | Ran | Auto-crop via `effects sheet` |
| 38 | Ran | Logo size via `effects apply` with scale |
| 39 | Pending | Indication of missing authorization |
| 40 | Pending | QR round trip in one window |
| 41 | Note | Storage service rename |
| 42 | Access | Nextcloud direct links |
| 43 | Ran | Adjectives via `name preview` |
| 44 | Ran | Random line via `name preview` |
| 45 | Ran | Filename via `uploader test localform` |
| 46 | Pending | Full name grammar in profile |
| 47 | Pending | URL escape handling |
| 48 | Gap | Copy Markdown from history |
| 49 | Note | Recording device update |
| 50 | Access | Translation service |
| 51 | Pending | QR upload controls |
| 52 | Pending | Multiline QR entry |
| 53 | Pending | UTF-8 and byte cap |
| 54 | Ran | Square size via `codes make TEXT --size` |
| 55 | Note | FTP dependency |
| 56 | Windows | Windows installer launch flag |
| 57 | Note | Archive dependency |
| 58 | Windows | Windows file association |

</details>

<details>
<summary>12.0.0 · 59 entries</summary>

[Original notes](https://getsharex.com/changelog#v12.0.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Pending | Windowed editor |
| 2 | Pending | Middle-button panning |
| 3 | Pending | Live effects preview |
| 4 | Note | Editor image menu |
| 5 | Ran | Exact size via `resize` |
| 6 | Ran | Canvas via `effects sheet` |
| 7 | Pending | Clockwise right angle |
| 8 | Pending | Counterclockwise right angle |
| 9 | Pending | Half-turn |
| 10 | Pending | Horizontal flip |
| 11 | Pending | Vertical flip |
| 12 | Note | Startup modes |
| 13 | Gap | Choose normal |
| 14 | Gap | Choose maximized |
| 15 | Gap | Choose remembered size |
| 16 | Gap | Choose fullscreen |
| 17 | Gap | Editor backdrop preference |
| 18 | Gap | Cursor variants |
| 19 | Gap | FPS display |
| 20 | Gap | Remember prior tool |
| 21 | Pending | Shared behavior across editor and capture |
| 22 | Pending | Proportional resizing |
| 23 | Ran | Multiple QR codes via `codes read` |
| 24 | Ran | Text via `uploader test form34` |
| 25 | Access | URL shortener |
| 26 | Note | Retired update button |
| 27 | Gap | Infer profile name from endpoint |
| 28 | Gap | Validate profile export |
| 29 | Gap | Compact export |
| 30 | Access | Webhook destination |
| 31 | Ran | Response text via `uploader test form34` |
| 32 | Ran | Random substitution via `uploader test choice34` |
| 33 | Gap | Input suggestions |
| 34 | Note | Photos service rename |
| 35 | Note | Retired hosts |
| 36 | Ran | Presets via `effects preset list` |
| 37 | Gap | Copy Markdown action |
| 38 | Note | S3 tier retirement |
| 39 | Access | S3 infrequent tier |
| 40 | Gap | Suppress toast on task switching |
| 41 | Access | Paste.ee endpoint |
| 42 | Access | Flickr authorization |
| 43 | Access | Flickr link format |
| 44 | Note | Historical Lithiio access |
| 45 | Note | Legacy Twitter length |
| 46 | Windows | Microsoft Store runtime |
| 47 | Pending | Touch input |
| 48 | Pending | Wait for stable watched files |
| 49 | Note | Community invitation |
| 50 | Note | Social buttons |
| 51 | Pending | Escape quick tasks |
| 52 | Gap | Verbose upload logging switch |
| 53 | Pending | Drop from history |
| 54 | Pending | Select all in OCR |
| 55 | Gap | Preview placement |
| 56 | Access | Imgur HTTPS selection |
| 57 | Gap | Update version comparison |
| 58 | Gap | Middle-click development install |
| 59 | Note | Website redesign |

</details>

<details>
<summary>11.9.1 · 1 entries</summary>

[Original notes](https://getsharex.com/changelog#v11.9.1)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Maintenance |

</details>

<details>
<summary>11.9.0 · 10 entries</summary>

[Original notes](https://getsharex.com/changelog#v11.9.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Windows | Windows Store |
| 2 | Gap | Italian localization |
| 3 | Ran | Cursor via `overlay tool cursor` |
| 4 | Gap | Multiple bend handles |
| 5 | Ran | Double-headed arrow via `edit ID add arrow --heads both` |
| 6 | Ran | Batch thumbnails via `resize` |
| 7 | Ran | Random choice via `uploader test choice34` |
| 8 | Access | Azure domain |
| 9 | Gap | Watermark outline settings |
| 10 | Gap | News counter |

</details>

<details>
<summary>11.8.0 · 24 entries</summary>

[Original notes](https://getsharex.com/changelog#v11.8.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Gap | News panel |
| 2 | Pending | Default annotation handoff |
| 3 | Pending | Editor-only crop |
| 4 | Ran | Frozen copy via `overlay tool clone` |
| 5 | Note | Inverse blur tip |
| 6 | Gap | Selection animation switch |
| 7 | Note | Timing adjustment |
| 8 | Note | Highlight adjustment |
| 9 | Pending | Inactive region border |
| 10 | Note | Portable path storage |
| 11 | Pending | Tray animation |
| 12 | Gap | FTP form |
| 13 | Pending | Initial color selection |
| 14 | Gap | Previous color swatch |
| 15 | Pending | Transparency sampling |
| 16 | Pending | Tiny shape handles |
| 17 | Note | Annotation defaults |
| 18 | Note | Preview optimization |
| 19 | Gap | Torn edge curvature |
| 20 | Pending | GIF recording defaults |
| 21 | Access | Azure environment |
| 22 | Access | Plik expiry |
| 23 | Gap | PNG bit depth |
| 24 | Access | Drop into an external chat client |

</details>

<details>
<summary>11.7.0 · 25 entries</summary>

[Original notes](https://getsharex.com/changelog#v11.7.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Community link |
| 2 | Gap | Traditional Chinese localization |
| 3 | Note | Historical Gfycat sign-in |
| 4 | Access | Plik service |
| 5 | Pending | Active application detection |
| 6 | Pending | Initial annotation mode |
| 7 | Pending | Editor action buttons |
| 8 | Pending | Apply and continue |
| 9 | Pending | Continue without edits |
| 10 | Pending | Cancel task |
| 11 | Pending | Editor contrast |
| 12 | Pending | Selection animation |
| 13 | Pending | Toolbar animation |
| 14 | Access | S3 hosting |
| 15 | Access | Custom S3 region |
| 16 | Access | Path-style S3 |
| 17 | Access | Google image lookup |
| 18 | Note | Dropbox public folder retirement |
| 19 | Note | Dropbox short link retirement |
| 20 | Access | Dropbox direct link |
| 21 | Access | GitHub Enterprise domain |
| 22 | Access | Azure content type |
| 23 | Pending | Drag from history |
| 24 | Gap | Reset settings action |
| 25 | Access | Pastebin provider |

</details>

<details>
<summary>11.6.0 · 23 entries</summary>

[Original notes](https://getsharex.com/changelog#v11.6.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Pending | Outlined labels |
| 2 | Pending | Initial text entry |
| 3 | Pending | Cancel label |
| 4 | Gap | Firefox integration |
| 5 | Access | Azure service |
| 6 | Note | Legacy TLS workaround |
| 7 | Gap | Disable selection annotation preference |
| 8 | Pending | Drop to share |
| 9 | Note | Task shortcuts |
| 10 | Pending | Open URL |
| 11 | Pending | Open file |
| 12 | Pending | Reveal in Finder |
| 13 | Ran | URL via `share link ID copy` |
| 14 | Ran | File via `clipboard write` |
| 15 | Ran | Image via `clipboard write` |
| 16 | Ran | Path via `copy path` |
| 17 | Ran | Upload via loopback `uploader test` |
| 18 | Pending | Download shortcut |
| 19 | Ran | Edit via `edit ID apply` |
| 20 | Ran | Trash via `history remove` |
| 21 | Pending | Delete linked file |
| 22 | Note | Retired information panel |
| 23 | Note | Retired sli.mg |

</details>

<details>
<summary>11.5.0 · 31 entries</summary>

[Original notes](https://getsharex.com/changelog#v11.5.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Selection group |
| 2 | Pending | Shape shadow |
| 3 | Note | Rectangle tool change |
| 4 | Pending | Previous selection |
| 5 | Note | Editing actions |
| 6 | Ran | `edit ID undo` |
| 7 | Pending | Delete mark |
| 8 | Pending | Delete all marks |
| 9 | Pending | Bring to front |
| 10 | Pending | Raise |
| 11 | Pending | Lower |
| 12 | Ran | Back via `edit ID order` |
| 13 | Gap | Reset annotation defaults |
| 14 | Note | Arrow rendering change |
| 15 | Gap | Configurable actions bar |
| 16 | Gap | Hide actions and exit shortcut |
| 17 | Pending | Open SXCU by double-click |
| 18 | Ran | Profile type via `uploader show` |
| 19 | Windows | NVENC not present on Apple silicon |
| 20 | Access | Imgur HTTPS |
| 21 | Access | Pastie service |
| 22 | Ran | OCR via `text` |
| 23 | Ran | Join via `combine` |
| 24 | Pending | Recording output conflict |
| 25 | Access | Nextcloud |
| 26 | Access | Dropbox account |
| 27 | Access | Polr endpoint |
| 28 | Note | Automation tool retired |
| 29 | Pending | Skip small files |
| 30 | Access | S3 endpoints |
| 31 | Pending | Transfer failure details |

</details>

<details>
<summary>11.4.1 · 1 entries</summary>

[Original notes](https://getsharex.com/changelog#v11.4.1)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Maintenance |

</details>

<details>
<summary>11.4.0 · 9 entries</summary>

[Original notes](https://getsharex.com/changelog#v11.4.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Region group |
| 2 | Pending | Toolbar placement |
| 3 | Note | Context menu retirement |
| 4 | Pending | Secondary click behavior |
| 5 | Note | Tips default |
| 6 | Pending | Curve handles |
| 7 | Gap | Route by extension |
| 8 | Windows | UWP window filtering |
| 9 | Ran | Open file edit via `import` and `edit ID apply` |

</details>

<details>
<summary>11.3.0 · 23 entries</summary>

[Original notes](https://getsharex.com/changelog#v11.3.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Region group |
| 2 | Ran | Callout via `overlay tool callout` |
| 3 | Ran | Picture via `overlay stamp` |
| 4 | Pending | Paste shortcut |
| 5 | Pending | Selection context actions |
| 6 | Ran | Rounded arrows via `edit ID add arrow --radius` |
| 7 | Pending | Shared selection preferences |
| 8 | Pending | Automatic text width |
| 9 | Gap | Text corner control |
| 10 | Pending | Keyboard confirmation |
| 11 | Pending | Unavailable typeface fallback |
| 12 | Pending | Wheel mapping |
| 13 | Pending | Pixel alignment |
| 14 | Note | Mode consolidation |
| 15 | Note | Build process |
| 16 | Note | Historical editor switch |
| 17 | Access | Uplea service |
| 18 | Gap | Fallback save folder |
| 19 | Gap | Transparent swatch button |
| 20 | Note | Retired host |
| 21 | Pending | Image file filters |
| 22 | Access | DreamObjects |
| 23 | Note | SFTP dependency |

</details>

<details>
<summary>11.2.1 · 1 entries</summary>

[Original notes](https://getsharex.com/changelog#v11.2.1)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Maintenance |

</details>

<details>
<summary>11.2.0 · 27 entries</summary>

[Original notes](https://getsharex.com/changelog#v11.2.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Gap | Prerelease switch |
| 2 | Note | Region group |
| 3 | Ran | Pen via `overlay tool pen` |
| 4 | Ran | Freehand via `overlay shape freehand` |
| 5 | Pending | Shift for straight paths |
| 6 | Pending | Move during creation |
| 7 | Gap | Resume freehand at last node |
| 8 | Gap | Brief region mode indicator |
| 9 | Note | Redundant capture commands retired |
| 10 | Pending | Undo during selection |
| 11 | Pending | Move new mark via arrows |
| 12 | Pending | Letter keys for geometry |
| 13 | Pending | Handle contrast |
| 14 | Note | Historical mode shortcut |
| 15 | Pending | Antialiased outline |
| 16 | Pending | Secondary click before menu |
| 17 | Note | Low frame rate tip |
| 18 | Gap | Reorder hotkeys |
| 19 | Pending | Download selected task |
| 20 | Access | transfer.sh |
| 21 | Gap | Automatic JPEG switch |
| 22 | Note | Temporary file path |
| 23 | Note | Anonymous lithi.io uploads removed |
| 24 | Pending | Abort recording shortcut |
| 25 | Gap | Picker template modes |
| 26 | Gap | Custom hex template |
| 27 | Note | OCR provider update |

</details>

<details>
<summary>11.1.0 · 27 entries</summary>

[Original notes](https://getsharex.com/changelog#v11.1.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Selection group |
| 2 | Gap | Switch last tools with mouse |
| 3 | Note | Settings layout |
| 4 | Gap | Reassign mouse actions |
| 5 | Note | Annotation flag retired |
| 6 | Gap | Retain last selection tool |
| 7 | Gap | Retain last drawing tool |
| 8 | Pending | Tool cursor |
| 9 | Pending | Size beside cursor |
| 10 | Pending | Move during drag |
| 11 | Pending | Move by modifier |
| 12 | Pending | Accelerated resizing |
| 13 | Pending | Resize from opposite edge |
| 14 | Windows | Windows Menu key |
| 15 | Pending | Confirm multi-area with double click |
| 16 | Pending | Nearest-boundary modifier |
| 17 | Note | Previous selection method restored as shortcut |
| 18 | Access | puush destination |
| 19 | Access | Drive direct link |
| 20 | Note | External editor mode |
| 21 | Note | External editor scaling |
| 22 | Note | External editor window state |
| 23 | Access | SFTP name collision |
| 24 | Pending | Reveal file in Finder |
| 25 | Gap | Reset quick task binding |
| 26 | Access | Dropbox account |
| 27 | Access | Hastebin syntax |

</details>

<details>
<summary>11.0.1 · 1 entries</summary>

[Original notes](https://getsharex.com/changelog#v11.0.1)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Maintenance |

</details>

<details>
<summary>11.0.0 · 71 entries</summary>

[Original notes](https://getsharex.com/changelog#v11.0.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Ran | Before acceptance via `overlay tool` |
| 2 | Note | Annotation list |
| 3 | Note | Region shapes |
| 4 | Ran | Rectangle via `overlay shape rectangle` |
| 5 | Gap | Rounded region |
| 6 | Ran | Ellipse via `overlay shape ellipse` |
| 7 | Note | Drawing group |
| 8 | Ran | Box via `overlay tool rect` |
| 9 | Pending | Corner rounding before acceptance |
| 10 | Ran | Oval via `overlay key o --shift` |
| 11 | Ran | Line via `overlay key l --shift` |
| 12 | Ran | Arrow via `overlay tool arrow` |
| 13 | Ran | Label via `overlay type` |
| 14 | Ran | Step via `overlay tool step` |
| 15 | Note | Effect group |
| 16 | Ran | Blur via `overlay key b --shift` |
| 17 | Ran | Pixelation via `overlay tool pixelate` |
| 18 | Ran | Marker via `overlay tool marker` |
| 19 | Note | Options |
| 20 | Ran | Multiple regions via `overlay area add` |
| 21 | Gap | Tips switch |
| 22 | Gap | Dimensions switch |
| 23 | Gap | Magnifier switch |
| 24 | Gap | Square magnifier choice |
| 25 | Gap | Magnified pixel count |
| 26 | Gap | Magnifier pixel size |
| 27 | Gap | Crosshair switch |
| 28 | Ran | Fixed size via `overlay size` |
| 29 | Gap | Frame rate indicator |
| 30 | Gap | Disable annotation preference |
| 31 | Note | Separate annotation route retired |
| 32 | Pending | Live OCR selection |
| 33 | Ran | Text in workflow via `workflow run` |
| 34 | Access | Legacy lithi.io service |
| 35 | Access | Legacy sli.mg service |
| 36 | Access | Email destination |
| 37 | Note | Menu artwork |
| 38 | Note | Color outputs |
| 39 | Pending | Copy all formats |
| 40 | Ran | RGB via `color convert` |
| 41 | Ran | Hex via `color convert` |
| 42 | Ran | CMYK estimate via `color convert` |
| 43 | Ran | HSV via `color convert` |
| 44 | Ran | Decimal via `color convert` |
| 45 | Pending | Copy sample position |
| 46 | Gap | Save preferences after every task |
| 47 | Gap | Show active bindings in tips |
| 48 | Gap | Quick task chooser |
| 49 | Pending | Destination readiness validation |
| 50 | Ran | Copy file via `clipboard write` |
| 51 | Note | Tip icon |
| 52 | Windows | Drag to Windows Explorer |
| 53 | Pending | Custom region recording keys |
| 54 | Pending | Stored region selection |
| 55 | Gap | Spoken completion cue |
| 56 | Pending | Transparency checks |
| 57 | Gap | Global upload disable switch |
| 58 | Gap | Extra tray information switch |
| 59 | Pending | System colors |
| 60 | Pending | Drop into combiner |
| 61 | Access | Streamable direct links |
| 62 | Gap | Configure tray clicks |
| 63 | Pending | Show main window shortcut |
| 64 | Note | Legacy editor setting |
| 65 | Gap | External configuration location |
| 66 | Ran | History limit via `history list --limit` |
| 67 | Pending | Display tear pattern |
| 68 | Pending | Drag to checksum |
| 69 | Pending | Transfer timing |
| 70 | Gap | Clear recent list action |
| 71 | Gap | Toast fade duration |

</details>

<details>
<summary>10.9.1 · 1 entries</summary>

[Original notes](https://getsharex.com/changelog#v10.9.1)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Maintenance |

</details>

<details>
<summary>10.9.0 · 8 entries</summary>

[Original notes](https://getsharex.com/changelog#v10.9.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Retired Copy host |
| 2 | Note | External editor update |
| 3 | Pending | Multiple files sent to resident |
| 4 | Access | Pastebin and Gist raw URLs |
| 5 | Note | Quick task menu layout |
| 6 | Gap | Certificate bypass deliberately excluded |
| 7 | Access | Filename when rehosting a URL |
| 8 | Pending | Disable hover targets |

</details>

<details>
<summary>10.8.0 · 8 entries</summary>

[Original notes](https://getsharex.com/changelog#v10.8.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Pending | Recent item preference |
| 2 | Gap | Automatic quick action icons |
| 3 | Gap | Continue with current actions |
| 4 | Pending | History filtering UI |
| 5 | Pending | History speed |
| 6 | Pending | History shortcut |
| 7 | Access | Imgland service |
| 8 | Pending | Save preferences on tray close |

</details>

<details>
<summary>10.7.0 · 10 entries</summary>

[Original notes](https://getsharex.com/changelog#v10.7.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Gap | Quick task chooser |
| 2 | Ran | Backups via `backup make` and `backup check` |
| 3 | Ran | Folder preview via `index` |
| 4 | Ran | HTML export via `index DIR --out` |
| 5 | Access | Chevereto service |
| 6 | Access | vgy.me account |
| 7 | Access | Legacy image service |
| 8 | Pending | Reveal after capture |
| 9 | Pending | AAC handling |
| 10 | Gap | Hide columns preference |

</details>

<details>
<summary>10.6.1 · 5 entries</summary>

[Original notes](https://getsharex.com/changelog#v10.6.1)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Gap | Defer next update check |
| 2 | Note | Filename defaults |
| 3 | Note | Clipboard default |
| 4 | Gap | Seed QR from clipboard |
| 5 | Gap | Special folder variables |

</details>

<details>
<summary>10.6.0 · 11 entries</summary>

[Original notes](https://getsharex.com/changelog#v10.6.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Pending | Window title under pointer |
| 2 | Access | s-ul service |
| 3 | Gap | Early URL copy |
| 4 | Gap | Compact profile export |
| 5 | Gap | Expression insert buttons |
| 6 | Windows | PortableApps |
| 7 | Gap | Text base conversion pane |
| 8 | Note | Windows clipboard compatibility change |
| 9 | Access | Imgur account refresh |
| 10 | Pending | Control detection while selecting |
| 11 | Note | IRC tool retired |

</details>

<details>
<summary>10.5.0 · 13 entries</summary>

[Original notes](https://getsharex.com/changelog#v10.5.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Access | Streamable service |
| 2 | Note | Post-capture route move |
| 3 | Note | Post-upload route move |
| 4 | Pending | Image size in upload result |
| 5 | Windows | Print Screen binding |
| 6 | Ran | JSON and XML via local `uploader test` |
| 7 | Pending | Regex editor |
| 8 | Gap | Continue task after canceled save |
| 9 | Access | Pomf host timing |
| 10 | Pending | Quit during active task |
| 11 | Note | Atomic preference write change |
| 12 | Pending | Escape from main window |
| 13 | Gap | Per-shape shadow during selection |

</details>

<details>
<summary>10.4.0 · 24 entries</summary>

[Original notes](https://getsharex.com/changelog#v10.4.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Gap | Russian localization |
| 2 | Gap | Vietnamese localization |
| 3 | Access | Seafile |
| 4 | Access | Pomf mirrors |
| 5 | Access | Uguu service |
| 6 | Access | Lambda links |
| 7 | Gap | Rename field in post-capture dialog |
| 8 | Ran | Rectangle via `overlay tool rect` |
| 9 | Note | Shortcut hints |
| 10 | Gap | Automatic scroll actions |
| 11 | Note | Scrolling layout |
| 12 | Ran | Location header via `uploader test localdemo` |
| 13 | Gap | Newest result first option |
| 14 | Gap | WebM warnings |
| 15 | Gap | Tray debug menu |
| 16 | Pending | Empty output name behavior |
| 17 | Windows | Windows portable updater |
| 18 | Windows | Explorer context entry |
| 19 | Pending | Shortcut detachment after disabling |
| 20 | Gap | Reopen failed save dialog |
| 21 | Pending | Area text under cursor |
| 22 | Pending | Default clipboard flavor |
| 23 | Pending | Immediate log persistence |
| 24 | Gap | Conflict owner by app |

</details>

<details>
<summary>10.3.0 · 8 entries</summary>

[Original notes](https://getsharex.com/changelog#v10.3.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Pending | Live scrolling |
| 2 | Ran | `combine` |
| 3 | Gap | Temporary file shortcut |
| 4 | Pending | Edit bindings from hotkey list |
| 5 | Ran | Name patterns via `name preview` |
| 6 | Gap | Hidden actions |
| 7 | Ran | Named workflow via `FILE -task ReadDemo` |
| 8 | Gap | Changelog in update prompt |

</details>

<details>
<summary>10.2.5 · 5 entries</summary>

[Original notes](https://getsharex.com/changelog#v10.2.5)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Gap | Minimized update prompt |
| 2 | Note | Chrome settings move |
| 3 | Pending | Timer starts with recording |
| 4 | Pending | Repeated stop recovery |
| 5 | Pending | Open local file mid-transfer |

</details>

<details>
<summary>10.2.0 · 23 entries</summary>

[Original notes](https://getsharex.com/changelog#v10.2.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Gap | Chrome extension |
| 2 | Gap | IRC client |
| 3 | Ran | Contact sheet via `video sheet` |
| 4 | Gap | Brazilian Portuguese localization |
| 5 | Access | Polr service |
| 6 | Access | OneTimeSecret service |
| 7 | Access | SomeImage service |
| 8 | Ran | Parameterized tokens via `name preview` |
| 9 | Pending | Keyboard-only creation |
| 10 | Pending | After-capture actions for uploads |
| 11 | Gap | Custom sound |
| 12 | Gap | Snap size presets |
| 13 | Gap | Tray click mapping |
| 14 | Gap | Save only history with links |
| 15 | Pending | Recording context menu |
| 16 | Gap | Load clipboard on launch |
| 17 | Gap | Glow color |
| 18 | Access | Imgur GIFV |
| 19 | Gap | Square magnifier |
| 20 | Pending | Delete file shortcut |
| 21 | Pending | Separate recorder cursor toggle |
| 22 | Gap | Before-upload task chooser |
| 23 | Note | Portable installer switch removed |

</details>

<details>
<summary>10.1.0 · 14 entries</summary>

[Original notes](https://getsharex.com/changelog#v10.1.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Windows | Portable installer |
| 2 | Note | Greenlight links |
| 3 | Pending | Save on minimize |
| 4 | Note | Region rename |
| 5 | Gap | Triangle and diamond regions |
| 6 | Pending | Copy URL from notification |
| 7 | Pending | Toggle all hotkeys |
| 8 | Access | Imgur GIFV |
| 9 | Note | Discontinued destinations |
| 10 | Windows | Windows modifier |
| 11 | Gap | Import several profiles at once |
| 12 | Gap | Clear profiles command |
| 13 | Pending | Text workflow output |
| 14 | Access | Upload by URL |

</details>

<details>
<summary>10.0.0 · 19 entries</summary>

[Original notes](https://getsharex.com/changelog#v10.0.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Ran | GIF conversion via `video gif` |
| 2 | Gap | Recording GIF encoder selector |
| 3 | Ran | HEVC output via `video sample --codec hevc` |
| 4 | Note | Webpage utility retired |
| 5 | Access | MaxFile service |
| 6 | Access | DropFile service |
| 7 | Access | VideoBin service |
| 8 | Access | Up1 service |
| 9 | Pending | Tray recents after restart |
| 10 | Gap | Double-click regex insertion |
| 11 | Pending | Raw uploader result |
| 12 | Gap | Force protocol on returned URL |
| 13 | Note | Legacy Twitter message |
| 14 | Pending | Categorized shortcut menu |
| 15 | Windows | Windows recording-device installer |
| 16 | Pending | Active window recording shortcuts |
| 17 | Pending | Focus preservation on recording |
| 18 | Gap | Global shortcuts for every tool |
| 19 | Pending | Recording countdown |

</details>

<details>
<summary>9.10.1 · 1 entries</summary>

[Original notes](https://getsharex.com/changelog#v9.10.1)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Maintenance |

</details>

<details>
<summary>9.10.0 · 15 entries</summary>

[Original notes](https://getsharex.com/changelog#v9.10.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Gap | Hide tips via function key |
| 2 | Pending | Live startup time |
| 3 | Pending | Rectangle label |
| 4 | Pending | Pointer coordinate text |
| 5 | Gap | Numbered monitor keys |
| 6 | Gap | Monitor under pointer key |
| 7 | Gap | WebM frame pacing |
| 8 | Gap | Dutch localization |
| 9 | Access | S3 credentials |
| 10 | Pending | Specific display capture |
| 11 | Gap | Update checkbox |
| 12 | Note | Twitter appearance |
| 13 | Gap | Skip message prompt |
| 14 | Note | Historical FTP error behavior |
| 15 | Pending | Shortcut copy priority |

</details>

<details>
<summary>9.9.0 · 6 entries</summary>

[Original notes](https://getsharex.com/changelog#v9.9.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Gap | Unfrozen region |
| 2 | Gap | Korean localization |
| 3 | Gap | Spanish localization |
| 4 | Pending | Clipboard into effects |
| 5 | Access | vgy.me service |
| 6 | Gap | Time zone in name patterns |

</details>

<details>
<summary>9.8.0 · 7 entries</summary>

[Original notes](https://getsharex.com/changelog#v9.8.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Access | imgrush.com service |
| 2 | Gap | Route by extension |
| 3 | Ran | Hex via `overlay format hex` and `overlay pick` |
| 4 | Note | RapidShare retirement |
| 5 | Note | MediaCrush retirement |
| 6 | Access | v.gd service |
| 7 | Note | Retired automation utility |

</details>

<details>
<summary>9.7.0 · 6 entries</summary>

[Original notes](https://getsharex.com/changelog#v9.7.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Access | Lambda service |
| 2 | Pending | Tray links |
| 3 | Pending | 60 FPS recording |
| 4 | Ran | File color picking via `overlay mode picker` |
| 5 | Ran | Color via `overlay pick` |
| 6 | Pending | Recorder shortcuts |

</details>

<details>
<summary>9.6.1 · 1 entries</summary>

[Original notes](https://getsharex.com/changelog#v9.6.1)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Maintenance |

</details>

<details>
<summary>9.6.0 · 6 entries</summary>

[Original notes](https://getsharex.com/changelog#v9.6.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Gap | German localization |
| 2 | Gap | French localization |
| 3 | Gap | Simplified Chinese localization |
| 4 | Gap | Hungarian localization |
| 5 | Gap | Browser URL templates |
| 6 | Gap | Hourly update setting |

</details>

<details>
<summary>9.5.0 · 8 entries</summary>

[Original notes](https://getsharex.com/changelog#v9.5.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Access | OneDrive service |
| 2 | Pending | Tab navigation |
| 3 | Pending | Destination by hotkey |
| 4 | Gap | Drag to reorder actions and profiles |
| 5 | Ran | Size limit via `resize FILE --max` |
| 6 | Pending | Workflow alias |
| 7 | Pending | Record previous region shortcut |
| 8 | Pending | Auto-capture last region shortcut |

</details>

<details>
<summary>9.4.2 · 5 entries</summary>

[Original notes](https://getsharex.com/changelog#v9.4.2)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Watermark default |
| 2 | Gap | Disable dimming |
| 3 | Gap | Name tokens inside watermark text |
| 4 | Gap | Close resident when command finishes |
| 5 | Pending | Display assigned shortcuts |

</details>

<details>
<summary>9.4.1 · 2 entries</summary>

[Original notes](https://getsharex.com/changelog#v9.4.1)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Ran | Text via `uploader test form34` |
| 2 | Pending | Abort recording and discard |

</details>

<details>
<summary>9.4.0 · 13 entries</summary>

[Original notes](https://getsharex.com/changelog#v9.4.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Gap | Turkish localization |
| 2 | Pending | Explicit recording start |
| 3 | Note | Pastebin layout |
| 4 | Note | Legacy editor update |
| 5 | Ran | Extension via `history search 'name:*.png'` |
| 6 | Access | Hastebin |
| 7 | Access | Chevereto |
| 8 | Ran | Text via `effects batch` |
| 9 | Windows | Win32 client rectangle |
| 10 | Gap | Auto-expand capture menu |
| 11 | Ran | Disable step via `effects preset save` |
| 12 | Gap | Outline corner rounding |
| 13 | Access | Hızlı Resim |

</details>

<details>
<summary>9.3.1 · 2 entries</summary>

[Original notes](https://getsharex.com/changelog#v9.3.1)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Gap | Separate task error sound |
| 2 | Windows | Win32 client region |

</details>

<details>
<summary>9.3.0 · 22 entries</summary>

[Original notes](https://getsharex.com/changelog#v9.3.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Pending | User gradient settings |
| 2 | Access | Pushbullet |
| 3 | Pending | Screenshots folder shortcut |
| 4 | Ran | Short year via `name preview` |
| 5 | Gap | Audio-only recording |
| 6 | Pending | Program output extension |
| 7 | Access | pomf.se |
| 8 | Pending | Share a folder |
| 9 | Pending | Several requests to one resident |
| 10 | Pending | Cancel editing |
| 11 | Pending | Restore last window position |
| 12 | Pending | Selection responsiveness |
| 13 | Gap | Tray middle-click mapping |
| 14 | Pending | Run every key assignment by name |
| 15 | Access | MediaFire |
| 16 | Gap | Clear clipboard before upload |
| 17 | Access | Imgur album URLs |
| 18 | Pending | Remove local file after sharing |
| 19 | Note | Context artwork |
| 20 | Pending | Delete from main window |
| 21 | Pending | Edit from context menu |
| 22 | Note | Logo change |

</details>

<details>
<summary>9.2.1 · 1 entries</summary>

[Original notes](https://getsharex.com/changelog#v9.2.1)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Maintenance |

</details>

<details>
<summary>9.2.0 · 17 entries</summary>

[Original notes](https://getsharex.com/changelog#v9.2.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Main menu reorganization |
| 2 | Gap | Automatic preview visibility |
| 3 | Access | Social sharing |
| 4 | Access | Shorten before sharing |
| 5 | Access | Google Drive account |
| 6 | Access | Twitter media |
| 7 | Access | ownCloud |
| 8 | Access | nl.cm |
| 9 | Access | adf.ly |
| 10 | Access | Bitly domains |
| 11 | Access | Fetch and share a remote URL |
| 12 | Ran | Annotate via `overlay tool` |
| 13 | Pending | Live recording timer |
| 14 | Windows | Windows Aero |
| 15 | Gap | Custom open URL |
| 16 | Ran | Stop via `share cancel` on loopback |
| 17 | Note | Historical Twitter action |

</details>

<details>
<summary>9.1.0 · 17 entries</summary>

[Original notes](https://getsharex.com/changelog#v9.1.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Windows | Windows runtime |
| 2 | Access | Dropbox authorization |
| 3 | Gap | Export profiles |
| 4 | Note | Historical Copy host |
| 5 | Gap | Arbitrary encoder commands |
| 6 | Pending | Frame-drop handling |
| 7 | Note | Destination tabs |
| 8 | Note | Historical Gfycat |
| 9 | Pending | Selection menu shortcut |
| 10 | Access | S3 custom domain |
| 11 | Gap | Encoder help link |
| 12 | Pending | Drop images and text |
| 13 | Note | FTP dependency |
| 14 | Pending | Recorder error reporting |
| 15 | Ran | Result QR via `share link ID qr` |
| 16 | Pending | Workflow shortcut display |
| 17 | Gap | About-page release history |

</details>

<details>
<summary>9.0.0 · 7 entries</summary>

[Original notes](https://getsharex.com/changelog#v9.0.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Pending | Audio recording |
| 2 | Windows | Windows recorder backend |
| 3 | Access | Upload from clipboard URL |
| 4 | Access | DreamObjects account |
| 5 | Note | Legacy editor integration |
| 6 | Note | Retired FTP browser |
| 7 | Note | Retired MediaCrush |

</details>

<details>
<summary>8.8.0 · 8 entries</summary>

[Original notes](https://getsharex.com/changelog#v8.8.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Access | Box service |
| 2 | Pending | Save thumbnail automatically |
| 3 | Access | Imgur thumbnails |
| 4 | Gap | FTP subfolder URL |
| 5 | Access | Dropbox share links |
| 6 | Pending | Command encoder presets |
| 7 | Gap | Fallback uploaders |
| 8 | Ran | Ruler via `overlay ruler` |

</details>

<details>
<summary>8.7.1 · 1 entries</summary>

[Original notes](https://getsharex.com/changelog#v8.7.1)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Maintenance |

</details>

<details>
<summary>8.7.0 · 8 entries</summary>

[Original notes](https://getsharex.com/changelog#v8.7.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Pending | Drag and drop |
| 2 | Pending | Toast actions |
| 3 | Access | Pushbullet |
| 4 | Access | Amazon S3 |
| 5 | Note | DNS utility retired |
| 6 | Ran | Process via `name preview` |
| 7 | Note | Anonymous MEGA retired |
| 8 | Note | Minus retired |

</details>

<details>
<summary>8.6.1 · 2 entries</summary>

[Original notes](https://getsharex.com/changelog#v8.6.1)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Access | Google Drive public links |
| 2 | Note | Maintenance |

</details>

<details>
<summary>8.6.0 · 6 entries</summary>

[Original notes](https://getsharex.com/changelog#v8.6.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Gap | Conflict resolution wizard |
| 2 | Pending | Independent image and text destinations |
| 3 | Access | uPaste |
| 4 | Access | YOURLS |
| 5 | Gap | Automatic shortening threshold |
| 6 | Gap | Toast position |

</details>

<details>
<summary>8.5.0 · 6 entries</summary>

[Original notes](https://getsharex.com/changelog#v8.5.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Access | ImageShack |
| 2 | Note | Historical MediaCrush |
| 3 | Pending | Live notification |
| 4 | Access | Bitly sign-in |
| 5 | Gap | Data directory chooser |
| 6 | Pending | Backlight inspection |

</details>

<details>
<summary>8.4.1 · 5 entries</summary>

[Original notes](https://getsharex.com/changelog#v8.4.1)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Gap | Export destination profiles |
| 2 | Access | GitHub Gist authorization |
| 3 | Gap | Shadow on watermark text |
| 4 | Gap | Choose torn sides |
| 5 | Gap | Update fallback route |

</details>

<details>
<summary>8.4.0 · 10 entries</summary>

[Original notes](https://getsharex.com/changelog#v8.4.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Ran | Drawing samples via `effects sheet` |
| 2 | Gap | Polaroid missing. Grayscale and sepia ran via `effects sheet`. |
| 3 | Gap | Custom convolution missing. Edge, emboss and blur ran via `effects sheet`. |
| 4 | Ran | Crop via `effects sheet` |
| 5 | Pending | Effects menu entry |
| 6 | Ran | Watermark via `effects apply` |
| 7 | Gap | Choose FTP account per task |
| 8 | Note | Legacy Jira integration |
| 9 | Access | Update release endpoint |
| 10 | Pending | Remember window size |

</details>

<details>
<summary>8.3.0 · 5 entries</summary>

[Original notes](https://getsharex.com/changelog#v8.3.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Pending | Tray progress |
| 2 | Ran | Color via `color convert` |
| 3 | Pending | After-capture effects |
| 4 | Pending | Utility shortcuts |
| 5 | Access | MEGA account |

</details>

<details>
<summary>8.2.0.655 · 6 entries</summary>

[Original notes](https://getsharex.com/changelog#sharex-820655---2013-09-26)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Ran | Text, HTML and XML via `index DIR --out` |
| 2 | Gap | Clipboard format preference |
| 3 | Pending | Resize after capture |
| 4 | Pending | Index a folder during share |
| 5 | Windows | Windows modifier |
| 6 | Gap | Low-cost selection mode |

</details>

<details>
<summary>8.1.0.573 · 5 entries</summary>

[Original notes](https://getsharex.com/changelog#sharex-810573---2013-09-04)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Main configuration layout |
| 2 | Pending | Full shortcut assignment set |
| 3 | Gap | Custom clipboard format |
| 4 | Pending | Live recording |
| 5 | Access | Proxy environment |

</details>

<details>
<summary>8.0.0.463 · 7 entries</summary>

[Original notes](https://getsharex.com/changelog#sharex-800463---2013-08-12)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Pending | Per-task hotkeys |
| 2 | Pending | Unlimited recording duration |
| 3 | Pending | Command recording |
| 4 | Pending | Timed series |
| 5 | Pending | Selected display |
| 6 | Windows | Windows taskbar |
| 7 | Pending | Change output folder |

</details>

<details>
<summary>7.0.0.350 · 10 entries</summary>

[Original notes](https://getsharex.com/changelog#sharex-700350---2013-04-05)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Legacy editor |
| 2 | Access | Imgur, shortener and Picasa access |
| 3 | Access | Imgur album |
| 4 | Access | Drive account |
| 5 | Access | Flickr account |
| 6 | Note | Twitter API update |
| 7 | Note | Missing file fix |
| 8 | Access | Proxy setup |
| 9 | Access | Email destination |
| 10 | Note | Daylight saving fix |

</details>

<details>
<summary>6.7.0.311 · 6 entries</summary>

[Original notes](https://getsharex.com/changelog#sharex-670311---2013-03-19)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Pending | Uploader argument handling |
| 2 | Pending | Custom area capture |
| 3 | Ran | Form POST via `uploader test form34` |
| 4 | Pending | Cursor visibility |
| 5 | Ran | Checksum via `hash` |
| 6 | Access | localhostr service |

</details>

<details>
<summary>6.6.2.293 · 6 entries</summary>

[Original notes](https://getsharex.com/changelog#sharex-662293---2013-02-01)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Recording maintenance |
| 2 | Ran | Filename argument via `uploader test localform` |
| 3 | Note | Updater maintenance |
| 4 | Gap | Remember upload folder |
| 5 | Note | Shortener maintenance |
| 6 | Note | FTP performance |

</details>

<details>
<summary>6.6.1.283 · 1 entries</summary>

[Original notes](https://getsharex.com/changelog#sharex-661283---2013-01-21)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Windows | Windows minimum requirement |

</details>

<details>
<summary>6.6.0.280 · 7 entries</summary>

[Original notes](https://getsharex.com/changelog#sharex-660280---2013-01-20)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Pending | Delayed capture |
| 2 | Pending | Clipboard upload panel |
| 3 | Pending | Clipboard compatibility |
| 4 | Pending | Save directory checks |
| 5 | Ran | File and text via local `uploader test` |
| 6 | Gap | AVI recording |
| 7 | Windows | .NET minimum requirement |

</details>

<details>
<summary>6.5.0.248 · 11 entries</summary>

[Original notes](https://getsharex.com/changelog#sharex-650248---2012-09-19)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Pending | Delete shortcut |
| 2 | Ran | Ordered tasks via `workflow run` |
| 3 | Pending | Long capture names |
| 4 | Access | Dropbox |
| 5 | Ran | Naming via `name preview` |
| 6 | Ran | Watermark via `effects apply` |
| 7 | Gap | Remember thumbnail layout |
| 8 | Pending | History window geometry |
| 9 | Ran | Mapped failure via `uploader test error34` |
| 10 | Pending | Border after capture |
| 11 | Note | Imgur maintenance |

</details>

<details>
<summary>6.4.0.220 · 4 entries</summary>

[Original notes](https://getsharex.com/changelog#sharex-640220---2012-08-10)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Pending | Notification after capture |
| 2 | Note | Picasa destination |
| 3 | Gap | Clear task list |
| 4 | Note | Updater visuals |

</details>

<details>
<summary>6.3.0.212 · 15 entries</summary>

[Original notes](https://getsharex.com/changelog#sharex-630212---2012-08-03)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | History shortcuts |
| 2 | Pending | Open URL |
| 3 | Pending | Open file |
| 4 | Ran | URL via `share link ID copy` |
| 5 | Pending | Refresh shortcut |
| 6 | Gap | Per-window naming rules |
| 7 | Note | Magnifier placement |
| 8 | Pending | Capture active window without frame |
| 9 | Note | FTP path repair |
| 10 | Ran | Counter via `save ID --pattern` |
| 11 | Access | paste.ee |
| 12 | Gap | Title-bar progress |
| 13 | Gap | Shadow offset |
| 14 | Pending | Double-click URL priority |
| 15 | Note | Historical ge.tt |

</details>

<details>
<summary>6.2.0.195 · 6 entries</summary>

[Original notes](https://getsharex.com/changelog#sharex-620195---2012-07-15)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Pending | Watched folder upload |
| 2 | Ran | Sample via `overlay pick` |
| 3 | Pending | Thumbnail history view |
| 4 | Ran | Variables via `name preview` |
| 5 | Gap | Bulk copy results |
| 6 | Pending | Space in region capture |

</details>

<details>
<summary>6.1.0.180 · 6 entries</summary>

[Original notes](https://getsharex.com/changelog#sharex-610180---2012-06-23)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Access | Social service accounts |
| 2 | Pending | Combined capture and upload actions |
| 3 | Note | Main menu move |
| 4 | Note | History storage optimization |
| 5 | Gap | Retry directly from library |
| 6 | Access | Printer access |

</details>

<details>
<summary>6.0.0.161 · 13 entries</summary>

[Original notes](https://getsharex.com/changelog#sharex-600161---2012-06-09)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Product rename |
| 2 | Note | Logo change |
| 3 | Pending | Context actions |
| 4 | Pending | Preview in main window |
| 5 | Pending | External program workflow |
| 6 | Access | pastee.org |
| 7 | Pending | Reuse last live region |
| 8 | Pending | Proportional geometry |
| 9 | Windows | Windows Send To shortcut |
| 10 | Pending | Move pointer with arrow keys |
| 11 | Pending | Screen crosshair |
| 12 | Pending | Live magnification |
| 13 | Note | Historical imm.io |

</details>

<details>
<summary>5.5.0 · 8 entries</summary>

[Original notes](https://getsharex.com/changelog#zuploader-550---2012-03-07)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Access | Email service |
| 2 | Pending | Detect clipboard upload type |
| 3 | Pending | Shadow on capture |
| 4 | Gap | Automatically recover settings |
| 5 | Note | Legacy social hosts |
| 6 | Note | Tray menu reorganization |
| 7 | Gap | Automatic updater downloads |
| 8 | Ran | Resize via `resize` |

</details>

<details>
<summary>5.0.0 · 3 entries</summary>

[Original notes](https://getsharex.com/changelog#zuploader-500---2012-01-10)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Pending | Capture controls |
| 2 | Pending | Save after capture |
| 3 | Access | Box account |

</details>

<details>
<summary>4.7.2 · 3 entries</summary>

[Original notes](https://getsharex.com/changelog#zuploader-472---2011-10-31)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Ran | File and text via `uploader test` on loopback |
| 2 | Pending | Camera-style cue |
| 3 | Pending | Live transparent capture |

</details>

<details>
<summary>4.6.0 · 2 entries</summary>

[Original notes](https://getsharex.com/changelog#zuploader-460---2011-10-07)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Pending | Global hotkeys |
| 2 | Pending | Capture listed windows |

</details>

<details>
<summary>4.4.0 · 6 entries</summary>

[Original notes](https://getsharex.com/changelog#zuploader-440---2011-09-27)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Pending | Shapes to clipboard |
| 2 | Note | Legacy Minus |
| 3 | Access | Photobucket |
| 4 | Note | Legacy shortener |
| 5 | Pending | Tray icon |
| 6 | Pending | Live region menu |

</details>

<details>
<summary>3.12 · 4 entries</summary>

[Original notes](https://getsharex.com/changelog#zuploader-312---2011-05-28)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Gap | Third-party filter plugins |
| 2 | Pending | Destination preferences |
| 3 | Ran | Private board via `clipboard view` |
| 4 | Access | URL shortening |

</details>

<details>
<summary>3.8 · 2 entries</summary>

[Original notes](https://getsharex.com/changelog#zuploader-38---2011-01-02)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Pending | Clipboard upload shortcut |
| 2 | Gap | Transfer concurrency setting |

</details>

<details>
<summary>3.6 · 19 entries</summary>

[Original notes](https://getsharex.com/changelog#zuploader-36---2010-12-15)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Gap | Upload buffer size |
| 2 | Gap | Copy several history URLs |
| 3 | Gap | Source code detection |
| 4 | Note | Encoding thread change |
| 5 | Pending | Drop bitmap and text |
| 6 | Note | Startup optimization |
| 7 | Note | Memory optimization |
| 8 | Gap | Clipboard naming preference |
| 9 | Note | Historical filez host |
| 10 | Pending | Debug log storage |
| 11 | Pending | Inspect full server response |
| 12 | Pending | Clipboard upload argument |
| 13 | Gap | Portable mode |
| 14 | Gap | Dedicated history viewer |
| 15 | Ran | Filter via `history search` |
| 16 | Note | History storage |
| 17 | Ran | Format and quality via `image convert` |
| 18 | Pending | Single-instance shell behavior |
| 19 | Ran | Stop via `share cancel` |

</details>

<details>
<summary>1.2 · 1 entries</summary>

[Original notes](https://getsharex.com/changelog#zuploader-12---2010-05-13)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Windows | Windows shell integration |

</details>

<details>
<summary>1.1 · 1 entries</summary>

[Original notes](https://getsharex.com/changelog#zuploader-11---2010-04-06)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Access | Proxy environment |

</details>

<details>
<summary>1.0 · 1 entries</summary>

[Original notes](https://getsharex.com/changelog#zuploader-10---2010-03-28)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | Initial release |

</details>
