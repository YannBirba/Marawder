import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:marawder/core/engine.dart';
import 'package:marawder/core/models.dart';

import 'support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null; // Real requests, to the fake server.

  test('sorting works offline, and everything leaves once online', () async {
    final d = await Device.create(online: false);
    addTearDown(d.close);
    final shoot = await d.import();
    await d.until(() => d.engine.trouble == Trouble.offline, 'offline');
    final photos = d.store.photos(shoot);
    expect(photos.map((p) => p.name), ['IMG_0.JPG', 'IMG_1.JPG', 'IMG_2.JPG']);
    d.store.decide(
      photos.first.id,
      const Decision(verdict: Verdict.keep, stars: 3),
    );
    await d.until(() => d.store.needingPreview(1).isEmpty, 'previews');
    await d.restart();
    expect(d.store.photos(shoot).first.decision.stars, 3);

    await d.server.start();
    await d.until(() => d.heard.transfers.isNotEmpty, 'transfer');
    expect(d.heard.transfers, [(3, 0)]);
    expect(d.server.received, hasLength(3));
    expect(d.server.decisions.single['stars'], 3);
    expect(d.engine.trouble, Trouble.none);
    // Other devices can start sorting before the originals arrive.
    expect(d.server.order.take(6), everyElement('preview'));
  });

  test('"kept only" never sends a rejected photo, and says so', () async {
    final d = await Device.create();
    addTearDown(d.close);
    final shoot = await d.import(keptOnly: true);
    await d.until(() => d.server.photos.length == 3, 'announce');
    expect(d.server.received, isEmpty, reason: 'nothing is decided yet');
    final photos = d.store.photos(shoot);
    void decide(int i, Verdict v) =>
        d.store.decide(photos[i].id, Decision(verdict: v));
    decide(0, Verdict.keep);
    decide(1, Verdict.reject);
    await d.until(() => d.server.received.length == 1, 'kept photo');
    expect(d.heard.transfers, isEmpty, reason: 'one photo is undecided');
    decide(2, Verdict.reject);
    await d.until(() => d.heard.transfers.isNotEmpty, 'transfer');
    expect(d.heard.transfers, [(1, 2)]);
    expect(d.server.received, hasLength(1));
    await d.until(() => d.server.states.length == 2, 'states');
    expect(d.server.states.values.toSet(), {'not_sent'});
  });

  test('a card is never called safe when a file was refused', () async {
    final d = await Device.create(photos: 1);
    addTearDown(d.close);
    d.server.refuse = 422;
    final shoot = await d.import();
    await d.until(() => d.store.failedFiles().isNotEmpty, 'failure');
    expect(d.heard.transfers, isEmpty);
    expect(d.store.cardStatus(shoot), (safe: 0, onlyOnCard: 1));

    d.server.refuse = null;
    d.engine.retry();
    await d.until(() => d.heard.transfers.isNotEmpty, 'retry');
    expect(d.heard.transfers, [(1, 0)]);
  });

  test('pulling the card out only pauses the work', () async {
    final d = await Device.create(online: false);
    addTearDown(d.close);
    final shoot = await d.import();
    await d.until(() => d.engine.trouble == Trouble.offline, 'offline');
    final away = d.card.renameSync('${d.folder.path}/pocket');
    await d.server.start();
    await d.until(() => d.engine.trouble == Trouble.cardMissing, 'card out');
    expect(d.store.photos(shoot), hasLength(3));
    expect(d.heard.transfers, isEmpty);
    away.renameSync(d.card.path);
    await d.until(() => d.heard.transfers.isNotEmpty, 'card back');
    expect(d.heard.transfers, [(3, 0)]);
  });

  test('with a copy first, the card can leave before the network', () async {
    final d = await Device.create(online: false);
    addTearDown(d.close);
    await d.import(copyFirst: true);
    final copies = Directory('${d.folder.path}/copies');
    await d.until(
      () =>
          copies.existsSync() &&
          copies.listSync().where((f) => !f.path.endsWith('.part')).length == 3,
      'copy',
    );
    d.card.deleteSync(recursive: true);
    await d.server.start();
    await d.until(() => d.heard.transfers.isNotEmpty, 'transfer');
    expect(d.server.received, hasLength(3));
    await d.until(() => copies.listSync().isEmpty, 'copies deleted');
  });

  test('the newest decision wins, whichever side it comes from', () async {
    final d = await Device.create(photos: 1);
    addTearDown(d.close);
    final shoot = await d.import();
    await d.until(() => d.heard.transfers.isNotEmpty, 'transfer');
    final photo = d.store.photos(shoot).single;
    final sent = d.server.photos.values.single;
    void remote(String verdict, DateTime at) => d.store.applyChanges('lib', {
      'shoots': <Object>[],
      'deleted': <Object>[],
      'revision': 5,
      'photos': [
        {
          ...sent,
          'shoot_id': shoot,
          'state': 'received',
          'has_preview': true,
          'analysis': null,
          'edit': null,
          'files': <Object>[],
          'decision': {
            'verdict': verdict,
            'stars': 0,
            'color': 'none',
            'decided_at': at.toUtc().toIso8601String(),
          },
        },
      ],
    });
    Verdict now() => d.store.photo(photo.id)!.decision.verdict;
    final noon = DateTime(2026, 6, 1, 12);
    d.store.decide(photo.id, const Decision(verdict: Verdict.keep), now: noon);
    remote('reject', noon.subtract(const Duration(minutes: 1)));
    expect(now(), Verdict.keep);
    remote('reject', noon.add(const Duration(minutes: 1)));
    expect(now(), Verdict.reject);
  });
}
