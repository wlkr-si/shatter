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

![The editor with two sample email addresses covered](pictures/editor.png)

Use **Redact** to cover private details. Blur and Pixelate leave information about the covered area. Export and inspect the finished file before sharing, since recognition can miss words.

![A sample export with email addresses redacted](pictures/redaction.png)

## Read, measure and pick a color

Choose **Text** from the capture menu to read an area. If recognition misses a word, narrow the area or use `shatter text FILE --accurate` on a capture. Use `shatter codes read FILE` to read codes, or `shatter codes make TEXT --out code.png` to make one.

In an open selection, **Shift–M** opens Ruler. Drag between two points or click to measure a band of one color. **Space** switches between horizontal and vertical. Arrow keys move the newest reading by one point, or ten with **Shift**. **Command–C** copies it, **Delete** removes it and **Fn Delete** clears the readings. **Shift–I** opens Color Picker.

## Record and finish a video

Choose **Record Area**, **Record Screen** or a sound option in the capture menu. Set a recording shortcut in Settings if you use one often. The menu shows elapsed time and the Stop action while recording. Stop to keep the recording in the Library. A recording preview includes its length and **Play Video**.

Open the recording to trim, cut, speed up part of it, add a zoom or cover private details for a stretch of time. **Demo** sets a backdrop and adds zooms at recorded clicks when available. **Pull request** prepares a smaller, muted version. Export an MP4 or GIF from the video editor.

Choose **Capture Scrolling Area** for a long page. Select the area, scroll through the page and stop to keep the joined picture. Inspect the join before sharing.

## Automate or share

On **Workflows**, save steps such as read text, redact and export. Choose a default workflow for new captures or run `shatter watch add DIR WORKFLOW` to use one when new files settle in a folder.

On **Uploaders**, choose **Folder** to share to an existing local folder, or **SFTP** with an existing SSH key and known host. Import a ShareX `.sxcu` file with **Import** or `shatter uploader import FILE`. Review the destination and test with a sample first.

If Shatter keeps a capture but cannot save its separate file, choose **Open Capture** from the preview. Change the save folder, shortcuts, sound and retention in Settings. Sound and retention limits start off.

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
