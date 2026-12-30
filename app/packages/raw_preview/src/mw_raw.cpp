#include "mw_raw.h"

#include <cerrno>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <ctime>
#include <memory>
#include <string>

#include "libraw/libraw.h"

#ifdef _WIN32
#include <windows.h>
#else
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>
#endif

namespace {

// Keeps system errors apart from LibRaw's own negative codes.
constexpr int32_t kErrnoBase = -1000000;

struct JpegInfo {
  int width = 0;
  int height = 0;
  int orientation = 0;
};

// Reads the frame size and the EXIF orientation from JPEG headers. Every offset
// is checked: the bytes come from an untrusted file.
JpegInfo inspect_jpeg(const uint8_t *d, size_t n) {
  JpegInfo info;
  if (n < 4 || d[0] != 0xFF || d[1] != 0xD8) return info;
  size_t i = 2;
  while (i + 4 <= n && d[i] == 0xFF) {
    const uint8_t marker = d[i + 1];
    if (marker == 0xFF) {  // Fill byte.
      i++;
      continue;
    }
    if (marker == 0xDA || marker == 0xD9) break;
    const size_t len = (d[i + 2] << 8) | d[i + 3];
    if (len < 2 || i + 2 + len > n) break;
    const uint8_t *body = d + i + 4;
    const size_t body_len = len - 2;
    const bool start_of_frame =
        marker >= 0xC0 && marker <= 0xCF && marker != 0xC4 && marker != 0xC8 && marker != 0xCC;
    if (start_of_frame && body_len >= 5) {
      info.height = (body[1] << 8) | body[2];
      info.width = (body[3] << 8) | body[4];
    } else if (marker == 0xE1 && body_len >= 14 && std::memcmp(body, "Exif\0\0", 6) == 0) {
      const uint8_t *tiff = body + 6;
      const size_t size = body_len - 6;
      const bool little = tiff[0] == 'I';
      auto u16 = [&](size_t o) -> uint32_t {
        return little ? tiff[o] | (tiff[o + 1] << 8) : (tiff[o] << 8) | tiff[o + 1];
      };
      auto u32 = [&](size_t o) -> uint32_t {
        return little ? u16(o) | (u16(o + 2) << 16) : (u16(o) << 16) | u16(o + 2);
      };
      const size_t ifd = u32(4);
      if (ifd <= size && size - ifd >= 2) {
        const uint32_t count = u16(ifd);
        for (uint32_t e = 0; e < count; e++) {
          const size_t entry = ifd + 2 + 12 * static_cast<size_t>(e);
          if (entry + 12 > size) break;
          if (u16(entry) == 0x0112) {
            const uint32_t value = u16(entry + 8);
            if (value >= 1 && value <= 8) info.orientation = static_cast<int>(value);
            break;
          }
        }
      }
    }
    i += 2 + len;
  }
  return info;
}

bool set_data(mw_preview *out, const void *src, size_t n) {
  out->data = static_cast<uint8_t *>(std::malloc(n));
  if (!out->data) return false;
  std::memcpy(out->data, src, n);
  out->length = n;
  return true;
}

void clear_data(mw_preview *out) {
  std::free(out->data);
  out->data = nullptr;
  out->length = 0;
  out->width = out->height = out->jpeg_orientation = out->kind = 0;
}

int64_t wall_clock(time_t t) {
  if (t <= 0) return 0;
  // LibRaw read the camera's wall clock as local time: undo that.
  std::tm parts{};
#ifdef _WIN32
  localtime_s(&parts, &t);
  return _mkgmtime(&parts);
#else
  localtime_r(&t, &parts);
  return timegm(&parts);
#endif
}

// Smallest embedded JPEG that is large enough, otherwise the largest one.
int pick_thumbnail(const libraw_thumbnail_list_t &list, int min_long_edge) {
  int best = -1;
  long best_edge = -1;
  unsigned best_bytes = 0;
  for (int i = 0; i < list.thumbcount && i < LIBRAW_THUMBNAIL_MAXCOUNT; i++) {
    const auto &t = list.thumblist[i];
    if (t.tformat != LIBRAW_INTERNAL_THUMBNAIL_JPEG) continue;
    const long edge = t.twidth > t.theight ? t.twidth : t.theight;
    const bool enough = edge >= min_long_edge;
    const bool best_enough = best >= 0 && best_edge >= min_long_edge;
    const bool better = best < 0 || (enough && !best_enough) ||
                        (enough && best_enough && edge < best_edge) ||
                        (!enough && !best_enough && t.tlength > best_bytes);
    if (better) {
      best = i;
      best_edge = edge;
      best_bytes = t.tlength;
    }
  }
  return best;
}

int take_thumbnail(LibRaw &raw, int min_long_edge, mw_preview *out) {
  const int index = pick_thumbnail(raw.imgdata.thumbs_list, min_long_edge);
  const int rc = index >= 0 ? raw.unpack_thumb_ex(index) : raw.unpack_thumb();
  if (rc != LIBRAW_SUCCESS) return rc;
  const libraw_thumbnail_t &t = raw.imgdata.thumbnail;
  if (!t.thumb || t.tlength == 0) return LIBRAW_NO_THUMBNAIL;
  if (t.tformat == LIBRAW_THUMBNAIL_JPEG) {
    if (!set_data(out, t.thumb, t.tlength)) return LIBRAW_UNSUFFICIENT_MEMORY;
    const JpegInfo info = inspect_jpeg(out->data, out->length);
    out->kind = MW_JPEG;
    out->width = info.width ? info.width : t.twidth;
    out->height = info.height ? info.height : t.theight;
    out->jpeg_orientation = info.orientation;
    return LIBRAW_SUCCESS;
  }
  const size_t expected = static_cast<size_t>(t.twidth) * t.theight * 3;
  if (t.tformat == LIBRAW_THUMBNAIL_BITMAP && t.tcolors == 3 && expected > 0 &&
      expected <= t.tlength) {
    if (!set_data(out, t.thumb, expected)) return LIBRAW_UNSUFFICIENT_MEMORY;
    out->kind = MW_RGB8;
    out->width = t.twidth;
    out->height = t.theight;
    return LIBRAW_SUCCESS;
  }
  return LIBRAW_UNSUPPORTED_THUMBNAIL;
}

int decode_half(LibRaw &raw, mw_preview *out) {
  raw.imgdata.params.half_size = 1;
  raw.imgdata.params.use_camera_wb = 1;
  raw.imgdata.params.output_bps = 8;
  raw.imgdata.params.user_flip = 0;  // Rotation is reported, like for JPEGs.
  int rc = raw.unpack();
  if (rc != LIBRAW_SUCCESS) return rc;
  rc = raw.dcraw_process();
  if (rc != LIBRAW_SUCCESS) return rc;
  std::unique_ptr<libraw_processed_image_t, void (*)(libraw_processed_image_t *)> image(
      raw.dcraw_make_mem_image(&rc), LibRaw::dcraw_clear_mem);
  if (!image) return rc ? rc : LIBRAW_UNSPECIFIED_ERROR;
  if (image->type != LIBRAW_IMAGE_BITMAP || image->colors != 3 || image->bits != 8) {
    return LIBRAW_UNSPECIFIED_ERROR;
  }
  clear_data(out);
  if (!set_data(out, image->data, image->data_size)) return LIBRAW_UNSUFFICIENT_MEMORY;
  out->kind = MW_RGB8;
  out->width = image->width;
  out->height = image->height;
  return LIBRAW_SUCCESS;
}

void fill(LibRaw &raw, int min_long_edge, mw_preview *out) {
  out->raw_width = raw.imgdata.sizes.width;
  out->raw_height = raw.imgdata.sizes.height;
  out->flip = raw.imgdata.sizes.flip;
  out->captured_at = wall_clock(raw.imgdata.other.timestamp);
  std::snprintf(out->make, sizeof out->make, "%s", raw.imgdata.idata.make);
  std::snprintf(out->model, sizeof out->model, "%s", raw.imgdata.idata.model);

  int status = take_thumbnail(raw, min_long_edge, out);
  const int edge = out->width > out->height ? out->width : out->height;
  if (min_long_edge > 0 && (status != LIBRAW_SUCCESS || edge < min_long_edge)) {
    const int decoded = decode_half(raw, out);
    // A small preview is better than none when decoding fails.
    if (decoded == LIBRAW_SUCCESS || !out->data) status = decoded;
  }
  out->status = status;
}

mw_preview *new_preview() {
  return static_cast<mw_preview *>(std::calloc(1, sizeof(mw_preview)));
}

// Runs `open` on a fresh LibRaw instance. No C++ exception may cross into Dart.
template <typename Open>
void run(mw_preview *out, int min_long_edge, Open open) {
  try {
    // LibRaw is too large for a thread stack.
    auto raw = std::make_unique<LibRaw>();
    // LibRaw prints to stderr on damaged files; the status says enough.
    raw->set_dataerror_handler([](void *, const char *, const INT64) {}, nullptr);
    const int rc = open(*raw);
    if (rc != LIBRAW_SUCCESS) {
      out->status = rc;
      return;
    }
    fill(*raw, min_long_edge, out);
  } catch (...) {
    clear_data(out);
    out->status = LIBRAW_UNSPECIFIED_ERROR;
  }
}

}  // namespace

