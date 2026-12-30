import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'ink.dart';
import 'theme.dart';

/// A wax seal: verdigris for a kept photo, red for a call to act.
class Seal extends StatelessWidget {
  const Seal({
    super.key,
    this.size = 44,
    this.color = Hue.moss,
    this.emblem = Emblem.check,
    this.light = candle,
    this.press = 1,
    this.seed = 3,
  });

  /// Where the light usually comes from.
  static const candle = Offset(-0.55, -0.75);

  final double size, press, seed;
  final Color color;
  final Emblem emblem;
  final Offset light;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _SealPainter(this));
}

class _SealPainter extends CustomPainter {
  _SealPainter(this.seal) : super(repaint: _Wax.ready);

  final Seal seal;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide / 2, at = size.center(Offset.zero);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCircle(center: at.translate(0, r * 0.1), radius: r * 0.84),
        Radius.circular(r * 0.84),
      ),
      shade(r * 0.12, alpha: 0.5, color: const Color(0xFF1C0D03)),
    );
    final shader = _Wax.shader;
    if (shader == null) {
      canvas.drawCircle(at, r * 0.86, Paint()..color = seal.color);
      return;
    }
    final c = seal.color;
    shader
      ..setFloat(0, r * 2)
      ..setFloat(1, r * 2)
      ..setFloat(2, c.r)
      ..setFloat(3, c.g)
      ..setFloat(4, c.b)
      ..setFloat(5, seal.light.dx)
      ..setFloat(6, seal.light.dy)
      ..setFloat(7, seal.seed)
      ..setFloat(8, 1)
      ..setFloat(9, seal.press)
      ..setImageSampler(0, _Wax.stamp(seal.emblem));
    canvas
      ..save()
      ..translate(at.dx - r, at.dy - r)
      ..drawRect(Rect.fromLTWH(0, 0, r * 2, r * 2), Paint()..shader = shader)
      ..restore();
  }

  @override
  bool shouldRepaint(_SealPainter old) =>
      old.seal.color != seal.color ||
      old.seal.emblem != seal.emblem ||
      old.seal.light != seal.light ||
      old.seal.press != seal.press ||
      old.seal.seed != seal.seed;
}

abstract final class _Wax {
  static ui.FragmentShader? _shader;
  static final ready = ValueNotifier(false);
  static bool _asked = false;
  static final _stamps = <Emblem, ui.Image>{};

  static ui.FragmentShader? get shader {
    if (!_asked) {
      _asked = true;
      unawaited(
        ui.FragmentProgram.fromAsset('shaders/wax.frag').then((p) {
          _shader = p.fragmentShader();
          ready.value = true;
        }, onError: (_) {}),
      );
    }
    return _shader;
  }

  /// The emblem with soft sides, for the light to catch.
  static ui.Image stamp(Emblem emblem) => _stamps[emblem] ??= () {
    const side = 160.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..saveLayer(
        null,
        Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: 2.4, sigmaY: 2.4),
      );
    _engrave(canvas, emblem);
    canvas.restore();
    return recorder.endRecording().toImageSync(side.toInt(), side.toInt());
  }();
}

/// What a stamp leaves in the wax.
enum Emblem { none, check, key, photos, prints, scan }

