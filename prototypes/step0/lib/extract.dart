import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:raw_preview/raw_preview.dart';

import 'measure.dart';

typedef Extracted = ({
  String name,
  int extractMillis,
  int writeMillis,
  String? error,
  String? path,
  int rotation,
  String description,
});

final _close = DynamicLibrary.process()
    .lookupFunction<Int32 Function(Int32), int Function(int)>('close');

/// Extracts the preview behind [fd] into [folder], then closes [fd].
Future<Extracted> extract(int fd, String name, String folder, int index) =>
    Isolate.run(() {
      final watch = Stopwatch()..start();
      try {
        final p = readPreviewFromFd(fd);
        final extractMillis = watch.elapsedMilliseconds;
        final jpeg = p.format == PreviewFormat.jpeg;
        final path = '$folder/$index.${jpeg ? 'jpg' : 'bmp'}';
        File(path).writeAsBytesSync(
          jpeg ? p.bytes : bmpFromRgb(p.bytes, p.width, p.height),
        );
        return (
          name: name,
          extractMillis: extractMillis,
          writeMillis: watch.elapsedMilliseconds - extractMillis,
          error: null,
          path: path,
          rotation: p.rotationDegrees,
          description:
              '${p.cameraModel} ${p.format.name} '
              '${p.width}x${p.height} ${p.bytes.length ~/ 1024} KB',
        );
      } catch (e) {
        return (
          name: name,
          extractMillis: watch.elapsedMilliseconds,
          writeMillis: 0,
          error: '$e',
          path: null,
          rotation: 0,
          description: '',
        );
      } finally {
        _close(fd);
      }
    });
