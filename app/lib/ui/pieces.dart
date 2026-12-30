import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'ease.dart';
import 'ink.dart';
import 'theme.dart';
import 'touch.dart';
import 'wax.dart';
import 'sign.dart';
import 'penned.dart';
import 'paper.dart';
import 'flights.dart';

/// The one thing to do on a screen: a wax seal, and the strip of ink that runs
/// out of it.
class SealButton extends StatefulWidget {
  const SealButton({
    super.key,
    required this.label,
    required this.emblem,
    required this.onTap,
    this.color = Hue.oxblood,
  });

  final String label;
  final Emblem emblem;
  final VoidCallback? onTap;
  final Color color;

  @override
  State<SealButton> createState() => _SealButtonState();
}

class _SealButtonState extends State<SealButton> {
  bool _down = false;

  void _press(bool down) {
    if (widget.onTap != null) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    duration: const Duration(milliseconds: 200),
    opacity: widget.onTap == null ? 0.5 : 1,
    child: Listener(
      onPointerDown: (_) => _press(true),
      onPointerUp: (_) => _press(false),
      onPointerCancel: (_) => _press(false),
      child: Press(
        onTap: widget.onTap == null
            ? null
            : () {
                feel(Feel.stamp);
                widget.onTap!();
              },
        child: SizedBox(
          height: 74,
          child: Once(
            delay: const Duration(milliseconds: 260),
            duration: const Duration(milliseconds: 900),
            curve: Curves.linear,
            builder: (context, t) {
              final drop = Ease.settle.transform((t / 0.4).clamp(0, 1));
              final run = Ease.out.transform(((t - 0.3) / 0.7).clamp(0, 1));
              return Stack(
                alignment: Alignment.centerLeft,
                children: [
                  Positioned.fill(
                    left: 30,
                    top: 9,
                    bottom: 9,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: math.max(run, 0.02),
                        heightFactor: 1,
                        child: const Scrap(
                          stock: Stock.ink,
                          seed: 9,
                          child: SizedBox.expand(),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: 84, right: 22),
                    child: Center(
                      child: Opacity(
                        opacity: ((run - 0.35) / 0.65).clamp(0, 1),
                        child: Transform.translate(
                          offset: Offset(-18 * (1 - run), 0),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Penned(
                              widget.label,
                              style: TextStyle(
                                fontFamily: titleFont,
                                fontSize: 23,
                                color: Hue.sheet,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Opacity(
                    opacity: (t / 0.2).clamp(0, 1),
                    child: Transform.scale(
                      scale: 1.7 - 0.7 * drop,
                      child: LiveSeal(
                        size: 74,
                        color: widget.color,
                        emblem: widget.emblem,
                        seed: 8,
                        down: _down,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
}

/// A slip of paper with something to know.
class Slip extends StatelessWidget {
  const Slip({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) => Scrap(
    stock: Stock.paper,
    seed: 31,
    child: Padding(
      padding: padding ?? const EdgeInsets.fromLTRB(16, 6, 8, 6),
      child: child,
    ),
  );
}

/// Two strokes of a pen.
Path crossPath(Rect r) => Path()
  ..moveTo(r.left, r.top + r.height * 0.04)
  ..quadraticBezierTo(
    r.center.dx - r.width * 0.06,
    r.center.dy + r.height * 0.05,
    r.right,
    r.bottom,
  )
  ..moveTo(r.right - r.width * 0.03, r.top)
  ..quadraticBezierTo(
    r.center.dx + r.width * 0.08,
    r.center.dy + r.height * 0.02,
    r.left + r.width * 0.04,
    r.bottom - r.height * 0.02,
  );

/// Draws the first stroke, then the second.
void cross(Canvas canvas, Rect rect, double part, Paint paint) {
  var i = 0;
  for (final m in crossPath(rect).computeMetrics()) {
    final p = (part * 2 - i++).clamp(0.0, 1.0);
    if (p > 0) canvas.drawPath(m.extractPath(0, m.length * p), paint);
  }
}

class Cross extends StatelessWidget {
  const Cross({
    super.key,
    this.part = 1,
    this.size = 24,
    this.color = Hue.oxblood,
    this.width,
  });

  final double part, size;
  final double? width;
  final Color color;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _CrossPainter(part, color, width ?? size * 0.16),
  );
}

class _CrossPainter extends CustomPainter {
  const _CrossPainter(this.part, this.color, this.width);

  final double part, width;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) => cross(
    canvas,
    (Offset.zero & size).deflate(width / 2),
    part,
    nib(width, color: color),
  );

  @override
  bool shouldRepaint(_CrossPainter old) =>
      old.part != part || old.color != color || old.width != width;
}

/// How far one has walked towards the cross.
class TrailProgress extends StatelessWidget {
  const TrailProgress(
    this.value, {
    super.key,
    required this.label,
    this.color = Hue.ink,
    this.goal = Hue.oxblood,
    this.height = 34,
  });

  final double value, height;
  final String label;
  final Color color, goal;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    child: TweenAnimationBuilder(
      tween: Tween(end: value),
      duration: Duration(milliseconds: still(context) ? 0 : 520),
      curve: Ease.out,
      builder: (context, v, _) => CustomPaint(
        size: Size(double.infinity, height),
        painter: _ProgressPainter(v, color, goal),
      ),
    ),
  );
}

class _ProgressPainter extends CustomPainter {
  const _ProgressPainter(this.value, this.color, this.goal);

  final double value;
  final Color color, goal;

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height, end = size.width - 24;
    final path = Path()..moveTo(6, h / 2);
    for (var x = 0.0; x < end - 6; x += 4) {
      path.lineTo(6 + x, h / 2 + math.sin(x / 46) * h * 0.13);
    }
    final m = path.computeMetrics().first;
    for (var d = m.length * value + 8; d < m.length - 8; d += 13) {
      canvas.drawPath(
        m.extractPath(d, math.min(d + 6, m.length)),
        nib(1.8, color: goal, alpha: 0.75),
      );
    }
    walk(canvas, path, value, stride: 13, size: 0.8, color: color);
    cross(
      canvas,
      Rect.fromCenter(
        center: Offset(size.width - 11, h / 2),
        width: 15,
        height: 15,
      ),
      1,
      nib(3.2, color: goal),
    );
  }

  @override
  bool shouldRepaint(_ProgressPainter old) =>
      old.value != value || old.color != color;
}

/// A blank map unfolds in three panels, then the ink of [child] shows up.
class Unfold extends StatefulWidget {
  const Unfold({super.key, required this.child});

  final Widget child;

  @override
  State<Unfold> createState() => _UnfoldState();
}

class _UnfoldState extends State<Unfold> with SingleTickerProviderStateMixin {
  /// The map is sealed once: the splash screen of Android shows the same seal
  /// at the same place.
  static bool _broken = false;
  final bool _sealed = !_broken;

  late final _play = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: _sealed ? 1850 : 1250),
  );

  /// The part of the time it takes to break the seal.
  late final double _wait = _sealed ? 0.24 : 0;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _broken = true;
    if (still(context)) {
      _play.value = 1;
    } else {
      _open();
    }
  }

  Future<void> _open() async {
    if (_sealed) {
      unawaited(_play.forward());
      await Future<void>.delayed(const Duration(milliseconds: 260));
      if (!mounted) return;
      feel(Feel.stamp);
      puff(
        context,
        Rect.fromCircle(
          center: MediaQuery.sizeOf(context).center(Offset.zero),
          radius: 44,
        ),
        color: const Color(0xFFB4453A),
        n: 46,
      );
      await Future<void>.delayed(const Duration(milliseconds: 240));
      if (mounted) feel(Feel.unfold);
    } else {
      feel(Feel.unfold);
      unawaited(_play.forward());
    }
  }

  @override
  void dispose() {
    _play.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      widget.child,
      IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(painter: _FoldPainter(_play, _wait)),
        ),
      ),
      if (_sealed)
        IgnorePointer(
          child: AnimatedBuilder(
            animation: _play,
            builder: (_, _) => _play.value > _wait * 1.9
                ? const SizedBox.shrink()
                : _Break((_play.value / (_wait * 1.9)).clamp(0, 1)),
          ),
        ),
    ],
  );
}

/// The seal gives way in two halves.
class _Break extends StatelessWidget {
  const _Break(this.t);

  final double t;

  /// As in res/drawable/splash_seal.xml.
  static const size = 120.0;

  @override
  Widget build(BuildContext context) {
    // It holds, trembles, and lets go.
    final shake = t > 0.12 && t < 0.3 ? math.sin(t * 160) * 1.6 : 0.0;
    final go = Ease.out.transform(((t - 0.28) / 0.72).clamp(0, 1));
    const seal = Seal(
      size: size,
      color: Hue.oxblood,
      emblem: Emblem.prints,
      seed: 14,
    );
    return Center(
      child: Transform.translate(
        offset: Offset(shake, 0),
        child: go == 0
            ? seal
            : Opacity(
                opacity: (1 - (go - 0.55) / 0.45).clamp(0, 1),
                child: Stack(
                  children: [
                    for (final side in const [-1.0, 1.0])
                      Transform.translate(
                        offset: Offset(side * 74 * go, 90 * go * go),
                        child: Transform.rotate(
                          angle: side * 0.75 * go,
                          child: ClipPath(clipper: _Half(side), child: seal),
                        ),
                      ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _Half extends CustomClipper<Path> {
  const _Half(this.side);

  final double side;

  @override
  Path getClip(Size size) {
    final x = size.width / 2, edge = side < 0 ? -30.0 : size.width + 30;
    final path = Path()..moveTo(x + 6, -30);
    rip(
      path,
      Offset(x + 6, -30),
      Offset(x - 5, size.height + 30),
      math.Random(3),
      3,
    );
    return path
      ..lineTo(edge, size.height + 30)
      ..lineTo(edge, -30)
      ..close();
  }

  @override
  bool shouldReclip(_Half old) => false;
}

class _FoldPainter extends CustomPainter {
  _FoldPainter(this.play, this.wait)
    : super(repaint: Listenable.merge([play, vellumReady]));

  final Animation<double> play;
  final double wait;

  @override
  void paint(Canvas canvas, Size size) {
    if (play.isCompleted) return;
    final now = ((play.value - wait) / (1 - wait)).clamp(0.0, 1.0);
    double phase(double from, double to) =>
        Ease.move.transform(((now - from) / (to - from)).clamp(0, 1));
    final all = Offset.zero & size;
    final right = phase(0.02, 0.56), left = phase(0.2, 0.74);
    final ink = phase(0.7, 1);
    final near = 0.8 + 0.2 * phase(0.06, 0.74);
    final w = size.width / 3, h = size.height;
    if (ink > 0) {
      canvas.saveLayer(all, Paint()..color = Color.fromRGBO(0, 0, 0, 1 - ink));
    } else {
      canvas.save();
    }
    canvas
      ..clipRect(all)
      ..drawRect(all, Paint()..color = const Color(0xFF170D06))
      ..translate(size.width / 2, h / 2)
      ..scale(near);
    void panel(int i, double open) {
      final angle = (1 - open) * math.pi;
      final hinge = i == 0 ? -w / 2 : w / 2;
      final out = i == 0 ? -1.0 : 1.0;
      final m = Matrix4.identity()
        ..setEntry(3, 2, 0.0007)
        ..translateByDouble(hinge, 0, 0, 1)
        ..rotateY(i == 1 ? 0 : angle * out);
      final rect = Rect.fromLTWH(i == 2 ? 0 : -w, -h / 2, w, h);
      canvas
        ..save()
        ..transform(m.storage);
      if (angle > math.pi / 2 && i != 1) {
        // The back of the map: the same paper, that hands made darker.
        canvas
          ..save()
          ..clipRect(rect)
          ..translate(rect.left - i * w, rect.top);
        paintVellum(canvas, size);
        canvas
          ..restore()
          ..drawRect(
            rect,
            Paint()
              ..blendMode = BlendMode.multiply
              ..shader = ui.Gradient.linear(rect.topLeft, rect.topRight, const [
                Color(0xFFB99A70),
                Color(0xFFE2CBA2),
              ]),
          );
        if (i == 0) _cover(canvas, rect);
      } else {
        canvas
          ..save()
          // Hides the seam between two panels.
          ..clipRect(rect.inflate(0.3))
          ..translate(rect.left - i * w, rect.top);
        paintVellum(canvas, size);
        canvas.restore();
        if (i != 1) {
          canvas.drawRect(
            rect,
            Paint()..color = Hue.ink.withValues(alpha: 0.55 * (1 - open)),
          );
        }
      }
      canvas.restore();
    }

    panel(1, 1);
    // The left panel was folded last: it lies above the right one.
    panel(2, right);
    panel(0, left);
    canvas.restore();
  }

  static final _title = TextPainter(
    text: const TextSpan(
      text: 'Marawder',
      style: TextStyle(fontFamily: headline, fontSize: 60, color: Hue.ink),
    ),
    textDirection: TextDirection.ltr,
  );

  /// What the folded map shows. Panel seen from behind: drawn mirrored.
  void _cover(Canvas canvas, Rect rect) {
    canvas
      ..save()
      ..translate(rect.center.dx, rect.center.dy)
      ..scale(-1, 1);
    final w = rect.width, h = rect.height;
    final ink = nib(1.3, alpha: 0.75), thin = nib(0.7, alpha: 0.55);
    for (final (inset, pen) in [(9.0, ink), (13.0, thin)]) {
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset.zero,
          width: w - inset * 2,
          height: h - inset * 2,
        ),
        pen,
      );
    }
    _title.layout();
    canvas
      ..save()
      ..translate(0, -h * 0.29)
      ..scale((w - 44) / _title.width);
    _title.paint(canvas, Offset(-_title.width / 2, -_title.height / 2));
    canvas
      ..restore()
      ..translate(0, h * 0.29);
    // A compass rose.
    final r = math.min(w * 0.3, 60.0);
    for (final (turn, long) in [(math.pi / 4, 0.62), (0.0, 1.0)]) {
      for (var k = 0; k < 4; k++) {
        final a = turn + k * math.pi / 2;
        final tip = Offset.fromDirection(a, r * long);
        for (final side in const [-1, 1]) {
          final leg = Path()
            ..addPolygon([
              Offset.zero,
              Offset.fromDirection(a + side * math.pi / 4, r * long * 0.2),
              tip,
            ], true);
          canvas.drawPath(leg, thin);
          if (side > 0) {
            canvas.drawPath(
              leg,
              Paint()..color = Hue.ink.withValues(alpha: 0.7),
            );
          }
        }
      }
    }
    canvas
      ..drawCircle(Offset.zero, r * 0.72, thin)
      ..restore();
  }

  @override
  bool shouldRepaint(_FoldPainter old) => old.play != play;
}

/// More, for those who ask.
class More extends StatefulWidget {
  const More({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  State<More> createState() => _MoreState();
}

class _MoreState extends State<More> {
  bool _open = false;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Press(
        depth: 0.02,
        onTap: () => setState(() => _open = !_open),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              Text(
                widget.title,
                style: const TextStyle(fontSize: 18, color: Hue.soft),
              ),
              AnimatedRotation(
                turns: _open ? 0.5 : 0,
                duration: const Duration(milliseconds: 260),
                curve: Ease.settle,
                child: const Sign(Signs.down, size: 18, color: Hue.soft),
              ),
            ],
          ),
        ),
      ),
      Reveal(_open ? widget.child : null),
    ],
  );
}

/// Makes room for its child, or closes on it.
class Reveal extends StatelessWidget {
  const Reveal(this.child, {super.key});

  final Widget? child;

  @override
  Widget build(BuildContext context) => AnimatedSize(
    duration: Duration(milliseconds: still(context) ? 1 : 300),
    curve: Ease.out,
    alignment: Alignment.topCenter,
    child: AnimatedSwitcher(
      duration: Duration(milliseconds: still(context) ? 0 : 220),
      layoutBuilder: (current, _) =>
          current ?? const SizedBox(width: double.infinity),
      child: child == null
          ? const SizedBox(width: double.infinity)
          : SizedBox(width: double.infinity, child: child),
    ),
  );
}
