# What a paste or drop receives

These are AppKit measurements with synthetic files on named pasteboards for [#83](https://github.com/wlkr-si/shatter/issues/83). Each column is a reader asking for its first supported type in the order shown below. A real app may choose differently, ignore resolution or accept only the first item.

## Copy

**Copy Last Capture** in the menu bar and the optional shortcut copy the newest Library entry without opening the Library. Pictures and recordings include saved edits. `shatter tray press copy-last --json` and `shatter keys press copy-last --json` return the capture ID and pasteboard change count. Append `--pasteboard NAME` to use a named board. A dry run reports the chosen ID and leaves the pasteboard alone.

These measurements predate the animated edit support in 0.0.8. Each cell shows the choice at `4c71b0f` → the new choice. A single value stayed the same. File means a file URL, text means plain UTF-8, and – means no requested type. The video and selection rows start with the CLI, which previously refused both. Library Copy previously sent the movie path as text.

| Kind | Chat and mail | Documents | Web editors | Code and terminals | Finder | Design tools | Spreadsheets |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 2× picture | PNG | PNG → TIFF | PNG | – | File | PNG → TIFF | – |
| Covered picture | PNG | PNG → TIFF | PNG | – | File | PNG → TIFF | – |
| Movie | – → MP4 | – → File | – → File | – | – → File | – | – |
| Animated GIF | PNG → GIF | PNG → File | PNG → GIF | – | File | PNG → – | – |
| Words with a tab and a line break | Text | Text | Text | Text | – | – | Text → TSV |
| Two-column table | Text | Text | Text | Text | – | – | Text → TSV |
| Color | Text | Text | Text | Text | – | – → Color | Text |
| Shared link | Text → URL | Text → URL | Text → URL | Text | – | – | Text |
| Covered picture, GIF, movie | – → PNG, GIF, MP4 | – → TIFF, File, File | – → PNG, GIF, File | – | – → 3 files | – → TIFF | – |

- The transparent 320 × 180 picture previously measured 320 × 180 points in sRGB. The new PNG (2,013 bytes) and TIFF (2,458 bytes) both measured 160 × 90 points with all 320 × 180 pixels, a transparent corner and Display P3. A 144 DPI import also kept this size after editing. A receiving app that ignores DPI can use the full pixels.
- The covered copy kept the editor’s sRGB output. PNG (1,746 bytes), TIFF (5,174 bytes) and the separate file all measured 160 × 90 points. Every pixel in the formerly red 101 × 111 area was opaque black. Previously both picture files used an app name and random identifier under the home folder. The new files use Screenshot or Recording, time and an ordinal for a selection. The fixture title, home path and app name were absent from the offered bytes and file URLs.
- A 160 × 90 GIF changed from one still frame to four 250 ms frames (10,481 bytes). Removing an inserted private comment reproduced the clean GIF byte for byte. A covered GIF offered only a flattened PNG and TIFF plus the PNG file. An animation has no competing still for an image-only reader to select. The MP4 held six 640 × 360 frames in one second. Encoded size varied from 20,112 to 25,599 bytes. The 64 MiB writer budget is shared. A large file can arrive by URL alone.
- Tabs and newlines survived in plain text and TSV. The fixture receipt yielded nine rows with two columns in table mode. The native color decoded as opaque sRGB (231, 229, 224) and plain text stayed `#E7E5E0`. A loopback share returned HTTP 201 and its link matched both URL and text. A pre-upload prediction can also carry a temporary receipt type for withdrawal.

While the same resident owns a copy, adding a cover can refresh that picture on its board. Removing a cover on another picture leaves the already covered file in the selection. A new resident discards clipboard tracking at startup. Copy again after editing across a restart. A file already dropped or pasted elsewhere is independent.

### Animated pictures in 0.0.8

A GIF with an arrow or a crop offers the rendered GIF and a file URL. Edited animated PNG and WebP offer animated PNG and a file URL. `clipboard read` uses the offered image type for the first matching item. A Mac can synthesize TIFF for a GIF even when the app offers only GIF data. Choosing that TIFF loses every frame after the first.

On a named Mac pasteboard, edited GIF, animated PNG and WebP each kept the three delays of 170, 430 and 920 ms and three plays. Every frame retained the transparent margin and the opaque arrow over it. The GIF readback matched all three decoded frames. The animated PNG readback also matched the exported bytes.

## Drag

The Library used a promise that required the resident to be alive at delivery. The corner preview used the source URL directly. A named drop of the picture, covered picture, GIF and movie now has four file URLs in order. Each item offers `public.file-url` and `public.url` for the same finished file. The first three readers and Finder picked the file. The other readers found no supported type. In a physical Library drag Rune also sets empty text on the first item to suppress path text. Words, tables, colors and shared links have Copy actions only.

Files are ready before handoff. For a slow Library selection wait for “Files ready. Drag the same selection again.” Releasing the first gesture over the tile keeps the Library open. A ready drop whose files disappeared is prepared again. Preview drags stop if released before preparation finishes. Startup and later drags sweep temporary drops older than a day. The Library renews that day when it starts the drag. A confirmed replacement on the same board releases previous clipboard files. See [request limits](../wiki/requests.md).

## Repeat on a private board

In an isolated development Library, set `pic`, `mark`, `gif`, `movie` and `words` to capture IDs. For the words use `tools/dev import examples/receipt.png --json` and `tools/dev text view "$words" --json`. Run one write at a time, then run the reader below. For the link use an existing loopback share receipt.

```sh
b=si.fixture83.repeat
tools/dev clipboard write "$pic" --pasteboard "$b" --json
tools/dev clipboard write "$mark" "$gif" "$movie" --pasteboard "$b" --json
tools/dev clipboard drag "$pic" "$mark" "$gif" "$movie" --pasteboard "$b" --json
tools/dev toast show "$mark" --json
tools/dev toast press drag --pasteboard "$b" --json
tools/dev toast press close --json
tools/dev text copy "$words" --first 1 --last 3 --pasteboard "$b" --json
tools/dev text copy "$words" --shape table --pasteboard "$b" --json
tools/dev clipboard write --text $'Name\tAmount\nTea\t12' --pasteboard "$b" --json
tools/dev color copy 10 10 --path examples/receipt.png --pasteboard "$b" --json
tools/dev share finish "$receipt" --after copy --pasteboard "$b" --json
tools/dev clipboard view --pasteboard "$b" --json
```

This scratch reader prints the choices in table order, then the offered types, byte counts and still picture sizes.

```sh
tools/slot swift - <<'SWIFT'
import AppKit
let board = NSPasteboard(name: .init("si.fixture83.repeat"))
let prefs = [
  "public.mpeg-4 com.compuserve.gif public.png public.file-url public.url public.utf8-plain-text",
  "public.tiff public.png public.file-url public.url public.utf8-plain-text",
  "com.compuserve.gif public.png public.file-url public.url public.utf8-plain-text",
  "public.utf8-plain-text", "public.file-url",
  "com.apple.cocoa.pasteboard.color public.tiff public.png",
  "public.utf8-tab-separated-values-text public.utf8-plain-text"
]
for item in board.pasteboardItems ?? [] {
  print(prefs.map { order in
    let types = order.split(separator: " ").map { NSPasteboard.PasteboardType(String($0)) }
    return item.availableType(from: types)?.rawValue ?? "–"
  })
  for type in item.types {
    guard let data = item.data(forType: type) else { continue }
    print(type.rawValue, data.count)
    if type == .png || type == .tiff, let picture = NSImage(data: data) {
      print(picture.size, picture.representations.first?.pixelsWide ?? 0)
    }
  }
}
SWIFT
```

Run `tools/dev clipboard drag "$mark" "$gif" "$movie" --json` without a board to get finished drop paths. Stop the development resident and open those files with a file reader. Physical drag tracking, cancellation and which format an installed destination selects still need a live check.
