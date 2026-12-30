import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../core/i18n.dart';
import 'ease.dart';
import 'ink.dart';
import 'light.dart';
import 'sign.dart';
import 'theme.dart';
import 'touch.dart';
import 'wax.dart';

// Torn paper

/// Goes from the last point of [path] to [to] the way paper rips.
void rip(Path path, Offset from, Offset to, math.Random r, [double rough = 1]) {
  final way = to - from, n = math.max(2, way.distance ~/ 3.2);
  final side = Offset(-way.dy, way.dx) / math.max(way.distance, 0.01);
  var drift = 0.0;
  for (var i = 1; i < n; i++) {
    drift = drift * 0.6 + (r.nextDouble() - 0.5) * 2.6 * rough;
    final p = from + way * (i / n) + side * drift;
    path.lineTo(p.dx, p.dy);
  }
  path.lineTo(to.dx, to.dy);
}

/// The outline of a piece of paper whose corners did not all survive, and the
/// rips alone, where the white of the fibers shows.
({Path outline, Path rips}) torn(Rect box, int seed, {double size = 15}) {
  final r = math.Random(seed);
  final outline = Path(), rips = Path();
  final most = math.min(size, box.shortestSide * 0.36);
  final corners = [box.topLeft, box.topRight, box.bottomRight, box.bottomLeft];
  // Never the four of them, never none.
  final worst = r.nextInt(4);
  for (var i = 0; i < 4; i++) {
    final at = corners[i];
    final before = corners[(i + 3) % 4] - at, after = corners[(i + 1) % 4] - at;
    final gone = i == worst || r.nextDouble() < 0.3;
    final a = most * (gone ? 0.6 + 0.4 * r.nextDouble() : 0.14);
    final b = most * (gone ? 0.45 + 0.7 * r.nextDouble() : 0.14);
    final from = at + before / math.max(before.distance, 1) * a;
    final to = at + after / math.max(after.distance, 1) * b;
    i == 0
        ? outline.moveTo(from.dx, from.dy)
        : outline.lineTo(from.dx, from.dy);
    if (gone) {
      final same = r.nextInt(1 << 20);
      rip(outline, from, to, math.Random(same));
      rips.moveTo(from.dx, from.dy);
      rip(rips, from, to, math.Random(same));
    } else {
      outline.quadraticBezierTo(at.dx, at.dy, to.dx, to.dy);
    }
  }
  return (outline: outline..close(), rips: rips);
}

/// A sheet with torn corners.
class Torn extends OutlinedBorder {
  const Torn({super.side, this.seed = 5, this.size = 28});

  final int seed;
  final double size;

  Path _path(Rect rect) => plain
      ? (Path()..addRRect(RRect.fromRectXY(rect, 6, 6)))
      : torn(rect, seed, size: size).outline;

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => _path(rect);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => _path(rect);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (plain) {
      canvas.drawPath(_path(rect), nib(2));
      return;
    }
    canvas.drawPath(
      torn(rect, seed, size: size).rips,
      nib(1.8, color: const Color(0xFFFFFBF0), alpha: 0.9),
    );
    if (side.style == BorderStyle.none) return;
    canvas.drawPath(_path(rect), side.toPaint()..style = PaintingStyle.stroke);
  }

  @override
  Torn copyWith({BorderSide? side}) =>
      Torn(side: side ?? this.side, seed: seed, size: size);

  @override
  ShapeBorder scale(double t) =>
      Torn(side: side.scale(t), seed: seed, size: size * t);

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.width);
}

/// What a button is made of.
enum Stock {
  /// A scrap of the map.
  paper,

  /// A strip dipped in ink.
  ink,

  /// Black card, on the dark screens around the photos.
  card,
}

/// A scrap of paper or of ink one can press. The light runs over it.
class Scrap extends StatelessWidget {
  const Scrap({
    super.key,
    required this.stock,
    required this.child,
    this.seed = 0,
    this.pressed = false,
    this.off = false,
    this.flat = false,
  });

  final Stock stock;
  final int seed;
  final bool pressed, off;

  /// Lies on the page, without a shadow.
  final bool flat;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
    tween: Tween(end: pressed ? 1.0 : 0.0),
    duration: Duration(milliseconds: still(context) || pressed ? 60 : 420),
    curve: pressed ? Curves.easeOut : Ease.wobble,
    child: child,
    builder: (_, down, child) => Transform.scale(
      scale: still(context) ? 1 : 1 - 0.045 * down,
      child: CustomPaint(
        painter: _ScrapPainter(stock, seed, down.clamp(0, 1), off, flat),
        child: child,
      ),
    ),
  );
}

