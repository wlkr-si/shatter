#pragma once

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

const char *ShatterExecutable(void);
bool shatter_launched(void);
bool shatter_load(void);
uint64_t shatter_call(const uint8_t *op, size_t op_length, const uint8_t *json, size_t json_length);
uint64_t shatter_event(double seconds);
bool shatter_watch_wait(double seconds);
void shatter_watch_changed(void);
size_t shatter_size(uint64_t reply);
void shatter_take(uint64_t reply, uint8_t *out, size_t length);
uint8_t shatter_board_writer(void);
uint8_t shatter_codec_worker(const uint8_t *bytes, size_t length);
bool shatter_index_guard(void);
uint64_t shatter_continuous_ns(void);
bool shatter_installed(void);
bool shatter_development(void);
uint64_t shatter_peer_path(int32_t fd, uint8_t *out, size_t capacity);
bool shatter_resident(void);
void shatter_app_run(void);
void shatter_app_stop(void);

struct ShatterNative {
  __typeof__(&shatter_call) call;
  __typeof__(&shatter_event) event;
  __typeof__(&shatter_watch_wait) watch_wait;
  __typeof__(&shatter_watch_changed) watch_changed;
  __typeof__(&shatter_size) size;
  __typeof__(&shatter_take) take;
  __typeof__(&shatter_board_writer) board_writer;
  __typeof__(&shatter_codec_worker) codec_worker;
  __typeof__(&shatter_index_guard) index_guard;
  __typeof__(&shatter_resident) resident;
  __typeof__(&shatter_app_run) app_run;
  __typeof__(&shatter_app_stop) app_stop;
};
