import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/i18n.dart';
import '../core/models.dart';
import '../core/previews.dart';
import 'ease.dart';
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
import 'flights.dart';
import 'light.dart';
import 'paper.dart';
import 'sign.dart';

String verdictName(Verdict v) => tr(switch (v) {
  Verdict.keep => 'Kept',
  Verdict.reject => 'Rejected',
  Verdict.undecided => 'Undecided',
});

String reasonName(String reason) => tr(switch (reason) {
  'blurry' => 'blurry photo',
  'maybe_blurry' => 'maybe blurry',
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

  /// The name of the photo and its time only show when asked for.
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

  final _table = GlobalKey();

  /// The place of a photo on the screen, once it fits in the room there is.
  Rect? _card(Photo photo) {
    final room = _table.currentContext;
    final box = room == null ? null : placeOf(room);
    if (box == null) return null;
    final fit = applyBoxFit(
      BoxFit.contain,
      Size(ratioOf(photo), 1),
      box.size,
    ).destination;
    return Rect.fromCenter(
      center: box.center,
      width: fit.width,
      height: fit.height,
    );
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
        puff(
          context,
          _card(photo)?.shift(from),
          color: const Color(0xFFE9DFC8),
          // Behind the one that leaves.
          wind: switch (verdict) {
            Verdict.keep => const Offset(-60, 0),
            Verdict.reject => const Offset(60, 0),
            Verdict.undecided => const Offset(0, 60),
          },
        );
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
                Expanded(key: _table, child: _stage(context)),
                _under(context),
                Reveal(_burst.length > 1 ? _burstStrip(context) : null),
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
        const SizedBox(width: 4),
        SignButton(
          Signs.close,
          tooltip: tr('Back'),
          onTap: () => Navigator.pop(context),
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
        const SizedBox(width: 20),
      ],
    ),
  );

  /// What can be done besides judging, around what there is to know. A touch
  /// on the middle tells more.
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
        : ('${_index + 1} / ${_photos.length}', Hue.nightText);
    // Within reach of the verdicts, on a wide screen too.
    return Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(
            children: [
              SignButton(Signs.loupe, tooltip: tr('Zoom'), onTap: _toggleZoom),
              SignButton(Signs.dials, tooltip: tr('Edit'), onTap: _edit),
              Expanded(
                child: Press(
                  depth: 0.04,
                  tooltip: tr('About this photo'),
                  selected: _details,
                  onTap: () => _app.setFlag('sort_details', !_details),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 180),
                          child: Text(
                            text,
                            key: ValueKey(text),
                            maxLines: 2,
                            textAlign: TextAlign.center,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: color,
                              fontSize: 17,
                              height: 1.1,
                            ),
                          ),
                        ),
                        if (_details && photo != null)
                          Text(
                            [
                              photo.name,
                              if (photo.capturedAt case final at?) hour(at),
                            ].join(', '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Hue.nightSoft),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              SignButton(
                Signs.undo,
                tooltip: tr('Undo'),
                onTap: _undo.isEmpty ? null : _undoLast,
              ),
              SignButton(
                Signs.skip,
                tooltip: tr('Skip'),
                onTap: () => _go(_index + 1),
              ),
            ],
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
                curve: Ease.settle,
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
                      curve: Ease.out,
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
                                child: Sign(
                                  Signs.sparkle,
                                  size: 18,
                                  color: Hue.gold,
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
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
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

  /// Everything there is to decide, under the thumb: the same as sliding for a
  /// mouse, and between the two, stars and colors.
  Widget _verdicts(BuildContext context) {
    final d = _photo?.decision ?? const Decision();
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
      child: Column720(
        width: 480,
        asBar: true,
        child: Row(
          children: [
            _Judge(
              label: tr('Reject'),
              color: Hue.reject,
              onTap: () => _verdict(Verdict.reject),
              pulled: -1,
              drag: _drag,
              child: Padding(
                padding: const EdgeInsets.all(3),
                child: Scrap(
                  stock: Stock.card,
                  seed: 40,
                  child: Center(
                    child: Cross(
                      size: 32,
                      color: plain ? Colors.white : Hue.reject,
                      width: 5.5,
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: Column(
                children: [
                  _Strip(
                    length: 5,
                    at: d.stars,
                    onPick: _stars,
                    label: (i) => tr('{n} stars', {'n': i}),
                    lit: (i) => i <= d.stars,
                    child: (i) => Sparks(
                      on: i <= d.stars,
                      color: Hue.gold,
                      child: _Star(i <= d.stars, order: i),
                    ),
                  ),
                  _Strip(
                    length: 5,
                    at: d.color.index,
                    onPick: (i) => _color(PhotoColor.values[i]),
                    label: (i) => colorName(PhotoColor.values[i]),
                    lit: (i) => i == d.color.index,
                    child: (i) {
                      final color = PhotoColor.values[i];
                      final on = d.color == color;
                      return AnimatedScale(
                        scale: on ? 1 : 0.7,
                        duration: const Duration(milliseconds: 460),
                        curve: Ease.wobble,
                        child: AnimatedOpacity(
                          opacity: on || d.color == PhotoColor.none ? 1 : 0.5,
                          duration: const Duration(milliseconds: 200),
                          child: Sparks(
                            on: on,
                            color: starColors[color]!,
                            reach: 17,
                            child: Seal(size: 38, color: starColors[color]!),
                          ),
                        ),
                      );
                    },
                  ),
                ],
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

/// A few signs in a row. Touch one, or slide along until the right one.
class _Strip extends StatefulWidget {
  const _Strip({
    required this.length,
    required this.at,
    required this.onPick,
    required this.label,
    required this.lit,
    required this.child,
  });

  final int length, at;
  final ValueChanged<int> onPick;
  final String Function(int i) label;
  final bool Function(int i) lit;
  final Widget Function(int i) child;

  @override
  State<_Strip> createState() => _StripState();
}

class _StripState extends State<_Strip> {
  int? _held;

  void _slide(Offset at) {
    final wide = context.size!.width / widget.length;
    final i = (at.dx / wide).floor().clamp(0, widget.length - 1) + 1;
    if (i == _held) return;
    if (_held != null) feel(Feel.notch);
    setState(() => _held = i);
  }

  void _drop() {
    final i = _held;
    setState(() => _held = null);
    // The same one again would take it off: sliding only puts.
    if (i != null && i != widget.at) widget.onPick(i);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    onHorizontalDragStart: (d) => _slide(d.localPosition),
    onHorizontalDragUpdate: (d) => _slide(d.localPosition),
    onHorizontalDragEnd: (_) => _drop(),
    onHorizontalDragCancel: () => setState(() => _held = null),
    child: Row(
      children: [
        for (var i = 1; i <= widget.length; i++)
          Expanded(
            child: Press(
              depth: 0.2,
              tooltip: widget.label(i),
              selected: widget.lit(i),
              onTap: () => widget.onPick(i),
              child: SizedBox(
                height: 46,
                child: Center(
                  child: AnimatedScale(
                    // Grows under the finger that slides.
                    scale: _held == i ? 1.35 : 1,
                    duration: Duration(milliseconds: still(context) ? 0 : 160),
                    curve: Ease.out,
                    child: widget.child(i),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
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
    curve: lit ? Ease.settle : Curves.easeOut,
    builder: (_, t, _) => Transform.scale(
      scale: 0.88 + 0.18 * t,
      child: Transform.rotate(
        angle: (1 - t) * -0.5,
        child: CustomPaint(
          size: const Size.square(30),
          painter: _StarPainter(t.clamp(0, 1), order),
        ),
      ),
    ),
  );
}

/// Cut out of gold leaf, or only drawn.
class _StarPainter extends CustomPainter {
  _StarPainter(this.t, this.order) : super(repaint: Light.lean);

  final double t;
  final int order;

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size, lean = Light.lean.value;
    final shape = star(
      size.center(const Offset(0, 1)),
      size.width * 0.48,
      size.width * 0.21,
      seed: order,
    );
    if (t > 0) {
      canvas.drawPath(
        shape,
        Paint()
          ..shader = ui.Gradient.linear(
            all.topLeft + Offset(lean.dx, lean.dy) * size.width * 0.8,
            all.bottomRight + Offset(lean.dx, lean.dy) * size.width * 0.8,
            [
              Color.lerp(Hue.night, const Color(0xFFC08A2C), t)!,
              Color.lerp(Hue.night, const Color(0xFFFFEDB0), t)!,
              Color.lerp(Hue.night, const Color(0xFFA9741F), t)!,
            ],
            const [0.1, 0.42, 0.9],
          ),
      );
      // A fold from each point to the middle.
      final middle = size.center(const Offset(0, 1));
      for (var i = 0; i < 5; i++) {
        final a = -math.pi / 2 + i * 2 * math.pi / 5;
        canvas.drawLine(
          middle,
          middle + Offset.fromDirection(a, size.width * 0.42),
          nib(0.8, color: const Color(0xFF6E4712), alpha: 0.45 * t),
        );
      }
    }
    canvas.drawPath(
      shape,
      nib(1.7, color: Color.lerp(Hue.nightSoft, Hue.gold, t)!),
    );
  }

  @override
  bool shouldRepaint(_StarPainter old) => old.t != t;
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
            : Ease.away.transform(away);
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
