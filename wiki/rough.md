# Rough use

Run from a development checkout on a Mac. The driver starts a separate signed launchd job with its own private home, lowers its priority and talks to its socket. It refuses the installed application. The seed picks the starting point in the resident’s catalog and varies pin zoom, mark positions and overlay coordinates. Use the same build and seed to repeat the request sequence. Scheduling and resource measurements will vary.

```sh
BLOOD_THREADS=1 SHATTER_WINDOW=0 SHATTER_BUILD=dev nice -n 15 tools/bundle
tools/mock-host
```

Leave the host running. In another shell, use its printed port and an existing short local directory with at least 60 GiB free.

```sh
BLOOD_THREADS=1 nice -n 15 tools/dev rough --files-only --scratch "$scratch" --mock-port "$port" --seed 2201 --seconds 300 --json >"$scratch/result.json" 2>"$scratch/batches.log"
```

With `--files-only` the driver skips desktop and microphone discovery (`windows`, `window.inspect`, `pointer`, `displays` and `record.inputs`). The final counts distinguish those omissions. Neither mode captures the live screen. Use 10800 seconds for three hours. Without a port the driver skips real uploads. It prints the seed and temporary directory to standard error before startup and writes a measurement after each batch. A completed run removes its own directory after shutdown. A failed run keeps it for diagnosis. Stop the mock host when finished.

## What the numbers cover

- The clock starts after setup. A workflow tags an imported example and a watched copy. A silent recording of generated frames supplies a third original and a video frame. A credential-free binary upload requires an exact loopback receipt. A mismatched scroll pair must return `refused`.
- Each batch opens, adjusts and closes a hidden pin and an offscreen file overlay, reads history alongside image information, rejects a broken import and drives four pairs of requests. The catalog pass visits every distinct nonempty `ask` from `describe` in three rounds with ordinary, unusual and malformed fields. Unrecognized request names stop the run before dispatch. The number of complete passes is `cases / (3 × catalog)`, rounded down.
- The catalog uses dry requests. Reads can still perform work. The screen color request always has an incomplete point. No real desktop pixels, permission dialogs, front windows, sound, printing, real clipboard changes or public uploads are needed. Refusal counts include expected validation errors and unavailable operations such as reading a closed window.
- Every thirteenth batch starting with the first, a local client is killed partway through writing a request. Every 24 batches starting with the first, the driver changes a mark, undoes and redoes it, moves the watched copy to trash and restores it. It restarts the resident in batches 12 and 24, then keeps the same process for the remainder. Uploads repeat every 120 batches when enabled.
- After each batch the resident must answer with its expected PID, home and idle state. History must match the three records on disk with nonempty thumbnails and unchanged BLAKE3 checksums. The driver checks staging folders, temporary names, credential journals, receipt counts and Keychain references. When it finds an inbox or outbox file, it allows up to five seconds for background work to finish, records the filename and wait in milliseconds, and fails if the folder still has files. It does not enumerate the user’s Keychain or inspect other apps’ windows.
- Memory is the resident’s physical footprint from `bench`. Files are numeric descriptors counted by `lsof`. Growth over the first sample by more than 96 MiB or 12 descriptors stops the run. After warmup, each 64-batch minimum must stay within 32 MiB and three descriptors of the minimum in batches 65–128. Review the logged values for smaller trends too.

## Night of December 25, 2026

I used generated files, a signed development build without the window helper and a loopback HTTP host. I left live screen capture and recording out of every run. The first two pilots included desktop metadata. The runs on and after 9ac1a8e used `--files-only`.

| Seed | Build | Seconds | Batches | Requests | Peak footprint | Peak descriptors |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| 22 | Initial driver on f5834bb, before catalog workload | 300 | 93 | 1,119 | 25,330,624 B | 9 |
| 2201 | Catalog pilot on a2a1d1d | 300 | 91 | 1,864 | 42,206,240 B | 18 |
| 221225 | 7c7dbca, stopped for the native fix | 3,815 | 1,166 | 23,718 | 61,539,600 B | 18 |
| 221225 | 9ac1a8e, memory limit | 9,326 | 2,879 | 58,579 | 73,139,544 B | 18 |
| 221225 | 05f75be, pilot | 300 | 93 | 1,937 | 73,024,688 B | 18 |
| 221225 | 05f75be, stopped for pin fix | 1,724 | 533 | 10,888 | 70,911,080 B | 18 |
| 221225 | ecd08d9, pilot | 300 | 93 | 1,937 | 72,680,528 B | 18 |
| 221225 | ecd08d9, outbox check | 1,402 | 433 | 8,856 | 74,925,184 B | 18 |
| 221225 | c5a63ff, idle recording refusal | 36 | 12 | 294 | 72,352,824 B | 18 |

