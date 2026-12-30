import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../core/i18n.dart';
import '../core/models.dart';
import 'ink.dart';
import 'life.dart';
import 'prints.dart';
import 'theme.dart';
import 'widgets.dart';

/// What was brought back from a shoot. Neighbors on the map are never of the
/// same kind.
enum Keepsake {
  /// A pile of prints held by paper corners.
  album,

  /// An instant photo with its date by hand.
  instant,

  /// A postcard in its airmail envelope, stamped and postmarked.
  postcard,

  /// A print clipped to its strip of negatives.
  negatives,
}

/// The cover of a shoot, with a few of its other photos behind.
class KeepsakeView extends StatelessWidget {
  const KeepsakeView(
    this.kind, {
    super.key,
    required this.cover,
    required this.others,
    required this.date,
    required this.mood,
    required this.seed,
    required this.toRight,
    required this.phase,
  });

  final Keepsake kind;
  final Photo? cover;
  final List<Photo> others;
  final String date;
  final Mood? mood;
  final int seed;

  /// The side where there is room.
  final bool toRight;

  /// How far the page is from resting here: 0 spreads the pile, 1 or -1 is one
  /// place away and closes it.
  final double phase;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final size = box.biggest;
      final ink = mood?.ink ?? Hue.line;
      final open = Curves.easeOut.transform(1 - phase.abs().clamp(0, 1));
      final side = toRight ? 1.0 : -1.0;
      Widget behind(
        Widget child, {
        required Size of,
        required Offset at,
        required double turn,
        double loose = 0.5,
      }) => Positioned(
        left: (size.width - of.width) / 2,
        top: (size.height - of.height) / 2,
        width: of.width,
        height: of.height,
        child: Transform.translate(
          offset: Offset(at.dx * side, at.dy) * (0.35 + 0.65 * open),
          child: Transform.rotate(
            angle: turn * side * (0.3 + 0.7 * open),
            child: Swing(
              loose: loose,
              child: RepaintBoundary(child: child),
            ),
          ),
        ),
      );
      Widget print(Photo photo, int i, {double border = 5}) => Print(
        seed: seed + i,
        border: border,
        ink: ink,
        lift: 0.6,
        child: SizedBox.expand(
          child: ExcludeSemantics(child: PreviewImage(photo)),
        ),
      );
      final small = size * 0.88;
      final layers = switch (kind) {
        Keepsake.album => [
          if (others.length > 1)
            behind(
              print(others[1], 2),
              of: small,
              at: const Offset(-9, 12),
              turn: -0.1,
              loose: 0.3,
            ),
          if (others.isNotEmpty)
            behind(
              print(others[0], 1),
              of: small,
              at: const Offset(23, -11),
              turn: 0.12,
            ),
        ],
        Keepsake.instant => [
          for (final (i, p) in others.take(2).indexed.toList().reversed)
            behind(
              Print(
                seed: seed + i,
                border: 5,
                foot: 16,
                ink: ink,
                lift: 0.6,
                child: SizedBox.expand(
                  child: ExcludeSemantics(child: PreviewImage(p)),
                ),
              ),
              of: Size(size.height * 0.86, size.height * 0.98),
              at: i == 0 ? const Offset(60, 2) : const Offset(-44, 6),
              turn: i == 0 ? 0.2 : -0.13,
            ),
        ],
        Keepsake.postcard => [
          behind(
            CustomPaint(
              painter: _EnvelopePainter(ink, mood?.second ?? Hue.gold),
            ),
            of: Size(size.width * 0.98, size.height * 0.96),
            at: const Offset(15, 9),
            turn: 0.075,
            loose: 0.3,
          ),
          if (others.isNotEmpty)
            behind(
              print(others[0], 1),
              of: small,
              at: const Offset(-12, -17),
              turn: -0.1,
            ),
        ],
        Keepsake.negatives => [
          behind(
            _Negatives([?cover, ...others].take(4).toList()),
            of: Size(52, size.height * 1.16),
            at: Offset(size.width / 2 + 9, 3),
            turn: 0.1,
            loose: 1,
          ),
          if (others.isNotEmpty)
            behind(
              print(others.last, 3),
              of: small,
              at: const Offset(-10, 14),
              turn: -0.12,
              loose: 0.3,
            ),
        ],
      };
      return Stack(
        clipBehavior: Clip.none,
        children: [
          ...layers,
          Positioned.fill(
            child: Transform.scale(
              scale: 0.97 + 0.03 * open,
              child: Swing(
                loose: const [0.18, 0.5, 1.0, 0.8][kind.index],
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: Print(
                        seed: seed,
                        mount: const [
                          Mount.corners,
                          Mount.tape,
                          Mount.tack,
                          Mount.clip,
                        ][kind.index],
                        ink: ink,
                        border: kind == Keepsake.postcard ? 6 : 8,
                        foot: kind == Keepsake.instant ? 25 : 0,
                        scalloped: kind == Keepsake.postcard,
                        child: _Image(cover, phase),
                      ),
                    ),
                    if (kind == Keepsake.instant)
                      Positioned(
                        left: 12,
                        right: 12,
                        bottom: 4,
                        child: ExcludeSemantics(
                          child: Text(
                            longDate(date),
                            maxLines: 1,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontFamily: headline,
                              fontStyle: FontStyle.italic,
                              fontSize: 17,
                              height: 1.4,
                              color: Hue.ink,
                            ),
                          ),
                        ),
                      ),
                    if (kind == Keepsake.postcard)
                      Positioned(
                        top: -9,
                        right: toRight ? -10 : null,
                        left: toRight ? null : -10,
                        width: 60,
                        height: 72,
                        child: ExcludeSemantics(
                          child: CustomPaint(
                            painter: _StampPainter(mood, date, seed, side),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

/// The cover under a gloss that slides over it as the page moves.
class _Image extends StatelessWidget {
  const _Image(this.photo, this.phase);

  final Photo? photo;
  final double phase;

  @override
  Widget build(BuildContext context) => CustomPaint(
    foregroundPainter: _GlossPainter(phase),
    child: SizedBox.expand(
      child: photo == null
          ? const ColoredBox(
              color: Color(0x33543620),
              child: Center(child: Pacing(width: 90)),
            )
          : Hero(tag: photo!.id, child: PreviewImage(photo!)),
    ),
  );
}

class _GlossPainter extends CustomPainter {
  const _GlossPainter(this.phase);

  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    // Nothing at rest, nothing one place away.
    final t = phase.abs();
    if (t < 0.02 || t > 0.98) return;
    final x = size.width * (phase > 0 ? 1.5 - 2 * t : 2 * t - 0.5);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(x - 60, 0),
          Offset(x + 60, 34),
          const [Color(0x00FFFFFF), Color(0x66FFFFFF), Color(0x00FFFFFF)],
          const [0, 0.5, 1],
        ),
    );
  }

  @override
  bool shouldRepaint(_GlossPainter old) => old.phase != phase;
}

/// Film, with the light on the wrong side.
class _Negatives extends StatelessWidget {
  const _Negatives(this.photos);

  final List<Photo> photos;

  /// Colors turned over, through the orange of the film.
  static const _turned = ColorFilter.matrix([
    -0.62, -0.12, -0.05, 0, 236, //
    -0.10, -0.55, -0.05, 0, 172, //
    -0.05, -0.10, -0.42, 0, 118, //
    0, 0, 0, 1, 0,
  ]);

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: const _FilmPainter(),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      child: ExcludeSemantics(
        child: Column(
          spacing: 4,
          children: [
            for (final p in photos)
              Expanded(
                child: ColorFiltered(
                  colorFilter: _turned,
                  child: SizedBox.expand(child: PreviewImage(p)),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _FilmPainter extends CustomPainter {
  const _FilmPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final film = Path()
      ..fillType = PathFillType.evenOdd
      ..addRRect(RRect.fromRectXY(Offset.zero & size, 1.5, 1.5));
    for (var y = 5.0; y < size.height - 6; y += 9) {
      for (final x in [2.6, size.width - 6.6]) {
        film.addRRect(RRect.fromRectXY(Rect.fromLTWH(x, y, 4, 5), 1, 1));
      }
    }
    canvas
      ..drawRRect(
        RRect.fromRectXY((Offset.zero & size).shift(const Offset(1, 4)), 2, 2),
        shade(3, alpha: 0.4),
      )
      ..drawPath(
        film,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset.zero,
            Offset(size.width, 0),
            const [Color(0xFF3A2010), Color(0xFF7A4A24), Color(0xFF341B0C)],
            const [0, 0.3, 1],
          ),
      );
  }

  @override
  bool shouldRepaint(_FilmPainter old) => false;
}

/// Striped edges, as on letters that travel by air.
class _EnvelopePainter extends CustomPainter {
  const _EnvelopePainter(this.ink, this.second);

  final Color ink, second;

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size;
    canvas
      ..drawRRect(
        RRect.fromRectXY(all.shift(const Offset(1, 4)), 3, 3),
        shade(4, alpha: 0.4),
      )
      ..save()
      ..clipRRect(RRect.fromRectXY(all, 3, 3))
      ..drawRect(all, Paint()..color = const Color(0xFFF8EED6));
    const wide = 11.0;
    for (var x = -size.height, i = 0; x < size.width; x += wide * 1.7, i++) {
      final h = size.height;
      canvas.drawPath(
        Path()
          ..moveTo(x, h)
          ..lineTo(x + wide, h)
          ..lineTo(x + wide + h, 0)
          ..lineTo(x + h, 0)
          ..close(),
        Paint()..color = i.isEven ? ink : second,
      );
    }
    canvas
      ..drawRRect(
        RRect.fromRectXY(all.deflate(8), 2, 2),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset.zero,
            Offset(0, size.height),
            const [Color(0xFFFBF3DF), Color(0xFFE9D8B4)],
          ),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_EnvelopePainter old) =>
      old.ink != ink || old.second != second;
}

/// A stamp with the land of the shoot, under the mark of the post office.
class _StampPainter extends CustomPainter {
  const _StampPainter(this.mood, this.date, this.seed, this.side);

  final Mood? mood;
  final String date;
  final int seed;
  final double side;

  @override
  void paint(Canvas canvas, Size size) {
    final ink = mood?.ink ?? Hue.line;
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2)
      ..rotate(0.07 * side)
      ..translate(-size.width / 2, -size.height / 2);
    final all = (Offset.zero & size).deflate(3);
    // Bites all around: what is left of the holes.
    final paper = Path.combine(
      PathOperation.difference,
      Path()..addRect(all),
      _holes(all),
    );
    canvas
      ..drawRRect(
        RRect.fromRectXY(all.shift(const Offset(0.5, 2)), 1, 1),
        shade(2, alpha: 0.45),
      )
      ..drawPath(paper, Paint()..color = const Color(0xFFFFF9EA));
    final image = all.deflate(5);
    canvas
      ..save()
      ..clipRect(image)
      ..drawRect(
        image,
        Paint()
          ..shader = ui.Gradient.linear(image.topCenter, image.bottomCenter, [
            Color.lerp(ink, Colors.white, 0.25)!,
            Color.lerp(mood?.second ?? Hue.gold, Colors.white, 0.45)!,
          ]),
      )
      ..drawCircle(
        image.topLeft + const Offset(32, 14),
        7,
        Paint()..color = const Color(0xCCFFF6DC),
      );
    final r = math.Random(seed);
    final foot = image.bottomCenter;
    switch (mood?.land ?? Land.mountains) {
      case Land.mountains:
        mountain(canvas, foot.translate(7, -4), 30, r, 1);
        mountain(canvas, foot.translate(-11, -2), 19, r, 1);
      case Land.forest:
        for (var i = 0; i < 4; i++) {
          tree(canvas, foot.translate(i * 9 - 14, -3), 20 + i % 2 * 6, r, 1);
        }
      case Land.sea:
        waves(canvas, foot.translate(-19, -17), 40, r, 1);
        waves(canvas, foot.translate(-23, -7), 40, r, 1);
      case Land.stars:
        constellation(canvas, image.center.translate(0, 5), 32, r, 1);
      case Land.dunes:
        dunes(canvas, foot.translate(-22, -23), 44, r, 1);
    }
    canvas
      ..restore()
      ..restore();
    _postmark(canvas, Offset(size.width / 2 - side * 32, size.height * 0.74));
  }

  Path _holes(Rect all) {
    final path = Path();
    final nx = (all.width / 5.2).round(), ny = (all.height / 5.2).round();
    for (var i = 0; i <= nx; i++) {
      for (final y in [all.top, all.bottom]) {
        path.addOval(
          Rect.fromCircle(
            center: Offset(all.left + all.width * i / nx, y),
            radius: 1.6,
          ),
        );
      }
    }
    for (var i = 1; i < ny; i++) {
      for (final x in [all.left, all.right]) {
        path.addOval(
          Rect.fromCircle(
            center: Offset(x, all.top + all.height * i / ny),
            radius: 1.6,
          ),
        );
      }
    }
    return path;
  }

  void _postmark(Canvas canvas, Offset at) {
    // Light ink with a dark edge reads on any photo.
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(-0.22);
    final day = DateTime.tryParse(date);
    for (final paint in [
      nib(3.2, color: const Color(0xFF26150A), alpha: 0.4),
      nib(1.5, color: const Color(0xFFFFF6E0), alpha: 0.95),
    ]) {
      canvas
        ..drawCircle(Offset.zero, 21, paint)
        ..drawCircle(Offset.zero, 17.5, paint);
      for (var i = 0; i < 4; i++) {
        final y = i * 6.0 - 9;
        final from = math.sqrt(21 * 21 - y * y);
        final wave = Path()..moveTo(-side * from, y);
        for (var k = 1; k <= 4; k++) {
          wave.relativeQuadraticBezierTo(
            -side * 4,
            k.isOdd ? -4 : 4,
            -side * 8,
            0,
          );
        }
        canvas.drawPath(wave, paint);
      }
    }
    if (day != null) {
      final text = TextPainter(
        text: TextSpan(
          text:
              '${'${day.day}'.padLeft(2, '0')}.'
              '${'${day.month}'.padLeft(2, '0')}\n${day.year}',
          style: const TextStyle(
            fontSize: 11,
            height: 1,
            fontWeight: FontWeight.w800,
            color: Color(0xFFFFF6E0),
            shadows: [Shadow(color: Color(0xCC26150A), blurRadius: 2)],
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      )..layout();
      text
        ..paint(canvas, Offset(-text.width / 2, -text.height / 2))
        ..dispose();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StampPainter old) =>
      old.mood != mood || old.date != date || old.side != side;
}
