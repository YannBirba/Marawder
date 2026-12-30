import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:step0/measure.dart';

void main() {
  test('percentile', () {
    expect(percentile([], .5), 0);
    expect(percentile([30, 10, 20], .5), 20);
    expect(percentile([for (var i = 1; i <= 100; i++) i], .95), 95);
  });

  testWidgets('a BMP made from pixels displays them unchanged', (tester) async {
    // Three pixels wide, so that each row needs padding.
    final rgb = Uint8List.fromList([
      255, 0, 0, 0, 255, 0, 0, 0, 255, //
      10, 20, 30, 40, 50, 60, 70, 80, 90,
    ]);
    await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(bmpFromRgb(rgb, 3, 2));
      final image = (await codec.getNextFrame()).image;
      final rgba = (await image.toByteData())!.buffer.asUint8List();
      expect((image.width, image.height), (3, 2));
      expect([
        for (var i = 0; i < 6; i++) ...rgba.sublist(i * 4, i * 4 + 3),
      ], rgb);
    });
  });
}
