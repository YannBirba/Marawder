import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
import 'app.dart';
import 'ink.dart';
import 'light.dart';
import 'paper.dart';
import 'theme.dart';

/// What surrounds the photos of a shoot: an ink, and the land that goes with
/// it. It comes from the colors of the cover, so no two shoots look alike.
enum Mood {
  verdigris(Color(0xFF3B8C82), Color(0xFFD08A2E), Land.sea),
  indigo(Color(0xFF3D5C98), Color(0xFF8E4A78), Land.sea),
  plum(Color(0xFF7A477F), Color(0xFF3F6FA0), Land.stars),
  madder(Color(0xFFB04A38), Color(0xFFD9932B), Land.mountains),
  ochre(Color(0xFFC4821F), Color(0xFFA8452F), Land.dunes),
  forest(Color(0xFF5F8036), Color(0xFF2F8580), Land.forest);

  const Mood(this.ink, this.second, this.land);

  /// The second ink bleeds into the first one.
  final Color ink, second;
  final Land land;

  static Mood ofHue(double hue) => switch (hue) {
    < 18 || >= 330 => madder,
    < 62 => ochre,
    < 150 => forest,
    < 198 => verdigris,
    < 258 => indigo,
    _ => plum,
  };
}

enum Land { sea, stars, mountains, dunes, forest }

final _moods = <String, Mood>{};

/// The hue that weighs most in a small version of the photo. Vivid colors
/// count more: a red bird on grey water gives red.
Future<Mood> _moodOf(File thumb, String id) async {
  final codec = await ui.instantiateImageCodec(
    await thumb.readAsBytes(),
    targetWidth: 24,
  );
  final image = (await codec.getNextFrame()).image;
  codec.dispose();
  final data = (await image.toByteData())!;
  image.dispose();
  final weights = {for (final m in Mood.values) m: 0.0};
  for (var i = 0; i + 3 < data.lengthInBytes; i += 4) {
    final c = HSVColor.fromColor(
      Color.fromARGB(
        255,
        data.getUint8(i),
        data.getUint8(i + 1),
        data.getUint8(i + 2),
      ),
    );
    final mood = Mood.ofHue(c.hue);
    weights[mood] = weights[mood]! + c.saturation * c.saturation * c.value;
  }
  // Earth and grass are everywhere: what sets a photo apart matters more.
  weights[Mood.ochre] = weights[Mood.ochre]! * 0.45;
  weights[Mood.forest] = weights[Mood.forest]! * 0.8;
  final best = weights.entries.reduce((a, b) => a.value >= b.value ? a : b);
  // Black and white: any ink will do, always the same one.
  return best.value < 1.5
      ? Mood.values[id.hashCode.abs() % Mood.values.length]
      : best.key;
}

/// Builds with the mood of a photo, known at once or as soon as it is read.
class MoodOf extends StatefulWidget {
  const MoodOf(this.photo, {super.key, required this.builder});

  final Photo? photo;
  final Widget Function(BuildContext context, Mood? mood) builder;

  @override
  State<MoodOf> createState() => _MoodOfState();
}

class _MoodOfState extends State<MoodOf> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    unawaited(_read());
  }

  @override
  void didUpdateWidget(MoodOf old) {
    super.didUpdateWidget(old);
    if (!_moods.containsKey(widget.photo?.id)) unawaited(_read());
  }

  Future<void> _read() async {
    final photo = widget.photo;
    if (photo == null || _moods.containsKey(photo.id)) return;
    try {
      final file = await App.read(context).previews.thumb(photo);
      _moods[photo.id] = await _moodOf(file, photo.id);
      if (mounted) setState(() {});
    } catch (_) {
      // No preview yet: plain vellum until there is one.
    }
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, _moods[widget.photo?.id]);
}

