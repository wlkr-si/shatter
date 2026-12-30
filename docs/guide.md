# Shatter guide

## Install Shatter

On an Apple silicon Mac with macOS 15 or later, [download Shatter](https://wlkr.si/shatter), open the disk image and drag Shatter to **Applications**. Eject the disk image and open Shatter from Applications. The broken bone in the menu bar opens the capture menu.

If you use Homebrew, this installs the same app and adds the `shatter` command.

```sh
brew install --cask wlkr-si/tap/shatter
```

The [latest release](https://github.com/wlkr-si/shatter/releases/latest) includes notes and checksums. To update, quit Shatter and replace it in Applications, or run `brew upgrade --cask wlkr-si/tap/shatter` if you installed it with Homebrew. Reopen Shatter from Applications.

## Take a picture

Press **Command–Shift–2**, let go of the keys and drag around what you need. Release the mouse or trackpad to take the picture. You can also choose **Capture Area** in the menu bar or **Capture → Area** in the Library. Shatter keeps the capture in the Library. By default it also copies it and saves a file in Pictures → Shatter. Drag the corner preview into another app, or choose **Edit**, **Copy**, **Pin** or **Close**.

![Capture preview with its four actions](pictures/toast.png)

Already copied something else? Choose **Copy Last Capture** in the menu bar to get your newest picture or recording back, including saved edits. You can assign **Copy last capture shortcut** in Settings. The shortcut starts empty.

Hold **Command** as you release to adjust the selection or mark it up. Press **Return** when it’s ready. To keep selections open by default, set **When I let go** to **Let me adjust it** in Settings.

### Capture a window

Press **Command–Shift–2** and point at a window. A floating panel gets its own outline. Click once to capture it.

![A chat panel outlined over a dashboard](pictures/window.webp)

Want the chart behind the panel? Press **W** to reveal the next window under the pointer. **Shift–W** steps back. Move anywhere inside the revealed window and drag around the chart, or press **Return** for the whole window. **Command–C** copies it.

![The same dashboard with the covered chart revealed](pictures/reveal.webp)

Choose **Capture Window** in the menu bar or **Capture → Window** in the Library to always take a whole window, even if part of it is offscreen. Click the one you want. You can set **Capture window shortcut** in Settings. It starts empty.

### Point something out

Press **A** before or during the drag. When you let go, the selection stays open with Arrow ready. Drag from the tail to the tip. Hold **Shift** to keep it straight. Pick another tool under **Mark up** or press **M** and swipe to highlight. Hold **Shift** for a straight highlight or **Control** for a filled rectangle.

![The Mark up menu over a dashboard](pictures/markup.png)

Press **Q** and drag from an empty spot to the detail you want to explain. Type the words and press **Return**. To number a sequence, press **S** and drag from each number to its target. Click for a number on its own. These gestures work during capture and in the editor.

Press **V** and drag the words or number to move it without losing the target. Drag the tip to point somewhere else, or drag the line between them to move both together.

For plain text, press **T** and click to write. **Shift–Return** starts a new line. **Return** places the words and **Escape** cancels the edit. Use **P** for Pen, **B** for Blur and **I** for Pixelate.

To fix a typo, press **V** and double-click the words. You can also select a label and press **T**. Type to replace it or click inside to change one word. The label stays in its layer and a callout keeps pointing to the same spot.

Hold **Option** and drag to move a mark while another drawing tool is active. Pull an end to redirect an arrow. Press the **comma** key to change the selected mark’s color or weight. The highlighter remembers its own color and weight.

![An arrow selected by its endpoints with the color and weight controls open](pictures/move-arrow.png)

The arrow keys nudge a selected mark. Hold **Shift** for ten points. **Delete** removes it. **Command–Z** undoes the change and **Shift–Command–Z** brings it back. Press **Return** to take the picture. You can keep editing the marks in the Library.

### Capture a shape or several areas

To trim empty space, select a rectangle with a plain margin on every side. Before drawing on it, press **Shift–Q** to fit the selection to its contents. Press it again to restore the rectangle.

For an irregular shape, press **F** before dragging. Trace the outline and let go to close it. Use **O** for an ellipse or **D** for a rectangle. PNG keeps the space outside the outline transparent.

![Freehand selection around three bars in the example chart](pictures/freehand.png)

Hold **Command** as you release to adjust the outline. Press **V** and drag inside to move it. Pull a white handle or any side of a rectangle to resize, even with a mark selected. A thin strip has four handles spaced away from its center, so you can still grab it. **Control** and the arrow keys adjust the lower right. **Option** and the arrow keys adjust the upper left. Hold **Shift** for ten points at a time. Press **Delete** during a drag to cancel that change. If the toolbar is in the way, press **Backslash** to hide or show it.

To capture two parts of the screen, hold **Command** as you finish the first. Press **+** and draw the second. Press **V** and click inside either area to adjust it. Use **1** through **9** to reach an area hidden behind another. The number beside the dimensions shows which area is active. Press **−** to remove that area.

Press **J** to keep the areas together with transparent gaps. In the editor, draw an arrow between areas or put a label in a gap. Step numbers follow the order you drew them in. Press **K** to make separate pictures in the order you selected the areas. Steps start at 1 in each picture. Press **Return** to finish.

To redraw an existing selection by hand, press **F** and trace the new outline. **Escape** or **Delete** during the drag restores the previous selection and marks. After release, **Command–Z** brings them back. This also works if you start a new rectangle by accident.

Press **L** in the next selection to bring the areas back for adjustment. **Capture Last Area** repeats a single or joined selection, including its solid covers and pixelation. Use **L** for separate pictures. Adding a label, arrow or step in the editor leaves the selection available. If you crop the picture or change a cover, undo that edit or select again. Check the covers before sharing if the content moved.

![Grouped selection buttons under a selected part of the example chat](pictures/overlay.png)

For a long page, choose **Capture Scrolling Area**, select the area, scroll and stop. Check the join in the resulting picture. With ordered files, run `shatter stitch first.png second.png --dry-run --json` to inspect frame states, then use `--out page.png` in place of `--dry-run` to save the join.

![The saved page alongside Shatter's list of joined frames](pictures/scroll.png)

## Find and read a capture

Drag a picture or video onto the **Library** to import a copy. If you start dragging a capture out and change your mind, drop it back in the grid. Drop a local folder to preview a picture and see how many are new. Use the arrows to browse, then choose **Import** or press **Escape** to cancel. Shatter skips unchanged files you already imported from that folder.

While typing in Search, use **↓** and **↑** to highlight a suggestion, **Return** to apply it or **Escape** to dismiss the list. If an edit takes the selected capture out of your results, it stays in view under **Just edited** until you change your search or filters.

Use the **Library** search to find names, apps, tags, words or codes. Try `tag:work yesterday` or `kind:video last week`. Press **Space** to preview a capture or **Return** to open it. Switch to **List** to choose and resize columns.

Select several pictures, press **Space** and use **←** and **→** to check them in selection order. Press **Escape** to return to the same group. **Command–S** saves the group. If only some files could be saved, fix the problem and try again. Shatter skips the copies that succeeded.

Use **1** for actual size and **Command–0** to fit the whole picture. These shortcuts work in the editor and when browsing a folder, too.

![List view in a Library seeded with 5,000 example captures](pictures/library-list.webp)

![Searching the same Library for the two dashboard pictures](pictures/library-search.webp)

In a picture preview, open **Words**. Select lines to copy them, or correct a line and press **Return**. Check copied code against the picture, especially punctuation and indentation. All six programming pictures in the [unseen set](../wiki/words.md) needed corrections. Set **Word search address** or **Word translation address** under **Advanced** in Settings to show Search or Translate. Words shows the address before you open it.

![Words with a line selected on a sample receipt](pictures/words.webp)

Choose **Make QR code** to turn the text into a code. If you change the text, choose **Make code** to refresh the preview before **Copy QR**. You can also copy the contents of a detected code directly.

Select the **Before** picture first, then **After**, and choose **Compare**. Drag the divider to see more of either picture. **Swap** reverses the two sides.

Choose **Changes** and use the arrow keys to step through the differences. For a report about one change, turn on **This change only**. **Mark up** keeps a numbered comparison in the Library and opens it in the editor. **Export** writes a PNG with the same choice. **Compare cutout** compares one picture with its extracted foreground.

![Divider across the old and new versions of a sample dashboard](pictures/compare.png)

![Changes lists the changed dashboard heading alongside both pictures](pictures/changes.webp)

With one picture selected, open **Compare cutout** and choose **Keep cutout** to save the subject as a new transparent picture. The original stays in the Library.

### Join or resize pictures

Select pictures in the order you want. Choose **Join**, then **Top to bottom**, **Side by side** or **Stitch overlaps**. Use the last option for overlapping views of a scrolling page.

Click a picture to select it. Use the arrows beside it to move it or **×** to leave it out. Keep at least two pictures. **⌘Z** undoes a change and **⇧⌘Z** redoes it. Canceling the join brings back your original selection.

Picked the wrong screenshot? Press **R** or choose **Replace**. Use **Add after** for a missing step. Preview the choices with the arrow keys, then press **Return** to use one or **Escape** to go back. The order, layout and frame time stay in place.

Choose **All pictures** to look outside a search or tag. Shatter does this for you if every match is already in the join. Use **Page Up**, **Page Down**, **Home** or **End** to move through long lists.

![Choosing another screenshot for the second frame of an animation](pictures/replace.webp)

Check the assembled page and its dimensions, then choose **Join**. Shatter selects the result so you can press **⌘C** straight away. Your originals, search and filters stay in place. If the result falls outside your search, it appears under **Just joined** until you change the search or filters.

![Five overlapping captures assembled into one tall page](pictures/stitch.webp)

If two pictures don’t line up, Shatter shows them side by side. A suggestion marked **Fits both pictures** overlaps both in order. Choose **Insert** to preview it between them.

![Shatter finds the missing third page between two views of a scrolling page](pictures/repair.webp)

To show a change, select the earlier picture first. Choose **Join → Animated GIF**. Each picture contributes one frame, including its edits. The first sets the canvas size. Choose a frame time and press **Space** to play or pause. Step with **←** and **→**. Press **Delete** to leave out the frame on display. The other frames keep their order and timing. Click **Create GIF** when the loop looks right.

![Two versions of a dashboard set to alternate every 1.2 seconds](pictures/loop.webp)

From a command, run `shatter history join FIRST_ID SECOND_ID --mode gif --delay-ms 1200 --json`. Without a delay each frame lasts 800 ms.

Open an animation in the Library or select it and press **Space**. Drag the slider in a longer clip, or press **,** and **.** to step one frame at a time. **Keep frame** opens a new picture in the editor at full resolution, including any marks. To get back to that frame, open the still’s **Details** and choose **Open source**.

Choose **Edit all frames** to put an arrow on the whole animation. Copy it or export to GIF, animated PNG or WebP to keep it moving. An ordinary PNG export saves the first frame.

From a command, `shatter video frame ID --index 1 --keep --json` keeps the second frame. Use `--out second.png` in place of `--keep` to save a file.

Choose **Resize** to save smaller copies. Enter the longest side in pixels, choose PNG, JPEG or WebP and check the proposed folder. A small picture keeps its size. Shatter writes the copies to a new folder and leaves the originals alone. If a selected picture changes, reopen Resize to review it again.

For an exact canvas, use `shatter resize first.png second.png --width 800 --height 600 --mode fit --folder output --dry-run --json`. Use `fill` to crop to the center or `stretch` to change proportions. Remove `--dry-run` to write the files.

To check a page against a named reference, use `shatter compare approved.png current.png --check --skip 1100 0 100 80 --area chart 400 200 400 200 --out diff.png --json`. This ignores a clock in the top right. The result gives `pass:true` when at least one pixel was compared and none differed beyond the tolerance. Read `pass` even when the command succeeds. The optional output marks the differences. Omit `--check` for a preview, boxes and word changes. These options also work with `since ID`.

Repeat `--area NAME X Y W H` to count changes in up to 32 rectangles, in pixels from the top left. Each changed area gets its own count, even where areas overlap. The overall comparison still covers the whole picture except skipped boxes. With `shatter wait current.png --area chart 400 200 400 200 --area footer 800 600 400 200 --change --timeout 10`, only changes in those areas count. Use `--still 1` in place of `--change` to wait for a full second of quiet in both.

Run `shatter compare before.png after.png --explain --json` to list changes. Count from 1. To keep just the second change, use `shatter compare before.png after.png --change 2 --keep --json`. The returned ID opens in the editor. Use `--out report.png` to write a file. With `--change`, the report highlights only that change and the pixel totals still cover the whole comparison.

## Mark up and finish a picture

Open a capture in the editor and choose a tool. Hover to see its shortcut. **Shapes** includes rectangles, ellipses, triangles, polygons, stars and freeform shapes. Select a mark in **Layers** to change its color, size or order. **Command–D** duplicates it and **Command–Z** undoes the last edit.

![Editor with an arrow, step and highlighter on the example chat](pictures/editor.webp)

Arrow and Step stay active for as many marks as you need. Select a step to change its number or switch to letters or Roman numerals. **Command–D** makes a copy with the next number. Press **Escape** to go back to Select. **Command–C** copies the finished picture.

To move several marks together, start in empty space and drag a box around them. **Command–click** adds or removes a mark. In **Layers**, **Shift–click** selects a range. **Command–A** selects visible, unlocked marks in the crop. To reach a mark outside it, select its row in **Layers**. Drag any selected mark to move the group, or press the arrow keys to nudge it.

To line up the three numbers below, select them, click **Align horizontal centers**, then **Space centers evenly down**. The tips stay on the switches. Each action takes one **Command–Z** to undo.

![Three steps aligned with the switches in Sync preferences](pictures/align.webp)

Choose **Text** or **Callout** and type. Check the words right on the picture. Press **Return** or pick the next tool to keep them. **Escape** cancels the draft. Use **Command–Z** to undo a whole label after placing it.

Near an edge, Shatter moves the label just far enough to keep it readable. If the text won’t fit, shorten it in the open field. Hold **Option** as you start a drag to let part of a label or number hang over the edge.

![Shapes menu open beside the example chat](pictures/shapes.webp)

Choose **Crop → Freehand** and trace around what you want to keep. Release to close the shape. The checkerboard shows transparent pixels. Crop again to narrow it, undo the last cut with **Command–Z**, or choose **Remove crop** to restore the full picture with your marks.

![A freehand crop of a chart with transparent edges](pictures/crop.webp)

Use **Redact** to cover private details. **Export** makes a separate file with the marks applied.

In the editor choose **Redact** and **Redact private words**. One Undo removes the automatic covers together. Use the arrows to step through the outlines. **Redact this place** adds one solid cover with its own Undo. Shatter covered 57 to 87 in 100 private values by itself on [pictures it had not seen](../wiki/private-words.md). On the latest two sets, it outlined 108 of 119 misses and partial covers for you to check and gave no warning for the other 11. A value can still be missed without a warning. Before sharing, check every outline and the whole export, including both ends of each cover and any visible text. See the [pattern list](edit.md#private-words).

![Redact private words applied solid covers and flagged places to check](pictures/redaction.webp)

In Terminal, use `shatter prepare batch incoming --redact private --folder checked --dry-run` to check a folder. Remove `--dry-run` to write 1.png, 2.png and so on in filename order. The command reads up to 32 visible PNG, JPEG, WebP, HEIC, TIFF and GIF files directly inside the folder. To set the order, list files in place of `incoming`. Use a new folder outside the Library and protected locations. Batch output is flattened. It adds nothing to the Library. Redaction reads at full size or larger. A missing match, unreadable picture or changed input stops the whole batch and reports the picture number.

Use `--redact-text "Project name"` to cover all matches for a phrase. Add `--arrow "Review" --step "Send"` to point to words wherever they move. Choose `--match 2` or `--match all` for the arrow and step. These options also work with `prepare --file INPUT --out OUTPUT.png` to keep one editable capture in the Library.

Use **Backdrop** to frame a picture and **Effects** to add finishes. Save a sequence under **Presets** to reuse it. Pack a preset as a `.shatter-effects` file to take its settings and image assets to another Mac.

![A border applied in the Effects panel](pictures/finishes.webp)

## Record and trim a video

Choose **Record Area** or **Record Screen**. Use **Record Setup** to choose the area, format, frame rate, audio or countdown first. GIF records pictures. M4A records one sound source. The menu shows elapsed time and **Stop Recording**.

The setup, player and export below were checked on generated files and frames. Live recording by hand from Start through Stop still needs a check in the installed app.

![Recording setup bar with MP4 selected](pictures/record-setup.png)

Open the recording to play it, trim either end, cut a section or add a zoom or cover over part of the timeline. **Demo** adds a backdrop and can zoom at recorded clicks. **Pull request** prepares a smaller, muted clip. Export an MP4, MOV or GIF.

Pause on the part you want and choose **Keep frame**. Shatter opens the edited frame as a new picture so you can point to a detail or copy it. The recording stays in the Library. Use `shatter video frame latest --at 1.25 --keep` from a command. Use `--out still.png` in place of `--keep` to save a file.

Choose **Sharing** for an H.264 MP4 that plays on most devices, **Editing** for a ProRes MOV, or **Archiving** for a high-quality HEVC MP4. Archiving is still lossy. Keep the original if you need an exact copy. Editing uses ProRes 422 for opaque video and ProRes 4444 for video with transparency.

![The video Export form with Sharing, Editing and Archiving](pictures/video-export.png)

Use `shatter video render latest --for sharing --out review.mp4` or `shatter video convert clip.mov --for archiving --out archive.mp4`. Add `--dry-run` to see the choice first. To tune an HEVC export, replace `--for sharing` with `--codec hevc --quality 55`. Quality runs from 0 to 100. A higher number keeps more detail. Choose `--bitrate` to target an average number of bits per second.

For a cut without re-encoding, use `shatter video trim input.mp4 --from 1 --to 3 --lossless --out part.mp4`. Check the reported start because it moves back to a keyframe. Use `shatter video join first.mp4 second.mp4 --lossless --out both.mp4` to keep matching video and audio tracks in order. Use MOV for ProRes. To keep exact cuts from the editor, use `shatter video render latest --lossless --out cuts.mov`. Every kept section must start on a keyframe. Omit `--lossless` if the edit needs drawing.

![Muted sample clip in the expanded player](pictures/player.webp)

## Repeat a task or send a file

Under **Workflows**, save steps such as reading, redacting and exporting a capture. A step set to ask before it runs can be continued, skipped or stopped. Choose a default workflow for new captures in Settings.

![A workflow waiting before its next step](pictures/workflow.webp)

Under **Uploaders**, choose an existing folder or add a server profile. You can import a ShareX `.sxcu` file. Check its destination before sending a sample. Use **Browse** on a storage profile to list, preview and download files. Rename checks whether the new name is already in use.

![Uploaders showing a confirmed share to the loopback example host](pictures/server.png)

### Read an uploader reply

An SXCU can fill `URL`, `ThumbnailURL`, `DeletionURL` and `ErrorMessage` from the server’s reply. Leave `URL` empty when the entire reply is the link. Shatter understands the following [ShareX response forms](https://getsharex.com/docs/custom-uploader).

| Read | Example |
| --- | --- |
| Reply text or final request address | `{response}` or `{responseurl}` |
| A response header, ignoring case | `{header:Location}` |
| The first matching JSON value | `{json:files[0].url}` |
| The text of an XML node | `{xml:/files/file[1]/url}` |
| The first regex match | `{regex:https?://[^" ]+}` |
| A numbered or named capture | `{regex:href="([^"]+)"\|1}` or `{regex:href="(?<link>[^"]+)"\|link}` |

To search part of a reply, put the input first. For example, `{json:{json:body}|files[-1].url}` reads a JSON string stored in `body`. Use `{xml:{response}|//file/url}` for XML or `{regex:{header:Location}|(.+)|1}` for a header. Escape a literal brace, vertical bar or backslash with a backslash. Double each backslash again in the SXCU’s JSON string.

[JSONPath](https://goessner.net/articles/JsonPath/) can start at `$` or directly at a member. Use `['file.name']` for a literal key, `[*]` for every child, `..` for descendants, `[2,0]` for alternatives or `[start:end:step]` for a slice. `[-1]` and `[(@.length-1)]` both choose the last item. Shatter accepts a positive offset after `@.length-` and runs no scripts.

For example, `{json:files[?(@.kind == 'large' && @.url)].url}` takes the first large file with a URL. Filters support comparisons, `!`, `&&`, `||`, parentheses, `length`, `count`, `value`, `match` and `search`. Use `@` for the item and `$` for the whole reply. Regular expressions use the Mac’s ICU syntax. `{filename}` is the only expression allowed inside an XPath. Use XML without document types or entity declarations.

A dry run checks static JSON paths, regex patterns and argument counts. XPath runs when the reply arrives. Shatter takes the first match and limits each expansion to 2 MiB. Check `warning` on a successful receipt before sending again. A failed expression can leave a link empty even when the host kept the file.

#### Try a local upload

From a checkout with the development resident running, start `tools/mock-host --port 53860` in a separate terminal. Save this example as `guide.sxcu` in a temporary folder with a copy of `examples/code.png` named `sample.png`.

```json
{
  "RequestURL": "http://127.0.0.1:53860/multipart",
  "Body": "MultipartFormData",
  "FileFormName": "file",
  "Arguments": {"title": "{filename}"},
  "URL": "{json:files[(@.length-1)].url}",
  "ThumbnailURL": "{json:thumb}",
  "ErrorMessage": "{json:error}"
}
```

From the checkout, set `S` to that folder and run the following commands with a new uploader ID.

```sh
tools/dev uploader import "$S/guide.sxcu" --id guide59 --dry-run --json
tools/dev uploader import "$S/guide.sxcu" --id guide59 --json
tools/dev uploader test guide59 --file "$S/sample.png" --json
```

Expect `changed:false` on the dry run. The test should return HTTP 200, a URL ending in `/files/multipart.png`, a thumbnail ending in `/files/thumb.png` and an empty warning. Stop the mock host with Control-C.

## Tools and settings

Open **Tools** for Network watch, Clipboard, Test patterns, Folder report and Metadata links. Search **Settings** to find shortcuts, capture behavior, recording defaults and Library options.

![Tools showing a monitor test pattern](pictures/tools.png)

![Settings filtered to Library](pictures/settings.webp)

## Updates

**Settings** shows your version at the top. Click **Check**, or choose **Check for Updates…** from the menu. When there is a new one, click **Update** to download it and **Restart** to use it. Your Library, settings and screen access stay.

![Settings with a new version ready to restart](pictures/update.webp)

Shatter waits for an open selection, recording, edit, upload or pin before restarting, and says which one it is waiting for. **Cancel** stops a download or calls off the restart. If the new version doesn't start, the one you had comes back.

It checks ten seconds after starting and every hour. The check asks wlkr.si for a public file and sends the app name, channel and version. Turn off **Check for updates automatically** to check only when you ask. Shatter never downloads or installs a version by itself.

A Homebrew copy shows `brew upgrade --cask wlkr-si/tap/shatter` instead, because Homebrew looks after it. A copy built from source, or one Shatter can't replace, links to the release.

```sh
shatter update check
shatter update install
shatter update restart
```

## Work from a command

Start with `shatter skill` and `shatter describe COMMAND`. Replace `FILE` with a picture path and choose a fresh output path.

```sh
shatter status --json
shatter import FILE
shatter text latest --plain
shatter export latest --out finished.png
```

Use `shatter backup make FILE --captures --originals` to keep captures and edits, or `--flattened` for rendered copies. Check the archive with `shatter backup check FILE`. For removal, `shatter uninstall --dry-run` previews what will move to Trash. It keeps the Library unless you add `--library`. See the [README](../README.md) for checkout commands.

## Try Shatter offscreen

In a checkout, you can open the Library, type, click and inspect the result without creating a Mac window. The session keeps its own state between commands.

```sh
tools/dev up --no-keys
tools/dev import examples/dashboard.png --json
tools/dev window show library --json
tools/dev window wait-key search
tools/dev window press search
tools/dev window type dashboard
tools/dev window shot result.png
tools/dev window close
tools/dev down
```

Use `tools/dev window show editor --id ID --json` to open a particular capture directly. Replace `ID` with a Library ID or `latest`. The reply includes the ID that opened.

Check for `"offscreen":true` in `window show` or `window status`. For a picture of a particular edit, use `shot result.png --page editor --id ID`. If you navigate with `--do`, the reply gives the ID visible in the Editor at the end. It leaves the ID out on other pages. For the whole Library, use `shot result.png --page library` with either build. The installed app's `window show` opens a desktop window. Use `--front` only when you want to bring it forward.

For two windows that cover the same spot, give each an image. In this example the chat is on top. Pressing W reveals the dashboard. Look for `"window_preview":2` and check the saved picture.

```sh
tools/dev up --no-keys
windows=$(printf '[{"x":0,"y":0,"w":1200,"h":800,"image":"%s"},{"x":0,"y":0,"w":1200,"h":800,"image":"%s"}]' "$PWD/examples/chat.png" "$PWD/examples/dashboard.png")
tools/dev overlay open examples/chat.png --window --windows "$windows" --json
tools/dev overlay key w --json
tools/dev overlay trace '[[600,400],[600,400]]' --json
tools/dev export latest --out revealed.png --json
tools/dev down
```

To try the selection tool without capturing your screen, use the sample dashboard. This traces a loop around the three tall bars near the right edge. The release creates the picture in the private Library.

```sh
tools/dev up --no-keys
tools/dev overlay open examples/dashboard.png --after-select capture --json
tools/dev overlay key f --json
tools/dev overlay trace '[[846,537],[851,511],[898,486],[927,486],[978,534],[978,718],[954,730],[855,730],[844,709],[846,537]]' --json
tools/dev export latest --out bars.png --json
tools/dev down
```

Use `--after-select adjust` to pause on release. Run `tools/dev overlay shot selection.png` to see the selection, then `tools/dev overlay press return` to finish. With a file open, `overlay close` cancels without keeping a picture.

To try a correction, start the private app again and use a background picture. The first Return places the callout. The next edit changes one word without moving the tip.

```sh
tools/dev up --no-keys
tools/dev overlay open examples/dashboard.png --after-select adjust
tools/dev overlay trace '[[27,102],[1173,770]]'
tools/dev overlay tool callout
tools/dev overlay trace '[[693,415],[912,504]]'
tools/dev overlay type 'Peak day' --field
tools/dev overlay key return
tools/dev overlay tool select
tools/dev overlay trace '[[719,429],[719,429]]' --double
tools/dev overlay type 'Busiest' --range 0 4
tools/dev overlay key return
tools/dev overlay shot corrected.png
tools/dev overlay press return
tools/dev down
```

Use `overlay edit-text 1` to reopen the first label by number. The range counts characters from zero and stops before the second position. An emoji made of several joined symbols counts as one character. Use `overlay type '通知' --compose` to check the field while composing and then commit the text.

## macOS screen access

If Shatter asks for Screen Recording access, choose **Open System Settings** and enable Shatter. For direct screen access, choose **Allow** if macOS asks about bypassing the private window picker. See the [picker dialog note](../wiki/macos-picker-dialog.md).
