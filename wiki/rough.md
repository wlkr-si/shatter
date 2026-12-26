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

With `--files-only` the driver skips desktop and microphone discovery (`windows`, `window.inspect`, `pointer`, `displays` and `record.inputs`). The final counts distinguish those omissions. Neither mode captures the live screen. Use 10800 seconds for three hours. The pause between batches defaults to three seconds. Use `--pause-ms 250` for a short, busier run, or set the pause anywhere from 200 to 60000 ms. Without a port the driver skips real uploads. It prints the seed and temporary directory to standard error before startup and writes a measurement after each batch. A completed run removes its own directory after shutdown. A failed run keeps it for diagnosis. Stop the mock host when finished.

## What the numbers cover

- The clock starts after setup. A workflow tags an imported example and a watched copy. A silent recording of generated frames supplies a third original and a video frame. A credential-free binary upload requires an exact loopback receipt. A mismatched scroll pair must return `refused`.
- Each batch opens, adjusts and closes a hidden pin and an offscreen file overlay, reads history alongside image information, rejects a broken import and drives four pairs of requests. The catalog pass visits every distinct nonempty `ask` from `describe` in three rounds with ordinary, unusual and malformed fields. Unrecognized request names stop the run before dispatch. The number of complete passes is `cases / (3 × catalog)`, rounded down.
- The catalog uses dry requests. Reads can still perform work. The screen color request always has an incomplete point. No real desktop pixels, permission dialogs, front windows, sound, printing, real clipboard changes or public uploads are needed. Refusal counts include expected validation errors and unavailable operations such as reading a closed window.
- Every thirteenth batch starting with the first, a local client is killed partway through writing a request. Every 24 batches starting with the first, the driver changes a mark, undoes and redoes it, moves the watched copy to trash and restores it. It restarts the resident in batches 12 and 24, then keeps the same process for the remainder. Uploads repeat every 120 batches when enabled.
- After each batch the resident must answer with its expected PID, home and idle state. History must match the three records on disk with nonempty thumbnails and unchanged BLAKE3 checksums. The driver checks staging folders, temporary names, credential journals, receipt counts and Keychain references. When it finds an inbox or outbox file, it allows five seconds for background work and logs the filename and elapsed time. A single outgoing index transfer may wait up to 45 seconds while the reader is active. This covers its own timeout and cleanup. A file left after the deadline fails the run. It does not enumerate the user’s Keychain or inspect other apps’ windows.
- Memory is the resident’s physical footprint from `bench`. The resident reports numeric descriptors in `bench.open_files` using `proc_pidinfo` on itself. The count includes the socket handling the measurement. Runs before #61 used `lsof` after the socket closed. Growth over the first sample by more than 96 MiB or 12 descriptors stops the run. After warmup, each 64-batch minimum must stay within 32 MiB and three descriptors of the minimum in batches 65–128. Review the logged values for smaller trends too.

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
| 221225 | 9a13039, complete | 7,200 | 2,224 | 45,265 | 90,359,128 B | 18 |
| 221226 | b24ae99, complete | 5,400 | 1,668 | 33,962 | 84,460,888 B | 18 |
| 221227 | 888f3fd, complete | 2,100 | 651 | 13,288 | 74,187,880 B | 18 |

