#include <fcntl.h>
#include <limits.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>

enum StageResult {
  Done, BadName, BadFolder, NoFolder, Missing, NotFile, NotOwned, Linked, Replaced,
  NotEmpty, Recent, NoTrash, MoveFailed, RemoveFailed
};

enum StageAction { Check, Remove, Recover };
enum StageFolder { Home, Uploaders, Run, Outbox, Trash };

static uint8_t Finish(int root, int dir, const char *name, uint64_t dev, uint64_t inode, uint8_t folder, enum StageAction action) {
  struct stat st;
  if (fstatat(dir, name, &st, AT_SYMLINK_NOFOLLOW)) return Missing;
  if (!S_ISREG(st.st_mode)) return NotFile;
  if (st.st_uid != geteuid()) return NotOwned;
  if (st.st_nlink != 1) return Linked;
  if ((uint32_t)st.st_dev != dev || st.st_ino != inode) return Replaced;
  if (folder == Run && st.st_size != 0) return NotEmpty;
  if (folder == Run || folder == Outbox) {
    if (st.st_mtimespec.tv_sec >= time(NULL) - 3600) return Recent;
  }
  if (action == Check) return Done;
  if (action == Remove) return unlinkat(dir, name, 0) ? RemoveFailed : Done;
  int trash = openat(root, "trash", O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
  if (trash < 0) return NoTrash;
  char rescued[NAME_MAX + 1];
  int len = snprintf(rescued, sizeof rescued, "recovered%s", name);
  bool moved = len > 0 && len <= NAME_MAX && !renameatx_np(dir, name, trash, rescued, RENAME_EXCL);
  close(trash);
  return moved ? Done : MoveFailed;
}

static uint8_t Stage(int32_t root, uint8_t folder, const uint8_t *bytes, size_t len, uint64_t dev, uint64_t inode, enum StageAction action) {
  const char *folders[] = {".", "uploaders", "run", "run/outbox", "trash"};
  if (folder >= sizeof folders / sizeof *folders) return BadFolder;
  if (!len || len > NAME_MAX || memchr(bytes, '/', len) || memchr(bytes, 0, len)) return BadName;
  char name[NAME_MAX + 1];
  memcpy(name, bytes, len);
  name[len] = 0;
  if (strstr(name, "..") || !strcmp(name, ".")) return BadName;
  int dir = openat(root, folders[folder], O_RDONLY | O_DIRECTORY | O_NOFOLLOW_ANY | O_CLOEXEC);
  if (dir < 0) return NoFolder;
  uint8_t result = Finish(root, dir, name, dev, inode, folder, action);
  close(dir);
  return result;
}

uint8_t shatter_finish_stage(int32_t root, uint8_t folder, const uint8_t *bytes, size_t len, uint64_t dev, uint64_t inode, bool recover) {
  if (folder > Outbox || (folder == Outbox && !recover)) return BadFolder;
  return Stage(root, folder, bytes, len, dev, inode, recover ? Recover : Remove);
}

uint8_t shatter_recovered_stage(int32_t root, const uint8_t *bytes, size_t len, uint64_t dev, uint64_t inode, bool remove) {
  if (len <= 10 || memcmp(bytes, "recovered.", 10)) return BadName;
  return Stage(root, Trash, bytes, len, dev, inode, remove ? Remove : Check);
}
