import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'ease.dart';
import 'ink.dart';
import 'life.dart';
import 'paper.dart';
import 'theme.dart';
import 'touch.dart';

// A print that becomes a screen

/// Where a widget is on the screen.
Rect? placeOf(BuildContext context) {
  final box = context.findRenderObject();
  return box is RenderBox && box.hasSize
      ? box.localToGlobal(Offset.zero) & box.size
      : null;
}

/// The print is picked up and comes closer until it is the whole screen; what
/// it holds shows as its image goes. Closing puts it back where it was.
class Growing<T> extends MaterialPageRoute<T> {
  Growing({required super.builder, required this.from, required this.cover});

  final Rect? from;
  final Widget cover;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 640);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 480);

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final from = this.from;
    if (still(context) || from == null) {
      return super.buildTransitions(
        context,
        animation,
        secondaryAnimation,
        child,
      );
    }
    final size = MediaQuery.sizeOf(context);
    return AnimatedBuilder(
      animation: animation,
      child: Under(secondaryAnimation, child: Vellum(child: child)),
      builder: (context, page) {
        final open = animation.value >= 1;
        final t = Ease.move.transform(animation.value);
        // Lifted before it grows: it rises a little on its way.
        final lift = math.sin(math.pi * t) * 26;
        final box = Rect.lerp(from, Offset.zero & size, t)!.translate(0, -lift);
        final scale = box.width / size.width;
        final photo = 1 - const Interval(0.12, 0.6).transform(t);
        return Stack(
          children: [
            if (!open)
              Positioned.fromRect(
                rect: box,
                child: CustomPaint(painter: _Below(t)),
              ),
            Positioned.fill(
              child: ClipPath(
                clipper: open ? null : _TornClip(box, 20 * (1 - t)),
                clipBehavior: open ? Clip.none : Clip.antiAlias,
                child: Transform(
                  transform: Matrix4.identity()
                    ..translateByDouble(
                      open ? 0 : box.left,
                      open ? 0 : box.top,
                      0,
                      1,
                    )
                    ..scaleByDouble(open ? 1 : scale, open ? 1 : scale, 1, 1),
                  child: page,
                ),
              ),
            ),
            if (photo > 0)
              Positioned.fromRect(
                rect: box,
                child: IgnorePointer(
                  child: ClipPath(
                    clipper: _TornClip(Offset.zero & box.size, 20 * (1 - t)),
                    child: Opacity(
                      opacity: photo,
                      // Still the paper print one touched.
                      child: ColoredBox(
                        color: const Color(0xFFFBF3DF),
                        child: Padding(
                          padding: EdgeInsets.all(9 * (1 - t)),
                          child: ClipRect(child: cover),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Steps back into the shade while something else lies above.
class Under extends StatelessWidget {
  const Under(this.above, {super.key, required this.child});

  final Animation<double> above;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: above,
    child: child,
    builder: (_, child) {
      final back = Ease.move.transform(above.value);
      return Stack(
        fit: StackFit.expand,
        children: [
          Transform.scale(scale: 1 + 0.035 * back, child: child),
          if (back > 0)
            IgnorePointer(
              child: ColoredBox(
                color: const Color(0xFF1A0D04).withValues(alpha: 0.4 * back),
              ),
            ),
        ],
      );
    },
  );
}

class _Below extends CustomPainter {
  const _Below(this.t);

  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final high = math.sin(math.pi * t.clamp(0, 1));
    canvas.drawRRect(
      RRect.fromRectXY(
        (Offset.zero & size).deflate(4).shift(Offset(0, 6 + 26 * high)),
        8,
        8,
      ),
      shade(5 + 20 * high, alpha: 0.55),
    );
  }

  @override
  bool shouldRepaint(_Below old) => old.t != t;
}

class _TornClip extends CustomClipper<Path> {
  const _TornClip(this.box, this.size);

  final Rect box;
  final double size;

  @override
  Path getClip(Size _) =>
      size < 1 ? (Path()..addRect(box)) : torn(box, 12, size: size).outline;

  @override
  bool shouldReclip(_TornClip old) => old.box != box || old.size != size;
}

// Dust

/// Dust comes off the edges of what is lifted or thrown.
void puff(
  BuildContext context,
  Rect? around, {
  Color color = const Color(0xFFFFF0CC),
  Offset wind = Offset.zero,
  int n = 34,
}) {
  final over = Overlay.maybeOf(context, rootOverlay: true);
  if (over == null || around == null || plain || still(context)) return;
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _Puff(
      around,
      color: color,
      wind: wind,
      n: n,
      onEnd: () => entry.remove(),
    ),
  );
  over.insert(entry);
}

class _Puff extends StatefulWidget {
  const _Puff(
    this.around, {
    required this.color,
    required this.wind,
    required this.n,
    required this.onEnd,
  });

  final Rect around;
  final Color color;
  final Offset wind;
  final int n;
  final VoidCallback onEnd;

  @override
  State<_Puff> createState() => _PuffState();
}

class _PuffState extends State<_Puff> with SingleTickerProviderStateMixin {
  late final _time = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );

  @override
  void initState() {
    super.initState();
    unawaited(_time.forward().whenComplete(widget.onEnd));
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: _PuffPainter(_time, widget),
      ),
    ),
  );
}

class _PuffPainter extends CustomPainter {
  _PuffPainter(this.time, this.puff)
    : _seed = puff.around.hashCode,
      super(repaint: time);

  final Animation<double> time;
  final _Puff puff;
  final int _seed;

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.Random(_seed), box = puff.around, t = time.value * 1.3;
    final round = box.width + box.height;
    for (var i = 0; i < puff.n; i++) {
      // Somewhere on the edge, going away from the middle.
      final d = r.nextDouble() * round, far = r.nextBool();
      final at = d < box.width
          ? Offset(box.left + d, far ? box.bottom : box.top)
          : Offset(far ? box.right : box.left, box.top + d - box.width);
      final out = at - box.center;
      final speed = 18 + 90 * math.pow(r.nextDouble(), 2);
      final push =
          out / math.max(out.distance, 1) * speed.toDouble() +
          Offset((r.nextDouble() - 0.5) * 50, -14 - 34 * r.nextDouble()) +
          puff.wind * (0.4 + r.nextDouble());
      // The air stops dust at once, then it floats down.
      final gone = (1 - math.exp(-3.4 * t)) / 3.4;
      final p =
          at +
          push * gone * 1.5 +
          Offset(5 * math.sin(t * 3 + i), (7 + 16 * r.nextDouble()) * t * t);
      final life = 0.55 + 0.45 * r.nextDouble();
      final a = (1 - time.value / life).clamp(0.0, 1.0);
      final big = 0.7 + 2.2 * math.pow(r.nextDouble(), 2);
      if (a == 0) continue;
      final paint = Paint()..color = puff.color.withValues(alpha: 0.75 * a * a);
      if (i % 7 == 0) {
        // A fiber of paper, turning.
        final way = Offset.fromDirection(t * 5 + i, 3.2);
        canvas.drawLine(
          p - way,
          p + way,
          nib(0.9, color: puff.color, alpha: 0.8 * a),
        );
      } else {
        canvas
          ..drawCircle(p, big.toDouble(), paint)
          ..drawCircle(
            p,
            big * 2.6,
            Paint()..color = puff.color.withValues(alpha: 0.10 * a),
          );
      }
    }
  }

  @override
  bool shouldRepaint(_PuffPainter old) => false;
}

// A letter that found its own way

/// Now and then, a folded note flaps across the map.
class Birds extends StatelessWidget {
  const Birds({super.key});

  @override
  Widget build(BuildContext context) => plain || still(context)
      ? const SizedBox.shrink()
      : IgnorePointer(
          child: RepaintBoundary(
            child: Forever(
              every: const Duration(seconds: 27),
              builder: (_, t) =>
                  CustomPaint(size: Size.infinite, painter: BirdPainter(t)),
            ),
          ),
        );
}

class BirdPainter extends CustomPainter {
  BirdPainter(this.t) : super(repaint: t);

  final Animation<double> t;

  /// When it comes in and goes out.
  static const _in = 0.22, _out = 0.48;

  Offset _at(double u, Size s) {
    // In from the left, a loop around something it saw, out to the right.
    final x = -0.15 + 1.3 * u + 0.10 * math.sin(u * 2 * math.pi * 1.5);
    final y = 0.62 - 0.42 * u + 0.10 * math.sin(u * 2 * math.pi * 1.2 + 0.8);
    return Offset(x * s.width, y * s.height);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final u = (t.value - _in) / (_out - _in);
    if (u <= 0 || u >= 1) return;
    final at = _at(u, size), way = _at(u + 0.012, size) - at;
    final seconds = u * (_out - _in) * 27;
    // Beats its wings in bursts, and glides between them.
    final effort = 0.5 + 0.5 * math.sin(seconds * 1.7);
    final beat = 0.35 + (0.25 + 0.75 * effort) * math.sin(seconds * 15) * 0.85;
    final tilt = (way.direction * 0.7).clamp(-0.7, 0.7);
    final up = 34 + 10 * math.sin(seconds * 1.1);
    void bird(Offset at, bool shadow) {
      Paint fold(int c) =>
          Paint()..color = shadow ? const Color(0x2E301806) : Color(c);
      canvas
        ..save()
        ..translate(at.dx, at.dy)
        ..rotate(tilt)
        ..scale(shadow ? 0.92 : 1);
      Path poly(List<Offset> p) => Path()..addPolygon(p, true);
      final far = Offset(-9, -22 * beat), near = Offset(-13, -27 * beat);
      canvas
        ..drawPath(
          poly([
            const Offset(8, 0),
            const Offset(-8, 1),
            far + const Offset(5, 0),
          ]),
          fold(0xFFCDB183),
        )
        // The tail, the body and the head are one folded sheet.
        ..drawPath(
          poly(const [Offset(-7, 1), Offset(-25, -7), Offset(-15, 4)]),
          fold(0xFFE3CB9A),
        )
        ..drawPath(
          poly(const [
            Offset(-15, 4),
            Offset(-6, -2),
            Offset(12, -2),
            Offset(4, 7),
          ]),
          fold(0xFFF6E8C5),
        )
        ..drawPath(
          poly(const [
            Offset(10, -2),
            Offset(17, -9),
            Offset(24, -7),
            Offset(15, 0),
          ]),
          fold(0xFFEBD6A8),
        )
        ..drawPath(
          poly([const Offset(9, 0), const Offset(-9, 2), near]),
          fold(beat > 0 ? 0xFFFFF7E0 : 0xFFDCC290),
        );
      if (!shadow) {
        // What is written inside shows through.
        for (final k in const [0.35, 0.5, 0.65]) {
          canvas.drawLine(
            Offset.lerp(const Offset(6, 0), near, k)!,
            Offset.lerp(const Offset(-6, 1), near, k)!,
            nib(0.8, alpha: 0.45),
          );
        }
      }
      canvas.restore();
    }

    bird(at + Offset(12, up), true);
    bird(at, false);
  }

  @override
  bool shouldRepaint(BirdPainter old) => false;
}

/// Opens a shoot from its print on the map.
void openPrint(BuildContext context, WidgetBuilder page, Widget cover) {
  final from = placeOf(context);
  hear('open');
  puff(context, from, color: const Color(0xFFFFF3D4), n: 44);
  unawaited(
    Navigator.push(
      context,
      Growing<void>(from: from, cover: cover, builder: page),
    ),
  );
}
