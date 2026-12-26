---
version: alpha
name: Shatter
description: The Mac window for a capture, from the library to the finished picture.
colors:
  primary: "#010101"
  surface-page: "#ffffff"
  surface-sunken: "#f7f7f7"
  content-primary: "#010101"
  content-secondary: "#696969"
  border-subtle: "#ebebeb"
  focus-ring: "#087d3d"
  danger: "#b42318"
typography:
  sans:
    fontFamily: Geist
  mono:
    fontFamily: Geist Mono
rounded:
  md: 4px
  lg: 6px
spacing:
  gutter: 24px
  gutter-sm: 16px
---

## Overview

Shatter keeps the captured picture at the centre of a compact Mac workspace. Use the studio look. Let the picture supply the light and colour.

## Colors

Reserve green for focus, selection and confirmation. Keep annotation swatches faithful to the document. Put errors in the danger colour beside a way back.

## Themes

Follow the system appearance unless a picture request sets the theme. Keep geometry, picture pixels and mark colours identical across themes.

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

## Typography

Use Geist medium for active controls and headings, regular for labels and Geist Mono for dimensions and measurements. Truncate a long name before it crowds the actions.

## Layout

Keep navigation in the draggable title bar clear of the window controls. Give the picture the space left after the tools and inspector. Let the grid lose columns as the window narrows. Align settings in rows with names leading and controls trailing.

## Components

Translate wlkr/ui buttons, inputs, switches and segmented choices into Rune with compact hit areas and visible keyboard focus. Give icon buttons accessible names, stable command keys and shortcuts. Use the rendered file on the canvas and paint the gesture and handles above it until release.

### Motion

Use the same critically damped spring in the shutter and the window. Divide 9.25 by the target time in seconds for its angular frequency. Retarget from the current frame when the hand changes direction.

- Show the keyboard focus ring immediately. Tint on hover over 100 ms. Press to 97% and release over 125 ms each way. Keep text fields still.
- Carry the picture between its tile, Space preview and editor in 170 ms. Escape can reverse it at any point. Fade between neighbours over 100 ms and keep a ready image in view while the next one loads.
- Let the grid settle in 160 ms. Hold new arrivals while the pointer is over the grid. Keep the tools for a selection below the grid.
- Open panels and menus from their control at 95% over 160 ms. Leave at 96% over 100 ms. Give a removal one line of undo.
- Draw, resize, pan and magnify directly with the hand. Snap within four points of an edge or centre and show a one-point guide. Hold Command to bypass snapping. Option at press also bypasses snapping. Stop a glide at the boundary or the next touch.
- With Reduce Motion, use Rune’s in-place fades of at most 180 ms. Skip travel, scale and inertial panning. Stop requesting frames at rest.

## Do's and Don'ts

- Use plain verbs and short names. Keep explanations, decorative artwork and ornamental dividers out of the window.
- Never use ticket notches or perforations.
