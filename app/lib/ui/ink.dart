import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'snap.dart';
import 'theme.dart';
import 'touch.dart';

/// The materials of the app: vellum, ink, footprints and wax.

bool still(BuildContext context) => MediaQuery.disableAnimationsOf(context);

// Vellum

/// Vellum lit by a candle. The sheet moves with what scrolls on it; the light
/// does not.
class Vellum extends StatefulWidget {
  const Vellum({super.key, required this.child});

  final Widget child;

  @override
  State<Vellum> createState() => _VellumState();
}

class _VellumState extends State<Vellum> {
  final _scrolled = ValueNotifier(0.0);

  static final _program = ui.FragmentProgram.fromAsset('shaders/paper.frag');

  // Drawn once: the same sheet serves every screen.
  static ui.Image? _sheet;
  static Size _size = Size.zero;
  static double _scale = 1;
  static final _ready = ValueNotifier(0);

  static Future<void> _draw(Size size, double scale) async {
    if (size.isEmpty || (size == _size && scale == _scale)) return;
    _size = size;
    _scale = scale;
    try {
      final shader = (await _program).fragmentShader();
      if (size != _size) return;
      final w = (size.width * scale).ceil(), h = (size.height * scale).ceil();
      shader
        ..setFloat(0, w.toDouble())
        ..setFloat(1, h.toDouble())
        ..setFloat(2, scale);
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawRect(
        Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
        Paint()..shader = shader,
      );
      final picture = recorder.endRecording();
      final image = await picture.toImage(w, h);
      picture.dispose();
      shader.dispose();
      if (size != _size) return image.dispose();
      final old = _sheet;
      _sheet = image;
      _ready.value++;
      // A frame may still be using it.
      if (old != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
      }
    } catch (_) {
      // Without shaders, the plain color stays.
    }
  }

  @override
  void dispose() {
    _scrolled.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scale = math.min(MediaQuery.devicePixelRatioOf(context), 2.0);
      unawaited(_draw(box.biggest, scale));
      return Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: CustomPaint(painter: _VellumPainter(_scrolled)),
          ),
          NotificationListener<ScrollUpdateNotification>(
            onNotification: (n) {
              if (n.depth == 0 && n.metrics.axis == Axis.vertical) {
                _scrolled.value = n.metrics.pixels;
              }
              return false;
            },
            child: widget.child,
          ),
        ],
      );
    },
  );
}

class _VellumPainter extends CustomPainter {
  _VellumPainter(this.scroll)
    : super(repaint: Listenable.merge([_VellumState._ready, scroll]));

  final ValueNotifier<double> scroll;

  @override
  void paint(Canvas canvas, Size size) =>
      paintVellum(canvas, size, scroll.value);

  @override
  bool shouldRepaint(_VellumPainter old) => old.scroll != scroll;
}

/// Changes when the sheet is drawn anew.
Listenable get vellumReady => _VellumState._ready;

void paintVellum(Canvas canvas, Size size, [double scroll = 0]) {
  final all = Offset.zero & size;
  canvas.drawRect(all, Paint()..color = Hue.paper);
  final sheet = _VellumState._sheet;
  if (sheet != null) {
    final scale = size.width / sheet.width;
    canvas.drawRect(
      all,
      Paint()
        ..filterQuality = FilterQuality.low
        ..shader = ui.ImageShader(
          sheet,
          TileMode.mirror,
          TileMode.mirror,
          (Matrix4.identity()
                ..translateByDouble(0, -scroll, 0, 1)
                ..scaleByDouble(scale, scale, 1, 1))
              .storage,
        ),
    );
  }
  // The candle stands above the middle; the corners stay in the dark.
  canvas.drawRect(
    all,
    Paint()
      ..blendMode = BlendMode.multiply
      ..shader = ui.Gradient.radial(
        Offset.zero,
        1,
        const [
          Color(0xFFFFFFFF),
          Color(0xFFFDF9F1),
          Color(0xFFF0DAB2),
          Color(0xFFCB9F66),
          Color(0xFF8A5A2C),
        ],
        const [0.25, 0.6, 0.8, 0.92, 1],
        TileMode.clamp,
        (Matrix4.identity()
              ..translateByDouble(size.width / 2, size.height * 0.4, 0, 1)
              ..scaleByDouble(size.width * 0.82, size.height * 0.82, 1, 1))
            .storage,
      ),
  );
}

