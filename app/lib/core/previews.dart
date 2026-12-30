import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:raw_preview/raw_preview.dart';

import 'api.dart';
import 'models.dart';
import 'quick_check.dart';
import 'source.dart';
import 'store.dart';

enum PreviewSize { thumb, screen }

typedef _Extracted = ({
  Uint8List bytes,
  bool pixels,
  int width,
  int height,
  int rotation,
  DateTime? capturedAt,
  String camera,
  int rawWidth,
  int rawHeight,
});

/// Makes, downloads and keeps the previews. What the user looks at goes first.
class Previews {
  Previews(this.folder, this._store);

  final Directory folder;
  final Store _store;
  Api? api;

  static const _parallel = 3;
  final _running = <String, Future<void>>{};
  int _slots = _parallel;
  final _waiters = <Completer<void>>[];

  File file(String photo, PreviewSize size) => File(
    '${folder.path}/${photo.substring(photo.length - 2)}/$photo-${size.name}.jpg',
  );

  bool has(String photo, PreviewSize size) => file(photo, size).existsSync();

  /// Completes once both sizes are on the device, or throws.
  Future<void> ensure(Photo photo, {bool urgent = false}) {
    if (has(photo.id, PreviewSize.screen) && has(photo.id, PreviewSize.thumb)) {
      return Future.value();
    }
    return _running[photo.id] ??=
        _limited(
          urgent,
          () => _make(photo),
          // No arrow here: remove() returns this very future, which would then wait
          // for itself forever.
        ).whenComplete(() {
          _running.remove(photo.id);
        });
  }

  /// Small version only: enough for a grid, and light on a phone's network.
  Future<File> thumb(Photo photo) async {
    final target = file(photo.id, PreviewSize.thumb);
    if (target.existsSync()) return target;
    if (photo.sourceUri != null && photo.localPreview != LocalPreview.failed) {
      await ensure(photo);
    } else {
      await _limited(false, () => _download(photo, PreviewSize.thumb));
    }
    return target;
  }

  Future<File> screen(Photo photo) async {
    final target = file(photo.id, PreviewSize.screen);
    if (!target.existsSync()) await ensure(photo, urgent: true);
    return target;
  }

  Future<T> _limited<T>(bool urgent, Future<T> Function() work) async {
    if (_slots == 0) {
      final turn = Completer<void>();
      urgent ? _waiters.insert(0, turn) : _waiters.add(turn);
      await turn.future;
    } else {
      _slots--;
    }
    try {
      return await work();
    } finally {
      _waiters.isEmpty ? _slots++ : _waiters.removeAt(0).complete();
    }
  }

  Future<void> _make(Photo photo) async {
    if (has(photo.id, PreviewSize.screen) && has(photo.id, PreviewSize.thumb)) {
      return;
    }
    if (photo.sourceUri != null && photo.localPreview != LocalPreview.failed) {
      try {
        return await _extract(photo);
      } on SourceMissing {
        if (!photo.hasRemotePreview) rethrow;
      }
    }
    await _download(photo, PreviewSize.thumb);
    await _download(photo, PreviewSize.screen);
  }

  Future<void> _download(Photo photo, PreviewSize size) async {
    final api = this.api;
    if (api == null || !photo.hasRemotePreview) {
      throw ApiException(404, 'no_preview');
    }
    final bytes = await api.download(
      'photos/${photo.id}/previews/${size.name}',
    );
    await _write(file(photo.id, size), bytes);
  }

