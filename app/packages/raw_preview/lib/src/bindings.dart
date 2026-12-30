/// Hand-written bindings for `src/mw_raw.h`. Keep both files in step.
@DefaultAsset('package:raw_preview/src/bindings.dart')
library;

import 'dart:ffi';

import 'package:ffi/ffi.dart';

final class MwPreview extends Struct {
  @Int32()
  external int status;
  @Int32()
  external int kind;
  external Pointer<Uint8> data;
  @Uint64()
  external int length;
  @Int32()
  external int width;
  @Int32()
  external int height;
  @Int32()
  external int rawWidth;
  @Int32()
  external int rawHeight;
  @Int32()
  external int flip;
  @Int32()
  external int jpegOrientation;
  @Int64()
  external int capturedAt;
  @Array(64)
  external Array<Uint8> make;
  @Array(64)
  external Array<Uint8> model;
}

@Native<Pointer<MwPreview> Function(Pointer<Utf8>, Int32)>(
  symbol: 'mw_preview_from_path',
)
external Pointer<MwPreview> previewFromPath(
  Pointer<Utf8> path,
  int minLongEdge,
);

@Native<Pointer<MwPreview> Function(Int32, Int32)>(symbol: 'mw_preview_from_fd')
external Pointer<MwPreview> previewFromFd(int fd, int minLongEdge);

@Native<Void Function(Pointer<MwPreview>)>(symbol: 'mw_preview_free')
external void previewFree(Pointer<MwPreview> preview);

@Native<Pointer<Utf8> Function(Int32)>(symbol: 'mw_error_message')
external Pointer<Utf8> errorMessage(int status);

@Native<Pointer<Utf8> Function()>(symbol: 'mw_libraw_version')
external Pointer<Utf8> librawVersion();
