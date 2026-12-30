import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:marawder/core/blur.dart';
import 'package:marawder/core/api.dart';
import 'package:marawder/core/edit_math.dart';
import 'package:marawder/core/quick_check.dart';
import 'package:marawder/core/shoots.dart';
import 'package:marawder/core/source.dart';

import 'support.dart';

SourceFile _file(String name, DateTime at, {String folder = 'DCIM'}) =>
    (uri: '/$folder/$name', folder: folder, name: name, size: 1, modified: at);

void main() {
  test('plain HTTP never leaves the home network', () {
    bool allowed(String s) => isAllowedAddress(Uri.parse(s));
    for (final home in [
      'http://192.168.1.10:8080',
      'http://10.0.0.2',
      'http://172.16.0.1',
      'http://nas',
      'http://nas.local',
      'http://[fd12:3456::1]',
      'http://[::1]',
      'https://photos.example.com',
    ]) {
      expect(allowed(home), isTrue, reason: home);
    }
    for (final away in [
      'http://photos.example.com',
      'http://8.8.8.8',
      'http://172.32.0.1',
      'http://192.168.1.10.example.com',
      'http://10.example.com',
      'http://fd.example.com',
      'http://fdroid.org',
      'http://[2001:db8::1]',
      'ftp://nas',
    ]) {
      expect(allowed(away), isFalse, reason: away);
    }
    expect(
      '${parseAddress('photos.example.com/')}',
      'https://photos.example.com',
    );
    expect('${parseAddress('192.168.1.10:8080')}', 'http://192.168.1.10:8080');
    expect(parseAddress('  '), isNull);
  });

  test('RAW and JPEG of one shot make one photo', () {
    final t = DateTime(2026, 5, 1, 10);
    final photos = pairFiles([
      _file('IMG_1.JPG', t),
      _file('IMG_1.CR3', t),
      _file('IMG_1.CR3', t, folder: 'other card'),
      _file('IMG_2.JPG', t.add(const Duration(minutes: 1))),
    ]);
    expect(photos, hasLength(3));
    expect(photos.first.files.map((f) => f.name), ['IMG_1.CR3', 'IMG_1.JPG']);
    expect(photos.first.toNew().name, 'IMG_1.CR3');
  });

  test('a pause longer than the setting starts a new shoot', () {
    final t = DateTime(2026, 5, 1, 23);
    final photos = pairFiles([
      for (final h in [0, 1, 3, 7, 8])
        _file('$h.CR2', t.add(Duration(hours: h))),
    ]);
    List<int> sizes(int h) => [
      for (final s in proposeShoots(photos, Duration(hours: h)))
        s.photos.length,
    ];
    expect(sizes(3), [3, 2], reason: 'midnight does not split a shoot');
    expect(sizes(1), [2, 1, 2]);
    expect(proposeShoots([], const Duration(hours: 3)), isEmpty);
  });

  test('a burst needs three photos of the same camera, close in time', () {
    final t = DateTime(2026);
    List<List<(String, int)>> bursts(List<(String, int)> shots) => findBursts(
      shots,
      (s) => t.add(Duration(milliseconds: s.$2)),
      (s) => s.$1,
    );
    expect(bursts([('a', 0), ('a', 1000), ('a', 2000)]), hasLength(1));
    expect(bursts([('a', 0), ('a', 1000)]), isEmpty);
    expect(bursts([('a', 0), ('a', 1000), ('a', 2001)]), isEmpty);
    expect(bursts([('a', 0), ('b', 100), ('a', 200)]), isEmpty);
    expect(bursts([('a', 0), ('b', 100), ('a', 200), ('a', 300)]).single, [
      ('a', 0),
      ('a', 200),
      ('a', 300),
    ]);
  });

  test('blurry, dark and bright pictures are noticed', () {
    List<String> of(int Function(int, int) value) =>
        quickCheck(picture(1024, 768, value), 1024, 768).reasons;
    expect(of((x, y) => (x ~/ 4 + y ~/ 4).isEven ? 40 : 210), isEmpty);
    expect(of((x, y) => 60 + x ~/ 10), ['blurry']);
    expect(of((x, y) => (x + y).isEven && x < 200 ? 90 : 0), ['too_dark']);
    expect(of((x, y) => (x + y).isEven && x < 200 ? 90 : 255), ['too_bright']);
  });

  test('a photo is judged the same at any size', () {
    int stripes(double x, double y) =>
        120 + (90 * math.sin(x / 3 + y / 5) * math.cos(y / 25)).round();
    final small = quickCheck(
      picture(1024, 680, (x, y) => stripes(x + 0.5, y + 0.5)),
      1024,
      680,
    );
    final large = quickCheck(
      picture(1536, 1020, (x, y) => stripes((x + 0.5) / 1.5, (y + 0.5) / 1.5)),
      1536,
      1020,
    );
    expect(large.reasons, small.reasons);
    expect(large.sharpness, closeTo(small.sharpness, small.sharpness * 0.4));
  });

  // The same numbers are checked in vision/tests/test_vision.py.
  test('the blur model answers as the one of the Vision container', () {
    double of(int p) => blurriness(
      Uint8List.fromList([
        for (var y = 0; y < 768; y++)
          for (var x = 0; x < 1024; x++)
            ((x + y * y ~/ 200) % p - p ~/ 2).abs() * 240 ~/ p + x ~/ 16,
      ]),
      1024,
      768,
    );
    expect(of(12), closeTo(0.74211, 1e-3));
    expect(of(48), closeTo(0.5909, 1e-3));
    expect(of(64), closeTo(0.96789, 1e-3));
  });

  // The same numbers are checked on the server, in OutputTest.
  test('the edit computation matches the server', () {
    const edit = EditSettings(
      exposure: 1,
      temperature: 40,
      tint: -30,
      angle: 10,
    );
    final (r, g, b) = edit.gains;
    expect(r, closeTo(2.297397, 1e-6));
    expect(g, closeTo(2.143547, 1e-6));
    expect(b, closeTo(1.741101, 1e-6));
    expect(edit.fillScale(3000, 2000), closeTo(1.245280, 1e-6));
    expect(EditSettings.fromJson(edit.toJson()).toJson(), edit.toJson());
    expect(EditSettings.none.isNone, isTrue);
  });
}
