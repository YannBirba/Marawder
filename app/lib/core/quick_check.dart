import 'dart:math' as math;
import 'dart:typed_data';

import 'blur.dart';

/// Sharpness and exposure of a preview, with the same rules as the Vision
/// container (vision/marawder_vision.py) for a photo without faces. Sharpness
/// only compares the photos of a burst.
({double sharpness, List<String> reasons}) quickCheck(
  Uint8List rgba,
  int width,
  int height,
) {
  final (gray, w, h) = grayOf(rgba, width, height);
  var dark = 0, bright = 0;
  for (final v in gray) {
    if (v < 8) dark++;
    if (v > 250) bright++;
  }

  // Variance of the Laplacian per tile. A blurred background is normal, so
  // only the sharpest twentieth counts.
  const tile = 64;
  final scores = <double>[];
  for (var ty = 1; ty + tile < h; ty += tile) {
    for (var tx = 1; tx + tile < w; tx += tile) {
      var sum = 0.0, squares = 0.0;
      for (var y = ty; y < ty + tile; y++) {
        for (var x = tx; x < tx + tile; x++) {
          final i = y * w + x;
          final l =
              gray[i - 1] +
              gray[i + 1] +
              gray[i - w] +
              gray[i + w] -
              4 * gray[i];
          sum += l;
          squares += l * l;
        }
      }
      const n = tile * tile;
      scores.add(squares / n - (sum / n) * (sum / n));
    }
  }
  scores.sort();
  final top = scores.sublist(
    scores.length - math.max(1, scores.length ~/ 20).clamp(0, scores.length),
  );
  final sharpness = top.isEmpty
      ? 0.0
      : top.reduce((a, b) => a + b) / top.length;
  final reasons = [
    if (dark > w * h * 0.6) 'too_dark',
    if (bright > w * h * 0.4) 'too_bright',
  ];
  // Where nothing shows, nothing is sharp.
  if (reasons.isEmpty) {
    final soft = blurriness(gray, w, h);
    if (soft > maybeBlurryAbove) {
      reasons.add(soft > blurryAbove ? 'blurry' : 'maybe_blurry');
    }
  }
  return (sharpness: sharpness, reasons: reasons);
}

/// The brightness of a picture, brought to 1,024 on its long side: sharpness
/// only compares at the same size. Each pixel is the mean of those it covers.
(Uint8List, int, int) grayOf(Uint8List rgba, int width, int height) {
  final scale = math.max(1.0, math.max(width, height) / 1024);
  final w = math.max(1, (width / scale).round());
  final h = math.max(1, (height / scale).round());
  final sx = width / w, sy = height / h;
  final row = Float64List(w), sum = Float64List(w);
  final out = Uint8List(w * h);
  // Reads line [y], each pixel shared between those it falls on.
  void read(int y) {
    row.fillRange(0, w, 0);
    var i = y * width * 4;
    for (var x = 0; x < width; x++, i += 4) {
      final v = (rgba[i] * 77 + rgba[i + 1] * 150 + rgba[i + 2] * 29) / 256;
      final to = math.min(w - 1, x ~/ sx), edge = (to + 1) * sx;
      if (x + 1 <= edge || to == w - 1) {
        row[to] += v;
      } else {
        row[to] += v * (edge - x);
        row[to + 1] += v * (x + 1 - edge);
      }
    }
  }

  void write(int y) {
    for (var x = 0; x < w; x++) {
      // The tiny addition makes up for rounding.
      out[y * w + x] = (sum[x] / (sx * sy) + 1e-6).toInt().clamp(0, 255);
    }
    sum.fillRange(0, w, 0);
  }

  var to = 0;
  for (var y = 0; y < height; y++) {
    read(y);
    final edge = (to + 1) * sy;
    final here = to == h - 1 ? 1.0 : (edge - y).clamp(0.0, 1.0);
    for (var x = 0; x < w; x++) {
      sum[x] += row[x] * here;
    }
    if (y + 1 >= edge - 1e-9 && to < h - 1) {
      write(to++);
      for (var x = 0; x < w; x++) {
        sum[x] += row[x] * (1 - here);
      }
    }
  }
  write(to);
  return (out, w, h);
}

/// Groups of three photos or more, each taken within a second of the previous.
List<List<T>> findBursts<T>(
  List<T> photos,
  DateTime? Function(T) time,
  String Function(T) camera,
) {
  final sorted = photos.where((p) => time(p) != null).toList()
    ..sort((a, b) {
      final byCamera = camera(a).compareTo(camera(b));
      return byCamera != 0 ? byCamera : time(a)!.compareTo(time(b)!);
    });
  final bursts = <List<T>>[];
  var current = <T>[];
  void flush() {
    if (current.length >= 3) bursts.add(current);
    current = [];
  }

  for (final p in sorted) {
    if (current.isNotEmpty &&
        (camera(current.last) != camera(p) ||
            time(p)!.difference(time(current.last)!).inMilliseconds > 1000)) {
      flush();
    }
    current.add(p);
  }
  flush();
  return bursts;
}
