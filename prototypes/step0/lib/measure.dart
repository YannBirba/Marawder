/// The parts of the measurements that need no phone, kept apart to be tested.
library;

import 'dart:typed_data';

/// Value at [q] (0 to 1) of [values], or 0 when there is none.
int percentile(List<int> values, double q) {
  if (values.isEmpty) return 0;
  final sorted = [...values]..sort();
  return sorted[((sorted.length - 1) * q).round()];
}

/// Wraps RGB pixels in a BMP, which Flutter can display without re-encoding.
Uint8List bmpFromRgb(Uint8List rgb, int width, int height) {
  final stride = (width * 3 + 3) & ~3;
  final out = Uint8List(54 + stride * height);
  ByteData.sublistView(out)
    ..setUint16(0, 0x4D42, Endian.little)
    ..setUint32(2, out.length, Endian.little)
    ..setUint32(10, 54, Endian.little)
    ..setUint32(14, 40, Endian.little)
    ..setInt32(18, width, Endian.little)
    ..setInt32(22, -height, Endian.little) // Negative: rows go top to bottom.
    ..setUint16(26, 1, Endian.little)
    ..setUint16(28, 24, Endian.little)
    ..setUint32(34, stride * height, Endian.little);
  for (var y = 0; y < height; y++) {
    var from = y * width * 3;
    var to = 54 + y * stride;
    for (var x = 0; x < width; x++, from += 3, to += 3) {
      out[to] = rgb[from + 2];
      out[to + 1] = rgb[from + 1];
      out[to + 2] = rgb[from];
    }
  }
  return out;
}
