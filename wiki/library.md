# Captures, edits and saved files

These are the file checks from [#30](https://github.com/wlkr-si/shatter/issues/30). Use a disposable development home. Keep a copy of each result outside that home.

## Publishing a capture

Import builds a directory in `run` before giving it its capture ID. At publication the writer checks both captures and trash for the ID. A wall clock that goes backwards can make an earlier import sort ahead of the latest one. A forward jump can age items into retention. The collision checks prevent replacing an existing capture. Check `keep --dry-run` before applying a limit after a clock correction.

A watched import also records the source device and inode. Stop after that marker but before the rename by recreating the matching `run/import-ID` folder and `watch-seen` marker while the resident is down. The old startup discarded the folder and skipped the source forever. Startup now clears that marker only for an unfinished import absent from both captures and trash. Two starts yielded one tagged capture.

An unreadable or oversized marker for another file no longer prevents startup from recovering an interrupted import. A watched file that meets a busy library is retried. Holding the state lock through one import attempt and releasing it produced one capture of that file.

Compare `status --json` library counts with regular file lengths outside `run`. File capture, rendering, OCR and save formerly left 323,587 capture bytes reported against 450,057 on disk. Folder sharing, adding a watch, importing, removing the watch and importing an uploader missed another 1,062 bytes in a separate run. Those writers now update the affected entries. All nine checkpoints matched the file lengths. A full recount checks its generation before replacing the cache. External changes can wait for the next recount, normally every 15 minutes with watches or retention enabled, or a later wake or restart when idle.

## Publishing an edit

Previously a failed thumbnail replacement could remove the last render and displace a pending saved update. The writer now stages the document, history and picture or movie poster together. Under the state lock it compares both prior documents, links unchanged files, then exchanges directories. The original keeps its inode. Startup sweeps abandoned staging folders. The pending save can match the document on either side of an interrupted exchange. See [the file contract](../docs/architecture.md#files).

Directory exchange preserves the capture directory’s file mode. In a private fixture, an edit used to replace mode 750 with mode 700. It now keeps mode 750, and mode 500 still refuses the edit.

| Check in a private library | Result |
| --- | --- |
| Queue a saved edit, put a directory in place of the thumbnail, try another edit, restore the fixture and flush. Repeat with a read-only captures parent. | The second edit failed. The earlier revision flushed and the saved copy matched its render in both cases. |
| Race two step marks on the same ID with `if_revision:3`, tag it and undo. | One revision 4, one conflict. The tag survived undo. A generated movie also rendered, undid and redid at revisions 1, 2 and 3. |
| Make the record directory read-only and save outside it. | The PNG existed despite a bare error. The refusal now carries the path, ID and `changed:true` if tracking fails after the write. A duplicate destination still conflicts. |
| Render WebP, add a redaction, then save a separate edited movie as WebP. | A stale WebP used to remain and movie conversion lost the revision. All render and preview extensions are invalidated and the converted image retains the movie revision. |

The saved-copy worker checks the ticket and the destination fingerprint again before exchanging files. It records the next fingerprint first. An external output and the library are separate writes. A process stop can still leave a complete file without its tracking metadata. Read-only paths exercised failed publication. The disk was never filled and these checks make no power-loss guarantee.

## Which pixels leave

- Cover a whole example and give both `look` and `wait` the library original as a file. Wait used to read the uncovered source. Both now resolve visibility in the same dispatch and returned identical covered previews.
- Write the covered picture to a named board and send `{"ask":"edit","id":"ID","action":"undo"}`. The short and long forms of undo now both leave the covered clipboard intact. The before and after PNGs matched.
- Remove an unedited capture and pass its original in trash to `image info`. It used to report dimensions. It now requires restoration, after which the example reads as 1200 × 800.

Logs, the last selection rectangle, change notifications and clipboard tracking are best effort. An edit and an external clipboard update cannot be committed together. Check the flattened result before sharing. [Backup and sharing](transfers.md) covers what survives a restore or a lost receipt.
