import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'ui/app.dart';
import 'ui/connect.dart';
import 'ui/home.dart';
import 'ui/ink.dart';
import 'ui/pieces.dart';
import 'ui/snap.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    for (final (font, file) in [
      ('IM Fell English', 'OFL-imfellenglish'),
      ('Alegreya Sans', 'OFL-alegreyasans'),
    ]) {
      yield LicenseEntryWithLineBreaks([
        font,
      ], await rootBundle.loadString('assets/fonts/$file.txt'));
    }
  });
  LicenseRegistry.addLicense(
    () => Stream.value(
      const LicenseEntryWithLineBreaks(
        ['Demo photos'],
        'Photos of the demo: NASA. Their use here does not imply that NASA '
        'endorses Marawder.',
      ),
    ),
  );
  runApp(MarawderApp(await App.open()));
}

class MarawderApp extends StatelessWidget {
  const MarawderApp(this.app, {super.key});

  final App app;

  @override
  Widget build(BuildContext context) => AppScope(
    app: app,
    child: MaterialApp(
      title: 'Marawder',
      debugShowCheckedModeBanner: false,
      theme: parchmentTheme(),
      builder: (_, child) => Hand(child: child!),
      home: Builder(
        builder: (context) {
          final app = App.of(context);
          final inside = app.isConnected || app.isDemo;
          return Unfold(
            key: ValueKey(inside),
            child: Vellum(
              child: inside ? const HomeScreen() : const ConnectScreen(),
            ),
          );
        },
      ),
    ),
  );
}
