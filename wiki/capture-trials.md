# Trying Shatter without moving anyone's windows

Use the [offscreen walkthrough](../docs/guide.md#try-shatter-offscreen) to drive the real selector and Library on the sample dashboard. In a development session, require `offscreen: true` before driving the window. A hidden or unfocused desktop window can still rearrange other windows in a tiled workspace.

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
