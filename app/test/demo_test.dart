import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marawder/core/engine.dart';
import 'package:marawder/core/models.dart';
import 'package:marawder/ui/app.dart';

import 'support.dart';

void main() {
  test('the demo sorts photos without any server', () async {
    WidgetsFlutterBinding.ensureInitialized();
    final folder = Directory.systemTemp.createTempSync('marawder-demo-');
    Future<App> open() => App.open(folder: folder, notifier: Heard());
    var app = await open();
    expect(app.isDemo, isFalse);
    await app.startDemo();
    for (var i = 0; ; i++) {
      final store = app.store;
      if (store.needingPreview(1).isEmpty &&
          store.toGroup().isEmpty &&
          !app.engine.busy) {
        break;
      }
      if (i > 300) fail('Too long (${app.engine.trouble})');
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    final library = app.library!;
    final shoots = app.store.shoots(library.id);
    expect(shoots.map((s) => s.total), [4, 4, 5, 11]);
    expect(shoots.every((s) => s.coverId != null), isTrue);
    final birds = app.store.photos(shoots.last.id);
    expect(birds.where((p) => p.stackId != null).length, 5);
    expect(
      [
        for (final p in birds)
          if (p.reasons.isNotEmpty) p.name,
      ],
      ['DEMO_05.jpg'],
    );
    expect(app.engine.trouble, Trouble.none);

    // Closed, then opened again: the demo is still there.
    app.decide(birds.first, const Decision(verdict: Verdict.keep, stars: 4));
    app.engine.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 500));
    app.store.close();
    app = await open();
    expect(app.isDemo, isTrue);
    expect(app.store.photo(birds.first.id)!.decision.stars, 4);

    await app.disconnect();
    expect(app.isDemo, isFalse);
    expect(app.library, isNull);
    expect(Directory('${folder.path}/demo').existsSync(), isFalse);
    app.engine.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 500));
    app.store.close();
    folder.deleteSync(recursive: true);
  });
}
