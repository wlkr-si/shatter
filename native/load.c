#include "api.h"
#include <dlfcn.h>
#include <limits.h>
#include <pthread.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/un.h>

uint64_t shatter_peer_path(int32_t fd, uint8_t *out, size_t capacity) {
  struct sockaddr_un address = {0};
  socklen_t length = sizeof address;
  if (getpeername(fd, (struct sockaddr *)&address, &length) != 0 || address.sun_family != AF_UNIX) return 0;
  size_t count = strnlen(address.sun_path, sizeof address.sun_path);
  if (count > capacity) return 0;
  memcpy(out, address.sun_path, count);
  return count;
}

static const struct ShatterNative *apple;

static void Load(void) {
  const char *exe = ShatterExecutable();
  const char suffix[] = "/Contents/MacOS/Shatter";
  const char library[] = "/Contents/Frameworks/ShatterNative.dylib";
  size_t len = strlen(exe);
  if (len < sizeof suffix || strcmp(exe + len - (sizeof suffix - 1), suffix)) return;
  size_t base = len - (sizeof suffix - 1);
  char path[PATH_MAX], resolved[PATH_MAX];
  if (base + sizeof library > sizeof path) return;
  memcpy(path, exe, base);
  memcpy(path + base, library, sizeof library);
  if (!realpath(path, resolved) || strcmp(resolved, path)) return;
  void *handle = dlopen(path, RTLD_LOCAL | RTLD_NOW | RTLD_FIRST);
  if (handle) apple = dlsym(handle, "ShatterNative_v1");
}

bool shatter_load(void) {
  static pthread_once_t once = PTHREAD_ONCE_INIT;
  pthread_once(&once, Load);
  return apple != NULL;
}

uint64_t shatter_call(const uint8_t *op, size_t n, const uint8_t *json, size_t size) {
  return shatter_load() ? apple->call(op, n, json, size) : 0;
}

uint64_t shatter_event(double seconds) { return apple->event(seconds); }
bool shatter_watch_wait(double seconds) { return apple->watch_wait(seconds); }
void shatter_watch_changed(void) { apple->watch_changed(); }
size_t shatter_size(uint64_t reply) { return apple->size(reply); }
void shatter_take(uint64_t reply, uint8_t *out, size_t length) { apple->take(reply, out, length); }
uint8_t shatter_board_writer(void) { return apple->board_writer(); }
uint8_t shatter_codec_worker(const uint8_t *bytes, size_t length) { return apple->codec_worker(bytes, length); }
bool shatter_index_guard(void) { return apple->index_guard(); }
bool shatter_resident(void) { return shatter_load() && apple->resident(); }
void shatter_app_run(void) { apple->app_run(); }
void shatter_app_stop(void) { apple->app_stop(); }
