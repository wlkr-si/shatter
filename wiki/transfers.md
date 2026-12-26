# Backup, restore and sharing

The [engine review](https://github.com/wlkr-si/shatter/issues/30) used the bundled examples, disposable libraries, a local folder and the loopback mock host.

## Moving a backup

1. Import a picture, add a second picture as a mark and remove the mark. Make a backup with captures and originals. Take the source home offline, restore elsewhere and undo. The restored undo used to point at the source home. Backup and restore now translate asset paths inside the encoded history documents as well as the current edit. Old and new archives both exported the same PNG after undo and allowed redo.
2. Delay the window helper’s editor reply by 1.6 seconds during restore. An unrelated tag used to time out with `busy` after 1.048 seconds. Probing the editor before the state lock let the tag finish in 0.03 seconds. The editor answer is a snapshot. Workflow use is checked under the lock.
3. Read a capture’s metadata repeatedly while replacing it four times. The old pair of moves yielded 26, 10, 46 and 33 missing reads. Staging the replacement in trash and exchanging the two entries yielded zero in each run. A read-only parent preserved the tagged entry and its inode. A successful retry left that same entry recoverable in the returned trash folder.

The snapshot links files while state is locked. Packing, digest checks and unpacking use staging.

Restore writes its plan in `run/restore` before the first library change. The plan records file identities so recovery can tell whether a replacement exchanged even if the resident stopped between the move and the exchange. Restore commits when it renames the held entries into their final trash folder, or into a private commit directory when there were no replacements. Before that rename, a restart restores every previous entry and removes new entries. After it, a restart keeps every restored entry and leaves replaced files in trash. Recovery runs before the socket opens or the transfer sweep runs. It can itself be interrupted and resumed.

If the filesystem prevents rollback, the request reports the unfinished restore and library writes wait for recovery. Restore access and restart Shatter. A restart that cannot recover leaves the journal in place and opens the library. See [manual recovery](../docs/architecture.md#backups) before choosing to keep the current files. Concurrent readers may see intermediate entries while a restore is in progress. These checks cover process stops. See [file handling](library.md) and [the earlier archive checks](threats.md).

A signed development resident restored a 20-capture archive with ten replacements and ten additions. It was killed after journal publication, after staging each replacement, after applying each entry, after commit and after journal retirement. A second set also stopped during rollback and after committing into an empty library. Across 36 cases, restart recovered either the old files and their inodes or all 20 captures with the replaced files in trash.

## When delivery is uncertain

Make the private uploaders directory read-only and share to a writable folder. Previously Shatter could send a file without leaving any receipt. It now reserves an exclusive `unconfirmed` entry before delivery. The refusal returned exit 4 and the folder stayed empty. Restoring access produced a file and a confirmed receipt.

With `tools/mock-host`, a definite rejection removed the reservation. On the slow route, revoking directory writes after submission produced HTTP 200 and a receipt warning. The pending entry survived restart and the window excluded it from shared captures. A normal binary response returned HTTP 201 and a confirmed entry. A WebP folder share also matched its receipt.

On a timed-out binary upload, the loopback server received the request body before it delayed its reply. Shatter keeps the reservation and returns its ID and `unconfirmed:true`. A definite HTTP rejection still drops the reservation.

The placeholder records uncertainty. Check the destination before retrying. If a host took the bytes before the process exited, the local library cannot prove delivery. Receipt finalization, deletion-link storage and external delivery are separate operations. No public uploads were used.
