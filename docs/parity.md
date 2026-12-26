# ShareX parity on macOS

On 26 December 2026 this pass recorded **984 option and action rows** across **46 public guides**. Counts include individual controls and do not measure a percentage of product parity.

| Status | Rows | Evidence |
| --- | ---: | --- |
| Ran | 457 | A Shatter command ran on a file, generated frames, an isolated setting, a named pasteboard or a loopback host. Only the behavior in the last column was exercised. |
| Pending | 112 | A command or a related interaction needs a check, often on the signed installed app. |
| Gap | 348 | A useful behavior or option is missing or incomplete. |
| Windows | 29 | The exact Windows mechanism has no macOS counterpart. |
| Access | 38 | A provider, potential charge, additional permission or control of another app is involved. |

## Reproduce the file work

Use `tools/dev` before each command in this checkout or `shatter` for an installed command. Add `--json` for the recorded fields. Replace uppercase names with local paths, IDs or profile names. Choose fresh destinations. The source stills were [dashboard](../examples/dashboard.png), [receipt](../examples/receipt.png), [code](../examples/code.png) and [QR](../examples/qr.png). The mark fixture is [marks.json](../examples/marks.json). For the three-picture sheet, use `image thumb` on code, receipt and dashboard at maximum sizes 280, 220 and 260 respectively.