// Drawing with a nib

Paint nib(double width, {double alpha = 1, Color color = Hue.ink}) => Paint()
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round
  ..color = color.withValues(alpha: alpha);

/// A soft shadow. Only for rounded rectangles, whose blur is computed directly:
/// any other shape is drawn aside then blurred, which is slow in a grid of
/// photos and crashes the software renderers of the Android emulator.
Paint shade(
  double blur, {
  double alpha = 1,
  Color color = const Color(0xFF301806),
}) => Paint()
  ..color = color.withValues(alpha: alpha)
  ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur);

/// Draws the first [part] of a path, as a pen would.
void trace(Canvas canvas, Path path, double part, Paint paint) {
  if (part >= 1) return canvas.drawPath(path, paint);
  if (part <= 0) return;
  for (final m in path.computeMetrics()) {
    canvas.drawPath(m.extractPath(0, m.length * part), paint);
  }
}

void mountain(Canvas c, Offset foot, double h, math.Random r, double part) {
  double j(double n) => (r.nextDouble() - 0.5) * n;
  final top = foot.translate(j(h * 0.2), -h);
  final left = foot.translate(-h * (0.62 + j(0.12)), 0);
  final right = foot.translate(h * (0.72 + j(0.12)), 0);
  final ridge = Path()
    ..moveTo(left.dx, left.dy)
    ..quadraticBezierTo(left.dx + h * 0.3, top.dy + h * 0.62, top.dx, top.dy)
    ..quadraticBezierTo(
      top.dx + h * 0.16,
      top.dy + h * 0.5,
      right.dx,
      right.dy,
    );
  trace(c, ridge, part, nib(1.5, alpha: 0.75));
  // Hatching on the side away from the light.
  for (var i = 1; i <= 6; i++) {
    final t = i / 7;
    final from = Offset.lerp(top, right, t)!.translate(-h * 0.05, h * 0.05);
    final to = Offset(
      from.dx - h * (0.14 + 0.1 * t),
      math.min(foot.dy, from.dy + h * 0.34 * (1.1 - t * 0.5)),
    );
    trace(
      c,
      Path()
        ..moveTo(from.dx, from.dy)
        ..lineTo(to.dx, to.dy),
      (part * 2 - 1).clamp(0, 1),
      nib(0.9, alpha: 0.5),
    );
  }
}

void tree(Canvas c, Offset foot, double h, math.Random r, double part) {
  final path = Path()
    ..moveTo(foot.dx, foot.dy)
    ..lineTo(foot.dx, foot.dy - h);
  for (var i = 0; i < 3; i++) {
    final y = foot.dy - h * (0.28 + i * 0.25), w = h * (0.34 - i * 0.08);
    path
      ..moveTo(foot.dx - w, y + h * 0.1)
      ..quadraticBezierTo(foot.dx - w * 0.2, y, foot.dx, y - h * 0.18)
      ..quadraticBezierTo(foot.dx + w * 0.2, y, foot.dx + w, y + h * 0.1);
  }
  trace(c, path, part, nib(1.1, alpha: 0.6));
}

void waves(Canvas c, Offset at, double w, math.Random r, double part) {
  for (var row = 0; row < 3; row++) {
    final path = Path();
    var x = at.dx + (row.isOdd ? w * 0.12 : 0) + r.nextDouble() * 6;
    final y = at.dy + row * 9;
    for (var i = 0; i < 3 - row % 2; i++) {
      path
        ..moveTo(x, y)
        ..relativeQuadraticBezierTo(w * 0.07, -6, w * 0.13, 0)
        ..relativeQuadraticBezierTo(w * 0.05, 3, w * 0.09, -1);
      x += w * 0.31;
    }
    trace(c, path, part, nib(1, alpha: 0.5, color: Hue.moss));
  }
}

