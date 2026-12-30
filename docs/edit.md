# The edit document

`edit.json` sits beside an untouched original. The window, the commands and agents all write the same document, and `render` is the only thing that draws it.

```json
{
  "version": 1,
  "crop": {"x": 0, "y": 0, "w": 1200, "h": 800},
  "marks": [
    {"id": "m1", "kind": "arrow", "x": 40, "y": 60, "x2": 300, "y2": 200, "color": "#FF3B30", "width": 6}
  ],
  "effects": [{"kind": "border", "size": 2, "color": "#000000"}],
  "backdrop": {"kind": "gradient", "colors": ["#1E1E2E", "#45475A"], "pad": 64, "radius": 12, "shadow": 0.4}
}
```

All positions are pixels of the original, origin at the top left, so cropping never moves a mark. When automatic placement needs extra room, the optional `outset` object records how many transparent pixels were added on each side (`left`, `top`, `right`, `bottom`). Marks still use the original origin and may have negative coordinates in that margin. A crop between pixels keeps only the whole pixels inside it. `marks` draw in order, first at the bottom. Then `crop`, then visible `cut` strips, then `effects` in order, then `backdrop`. `crop`, `effects` and `backdrop` may be absent. IDs are `m1`, `m2` and so on, never reused in a document. An unknown field or kind is refused by name.

### What survived Blur and Pixelate

On macOS 27.3 the accurate Vision reader found all five words in “Maple amber north river stone” at 14, 24, 48 and 96 pixels in Helvetica. The source was a 1640 × 568 white picture with black type. Each mark covered one row at 1.25 times its font size, rounded to whole pixels. Run `render ID --edit FILE --out NEW.png`, then `text NEW.png --accurate`. Count exact words per line, ignoring case, out of 20 across the four rows.

| Size in pixels | 2 | 4 | 6 | 8 | 12 | 16 | 24 | 32 | 48 | Default in 32116a7 | New default |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Blur | 20 | 15 | 14 | 10 | 10 | 4 | 0 | 0 | 0 | 10 | 0 |
| Pixelate | 20 | 11 | 10 | 9 | 4 | 2 | 0 | 0 | 0 | 0 | 0 |

Solid Redact left zero words. The earlier default Blur left both larger rows completely readable. A zero means this reader missed the words in this sample. Someone may still recognize the text or infer it from block averages. Use solid Redact to remove the original pixels.

### Canvas and crop

Choose Crop, then Rectangle, Ellipse or Freehand. Drag around what to keep and release. The last point of a freehand loop connects to the first automatically. A checkerboard shows the parts that will be transparent. **Remove crop** restores the full picture with its marks. Undo and Redo include the outline.

Use original pixel coordinates in `edit ID crop 20 30 400 280`, `edit ID crop ellipse 20 30 400 280` or `edit ID crop freehand '[[20,30],[420,30],[350,240],[70,310]]'`. For a longer path, pass `-` and pipe the array to standard input. Freehand accepts 3 to 4096 points. The frame encloses their outermost pixels. At crossings the fill alternates between inside and outside.

A second crop can narrow an ellipse or a freehand outline. The earlier outlines stay in `crop_masks` so the transparent corners stay clear. A crop with no visible intersection fails and leaves the picture as it was. Undo drops the latest cut. **Remove crop** clears the frame and its masks together.

The `edit.crop` request takes `{"crop":{"shape":"ellipse","x":20,"y":30,"w":400,"h":280}}` or `{"crop":{"shape":"freehand","points":[[20,30],[420,30],[350,240],[70,310]]}}`. Keep the shape on a four-point freehand loop to distinguish it from perspective correction. Use `{"crop":null}` to clear it. Marks are applied before the mask. Effects and the backdrop follow it.

To keep one mark inside the picture, use `edit ID add text --x 740 --y 480 --text "Review this" --fit`, `edit ID set m1 --text "Updated label" --fit` or `edit ID move m1 20 10 --fit`. The request field is `"fit":true`. It works with text, callouts, emoji and steps. Shatter measures the words, checks crop outlines and can wrap a wide label. When a short drag leaves the label on top of its tip, Shatter looks for room beside the tip. Changing the words keeps the tip anchored. If it cannot fit, the command returns `refused` and the editor keeps the draft open. Use `--fit` with coordinates. Word placement chooses its own position. Omit `--fit` for exact coordinates.

Use `edit ID move m1 20 10 --keep-tip --fit` to shift the words or number and keep the pointer on the same pixel. The request uses `"keep_tip":true` with one callout or step that has a tip. The default `edit.move` moves the whole mark. Moving a group carries its pointers along.

For a rectangular, ellipse or freehand crop, `edit ID show` reports `outside_crop` when layer bounds fall entirely outside the crop. A callout or numbered step with a visible pointer stays selectable even when its label is outside. Canvas selection skips only the listed IDs. Layers and commands can still address them. Removing the crop restores their original positions.

`settings set auto_grow_canvas true` lets new, moved, duplicated or changed marks extend an uncropped picture. The default is off. Shatter records the resulting margins in `outset` so reopening, sharing and undoing keep the same canvas. Each side can grow by up to 8192 pixels within the 128 megapixel limit. Moving back or clearing marks keeps that space. Undo restores the earlier size.

`edit ID insert below FILE` or `edit ID insert right FILE` takes a picture at its natural size and adds it along the current bottom or right edge, aligned left or top. This is an ordinary image mark with its own copy of the file. Clear a crop first. The request is `edit.insert` with `side` and `path`.

