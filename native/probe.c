#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

uint64_t shatter_call(const uint8_t *op, size_t op_length, const uint8_t *json, size_t json_length);
size_t shatter_size(uint64_t reply);
void shatter_take(uint64_t reply, uint8_t *out, size_t length);

int main(int argc, char **argv) {
  if (argc < 2) return 2;
  const char *json = argc > 2 ? argv[2] : "{}";
  uint64_t reply = shatter_call((const uint8_t *)argv[1], strlen(argv[1]), (const uint8_t *)json, strlen(json));
  size_t size = shatter_size(reply);
  uint8_t *out = malloc(size + 1);
  shatter_take(reply, out, size);
  out[size] = 0;
  puts((char *)out);
  return strstr((char *)out, "\"code\":") ? 1 : 0;
}
