---
version: alpha
name: Shatter
description: Everything a person sees in Shatter, from the frozen screen to the finished picture.
colors:
  primary: "#010101"
  surface-page: "#ffffff"
  surface-sunken: "#f7f7f7"
  content-primary: "#010101"
  content-secondary: "#696969"
  border-subtle: "#ebebeb"
  focus-ring: "#087d3d"
  danger: "#b42318"
  icon-green: "#27c278"
  icon-green-shade: "#0e9159"
  icon-red: "#ff7065"
  icon-red-shade: "#d2352c"
  icon-amber: "#f7a928"
  icon-amber-shade: "#cf7709"
  icon-blue: "#3daaec"
  icon-blue-shade: "#1772bd"
  icon-violet: "#a987f3"
  icon-violet-shade: "#7050cb"
  icon-slate: "#8f9eab"
  icon-slate-shade: "#617080"
  icon-pale: "#f1f8f4"
  icon-pale-shade: "#c3d3cc"
  icon-ink: "#16201c"
typography:
  sans:
    fontFamily: Geist
  mono:
    fontFamily: Geist Mono
rounded:
  sm: 3px
  md: 4px
  lg: 6px
  xl: 8px
spacing:
  gutter: 24px
  gutter-sm: 16px
---

## Overview

Shatter keeps the captured picture at the center of a compact Mac workspace. Use the studio look on a quiet grain of light. Color belongs to the picture, the accent and the icons of things a person picks. Keep everything else neutral.

## Colors

Use the accent for window control focus, selection and confirmation. Green is the default. For a custom accent, adjust its lightness against the light and dark themes so it meets WCAG AA for text on the control surfaces. Use the document colors for annotation swatches. Put errors in the danger color beside a way back. Use the icon colors only inside icons, with the same values in both themes.

## Themes

Default to the system appearance and offer explicit light and dark modes. A picture request can set its own theme. Keep geometry, picture pixels and mark colors identical across themes.

| Role | Dark |
| --- | --- |
| primary | #f7f7f7 |
| surface-page | #010101 |
| surface-sunken | #0a0a0a |
| content-primary | #f7f7f7 |
| content-secondary | #a0a0a0 |
| border-subtle | #262626 |
| focus-ring | #33f282 |
| danger | #ff938a |

## Ground

