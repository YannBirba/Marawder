import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'ui/app.dart';
import 'ui/connect.dart';
import 'ui/home.dart';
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
      home: Builder(
        builder: (context) => App.of(context).isConnected
            ? const HomeScreen()
            : const ConnectScreen(),
      ),
    ),
  );
}