class _ScrapPainter extends CustomPainter {
  _ScrapPainter(this.stock, this.seed, this.down, this.off, this.flat)
    : super(repaint: Light.lean);

  final Stock stock;
  final int seed;
  final double down;
  final bool off, flat;

  Size? _size;
  late ({Path outline, Path rips}) _shape;

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size, lean = Light.lean.value;
    if (_size != size) {
      _size = size;
      // Buttons of different sizes are not torn the same way.
      _shape = torn(all, seed ^ (size.width * 7 + size.height).round());
    }
    final (light, dark, edge) = switch (stock) {
      Stock.paper => (
        const Color(0xFFFFF3D2),
        const Color(0xFFE9D09B),
        Hue.soft,
      ),
      Stock.ink => (const Color(0xFF4B2F1B), const Color(0xFF1D0F06), Hue.gold),
      Stock.card => (
        const Color(0xFF383634),
        const Color(0xFF222120),
        Hue.gold,
      ),
    };
    if (plain) {
      final box = RRect.fromRectXY(all, 6, 6);
      canvas
        ..drawRRect(
          box,
          Paint()
            ..color = switch (stock) {
              Stock.paper => Color.lerp(
                Colors.white,
                Colors.black,
                0.1 * down,
              )!,
              Stock.ink => Colors.black,
              Stock.card => Color.lerp(Colors.black, Colors.white, 0.2 * down)!,
            },
        )
        ..drawRRect(
          box,
          nib(2, color: stock == Stock.card ? Colors.white : Colors.black),
        );
      return;
    }
    if (!flat && !off) {
      canvas.drawRRect(
        RRect.fromRectXY(
          all.deflate(2).shift(Offset(-lean.dx * 3, 3.5 - 2.5 * down)),
          4,
          4,
        ),
        shade(3.4 - 2 * down, alpha: stock == Stock.card ? 0.8 : 0.42),
      );
    }
    final (:outline, :rips) = _shape;
    final dim = off ? 0.45 : 1.0;
    canvas
      ..drawPath(
        outline,
        Paint()
          ..shader = ui.Gradient.linear(all.topLeft, all.bottomRight, [
            Color.lerp(light, dark, 0.7 * down)!.withValues(alpha: dim),
            dark.withValues(alpha: dim),
          ]),
      )
      ..save()
      ..clipPath(outline);
    // The mirrored candle.
    final spot = Offset(
      size.width * (0.22 + lean.dx * 0.95),
      size.height * (-0.1 + lean.dy * 1.4),
    );
    canvas.drawRect(
      all,
      Paint()
        ..shader = ui.Gradient.radial(spot, math.max(size.width * 0.55, 46), [
          const Color(0xFFFFEFC9).withValues(
            alpha:
                dim *
                (1 - 0.7 * down) *
                switch (stock) {
                  Stock.paper => 0.75,
                  Stock.ink => 0.34,
                  Stock.card => 0.22,
                },
          ),
          const Color(0x00FFEFC9),
        ]),
    );
    // Fibers, or the grain of the card.
    final r = math.Random(seed + 3);
    for (var i = 0; i < size.width / 9; i++) {
      final p = Offset(
        r.nextDouble() * size.width,
        r.nextDouble() * size.height,
      );
      canvas.drawLine(
        p,
        p + Offset.fromDirection(r.nextDouble() * 6.3, 2 + 5 * r.nextDouble()),
        nib(
          0.6,
          color: stock == Stock.paper ? Hue.soft : Colors.white,
          alpha: 0.10 * dim,
        ),
      );
    }
    canvas
      ..restore()
      ..drawPath(outline, nib(0.9, color: edge, alpha: 0.4 * dim))
      ..drawPath(
        rips,
        nib(
          1.7,
          color: stock == Stock.paper
              ? const Color(0xFFFFFDF6)
              : const Color(0xFFC9AE80),
          alpha: 0.9 * dim,
        ),
      );
  }

  @override
  bool shouldRepaint(_ScrapPainter old) =>
      old.stock != stock ||
      old.seed != seed ||
      old.down != down ||
      old.off != off;
}

