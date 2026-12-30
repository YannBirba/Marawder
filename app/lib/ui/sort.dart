import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/i18n.dart';
import '../core/models.dart';
import '../core/previews.dart';
import 'app.dart';
import 'compare.dart';
import 'edit.dart';
import 'ink.dart';
import 'pieces.dart';
import 'prints.dart';
import 'summary.dart';
import 'snap.dart';
import 'theme.dart';
import 'touch.dart';
import 'widgets.dart';
import 'zoom.dart';
import 'wax.dart';

String verdictName(Verdict v) => tr(switch (v) {
  Verdict.keep => 'Kept',
  Verdict.reject => 'Rejected',
  Verdict.undecided => 'Undecided',
});

String reasonName(String reason) => tr(switch (reason) {
  'blurry' => 'blurry photo',
  'blurry_face' => 'blurry face',
  'eyes_closed' => 'eyes closed',
  'too_dark' => 'very dark',
  'too_bright' => 'very bright',
  _ => 'to be checked',
});

/// A card on its way out of the pile.
class _Leaving {
  _Leaving(this.photo, this.from, this.verdict, this.towards);

  final Photo photo;
  final Offset from;
  final Verdict verdict;

  /// Where it goes, in screens.
  final Offset towards;
}

/// One photo, one gesture: seal it, or strike it out.
class SortScreen extends StatefulWidget {
  const SortScreen({
    super.key,
    required this.shootId,
    required this.ids,
    this.startId,
  });

  final String shootId;

  /// The order stays the same while sorting, whatever is decided.
  final List<String> ids;
  final String? startId;

  @override
  State<SortScreen> createState() => _SortScreenState();
}

