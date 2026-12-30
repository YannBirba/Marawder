// The demo, without any server.
//
//   flutter test integration_test/demo_test.dart -d linux
//     [--dart-define=SHOTS=/folder/for/screenshots]
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:marawder/core/models.dart';
import 'package:marawder/core/notifier.dart';
import 'package:marawder/ui/app.dart';
import 'package:marawder/ui/connect.dart';
import 'package:material_ui/material_ui.dart';

import 'stage.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the demo needs no server', (tester) async {
    final folder = Directory.systemTemp.createTempSync('marawder-demo-');
    addTearDown(() => folder.deleteSync(recursive: true));
    final app = await App.open(folder: folder, notifier: _Silent());
    app.changeSetting('language', 'fr');
    final stage = Stage(tester, app);
    final Stage(:until, :settle, :shoot, :size, :press) = stage;
    await stage.open();
    await size(412, 892);
    await shoot('30-demo-connect');
    await tester.tap(find.text('Essayer la démo'));
    await until(
      () =>
          app.isDemo &&
          app.store.needingPreview(1).isEmpty &&
          app.store.toGroup().isEmpty &&
          !app.engine.busy,
      'previews',
    );
    await shoot('31-demo-home');
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    final birds = app.store.shoots('demo').last;
    List<Photo> photos() => app.store.photos(birds.id);

    await press(find.text(birds.name));
    await shoot('32-demo-grid');
    await tester.tap(find.byTooltip('Renommer'));
    await settle();
    await tester.enterText(find.byType(TextField), 'Matin à la lagune');
    await tester.tap(find.text('Renommer').last);
    await settle();
    expect(find.text('Matin à la lagune'), findsOneWidget);
    await shoot('32b-demo-grid');

    await tester.tap(find.textContaining(RegExp(r'^Trier')));
    await shoot('33-demo-sort');
    await tester.tap(find.byTooltip('Étoiles, couleurs et plus'));
    await settle();
    await tester.tap(find.byTooltip('4 étoiles'));
    await tester.tap(find.byTooltip('Bleu'));
    await shoot('33b-demo-details');
    await tester.tap(find.byTooltip('Masquer les détails'));
    await settle();
    await tester.drag(find.byType(Scaffold).last, const Offset(200, 0));
    await settle(300);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyX);
    await shoot('34-demo-burst');
    await tester.tap(find.textContaining('Garder seulement'));
    await settle();
    int count(Verdict v) =>
        photos().where((p) => p.decision.verdict == v).length;
    expect((count(Verdict.keep), count(Verdict.reject)), (2, 5));

    navigator.popUntil((r) => r.isFirst);
    await settle();
    await press(find.text('Matin à la lagune'));
    await settle();
    await tester.tap(find.text('Bilan'));
    await shoot('35-demo-summary');
    expect(find.text('Disponible avec un serveur.'), findsNWidgets(2));
    await press(find.text('Mettre les rejets à la corbeille'));
    await settle();
    await tester.tap(find.text('Mettre à la corbeille'));
    await settle();
    expect(photos().length, 6);

    navigator.popUntil((r) => r.isFirst);
    await settle();
    // Back to the top of the map: a small screen may have left it.
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 1600));
    await settle();
    await tester.tap(find.byTooltip('Réglages'));
    await shoot('36-demo-settings');
    await tester.tap(find.text('Corbeille'));
    await settle();
    await tester.tap(find.text('Tout restaurer'));
    await settle();
    expect(photos().length, 11);

    navigator.popUntil((r) => r.isFirst);
    await settle();
    await tester.tap(find.text('Quitter'));
    await settle();
    await tester.tap(find.text('Quitter').last);
    await until(
      () => find.byType(ConnectScreen).evaluate().isNotEmpty,
      'leaving',
    );
    expect(app.library, isNull);
    app.engine.dispose();
    await settle(500);
    app.store.close();
  });
}

class _Silent extends Notifier {}