/// Every button of the app is a [Scrap], those of dialogs included.
ButtonLayerBuilder scrapOf(Stock stock, {int seed = 0}) =>
    (context, states, child) => Scrap(
      stock: stock,
      seed: seed,
      pressed: states.contains(WidgetState.pressed),
      off: states.contains(WidgetState.disabled),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: states.contains(WidgetState.focused)
              ? Border.all(
                  color: Theme.of(context).colorScheme.secondary,
                  width: 2,
                )
              : null,
        ),
        child: child,
      ),
    );

/// A small round button with a sign drawn on it.
class SignButton extends StatelessWidget {
  const SignButton(
    this.sign, {
    super.key,
    required this.tooltip,
    required this.onTap,
    this.selected,
    this.size = 24,
    this.color,
  });

  final Signs sign;
  final String tooltip;
  final VoidCallback? onTap;
  final bool? selected;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final on = onTap != null;
    return Press(
      depth: 0.16,
      tooltip: tooltip,
      selected: selected,
      onTap: onTap,
      child: SizedBox.square(
        dimension: 48,
        child: Center(
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 200),
            opacity: on ? 1 : 0.35,
            child: Sign(
              sign,
              size: size,
              color: color ?? Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}

// Choices

/// A drop of wax that slides in its groove: stamped when on.
class Toggle extends StatelessWidget {
  const Toggle({
    super.key,
    required this.value,
    required this.onChanged,
    required this.title,
    this.text,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final String title;
  final String? text;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      toggled: value,
      child: Press(
        depth: 0.015,
        onTap: () {
          if (!value) feel(Feel.stamp);
          onChanged(!value);
        },
        child: Entry(
          title: title,
          text: text,
          end: TweenAnimationBuilder(
            tween: Tween(end: value ? 1.0 : 0.0),
            duration: Duration(milliseconds: still(context) ? 0 : 460),
            curve: Ease.settle,
            builder: (_, t, _) => SizedBox(
              width: 66,
              height: 40,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(child: CustomPaint(painter: _Groove(t))),
                  Positioned(
                    left: 26 * t,
                    top: 0,
                    child: Seal(size: 40, press: ((t - 0.5) * 2).clamp(0, 1)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _Groove extends CustomPainter {
  const _Groove(this.t);

  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final box = RRect.fromRectXY(
      Rect.fromLTRB(6, size.height * 0.26, size.width - 6, size.height * 0.74),
      12,
      12,
    );
    canvas
      ..drawRRect(
        box,
        Paint()
          ..color = Color.lerp(
            const Color(0x3326150A),
            Hue.moss.withValues(alpha: 0.55),
            t.clamp(0, 1),
          )!,
      )
      ..drawRRect(box, nib(plain ? 2 : 1.3, alpha: plain ? 1 : 0.7))
      ..drawRRect(
        box.shift(const Offset(0, 1.4)),
        nib(0.8, color: Colors.white, alpha: 0.4),
      );
  }

  @override
  bool shouldRepaint(_Groove old) => old.t != t;
}

/// One line of a list: what it is, what to know, and what can be done.
class Entry extends StatelessWidget {
  const Entry({
    super.key,
    required this.title,
    this.text,
    this.start,
    this.end,
    this.onTap,
  });

  final String title;
  final String? text;
  final Widget? start, end;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final line = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 60),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 8, 14, 8),
        child: Row(
          spacing: 14,
          children: [
            ?start,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: type.bodyLarge),
                  if (text case final text?)
                    Text(
                      text,
                      style: type.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            ?end,
          ],
        ),
      ),
    );
    return onTap == null
        ? line
        : Press(depth: 0.015, onTap: onTap, child: line);
  }
}

/// One of a few, ticked with a pen.
class Tick extends StatelessWidget {
  const Tick({
    super.key,
    required this.on,
    required this.onTap,
    required this.title,
    this.text,
  });

  final bool on;
  final VoidCallback onTap;
  final String title;
  final String? text;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      inMutuallyExclusiveGroup: true,
      checked: on,
      child: Entry(
        onTap: onTap,
        title: title,
        text: text,
        start: SizedBox.square(
          dimension: 30,
          child: Stack(
            alignment: Alignment.center,
            children: [
              const Sign(Signs.ring, size: 28),
              Drawn(on, Signs.check, size: 30, color: Hue.oxblood),
            ],
          ),
        ),
      ),
    ),
  );
}

/// The value of a choice. A scroll unrolls below it with the others.
class Choice<T> extends StatelessWidget {
  const Choice({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.label,
  });

  final T value;
  final List<(T, String)> options;
  final ValueChanged<T> onChanged;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final text = options.where((o) => o.$1 == value).firstOrNull?.$2 ?? '';
    return Semantics(
      label: label,
      value: text,
      child: Press(
        onTap: () async {
          final to = await unroll(context, options, current: value);
          if (to != null && to != value) onChanged(to);
        },
        child: Scrap(
          stock: Stock.paper,
          seed: 21,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                Text(text, style: Theme.of(context).textTheme.titleMedium),
                const Sign(Signs.down, size: 18),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Unrolls a scroll next to [anchor] and answers what was chosen on it.
Future<T?> unroll<T>(
  BuildContext anchor,
  List<(T, String)> options, {
  T? current,
}) {
  final box = anchor.findRenderObject()! as RenderBox;
  final over = Navigator.of(anchor).overlay!.context.findRenderObject()!;
  hear('slide');
  return Navigator.push(
    anchor,
    _ScrollRoute<T>(
      box.localToGlobal(Offset.zero, ancestor: over) & box.size,
      options,
      current,
      InheritedTheme.capture(from: anchor, to: Navigator.of(anchor).context),
    ),
  );
}

class _ScrollRoute<T> extends PopupRoute<T> {
  _ScrollRoute(this.from, this.options, this.current, this.themes);

  final Rect from;
  final List<(T, String)> options;
  final T? current;
  final CapturedThemes themes;

  static const _line = 54.0;

  @override
  Color? get barrierColor => const Color(0x3326150A);

  @override
  bool get barrierDismissible => true;

  @override
  String? get barrierLabel => 'close';

  @override
  Duration get transitionDuration => const Duration(milliseconds: 420);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 200);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondary,
  ) {
    final screen = MediaQuery.sizeOf(context);
    final safe = MediaQuery.paddingOf(context);
    final longest = options.fold(0, (n, o) => math.max(n, o.$2.length));
    final width = math.min(
      math.max(from.width, 74 + longest * 11.5),
      screen.width - 24,
    );
    final height = math.min(options.length * _line + 34, screen.height * 0.6);
    final below = from.bottom + 6 + height < screen.height - safe.bottom - 8;
    final roll = CurvedAnimation(
      parent: animation,
      curve: Ease.out,
      reverseCurve: Ease.away.flipped,
    );
    final sheet = Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 17),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (value, text) in options)
                  Press(
                    selected: value == current,
                    onTap: () => Navigator.pop(context, value),
                    child: SizedBox(
                      height: _line,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Row(
                          spacing: 10,
                          children: [
                            Expanded(
                              child: Text(
                                text,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: plain ? null : headline,
                                  fontSize: 21,
                                  color: value == current
                                      ? Hue.oxblood
                                      : Hue.ink,
                                ),
                              ),
                            ),
                            if (value == current)
                              const Sign(
                                Signs.check,
                                size: 22,
                                color: Hue.oxblood,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    return themes.wrap(
      Stack(
        children: [
          Positioned(
            left: (from.center.dx - width / 2).clamp(
              12.0,
              screen.width - width - 12,
            ),
            top: below ? from.bottom + 6 : null,
            bottom: below ? null : screen.height - from.top + 6,
            width: width,
            height: height,
            child: still(context)
                ? CustomPaint(painter: const _RollPainter(1, 1), child: sheet)
                : AnimatedBuilder(
                    animation: roll,
                    child: sheet,
                    builder: (_, sheet) => Opacity(
                      opacity: (animation.value * 6).clamp(0, 1),
                      child: CustomPaint(
                        painter: _RollPainter(roll.value, below ? 1 : -1),
                        child: ClipRect(
                          clipper: _Unrolled(roll.value, below),
                          child: sheet,
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _Unrolled extends CustomClipper<Rect> {
  const _Unrolled(this.t, this.down);

  final double t;
  final bool down;

  @override
  Rect getClip(Size size) {
    final h = 16 + (size.height - 32) * t;
    return down
        ? Rect.fromLTWH(0, 0, size.width, h)
        : Rect.fromLTWH(0, size.height - h, size.width, h);
  }

  @override
  bool shouldReclip(_Unrolled old) => old.t != t;
}

/// Two rolls of paper and what is unrolled between them.
class _RollPainter extends CustomPainter {
  const _RollPainter(this.t, this.way);

  final double t;
  final int way;

  @override
  void paint(Canvas canvas, Size size) {
    final far = 16 + (size.height - 32) * t;
    final sheet = way > 0
        ? Rect.fromLTRB(7, 8, size.width - 7, far)
        : Rect.fromLTRB(7, size.height - far, size.width - 7, size.height - 8);
    if (plain) {
      canvas
        ..drawRect(sheet, Paint()..color = Colors.white)
        ..drawRect(sheet, nib(2));
      return;
    }
    canvas
      ..drawRRect(
        RRect.fromRectXY(sheet.shift(const Offset(0, 5)), 4, 4),
        shade(9, alpha: 0.5),
      )
      ..drawRect(
        sheet,
        Paint()
          ..shader = ui.Gradient.linear(
            sheet.topLeft,
            sheet.bottomLeft,
            const [
              Color(0xFFD9BE86),
              Color(0xFFF9EBC6),
              Color(0xFFF3E1B4),
              Color(0xFFCDB07A),
            ],
            const [0, 0.12, 0.88, 1],
          ),
      );
    for (final x in [sheet.left, sheet.right]) {
      canvas.drawLine(
        Offset(x, sheet.top),
        Offset(x, sheet.bottom),
        nib(0.8, color: Hue.soft, alpha: 0.5),
      );
    }
    for (final y in [sheet.top, sheet.bottom]) {
      final roll = RRect.fromRectXY(
        Rect.fromCenter(
          center: Offset(size.width / 2, y),
          width: size.width,
          height: 15,
        ),
        7.5,
        7.5,
      );
      canvas
        ..drawRRect(roll.shift(const Offset(0, 3)), shade(3, alpha: 0.45))
        ..drawRRect(
          roll,
          Paint()
            ..shader = ui.Gradient.linear(
              Offset(0, y - 8),
              Offset(0, y + 8),
              const [
                Color(0xFFE6CD97),
                Color(0xFFFFF4D6),
                Color(0xFFB08F58),
                Color(0xFF8C6C3B),
              ],
              const [0, 0.3, 0.8, 1],
            ),
        )
        ..drawRRect(roll, nib(0.8, color: Hue.soft, alpha: 0.6));
      for (final x in [7.0, size.width - 7]) {
        canvas.drawCircle(
          Offset(x, y),
          3.6,
          nib(1.1, color: Hue.soft, alpha: 0.75),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_RollPainter old) => old.t != t;
}

// Notes

/// A note dropped on the map, for the few questions there are.
Future<T?> showNote<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  hear('slide');
  final themes = InheritedTheme.capture(
    from: context,
    to: Navigator.of(context, rootNavigator: true).context,
  );
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: const Color(0x8F1A0D04),
    transitionDuration: const Duration(milliseconds: 460),
    pageBuilder: (context, _, _) =>
        SafeArea(child: themes.wrap(Builder(builder: builder))),
    transitionBuilder: (context, animation, _, child) {
      if (still(context)) {
        return FadeTransition(opacity: animation, child: child);
      }
      final fall = CurvedAnimation(
        parent: animation,
        curve: Ease.out,
        reverseCurve: Ease.away.flipped,
      );
      return AnimatedBuilder(
        animation: fall,
        child: child,
        builder: (_, child) {
          final up = 1 - fall.value;
          return Opacity(
            opacity: (1 - up * 1.4).clamp(0, 1),
            child: Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0011)
                ..translateByDouble(0, -70 * up, 0, 1)
                ..rotateX(0.5 * up)
                ..rotateZ(-0.05 * up)
                ..scaleByDouble(1 + 0.12 * up, 1 + 0.12 * up, 1, 1),
              child: child,
            ),
          );
        },
      );
    },
  );
}

/// A line drawn under what one writes, never quite straight.
class InkLine extends InputBorder {
  const InkLine({
    super.borderSide = const BorderSide(color: Hue.soft, width: 1.5),
  });

  @override
  bool get isOutline => false;

  @override
  InkLine copyWith({BorderSide? borderSide}) =>
      InkLine(borderSide: borderSide ?? this.borderSide);

  @override
  EdgeInsetsGeometry get dimensions =>
      EdgeInsets.only(bottom: borderSide.width);

  @override
  InkLine scale(double t) => InkLine(borderSide: borderSide.scale(t));

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRect(rect);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRect(rect);

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) => a is InkLine
      ? InkLine(borderSide: BorderSide.lerp(a.borderSide, borderSide, t))
      : super.lerpFrom(a, t);

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) => b is InkLine
      ? InkLine(borderSide: BorderSide.lerp(borderSide, b.borderSide, t))
      : super.lerpTo(b, t);

  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    double? gapStart,
    double gapExtent = 0,
    double gapPercentage = 0,
    TextDirection? textDirection,
  }) {
    final y = rect.bottom - 1;
    final line = Path()..moveTo(rect.left, y);
    for (var x = 6.0; x <= rect.width; x += 6) {
      line.lineTo(
        rect.left + x,
        y + 0.8 * math.sin(x / 31) + 0.5 * math.sin(x / 9 + 1),
      );
    }
    canvas.drawPath(line, borderSide.toPaint()..strokeCap = StrokeCap.round);
  }
}

/// A brass bead on a ruled line.
class Bead extends SliderComponentShape {
  const Bead();

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) =>
      const Size.square(30);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final r = 11 + 3 * activationAnimation.value, lean = Light.lean.value;
    context.canvas
      ..drawRRect(
        RRect.fromRectXY(
          Rect.fromCircle(center: center.translate(0, 3), radius: r),
          r,
          r,
        ),
        shade(3.5, alpha: 0.8, color: Colors.black),
      )
      ..drawCircle(
        center,
        r,
        Paint()
          ..shader = ui.Gradient.radial(
            center + Offset(-0.35 + lean.dx * 0.5, -0.4 + lean.dy * 0.5) * r,
            r * 1.5,
            const [Color(0xFFFFF2C8), Hue.gold, Color(0xFF6E4B14)],
            const [0, 0.42, 1],
          ),
      )
      ..drawCircle(
        center,
        r * 0.42,
        nib(1.2, color: const Color(0xFF5A3C0E), alpha: 0.6),
      );
  }
}

class Ruler extends SliderTrackShape with BaseSliderTrackShape {
  const Ruler();

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isEnabled = false,
    bool isDiscrete = false,
    required TextDirection textDirection,
  }) {
    final track = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
    );
    final y = track.center.dy, canvas = context.canvas;
    canvas.drawLine(
      track.centerLeft,
      track.centerRight,
      nib(1.4, color: Hue.nightSoft, alpha: 0.7),
    );
    for (var i = 0; i <= 20; i++) {
      final x = track.left + track.width * i / 20;
      final tall = i == 10 ? 9.0 : (i % 5 == 0 ? 6.0 : 3.5);
      canvas.drawLine(
        Offset(x, y - tall),
        Offset(x, y + tall),
        nib(1.2, color: Hue.nightSoft, alpha: i % 5 == 0 ? 0.9 : 0.5),
      );
    }
    // How far from the middle, where nothing changes.
    canvas.drawLine(
      Offset(track.center.dx, y),
      thumbCenter,
      nib(3, color: Hue.gold),
    );
  }
}

/// A few names on a line, one of them underlined.
class Tabs<T> extends StatelessWidget {
  const Tabs({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final T value;
  final List<(T, String)> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    spacing: 6,
    children: [
      for (final (v, text) in options)
        Press(
          selected: v == value,
          onTap: () => onChanged(v),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Underlined(
                  v == value,
                  child: Text(
                    text,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: v == value
                          ? Theme.of(context).colorScheme.onSurface
                          : Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

/// A stroke of the pen under what is chosen.
class Underlined extends StatelessWidget {
  const Underlined(this.on, {super.key, required this.child});

  final bool on;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
    tween: Tween(end: on ? 1.0 : 0.0),
    duration: Duration(milliseconds: still(context) ? 0 : 380),
    curve: Ease.out,
    child: child,
    builder: (context, t, child) => CustomPaint(
      foregroundPainter: _UnderlinePainter(
        t,
        Theme.of(context).colorScheme.secondary,
      ),
      child: child,
    ),
  );
}

class _UnderlinePainter extends CustomPainter {
  const _UnderlinePainter(this.t, this.color);

  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0) return;
    final y = size.height + 3;
    stroke(
      canvas,
      Path()
        ..moveTo(-3, y)
        ..quadraticBezierTo(size.width * 0.4, y + 3, size.width + 4, y - 1.5),
      2.8,
      color,
      t,
    );
  }

  @override
  bool shouldRepaint(_UnderlinePainter old) => old.t != t || old.color != color;
}

/// Back to what lies below.
class Leave extends StatelessWidget {
  const Leave({super.key});

  @override
  Widget build(BuildContext context) => SignButton(
    Signs.undo,
    tooltip: tr('Back'),
    onTap: () => Navigator.maybePop(context),
  );
}