extern "C" {

mw_preview *mw_preview_from_path(const char *utf8_path, int32_t min_long_edge) {
  mw_preview *out = new_preview();
  if (!out) return nullptr;
  run(out, min_long_edge, [&](LibRaw &raw) {
#ifdef _WIN32
    const int n = MultiByteToWideChar(CP_UTF8, 0, utf8_path, -1, nullptr, 0);
    std::wstring wide(n > 0 ? n : 1, L'\0');
    MultiByteToWideChar(CP_UTF8, 0, utf8_path, -1, &wide[0], n);
    return raw.open_file(wide.c_str());
#else
    return raw.open_file(utf8_path);
#endif
  });
  return out;
}

mw_preview *mw_preview_from_fd(int32_t fd, int32_t min_long_edge) {
  mw_preview *out = new_preview();
  if (!out) return nullptr;
#ifdef _WIN32
  (void)fd;
  (void)min_long_edge;
  out->status = kErrnoBase - ENOSYS;
#else
  struct stat st {};
  if (fstat(fd, &st) != 0) {
    out->status = kErrnoBase - errno;
    return out;
  }
  if (st.st_size <= 0) {
    out->status = LIBRAW_FILE_UNSUPPORTED;
    return out;
  }
  // Mapping reads only the pages that hold the preview, not the whole RAW file.
  const size_t size = static_cast<size_t>(st.st_size);
  void *map = mmap(nullptr, size, PROT_READ, MAP_PRIVATE, fd, 0);
  if (map == MAP_FAILED) {
    out->status = kErrnoBase - errno;
    return out;
  }
  run(out, min_long_edge, [&](LibRaw &raw) { return raw.open_buffer(map, size); });
  munmap(map, size);
#endif
  return out;
}

void mw_preview_free(mw_preview *preview) {
  if (!preview) return;
  std::free(preview->data);
  std::free(preview);
}

const char *mw_error_message(int32_t status) {
  return status <= kErrnoBase ? std::strerror(kErrnoBase - status)
                              : libraw_strerror(status);
}

const char *mw_libraw_version(void) { return libraw_version(); }

}  // extern "C"
