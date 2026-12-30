import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'ink.dart';
import 'theme.dart';

/// A photo printed on paper, laid on the map.
class Print extends StatelessWidget {
  const Print({super.key, required this.child, this.border = 7});

  final Widget child;
  final double border;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: Color(0xFFFBF4E3),
      boxShadow: [
        BoxShadow(
          color: Color(0x59301A08),
          blurRadius: 3,
          offset: Offset(0, 1),
        ),
        BoxShadow(
          color: Color(0x47301A08),
          blurRadius: 16,
          offset: Offset(2, 9),
        ),
      ],
    ),
    child: Padding(padding: EdgeInsets.all(border), child: child),
  );
}

/// The one thing to do on a screen: a strip of ink closed by a wax seal.
class SealButton extends StatelessWidget {
  const SealButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
    this.color = Hue.oxblood,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final Color color;

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    duration: const Duration(milliseconds: 200),
    opacity: onTap == null ? 0.5 : 1,
    child: Press(
      onTap: onTap,
      child: SizedBox(
        height: 68,
        child: Stack(
          alignment: Alignment.centerLeft,
          children: [
            const Positioned.fill(
              left: 26,
              top: 6,
              bottom: 6,
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: Hue.ink,
                  shape: HandCut(),
                  shadows: [
                    BoxShadow(
                      color: Color(0x59301A08),
                      blurRadius: 10,
                      offset: Offset(0, 5),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 78, right: 22),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontFamily: headline,
                      fontSize: 23,
                      color: Hue.sheet,
                    ),
                  ),
                ),
              ),
            ),
            Seal(size: 68, color: color, icon: icon),
          ],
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

/// The map is taken out folded in three, and opens.
class Unfold extends StatefulWidget {
  const Unfold({super.key, required this.child});

  final Widget child;

  @override
  State<Unfold> createState() => _UnfoldState();
}

class _UnfoldState extends State<Unfold> with SingleTickerProviderStateMixin {
  final _snapshot = SnapshotController(allowSnapshotting: true);
  late final _play = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1250),
  )..addListener(_tick);
  late final _painter = _FoldPainter(_play);
  bool _started = false;

  void _tick() {
    // What is on the map keeps moving while it opens.
    _snapshot.clear();
    if (_play.isCompleted) _snapshot.allowSnapshotting = false;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (still(context)) {
      _snapshot.allowSnapshotting = false;
    } else {
      unawaited(_play.forward());
    }
  }

  @override
  void dispose() {
    _play.dispose();
    _painter.dispose();
    _snapshot.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SnapshotWidget(
    controller: _snapshot,
    painter: _painter,
    mode: SnapshotMode.permissive,
    child: widget.child,
  );
}

class _FoldPainter extends SnapshotPainter {
  _FoldPainter(this.play) {
    play.addListener(notifyListeners);
  }

  final Animation<double> play;

  @override
  void paint(
    PaintingContext context,
    Offset offset,
    Size size,
    void Function(PaintingContext, Offset) painter,
  ) => painter(context, offset);

  @override
  void paintSnapshot(
    PaintingContext context,
    Offset offset,
    Size size,
    ui.Image image,
    Size sourceSize,
    double pixelRatio,
  ) {
    double phase(double from, double to) => Curves.easeInOutCubic.transform(
      ((play.value - from) / (to - from)).clamp(0, 1),
    );
    final right = phase(0.05, 0.72), left = phase(0.3, 1);
    final near = 0.8 + 0.2 * phase(0.1, 1);
    final w = size.width / 3, h = size.height;
    final sw = image.width / 3, sh = image.height.toDouble();
    final canvas = context.canvas
      ..save()
      ..clipRect(offset & size)
      ..translate(offset.dx + size.width / 2, offset.dy + h / 2)
      ..drawRect(
        Rect.fromCenter(center: Offset.zero, width: size.width, height: h),
        Paint()..color = const Color(0xFF170D06),
      )
      ..scale(near);
    void panel(int i, double open) {
      final angle = (1 - open) * math.pi;
      final hinge = i == 0 ? -w / 2 : w / 2;
      final out = i == 0 ? -1.0 : 1.0;
      final m = Matrix4.identity()
        ..setEntry(3, 2, 0.0007)
        ..translateByDouble(hinge, 0, 0, 1)
        ..rotateY(i == 1 ? 0 : angle * out);
      canvas
        ..save()
        ..transform(m.storage);
      final rect = i == 1
          ? Rect.fromLTWH(-w, -h / 2, w, h)
          : Rect.fromLTWH(i == 0 ? -w : 0, -h / 2, w, h);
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
        canvas.drawImageRect(
          image,
          Rect.fromLTWH(i * sw, 0, sw, sh),
          // Hides the seam between two panels.
          rect.inflate(0.3),
          Paint()..filterQuality = FilterQuality.low,
        );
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
    if (right < 0.5 && left >= 0.5) {
      panel(2, right);
      panel(0, left);
    } else {
      panel(0, left);
      panel(2, right);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FoldPainter old) => old.play != play;

  @override
  void dispose() {
    play.removeListener(notifyListeners);
    super.dispose();
  }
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

/// Firm for a kept photo, light for a rejected one.
void thud({required bool kept}) => unawaited(
  kept ? HapticFeedback.mediumImpact() : HapticFeedback.lightImpact(),
);