class _SortScreenState extends State<SortScreen>
    with SingleTickerProviderStateMixin {
  late final App _app;
  final _focus = FocusNode();
  final _zoom = TransformationController();
  final _drag = ValueNotifier(Offset.zero);
  final _undo = <(int, List<(String, Decision)>)>[];
  late List<Photo?> _photos;
  int _index = 0;
  bool _zoomed = false, _started = false;

  /// Brings the card back when it was not thrown far enough.
  late final AnimationController _back = AnimationController.unbounded(
    vsync: this,
  )..addListener(() => _drag.value = _held * _back.value);
  Offset _held = Offset.zero;

  final _leaving = <_Leaving>[];
  Offset _enterFrom = Offset.zero;
  int _shown = 0;

  /// Stars, colors and the rest only show when asked for.
  bool get _details => _app.flag('sort_details', or: false);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _app = _started ? _app : App.read(context);
    if (_started) return;
    _started = true;
    _photos = [for (final id in widget.ids) _app.store.photo(id)];
    final start = widget.startId == null
        ? _photos.indexWhere((p) => p?.decision.verdict == Verdict.undecided)
        : widget.ids.indexOf(widget.startId!);
    _index = start < 0 ? 0 : start;
    _app.addListener(_changed);
    _prepare();
  }

  /// Previews arrive, or another device decides.
  void _changed() {
    if (!mounted) return;
    setState(() => _refresh(_index));
  }

  void _refresh(int i) => _photos[i] = _app.store.photo(widget.ids[i]);

  Photo? get _photo => _photos[_index];

  /// Loads the next twenty previews, and decodes the closest ones.
  Future<void> _prepare() async {
    final from = _index;
    for (final i in [for (var k = 1; k <= 20; k++) from + k, from - 1]) {
      if (!mounted || _index != from) return;
      if (i < 0 || i >= _photos.length) continue;
      final photo = _photos[i];
      if (photo == null) continue;
      try {
        final file = await _app.previews.screen(photo);
        if (!mounted || _index != from) return;
        if ((i - from).abs() <= 3) {
          unawaited(precacheImage(FileImage(file), context));
        }
      } catch (_) {
        // Shown as "no preview" when its turn comes.
      }
    }
  }

  /// [verdict] seals or strikes out the card that leaves.
  void _go(int index, {Verdict verdict = Verdict.undecided}) {
    if (index >= _photos.length) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute<void>(
          builder: (_) => SummaryScreen(widget.shootId, arrived: true),
        ),
      );
      return;
    }
    if (index < 0 || index == _index) return _letGo();
    final photo = _photo, forward = index > _index;
    final from = _drag.value;
    _back.stop();
    _drag.value = Offset.zero;
    setState(() {
      _shown++;
      _enterFrom = Offset.zero;
      if (photo != null && forward && !_zoomed && !still(context)) {
        if (_leaving.length > 3) _leaving.removeAt(0);
        _leaving.add(
          _Leaving(photo, from, verdict, switch (verdict) {
            Verdict.keep => const Offset(1.25, -0.12),
            Verdict.reject => const Offset(-1.2, 0.35),
            Verdict.undecided => const Offset(0, -1.1),
          }),
        );
      } else if (!forward) {
        // It comes back from where it went.
        _enterFrom = switch (_app.store
            .photo(widget.ids[index])
            ?.decision
            .verdict) {
          Verdict.keep => const Offset(1.1, 0),
          Verdict.reject => const Offset(-1.1, 0),
          _ => const Offset(0, -1),
        };
      }
      _index = index;
      _zoomed = false;
      _refresh(index);
    });
    unawaited(_prepare());
  }

  void _letGo([Velocity velocity = Velocity.zero]) {
    _held = _drag.value;
    if (_held == Offset.zero) return;
    if (still(context)) {
      _drag.value = Offset.zero;
      return;
    }
    final along =
        (velocity.pixelsPerSecond.dx * _held.dx +
            velocity.pixelsPerSecond.dy * _held.dy) /
        _held.distanceSquared;
    unawaited(
      _back.animateWith(
        SpringSimulation(
          const SpringDescription(mass: 1, stiffness: 420, damping: 24),
          1,
          0,
          along.clamp(-12, 12),
        ),
      ),
    );
  }

  /// Several photos at once count as one step to undo.
  void _decide(
    Map<Photo, Decision> changes, {
    int? next,
    Verdict verdict = Verdict.undecided,
  }) {
    if (!(_app.library?.canSort ?? false)) return;
    final before = <(String, Decision)>[];
    for (final MapEntry(key: photo, value: decision) in changes.entries) {
      if (photo.decision == decision) continue;
      before.add((photo.id, _app.decide(photo, decision)));
      final at = widget.ids.indexOf(photo.id);
      if (at >= 0) _refresh(at);
    }
    if (before.isNotEmpty) _undo.add((_index, before));
    switch (verdict) {
      case Verdict.keep:
        feel(Feel.stamp);
      case Verdict.reject:
        feel(Feel.strike);
      case Verdict.undecided:
        break;
    }
    next == null ? setState(() {}) : _go(next, verdict: verdict);
  }

  void _verdict(Verdict v) {
    final photo = _photo;
    if (photo != null) {
      if (_app.flag('sort_hint')) _app.setFlag('sort_hint', false);
      _decide(
        {photo: photo.decision.withVerdict(v)},
        next: _index + 1,
        verdict: v,
      );
    }
  }

  void _stars(int n) {
    final photo = _photo;
    if (photo == null) return;
    // A second tap on the same star removes them all.
    if (photo.decision.stars != n && n > 0) feel(Feel.stars, n.toDouble());
    _decide({
      photo: photo.decision.withStars(photo.decision.stars == n ? 0 : n),
    });
  }

  void _color(PhotoColor c) {
    final photo = _photo;
    if (photo == null) return;
    feel(Feel.armed);
    _decide({
      photo: photo.decision.withColor(
        photo.decision.color == c ? PhotoColor.none : c,
      ),
    });
  }

  void _undoLast() {
    if (_undo.isEmpty) return;
    final (index, changes) = _undo.removeLast();
    final wasVerdict = _app.store.photo(changes.first.$1)?.decision.verdict;
    for (final (id, decision) in changes) {
      final photo = _app.store.photo(id);
      if (photo != null) _app.decide(photo, decision);
      final at = widget.ids.indexOf(id);
      if (at >= 0) _refresh(at);
    }
    feel(Feel.undo);
    if (index == _index) return setState(() {});
    // The verdict is gone already: say where the card comes from.
    final was = changes.length == 1 ? wasVerdict : null;
    _go(index);
    if (was == Verdict.keep) _enterFrom = const Offset(1.1, 0);
    if (was == Verdict.reject) _enterFrom = const Offset(-1.1, 0);
  }

  List<Photo> get _burst {
    final stack = _photo?.stackId;
    if (stack == null) return const [];
    return [
      for (final p in _photos)
        if (p != null && p.stackId == stack) p,
    ];
  }

  void _keepOnlyThis() {
    final photo = _photo!;
    final burst = _burst;
    final last = widget.ids.indexOf(burst.last.id);
    _decide(
      {
        for (final p in burst)
          p: p.decision.withVerdict(
            p.id == photo.id ? Verdict.keep : Verdict.reject,
          ),
      },
      next: last + 1,
      verdict: Verdict.keep,
    );
  }

  Future<void> _compare() async {
    final burst = _burst;
    final photos = <Photo>[];
    if (burst.length > 1) {
      final at = burst.indexWhere((p) => p.id == _photo!.id);
      final from = at.clamp(0, burst.length > 4 ? burst.length - 4 : 0);
      photos.addAll(burst.skip(from).take(4));
    } else {
      photos.addAll(_photos.skip(_index).take(2).nonNulls);
    }
    if (photos.length < 2) return;
    final changes = await Navigator.push(
      context,
      MaterialPageRoute<Map<Photo, Decision>>(
        builder: (_) => CompareScreen(photos),
      ),
    );
    if (changes != null && changes.isNotEmpty && mounted) _decide(changes);
  }

  void _edit() {
    final photo = _photo;
    if (photo == null) return;
    Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => EditScreen(photo)),
    );
  }

  void _toggleZoom() => setState(() {
    _zoomed = !_zoomed;
    _zoom.value = Matrix4.identity();
  });

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final keys = HardwareKeyboard.instance;
    final k = event.logicalKey;
    if (keys.isControlPressed || keys.isMetaPressed) {
      if (k != LogicalKeyboardKey.keyZ) return KeyEventResult.ignored;
      _undoLast();
      return KeyEventResult.handled;
    }
    // Digits by position too: on a French keyboard they need Shift.
    const rows = [
      PhysicalKeyboardKey.digit0,
      PhysicalKeyboardKey.digit1,
      PhysicalKeyboardKey.digit2,
      PhysicalKeyboardKey.digit3,
      PhysicalKeyboardKey.digit4,
      PhysicalKeyboardKey.digit5,
      PhysicalKeyboardKey.digit6,
      PhysicalKeyboardKey.digit7,
      PhysicalKeyboardKey.digit8,
      PhysicalKeyboardKey.digit9,
    ];
    var digit = rows.indexOf(event.physicalKey);
    if (digit < 0) digit = int.tryParse(event.character ?? '') ?? -1;
    if (event is KeyRepeatEvent &&
        k != LogicalKeyboardKey.arrowLeft &&
        k != LogicalKeyboardKey.arrowRight) {
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.keyP) {
      _verdict(Verdict.keep);
    } else if (k == LogicalKeyboardKey.keyX) {
      _verdict(Verdict.reject);
    } else if (k == LogicalKeyboardKey.arrowRight) {
      _go(_index + 1);
    } else if (k == LogicalKeyboardKey.arrowLeft) {
      _go(_index - 1);
    } else if (k == LogicalKeyboardKey.keyZ) {
      _toggleZoom();
    } else if (k == LogicalKeyboardKey.keyC) {
      unawaited(_compare());
    } else if (k == LogicalKeyboardKey.escape) {
      _zoomed ? _toggleZoom() : Navigator.pop(context);
    } else if (digit == 0) {
      _stars(_photo?.decision.stars ?? 0);
    } else if (digit > 0 && digit <= 5) {
      if (_photo?.decision.stars != digit) _stars(digit);
    } else if (digit >= 6 && digit <= 9) {
      _color(PhotoColor.values[digit - 5]);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  void dispose() {
    _app.removeListener(_changed);
    _focus.dispose();
    _zoom.dispose();
    _back.dispose();
    _drag.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: nightTheme(),
    child: Builder(
      builder: (context) => Scaffold(
        body: Focus(
          focusNode: _focus,
          autofocus: true,
          onKeyEvent: _key,
          child: SafeArea(
            child: Column(
              children: [
                _top(context),
                Expanded(child: _stage(context)),
                _under(context),
                Reveal(_burst.length > 1 ? _burstStrip(context) : null),
                Reveal(_details ? _judgments(context) : null),
                _verdicts(context),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _top(BuildContext context) => SizedBox(
    height: 56,
    child: Row(
      children: [
        IconButton(
          tooltip: tr('Back'),
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context),
        ),
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: TrailProgress(
                (_index + 0.6) / _photos.length,
                label: '${_index + 1} / ${_photos.length}',
                color: Hue.nightSoft,
                goal: Hue.reject,
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: tr('Undo'),
          icon: const Icon(Icons.undo),
          onPressed: _undo.isEmpty ? null : _undoLast,
        ),
      ],
    ),
  );

  /// One line under the photo: what to know about it, if anything.
  Widget _under(BuildContext context) {
    final photo = _photo;
    final reasons = _app.flag('suggestions')
        ? photo?.reasons ?? const <String>[]
        : const <String>[];
    final (String text, Color color) = _app.flag('sort_hint')
        ? (tr('Slide right to keep, left to reject'), Hue.nightText)
        : reasons.isNotEmpty
        ? (
            tr('To check: {reasons}', {
              'reasons': reasons.map(reasonName).join(', '),
            }),
            Hue.gold,
          )
        : (
            '${_index + 1} / ${_photos.length}'
                '${_details ? '   ${photo?.name ?? ''}' : ''}',
            Hue.nightSoft,
          );
    return SizedBox(
      height: 34,
      child: Center(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          child: Text(
            text,
            key: ValueKey(text),
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: color, fontSize: 17),
          ),
        ),
      ),
    );
  }

  Widget _stage(BuildContext context) {
    final photo = _photo;
    if (photo == null) {
      return Center(child: Text(tr('This photo was deleted.')));
    }
    if (_zoomed) {
      return GestureDetector(
        onDoubleTap: _toggleZoom,
        child: ClipRect(
          child: ZoomView(
            photo,
            key: ValueKey(photo.id),
            controller: _zoom,
            startZoomed: true,
          ),
        ),
      );
    }
    final next = _index + 1 < _photos.length ? _photos[_index + 1] : null;
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth, height = box.maxHeight;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onDoubleTap: _toggleZoom,
          onPanDown: (_) => _back.stop(),
          onPanUpdate: (d) => _pull(d.delta, width),
          onPanCancel: _letGo,
          onPanEnd: (d) => _release(d, width, height),
          child: Stack(
            fit: StackFit.expand,
            clipBehavior: Clip.none,
            children: [
              if (next != null)
                ValueListenableBuilder(
                  valueListenable: _drag,
                  child: _Card(next),
                  builder: (_, drag, card) {
                    // The next one rises as this one goes.
                    final away = (drag.distance / (width * 0.3)).clamp(
                      0.0,
                      1.0,
                    );
                    return Opacity(
                      opacity: away * 0.75,
                      child: Transform.scale(
                        scale: 0.88 + 0.07 * away,
                        child: card,
                      ),
                    );
                  },
                ),
              TweenAnimationBuilder(
                key: ValueKey(_shown),
                tween: Tween(
                  begin: _shown == 0 || still(context) ? 1.0 : 0.0,
                  end: 1.0,
                ),
                duration: Duration(
                  milliseconds: _enterFrom == Offset.zero ? 380 : 420,
                ),
                curve: Curves.easeOutBack,
                child: ValueListenableBuilder(
                  valueListenable: _drag,
                  child: Hero(tag: photo.id, child: _Card(photo)),
                  builder: (_, drag, card) {
                    final force = _force(drag, width);
                    return Transform.translate(
                      offset: drag,
                      child: Transform(
                        // Held by the finger: it turns, and leans back.
                        alignment: Alignment.center,
                        transform: Matrix4.identity()
                          ..setEntry(3, 2, 0.0009)
                          ..rotateY((-drag.dx / width * 0.7).clamp(-0.32, 0.32))
                          ..rotateX((drag.dy / height * 0.5).clamp(-0.2, 0.2))
                          ..rotateZ(drag.dx / width * 0.16),
                        child: _Marked(
                          photo,
                          force: force,
                          verdict: force == 0
                              ? photo.decision.verdict
                              : Verdict.undecided,
                          child: card!,
                        ),
                      ),
                    );
                  },
                ),
                builder: (_, t, child) => Transform.translate(
                  offset: Offset(
                    _enterFrom.dx * width * (1 - t),
                    _enterFrom.dy * height * (1 - t),
                  ),
                  child: Transform.scale(
                    scale: _enterFrom == Offset.zero ? 0.92 + 0.08 * t : 1,
                    child: Opacity(
                      opacity: _enterFrom == Offset.zero
                          ? (0.6 + 0.4 * t).clamp(0, 1)
                          : 1,
                      child: child,
                    ),
                  ),
                ),
              ),
              for (final gone in _leaving)
                IgnorePointer(
                  key: ObjectKey(gone),
                  child: _Flight(
                    gone,
                    area: box.biggest,
                    onEnd: () {
                      if (mounted) setState(() => _leaving.remove(gone));
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  /// How far the photo is from being judged: -1 rejects it, 1 keeps it.
  static double _force(Offset drag, double width) =>
      drag.dx.abs() >= drag.dy.abs()
      ? (drag.dx / (width * _far)).clamp(-1.0, 1.0)
      : 0;

  static const _far = 0.22;

  /// The photo resists more and more, then gives way.
  void _pull(Offset by, double width) {
    final before = _force(_drag.value, width).abs();
    _drag.value += by;
    final now = _force(_drag.value, width).abs();
    if (before < 1 && now >= 1) {
      feel(Feel.armed);
    } else if (before >= 1 && now < 1) {
      feel(Feel.eased);
    } else if ((before * 5).floor() != (now * 5).floor()) {
      feel(Feel.pull, now);
    }
  }

  void _release(DragEndDetails d, double width, double height) {
    final drag = _drag.value, speed = d.velocity.pixelsPerSecond;
    final sideways = drag.dx.abs() >= drag.dy.abs();
    // Far enough, or a quick flick in the same direction.
    bool passed(double distance, double limit, double velocity) =>
        distance.abs() > limit ||
        (distance.abs() > 24 && velocity * distance.sign > 700);
    if (sideways && passed(drag.dx, width * _far, speed.dx)) {
      _verdict(drag.dx > 0 ? Verdict.keep : Verdict.reject);
    } else if (!sideways && passed(drag.dy, height * 0.14, speed.dy)) {
      _go(_index + (drag.dy < 0 ? 1 : -1));
    } else {
      _letGo(d.velocity);
    }
  }

  Widget _burstStrip(BuildContext context) {
    final burst = _burst;
    final current = burst.indexWhere((p) => p.id == _photo!.id);
    final suggestions = _app.flag('suggestions');
    Photo? sharpest;
    if (suggestions) {
      sharpest = burst.where((p) => p.suggestedBest).firstOrNull;
      if (sharpest == null && burst.every((p) => p.sharpness != null)) {
        sharpest = burst.reduce((a, b) => a.sharpness! >= b.sharpness! ? a : b);
      }
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
      child: Column(
        children: [
          SizedBox(
            height: 64,
            child: Center(
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: Snap(
                  (page) => [
                    for (var x = 0.0; x < page.maxScrollExtent; x += 84) x,
                    page.maxScrollExtent,
                  ],
                ),
                shrinkWrap: true,
                itemCount: burst.length,
                separatorBuilder: (_, _) => const SizedBox(width: 4),
                itemBuilder: (_, i) => Semantics(
                  button: true,
                  selected: i == current,
                  label: tr('Photo {i} of the burst', {'i': i + 1}),
                  child: Press(
                    tilt: true,
                    onTap: () => _go(widget.ids.indexOf(burst[i].id)),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 260),
                      curve: Curves.easeOutCubic,
                      width: 80,
                      margin: EdgeInsets.only(
                        top: i == current ? 0 : 7,
                        bottom: i == current ? 5 : 0,
                      ),
                      foregroundDecoration: BoxDecoration(
                        border: Border.all(
                          width: i == current ? 2.5 : 1,
                          color: i == current
                              ? Hue.gold
                              : const Color(0x33FFFFFF),
                        ),
                      ),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Opacity(
                            opacity: burst[i].decision.verdict == Verdict.reject
                                ? 0.3
                                : 1,
                            child: PreviewImage(burst[i]),
                          ),
                          if (burst[i].id == sharpest?.id)
                            const Align(
                              alignment: Alignment.topRight,
                              child: Padding(
                                padding: EdgeInsets.all(5),
                                child: Icon(
                                  Icons.auto_awesome,
                                  size: 17,
                                  color: Hue.gold,
                                  shadows: [Shadow(blurRadius: 4)],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Wrap(
            alignment: WrapAlignment.center,
            children: [
              TextButton(
                onPressed: _keepOnlyThis,
                child: Text(tr('Keep only this one')),
              ),
              TextButton(onPressed: _compare, child: Text(tr('Compare'))),
            ],
          ),
        ],
      ),
    );
  }

  Widget _judgments(BuildContext context) {
    final d = _photo?.decision ?? const Decision();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              children: [
                for (var n = 1; n <= 5; n++)
                  Press(
                    depth: 0.25,
                    tooltip: tr('{n} stars', {'n': n}),
                    selected: n <= d.stars,
                    onTap: () => _stars(n),
                    child: SizedBox.square(
                      dimension: 48,
                      child: Sparks(
                        on: n <= d.stars,
                        color: Hue.gold,
                        child: _Star(n <= d.stars, order: n),
                      ),
                    ),
                  ),
                const SizedBox(width: 14),
                for (final c in PhotoColor.values.skip(1))
                  Press(
                    depth: 0.25,
                    tooltip: colorName(c),
                    selected: d.color == c,
                    onTap: () => _color(c),
                    child: SizedBox.square(
                      dimension: 46,
                      child: Center(
                        child: AnimatedScale(
                          scale: d.color == c ? 1.4 : 1,
                          duration: const Duration(milliseconds: 420),
                          curve: Curves.elasticOut,
                          child: Sparks(
                            on: d.color == c,
                            color: starColors[c]!,
                            reach: 17,
                            child: Seal(
                              size: 28,
                              color: starColors[c]!,
                              emblem: d.color == c ? Emblem.check : Emblem.none,
                              seed: c.index * 3,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            for (final (icon, label, act) in [
              (Icons.tune, tr('Edit'), _edit),
              (Icons.zoom_in, tr('Zoom'), _toggleZoom),
              (Icons.skip_next, tr('Skip'), () => _go(_index + 1)),
            ])
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: Hue.nightText),
                onPressed: act,
                icon: Icon(icon, size: 20),
                label: Text(label),
              ),
          ],
        ),
      ],
    );
  }

  /// The same as sliding, for a mouse or when sliding is not possible.
  Widget _verdicts(BuildContext context) {
    final d = _photo?.decision ?? const Decision();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 2, 20, 10),
      child: Column720(
        width: 440,
        asBar: true,
        child: Row(
          children: [
            _Judge(
              label: tr('Reject'),
              color: Hue.reject,
              onTap: () => _verdict(Verdict.reject),
              pulled: -1,
              drag: _drag,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  color: Hue.nightRaised,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Cross(size: 30, color: Hue.reject, width: 5),
                ),
              ),
            ),
            Expanded(
              child: Press(
                tooltip: _details
                    ? tr('Hide the details')
                    : tr('Stars, colors and more'),
                selected: _details,
                onTap: () => _app.setFlag('sort_details', !_details),
                child: SizedBox(
                  height: 64,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    spacing: 4,
                    children: [
                      if (d.stars > 0) ...[
                        Rolling(d.stars, style: const TextStyle(fontSize: 19)),
                        const Icon(Icons.star, color: Hue.gold, size: 20),
                      ] else
                        const Icon(
                          Icons.star_outline,
                          color: Hue.nightSoft,
                          size: 22,
                        ),
                      if (d.color != PhotoColor.none)
                        Seal(
                          size: 20,
                          color: starColors[d.color]!,
                          emblem: Emblem.none,
                        ),
                      AnimatedRotation(
                        turns: _details ? 0.5 : 0,
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOutBack,
                        child: const Icon(
                          Icons.expand_less,
                          color: Hue.nightSoft,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            _Judge(
              label: tr('Keep'),
              color: Hue.keep,
              onTap: () => _verdict(Verdict.keep),
              pulled: 1,
              drag: _drag,
              child: const LiveSeal(size: 76),
            ),
          ],
        ),
      ),
    );
  }
}

class _Judge extends StatelessWidget {
  const _Judge({
    required this.label,
    required this.color,
    required this.onTap,
    required this.child,
    required this.drag,
    required this.pulled,
  });

  final String label;
  final Color color;
  final VoidCallback onTap;
  final Widget child;

  /// Grows while the photo is dragged to its side, 1 or -1, and shrinks when
  /// it goes to the other.
  final ValueNotifier<Offset> drag;
  final int pulled;

  @override
  Widget build(BuildContext context) => Press(
    depth: 0.14,
    onTap: onTap,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ValueListenableBuilder(
          valueListenable: drag,
          child: SizedBox.square(dimension: 72, child: child),
          builder: (context, drag, child) {
            final force =
                _SortScreenState._force(
                  drag,
                  MediaQuery.sizeOf(context).width,
                ) *
                pulled;
            return Transform.scale(
              scale: 1 + (force > 0 ? 0.2 : 0.16) * force,
              child: Opacity(
                opacity: 1 + 0.55 * math.min(force, 0),
                child: child,
              ),
            );
          },
        ),
        SizedBox(
          width: 84,
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(color: color, fontSize: 16),
          ),
        ),
      ],
    ),
  );
}

/// Lights up one after the other.
class _Star extends StatelessWidget {
  const _Star(this.lit, {required this.order});

  final bool lit;
  final int order;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
    tween: Tween(end: lit ? 1.0 : 0.0),
    duration: Duration(milliseconds: still(context) ? 0 : 240 + order * 70),
    curve: lit ? Curves.easeOutBack : Curves.easeOut,
    builder: (_, t, _) => Transform.scale(
      scale: 0.88 + 0.18 * t,
      child: Transform.rotate(
        angle: (1 - t) * -0.5,
        child: Icon(
          t > 0.5 ? Icons.star : Icons.star_outline,
          color: Color.lerp(Hue.nightSoft, Hue.gold, t.clamp(0, 1)),
          size: 30,
        ),
      ),
    ),
  );
}

String colorName(PhotoColor c) => tr(switch (c) {
  PhotoColor.red => 'Red',
  PhotoColor.yellow => 'Yellow',
  PhotoColor.green => 'Green',
  PhotoColor.blue => 'Blue',
  PhotoColor.purple => 'Purple',
  PhotoColor.none => 'No color',
});

/// The photo and nothing else, at its own shape.
class _Card extends StatelessWidget {
  const _Card(this.photo);

  final Photo photo;

  @override
  Widget build(BuildContext context) => Center(
    child: AspectRatio(
      aspectRatio: ratioOf(photo),
      child: PreviewImage(photo, size: PreviewSize.screen, fit: BoxFit.contain),
    ),
  );
}

/// The seal pressed on a photo, or the two strokes across it.
class _Marked extends StatelessWidget {
  const _Marked(
    this.photo, {
    required this.force,
    required this.verdict,
    required this.child,
    this.stamped = false,
  });

  final Photo photo;

  /// The seal was pressed before this photo was let go.
  final bool stamped;

  /// From -1, struck out, to 1, sealed.
  final double force;

  /// The mark of a photo judged earlier, in its corner.
  final Verdict verdict;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      // A rejected photo goes brown.
      ColorFiltered(
        colorFilter: developed(1 + math.min(force, 0) * 0.85),
        child: child,
      ),
      if (force != 0 || verdict != Verdict.undecided)
        Center(
          child: AspectRatio(
            aspectRatio: ratioOf(photo),
            child: Stack(
              children: [
                if (force > 0)
                  Align(
                    // Below the subject, and away from the side that leaves
                    // the screen first.
                    alignment: const Alignment(0, 0.86),
                    child: Stamping(
                      force,
                      stamped: stamped,
                      size: 128,
                      seed: photo.id.hashCode % 90,
                    ),
                  ),
                if (force < 0) ...[
                  Positioned.fill(
                    child: ColoredBox(
                      color: Hue.night.withValues(alpha: -force * 0.5),
                    ),
                  ),
                  Positioned.fill(
                    child: CustomPaint(painter: _StrikePainter(-force)),
                  ),
                ],
                if (verdict != Verdict.undecided)
                  Align(
                    alignment: Alignment.bottomRight,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: verdict == Verdict.keep
                          ? Seal(size: 56, seed: photo.id.hashCode % 90)
                          : const Cross(size: 34, color: Hue.reject),
                    ),
                  ),
              ],
            ),
          ),
        ),
    ],
  );
}

class _StrikePainter extends CustomPainter {
  const _StrikePainter(this.part);

  final double part;

  @override
  void paint(Canvas canvas, Size size) {
    final area = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: math.min(size.width * 0.6, size.height * 0.9),
      height: size.shortestSide * 0.6,
    );
    final wide = size.shortestSide * 0.055;
    cross(canvas, area, part, nib(wide, color: Hue.oxblood));
    // The pen spits where each stroke ends.
    for (final (end, from) in [
      (area.bottomRight, 0.42),
      (area.bottomLeft, 0.92),
    ]) {
      final t = ((part - from) / 0.08).clamp(0.0, 1.0);
      if (t == 0) continue;
      final r = math.Random(from.hashCode);
      for (var i = 0; i < 9; i++) {
        final far = wide * (0.6 + 2.6 * r.nextDouble()) * t;
        final a = (end - area.center).direction + (r.nextDouble() - 0.5) * 1.7;
        canvas.drawCircle(
          end + Offset(math.cos(a), math.sin(a)) * far,
          wide * (0.06 + 0.18 * r.nextDouble()),
          Paint()..color = Hue.oxblood,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_StrikePainter old) => old.part != part;
}

/// Marks the card if a button was used, then sends it away.
class _Flight extends StatefulWidget {
  const _Flight(this.gone, {required this.area, required this.onEnd});

  final _Leaving gone;
  final Size area;
  final VoidCallback onEnd;

  @override
  State<_Flight> createState() => _FlightState();
}

class _FlightState extends State<_Flight> with SingleTickerProviderStateMixin {
  late final bool _thrown = widget.gone.from != Offset.zero;
  late final _time = AnimationController(
    vsync: this,
    duration: Duration(
      milliseconds: _thrown || widget.gone.verdict == Verdict.undecided
          ? 360
          : 640,
    ),
  )..forward().whenComplete(widget.onEnd);

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gone = widget.gone, area = widget.area;
    final press = _thrown || gone.verdict == Verdict.undecided ? 0.0 : 0.6;
    return AnimatedBuilder(
      animation: _time,
      child: _Card(gone.photo),
      builder: (_, card) {
        final t = _time.value;
        final mark = press == 0 ? 1.0 : (t / press * 2.2).clamp(0.0, 1.0);
        final away = ((t - press) / (1 - press)).clamp(0.0, 1.0);
        final go = _thrown
            ? Curves.easeOut.transform(away)
            : Curves.easeInCubic.transform(away);
        final at = Offset.lerp(
          gone.from,
          Offset(gone.towards.dx * area.width, gone.towards.dy * area.height),
          go,
        )!;
        return Transform.translate(
          offset: at,
          child: Transform.rotate(
            angle: at.dx / area.width * 0.2,
            child: Opacity(
              opacity: 1 - Curves.easeIn.transform(away) * 0.6,
              child: _Marked(
                gone.photo,
                force: switch (gone.verdict) {
                  Verdict.keep => mark,
                  Verdict.reject => -mark,
                  Verdict.undecided => 0,
                },
                verdict: Verdict.undecided,
                stamped: gone.from.dx >= area.width * _SortScreenState._far,
                child: card!,
              ),
            ),
          ),
        );
      },
    );
  }
}
