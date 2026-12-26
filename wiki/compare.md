# Comparing two pictures

## Forty independent pairs

**Before the review fixes, Compare found 67 of 75 intended changes, missed 8, reported 68 extra regions and gave 19 wrong descriptions.** All 30 changed pairs failed the exact check and showed a change. Six of the ten controls had an empty change list. The other four were two JPEG encodings and two noisy versions of a synthetic landscape.

The pairs combined status, totals, time, font, translation, theme, size, moved buttons, reordered and changed rows, chart values, dialogs and small marks. Three controls were identical, two changed PNG metadata and one added an opaque alpha channel. The other controls changed encoding or added noise. The review made these pairs independently of the original generator.

A target and a result can match once at 25% intersection over union. Each reported region uses the union of both markers in picture coordinates. A size change can frame the full picture. A chart update and a list reorder each count as one target. An insertion or removal and the resulting movement of later rows count separately. Wrong descriptions were checked by hand and include false movement, a color change claimed for new text and row changes presented as content entering or leaving view.

After the review fixes, Compare found 69 of 75 changes, missed 6, reported 64 extra regions and gave no wrong descriptions on these pairs. It found both text changes that a theme change had hidden. All 30 changed pairs still failed the exact check and showed a change. The six misses were chart-level descriptions. Each of those charts produced six separate bar regions. The other extra regions came from reordered rows, JPEG encoding and photo noise.

On all 40 pairs, ordinary Compare matched the pixel counts and similarity at `89688d9`. The reviewed `--check` also matched those pixel counts. `--check`, `--explain`, and a separate pass with tolerance, one named area and one skip kept their exact counts from before the review fixes.

A 5120 × 2880 dashboard pair reported 108,491 different pixels out of 14,745,600. The median of three warm file requests without export was 309 ms before and 308 ms after for `--check`, and 1.18 s before and 1.26 s after for `--explain`. Other work shared the M1 Max.

Offscreen Library checks used keys to select both pictures, open Compare and Changes, step in both directions, export with Command-E and Return, and leave with Escape. One change stayed at 1 of 1. A 200-mark pair displayed 64 of 64+ after Left and wrapped to the first change after Right. Both themes showed the gap next to an inserted row, and the view also held a 1024 × 680 picture beside a 357 × 237 copy.

The inserted and removed row reports each named Sunset Place and put the gap on the side without that row. File-based `since` found the same addition. A row with a sample email address kept its label out of the change list. A saved cover disabled text descriptions by capture ID and original path. Changing one pixel near a hard edge still returned `pass:false`, one different pixel and “Pixels differ near edges.”

Use `compare BEFORE AFTER --explain` for a short list of changes. Add `--out changes.png` to export a numbered pair. The list gives a box in each picture’s own pixels, measured from its top left. An added or removed row can have a zero-height box on the other picture. The window and PNG draw a line at that gap. A number in the PNG corresponds to the same one-based position in the list. The PNG contains both visible pictures, including skipped areas. Redact both pictures before sharing.

In the Library, select two pictures, choose Compare, then Changes. Use Left and Right to move between changes. Choose Divider to drag across the pictures again. Command-E opens the PNG path field. Escape closes the field or comparison.

## What the numbers mean

The existing `compare` and `compare --check` replies stay the same. An explanation starts with the exact check, including the supplied tolerance, skips and named areas. `pass` requires matching dimensions, at least one pixel compared and no differences. A whole page moving, a slight change to font smoothing or a different scale can still fail. `different` counts the original differences. `residual` counts pixels on the common grid after alignment and edge filtering. `smoothed` counts the pixels that filter left out. Those counts use different grids and do not add up to `different`.

Shatter looks for small distinctive patches that occur once on each side and measures their most common displacement. Stationary content can stay above a moved section. The comparison groups the remaining differences, including a band exposed by the move. The alignment fields record the pixel offset tried before text recognition reviews a movement caption. For a scale change, it draws the larger picture at the smaller size first. Nearby shades along contrasting edges can count as smoothing. This is an estimate. Flat or repeated shapes can lack distinctive patches. A second independent move, a scroll and a deleted row can be hard to tell apart. The list stops at 64 entries. When there are more, the reply reports `truncated` and the PNG says it shows the first 64.

When text can help, Shatter reads both visible pictures. It can name a changed total, a familiar status or a row with a clear label. Doubtful readings get a generic description. A private match or a truncated scan leaves names and values out of the change list. A reading that overlaps a place flagged for review cannot supply a name or value. Edited Library pictures, checked requests and requests with skipped areas use pixel descriptions. No source titles, raw readings or search index entries go into the change list. Use `--check --explain` to work only from pixels.