Seed 2201 covered 728 cases across 172 requests. Both launches logged `system.files permission` without a Finder request. I [reported it on #20](https://github.com/wlkr-si/shatter/issues/20#issuecomment-8084835355). It did not recur during the three starts on 9ac1a8e.

Seed 221225 initially stopped when the driver expected the path of an edited original in public history. The resident correctly withheld it. In 7c7dbca the driver checks the public preview and compares the private original with its original checksum. I stopped that run to pick up the native fix. For incomplete runs the table covers the first through last logged samples. Each run starts from zero.

### What grew

On 9ac1a8e, the 64-batch minimum started at 32,949,280 bytes. Batch 2,880 tripped the sustained limit of 66,503,712 bytes. The 63 logged samples in that last group ranged from 66,569,536 to 73,041,240 bytes, all at 18 descriptors. The old driver stopped before printing the failing sample. Since 05f75be the driver prints that sample first and reports which limit failed.

I repeated each operation separately in a private resident. History, image information, status and file overlays stayed level across 1,200 rounds each. Opening a hidden pin on the example dashboard, setting zoom and closing it grew from 78,808,384 to 87,049,608 bytes in 1,200 rounds. Another 1,200 at fixed zoom ended at 95,929,760 bytes.

Even opening a pin in dry mode reproduced the growth without making a panel. On the warmed resident, `heap PID` counted 6,610 Metal compute program variants before and 7,810 after 1,200 dry opens. Forty offscreen films added another 40 variants. Both paths created a new Core Image context for each picture. The fixes in feb27d5 and ecd08d9 reuse one context with intermediate caching off. The half-size pin PNG matched byte for byte.

In a separate signed build with the pin fix, the count stayed at five from round 25 to 5,000. Footprint went from 24,216,584 to 24,232,968 bytes. In another 5,000 rounds I drew a selection panel offscreen on a file, moved the selection, closed it, prepared a hidden toast and closed it. I required a draw time and checked that neither appeared in front. Footprint went from 25,478,128 to 24,265,712 bytes.

On ecd08d9, a separate private resident completed 5,000 rounds of hidden pin open, zoom and close, a nine-frame offscreen overlay film and a 128 × 72 silent recording of generated frames. The diagnostic loop moved each recording to trash and emptied that private trash every 25 rounds. The process held 17 descriptors at every 500-round checkpoint. Footprint went from 34,997,304 bytes at round 25 to 35,177,528 at round 5,000 and 25,707,576 after settling. Metal variants stayed at five.

The macOS `leaks -quiet -noContent` report was not empty. It flagged 177,024 bytes at round 25, 648,544 at round 1,225 and 773,136 at round 5,000. The heap samples held 31 CGImages throughout. Flat physical memory alone cannot establish that there are no leaks.

I repeated another 2,500 combined rounds without restarting. Metal variants stayed at five, descriptors at 17 and the two film strips matched byte for byte. After settling, the footprint was 33,047,608 bytes. The leak report flagged 808,560 bytes compared with 766,336 after the first 5,000 settled. The five-minute comparison below isolates the effect of the runtime cache.

### What interrupted later runs

The outbox check stopped at batch 434, immediately after the previous batch edited an image. The folder was empty after shutdown. Background indexing can prepare a file there after the request finishes. The original driver did not log the filename, so the producer is uncertain. I left a generated file in a new private outbox for four seconds after batch one. Batch two waited 918 ms and continued. Holding it for ten seconds in another run failed batch two at the five-second limit.

The new recording restart and discard requests both returned `not-running` while the recorder was idle at batch 13. The resident then answered three cleanup requests. In 9a13039 the driver recognizes the idle recorder reply on those two requests and continues checking the resident PID.

### Later runs

All three runs used independent homes. The two planned restarts finished by batch 24. Each resident then kept the same PID and had 18 descriptors at every checkpoint after batch 128. The columns compare the physical footprint in bytes at the minimum of batches 65–128 and the minimum of the last complete group of 64. The catalog excludes four desktop queries and, starting in b24ae99, microphone discovery. Only the last build lists the benchmark in the general catalog. The driver always used it for measurements.

| Build | Warm minimum | Last minimum | Catalog | Cases | Clients killed | Uploads |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 9a13039 | 49,661,008 | 82,756,904 | 192 | 17,792 | 172 | 19 |
| b24ae99 | 50,070,632 | 77,563,224 | 196 | 13,344 | 129 | 14 |
| 888f3fd | 50,775,144 | 65,127,528 | 197 | 5,208 | 51 | 6 |

The memory floor continued to rise in the mixed workload. On 9a13039 the count of Metal program variants stayed at 13 at batches 859, 1,425 and 1,818. In batch 146 the driver saw an actual indexing PNG in the outbox, waited 4,568 ms for it to disappear and continued. No run reached three hours. The shorter runs cannot be combined to meet that goal.

### What the memory tools showed

On 9a13039, the first and last full comparison windows had their minima at requests 1,370 and 43,133. That is 33,095,896 extra bytes over 41,763 requests, or **792,469 bytes per 1,000 requests**. Counting from the middle window instead gives 552,387 per 1,000. At the first rate 200 mixed requests would add 158,494 bytes. A capture can start background recognition, so that rate cannot predict a day of captures.

I took two samples of the same resident about seven minutes apart with `footprint -f bytes --swapped`, `vmmap -summary` and `leaks --noContent --outputGraph`. The region rows give dirty bytes including any swapped portion from `footprint`, except for the final row, which gives dirty bytes for the QuartzCore allocation zone in `vmmap`.

| Region | First | Second |
| --- | ---: | ---: |
| Physical footprint | 82,036,056 | 80,479,576 |
| Malloc Small | 28,147,712 | 25,214,976 |
| Owned, unmapped | 17,661,952 | 18,808,832 |
| IOSurface | 12,337,152 | 12,337,152 |
| Stack | 2,359,296 | 2,228,224 |
| CoreGraphics | 32,768 | 32,768 |
| QuartzCore | 475,136 | 475,136 |

Neither sample listed a separate Core Animation or CG image region. `heap --noContent -z -s --diffFrom=a.memgraph b.memgraph` found 1,946 new default-zone allocations totaling 692,896 bytes, four QuartzCore allocations totaling 128 bytes and 98,369,536 bytes across 18 purgeable allocations. The comparison counts new addresses. It does not subtract allocations that went away. Only 448 KiB in the purgeable zone was dirty at the second sample. The total heap allocation count fell from 112,058 to 111,518.

I repeated seed 221225 with a 550 ms batch pause and an in-process diagnostic on 6b9a8e5. At batch 1,600 the unmapped charge had risen from 917,504 to 14,909,440 bytes. `malloc_zone_pressure_relief(NULL, 0)` reported zero bytes released. All 260 unmapped regions and their 14,909,440 bytes remained. Between batches at batch 2,032, the same call again returned zero. Footprint held at 84,592,032 bytes before and after. This diagnostic ran for 1,860 seconds and 48,172 driver requests. Its extra instrumentation and shorter pauses were local only.

With `MallocStackLogging=1`, 390 pin, film and sample recording rounds in 300.41 seconds took `leaks -quiet -noContent -list -fullStacks` from 33 reports totaling 17,088 bytes to 941 totaling 463,984 bytes. The three largest groups by first Shatter frame were `cli.worker` (192,816), `engine.visible_record` (129,664) and `engine.records` (46,880). The stacks led to Blood buffer allocation. With the same logging and `BLOOD_RT_NOCACHE=1`, all 390 rounds took 296.93 seconds and the tool found zero leaks at both ends. That points to Blood’s per-thread free buffer cache. I left the normal cache enabled.

### Accurate reading after a pause

In a standalone program using Vision on the dashboard example, I separated five accurate reads by 18 seconds each. The first read left no charge in the unmapped row. Each later read added four regions totaling 229,376 bytes. Reusing a `VNRecognizeTextRequest` or a `VNSequenceRequestHandler` made no difference. Fast reading stayed at zero. In Shatter, the same increase occurred on spaced accurate foreground and background reads. Sixty consecutive accurate reads without the long pauses stayed level. Fast reads and barcode reads with the pauses also stayed level.

If every one of 200 reads incurred that charge, the increase would be 45,875,200 bytes. The amount depends on the picture, timing and recognition mode. A run specifying English instead of automatic language detection added 163,840 bytes per gap and found one fewer line. The app keeps automatic language detection.

### Background reader

The resident now hands each prepared image to a low-priority child through pipes and keeps publication under its own library lock. The child exits after 25 pictures or a minute of inactivity. That bounds the lifetime of Vision’s background allocations. An explicit accurate text request still uses Vision in the resident.

A first build read the dashboard 300 times as its edit changed. The footprint at reads 25 and 300 was 21,381,936 and 19,661,616 bytes. Killing the idle reader caused the next picture to get a permanent failure marker. With a retry for a lost reader, I killed it again and the next picture received an accurate reading from a new process in 3.037 seconds.

The new reader retired 59.504 seconds after the first poll that saw the completed page. Turning off indexing during a read stopped the child within 422 ms and left no page. Turning it on again read the backlog. Killing the private resident mid-read left no reader at the next check 55 ms later.

I covered the word “Customers” while the first reading was in flight. A search for it returned zero immediately. After indexing, the counts for “Customers” and the adjacent “Products” were 0 and 1, then 1 and 1 after undo and 0 and 1 after redo. The index file had mode 0600, the private outbox had mode 0700 and the outbox was empty after each read. The image path was absent from the reader’s command line.

The candidate with the retry completed 300 accurate background readings in 640.08 seconds. I imported the example dashboard, covered “Customers” and moved the cover slightly for each later reading. Each published page had a new edit stamp, retained “Products” and omitted the covered word. The run included five 18-second pauses. Twelve different readers handled 25 pages each. The resident measured 20,267,824 bytes at page 25 and 19,104,584 at page 300. Checkpoints from page 25 onward ranged from 18,563,912 to 20,415,304 bytes, with no charge in the owned unmapped row.

I also captured 320 × 180 regions from the dashboard file, changing the origin each time. After 10 warm-up captures, I made another 200 with a 0.9 second pause. The original resident went from 47,432,616 to 70,583,304 bytes. With the reader the resident went from 20,890,344 to 20,923,112 bytes, **32,768 bytes more**. At the first check after the burst 197 of 210 pages had finished. I waited for the backlog and checked all 210 accurate pages and their file modes. These measurements exclude the separate process while it is working.

I repeated the 200 captures seven seconds apart in separate libraries. The two runs overlapped. The reader build here predates the retry for a killed child. Each row starts after the same ten-picture warm-up.

| Resident | Bytes after 10 | Bytes after 210 | Change in bytes |
| --- | ---: | ---: | ---: |
| Before isolation | 50,136,048 | 91,620,456 | +41,484,408 |
| With reader | 17,580,776 | 16,843,496 | -737,280 |

All 210 pages in each library used accurate recognition. The earlier resident still had 21,741,568 bytes of owned unmapped memory after allocator pressure relief. I saw none in the resident with the reader. Near picture 170 its separate child used 51,970,912 bytes, including 4,390,912 owned unmapped. A busy reader still costs memory until it exits. The small negative change in the resident is normal variation.

### Mixed run with the reader

I used seed 221225 on the code in f1c40b6 for 1,200 seconds. It completed 372 batches, 7,613 requests, 2,976 cases over 197 catalog requests, 29 killed clients and 4 loopback uploads. The peak was 54,838,400 bytes. After the two planned restarts the resident kept one PID. After warm-up it used 18 to 21 descriptors as readers started and stopped. After the first 64 batches, the next four complete groups of 64 had minimum footprints of 42,943,592, 46,793,856, 43,828,352 and 44,205,208 bytes. Two samples about fifteen minutes apart showed no entry for the untagged owned unmapped regions that grew before the change. This run does not establish three hours of stability.

### Crash reports from other development instances

All times are Central. The three December 25 reports predate their respective builds picking up 9ac1a8e, which keeps errors alive across native autorelease pools.

- **22:03:53** — `objc_storeStrong` crashed in `shatter_call` from `joined` and `stitch`. The scrolling builder traced this to an error released too early when frame sizes differed. After 3ef2619 the driver got `refused` for that mismatch and kept using the same process.
- **23:34:20** — `objc_storeStrong` crashed in `ShatterRegisterMain` while the worker waited for an overlay selection. The failed picture callback returned an error past the end of its pool. The selection fix landed in 4ab5437. The driver now sends an incomplete group to the file overlay every 32 batches and requires `usage`. That exercises the refusal path without selecting any live pixels.
- **23:53:10** — The movie exporter on 51bf419 aborted on an unrecognized selector in `shatter_call` after `film_draw`. This is consistent with a released export error. The report does not identify the receiver. I [sent the stack to #28](https://github.com/wlkr-si/shatter/issues/28#issuecomment-8085988829). The exporter also moved error handling outside frame cleanup in 1561ad6. The movie builder subsequently verified cancellation and a full output volume.

### Clipboard overlap on December 26

Seed 5002 on `b70bad3` crashed a private resident in AppKit’s pasteboard type cache at batch 52. The two calls were a format list and a dry clear of the same named board. Serializing reads with the existing write paths fixed the crash. The next run with seed 5002, a 250 ms pause and a loopback host completed 13,796 requests in 676 batches, including 5,408 catalog cases, 52 killed clients and six uploads. It kept one PID after the two planned restarts, checked all three originals after each batch, peaked at 69,944,544 bytes and ended at 58,967,264 bytes and 23 descriptors.

The first version of the separate writer used a one-second fallback. An item provider on a named board held its answer until terminated. The first read timed out and a second returned busy. Ten file regions copied to a second named board matched the originals byte for byte. The first copy took 1.10 s, then 62–77 ms. A mismatched change number preserved the first copy, a confirmed clear emptied the last one and the resident had no children left. With a provider taking 1.65 s, a copy after the read timeout waited 908 ms and matched its original. A separate release of a named board during preview left the resident responsive. No late read published a file.

I alternated 24 calls per build to `clipboard write examples/code.png --pasteboard NAME` on signed development builds. The median was 63.82 ms at `704333f` and 62.95 ms with the write-only child available. During 200 further copies, a client repeated the Clipboard page’s change check every 750 ms and fetched the open format when allowed. All 200 copies succeeded. One of 31 checks returned busy. Blocking the development clipboard cache with a regular file kept the original and returned its ID and copy failure. The offscreen Copy button then copied the 251 × 121 picture after the directory was restored.

Apple’s [AppKit updates](https://developer.apple.com/documentation/updates/appkit) describe the alert for programmatic reads of the general pasteboard. [NSPasteboard access behavior](https://developer.apple.com/documentation/appkit/nspasteboard/accessbehavior-swift.enum/default) and the SDK’s `NSPasteboard.h` distinguish the general board from named boards. They do not promise that a child inherits the parent’s user-initiated paste. All payload reads stay in the resident. The child uses a change count, clear and immediate writes. No real clipboard or privacy setting was used here. Confirm the installed Clipboard page, explicit paste and a stalled owner on the general board during a supervised live check.

On an actual drop or Services press, the receiving process gets up to 40 ms for the resident slot on the main thread. They read the sender’s file URLs in that process. A Service sending only image data still needs the sender to supply it. A delayed sender or occupied slot can prevent the import. The library’s outgoing drag promise asks for a render and copies the result to the destination in the window helper. It does not use the resident clipboard file cache. Real dragging and Services still need a live check.

The shorter writer wait and remaining limitations are in [Request bounds](requests.md). In a scratch build I held the writer just after its first change count and wrote newer text from a second development resident. Resuming the child returned `conflict` and left that text alone. Holding another child past its deadline returned `timeout` without replacing it. Killing one after publication but before its reply returned `unconfirmed:true` and `copied:null`. The named board and cached file both matched the capture. A confirmed replacement removed the cached file. No children remained.

An offscreen retry closed its own failed preview on success. When a newer session opened during the pause, that preview stayed open. Losing the reply and blocking the file cache both kept the current preview open. A final confirmed retry closed it. A timed-out loopback upload retracted its unchanged prediction by type name and count. Recopying the identical URL in between preserved the newer pasteboard and returned `retracted:false`.

At `3cdb9c9` I repeated the stuck provider check. All ten regions matched again. The first copy took 251 ms and the rest took 63–101 ms. No child remained. During 200 copies at a median of 65.79 ms, a second client refreshed the page every 125 ms. All 123 refreshes and all copies succeeded. After a restart during a predicted upload, the resident retracted its unchanged prediction without fetching the payload.

### Across the second wave

A watch folder imported and tagged one picture while a waiting workflow, generated recording setup and a loopback network check shared the resident. Shutdown returned `busy` during setup. Pausing the private process for five seconds let the four-second workflow expire. The loopback check recorded 15 successful samples. A file overlay rejected a stale display generation and opened offscreen with the current one. Physical display removal and system sleep still need a live check.

I killed private residents during a generated recording, a timed file capture and a folder import. Startup listed the unfinished movie and kept the one completed timed capture. The interrupted import had two committed pictures and no staging directory after restart. Retrying imported ten and skipped two. Repeating it skipped all twelve.

Saving to a full 12 MiB HFS+ disk image returned `failed` with no partial picture. Retrying with space wrote 72,289 bytes. A missing save folder was created and a regular file in its place returned `conflict`. Malformed SXCU with prompts, effect package, cube, workflow, settings, backup, sprite map and sound inputs were refused. Words rebuilt the 16 lines in a damaged reading. With damaged corrections it refused to overwrite them. Restoring the corrections made the edited text available again.

On `3cdb9c9`, `tools/dev rough --files-only --mock-port 64177 --seed 5002 --pause-ms 200 --seconds 280 --scratch DIR --json` completed 11,824 requests in 579 batches, 4,632 catalog cases, 45 killed clients and five uploads. All three originals matched after every batch. The PID stayed the same after the two planned restarts. Descriptors peaked at 23 and the footprint peaked at 68,257,016 bytes. After warm-up, the eight complete groups of 64 batches had minimum footprints of 49.1, 52.3, 54.3, 56.2, 55.7, 56.8, 56.7 and 57.4 MB. Growth slowed and stayed within the driver’s limits. This short run cannot rule out a slow leak.
