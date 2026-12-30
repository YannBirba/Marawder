import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:marawder/core/api.dart';
import 'package:marawder/core/engine.dart';
import 'package:marawder/core/notifier.dart';
import 'package:marawder/core/previews.dart';
import 'package:marawder/core/shoots.dart';
import 'package:marawder/core/source.dart';
import 'package:marawder/core/store.dart';
import 'package:raw_preview/raw_preview.dart';

/// RGBA pixels of a gray picture.
Uint8List picture(int w, int h, int Function(int x, int y) value) {
  final rgba = Uint8List(w * h * 4);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final i = (y * w + x) * 4;
      rgba[i] = rgba[i + 1] = rgba[i + 2] = value(x, y);
      rgba[i + 3] = 255;
    }
  }
  return rgba;
}

/// Just enough of the server to test the app's side of the exchange. The real
/// one is exercised by integration_test/journey_test.dart.
class FakeServer {
  HttpServer? _http;
  int port = 0;
  final photos = <String, Map<String, dynamic>>{};
  final decisions = <Map<String, dynamic>>[];
  final states = <String, String>{};
  final received = <String, String>{};
  final order = <String>[];

  /// Answers this code instead of accepting originals.
  int? refuse;

  Future<void> start() async {
    final http = _http = await HttpServer.bind('127.0.0.1', port);
    port = http.port;
    http.listen((r) => unawaited(_answer(r)));
  }

  Future<void> stop() async => _http?.close(force: true);

  Future<void> _answer(HttpRequest r) async {
    final body = await r.fold(<int>[], (all, c) => all..addAll(c));
    final path = r.uri.path.replaceFirst('/api/v1/', '');
    final parts = path.split('/');
    Object? json() => jsonDecode(utf8.decode(body));
    var status = 200;
    Object answer = {'ok': true};
    if (path == 'me') {
      answer = {
        'features': <Object>[],
        'libraries': [
          {'id': 'lib', 'name': 'Photos', 'role': 'owner', 'revision': 0},
        ],
      };
    } else if (path == 'libraries/lib/activity') {
      answer = {'exports': <Object>[], 'analysis': <Object>[]};
    } else if (path == 'libraries/lib/photos') {
      final sent = json()! as Map<String, dynamic>;
      final shoot = (sent['shoot'] as Map)['id'];
      final result = <String, Object>{};
      for (final p in (sent['photos'] as List).cast<Map<String, dynamic>>()) {
        photos[p['id'] as String] = p;
        result[p['id'] as String] = {
          ...p,
          'shoot_id': shoot,
          'state': 'announced',
          'has_preview': false,
          'analysis': null,
          'edit': null,
          'decision': null,
          'files': [
            for (final f in (p['files'] as List).cast<Map<String, dynamic>>())
              {...f, 'role': 'jpeg', 'received': false},
          ],
        };
      }
      answer = {'photos': result};
    } else if (path == 'libraries/lib/decisions') {
      decisions.addAll(
        ((json()! as Map)['decisions'] as List).cast<Map<String, dynamic>>(),
      );
    } else if (path == 'libraries/lib/photos/state') {
      final sent = json()! as Map;
      for (final id in sent['photo_ids'] as List) {
        states[id as String] = sent['state'] as String;
      }
    } else if (parts.first == 'files') {
      order.add('original');
      final expected = [
        for (final p in photos.values)
          for (final f in (p['files'] as List).cast<Map<String, dynamic>>())
            if (f['id'] == parts[1]) f['sha256'],
      ].single;
      if (refuse != null) {
        status = refuse!;
        answer = {'message': 'hash_mismatch'};
      } else if ('${sha256.convert(body)}' != expected) {
        status = 422;
        answer = {'message': 'hash_mismatch'};
      } else {
        received[parts[1]] = '$expected';
        answer = {'status': 'received'};
      }
    } else if (path.contains('/previews/')) {
      order.add('preview');
    }
    r.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(answer));
    await r.response.close();
  }
}

class Heard extends Notifier {
  final transfers = <(int, int)>[];

  @override
  void transferDone(String shoot, int safe, int onlyOnCard) =>
      transfers.add((safe, onlyOnCard));
}

/// A device with a memory card, connected to a [FakeServer].
class Device {
  Device._(this.folder, this.server);

  static Future<Device> create({int photos = 3, bool online = true}) async {
    final folder = Directory.systemTemp.createTempSync('marawder-test-');
    final device = Device._(folder, FakeServer());
    await device.server.start();
    if (!online) await device.server.stop();
    device._open();
    device.store.saveLibraries([
      {'id': 'lib', 'name': 'Photos', 'role': 'owner', 'revision': 0},
    ]);
    device.card.createSync();
    for (var n = 0; n < photos; n++) {
      final f = File('${device.card.path}/IMG_$n.JPG')
        ..writeAsBytesSync(
          encodeJpeg(
            picture(600, 400, (x, y) => (x * (n + 3) ^ y) & 255),
            600,
            400,
          ),
        );
      f.setLastModifiedSync(DateTime(2026, 5, 1, 10, n));
    }
    return device;
  }

  final Directory folder;
  final FakeServer server;
  final heard = Heard();
  late Store store;
  late Engine engine;

  Directory get card => Directory('${folder.path}/card');

  void _open() {
    store = Store('${folder.path}/db');
    engine = Engine(
      store,
      Previews(Directory('${folder.path}/previews'), store),
      heard,
      copies: Directory('${folder.path}/copies'),
      api: Api(Uri.parse('http://127.0.0.1:${server.port}'), 'token'),
    );
  }

  /// As if the app was closed, then opened again.
  Future<void> restart() async {
    engine.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    store.close();
    _open();
  }

  Future<String> import({bool keptOnly = false, bool copyFirst = false}) async {
    final found = pairFiles(await listFolder(card.path));
    final shoot = store.addShoot('lib', 'Test', DateTime(2026, 5), keptOnly, [
      for (final p in found) p.toNew(),
    ], copyFirst: copyFirst);
    engine.wake();
    return shoot;
  }

  Future<void> until(bool Function() ready, String what) async {
    for (var i = 0; i < 200; i++) {
      if (ready()) return;
      // What the 20-second timer does in the app.
      if (i % 10 == 9) engine.wake();
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    throw StateError('Too long: $what (${engine.trouble})');
  }

  Future<void> close() async {
    engine.dispose();
    await server.stop();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    store.close(); // Windows refuses to delete an open file.
    folder.deleteSync(recursive: true);
  }
}
