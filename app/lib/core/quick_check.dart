import 'dart:math' as math;
import 'dart:typed_data';

/// Sharpness and exposure of a preview, with the same rules as the Vision
/// container (vision/marawder_vision.py) for a photo without faces.
({double sharpness, List<String> reasons}) quickCheck(
  Uint8List rgba,
  int width,
  int height,
) {
  // Every other pixel is enough, and makes sizes comparable.
  final step = math.max(1, (math.max(width, height) / 1024).round());
  final w = width ~/ step, h = height ~/ step;
  final gray = Uint8List(w * h);
  var dark = 0, bright = 0;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      var sum = 0;
      for (var dy = 0; dy < step; dy++) {
        for (var dx = 0; dx < step; dx++) {
          final i = ((y * step + dy) * width + x * step + dx) * 4;
          sum += rgba[i] * 77 + rgba[i + 1] * 150 + rgba[i + 2] * 29;
        }
      }
      final v = sum ~/ (256 * step * step);
      gray[y * w + x] = v;
      if (v < 8) dark++;
      if (v > 250) bright++;
    }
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
  return (
    sharpness: sharpness,
    reasons: [
      if (top.isNotEmpty && sharpness < blurryBelow) 'blurry',
      if (dark > w * h * 0.6) 'too_dark',
      if (bright > w * h * 0.4) 'too_bright',
    ],
  );
}

/// A first guess, to be adjusted with annotated photos. Higher than in Vision,
/// which smooths the image before measuring.
const blurryBelow = 60.0;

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