/// On a square of 160.
void _engrave(Canvas canvas, Emblem emblem) {
  final fill = Paint()..color = Colors.white;
  final line = nib(12, color: Colors.white);
  switch (emblem) {
    case Emblem.none:
      break;
    case Emblem.check:
      // One stroke of a wide pen.
      canvas.drawPath(
        Path()
          ..moveTo(26, 80)
          ..quadraticBezierTo(48, 72, 66, 102)
          ..quadraticBezierTo(92, 52, 138, 26)
          ..quadraticBezierTo(100, 74, 74, 136)
          ..quadraticBezierTo(54, 100, 26, 80),
        fill,
      );
    case Emblem.key:
      canvas
        ..translate(80, 80)
        ..rotate(-math.pi / 4)
        ..translate(-80, -80);
      for (final c in const [Offset(28, 80), Offset(46, 62), Offset(46, 98)]) {
        canvas.drawCircle(c, 12, nib(10, color: Colors.white));
      }
      canvas
        ..drawLine(const Offset(56, 80), const Offset(146, 80), line)
        ..drawLine(const Offset(140, 80), const Offset(140, 106), line)
        ..drawLine(const Offset(118, 80), const Offset(118, 100), line)
        ..drawLine(const Offset(70, 70), const Offset(70, 90), line);
    case Emblem.photos:
      canvas
        ..translate(80, 80)
        ..rotate(-0.1)
        ..translate(-80, -80)
        ..drawRRect(
          RRect.fromLTRBR(20, 34, 140, 126, const Radius.circular(8)),
          nib(10, color: Colors.white),
        )
        ..drawCircle(const Offset(106, 60), 10, fill)
        ..drawPath(
          Path()
            ..moveTo(32, 114)
            ..lineTo(66, 62)
            ..lineTo(88, 94)
            ..lineTo(100, 80)
            ..lineTo(128, 114)
            ..close(),
          fill,
        );
    case Emblem.prints:
      footprint(
        canvas,
        const Offset(52, 98),
        0.22,
        true,
        1,
        size: 5.6,
        color: Colors.white,
      );
      footprint(
        canvas,
        const Offset(106, 64),
        0.22,
        false,
        1,
        size: 5.6,
        color: Colors.white,
      );
    case Emblem.scan:
      for (var i = 0; i < 4; i++) {
        canvas
          ..save()
          ..translate(80, 80)
          ..rotate(i * math.pi / 2)
          ..drawPath(
            Path()
              ..moveTo(-52, -24)
              ..lineTo(-52, -52)
              ..lineTo(-24, -52),
            line,
          );
        if (i != 2) {
          canvas.drawRRect(
            RRect.fromLTRBR(-32, -32, -8, -8, const Radius.circular(4)),
            fill,
          );
        } else {
          canvas.drawCircle(const Offset(-18, -18), 7, fill);
        }
        canvas.restore();
      }
  }
}

/// A seal in the light of a candle: a gleam runs over it now and then, and the
/// wax gives way under the finger.
class LiveSeal extends StatefulWidget {
  const LiveSeal({
    super.key,
    this.size = 68,
    this.color = Hue.moss,
    this.emblem = Emblem.check,
    this.down = false,
    this.seed = 3,
  });

  final double size, seed;
  final Color color;
  final Emblem emblem;
  final bool down;

  @override
  State<LiveSeal> createState() => _LiveSealState();
}

class _LiveSealState extends State<LiveSeal>
    with SingleTickerProviderStateMixin {
  late final _gleam = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );
  Timer? _next;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _next?.cancel();
    if (still(context)) {
      _gleam.value = 0;
    } else {
      _rest();
    }
  }

  /// Between two gleams nothing is drawn: a photo may be looked at for long.
  void _rest() {
    _next?.cancel();
    _next = Timer(const Duration(milliseconds: 3800), () async {
      if (TickerMode.valuesOf(context).enabled) await _gleam.forward(from: 0);
      if (mounted) _rest();
    });
  }

  @override
  void dispose() {
    _next?.cancel();
    _gleam.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: TweenAnimationBuilder(
      tween: Tween(end: widget.down ? 1.0 : 0.0),
      duration: Duration(milliseconds: widget.down ? 80 : 420),
      curve: widget.down ? Curves.easeOut : Curves.elasticOut,
      builder: (_, down, _) => AnimatedBuilder(
        animation: _gleam,
        builder: (_, _) {
          // The light goes once around, from the candle and back to it.
          final turn = Curves.easeInOut.transform(_gleam.value);
          final a = Seal.candle.direction + turn * 2 * math.pi;
          final far = Seal.candle.distance * (1 - down * 0.6);
          return Transform.scale(
            scale: 1 - 0.1 * down,
            child: Seal(
              size: widget.size,
              color: widget.color,
              emblem: widget.emblem,
              seed: widget.seed,
              light: Offset.fromDirection(a, far),
            ),
          );
        },
      ),
    ),
  );
}

/// A warm drop that grows with [force], and takes the stamp at 1.
class Stamping extends StatefulWidget {
  const Stamping(
    this.force, {
    super.key,
    this.size = 104,
    this.color = Hue.moss,
    this.stamped = false,
    this.seed = 3,
  });

