import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'ink.dart';
import 'theme.dart';

/// The candle stays where it is while the phone turns: what is glossy, wax,
/// gold or photo paper, answers. With a mouse, the light follows it.
abstract final class Light {
  /// How far the light moved from its usual place, from -1 to 1 on each axis.
  static final lean = ValueNotifier(Offset.zero);

  static const _sensor = EventChannel('marawder/lean');
  static StreamSubscription<Object?>? _feed;

  static Offset? _rest;
  static Offset _shown = Offset.zero;

  static void listen(bool on) {
    if (!Platform.isAndroid || on == (_feed != null)) return;
    if (!on) {
      unawaited(_feed!.cancel());
      _feed = null;
      _rest = null;
      return;
    }
    _feed = _sensor.receiveBroadcastStream().listen((e) {
      final g = e! as Float64List;
      tilt(Offset(g[0], g[1]));
    }, onError: (_) {});
  }

  /// [pull] is the share of gravity along the two sides of the screen. There
  /// is no right way to hold a phone: the usual place of the light drifts
  /// towards the way it is held.
  static void tilt(Offset pull) {
    final rest = _rest ??= pull;
    _rest = Offset.lerp(rest, pull, 0.006);
    final to = (pull - rest) * 2.6;
    _show(Offset.lerp(_shown, Offset(_soft(to.dx), _soft(to.dy)), 0.22)!);
  }

  static void point(Offset at, Size screen) => _show(
    Offset(
      _soft((at.dx / screen.width - 0.5) * 1.5),
      _soft((at.dy / screen.height - 0.5) * 1.5),
    ),
  );

  static void dim() => _show(Offset.zero);

  static double _soft(double v) => v / math.sqrt(1 + v * v);

  static void _show(Offset v) {
    _shown = v;
    // The hand always shakes a little: nothing is drawn again for that.
    if ((v - lean.value).distance > 0.012) lean.value = v;
  }
}

/// Feeds [Light] while the app is looked at.
class Candle extends StatefulWidget {
  const Candle({super.key, required this.child});

  final Widget child;

  @override
  State<Candle> createState() => _CandleState();
}

class _CandleState extends State<Candle> with WidgetsBindingObserver {
  bool _seen = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _seen = state == AppLifecycleState.resumed;
    _follow();
  }

  void _follow() {
    final on = _seen && !still(context);
    Light.listen(on);
    if (!on) Light.dim();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _follow();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    Light.listen(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    opaque: false,
    onHover: (e) {
      if (!still(context)) Light.point(e.position, MediaQuery.sizeOf(context));
    },
    child: widget.child,
  );
}

/// The shine of photo paper, and what years in a pocket left on it: scratches
/// that show only when the light runs across them, no two photos alike.
class Gloss extends StatelessWidget {
  const Gloss({
    super.key,
    required this.seed,
    this.shine = 1,
    this.worn = 1,
    this.child,
  });

  final int seed;

  /// 0 is mat, 1 is glossy.
  final double shine;

  /// 0 is new.
  final double worn;
  final Widget? child;

  @override
  Widget build(BuildContext context) => plain
      ? child ?? const SizedBox.shrink()
      : CustomPaint(
          foregroundPainter: GlossPainter(seed, shine, worn),
          child: child,
        );
}

class GlossPainter extends CustomPainter {
  GlossPainter(this.seed, this.shine, this.worn) : super(repaint: Light.lean);

  final int seed;
  final double shine, worn;

  /// Middle, direction, length, bend and depth, for a photo of width 1.
  late final List<(Offset, double, double, double, double)> _scratches = () {
    final r = math.Random(seed);
    // Some were loved more than others.
    final n = (worn * (2 + r.nextInt(9))).round();
    final way = r.nextDouble() * math.pi;
    return [
      for (var i = 0; i < n; i++)
        (
          Offset(r.nextDouble(), r.nextDouble()),
          // Most go the way it slid in the box, a few do not.
          i % 4 == 0
              ? r.nextDouble() * math.pi
              : way + (r.nextDouble() - 0.5) * 0.5,
          0.06 + 0.5 * math.pow(r.nextDouble(), 2.4),
          (r.nextDouble() - 0.5) * 0.12,
          0.35 + 0.65 * r.nextDouble(),
        ),
    ];
  }();

  late final double _bias = (math.Random(seed ^ 77).nextDouble() - 0.5) * 0.5;

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size, lean = Light.lean.value;
    // Where the candle is mirrored on the paper.
    final spot = Offset(
      size.width * (0.2 + _bias * 0.4 + lean.dx * 0.9),
      size.height * (0.12 + lean.dy * 0.9),
    );
    canvas
      ..save()
      ..clipRect(all);
    // A window: two bands of light, across the paper.
    final along = Offset(size.longestSide * 0.42, size.longestSide * 0.3);
    canvas
      ..drawRect(
        all,
        Paint()
          ..blendMode = BlendMode.screen
          ..shader = ui.Gradient.linear(
            spot - along,
            spot + along,
            [
              const Color(0x00FFF4DC),
              const Color(0xFFFFF4DC).withValues(alpha: 0.24 * shine),
              const Color(0xFFFFF4DC).withValues(alpha: 0.07 * shine),
              const Color(0xFFFFF4DC).withValues(alpha: 0.32 * shine),
              const Color(0x00FFF4DC),
            ],
            const [0, 0.34, 0.46, 0.6, 1],
          ),
      )
      ..drawRect(
        all,
        Paint()
          ..blendMode = BlendMode.screen
          ..shader = ui.Gradient.radial(spot, size.longestSide * 0.55, [
            const Color(0xFFFFE9BE).withValues(alpha: 0.22 * shine),
            const Color(0x00FFE9BE),
          ]),
      );
    final w = size.width;
    for (final (at, way, length, bend, depth) in _scratches) {
      final mid = Offset(at.dx * w, at.dy * size.height);
      final to = spot - mid;
      final near = 1 / (1 + math.pow(to.distance / (w * 0.42), 2));
      // Bright when the light runs across it, gone when it runs along.
      final across = math.sin(to.direction - way).abs();
      final a = depth * (0.05 + 0.6 * near * across * across);
      final half = Offset.fromDirection(way, w * length / 2);
      final belly =
          mid + Offset.fromDirection(way + math.pi / 2, w * length * bend);
      final p0 = mid - half, p2 = mid + half;
      final path = Path()
        ..moveTo(p0.dx, p0.dy)
        ..quadraticBezierTo(belly.dx, belly.dy, p2.dx, p2.dy);
      canvas
        ..drawPath(
          path.shift(const Offset(0.5, 0.7)),
          nib(0.7, color: const Color(0xFF1A0D04), alpha: a * 0.5),
        )
        ..drawPath(path, nib(0.75, color: const Color(0xFFFFF8EA), alpha: a));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(GlossPainter old) =>
      old.seed != seed || old.shine != shine || old.worn != worn;
}
