# Adding an area

Use Blood 0.0.21. Run `tools/dev up`, then `tools/dev status --json`. Each checkout gets a separate launchd job. `tools/dev home` prints its root, `tools/dev down` stops it. To pick a short private root, export SHATTER_DEV_HOME first. Use absolute paths in requests. Try a native call with `tools/dev native image.info "{\"path\":\"$PWD/examples/code.png\"}" --json`.

1. In `engine/area.blood`, use `namespace shatter.engine` and `pub fn area(request: str) -> str needs { World }`. Return one JSON object. Add `"area" => area(request),` to `answer` in `engine/dispatch.blood`. Events go in `event` there. Use `home()`, `dev()`, `shatter.native.call(op, json)`, `shatter.text(request, "path")`, `shatter.flag(request, "dry")`, `shatter.field(request, "value")`, `shatter.put(json, key, encodedValue)` and `shatter.refuse("usage", message)`. Check dry before side effects. Never register global keys when dev() is true.
2. In `cli/area.blood`, use `namespace shatter.cli` and `pub fn area_command(args: Vec<str>, dry: bool) -> str needs { World }`. Add `"area" => area_command(args, dry),` to `command` in `cli/main.blood`. args[0] is the verb. --json and --dry-run have been removed. Return `ask(json)` or `usage(message)`. Quote strings with `shatter.quote(s)`.
3. Add `entry("area PATH", "area", "What it does", true),` to `commands` in `core/describe.blood`. The last argument means it changes something. Mention the command in `skills/shatter/SKILL.md`.
4. In `core/settings.blood` add one `setting("show_something", "boolean", .Bool { value: false }, "What it switches on"),` to `schema`. Give defaults as std.json.Value. Keep credentials out of settings.

Run `tools/check` and prove the command in the signed dev app. Commit, then `tools/land`.

For any new capture source call `ingest(path, request)` inside the engine. Pass an absolute file path and a JSON object with source, name, scale, x, y, display, app, bundle, title, tags and dry as available. The result is the capture object including id, original, thumb and changed, or a refusal. The source file stays yours.

Use `capture(id)` in the engine to resolve an ID or latest into a JSON record. For a short change to state, call `let lock = state_lock()?` and `defer { std.sys.Fs.close(move lock) ?? () }`. Keep native work outside that lock. History list and search return items. History show returns the record itself.

The signed app includes the Rune window by default. For resident work alone use `SHATTER_WINDOW=0 tools/dev up`. A full build calls `app/bundle`, which acquires a build slot itself.

Read a setting with `setting_value("save_folder").as_str() ?? ""` in the engine. The schema accepts string, boolean, integer, number, array and object. `settings.list` returns settings, `settings.set` takes key and value, and `settings.apply` takes an object named values.

## Files picked by the caller

Send file arguments through `ask(request)` in `cli/main.blood`. It calls `staged_ask(request, patience_ns)` in `cli/stage.blood`. Give inputs absolute paths in `path`, `from`, `file`, `input_path`, `value_path`, `paths`, `files`, `images`, `inputs`, `left`, `right` or `background`, and give one destination as `out`. The helper also visits image paths in mark, marks, edit, layers and effects. Extend `input_key` in `core/paths.blood` for new file fields. Leave IDs and latest alone.

For a guarded folder the command clones the selected input to a private directory in run/inbox, retaining the basename. Write outputs to the supplied out and return only when done. The command publishes from run/outbox without overwriting an existing file, and replaces temporary names in the reply. Persistent assets must be copied into the capture folder before replying. The next launch sweeps abandoned transfers and unfinished imports.

## Sending a capture out

Call `outgoing(id, options)` in the engine. Give it a JSON object such as `{}` for a current render or `{"out":"/absolute/new.png"}` for a file. Check the refusal before using `path`. The same call takes `dry`, `if_revision`, `format` and `quality` for pictures. Movies without edits export to MP4. Shatter refuses movies with edits until it can apply them to every frame.

Use `picture_request(request)` for commands accepting a single picture ID, latest or a caller-selected file. Keep the ID through the last step, including in a drag promise. An absolute path means that exact file, except inside the library. `answer` sends every input path through `visible_request` in `engine/outgoing.blood`. A path or link to a file of an edited capture becomes its current render, and one in the trash is refused. New file fields need a line in `input_key`, and new objects that hold them need one in `input_group`, both in `core/paths.blood`. Never substitute an original, a saved copy, a cached thumbnail or the private search index for a failed render. Use a neutral filename and leave the source title and metadata out of outgoing files.

Use `run/outbox/transfer-...` for temporary output. Remove the file on return. The next resident start also sweeps that prefix after an interruption.
