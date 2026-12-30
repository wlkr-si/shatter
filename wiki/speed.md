# Speed, memory and idle cost

On 25 December 2026 the installed release at `d9fe212` drew the first selection frame in **77.0 ms**, captured an area in **41.7 ms** and found the oldest of 5,000 captures in **76.5 ms**. Status with that library took **11.1 ms**. All four medians met the goals in [#17](https://github.com/wlkr-si/shatter/issues/17). Individual calls ran longer. The resident still recorded about six interrupt wakeups a second.

## Typing and moving labels in 0.0.12

In the signed release on an M1 Max, the median time to insert a character through the AppKit text field was **1.83 ms**. The 95th percentile was **2.47 ms**. Moving the label through the resident took **0.29 ms** at the median and **0.35 ms** at the 95th percentile.

Open the 1200 × 800 settings example in Adjust, select (110, 172) to (720, 472) and click Text at (218, 232). Set the first letter, then enter the other 45 characters of “Choose a folder for the next group of captures” one at a time with `overlay.act`, `action=type` and `field=true`. Repeat four times. Commit the label, choose Select, press at (240, 243) and send 200 diagonal moves out and back with `brief=true`. Time a fresh local socket from connect to reply for each request and omit the first ten samples of each kind. That leaves 170 insertions and 190 moves. These numbers include command transport and layout. Display refresh and physical keyboard latency are outside the measurement.

## History at 5,000 and 50,000 captures

On December 26, all 22 commands to list 100 of 5,000 and all 22 to find the oldest finished under 15 ms. All 22 socket searches for the oldest finished under 5 ms. The biggest change in [#57](https://github.com/wlkr-si/shatter/issues/57) was keeping the visible records in capture order so each page could start at its cursor. The folders remain authoritative. See [Search](../docs/architecture.md#search) for the checks on every returned record.

| Median milliseconds | 5,000 before | 5,000 after | 50,000 before | 50,000 after |
| --- | ---: | ---: | ---: | ---: |
| `history list --limit 100 --json` | 22.64 | 6.45 | 63.68 | 6.93 |
| `history search needle --json` | 11.51 | 5.79 | 13.82 | 12.00 |
| Socket, oldest match | 1.02 | 1.54 | 8.94 | 1.77 |
| Socket, 1,000 after a cursor | 45.16 | 9.95 | 95.32 | 8.47 |
| Socket, `history.complete` for `name:da` | 1.62 | 0.82 | 6.66 | 5.00 |
| Socket, `name:dash*` | 1.99 | 1.39 | 9.08 | 1.08 |
| Socket, `today` | 1.60 | 1.21 | 8.46 | 1.11 |

Both signed development bundles used `d8ae05a` with the same command startup and socket changes from [#58](https://github.com/wlkr-si/shatter/issues/58). The first used the three history and search Blood files from `89688d9`. The second included the filter change below. Blood 0.0.21 used `--opt 3`, native code used `-O3` and the window helper was off. Each library reused the same folders with individual records and hard links to copies of the dashboard example and its thumbnail. Only the oldest was named `needle`. Background reading was off. These sizes exclude stored OCR.

After startup and a warmup per operation, a Python timer measured the command from spawn to exit with stdout collected, or a fresh Unix socket from connect through the reply newline. The runs went before, after, after, before on a shared M1 Max at load 17–24. Each run had 11 calls for list and search and five for other rows. In an earlier pair of runs with the same paging code, list took 12.90 and 7.63 ms at 5,000. Small searches can take longer over the socket with the extra file checks. At 50,000, 20 of 22 search commands finished under 15 ms.

Mean resident footprint at readiness went from 22.06 to 22.20 MiB at 5,000 and 110.10 to 112.31 MiB at 50,000. The larger library added about 90 MiB. Reading all 50 pages of 1,000 returned every ID once, newest first, in 692 ms including Python JSON decoding. The offscreen Library counted all 50,000. After the queries the new resident used 38.84 and 130.16 MiB. In separate 60-second idle samples with 5,000 records, adding the change stream took interrupt wakeups from 445 to 443 and CPU time from 20.3 to 21.5 ms. Both recorded zero package wakeups.

A trial that looked up every ID by name while filtering made an absent tag take 2.88 ms at 50,000. Keeping the positions of readable entries in order brought it back below 1 ms. Filters can stop on a full page. Text queries still compare scores and favour newer captures on ties.

On 287 mixed records, 505 randomised and fixed requests matched the original scan, including damaged records, pages, statistics, suggestions and word boxes. Another 607 partial words and typos gave the same hits. An external write introducing a new match usually took about 11 ms to appear, up to 234 ms during repeated writes. External covers hid the previous reading and labels on the first request in all 15 attempts. A backup restore and restart also kept them hidden.

## Final check with library sizes enabled

The optimised app in Applications had executable SHA-256 prefix `26c1177cb274` and occupied 40,388 KiB. The executable matched the build before and after the runs. One-minute load averaged 16–22.

| Command or measurement | Median ms | Calls under goal |
| --- | ---: | ---: |
| First selection draw | 77.03 | 9 of 11 |
| Area to file | 41.73 | 11 of 11 |
| Status with 5,000 captures | 11.12 | 11 of 11 |
| Oldest match in 5,000 | 76.53 | 10 of 11 |

In this batch, restart returned after 237 ms and the size cache was ready at 364 ms. Status on the empty library missed the goal at 21.78 ms. Repeating the benchmark gave 12.04 ms empty and 12.48 ms populated, with all 11 populated calls under 20 ms again.

A separate timer with independent files measured 11.33 ms empty, 11.14 ms populated over 21 calls, 0.38 ms over the socket and 78.24 ms for search. The cache reported exactly the 519,534,956 bytes on disk before and after searching. The different sizes of the fixture libraries below reflect the file paths stored in their metadata.

## Installed app before and after the speed changes

These are medians in milliseconds from the signed, optimised app in Applications. Each build used its own temporary library and launchd job on the same 10-core M1 Max with 64 GB of memory, macOS 27.3 and one 1728 × 1117 point display at 2×. A separate process timed seven calls per row, eleven for status and three for each window launch. The executable SHA-256 prefixes were `d64c3d1dd1df` before and `0bc441bdc330` after (commit `17719b1`).

| Operation | Before | After |
| --- | ---: | ---: |
| Region shortcut request to overlay ready, offscreen | 169.59 | 76.91 |
| Status command | 11.41 | 13.46 |
| Status command with 5,000 captures | 13.86 | 11.69 |
| Status over the socket | 0.47 | 0.43 |
| Whole screen to file | 153.60 | 171.92 |
| Whole screen shot alone | 93.10 | 107.67 |
| Window to file | 180.78 | 47.43 |
| Window shot alone | 83.80 | 32.03 |
| 320 × 180 point area to file | 39.79 | 48.93 |
| Area shot alone | 24.97 | 26.43 |
| Edit preview | 11.58 | 15.83 |
| Read text | 35.81 | 39.85 |
| Open an empty library | 788.03 | 777.46 |
| Open a library with 5,000 captures | 980.69 | 825.89 |
| List the latest 100 of 5,000 | 69.71 | 57.48 |
| Find the oldest of 5,000 | 177.57 | 89.05 |

**Overlay.** The first row checks readiness every 2 ms. The old installation had no draw clock. To measure drawing, I added only the clock and offscreen draw to an optimised build of `8c62f12` before changing the capture path. Nine draws took a median 189.4 ms (167–218). In the new installation nine took 82.5 ms (65–133), seven under 100 ms. The live frame now stays in memory while Shatter gets window bounds in parallel. This removes a full-screen PNG write and decode. File selections still use the original path.

**Search.** During repeated searches, `sample` found 599 samples in file open, 119 in read and 79 in stat. Shatter now checks the first page, then splits the rest of a large search into four ranges and merges in newest-first order. Six of seven searches took less than 100 ms (80–105). The folders and their records remain the source of truth.

**Variation.** Other builds were running. One-minute load averages ranged from 7 to 36 before and reached 114 after. The front window changed, so the window rows do not establish a speedup. Several commands took longer in the second installation. The bundle grew from 37,276 to 38,180 KiB as other features landed too.

To check those differences, I alternated signed optimised builds in the order old, new, new, old at load 15–16. This compared `766bd04` with the same `17719b1` executable outside Applications. Across 14 calls each, median screen capture went from 187 to 179 ms, window from 55 to 47, preview from 14 to 11, text stayed at 36 and overlay readiness went from 197 to 72. Status took about 12 ms on both. Area capture rose from 45.6 to 49.8 ms even though the shot itself fell from 34.7 to 27.5. These runs cannot rule out a small regression in the rest of the command.

Early versions of the built-in benchmark included Blood's child process wait. On the next installation (`6e943916dd4f`, load 10–11), seven runs gave 79.7 ms to first draw, 61.2 for area, 17.7 for status and 82.8 for search. At load 59–90 another three-run batch missed two goals with 31.4 ms for status and 121.1 for search.

### Status after adding library sizes

With retention available and both limits off, I measured the installed release at `c49add4` again at load 33–36. Instead of hard links I made 5,000 capture folders with separate originals, thumbnails and metadata. Restart returned after 257 ms with `library.ready` false. After 373 ms the reported 519,509,956 bytes matched the sum of file lengths. The count stayed correct through seven searches.

| Operation | Median ms | Calls |
| --- | ---: | ---: |
| Status, empty | 11.11 | 11 |
| Status, 5,000 captures | 11.89 | 21 |
| Status over the socket, 5,000 captures | 0.42 | 21 |
| Find the oldest of 5,000 | 87.43 | 7 |
| Status after searching | 11.23 | 21 |

One of the first 21 status calls took 20.57 ms. The benchmark itself reported 24.18 ms because the child process wait could add another sleep after all output had arrived. Since `cdf296a` the clock stops when the command closes its output pipe. The benchmark still waits for a successful exit and checks each result. With this change, a signed build measured 13.53 ms internally and 12.36 ms externally at load 43–46.

## Resident cost

| Five minutes, no watched folders | Before | After |
| --- | ---: | ---: |
| CPU time | 259 ms | 336 ms |
| Share of one core | 0.086% | 0.112% |
| Interrupt wakeups | 2,525 | 1,915 |
| Package-idle wakeups | 3 | 0 |
| Physical footprint at the end | 9.19 MiB | 9.17 MiB |

The event queue now waits for a signal. The watch worker checks folders every 1.5 seconds only while it has folders to scan. Adding a folder processed the next file and removing it left the next file alone. A second five-minute run with `bench --idle` recorded 328 ms of CPU time, 1,917 interrupt wakeups and zero package wakeups.

These five-minute runs predate the retention change. After `1eff710`, sampling the signed app showed an indefinite semaphore wait with no watches or limits, a timed wait after setting `keep_days` to 1, and an indefinite wait again after resetting it to zero. A failed size count still retries after a minute. With the worker parked, changes made outside Shatter may take until the next recount or restart to appear in the size total.

Running the two signed builds side by side for another 300 seconds gave 182 ms CPU before and 173 ms after. Interrupt wakeups fell from 2,539 to 1,920. Package wakeups were zero and one. The host was busy enough to keep the package awake. Zero package wakeups alone says little about battery life. A five-second `sample` showed the event and watch threads blocked throughout. Among those same long-lived threads, only the Blood runtime thread waiting in `__ulock_wait` and sampling `sysctlbyname` accumulated CPU time in a second five-second check (1.30 ms). A temporary build replacing both workers with blocked socket listeners still had roughly seven interrupt wakeups per second.

| Live workload, physical footprint in MiB | Before | After |
| --- | ---: | ---: |
| Fresh resident | 9.55 | 8.92 |
| 100 captures | 16.52 | 17.78 |
| 250 captures | 19.53 | 18.47 |
| 500 captures | 20.08 | 18.89 |
| Then 5 recordings | 22.88 | 19.80 |
| 10 recordings | 22.75 | 20.24 |
| 20 recordings | 22.55 | 18.97 |
| Then 250 mixed requests | 24.03 | 21.59 |
| 1,000 mixed requests | 24.19 | 18.64 |
| Three seconds later | 24.19 | 18.58 |

The resident kept the same PID through each run. An independent `footprint` reading during recording gave 20,267,872 bytes. Repeating the workload on the bundled example in a signed build without the window helper gave 16.72 MiB after 500 crops and 20.63 after 20 clips. It stayed within 23.20–23.32 MiB across the four mixed-request checkpoints and settled at 23.17 MiB.

After adding size tracking, the same live workload on a signed build without the helper gave 22.16 MiB after captures, 22.52 after clips and 22.42 after settling. This includes an in-memory entry for each capture. The last 500 mixed requests stayed within 0.05 MiB of each other at the two checkpoints.

## Repeat it

The earlier live runs on separate builds are historical. [The picker decision](macos-picker-dialog.md) supersedes that procedure. Use the file workload on development builds. Live checks require the installed app and approval.

```sh
shatter describe bench --json
shatter bench --runs 7 --json
shatter bench --live --library --window --load --idle --runs 7 --json
```

The short run uses the bundled dashboard. The longer command needs approval for live captures and silent recordings. Each flag works independently.

- `--live` measures a display, the first onscreen window, a 320 × 180 point area and the overlay. Otherwise captures crop the dashboard and recordings use a generated sample.
- `--library` creates 5,000 metadata records with hard links to the same original and thumbnail. Only the oldest contains the search word. It restarts the resident once to let it read the populated library, then measures status again. Two single timings start at restart. `restart_5000` ends at the restart reply and `ready_5000` ends when status reports a populated size cache, checked every 20 ms. The repeated `status_5000` timings begin after that. The `start` and `end` counters refer to the reopened resident. `--window` opens the library behind other windows and quits the helper after each measurement.
- `--idle` waits five minutes with no watches, window, captures or requests in progress. `--load` takes 500 area captures, records 20 half-second clips with no audio or controls, then runs 200 rounds of status, list 20, show, image info and edit show. Those 1,000 requests stand in for a day of work. This does not measure a day of elapsed time.
- `--scratch DIR` selects a short local parent directory for the temporary home. A separate launchd job runs the same signed binary with the tray and global shortcuts off. The command closes that job and removes the temporary library before returning. It never copies to the clipboard or runs the user's workflows.
- `--runs N` takes 1 to 31 samples per repeated timing. The default is seven. Output includes the samples in order and the median. `shatter ask '{"ask":"bench"}' --json` reads current resident counters without starting a benchmark.

## Measurement boundaries

- Command time includes process launch, the socket, taking and storing the original, making the thumbnail and returning JSON. Use `--no-copy --no-save` to avoid a clipboard change and a second export. Shot time is a separate request to the signed resident's native capture operation, including socket travel and PNG encoding. It omits process launch, history and the thumbnail.
- Overlay time starts when a synthetic region shortcut enters the same event queue as a registered key. It stops at the end of the first selection view draw on an unordered panel. The background layer uses the frozen display image. AppKit draws the panel without showing it or taking focus. This omits hardware key delivery, compositor scheduling and display scanout.
- Preview renders a rectangle on the 1200 × 800 dashboard to BGRA. Text uses the default Vision mode on the same file. Library open ends when the command reports the requested page. It includes launching the separate Rune helper.
- Memory is the resident's physical footprint, including compressed pages. The window helper has a separate process. CPU is user plus system time from `proc_pid_rusage`, converted from Mach ticks. Interrupt and package-idle wakeups are separate kernel counters. They cannot be added to get a total. Bundle size uses `du -sk`.

## Blood 0.0.23 trial

Shatter kept its 0.0.21 pin after [#25](https://github.com/wlkr-si/shatter/issues/25). The candidate used the same Shatter source, `2bd18f9`, with the workspace pin and the `tar` lock entry updated. The package content hash was identical. Both versions built and ran as separate signed residents on the same M1 Max. The candidate made the optimized executable smaller, increased the dev executable by 30%, slowed cached dev and optimized builds, and raised idle interrupt wakeups from 6.3 to 44.2 per second.

| Build measurement | Blood 0.0.21 | Blood 0.0.23 |
| --- | ---: | ---: |
| First dev build | 11.14 s | 8.85 s |
| First optimized build, after dev | 7.78 s | 8.95 s |
| Cached dev build | 2.37 s | 2.87 s |
| Cached optimized build | 2.44 s | 2.96 s |
| Dev executable | 8,477,640 B | 10,986,904 B |
| Optimized executable | 4,087,784 B | 3,958,664 B |

Builds used `blood build shatter.cli.main --dev` and `--opt 3` through `tools/slot`. The cached runs alternated old, new, new, old. The first-build timings are single readings on a shared Mac. The candidate's `blood check` and `blood lint core native engine cli` passed.

| Signed optimized resident, median ms | Blood 0.0.21 | Blood 0.0.23 |
| --- | ---: | ---: |
| Status, file benchmark | 12.40 | 11.93 |
| Region from a file | 16.17 | 14.67 |
| Render preview | 18.38 | 15.27 |
| Read text | 32.61 | 33.54 |
| First selection draw, offscreen | 89.29 | 97.61 |
| Live region to file | 49.00 | 62.59 |
| Live window to file | 54.71 | 48.80 |
| Live screen to file | 207.39 | 201.24 |

These are pooled medians from two `bench --runs 7` and two `bench --live --runs 5` sessions per version, again alternating old, new, new, old. Other work shared the Mac. One-minute load ranged from 16.1 to 16.7 for the file runs and 9.5 to 16.2 for the live runs. The signed residents used private libraries. The live benchmark removed its screen captures on exit.

The parity replay reused the file commands from [#23](https://github.com/wlkr-si/shatter/issues/23). All 77 exit codes and JSON replies matched after normalizing capture IDs, timestamps and private paths. All 25 image files, including the animated GIF, matched byte for byte. The trimmed MP4 containers differed in bytes, and all 12 decoded frames, frame timestamps and reported video properties matched.

### Rough use

Both signed builds completed `rough --seed 2501 --seconds 1200` on generated files with separate libraries and loopback upload hosts. Both passed the driver's library, original-file checksum and resource checks after each batch. These runs qualify the comparison at `2bd18f9`.

| Rough measurement | Blood 0.0.21 | Blood 0.0.23 |
| --- | ---: | ---: |
| Seconds | 1,200 | 1,200 |
| Batches | 366 | 367 |
| Requests | 7,481 | 7,501 |
| Catalog cases across 175 requests | 2,928 | 2,936 |
| Named refusals | 1,300 | 1,307 |
| Planned restarts | 2 | 2 |
| Interrupted clients | 29 | 29 |
| Acknowledged loopback uploads | 4 | 4 |
| Peak footprint | 48,251,936 B | 45,712,464 B |
| Peak open descriptors | 18 | 18 |

### Idle wakeups

Each signed resident sat idle for five minutes with a fresh library, no window, no watched folders and no retention limits. Shatter launches with `BLOOD_THREADS=14` by default.

| Five-minute idle measurement | Blood 0.0.21 | Blood 0.0.23 |
| --- | ---: | ---: |
| Interrupt wakes, width 14 | 1,903 | 13,247 |
| Interrupt wakes per second, width 14 | 6.34 | 44.16 |
| CPU time, width 14 | 118 ms | 265 ms |
| Package-idle wakes, width 14 | 3 | 4 |
| Interrupt wakes, width 1 | 1,902 | 15,055 |

A repeat using `bench --idle --runs 1` and Shatter's normal launch configuration counted 1,919 interrupts on 0.0.21 and 13,265 on 0.0.23 in 300 seconds, or 6.40 and 44.21 per second.

The symbolicated 0.0.21 resident sampled in `std.rt.pool_rescue_loop` at the timed wait and at `WidthController.step`, while Shatter's event and watch threads stayed blocked. Blood's pool rescue thread runs the Clotmon scheduler controller, which wakes on a timer to check for work and sample host load. On macOS the live host sampler reads CPU topology with `sysctlbyname`. The 0.0.23 rescue loop adds idle backoff for a quiet pool. [0.0.21 rescue loop](https://github.com/anomalyco/blood/blob/v0.0.21/std/rt/sync.blood#L3673-L3896), [0.0.23 backoff](https://github.com/anomalyco/blood/blob/v0.0.23/std/rt/sync.blood#L3757-L3801), [macOS telemetry](https://github.com/anomalyco/blood/blob/v0.0.23/std/sys/telemetry.blood#L522-L544).

In 0.0.21 all 11 socket workers wait in the kernel's `accept`. In 0.0.23 Blood checks for cancellation inside task scopes. The symbolicated sample showed one worker polling the listening socket and ten waiting for their turn. Each wait comes back at least every 250 ms, which accounts for about 44 wakes per second across the 11 workers. [0.0.21 accept](https://github.com/anomalyco/blood/blob/v0.0.21/std/sys/net.blood#L663-L681), [0.0.23 accept turn](https://github.com/anomalyco/blood/blob/v0.0.23/std/sys/net.blood#L475-L533), [0.0.23 wait slices](https://github.com/anomalyco/blood/blob/v0.0.23/std/os/net.blood#L345-L422).

`BLOOD_THREADS` sets the pool width. Width one still woke both residents, and the Blood guide exposes no setting to stop either timer. [Blood performance guide](https://github.com/anomalyco/blood/blob/v0.0.23/docs/guide/perf.md#L38).

## Second wave idle check

On 26 December I ran signed, optimized development builds from `c8ea383` on the same M1 Max. All six five-minute measurements started between 09:20 and 09:27 Central. Each used `bench --idle --runs 7 --scratch DIR --json`, fresh homes, files and no window. The stock run included `--library`, which runs in another home after idle. The 0.0.23 trial used the same locally cached tar and TOML sources. In the parked versions one worker at a time blocked in a native `accept` under a mutex. Other workers could handle up to the same number of requests in parallel.

| Blood | Width | Listener | Interrupt wakes | Package wakes | CPU ms |
| --- | ---: | --- | ---: | ---: | ---: |
| 0.0.21 | 14 | Stock | 1,915 | 0 | 92.5 |
| 0.0.21 | 4 | Stock | 1,920 | 2 | 96.5 |
| 0.0.21 | 22 | Stock | 1,905 | 0 | 102.1 |
| 0.0.21 | 14 | Parked | 1,915 | 1 | 96.6 |
| 0.0.23 | 14 | Stock | 13,276 | 8 | 247.5 |
| 0.0.23 | 14 | Parked | 102 | 0 | 10.0 |

The 0.0.21 listener change bought nothing. With 0.0.23 the native listener brought the interrupt rate down to 0.34/s. In seven calls on empty libraries the current build and the parked 0.0.23 build respectively took 13.25 and 13.84 ms for status, 16.25 and 16.60 ms to crop a file, 17.27 and 19.72 ms for a preview and 36.36 and 35.09 ms to read text. These medians on a shared Mac do not establish a consistent gain across commands. The previous build-time and size tradeoffs still matter. Keep the existing pin and listener. No live capture was attempted.

### Small reproduction for Blood

Build the following as `idle.blood` in a fresh directory with `Package { name: "idle", toolchain: "0.0.21" }` in `package.blood`. Run `blood build idle.main --opt 3 -o idle` and `BLOOD_THREADS=14 ./idle`. Leave the socket untouched. From another process read `proc_pid_rusage(pid, RUSAGE_INFO_V2, ...)` at 3 and 63 seconds and subtract `ri_interrupt_wkups`. Terminate the program and use a fresh directory with the pin set to 0.0.23 for the second reading.

```blood
namespace idle

pub fn main() -> u8 {
    provide { std.sys.Host, std.tasks.PoolTasks } {
        let .Ok(listener) = try std.sys.Unix.listen_with_mode("idle.sock", 64, 384) else { return 1 }
        defer std.sys.Net.close_quiet(move listener)
        scope {
            let jobs = Vec.new_linear<std.tasks.Task<(), std.tasks.NoError>>()
            for _ in 0..11u64 {
                jobs.push_linear(fork {
                    if (try std.sys.Net.accept(listener)) is .Ok(fd) { std.sys.Net.close_quiet(move fd) }
                })
            }
            Vec.drain_with(move jobs) { move job => job.join_ok() }
        }
    }
    0
}
```

With no clients, the small listener recorded zero interrupt wakes in 60 seconds on 0.0.21 and 2,629 on 0.0.23. This isolates the newer accept polling. The listener alone does not explain the 0.0.21 resident's six wakes per second. For another small runtime case, replace the body inside `provide` with the following and measure the same minute.

```blood
scope {
    let worker = fork { std.time.sleep(std.time.seconds(70)) }
    std.time.sleep(std.time.seconds(70))
    worker.join_ok()
}
```

The 0.0.21 program recorded 238 interrupt wakes while both tasks slept. Removing the fork and join and leaving one sleep gave 119. These timers are observable without Shatter. This example does not attribute all of the resident's wakes to a particular runtime function.

## Second wave compared with 577c9d3

On December 26 I ran signed, optimised development bundles with private libraries and no live capture. The first pass at `b70bad3` looked slower than `577c9d3` (16.42 vs 11.89 ms for status). I repeated `tools/dev bench --library --runs 11 --scratch DIR --json` in the order old, new, new, old. These are medians of the 22 repeat calls per build in milliseconds. Load varied from 44 to 72.

| Command | 577c9d3 | b70bad3 |
| --- | ---: | ---: |
| Status on an empty library | 13.42 | 13.13 |
| Status with 5,000 captures | 12.58 | 13.03 |
| Area from a file | 22.08 | 21.62 |
| Oldest match in 5,000 | 15.01 | 15.02 |
| List with 5,000 captures | 66.15 | 61.75 |
| Preview | 19.99 | 20.70 |
| Read text | 38.47 | 35.83 |

The initial slowdown did not persist. Five minutes of `bench --idle` recorded 1,910 and 1,900 interrupt wakes, zero package wakes and 96.34 and 82.67 ms of CPU time respectively. The bundle grew from 43,224 to 46,048 KiB (6.5%). The main executable grew by 1,622,576 bytes and the window helper by 1,253,680 bytes. Together they account for nearly all the increase.

For memory at rest I started fresh residents without the window helper, requested status and waited five seconds before `tools/dev ask '{"ask":"bench"}' --json`. The footprint went from 10,142,416 bytes at `577c9d3` to 10,650,344 bytes at `133668c`, an increase of 0.48 MiB. These measurements precede the later clipboard writer changes. See [the mixed run](rough.md) for those.

## Third wave command start

On December 26, [#58](https://github.com/wlkr-si/shatter/issues/58) moved the Apple frameworks into a signed library. The same executable starts the resident and runs commands. It links only libSystem. The resident and native workers load the library on startup. Other commands load it on the first local Apple call. See [the build contract](../docs/architecture.md).

| Median milliseconds, 32 calls per build | Before | With deferred loading |
| --- | ---: | ---: |
| `status --json` | 13.39 | 4.92 |
| Status by Unix socket | 1.56 | 1.42 |
| `describe --json` | 11.02 | 3.59 |
| `image info examples/code.png --json` | 14.67 | 5.28 |
| `mcp` through the first initialize reply | 11.22 | 3.18 |
| `up --json` after stopping the resident | 164.49 | 165.12 |
| `shot --tree --pasteboard shatter-58 --json` | 252.64 | 233.98 |

These were signed development copies of `89688d9` and `99f31ba`, with Blood 0.0.21 at `--opt 3`, native code at `-O3` and the same release window helper. The M1 Max was shared, with a one-minute load of 32 to 40. Each build used a private, empty library. I warmed both commands once, alternated which ran first on each pair and checked each JSON reply. The timer ran from just before spawning the executable until stdout closed. For MCP I wrote one JSON-RPC initialize request with protocol version 2025-11-25 and stopped at the first reply line. For socket status I timed connect, one line containing `{"ask":"status"}` and one reply. Each `up` included launchd and a ready resident. Each `shot` started a new offscreen helper, read the Library and quit. Visible window startup still needs a live check. Neither resident start nor window time showed a clear gain from moving the frameworks.

The first comparison, before the build pairing and log changes, gave 12.93 and 4.44 ms for status at load 19. A repeat during the window experiment at load 58 took 21.75 and 7.24 ms. Five milliseconds is a target for the median on this Mac. Individual calls and busy periods run longer.

Temporary clocks around `status` isolated the cost. From spawn to a C constructor took 10.00 ms before and 2.46 ms after, including dyld and framework initialization. From there to Blood main took 0.39 and 0.09 ms. Environment setup took 0.04 and 0.03 ms, home checks 0.17 and 0.11 ms, command handling including the socket 1.46 and 1.39 ms, printing 0.03 and 0.02 ms and closing 0.55 and 0.33 ms. These are separate medians of 32 runs. A small link probe counted 647 images and 433 initializers with the same frameworks, 82 images and five initializers with libSystem alone. Delayed framework linking failed on Objective-C constant string references.

The first split took the signed bundle from 45,712 to 45,776 KiB by `du -sk`. The final comparison measured 45,924 KiB including concurrent changes. Hiding private symbols saved 241,168 bytes in the library. The release window helper accounted for about 35 MiB of the bundle. I kept both independent app icons and the same Rust profile. The evidence for the Blood idle timers above still applies.

I tried skipping the first 60 ms pause before the window idle check. On a busy Mac I ran `shot FILE --tree --theme THEME --pasteboard shatter-58` on the default Library and with `--page` for each other page. The first light and dark pairs gave identical control trees. The Editor, Workflows, Uploaders and Tools pictures differed in both themes. Repeating the original also gave different pixels. I stopped the trial after 60 cold opens and kept the pause.

### Large replies and busy libraries

Before the framework change, a local Unix socket returned a single JSON object padded to exactly 100 KiB and then 3 MiB including the final newline. Waiting for readability when the socket would block and draining available bytes immediately took the median from 42.17 to 10.65 ms at 100 KiB (32 pairs) and 1,036.16 to 25.92 ms at 3 MiB (eight pairs). Every byte matched. A split reply succeeded. A missing newline, an oversized line and a silent socket returned `failed`, `usage` and `timeout` respectively.

Near log rotation, `status` used to split every line into a new string. It now walks backward to find the last five errors and reads settings once. On `8d0f058` with and without the change, 32 alternating pairs on a 966,000-byte log of 23,000 successful calls took 12.70 and 9.62 ms. Adding seven errors at the end gave 8.67 and 5.50 ms. Putting them first gave 10.99 and 6.85 ms. Twelve logs including CRLF, missing final newlines and invalid UTF-8 gave the same `logs` at limits 1, 10 and 1,000 and the same status errors.

## Third wave picture and clip costs

For [#64](https://github.com/wlkr-si/shatter/issues/64) I compared `b9236c2` with the optimised versions of each changed path through `b89945c` on December 26. The biggest waits were asking for one GIF frame at a time, loading the same artwork for each layer and decoding a picture separately for words and barcodes.

Each cell gives **median wall milliseconds / highest resident MiB** over three calls, before → after. The M1 Max (64 GB, macOS 27.3) was shared. I alternated builds for the still operations except Look and repeated the unchanged video render in pairs. Some runs were much slower under load. The preview, WebP and Compare changes earn their place on peak memory. I would not infer a speed change for those or for unmodified operations from these timings.

| File operation | 1200 × 800 | 5120 × 2880 | 10000 × 10000 |
| --- | ---: | ---: | ---: |
| Edit preview | 30.5 / 27.9 → 49.2 / 24.1 | 237.3 / 291.4 → 280.6 / 234.9 | 1618.1 / 1537.7 → 1403.7 / 1156.0 |
| PNG | 28.9 / 14.0 → 30.1 / 13.9 | 255.8 / 67.2 → 243.8 / 67.2 | 1383.9 / 395.6 → 1369.5 / 395.4 |
| JPEG | 27.5 / 20.2 → 27.0 / 20.1 | 218.0 / 179.1 → 198.8 / 179.0 | 1109.2 / 1160.4 → 1134.8 / 1160.3 |
| WebP | 127.7 / 36.9 → 134.0 / 32.1 | 1517.8 / 418.7 → 1465.4 / 362.6 | 9896.4 / 2762.1 → 11333.0 / 2380.7 |
| Read words | 100.2 / 41.7 → 103.2 / 41.5 | 253.8 / 197.4 → 249.4 / 196.8 | 1434.0 / 1155.7 → 1676.9 / 1154.5 |
| Look | 404.8 / 109.3 → 390.3 / 126.8 | 592.9 / 237.1 → 442.6 / 248.8 | 3201.8 / 2464.6 → 2151.5 / 1714.5 |
| Compare counts | 38.2 / 31.2 → 43.3 / 27.4 | 332.9 / 346.9 → 326.4 / 290.5 | refused 17.2 / 8.6 → 17.9 / 8.5 |
| Effects | 104.3 / 82.1 → 102.5 / 66.9 | 922.7 / 821.7 → 497.4 / 595.0 | refused 760.5 / 392.4 → 13.4 / 9.9 |
| Stitch | 46.1 / 27.2 → 42.0 / 27.2 | 454.3 / 290.6 → 456.2 / 290.5 | usage 14.7 / 6.1 → 16.1 / 6.0 |

The last three entries in the right column time the existing size checks. Compare and effects accept up to 64 megapixels. Stitch accepts frames up to 8192 rows. No large result was drawn in those cases.

| Clip operation | 10 seconds, 40 frames | 5 minutes, 1200 frames |
| --- | ---: | ---: |
| GIF | 491.3 / 37.9 → 295.3 / 31.0 | 11165.7 / 328.9 → 5327.2 / 43.5 |
| H.264 render | 505.4 / 40.5 → 437.4 / 40.6 | 1656.3 / 41.6 → 1560.4 / 41.6 |

### Repeating the file run

Build the native probe with `tools/slot make -s -f native/Makefile -j3 mode=release build/native/release/probe` and run `build/native/release/probe OP JSON` once per measurement with absolute paths and a fresh output. I used a monotonic timer from spawn to exit and Darwin `wait4` peak RSS. Separately I ran `sample PID 1 1` during the same operations. For short requests I let the sampler attach before calling the same native operations in a loop, outside the timed run.

- Use `examples/code.png` and `examples/settings.png`, also stretched to the two larger sizes with nearest-neighbour scaling. For `render`, write BGRA with a 150 × 35 redaction at (20,25) and an eight-pixel arrow from (220,140) to (65,75). Use default `image.convert` options for each extension, fast `text.read`, `image.compare` without output, and `stitch` with offsets zero and half the frame height.
- For `effects.apply` use the second picture as background, top-left watermark, five scattered images, random watermark and centred watermark, then apply contrast 1.1 and write PNG. Two colour matches and a watermark using one 5K reference also fell from 646.5 / 594.8 to 440.8 / 481.9.
- Run `tools/dev look FILE --json` on a warmed private resident, smallest picture first. Blood 0.0.21 used `--opt 3` and native code used `-O3` in both signed bundles. I measured command wall time and polled resident RSS with `proc_pidinfo` every 5 ms. These peaks include caches. Five more 100-megapixel calls reached 2516 MiB, with the last three within 10 MiB of each other.
- Generate silent H.264 clips with FFmpeg `testsrc2=size=320x180:rate=4`, `-c:v libx264 -g 8 -preset ultrafast` and the two durations. Run `video.gif` at width 320 and 4 fps. Use `film.render` over the whole clip at rate 1 with a 45 × 25 redaction at (15,20). I used the same renderer for both measurements to exclude concurrent changes to video export.

### What changed and what stayed

- In the five-minute GIF, 212 of 277 main-thread samples were waiting for a frame. Requesting up to 16 exact times together and draining temporaries after each frame cut that wait. Each batch holds up to 4,194,304 pixels or one larger frame. Higher output rates and missing frames use individual requests. Both GIFs matched byte for byte, as did trims, palette changes and byte limits on 4 and 23.976 fps sources. An asynchronous Core Image render trial took 381 and 1778 ms against 316 and 1052 ms. A paired repeat gave mixed results, so I dropped it. FFmpeg reported matching SHA-256 hashes for each pair of decoded video streams.
- A single branch of the 5K effect chain spent 287 of 519 main-thread samples reading layer pictures. One run now shares decoded data by path, checking each new picture against the remaining 134,217,728 pixels before decoding it. The existing size and completeness checks still run. Sharing one Core Image node changed 12 pixels and forcing eager decode changed two on a rotated JPEG. Separate image handles on the same data preserved the output. Ten distinct 5K references returned `refused` without writing. Repeating one reference or disabling the extra layers succeeded.
- The large preview spent 423 samples decoding a full-size thumbnail. Upright images now use the original dimensions directly and the editor keeps the bitmap backing its first snapshot. WebP fills the encoder's own ARGB buffer. Each saves one large allocation. Skipping colour normalization changed transparent WebP output and was dropped. PNG samples were in ImageIO encoding and JPEG samples in colour conversion. File writes did not stand out.
- Compare releases the first source before drawing the second. Count-only calls avoid painting and can skip identical unmasked rows of equal-sized pictures. Identical 5K files took 316.2 → 282.0 ms. Counts, area hits, changed bounds and output bytes matched in 80 cases including overlaps, exclusions, tolerance, unequal dimensions and four views.
- Full Look and background indexing share the original picture for words and barcodes. Find and text-only requests skip barcodes. OCR replies and Look results matched apart from temporary filenames. The preview buffers, PNG, JPEG, WebP, effect and stitched outputs matched byte for byte. Additional fixtures covered transparency, greyscale, indexed colour, Display P3 and rotated JPEG.

I tried disabling the ImageIO cache and giving Vision a CGImage directly. Four consecutive 100-megapixel fast reads in one process ended at 1830 MiB with the original code, 1830 MiB without caching and 1827 MiB with a CGImage. I dropped both experiments. A separate cold accurate read timed out in Vision while its model was compiling. The warmed resident completed the measured series.

These measurements used files only. Live capture, editor responsiveness while dragging and export from an installed recording still need a check in the installed app.

### Offscreen window readiness (#69)

On the shared M1 Max, signed dev builds, 1120 × 760 at 2×, empty Library, each call ran `tools/dev shot FILE --tree --theme THEME --pasteboard shatter-69` with `--page` for the other five pages. On 70dfed1 three repeats per theme gave three different PNGs each on Editor, Workflows and Uploaders. Capture and the empty Editor were still moving after the 300 ms idle deadline. Checking idle alone also misses outstanding engine requests. Rune's headless inspector does not run the separate frame exporter's settle callback.

The inspector now waits for the window's ready key and idle together. Offscreen tab changes and arriving content skip layout travel. A long-running animation can continue after the idle deadline, but the window must still report ready. Live transitions stay on. Each of 20 cold launches per page per theme returned the same PNG bytes and outline as its peers. Median elapsed milliseconds including command start, drawing and helper exit, before (3) → after (20), light / dark:

| Page | Light | Dark |
| --- | --- | --- |
| Library | 235 → 141 | 223 → 144 |
| Editor | 682 → 301 | 615 → 298 |
| Settings | 1021 → 563 | 1030 → 536 |
| Workflows | 623 → 291 | 637 → 302 |
| Uploaders | 644 → 297 | 653 → 299 |
| Tools | 668 → 505 | 670 → 522 |

Three more opens each of Library and Editor in each theme with the example dashboard also matched within each group. A changing clock, a playing movie or different library data can still produce different pictures. Visible opening time needs an installed check.

## Opening the window offscreen (#75)

December 26, shared M1 Max. In `sample PID 1 1`, 206 of 223 samples in `__open` were on the Library worker. The final sample found one in the whole helper. The grid was opening every original PNG and WebP to check for animation. Now it checks the header once when needed, keeps the first request through the initial focus event, reads the next page while checking this one and starts the first 16 thumbnails before layout. The last two changes brought a 5,000-item open from 163 to 136 ms and made the pictures after Escape consistent.

### Release medians

20 runs per case, `b2432a5` → the new startup path, with other work landing on main. A cold open starts a fresh helper with normal filesystem caches. A warm return clicks Library from Workflows in that same process.

| Library | Cold ready / key, ms | Cold through PNG, ms | Warm ready / key, ms | Open MiB before PNG |
| --- | ---: | ---: | ---: | ---: |
| Empty | 41 / 42 → 35 / 36 | 68 → 62 | 137 / 138 → 137 / 138 | 38.7 → 27.8 |
| 5,000 | 366 / 370 → 129 / 133 | 457 → 212 | 326 / 330 → 137 / 139 | 85.0 → 94.2 |

Both met 300 ms cold. Clicking a tab missed 100 ms warm even when empty. Command–1 through Command–5 now skip offscreen transitions like clicks. Keyboard returns clocked 4 / 5 ms empty and 90 / 92 ms at 5,000. Live motion stays on.

Use a separate development home with the release resident running. Import the dashboard example once and hard-link copies of the picture and thumbnail into 4,999 more records with different IDs and paths, text indexing off. Start the signed release helper with `--inspect-socket SOCKET --realtime --size 1120x760 --scale 2 --theme light --tool-pasteboard shatter-75`. Time from spawn through `hello`, `wait` for `window-ready` and idle, then the reply to Escape. Read `proc_pid_rusage`, the tree and PNG. Click Editor, Workflows and Library, repeat the key, quit and wait for exit. These times exclude Launch Services and visible presentation.

In three instrumented 5,000-item runs before the changes, launch to Rust main took 14.3 ms, fonts 0.13 and the first settings request 2.5. From setup end to adapter took 28.1, device another 1.8, renderer and shader setup through socket creation another 6.1. Overlapping that work, initial and repeated permission calls took 0.7, history 118.9 and shared IDs 1.9. From the last records to updating took 227.9, dates and filters 6.2 and layout through first tiles 15.7. The view draws compiled-in SVG icons.

### What stayed out

A temporary release build alternated old and new settings in blocks of five, 20 opens each. At 5,000, skipping only the second focus load or only the header reads took 343 or 181 ms respectively (seven extra runs each). Together they took cold opens from 363 to 159 ms.

In those 20 pairs, hide after PNG output, confirm hidden, wait 180 ms, refresh and show without activation. Empty reopen to ready / key took 8.5 / 8.8 → 8.7 / 9.1 ms. At 5,000 it took 324 / 329 → 154 / 159 ms. Hidden cost 63 MiB empty and 112 MiB at 5,000. After the 5K editor it kept 219 MiB even after two seconds (three runs). Closing still exits the helper, releasing its memory. The resident is separate.

### Opening a page directly

Read the theme first and show the requested page once its requests finish. Editor loads the ordered captures for navigation. Other named pages skip Library. At 5,000, `shot FILE --theme light --tree --pasteboard shatter-75` with and without `--page PAGE` gave these median ms including exit (three before with timing marks, 20 after).

| Default | Library | Editor | Settings | Workflows | Uploaders | Tools |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 594 → 268 | 972 → 281 | 734 → 234 | 955 → 240 | 653 → 86 | 640 → 92 | 920 → 104 |

On a single 5120 × 2880 import, the Editor tab took 137 → 125 ms (20 each). Preparing the picture between revision checks accounted for 64 of 79 ms in the original loading view. Direct `shot --page editor` took 296 → 216 ms (six then 20). The helper was ready at 138 ms and answered Left at 141 ms with 267 MiB open (20). In eight alternating pairs, omitting a second Library visit before pressing Details and Editor took 1,367 → 1,186 ms. Opening Workflows directly took 352 → 94 ms. Those mimic navigation to a named capture and a prompt offscreen.

Across 952 `shot` runs, each of 32 groups had one PNG hash and one outline hash. Groups covered both themes and all pages including default at both library sizes, plus Library and Editor on the 5K file. One Library shot with the 5K file took 14.08 s, finishing at the minute refresh after the requests had returned. That stall did not recur in 660 isolated inspector launches. If only images are still pending, the offscreen view now schedules another readiness check in 16 ms. In 160 more shots of that Library, the maximum was 433 ms and each theme had one PNG and one outline. The original trigger remains uncertain.

The signed helper was 37,255,920 bytes with thin LTO, four codegen units, abort on panic and stripping. Kept Rune's tooling for the inspector and headless renderer, including the shared shaders. The trace pointed to file reads, so no feature cuts or alternate compiler profiles. Check visible launch, the first real keystroke, refocusing, named-capture selection, workflow prompts and motion with the installed build.

## Rechecking the noon build on December 26

In [#90](https://github.com/wlkr-si/shatter/issues/90), copying an edited image took 49.23 ms. Shatter encoded a Library PNG, decoded it and encoded another PNG at paste size. Rendering straight to the private transfer folder took 35.55 ms. The newer clipboard also supplies TIFF. Noon offered a PNG and file URL.

Medians in ms unless marked. **Bold** means over 5% and over 1 ms slower than noon, using unrounded times. Noon is `64f9469`, before is main at `8903044` and after is that same revision with the single render. Later merges are outside this comparison. The last column reports median time inside each check in a separate instrumented build of before. Each figure includes every invocation of that check per operation. Some checks contain others, so the times overlap.

| Operation | Noon | Before | After | Checks and observations |
| --- | ---: | ---: | ---: | --- |
| Status | 3.85 | 4.36 | 4.06 | Request and visibility checks each under 0.002 |
| Describe | 3.33 | 3.53 | 3.34 | Local command |
| MCP first reply | 2.81 | 2.96 | 2.89 | Spawn through first line of `initialize` |
| List 100 of 5,000 | 7.97 | 7.08 | 8.69 | 100 records returned |
| Find oldest of 5,000 | 5.05 | 5.15 | 5.59 | One matching ID |
| List 100 of 50,000 | 4.64 | 5.04 | 4.80 | 100 records returned |
| Find oldest of 50,000 | 5.22 | 5.33 | 5.42 | One matching ID |
| Import | 12.32 | 12.73 | 12.76 | Request 0.013, visibility 0.013 |
| Capture region from file | 12.39 | 12.62 | 12.40 | Source revision 0.010, visibility 0.015 |
| BGRA edit preview | 10.64 | 11.03 | 10.86 | Edit snapshot 0.043, source revision 0.040, recheck 0.015 |
| Save | 19.58 | **21.19** | 20.53 | Capture snapshot 0.165, edit 0.062, recheck 0.042. Staged copy and guarded publication. Repeat 14.77 / 15.26 / 15.38 |
| Copy to named board | 28.27 | **49.23** | **35.55** | Source revisions 0.137, rechecks 0.128, covers 0.028, edit 0.042, transfer formats 18.17 |
| Export PNG | 13.49 | 13.68 | 13.62 | Across formats, edit snapshot 0.076–0.086 |
| JPEG | 9.26 | 9.75 | 9.27 | Across formats, source revision 0.057–0.066 |
| HEIC | 48.88 | 47.85 | 48.88 | Across formats, source recheck 0.039–0.051 |
| TIFF | 21.34 | 21.12 | 21.36 | Across formats, filter word lookup under 0.001, advice 0.004–0.005 |
| GIF still | 19.24 | 19.49 | 19.61 | Single frame |
| AVIF | 166.91 | 168.15 | 169.82 | 1.7% above noon |
| WebP | 82.55 | 84.14 | 85.10 | 3.1% above noon |
| APNG | 25.29 | 25.55 | 25.18 | From the edited still |
| BMP | 8.62 | 8.51 | 8.59 | Same marked image |
| Plain text | 42.61 | 43.03 | 43.09 | Source revisions 0.143, rechecks 0.076 |
| Accurate text | 276.82 | 270.22 | 260.33 | Source revisions 0.121, rechecks 0.085 |
| Shape auto | — | 379.21 | 377.13 | Unavailable at noon. Code-shaped OCR review 143.77 including one extra read, reported limited |
| Look | 251.96 | **277.83** | 258.66 | Private word scan 0.159, rechecks 0.099. Vision recognition. Repeat 209.57 / 203.68 / 211.54 |
| Compare | 429.00 | 420.94 | 369.24 | Rechecks 0.108, file identity 0.012 |
| Compare with `--check` | 36.53 | 34.27 | 34.03 | Rechecks 0.100, file identity 0.010. 959,157 different pixels |
| Prepare one | 126.96 | 131.91 | 125.87 | Revisions 0.317, edit snapshots 0.147, rechecks 0.144 |
| Prepare 20 | 1214.04 | 1214.02 | 1213.80 | Revisions 0.189, file identity 0.166 across all 20 |
| GIF from movie | 50.91 | 49.39 | **57.28** | Visibility 0.012. ImageIO palette selection and GIF encoding. Repeat 42.51 / 40.38 / 41.17 |
| Render MP4 | 96.04 | 99.28 | **108.61** | Visibility 0.013. Most samples were waiting on threads and timers. Repeat 96.49 / 91.47 / 91.99 |
| First selection draw | 11.29 | 11.09 | 10.78 | File input, offscreen |
| Library ready | 143.28 | 144.30 | 146.07 | Fresh helper, 5,000 records |
| Workflows ready | 137.12 | 137.25 | 137.22 | Click from Library through idle |
| Resident start | 172.53 | 178.64 | **185.09** | CLI waiting for readiness, 50 ms polling interval. Repeat 174.70 / 173.13 / 178.75 |
| Resident MiB | 10.31 | 10.52 | 10.49 | Empty library |
| Interrupt wakes/s | 7 | 7 | 7 | At rest |
| Package wakes/s | 0 | 0 | 0 | At rest |
| CPU ms/s | 1.15 | 1.25 | 1.19 | Includes the measurement request |

Use signed, isolated development bundles at fixed paths, Blood 0.0.21 `--opt 3`, native `-O3` and the release window helper. On a shared M1 Max running macOS 27.3, wait for one-minute load below 25 before timing. Rotate noon, before and after, shutting down the previous resident first. Run seven blocks of three media calls, three blocks of seven library calls after a warmup and 21 individual starts per build. Time CLI spawn through exit with JSON collected. Turn off automatic indexing, save, copy, toast and sound. Use the history setup above with `needle` on the oldest record. Time `up` through ready, wait 650 ms and subtract two resident usage readings taken one second apart.

Import `examples/code.png` (1200 × 800). Preview and apply a 160 × 90 redaction at (50, 40). Save to a new name, copy to a named board and export each format. Compare against `examples/dashboard.png`. Use that dashboard for the 320 × 180 region at (100, 100) and for `overlay.open` with a monotonic event time and `front: false`. Read `draw_ms` and close. For prepare, crop the code picture to 480 × 156 at (60, 120) and redact both matches for Studio on every copy. Render a silent two-second 320 × 180, 4 fps test pattern as GIF at source size and H.264 at width 240. Use the offscreen inspector above, from spawn through `window-ready` and idle, then the Workflows click through ready and idle. No live capture, visible presentation or receiving app is measured here.

For each flagged row, sample the active process at 1 ms intervals. Repeat in reverse build order with 28 calls per media case in four warmed blocks, and 21 starts without the idle measurement. Repeats above are noon / before / after. Two calls finished as load rose past 25, so the first repeat of each under the limit is used. The displayed medians were unchanged. Only copy still crossed both limits in the repeats, at 30.54 / 48.39 / 35.93 ms. The initial slowdowns in save, OCR, movie times and startup did not reproduce. The copy change does not run on those paths.

Kept LZW for the clipboard TIFF. In 21 ImageIO runs, uncompressed output took 4.30 ms against 18.67 for LZW but grew the edited code TIFF from 145,308 to 3,843,700 bytes. Deflate took 16.01 ms there but 170.19 versus 52.05 on a noisy frame. Also dropped a trial caching source resolution with the decoded pixels. In 24 alternating copies per build it took 36.57 versus 35.64 ms on the code picture and 238.51 versus 237.42 on a 3840 × 2160 TIFF.

The three builds produced matching bytes for all nine still exports, BGRA preview, prepared card, movie GIF and selection shot. On the landed build `1d839dd`, both original and edited PNG and TIFF pasteboard pixels matched before, including automatic refresh, opaque redactions and 144 DPI display size. Changing the edit during a multi-item copy or drag returned `conflict`, left the named board unchanged and removed the staged files.

## Local build size, December 27

The 60 GiB reserve came from the overnight run. Normal builds now check the volume holding the checkout and stop below 5% free. There are still two build slots. A command that exits with 75 inside a slot returns that code to its caller without running twice.

The Mac started with an existing Blood cache of 194,328 KiB and no `build` or `app/target` directory. I sampled those three directories every three seconds through a signed release build, including a restart of the Rust compiler with the same cache. The high reading across 347 samples was 923.7 MiB above the starting point. The Rust directory accounted for 822.3 MiB of that. This measures local build files. It excludes shared package caches and other processes on the volume.

Optimizing the window for size reduced the signed bundle from 48,610,240 to 44,045,312 bytes. The editor and Library both drew byte-identical 1120 × 760 PNGs from the dashboard example in light mode. Repackaging with `tools/bundle --built` took three seconds, including 0.60 seconds for Cargo to confirm the window was current. A separate checkout sharing an explicit Cargo build directory still refreshes its own window.

## Through Save, Copy and preview, 2026-12-29

A 3456 × 2234 picture reached the Library, a file, a named Mac pasteboard and an offscreen preview in **102 ms** at the median. The same work took 545 ms in 0.0.6. These timings start with a file. They exclude ScreenCaptureKit, display presentation and another app drawing the paste.

| Work | Pixels | 0.0.6 median | 0.0.7 median | 0.0.7 slowest |
| --- | --- | ---: | ---: | ---: |
| Save and copy, then preview | 1200 × 800 | 90.68 ms | 25.20 ms | 30.29 ms |
| Save and copy, then preview | 3456 × 2234 | 545.47 ms | 102.21 ms | 107.29 ms |
| Preview alone | 3456 × 2234 | 60.92 ms | 4.52 ms | 10.67 ms |
| Open the selector | 3456 × 2234 | 30.04 ms | 21.21 ms | 32.28 ms |

A new, unedited screen picture can supply a checked PNG to both destinations. A repeat with a shaped selection or marks goes through the renderer. The preview reads a small image. AppKit can ask for TIFF later, so the resident prepares it in the background while the PNG is already available.

We also measured the cost to a reader asking for the TIFF immediately. Start timing before the capture request, then spawn a separate process that reads PNG, TIFF and the file URL from the named pasteboard. Across six reads after a warmup, the median through that process exiting fell from 99.25 to 40.98 ms on the small picture and from 512.45 to 229.02 ms on the large one. The large TIFF read itself still waited a median 110 ms. A program that accepts PNG can read it immediately.

### Repeat on a Mac

Use a signed release build of each version in a separate development home with shortcuts off. On an M1 Max running macOS 27.3, run the old, new, new and old builds in that order. Use the dashboard example and a nearest-neighbor copy at 3456 × 2234. With automatic indexing, sound and notifications off, issue a full-size file-backed region capture with save and copy enabled and a private pasteboard. Require both receipts. Ask for `toast.show` with the resulting ID. Then open and close the selector on the same file.

Time each round trip to the resident with a monotonic clock. Discard the first pass at each size in each block and keep nine small and six large samples. Add the capture and preview times for each pass before taking the median. For the separate reader run, increase the top and left inset by one pixel per pass. Check both representations have data. Keep the normal clipboard untouched.

For a build-only check, run the release packaging step again with a Cargo target and build directory that refer to the same folder through different paths. Cargo reused the release helper in 0.15 seconds. Packaging took 1.62 seconds. The compiled helper had the same bytes and the signed helper retained the same code hash. A distinct shared build directory still forces a refresh.

## Drawing over a selection, 2026-12-29

The selector used to return every earlier mark, its points and the undo state after each pointer move. With three long pen strokes already on the screen, the request went from 5.28 ms to 0.38 ms on the same M1 Max. The ordinary command can still ask for the full state. The selector uses the shorter reply during a stroke and gets the full result on release.

| Earlier pen strokes | 0.0.7 full | 0.0.8 full | 0.0.8 brief | 0.0.8 brief, 90th percentile |
| ---: | ---: | ---: | ---: | ---: |
| 0 | 0.640 | 0.661 | 0.560 | 0.987 |
| 1 | 2.285 | 1.202 | 0.390 | 0.608 |
| 3 | 5.279 | 2.541 | 0.376 | 0.509 |

Each cell is in milliseconds. The first three time columns show medians. These are resident request times, including the local socket. They exclude screen acquisition, the display refresh and the time between physical mouse events.

Use signed release builds in separate development homes. Open the example dashboard with Adjust, drag from (40, 10) to (1160, 735) and choose Pen. Trace zero, one or three 512-point ellipses centered on (600, 353) with radii 402 and 254. Start a stroke at (990, 352). Time each of 120 moves around the ellipse, opening a new local connection for each request. For the last two columns send `brief:true` on `overlay.act` moves. Release and read `overlay.state`.

A separate pass traced a 440-point freehand region, added three long strokes, sent 232 moves in the next stroke and tried Undo and Redo. Both replies led to identical full states at three points during the stroke and at the end. The 1002 × 624 exported PNG also matched byte for byte.

## From preview to a finished 4K picture, 2026-12-29

Signed 0.0.8 and 0.0.9 release bundles on the same M1 Max, offscreen with separate Libraries and a private pasteboard. Times are medians in milliseconds.

| Action | 0.0.8 | 0.0.9 |
| --- | ---: | ---: |
| Edit an older capture from its corner preview, 5,000 captures | 552.50 | 149.81 |
| Open a different ID from a second preview with the editor open | 386.34 | 134.68 |
| Add five arrows, move one end, undo the move and copy, automatic Save and Copy on | 1880.08 | 1009.92 |
| Same sequence with both automatic actions off | 1319.89 | 968.15 |
| Final Copy in the automatic sequence | 198.63 | 7.96 |
| Separate process reading PNG, TIFF and the file URL after Copy | 160.97 | 167.91 |

For opening, seed 5,000 records with the example dashboard as the latest and copies of the receipt behind it. Time the preview's Edit command through the editor returning the requested ID. Check the ID after each swap. There were three runs on the old build and five on the new one. The direct command `window show editor --id ID` took 117.83 ms on the new build. It avoids building and searching the Library grid.

For editing, use a 3840 × 2160 dashboard with a file-backed region capture. Time each edit and the final copy through the resident socket. Add those times within a run. Drop the first run of each set, leaving three runs in 0.0.8 and four in 0.0.9. A separate process reads all three representations after the reply. This last row includes reader startup and encoding, and is outside the edit total. The PNG, TIFF and saved file matched the export pixel for pixel. Neither trial times live screen acquisition or the next display refresh.

## Reading a cropped drawing

On an M1 Max in 0.0.11, reading three pen strokes through `edit.show` fell from a median of 66.91 ms to 52.59 ms. These are two signed development builds, one run each. This measures the 281,641-byte response on the resident socket, including opening the connection and reading the reply. It excludes parsing in the client. Each run made 18 requests and omitted the first three.

Use the dashboard example. For each stroke, take 4096 points with x = 100 + 600i / 4096 and y = 140 + 150n + 39 sin(i / 97). Start both indexes at zero and round to three decimal places. Use width 3 and rotate the last stroke 12 degrees. Crop to (30, 238) at 800 × 432 and right-align the last two strokes. The first is outside the crop. The two exports matched exactly, including the rotated stroke. The new path reads the points once to measure both axes.
