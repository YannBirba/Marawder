import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/engine.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import 'app.dart';
import 'import.dart';
import 'settings.dart';
import 'shoot.dart';
import 'system_notifier.dart';
import 'theme.dart';
import 'widgets.dart';

/// Shoots are the stops of a journey, joined by a dotted trail.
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
    return Scaffold(
      body: MapBackground(
        child: SafeArea(
          bottom: false,
          child: Column720(
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 8, 8),
                  sliver: SliverToBoxAdapter(
                    child: Row(
                      children: [
                        Expanded(
                          child: libraries.length < 2
                              ? Text(
                                  library?.name ?? 'Marawder',
                                  style: Theme.of(context)
                                      .textTheme
                                      .displaySmall,
                                )
                              : _LibraryPicker(libraries, library!),
                        ),
                        IconButton(
                          tooltip: tr('Settings'),
                          icon: const Icon(Icons.tune),
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => const SettingsScreen(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SliverPadding(
                  padding: EdgeInsets.symmetric(horizontal: 20),
                  sliver: SliverToBoxAdapter(child: _DemoNotice()),
                ),
                const SliverPadding(
                  padding: EdgeInsets.symmetric(horizontal: 20),
                  sliver: SliverToBoxAdapter(child: TransferStatus()),
                ),
                if (shoots.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _Empty(canImport: library?.canSort ?? false),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 20, 110),
                    sliver: SliverList.builder(
                      itemCount: shoots.length,
                      itemBuilder: (context, i) => _Stop(
                        shoots[i],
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
      ),
      floatingActionButton:
          library != null && library.isManaged && library.canSort
          ? FloatingActionButton.extended(
              backgroundColor: Hue.oxblood,
              foregroundColor: Hue.sheet,
              shape: const StadiumBorder(),
              onPressed: () => startImport(context),
              icon: const Icon(Icons.sd_card_outlined),
              label: Text(
                tr('Import photos'),
                style: const TextStyle(fontSize: 17),
              ),
            )
          : null,
    );
  }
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
              style: Theme.of(context).textTheme.displaySmall,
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

class _Stop extends StatelessWidget {
  const _Stop(
    this.shoot, {
    required this.cover,
    required this.index,
    required this.last,
  });

  final Shoot shoot;
  final Photo? cover;
  final int index;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final done = shoot.undecided == 0;
    return InkWell(
      borderRadius: BorderRadius.circular(4),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => ShootScreen(shoot.id)),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 44,
              child: CustomPaint(
                painter: _TrailPainter(index: index, last: last, done: done),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Hue.sheet,
                  border: Border.all(color: Hue.sheet, width: 4),
                  boxShadow: const [
                    BoxShadow(color: Color(0x332B1D12), blurRadius: 5),
                  ],
                ),
                child: SizedBox(
                  width: 112,
                  height: 78,
                  child: cover == null
                      ? const Icon(Icons.image_outlined, color: Hue.soft)
                      : PreviewImage(cover!),
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 5,
                children: [
                  Text(
                    shoot.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: text.titleLarge,
                  ),
                  Text(
                    '${longDate(shoot.shotOn)} · '
                    '${done ? tr('{n} photos, all sorted', {'n': shoot.total}) : tr('{u} to sort out of {n}', {'u': shoot.undecided, 'n': shoot.total})}',
                    style: text.bodyMedium?.copyWith(color: Hue.soft),
                  ),
                  ProgressLine(shoot),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TrailPainter extends CustomPainter {
  const _TrailPainter({
    required this.index,
    required this.last,
    required this.done,
  });

  final int index;
  final bool last, done;

  double _x(double y, double height) =>
      22 + 7 * math.sin((index + y / height) * math.pi);

  @override
  void paint(Canvas canvas, Size size) {
    final dash = Paint()
      ..color = Hue.oxblood
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    final middle = size.height / 2;
    for (var y = 0.0; y < size.height; y += 11) {
      if (index == 0 && y < middle || last && y > middle) continue;
      if ((y + 3 - middle).abs() < 14) continue;
      canvas.drawLine(
        Offset(_x(y, size.height), y),
        Offset(_x(y + 6, size.height), y + 6),
        dash,
      );
    }
    final at = Offset(_x(middle, size.height), middle);
    canvas.drawCircle(at, 9, Paint()..color = Hue.paper);
    if (done) {
      canvas
        ..drawCircle(at, 8, Paint()..color = Hue.moss)
        ..drawPath(
          Path()
            ..moveTo(at.dx - 3.5, at.dy)
            ..lineTo(at.dx - 1, at.dy + 3)
            ..lineTo(at.dx + 4, at.dy - 3),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = Hue.sheet,
        );
    } else {
      // Treasure still to be found.
      canvas
        ..drawLine(
          at.translate(-6, -6),
          at.translate(6, 6),
          dash..strokeWidth = 3,
        )
        ..drawLine(at.translate(6, -6), at.translate(-6, 6), dash);
    }
  }

  @override
  bool shouldRepaint(_TrailPainter old) =>
      old.index != index || old.last != last || old.done != done;
}

class _DemoNotice extends StatelessWidget {
  const _DemoNotice();

  @override
  Widget build(BuildContext context) => !App.of(context).isDemo
      ? const SizedBox.shrink()
      : Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
          decoration: const BoxDecoration(
            color: Hue.sheet,
            border: Border(left: BorderSide(color: Hue.moss, width: 4)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  tr('Demo: everything stays on this device, nothing is sent.'),
                ),
              ),
              TextButton(
                onPressed: () => leaveDemo(context),
                child: Text(tr('Leave')),
              ),
            ],
          ),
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
    return Container(
      margin: const EdgeInsets.only(top: 4, bottom: 4),
      padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
      constraints: const BoxConstraints(minHeight: 48),
      decoration: BoxDecoration(
        color: Hue.sheet,
        border: Border(
          left: BorderSide(color: bad ? Hue.oxblood : Hue.moss, width: 4),
        ),
      ),
      child: Row(
        children: [
          Expanded(child: Text(message)),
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
      ),
    );
  }
}
