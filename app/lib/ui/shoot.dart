import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/i18n.dart';
import '../core/models.dart';
import 'app.dart';
import 'home.dart';
import 'ink.dart';
import 'pieces.dart';
import 'prints.dart';
import 'sort.dart';
import 'summary.dart';
import 'theme.dart';
import 'widgets.dart';
import 'wax.dart';

enum _Filter { all, undecided, kept, rejected, suggested }

class ShootScreen extends StatefulWidget {
  const ShootScreen(this.id, {super.key});

  final String id;

  @override
  State<ShootScreen> createState() => _ShootScreenState();
}

class _ShootScreenState extends State<ShootScreen> {
  _Filter _filter = _Filter.all;

  /// Photos develop one after the other, only when the screen opens.
  bool _fresh = true;
  late final Timer _dry;

  @override
  void initState() {
    super.initState();
    _dry = Timer(const Duration(milliseconds: 1500), () => _fresh = false);
  }

  @override
  void dispose() {
    _dry.cancel();
    super.dispose();
  }

  bool _shown(Photo p) => switch (_filter) {
    _Filter.all => true,
    _Filter.undecided => p.decision.verdict == Verdict.undecided,
    _Filter.kept => p.decision.verdict == Verdict.keep,
    _Filter.rejected => p.decision.verdict == Verdict.reject,
    _Filter.suggested => p.reasons.isNotEmpty,
  };