/// A wash of watercolor: pale in the middle, darker where it dried.
void wash(Canvas canvas, Rect area, Mood mood, int seed, double part) {
  if (part <= 0) return;
  final r = math.Random(seed);
  for (var layer = 0; layer < 4; layer++) {
    final color = layer.isOdd ? mood.second : mood.ink;
    final path = Path();
    final phase = r.nextDouble() * 6, bumps = 3 + r.nextInt(3);
    final at = area.center.translate(
      (r.nextDouble() - 0.5) * area.width * 0.34,
      (r.nextDouble() - 0.5) * area.height * 0.34,
    );
    final spread =
        (layer.isOdd ? 0.58 : 0.78 + layer * 0.1) * (0.55 + 0.45 * part);
    for (var i = 0; i <= 260; i++) {
      final a = i / 260 * 2 * math.pi;
      final d =
          spread *
          (1 +
              0.11 * math.sin(a * bumps + phase) +
              0.05 * math.sin(a * 9 + phase * 3) +
              0.02 * math.sin(a * 17 + phase) +
              0.008 * math.sin(a * 41 + phase * 2));
      final p = at.translate(
        math.cos(a) * area.width / 2 * d,
        math.sin(a) * area.height / 2 * d,
      );
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    path.close();
    canvas
      ..drawPath(path, Paint()..color = color.withValues(alpha: 0.15 * part))
      ..drawPath(path, nib(1.4, color: color, alpha: 0.26 * part));
  }
  // Drops from the brush.
  for (var i = 0; i < 7; i++) {
    final a = r.nextDouble() * 2 * math.pi, d = 0.52 + r.nextDouble() * 0.16;
    canvas.drawCircle(
      area.center.translate(
        math.cos(a) * area.width * d,
        math.sin(a) * area.height * d,
      ),
      1 + r.nextDouble() * 3.2,
      Paint()
        ..color = (i.isEven ? mood.ink : mood.second).withValues(
          alpha: 0.28 * part,
        ),
    );
  }
}

/// How a print holds on the map.
enum Mount { corners, tack, tape, clip }

/// A photo printed on thick paper: lifted corners, a pressed frame around the
/// image, and something that holds it.
class Print extends StatelessWidget {
  const Print({
    super.key,
    required this.child,
    this.border = 7,
    this.seed = 0,
    this.mount,
    this.ink = const Color(0xFF8A6A3C),
    this.lift = 1,
    this.foot = 0,
    this.scalloped = false,
  });

  final Widget child;
  final double border;
  final int seed;
  final Mount? mount;
  final Color ink;

  /// 0 lies flat, 1 stands off the map.
  final double lift;

  /// More paper under the image, to write on.
  final double foot;

  /// Cut in waves, as old postcards.
  final bool scalloped;

  /// What the years did to one corner. Those that something holds are whole.
  Wear get wear => plain || scalloped || mount == Mount.corners
      ? Wear.none
      : const [
          Wear.torn,
          Wear.none,
          Wear.folded,
          Wear.torn,
          Wear.creased,
        ][(seed ^ (seed >> 7)).abs() % 5];

  @override
  Widget build(BuildContext context) {
    final inside = Padding(
      padding: EdgeInsets.all(border) + EdgeInsets.only(bottom: foot),
      child: Gloss(seed: seed, child: child),
    );
    return CustomPaint(
      painter: _PaperPainter(seed, lift, scalloped, wear),
      foregroundPainter: _MountPainter(border, foot, mount, ink, seed, wear),
      child: wear == Wear.none
          ? inside
          : ClipPath(clipper: _Worn(seed, wear), child: inside),
    );
  }
}

/// How a corner ended.
enum Wear { none, torn, folded, creased }

/// The corner that suffered, how much of each side is gone, and its rip.
({Offset at, Offset a, Offset b, Path rip}) _corner(Size size, int seed) {
  final r = math.Random(seed ^ 0x5bd1);
  // Never at the top left, where the badges are, nor under the seal.
  final right = r.nextBool();
  final at = Offset(right ? size.width : 0, right ? 0 : size.height);
  final deep = math.min(size.shortestSide * 0.26, 36.0);
  final a = at.translate(
    (right ? -1 : 1) * deep * (0.6 + 0.6 * r.nextDouble()),
    0,
  );
  final b = at.translate(
    0,
    (right ? 1 : -1) * deep * (0.5 + 0.6 * r.nextDouble()),
  );
  final path = Path()..moveTo(a.dx, a.dy);
  rip(path, a, b, r);
  return (at: at, a: a, b: b, rip: path);
}

/// A print without its corner.
class _Worn extends CustomClipper<Path> {
  const _Worn(this.seed, this.wear);

  final int seed;
  final Wear wear;

  @override
  Path getClip(Size size) => _whole(size, seed, wear);

  @override
  bool shouldReclip(_Worn old) => old.seed != seed || old.wear != wear;
}

Path _whole(Size size, int seed, Wear wear, [double margin = 0]) {
  final box = (Offset.zero & size).inflate(margin);
  if (wear == Wear.none || wear == Wear.creased) return Path()..addRect(box);
  final (:at, :a, :b, :rip) = _corner(size, seed);
  final path = Path()..moveTo(a.dx, a.dy);
  if (wear == Wear.torn) {
    path.extendWithPath(rip, Offset.zero);
  } else {
    path.lineTo(b.dx, b.dy);
  }
  final right = at.dx > 0;
  return right
      ? (path
          ..lineTo(box.right, b.dy)
          ..lineTo(box.right, box.bottom)
          ..lineTo(box.left, box.bottom)
          ..lineTo(box.left, box.top)
          ..lineTo(a.dx, box.top)
          ..close())
      : (path
          ..lineTo(box.left, b.dy)
          ..lineTo(box.left, box.top)
          ..lineTo(box.right, box.top)
          ..lineTo(box.right, box.bottom)
          ..lineTo(a.dx, box.bottom)
          ..close());
}

class _PaperPainter extends CustomPainter {
  const _PaperPainter(this.seed, this.lift, this.scalloped, this.wear);

  final Wear wear;

  final bool scalloped;

  final int seed;
  final double lift;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final deep = math.min(h * 0.09, 13.0) * lift;
    if (lift > 0) {
      // The corners at the bottom curl up, their shadow falls further.
      for (final side in const [-1, 1]) {
        canvas
          ..save()
          ..translate(side < 0 ? 0 : w, h)
          ..rotate(side * 0.055)
          ..drawRRect(
            RRect.fromRectXY(
              Rect.fromLTRB(
                side < 0 ? w * 0.03 : -w * 0.52,
                -h * 0.4,
                side < 0 ? w * 0.52 : -w * 0.03,
                deep * 0.55,
              ),
              3,
              3,
            ),
            shade(1.5 + deep * 0.4, alpha: 0.42 * lift.clamp(0, 1)),
          )
          ..restore();
      }
      canvas.drawRRect(
        RRect.fromRectXY(Rect.fromLTWH(0, 1, w, h), 1, 1),
        shade(1.6, alpha: 0.3),
      );
    }
    // The edge was torn along a ruler, never quite straight.
    final r = math.Random(seed);
    double j() => (r.nextDouble() - 0.5) * 1.3;
    final edge = Path();
    if (scalloped) edge.addPath(waved(Offset.zero & size, 7), Offset.zero);
    edge.moveTo(j(), j());
    for (var x = 9.0; x < w; x += 9) {
      edge.lineTo(x, j());
    }
    edge.lineTo(w, 0);
    for (var y = 9.0; y < h; y += 9) {
      edge.lineTo(w + j(), y);
    }
    edge.lineTo(w, h);
    for (var x = w - 9; x > 0; x -= 9) {
      edge.lineTo(x, h + j());
    }
    edge.lineTo(0, h);
    for (var y = h - 9; y > 0; y -= 9) {
      edge.lineTo(j(), y);
    }
    canvas.save();
    if (wear != Wear.none) canvas.clipPath(_whole(size, seed, wear, 2));
    // Paper never has the same white twice.
    final warm = r.nextDouble();
    canvas.drawPath(
      edge..close(),
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(w * 0.7, h), [
          Color.lerp(const Color(0xFFFFFCF4), const Color(0xFFFBF1DC), warm)!,
          Color.lerp(const Color(0xFFEDE0C3), const Color(0xFFE4D0A6), warm)!,
        ]),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PaperPainter old) =>
      old.seed != seed || old.lift != lift || old.scalloped != scalloped;
}

