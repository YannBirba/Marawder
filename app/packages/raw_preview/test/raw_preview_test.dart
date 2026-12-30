import 'dart:ffi';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:raw_preview/raw_preview.dart';
import 'package:test/test.dart';

import 'support/dng.dart';

void main() {
  test('encodes a JPEG and refuses a wrong size', () {
    final pixels = Uint8List(64 * 48 * 4)..fillRange(0, 64 * 48 * 4, 200);
    final jpeg = encodeJpeg(pixels, 64, 48);
    expect(jpeg.sublist(0, 3), [0xFF, 0xD8, 0xFF]);
    expect(jpeg.sublist(jpeg.length - 2), [0xFF, 0xD9]);
    expect(() => encodeJpeg(pixels, 65, 48), throwsArgumentError);
  });

  late Directory dir;
  setUpAll(() => dir = Directory.systemTemp.createTempSync('raw_preview_'));
  tearDownAll(() => dir.deleteSync(recursive: true));

  String file(String name, List<int> bytes) {
    final f = File('${dir.path}/$name')..writeAsBytesSync(bytes);
    return f.path;
  }

  test('compiles the pinned LibRaw', () {
    expect(librawVersion, startsWith('0.22.3'));
  });

  test('returns the embedded JPEG with camera, date and size', () {
    final path = file('preview.dng', buildDng(preview: tinyJpeg));
    final p = readPreview(path, minLongEdge: 0);
    expect(p.format, PreviewFormat.jpeg);
    expect(p.bytes, tinyJpeg);
    expect((p.width, p.height), (64, 48));
    expect((p.rawWidth, p.rawHeight), (2000, 1200));
    expect(p.cameraModel, 'Test Camera');
    expect(p.capturedAt, DateTime.utc(2026, 6, 15, 14, 30, 5));
    expect(p.rotationDegrees, 0);
  });

  test('reports the rotation a portrait shot needs', () {
    for (final (orientation, degrees) in [
      (1, 0),
      (3, 180),
      (6, 90),
      (8, 270),
    ]) {
      final path = file(
        'rot$orientation.dng',
        buildDng(orientation: orientation, preview: tinyJpeg),
      );
      expect(
        readPreview(path, minLongEdge: 0).rotationDegrees,
        degrees,
        reason: 'EXIF orientation $orientation',
      );
    }
  });

  test('decodes the RAW data when the JPEG is too small', () {
    final path = file('small.dng', buildDng(orientation: 6, preview: tinyJpeg));
    final p = readPreview(path);
    expect(p.format, PreviewFormat.rgb8);
    expect((p.width, p.height), (1000, 600), reason: 'half size, not rotated');
    expect(p.bytes.length, 1000 * 600 * 3);
    expect(p.rotationDegrees, 90);
  });

  test('decodes the RAW data when there is no JPEG', () {
    final p = readPreview(file('bare.dng', buildDng()));
    expect(p.format, PreviewFormat.rgb8);
    expect((p.width, p.height), (1000, 600));
  });

  test('says so when there is no JPEG and decoding is off', () {
    expect(
      () => readPreview(file('bare2.dng', buildDng()), minLongEdge: 0),
      throwsA(isA<RawPreviewException>()),
    );
  });

  test('handles non-ASCII paths', () {
    final path = file('été — 写真.dng', buildDng(preview: tinyJpeg));
    expect(readPreview(path, minLongEdge: 0).format, PreviewFormat.jpeg);
  });

  test('rejects a missing file, an empty file and a file that is no photo', () {
    for (final path in [
      '${dir.path}/missing.cr2',
      file('empty.cr2', []),
      file('text.cr2', 'not a photo'.codeUnits),
    ]) {
      expect(
        () => readPreview(path),
        throwsA(isA<RawPreviewException>()),
        reason: path,
      );
    }
  });

  // A crash here would take the whole app down: a failure must stay an
  // exception, whatever the bytes are.
  test('survives truncated and corrupted files', () {
    final good = buildDng(width: 200, height: 120, preview: tinyJpeg);
    final random = Random(1);
    for (var i = 0; i < 300; i++) {
      final bytes = i.isEven
          ? Uint8List.sublistView(good, 0, random.nextInt(good.length))
          : Uint8List.fromList(good);
      if (i.isOdd) {
        for (var k = 0; k < 8; k++) {
          // The directories sit at the end: that is where damage matters.
          bytes[bytes.length - 1 - random.nextInt(600)] = random.nextInt(256);
        }
      }
      try {
        readPreview(file('broken.dng', bytes));
      } on RawPreviewException {
        // Expected for most of them.
      }
    }
  });

  test('reads from a file descriptor and leaves it open', () {
    final libc = DynamicLibrary.process();
    final open = libc
        .lookupFunction<
          Int32 Function(Pointer<Utf8>, Int32),
          int Function(Pointer<Utf8>, int)
        >('open');
    final close = libc.lookupFunction<Int32 Function(Int32), int Function(int)>(
      'close',
    );
    final path = file('fd.dng', buildDng(preview: tinyJpeg));
    final fd = using((a) => open(path.toNativeUtf8(allocator: a), 0));
    expect(fd, greaterThan(0));
    expect(readPreviewFromFd(fd, minLongEdge: 0).bytes, tinyJpeg);
    expect(close(fd), 0);
    expect(() => readPreviewFromFd(fd), throwsA(isA<RawPreviewException>()));
  }, skip: Platform.isWindows ? 'no descriptors on Windows' : null);
}