/// A compass rose with eight points, half in ink.
void compass(Canvas c, Offset at, double r, double turn, double part) {
  c
    ..save()
    ..translate(at.dx, at.dy)
    ..rotate(turn);
  final circle = Path()
    ..addOval(Rect.fromCircle(center: Offset.zero, radius: r * 0.62));
  final outer = Path()
    ..addOval(Rect.fromCircle(center: Offset.zero, radius: r * 0.7));
  trace(c, circle, part, nib(1, alpha: 0.6));
  trace(c, outer, part, nib(0.7, alpha: 0.45));
  final ink = Paint()..color = Hue.ink.withValues(alpha: 0.72 * part);
  for (final (long, start) in [(r * 0.56, 0.5), (r, 0.0)]) {
    for (var i = 0; i < 4; i++) {
      final a = (i + start) * math.pi / 2 - math.pi / 2;
      Offset p(double angle, double d) =>
          Offset(math.cos(angle) * d, math.sin(angle) * d);
      final tip = p(a, long * part), side = long * 0.17;
      final l = p(a - math.pi / 4, side * 1.3);
      final m = p(a + math.pi / 4, side * 1.3);
      final light = Path()
        ..moveTo(0, 0)
        ..lineTo(l.dx, l.dy)
        ..lineTo(tip.dx, tip.dy)
        ..close();
      final dark = Path()
        ..moveTo(0, 0)
        ..lineTo(m.dx, m.dy)
        ..lineTo(tip.dx, tip.dy)
        ..close();
      c
        ..drawPath(
          light,
          Paint()..color = Hue.sheet.withValues(alpha: 0.7 * part),
        )
        ..drawPath(light, nib(0.9, alpha: 0.8 * part))
        ..drawPath(
          dark,
          i == 0 && start == 0
              ? (Paint()..color = Hue.oxblood.withValues(alpha: part))
              : ink,
        );
    }
  }
  c.restore();
}

/// One boot print, pointing up before being turned by [angle].
void footprint(
  Canvas c,
  Offset at,
  double angle,
  bool left,
  double alpha, {
  double size = 1,
  Color color = Hue.ink,
}) {
  c
    ..save()
    ..translate(at.dx, at.dy)
    ..rotate(angle)
    ..scale(left ? -size : size, size);
  final paint = Paint()..color = color.withValues(alpha: alpha);
  c
    ..drawPath(
      Path()
        ..moveTo(0.6, -8)
        ..cubicTo(4.4, -8, 4.6, -3.2, 3.4, 0.6)
        ..quadraticBezierTo(0.8, 1.6, -1.6, 0.6)
        ..cubicTo(-3.4, -3.4, -2.8, -8, 0.6, -8),
      paint,
    )
    ..drawPath(
      Path()
        ..moveTo(-1.4, 2.6)
        ..quadraticBezierTo(0.8, 3.4, 3.1, 2.6)
        ..cubicTo(3.5, 7.6, -1.2, 7.8, -1.4, 2.6),
      paint,
    )
    ..restore();
}

/// Footprints along a path. [walked] says how far someone has gone.
void walk(
  Canvas c,
  Path path,
  double walked, {
  double alpha = 0.85,
  double stride = 17,
  double size = 1,
  Color color = Hue.ink,
}) {
  for (final m in path.computeMetrics()) {
    var left = false;
    for (var d = stride / 2; d < m.length; d += stride) {
      left = !left;
      final reach = m.length * walked - d;
      if (reach <= 0) break;
      final t = m.getTangentForOffset(d)!;
      final angle = math.atan2(t.vector.dy, t.vector.dx);
      final side =
          Offset(-math.sin(angle), math.cos(angle)) *
          (left ? -4.6 : 4.6) *
          size;
      footprint(
        c,
        t.position + side,
        angle + math.pi / 2,
        left,
        alpha * (reach / 26).clamp(0, 1),
        size: size,
        color: color,
      );
    }
  }
}