  Future<void> _extract(Photo photo) async {
    final uri = photo.sourceUri!;
    final _Extracted source;
    try {
      source = await withOriginal(uri, _extractor(photo.isRaw));
    } on RawPreviewException {
      _store.previewDone(photo.id, ok: false);
      rethrow;
    }

    final ui.Image screen;
    try {
      screen = await _decode(source, 2048);
    } catch (_) {
      // HEIC on a computer, for example. The server may still manage.
      _store.previewDone(photo.id, ok: false, capturedAt: source.capturedAt);
      throw ApiException(404, 'no_preview');
    }
    final thumb = await _scaled(screen, 400);
    try {
      final big = (await screen.toByteData())!.buffer.asUint8List();
      final small = (await thumb.toByteData())!.buffer.asUint8List();
      final made = await _encode(
        big,
        screen.width,
        screen.height,
        small,
        thumb.width,
        thumb.height,
      );
      await _write(file(photo.id, PreviewSize.thumb), made.thumb);
      await _write(file(photo.id, PreviewSize.screen), made.screen);
      final (w, h) = await _fullSize(source, screen.width >= screen.height);
      _store.previewDone(
        photo.id,
        ok: true,
        capturedAt: source.capturedAt,
        camera: source.camera,
        width: w,
        height: h,
        sharpness: made.sharpness,
        reasons: made.reasons,
      );
    } finally {
      screen.dispose();
      thumb.dispose();
    }
  }

  /// The largest version available, upright, for a 100% zoom.
  Future<ui.Image> full(Photo photo) async {
    if (photo.sourceUri != null) {
      try {
        return await _decode(
          await withOriginal(photo.sourceUri!, _extractor(photo.isRaw)),
          null,
        );
      } on SourceMissing {
        // The card is gone: ask the server.
      } on RawPreviewException {
        // Same.
      }
    }
    if (api == null) throw ApiException(404, 'no_preview');
    final codec = await ui.instantiateImageCodec(
      await api!.download('photos/${photo.id}/previews/full'),
    );
    return (await codec.getNextFrame()).image;
  }

  Future<void> clear() async {
    if (folder.existsSync()) await folder.delete(recursive: true);
  }

  Future<int> size() async {
    if (!folder.existsSync()) return 0;
    var total = 0;
    await for (final f in folder.list(recursive: true)) {
      if (f is File) total += await f.length();
    }
    return total;
  }

  static Future<void> _write(File target, Uint8List bytes) async {
    await target.parent.create(recursive: true);
    final tmp = File('${target.path}.${bytes.hashCode}.tmp');
    await tmp.writeAsBytes(bytes);
    await tmp.rename(target.path);
  }
}

Future<_Extracted> Function(Readable) _extractor(bool raw) => (r) async {
  if (!raw) {
    final bytes = await r.readAll();
    return (
      bytes: bytes,
      pixels: false,
      width: 0,
      height: 0,
      rotation: 0,
      capturedAt: exifDate(bytes),
      camera: '',
      rawWidth: 0,
      rawHeight: 0,
    );
  }
  final p = r.rawPreview();
  final pixels = p.format == PreviewFormat.rgb8;
  final model = p.cameraModel.startsWith(p.cameraMake)
      ? p.cameraModel
      : '${p.cameraMake} ${p.cameraModel}'.trim();
  return (
    bytes: pixels ? _rgbToRgba(p.bytes) : p.bytes,
    pixels: pixels,
    width: p.width,
    height: p.height,
    rotation: p.rotationDegrees,
    capturedAt: p.capturedAt,
    camera: model,
    rawWidth: p.rawWidth,
    rawHeight: p.rawHeight,
  );
};

Uint8List _rgbToRgba(Uint8List rgb) {
  final n = rgb.length ~/ 3;
  final out = Uint8List(n * 4);
  for (var i = 0; i < n; i++) {
    out[i * 4] = rgb[i * 3];
    out[i * 4 + 1] = rgb[i * 3 + 1];
    out[i * 4 + 2] = rgb[i * 3 + 2];
    out[i * 4 + 3] = 255;
  }
  return out;
}

