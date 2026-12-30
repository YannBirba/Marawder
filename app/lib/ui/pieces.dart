import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'ink.dart';
import 'theme.dart';
import 'touch.dart';
import 'wax.dart';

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
              final drop = Curves.easeOutBack.transform((t / 0.4).clamp(0, 1));
              final run = Curves.easeOutCubic.transform(
                ((t - 0.3) / 0.7).clamp(0, 1),
              );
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
                        child: const DecoratedBox(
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
                            decoration: ShapeDecoration(
                              color: Hue.ink,
                              shape: HandCut(),
                            ),
                          ),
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
                            child: Text(
                              widget.label,
                              style: const TextStyle(
                                fontFamily: headline,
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
  Widget build(BuildContext context) => Material(
    color: Hue.sheet.withValues(alpha: 0.85),
    shape: const HandCut(side: BorderSide(color: Hue.line)),
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: padding ?? const EdgeInsets.fromLTRB(16, 6, 6, 6),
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
      curve: Curves.easeOutCubic,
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
  late final _play = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1250),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (still(context)) {
      _play.value = 1;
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
          child: CustomPaint(painter: _FoldPainter(_play)),
        ),
      ),
    ],
  );
}

class _FoldPainter extends CustomPainter {
  _FoldPainter(this.play)
    : super(repaint: Listenable.merge([play, vellumReady]));

  final Animation<double> play;

  @override
  void paint(Canvas canvas, Size size) {
    if (play.isCompleted) return;
    double phase(double from, double to) => Curves.easeInOutCubic.transform(
      ((play.value - from) / (to - from)).clamp(0, 1),
    );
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
        // The back of the map.
        canvas.drawRect(
          rect,
          Paint()
            ..shader = ui.Gradient.linear(rect.topLeft, rect.topRight, const [
              Color(0xFFB08C58),
              Color(0xFFC9A872),
            ]),
        );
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
                curve: Curves.easeOutBack,
                child: const Icon(Icons.expand_more, color: Hue.soft),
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
    curve: Curves.easeOutCubic,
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