class _MountPainter extends CustomPainter {
  const _MountPainter(
    this.border,
    this.foot,
    this.mount,
    this.ink,
    this.seed,
    this.wear,
  );

  final int seed;
  final Wear wear;

  final double border, foot;
  final Mount? mount;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final image = Rect.fromLTRB(
      border,
      border,
      size.width - border,
      size.height - border - foot,
    );
    // The image sits in a hollow: shade above, light below.
    canvas
      ..drawPath(
        Path()
          ..moveTo(image.left, image.bottom)
          ..lineTo(image.left, image.top)
          ..lineTo(image.right, image.top),
        nib(1.4, color: const Color(0xFF1E0F04), alpha: 0.42),
      )
      ..drawPath(
        Path()
          ..moveTo(image.right, image.top)
          ..lineTo(image.right, image.bottom)
          ..lineTo(image.left, image.bottom),
        nib(1.2, color: Colors.white, alpha: 0.75),
      );
    if (wear != Wear.none) _hurt(canvas, size);
    switch (mount) {
      case Mount.corners:
        _corners(canvas, size);
      case Mount.tack:
        _tack(canvas, Offset(size.width / 2, 5));
      case Mount.tape:
        _tape(canvas, const Offset(10, 6), -0.62);
        _tape(canvas, Offset(size.width - 10, 6), 0.58);
      case Mount.clip:
        _clip(canvas, Offset(size.width * 0.2, -9));
      case null:
    }
  }

  void _hurt(Canvas canvas, Size size) {
    final (:at, :a, :b, :rip) = _corner(size, seed);
    switch (wear) {
      case Wear.torn:
        // The white of the fibers, under the image that came off with it.
        canvas
          ..drawPath(rip, nib(3.4, color: const Color(0xFFFFFCF3)))
          ..drawPath(
            rip.shift((at - Offset.lerp(a, b, 0.5)!) * -0.12),
            nib(0.8, color: const Color(0xFF3A2410), alpha: 0.35),
          );
      case Wear.folded:
        // Folded over: the back of the paper, and the shadow it throws.
        final along = (b - a) / math.max((b - a).distance, 0.01);
        final foot =
            a + along * ((at - a).dx * along.dx + (at - a).dy * along.dy);
        final back = foot * 2 - at;
        final flap = Path()..addPolygon([a, b, back], true);
        canvas
          ..drawPath(
            flap.shift(const Offset(0.8, 1.8)),
            nib(2.6, color: const Color(0xFF1E0F04), alpha: 0.28),
          )
          ..drawPath(
            flap,
            Paint()
              ..shader = ui.Gradient.linear(
                Offset.lerp(a, b, 0.5)!,
                back,
                const [Color(0xFFD9C59B), Color(0xFFFFF8E6), Color(0xFFEBDAB4)],
                const [0, 0.35, 1],
              ),
          )
          ..drawLine(a, b, nib(0.8, color: Colors.white, alpha: 0.8));
      case Wear.creased:
        // Folded once, then flattened: the ink cracked along the line.
        canvas
          ..drawLine(
            a.translate(0.8, 0.9),
            b.translate(0.8, 0.9),
            nib(1, color: const Color(0xFF1E0F04), alpha: 0.35),
          )
          ..drawLine(
            a,
            b,
            nib(1.1, color: const Color(0xFFFFFBF0), alpha: 0.8),
          );
      case Wear.none:
    }
  }

  void _corners(Canvas canvas, Size size) {
    const s = 25.0;
    for (final (x, y, dx, dy) in [
      (0.0, 0.0, 1, 1),
      (size.width, 0.0, -1, 1),
      (0.0, size.height, 1, -1),
      (size.width, size.height, -1, -1),
    ]) {
      final corner = Path()
        ..moveTo(x - dx * 2.5, y - dy * 2.5)
        ..lineTo(x + dx * s, y - dy * 2.5)
        ..lineTo(x - dx * 2.5, y + dy * s)
        ..close();
      canvas
        ..save()
        ..translate(x + dx * s / 2, y + dy * s / 2 + 1)
        ..rotate(-dx * dy * math.pi / 4)
        // Along the open side of the corner.
        ..drawRRect(
          RRect.fromRectXY(
            Rect.fromCenter(center: Offset.zero, width: s * 1.2, height: 3.5),
            1.7,
            1.7,
          ),
          shade(1.8, alpha: 0.6),
        )
        ..restore()
        ..drawPath(
          corner,
          Paint()
            ..shader = ui.Gradient.linear(
              Offset(x, y),
              Offset(x + dx * s * 0.6, y + dy * s * 0.6),
              [
                Color.lerp(ink, Colors.black, 0.28)!,
                Color.lerp(ink, Colors.white, 0.14)!,
              ],
            ),
        )
        ..drawLine(
          Offset(x + dx * (s - 6), y - dy * 0.5),
          Offset(x - dx * 0.5, y + dy * (s - 6)),
          nib(0.9, color: Colors.white, alpha: 0.4),
        );
    }
  }

  void _tack(Canvas canvas, Offset at) {
    const brass = Color(0xFFC79A3E);
    canvas
      ..drawRRect(
        RRect.fromRectXY(
          Rect.fromCenter(center: at.translate(5, 9), width: 19, height: 14),
          7,
          7,
        ),
        shade(3, alpha: 0.5),
      )
      ..drawCircle(
        at,
        9,
        Paint()
          ..shader = ui.Gradient.radial(
            at.translate(-3, -4),
            13,
            [
              const Color(0xFFFFF0BF),
              brass,
              Color.lerp(brass, Colors.black, 0.55)!,
            ],
            const [0, 0.45, 1],
          ),
      )
      ..drawCircle(
        at.translate(-3, -3.4),
        1.8,
        Paint()..color = Colors.white70,
      );
  }

  void _tape(Canvas canvas, Offset at, double angle) {
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(angle);
    const w = 50.0, h = 17.0;
    final strip = Path()..moveTo(-w / 2, -h / 2);
    strip.lineTo(w / 2, -h / 2);
    for (var i = 1; i <= 6; i++) {
      strip.lineTo(w / 2 + (i.isOdd ? 2.4 : 0), -h / 2 + h * i / 6);
    }
    strip.lineTo(-w / 2, h / 2);
    for (var i = 5; i >= 0; i--) {
      strip.lineTo(-w / 2 - (i.isOdd ? 2.4 : 0), -h / 2 + h * i / 6);
    }
    canvas
      ..drawRRect(
        RRect.fromRectXY(
          Rect.fromCenter(center: const Offset(0, 1.2), width: w, height: h),
          1,
          1,
        ),
        shade(1.2, alpha: 0.25),
      )
      ..drawPath(
        strip,
        Paint()
          ..color = Color.lerp(
            ink,
            const Color(0xFFF7E7C4),
            0.42,
          )!.withValues(alpha: 0.8),
      );
    // The weave of the cloth.
    for (var i = -3; i <= 3; i++) {
      canvas.drawLine(
        Offset(-w / 2 + 2, i * 2.3),
        Offset(w / 2 - 2, i * 2.3),
        nib(0.5, color: Colors.white, alpha: 0.28),
      );
    }
    canvas.restore();
  }

  void _clip(Canvas canvas, Offset at) {
    final wire = Path()
      ..moveTo(at.dx + 2.5, at.dy + 12)
      ..lineTo(at.dx + 2.5, at.dy + 32)
      ..arcToPoint(
        Offset(at.dx + 11.5, at.dy + 32),
        radius: const Radius.circular(4.5),
        clockwise: false,
      )
      ..lineTo(at.dx + 11.5, at.dy + 6)
      ..arcToPoint(
        Offset(at.dx - 1.5, at.dy + 6),
        radius: const Radius.circular(6.5),
        clockwise: false,
      )
      ..lineTo(at.dx - 1.5, at.dy + 27);
    canvas
      ..drawPath(
        wire.shift(const Offset(1.6, 2.2)),
        nib(3.6, color: const Color(0xFF301806), alpha: 0.16),
      )
      ..drawPath(
        wire.shift(const Offset(1.4, 1.9)),
        nib(2.2, color: const Color(0xFF301806), alpha: 0.24),
      )
      ..drawPath(wire, nib(2.5, color: Color.lerp(ink, Colors.black, 0.35)!))
      ..drawPath(
        wire.shift(const Offset(-0.5, -0.5)),
        nib(0.9, color: Color.lerp(ink, Colors.white, 0.65)!),
      );
  }

  @override
  bool shouldRepaint(_MountPainter old) =>
      old.border != border ||
      old.foot != foot ||
      old.mount != mount ||
      old.ink != ink;
}

