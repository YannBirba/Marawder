import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marawder/core/source.dart';
import 'package:marawder/main.dart';
import 'package:marawder/ui/app.dart';

const _shots = String.fromEnvironment('SHOTS');

/// The app on screen, with what tests need to wait and take screenshots.
class Stage {
  Stage(this.tester, this.app);

  final WidgetTester tester;
  final App app;
  final _frame = GlobalKey();

  Future<void> open() =>
      tester.pumpWidget(RepaintBoundary(key: _frame, child: MarawderApp(app)));

  Future<void> until(bool Function() ready, String what) async {
    for (var i = 0; i < 600; i++) {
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

  /// Taps something that a small screen may hide.
  Future<void> press(Finder what) async {
    // Far down a list, it does not exist yet.
    for (var i = 0; i < 8 && what.evaluate().isEmpty; i++) {
      await tester.drag(
        find.byType(CustomScrollView).last,
        const Offset(0, -300),
      );
      await settle(900);
    }
    if (what.hitTestable().evaluate().isEmpty) {
      await tester.ensureVisible(what);
      await settle(200);
    }
    await tester.tap(what);
  }

  Future<void> shoot(String name) async {
    debugPrint('Screen $name');
    await settle();
    if (_shots.isEmpty) return;
    final boundary =
        _frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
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
}