  final double force, size, seed;
  final Color color;

  /// Was already stamped when it appears.
  final bool stamped;

  @override
  State<Stamping> createState() => _StampingState();
}

class _StampingState extends State<Stamping>
    with SingleTickerProviderStateMixin {
  late final _press = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 460),
    reverseDuration: const Duration(milliseconds: 160),
    value: widget.stamped ? 1 : 0,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _follow();
  }

  @override
  void didUpdateWidget(Stamping old) {
    super.didUpdateWidget(old);
    _follow();
  }

  void _follow() {
    if (still(context)) {
      _press.value = widget.force >= 1 ? 1 : 0;
    } else if (widget.force >= 1) {
      if (_press.value < 1 && _press.status != AnimationStatus.forward) {
        unawaited(_press.forward());
      }
    } else if (_press.value > 0 && _press.status != AnimationStatus.reverse) {
      unawaited(_press.reverse());
    }
  }

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final grown = Curves.easeOut.transform(widget.force.clamp(0, 1));
    return AnimatedBuilder(
      animation: _press,
      builder: (_, _) {
        final t = _press.value;
        // The stamp comes down in the first fifth; then the wax settles.
        final hit = Curves.easeIn.transform((t / 0.2).clamp(0, 1));
        final settle = Curves.elasticOut.transform(
          ((t - 0.2) / 0.8).clamp(0, 1),
        );
        final wide = 1 + 0.24 * hit * (1 - settle);
        return CustomPaint(
          foregroundPainter: SparksPainter(
            ((t - 0.16) / 0.84).clamp(0, 1),
            Color.lerp(widget.color, Colors.white, 0.18)!,
            reach: widget.size * 0.62,
          ),
          child: Transform.scale(
            scale: (0.25 + 0.6 * grown + 0.15 * hit) * wide,
            child: Seal(
              size: widget.size,
              color: widget.color,
              press: hit,
              seed: widget.seed,
              light: Offset.lerp(
                const Offset(0.8, -0.5),
                Seal.candle,
                Curves.easeOut.transform(t),
              )!,
            ),
          ),
        );
      },
    );
  }
}

/// Droplets thrown around, that fall back.
class SparksPainter extends CustomPainter {
  const SparksPainter(this.t, this.color, {required this.reach, this.n = 13});

  final double t, reach;
  final Color color;
  final int n;

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0 || t >= 1) return;
    final at = size.center(Offset.zero), r = math.Random(n);
    final out = Curves.easeOutCubic.transform(t);
    for (var i = 0; i < n; i++) {
      final a = (i + r.nextDouble() * 0.8) / n * 2 * math.pi;
      final far = reach * (0.75 + 0.6 * r.nextDouble());
      final p =
          at +
          Offset(math.cos(a), math.sin(a)) * (reach * 0.55 + far * 0.6 * out) +
          Offset(0, reach * 0.42 * t * t);
      canvas.drawCircle(
        p,
        reach * (0.03 + 0.045 * r.nextDouble()) * (1 - t * t),
        Paint()..color = color.withValues(alpha: 1 - t * t * t),
      );
    }
  }

  @override
  bool shouldRepaint(SparksPainter old) => old.t != t;
}

/// Throws droplets each time [on] becomes true.
class Sparks extends StatefulWidget {
  const Sparks({
    super.key,
    required this.on,
    required this.color,
    required this.child,
    this.reach = 22,
    this.n = 9,
  });

  final bool on;
  final Color color;
  final double reach;
  final int n;
  final Widget child;

  @override
  State<Sparks> createState() => _SparksState();
}

class _SparksState extends State<Sparks> with SingleTickerProviderStateMixin {
  late final _play = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );

  @override
  void didUpdateWidget(Sparks old) {
    super.didUpdateWidget(old);
    if (widget.on && !old.on && !still(context)) {
      unawaited(_play.forward(from: 0));
    }
  }

  @override
  void dispose() {
    _play.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _play,
    child: widget.child,
    builder: (_, child) => CustomPaint(
      foregroundPainter: SparksPainter(
        _play.value,
        widget.color,
        reach: widget.reach,
        n: widget.n,
      ),
      child: child,
    ),
  );
}
