import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'ink.dart';
import 'theme.dart';

/// Hangs from its top edge and swings when the page moves under it.
class Swing extends StatefulWidget {
  const Swing({
    super.key,
    required this.child,
    this.loose = 1,
    this.limit = 0.22,
    this.pivot = Alignment.topCenter,
  });

  final Widget child;

  /// 0 is glued to the page.
  final double loose;

  /// The widest angle.
  final double limit;
  final Alignment pivot;

  @override
  State<Swing> createState() => _SwingState();
}

class _SwingState extends State<Swing> with SingleTickerProviderStateMixin {
  final _angle = ValueNotifier(0.0);
  late final Ticker _ticker = createTicker(_step);
  ScrollPosition? _page;
  double _speed = 0, _seen = 0;
  Duration _last = Duration.zero;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _page?.removeListener(_moved);
    _page = still(context) ? null : Scrollable.maybeOf(context)?.position;
    _page?.addListener(_moved);
    _seen = _page?.pixels ?? 0;
  }

  void _moved() {
    final page = _page!;
    // The page pulls it along, one way then the other.
    _speed += (page.pixels - _seen).clamp(-40, 40) * 0.022 * widget.loose;
    _seen = page.pixels;
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _step(Duration now) {
    final dt = math.min((now - _last).inMicroseconds / 1e6, 0.032);
    _last = now;
    _speed += (-95 * _angle.value - 4.2 * _speed) * dt;
    _angle.value = (_angle.value + _speed * dt).clamp(
      -widget.limit,
      widget.limit,
    );
    if (_angle.value.abs() < 0.0004 && _speed.abs() < 0.004) {
      _angle.value = _speed = 0;
      _ticker.stop();
    }
  }

  @override
  void dispose() {
    _page?.removeListener(_moved);
    _ticker.dispose();
    _angle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: _angle,
    child: widget.child,
    builder: (_, angle, child) =>
        Transform.rotate(angle: angle, alignment: widget.pivot, child: child),
  );
}

/// Builds with the distance between the page and the place where it rests on
/// this: 0 when it does, 1 or -1 when it is [step] pixels away or more.
class Near extends StatefulWidget {
  const Near({
    super.key,
    required this.rest,
    required this.step,
    required this.builder,
  });

  final double Function(ScrollMetrics page) rest;
  final double step;
  final Widget Function(BuildContext context, double phase) builder;

  @override
  State<Near> createState() => _NearState();
}

class _NearState extends State<Near> {
  final _phase = ValueNotifier(0.0);
  ScrollPosition? _page;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _page?.removeListener(_moved);
    _page = still(context) ? null : Scrollable.maybeOf(context)?.position;
    _page?.addListener(_moved);
    // The page is not measured yet.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _moved();
    });
  }

  void _moved() {
    final page = _page;
    if (page == null || !page.hasContentDimensions) return;
    _phase.value = ((widget.rest(page) - page.pixels) / widget.step).clamp(
      -1,
      1,
    );
  }

  @override
  void dispose() {
    _page?.removeListener(_moved);
    _phase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: _phase,
    builder: (context, phase, _) => widget.builder(context, phase),
  );
}

/// Runs from 0 to 1 again and again; stays at 0 with reduced motion.
class Forever extends StatefulWidget {
  const Forever({super.key, required this.every, required this.builder});

  final Duration every;
  final Widget Function(BuildContext context, Animation<double> t) builder;

  @override
  State<Forever> createState() => _ForeverState();
}

class _ForeverState extends State<Forever> with SingleTickerProviderStateMixin {
  late final _play = AnimationController(vsync: this, duration: widget.every);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (still(context)) {
      _play.value = 0;
    } else if (!_play.isAnimating) {
      _play.repeat();
    }
  }

  @override
  void dispose() {
    _play.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _play);
}

/// Golden dust in the light of the candle.
class Dust extends StatelessWidget {
  const Dust({super.key});

  @override
  Widget build(BuildContext context) => plain || still(context)
      ? const SizedBox.shrink()
      : IgnorePointer(
          child: RepaintBoundary(
            child: Forever(
              every: const Duration(seconds: 24),
              builder: (_, t) =>
                  CustomPaint(size: Size.infinite, painter: _DustPainter(t)),
            ),
          ),
        );
}

class _DustPainter extends CustomPainter {
  _DustPainter(this.t) : super(repaint: t);

  final Animation<double> t;

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.Random(11);
    for (var i = 0; i < 22; i++) {
      // Whole turns only: the loop shows no seam.
      final rise = 1 + r.nextInt(2), sway = 1 + r.nextInt(3);
      final x0 = r.nextDouble(), y0 = r.nextDouble(), big = r.nextDouble();
      final y = 1 - (y0 + t.value * rise) % 1.0;
      final x = x0 + 0.05 * math.sin((t.value * sway + y0) * 2 * math.pi);
      final blink = 0.5 + 0.5 * math.sin((t.value * (4 + i % 5) + x0) * 6.2832);
      canvas.drawCircle(
        Offset(x * size.width, y * size.height),
        0.8 + 1.7 * big,
        Paint()
          ..color = Color.lerp(
            const Color(0xFFFFF3CC),
            Hue.gold,
            big,
          )!.withValues(alpha: (0.18 + 0.6 * blink) * math.sin(y * math.pi)),
      );
    }
  }

  @override
  bool shouldRepaint(_DustPainter old) => old.t != t;
}