void dashes(Canvas c, Path path, double part, Paint paint) {
  for (final m in path.computeMetrics()) {
    for (var d = 0.0; d < m.length * part; d += 15) {
      c.drawPath(m.extractPath(d, math.min(d + 8, m.length * part)), paint);
    }
  }
}

/// A landscape in the margins of a screen. It draws itself once.
class Terrain extends StatelessWidget {
  const Terrain({super.key, this.seed = 1});

  final int seed;

  @override
  Widget build(BuildContext context) => Once(
    duration: const Duration(milliseconds: 1800),
    builder: (context, t) => RepaintBoundary(
      child: CustomPaint(size: Size.infinite, painter: TerrainPainter(t, seed)),
    ),
  );
}

class TerrainPainter extends CustomPainter {
  const TerrainPainter(this.t, this.seed);

  final double t;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.Random(seed);
    double part(int i) => ((t * 2.2 - i * 0.07)).clamp(0.0, 1.0);
    final w = size.width, h = size.height;
    var i = 0;
    for (final (x, y, s) in [
      (0.13, 0.17, 46.0),
      (0.27, 0.185, 34.0),
      (0.04, 0.2, 30.0),
      (0.9, 0.94, 40.0),
      (0.78, 0.955, 52.0),
    ]) {
      mountain(canvas, Offset(w * x, h * y), s, r, part(i++));
    }
    for (var k = 0; k < 9; k++) {
      tree(
        canvas,
        Offset(
          w * (0.04 + r.nextDouble() * 0.34),
          h * (0.9 + r.nextDouble() * 0.07),
        ),
        15 + r.nextDouble() * 7,
        r,
        part(i++),
      );
    }
    compass(canvas, Offset(w * 0.84, h * 0.115), 34, 0.12, part(2));
  }

  @override
  bool shouldRepaint(TerrainPainter old) => old.t != t || old.seed != seed;
}

/// Plays from 0 to 1 once, when it appears.
class Once extends StatefulWidget {
  const Once({
    super.key,
    required this.builder,
    this.duration = const Duration(milliseconds: 700),
    this.delay = Duration.zero,
    this.curve = Curves.easeOutCubic,
    this.onEnd,
  });

  final VoidCallback? onEnd;
  final Widget Function(BuildContext context, double t) builder;
  final Duration duration, delay;
  final Curve curve;

  @override
  State<Once> createState() => _OnceState();
}

class _OnceState extends State<Once> with SingleTickerProviderStateMixin {
  late final _total = widget.delay + widget.duration;
  late final _play = AnimationController(vsync: this, duration: _total);
  late final _curve = CurvedAnimation(
    parent: _play,
    curve: Interval(
      widget.delay.inMicroseconds / _total.inMicroseconds,
      1,
      curve: widget.curve,
    ),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_play.isAnimating || _play.isCompleted) return;
    if (still(context)) {
      _play.value = 1;
    } else {
      unawaited(
        _play.forward().then((_) {
          if (mounted) widget.onEnd?.call();
        }),
      );
    }
  }

  @override
  void dispose() {
    _curve.dispose();
    _play.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _curve,
    builder: (context, _) => widget.builder(context, _curve.value),
  );
}

/// Someone walks in circles while there is something to wait for.
class Pacing extends StatefulWidget {
  const Pacing({super.key, this.color = Hue.ink, this.width = 120});

  final Color color;
  final double width;

  @override
  State<Pacing> createState() => _PacingState();
}

class _PacingState extends State<Pacing> with SingleTickerProviderStateMixin {
  late final _time = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..repeat();

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: Size(widget.width, 28),
      painter: _PacingPainter(_time, widget.color),
    ),
  );
}

class _PacingPainter extends CustomPainter {
  _PacingPainter(this.time, this.color) : super(repaint: time);

  final Animation<double> time;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const stride = 18.0;
    final n = (size.width / stride).floor();
    for (var i = 0; i < n; i++) {
      // Each step appears sharply, then fades behind the walker.
      final age = (time.value * (n + 4) - i) / 5;
      if (age < 0 || age > 1.4) continue;
      footprint(
        canvas,
        Offset((i + 0.5) * stride, size.height / 2 + (i.isEven ? -5 : 5)),
        math.pi / 2,
        i.isEven,
        (1.4 - age).clamp(0, 0.9),
        color: color,
      );
    }
  }

  @override
  bool shouldRepaint(_PacingPainter old) => old.color != color;
}

