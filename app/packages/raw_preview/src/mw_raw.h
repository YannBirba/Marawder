// Minimal C interface over LibRaw: one call returns one preview.
#ifndef MW_RAW_H
#define MW_RAW_H

#include <stdint.h>

#ifdef _WIN32
#define MW_API __declspec(dllexport)
#else
#define MW_API __attribute__((visibility("default")))
#endif

#ifdef __cplusplus
extern "C" {
#endif

enum mw_kind { MW_JPEG = 1, MW_RGB8 = 2 };

typedef struct mw_preview {
  int32_t status;  // 0 on success, a LibRaw error code, or -1000000 - errno.
  int32_t kind;    // enum mw_kind
  uint8_t *data;
  uint64_t length;
  int32_t width;   // Size of the preview, before rotation.
  int32_t height;
  int32_t raw_width;
  int32_t raw_height;
  int32_t flip;              // Rotation to apply: 0, 3 (180), 5 (90 CCW), 6 (90 CW).
  int32_t jpeg_orientation;  // EXIF orientation inside the JPEG, 0 if none.
  int64_t captured_at;       // Camera wall clock, expressed as if it were UTC.
  char make[64];
  char model[64];
} mw_preview;

// If no embedded JPEG reaches min_long_edge pixels, the RAW data is decoded at
// half size instead. Pass 0 to never decode. Never returns NULL unless memory
// is exhausted; check status.
MW_API mw_preview *mw_preview_from_path(const char *utf8_path, int32_t min_long_edge);

// For Android content URIs. The descriptor stays owned by the caller.
// Not available on Windows.
MW_API mw_preview *mw_preview_from_fd(int32_t fd, int32_t min_long_edge);

MW_API void mw_preview_free(mw_preview *preview);
MW_API const char *mw_error_message(int32_t status);
MW_API const char *mw_libraw_version(void);

#ifdef __cplusplus
}
#endif
#endif
