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
      Widget print(Mount? mount) => Center(
        child: Print(
          seed: 1,
          mount: mount,
          child: const SizedBox(width: 160, height: 90),
        ),
      );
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
        'paper' => print(null),
        'corners' => print(Mount.corners),
        'tack' => print(Mount.tack),
        'tape' => print(Mount.tape),
        'clip' => print(Mount.clip),
        'washed' => paint((c, s) => wash(c, Offset.zero & s, Mood.plum, 3, 1)),
        'stars' => paint(
          (c, s) =>
              constellation(c, s.center(Offset.zero), 90, math.Random(1), 1),
        ),
        'vellum+title' => const Vellum(child: Terrain()),
        'vellum+seal' => Vellum(
          child: Center(
            child: SealButton(label: 'Seal', icon: Icons.key, onTap: () {}),
          ),
        ),
        'wax-shadow' ||
        'wax-path' ||
        'wax-arcs' ||
        'wax-other' => Vellum(child: paint((c, s) => _wax(c, s, probe))),
        'vellum+wax' => const Vellum(
          child: Center(child: Seal(size: 68, color: Hue.oxblood, icon: null)),
        ),
        'vellum+icon' => const Vellum(
          child: Center(
            child: Icon(
              Icons.key,
              size: 34,
              shadows: [Shadow(offset: Offset(0, -1.4), color: Colors.black54)],
            ),
          ),
        ),
        'vellum+strip' => const Vellum(
          child: Center(
            child: SizedBox(
              width: 220,
              height: 56,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.all(Radius.circular(9)),
                  boxShadow: [
                    BoxShadow(
                      color: Color(0x59301A08),
                      blurRadius: 10,
                      offset: Offset(0, 5),
                    ),
                  ],
                ),
                child: DecoratedBox(
                  decoration: ShapeDecoration(color: Hue.ink, shape: HandCut()),
                ),
              ),
            ),
          ),
        ),
        'vellum+press' => Vellum(
          child: Center(
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 200),
              opacity: 1,
              child: Press(onTap: () {}, child: const Text('Seal')),
            ),
          ),
        ),
        'unfold+vellum' => const Unfold(
          child: Vellum(child: SizedBox.expand()),
        ),
        'vellum+texts' => Vellum(
          child: Column(
            children: [
              FittedBox(
                child: Text(
                  'Marawder',
                  style: parchmentTheme().textTheme.displayLarge?.copyWith(
                    fontFamily: headline,
                    fontSize: 92,
                  ),
                ),
              ),
              Text('Italic', style: parchmentTheme().textTheme.titleLarge),
              TextButton(onPressed: () {}, child: const Text('Button')),
            ],
          ),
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

void _wax(Canvas canvas, Size s, String part) {
  const r = 34.0, color = Hue.oxblood;
  final at = s.center(Offset.zero);
  final wax = Path();
  for (var i = 0; i <= 72; i++) {
    final a = i / 72 * 2 * math.pi;
    final d =
        r * (0.94 + 0.045 * math.sin(a * 5 + 1) + 0.03 * math.sin(a * 9 + 4));
    final p = at + Offset(math.cos(a), math.sin(a)) * d;
    i == 0 ? wax.moveTo(p.dx, p.dy) : wax.lineTo(p.dx, p.dy);
  }
  final light = Color.lerp(color, Colors.white, 0.28)!;
  final dark = Color.lerp(color, Colors.black, 0.45)!;
  final fill = Paint()
    ..shader = ui.Gradient.radial(
      at.translate(-r * 0.35, -r * 0.45),
      r * 1.7,
      [light, color, dark],
      const [0, 0.42, 1],
    );
  if (part == 'wax-shadow') {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCircle(center: at.translate(0, r * 0.07), radius: r * 0.94),
        const Radius.circular(r * 0.94),
      ),
      shade(r * 0.1, alpha: 0.4, color: Colors.black),
    );
  }
  if (part == 'wax-path') canvas.drawPath(wax, fill);
  if (part == 'wax-arcs') {
    canvas
      ..drawCircle(at, r * 0.68, Paint()..color = dark.withValues(alpha: 0.35))
      ..drawArc(
        Rect.fromCircle(center: at, radius: r * 0.7),
        math.pi * 0.95,
        math.pi * 0.8,
        false,
        nib(r * 0.05, color: dark, alpha: 0.7),
      );
  }
  // Without a gradient on an uneven path.
  if (part == 'wax-other') {
    canvas
      ..drawPath(wax, Paint()..color = color)
      ..drawCircle(at, r * 0.88, fill);
  }
}
