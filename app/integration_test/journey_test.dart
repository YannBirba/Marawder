// The whole journey against a real server, from the card to the summary.
//
//   flutter test integration_test/journey_test.dart -d linux
//     --dart-define=SERVER=http://127.0.0.1:8000 --dart-define=EMAIL=...
//     --dart-define=PASSWORD=... --dart-define=CARD=/path/to/photos
//     [--dart-define=SHOTS=/folder/for/screenshots]
//
// On Android, the photos are those of the phone itself, and screenshots are
// saved in its Pictures folder: see .github/scripts/android.sh.
//
// The account must own an empty managed library called "Photos", as the first
// account of a new server does. make_card.sh prepares a card.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:marawder/core/models.dart';
import 'package:marawder/core/notifier.dart';
import 'package:marawder/core/shoots.dart';
import 'package:marawder/core/source.dart';
import 'package:marawder/main.dart';
import 'package:marawder/ui/app.dart';
import 'package:marawder/ui/edit.dart';
import 'package:marawder/ui/import.dart';
import 'package:material_ui/material_ui.dart';

const _server = String.fromEnvironment('SERVER');
const _email = String.fromEnvironment('EMAIL');
const _password = String.fromEnvironment('PASSWORD');
const _card = String.fromEnvironment('CARD');
const _shots = String.fromEnvironment('SHOTS');

class _Heard extends Notifier {
  final transfers = <(int, int)>[];

  @override
  void transferDone(String shoot, int safe, int onlyOnCard) =>
      transfers.add((safe, onlyOnCard));
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('from the card to the summary', (tester) async {
    final folder = Directory.systemTemp.createTempSync('marawder-journey-');
    addTearDown(() => folder.deleteSync(recursive: true));
    final heard = _Heard();
    final app = await App.open(folder: folder, notifier: heard);
    app.changeSetting('language', 'fr');
    final frame = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(key: frame, child: MarawderApp(app)),
    );

    Future<void> until(bool Function() ready, String what) async {
      for (var i = 0; i < 300; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        if (ready()) return;
      }
      fail('Too long: $what (${app.engine.trouble})');
    }

    Future<void> settle([int ms = 700]) async {
      for (var i = 0; i < ms ~/ 50; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    Future<void> shoot(String name) async {
      await settle();
      if (_shots.isEmpty) return;
      final boundary =
          frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 2);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      final bytes = png!.buffer.asUint8List();
      if (Platform.isAndroid) {
        await platformChannel.invokeMethod<void>('saveImage', {
          'name': '$name.png',
          'bytes': bytes,
        });
      } else {
        File('$_shots/$name.png').writeAsBytesSync(bytes);
      }
    }

    Future<void> size(double w, double h) async {
      await tester.binding.setSurfaceSize(Size(w, h));
      await settle(200);
    }

    await size(412, 892);
    await shoot('01-connect');
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), _server);
    await tester.enterText(fields.at(1), _email);
    await tester.enterText(fields.at(2), _password);
    await tester.tap(find.text('Se connecter'));
    await until(() => app.library != null, 'connection');
    app.selectLibrary(
      app.store.libraries().firstWhere((l) => l.name == 'Photos').id,
    );
    await shoot('02-empty');

