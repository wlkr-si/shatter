# Shatter guide

## Take a picture

Press **Command–Shift–2** to freeze the screen. Drag around what you need and let go. By default Shatter puts the capture in the Library, copies it, and saves a separate file in Pictures → Shatter. Drag the corner preview into another app, or use its Edit, Copy, Pin and Close buttons.

![The capture preview and its four actions](pictures/toast.png)

Hold **Command** as you release the selection to keep it open. Choose a tool, draw on the frozen image and press **Return** to finish. In Settings, change **When I let go** to **Let me adjust it** to keep selections open by default.

![Drawing tools over a sample picture](pictures/overlay.png)

## Find and edit a capture

Search the Library by name, app, title, tag, words or code contents. Try `app:Safari receipt`, `tag:work yesterday` or `kind:video last week`. Quote app names with spaces, as in `app:"Visual Studio Code"`. Shatter reads new captures in the background and refreshes searchable words after an edit. Turn off **Read words and codes for search** in Settings to stop new readings.

| In the Library | Key |
| --- | --- |
| Focus search | Command–F |
| Move between captures | Arrow keys |
| Open the editor or preview a text match first | Return |
| Toggle the large preview | Space |
| Select all visible captures, copy one, or move the selection to Trash | Command–A, Command–C, Delete |
| Close the preview or clear the selection | Escape |

The editor keeps marks beside the original. **Command–Z** undoes an edit and **Shift–Command–Z** redoes it. In the editor and in an open selection, use **V** to select, **A** for Arrow, **R** for Rectangle, **T** for Text, **M** for Highlighter, **I** for Pixelate and **X** for Redact. Hover over a tool for its name and shortcut.

Choose **Shapes** for an ellipse, triangle, polygon, star or freeform shape. Drag the middle handle of a line or arrow to bend it. In the Layers list, select a mark to change its color, size and order. Use **Command–D** to duplicate it. Choose **Shortcuts** from the editor menu to assign one or two keys to a tool.

![The editor with two sample email addresses covered](pictures/editor.png)

Use **Redact** to cover private details. Blur and Pixelate leave information about the covered area. Export and inspect the finished file before sharing, since recognition can miss words.

![A sample export with email addresses redacted](pictures/redaction.png)

Choose **Effects** to finish a picture with a saved sequence. A preset keeps its order and image assets when you pack it as a `.shatter-effects` file. Unpack a file under a new preset name, then preview or apply the finish to a picture.

## The Library list and compare

Choose **List** to see captures as rows. Use **Columns** to choose fields and drag a column edge to set its width. Select two captures and choose **Compare** to see their differences. Drag the divider across the picture, or choose **Compare cutout** to compare a picture with its foreground.

## Read, measure and pick a color

Choose **Text** from the capture menu to read an area. If recognition misses a word, narrow the area or use `shatter text FILE --accurate` on a capture. Use `shatter codes read FILE` to read codes, or `shatter codes make TEXT --out code.png` to make one.

Open **Words** in a Library preview to select lines and copy them. Correct a line in its row and press Return to save it. Search and Translate show the full address before you choose **Open**. Editing the picture clears its old reading.

In an open selection, **Shift–M** opens Ruler. Drag between two points or click to measure a band of one color. **Space** switches between horizontal and vertical. Arrow keys move the newest reading by one point, or ten with **Shift**. **Command–C** copies it, **Delete** removes it and **Fn Delete** clears the readings. **Shift–I** opens Color Picker.

## Record and finish a video

Choose **Record Area**, **Record Screen** or a sound option in the capture menu. Set a recording shortcut in Settings if you use one often. The menu shows elapsed time and the Stop action while recording. Stop to keep the recording in the Library. A recording preview includes its length and **Play Video**.

Choose **Record Setup** when you want to change the area, format, frame rate, sound or timer before recording. The setup bar does not start a recording until you press Record. GIF has a frame rate and no audio. M4A records one sound source without video.

Open the recording to trim, cut, speed up part of it, add a zoom or cover private details for a stretch of time. **Demo** sets a backdrop and adds zooms at recorded clicks when available. **Pull request** prepares a smaller, muted version. Export an MP4 or GIF from the video editor.

Use `shatter video trim FILE --lossless --from 2.4 --to 5 --out cut.mov` to copy compressed video packets without encoding again. The start uses a keyframe at or before the requested time, so read the reported interval. Use `shatter video convert FILE --out clip.webm` for another format. Extra formats need a local FFmpeg installation; Shatter does not include one.

Choose **Capture Scrolling Area** for a long page. Select the area, scroll through the page and stop to keep the joined picture. Inspect the join before sharing.

## Automate or share

On **Workflows**, save steps such as read text, redact and export. Choose a default workflow for new captures or run `shatter watch add DIR WORKFLOW` to use one when new files settle in a folder.

A workflow step with `"wait":true` asks before it continues. Return continues, Space or secondary click skips the step, and Escape stops the run. Use `shatter workflow runs` to see a waiting run and `shatter workflow next RUN`, `skip RUN` or `stop RUN` to control it.

On **Uploaders**, choose **Folder** to share to an existing local folder, or **SFTP** with an existing SSH key and known host. Import a ShareX `.sxcu` file with **Import** or `shatter uploader import FILE`. Review the destination and test with a sample first.

For a server you already use, add its SFTP, FTPS, WebDAV or compatible S3 profile under Uploaders. Use `shatter remote list ID` to browse a folder, `shatter remote preview ID FILE` to inspect a picture, and `shatter remote download ID FILE --out copy.png` to bring a copy to the Mac. Rename checks for an existing destination. Shatter has no remote delete command.

If Shatter keeps a capture but cannot save its separate file, choose **Open Capture** from the preview. Change the save folder, shortcuts, sound and retention in Settings. Sound and retention limits start off.

Choose **Tools** in the menu for utilities such as Clipboard, Hash and Network. In Settings, use the search field to find a choice. The Library view and columns, editor shortcuts, recording defaults, overlay tools and after-capture workflow can each be changed there.

## Commands, backup and update

Start with `shatter skill` and `shatter describe COMMAND`. To try Shatter on a file:

```sh
shatter status --json
shatter import FILE
shatter text latest --plain
shatter export latest --out finished.png
```

Use `shatter backup make FILE --captures --originals` to keep captures and edits, or `--flattened` to keep rendered copies. Run `shatter backup check FILE` before restoring. Run `tools/install` from the checkout to update. For removal, `shatter uninstall --dry-run` previews what will move to Trash. The library is kept unless you include `--library`.

## macOS screen access

If Shatter asks for Screen Recording access, choose **Open System Settings** and enable Shatter. macOS may also ask whether Shatter can bypass the private window picker. Choose **Allow** if you want direct screen access. See [the picker dialog note](../wiki/macos-picker-dialog.md) for the two dialogs.
