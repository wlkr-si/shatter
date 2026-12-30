# Trying Shatter without moving anyone's windows

Use the [offscreen walkthrough](../docs/guide.md#try-shatter-offscreen) to drive the real selector and Library on the sample dashboard. In a development session, require `offscreen: true` before driving the window. A hidden or unfocused desktop window can still rearrange other windows in a tiled workspace.

## What ran in 0.0.23

Make an eight fps GIF from the six-second example recording. Open it in the Library, drag to the last frame and back to 27 of 48. Press comma, then period. Keep the frame, draw a box and go back to the Library. The still retained its time of 3.25 seconds. Details → Open source returned to frame 27. The unmarked still matched `video frame ID --index 26 --out frame.png` pixel for pixel.

On a two-frame 3840 × 2160 GIF, add an arrow, preview at 1280 × 720 and keep the second frame. Copy and export both returned the full 3840 × 2160 marked picture. The original bytes stayed the same. A stale image version returned a conflict. On an animated PNG with an 800 ms first frame, 0.799999 seconds picked the first frame and 0.8 picked the second.

Crop animated PNG and WebP examples to an ellipse, add an arrow and export the second frame. It matched the edited playback at the same size. A separate 330-pixel-wide tile matched the individual frame at that width. In the folder viewer, keep the second frame of a GIF without importing the full file.

## What ran in 0.0.22

On the dashboard example, lasso the Average order card. Drag a callout from (850, 340) to (1040, 316). In Select, drag its text from (885, 353) to (985, 262). The label moved 100 points right and 91 up. Its tip stayed on (1040, 316) through Undo and Redo. Dragging the tail moved both ends. A short drag left space between the text and the tip. After a crop, the editor kept the target through a move and placed a new tip at the release point. Reading the pasted picture back on a private board matched the export.

In the Sync preferences example, press S. Drag three numbers towards the switches, ending at x 1033 and y 424, 512 and 600. Align the numbers and space their centers evenly. Undo twice, then redo twice. The three targets never moved. A click without a drag made a number without a pointer.

Check Q, S, P, I, B and R after selecting and in the editor. Shift-Q fitted a 423 × 95 rectangle around the dashboard heading to 284 × 33 and restored the selection on the next press.

## What ran in 0.0.21

Select four settings screenshots in order 7, 5, 4, 0. Choose Animated GIF and 0.4 seconds. Move the pictures into 0, 4, 5, 7. On picture 5, use Replace to pick 6. Undo, redo, play, then open Replace and cancel. The copied GIF matched the export. Decoding it showed 0, 4, 6, 7 at 400 ms each. Choosing GIF kept the rows under the same pointer positions.

Give pictures 0, 5 and 7 identical names and picture 6 a different name. Search for the shared name and select every result. Switch to Animated GIF. Move the frames into 0, 5, 7. Replace 5 with 6 from All pictures. Choose Add after, switch back to Current results and insert 5. Choose Side by side. The 4,800 × 800 copy matched 0, 6, 5, 7 pixel for pixel. The search and all three matches remained visible.

In a five-part scroll, replace the mistaken third picture, undo and redo. The finished page matched all 2,880,000 pixels. With 50 identically named captures, Page Down, Home and End moved both the selection and preview. In a Library with search suggestions open, opening Preview by a named control or a pointer click took one Escape to return.

## What ran in 0.0.20

Open [two sample windows](../docs/guide.md#try-shatter-offscreen). Step behind the front window with W, move and click. The result matched the revealed window even when the files had identical bounds. With a new picture written to the same path after preview, confirmation kept the shown frame. Reopening showed the change.

On a 2,000 × 1,251 sample desktop, try a 555 × 820 panel against the right edge, a 750 × 460 panel and a 222 × 36 control strip. In Window, clicks inside saved each panel. One point outside saved the clean background. In Area, W followed by a two-point drift across the front edge kept the background. A drag through the panel saved the exact chart underneath, with or without an intermediate move event. Holding Command allowed an arrow on that chart. On a 2× display, clicking a partly offscreen window kept all 1,200 × 800 pixels.

These trials used signed builds, simulated windows and real selector events. A live click on a third-party panel and the tiling behavior of the installed Library still need an interactive desktop pass.

## What ran in 0.0.19

Use eight pictures of the settings example with different switches on. Search for their shared name. Pick versions 0, 6, 5, 4 and 7. Choose Animated GIF and 0.4 seconds. Move 4 up twice, inspect 5 and press Delete. Undo brought back the exact frame at its former position. Redo kept 0, 4, 6 and 7. The copied GIF matched the export and played those four states at 400 ms each. Space after a move played the loop without repeating the move.

In List, filter by a tag, join three pictures side by side and copy. Four matching originals stayed visible alongside the new 3,600 × 800 picture. Clearing the filter showed all ten items. In a 720 × 500 window, pictures with long timestamped names still showed their seconds.

Leave the middle picture out of a five-part scroll. The removal succeeded and `window status` reported the gap in `join.problem`. Applying was refused until repair. Insert the suggested picture, undo, redo and save. The result matched all 2,880,000 pixels of the original page.

## What ran in 0.0.18

Select (345, 296) to (1155, 696) on the settings example. Add an arrow and a label, press V and select the label. Pull the lower right corner to (1125, 675). The old selector replaced the shot with a blank 30 × 21 crop. The new 780 × 379 picture kept both marks. Repeat one point inside and outside, try the four sides, drag an arrow tip onto a handle and then resize from a different spot on the same edge.

Draw a new selection by accident. Undo brought back the prior area and marks. Two more undos removed the label and arrow in turn. Redo restored each. Fit the switches with Q, resize with Control–Shift–Down, click Undo and press Q again. The 775 × 264 fitted content returned to its original 827 × 298 frame. Repeat with two areas and revisit the first.

On a 721-point freehand outline, resize 24 times, undo 24 times and redo 24 times. Every vertex matched at each stop. The median pointer move through the resident took 3.74 ms on an M1 Max. Eight signed trials and 145 guide commands recorded 1,092 observations with no visible window or activation.

## What ran in 0.0.17

Import the settings example and then the dashboard. Put unrelated text on a named pasteboard. Use `tray press copy-last --pasteboard NAME`, add a label, replace the pasteboard text and use `keys press copy-last --pasteboard NAME`. Move the label and copy again. All four PNG and four TIFF reads matched their 1200 × 800 exports pixel for pixel. A joined selection with an arrow and a label matched too. The dry run, hidden menu item and invalid options left the text alone. An empty Library returned `not-found`.

Import a six-second recording after the picture. Copy it, cover part of the first frame and copy again. Both copies played for six seconds. All 49,542 pixels checked inside the cover changed. Edit Last Capture opened that same recording. Assign a shortcut in Settings, try a combination already used for Capture Area and clear it. The conflict preserved both shortcuts. Global registration and sound were off during the trial.

With 5,000 example captures, the median of 31 requests to look up the newest was 3.27 ms. A copy dry run took 3.35 ms. These times exclude rendering and pasting. Eight signed trials and 145 guide commands recorded 1,164 observations with no visible window or activation.

## What ran in 0.0.16

Use the settings example as Before. For After, use the on style of the first switch on the middle row and change the clock from 9:41 to 9:47. Import After first. Select Before and After in that order. In 0.0.15, Changes exported the exact reverse of the requested pair. Now both views follow selection order. Swap in each view and compare both exports with the explicit command in each direction. Both matched pixel for pixel.

In Changes press Right to reach the 64 × 38 switch. Check This change only. Go to Divider and back to Changes, then swap twice. Both the selected change and the checkbox survived. The single-change export and the image opened by Mark up were both 2505 × 951. Each matched a comparison that skipped the clock at (360, 650), 410 × 60. An arrow survived closing and reopening. Undo restored the clean report. The edited card kept the title Comparison.

A changed source blocked Mark up. An invalid number, duplicate option, conflicting destination and a dry run left the Library alone. The two copies of an identical dashboard produced a no-differences report. The controls fit at 720 × 500 in both themes. Fast presses by key and by coordinate both opened Compare. Seven signed runs and 145 guide commands recorded 1,475 observations with no visible window or activation.

## What ran in 0.0.15

On the dashboard, draw from (40, 200) to (412, 380), add (788, 200) to (1160, 380), and press Return. Open that picture in the 1120 × 760 editor at Fit. Press T at (416, 403) and enter “Sales per order”. In 0.0.14 the label existed in the layer list and changed zero pixels. Now it paints 3,386 pixels. Draw an arrow from (228, 440) to (663, 407). The shaft crosses every column of the 376-pixel gap. The label alone and both marks together matched exports on a named offscreen pasteboard. Undo to the bare image left all gap channels at zero. Both cards matched the selected source pixels exactly.

Try the same two areas as an ellipse and a freehand shape. A spotlight left the gap transparent. An arrow and a step appeared in the gap. Separate preserved the silhouettes. Drawing across a single cutout changed no opacity values. Repeating each selection reproduced the original shape pixel for pixel.

On the right card, add a step and an arrow before capturing. Press L in another selection, close it, draw an arrow in the editor, undo it and press L again. Both recalls returned (788, 200), 372 × 180. Adding a label also allowed a repeat. Changing a crop, adding or moving a solid cover or removing pixelation stopped recall and direct repeat. Undoing each change restored both. A direct repeat and an L confirmation of the two covered cards each matched the covered export exactly.

Seven signed trials and 144 guide commands ran offscreen. Across 1,166 observations there were no desktop windows or activations. The panel, overlapping windows, thin selection, locked size, marker, area switching and freehand checks used the same setups below.

## What ran in 0.0.14

- On the sample dashboard, trace (37, 211) to (411, 380). Add an area from (788, 211) to (1160, 380). Draw an arrow in the second, press V and click (153, 271). Undo and redo the arrow, then press Return. The old build kept only the first card. This one exported a 1123 × 169 PNG containing both cards and the arrow. Clicking empty space, a two-point slip, a collapsed drag and a canceled replacement also kept the previous marks.
- Revisit the first area and add an ellipse from (841, 467) to (983, 732). Number all three in order, then add step 4 on the first. Undo all four from area 1 and redo them from area 2. Removing step 2 closed the gap. Undo restored the numbers. Separate produced three pictures in creation order with steps 1 and 2, 1, and 1. L recalled all three outlines. A separate four-area trial continued numbering at 5 in the editor.
- In the settings example, trace two rows from x 370 to 1134 with y ranges 469–555 and 570–645. Press 1, then click (432, 584). In both states the toolbar stayed at y 659 and the click selected the second row. After removing an area, pressing 1 twice kept the remaining selection open. A click inside a nested ellipse chose it. A click in the transparent corner chose the rectangle behind it.
- Trace (360, 120) to (1147, 278). Add a step at (766, 161), press V and F and begin tracing a replacement. Delete and Escape both restored the rectangle with the step. Undo and redo still worked. A finished freehand replacement kept the step in the saved picture.
- Swipe from (817, 307) to (950, 307) on the second dashboard card. The old result matched the bare crop. The highlighter changed 2,034 pixels at 1×, with a 14-pixel stroke. A 2× selection exported a 28-pixel stroke. Also check a vertical swipe, a curve, Shift, Control, moving, changing weight, Undo, Redo and independent pen color.
- Repeat the floating panel, overlapping windows, thin strips, text entry and freehand resize checks below. Both panel sizes, the compact strip, underlying window and drag across the edge matched the intended pixels.

The signed build ran the guide in 144 commands. All 20 pictures matched 0.0.13. Across the guide and six focused runs, 1,006 samples saw no desktop windows or activations.

## What ran in 0.0.13

- Import the dashboard and receipt examples into a fresh development Library. At 1120 × 760, press the two `select-ID` controls and `compare` without a wait or picture between them. Repeat with `window click 467 738` for the last action. In 0.0.12 both paths could move the pair to Trash. The signed fix opened the divider on six consecutive attempts, alternating the two paths. Each time the Library still held both captures.
- Read five successive frames after selecting one picture, selecting two, canceling a tag and going back to one. Trash stayed at x 1010.82 in all 20 frames. Compare occupied x 432.16 through 503.43 whenever present. Inspect the same row at 720, 840, 1120 and 1600 points. Trash one sample deliberately and press Undo. The original two IDs return.
- Search Settings for Accent. Enter a color and press `accent-swatches` without Return. The field lost focus, the palette opened and `settings get accent` returned the entered value. In the editor, pressing a label row and Change text repeatedly kept the arrow, step and label editable.

The signed build ran the guide in 144 commands. All 20 guide pictures matched 0.0.12. Across the guide and three focused runs, 1,441 samples saw no desktop windows or activations.

## What ran in 0.0.12

- On the settings example, drag from (110, 172) to (720, 472) in Adjust. Place text ten points from the right edge. Drag a callout toward (557, 344) and put step 1 four points from the left edge. Check the words and circle in the saved 610 × 300 picture. Repeat at 2× on a smaller area with two lines of text.
- In Select, double-click the words, type a correction and press Return. Select the callout and press **T**. Try a different color and weight and press Escape. Repeat and apply. Undo and redo each change. The step remains the third mark, and the tip stays at the same point.
- Place a cover over the right half of a label. Reopen the left half and copy before pressing Return. The named clipboard and export agreed on all 183,000 pixels. All 9,699 covered pixels were opaque black.
- Change the first of two labels to match the second. Click the second label with Text. Its words are selected and its typing undo history is empty. Correct a callout, right-click a separate arrow and undo. The arrow came back without losing the correction.
- Use the [offscreen text field](../docs/guide.md#try-shatter-offscreen) to replace a joined emoji and type just before a period. Compose Japanese text in a one-letter label and in a new 2× callout. Both marked runs fit their fields before commit. No intermediate changes reached the drawing. These checks used the AppKit text system with a background picture. A live input source and its candidate window still need a hands-on pass.
- Draw an L-shaped outline and place a label at the inner edge. Nudge down and then right with Shift. Save at each position, after Undo and after Redo. The files differed at 516 pixels between positions. Each restored file matched all 264,060 pixels of the corresponding position.
- Put three emoji near a corner. Turn the area into an ellipse. All three survived the export. In the editor, pull the lower-right grip of the row 15 points to the right and 7 down. The size changed from 36 to 40. In a separate 208 × 19 strip, a step fit at 15 pixels. In an eight-pixel strip the selector asked for more room and accepted the same mark after enlarging the selection.
- Repeat the [floating panel checks](#what-ran-in-009) and the overlapping windows, thin strips and freehand outline below. The panel, compact strip, window behind and drag across the edge each matched the expected crop exactly.

The signed release ran the full guide in 144 commands. Its 20 generated pictures matched the development pass. Across the guide and eight focused runs, 1,300 samples showed no desktop windows or activations.

## What ran in 0.0.11

- Start with the [floating panels](#what-ran-in-009). Put another window behind the small panel and try **W**, **Shift–W** and **Return**. Include a second panel with identical bounds, a transparent panel and a control. The cycle visits each visible rectangle once. A one-point drift keeps the chosen window. Dragging across the edge still draws a new rectangle. Try **Command** on release, add a second window and confirm.
- On the dashboard, choose Adjust and drag from (360, 279) to (819, 288). Pull the right handle, then the top and bottom handles. The center stays available for moving the strip. Repeat with **Shift–A** for aspect lock and pull the right handle back to x = 385. Return keeps a 25 × 1 picture. The vertical version keeps 1 × 25. Try a one-point strip, a 2× display, a narrow oval and a freehand outline with a notch. Use `overlay state` to see the exact handle positions in `region_handles`.
- Open the settings example in the 1120 × 760 editor. Press **T** and type at (784, 412) and (421, 669). Put a step at (845, 508). Check all three in the export, undo three times and redo. Try a wider revision, a larger font and dragging the label past the edge with and without Option. Test an oval crop and a 155 × 84 crop. When the replacement needs more room, the draft stays editable and the last export still matches.
- Crop a picture so only the pointers of a callout and a step reach inside. Click each pointer. Try Select All, Delete and Undo. The original export returns pixel for pixel. Add a completely hidden mark and repeat with an oval and a freehand crop. The hidden layer stays in Layers and out of the canvas selection.
- On the chat example add text, a step and an arrow. Run `window key cmd+a`, `window press layer-m1` and `window press change-text` consecutively. The text editor opens and the layer stays unlocked. Changing selection and entering the editor leave the edit revision alone.
- Drag one picture and then two pictures back onto their own grid. Two library entries stay two. Drop the code example from outside and the count becomes three. Export the first two as drag files and compare each with its source.

See [repeated rows and Join repair](scroll.md#repeated-rows-and-join-repair) for the scroll trials. The signed release ran eight offscreen sessions and the 140-command guide. All 20 guide pictures matched the development run byte for byte. The observer recorded 1,889 samples with no visible development windows or activations. A real hotkey, window enumeration with the panels open and physical display changes still need a live session.

## What ran in 0.0.10

- Open the dashboard with `overlay open examples/dashboard.png --after-select adjust`. Press **F** and outline a large shape with a two-pixel notch. Drag the right handle to shrink the shape until the notch disappears. Start a new shape outside the first one, press **Delete** during the drag, then expand the old shape. Compare the result with the original outline. Add and undo a second area and repeat. Try Shift with the arrow keys and check the transparent pixels after `capture last --from examples/dashboard.png`.
- Try the floating panels below. Check the area label and toolbar at both edges. Aim at the top and bottom handles from outside the selection, then draw a mark near the edge.
- Import the settings example. Add three steps next to the switches. Select them in Layers, align their centers and space them vertically. Move and duplicate two together. Undo, redo and delete the copy. Repeat in a 720 × 500 window. Check that a locked or hidden mark stays put. With right-click removal on, right-click one selected number and check the others remain.
- Put a straight line beside a bent line with the same endpoint heights. Choose **Align top** and compare the highest point of each line. Also try a rotated arrow and check that moving a numbered label keeps its pointer on the subject.
- Import another picture. Start `shot` with the first ID, then use `--do 'press tab-library'` and `--do "press capture-$other"` to open the second. Compare the reply ID, the canvas title and the picture.

In the signed build, the notched freehand capture matched the original pixel for pixel, and all five panel comparisons matched. The guide completed 137 commands with 5,000 example captures. All 19 pictures matched the previous run byte for byte. The local receiver got an identical PNG. The observer saw no desktop windows or activations.

## What ran in 0.0.9

The selector used to discard every Mac window above the normal window level. To try the fix, put two panels over the dashboard, front to back. Move to a panel, check the outline and click.

```sh
tools/dev overlay open examples/dashboard.png --windows '[{"x":760,"y":140,"w":440,"h":650,"layer":25},{"x":120,"y":120,"w":640,"h":420,"layer":3},{"x":0,"y":0,"w":1200,"h":800}]' --after-select capture
tools/dev overlay move 910 320
tools/dev overlay trace '[[910,320],[911,321],[910,320]]'
```

The first-use run used a 2000 × 1251 example canvas. The initial highlight picked the frontmost panel over the center. Three AppKit clicks produced 555 × 820, 750 × 460 and 222 × 36 pictures. A click in the gap chose the full background. Dragging across the panel edge produced the requested 360 × 181 area. All five exports matched independent crops pixel for pixel. The native filter received synthetic Mac window records including transparent, desktop, menu bar and overlay surfaces. The app stayed offscreen throughout.

## What ran in 0.0.8

- Press **A** during a selection drag and release. Draw an arrow, move its end, nudge it and change its weight. Try Undo and Redo. Use the Mark up menu to add different tools on the same selection. Confirm, open the picture and inspect the saved layers. See [pen timing](speed.md#drawing-over-a-selection-2026-12-29).
- Select all of a 1199 × 797 image at 2×. All 955,603 pixels matched the source. Try a negative display origin and scales of 1×, 3× and 4×. Repeat the selection. A separate oval comparison across display boundaries had five alpha values differ by one level and no opaque pixel differences.
- Draw a freehand crop on an existing picture. Add an ellipse or rectangle inside it. Keep the transparent corners, undo just the second crop and remove the remaining crop. Check Fit, actual size and pan at the edges.
- Draw several arrows and numbered steps without picking the tool again. Copy immediately after release to a named board and compare the result with a fresh export. Try a label, Callout, multiline label, Cancel, a competing edit and closing the editor while typing. In two 1200 × 800 copies, all 960,000 pixels matched. Selected words still used text copy.
- Pick pictures in a different order from the grid. Use Space to step through them, save or copy the set and return to the grid. A failed group save keeps only the pictures that need another try. Use Join to reorder the set and preview a loop at two speeds. Reverse a wide and a tall picture and compare the transparent margins. Check the same controls at 720 × 500 and 1120 × 760.
- For a scrolling page use the dashboard, chat and settings examples stacked vertically. Take 740-pixel sections at offsets 0, 440, 880, 1320 and 1660. Use `history join ID... --mode stitch --preview` to inspect the result without adding it to the Library. The finished picture matched the 1200 × 2400 source pixel for pixel. A mismatched pair left Join disabled with a reason.
- Crop an animation and draw an arrow across a transparent margin. Read the [clipboard measurements](../docs/clipboard.md#animated-pictures-in-008). The saved files and fresh exports matched in each of GIF, WebP and animated PNG. Undo and flush restored all three original saved copies. In the video editor, keep the format and purpose through a trim, then choose All and check that all 60 frames return.

The signed 0.0.8 release ran 132 commands in an isolated Library with 5,000 entries. All 18 guide pictures matched an earlier development run byte for byte. The loopback receiver got the same PNG as the export. A separate observer counted 782 samples with zero visible development windows or activations.

A 156-frame recording at 1280 × 1280 used to fail when Preview tried to prepare all its marked frames at full size. Its temporary preview now keeps all 7.8 seconds at 784 × 784. While preparation was in progress, the command to move to the next picture returned in 53 ms. No request or partial file remained after cancellation.

## What ran in 0.0.7

- Open the dashboard, choose Freehand and trace a closed loop. Send the points through AppKit mouse-down, drag and release. Export the automatic result, repeat with Adjust and accept it. The 113-point loop made the same 135 × 243 image both ways. Repeating the last area on the same file also matched pixel for pixel. A second check repeated a selection with separate islands and covered pixels after restarting the resident.
- Copy to a named pasteboard. Ask for PNG and TIFF immediately from another process, then try again after a normal shutdown. A previous implementation returned two empty TIFFs in 128 reads. All 512 immediate reads after the fix contained data. Replacing the pasteboard before quitting left the newer owner's text in place. A noisy 3200 × 2500 picture used uncompressed TIFF to stay within the size limit.
- Change a capture outside an open editor, then try to copy, save, drag or compare its old revision. The resident refused stale requests before writing. Repeat a marked capture through a staged save and check that later edits refresh the saved file.
- Add text, crop and ask to cover private words. Check the visible picture. A note, expanding border or particles extending past the canvas makes the review incomplete. Step through the remaining outlines before sharing. See [private words](private-words.md) for known misses.
- Choose pictures in a different order from their Library order. Join them across and down, then try overlapping page sections. Look for missing rows, repeated headers and redactions that disappear at a seam. Check the proposed dimensions and names before resizing a batch.
- Export changes in Compare, keep a cutout, copy a decoded QR code, search past the first thousand matches and add a timed mark to a trimmed sample movie. Check each result in its original view.

To regenerate the [guide](../docs/guide.md), build the signed app and pass a fresh output directory to `tools/pictures`. The command uses examples, a generated recording and a loopback receiver. Compare `reviewed.png` and `received.png` byte for byte. The release run reproduced all ten updated guide pictures exactly.

During that run, a separate observer watched for application activation and sampled on-screen window owners 525 times. It saw no development window, no activation and no sample with Shatter in front. It read no screen pixels. Physical shortcuts, multiple monitors, live audio and focus inside another full-screen app remain [hands-on checks](https://github.com/wlkr-si/shatter/issues/53).
