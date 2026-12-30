import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'ease.dart';
import 'ink.dart';
import 'light.dart';
import 'theme.dart';
import 'widgets.dart';

/// A wax seal: verdigris for a kept photo, red for a call to act, or one of the
/// five colors. The wax was sculpted and rendered beforehand: tool/seals.py.
class Seal extends StatelessWidget {
  const Seal({
    super.key,
    this.size = 44,
    this.color = Hue.moss,
    this.emblem = Emblem.check,
    this.light = candle,
    this.press = 1,
    this.seed = 3,
  });

  /// Where the light usually comes from.
  static const candle = Offset(-0.55, -0.70);

  /// How much wax there is in a picture, the rest is room for its edges.
  static const inner = 0.80;

  final double size, press, seed;
  final Color color;
  final Emblem emblem;
  final Offset light;

  String get _name {
    final wax = _Wax.names[color.toARGB32()] ?? 'moss';
    return switch (wax) {
      'moss' => const [
        'moss_check',
        'moss_check2',
        'moss_check3',
      ][seed.round() % 3],
      'oxblood' => switch (emblem) {
        Emblem.key => 'oxblood_key',
        Emblem.photos => 'oxblood_photos',
        Emblem.scan => 'oxblood_scan',
        _ => 'oxblood_prints',
      },
      _ => wax,
    };
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _SealPainter(this, _name, MediaQuery.devicePixelRatioOf(context)),
  );
}

class _SealPainter extends CustomPainter {
  _SealPainter(this.seal, this.name, this.ratio)
    : super(repaint: Listenable.merge([_Wax.ready, Light.lean]));

