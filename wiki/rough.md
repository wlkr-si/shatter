# Rough use

Run from a development checkout on a Mac. The driver starts a separate signed launchd job with its own private home, lowers its priority and talks to its socket. It refuses the installed application. The seed picks the starting point in the resident’s catalog and varies pin zoom, mark positions and overlay coordinates. Use the same build and seed to repeat the request sequence. Scheduling and resource measurements will vary.

```sh
SHATTER_WINDOW=0 SHATTER_BUILD=dev tools/bundle
tools/mock-host
```

Leave the host running. In another shell, use its printed port and an existing short local directory with at least 60 GiB free.

```sh
BLOOD_THREADS=1 nice -n 15 tools/dev rough --files-only --scratch "$scratch" --mock-port "$port" --seed 2201 --seconds 300 --json >"$scratch/result.json" 2>"$scratch/batches.log"
```

With `--files-only` the driver skips four desktop metadata queries (`windows`, `window.inspect`, `pointer` and `displays`). The final counts distinguish those omissions. Neither mode captures the live screen. Use 10800 seconds for three hours. Without a port the driver skips real uploads. It prints the seed and temporary directory to standard error before startup and writes a measurement after each batch. A completed run removes its own directory after shutdown. A failed run keeps it for diagnosis. Stop the mock host when finished.

## What the numbers cover

- The clock starts after setup. A workflow tags an imported example and a watched copy. A silent recording of generated frames supplies a third original and a video frame. A credential-free binary upload requires an exact loopback receipt. A mismatched scroll pair must return `refused`.
- Each batch opens, adjusts and closes a hidden pin and an offscreen file overlay, reads history alongside image information, rejects a broken import and drives four pairs of requests. The catalog pass visits every distinct nonempty `ask` from `describe` in three rounds with ordinary, unusual and malformed fields. Unrecognized request names stop the run before dispatch. The number of complete passes is `cases / (3 × catalog)`, rounded down.
- The catalog uses dry requests. Reads can still perform work. The screen color request always has an incomplete point. No real desktop pixels, permission dialogs, front windows, sound, printing, real clipboard changes or public uploads are needed. Refusal counts include expected validation errors and unavailable operations such as reading a closed window.
- Every thirteenth batch starting with the first, a local client is killed partway through writing a request. Every 24 batches starting with the first, the driver changes a mark, undoes and redoes it, moves the watched copy to trash and restores it. It restarts the resident in batches 12 and 24, then keeps the same process for the remainder. Uploads repeat every 120 batches when enabled.
- After each batch the resident must answer with its expected PID, home and idle state. History must match the three records on disk with readable thumbnails and unchanged BLAKE3 checksums. The driver checks staging folders, temporary names, credential journals, receipt counts and Keychain references. It does not enumerate the user’s Keychain or inspect other apps’ windows.
- Memory is the resident’s physical footprint from `bench`. Files are numeric descriptors counted by `lsof`. Growth over the first sample by more than 96 MiB or 12 descriptors stops the run. After warmup, each 64-batch minimum must stay within 32 MiB and three descriptors of the minimum in batches 65–128. Review the logged values for smaller trends too.

## Night of December 25, 2026

The 22:03:53 Central crash report showed a bad access in `objc_storeStrong` during `shatter_call` from `joined` and `stitch`. The scrolling builder traced it to an error object released too early on mismatched frame sizes before 3ef2619. Seed 2201 repeated the mismatch against the signed resident, got `refused` and continued using the same process.

Both launches with seed 2201 logged `system.files permission` immediately after startup without a Finder request. [Reported on #20](https://github.com/wlkr-si/shatter/issues/20#issuecomment-8084835355).

| Seed | Build | Seconds | Batches | Requests | Peak footprint | Peak descriptors |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| 22 | Initial driver on f5834bb, before catalog workload | 300 | 93 | 1,119 | 25,330,624 B | 9 |
