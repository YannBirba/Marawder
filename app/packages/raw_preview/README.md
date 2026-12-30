# raw_preview

Reads the preview of a RAW photo file, using [LibRaw](https://www.libraw.org).

```dart
final preview = readPreview('/card/DCIM/IMG_0001.CR3');
```

- Returns the JPEG the camera embedded. If it is missing or its long edge is
  under `minLongEdge`, decodes the RAW data at half size and returns RGB pixels.
- Calls are synchronous. Use `Isolate.run` from a user interface.
- `readPreviewFromFd` reads from an open file descriptor, for Android.

## Building

The build hook downloads LibRaw on the first build, checks its SHA-256 and
compiles it. It needs a C++ compiler (clang on Linux, Visual Studio on Windows,
the NDK for Android). To build without network access, point `LIBRAW_ARCHIVE`
at a copy of the archive named in `hook/build.dart`.

LibRaw is used under the CDDL 1.0, one of its two licenses. This package's own
code is MIT.

## Limits

LibRaw is compiled without libjpeg and zlib. Embedded previews are unaffected,
but decoding the RAW data fails for DNG files with lossy or deflate compression.

## Testing and measuring

```sh
dart test
tool/fetch_samples.sh /tmp/samples
dart run raw_preview:bench /tmp/samples --jobs 4 --out /tmp/previews
```
