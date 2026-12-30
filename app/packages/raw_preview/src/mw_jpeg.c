// JPEG encoding for the small previews sent to other devices.
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#define STB_IMAGE_WRITE_IMPLEMENTATION
#define STB_IMAGE_WRITE_STATIC
#define STBI_WRITE_NO_STDIO
#include "third_party/stb_image_write.h"

#ifdef _WIN32
#define MW_API __declspec(dllexport)
#else
#define MW_API __attribute__((visibility("default")))
#endif

typedef struct {
  uint8_t *data;
  size_t length, capacity;
  int failed;
} buffer;

static void append(void *context, void *data, int size) {
  buffer *b = context;
  if (b->failed) return;
  if (b->length + (size_t)size > b->capacity) {
    size_t capacity = (b->capacity + (size_t)size) * 2;
    uint8_t *grown = realloc(b->data, capacity);
    if (!grown) {
      b->failed = 1;
      return;
    }
    b->data = grown;
    b->capacity = capacity;
  }
  memcpy(b->data + b->length, data, (size_t)size);
  b->length += (size_t)size;
}

// Returns NULL on failure. Free the result with mw_jpeg_free.
MW_API uint8_t *mw_jpeg_encode(const uint8_t *rgba, int32_t width, int32_t height,
                               int32_t quality, uint64_t *length) {
  buffer b = {0};
  if (!stbi_write_jpg_to_func(append, &b, width, height, 4, rgba, quality) || b.failed) {
    free(b.data);
    return NULL;
  }
  *length = b.length;
  return b.data;
}

MW_API void mw_jpeg_free(uint8_t *data) { free(data); }
