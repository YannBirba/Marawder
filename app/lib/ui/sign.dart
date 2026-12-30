import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'ease.dart';
import 'ink.dart';
import 'theme.dart';

/// Signs drawn with a pen, in place of the usual icons.
enum Signs {
  close,
  undo,
  again,
  down,
  right,
  check,
  ring,
  loupe,
  dials,
  skip,
  star,
  quill,
  card,
  phone,
  photos,
  link,
  bin,
  tag,
  upload,
  safe,
  alert,
  broken,
  eye,
  sparkle,
  more,
}

/// Draws the first [part] of a path with a nib that presses more in the middle
/// of each stroke.
void stroke(
  Canvas canvas,
  Path path,
  double width,
  Color color, [
  double part = 1,
]) {
  final paint = Paint()..color = color;
  for (final m in path.computeMetrics()) {
    final step = math.max(width * 0.22, 0.35);
    final end = m.length * part.clamp(0, 1);
    for (var d = 0.0; d <= end; d += step) {
      final u = d / m.length;
      final press = 0.62 + 0.5 * math.sin(math.pi * (0.12 + 0.8 * u));
      canvas.drawCircle(
        m.getTangentForOffset(d)!.position,
        width / 2 * press,
        paint,
      );
    }
  }
}

class Sign extends StatelessWidget {
  const Sign(this.sign, {super.key, this.size = 24, this.color, this.part = 1});

  final Signs sign;
  final double size, part;
  final Color? color;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _SignPainter(
      sign,
      color ?? Theme.of(context).colorScheme.onSurface,
      part,
    ),
  );
}

/// A sign that is written, or fades.
class Drawn extends StatelessWidget {
  const Drawn(this.on, this.sign, {super.key, this.size = 24, this.color});

  final bool on;
  final Signs sign;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
    tween: Tween(end: on ? 1.0 : 0.0),
    duration: Duration(milliseconds: still(context) ? 0 : (on ? 320 : 120)),
    curve: Ease.out,
    builder: (_, t, _) => Sign(sign, size: size, color: color, part: t),
  );
}

class _SignPainter extends CustomPainter {
  const _SignPainter(this.sign, this.color, this.part);

  final Signs sign;
  final Color color;
  final double part;

  @override
  void paint(Canvas canvas, Size size) {
    if (part <= 0) return;
    canvas.scale(size.width / 24);
    // Small signs need more ink.
    final width = plain ? 2.8 : (size.width < 20 ? 2.5 : 2.1);
    stroke(canvas, _path(sign), width, color, part);
  }

  static final _paths = <Signs, Path>{};