/// Small half circles all around [area], outside it.
Path waved(Rect area, double step) {
  final path = Path();
  final nx = (area.width / step).round(), ny = (area.height / step).round();
  final dx = area.width / nx, dy = area.height / ny;
  path.addRect(area);
  for (var i = 0; i < nx; i++) {
    final x = area.left + dx * (i + 0.5);
    for (final y in [area.top, area.bottom]) {
      path.addOval(Rect.fromCircle(center: Offset(x, y), radius: dx * 0.42));
    }
  }
  for (var i = 0; i < ny; i++) {
    final y = area.top + dy * (i + 0.5);
    for (final x in [area.left, area.right]) {
      path.addOval(Rect.fromCircle(center: Offset(x, y), radius: dy * 0.42));
    }
  }
  return path;
}

/// From an old brown print, 0, to the colors of the photo, 1.
ColorFilter developed(double t, {double opacity = 1}) {
  const sepia = [
    0.42, 0.60, 0.15, 0.0, 14.0, //
    0.36, 0.53, 0.13, 0.0, 6.0, //
    0.28, 0.42, 0.10, 0.0, -8.0, //
    0.0, 0.0, 0.0, 1.0, 0.0,
  ];
  return ColorFilter.matrix([
    for (var i = 0; i < 20; i++)
      (sepia[i] * (1 - t) + (i % 6 == 0 ? 1 : 0) * t) * (i == 18 ? opacity : 1),
  ]);
}

