# Backup, restore and sharing

The [engine review](https://github.com/wlkr-si/shatter/issues/30) used the bundled examples, disposable libraries, a local folder and the loopback mock host.

## Moving a backup

1. Import a picture, add a second picture as a mark and remove the mark. Make a backup with captures and originals. Take the source home offline, restore elsewhere and undo. The restored undo used to point at the source home. Backup and restore now translate asset paths inside the encoded history documents as well as the current edit. Old and new archives both exported the same PNG after undo and allowed redo.
2. Delay the window helper’s editor reply by 1.6 seconds during restore. An unrelated tag used to time out with `busy` after 1.048 seconds. Probing the editor before the state lock let the tag finish in 0.03 seconds. The editor answer is a snapshot. Workflow use is checked under the lock.
3. Read a capture’s metadata repeatedly while replacing it four times. The old pair of moves yielded 26, 10, 46 and 33 missing reads. Staging the replacement in trash and exchanging the two entries yielded zero in each run. A read-only parent preserved the tagged entry and its inode. A successful retry left that same entry recoverable in the returned trash folder.

The snapshot links files while state is locked. Packing, digest checks and unpacking use staging. A failed move triggers rollback and an incomplete rollback reports `changed:true` and a trash path. The exchange is atomic **per entry**. A process stop can leave a mixture of restored and previous entries. Check the manifest and the returned replacement list before restoring. See [file handling](library.md) and [the earlier archive checks](threats.md).

## When delivery is uncertain

Make the private uploaders directory read-only and share to a writable folder. Previously Shatter could send a file without leaving any receipt. It now reserves an exclusive `unconfirmed` entry before delivery. The refusal returned exit 4 and the folder stayed empty. Restoring access produced a file and a confirmed receipt.

With `tools/mock-host`, a definite rejection removed the reservation. On the slow route, revoking directory writes after submission produced HTTP 200 and a receipt warning. The pending entry survived restart and the window excluded it from shared captures. A normal binary response returned HTTP 201 and a confirmed entry. A WebP folder share also matched its receipt.

The placeholder records uncertainty. Check the destination before retrying. If a host took the bytes before the process exited, the local library cannot prove delivery. Receipt finalization, deletion-link storage and external delivery are separate operations. No public uploads were used.