  /// In a square of 24.
  static Path _path(Signs sign) => _paths[sign] ??= switch (sign) {
    Signs.close =>
      Path()
        ..moveTo(5, 5.4)
        ..quadraticBezierTo(11, 11.4, 19.4, 19)
        ..moveTo(18.8, 4.8)
        ..quadraticBezierTo(12.8, 11.6, 5.2, 19.2),
    Signs.undo =>
      Path()
        ..moveTo(8.6, 4.2)
        ..quadraticBezierTo(6, 6.6, 3.6, 9.2)
        ..quadraticBezierTo(6.4, 11.4, 9, 13.8)
        ..moveTo(4.4, 9.2)
        ..cubicTo(11, 8, 20.6, 8.4, 20.2, 14.2)
        ..cubicTo(19.8, 18.6, 14, 19.6, 9.6, 19.2),
    Signs.again =>
      Path()
        ..addArc(
          Rect.fromCircle(center: const Offset(12, 12.6), radius: 8),
          -0.9,
          5.3,
        )
        ..moveTo(12.6, 5.6)
        ..quadraticBezierTo(15.4, 5.8, 17.6, 5.8)
        ..quadraticBezierTo(17.4, 3.4, 17.2, 1.6),
    Signs.down =>
      Path()
        ..moveTo(4.8, 8.6)
        ..quadraticBezierTo(8.6, 12.4, 12, 16.4)
        ..quadraticBezierTo(15.4, 12.2, 19.4, 8.2),
    Signs.right =>
      Path()
        ..moveTo(8.6, 4.8)
        ..quadraticBezierTo(12.4, 8.6, 16.4, 12)
        ..quadraticBezierTo(12.2, 15.4, 8.2, 19.4),
    Signs.check =>
      Path()
        ..moveTo(4, 12.6)
        ..quadraticBezierTo(7, 14.6, 9.4, 19)
        ..quadraticBezierTo(13.4, 10.4, 21, 4),
    Signs.ring =>
      Path()
        ..moveTo(13.4, 3.4)
        ..cubicTo(5.6, 2.6, 2.6, 8.6, 3.6, 13.4)
        ..cubicTo(4.8, 19.6, 11, 21.4, 15.4, 19.8)
        ..cubicTo(20.8, 17.6, 21.8, 11.6, 19.4, 7.4)
        ..cubicTo(17.8, 4.6, 14.6, 3, 11.4, 3.6),
    Signs.loupe =>
      Path()
        ..addArc(
          Rect.fromCircle(center: const Offset(10, 10), radius: 6.4),
          0.9,
          6.1,
        )
        ..moveTo(14.8, 15)
        ..quadraticBezierTo(17.4, 17.6, 20.6, 20.8),
    Signs.dials =>
      Path()
        ..moveTo(3.4, 7.2)
        ..quadraticBezierTo(7, 6.6, 10.4, 7)
        ..addArc(
          Rect.fromCircle(center: const Offset(13.2, 7), radius: 2.6),
          3.1,
          6.2,
        )
        ..moveTo(16.2, 7)
        ..lineTo(20.8, 6.8)
        ..moveTo(3.2, 16.8)
        ..lineTo(5.6, 16.8)
        ..addArc(
          Rect.fromCircle(center: const Offset(8.6, 16.8), radius: 2.6),
          3.1,
          6.2,
        )
        ..moveTo(11.6, 16.8)
        ..quadraticBezierTo(16, 17.4, 20.6, 16.8),
    Signs.skip =>
      Path()
        ..moveTo(3.4, 12.4)
        ..quadraticBezierTo(10, 11.4, 19.4, 12)
        ..moveTo(13.4, 5.6)
        ..quadraticBezierTo(16.4, 9.4, 20.4, 12)
        ..quadraticBezierTo(16.2, 14.8, 13.2, 18.8),
    Signs.star => star(const Offset(12, 12.6), 9.6, 4.1),
    Signs.quill =>
      Path()
        ..moveTo(3.6, 20.6)
        ..quadraticBezierTo(9, 12, 16.4, 7)
        ..moveTo(6.8, 16)
        ..cubicTo(6, 9, 12, 3.4, 20.6, 3.2)
        ..cubicTo(20.4, 11, 15.6, 16.8, 8.4, 16)
        ..moveTo(13.6, 9.2)
        ..lineTo(16.8, 10.4),
    Signs.card =>
      Path()
        ..moveTo(9.4, 3.2)
        ..lineTo(18.6, 3)
        ..quadraticBezierTo(19.2, 12, 18.8, 21)
        ..lineTo(5.2, 21)
        ..quadraticBezierTo(4.8, 14, 5.2, 7.6)
        ..lineTo(9.6, 3.2)
        ..moveTo(9.8, 6.4)
        ..lineTo(9.8, 9.4)
        ..moveTo(12.6, 6)
        ..lineTo(12.6, 9)
        ..moveTo(15.4, 6)
        ..lineTo(15.4, 9),
    Signs.phone =>
      Path()
        ..moveTo(7.6, 2.8)
        ..lineTo(16.6, 2.6)
        ..quadraticBezierTo(17.4, 12, 16.8, 21.4)
        ..lineTo(7.2, 21.4)
        ..quadraticBezierTo(6.8, 12, 7.4, 3)
        ..moveTo(10.8, 18.4)
        ..lineTo(13.4, 18.4),
    Signs.photos =>
      Path()
        ..moveTo(6.6, 6.6)
        ..lineTo(21, 6.4)
        ..quadraticBezierTo(21.4, 13, 21, 18.4)
        ..lineTo(6.8, 18.6)
        ..quadraticBezierTo(6.4, 12, 6.8, 6.8)
        ..moveTo(3, 9.4)
        ..quadraticBezierTo(3, 17, 3.2, 21.6)
        ..lineTo(17, 21.6)
        ..moveTo(7.4, 17)
        ..lineTo(11.4, 11.8)
        ..lineTo(14, 15)
        ..lineTo(16.2, 12.8)
        ..lineTo(20.4, 17),
    Signs.link =>
      Path()
        ..moveTo(10.4, 13.6)
        ..cubicTo(8, 11, 9.4, 9, 11, 7.4)
        ..cubicTo(13, 5.2, 15.4, 2.8, 18.4, 4)
        ..cubicTo(22, 5.6, 21.2, 9.2, 19, 11.2)
        ..moveTo(13.6, 10.4)
        ..cubicTo(16, 13, 14.6, 15, 13, 16.6)
        ..cubicTo(11, 18.8, 8.6, 21.2, 5.6, 20)
        ..cubicTo(2, 18.4, 2.8, 14.8, 5, 12.8),
    Signs.bin =>
      Path()
        ..moveTo(3.8, 6.8)
        ..quadraticBezierTo(12, 5.8, 20.4, 6.6)
        ..moveTo(9, 6)
        ..quadraticBezierTo(9.4, 3, 12, 3)
        ..quadraticBezierTo(14.8, 3, 15, 6)
        ..moveTo(6, 7.4)
        ..lineTo(7.4, 20.8)
        ..lineTo(16.8, 20.8)
        ..lineTo(18.2, 7.2)
        ..moveTo(10.2, 11)
        ..lineTo(10.6, 17)
        ..moveTo(14, 11)
        ..lineTo(13.6, 17),
    Signs.tag =>
      Path()
        ..moveTo(3.6, 4)
        ..lineTo(12, 3.6)
        ..lineTo(21, 12.8)
        ..lineTo(12.8, 21)
        ..lineTo(3.8, 12)
        ..close()
        ..addArc(
          Rect.fromCircle(center: const Offset(8.2, 8.2), radius: 1.4),
          0,
          6.2,
        ),
    Signs.upload =>
      Path()
        ..moveTo(12, 17)
        ..quadraticBezierTo(11.6, 10, 12, 4.2)
        ..moveTo(6.4, 9.6)
        ..quadraticBezierTo(9.6, 7.2, 12, 3.8)
        ..quadraticBezierTo(14.6, 7, 17.8, 9.4)
        ..moveTo(3.8, 15)
        ..quadraticBezierTo(4, 18, 4.4, 20.6)
        ..lineTo(19.8, 20.4)
        ..quadraticBezierTo(20.4, 18, 20.4, 14.8),
    Signs.safe =>
      Path()
        ..moveTo(12, 2.6)
        ..quadraticBezierTo(15.6, 5.4, 20.2, 5.6)
        ..cubicTo(20.4, 13, 18, 18.6, 12, 21.6)
        ..cubicTo(6, 18.6, 3.6, 13, 3.8, 5.6)
        ..quadraticBezierTo(8.4, 5.4, 12, 2.6)
        ..moveTo(8, 11.8)
        ..quadraticBezierTo(10, 13, 11.2, 15.6)
        ..quadraticBezierTo(13, 11, 16.4, 8.4),
    Signs.alert =>
      Path()
        ..moveTo(12, 3)
        ..quadraticBezierTo(16.6, 11.6, 21.4, 20)
        ..quadraticBezierTo(12, 21, 2.6, 20)
        ..quadraticBezierTo(7.6, 11.4, 12, 3)
        ..moveTo(12, 9)
        ..lineTo(12, 14)
        ..moveTo(12, 17)
        ..lineTo(12.1, 17.4),
    Signs.broken =>
      Path()
        ..moveTo(13, 4)
        ..lineTo(3.6, 4.2)
        ..lineTo(3.4, 20)
        ..lineTo(20.4, 20.2)
        ..lineTo(20.4, 10.4)
        ..moveTo(4.6, 16.6)
        ..lineTo(9, 11.6)
        ..lineTo(12.4, 15.6)
        ..moveTo(20.6, 3.4)
        ..lineTo(15.8, 7.2)
        ..lineTo(18.4, 8.2)
        ..lineTo(14.2, 12.2),
    Signs.eye =>
      Path()
        ..moveTo(2.6, 12.4)
        ..quadraticBezierTo(12, 3, 21.4, 12)
        ..quadraticBezierTo(12, 20.6, 2.8, 12.4)
        ..addArc(
          Rect.fromCircle(center: const Offset(12, 12), radius: 2.8),
          0,
          6.2,
        ),
    Signs.sparkle => star(const Offset(12, 12), 10, 2.6, n: 4),
    Signs.more =>
      Path()
        ..addArc(
          Rect.fromCircle(center: const Offset(12, 5), radius: 1),
          0,
          6.2,
        )
        ..addArc(
          Rect.fromCircle(center: const Offset(12.4, 12), radius: 1),
          0,
          6.2,
        )
        ..addArc(
          Rect.fromCircle(center: const Offset(12, 19), radius: 1),
          0,
          6.2,
        ),
  };

  @override
  bool shouldRepaint(_SignPainter old) =>
      old.sign != sign || old.color != color || old.part != part;
}

/// A star cut by hand: no two branches are quite the same.
Path star(Offset at, double far, double near, {int n = 5, int seed = 4}) {
  final r = math.Random(seed), path = Path();
  for (var i = 0; i < n * 2; i++) {
    final a = -math.pi / 2 + i * math.pi / n + (r.nextDouble() - 0.5) * 0.09;
    final d = (i.isEven ? far : near) * (0.95 + 0.1 * r.nextDouble());
    final p = at + Offset(math.cos(a), math.sin(a)) * d;
    i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
  }
  return path..close();
}
