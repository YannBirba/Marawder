import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/engine.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import 'app.dart';
import 'import.dart';
import 'ink.dart';
import 'pieces.dart';
import 'settings.dart';
import 'shoot.dart';
import 'system_notifier.dart';
import 'theme.dart';
import 'widgets.dart';

/// Shoots are the places of a map, joined by a trail. The footprints on it
/// show how far each one is sorted.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = App.of(context);
    final library = app.library;
    final shoots = library == null
        ? const <Shoot>[]
        : app.store.shoots(library.id);
    final libraries = app.store.libraries();
    final canImport = library != null && library.isManaged && library.canSort;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column720(
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(24, 14, 10, 0),
                sliver: SliverToBoxAdapter(
                  child: Row(
                    children: [
                      Expanded(
                        child: libraries.length < 2
                            ? Text(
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
                  child: Column(children: [_DemoNotice(), TransferStatus()]),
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
                    itemCount: shoots.length,
                    itemBuilder: (context, i) => _Place(
                      shoots[i],
                      key: ValueKey(shoots[i].id),
                      cover: shoots[i].coverId == null
                          ? null
                          : app.store.photo(shoots[i].coverId!),
                      index: i,
                      last: i == shoots.length - 1,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: canImport
          ? SizedBox(
              width: 300,
              child: SealButton(
                onTap: () => startImport(context),
                icon: Icons.add_photo_alternate_outlined,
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
  Widget build(BuildContext context) => Once(
    duration: const Duration(milliseconds: 2200),
    delay: const Duration(milliseconds: 500),
    curve: Curves.elasticOut,
    builder: (_, t) => CustomPaint(
      size: const Size.square(76),
      painter: _CompassPainter((1 - t) * -1.9 + 0.12),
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
    child: PopupMenuButton<String>(
      tooltip: tr('Change library'),
      onSelected: App.read(context).selectLibrary,
      itemBuilder: (_) => [
        for (final l in all) PopupMenuItem(value: l.id, child: Text(l.name)),
      ],
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              current.name,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.displayMedium,
            ),
          ),
          const Icon(Icons.expand_more),
        ],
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
          Text(
            tr('The map is still blank'),
            style: Theme.of(context).textTheme.headlineMedium,
            textAlign: TextAlign.center,
          ),
          Text(
            canImport
                ? tr(
                    'Plug in a memory card or choose a folder. You can start sorting right away.',
                  )
                : tr('Photos added by the other members will appear here.'),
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
    required this.index,
    required this.last,
  });

  final Shoot shoot;
  final Photo? cover;
  final int index;
  final bool last;

  @override
  State<_Place> createState() => _PlaceState();
}

class _PlaceState extends State<_Place> {
  static const _gap = 92.0, _words = 96.0;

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
    return LayoutBuilder(
      builder: (context, box) {
        final width = math.min(box.maxWidth * 0.62, 400.0);
        final photo = width * 0.68;
        final height = 22 + photo + _words + _gap;
        return SizedBox(
          height: height,
          child: Stack(
            children: [
              Positioned.fill(
                child: Once(
                  delay: Duration(milliseconds: 500 + index.clamp(0, 3) * 260),
                  duration: const Duration(milliseconds: 1300),
                  curve: Curves.easeInOut,
                  builder: (context, drawn) => TweenAnimationBuilder(
                    tween: Tween(
                      end: shoot.total == 0
                          ? 0.0
                          : 1 - shoot.undecided / shoot.total,
                    ),
                    duration: Duration(milliseconds: still(context) ? 0 : 1400),
                    curve: Curves.easeInOutCubic,
                    builder: (_, walked, _) => CustomPaint(
                      painter: _TrailPainter(
                        index: index,
                        last: last,
                        drawn: drawn,
                        walked: walked,
                        print: width,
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
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => ShootScreen(shoot.id),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: left
                        ? CrossAxisAlignment.start
                        : CrossAxisAlignment.end,
                    children: [
                      Transform.rotate(
                        angle: left ? -0.028 : 0.024,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Print(
                              child: SizedBox(
                                width: double.infinity,
                                height: photo - 14,
                                child: cover == null
                                    ? const ColoredBox(
                                        color: Color(0x33543620),
                                        child: Center(child: Pacing(width: 90)),
                                      )
                                    : Hero(
                                        tag: cover.id,
                                        child: PreviewImage(cover),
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
                                  duration: const Duration(milliseconds: 460),
                                  curve: Curves.easeOutBack,
                                  builder: (_, t) => Opacity(
                                    opacity: t.clamp(0, 1),
                                    child: Transform.scale(
                                      scale: 2 - t,
                                      child: const Seal(size: 58),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        shoot.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: left ? TextAlign.start : TextAlign.end,
                        style: text.headlineSmall?.copyWith(height: 1.02),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        done
                            ? tr('{n} photos, all sorted', {'n': shoot.total})
                            : tr('{u} to sort out of {n}', {
                                'u': shoot.undecided,
                                'n': shoot.total,
                              }),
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
    );
  }
}

/// The trail beside a place, down to the next one, and the land around it.
class _TrailPainter extends CustomPainter {
  const _TrailPainter({
    required this.index,
    required this.last,
    required this.drawn,
    required this.walked,
    required this.print,
  });

  final int index;
  final bool last;
  final double drawn, walked, print;

  @override
  void paint(Canvas canvas, Size size) {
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
    switch (index % 3) {
      case 0:
        mountain(canvas, Offset(x(edge), h * 0.27), 30, r, drawn);
        mountain(canvas, Offset(x(edge - 24), h * 0.285), 18, r, drawn);
        if (!last) {
          waves(
            canvas,
            Offset(x(size.width * 0.22) - 40, h - 34),
            90,
            r,
            drawn,
          );
        }
      case 1:
        for (var i = 0; i < 6; i++) {
          tree(
            canvas,
            Offset(x(edge - 14 + r.nextDouble() * 26), h * 0.3 + i * 11),
            19 + r.nextDouble() * 6,
            r,
            drawn,
          );
        }
        if (!last) {
          mountain(canvas, Offset(x(size.width * 0.2), h - 16), 38, r, drawn);
        }
      default:
        waves(canvas, Offset(x(edge) - 30, h * 0.26), 60, r, drawn);
        for (var i = 0; i < 5 && !last; i++) {
          tree(
            canvas,
            Offset(x(size.width * 0.1 + i * 17), h - 26 + r.nextDouble() * 14),
            20,
            r,
            drawn,
          );
        }
    }
  }

  @override
  bool shouldRepaint(_TrailPainter old) =>
      old.drawn != drawn ||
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
                tr('Demo: everything stays on this device, nothing is sent.'),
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
      'The sorting done here will be forgotten. Your own photos stay where they are.',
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
      message = tr('{n} files to send, {size}', {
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
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => AlertDialog(
                title: Text(tr('Files not sent')),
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