  void _open(List<Photo> photos, {Photo? at, Offset? from}) => Navigator.push(
    context,
    InkRoute<void>(
      from: from,
      builder: (_) => SortScreen(
        shootId: widget.id,
        ids: [for (final p in photos) p.id],
        startId: at?.id,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final app = App.of(context);
    final library = app.library;
    final shoot = library == null
        ? null
        : app.store.shoots(library.id, only: widget.id).firstOrNull;
    if (shoot == null) return const Scaffold();
    final all = app.store.photos(widget.id);
    final photos = all.where(_shown).toList();
    final suggestions = app.flag('suggestions');
    final suggested = suggestions
        ? all.where((p) => p.reasons.isNotEmpty).length
        : 0;
    final finished = shoot.total > 0 && shoot.undecided == 0;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        actions: [
          if (library!.canSort)
            IconButton(
              tooltip: tr('Rename'),
              icon: const Icon(Icons.edit_outlined),
              onPressed: () async {
                final name = await askText(
                  context,
                  tr('Name of the shoot'),
                  shoot.name,
                  tr('Rename'),
                );
                if (name == null || name.isEmpty) return;
                try {
                  if (!app.isDemo) {
                    await app.api.patch(
                      'libraries/${library.id}/shoots/${shoot.id}',
                      {'name': name},
                    );
                  }
                  app.store.renameShoot(shoot.id, name);
                  app.refresh();
                } catch (e) {
                  if (context.mounted) say(context, errorText(e));
                }
              },
            ),
        ],
      ),
      body: MoodOf(
        shoot.coverId == null ? null : app.store.photo(shoot.coverId!),
        builder: (context, mood) => CustomPaint(
          painter: _Sky(mood),
          child: LayoutBuilder(
            builder: (context, box) {
              final width = (box.maxWidth > 1240 ? 1240.0 : box.maxWidth) - 28;
              final rows = _rows(photos, width);
              return Column720(
                width: 1240,
                child: CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                      sliver: SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(shoot.name, style: text.displaySmall),
                            Text(
                              longDate(shoot.shotOn),
                              style: text.titleMedium?.copyWith(
                                color: Hue.soft,
                              ),
                            ),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 560),
                              child: TrailProgress(
                                shoot.total == 0
                                    ? 0
                                    : 1 - shoot.undecided / shoot.total,
                                label: tr(
                                  '{k} kept, {r} rejected, {u} undecided',
                                  {
                                    'k': shoot.kept,
                                    'r': shoot.rejected,
                                    'u': shoot.undecided,
                                  },
                                ),
                              ),
                            ),
                            const TransferStatus(),
                            const SizedBox(height: 4),
                            // The counts are the filters.
                            Wrap(
                              spacing: 18,
                              children: [
                                for (final (f, n, label) in [
                                  (
                                    _Filter.kept,
                                    shoot.kept,
                                    tr('Kept photos', {'n': shoot.kept}),
                                  ),
                                  (
                                    _Filter.rejected,
                                    shoot.rejected,
                                    tr('Rejected photos', {
                                      'n': shoot.rejected,
                                    }),
                                  ),
                                  (
                                    _Filter.undecided,
                                    shoot.undecided,
                                    tr('Undecided'),
                                  ),
                                  if (suggested > 0)
                                    (
                                      _Filter.suggested,
                                      suggested,
                                      tr('To check'),
                                    ),
                                ])
                                  if (n > 0 || _filter == f)
                                    _Count(
                                      n,
                                      label,
                                      color: switch (f) {
                                        _Filter.kept => Hue.moss,
                                        _Filter.rejected => Hue.oxblood,
                                        _ => Hue.ink,
                                      },
                                      selected: _filter == f,
                                      onTap: () => setState(
                                        () => _filter = _filter == f
                                            ? _Filter.all
                                            : f,
                                      ),
                                    ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (photos.isEmpty)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(child: Text(tr('No photo here.'))),
                      ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
                      sliver: SliverList.builder(
                        itemCount: rows.length,
                        itemBuilder: (_, i) {
                          final (row, height) = rows[i];
                          return SizedBox(
                            height: height + 9,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 7,
                              children: [
                                for (final (k, p) in row.indexed)
                                  SizedBox(
                                    key: ValueKey(p.id),
                                    width: height * _shape(p),
                                    height: height,
                                    child: _Tile(
                                      p,
                                      order: _fresh ? i * 3 + k : null,
                                      ribbon: p.stackId == null
                                          ? null
                                          : mood?.ink ?? Hue.line,
                                      tied:
                                          k + 1 < row.length &&
                                          p.stackId != null &&
                                          row[k + 1].stackId == p.stackId,
                                      suggestions: suggestions,
                                      onTap: (from) =>
                                          _open(photos, at: p, from: from),
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Column720(
            width: 480,
            asBar: true,
            child: Row(
              children: [
                if (finished)
                  Expanded(
                    child: SealButton(
                      onTap: _summary,
                      emblem: Emblem.check,
                      color: Hue.moss,
                      label: tr('Summary'),
                    ),
                  )
                else if (library.canSort)
                  Expanded(
                    child: Builder(
                      builder: (context) => SealButton(
                        onTap: all.isEmpty
                            ? null
                            : () => _open(all, from: InkRoute.of(context)),
                        emblem: Emblem.prints,
                        label: tr('Sort {n} photos', {'n': shoot.undecided}),
                      ),
                    ),
                  ),
                const SizedBox(width: 8),
                if (finished && library.canSort)
                  TextButton(
                    onPressed: () => _open(all),
                    child: Text(tr('Review')),
                  )
                else
                  TextButton(onPressed: _summary, child: Text(tr('Summary'))),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _summary() => Navigator.push(
    context,
    MaterialPageRoute<void>(builder: (_) => SummaryScreen(widget.id)),
  );

  static double _shape(Photo p) => ratioOf(p).clamp(0.5, 2.4);

  /// Whole photos, uncropped, in rows as wide as the screen.
  static List<(List<Photo>, double)> _rows(List<Photo> photos, double width) {
    final wanted = width < 600 ? 128.0 : 190.0;
    final rows = <(List<Photo>, double)>[];
    var row = <Photo>[];
    var shapes = 0.0;
    for (final p in photos) {
      row.add(p);
      shapes += _shape(p);
      final height = (width - 7 * (row.length - 1)) / shapes;
      if (height <= wanted) {
        rows.add((row, height));
        row = [];
        shapes = 0;
      }
    }
    if (row.isNotEmpty) rows.add((row, wanted));
    return rows;
  }
}

class _Count extends StatelessWidget {
  const _Count(
    this.n,
    this.label, {
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final int n;
  final String label;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Press(
    selected: selected,
    onTap: onTap,
    child: CustomPaint(
      foregroundPainter: selected ? _Underline(color) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          spacing: 6,
          children: [
            Rolling(
              n,
              style: TextStyle(
                fontFamily: headline,
                fontSize: 30,
                height: 1,
                color: color,
              ),
            ),
            Text(label, style: const TextStyle(fontSize: 17)),
          ],
        ),
      ),
    ),
  );
}

class _Underline extends CustomPainter {
  const _Underline(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height - 4;
    canvas.drawPath(
      Path()
        ..moveTo(0, y)
        ..quadraticBezierTo(size.width * 0.4, y - 4, size.width, y - 1),
      nib(2.6, color: color),
    );
  }

  @override
  bool shouldRepaint(_Underline old) => old.color != color;
}

/// A wash of the shoot's own ink behind its name.
class _Sky extends CustomPainter {
  const _Sky(this.mood);

  final Mood? mood;

  @override
  void paint(Canvas canvas, Size size) {
    if (mood == null) return;
    wash(
      canvas,
      Rect.fromCenter(
        center: Offset(size.width * 0.78, 40),
        width: 380,
        height: 250,
      ),
      mood!,
      mood!.index + 4,
      1,
    );
  }

  @override
  bool shouldRepaint(_Sky old) => old.mood != mood;
}

/// A small print. What was decided shows in its relief: a kept photo rises
/// from the map, a rejected one sinks into it and fades to brown.
class _Tile extends StatelessWidget {
  const _Tile(
    this.photo, {
    required this.suggestions,
    required this.onTap,
    this.order,
    this.ribbon,
    this.tied = false,
  });

  final Photo photo;
  final bool suggestions;
  final ValueChanged<Offset?> onTap;

  /// Its turn to develop, when the screen opens.
  final int? order;

  /// Ties the photos of a burst together.
  final Color? ribbon;
  final bool tied;

  @override
  Widget build(BuildContext context) {
    final d = photo.decision;
    final rejected = d.verdict == Verdict.reject;
    final kept = d.verdict == Verdict.keep;
    final quick = Duration(milliseconds: still(context) ? 0 : 420);
    Widget image = Hero(tag: photo.id, child: PreviewImage(photo));
    if (order case final order? when !still(context)) {
      final wait = order.clamp(0, 16) * 45;
      image = TweenAnimationBuilder(
        tween: Tween(begin: 0.0, end: 1.0),
        duration: Duration(milliseconds: 420 + wait),
        curve: Interval(wait / (420 + wait), 1, curve: Curves.easeOut),
        child: image,
        builder: (_, t, child) => t >= 1
            ? child!
            : ColorFiltered(colorFilter: developed(t), child: child),
      );
    }
    return Press(
      tilt: true,
      label: '${photo.name}, ${verdictName(d.verdict)}',
      onTap: () => onTap(InkRoute.of(context)),
      child: TweenAnimationBuilder(
        tween: Tween(end: kept ? 1.0 : (rejected ? 0.0 : 0.45)),
        duration: quick,
        curve: Curves.easeOutCubic,
        child: image,
        builder: (_, lift, image) => Transform.scale(
          scale: rejected ? 0.94 : 1,
          child: Stack(
            fit: StackFit.expand,
            clipBehavior: Clip.none,
            children: [
              Print(
                border: 4,
                seed: photo.id.hashCode,
                lift: lift,
                child: rejected
                    ? ColorFiltered(
                        colorFilter: developed(0, opacity: 0.45),
                        child: image,
                      )
                    : image!,
              ),
              if (rejected)
                Center(
                  child: TweenAnimationBuilder(
                    tween: Tween(begin: 0.0, end: 1.0),
                    duration: quick,
                    builder: (_, t, _) => Cross(part: t, size: 44, width: 5),
                  ),
                ),
              if (ribbon case final ribbon?)
                Positioned(
                  left: 0,
                  // Across the gap, up to the next photo.
                  right: tied ? -9 : 0,
                  bottom: -3,
                  height: 5,
                  child: CustomPaint(painter: _Ribbon(ribbon)),
                ),
              Positioned(
                right: -4,
                bottom: -4,
                child: AnimatedScale(
                  scale: kept ? 1 : 0,
                  duration: quick,
                  curve: Curves.easeOutBack,
                  child: Seal(size: 42, seed: photo.id.hashCode % 90),
                ),
              ),
              Positioned(
                left: 8,
                top: 8,
                child: Row(
                  spacing: 4,
                  children: [
                    if (d.stars > 0) _Badge(text: '${d.stars} ★'),
                    if (d.color != PhotoColor.none)
                      Seal(
                        size: 19,
                        color: starColors[d.color]!,
                        emblem: Emblem.none,
                      ),
                    if (suggestions && photo.reasons.isNotEmpty && !rejected)
                      const _Badge(icon: Icons.visibility_outlined),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Ribbon extends CustomPainter {
  const _Ribbon(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size;
    canvas
      ..drawRRect(
        RRect.fromRectXY(all.shift(const Offset(0, 1.5)), 1, 1),
        shade(1.6, alpha: 0.45),
      )
      ..drawRect(
        all,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.lerp(color, Colors.white, 0.3)!,
              color,
              Color.lerp(color, Colors.black, 0.3)!,
            ],
          ).createShader(all),
      );
  }

  @override
  bool shouldRepaint(_Ribbon old) => old.color != color;
}

class _Badge extends StatelessWidget {
  const _Badge({this.icon, this.text});

  final IconData? icon;
  final String? text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
    decoration: BoxDecoration(
      color: const Color(0xCC151515),
      borderRadius: BorderRadius.circular(3),
    ),
    child: icon != null
        ? Icon(icon, size: 15, color: Hue.nightText)
        : Text(
            text!,
            style: const TextStyle(color: Hue.nightText, fontSize: 13),
          ),
  );
}
