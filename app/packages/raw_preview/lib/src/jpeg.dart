/// Hand-written bindings for `src/mw_jpeg.c`. Keep both files in step.
@DefaultAsset('package:raw_preview/src/jpeg.dart')
library;

import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

@Native<
  Pointer<Uint8> Function(Pointer<Uint8>, Int32, Int32, Int32, Pointer<Uint64>)
>(symbol: 'mw_jpeg_encode')
external Pointer<Uint8> _encode(
  Pointer<Uint8> rgba,
  int width,
  int height,
  int quality,
  Pointer<Uint64> length,
);

@Native<Void Function(Pointer<Uint8>)>(symbol: 'mw_jpeg_free')
external void _free(Pointer<Uint8> data);

/// Encodes pixels of four bytes each; the fourth is ignored.
Uint8List encodeJpeg(
  Uint8List rgba,
  int width,
  int height, {
  int quality = 85,
}) {
  if (width <= 0 || height <= 0 || rgba.length != width * height * 4) {
    throw ArgumentError('${rgba.length} bytes for $width x $height pixels');
  }
  final input = malloc<Uint8>(rgba.length);
  final length = malloc<Uint64>();
  try {
    input.asTypedList(rgba.length).setAll(0, rgba);
    final data = _encode(input, width, height, quality, length);
    if (data == nullptr) throw StateError('JPEG encoding failed');
    final jpeg = Uint8List.fromList(data.asTypedList(length.value));
    _free(data);
    return jpeg;
  } finally {
    malloc.free(input);
    malloc.free(length);
  }
}