    final files = Platform.isAndroid
        ? (await listPhonePhotos(null))!
        : await listFolder(_card);
    final photos = pairFiles(files);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) =>
            ImportScreen(proposeShoots(photos, const Duration(hours: 3))),
      ),
    );
    await shoot('03-import');
    await tester.tap(find.textContaining('commencer le tri'));
    await settle();
    final shoots = app.store.shoots(app.library!.id);
    expect(shoots.fold(0, (n, s) => n + s.total), photos.length);
    await until(
      () => app.store.needingPreview(1).isEmpty && app.store.toGroup().isEmpty,
      'previews',
    );
    await shoot('04-grid');

    // Sort by swiping while the originals are being sent.
    final all = [for (final s in shoots) ...app.store.photos(s.id)];
    await tester.tap(find.textContaining(RegExp(r'^Trier')));
    await settle();
    Verdict of(String name) => app.store
        .photo(all.firstWhere((p) => p.name == name).id)!
        .decision
        .verdict;
    final first = app.store
        .photos(
          shoots
              .firstWhere(
                (s) =>
                    app.store.photos(s.id).any((p) => p.name == 'IMG_0101.JPG'),
              )
              .id,
        )
        .map((p) => p.name)
        .toList();
    await shoot('05-sort');
    final center = tester.getCenter(find.byType(Scaffold).last);
    final gesture = await tester.startGesture(center);
    for (var i = 0; i < 14; i++) {
      await gesture.moveBy(const Offset(11, 1));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await shoot('06-swipe');
    await gesture.up();
    await settle(300);
    expect(of(first[0]), Verdict.keep);
    await tester.drag(find.byType(Scaffold).last, const Offset(-200, 0));
    await settle(300);
    expect(of(first[1]), Verdict.reject);
    await tester.tap(find.byTooltip('Annuler le dernier choix'));
    await settle(300);
    expect(of(first[1]), Verdict.undecided);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyX);
    await settle(200);
    expect(of(first[1]), Verdict.reject);
    await tester.tap(find.byTooltip('4 étoiles'));
    await tester.tap(find.byTooltip('Bleu'));
    await settle(200);
    expect(of(first[2]), Verdict.keep);
    await shoot('07-stars');

    // The other shoot holds a burst.
    navigator.popUntil((r) => r.isFirst);
    await shoot('08-home');
    final other = shoots.firstWhere(
      (s) => app.store.photos(s.id).any((p) => p.stackId != null),
    );
    final burst = app.store
        .photos(other.id)
        .where((p) => p.stackId != null)
        .toList();
    await tester.tap(find.text(other.name).first);
    await settle();
    await tester.tap(find.textContaining(RegExp(r'^Trier')));
    await settle();
    for (var i = 0; i < 40 && find.text('Comparer').evaluate().isEmpty; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await settle(100);
    }
    await shoot('09-burst');
    await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
    await shoot('10-compare');
    await tester.pageBack();
    await settle();
    await tester.tap(find.textContaining('Garder celle-ci'));
    await settle();
    expect(burst.map((p) => app.store.photo(p.id)!.decision.verdict).toSet(), {
      Verdict.keep,
      Verdict.reject,
    });

    final edited = all.firstWhere(
      (p) => p.isRaw,
      orElse: () => app.store.photos(other.id).last,
    );
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => EditScreen(app.store.photo(edited.id)!),
      ),
    );
    await settle();
    final sliders = find.byType(Slider);
    await tester.drag(sliders.at(0), const Offset(30, 0));
    await tester.drag(sliders.at(1), const Offset(40, 0));
    await shoot('11-edit');
    await tester.tap(find.text('Recadrer'));
    await settle();
    await tester.tap(find.text('4:5'));
    await shoot('12-crop');
    await tester.tap(find.text('Enregistrer'));
    await settle();

    navigator.popUntil((r) => r.isFirst);
    await until(
      () =>
          app.store.outstanding().files == 0 &&
          app.store.pendingDecisions() == null &&
          app.store.pendingEdits().isEmpty,
      'upload',
    );
    await until(
      () => heard.transfers.length == shoots.length,
      'safe-to-format notification',
    );
    expect(heard.transfers.map((t) => t.$2), everyElement(0));

    await tester.tap(find.text(other.name).first);
    await settle();
    await tester.tap(find.text('Bilan'));
    await shoot('13-summary');
    await tester.tap(find.text('Écrire les fichiers XMP'));
    await until(
      () => find.textContaining('5 sur 5').evaluate().isNotEmpty,
      'XMP files',
    );

    // Same screens on a computer.
    await size(1280, 800);
    await shoot('20-summary-wide');
    await tester.pageBack();
    await shoot('21-grid-wide');
    await tester.tap(find.textContaining(RegExp(r'^(Trier|Revoir)')));
    await shoot('22-sort-wide');
    navigator.popUntil((r) => r.isFirst);
    await shoot('23-home-wide');

    // A second device sees the same thing.
    final second = await App.open(
      folder: Directory('${folder.path}/second'),
      notifier: Notifier(),
    );
    await second.login(Uri.parse(_server), _email, _password);
    await until(
      () =>
          second.library != null &&
          second.store.shoots(app.library!.id).length == shoots.length,
      'second device',
    );
    for (final p in all) {
      final here = app.store.photo(p.id)!, there = second.store.photo(p.id)!;
      expect(there.decision, here.decision, reason: p.name);
      expect(there.edit.toJson(), here.edit.toJson(), reason: p.name);
      expect(there.stackId, here.stackId, reason: p.name);
    }
    second.engine.dispose();
    app.engine.dispose();
  }, timeout: const Timeout(Duration(minutes: 5)));
}
