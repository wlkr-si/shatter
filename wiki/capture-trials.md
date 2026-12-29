# Trying Shatter without moving anyone's windows

Use the [offscreen walkthrough](../docs/guide.md#try-shatter-offscreen) to drive the real selector and Library on the sample dashboard. In a development session, require `offscreen: true` before driving the window. A hidden or unfocused desktop window can still rearrange other windows in a tiled workspace.

## What ran in 0.0.7

- Open the dashboard, choose Freehand and trace a closed loop. Send the points through AppKit mouse-down, drag and release. Export the automatic result, repeat with Adjust and accept it. The 113-point loop made the same 135 × 243 image both ways. Repeating the last area on the same file also matched pixel for pixel. A second check repeated a selection with separate islands and covered pixels after restarting the resident.
- Copy to a named pasteboard. Ask for PNG and TIFF immediately from another process, then try again after a normal shutdown. A previous implementation returned two empty TIFFs in 128 reads. All 512 immediate reads after the fix contained data. Replacing the pasteboard before quitting left the newer owner's text in place. A noisy 3200 × 2500 picture used uncompressed TIFF to stay within the size limit.
- Change a capture outside an open editor, then try to copy, save, drag or compare its old revision. The resident refused stale requests before writing. Repeat a marked capture through a staged save and check that later edits refresh the saved file.
- Add text, crop and ask to cover private words. Check the visible picture. A note, expanding border or particles extending past the canvas makes the review incomplete. Step through the remaining outlines before sharing. See [private words](private-words.md) for known misses.
- Choose pictures in a different order from their Library order. Join them across and down, then try overlapping page sections. Look for missing rows, repeated headers and redactions that disappear at a seam. Check the proposed dimensions and names before resizing a batch.
- Export changes in Compare, keep a cutout, copy a decoded QR code, search past the first thousand matches and add a timed mark to a trimmed sample movie. Check each result in its original view.

To regenerate the [guide](../docs/guide.md), build the signed app and pass a fresh output directory to `tools/pictures`. The command uses examples, a generated recording and a loopback receiver. Compare `reviewed.png` and `received.png` byte for byte. The release run reproduced all ten updated guide pictures exactly.

During that run, a separate observer watched for application activation and sampled on-screen window owners 525 times. It saw no development window, no activation and no sample with Shatter in front. It read no screen pixels. Physical shortcuts, multiple monitors, live audio and focus inside another full-screen app remain [hands-on checks](https://github.com/wlkr-si/shatter/issues/53).
