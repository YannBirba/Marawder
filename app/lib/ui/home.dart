import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../core/engine.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import 'ease.dart';
import 'app.dart';
import 'import.dart';
import 'ink.dart';
import 'keepsake.dart';
import 'life.dart';
import 'pieces.dart';
import 'prints.dart';
import 'settings.dart';
import 'shoot.dart';
import 'system_notifier.dart';
import 'snap.dart';
import 'theme.dart';
import 'widgets.dart';
import 'wax.dart';
import 'flights.dart';
import 'paper.dart';
import 'penned.dart';
import 'sign.dart';

/// Shoots are the places of a map, joined by a trail. The footprints on it
/// show how far each one is sorted.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _places = GlobalKey();

  /// Where the page rests to show a place: in the middle, above the button.
  double _rest(ScrollMetrics page, int i) {
    final list = _places.currentContext?.findRenderObject();
    if (list is! RenderSliver || list.geometry == null) return page.pixels;
    final height = _PlaceState.heightIn(list.constraints.crossAxisExtent);
    final middle =
        list.constraints.precedingScrollExtent +
        height * i +
        (height - _PlaceState._gap) / 2;
    return (middle - (page.viewportDimension - 96) / 2).clamp(
      page.minScrollExtent,
      page.maxScrollExtent,
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = App.of(context);
    final library = app.library;
    final shoots = library == null
        ? const <Shoot>[]
        : app.store.shoots(library.id);
    final libraries = app.store.libraries();
    List<double> stops(ScrollMetrics page) => [
      page.minScrollExtent,
      for (var i = 0; i < shoots.length; i++) _rest(page, i),
    ];
    final canImport = library != null && library.isManaged && library.canSort;
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          SafeArea(
            bottom: false,
            child: Column720(
              child: Notches(
                stops: stops,
                child: CustomScrollView(
                  physics: shoots.isEmpty ? null : Snap(stops),
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(24, 14, 10, 0),
                      sliver: SliverToBoxAdapter(
                        child: Row(
                          children: [
                            Expanded(
                              child: libraries.length < 2
                                  ? Penned(
                                      library?.name ?? 'Marawder',
                                      style: Theme.of(context)
                                          .textTheme
                                          .displayMedium,
                                    )
                                  : _LibraryPicker(libraries, library!),
                            ),
                            Press(
                              tooltip: tr('Settings'),
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) => const SettingsScreen(),
                                ),
                              ),
                              child: const _Compass(),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SliverPadding(
                      padding: EdgeInsets.symmetric(horizontal: 24),
                      sliver: SliverToBoxAdapter(
                        child: Column(
                          children: [_DemoNotice(), TransferStatus()],
                        ),
                      ),
                    ),
                    if (shoots.isEmpty)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: _Empty(canImport: library?.canSort ?? false),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.only(bottom: 104),
                        sliver: SliverList.builder(
                          key: _places,
                          itemCount: shoots.length,
                          itemBuilder: (context, i) => _Place(
                            shoots[i],
                            key: ValueKey(shoots[i].id),
                            cover: shoots[i].coverId == null
                                ? null
                                : app.store.photo(shoots[i].coverId!),
                            samples: app.store.samples(
                              shoots[i].id,
                              not: shoots[i].coverId,
                            ),
                            // Counted from the oldest: a new shoot changes no other.
                            kind: Keepsake.values[(shoots.length - 1 - i) % 4],
                            rest: (page) => _rest(page, i),
                            index: i,
                            last: i == shoots.length - 1,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const Dust(),
          const Birds(),
        ],
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: canImport
          ? SizedBox(
              width: 300,
              child: SealButton(
                onTap: () => startImport(context),
                emblem: Emblem.photos,
                label: tr('Import photos'),
              ),
            )
          : null,
    );
  }
}

/// The needle looks for the north when the map opens.
class _Compass extends StatelessWidget {
  const _Compass();

  @override
  Widget build(BuildContext context) => Swing(
    loose: 5,
    limit: 2.4,
    pivot: Alignment.center,
    child: Once(
      duration: const Duration(milliseconds: 2200),
      delay: const Duration(milliseconds: 500),
      curve: Ease.wobble,
      builder: (_, t) => RepaintBoundary(
        child: Forever(
          every: const Duration(seconds: 9),
          // Never quite still.
          builder: (_, idle) => AnimatedBuilder(
            animation: idle,
            builder: (_, _) => CustomPaint(
              size: const Size.square(76),
              painter: _CompassPainter(
                (1 - t) * -1.9 +
                    0.12 +
                    0.05 * math.sin(idle.value * 2 * math.pi) +
                    0.03 * math.sin(idle.value * 6 * math.pi),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _CompassPainter extends CustomPainter {
  const _CompassPainter(this.turn);

  final double turn;

  @override
  void paint(Canvas canvas, Size size) =>
      compass(canvas, size.center(Offset.zero), 34, turn, 1);

  @override
  bool shouldRepaint(_CompassPainter old) => old.turn != turn;
}

class _LibraryPicker extends StatelessWidget {
  const _LibraryPicker(this.all, this.current);

  final List<Library> all;
  final Library current;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Builder(
      builder: (context) => Press(
        tooltip: tr('Change library'),
        onTap: () async {
          final app = App.read(context);
          final to = await unroll(context, [
            for (final l in all) (l.id, l.name),
          ], current: current.id);
          if (to != null) app.selectLibrary(to);
        },
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            Flexible(
              child: Penned(
                current.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.displayMedium,
              ),
            ),
            const Sign(Signs.down, size: 20),
          ],
        ),
      ),
    ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty({required this.canImport});

  final bool canImport;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(32, 0, 32, 120),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 10,
        children: [
          const Pacing(width: 180),
          Penned(
            tr('No shoots yet'),
            style: Theme.of(context).textTheme.headlineMedium,
            textAlign: TextAlign.center,
          ),
          Text(
            canImport
                ? tr(
                    'Plug in a memory card or choose a folder: you can sort right away.',
                  )
                : tr('Photos from the other members will appear here.'),
            style: Theme.of(context).textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    ),
  );
}

class _Place extends StatefulWidget {
  const _Place(
    this.shoot, {
    super.key,
    required this.cover,
    required this.samples,
    required this.kind,
    required this.rest,
    required this.index,
    required this.last,
  });

  final Shoot shoot;
  final Photo? cover;
  final List<Photo> samples;
  final Keepsake kind;
  final double Function(ScrollMetrics page) rest;
  final int index;
  final bool last;

  @override
  State<_Place> createState() => _PlaceState();
}

class _PlaceState extends State<_Place> {
  /// What the shoot opens from.
  final _print = GlobalKey();

  static const _gap = 92.0, _words = 96.0;

  static double _wide(double page) => math.min(page * 0.62, 400);
  static double heightIn(double page) =>
      22 + _wide(page) * 0.68 + _words + _gap;

  /// What the map shows. It waits until someone looks: the steps made while
  /// sorting are walked on the way back.
  late Shoot shoot = widget.shoot;

  @override
  Widget build(BuildContext context) {
    if (ModalRoute.isCurrentOf(context) ?? true) shoot = widget.shoot;
    final index = widget.index, last = widget.last, cover = widget.cover;
    final text = Theme.of(context).textTheme;
    final done = shoot.total > 0 && shoot.undecided == 0;
    final left = index.isEven;
    return MoodOf(
      cover,
      builder: (context, mood) => LayoutBuilder(
        builder: (context, box) {
          final width = _wide(box.maxWidth);
          final photo = width * 0.68;
          final height = heightIn(box.maxWidth);
          return SizedBox(
            height: height,
            child: Stack(
              children: [
                Positioned.fill(
                  child: Once(
                    delay: Duration(
                      milliseconds: 500 + index.clamp(0, 3) * 260,
                    ),
                    duration: const Duration(milliseconds: 1300),
                    curve: Curves.easeInOut,
                    builder: (context, drawn) => TweenAnimationBuilder(
                      tween: Tween(
                        end: shoot.total == 0
                            ? 0.0
                            : 1 - shoot.undecided / shoot.total,
                      ),
                      duration: Duration(
                        milliseconds: still(context) ? 0 : 1400,
                      ),
                      curve: Ease.move,
                      builder: (_, walked, _) => CustomPaint(
                        painter: _TrailPainter(
                          index: index,
                          last: last,
                          drawn: drawn,
                          walked: walked,
                          print: width,
                          mood: mood,
                        ),
                      ),
                    ),
                  ),
                ),
                if (!done)
                  Positioned.fill(
                    child: RepaintBoundary(
                      child: Forever(
                        every: Duration(seconds: 9 + index % 3 * 2),
                        builder: (_, t) => CustomPaint(
                          painter: _PasserPainter(
                            t,
                            index: index,
                            last: last,
                            print: width,
                            from: shoot.total == 0
                                ? 0
                                : 1 - shoot.undecided / shoot.total,
                          ),
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  top: 22,
                  left: left ? 22 : null,
                  right: left ? null : 22,
                  width: width,
                  child: Press(
                    depth: 0.035,
                    tilt: true,
                    onTap: () => openPrint(
                      _print.currentContext ?? context,
                      (_) => ShootScreen(shoot.id),
                      cover == null
                          ? const ColoredBox(color: Hue.sheet)
                          : ExcludeSemantics(child: PreviewImage(cover)),
                    ),
                    child: Column(
                      crossAxisAlignment: left
                          ? CrossAxisAlignment.start
                          : CrossAxisAlignment.end,
                      children: [
                        SizedBox(
                          height: photo,
                          child: Transform.rotate(
                            angle: left ? -0.028 : 0.024,
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Positioned.fill(
                                  key: _print,
                                  child: Once(
                                    delay: Duration(
                                      milliseconds:
                                          500 + index.clamp(0, 3) * 200,
                                    ),
                                    duration: const Duration(milliseconds: 900),
                                    curve: Ease.settle,
                                    // The pile is dealt when the map opens.
                                    builder: (_, dealt) => Near(
                                      rest: widget.rest,
                                      step: height,
                                      builder: (_, phase) => KeepsakeView(
                                        widget.kind,
                                        cover: cover,
                                        others: widget.samples,
                                        date: shoot.shotOn,
                                        mood: mood,
                                        seed: shoot.id.hashCode,
                                        toRight: left,
                                        phase: phase == 0 ? 1 - dealt : phase,
                                      ),
                                    ),
                                  ),
                                ),
                                if (done)
                                  Positioned(
                                    right: left ? -14 : null,
                                    left: left ? null : -14,
                                    bottom: -12,
                                    child: Once(
                                      delay: const Duration(milliseconds: 1300),
                                      duration: const Duration(
                                        milliseconds: 460,
                                      ),
                                      curve: Ease.settle,
                                      builder: (_, t) => Opacity(
                                        opacity: t.clamp(0, 1),
                                        child: Transform.scale(
                                          scale: 2 - t,
                                          child: Seal(
                                            size: 68,
                                            seed: index * 7.0,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Penned(
                          shoot.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: left ? TextAlign.start : TextAlign.end,
                          style: text.headlineSmall?.copyWith(height: 1.02),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          done
                              ? tr('{n} photos sorted', {'n': shoot.total})
                              : shoot.undecided == shoot.total
                              ? tr('{n} photos to sort', {'n': shoot.total})
                              : tr('{n} left to sort', {'n': shoot.undecided}),
                          style: text.bodyLarge?.copyWith(
                            color: done ? Hue.moss : Hue.soft,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

Path _trail(Size size, double print, int index, {required bool last}) {
  // Drawn for a print on the left, mirrored for the others.
  double x(double v) => index.isEven ? v : size.width - v;
  final h = size.height, free = size.width - print - 22;
  final side = print + 22 + free * 0.34;
  final first = index == 0;
  final path = Path();
  if (first) {
    path
      ..moveTo(x(side + free * 0.18), 6)
      ..quadraticBezierTo(x(side - free * 0.2), h * 0.1, x(side), h * 0.24);
  } else {
    path
      ..moveTo(x(size.width * 0.5), 0)
      ..cubicTo(
        x(size.width * 0.66),
        -4,
        x(side + free * 0.05),
        h * 0.08,
        x(side),
        h * 0.24,
      );
  }
  if (last) {
    path.cubicTo(
      x(side - free * 0.14),
      h * 0.34,
      x(side + free * 0.3),
      h * 0.4,
      x(side + free * 0.04),
      h * 0.52,
    );
  } else {
    path
      ..cubicTo(
        x(side - free * 0.14),
        h * 0.4,
        x(side + free * 0.3),
        h * 0.48,
        x(side + free * 0.16),
        h * 0.62,
      )
      ..cubicTo(
        x(side - free * 0.06),
        h * 0.83,
        x(size.width * 0.74),
        h + 6,
        x(size.width * 0.5),
        h,
      );
  }
  return path;
}

/// Now and then, someone walks on along the trail that is left to do.
class _PasserPainter extends CustomPainter {
  _PasserPainter(
    this.t, {
    required this.index,
    required this.last,
    required this.print,
    required this.from,
  }) : super(repaint: t);

  final Animation<double> t;
  final int index;
  final bool last;
  final double print, from;

  @override
  void paint(Canvas canvas, Size size) {
    // Each place waits for the walker to leave the one before.
    final at = (t.value * 1.6 - 0.35) * 1.35;
    if (at <= 0 || t.value == 0) return;
    final m = _trail(size, print, index, last: last).computeMetrics().first;
    const stride = 17.0;
    var left = false;
    for (var d = m.length * from + stride / 2; d < m.length; d += stride) {
      left = !left;
      final behind = at - (d / m.length - from) / math.max(1 - from, 0.05);
      // Fresh prints are dark, then the paper drinks them.
      if (behind < 0 || behind > 0.38) continue;
      final p = m.getTangentForOffset(d)!;
      final a = math.atan2(p.vector.dy, p.vector.dx);
      footprint(
        canvas,
        p.position + Offset(-math.sin(a), math.cos(a)) * (left ? -4.6 : 4.6),
        a + math.pi / 2,
        left,
        0.62 * math.min(1, behind / 0.03) * (1 - behind / 0.38),
      );
    }
  }

  @override
  bool shouldRepaint(_PasserPainter old) =>
      old.from != from || old.index != index || old.last != last;
}

/// The trail beside a place, down to the next one, and the land around it.
class _TrailPainter extends CustomPainter {
  const _TrailPainter({
    required this.index,
    required this.last,
    required this.drawn,
    required this.walked,
    required this.print,
    required this.mood,
  });

  final Mood? mood;
  final int index;
  final bool last;
  final double drawn, walked, print;

  @override
  void paint(Canvas canvas, Size size) {
    double x(double v) => index.isEven ? v : size.width - v;
    final h = size.height, free = size.width - print - 22;
    final side = print + 22 + free * 0.34;
    final path = _trail(size, print, index, last: last);
    if (mood case final mood? when !plain) {
      wash(
        canvas,
        Rect.fromLTWH(
          index.isEven ? -14 : size.width - print * 1.16 - 14,
          -8,
          print * 1.16 + 28,
          print * 0.68 + 118,
        ),
        mood,
        index * 13 + 2,
        drawn,
      );
    }
    final m = path.computeMetrics().first;
    final from = m.length * walked;
    for (var d = from + 6; d < m.length * drawn; d += 15) {
      canvas.drawPath(
        m.extractPath(d, math.min(d + 8, m.length)),
        nib(2.4, color: Hue.oxblood, alpha: 0.85),
      );
    }
    walk(canvas, path, math.min(walked, drawn));
    if (last) {
      cross(
        canvas,
        Rect.fromCenter(
          center: Offset(x(side - free * 0.02), h * 0.52 + 26),
          width: 30,
          height: 30,
        ),
        ((drawn - 0.7) / 0.3).clamp(0, 1),
        nib(6, color: Hue.oxblood),
      );
    }
    final r = math.Random(index * 7 + 5);
    final edge = side + free * 0.46;
    // Beside the print, then in the open below it.
    final near = Offset(x(edge).clamp(36, size.width - 36), h * 0.27);
    final below = Offset(x(size.width * 0.2), h - 26);
    if (plain) return;
    switch (mood?.land ?? Land.mountains) {
      case Land.mountains:
        mountain(canvas, near, 30, r, drawn);
        mountain(canvas, near.translate(-22, 6), 18, r, drawn);
        if (!last) mountain(canvas, below.translate(0, 10), 38, r, drawn);
      case Land.forest:
        for (var i = 0; i < 6; i++) {
          tree(
            canvas,
            near.translate(r.nextDouble() * 30 - 15, i * 11),
            19 + r.nextDouble() * 6,
            r,
            drawn,
          );
        }
        for (var i = 0; i < 5 && !last; i++) {
          tree(
            canvas,
            below.translate(i * 17 - 38, r.nextDouble() * 14),
            21,
            r,
            drawn,
          );
        }
      case Land.sea:
        waves(canvas, near.translate(-26, -8), 62, r, drawn);
        if (!last) waves(canvas, below.translate(-44, -8), 100, r, drawn);
      case Land.stars:
        constellation(canvas, near.translate(-4, 0), 52, r, drawn);
        if (!last) constellation(canvas, below, 96, r, drawn);
      case Land.dunes:
        dunes(canvas, near.translate(-26, 0), 58, r, drawn);
        if (!last) dunes(canvas, below.translate(-48, -8), 104, r, drawn);
    }
  }

  @override
  bool shouldRepaint(_TrailPainter old) =>
      old.drawn != drawn ||
      old.mood != mood ||
      old.walked != walked ||
      old.print != print ||
      old.last != last ||
      old.index != index;
}

class _DemoNotice extends StatelessWidget {
  const _DemoNotice();

  @override
  Widget build(BuildContext context) => !App.of(context).isDemo
      ? const SizedBox.shrink()
      : Row(
          children: [
            Expanded(
              child: Text(
                tr('Example photos. Nothing leaves this device.'),
                style: const TextStyle(color: Hue.soft),
              ),
            ),
            TextButton(
              onPressed: () => leaveDemo(context),
              child: Text(tr('Leave')),
            ),
          ],
        );
}

Future<void> leaveDemo(BuildContext context) async {
  final app = App.read(context);
  final navigator = Navigator.of(context);
  if (!await confirm(
    context,
    tr('Leave the demo?'),
    tr(
      'The sorting done in the demo will be forgotten. Your own photos are not affected.',
    ),
    tr('Leave'),
  )) {
    return;
  }
  navigator.popUntil((r) => r.isFirst);
  await app.disconnect();
}

/// One line about what is travelling, and what blocks it.
class TransferStatus extends StatelessWidget {
  const TransferStatus({super.key});

  @override
  Widget build(BuildContext context) {
    final app = App.of(context);
    final left = app.store.outstanding();
    final failed = app.store.failedFiles();
    final trouble = app.engine.trouble;
    final String message;
    if (trouble != Trouble.none) {
      message = troubleText(trouble);
    } else if (failed.isNotEmpty) {
      message = tr('{n} files could not be sent.', {'n': failed.length});
    } else if (left.files > 0 && !app.isDemo) {
      message = tr('Sending {n} files, {size}', {
        'n': left.files,
        'size': bytes(left.bytes),
      });
    } else {
      return const SizedBox.shrink();
    }
    final bad = trouble != Trouble.none || failed.isNotEmpty;
    final line = Row(
      children: [
        Expanded(
          child: Text(
            message,
            style: TextStyle(color: bad ? Hue.oxblood : Hue.soft),
          ),
        ),
        if (!bad) const Pacing(width: 72),
        if (failed.isNotEmpty)
          TextButton(
            onPressed: () => showNote<void>(
              context: context,
              builder: (_) => AlertDialog(
                title: Penned(tr('Files not sent')),
                content: SingleChildScrollView(
                  child: Text(
                    failed.map((f) => '${f.name}: ${f.error}').join('\n'),
                  ),
                ),
              ),
            ),
            child: Text(tr('Details')),
          ),
        if (bad)
          TextButton(onPressed: app.engine.retry, child: Text(tr('Retry'))),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: bad
          ? Slip(child: line)
          : ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: line,
            ),
    );
  }
}