Compare and `since` check the Library edits again after reading both pictures and preparing the preview. If an edit changes during the read, the command returns `conflict`, discards the preview and leaves the destination untouched. Run the command again to compare the current pictures.

## Sixty generated pairs

The development resident compared 60 pairs of file images on an M1 Max. The first run used `compare A B --json` at `247d865`. The second used `compare A B --explain --json`. Every pair had different pixels. The five edge-smoothing pairs had no intended content changes.

| Five pairs each | Found before | Missed | False | Found after | Missed | False |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Button moved | 5 | 0 | 1 | 5 | 0 | 0 |
| Total changed, four pages also shifted | 5 | 4 | 100 | 9 | 0 | 0 |
| Button color | 5 | 0 | 0 | 5 | 0 | 0 |
| Row removed, following rows moved | 0 | 10 | 60 | 10 | 0 | 0 |
| Row inserted, following rows moved | 0 | 10 | 75 | 10 | 0 | 0 |
| Window size | 5 | 0 | 0 | 5 | 0 | 0 |
| Scale | 5 | 0 | 0 | 5 | 0 | 0 |
| Scrolled content and departing rows | 0 | 10 | 52 | 10 | 0 | 0 |
| Light and dark backgrounds | 5 | 0 | 0 | 5 | 0 | 0 |
| Blinking caret | 5 | 0 | 0 | 5 | 0 | 0 |
| Clock | 5 | 0 | 0 | 5 | 0 | 0 |
| Font smoothing | 0 | 0 | 35 | 0 | 0 | 0 |
| **Total** | **40** | **34** | **323** | **74** | **0** | **0** |

Each intended change has a rectangle enclosing both positions. A changed number uses its amount or changed digits. A row spans all three columns. A resize accepts the full frame or the exposed strip. Movement of the page or of following rows counts separately from a changed value or row. For a scroll the visible moving section and the portion leaving view each count once.

For each pair, match the old `boxes`, or the bounding rectangle of each new change’s two boxes, to those targets in descending order of overlap. Each target and result can be used once. A hit needs an intersection at least one quarter the area of the union. An unmatched result counts as false, including a correct fragment of a larger change. An unmatched target counts as missed. This measures how many useful regions someone must step through. It does not measure pixel accuracy or grade the wording. The earlier output correctly marked changed pixels in all 60 pairs. These are development examples used to tune the grouping, so the result cannot predict performance on new pictures.

### Picture recipe

Draw an 840 × 480 project list with the Mac system font. Use a heading, a clock at (676, 28), a total at (36, 76), a 104 × 36 button at (560, 74), and seven rows at y = 179 with columns at x = 36, 478 and 677. Use pitches of 34, 36, 38, 40 and 42 pixels, alternating light and dark. The row edit positions run from the second to the sixth row. The scrolling viewport starts at y = 166.

- Move the button by (0, 24), (−24, 0), (66, 12), (90, −14) or (−148, 0). For color alone change its green fill to five shades of blue.
- Change the total and shift the page by (0, 0), (4, 3), (−9, 7), (17, −7) or (−3, 2).
- Change width and height by (88, 0), (0, 40), (−78, 0), (40, 80) or (0, −18). For scale, draw at 2×, 1.5×, 1.25×, 2× dark or 0.75×.
- Scroll up by 27, 53, 85, 102 or 139 pixels. For the caret add a one- or two-pixel vertical stroke 19 pixels high. For the clock change one to four digits.
- For smoothing increase each intermediate gray channel by 2, 4, 6, 8 or 10 in the name column. Preserve solid ink and flat backgrounds.

### Timing and extra examples

One 5120 × 2880 pair with a changed total took 885 ms with the original command and 847 ms with `--explain`. Both counted 11,350 different pixels. These are single end-to-end command times on development builds with a warm resident, including recognition and omitting `--out`. The original command also produced its usual preview. Other builds shared the Mac.

Beyond the 60 pairs, doubling scale and changing a total together returned a scale change and the correct old and new amounts. An inserted label at double scale also left a separate change. A window enlarged by 10% on each axis with unchanged content in the overlap returned a resize. A solid rectangle moved 30 pixels right was found. A rectangle touching the left edge initially produced two extra fragments. Extending the match across adjacent rows or columns that move together gave one move on each edge of the frame. A separate color change at the left edge stayed visible. An invented address triggered the private scan and the description included no words from it.
