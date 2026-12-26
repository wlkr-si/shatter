# ShareX parity

Scope: the public capability, documentation and changelog pages at getsharex.com. ShareX is Windows software; `Windows only` means a behavior depends on Windows shell, APIs or conventions. “Missing” means no matching Shatter command is named by issues #2–#12. Planned commands are identified by their issue and command name.

## Capture

| Ability | What it does | ShareX source | Shatter |
| --- | --- | --- | --- |
| Fullscreen | Capture the full desktop | [ShareX](https://getsharex.com/) | `capture screen` (#3) |
| Active window | Capture the active window | [ShareX](https://getsharex.com/) | `capture window` (#3) |
| Active monitor | Capture the monitor in use | [ShareX](https://getsharex.com/) | `capture screen` with display selection (#3) |
| Window menu | Pick a window to capture | [ShareX](https://getsharex.com/) | `windows`, `capture window` (#3) |
| Monitor menu | Pick a display to capture | [ShareX](https://getsharex.com/) | `displays`, `capture screen` (#3) |
| Region | Select and capture screen coordinates | [Region capture](https://getsharex.com/docs/region-capture) | `capture region` (#3); `overlay` (#4) |
| Last region | Repeat the previous selection | [Region capture](https://getsharex.com/docs/region-capture) | `capture last` (#3); `overlay` (#4) |
| Custom region | Capture a saved or preset rectangle | [Region capture](https://getsharex.com/docs/region-capture) | `capture region`; `overlay` (#3, #4) |
| Screen recording | Record screen, window or area to video | [ShareX](https://getsharex.com/) | `record start|pause|resume|stop|status` (#8) |
| GIF recording | Record screen to GIF | [ShareX](https://getsharex.com/) | `record start`; `video ...` (#8) |
| Scrolling capture | Scroll and stitch a long page | [Scrolling screenshot](https://getsharex.com/docs/scrolling-screenshot) | `scroll start|status|stop`, `stitch FILES` (#9) |
| Auto capture | Repeated captures on a timer | [ShareX](https://getsharex.com/) | missing |
| Drag-and-drop capture or upload | Drop files into ShareX to process or upload | [ShareX](https://getsharex.com/) | `import FILE` (#2); upload route missing |

## After-capture tasks

| Ability | What it does | ShareX source | Shatter |
| --- | --- | --- | --- |
| Quick task menu | Choose the next action after capture | [ShareX](https://getsharex.com/) | `workflow run` (#10) |
| After-capture window | Review or choose post-capture actions | [ShareX](https://getsharex.com/) | `workflow run` (#10) |
| Beautify image | Apply an image beautification treatment | [ShareX](https://getsharex.com/) | missing |
| Add image effects | Apply an ordered effect preset | [Image effects](https://getsharex.com/docs/image-effects) | `effects apply` (#12) |
| Open in image editor | Annotate and continue a capture workflow | [Image editor](https://getsharex.com/docs/image-editor) | `edit ID` (#5) |
| Open in photo editor | Open a photo editing tool | [ShareX](https://getsharex.com/) | missing |
| Copy image to clipboard | Copy rendered pixels | [ShareX](https://getsharex.com/) | `clipboard.write` (#3) |
| Pin to screen | Keep an image above other windows | [Pin to screen](https://getsharex.com/docs/pin-to-screen) | `pin` (#7) |
| Print image | Send the image to a printer | [Image editor](https://getsharex.com/docs/image-editor) | missing |
| Save image to file | Save using configured path and naming | [ShareX](https://getsharex.com/) | `workflow ...`, `name preview` (#10) |
| Save image as | Choose a destination path for the image | [ShareX](https://getsharex.com/) | `export` (#5) |
| Save thumbnail | Write a thumbnail image | [ShareX](https://getsharex.com/) | `image.thumb` (#3) |
| Perform actions | Run a configured program with input/output paths | [Actions](https://getsharex.com/actions) | `workflow ...` (#10) |
| Copy file | Copy the capture file itself | [ShareX](https://getsharex.com/) | `history show` (#2); file copy missing |
| Copy file path | Copy the capture path | [ShareX](https://getsharex.com/) | `history show` (#2); clipboard path missing |
| Copy folder path | Copy the containing folder path | [ShareX](https://getsharex.com/) | missing |
| Show file in Explorer | Reveal a file in Windows Explorer | [ShareX](https://getsharex.com/) | Windows only: Explorer integration |
| Analyze image | Inspect image properties/content | [ShareX](https://getsharex.com/) | `image.info` (#3) |
| Scan QR code | Read a QR code in an image | [ShareX](https://getsharex.com/) | `codes.read` (#7) |
| Recognize text | OCR text in an image | [OCR](https://getsharex.com/docs/ocr) | `text` (#7) |
| Before-upload window | Review or change upload destination and options | [ShareX](https://getsharex.com/) | `share ID` (#11); review window missing |
| Upload image | Upload the resulting image | [ShareX](https://getsharex.com/) | `share ID` (#11) |
| Delete locally | Remove the local capture file | [ShareX](https://getsharex.com/) | `history remove` (#2), to trash |

## Upload and after-upload

| Ability | What it does | ShareX source | Shatter |
| --- | --- | --- | --- |
| Upload file | Upload a file to a configured destination | [Custom uploader](https://getsharex.com/docs/custom-uploader) | `share ID` (#11) |
| Upload folder | Upload files from a folder | [ShareX](https://getsharex.com/) | missing |
| Upload clipboard | Upload clipboard contents | [ShareX](https://getsharex.com/) | `clipboard.read`, `share ID` (#3, #11) |
| Upload text | Send text to a text destination | [Custom uploader](https://getsharex.com/docs/custom-uploader) | `share ID` (#11) |
| Upload from URL | Fetch a URL and upload its content | [Custom uploader](https://getsharex.com/docs/custom-uploader) | missing |
| Shorten URL | Send a URL to a shortener | [Custom uploader](https://getsharex.com/docs/custom-uploader) | `uploader ...` (#11); URL shortener destination planned |
| Watch folder | Import new files as they arrive | [ShareX](https://getsharex.com/) | `watch` (#10) |
| After-upload window | Choose what to do with upload results | [ShareX](https://getsharex.com/) | missing |
| Share URL | Open system sharing for a result | [ShareX](https://getsharex.com/) | missing |
| Copy URL | Copy returned upload link | [ShareX](https://getsharex.com/) | `share ID` (#11) |
| Open URL | Open returned link in a browser | [ShareX](https://getsharex.com/) | missing |
| Show QR code | Display a QR code for the returned URL | [ShareX](https://getsharex.com/) | `codes.make` (#7); result window missing |

### Custom uploader fields and syntax

| Ability | What it does | ShareX source | Shatter |
| --- | --- | --- | --- |
| Name and destination type | Name an uploader and choose image, text, file, shortener or URL-sharing type | [Custom uploader](https://getsharex.com/docs/custom-uploader) | `uploader import|list|show|set` (#11) |
| Version | Identify the `.sxcu` schema version | [Custom uploader](https://getsharex.com/docs/custom-uploader) | `uploader import|set` (#11) |
| Request method and URL | Configure GET, POST, PUT, PATCH or DELETE and endpoint | [Custom uploader](https://getsharex.com/docs/custom-uploader) | `uploader import|set` (#11) |
| Parameters and headers | Add query values and HTTP headers | [Custom uploader](https://getsharex.com/docs/custom-uploader) | `uploader import|set` (#11) |
| Body type and arguments | None, multipart, URL-encoded, JSON, XML or binary body | [Custom uploader](https://getsharex.com/docs/custom-uploader) | `uploader import|set` (#11) |
| File form name | Select the multipart file field | [Custom uploader](https://getsharex.com/docs/custom-uploader) | `uploader import|set` (#11) |
| Result URL, thumbnail, deletion and error | Parse success and failure values from the response | [Custom uploader](https://getsharex.com/docs/custom-uploader) | `uploader import|set|test`, `share ID` (#11) |
| Response syntax | Resolve response, response URL, headers, JSON, XML and regex values | [Custom uploader](https://getsharex.com/docs/custom-uploader) | `uploader ...` (#11) |
| Input and filename syntax | Pass source text, URL or file name into a request | [Custom uploader](https://getsharex.com/docs/custom-uploader) | `uploader ...` (#11) |
| Random, select and inputbox | Choose values dynamically or ask for request input | [Custom uploader](https://getsharex.com/docs/custom-uploader) | missing |
| Outputbox and base64 | Show parsed output or encode text for a request | [Custom uploader](https://getsharex.com/docs/custom-uploader) | missing |
| Uploader deletion link | Return a link that deletes an uploaded item | [Custom uploader](https://getsharex.com/docs/custom-uploader) | `share ID` (#11) |

## Annotation and image effects

| Ability | What it does | ShareX source | Shatter |
| --- | --- | --- | --- |
| Select, move, resize and order marks | Edit existing annotations and layers | [Image editor](https://getsharex.com/docs/image-editor) | `edit ID` (#5) |
| Rectangle, ellipse, line and arrow | Draw basic shapes and pointers | [Image editor](https://getsharex.com/docs/image-editor) | `edit ID` (#5) |
| Freehand, text and speech balloon | Draw or place text annotations | [Image editor](https://getsharex.com/docs/image-editor) | `edit ID` (#5) |
| Step, image, emoji and cursor | Add numbered steps, pictures, emoji or pointer | [Image editor](https://getsharex.com/docs/image-editor) | `edit ID` (#5); emoji mark missing |
| Clone | Paint an area using pixels from another area | [ShareX](https://getsharex.com/) | missing |
| Highlight, smart eraser and blur | Emphasize or obscure image areas | [Image editor](https://getsharex.com/docs/image-editor) | `edit ID` (#5) |
| Pixelate, magnify and spotlight | Obscure, enlarge or isolate an area | [Image editor](https://getsharex.com/docs/image-editor) | `edit ID` (#5) |
| Crop and cut out | Crop bounds or remove a strip | [Image editor](https://getsharex.com/docs/image-editor) | `edit ID` (#5) |
| Background and image effects | Set a backdrop or process the whole image | [Image effects](https://getsharex.com/docs/image-effects) | `edit ID`, `effects ...` (#5, #12) |
| Presets | Save, order, duplicate and apply effect sequences | [Image effects](https://getsharex.com/docs/image-effects) | `effects list|preview|apply` (#12) |
| Preset packages | Import a `.sxie` preset with its images | [Image effects](https://getsharex.com/docs/image-effects) | Missing (#12). The public guide describes packaging and import but omits the package layout and settings schema. |
| Drawings | Backgrounds, images, particles, text and borders | [Image effects](https://getsharex.com/docs/image-effects) | `effects ...` (#12) |
| Geometry | Auto crop, canvas, crop, flip, proportions, resize, rotate, corners, scale and skew | [Image effects](https://getsharex.com/docs/image-effects) | `effects ...` (#12) |
| Color adjustments | Opacity, brightness, contrast, gamma, hue, saturation, grayscale, sepia and color changes | [Image effects](https://getsharex.com/docs/image-effects) | `effects ...` (#12) |
| Filters | Blur, edge detection, emboss, glow, outline, pixelate, reflection, RGB split, shadow, sharpen, smooth and torn/wave edges | [Image effects](https://getsharex.com/docs/image-effects) | `effects ...` (#12) |

## Productivity tools

| Ability | What it does | ShareX source | Shatter |
| --- | --- | --- | --- |
| Color picker | Choose a color and convert color representations | [Color picker](https://getsharex.com/docs/color-picker) | `color` (#3); color picker/converter planned (#14) |
| Mouse highlighter | Show pointer and click emphasis | [ShareX](https://getsharex.com/) | missing |
| Ruler | Measure screen pixels and rectangles | [Ruler](https://getsharex.com/docs/ruler) | `ruler` planned (#14) |
| Screen color picker | Sample and copy a screen pixel | [Screen color picker](https://getsharex.com/docs/screen-color-picker) | `color` (#3) |
| Background remover | Remove image background | [ShareX](https://getsharex.com/) | missing |
| Icon converter | Convert image to icon formats | [ShareX](https://getsharex.com/) | missing |
| Image beautifier | Add presentation framing and polish | [ShareX](https://getsharex.com/) | missing |
| Image combiner | Arrange multiple images in one image | [Image combiner](https://getsharex.com/docs/image-combiner) | `combine` planned (#14) |
| Image comparer | Reveal or diff two images and report similarity | [Image comparer](https://getsharex.com/docs/image-comparer) | `compare` planned (#14) |
| Image converter | Convert image formats | [ShareX](https://getsharex.com/) | `image.convert` (#3) |
| Image resizer | Resize image files | [ShareX](https://getsharex.com/) | `effects ...` (#12); batch tool missing |
| Image splitter | Split an image into tiles | [ShareX](https://getsharex.com/) | `split` planned (#14) |
| Image thumbnailer | Create thumbnail files | [ShareX](https://getsharex.com/) | `image.thumb` (#3) |
| Image viewer | View an image file | [ShareX](https://getsharex.com/) | `open.path` (#14) |
| Image watermark | Place a text or image watermark | [ShareX](https://getsharex.com/) | `effects ...` (#12) |
| Animated GIF maker and trimmer | Make or trim an animated GIF | [ShareX](https://getsharex.com/) | `video gif`, `video trim` (#8) |
| Video converter and trimmer | Convert video or trim its timeline | [ShareX](https://getsharex.com/) | `video trim` (#8); general conversion missing |
| Video player and thumbnailer | Play a video or extract a thumbnail | [ShareX](https://getsharex.com/) | `video.info`, `video.frame` (#8) |
| Hash checker | Calculate or compare file hashes | [Hash checker](https://getsharex.com/docs/hash-checker) | `hash` planned (#14) |
| Index folder | Build an index of files in a folder | [ShareX](https://getsharex.com/) | `index` planned (#14) |
| Metadata | Inspect file metadata | [ShareX](https://getsharex.com/) | missing |
| Remote storage browser | Browse remote storage | [ShareX](https://getsharex.com/) | missing |
| Borderless window | Remove window borders for presentation | [ShareX](https://getsharex.com/) | `window` tools planned (#14) |
| Clipboard viewer | Inspect clipboard contents | [ShareX](https://getsharex.com/) | `clipboard.read` (#3); viewer missing |
| Inspect window | Inspect a window and its controls | [ShareX](https://getsharex.com/) | `windows` (#3); inspector detail missing |
| Monitor test | Display patterns for checking monitors | [ShareX](https://getsharex.com/) | `monitor test` planned (#14) |
| Network monitor | Show network activity | [ShareX](https://getsharex.com/) | missing |

## Settings groups

| Ability | What it configures | ShareX source | Shatter |
| --- | --- | --- | --- |
| Capture | Display/window/region behavior and capture options | [Region capture](https://getsharex.com/docs/region-capture), [changelog](https://getsharex.com/changelog) | `settings list|get|set|apply` (#2); capture settings planned (#3, #4) |
| Screen recorder | Format, frame rate, pointer, audio and recorder controls | [changelog](https://getsharex.com/changelog) | `settings ...`, `record ...` (#2, #8) |
| Image | Formats, quality, naming and image-effect options | [Image effects](https://getsharex.com/docs/image-effects) | `settings ...`, `name preview` (#2, #10) |
| Upload | Destination, upload naming and uploader configuration | [Custom uploader](https://getsharex.com/docs/custom-uploader) | `settings ...`, `uploader ...` (#2, #11) |
| Tools | Tool-specific behavior and screen-color output formats | [Screen color picker](https://getsharex.com/docs/screen-color-picker) | `settings ...` (#2) |
| Region capture | Selection behavior, mouse actions, toolbar and quick capture | [Region capture](https://getsharex.com/docs/region-capture) | `settings ...`, `overlay ...` (#2, #4) |
| Actions | External program path, arguments, output extension and visibility | [Actions](https://getsharex.com/actions) | `workflow ...` (#10) |
| General and notifications | Startup, task notifications and click actions | [Image editor](https://getsharex.com/docs/image-editor), [changelog](https://getsharex.com/changelog) | `settings ...` (#2) |
| Advanced | Integration, task behavior, history and application options | [changelog](https://getsharex.com/changelog) | `settings ...` (#2) |
| Theme | Theme, spacing, accent color and window presentation | [changelog](https://getsharex.com/changelog) | `settings ...` (#2); window presentation in #6 |
| Hotkeys | Global shortcuts assigned to capture and tool actions | [Region capture](https://getsharex.com/docs/region-capture), [changelog](https://getsharex.com/changelog) | `settings ...` (#2); `overlay` hotkeys (#4) |
| Image editor | Toolbar contents, order and shortcuts | [Image editor](https://getsharex.com/docs/image-editor) | `edit ...` (#5); configurable editor shortcuts missing |

## Documented hotkey and interaction actions

ShareX's command-line page says any hotkey action can be invoked, but points to its source enum for the full action list. That source is out of scope here; this table covers actions explicitly named in public documentation.

| Ability | What it does | ShareX source | Shatter |
| --- | --- | --- | --- |
| Capture hotkey actions | Run fullscreen, window, monitor, region, last region, recording or scrolling capture from a shortcut | [ShareX](https://getsharex.com/), [command line](https://getsharex.com/docs/command-line-arguments) | capture commands (#3, #4, #8, #9); global hotkey setup `settings ...` (#2, #4) |
| Named CLI hotkey examples | Invoke `RectangleRegion`, `PrintScreen`, `ClipboardUpload` or `ScreenColorPicker` as a command-line task | [Command line](https://getsharex.com/docs/command-line-arguments) | `capture region`, `capture screen`, `clipboard.read`, `color` (#3); hotkey compatibility missing |
| Workflow hotkey | Run a named capture workflow | [Command line](https://getsharex.com/docs/command-line-arguments) | `workflow run` (#10) |
| File editor and utility actions | Open editor, OCR, QR, metadata, strip metadata, hash, image effects or video converter for a file | [Command line](https://getsharex.com/docs/command-line-arguments) | `edit`, `text`, `codes`, `effects`, `video` (#5, #7, #8, #12) |
| Editor mark shortcuts | Select, draw marks, crop, cut out, undo, redo, move, reorder, copy and paste | [Image editor](https://getsharex.com/docs/image-editor) | `edit ...` (#5); keyboard bindings missing |
| Editor finish shortcuts | Continue, cancel, copy, save, save as, pin, print and upload | [Image editor](https://getsharex.com/docs/image-editor) | `edit ...`, `pin`, `share` (#5, #7, #11); shortcut bindings missing |
| Region interaction | Select, move, resize, snap, confirm or cancel a region | [Region capture](https://getsharex.com/docs/region-capture) | `overlay ...` (#4) |
| Pin interaction | Move, close, reset, minimize, scale, fade and copy a pinned image | [Changelog](https://getsharex.com/changelog) | `pin.open|list|set|shot|close` (#7); click-through also planned (#7) |
| Command-line workflow | Run workflows, upload files, open tools, import uploader/effect files and auto-close | [Command line](https://getsharex.com/docs/command-line-arguments) | `shatter` commands and `workflow ...` (#2, #10, #11, #12); compatibility flags missing |
| CLI launch flags | Multiple instances, portable mode, silent tray start, sandbox settings and autoclose | [Command line](https://getsharex.com/docs/command-line-arguments) | `up`, `serve` (#2); Windows only: ShareX portable and tray launch conventions |
| Setup CLI switches | Silent install, very silent install, skip launch and update mode | [Command line](https://getsharex.com/docs/command-line-arguments) | Windows only: ShareX setup installer |
| Registry policy values | Disable update checks, uploads or logs, and set the personal path | [Command line](https://getsharex.com/docs/command-line-arguments) | Windows only: Windows registry settings |

## Still unowned by issues #2–#12, ranked

1. **Upload breadth and follow-up:** folder and URL uploads, URL shorteners and sharing destinations, after-upload chooser, open/share URL, and complete `.sxcu` interactive syntax (`select`, `inputbox`, `outputbox`, dynamic values). #11 covers the file format and upload path, but not all interaction and upload modes.
2. **Documented general tools:** background removal, icon conversion, beautification, mouse highlighter, metadata, remote storage browser, network monitor, clone annotation and complete clipboard/window inspectors. Most are named in #14; no issue #2–#12 owns them.
3. **Capture automation:** timed auto capture, configured window capture, and complete global hotkey action catalog. #3, #4 and #8 own primary capture paths, not all automation variants.
4. **Workflow and file convenience tasks:** print, open/reveal path, copy file/folder path, post-upload actions, and compatibility with ShareX command-line flags. #10 owns workflows generally, but not these specific task actions.
5. **Settings and editor interaction parity:** complete documented settings values and keyboard customization for editor/region tools. #2 and #6 provide settings and UI foundations, but don't name all ShareX-specific knobs or bindings.
6. **Image/video utilities beyond the core path:** photo editor, general video conversion/player, standalone batch resizer, and some file metadata tasks. #8 covers record/GIF/trim/frame; #12 covers effects; #14 names several other image utilities.

The current public documentation's command-line page refers to an enum in ShareX source for the complete hotkey action catalog. That undocumented-in-public-pages list is intentionally not reconstructed here.