/// The date of a JPEG or HEIC file: the first one written in its metadata.
DateTime? exifDate(Uint8List bytes) {
  final head = String.fromCharCodes(
    bytes,
    0,
    bytes.length < 262144 ? bytes.length : 262144,
  );
  final all = RegExp(r'(\d{4}):(\d\d):(\d\d) (\d\d):(\d\d):(\d\d)\x00')
      .allMatches(head)
      .toList();
  if (all.isEmpty) return null;
  // DateTime comes first and may be the date of an edit; DateTimeOriginal next.
  final m = all.length > 1 ? all[1] : all.first;
  final n = [for (var i = 1; i <= 6; i++) int.parse(m[i]!)];
  if (n[0] < 1990 || n[1] < 1 || n[1] > 12 || n[2] < 1 || n[2] > 31) {
    return null;
  }
  return DateTime.utc(n[0], n[1], n[2], n[3], n[4], n[5]);
}

/// Decodes at a reduced size (which is much faster), then turns upright.
Future<ui.Image> _decode(_Extracted s, int? longEdge) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(s.bytes);
  final descriptor = s.pixels
      ? ui.ImageDescriptor.raw(
          buffer,
          width: s.width,
          height: s.height,
          pixelFormat: ui.PixelFormat.rgba8888,
        )
      : await ui.ImageDescriptor.encoded(buffer);
  final wide = descriptor.width >= descriptor.height;
  final long = wide ? descriptor.width : descriptor.height;
  final target = longEdge != null && long > longEdge ? longEdge : null;
  final codec = await descriptor.instantiateCodec(
    targetWidth: wide ? target : null,
    targetHeight: wide ? null : target,
  );
  try {
    final image = (await codec.getNextFrame()).image;
    if (s.rotation == 0) return image;
    try {
      return await _turned(image, s.rotation ~/ 90);
    } finally {
      image.dispose();
    }
  } finally {
    codec.dispose();
    descriptor.dispose();
    buffer.dispose();
  }
}

/// Size of the original, upright. Only RAW files say it themselves.
Future<(int, int)> _fullSize(_Extracted s, bool landscape) async {
  var (w, h) = (s.rawWidth, s.rawHeight);
  if (w == 0) {
    final buffer = await ui.ImmutableBuffer.fromUint8List(s.bytes);
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    (w, h) = (descriptor.width, descriptor.height);
    descriptor.dispose();
    buffer.dispose();
  }
  return landscape == (w >= h) ? (w, h) : (h, w);
}

Future<ui.Image> _turned(ui.Image image, int quarters) async {
  final w = image.width.toDouble(), h = image.height.toDouble();
  final swap = quarters.isOdd;
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder)
    ..translate((swap ? h : w) / 2, (swap ? w : h) / 2)
    ..rotate(quarters * 3.141592653589793 / 2)
    ..drawImage(image, ui.Offset(-w / 2, -h / 2), ui.Paint());
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(
      swap ? image.height : image.width,
      swap ? image.width : image.height,
    );
  } finally {
    picture.dispose();
  }
}

Future<ui.Image> _scaled(ui.Image image, int longEdge) async {
  final long = image.width > image.height ? image.width : image.height;
  final k = long > longEdge ? longEdge / long : 1.0;
  final w = (image.width * k).round(), h = (image.height * k).round();
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawImageRect(
    image,
    ui.Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
    ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    ui.Paint()..filterQuality = ui.FilterQuality.medium,
  );
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(w, h);
  } finally {
    picture.dispose();
  }
}

typedef _Made = ({
  Uint8List screen,
  Uint8List thumb,
  double sharpness,
  List<String> reasons,
});

Future<_Made> _encode(
  Uint8List big,
  int bw,
  int bh,
  Uint8List small,
  int sw,
  int sh,
) => Isolate.run(() {
  final check = quickCheck(big, bw, bh);
  return (
    screen: encodeJpeg(big, bw, bh),
    thumb: encodeJpeg(small, sw, sh, quality: 80),
    sharpness: check.sharpness,
    reasons: check.reasons,
  );
});
