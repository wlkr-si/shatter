# Adding a request

Use Blood 0.0.26 from the repository root. Start with a command name, one `ask` string and a JSON reply. Give the window and MCP the same request as the CLI. Keep pure decisions in `core/`, state and files in `engine/`, and Apple framework calls in `native/`.

## Worked example

This example adds a read-only `dimensions` command by reusing `image.info`. Substitute your own name and operation. Blood picks up new files in each package automatically.

1. Create `engine/dimensions.blood`. Return the original refusal when another operation fails.

```blood
namespace shatter.engine

pub fn dimensions(request: str) -> str needs { World } {
    let info = picture(shatter.put_text(request, "ask", "image.info"))
    if !shatter.text(info, "code").is_empty() { return info }
    let w = shatter.field(info, "w").encode()
    let h = shatter.field(info, "h").encode()
    "{\"w\":$w,\"h\":$h}"
}
```

2. Add `"dimensions" => dimensions(request),` to the match in `answer_client` in `engine/dispatch.blood`, before the fallback. Use the checked `request` after `visible_request`. Keep `input` out of the handler.

3. Create `cli/dimensions.blood`. The command receives the verb at index zero, with `--json` and `--dry-run` already removed.

```blood
namespace shatter.cli

pub fn dimensions_command(args: Vec<str>, dry: bool) -> str needs { World } {
    if args.len() != 2 { return usage("Use dimensions PATH|ID.") }
    let request = "{\"ask\":\"dimensions\",\"dry\":$dry}"
    ask(shatter.put_text(request, "path", picture_source(args[1])))
}
```

4. Add `"dimensions" => dimensions_command(args, dry),` to `command` in `cli/main.blood`. In `commands` in `core/describe.blood`, add `entry("dimensions PATH|ID", "dimensions", "Read the picture size in pixels", false),`. The final flag says whether the command changes anything. Include the command in `skills/shatter/SKILL.md`.

If the reply can carry words from a screen, file or server, add its name to `core/outside.blood`. Read pictures through `ShatterReadImage` or `ShatterPictureFits` and videos through `ShatterReadMovie`. They refuse hostile sizes and videos that point at other files.

5. Prove the command, direct request and refusal on the signed development resident. Both calls should report the same dimensions as `image info examples/code.png`. Omitting the path should return `usage` and exit 2.

```sh
tools/check
SHATTER_WINDOW=0 tools/dev up --built
tools/dev status --json
tools/dev describe dimensions --json
tools/dev dimensions examples/code.png --json
tools/dev ask "{\"ask\":\"dimensions\",\"path\":\"$PWD/examples/code.png\"}" --json
tools/dev dimensions --json
tools/dev down
```

Each checkout gets its own launchd job. Set `SHATTER_DEV_HOME` before starting to choose a short, private path. `tools/dev home` prints it. Omit `SHATTER_WINDOW=0` for a window build. Run `tools/dev up` without `--built` to recompile after editing. Commit the working change and use `tools/land` to rebase, check and push.

## Changing state

Use `shatter.text`, `shatter.field` and `shatter.flag` to read a request. Use `shatter.put_text` for a string and `shatter.put` for encoded JSON. Return `shatter.refuse("usage", message)` for invalid input. Refusal codes and exit statuses live in `core/protocol.blood`.

Validate before checking `shatter.flag(request, "dry")`. A dry run returns `dry:true` and `changed:false` before any side effect. Report `changed:false` on a repeat that needs no work. For short state changes in a function that fails with `std.sys.IoError`, use `let lock = state_lock()?` and `defer { std.sys.Fs.close(move lock) ?? () }`. Keep native work outside the lock.

For long jobs use `action_request(args, dry)` in the CLI for `COMMAND start|status|stop`. Validate the target before reserving a session. Refuse a competing start as `busy`. Keep status readable during startup and shutdown. Use a session ID to ignore late ticks, make stop repeatable and bound any wait. Send events to `event` in `engine/dispatch.blood`. See `record` and `scroll` for examples.

