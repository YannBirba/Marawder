// Temporary: finds which effect kills the Android emulator.
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:marawder/core/notifier.dart';
import 'package:marawder/main.dart';
import 'package:marawder/ui/app.dart';
import 'package:marawder/ui/ink.dart';
import 'package:marawder/ui/pieces.dart';
import 'package:marawder/ui/prints.dart';
import 'package:marawder/ui/theme.dart';
import 'package:material_ui/material_ui.dart';


const probe = String.fromEnvironment('PROBE');

class _P extends CustomPainter {
  _P(this.draw);
  final void Function(Canvas, Size) draw;
  @override
  void paint(Canvas canvas, Size size) => draw(canvas, size);
  @override
  bool shouldRepaint(_P old) => true;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('probe', (tester) async {
    final key = GlobalKey();
    if (probe == 'connect') {
      final app = await App.open(
        folder: Directory.systemTemp.createTempSync('p-'),
        notifier: _N(),
      );
      await tester.pumpWidget(
        RepaintBoundary(key: key, child: MarawderApp(app)),
      );
    } else {
      final program = await ui.FragmentProgram.fromAsset('shaders/paper.frag');
      Widget paint(void Function(Canvas, Size) f) =>
          CustomPaint(size: Size.infinite, painter: _P(f));
      final child = switch (probe) {
        'vellum' => const Vellum(child: SizedBox.expand()),
        'shader' => paint((c, s) {
          c.drawRect(
            Offset.zero & s,
            Paint()
              ..shader = (program.fragmentShader()
                ..setFloat(0, s.width)
                ..setFloat(1, s.height)
                ..setFloat(2, 1)),
          );
        }),
        'gradient' => paint((c, s) {
          c
            ..drawColor(Hue.paper, BlendMode.src)
            ..drawRect(
              Offset.zero & s,
              Paint()
                ..blendMode = BlendMode.multiply
                ..shader = ui.Gradient.radial(
                  s.center(Offset.zero),
                  s.width,
                  const [Colors.white, Color(0xFF8A5A2C)],
                ),
            );
        }),
        'title' => Stack(
          children: [
            const Terrain(),
            Center(
              child: FittedBox(
                child: Text(
                  'Marawder',
                  style: parchmentTheme().textTheme.displayLarge?.copyWith(
                    fontFamily: headline,
                    fontSize: 92,
                  ),
                ),
              ),
            ),
          ],
        ),
        'seal' => Center(
          child: SealButton(label: 'Seal', icon: Icons.key, onTap: () {}),
        ),
        'prints' => Column(
          children: [
            for (final m in Mount.values)
              Print(
                seed: m.index,
                mount: m,
                child: const SizedBox(width: 160, height: 90),
              ),
            Expanded(
              child: paint((c, s) {
                wash(c, Offset.zero & s, Mood.plum, 3, 1);
                constellation(c, s.center(Offset.zero), 90, math.Random(1), 1);
              }),
            ),
          ],
        ),
        _ => const SizedBox.expand(),
      };
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            theme: parchmentTheme(),
            home: Material(child: child),
          ),
        ),
      );
    }
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    debugPrint('PROBE $probe drawn');
    final image =
        await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary)
            .toImage(pixelRatio: 2);
    debugPrint('PROBE $probe imaged');
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    debugPrint('PROBE $probe read ${png!.lengthInBytes}');
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    debugPrint('PROBE $probe survived');
  });
}

class _N extends Notifier {}
