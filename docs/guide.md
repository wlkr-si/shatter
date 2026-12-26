# Shatter guide

## Take a picture

Press **Command–Shift–2**, drag around what you need and release. Shatter keeps the capture in the Library. By default it also copies it and saves a file in Pictures → Shatter. Drag the corner preview into another app, or choose **Edit**, **Copy**, **Pin** or **Close**.

![Capture preview with its four actions](pictures/toast.png)

Hold **Command** as you release to adjust the selection or mark it up. Press **Return** when it’s ready. To keep selections open by default, set **When I let go** to **Let me adjust it** in Settings.

![Arrow drawn on a frozen sample picture](pictures/overlay.png)

For a long page, choose **Capture Scrolling Area**, select the area, scroll and stop. Check the join in the resulting picture.

## Find and read a capture

Use the **Library** search to find names, apps, tags, words or codes. Try `tag:work yesterday` or `kind:video last week`. Press **Space** to preview a capture or **Return** to open it. Switch to **List** to choose and resize columns.

![Library in List view](pictures/library-list.png)

In a picture preview, open **Words**. Select lines to copy them, or correct a line and press **Return**. Set **Word search address** or **Word translation address** under **Advanced** in Settings to show Search or Translate. Words shows the address before you open it.

![Words with a line selected on a sample receipt](pictures/words.png)

Select two pictures and choose **Compare**. Drag the divider to see more of either picture. **Compare cutout** compares one picture with its extracted foreground.

![Comparison of the original and framed dashboard](pictures/compare.png)

## Mark up and finish a picture

Open a capture in the editor and choose a tool. Hover to see its shortcut. **Shapes** includes rectangles, ellipses, triangles, polygons, stars and freeform shapes. Select a mark in **Layers** to change its color, size or order. **Command–D** duplicates it and **Command–Z** undoes the last edit.

![Editor with the Shapes menu open](pictures/editor.png)

Use **Redact** to cover private details before sharing. **Export** makes a separate file with the marks applied. Open the export and check each cover before sending it.

![Export with two sample email addresses redacted](pictures/redaction.png)

Use **Backdrop** to frame a picture and **Effects** to add finishes. Save a sequence under **Presets** to reuse it. Pack a preset as a `.shatter-effects` file to take its settings and image assets to another Mac.

![A border applied in the Effects panel](pictures/finishes.png)

## Record and trim a video

Choose **Record Area** or **Record Screen**. Use **Record Setup** to choose the area, format, frame rate, audio or countdown first. GIF records pictures. M4A records one sound source. The menu shows elapsed time and **Stop Recording**.

![Recording setup bar with MP4 selected](pictures/record-setup.png)

Open the recording to play it, trim either end, cut a section or add a zoom or cover over part of the timeline. **Demo** adds a backdrop and can zoom at recorded clicks. **Pull request** prepares a smaller, muted clip. Export an MP4 or GIF.

![Muted sample clip in the expanded player](pictures/player.png)

## Repeat a task or send a file

Under **Workflows**, save steps such as reading, redacting and exporting a capture. A step set to ask before it runs can be continued, skipped or stopped. Choose a default workflow for new captures in Settings.

![A workflow waiting before its next step](pictures/workflow.png)

Under **Uploaders**, choose an existing folder or add a server profile. You can import a ShareX `.sxcu` file. Check its destination before sending a sample. Use **Browse** on a storage profile to list, preview and download files. Rename checks whether the new name is already in use.

![Browsing a local example server](pictures/server.png)

## Tools and settings

Open **Tools** for Network watch, Clipboard, Test patterns, Folder report and Metadata links. Search **Settings** to find shortcuts, capture behavior, recording defaults and Library options.

![Tools showing a monitor test pattern](pictures/tools.png)

![Settings filtered to Library](pictures/settings.png)

## Work from a command

Start with `shatter skill` and `shatter describe COMMAND`. Replace `FILE` with a picture path and choose a fresh output path.

```sh
shatter status --json
shatter import FILE
shatter text latest --plain
shatter export latest --out finished.png
```

Use `shatter backup make FILE --captures --originals` to keep captures and edits, or `--flattened` for rendered copies. Check the archive with `shatter backup check FILE`. For removal, `shatter uninstall --dry-run` previews what will move to Trash. It keeps the Library unless you add `--library`. See the [README](../README.md) for checkout commands.

## macOS screen access

If Shatter asks for Screen Recording access, choose **Open System Settings** and enable Shatter. For direct screen access, choose **Allow** if macOS asks about bypassing the private window picker. See the [picker dialog note](../wiki/macos-picker-dialog.md).