Seed 2201 covered 728 cases across 172 requests. Both launches logged `system.files permission` without a Finder request. I [reported it on #20](https://github.com/wlkr-si/shatter/issues/20#issuecomment-8084835355). It did not recur during the three starts on 9ac1a8e.

Seed 221225 initially stopped when the driver expected the path of an edited original in public history. The resident correctly withheld it. In 7c7dbca the driver checks the public preview and compares the private original with its original checksum. I stopped that run to pick up the native fix. For incomplete runs the table covers the first through last logged samples. Each run starts from zero.

### What grew

On 9ac1a8e, the 64-batch minimum started at 32,949,280 bytes. Batch 2,880 tripped the sustained limit of 66,503,712 bytes. The 63 logged samples in that last group ranged from 66,569,536 to 73,041,240 bytes, all at 18 descriptors. The old driver stopped before printing the failing sample. Since 05f75be the driver prints that sample first and reports which limit failed.

I repeated each operation separately in a private resident. History, image information, status and file overlays stayed level across 1,200 rounds each. Opening a hidden pin on the example dashboard, setting zoom and closing it grew from 78,808,384 to 87,049,608 bytes in 1,200 rounds. Another 1,200 at fixed zoom ended at 95,929,760 bytes.

Even opening a pin in dry mode reproduced the growth without making a panel. On the warmed resident, `heap PID` counted 6,610 Metal compute program variants before and 7,810 after 1,200 dry opens. Forty offscreen films added another 40 variants. Both paths created a new Core Image context for each picture. The fixes in feb27d5 and ecd08d9 reuse one context with intermediate caching off. The half-size pin PNG matched byte for byte.

In a separate signed build with the pin fix, the count stayed at five from round 25 to 5,000. Footprint went from 24,216,584 to 24,232,968 bytes. In another 5,000 rounds I drew a selection panel offscreen on a file, moved the selection, closed it, prepared a hidden toast and closed it. I required a draw time and checked that neither appeared in front. Footprint went from 25,478,128 to 24,265,712 bytes.

On ecd08d9, a separate private resident completed 5,000 rounds of hidden pin open, zoom and close, a nine-frame offscreen overlay film and a 128 × 72 silent recording of generated frames. The diagnostic loop moved each recording to trash and emptied that private trash every 25 rounds. The process held 17 descriptors at every 500-round checkpoint. Footprint went from 34,997,304 bytes at round 25 to 35,177,528 at round 5,000 and 25,707,576 after settling. Metal variants stayed at five.

The macOS `leaks -quiet -noContent` report was not empty. It flagged 177,024 bytes at round 25, 648,544 at round 1,225 and 773,136 at round 5,000. The heap samples held 31 CGImages throughout. Flat physical memory alone cannot establish that there are no leaks.

### What interrupted later runs

The outbox check stopped at batch 434, immediately after the previous batch edited an image. The folder was empty after shutdown. Background indexing can prepare a file there after the request finishes. The original driver did not log the filename, so the producer is uncertain. I left a generated file in a new private outbox for four seconds after batch one. Batch two waited 918 ms and continued. Holding it for ten seconds in another run failed batch two at the five-second limit.

The new recording restart and discard requests both returned `not-running` while the recorder was idle at batch 13. The resident then answered three cleanup requests. In 9a13039 the driver recognizes the idle recorder reply on those two requests and continues checking the resident PID.

### Crash reports from other development instances

All times are Central. The three December 25 reports predate their respective builds picking up 9ac1a8e, which keeps errors alive across native autorelease pools.

- **22:03:53** — `objc_storeStrong` crashed in `shatter_call` from `joined` and `stitch`. The scrolling builder traced this to an error released too early when frame sizes differed. After 3ef2619 the driver got `refused` for that mismatch and kept using the same process.
- **23:34:20** — `objc_storeStrong` crashed in `ShatterRegisterMain` while the worker waited for an overlay selection. The failed picture callback returned an error past the end of its pool. The selection fix landed in 4ab5437. The driver now sends an incomplete group to the file overlay every 32 batches and requires `usage`. That exercises the refusal path without selecting any live pixels.
- **23:53:10** — The movie exporter on 51bf419 aborted on an unrecognized selector in `shatter_call` after `film_draw`. This is consistent with a released export error. The report does not identify the receiver. I [sent the stack to #28](https://github.com/wlkr-si/shatter/issues/28#issuecomment-8085988829). The exporter also moved error handling outside frame cleanup in 1561ad6. The movie builder subsequently verified cancellation and a full output volume.