/// Stars joined by a line, as on the maps of sailors.
void constellation(
  Canvas canvas,
  Offset at,
  double w,
  math.Random r,
  double part,
) {
  final stars = [
    for (var i = 0; i < 6; i++)
      at.translate(
        w * (i / 5 - 0.5) + (r.nextDouble() - 0.5) * w * 0.12,
        (r.nextDouble() - 0.5) * w * 0.62,
      ),
  ];
  final line = Path()..addPolygon(stars, false);
  trace(canvas, line, part, nib(0.8, alpha: 0.35));
  for (final (i, s) in stars.indexed) {
    final p = (part * 6 - i).clamp(0.0, 1.0);
    final size = (i.isEven ? 5.5 : 3.6) * p;
    final star = Path();
    for (var k = 0; k < 8; k++) {
      final a = k * math.pi / 4, d = k.isEven ? size : size * 0.3;
      final q = s.translate(math.sin(a) * d, -math.cos(a) * d);
      k == 0 ? star.moveTo(q.dx, q.dy) : star.lineTo(q.dx, q.dy);
    }
    canvas.drawPath(star..close(), Paint()..color = const Color(0xCC26150A));
  }
}

void dunes(Canvas canvas, Offset at, double w, math.Random r, double part) {
  for (var i = 0; i < 3; i++) {
    final y = at.dy + i * 11.0, x = at.dx + (i.isOdd ? w * 0.18 : 0);
    final top = 11.0 + r.nextDouble() * 5;
    trace(
      canvas,
      Path()
        ..moveTo(x, y)
        ..quadraticBezierTo(
          x + w * 0.3,
          y - top * 1.6,
          x + w * 0.46,
          y - top * 0.7,
        )
        ..quadraticBezierTo(x + w * 0.52, y - 2, x + w * 0.82, y),
      part,
      nib(1.2, alpha: 0.6),
    );
    for (var k = 0; k < 5; k++) {
      final from = Offset(
        x + w * (0.48 + k * 0.05),
        y - top * (0.62 - k * 0.1),
      );
      canvas.drawLine(from, from.translate(-3, 5), nib(0.8, alpha: 0.4 * part));
    }
  }
}
