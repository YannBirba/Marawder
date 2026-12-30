// Builds tiny DNG files, so tests need no real photo.
import 'dart:convert';
import 'dart:typed_data';

/// A plain red 64x48 JPEG.
final Uint8List tinyJpeg = base64Decode(
  '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDABQODxIPDRQSEBIXFRQYHjIhHhwcHj0sLiQySUBMS0dARkVQWnNiUFVtVkVGZIhlbXd7gYKBTmCNl4x9lnN+gXz/2wBDARUXFx4aHjshITt8U0ZTfHx8fHx8fHx8fHx8fHx8fHx8fHx8fHx8fHx8fHx8fHx8fHx8fHx8fHx8fHx8fHx8fHz/wAARCAAwAEADASIAAhEBAxEB/8QAFQABAQAAAAAAAAAAAAAAAAAAAAX/xAAUEAEAAAAAAAAAAAAAAAAAAAAA/8QAFgEBAQEAAAAAAAAAAAAAAAAAAAQF/8QAFBEBAAAAAAAAAAAAAAAAAAAAAP/aAAwDAQACEQMRAD8AngJW8AAAAAAAAAAAAAAAAAAAAAA//9k=',
);

const _short = 3, _long = 4, _ascii = 2, _byte = 1;

typedef _Entry = (int tag, int type, List<int> values);

int _size(int type) => switch (type) {
  _short => 2,
  _long => 4,
  _ => 1,
};

/// Serializes one directory at [offset], its long values right after it.
Uint8List _ifd(List<_Entry> entries, int offset) {
  entries.sort((a, b) => a.$1.compareTo(b.$1));
  final head = ByteData(2 + entries.length * 12 + 4)
    ..setUint16(0, entries.length, Endian.little);
  final extra = BytesBuilder();
  for (var i = 0; i < entries.length; i++) {
    final (tag, type, values) = entries[i];
    final at = 2 + i * 12;
    final data = ByteData(values.length * _size(type));
    for (var j = 0; j < values.length; j++) {
      switch (type) {
        case _short:
          data.setUint16(j * 2, values[j], Endian.little);
        case _long:
          data.setUint32(j * 4, values[j], Endian.little);
        default:
          data.setUint8(j, values[j]);
      }
    }
    head
      ..setUint16(at, tag, Endian.little)
      ..setUint16(at + 2, type, Endian.little)
      ..setUint32(at + 4, values.length, Endian.little);
    final bytes = data.buffer.asUint8List();
    if (bytes.length <= 4) {
      for (var j = 0; j < bytes.length; j++) {
        head.setUint8(at + 8 + j, bytes[j]);
      }
    } else {
      head.setUint32(
        at + 8,
        offset + head.lengthInBytes + extra.length,
        Endian.little,
      );
      extra.add(bytes);
      if (extra.length.isOdd) extra.addByte(0);
    }
  }
  return Uint8List.fromList([
    ...head.buffer.asUint8List(),
    ...extra.takeBytes(),
  ]);
}

/// A grey [width]x[height] Bayer image, with [preview] embedded when given.
Uint8List buildDng({
  int width = 2000,
  int height = 1200,
  int orientation = 1,
  Uint8List? preview,
}) {
  final raw = Uint8List(width * height * 2);
  final pixels = ByteData.sublistView(raw);
  for (var i = 0; i < width * height; i++) {
    pixels.setUint16(i * 2, 20000, Endian.little);
  }
  final jpeg = preview ?? Uint8List(0);
  const jpegAt = 8;
  final rawAt = jpegAt + jpeg.length + jpeg.length % 2;
  final ifd0At = rawAt + raw.length;

  List<_Entry> image(
    int subfile,
    int w,
    int h,
    int bits,
    int compression,
    int photometric,
    int samples,
    int at,
    int length,
  ) => [
    (254, _long, [subfile]),
    (256, _long, [w]),
    (257, _long, [h]),
    (258, _short, List.filled(samples, bits)),
    (259, _short, [compression]),
    (262, _short, [photometric]),
    (273, _long, [at]),
    (277, _short, [samples]),
    (278, _long, [h]),
    (279, _long, [length]),
  ];

  List<_Entry> camera() => [
    (271, _ascii, ascii.encode('Marawder\u0000')),
    (272, _ascii, ascii.encode('Test Camera\u0000')),
    (274, _short, [orientation]),
    (306, _ascii, ascii.encode('2026:06:15 14:30:05\u0000')),
    (50706, _byte, [1, 4, 0, 0]), // DNGVersion
    (50708, _ascii, ascii.encode('Marawder Test Camera\u0000')),
  ];

  final cfa = [
    ...image(0, width, height, 16, 1, 32803, 1, rawAt, raw.length),
    (33421, _short, [2, 2]),
    (33422, _byte, [0, 1, 1, 2]),
  ];

  final Uint8List directories;
  if (preview == null) {
    directories = _ifd([...cfa, ...camera()], ifd0At);
  } else {
    List<_Entry> first(int sub) => [
      ...image(1, 64, 48, 8, 7, 6, 3, jpegAt, jpeg.length),
      ...camera(),
      (330, _long, [sub]), // SubIFDs
    ];
    final size = _ifd(first(0), ifd0At).length;
    directories = Uint8List.fromList([
      ..._ifd(first(ifd0At + size), ifd0At),
      ..._ifd(cfa, ifd0At + size),
    ]);
  }

  final header = ByteData(8)
    ..setUint16(0, 0x4949, Endian.little)
    ..setUint16(2, 42, Endian.little)
    ..setUint32(4, ifd0At, Endian.little);
  return Uint8List.fromList([
    ...header.buffer.asUint8List(),
    ...jpeg,
    if (jpeg.length.isOdd) 0,
    ...raw,
    ...directories,
  ]);
}