// Touch

/// Gives way under the finger, and springs back.
class Press extends StatefulWidget {
  const Press({
    super.key,
    required this.child,
    required this.onTap,
    this.label,
    this.selected,
    this.tooltip,
    this.depth = 0.05,
    this.tilt = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final String? label, tooltip;
  final bool? selected;
  final double depth;

  /// Leans towards the finger or the mouse, and catches the light.
  final bool tilt;

  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> {
  bool _down = false, _over = false, _focused = false;
  Offset _lean = Offset.zero, _touched = Offset.zero;
  int _drops = 0;

  void _leanTo(Offset at) {
    if (!widget.tilt || still(context)) return;
    final size = context.size;
    if (size == null || size.isEmpty) return;
    setState(
      () => _lean = Offset(
        (at.dx / size.width * 2 - 1).clamp(-1, 1),
        (at.dy / size.height * 2 - 1).clamp(-1, 1),
      ),
    );
  }

  Widget _leaning(Widget child) => !widget.tilt
      ? child
      : TweenAnimationBuilder(
          tween: Tween(end: _lean),
          duration: Duration(milliseconds: _lean == Offset.zero ? 620 : 160),
          curve: _lean == Offset.zero ? Curves.elasticOut : Curves.easeOut,
          child: child,
          builder: (_, lean, child) => lean == Offset.zero
              ? child!
              : Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, 0.0014)
                    ..rotateX(-lean.dy * 0.13)
                    ..rotateY(lean.dx * 0.13),
                  child: CustomPaint(
                    foregroundPainter: _Glint(lean),
                    child: child,
                  ),
                ),
        );

  void _release() => setState(() {
    _down = false;
    if (!_over) _lean = Offset.zero;
  });

  @override
  Widget build(BuildContext context) {
    final on = widget.onTap != null;
    final press = MetaData(
      metaData: Hand.answers,
      child: Semantics(
        button: true,
        enabled: on,
        selected: widget.selected,
        label: widget.label,
        child: FocusableActionDetector(
          enabled: on,
          mouseCursor: on ? SystemMouseCursors.click : MouseCursor.defer,
          onShowHoverHighlight: (v) => setState(() {
            _over = v;
            if (!v) _lean = Offset.zero;
          }),
          onShowFocusHighlight: (v) => setState(() => _focused = v),
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                widget.onTap!();
                return null;
              },
            ),
          },
          child: MouseRegion(
            opaque: false,
            onHover: on && widget.tilt ? (e) => _leanTo(e.localPosition) : null,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: on
                  ? (d) {
                      feel(Feel.tick);
                      setState(() {
                        _down = true;
                        _touched = d.localPosition;
                        _drops++;
                      });
                      _leanTo(d.localPosition);
                    }
                  : null,
              onTapUp: on ? (_) => _release() : null,
              onTapCancel: on ? _release : null,
              onTap: widget.onTap,
              child: AnimatedScale(
                scale: still(context)
                    ? 1
                    : _down
                    ? 1 - widget.depth
                    : _over
                    ? 1 + widget.depth * 0.3
                    : 1,
                duration: Duration(milliseconds: _down ? 70 : 380),
                curve: _down ? Curves.easeOut : Curves.elasticOut,
                child: DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    border: _focused
                        ? Border.all(
                            color: Theme.of(context).colorScheme.secondary,
                            width: 2,
                          )
                        : null,
                  ),
                  child: TweenAnimationBuilder(
                    tween: Tween(end: _drops.toDouble()),
                    duration: Duration(milliseconds: still(context) ? 0 : 520),
                    curve: Curves.easeOutCubic,
                    child: _leaning(widget.child),
                    builder: (_, t, child) => CustomPaint(
                      foregroundPainter: _Bloom(
                        _touched,
                        1 - (_drops - t).clamp(0, 1).toDouble(),
                        Theme.of(context).colorScheme.onSurface,
                      ),
                      child: child,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return widget.tooltip == null
        ? press
        : Tooltip(message: widget.tooltip, child: press);
  }
}

/// A drop of ink spreads where the finger landed.
class _Bloom extends CustomPainter {
  const _Bloom(this.at, this.t, this.color);

  final Offset at;
  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (t >= 1) return;
    canvas.drawCircle(
      at,
      12 + 44 * t,
      Paint()..color = color.withValues(alpha: 0.17 * (1 - t)),
    );
  }

  @override
  bool shouldRepaint(_Bloom old) => old.t != t || old.at != at;
}

/// Light on the raised side of something that leans.
class _Glint extends CustomPainter {
  const _Glint(this.lean);

  final Offset lean;

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size;
    final force = lean.distance.clamp(0.0, 1.0);
    canvas.drawRect(
      all,
      Paint()
        ..shader = ui.Gradient.radial(
          Alignment(-lean.dx, -lean.dy).withinRect(all),
          size.longestSide * 0.75,
          [
            Colors.white.withValues(alpha: 0.26 * force),
            Colors.white.withValues(alpha: 0),
          ],
        ),
    );
  }

  @override
  bool shouldRepaint(_Glint old) => old.lean != lean;
}

/// A number that rolls to its new value.
class Rolling extends StatelessWidget {
  const Rolling(this.value, {super.key, this.style});

  final int value;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: Duration(milliseconds: still(context) ? 0 : 320),
    switchInCurve: Curves.easeOutBack,
    switchOutCurve: Curves.easeIn,
    transitionBuilder: (child, animation) => ClipRect(
      child: SlideTransition(
        position: Tween(
          begin: Offset(0, child.key == ValueKey(value) ? 0.7 : -0.7),
          end: Offset.zero,
        ).animate(animation),
        child: FadeTransition(opacity: animation, child: child),
      ),
    ),
    child: Text('$value', key: ValueKey(value), style: style),
  );
}

// Going from one screen to another

/// Every screen lies on vellum; opening one throws a sheet on the map.
class SheetOver extends PageTransitionsBuilder {
  const SheetOver();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 460);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondary,
    Widget child,
  ) {
    // The first screen brings its own vellum, folded.
    final page = route.isFirst ? child : Vellum(child: child);
    if (still(context)) return FadeTransition(opacity: animation, child: page);
    final coming = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    final under = CurvedAnimation(
      parent: secondary,
      curve: Curves.easeInOutCubic,
    );
    return AnimatedBuilder(
      animation: Listenable.merge([coming, under]),
      child: page,
      builder: (context, child) {
        // A sheet thrown on the others: it lands straight. The one below
        // steps back into the shade.
        final away = 1 - coming.value, size = MediaQuery.sizeOf(context);
        final back = under.value;
        final sheet = Transform(
          alignment: Alignment.bottomCenter,
          transform: Matrix4.identity()
            ..translateByDouble(
              away * size.width * 0.16,
              away * size.height,
              0,
              1,
            )
            ..rotateZ(away * 0.14)
            ..scaleByDouble(1 - 0.05 * back, 1 - 0.05 * back, 1, 1),
          child: DecoratedBox(
            decoration: BoxDecoration(
              boxShadow: [
                if (away > 0)
                  const BoxShadow(
                    color: Color(0x99200F02),
                    blurRadius: 34,
                    offset: Offset(0, -6),
                  ),
              ],
            ),
            child: child,
          ),
        );
        return Stack(
          fit: StackFit.expand,
          children: [
            sheet,
            if (back > 0)
              IgnorePointer(
                child: ColoredBox(
                  color: Hue.ink.withValues(alpha: 0.42 * back),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Ink spreads from the finger until it covers the map.
class InkRoute<T> extends PageRouteBuilder<T> {
  InkRoute({required WidgetBuilder builder, this.from})
    : super(
        transitionDuration: const Duration(milliseconds: 620),
        reverseTransitionDuration: const Duration(milliseconds: 420),
        pageBuilder: (context, _, _) => builder(context),
        transitionsBuilder: (context, animation, secondary, child) {
          if (still(context)) {
            return FadeTransition(opacity: animation, child: child);
          }
          final spread = CurvedAnimation(
            parent: animation,
            curve: Curves.easeInOutCubic,
          );
          return AnimatedBuilder(
            animation: spread,
            child: child,
            builder: (context, child) => ClipPath(
              clipper: spread.value >= 1 ? null : _Blot(spread.value, from),
              clipBehavior: spread.value >= 1 ? Clip.none : Clip.antiAlias,
              child: ColoredBox(
                color: Hue.night,
                child: Opacity(
                  opacity: ((spread.value - 0.45) / 0.55).clamp(0, 1),
                  child: child,
                ),
              ),
            ),
          );
        },
      );

  final Offset? from;

  /// The middle of the widget that was touched.
  static Offset? of(BuildContext context) {
    final box = context.findRenderObject();
    return box is RenderBox && box.hasSize
        ? box.localToGlobal(box.size.center(Offset.zero))
        : null;
  }
}

class _Blot extends CustomClipper<Path> {
  const _Blot(this.t, this.from);

  final double t;
  final Offset? from;

  @override
  Path getClip(Size size) {
    final at = from ?? size.center(Offset.zero);
    final reach = [
      for (final corner in [
        Offset.zero,
        Offset(size.width, 0),
        Offset(0, size.height),
        Offset(size.width, size.height),
      ])
        (corner - at).distance,
    ].reduce(math.max);
    final r = t * reach * 1.25;
    final path = Path();
    for (var i = 0; i <= 120; i++) {
      final a = i / 120 * 2 * math.pi;
      // Fingers of ink run ahead of the blot.
      final edge =
          1 +
          0.07 * math.sin(a * 5 + 0.6) +
          0.05 * math.sin(a * 11 + 2 + t * 3) +
          0.025 * math.sin(a * 23 + 5 - t * 4);
      final p = at + Offset(math.cos(a), math.sin(a)) * r * edge;
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    return path..close();
  }

  @override
  bool shouldReclip(_Blot old) => old.t != t;
}

// Shapes

/// Edges cut by hand rather than by a machine.
class HandCut extends OutlinedBorder {
  const HandCut({super.side, this.radius = 9});

  final double radius;

  Path _path(Rect rect) {
    final w = rect.width, h = rect.height;
    final r = math.min(radius, rect.shortestSide / 3);
    final x = rect.left, y = rect.top;
    // Slightly different corners, and sides that bow a little.
    return Path()
      ..moveTo(x + r * 1.2, y + 0.6)
      ..quadraticBezierTo(x + w * 0.4, y - 1.1, x + w - r, y + 0.4)
      ..quadraticBezierTo(x + w - 0.5, y + 0.8, x + w - 0.4, y + r * 1.1)
      ..quadraticBezierTo(x + w + 0.9, y + h * 0.55, x + w - 0.9, y + h - r)
      ..quadraticBezierTo(x + w - 1, y + h - 0.6, x + w - r * 1.3, y + h - 0.5)
      ..quadraticBezierTo(x + w * 0.6, y + h + 1.2, x + r, y + h - 0.7)
      ..quadraticBezierTo(x + 0.4, y + h - 0.5, x + 0.8, y + h - r * 1.2)
      ..quadraticBezierTo(x - 0.9, y + h * 0.4, x + 0.6, y + r)
      ..quadraticBezierTo(x + 0.7, y + 1, x + r * 1.2, y + 0.6)
      ..close();
  }

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => _path(rect);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => _path(rect);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none) return;
    canvas.drawPath(_path(rect), side.toPaint()..style = PaintingStyle.stroke);
  }

  @override
  HandCut copyWith({BorderSide? side}) =>
      HandCut(side: side ?? this.side, radius: radius);

  @override
  ShapeBorder scale(double t) =>
      HandCut(side: side.scale(t), radius: radius * t);

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.width);
}
