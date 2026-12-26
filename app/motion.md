# Inspect window motion offscreen

Use a running development resident with pictures from `examples/` in its private library. Work from the repository root. The helper draws its own window offscreen and sends real edit requests to that library. Its input stays inside Rune.

```sh
export SHATTER_HOME="$(tools/dev home)"
helper="$PWD/build/Shatter.app/Contents/Helpers/Shatter Window.app/Contents/MacOS/ShatterWindow"
film="$(mktemp -d)"
```

## Sample a gesture

This opens the first picture and reverses the trip after 70 ms. Each time in the script is in seconds. Change the key to a literal space for preview. Add `--prefer reduce-motion` to check fades.

```sh
printf '%s\n' '[{"t":0.25,"type":"key","name":"Enter"},{"t":0.32,"type":"key","name":"Escape"}]' > "$film/gesture.json"
"$helper" --script "$film/gesture.json" --settle --size 960x640 --scale 1 --fps 60 \
  --start 0.20 --frames 30 --out "$film" --trace "$film/trace.jsonl" --tree "$film/tree.json"
```

These PNGs sample a virtual clock. Use the recorder to see what happens while real work finishes in the background.

## Record in real time

Run the helper in the output directory. From a second shell or a driver, send each JSON line to its Unix socket and read the reply before the next request. Replace `FILM` below with the absolute output directory. The recorder takes a new file path under its working directory.

```sh
(cd "$film" && "$helper" --realtime --inspect-socket "$film/window.sock" --size 960x640 --scale 1)
```

```jsonl
{"jsonrpc":"2.0","id":1,"method":"tree","params":{}}
{"jsonrpc":"2.0","id":2,"method":"record.start","params":{"path":"FILM/window.mp4","fps":60,"maxDuration":5}}
{"jsonrpc":"2.0","id":3,"method":"input","params":{"events":[{"type":"key","name":"Enter"}]}}
{"jsonrpc":"2.0","id":4,"method":"input","params":{"events":[{"type":"key","name":"Escape"}]}}
{"jsonrpc":"2.0","id":5,"method":"record.stop","params":{}}
{"jsonrpc":"2.0","id":6,"method":"quit","params":{"confirm":true}}
```

Wait for the tiles in `tree` before starting. Leave 350 ms between Enter and Escape and another 350 ms before stopping. Inspect `frames`, `repeatedFrames` and `droppedFrames` in the stop reply. Extract the recorded frames with `ffmpeg -i "$film/window.mp4" -fps_mode passthrough "$film/recorded-%04d.png"`.

For editor work, send `down`, `move` and `up` with window coordinates in points. Send `magnify` with `x`, `y` and a fractional `delta`. Left and Right change pictures while no mark is selected. With a selection they move the mark one pixel, or ten with Shift. Hold Command during a drag to skip snapping. Option at the start also skips snapping.
