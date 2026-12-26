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

## Full disk and interrupted writes, 26 December 2026

For [#61](https://github.com/wlkr-si/shatter/issues/61) I used signed development builds, private launchd jobs, the dashboard example, generated recordings and one loopback receiver. The measurement logs and example pictures are in the Mac scratch folder `2026-12-25-shatter/work/61`.

### Disk space

I mounted a 192 MiB APFS image with `hdiutil attach -nobrowse -noautoopen -mountpoint "$Q/disk" "$Q/apfs.dmg"`. A padding file reached the actual write error with about 4.5 MB still reported free. I ran `capture`, `edit.set`, `settings.set`, folder `share`, `backup.make`, `backup.restore`, `export` and generated `record.start` at that point, then after freeing a reserved 56 or 108 KiB per attempt (4 KiB for settings). In 24 attempts, 21 writes failed and three restores declined to start. No earlier published file changed and neither transfer folder retained a file. The 3 GiB restore reserve exceeds the image size limit, so this exercise only reached the preflight check for restore.

After freeing space, all seven writes succeeded and restore still refused. I filled the volume again and compared 27 file digests while full and after release. All matched. A failed recording left an empty stub and a later one left a playable 28,186-byte take. `video.info` could read the take. The example exports are `baseline.png`, `edited.png` and `recovered.png`.

A separate receiver on 127.0.0.1 got 78,105 PNG bytes, filled the image and then answered HTTP 201. Shatter reported “Shatter could not save the upload receipt.” The pending receipt remained unconfirmed. No second upload ran.

On the backup fix, both original and flattened archives passed `backup.check` from a home with room to unpack, on each side of the volume boundary. All four were mode 0600. Dry runs created nothing. Duplicate writes returned `conflict` without changing the digest. Filling the home volume made both destinations fail with no archive or inbox file. See [the limit on cross-volume cleanup](gaps.md).

### Recovery

Startup after the home lock and restore recovery removed three old empty recording files and two redundant atomic writes. Four missing, damaged, mismatched or unconfirmed receipts caused recovery into trash instead. Seventeen protected fixtures stayed, including a live MCP process’s transfers and atomic write, a recent empty file, a nonempty movie, a symlink, hard links, near matches and a trash name collision. `record status` still listed the nonempty take. The log recorded only `cleanup removed=5 recovered=4`. With invalid settings, the next start rescued the temporary settings and cleared the finished command’s transfers.

On `82978ac`, `trash` reported seven recovered files alongside one capture. Restoring the capture returned the original bytes. Applying a one-day capture limit left the recoveries alone. The source files were five days old, but newly moved to trash. Preview and confirmation of `trash empty --older 1` counted zero. With `--older 0` the preview counted seven and confirmation removed exactly seven. A link, a hard link, a near match and the restored capture remained.

### Socket and MCP

| Signed development run | Observed result |
| --- | --- |
| Eleven incomplete `bench` lines, then `status` | 2,960.49 ms on `89688d9`, 3.82 ms on `7f8cd5e` |
| 2,200 split requests in groups of eleven with 200 status checks | Same PID, median 6.25 ms and maximum 15.91 ms for status |
| JSON nested 1, 24, 128 and 150 levels | First two accepted, last two returned `usage` |
| Socket line including newline at 8 MiB and one byte over | Accepted then `usage`. Status halfway through each took 1.39 and 1.30 ms. An idle partial line closed after 3.0 seconds. |
| Eight paused `describe` readers | All eight resumed with 319 commands each. A second set timed out, active requests returned to zero and status took at most 7.59 ms. |
| Unread MCP output | Independent MCP status took 9.95 ms. The paused stream delivered its 63,356-byte reply and queued status in 0.33 ms after reading resumed. |
| MCP line one byte over 8 MiB, then ping | Before `6000261`, exit 2 after 12.33 seconds with no replies. After, one `-32600` and a successful ping in 86 ms. |
| Invalid UTF-8 or 130 levels of nesting, then ping | Each returned `-32700`, then a successful ping. 2,000 pings took 41 ms. |
| Eight simultaneous file waits | Status previously returned `-32000`. It now reported all eight in 3.97 ms. Reusing active IDs for ping and a tool returned `-32600`. A ninth ordinary call returned `-32000`. |
| Cancel all eight, reuse an ID, then close input during another wait | Zero active requests in 279 ms, successful reuse, exit 0 and no late reply. The last wait cleared in 289 ms. |

### Killing and restarting the resident

I reused one signed development path. All pictures came from the dashboard example. Before each kill the driver checked the private home, development flag, resident PID and executable path. It sent one request and waited a seeded fraction of the time for that operation, then sent SIGKILL to that PID. After launchd restarted the job, it compared the original bytes, thumbnail and published PNG endings, edit and revision pair, settings, capture metadata, receipt destinations, tar manifests, restore journal and staging folders. Each committed edit or settings change had to match the old or new state. Acknowledged changes had to match the new state.

Of 42 pilot restarts, five interrupted `backup.make` and four left hidden temporary archives beside the target. The private inbox change in `49d39eb` keeps the same-volume pack with its snapshot.

The 127th interruption, during folder share, left one unpublished 78,921-byte PNG in `run/outbox`. I kept that file as `orphan-stage.png`. On `70dfed1` a copy with the original name aged past an hour went to trash with the same SHA-256. Ten young, linked, wrong-folder or near-match files stayed. This rule recognizes exactly `.shatter-` followed by an uppercase version 4 UUID in that private folder. With no writer PID or target in the name, Shatter waits at least an hour and preserves the bytes for the person emptying trash.

After the backup fix I interrupted 110 more requests across 14 captures, 14 exports, 14 backups, 14 restores, 14 folder shares, 13 imports, 13 settings changes, 13 edits and one generated recording. The 108 complete driver rows had a median restart of 139 ms and a maximum of 1.218 s. Twenty-eight returned success before the kill. All 14 subsequent same-volume backups avoided the hidden archive. The driver stopped twice for extra files during share. One was the PNG above. The other was a zero-byte temporary receipt in the private outbox, before the pending receipt was published. That file remained after restart. Both residents restarted. The last check found seven intact capture records and five confirmed shares with complete destinations. The interrupted recording left a playable 17,516-byte MP4.

The two series total 152 interruptions. The later series allowed 21 seconds between restarts on a Mac in use. This is a sample of the writes, well short of thousands of restarts. I found no loss of an acknowledged write or partial published file in this sample.

### Mixed file runs

The first run used `89688d9` and requested 7,200 seconds. It completed 669 batches, 13,738 requests and 3,101 expected refusals in 38 minutes. Batch 670 ended on a measurement timeout. The resident logged a successful `bench` reply and later shut down normally. The external `lsof` check that followed `bench` exceeded the driver’s three-second command deadline. The resident did not time out. Post-warmup 64-batch descriptor minima were all 19, with a peak of 22. Physical footprint peaked at 66,323,680 bytes.

`caa6dd0` replaced that subprocess on every batch with an in-process descriptor count. Three extra clients changed `bench.open_files` from 20 to 23 and closing them brought it back to 20. A separate idle `lsof` counted 19 after the request closed. The follow-up likewise measured 36 during a request and 35 between requests.

All mixed runs used `tools/dev rough --files-only --scratch "$Q" --seed 6101 --pause-ms 3000 --seconds N --json`. The follow-up requested 2,700 seconds. After 18 minutes 36 seconds it had completed 308 batches, 6,568 requests and 1,388 expected refusals. Its peak footprint was 57,492,680 bytes and its three post-warmup 64-batch descriptor minima were 33. The driver then reported that `text.view` had lost its resident. That PID answered four more commands including `down`. The same 128-pixel file read twice on a fresh resident in 5.627 s and 77 ms.

With the driver change from `a6c4878` reporting the actual reply, a replay of the same seed completed 24 batches and 625 requests before `text.view` returned `TextRecognition.CRImageReaderError` 1 in batch 25. The macOS log for each affected PID showed TextRecognition E5RT code 13 within 10 ms of failure. These are separate error domains. The original failure did not record its NSError code.

On `90aecae`, a separate replay got to 24 batches and 598 requests. In batch 25 the driver stopped listening to `text.view` after ten seconds. It then tried to shut down the resident with the read still active. The job stayed up and the shutdown error hid the original failure. The resident recorded `text.view timeout` at 40.01 seconds. I stopped that private job once the read finished. As of `6427038` the sweep allows the normal CLI’s 60 seconds for `text.view`, `text.read` and `look`. Vision still has a 40-second limit. The driver prints the original failure and allows active work up to 45 seconds to finish before shutdown.

The final 425-second run on `6427038` completed all 130 batches, 2,704 requests, 541 expected refusals, 1,040 catalog cases and ten killed clients. It kept the same PID after the two planned restarts. All three originals matched at every check. Peak and final footprints were 76,711,208 and 53,380,368 bytes. The minimum across batches 65–128 was 40.6 MiB and 33 descriptors. The peak was 36 descriptors. Three transfer waits cleared in at most 11.630 seconds. The driver stopped its private job and removed the temporary home.

I used `top -l 1 -pid PID -stats pid,command,mem,threads,ports`, `vmmap -summary PID`, `heap -sortBySize PID` and `leaks -quiet PID` against the private residents listed below after their two planned restarts. These are separate samples. The signed app restricts `leaks` to read-only memory. Its reported bytes are diagnostic estimates and cannot establish a leak count.

| Run | Batch | Files | Threads | Mach ports | vmmap footprint | Heap nodes | Bytes flagged by leaks |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| First | 74 | 22 | 33 | 367 | 48.4M | 102,031 | 791,504 |
| First | 297 | 22 | 33 | 389 | 49.7M | 105,560 | 951,920 |
| First | 487 | 22 | 33 | 393 | 55.5M | 105,334 | 930,624 |
| First | 661 | 22 | 32 | 400 | 52.5M | 105,670 | 916,224 |
| Follow-up | 53 | 36 | 40 | 364 | 42.8M | 99,809 | 749,520 |
| Follow-up | 192 | 36 | 34 | 378 | 46.8M | 105,732 | 959,024 |
| Final | 34 | 33 | 34 | 349 | 46.3M | 96,333 | 532,224 |
| Final | 74 | 33 | 34 | 354 | 44.6M | 100,059 | 813,328 |
| Final | 117 | 36 | 43 | 392 | 40.7M | 103,284 | 952,544 |

The first run’s post-warmup 64-batch footprint minima were 47.6, 50.8, 46.1, 51.6, 47.3, 52.3, 54.6, 52.4 and 55.4 MiB. The follow-up had 45.0, 47.3 and 42.9 MiB. The longest waits for an active index transfer were 38.365 and 39.224 seconds. All of those files cleared. The numbers establish stable descriptor minima within each run. The port counts rose in all three sets of samples and the first run’s footprint trended up. These interrupted measurements leave long-term memory and port growth open.

### Reading a timed-out edit

The follow-up’s log contained four background index timeouts. One edited dashboard had a timeout record with no text. Restarting the older build left that record unchanged at idle. On `030a895` an existing timeout queues one new reading when ordinary work has drained and the Mac meets the existing idle conditions. `status.index_retries` covers queued and active retries. A second timeout marks the edit as tried. An edit or an explicit reading can still replace it.

An independent failure appeared when the resident ran at nice 18. Its child tried to raise priority to nice 15, got permission denied and exited before reading anything. In `90aecae` the child keeps the larger of 15 and the inherited nice value. A refused priority change no longer ends a read. I observed the child stay at nice 18. On the merged build the timeout record stayed untouched with one pending retry while another request waited. The reader started after 20 seconds, timed out at 60 seconds from the start of the check and returned the count to zero. Restart left it idle at zero with the same edit stamp. An explicit `text.view` then succeeded in 28.097 seconds. The ID matched both “Customers” and “Products” in `history.search`. After a solid cover and another `text.view`, that ID matched only “Products”.

In the same build a decoded picture that encounters a Vision engine error gets one more attempt within the original request deadline. The image reader error uses the CPU when available. The retry log contains only the numeric error code. A scratch stand-in for the request handler exercised 27 cases across interactive and background reads. A transient engine failure succeeded on attempt two. A repeated failure stayed `failed`. Typed timeouts returned `timeout` and resource shortages returned `busy`. Bad image, option, cancellation, expired deadline and unrelated error cases made no second attempt. These checks exercise the decisions separately from the real Vision runs above.

To isolate the automatic path, I replaced the scratch reading of the covered edit with an empty timeout marker carrying its current stamp. The first check ended after 175 seconds with one retry still waiting. On the next restart, `status` answered in 4 ms during the wait. The count was one while waiting and while reading at 297.2 seconds, then zero at idle at 314.06 seconds. The recovered page had 27 lines and 212 characters, the same edit stamp and no error or manual options. The original digest matched. The covered capture appeared in the “Products” results and stayed out of the “Customers” results. A second, uncovered dashboard still matched both terms.

## Startup with damaged files

For [#77](https://github.com/wlkr-si/shatter/issues/77) I started the signed development resident in a fresh private home per cell, once on `949b4da` and once with `ff61f89` on main. Each home had one changed entry. I checked `status --json`, `settings list --json` and the location of the original inode, then stopped that job. Before the change, 33 starts failed and seven more could not read settings. After the change, both commands answered on all 145 starts. The last row is a separate check of `up` before and after `4a11a4f` with another five homes per build.

Empty means zero bytes. Cut short means `{"key":`. Wrong type means `[]`, or `{}` where an array belongs. Folder means a real directory in the same place. No access means a file containing `{}` with mode 000. ID stands for a generated capture ID.

Read each cell from before to after. **Stopped** means no resident answered, **refused** means the command declined to start, and **failed** or **permission** is the error from reading settings. **Silent** means the original inode stayed without a warning. **Removed** means it disappeared. **Saved** means the same inode was found under the private recovery folder and `status` named the entry. **Paused** means the interrupted restore stayed in place and the resident offered a preview. **Normal** means an empty lock or real directory was already right. **Consumed** is the expected one-time use of the unlocked shortcut marker. A single result holds on both builds.

| Home entry | Empty | Cut short | Wrong type | Folder | No access |
| --- | --- | --- | --- | --- | --- |
| `settings.json` | failed → saved | failed → saved | failed → saved | failed → saved | permission → saved |
| `uploaders/demo.sxcu` | silent → saved | silent → saved | silent → saved | silent → saved | silent → saved |
| `workflows/demo.json` | silent → saved | silent → saved | silent → saved | silent → saved | silent → saved |
| `effects/demo.json` | silent → saved | silent → saved | silent → saved | silent → saved | silent → saved |
| `run/saved/ID` | silent → saved | silent → saved | silent → saved | silent → saved | silent → saved |
| `run/scroll.json` | removed → saved | removed → saved | removed → saved | removed → saved | removed → saved |
| `run/shatter.log` | silent → saved | silent → saved | silent → saved | silent → saved | silent → saved |
| `run/shatter.lock` | normal | silent → saved | silent → saved | stopped → saved | stopped → saved |
| `run/state.lock` | normal | silent → saved | silent → saved | failed → saved | permission → saved |
| `run/scroll.lock` | normal | silent → saved | silent → saved | silent → saved | silent → saved |
| `run/no-keys` | consumed | removed → saved | removed → saved | stopped → saved | stopped → saved |
| `run/clipboard.json` | removed → saved | removed → saved | removed → saved | removed → saved | removed → saved |
| `run/restore/restore.json` | stopped → paused | stopped → paused | stopped → paused | stopped → paused | stopped → paused |
| `run/saved` | stopped → saved | stopped → saved | stopped → saved | normal | stopped → saved |
| `run/inbox` | stopped → saved | stopped → saved | stopped → saved | normal | stopped → saved |
| `run/outbox` | stopped → saved | stopped → saved | stopped → saved | normal | stopped → saved |
| `uploaders` | stopped → saved | stopped → saved | stopped → saved | normal | stopped → saved |
| `workflows` | stopped → saved | stopped → saved | stopped → saved | normal | stopped → saved |
| `effects` | stopped → saved | stopped → saved | stopped → saved | normal | stopped → saved |
| `run/shatter.sock` | removed → saved | removed → saved | removed → saved | removed → saved | removed → saved |
| `run/overlay-last.json` | silent → saved | silent → saved | silent → saved | silent → saved | silent → saved |
| `run/overlay-colors.json` | silent → saved | silent → saved | silent → saved | silent → saved | silent → saved |
| `watch.json` | silent → saved | silent → saved | silent → saved | silent → saved | silent → saved |
| `uploaders/active.json` | silent → saved | silent → saved | silent → saved | silent → saved | silent → saved |
| `run/folder-progress.json` | silent → saved | silent → saved | silent → saved | silent → saved | silent → saved |
| `run/window.lock` | normal | silent → saved | silent → saved | silent → saved | silent → saved |
| `run/window-input.lock` | normal | silent → saved | silent → saved | silent → saved | silent → saved |
| `run/window-film.lock` | normal | silent → saved | silent → saved | silent → saved | silent → saved |
| `run/folder-import.lock` | normal | silent → saved | silent → saved | silent → saved | silent → saved |
| `run` | refused → saved | refused → saved | refused → saved | normal | refused → saved |

`up --dry-run` left each original `run` inode in place. A link replacing that folder was refused on both builds. An already locked, nonempty `run/shatter.lock` stopped a second resident before cleanup. The lock and a transfer file kept their contents. A valid workflow, preset and uploader survived restart. `--no-keys` applied to one start.

### Interrupted restore

I cut `run/restore/restore.json` after `{"token":` beside a staged original. `status` and the offscreen Library showed the recovery command. `backup recover --dry-run` listed both source and destination for each file. `backup restore`, `restore`, `trash empty` and `history remove` returned `refused` with the operation name. The journal and an abandoned transfer stayed in place. I imported `examples/dashboard.png` and exported the new ID at 1200 × 800. After restarting, `backup recover --keep-current` moved the interrupted folder intact. Repeating it returned `changed:false`. The new ID still opened and `trash empty --older 0 --yes` left the recovered journal intact.

A second preview returned 512 entries and `next_offset:512`. With `--offset 512` it listed the last three, including a link that stayed a link. A queued saved edit retained its inode across shutdown and restart while recovery was pending.

### Full and separate volumes

I attached 96 MiB HFS+ and 168 MiB APFS images with `hdiutil attach -nobrowse -noautoopen -owners on` one at a time. On each I started a new home, imported `examples/code.png`, stopped the job and filled the volume with 4 KiB writes until the OS refused another block. Before the fix the next launch failed. With a 128 KiB reserve from the earlier healthy start, launch succeeded. I filled the released space again before checking the library. On HFS+ `df -k` showed zero available through `status`, `history list`, `history show latest`, `history remove latest` and `trash`. The picture was 1200 pixels wide and the same ID appeared in Trash. APFS also passed, though it still reported free blocks when writes failed. Both images were detached. A review on APFS filled until even an empty file was refused. There 128 KiB let the job file and a folder through but refused the rename that publishes the socket, on 3 of 3 starts. The same rename passed with 192 KiB and up, and the reserve is now 1 MiB. Four full-volume starts then passed: plain, with damaged settings, and twice with an interrupted restore. A first launch onto an already full disk or a second start after the reserve is spent can still lack space for the socket.

With the development home on the Mac and output on the HFS+ image, `video sheet sample.mp4 --columns 2 --rows 2 --width 128 --keep-separate --out proof.jpg` saved a 256 × 192 sheet and four 128 × 72 pictures. The dry run wrote nothing and repeating the export returned `conflict`. For a separate backup check I put a link beside a real capture. Both `backup make FILE --captures --originals` and its `--flattened` counterpart reported the linked ID in `skipped_ids` in preview and on disk. `backup check FILE` read four files from each archive.

These checks used generated media, imported files and offscreen pictures. A live capture during recovery is still an installed-app check.

## A paced working day

For [#85](https://github.com/wlkr-si/shatter/issues/85), I ran one signed development resident on `211d962` at nice 15. The five startup cycles qualified the requests and kept a dashboard capture for later shares. The timed workload then issued one socket request at a time at least 500 ms apart, or at least one second apart above a one-minute system load of 40. There were no planned restarts. The driver captured from a file, edited and undid changes, drew offscreen previews and overlays, opened hidden pins, copied to one named pasteboard, read pictures, searched, exported, recorded generated frames, joined file scroll samples, ran workflows and folder watches, uploaded to `tools/mock-host`, opened and closed the offscreen Library helper and checked backups. The loopback host checked the PNG signature and returned HTTP 201. The driver emptied only its own fixture trash between cycles.

The driver and sample logs are in the issue's scratch folder. Set `proof` to that folder and run from a checkout of `211d962` with the same Blood version and the existing local dependencies.

```sh
env BLOOD_THREADS=1 CARGO_BUILD_JOBS=4 SHATTER_BUILD=dev nice -n 15 tools/bundle
nice -n 15 python3 "$proof/day.py" 4500 "$proof/replay-211d962"
python3 "$proof/report.py" "$proof/replay-211d962"
```

About every two minutes, at a cycle boundary, `bench` recorded resident footprint and open descriptors. `top` supplied threads and Mach ports, `ps` supplied direct children and `heap --noContent -s` supplied allocation counts and classes. The home sizes count logical bytes. The driver also recorded staging files and the current and rotated request logs. Start, middle, end and settled snapshots include `vmmap -summary` and read-only `leaks --noContent` memory graphs. `heap --diffFrom` on those graphs reports new addresses. The slopes below fit a line through the in-run samples against requests completed. The final quiet sample is excluded from each fit.

| Measure | Start | Middle | End | Per 1,000 requests |
| --- | ---: | ---: | ---: | ---: |
| footprint_bytes | 41,927,904 | 59,311,352 | 69,272,824 | +3,120,887.05 |
| heap_nodes | 102,221 | 104,832 | 105,633 | +280.41 |
| open_files | 32 | 32 | 32 | -0.03 |
| mach_ports | 335 | 375 | 390 | +2.97 |
| threads | 35 | 37 | 35 | -0.38 |
| children | 1 | 1 | 1 | -0.01 |
| temporary_files | 0 | 0 | 0 | +0.00 |
| temporary_bytes | 0 | 0 | 0 | +0.00 |
| log_bytes | 5,559 | 195,438 | 339,814 | +44,262.12 |
| home_bytes | 1,178,512 | 1,387,524 | 1,542,344 | +47,578.82 |
| home_files | 22 | 97 | 153 | +17.24 |
| captures_bytes | 103,780 | 109,108 | 109,108 | +106.77 |
| trash_bytes | 0 | 0 | 0 | +0.00 |
| watch-seen_bytes | 25 | 950 | 1,650 | +215.42 |
| watch-seen_files | 1 | 38 | 66 | +8.62 |
| uploaders_bytes | 668 | 13,544 | 23,288 | +2,994.21 |
| uploaders_files | 2 | 39 | 67 | +8.60 |

The run completed 7,551 requests in 4,507.9 seconds with 327 file captures, 327 named copies, 66 generated recordings, 66 joins, 65 validated uploads and 65 offscreen Library opens. The sample count was 39 before shutdown. The first, middle and final samples followed 0, 4,289 and 7,551 timed requests. Load crossed 40 four times at the checkpoints and peaked at 100.2. The longest gap between requests was 7.3 seconds during measurement.

After settling for about 31 seconds, the resident had 67,536,120 footprint bytes, 105,285 heap nodes, 32 descriptors, 375 ports, 30 threads, one background reader and no transfer files. Descriptors ranged from 29 without a reader to 32 with one. Threads returned to 30. Ports fluctuated, and the 40 additional ports at the settled sample remain unexplained. The signed resident did not grant `lsmp` a task port. The home grew by about 364 KB. Most went to the request log, which rotates at 1 MiB. The remaining recurring growth was in confirmed upload receipts and the small markers used to avoid importing the same watched input twice.

The extra occupied VM was almost entirely in Vision's owned-unmapped region. It held four regions and 224 KiB at start, 252 regions and 13.8 MiB after 62 accurate reads, and 440 regions and 24.1 MiB after 109. The arithmetic is 224 KiB per accurate read. That explains 25.0 MB of the 25.6 MB footprint increase that remained after settling. The observed rate projects to 43.75 MiB for 200 accurate reads. The steady fast reads and the renderer's unchanged seven Metal compute program variants did not show that pattern. `leaks` flagged 562,544 bytes at start, 1,027,216 at the middle and 1,126,720 at end and after settling. `heap --diffFrom` flags new addresses, including allocator reuse, so those tools cannot account for the larger VM charge by themselves.

The initial pilot reused a watch filename from startup and stopped when it matched an earlier import. The driver switched to unique filenames before this complete run. Separate development jobs were shut down after each attempt. Live screen capture, installed hotkeys, the visible window and the general pasteboard still need installed-app checks.

### Foreground Vision follow-up

The Vision regions go away when the resident exits. A fresh signed build after #88 showed zero before its first foreground read. In the paired run on that build, 12 accurate dashboard reads 18 seconds apart left 2,464 KiB in 44 regions. In two runs with the candidate helper, the resident reported zero in that region at reads 1, 6 and 12. The default dashboard replies matched the resident build byte for byte, including the text and boxes.

| Build | Start | Read 6 | Read 12 | Growth per 1,000 reads | Median of 12 reads |
| --- | ---: | ---: | ---: | ---: | ---: |
| Resident on `0c30669` | 0 KiB | 1,120 KiB | 2,464 KiB | 224,000 KiB after the first read | 359.3 ms |
| Worker candidate | 0 KiB | 0 KiB | 0 KiB | 0 KiB | 401.3 ms |
| Worker confirmation | 0 KiB | 0 KiB | 0 KiB | 0 KiB | 363.4 ms |

The helper and paired proof are saved with the issue's scratch files. To repeat the paired run from either signed build, use `nice -n 15 python3 "$proof/ocr-proof.py" "$proof/new-run" --rounds 12`. The confirmation measured 430.1 ms for its first read and a warm median of 362.2 ms. Its explicit English read at 125%, fast read, look and shaped copy matched the corresponding resident replies.

That first version of the helper stayed out of main. A second version, measured below, was merged at `68311ec` the same afternoon. The first comparison was 11.7% slower at the median, over the 10% limit. The first explicit English read at 125% returned `TextRecognition.CRImageReaderError` 1 after the worker logged `Vision retry 1` from the existing CPU fallback branch. The confirmation read succeeded and matched the resident, so the failure's cause remains unknown. Astra also found that shutdown waited without a deadline after killing the helper while still holding a Vision slot. The confirmation stopped before the idle and interruption checks. The standalone reused-handler control was stopped after its first read took more than a minute. The earlier handler-reuse measurements still apply.

The retained resident charge projects to 43.75 MiB for 200 accurate reads in a day, or about 300 MiB over seven days without a restart. It accounted for 25.0 MB of the 25.6 MB additional settled footprint in the 7,551-request run. The 40 additional Mach ports at the settled sample remain unexplained.

### Foreground helper branch

The `w3-85-helper` branch retains the original recognition and CPU retry in a guarded worker. The resident keeps edit-revision checks and client deadlines. Startup waits share the reading deadline. Ending a request hands process cleanup to a background queue. The termination handler returns process capacity after exit. At most four children can be starting, reading, idle or retiring at once. If that capacity is full, a new child request returns `busy`. The resident keeps at most one idle worker. A worker retires after 25 reads, and its input wait ends after 60 seconds idle.

A signed development comparison on the `8128580` base alternated the plain and helper builds against the same example dashboard, with English US and 125% scale. It ran 64 pairs on persistent residents and ten pairs after restarting both. All 74 pairs returned identical structured replies. Neither build returned `CRImageReaderError` or another error in this sample. That leaves the earlier intermittent error unexplained.

| Read | Plain resident median | Helper median |
| --- | ---: | ---: |
| Warm | 266.8 ms over 63 reads | 271.9 ms over 61 reads |
| First after a fresh start | 273.0 ms over 10 reads | 321.0 ms over 10 reads |

The helper opened a new PID on read 26 and the old PID disappeared. After 59.9 seconds idle the helper was gone. Over two ten-second idle samples the plain resident had 76 and 79 interrupt wakes, and the helper build had 77 and 78. Both had zero package wakes. Canceling a stopped read and immediately reading a different file returned only the second file's words. Two simultaneous reads returned their own pictures and a third returned `busy`. A killed worker returned `failed` and the next read succeeded. Quit and restart returned `busy` while recognition was active, and both removed a parked child when they proceeded. A solid cover applied during recognition caused `conflict`. No stale text was saved or exported, and the new reading was blank.

In a separate instrumented development build, signal delivery first failed and four stopped children stayed alive while their 500 ms reads returned `timeout` in 506–516 ms. New reads continued until the four-process cap. I killed the four children, verified that their PIDs disappeared and delayed notification of their exits for two seconds. New work was refused as `busy` during the delay and succeeded after notification. The same build forced an image-reader error inside the worker. The retry assigned a CPU device and recognized 28 lines. The fault injection is scratch-only.

The serial driver and raw receipts are in the issue's scratch folder as `qualify-helper.py` and the `helper-v2-compare`, `helper-v2-lifecycle` and `helper-v2-fault` folders. The paired phase uses one driver, two private signed residents with indexing disabled and one outstanding reading at a time. The installed app and live capture were outside this comparison.

On the `d522b21` base, I repeated the 64 alternating pairs and ten fresh-start pairs, then ran 60 further pairs with about 18 seconds between reads on each resident. All 134 pairs matched and neither build reproduced `CRImageReaderError`. Warm medians on the persistent residents were 310.4 ms in-process and 305.7 ms with the helper. First-read medians were 334.2 and 379.1 ms. In the spaced series the warm medians were 325.3 and 300.9 ms. After the spaced series, the plain resident reported 9,600 KiB of untagged owned-unmapped VM across 120 regions and the helper resident reported zero. These are resident measurements. The worker was still alive at the last sample.