For a new setting, add a typed default to `schema` in `core/settings.blood`, for example `setting("show_something", "boolean", .Bool { value: false }, "What it switches on"),`. Add range checks to `check_setting`. Read it in the engine with `setting_value("show_something").as_bool() ?? false`. Settings list, get, set and apply use the schema. Keep credentials out of settings and global hotkeys off in development.

## Native work

Call `shatter.native.call(op, json)` from the engine. Register the operation with `ShatterRegister` or, for AppKit work, `ShatterRegisterMain`. `native/Makefile` includes every `native/*.m` in the private library and probe. For a new file, declare its opening function in `native/bridge.h`, call it once in `Open` in `native/bridge.m` and update the table in [architecture.md](architecture.md). Add any new framework to `frameworks` in `native/Makefile`. Only the small loader and process checks belong in `native/package.blood`. Use `support.h` for paths, rectangles and refusals, and `image.h` for oriented pictures and encoding.

Use `ShatterError error` for every operation and helper that reports a refusal. It points to the caller's strong local so a failure survives the operation's inner pools. Give Cocoa methods a local `NSError *cause = nil` and copy it to `*error` on failure. A completion handler must keep its own strong result and error until the caller collects them. Never capture the caller's pointer in an asynchronous block.

Try a file operation with `tools/probe image.info "{\"path\":\"$PWD/examples/code.png\"}"`. Set `SHATTER_ASAN=1` for an AddressSanitizer probe or `NSZombieEnabled=YES` to catch messages sent to deallocated objects. Only the signed resident may use ScreenCaptureKit. Keep pixels in native code and pass paths across the bridge.

## Capture sources

Call `ingest(path, request)` with an absolute path. Supply source, name, scale, x, y, display, app, bundle, title, tags and dry when available. It returns a capture record or refusal. The input stays yours. Use `capture(id)` to resolve an ID or `latest`.

## Files picked by the caller

Send file arguments through `ask(request)` in `cli/main.blood`. Its client routes file transfers through `staged_ask_client` in `cli/stage.blood`. Give inputs absolute paths in `path`, `from`, `file`, `input_path`, `value_path`, `paths`, `files`, `images`, `inputs`, `left`, `right` or `background`, and give one destination as `out`. The helper also visits image paths in `mark`, `marks`, `edit`, `layers`, `assets`, `effects` and `append_effects`. Use `picture_source` for a path field that accepts IDs or `with_source` for separate `id` and `path` fields.

For a guarded folder the command clones the selected input to a private directory in run/inbox, retaining the basename. Write outputs to the supplied out and return only when done. The command publishes from run/outbox without overwriting an existing file, and replaces temporary names in the reply. Persistent assets must be copied into the capture folder before replying. The next launch sweeps abandoned transfers and unfinished imports.

Folder reports refuse the Shatter library and its children as inputs. When a report starts in an enclosing folder, it skips the library altogether. Use `history` for the visible capture list.

## Sending a capture out

Call `outgoing(id, options)` in the engine. Give it a JSON object such as `{}` for a current render or `{"out":"/absolute/new.png"}` for a file. Check the refusal before using `path`. The same call takes `dry`, `if_revision`, `format` and `quality` for pictures. Videos export to MP4. The video renderer applies saved edits to every frame and checks the revision again before publishing. See [video edits](edit.md#videos).

Use `picture_request(request)` for commands accepting a single picture ID, latest or a caller-selected file. Keep the ID through the last step, including in a drag promise. An absolute path means that exact file, except inside the library. `answer_client` sends the input fields declared in `core/paths.blood` through `visible_request` in `engine/outgoing.blood`. A path or link to a file of an edited capture becomes its current render, and one in the trash is refused. New file fields need a line in `input_key`, and new objects that hold them need one in `input_group`, both in `core/paths.blood`. Never substitute an original, a saved copy, a cached thumbnail or the private search index for a failed render. Use a neutral filename and leave the source title and metadata out of outgoing files.

Use `run/outbox/transfer-...` for temporary output. Remove the file on return. The next resident start also sweeps that prefix after an interruption.

Use files and generated frames in development. Use the installed app with approval for live capture. See [the macOS picker note](../wiki/macos-picker-dialog.md) before running a development copy with live access.