The window stands on [Astral](https://wlkr.si/prism/look/light.md#astral), light drawn in grains. It is even across the whole window and barely there: black at a glance, with the smallest trace of grain up close. Shane found the first version, 0.0.3, far too strong in the open app on 29 December 2026.

- Judge it in the open window or in a crop at one picture pixel to one screen pixel. A shrunken screenshot blends the grains and looks calmer than the app.
- Settings has a slider for the grain and one for the highlight, because screens differ. Each fades one picture from nothing at 0 to its strongest at 100. Shane chose the defaults, 43 and 45, with those sliders in the open app. Leave them there.
- Keep the grain still and even. Never give it a shape, a bright spot or movement.
- Leave menus, fields, cards and the mat around a picture solid, so they sit on the grain.
- Show transparent pixels in the editor over quiet checks, eight points to a side. Keep the checks inside the picture and out of every export.
- Add the highlight only where there is room: an empty page, the capture details and the Capture menu. It is one soft crack of light in the lower right corner, a sheen and not specks, running from upper right to lower left like the shading in the icons. Leave it out of lists, small menus and Settings, except while its slider is being set.
- Keep text over either one at 4.5 to 1 or better, even at 100.
- With Increase Contrast, draw neither.

The pictures are in `app/assets/astral`, drawn by `scripts/astral.mjs` in [the Prism pictures repository](https://github.com/wlkr-si/board). Change them there.

## Typography

Use Geist medium for active controls and headings, regular for labels and Geist Mono for dimensions and measurements. Truncate a long name before it crowds the actions.

## Layout

Keep navigation in the draggable title bar clear of the window controls. Give the picture the space left after the tools and inspector. Let the grid lose columns as the window narrows. Align settings in named groups with labels leading and controls trailing. Make every group searchable. Compact is the default. Roomy increases row and control spacing without scaling the pictures.

## Components

Translate wlkr/ui buttons, inputs, switches and segmented choices into Rune with compact hit areas and visible keyboard focus. Give icon buttons accessible names, stable command keys and shortcuts. Use the rendered file on the canvas and paint the gesture and handles above it until release.

### Icons

The Mac icon is an ivory bone broken in two on a charcoal square. Tip the halves away from each other along a rising diagonal and leave daylight between their jagged ends. Keep the three loose shards bright and separate. The silhouette should still read at menu size. The bone is a nod to Blood and Anomaly.

In the menu bar, use the bone alone as an 18-point macOS template. Open the break and give the shards extra space so the silhouette survives at 1×. Let the system choose its color.

Give a full color icon to anything a person picks: a tool in the picture or video editor, a shape, a layer, a page in Tools, a choice in the Capture menu, a folder or picture in remote storage, or a button on the selection, preview, pins and recording control. Color a warning too. Keep the tabs as words. In the window, draw small commands such as undo, zoom, move, show and remove as one-color lines in the text color, so they stay quieter than the tools beside them. On the Mac panels, only Close, Back and the options button stay SF Symbols in one color.

Choose the color by the job, so tools that do similar work look related.

| Color | Job |
| --- | --- |
| Green | Capturing, and changing the shape of a picture |
| Red | Marks drawn on a picture, stopping and removing |
| Amber | Light, emphasis, folders, warnings and going back |
| Blue | Pictures, moving around them and playing them |
| Violet | Words, numbers and links |
| Slate | Hiding, hardware and the quieter half of an icon |

- Shade the whole drawing with one straight crack from the upper right to the lower left, light above it and shade below, like a facet of the app icon. Never split an icon down the middle.
- Use flat shapes with crisp corners on a 24-unit grid. Keep lines at least 2.4 units wide, or 1.7 inside a shape, so they hold at 16 points.
- Keep pale and ink inside a colored shape so every outer edge reads on both themes. Only the Mac pointer is drawn in them alone.
- Put the shard from the app icon where it marks what a capture keeps.
- Show sound, a microphone or a layer that is switched off in slate with a red slash. The pointer loses its amber ring instead, because it still shows in the recording.
- Switch an active tool to its solid form in the accent. Use the solid form on any accent fill, never the color one. Fade a disabled icon to about a third.
- Show icons at 18 points in tool rails and lists of tools, and at 16 in menus, rows, layers and compact rails.
- Draw each icon from a Lucide shape or from scratch. Never trace or adapt one from another app.

Keep Trash and Deselect at the trailing edge of the Library selection bar. Let the other actions wrap before them. When the selection changes, put buttons in their final positions immediately so one action never slides across another. Keep hover and press feedback.

Show Before on the left and After on the right in both comparison views. Use selection order and put Swap between the two names. Keep the selected change and the output choice when switching views.

### Updates

Show the version at the top of Settings, with the state and one next step at the trailing edge. Use the accent for a version that is ready to take. Name the work a restart is waiting for on the line below. Keep Cancel beside anything still in progress. In the menu, one item above Quit carries the same step.

### Motion

Use the same critically damped spring in the shutter and the window. Divide 9.25 by the target time in seconds for its angular frequency. Retarget from the current frame when the hand changes direction.

- Show the keyboard focus ring immediately. Tint on hover over 100 ms. Press to 97% and release over 125 ms each way. Keep text fields still.
- Carry the picture between its tile, Space preview and editor in 170 ms. Escape can reverse it at any point. Fade between neighbors over 100 ms and keep a ready image in view while the next one loads.
- Let the grid settle in 160 ms. Hold new arrivals while the pointer is over the grid. Keep the tools for a selection below the grid.
- Keep the selection in the order the person picked it. Space, Join and Copy follow that order. Inside Preview, put a short confirmation in the header and keep the controls still. Leave a failed save visible until dismissed.
- Open animations on the first frame unless autoplay is enabled. Always start paused with Reduce Motion. Keep Play and both frame controls beside the picture.
- Open panels and menus from their control at 95% over 160 ms. Leave at 96% over 100 ms. Give a removal one line of undo.
- Draw, resize, pan and magnify directly with the hand. Snap within four points of an edge or center and show a one-point guide. Hold Command to bypass snapping. Option at press also bypasses snapping. Stop a glide at the boundary or the next touch.
- With Reduce Motion, use Rune’s in-place fades of at most 180 ms. Skip travel, scale and inertial panning. Stop requesting frames at rest.

### On the screen

Highlight the frontmost window at the pointer, including floating panels. When cycling through the stack, put the position beside the dimensions. Keep a thin selection easy to grab by showing just the four side handles and leaving the center clear.

Keep the initial drag fast. A tool chosen before the release keeps the selection on screen, ready to draw. Keep the familiar tools in reach and put the rest in **Mark up**. Show the selected mark’s handles on the picture and its color and weight on the plate. The highlighter follows the hand and keeps its own color and weight.

When several areas are selected, show the active number beside the dimensions. Keep the controls and the size label clear of neighboring areas when space permits. Favor a smaller area inside a larger one when clicking through empty space. Give visible marks and handles first priority. Keep areas in creation order and steps in drawing order.

Use the same names for drawing tools in the selector and editor. Keep Arrow and Step active between marks. Label the three crop shapes and show transparent pixels on a quiet checkerboard. Use **1** for actual size and **Command–0** for Fit. Show typed labels on the picture before committing them. Keep the whole label as one undo step. Keep the text visible as it grows near an edge. Keep a callout’s tip on its subject. If the words cannot fit, show the draft beside the selection until it fits. Double-clicking a label selects its words for replacement. Escape cancels that change and leaves the selection in place.

Outline each selected mark and highlight its row in Layers. Show the count, shared colors and alignment controls together. Keep the final column for even spacing. Turn the alignment axes with the view. Leave room around the selection for resize handles. Place the size label outside that space.

Put Join’s ordered pictures beside a preview of the result. Let people move a frame, set its duration and watch the loop before saving. For scrolling pages show the assembled pixels and the output size. Keep both columns visible at the smallest supported width. Show a missing seam as two adjacent pictures. Highlight those same rows in the order list and put a verified match first. Wait for Insert before changing the order.

The selection, its buttons, the preview, pins and the recording control are drawn in `native/` with the system font, so they feel part of the Mac. The selection and the preview stay dark over any picture. The recording control and the menu use the app appearance, which defaults to the system. Give the recording control a visible edge in both appearances.

| Part | Value |
| --- | --- |
| Accent | `#33F282`, the dark theme's focus ring |
| Plate | White 0.035 at 96%, 6 px corners, solid with Reduce Transparency or Increase Contrast |
| Buttons on a plate | 29 by 29, icons at 18 pt, 4 px corners when active |
| Preview | 8 px corners, a 4 px edge around the picture and four 32 by 28 buttons on hover |
| Recording control | 200 by 44, 6 px corners, time at 14 pt medium |

Every button without words shows its name on hover, with its key when it has one. Draw the name beside the buttons over a frozen screen, because macOS shows no tooltips there. Use the editor’s keys for tools shared with the selection.

Anchor the capture preview to the chosen corner of the chosen display. Scale the preview and its button targets together.

On a video preview, put Play Video over the center of the picture and the length in the lower-left corner. On a failed save, show one short message and one action that opens the retained capture.

Put display choices under Capture Screen and utilities under Tools.

While recording or capturing a scrolling area, put its Stop action and elapsed time first in the menu. Hide the corresponding Start actions until the session ends.

Corners are 3 px for color swatches, 4 px inside a control, 6 px for controls, pictures and plates, and 8 px for menus, notices and the preview.

Keep menus above everything else on the page and notices clear of the buttons below them.

## Words

Use American spelling and one name for each thing. Command, request and setting names keep their own spelling, such as `region`, `toast` and `cover`.

| Say | For | Instead of |
| --- | --- | --- |
| Capture | Anything Shatter keeps in the Library | Screenshot, item |
| Area | The part of the screen someone selects | Region |
| Screen | One whole display | Full screen |
| Picture | A still capture or a file placed on one | Image |
| Video | A moving capture or file | Movie |
| Recording | A video made by Shatter | |
| Redact | A solid cover that hides what is under it | Cover, black out |
| Preview | The card in the corner after a capture, and the large view on Space | Toast |
| Uploader | A folder, server or site that receives captures | Destination |
| Workflow | Saved steps | Task |
| Shortcut | Keys, shown as ⌃⌥⇧⌘ and the key in that order | Hotkey |
| Save | Write to the save folder | |
| Export | Write to a path the person gives | Save as |
| Share | Send to an uploader or the Mac's share menu | |
| Trash | Where removed captures go | Delete |

Name a menu item by its action and thing, such as Capture Area, Record Screen or Stop Recording. Menus on the Mac use title case. The window uses sentence case. Labels and notices of a few words take no period, and full sentences do.

Show a length as `0:04`, with hours only from one hour up. The video page uses seconds to two places because people cut there. Show sizes as `1200 × 800`.

## Do's and Don'ts

- Use plain verbs and short names. Keep explanations, ornamental dividers and any decoration beyond the ground out of the window.
- Never use ticket notches or perforations.