  final Seal seal;
  final String name;
  final double ratio;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide / 2, at = size.center(Offset.zero);
    final lean = Light.lean.value;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCircle(
          center: at.translate(-lean.dx * r * 0.06, r * 0.1),
          radius: r * 0.92,
        ),
        Radius.circular(r * 0.92),
      ),
      shade(r * 0.12, alpha: 0.5, color: const Color(0xFF1C0D03)),
    );
    final side = r * 2 / Seal.inner;
    // Wax not stamped yet is a smooth drop.
    if (seal.press < 1) _draw(canvas, 'moss_drop', at, side, 1);
    if (seal.press > 0) _draw(canvas, name, at, side, seal.press);
  }

  void _draw(Canvas canvas, String name, Offset at, double side, double part) {
    final wax = _Wax.of(name, side * ratio);
    if (wax == null) return;
    final area = Rect.fromLTWH(0, 0, side, side);
    canvas
      ..save()
      ..translate(at.dx - side / 2, at.dy - side / 2);
    if (_Wax.shader case final shader?) {
      final light = seal.light + Light.lean.value * 1.5;
      shader
        ..setFloat(0, side)
        ..setFloat(1, side)
        ..setFloat(2, light.dx)
        ..setFloat(3, light.dy)
        ..setFloat(4, part)
        ..setImageSampler(0, wax.body, filterQuality: FilterQuality.low)
        ..setImageSampler(1, wax.relief, filterQuality: FilterQuality.low);
      canvas.drawRect(area, Paint()..shader = shader);
    } else {
      paintImage(
        canvas: canvas,
        rect: area,
        image: wax.body,
        opacity: part,
        filterQuality: FilterQuality.medium,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SealPainter old) =>
      old.name != name ||
      old.ratio != ratio ||
      old.seal.light != seal.light ||
      old.seal.press != seal.press;
}

typedef _Cast = ({ui.Image body, ui.Image relief});

abstract final class _Wax {
  static final names = {
    Hue.moss.toARGB32(): 'moss',
    Hue.oxblood.toARGB32(): 'oxblood',
    for (final MapEntry(:key, :value) in starColors.entries)
      value.toARGB32(): key.name,
  };

  static ui.FragmentShader? _shader;
  static final ready = ValueNotifier(0);
  static bool _asked = false;

  /// Smaller copies are made for small seals: they stay crisp.
  static const _sizes = [96, 176, 304, 448];
  static final _casts = <(String, int), _Cast?>{};

  /// Ready for the first image of the app.
  static Future<void> warm() async {
    shader;
    _casts[('oxblood_prints', _sizes.last)] = null;
    await _cast('oxblood_prints', _sizes.last);
  }

  static ui.FragmentShader? get shader {
    if (!_asked) {
      _asked = true;
      unawaited(
        ui.FragmentProgram.fromAsset('shaders/wax.frag').then((p) {
          _shader = p.fragmentShader();
          ready.value++;
        }, onError: (_) {}),
      );
    }
    return _shader;
  }

  static _Cast? of(String name, double pixels) {
    final size = _sizes.firstWhere(
      (s) => s >= pixels * 0.9,
      orElse: () => _sizes.last,
    );
    if (!_casts.containsKey((name, size))) {
      _casts[(name, size)] = null;
      unawaited(_cast(name, size));
    }
    // Another size will do until this one is there.
    return _casts[(name, size)] ??
        _sizes.map((s) => _casts[(name, s)]).nonNulls.firstOrNull;
  }

  static Future<void> _cast(String name, int size) async {
    Future<ui.Image> read(String file, int size) async {
      final codec = await ui.instantiateImageCodecFromBuffer(
        await rootBundle.loadBuffer('assets/wax/$file.webp'),
        targetWidth: size,
      );
      final image = (await codec.getNextFrame()).image;
      codec.dispose();
      return image;
    }

    final both = await Future.wait([
      read(name, size),
      read('${name}_n', math.min(size, 224)),
    ]);
    _casts[(name, size)] = (body: both[0], relief: both[1]);
    ready.value++;
  }
}

/// What a stamp leaves in the wax.
enum Emblem { none, check, key, photos, prints, scan }

/// So that the app opens on the seal of its splash screen, not on a hole.
Future<void> warmWax() =>
    _Wax.warm().timeout(const Duration(seconds: 1), onTimeout: () {});

/// A seal in the light of a candle: a gleam runs over it now and then, and the
/// wax gives way under the finger.
class LiveSeal extends StatefulWidget {
  const LiveSeal({
    super.key,
    this.size = 68,
    this.color = Hue.moss,
    this.emblem = Emblem.check,
    this.down = false,
    this.seed = 3,
  });

  final double size, seed;
  final Color color;
  final Emblem emblem;
  final bool down;

  @override
  State<LiveSeal> createState() => _LiveSealState();
}

class _LiveSealState extends State<LiveSeal>
    with SingleTickerProviderStateMixin {
  late final _gleam = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );
  Timer? _next;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _next?.cancel();
    if (still(context)) {
      _gleam.value = 0;
    } else {
      _rest();
    }
  }

  /// Between two gleams nothing is drawn: a photo may be looked at for long.
  void _rest() {
    _next?.cancel();
    _next = Timer(const Duration(milliseconds: 3800), () async {
      if (TickerMode.valuesOf(context).enabled) await _gleam.forward(from: 0);
      if (mounted) _rest();
    });
  }

  @override
  void dispose() {
    _next?.cancel();
    _gleam.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: TweenAnimationBuilder(
      tween: Tween(end: widget.down ? 1.0 : 0.0),
      duration: Duration(milliseconds: widget.down ? 80 : 420),
      curve: widget.down ? Curves.easeOut : Ease.wobble,
      builder: (_, down, _) => AnimatedBuilder(
        animation: _gleam,
        builder: (_, _) {
          // The light goes once around, from the candle and back to it.
          final turn = Curves.easeInOut.transform(_gleam.value);
          final a = Seal.candle.direction + turn * 2 * math.pi;
          final far = Seal.candle.distance * (1 - down * 0.6);
          return Transform.scale(
            scale: 1 - 0.1 * down,
            child: Seal(
              size: widget.size,
              color: widget.color,
              emblem: widget.emblem,
              seed: widget.seed,
              light: Offset.fromDirection(a, far),
            ),
          );
        },
      ),
    ),
  );
}

/// A warm drop that grows with [force], and takes the stamp at 1.
class Stamping extends StatefulWidget {
  const Stamping(
    this.force, {
    super.key,
    this.size = 104,
    this.color = Hue.moss,
    this.stamped = false,
    this.seed = 3,
  });

