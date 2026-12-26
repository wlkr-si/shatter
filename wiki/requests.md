# Requests and timers

The [engine review](https://github.com/wlkr-si/shatter/issues/30) followed requests through Blood and the native bridge on 2026-12-26. The checks used private homes, files, a named pasteboard and generated frames. [Live capture stays with the installed app](macos-picker-dialog.md).

## Where a request runs

The CLI handles help, descriptions, logs, skill text, lifecycle commands and agent settings locally. It also stages certain files and publishes results on the caller’s behalf. Even a file render goes over the socket. A direct socket client supplies paths the resident can use. It gets a refusal for agent settings. The CLI can start the installed resident for selected requests after a missing connection. Development and dry runs skip that retry.

| How to repeat the fault in isolation | What changed |
| --- | --- |
| Send a complete history tag request without a newline and close the writing half of the socket. Have a substitute peer answer status with truncated JSON, with or without a newline. | The resident used to apply the tag and the client printed a fragment with exit 0. Now only a complete line dispatches and only a JSON object counts as a reply. A broken reply returns `failed`. Check the library before retrying a write. |
| Point HOME, CODEX_HOME and SHATTER_HOME at empty scratch folders and run `connect codex --dry-run --json`. | The preview now reports `changed:false`. It creates no settings. |
| In a dev resident send a number as the path for `open.path`. Give `motion.film` a file and a list as the crop’s x coordinate. | Objective-C exceptions are caught inside the main queue block. Both requests return `failed` and the next render works. A bad frame stops the strip or movie. |
| Raise an exception in a delayed block, then queue a second block. | The bridge emits `native.failed`, Blood logs `native.callback failed` and the second block runs. No exception text enters the reply or log. |
| Run [rough](rough.md) with files only and seed 3001. The catalog gained `video.join` and `window.film`. | Added both missing cases. One batch completed 72 requests with three expected refusals and four desktop queries omitted. |

Malformed field values went to all 34 registered main-thread names in one signed dev process. Six returned the exception refusal, 13 returned other validation or state errors, 13 read state or changed nothing. The dev gateway refused `keys.set` and `saved.terminate` before native dispatch. The check used zero cue volume. The exception guard covers Objective-C exceptions. It cannot recover from a signal or undo effects already performed.

## Sessions and locks

Holding `state.lock` for 1.8 seconds during a delayed file crop used to consume a tick and leave the session waiting. A separate timer lock fixed contention, but making the run directory read-only before the tick reproduced the stall. On 2026-12-26 a Blood mutex in the resident superseded the timer file and its separate lock. It protects the session while claiming and completing a tick. File and frame work happens outside it. A failed write now ends the session with `permission` or `busy`, and a new series can start. Restart clears the session.

Two simultaneous starts gave one session and one `busy`. A dry stop and repeated stop reported no change. An old tick did nothing to the replacement session. Stop during a frame went through `stopping` and ended after one attempt. Two identical frames with `--skip-unchanged` stored one and skipped one.

The review found no reverse acquisition of the named locks. State waits up to one second, scroll up to eleven and window lifecycle up to twelve. Window filming and per-receipt deletion try once. Those limits bound acquisition only. Snapshot linking, trash work, Keychain operations and per-record counts can still delay state writers. See [backup and sharing](transfers.md) for the editor query moved out of that lock.

## Bounds checked

- One readiness queue holds up to 64 unfinished socket requests and 32 MiB of partial lines. At capacity the oldest unfinished request gives way to a new connection. Reads and writes each get three seconds. Socket lines are limited to 8 MiB including the newline. Status requests up to 4 KiB have a separate worker. Ten other workers admit eight ordinary requests and leave room for controls. Each queue holds eight completed requests and returns `busy` when full. MCP admits eight calls and reserves one additional slot for status.
- Wait has a 300-second ceiling. Closing a file wait released its slot after the in-flight read. Scroll stops at 120 seconds or its frame cap of at most 256. Timed capture requires a positive count. Workflows allow 64 steps and check a 50-second budget between steps. An in-flight step can finish later.
- Listener, event and watch loops intentionally live with the resident. The bridge waits on a condition, and the watch thread sleeps until due or signalled. A client timeout alone gives no guarantee a write stopped.
- Socket deadlines, lock waits and timer intervals use elapsed time. The [library](library.md) uses wall time for names and retention. No system clock was changed.

## Pasteboard waits

A format preview or content read gets 750 ms including its wait for a slot. The worker can outlive that deadline if an application promises data and then stops responding. The caller gets a timeout. A waiting reader gets the next turn after a writer. A writer waiting behind a read switches to a write-only process after 150 ms, or immediately if the previous writer already hit that limit.

The child checks its parent and notes the pasteboard change number before reading the pipe. It compares again immediately before clearing and refuses a stale copy or an expired deadline. AppKit offers no atomic compare and clear. Another application can still copy in the small gap between these calls, or before the child gets its initial count. When a child stops without a reply, keep the PNG because its file address may already be on the pasteboard. The next confirmed copy retires earlier files for that board.

Dragging over the menu bar checks types only. On an actual drop or a Services press, Shatter accepts the sender’s board on the main thread. It waits at most 40 ms for Shatter’s slot. A sender that hangs while supplying a file address or a Services image can then hold the main thread as long as AppKit waits. The sender’s board and file access belong to the receiving application and may expire with the callback, so Shatter keeps that handoff in the receiving process.