`edit ID pad` replaces the backdrop with `{"kind":"smart"}`. Shatter samples the most common corner color, measures uninterrupted margins in that color and extends each to match the widest. If no corners agree it uses transparency. `edit ID pad 40` (`edit.pad` with `pad:40`) brings each side up to at least 40 pixels. No pixels are removed.

`edit ID crop '{"points":[[80,30],[400,30],[460,310],[20,310]]}'` straightens a four-sided area. Supply original pixel corners clockwise from the top left. Marks are painted before correction. Hide or remove strip cuts before applying this crop. Text targeting uses original word boxes that intersect the crop. The editor shows the unwarped picture while you position marks and the straightened result for reading words. Use `edit ID crop clear` to return to the full picture.

Shatter removes unselected pixels before saving the original. A single ellipse or freehand capture sets `preserve_alpha: true` to keep marks inside the outline. Joined areas share a transparent canvas. In the editor, a mark can bridge the space between areas. Spotlight darkens only the visible pixels. Cuts, effects and the backdrop run after the marks, so a background can still fill transparent areas.

Use `shatter effects list --json` for one catalog of effect kinds, settings and defaults. Each effect is an object with a `kind`. An effect with `"enabled": false` stays in the sequence and is skipped during rendering, even if its image is missing. Saving a preset or edit still requires the image so it can be copied. Effect coordinates are measured from the top left of the image produced by the preceding step. Effects can change the rendered dimensions.

`levels` maps `black-point` and `white-point` from 0 to 1 and takes a `gamma` from 0.1 to 8. Keep the black point below the white point. Gamma above 1 lifts midtones. `auto-contrast` finds the lowest and highest visible RGB values and uses the same stretch for all three channels. Fully transparent pixels do not set the range.

`color-balance` shifts `red`, `green` and `blue` by up to 0.25 in either direction, with the strongest change in the midtones. `selective-color` applies those shifts close to a `source-color` within its `tolerance`. Both leave alpha intact.

`palette` maps shadows to `dark-color` and highlights to `light-color`. It uses two colors by default. Set `colors` from 2 to 16 to keep intermediate tones.

Curves use two to five ordered `[input, output]` points in 0–1, with first and last input at 0 and 1. Five points use the Core Image tone curve. Other counts use linear interpolation. Exposure uses `ev`. Vibrance and the photo filter use `amount`. The channel mixer takes three RGB weights per output channel. Lookup tables accept UTF-8 3D .cube files with sides 2–64 and an optional input domain. Match color takes a reference picture and matches channel means and spreads. Auto tone stretches sampled luminance, equalize redistributes it, and auto color balances channel means. HDR toning compresses highlights and lifts shadows on a single picture. Shadows and highlights also accepts separate strength and radius.

Gradient map takes two to sixteen ordered `[position, "#RRGGBB"]` stops from 0 to 1. Choose `reverse`, `srgb` or `linear-srgb` for `space`, and `normal`, `multiply`, `screen` or `overlay` for `blend`. In the editor, set each stop’s color and interior position, add or remove stops, and save the gradient as a named effect preset.

CRT draws scanlines with adjustable spacing and amount. Tile repeats the picture into rows and columns. Slice offsets horizontal bands with a seed. A multicolor border takes a list of colors, ordered from inside out. A pixelated border extends the edge pixels into blocks. Auto-crop padding keeps pixels up to the source edge. Particles can extend the canvas with `bleed`.

Both `watermark-text` and `watermark-image` accept `position` (top-left, top, top-right, left, center, right, bottom-left, bottom or bottom-right), `degrees` clockwise, `margin` in pixels and `opacity` from 0 to 1. Positions use the rotated bounds. The default unrotated text still uses the bottom-right baseline. Marks larger than the image clip at the canvas edges.

