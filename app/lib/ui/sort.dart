import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/i18n.dart';
import '../core/models.dart';
import '../core/previews.dart';
import 'app.dart';
import 'compare.dart';
import 'edit.dart';
import 'summary.dart';
import 'theme.dart';
import 'widgets.dart';
import 'zoom.dart';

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

/// One photo, one gesture.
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

class _SortScreenState extends State<SortScreen> {
  late final App _app;
  final _focus = FocusNode();
  final _zoom = TransformationController();
  final _drag = ValueNotifier(Offset.zero);
  final _undo = <(int, List<(String, Decision)>)>[];
  late List<Photo?> _photos;
  int _index = 0;
  bool _zoomed = false, _bar = true, _started = false;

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

  void _go(int index) {
    if (index >= _photos.length) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute<void>(builder: (_) => SummaryScreen(widget.shootId)),
      );
      return;
    }
    if (index < 0) return;
    _drag.value = Offset.zero;
    setState(() {
      _index = index;
      _zoomed = false;
      _refresh(index);
    });
    unawaited(_prepare());
  }

  /// Several photos at once count as one step to undo.
  void _decide(Map<Photo, Decision> changes, {int? next}) {
    if (!(_app.library?.canSort ?? false)) return;
    final before = <(String, Decision)>[];
    for (final MapEntry(key: photo, value: decision) in changes.entries) {
      if (photo.decision == decision) continue;
      before.add((photo.id, _app.decide(photo, decision)));
      final at = widget.ids.indexOf(photo.id);
      if (at >= 0) _refresh(at);
    }
    if (before.isNotEmpty) _undo.add((_index, before));
    tick();
    next == null ? setState(() {}) : _go(next);
  }

  void _verdict(Verdict v) {
    final photo = _photo;
    if (photo != null) {
      _decide({photo: photo.decision.withVerdict(v)}, next: _index + 1);
    }
  }

  void _stars(int n) {
    final photo = _photo;
    if (photo == null) return;
    // A second tap on the same star removes them all.
    _decide({
      photo: photo.decision.withStars(photo.decision.stars == n ? 0 : n),
    });
  }

  void _color(PhotoColor c) {
    final photo = _photo;
    if (photo == null) return;
    _decide({
      photo: photo.decision.withColor(
        photo.decision.color == c ? PhotoColor.none : c,
      ),
    });
  }

  void _undoLast() {
    if (_undo.isEmpty) return;
    final (index, changes) = _undo.removeLast();
    for (final (id, decision) in changes) {
      final photo = _app.store.photo(id);
      if (photo != null) _app.decide(photo, decision);
      final at = widget.ids.indexOf(id);
      if (at >= 0) _refresh(at);
    }
    _go(index);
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
    _decide({
      for (final p in burst)
        p: p.decision.withVerdict(
          p.id == photo.id ? Verdict.keep : Verdict.reject,
        ),
    }, next: last + 1);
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
                if (_burst.length > 1) _burstStrip(context),
                if (_bar) _judgments(context),
                _verdicts(context),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _top(BuildContext context) {
    final photo = _photo;
    final reasons = _app.flag('suggestions')
        ? photo?.reasons ?? const <String>[]
        : const <String>[];
    return SizedBox(
      height: 52,
      child: Row(
        children: [
          IconButton(
            tooltip: tr('Back'),
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.pop(context),
          ),
          Text(
            '${_index + 1} / ${_photos.length}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: reasons.isEmpty
                ? Text(
                    photo?.name ?? '',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Hue.nightSoft),
                  )
                : Text(
                    tr('Suggestion: {reasons}', {
                      'reasons': reasons.map(reasonName).join(', '),
                    }),
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Hue.gold),
                  ),
          ),
          IconButton(
            tooltip: tr('Edit'),
            icon: const Icon(Icons.tune),
            onPressed: photo == null ? null : _edit,
          ),
          IconButton(
            tooltip: _bar
                ? tr('Hide stars and colors')
                : tr('Show stars and colors'),
            icon: Icon(_bar ? Icons.star : Icons.star_outline),
            onPressed: () => setState(() => _bar = !_bar),
          ),
          IconButton(
            tooltip: tr('Undo'),
            icon: const Icon(Icons.undo),
            onPressed: _undo.isEmpty ? null : _undoLast,
          ),
        ],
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
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth, height = box.maxHeight;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onDoubleTap: _toggleZoom,
          onPanUpdate: (d) => _drag.value += d.delta,
          onPanCancel: () => _drag.value = Offset.zero,
          onPanEnd: (d) => _release(d, width, height),
          child: ValueListenableBuilder(
            valueListenable: _drag,
            child: PreviewImage(
              photo,
              size: PreviewSize.screen,
              fit: BoxFit.contain,
            ),
            builder: (context, drag, image) {
              final sideways = drag.dx.abs() >= drag.dy.abs();
              final force = sideways
                  ? (drag.dx / (width * 0.22)).clamp(-1.0, 1.0)
                  : 0.0;
              return Stack(
                fit: StackFit.expand,
                children: [
                  Transform.translate(
                    offset: drag,
                    child: Transform.rotate(
                      angle: drag.dx / width * 0.12,
                      child: image,
                    ),
                  ),
                  if (force != 0)
                    Align(
                      alignment: Alignment(force > 0 ? -0.8 : 0.8, -0.75),
                      child: Opacity(
                        opacity: force.abs(),
                        child: _Stamp(
                          force > 0 ? Verdict.keep : Verdict.reject,
                        ),
                      ),
                    )
                  else if (photo.decision.verdict != Verdict.undecided)
                    Align(
                      alignment: Alignment.topLeft,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: _Stamp(photo.decision.verdict, small: true),
                      ),
                    ),
                ],
              );
            },
          ),
        );
      },
    );
  }

  void _release(DragEndDetails d, double width, double height) {
    final drag = _drag.value, speed = d.velocity.pixelsPerSecond;
    final sideways = drag.dx.abs() >= drag.dy.abs();
    // Far enough, or a quick flick in the same direction.
    bool passed(double distance, double limit, double velocity) =>
        distance.abs() > limit ||
        (distance.abs() > 24 && velocity * distance.sign > 700);
    if (sideways && passed(drag.dx, width * 0.22, speed.dx)) {
      _verdict(drag.dx > 0 ? Verdict.keep : Verdict.reject);
    } else if (!sideways && passed(drag.dy, height * 0.14, speed.dy)) {
      _go(_index + (drag.dy < 0 ? 1 : -1));
    }
    _drag.value = Offset.zero;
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
    return ColoredBox(
      color: Hue.nightRaised,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
        child: Column(
          children: [
            SizedBox(
              height: 58,
              child: Center(
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  shrinkWrap: true,
                  itemCount: burst.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 4),
                  itemBuilder: (_, i) => Semantics(
                    button: true,
                    selected: i == current,
                    label: tr('Photo {i} of the burst', {'i': i + 1}),
                    child: GestureDetector(
                      onTap: () => _go(widget.ids.indexOf(burst[i].id)),
                      child: Container(
                        width: 80,
                        foregroundDecoration: BoxDecoration(
                          border: Border.all(
                            width: 3,
                            color: i == current ? Hue.gold : Colors.transparent,
                          ),
                        ),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Opacity(
                              opacity:
                                  burst[i].decision.verdict == Verdict.reject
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
                  child: Text(
                    tr('Keep this one, reject the {n} others', {
                      'n': burst.length - 1,
                    }),
                  ),
                ),
                TextButton(onPressed: _compare, child: Text(tr('Compare'))),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _judgments(BuildContext context) {
    final d = _photo?.decision ?? const Decision();
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        children: [
          for (var n = 1; n <= 5; n++)
            IconButton(
              tooltip: tr('{n} stars', {'n': n}),
              visualDensity: VisualDensity.compact,
              icon: Icon(
                n <= d.stars ? Icons.star : Icons.star_outline,
                color: n <= d.stars ? Hue.gold : Hue.nightSoft,
                size: 27,
              ),
              onPressed: () => _stars(n),
            ),
          const SizedBox(width: 10),
          for (final c in PhotoColor.values.skip(1))
            IconButton(
              tooltip: colorName(c),
              isSelected: d.color == c,
              visualDensity: VisualDensity.compact,
              icon: Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: starColors[c],
                  shape: BoxShape.circle,
                  border: Border.all(
                    width: 3,
                    color: d.color == c ? Hue.nightText : Hue.night,
                  ),
                ),
              ),
              onPressed: () => _color(c),
            ),
        ],
      ),
    );
  }

  /// The same as swiping, for a mouse or when swiping is not possible.
  Widget _verdicts(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
    child: Column720(
      width: 520,
      child: SizedBox(
        height: 52,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Hue.reject,
                  side: const BorderSide(color: Hue.reject),
                ),
                onPressed: () => _verdict(Verdict.reject),
                icon: const Icon(Icons.close),
                label: Text(tr('Reject')),
              ),
            ),
            IconButton(
              tooltip: tr('Skip'),
              icon: const Icon(Icons.skip_next),
              onPressed: () => _go(_index + 1),
            ),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Hue.keep,
                  side: const BorderSide(color: Hue.keep),
                ),
                onPressed: () => _verdict(Verdict.keep),
                icon: const Icon(Icons.check),
                label: Text(tr('Keep')),
              ),
            ),
          ],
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

/// Like a rubber stamp on a contact sheet.
class _Stamp extends StatelessWidget {
  const _Stamp(this.verdict, {this.small = false});

  final Verdict verdict;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final color = verdict == Verdict.keep ? Hue.keep : Hue.reject;
    return Transform.rotate(
      angle: small ? 0 : (verdict == Verdict.keep ? -0.14 : 0.14),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: small ? 8 : 16,
          vertical: small ? 2 : 6,
        ),
        decoration: BoxDecoration(
          color: const Color(0xB3151515),
          border: Border.all(color: color, width: small ? 1.5 : 4),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          verdictName(verdict),
          style: TextStyle(
            fontFamily: headline,
            color: color,
            fontSize: small ? 17 : 36,
          ),
        ),
      ),
    );
  }
}
