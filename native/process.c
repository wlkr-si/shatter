#include "api.h"
#include <limits.h>
#include <mach-o/dyld.h>
#include <pthread.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

static char executable[PATH_MAX];

static void Resolve(void) {
  char path[PATH_MAX];
  uint32_t capacity = sizeof path;
  if (_NSGetExecutablePath(path, &capacity) || !realpath(path, executable)) executable[0] = 0;
}

const char *ShatterExecutable(void) {
  static pthread_once_t once = PTHREAD_ONCE_INIT;
  pthread_once(&once, Resolve);
  return executable;
}

uint64_t shatter_continuous_ns(void) {
  return clock_gettime_nsec_np(CLOCK_MONOTONIC);
}

bool shatter_installed(void) {
  return strcmp(ShatterExecutable(), "/Applications/Shatter.app/Contents/MacOS/Shatter") == 0;
}

bool shatter_development(void) {
  const char *flag = getenv("SHATTER_DEV");
  return !shatter_installed() || (flag && strcmp(flag, "1") == 0);
}