  final double force, size, seed;
  final Color color;

  /// Was already stamped when it appears.
  final bool stamped;

  @override
  State<Stamping> createState() => _StampingState();
}

class _StampingState extends State<Stamping>
    with SingleTickerProviderStateMixin {
  late final _press = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 460),
    reverseDuration: const Duration(milliseconds: 160),
    value: widget.stamped ? 1 : 0,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _follow();
  }

  @override
  void didUpdateWidget(Stamping old) {
    super.didUpdateWidget(old);
    _follow();
  }

  void _follow() {
    if (still(context)) {
      _press.value = widget.force >= 1 ? 1 : 0;
    } else if (widget.force >= 1) {
      if (_press.value < 1 && _press.status != AnimationStatus.forward) {
        unawaited(_press.forward());
      }
    } else if (_press.value > 0 && _press.status != AnimationStatus.reverse) {
      unawaited(_press.reverse());
    }
  }

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final grown = Curves.easeOut.transform(widget.force.clamp(0, 1));
    return AnimatedBuilder(
      animation: _press,
      builder: (_, _) {
        final t = _press.value;
        // The stamp comes down in the first fifth; then the wax settles.
        final hit = Curves.easeIn.transform((t / 0.2).clamp(0, 1));
        final settle = Ease.wobble.transform(((t - 0.2) / 0.8).clamp(0, 1));
        final wide = 1 + 0.24 * hit * (1 - settle);
        return CustomPaint(
          foregroundPainter: SparksPainter(
            ((t - 0.16) / 0.84).clamp(0, 1),
            Color.lerp(widget.color, Colors.white, 0.18)!,
            reach: widget.size * 0.62,
          ),
          child: Transform.scale(
            scale: (0.25 + 0.6 * grown + 0.15 * hit) * wide,
            child: Seal(
              size: widget.size,
              color: widget.color,
              press: hit,
              seed: widget.seed,
              light: Offset.lerp(
                const Offset(0.8, -0.5),
                Seal.candle,
                Curves.easeOut.transform(t),
              )!,
            ),
          ),
        );
      },
    );
  }
}

/// Droplets thrown around, that fall back.
class SparksPainter extends CustomPainter {
  const SparksPainter(this.t, this.color, {required this.reach, this.n = 13});

  final double t, reach;
  final Color color;
  final int n;

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0 || t >= 1) return;
    final at = size.center(Offset.zero), r = math.Random(n);
    final out = Ease.out.transform(t);
    for (var i = 0; i < n; i++) {
      final a = (i + r.nextDouble() * 0.8) / n * 2 * math.pi;
      final far = reach * (0.75 + 0.6 * r.nextDouble());
      final p =
          at +
          Offset(math.cos(a), math.sin(a)) * (reach * 0.55 + far * 0.6 * out) +
          Offset(0, reach * 0.42 * t * t);
      canvas.drawCircle(
        p,
        reach * (0.03 + 0.045 * r.nextDouble()) * (1 - t * t),
        Paint()..color = color.withValues(alpha: 1 - t * t * t),
      );
    }
  }

  @override
  bool shouldRepaint(SparksPainter old) => old.t != t;
}

/// Throws droplets each time [on] becomes true.
class Sparks extends StatefulWidget {
  const Sparks({
    super.key,
    required this.on,
    required this.color,
    required this.child,
    this.reach = 22,
    this.n = 9,
  });

  final bool on;
  final Color color;
  final double reach;
  final int n;
  final Widget child;

  @override
  State<Sparks> createState() => _SparksState();
}

class _SparksState extends State<Sparks> with SingleTickerProviderStateMixin {
  late final _play = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );

  @override
  void didUpdateWidget(Sparks old) {
    super.didUpdateWidget(old);
    if (widget.on && !old.on && !still(context)) {
      unawaited(_play.forward(from: 0));
    }
  }

  @override
  void dispose() {
    _play.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _play,
    child: widget.child,
    builder: (_, child) => CustomPaint(
      foregroundPainter: SparksPainter(
        _play.value,
        widget.color,
        reach: widget.reach,
        n: widget.n,
      ),
      child: child,
    ),
  );
}
