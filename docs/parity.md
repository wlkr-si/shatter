# ShareX parity

This inventory follows the public ShareX documentation and changelog linked below. Run commands with `shatter` and use `shatter describe COMMAND --json` for the request name, arguments and options. Replace uppercase placeholders with your own values. Each row names the Mac command and any limits on what it covers.

Use examples and new output paths for file work. Ask before capturing the screen, replacing the clipboard, showing a live tool, printing or uploading. `--front` can show a window or cover a display. `--dry-run` previews changes. Only send finished exports when marks or redactions matter. Folder and URL uploads send the original bytes, including metadata.

## Capture

| Ability | What it does | ShareX source | Shatter |
| --- | --- | --- | --- |
| Fullscreen | Capture the full desktop | [ShareX](https://getsharex.com/) | `capture screen --all` for the whole desktop |
| Active window | Capture the active window | [ShareX](https://getsharex.com/) | `capture window` for the front window, or `capture window --app APP --title TEXT` |
| Active monitor | Capture the monitor in use | [ShareX](https://getsharex.com/) | Use the display from `pointer` with `capture screen --display ID` |
| Window menu | Pick a window to capture | [ShareX](https://getsharex.com/) | `windows` then `capture window --id ID` |
| Monitor menu | Pick a display to capture | [ShareX](https://getsharex.com/) | `displays` then `capture screen --display ID` |
| Region | Select and capture screen coordinates | [Region capture](https://getsharex.com/docs/region-capture) | `capture region X Y W H` or `overlay open --front` |
| Last region | Repeat the previous selection | [Region capture](https://getsharex.com/docs/region-capture) | `capture last` or `overlay key l` during selection |
| Custom region | Capture a saved or preset rectangle | [Region capture](https://getsharex.com/docs/region-capture) | `workflow set NAME FILE` with a region capture, then `workflow run NAME` |
| Screen recording | Record screen, window or area to video | [ShareX](https://getsharex.com/) | `record start` with --display, --window or --area, then `record pause`, `record resume` and `record stop` |
| GIF recording | Record screen to GIF | [ShareX](https://getsharex.com/) | `record start --gif --duration 5` or `video gif FILE --out clip.gif` |
| Scrolling capture | Scroll and stitch a long page | [Scrolling screenshot](https://getsharex.com/docs/scrolling-screenshot) | `scroll start --area X Y W H`, `scroll status`, `scroll stop` or `stitch FILES` |
| Auto capture | Repeated captures on a timer | [ShareX](https://getsharex.com/) | `capture screen --every 5 --limit 12 --skip-unchanged`, `capture status`, `capture stop` |
| Drag-and-drop capture or upload | Drop files into ShareX to process or upload | [ShareX](https://getsharex.com/) | `import FILE --workflow NAME` processes a file. `system open FILE upload` runs the Finder upload action. `toast show FILE --front` gives a draggable output preview. |

## After-capture tasks

| Ability | What it does | ShareX source | Shatter |
| --- | --- | --- | --- |
| Quick task menu | Choose the next action after capture | [ShareX](https://getsharex.com/) | `tray state`, `tray press NAME` or `workflow run NAME ID` |
| After-capture window | Review or choose post-capture actions | [ShareX](https://getsharex.com/) | `toast show ID --front` then `toast press edit`, `toast press copy` or `toast press pin` |
| Beautify image | Apply an image beautification treatment | [ShareX](https://getsharex.com/) | `beautify FILE --out framed.png` |
| Add image effects | Apply an ordered effect preset | [Image effects](https://getsharex.com/docs/image-effects) | `effects add ID --preset NAME` or `effects apply FILE --preset NAME --out result.png` |
| Open in image editor | Annotate and continue a capture workflow | [Image editor](https://getsharex.com/docs/image-editor) | `window show editor` or `edit ID add KIND` |
| Open in photo editor | Open a photo editing tool | [ShareX](https://getsharex.com/) | `effects preview FILE --preset NAME --out preview.png` or `open FILE --front` in its default app |
| Copy image to clipboard | Copy rendered pixels | [ShareX](https://getsharex.com/) | `clipboard write FILE` on a finished export |
| Pin to screen | Keep an image above other windows | [Pin to screen](https://getsharex.com/docs/pin-to-screen) | `pin open ID` |
| Print image | Send the image to a printer | [Image editor](https://getsharex.com/docs/image-editor) | `print FILE --yes` uses the default printer |
| Save image to file | Save using configured path and naming | [ShareX](https://getsharex.com/) | `name preview PATTERN` then `save ID --pattern PATTERN` |
| Save image as | Choose a destination path for the image | [ShareX](https://getsharex.com/) | `export ID --out FILE` |
| Save thumbnail | Write a thumbnail image | [ShareX](https://getsharex.com/) | `image thumb FILE --max 400 --out thumb.png` |
| Perform actions | Run a configured program with input/output paths | [Actions](https://getsharex.com/actions) | `workflow check NAME`, `workflow allow NAME --yes` after review, then `workflow run NAME ID` |
| Copy file | Copy the capture file itself | [ShareX](https://getsharex.com/) | `clipboard write FILE` offers a freshly encoded PNG as a file and as pixels |
| Copy file path | Copy the capture path | [ShareX](https://getsharex.com/) | `copy path FILE` |
| Copy folder path | Copy the containing folder path | [ShareX](https://getsharex.com/) | `copy folder FILE` |
| Show file in Explorer | Reveal a file in Windows Explorer | [ShareX](https://getsharex.com/) | Windows only. Explorer is the Windows shell. Use `reveal FILE --front` in Finder. |
| Analyze image | Inspect image properties/content | [ShareX](https://getsharex.com/) | `image info FILE` and `metadata FILE` |
| Scan QR code | Read a QR code in an image | [ShareX](https://getsharex.com/) | `codes read FILE` |
| Recognize text | OCR text in an image | [OCR](https://getsharex.com/docs/ocr) | `text FILE --accurate` |
| Before-upload window | Review or change upload destination and options | [ShareX](https://getsharex.com/) | Select a capture and set the default profile. Use `window show uploaders`, `window press share` to review the pair, and `window press send-share` to upload. |
| Upload image | Upload the resulting image | [ShareX](https://getsharex.com/) | `share ID --uploader NAME` renders the capture before upload |
| Delete locally | Remove the local capture file | [ShareX](https://getsharex.com/) | `history remove ID` moves the capture to trash. `restore ID` undoes it. |

## Upload and after-upload

| Ability | What it does | ShareX source | Shatter |
| --- | --- | --- | --- |
| Upload file | Upload a file to a configured destination | [Custom uploader](https://getsharex.com/docs/custom-uploader) | `uploader test NAME --file FILE` sends the original bytes. Use `share ID` for an edited capture. |
| Upload folder | Upload files from a folder | [ShareX](https://getsharex.com/) | `share folder DIR --uploader NAME --dry-run` lists visible regular files. Use --yes to send them unchanged, without subfolders. |
| Upload clipboard | Upload clipboard contents | [ShareX](https://getsharex.com/) | `clipboard read --out FILE` then `uploader test NAME --file FILE` for a picture |
| Upload text | Send text to a text destination | [Custom uploader](https://getsharex.com/docs/custom-uploader) | `uploader test NAME --input-file FILE` with a TextUploader profile |
| Upload from URL | Fetch a URL and upload its content | [Custom uploader](https://getsharex.com/docs/custom-uploader) | `share fetch URL_FILE --uploader NAME --name sample.png --yes` for one direct HTTPS download up to 32 MiB, without redirects |
| Shorten URL | Send a URL to a shortener | [Custom uploader](https://getsharex.com/docs/custom-uploader) | `uploader test NAME --input-file FILE` with a URLShortener profile |
| Watch folder | Import new files as they arrive | [ShareX](https://getsharex.com/) | `watch add DIR WORKFLOW`, `watch list`, `watch remove DIR` |
| After-upload window | Choose what to do with upload results | [ShareX](https://getsharex.com/) | `window show uploaders` lists recent uploads. Choose an action by receipt with `share link ID show`, `share link ID copy`, `share link ID open --front` or `share link ID qr --out code.png`. |
| Share URL | Send a URL to a sharing service | [ShareX](https://getsharex.com/) | `uploader test NAME --input-file FILE` with a URLSharingService profile. For a capture, `system share ID` lists macOS sharing services and `system share ID --front` opens the sheet from the menu bar. |
| Copy URL | Copy returned upload link | [ShareX](https://getsharex.com/) | `share link ID copy` or a `clipboard.write` workflow step using `%url` |
| Open URL | Open returned link in a browser | [ShareX](https://getsharex.com/) | `share link ID open --front` for HTTP upload links |
| Show QR code | Display a QR code for the returned URL | [ShareX](https://getsharex.com/) | `share link ID qr --out code.png` then `pin open code.png` |

### Custom uploader fields and syntax

| Ability | What it does | ShareX source | Shatter |
| --- | --- | --- | --- |
| Name and destination type | Name an uploader and choose image, text, file, shortener or URL-sharing type | [Custom uploader](https://getsharex.com/docs/custom-uploader) | `uploader import FILE --id NAME`, `uploader list`, `uploader show NAME` and `uploader set NAME` |
| Version | Identify the `.sxcu` schema version | [Custom uploader](https://getsharex.com/docs/custom-uploader) | `uploader import FILE` reads the SXCU version. Inspect it with `uploader show NAME`. |
| Request method and URL | Configure GET, POST, PUT, PATCH or DELETE and endpoint | [Custom uploader](https://getsharex.com/docs/custom-uploader) | `uploader import FILE` then `uploader test NAME --file FILE` for the configured request |
| Parameters and headers | Add query values and HTTP headers | [Custom uploader](https://getsharex.com/docs/custom-uploader) | `uploader show NAME` displays the imported fields with protected references |
| Body type and arguments | None, multipart, URL-encoded, JSON, XML or binary body | [Custom uploader](https://getsharex.com/docs/custom-uploader) | `uploader import FILE` then `uploader test NAME` with --file or --input-file as appropriate |
| File form name | Select the multipart file field | [Custom uploader](https://getsharex.com/docs/custom-uploader) | `uploader show NAME` for FileFormName, `uploader test NAME --file FILE` for multipart |
| Result URL, thumbnail, deletion and error | Parse success and failure values from the response | [Custom uploader](https://getsharex.com/docs/custom-uploader) | `uploader test NAME --file FILE` returns the parsed result. `share history` lists receipts. |
| Response syntax | Resolve response, response URL, headers, JSON, XML and regex values | [Custom uploader](https://getsharex.com/docs/custom-uploader) | `uploader test NAME` supports response, header, JSON paths, XML and regex. JSONPath scripts, filters and slices are unsupported. |
| Input and filename syntax | Pass source text, URL or file name into a request | [Custom uploader](https://getsharex.com/docs/custom-uploader) | `uploader test NAME --file FILE --input-file TEXT_FILE` provides the filename and text |
| Random, select and inputbox | Choose values dynamically or ask for request input | [Custom uploader](https://getsharex.com/docs/custom-uploader) | `uploader test NAME --choice 0 --value-file FILE` supplies a selection and inputbox text. Random runs in the template. |
| Outputbox and base64 | Show parsed output or encode text for a request | [Custom uploader](https://getsharex.com/docs/custom-uploader) | `uploader test NAME --input-file FILE` evaluates base64 and returns outputbox text in `output` |
| Uploader deletion link | Return a link that deletes an uploaded item | [Custom uploader](https://getsharex.com/docs/custom-uploader) | `share delete RECEIPT --yes` uses the protected deletion link |

## Annotation and image effects

| Ability | What it does | ShareX source | Shatter |
| --- | --- | --- | --- |
| Select, move, resize and order marks | Edit existing annotations and layers | [Image editor](https://getsharex.com/docs/image-editor) | `edit ID move MARK DX DY`, `edit ID set MARK JSON` and `edit ID order MARK front` |
| Rectangle, ellipse, line and arrow | Draw basic shapes and pointers | [Image editor](https://getsharex.com/docs/image-editor) | `edit ID add rect`, `edit ID add ellipse`, `edit ID add line` and `edit ID add arrow` with mark coordinates |
| Freehand, text and speech balloon | Draw or place text annotations | [Image editor](https://getsharex.com/docs/image-editor) | `edit ID add pen`, `edit ID add text` and `edit ID add callout` with fields from the edit document |
| Step, image, emoji and cursor | Add numbered steps, pictures, emoji or pointer | [Image editor](https://getsharex.com/docs/image-editor) | `edit ID add step`, `edit ID add image`, `edit ID add emoji` and `edit ID add cursor` |
| Clone | Paint an area using pixels from another area | [ShareX](https://getsharex.com/) | `clone FILE X Y W H X2 Y2 --out copy.png` stamps a rectangle on a fresh image. No freehand clone brush. |
| Highlight, smart eraser and blur | Emphasize or obscure image areas | [Image editor](https://getsharex.com/docs/image-editor) | `edit ID add marker`, `edit ID add erase` and `edit ID add blur` |
| Pixelate, magnify and spotlight | Obscure, enlarge or isolate an area | [Image editor](https://getsharex.com/docs/image-editor) | `edit ID add pixelate`, `edit ID add magnify` and `edit ID add spotlight` |
| Crop and cut out | Crop bounds or remove a strip | [Image editor](https://getsharex.com/docs/image-editor) | `edit ID crop X Y W H` and `edit ID add cut --x X --w W` |
| Background and image effects | Set a backdrop or process the whole image | [Image effects](https://getsharex.com/docs/image-effects) | `edit ID apply FILE` with backdrop and `effects add ID --preset NAME` |
| Presets | Save, order, duplicate and apply effect sequences | [Image effects](https://getsharex.com/docs/image-effects) | `effects preset save NAME --effects FILE`, `effects preset show NAME` and `effects preset save COPY --preset NAME` |
| Preset packages | Import a `.sxie` preset with its images | [Image effects](https://getsharex.com/docs/image-effects) | `effects preset save NAME --effects FILE` reads ordered JSON. Direct .sxie import is unsupported because the public guide omits its package layout and settings schema. |
| Drawings | Backgrounds, images, particles, text and borders | [Image effects](https://getsharex.com/docs/image-effects) | `effects apply FILE --effects JSON --out result.png` with background, background-image, checkerboard, particles, watermark-text, watermark-image or border |
| Geometry | Auto crop, canvas, crop, flip, proportions, resize, rotate, corners, scale and skew | [Image effects](https://getsharex.com/docs/image-effects) | `effects list` and `effects apply FILE --effects JSON --out result.png` with auto-crop, canvas, crop, flip, force-proportions, resize, rotate, rounded-corners, scale or skew |
| Color adjustments | Opacity, brightness, contrast, gamma, hue, saturation, grayscale, sepia and color changes | [Image effects](https://getsharex.com/docs/image-effects) | `effects apply FILE --effects JSON --out result.png` with opacity, brightness, contrast, gamma, hue, saturation, grayscale, sepia, invert or replace-color |
| Filters | Blur, edge detection, emboss, glow, outline, pixelate, reflection, RGB split, shadow, sharpen, smooth and torn/wave edges | [Image effects](https://getsharex.com/docs/image-effects) | `effects sheet FILE --out catalogue.png` previews the filters. `effects apply FILE --preset NAME --out result.png` applies a sequence. |

## Productivity tools

| Ability | What it does | ShareX source | Shatter |
| --- | --- | --- | --- |
| Color picker | Choose a color and convert color representations | [Color picker](https://getsharex.com/docs/color-picker) | `color pick FILE X Y`, `color convert '#087D3D'` or `color convert 8 125 61` for hex, RGB, HSL and HSV |
| Mouse highlighter | Show pointer and click emphasis | [ShareX](https://getsharex.com/) | `highlight start --out preview.png` or `highlight start --front --seconds 60`, then `highlight status` or `highlight stop` |
| Ruler | Measure screen pixels and rectangles | [Ruler](https://getsharex.com/docs/ruler) | `ruler X Y X2 Y2 --scale 2` for Retina points. Omit scale for pixels. |
| Screen color picker | Sample and copy a screen pixel | [Screen color picker](https://getsharex.com/docs/screen-color-picker) | `color` at the pointer, `color X Y` or `color copy X Y`. Points outside the displays return not-found. The camera cutout and transparent pixels from ScreenCaptureKit return named refusals. |
| Background remover | Remove image background | [ShareX](https://getsharex.com/) | `cutout FILE --out subject.png` uses Vision to keep foreground subjects. When Vision finds none, the command returns not-found and leaves the output path free. |
| Icon converter | Convert image to icon formats | [ShareX](https://getsharex.com/) | `icon FILE --out app.icns` or `icon FILE --out app.ico` |
| Image beautifier | Add presentation framing and polish | [ShareX](https://getsharex.com/) | `beautify FILE --out framed.png` adds a gradient, shadow and rounded corners |
| Image combiner | Arrange multiple images in one image | [Image combiner](https://getsharex.com/docs/image-combiner) | `combine A B --direction horizontal --gap 8 --out strip.png`. Default stacking is vertical. |
| Image comparer | Reveal or diff two images and report similarity | [Image comparer](https://getsharex.com/docs/image-comparer) | `compare LEFT RIGHT --out diff.png` marks changed pixels. Omit --out for counts, similarity, changed areas, text changes and a temporary preview. The bounding canvas must fit within 64 megapixels. |
| Image converter | Convert image formats | [ShareX](https://getsharex.com/) | `image convert FILE --out result.jpg` |
| Image resizer | Resize image files | [ShareX](https://getsharex.com/) | `resize FILES --max 600 --folder NEW_DIR` shrinks a batch proportionally. Use `effects apply` with resize for explicit dimensions. |
| Image splitter | Split an image into tiles | [ShareX](https://getsharex.com/) | `split FILE --columns 3 --rows 2 --folder NEW_DIR` keeps every pixel, including odd edge sizes. |
| Image thumbnailer | Create thumbnail files | [ShareX](https://getsharex.com/) | `image thumb FILE --max 400 --out thumb.jpg` |
| Image viewer | View an image file | [ShareX](https://getsharex.com/) | `pin open FILE` or `open FILE --front` |
| Image watermark | Place a text or image watermark | [ShareX](https://getsharex.com/) | `effects apply FILE --effects JSON --out result.png` with watermark-text or watermark-image |
| Animated GIF maker and trimmer | Make or trim an animated GIF | [ShareX](https://getsharex.com/) | `video trim FILE --from 1 --to 4 --out clip.mp4` then `video gif clip.mp4 --out clip.gif` for video sources |
| Video converter and trimmer | Convert video or trim its timeline | [ShareX](https://getsharex.com/) | `video trim FILE --out export.mp4` converts supported video to MP4. Set --from and --to to trim. |
| Video player and thumbnailer | Play a video or extract a thumbnail | [ShareX](https://getsharex.com/) | `video frame FILE --out frame.png` or `video sheet FILE --out sheet.png` for thumbnails. Open the movie in a Mac video player for playback. |
| Hash checker | Calculate or compare file hashes | [Hash checker](https://getsharex.com/docs/hash-checker) | `hash FILE` and `hash FILE --check SHA256` |
| Index folder | Build an index of files in a folder | [ShareX](https://getsharex.com/) | `index DIR --recursive` returns relative names and byte counts. It skips hidden entries and links, and refuses protected roots and paths through links. |
| Metadata | Inspect file metadata | [ShareX](https://getsharex.com/) | `metadata FILE` for dates, size and image properties. `image convert FILE --out clean.png` writes fresh pixels. |
| Remote storage browser | Browse remote storage | [ShareX](https://getsharex.com/) | `share browse NAME` or `share browse NAME SUBFOLDER` lists names at SFTP and folder destinations without changing their contents. Use `share history` to see S3 and WebDAV receipts. |
| Borderless window | Remove window borders for presentation | [ShareX](https://getsharex.com/) | `pin open FILE --click-through`, `pin set ID --x X --y Y --zoom 1` and `pin close ID` control Shatter’s own borderless pictures. Windows-only style flags cannot restyle another Mac app. |
| Clipboard viewer | Inspect clipboard contents | [ShareX](https://getsharex.com/) | `clipboard view` lists formats. `clipboard read` returns text or picture information. Add --out FILE to save pixels. |
| Inspect window | Inspect a window and its controls | [ShareX](https://getsharex.com/) | `windows`, `inspect ID` and `window tree` for Shatter controls. Reading other apps’ controls requires Accessibility and is excluded. |
| Monitor test | Display patterns for checking monitors | [ShareX](https://getsharex.com/) | `monitor test bars --out bars.png` previews a pattern. `monitor test grid --display ID --front`, `monitor status` and `monitor stop` control a timed test. |
| Network monitor | Show network activity | [ShareX](https://getsharex.com/) | `network` returns received and sent bytes per active interface. Compare two readings for activity. |

## Settings groups

| Ability | What it configures | ShareX source | Shatter |
| --- | --- | --- | --- |
| Capture | Display/window/region behavior and capture options | [Region capture](https://getsharex.com/docs/region-capture), [changelog](https://getsharex.com/changelog) | `settings set default_workflow NAME`, `settings set save_after_capture true` and `settings set copy_after_capture false` |
| Screen recorder | Format, frame rate, pointer, audio and recorder controls | [changelog](https://getsharex.com/changelog) | `record start --fps 30 --codec h264 --no-pointer` with optional --system-audio and --microphone. Recording options are per run. |
| Image | Formats, quality, naming and image-effect options | [Image effects](https://getsharex.com/docs/image-effects) | `settings set save_folder DIR`, `name preview PATTERN` and `save ID --format jpeg --quality 90` |
| Upload | Destination, upload naming and uploader configuration | [Custom uploader](https://getsharex.com/docs/custom-uploader) | `uploader import FILE`, `uploader set NAME` and `uploader show NAME` |
| Tools | Tool-specific behavior and screen-color output formats | [Screen color picker](https://getsharex.com/docs/screen-color-picker) | `describe color`, `describe monitor` and `describe highlight` list per-command options. Colour conversion returns all formats together. |
| Region capture | Selection behavior, mouse actions, toolbar and quick capture | [Region capture](https://getsharex.com/docs/region-capture) | `settings set hotkey_region CHORD`, `overlay key s` and `overlay key a` |
| Actions | External program path, arguments, output extension and visibility | [Actions](https://getsharex.com/actions) | `workflow set NAME FILE` and `workflow allow NAME --yes` for reviewed external actions |
| General and notifications | Startup, task notifications and click actions | [Image editor](https://getsharex.com/docs/image-editor), [changelog](https://getsharex.com/changelog) | `settings set toast true` and `settings set sound false` |
| Advanced | Integration, task behavior, history and application options | [changelog](https://getsharex.com/changelog) | `settings list`, `settings apply JSON` and `settings set history_limit 100` |
| Theme | Theme, spacing, accent color and window presentation | [changelog](https://getsharex.com/changelog) | The live window follows macOS. Use `shot preview.png --theme dark` or --theme light for a preview. |
| Hotkeys | Global shortcuts assigned to capture and tool actions | [Region capture](https://getsharex.com/docs/region-capture), [changelog](https://getsharex.com/changelog) | `keys list`, `keys set JSON` and `settings set hotkey_screen CHORD` |
| Image editor | Toolbar contents, order and shortcuts | [Image editor](https://getsharex.com/docs/image-editor) | `window key CHORD` uses fixed editor bindings. `edit ID apply FILE` changes the document. No shortcut remapping. |

## Documented hotkey and interaction actions

ShareX's command-line page says any hotkey action can be invoked, but points to its source enum for the full action list. That source is out of scope here; this table covers actions explicitly named in public documentation.

| Ability | What it does | ShareX source | Shatter |
| --- | --- | --- | --- |
| Capture hotkey actions | Run fullscreen, window, monitor, region, last region, recording or scrolling capture from a shortcut | [ShareX](https://getsharex.com/), [command line](https://getsharex.com/docs/command-line-arguments) | `keys press screen`, `keys press region`, `keys press last` and `keys press record`. Bind a workflow for a chosen window or display. `tray press scroll` starts scrolling. |
| Named CLI hotkey examples | Invoke `RectangleRegion`, `PrintScreen`, `ClipboardUpload` or `ScreenColorPicker` as a command-line task | [Command line](https://getsharex.com/docs/command-line-arguments) | `capture region X Y W H`, `capture screen`, `clipboard read --out FILE` followed by `uploader test NAME --file FILE`, and `color` |
| Workflow hotkey | Run a named capture workflow | [Command line](https://getsharex.com/docs/command-line-arguments) | `workflow set NAME FILE` with hotkey and `workflow run NAME` |
| File editor and utility actions | Open editor, OCR, QR, metadata, strip metadata, hash, image effects or video converter for a file | [Command line](https://getsharex.com/docs/command-line-arguments) | `import FILE`, `text FILE`, `codes read FILE`, `metadata FILE`, `image convert FILE --out clean.png`, `hash FILE`, `effects list` and `video trim FILE --out copy.mp4` |
| Editor mark shortcuts | Select, draw marks, crop, cut out, undo, redo, move, reorder, copy and paste | [Image editor](https://getsharex.com/docs/image-editor) | `window key v`, `window key a`, `window key cmd+z`, `window key cmd+shift+z` and `edit ID order MARK front`. Mark clipboard shortcuts are limited. |
| Editor finish shortcuts | Continue, cancel, copy, save, save as, pin, print and upload | [Image editor](https://getsharex.com/docs/image-editor) | `window key cmd+e` opens export, `window key escape` clears selection. Use `export ID --out FILE`, `pin open ID`, `print FILE --yes` and `share ID` for other finish actions. |
| Region interaction | Select, move, resize, snap, confirm or cancel a region | [Region capture](https://getsharex.com/docs/region-capture) | `overlay open FILE`, `overlay drag X Y X2 Y2`, `overlay key return` and `overlay close` |
| Pin interaction | Move, close, reset, minimize, scale, fade and copy a pinned image | [Changelog](https://getsharex.com/changelog) | `pin set ID --x X --y Y --zoom 1 --opacity 1 --click-through`, `pin set ID --hidden`, `pin shot ID --out FILE` and `pin close ID` |
| Command-line workflow | Run workflows, upload files, open tools, import uploader/effect files and auto-close | [Command line](https://getsharex.com/docs/command-line-arguments) | `workflow run NAME FILE` and `FILE -task NAME` take a file. Use `-workflow NAME` with a configured capture source. Commands exit after the reply. Import SXCU with `uploader import FILE` and effect JSON with `effects preset save NAME --effects FILE`. |
| CLI launch flags | Multiple instances, portable mode, silent tray start, sandbox settings and autoclose | [Command line](https://getsharex.com/docs/command-line-arguments) | `up`, `status` and `down` use a launchd resident. Windows-only portable and tray executable flags have no Mac process equivalent. |
| Setup CLI switches | Silent install, very silent install, skip launch and update mode | [Command line](https://getsharex.com/docs/command-line-arguments) | Windows only. ShareX installer switches target a Windows setup executable. Shatter uses `tools/install`. |
| Registry policy values | Disable update checks, uploads or logs, and set the personal path | [Command line](https://getsharex.com/docs/command-line-arguments) | Windows only. macOS has no Windows registry. Use `settings list` and `settings apply JSON` for Shatter settings. |

## Limits by priority

1. **Uploads.** Folder upload handles up to 100 visible files in one directory. Download and upload accepts a direct link up to 32 MiB. Recent receipts support follow-up actions. Use `system share ID` for macOS sharing options. The template reader supports JSON paths with keys and indices.
2. **Tools.** Browse SFTP and folder destinations directly. For S3 and WebDAV, only Shatter receipts are listed. Clone copies one rectangle. Borderless windows belong to Shatter. Inspecting controls in other apps would require Accessibility access.
3. **Capture automation.** Use the named shortcuts in `keys list`, timed captures and workflow hotkeys. The ShareX command-line guide points to a source enum for the full hotkey list. This inventory covers only public documentation.
4. **File actions.** The Mac uses Finder, the default app and the default printer. The command accepts the workflow and task forms above. Windows installer and registry switches have no Mac equivalent.
5. **Settings.** The settings schema is available through `settings list`. Region and editor bindings are fixed. Most recording and tool choices are per command.
6. **Media.** Shatter exports supported movies to MP4 or GIF. The default Mac app handles playback. Effect presets use ordered JSON because the public guide does not specify the .sxie format.
