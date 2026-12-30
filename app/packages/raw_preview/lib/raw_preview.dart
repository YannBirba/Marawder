/// Fast previews from RAW photo files, using LibRaw.
///
/// The calls are synchronous: run them in another isolate from a user interface.
library;

import 'dart:convert';
import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'src/bindings.dart' as native;

export 'src/jpeg.dart' show encodeJpeg;

/// Below this long edge, a preview is too small to sort full screen.
const defaultMinLongEdge = 1600;

enum PreviewFormat {
  /// A JPEG file, as embedded by the camera.
  jpeg,

  /// Raw pixels, three bytes each, produced by decoding the RAW data.
  rgb8,
}

class RawPreview {
  RawPreview._({
    required this.format,
    required this.bytes,
    required this.width,
    required this.height,
    required this.rawWidth,
    required this.rawHeight,
    required this.rotationDegrees,
    required this.capturedAt,
    required this.cameraMake,
    required this.cameraModel,
  });

  final PreviewFormat format;
  final Uint8List bytes;

  /// Size of the stored image, before any rotation.
  final int width, height;
  final int rawWidth, rawHeight;

  /// Clockwise rotation still to apply: 0, 90, 180 or 270. It is 0 when the
  /// JPEG carries its own EXIF orientation, which image decoders apply.
  final int rotationDegrees;

  /// The camera's wall clock, without time zone, stored as UTC.
  final DateTime? capturedAt;
  final String cameraMake, cameraModel;
}

class RawPreviewException implements Exception {
  RawPreviewException(this.code, this.message);

  final int code;
  final String message;

  @override
  String toString() => 'RawPreviewException($code): $message';
}

/// Version of the LibRaw library compiled into this package.
String get librawVersion => native.librawVersion().toDartString();

/// Reads the preview of the RAW file at [path].
///
/// If no embedded JPEG reaches [minLongEdge] pixels, the RAW data is decoded at
/// half size, which is much slower. Pass 0 to always keep the embedded one.
RawPreview readPreview(String path, {int minLongEdge = defaultMinLongEdge}) =>
    using(
      (arena) => _take(
        native.previewFromPath(
          path.toNativeUtf8(allocator: arena),
          minLongEdge,
        ),
      ),
    );

/// Same as [readPreview], from an open file descriptor, which stays open.
/// Meant for Android content URIs. Not available on Windows.
RawPreview readPreviewFromFd(int fd, {int minLongEdge = defaultMinLongEdge}) =>
    _take(native.previewFromFd(fd, minLongEdge));

RawPreview _take(Pointer<native.MwPreview> pointer) {
  if (pointer == nullptr) throw RawPreviewException(0, 'Out of memory');
  try {
    final p = pointer.ref;
    if (p.status != 0) {
      throw RawPreviewException(
        p.status,
        native.errorMessage(p.status).toDartString(),
      );
    }
    return RawPreview._(
      format: p.kind == 1 ? PreviewFormat.jpeg : PreviewFormat.rgb8,
      bytes: Uint8List.fromList(p.data.asTypedList(p.length)),
      width: p.width,
      height: p.height,
      rawWidth: p.rawWidth,
      rawHeight: p.rawHeight,
      rotationDegrees: p.jpegOrientation != 0
          ? 0
          : switch (p.flip) {
              3 => 180,
              5 => 270,
              6 => 90,
              _ => 0,
            },
      capturedAt: p.capturedAt == 0
          ? null
          : DateTime.fromMillisecondsSinceEpoch(
              p.capturedAt * 1000,
              isUtc: true,
            ),
      cameraMake: _text(p.make),
      cameraModel: _text(p.model),
    );
  } finally {
    native.previewFree(pointer);
  }
}

String _text(Array<Uint8> chars) {
  final bytes = <int>[];
  for (var i = 0; i < 64 && chars[i] != 0; i++) {
    bytes.add(chars[i]);
  }
  return utf8.decode(bytes, allowMalformed: true);
}