With a capture ID, `effects preview` and `effects apply` append the requested effects to the saved edit before the backdrop, without changing the edit. `effects sheet ID` uses a fresh render of the saved edit for every sample. An ordinary file path uses the file directly. Library paths follow the saved edit as described [below](#which-version-leaves-the-library).

Every effect accepts a `label` of up to 80 bytes and an optional `region:[x,y,width,height]`. The region uses whole pixels of the picture at that step, measured from the top left. Shatter runs the effect on the region and clips the result to it. An empty region list restores the whole picture.

Random watermark selects one picture. Scatter images places several. Both use a `seed` and read a `folder` of up to 32 regular pictures in filename order. The CLI resolves folder paths from the current directory. The folder must be outside the Shatter library and accessible to the resident. You can also give `assets:[{"path":"/absolute/picture.png"}]`. Saving an edit or preset copies the ordered assets, so the sequence stays the same when the source folder changes.

One chain can read up to 134,217,728 pixels across its starting picture and the distinct picture paths it uses, including color references. The starting picture and drawn layers still have their individual limit of 67,108,864 pixels and 32,768 pixels per side. A repeated path counts once, even across effects. Disabled effects and unchosen assets cost nothing. A larger set returns `refused` before decoding the picture that would exceed the limit.

Use `effects preset favorite NAME on`, `effects preset rename NAME NEW`, and `effects preset list --query WORDS --sort favorite`. Search ranks exact names before prefixes, then substrings and close spellings. `--sort recent` sorts presets by their last save when there is no query. `effects preset random SEED --favorites` chooses from favorites, and applying or adding effects with `--random SEED` chooses from all saved presets. The same seed and ordered set choose the same preset.

Run `effects batch FILE ... --folder DIR --preset NAME --preview FIRST.png` to render the first result without creating the batch folder. Then run the same command without `--preview`. A completed batch reports `first`. On the installed app, `--reveal --front` selects that result in Finder after the folder is published.

### Portable effect packages

`effects preset pack NAME FILE.shatter-effects` writes a version 1 UTF-8 JSON object. It contains `version:1`, the ordered `effects` array and an `assets` object. Each asset key is `asset-` followed by the 64 lowercase hex digits of its BLAKE3 digest. Values are standard padded base64. Every effect asset path is one of those keys and has no directory component. An asset used twice is stored once. Packages carry at most 32 effects, 32 assets and 12 MiB of decoded asset bytes. They carry picture bytes or 3D lookup table text.

`effects preset unpack NAME FILE.shatter-effects` validates the structure, references, digests and asset types before publishing under an unused preset name. It assigns the paths inside the receiving library. Add `--dry-run` to check a package without saving the preset. The receiving name, favorite and last-saved time are local.

Use `effects add ID --preset NAME` to append a saved sequence in one undoable edit. When an effect reads an image through `path`, Shatter copies it into the capture for saved edits and into its effects folder for presets. Previews can use the original asset. Workflows can append effects with a step such as `{"ask":"effect.add","preset":"Finish"}` before saving or sharing.

The CLI accepts a JSON object for `edit ID apply` and `render ID --edit`, and a JSON array for `--effects`. Give the JSON inline, a file path, `@PATH` or `-` for standard input. File and standard input reads are limited to 8 MiB for documents and 256 KiB for effect arrays. Relative image paths in `marks` and `effects` start in the directory where you ran the command, even when the JSON came from another directory.

Marks, backdrops and effects use the same `hex_color` check in `core/edit.blood`. Use `#RRGGBB` or `#RRGGBBAA` in either case. The last pair sets opacity from `00` (transparent) to `FF` (opaque).

Leave out the ID for a new mark. Shatter records `drawing:2` for the revised drawing rules and `drawing:3` for the stronger highlighter and outlined magnifier. Saved marks with IDs and no drawing number keep their earlier appearance. Keep IDs and drawing numbers when round-tripping a document. To add a copy of an older mark without its original ID, carry over its drawing number or use `drawing:1` if it had none.

The line width is `unit = max(2, round(min(w, h) / 200))`. Text and callouts use the shorter side divided by 30 with a 14 pixel minimum. Step diameters use 5.5% of the shorter side with a 24 pixel minimum. Both round to whole pixels. A new text mark uses white lettering on a dark plate. Set `color` to change the lettering and the plate will contrast with it. Give `fill` to choose the plate yourself or `outline:false` for bare lettering. Steps and callouts default to `#D52C24`. Consecutive highlighter strokes of the same color and opacity share one coat unless they have a shadow.

New blur marks use at least four line widths and one third of the marked height, up to the filter limit of 1024 pixels. A pixelate mark without a size uses blocks one third of the marked height, rounded up, with a minimum of 8 pixels. A single remaining row or column joins the preceding block. Redact and pixelate replace the covered pixels at full strength regardless of mark opacity. Pixelation retains block averages. Use Redact for secrets.

Edit and export replies name weak Blur or Pixelate marks in `warning` and `weak_filters`. Effect batches list the affected pictures in `warnings`. The editor displays the warning for a selected mark. On still pictures, Shatter uses the tallest word box that overlaps the mark when it has a reading of the original. For video, a rotated mark or a region without word boxes, it uses the marked height. It flags partial word coverage, low strength, narrow patches and reduced blur opacity. Text may still be recognizable by a person or inferred from the remaining image. Use solid Redact when the original pixels must be removed.

Every mark has `id` and `kind`, and may have `color` (default `#FF3B30` unless noted), `opacity` 0 to 1, `rotate` degrees, `shadow` true or false (default true for arrow, line, shapes, text and step), `locked` and `hidden`.

| Kind | Fields | Draws |
| --- | --- | --- |
| `rect` | `x y w h`, `width`, `fill`, `radius`, `dash` | A box, outlined, filled or both |
| `ellipse` | `x y w h`, `width`, `fill`, `dash` | An ellipse inside the box |
| `triangle`, `star`, `polygon` | `x y w h`, `width`, `fill`, `dash`. Star and polygon take `sides` (3–128) | An upright triangle, five-point star or hexagon by default |
| `polygon`, `freeform` | `points` as at least three `[x,y]` pairs, `width`, `fill`, `dash` | A closed outline joining vertices or a smooth closed stroke |
| `line` | `x y x2 y2`, `width`, `dash`, `bend` | A line. `bend` is `{x, y}`, a point it curves through |
| `arrow` | as `line`, `heads`: `end`, `start`, `both`, `radius` to round the head | Choose `style` tapered (default) or classic for a uniform shaft. Choose `head` filled (default), open, circle or diamond. Move its midpoint with `edit ID set MARK --bend '{"x":150,"y":80}'` |
| `pen` | `points` as `[[x, y], ...]`, `width`, `dash`, optional `heads` and `radius` as for arrow | A smoothed freehand stroke |
| `marker` | `points` or `x y w h`, `width` | A highlighter at 32% opacity on both light and dark pictures, default `#FFE600` |
| `text` | `x y`, `w`, `text`, `size`, `font`, `bold`, `italic`, `underline`, `align`, `fill`, `outline`, `vertical`, `colors` | Text on a contrasting plate, wrapped at `w` when given or at 24 times the font size |
| `callout` | as `text` with optional `h`, `radius` and `tail`. Each saved mark has a `tip` as `{x, y}`. Omit it on `edit.add` for automatic placement. Set `tail:false` to hide the pointer | A speech bubble pointing at `tip` |
| `step` | `x y`, `n`, `size`, `style`, `bold`, optional `tip` as `{x,y}` for a pointer (`tail:false` hides it) | A disc counting from the last step when `n` is omitted. Use `decimal` (default, zero allowed), `letters`, `lower-letters`, `roman` or `lower-roman`. Letters start at 1 and continue past Z. Roman numerals take 1–3999 |
| `redact` | `x y w h`, `color` default `#000000` | A solid cover. The way to hide something for certain |
| `pixelate` | `x y w h`, `size` | Coarse blocks, each a single average, with slight noise |
| `blur` | `x y w h`, `size` | A blur. For looks, not for secrets |
| `spotlight` | `x y w h`, `radius`, `shape`: `rect`, `ellipse`, `dim` 0 to 1 | Darkens everything else. Several share one dimming |
| `magnify` | `x y w h`, `to` as `{x, y}`, `zoom`, `width`, `shape` (`rect` or `ellipse`) | Set a positive width for a border in the mark color. A copy of the area centered on `to`. Use `zoom:1` to clone at the original size |
| `erase` | `x y w h` | Fills the area from the colors around its edge |
| `image` | `x y w h`, `path` | Another picture. The engine copies it in beside the original |
| `emoji` | `x y text`, `size` | Color emoji at the top left of a square, default size `14 * unit` |
| `cut` | `y h` or `x w`, `edge` | Remove whole rows or columns and join the sides. Use `straight` (default), `torn`, `sawtooth` or `waved` |
| `cursor` | `x y`, `size` | An arrow pointer |

For text or callouts, `--vertical` stacks upright characters. `--colors '["#153D6F","#C3326A"]'` fills lettering with a gradient along the text direction, with 2 to 32 colors.

Set a mark’s shadow with `--shadow-x 8 --shadow-y 12 --shadow-color "#153D6F60" --shadow-blur 4`. Positive offsets go right and down, up to 8192 pixels in either direction. Blur runs from 0 to 1024 pixels. Explicit `--shadow false` switches it off. Covers stay opaque.

Use `stickers add NAME PATH|ID` to keep an image up to 512 pixels per side in the sticker folder. `stickers list` returns its folder and paths. The editor’s Picture tool shows these stickers after you drag a rectangle. Enter a picture path and use Save sticker to keep it for reuse. A placed sticker becomes an ordinary image mark with its asset copied into the capture.

Arrow, line, rectangle and ellipse accept a string `note`, up to 240 bytes. Notes appear below the image in mark order, with a swatch from the mark, so no note covers the picture. Run `shatter describe edit.add` for the fields accepted by each mark.

Cuts use the original pixel coordinates of the strip, even after other cuts. Overlapping strips are removed once. Cuts apply across all layers and must leave some of the crop visible. Torn, sawtooth and waved cuts draw a seam over the remaining pixels.

`redact`, `pixelate`, `blur`, `spotlight`, `magnify` and `erase` act on the picture and every mark below them.

Use `edit ID add arrow --on-text WORDS` or `prepare --arrow WORDS --step WORDS` to place marks using the original picture's word boxes. An arrow starts on a clear side and ends just short of the words. Use both `--x` and `--y` to choose its start yourself. A step sits beside the words and scales with their height. Rectangles, ellipses and highlighters get padding where there is room. Marks avoid nearby marks and covers. If placement needs space past an original edge, Shatter adds a transparent margin. An existing crop limits automatic placement to the cropped area.

A visual mark uses the first match in reading order and prefers whole words when they match. Add `--match N` to use the Nth match (starting at 1) or `--match all` to mark them all. In a request, use `"on":{"text":"WORDS","match":2}` and for `prepare` use a top-level `"match":2`, which applies to both its arrow and step. Replies give the number of hits for each text-targeted mark kind in `matches`. The engine saves resolved marks as coordinates.

Use `edit ID duplicate MARK` (`edit.duplicate` with `mark_id`) to put a copy on top with a new ID, 12 pixels down and right. A cut copies in place. Use `edit ID clear` (`edit.clear`) to remove all marks together, keeping the crop, canvas margins, effects and backdrop. Unlock the affected marks first. Each command takes one undo.

Edit replies include the capture's `revision`, which increases whenever an edit is saved, including undo and redo. Requests that change edits can pass `if_revision` to refuse a stale change. `edit.show` with `if_revision` returns `unchanged: true` and skips the document when the revision still matches. Undo and redo remember up to 50 changes each and trim older entries to keep the history bounded.

## Private words

Text-targeted redact, pixelate and blur default to every occurrence. A pattern always covers every match. Use `--on-pattern email`, comma-separated kinds such as `email,phone` or `private` for all kinds. The reply gives a `counts` entry for each requested pattern, including zero. A wrapped value counts once and can have several boxes. Each row gets a separate cover. Neighboring words limit the extra padding.

| Pattern | What to look for |
| --- | --- |
| `email`, `phone`, `address` | Email, local and international numbers, and numbered streets with a recognized street type |
| `card`, `iban` | Card numbers with a Luhn check and international bank numbers with a modulo 97 check |
| `ssn`, `id` | US Social Security numbers, British National Insurance numbers and labeled identifiers such as passports |
| `ip`, `mac` | IPv4, IPv6 and six pairs of hexadecimal digits separated by colons or hyphens |
| `key`, `token`, `password` | Recognizable service prefixes, bearer tokens, token fields and passwords beside labels |
| `pem`, `cookie`, `url` | Private key blocks, cookie fields and web addresses including the query |

A labeled card or IBAN that fails its check may be a misread number. Shatter covers it and asks for review. An unlabeled number with a failed check can be flagged without a cover. A missing match stops `prepare` before export. Pattern edits use the original picture, including words under older marks. Inspect any text or pictures added as marks separately.

In the editor choose Redact, then Redact private words (`redact-private`). This sends `edit.add` with `{"kind":"redact","on":{"pattern":"private"}}` and the chosen color. Undo removes the group in one step. The editor reports the match count and outlines the places to check. The thick red outline follows **Previous place** (`review-previous`) and **Next place** (`review-next`). **Redact this place** (`redact-place`) applies a solid mark in the chosen color and advances to the next place. Each press gets its own Undo. **Finish review** (`review-done`) clears the outlines. An outline is only a warning. Exports include the actual marks.

```sh
shatter shot review.png --page Editor --do 'press tool-redact' --do 'press redact-private' --do 'wait Check 1 of 2' --do 'press review-next' --do 'press redact-place' --tree
```

Pattern replies give `warning` and `review` for doubtful places. Otherwise `advice` reminds you to check the whole picture. With `private`, each place has a `reason`, a plain-language `message` and a rectangle in the same picture pixels as the matches. A batch rectangle includes the one-based picture `index`, even on a no-match refusal. To cover a place by command, use its `x`, `y`, `w` and `h` with `edit ID add redact` on that same picture and revision. Only edit replies use original coordinates on an edited capture. The `text` and `look` commands see the rendered picture.

Use `text --on-pattern private` to add review boxes and counts to the usual transcript. It accepts the same formatting and `--out` options as `text`. Standard `look` includes recognized rows and codes alongside the review. Single-picture `prepare --redact private` reports the text read from the flattened export and warns that uncovered private words can remain.

The review checks for unusual strings, uncertain or clipped text, unmatched fields, possible continuations and ink outside the word boxes. On an edited picture the private review uses the current render. A change to the picture geometry, a limited ink scan or an unavailable reading can give `incomplete:true` and a whole-picture warning. Inspect the entire picture manually in that case. The editor leaves **Redact this place** off for that warning. A failed initial read returns an error. Always inspect the result, including both ends of every cover. Recognition can miss words without a warning.

## Which version leaves the library

An ID requests the saved edit. Text, codes and look use its visible pixels and report `edited:true` for an edited picture. Text also reports `redacted:true` when a solid cover is present. Coordinates refer to the rendered image. History search drops the earlier reading as soon as an edit is published. Only words from the visible result can match. History hides the source paths and labels for edited captures. Use `history show ID --original` only when the original is wanted.

An animation uses one edit document across the whole sequence. Crop, marks, effects and the backdrop apply to every frame. Use `export ID --out NAME.gif`, `.apng` or `.webp` to keep the motion. A still format such as PNG or JPEG uses the first frame. For another frame, use `video frame ID --index N --keep` or `video frame PATH --at SECONDS --out still.png`. Indexes start at zero for GIF, APNG and animated WebP. A kept Library frame records `frame_source`, `frame_index` and `frame_time`. Add `--if-unchanged VERSION` to a frame or sheet command with an ID to check the version shown in the preview. For a temporary animated PNG preview, call `history playback ID --if-unchanged VERSION` with the `image_version` from `history show ID`.

History marks a picture as edited while it has an edit document or an undo stack. After the last visible change is undone, `edit ID show` reports `edited:false` and Redo remains available. The Library still uses the rendered copy.

A replacement preview over a saved edit requires `render ID --edit DOCUMENT --original`. This lets the editor position marks before geometry effects. Export always uses the saved edit. Effects previews append effects to that edit. Updating it replaces the thumbnail, refreshes pins and dismisses the previous toast. A workflow checks earlier text against the visible edit. It keeps the reading when the words and requested match boxes agree and supersedes a reading that could reveal covered words.

The path of an original, render, preview or thumbnail in the library means the same as the capture ID once it has an edit. This also holds for links to it and for image marks. Files left in the trash are refused.

If the clipboard still holds the picture Shatter copied from this capture, an edit replaces it with the new render. Removing covers leaves the clipboard alone. Undo and redo refresh a tracked copy when they add covers and keep every existing cover.

The latest saved picture follows the edit by default. After about one second without another edit, Shatter replaces that file in one step, keeping its format, quality, creation and modification dates and Finder tags. Reset puts the original picture back. Export, copy, share and closing the editor finish pending updates. When quitting, Shatter starts pending updates for up to two seconds and retries unfinished ones at next launch. Use `edit ID flush` to finish immediately. A pending edit reports `saved_pending:true`.

Shatter only updates a file whose identity, size, modification time and SHA-256 match its last write. A moved, replaced or changed file stays untouched. An edit never creates a missing file. The command can update a protected destination when it makes the edit. Other callers get the path in `earlier_copy`, also returned when Shatter cannot verify or update the file or when `update_saved_copy` is off. Check for this field even on an unchanged `edit.show` reply. Copies already sent and separate exports stay independent.

## Videos

`video frame ID --at SECONDS --keep` adds the edited frame as an independent picture and returns its ID and `frame_time`. Its name rounds the time to milliseconds. Add `--if-revision N` to require the same video edit. An output path saves a frame outside the Library. The window keeps the movie, GIF and still export choices separately while the recording stays open.

A video uses the same version, marks, IDs, revision and undo history. Times are seconds in the original video. The start is inclusive and the end exclusive. Visual boundaries and edits to the timeline emit a new frame even when the source holds the same picture across the boundary. A visual mark without times lasts for the whole video. Coordinates refer to the upright original pixels before crop and zoom. A solid redact replaces those pixels before any resampling. Pixelation keeps coarse color information. Use redact for secrets.

```sh
shatter record start --sample --width 640 --duration 4 --fps 15 --clicks --no-controls --wait
shatter video render latest --preset demo --mark '{"kind":"redact","x":48,"y":40,"w":355,"h":115}' --out demo.mp4
shatter video edit latest add --preset demo --mark '{"kind":"redact","x":48,"y":40,"w":355,"h":115}'
shatter video edit latest show --json
shatter video edit latest set m3 --x 320 --from 1.2
shatter video edit latest remove m3
shatter video edit latest undo
shatter video render latest --max-duration 8 --width 960 --max-bytes 3000000 --out short.mp4
```

Use `video.edit` with `id`, `action` and an optional `if_revision`. The actions are `show`, `add` (a `mark`, `marks` array or preset), `set` (a `mark_id` and partial `mark`), `remove` (a `mark_id`), `undo`, `redo` and `reset`. The reply gives the document, events summary and playback plan. Each span gives its original `from` and `to`, playback `rate` and start in the output, `at`.

| Kind | Fields |
| --- | --- |
| trim, cut | `from to`. Keep one interval with trim. Remove intervals with cut. |
| speed | `from to rate`, from 0.1 to 32. Cuts win. Later speed marks take precedence where they overlap. |
| zoom | `from to x y zoom`, up to 12×. Use `--zooms` to make editable zooms at recorded clicks. |
| pointer | `size smooth`. Requires a recording made without a baked-in pointer. |
| redact, pixelate | `x y w h`, optional `from to`. Redact accepts `color`, always opaque. Pixelate accepts `size` of at least 8. |
| text, callout, step | Picture mark fields, including vertical type, gradient colors and step tips, plus optional `from to`. |
| arrow, line, pen | Picture mark fields, including arrow style, head and bend, plus optional `from to`. |
| rect, ellipse, triangle, polygon, star, freeform, emoji, cursor | Picture mark fields plus optional `from to`. |
| crop | `x y w h` in whole pixels. |
| backdrop | `style` is `gradient` or `solid`. Use picture backdrop `color colors pad radius shadow`. |
| audio | `volume` 0 to 1. Zero removes sound. |
| size | `width` caps the output at 16 to 4096 pixels. |

The drawing commands use the picture renderer for both movie posters and frames. Use `video edit ID add star --x 50 --y 60 --w 90 --h 90 --from 0.2 --to 0.8` for a timed star. All drawing marks accept per-mark shadows. Below-picture notes, image stamps, strip cuts and perspective crops belong to still pictures. A video cut removes time.

`video.render` takes a video `id` or absolute `path` and an `out` MP4 or MOV. It adds the same optional marks and presets to the saved edit for this export only. `demo` adds a backdrop, click zooms and a pointer when available. `pr` mutes, limits width to 960 and plays still stretches at double speed. `idle` can be `speed` or `cut`. Shatter samples picture changes about four times a second, leaving a quarter second at either end of stretches of at least 1.5 seconds. Check the ranges before removing quiet scenes with speech. `max_duration` speeds up the timeline as needed. `max_bytes` budgets the encoder and refuses an oversized result before publication. Alternatively, `bitrate` targets an average video rate of 32000 to 100000000 bits per second. Unedited MP4 recordings keep their encoded tracks on `record export` and `record start --out`. Edited recordings always render the saved changes. `mute`, `width` and `if_revision` also apply to that render only.

Use `from` and `to` in playback seconds on `video.render` to export a selection after timeline edits and before `max_duration`. The selection includes sound unless muted. Both `video.render` and `video.convert` accept `for` with `sharing` (H.264 quality 65), `editing` (ProRes 422, or 4444 for transparency, MOV only) or `archiving` (HEVC quality 90). The reply includes `codec`, `bit_depth` and an `explanation` for these choices, including on a dry run. For direct control, use `codec` with `h264`, `hevc`, `prores422` or `prores4444`. Only H.264 and HEVC take a `quality` from 0 to 100 in place of a bitrate or byte limit. H.264 outputs 8 bits. HEVC keeps 10 bits from deep sources. ProRes 422 writes 10-bit color and 4444 keeps alpha. For BT.2020 HDR sources, 10-bit HEVC and ProRes retain the PQ or HLG transfer function and any mastering display and content light metadata supplied by the video format. Sharing tone maps HDR to BT.709. Use `video info` to check `bit_depth`, `hdr` and `alpha`. For a choice of tone mapping curves, use `video convert FILE --tone-map hable --out standard.mp4`. ProRes checks the estimated size against 32 GiB and available disk space before encoding.

For a timeline with only trims and cuts, use `video render ID --lossless --out cut.mov` to copy the retained sections without encoding them. The start of every section must match a keyframe that can decode without the previous group of pictures. Shatter refuses a change to the requested interval, a visual mark, a sound change or a speed change. Use `video keyframes FILE` to find safe starts. A whole clip keeps all packets. Cuts keep only complete audio packets within each section. AAC packets keep their original bytes. Decoded AAC at a cut or join can differ from playing the original because the decoder carries state across packets. Up to 128 sections can be joined.

Use `video gif PATH --colors 32 --palette adaptive --dither ordered --out FILE.gif` for a shared palette sampled across the clip. `gray` uses evenly spaced grays. The color limit is 2–256 including room for transparency at 256. Use `--dither none` for flat fills. With no palette options the system encoder chooses colors per frame. The Export GIF bar cycles through automatic color, 128, 64 and 16 colors, 16 grays, and black and white. Dither switches ordered shading on or off. Size estimates use the export settings.

`video gif PATH` takes a movie file path. With a library video path it uses the saved edit and rounds timed covers and pixelated areas outward to cover whole GIF frames, including when a short mark falls between samples. Use `--from` and `--to` for a selection in playback seconds. If a timed cover is present, Shatter may reduce the width to fit the byte limit while preserving the sampling rate. Use `export ID --out FILE.gif` to export a whole edited recording by ID.

Screen recordings sample pointer positions, button-down changes and the app owning the front window. Fast clicks may coalesce between samples. After 150,000 changes the recording continues and the trace reports `truncated`. The trace stays with the private original and is included only in original backups. Older traces can still be read and may contain window IDs. Existing copies outside the library stay independent of video edits.

The video page starts muted. The playback slider changes only the preview. Press `player-sound` to mute or restore the previous level. Drag `player-volume` to set a percentage. Press `movie-full-size` to fill the window with the player and press Escape to return. Offscreen playback stays silent. Space toggles playback. Left and Right pause and step by the reciprocal of the reported frame rate. This is a time step on variable-rate footage. The strip shows twelve preview samples. The green handles select a playback range. Drag on the video with Redact, Pixelate, Arrow or Crop, or pick a spot for text or a zoom. The page converts the selection back to original time and pixels. Choose a zoom in the list or on its bar to move it, set its range or remove it. Trim, Cut and 2× use the selected range. All expands it again. `window tree` lists the controls, including `movie-demo`, `movie-pr`, `movie-edit-m3`, `move-zoom`, `movie-redact` and `movie-undo`. Use `window wait Playhead` for the finished preview.

Click the playhead time or either selection time to enter seconds, minutes and seconds, or hours, minutes and seconds. Return applies and Escape cancels. Press [ or ] to focus the start or end handle and use Left and Right to move it one frame. Plus and Minus zoom the strip around the playhead. Page Up and Page Down move through a zoomed clip. Press 0 or click the magnification to fit the whole clip. The strip and edit list use playback time. Select a timed edit to change its original times, including a removed section. Click the edit count and enter an ID such as m500 to jump to an edit. The video edit reply reports the source audio track count in `audio_tracks`.

```sh
shatter shot clip.png --page Editor --do 'press start-value' --do 'type 0.25' --do 'key enter' --do 'press timeline-in' --tree
```

Export starts with Default. On an unedited clip, Shatter checks the selection with `video trim --lossless --dry-run` and shows the keyframe and end time. Press `video-lossless` to accept those boundaries. This can include footage before the selection. Shatter never switches to that range automatically. For a saved edit, Shatter checks the exact selection with `video render --lossless --dry-run`. Trim and cut sections can be copied when each starts on a source keyframe and the ends are safe to decode. The export bar shows the source keyframes or the reason encoding is required.

Choose Default, Sharing, Editing or Archiving with `video-purpose-default`, `video-purpose-sharing`, `video-purpose-editing` or `video-purpose-archiving`. Each choice uses the explanation from `video render --for` with `--dry-run`. Editing takes a MOV path. Use MP4 for Sharing and Archiving. Enter a new absolute path in `video-out` and press `video-save`. A failed export keeps the path for correction.

## Picture editor

### Select and arrange marks

With Select active, drag from empty space around the marks you want. When zoomed in, hold Shift to drag a selection box. Shift-drag adds marks. Command-click a mark or layer to toggle it. Shift-click a layer for a range. Command-A selects every visible, unlocked mark. You can reach a callout through the empty corner of an ellipse. A painted edge or tip takes priority over a hollow interior.

Drag a selected mark to move the group. Hold Option to ignore guides. Arrow keys nudge the selection one pixel, or ten with Shift. Use **Align horizontal centers** to put step numbers in a column and **Space centers evenly down** to spread three or more between the first and last. The controls follow the view when rotated. Commands use the original picture axes.

```sh
shatter edit latest align m1,m2,m3 center-x --dry-run --json
shatter edit latest align m1,m2,m3 center-x
shatter edit latest align m1,m2,m3 space-y
shatter edit latest move m1,m4 24 -10
shatter edit latest duplicate m1,m4
shatter edit latest undo
```

Move, set, remove, duplicate and order accept comma-separated IDs. A request uses `"mark_ids":["m1","m4"]` in place of `"mark_id":"m1"`. Align uses `"ask":"edit.align"`, `mark_ids` and `alignment`. Choose `left`, `center-x`, `right`, `top`, `center-y`, `bottom`, `space-x` or `space-y`. Aligning a label leaves its pointer on the original target. Aligning a magnifier moves the lens and keeps the same source. Leave cut layers out of the alignment. A hidden, locked or missing mark stops a group move before any change is saved.

Each command creates at most one undo entry. Reordering keeps the selected marks in their original order. Duplicating steps continues from the highest number, even after the layers move. Select a step and use **Number** to set its value. Choose digits, uppercase or lowercase letters, or uppercase or lowercase Roman numerals. A new step continues from the highest numbered step in its style. `edit latest show` includes the displayed labels in `step_labels`.

To select by ID, click the layer count, type `1,3,5` and press Return. To drive the same controls offscreen, target a capture with the marks in this example. These steps change the saved edit.

```sh
shatter shot arranged.png --page editor --id latest --tree \
  --do 'press layer-m1' --do 'press --shift layer-m3' \
  --do 'press align-center-x' --do 'press align-space-y'
```

Use `window scroll 200 layer-list` to scroll the layer list separately. Put `--command`, `--shift`, `--option` or `--control` before a press, drag, trace, click or double-click target to hold modifiers just for that gesture.

### Draw and edit

Press Q for Callout or S for Step. Drag from the words or number to the target. Click to place a callout with an automatic tip in the editor or to place a step without a tip. With Select active, drag the label to move it, pull the tip to redirect it or drag the line between them to move both. Arrow keys on a single label keep its tip fixed.

To change words before capture, double-click them with Select or use `overlay edit-text N`. Return applies a change to the existing mark. Escape leaves the original in place. A text field has its own typing undo history. After Return, one Undo restores the previous words, style and position. A row of emoji is measured and resized as a whole.

Draw with Pen, Marker or Freeform from the first press through release. Returning to the starting point keeps the loop. A new stroke can start over a previous one. Choose Select to move a mark. Shatter keeps long strokes within 4,096 points by thinning earlier points as the stroke grows.

Text and Callout preview the pending words on the picture. Return, changing tools, switching pages and copying the picture finish a label. Escape discards the draft. Choosing another layer commits the change first. Each label is one edit. When text is selected in the field, Command–C copies that selection.

The editor carries the displayed picture version into actions that use its pixels. If another window or command changes the picture, reopen it before copying or saving. A solid cover in an overlap follows the corresponding pixels in a stitched page even when a different frame supplies that part of the page.

Open the editor menu beside Export or right-click the canvas. A right-click on a mark selects it. Choose Arrange tools for layout, automatic window fitting and optional right-click removal. Drag the toolbar grip to any edge. Lock toolbar holds it in place. Use the arrows to reorder buttons, Group with the tool above to share a button, and Separate tools to undo the grouping. Reset toolbar restores the original edge, size and groups. Backslash hides and restores both tools and inspector. Shift-R rotates the view a quarter turn clockwise. Exports stay upright. Drag with the middle button to pan a zoomed picture.

Click a number to type its value. Return applies it, Tab applies it and moves focus, and Escape cancels. Use a period or comma for decimals. For example, use `shatter shot zoom.png --page editor --do 'press view-value' --do 'type 800' --do 'key enter'` for 800% zoom. The other fields are `width-value`, `size-value`, `zoom-value` for Magnify, `pad-value`, `radius-value` and `shadow-value` in percent. The layer list scrolls separately from tool options. Its IDs match the edit document. Use `press layer-m3` for a visible row. To reach a distant row, click the layer count and type its ID with `--do 'press go-to-layer' --do 'type m3' --do 'key enter'`.

Choose a drawing tool with its shortcut or press Return on its button. On a picture or video, use the arrow keys to move the crosshair and hold Shift for ten points at a time. Return sets the start, then Return finishes at the new position. For a single point, press Return twice without moving. Escape cancels an unfinished mark. Tab leaves the canvas without applying it. In the folder viewer, Shift and the arrow keys pan a zoomed picture.

Use Shapes for rectangle, ellipse, triangle, polygon, star and freeform. Select a line or arrow and drag its middle handle to bend it. Arrow offers two shafts and four heads. Select a text or callout layer, then its font to search installed families. Command-D or Control-D duplicates a selected mark. Shift-Delete clears marks in one undo. Home, End, Page Up and Page Down move a mark to the front, back, up and down.

Choose Shortcuts in the editor menu and press either slot beside an action to record a key. Escape cancels. In the command, read the default table from the `initial` field of `settings get editor_shortcuts --json`. The `value` object overrides those defaults. Give each action zero, one or two keys. Use modifier names in the order `cmd+ctrl+alt+shift+`, omitting any that are unused. A duplicate key refuses the whole change and names both actions. Reopen the editor after a command changes settings.

```sh
shatter settings set editor_shortcuts '{"arrow":["a","9"],"duplicate":["cmd+d","ctrl+d"]}'
shatter settings apply '{"editor_groups":[["select"],["arrow","line"],["hand"]],"editor_edge":"top","editor_compact":true}'
shatter shot shapes.png --page editor --do 'press group-1' --tree
shatter settings set editor_shortcuts '{}'
```

Each inner array in `editor_groups` shares a button. Unlisted tools follow individually. `editor_locked`, `editor_auto_fit` and `editor_right_delete` default to false. Use `window press arrange-tools` and `window press reset-tools` with the toolbar unlocked to restore the default layout.

## Reading words

Choose Words in a Library preview, or Read and correct words in the editor menu. Click a box or drag through several boxes to copy their recognized lines. In the transcript, Up and Down move by line. Hold Shift to extend the selection and press Command-C to copy it. The transcript shows the selected lines and has a correction button beside each one. Edit the line in its row, then press Return to save or Escape to cancel. Saving a correction updates Library search. Use the restore button beside a corrected line to bring back the recognized words. Editing the picture clears its reading and corrections. Open Words again to read the visible edit.

Under **Copy as**, Words selects Text, Code or Table from the picture. Change the choice with `words-shape-text`, `words-shape-code` or `words-shape-table`. Text follows columns, joins wrapped lines and keeps lists. Code uses spaces for indentation. Table uses tabs between cells and keeps blank cells where it finds aligned columns. A red underline and **Check** flag a doubtful reading. Compare the copy with the picture before using it. Missing words and punctuation can go unmarked.

`text view --shape auto` returns the proposal in `copy.text`. Each entry in `copy.lines` refers to the original one-based `line`, even when the copy order changes. `doubtful` lists the word numbers to check on that line, starting at one. Use that original line number and the current `reading` token for corrections. Omit `--shape` on `text view`, `text copy` or `text FILE` to keep the original layout.

Search and Translate appear when their address templates are set in Settings under Words. Press the action to preview the full address and press Open to confirm it. Codes offer the same preview for HTTP and HTTPS addresses. Make QR code fits the generated picture to the preview. Copy QR copies that size.

```sh
shatter text view latest --shape auto --json
shatter text copy latest --shape auto --pasteboard proof
shatter text FILE --shape table --plain --out rows.txt
shatter text correct latest 1 'Corrected words'
shatter text correct latest 1 --restore
shatter text copy latest --lines 1,3 --pasteboard proof
shatter text link search 'Corrected words' --json
```