Use a private pasteboard with `--pasteboard NAME`. Use [the local host](../tools/mock-host) for upload fixtures. File and folder uploads send original bytes. Share a capture ID for the visible edit. See [output rules](edit.md#which-version-leaves-the-library). Live capture, real keyboard and mouse input, sound playback, printing and public uploads were excluded.

## Coverage boundaries

The [overview](https://getsharex.com/), linked guides, [action recipes](https://getsharex.com/actions), [gallery captions](https://getsharex.com/screenshots) and [changelog](https://getsharex.com/changelog) describe overlapping versions. A repeated action has one answer within each tool. Older guide options can differ from current releases, especially for OCR and the legacy editor. The command-line page refers to a source enum. Source, forks, downloads and packaged media were excluded. The gallery maps all 29 captions in page order, including the repeated theme view. These labels identify screens but cannot establish every visible setting. The legacy shortcut reference maps actions to command evidence, without claiming that the Windows keystroke works on macOS. The item tables below track historical coverage separately. Video-only interactions remain open. See [issue 34](https://github.com/wlkr-si/shatter/issues/34) for run evidence.

[Capture and selection](#capture-and-selection) · [After a capture and history](#after-a-capture-and-history) · [Editor and keyboard actions](#editor-and-keyboard-actions) · [Image effects and watermarks](#image-effects-and-watermarks) · [Photo and pixel editors](#photo-and-pixel-editors) · [Prepare, convert and compare pictures](#prepare-convert-and-compare-pictures) · [Read, search and translate](#read-search-and-translate) · [Pointer, color and pins](#pointer-color-and-pins) · [Movies and animation](#movies-and-animation) · [Files and system tools](#files-and-system-tools) · [Upload, links and storage](#upload-links-and-storage) · [Launch, automation and preferences](#launch-automation-and-preferences) · [Legacy shortcut reference](#legacy-shortcut-reference) · [Published gallery by screen](#published-gallery-by-screen) · [Additional choices from release notes](#additional-choices-from-release-notes) · [Changelog index](#changelog-index) · [Changelog by item](#changelog-by-item)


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
| Quick release | Pending | See `describe overlay` and [selection controls](../skills/shatter/SKILL.md). Mac modifiers differ. |
| Invert release | Pending | See `describe overlay` and [selection controls](../skills/shatter/SKILL.md). Mac modifiers differ. |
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
| Legacy annotation accelerators | Gap | Export a flattened copy. Originals stay intact. |
| Context menu parity | Gap | Export a flattened copy. Originals stay intact. |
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
| Vertical stack | Ran | `combine A B C --direction horizontal --gap 12 --wrap 2 --align bottom --fill '#C1DCFF' --out rows.png` produced 512 × 372. |
| Horizontal strip | Ran | `combine A B C --direction horizontal --gap 12 --wrap 2 --align bottom --fill '#C1DCFF' --out rows.png` produced 512 × 372. |
| Pixel spacing | Ran | `combine A B C --direction horizontal --gap 12 --wrap 2 --align bottom --fill '#C1DCFF' --out rows.png` produced 512 × 372. |
| Wrap into rows | Ran | `combine A B C --direction horizontal --gap 12 --wrap 2 --align bottom --fill '#C1DCFF' --out rows.png` produced 512 × 372. |
| Bottom alignment | Ran | `combine A B C --direction horizontal --gap 12 --wrap 2 --align bottom --fill '#C1DCFF' --out rows.png` produced 512 × 372. |
| Solid background | Ran | `combine A B C --direction horizontal --gap 12 --wrap 2 --align bottom --fill '#C1DCFF' --out rows.png` produced 512 × 372. |
| Wrap into columns | Ran | `image.combine` with `paths:[A,B,C]`, `wrap:2`, `align:"center"` and `out` produced 540 × 334. |
| Center alignment | Ran | `image.combine` with `paths:[A,B,C]`, `wrap:2`, `align:"center"` and `out` produced 540 × 334. |
| Transparent gaps | Ran | `image.combine` with `paths:[A,B,C]`, `wrap:2`, `align:"center"` and `out` produced 540 × 334. |
| Right alignment | Ran | `combine A B --align right --out FILE` or use `--direction horizontal --align top`. |
| Top alignment | Ran | `combine A B --align right --out FILE` or use `--direction horizontal --align top`. |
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
| Source-name output pattern | Gap | Numbered files go in a new directory. Names omit source titles. |
| Live batch preview | Gap | Numbered files go in a new directory. Names omit source titles. |
| Auto-select first output in Finder | Gap | Numbered files go in a new directory. Names omit source titles. |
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
| Two-file hash comparison | Gap | Only SHA-256 with an optional reference is exposed. |
| CRC-32 | Gap | Only SHA-256 with an optional reference is exposed. |
| MD5 | Gap | Only SHA-256 with an optional reference is exposed. |
| SHA-1 | Gap | Only SHA-256 with an optional reference is exposed. |
| SHA-384 | Gap | Only SHA-256 with an optional reference is exposed. |
| SHA-512 | Gap | Only SHA-256 with an optional reference is exposed. |
| Hash progress | Gap | Only SHA-256 with an optional reference is exposed. |
| Hash cancellation | Gap | Only SHA-256 with an optional reference is exposed. |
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
| Custom CSS | Gap | HTML uses a fixed stylesheet. Only relative names are emitted. |
| Absolute path display | Gap | HTML uses a fixed stylesheet. Only relative names are emitted. |
| Metadata report | Ran | `metadata FILE` and `image convert FILE --out clean.png`. Check the destination. This does not inspect visible content. |
| Freshly encoded PNG | Ran | `metadata FILE` and `image convert FILE --out clean.png`. Check the destination. This does not inspect visible content. |
| Tag filter | Gap | No in-place modification of originals. |
| Open metadata links | Gap | No in-place modification of originals. |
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
| Arbitrary RGB and gray values | Gap | Fixed patterns only. |
| Gradient endpoints and angle | Gap | Fixed patterns only. |
| Line direction | Gap | Fixed patterns only. |
| Adjustable checker size | Gap | Fixed patterns only. |
| Motion speed | Gap | Fixed patterns only. |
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

The [public changelog](https://getsharex.com/changelog) has 121 dated headings from March 2010 through November 2026. Each link points to the original notes. The middle column counts HTML list entries, including nested choices, maintenance and section labels. A release can list the same action more than once. These counts stay separate from the option totals. Notes below summarize the user-facing differences by release, without claiming a separate proof for every historical change.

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
| [ShareX 13.7.0](https://getsharex.com/changelog#v13.7.0) | 36 | Process and title tokens and replacement color ran. Thumbnail click mapping, printer override and process statistics are gaps. |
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

The tables below cover 656 of the 2,135 list entries in 20 releases. Numbers follow the [public changelog](https://getsharex.com/changelog) in reading order within each release. Count a parent bullet before its children. A note marks a heading, dependency, retirement or other historical context. A row about a tool covers the named action only. The tables above give the command arguments, fixtures and remaining options. The same capability can recur across releases, so these counts are separate.

Ran **108** · Pending **169** · Gap **204** · Access **40** · Windows **23** · Note **112**

<details>
<summary>22.5.0 · 52 entries</summary>

[Original notes](https://getsharex.com/changelog#v22.5.0)

| # | Status | Mac action or difference |
| ---: | --- | --- |
| 1 | Note | OCR group |
| 2 | Pending | Local recognition ran with Apple Vision. No claim for the listed language count. |
| 3 | Gap | Clickable word outlines and preview zoom |
| 4 | Ran | Paragraph grouping, `text --paragraphs` |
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
| 16 | Ran | Lens border, `edit add magnify` with width |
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
| 42 | Ran | Animated crop via `video trim --crop`. Resizing during trim remains open. |
| 43 | Pending | Export dialog format coverage |
| 44 | Gap | Open QR links by modifier click |
| 45 | Pending | Video conversion estimates |
| 46 | Gap | Effect result ranking |
| 47 | Pending | Scaling of utility windows |
| 48 | Pending | Keyboard and screen reader navigation |
| 49 | Gap | Display diagnostics report |
| 50 | Gap | Clipboard goal chooser |
| 51 | Note | Runtime upgrade |
| 52 | Gap | Development release channel |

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
| 10 | Ran | Pen arrowheads via `edit add pen --heads end` |
| 11 | Ran | Rounded arrows via `edit add arrow --radius` |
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
| 2 | Ran | `image convert --lossless` for WebP. Separate compression effort remains open. |
| 3 | Note | Photo workspace group |
| 4 | Gap | Full translation coverage |
| 5 | Gap | Open layered workspace automatically |
| 6 | Gap | Open layered workspace from library |
| 7 | Windows | Explorer extension is Windows-specific |
| 8 | Gap | Custom title bar for photo documents |
| 9 | Ran | WebP via `image convert --lossless` |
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
| 26 | Ran | `pin open --hidden` |
| 27 | Ran | `overlay ruler` |
| 28 | Ran | `overlay pick` on file |
| 29 | Note | Image group |
| 30 | Ran | `cutout` |
| 31 | Ran | `icon` |
| 32 | Ran | `beautify` |
| 33 | Ran | `combine` |
| 34 | Ran | `compare` |
| 35 | Ran | `image convert` |
| 36 | Ran | `edit apply` |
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
| 52 | Ran | `hash --check` |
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
| 91 | Access | Vault.ooo service |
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
| 9 | Ran | Cursor stamp via `edit apply` |
| 10 | Gap | Blur behind spotlight |
| 11 | Gap | Double-click emoji chooser |
| 12 | Gap | Double-click image chooser |
| 13 | Gap | Hide all editor bars |
| 14 | Note | Step formats |
| 15 | Ran | Numeric steps via `edit add step` |
| 16 | Ran | Uppercase letters via `edit add step` |
| 17 | Ran | Lowercase letters via `edit add step` |
| 18 | Ran | Uppercase Roman via `edit add step` |
| 19 | Ran | Lowercase Roman via `edit add step` |
| 20 | Note | Label alignment |
| 21 | Pending | Left alignment in both tools |
| 22 | Pending | Centered alignment in both tools |
| 23 | Pending | Right alignment in both tools |
| 24 | Pending | Bold for both callouts and steps |
| 25 | Pending | Italic callouts |
| 26 | Gap | Switchable tails on steps and callouts |
| 27 | Gap | Save automatically on exit confirmation |
| 28 | Note | Stroke patterns |
| 29 | Ran | Solid stroke via `edit apply` |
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
| 2 | Ran | Picture mark via `edit apply` |
| 3 | Note | Arrow choices |
| 4 | Ran | Double head via `edit add pen --heads both` |
| 5 | Pending | Basic arrow style |
| 6 | Ran | Plain line via `edit apply` |
| 7 | Gap | Arrow preview menu |
| 8 | Ran | Starting number via `edit add step` |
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
| 23 | Gap | Editor-specific settings pane |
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
| 5 | Ran | Box via `edit apply` |
| 6 | Ran | Ellipse via `edit apply` |
| 7 | Ran | Line via `edit apply` |
| 8 | Ran | Arrow via `edit apply` |
| 9 | Ran | Pen via `edit apply` |
| 10 | Ran | Label via `edit apply` |
| 11 | Ran | Emoji via `edit add emoji` with platform glyphs |
| 12 | Ran | Callout via `edit apply` |
| 13 | Ran | Step via `edit apply` |
| 14 | Ran | Marker via `edit apply` |
| 15 | Ran | Erase via `edit apply` |
| 16 | Ran | Blur via `edit apply` |
| 17 | Ran | Pixelation via `edit apply` |
| 18 | Ran | Magnifier via `edit apply` |
| 19 | Ran | Spotlight via `edit apply` |
| 20 | Pending | Interactive crop |
| 21 | Ran | Remove strip via `edit add cut` |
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
| 47 | Ran | `pin open --hidden` |
| 48 | Ran | `uploader test` on loopback |
| 49 | Note | Editing shortcuts |
| 50 | Ran | `edit undo` |
| 51 | Ran | `edit redo` |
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
| 62 | Ran | `edit order` to back |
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
| 81 | Access | Configurable AI endpoint |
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
| 19 | Ran | Directory-only reports via `index --folders-only` |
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
| 14 | Ran | Details via `history show` |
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
| 8 | Ran | Pin path via `pin open --hidden` |
| 9 | Ran | File pin via `pin open --hidden` |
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
| 16 | Gap | Silent OCR notification setting |
| 17 | Pending | Notification suppression |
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
| 30 | Ran | `edit undo` and `edit redo` |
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
| 57 | Ran | Scale via `pin set --zoom` |
| 58 | Pending | Pin options popover |
| 59 | Ran | Close via `pin close` |
| 60 | Gap | Auto-hide toolbar rule |
| 61 | Note | Pin settings |
| 62 | Ran | Position via `pin set --x --y` |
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
| 85 | Ran | `codes make --size 257` |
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
