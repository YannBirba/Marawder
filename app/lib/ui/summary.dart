import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart' as selector;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as path;

import '../core/i18n.dart';
import '../core/models.dart';
import '../core/source.dart';
import 'ease.dart';
import 'app.dart';
import 'home.dart';
import 'ink.dart';
import 'pieces.dart';
import 'prints.dart';
import 'theme.dart';
import 'touch.dart';
import 'wax.dart';
import 'widgets.dart';
import 'paper.dart';
import 'penned.dart';
import 'sign.dart';

/// Where a shoot ends: the counts, then what to do next. Nothing starts alone.
class SummaryScreen extends StatefulWidget {
  const SummaryScreen(this.shootId, {super.key, this.arrived = false});

  final String shootId;

  /// Reached by sorting the last photo.
  final bool arrived;

  @override
  State<SummaryScreen> createState() => _SummaryScreenState();
}

class _SummaryScreenState extends State<SummaryScreen> {
  bool _busy = false;
  Timer? _follow;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
    // Follow running exports; nothing is asked when there are none.
    _follow = Timer.periodic(const Duration(seconds: 3), (_) {
      final app = App.read(context);
      final exports = app.engine.activity[app.library?.id]?['exports'] as List?;
      final running = (exports ?? const []).cast<Map<String, dynamic>>().any(
        (e) =>
            (e['done'] as int) + (e['failed'] as List).length <
            (e['total'] as int),
      );
      if (running) unawaited(_refresh());
    });
  }

  @override
  void dispose() {
    _follow?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      await App.read(context).engine.refreshActivity();
    } catch (_) {
      // Offline: the last known state stays on screen.
    }
  }

  Future<void> _run(Future<String?> Function(App app) work) async {
    setState(() => _busy = true);
    final app = App.read(context);
    String? message;
    try {
      message = await work(app);
    } catch (e) {
      message = errorText(e);
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (message != null) say(context, message);
    await _refresh();
  }

  Future<void> _export(String kind, List<Photo> photos) async {
    var started = false;
    await _run((app) async {
      await app.api.post('libraries/${app.library!.id}/exports', {
        'kind': kind,
        'photo_ids': [for (final p in photos) p.id],
      });
      started = true;
      return tr('Started. Follow the progress below.');
    });
    if (!started) return;
    // The progress is the last thing on the screen, a phone hides it.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || !_scroll.hasClients) return;
    await _scroll.animateTo(
      _scroll.position.maxScrollExtent,
      duration: Duration(milliseconds: still(context) ? 1 : 400),
      curve: Ease.out,
    );
  }

  Future<void> _cleanUp(Library library, List<Photo> rejected) async {
    if (!await confirm(
      context,
      tr('Move {n} photos to the trash?', {'n': rejected.length}),
      App.read(context).isDemo
          ? tr('In the demo, no file is deleted.')
          : tr(
              'You can restore them for {days} days. After that, they are deleted for good.',
              {'days': library.trashDays},
            ),
      tr('Move to the trash'),
    )) {
      return;
    }
    await _run((app) async {
      final ids = [for (final p in rejected) p.id];
      if (!app.isDemo) {
        await app.api.post('libraries/${library.id}/trash', {'photo_ids': ids});
      }
      app.store.setState(ids, 'trashed');
      app.refresh();
      return tr('{n} photos moved to the trash.', {'n': rejected.length});
    });
  }

  Future<void> _share(Shoot shoot, List<Photo> kept) async {
    final request = await showNote<(String, int, String)>(
      context: context,
      builder: (_) => _ShareDialog(shoot.name),
    );
    if (request == null) return;
    String? url;
    await _run((app) async {
      final answer = await app.api.post('libraries/${app.library!.id}/shares', {
        'title': request.$1,
        'expires_in_days': request.$2,
        'password': request.$3.isEmpty ? null : request.$3,
        'photo_ids': [for (final p in kept) p.id],
      });
      url = answer['url'] as String;
      return null;
    });
    if (url == null || !mounted) return;
    await showNote<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('The gallery is ready')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Text(tr('Copy this link now: it will not be shown again.')),
            SelectableText(
              url!,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: url!));
              if (context.mounted) Navigator.pop(context);
            },
            child: Text(tr('Copy the link')),
          ),
        ],
      ),
    );
  }

  /// Brings finished JPEG files onto this device.
  Future<void> _save(Map<String, dynamic> export, List<Photo> photos) async {
    String? folder;
    if (!Platform.isAndroid) {
      folder = await selector.getDirectoryPath();
      if (folder == null) return;
    }
    await _run((app) async {
      final failed = {
        for (final f in export['failed'] as List) (f as Map)['photo_id'],
      };
      var n = 0;
      for (final p in photos.where((p) => !failed.contains(p.id))) {
        final bytes = await app.api
            .download('exports/${export['id']}/photos/${p.id}')
            .then<Uint8List?>((b) => b, onError: (_) => null);
        if (bytes == null) continue;
        final stem = path.basenameWithoutExtension(p.name);
        if (folder == null) {
          await platformChannel.invokeMethod<void>('saveImage', {
            'name': '$stem.jpg',
            'bytes': bytes,
          });
        } else {
          // Never overwrite a file that is already there.
          var file = File('$folder/$stem.jpg');
          for (var i = 2; file.existsSync(); i++) {
            file = File('$folder/$stem-$i.jpg');
          }
          await file.writeAsBytes(bytes);
        }
        n++;
      }
      return tr('{n} JPEG files saved.', {'n': n});
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = App.of(context);
    final library = app.library;
    final shoot = library == null
        ? null
        : app.store.shoots(library.id, only: widget.shootId).firstOrNull;
    final text = Theme.of(context).textTheme;
    if (library == null || shoot == null) {
      return Scaffold(
        appBar: AppBar(leading: const Leave()),
        body: Center(child: Text(tr('No photo here.'))),
      );
    }
    final photos = app.store.photos(shoot.id);
    List<Photo> by(Verdict v) =>
        photos.where((p) => p.decision.verdict == v).toList();
    bool there(Photo p) => p.state == 'received';
    final kept = by(Verdict.keep), rejected = by(Verdict.reject);
    final keptThere = kept.where(there).toList();
    final judged = photos
        .where((p) => p.decision != const Decision() && there(p))
        .toList();
    final card = app.store.cardStatus(shoot.id);
    final editing = app.engine.features['editing'] as Map<String, dynamic>?;
    final ids = {for (final p in photos) p.id};
    final exports =
        ((app.engine.activity[library.id]?['exports'] as List?) ?? const [])
            .cast<Map<String, dynamic>>();

    return Scaffold(
      appBar: AppBar(leading: const Leave(), title: Penned(shoot.name)),
      body: Column720(
        child: SingleChildScrollView(
          controller: _scroll,
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (kept.isNotEmpty) _Fan(kept.take(5).toList()),
              _Arrival(done: shoot.undecided == 0, play: widget.arrived),
              Text(
                shoot.undecided == 0
                    ? tr('All sorted')
                    : tr('{n} photos still to sort', {'n': shoot.undecided}),
                textAlign: TextAlign.center,
                style: text.displaySmall?.copyWith(
                  fontSize: text.displaySmall!.fontSize! * 0.9,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 24,
                alignment: WrapAlignment.center,
                children: [
                  for (final (n, label, color) in [
                    (
                      shoot.kept,
                      tr('Kept photos', {'n': shoot.kept}),
                      Hue.moss,
                    ),
                    (
                      shoot.rejected,
                      tr('Rejected photos', {'n': shoot.rejected}),
                      Hue.oxblood,
                    ),
                  ])
                    TweenAnimationBuilder(
                      tween: IntTween(begin: still(context) ? n : 0, end: n),
                      duration: const Duration(milliseconds: 900),
                      curve: Ease.out,
                      builder: (_, shown, _) => Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: '$shown ',
                              style: TextStyle(
                                fontFamily: titleFont,
                                fontSize: 40,
                                color: color,
                              ),
                            ),
                            TextSpan(text: label, style: text.titleMedium),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
              const TransferStatus(),
              if (app.isDemo) ...[
                const SizedBox(height: 16),
                Text(
                  tr('The demo copies nothing: do not format your card.'),
                  style: text.titleMedium,
                ),
              ] else if (card.safe + card.onlyOnCard > 0) ...[
                const SizedBox(height: 16),
                _CardStatus(card.safe, card.onlyOnCard),
              ],
              const SizedBox(height: 20),
              if (library.canSort) ...[
                _Action(
                  icon: Signs.link,
                  title: tr('Share a gallery'),
                  text: tr(
                    'The kept photos on a web page, opened by a secret link.',
                  ),
                  blocked: app.isDemo
                      ? tr('Available with a server.')
                      : kept.isEmpty
                      ? tr('Keep a photo first.')
                      : null,
                  onTap: _busy ? null : () => _share(shoot, kept),
                ),
                _Action(
                  icon: Signs.photos,
                  title: tr('Export {n} photos as JPEG', {
                    'n': app.isDemo ? kept.length : keptThere.length,
                  }),
                  text: tr('The kept photos, with your edits.'),
                  blocked: app.isDemo
                      ? tr('Available with a server.')
                      : editing?['enabled'] != true
                      ? tr('This feature is turned off on the server.')
                      : keptThere.isEmpty
                      ? tr('No kept photo has reached the server yet.')
                      : null,
                  onTap: _busy ? null : () => _export('jpeg', keptThere),
                ),
              ],
              if (library.isOwner)
                _Action(
                  icon: Signs.bin,
                  title: tr('Move rejected photos to the trash'),
                  text: tr('{n} photos, restorable for {days} days.', {
                    'n': rejected.length,
                    'days': library.trashDays,
                  }),
                  blocked: !library.canDelete
                      ? tr('Not allowed in this library.')
                      : rejected.isEmpty
                      ? tr('No rejected photos.')
                      : null,
                  onTap: _busy ? null : () => _cleanUp(library, rejected),
                ),
              if (library.canSort)
                More(
                  title: tr('Use in other software'),
                  child: Column(
                    children: [
                      _Action(
                        icon: Signs.tag,
                        title: tr('Create XMP files'),
                        text: tr(
                          'Your stars, colors and rejections, readable by Lightroom and darktable.',
                        ),
                        blocked: app.isDemo
                            ? tr('Available with a server.')
                            : !library.canWriteXmp
                            ? tr('Not allowed in this library.')
                            : judged.isEmpty
                            ? tr('No sorted photo has reached the server yet.')
                            : null,
                        onTap: _busy ? null : () => _export('xmp', judged),
                      ),
                      if (library.hasImmich)
                        _Action(
                          icon: Signs.upload,
                          title: tr('Send to Immich'),
                          text: tr(
                            'The kept photos, with their XMP files if you created them.',
                          ),
                          blocked: keptThere.isEmpty
                              ? tr('No kept photo has reached the server yet.')
                              : null,
                          onTap: _busy
                              ? null
                              : () => _export('immich', keptThere),
                        ),
                    ],
                  ),
                ),
              for (final e in exports.take(5))
                _ExportLine(
                  e,
                  onRetry: () => _run((app) async {
                    await app.api.post('exports/${e['id']}/retry', {});
                    return null;
                  }),
                  onSave: e['kind'] == 'jpeg' && ids.isNotEmpty
                      ? () => _save(e, photos)
                      : null,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CardStatus extends StatelessWidget {
  const _CardStatus(this.safe, this.onlyOnCard);

  final int safe, onlyOnCard;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 12,
    children: [
      Sign(
        onlyOnCard == 0 ? Signs.safe : Signs.alert,
        color: onlyOnCard == 0 ? Hue.moss : Hue.oxblood,
        size: 34,
      ),
      Expanded(
        child: Text(
          onlyOnCard == 0
              ? tr(
                  'All {n} photos are safe on the server. You can format the card.',
                  {'n': safe},
                )
              : tr(
                  'Do not format the card yet. Safe on the server: {n}. Only on the card: {m}.',
                  {'n': safe, 'm': onlyOnCard},
                ),
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ),
    ],
  );
}

class _Action extends StatelessWidget {
  const _Action({
    required this.icon,
    required this.title,
    required this.text,
    required this.blocked,
    required this.onTap,
  });

  final Signs icon;
  final String title, text;

  /// Why it cannot be used now. The action stays visible.
  final String? blocked;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Press(
    depth: 0.02,
    onTap: blocked == null ? onTap : null,
    child: CustomPaint(
      painter: const _Ruled(),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 4),
        child: Opacity(
          opacity: blocked == null ? 1 : 0.62,
          child: Row(
            spacing: 16,
            children: [
              Sign(icon, size: 28),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Penned(
                      title,
                      style: TextStyle(
                        fontFamily: titleFont,
                        fontSize: 22,
                        height: 1.15,
                      ),
                    ),
                    Text(blocked ?? text, style: const TextStyle(fontSize: 16)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// A line drawn by hand between two actions.
class _Ruled extends CustomPainter {
  const _Ruled();

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
    Path()
      ..moveTo(0, size.height)
      ..quadraticBezierTo(
        size.width * 0.45,
        size.height - 2.5,
        size.width,
        size.height - 0.5,
      ),
    nib(1.1, color: Hue.line),
  );

  @override
  bool shouldRepaint(_Ruled old) => false;
}

/// The kept photos, spread out like a hand of cards.
class _Fan extends StatelessWidget {
  const _Fan(this.photos);

  final List<Photo> photos;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 176,
    child: Once(
      delay: const Duration(milliseconds: 250),
      duration: const Duration(milliseconds: 900),
      curve: Ease.settle,
      builder: (context, t) => Stack(
        alignment: Alignment.center,
        children: [
          for (final (i, p) in photos.indexed)
            Transform.translate(
              offset: Offset(
                (i - (photos.length - 1) / 2) *
                    (photos.length > 3 ? 50 : 92) *
                    t,
                (i - (photos.length - 1) / 2).abs() * 9 * t,
              ),
              child: Transform.rotate(
                angle: (i - (photos.length - 1) / 2) * 0.09 * t,
                child: Print(
                  seed: p.id.hashCode,
                  border: 5,
                  child: SizedBox(
                    height: 112,
                    width: 112 * ratioOf(p).clamp(0.7, 1.35),
                    child: PreviewImage(p),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// The last steps, up to the cross.
class _Arrival extends StatelessWidget {
  const _Arrival({required this.done, required this.play});

  final bool done, play;

  @override
  Widget build(BuildContext context) => Center(
    child: Once(
      delay: Duration(milliseconds: play ? 500 : 0),
      duration: Duration(milliseconds: play ? 1500 : 500),
      curve: Curves.linear,
      onEnd: () {
        if (play && done) feel(Feel.arrive);
      },
      builder: (_, t) => done
          ? Stack(
              alignment: Alignment.centerRight,
              clipBehavior: Clip.none,
              children: [
                CustomPaint(
                  size: const Size(250, 92),
                  painter: _ArrivalPainter(t, done),
                ),
                if (t >= 0.75)
                  Stamping(t >= 1 ? 1 : (t - 0.75) * 4, size: 92, seed: 21),
              ],
            )
          : CustomPaint(
              size: const Size(230, 58),
              painter: _ArrivalPainter(t, done),
            ),
    ),
  );
}

class _ArrivalPainter extends CustomPainter {
  const _ArrivalPainter(this.t, this.done);

  final double t;
  final bool done;

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height, end = size.width - (done ? 80 : 40);
    final path = Path()
      ..moveTo(4, h * 0.7)
      ..cubicTo(end * 0.35, h * 0.1, end * 0.6, h * 1.05, end - 12, h * 0.5);
    if (!done) dashes(canvas, path, 1, nib(2.2, color: Hue.oxblood));
    walk(canvas, path, done ? (t / 0.75).clamp(0, 1) : 0.45 * t);
    // Where the wax goes when everything is sorted.
    if (done) return;
    cross(
      canvas,
      Rect.fromCenter(
        center: Offset(size.width - 20, h * 0.48),
        width: 34,
        height: 34,
      ),
      1,
      nib(7, color: Hue.oxblood),
    );
  }

  @override
  bool shouldRepaint(_ArrivalPainter old) => old.t != t || old.done != done;
}

class _ExportLine extends StatelessWidget {
  const _ExportLine(this.export, {required this.onRetry, this.onSave});

  final Map<String, dynamic> export;
  final VoidCallback onRetry;
  final VoidCallback? onSave;

  @override
  Widget build(BuildContext context) {
    final done = export['done'] as int, total = export['total'] as int;
    final failed = (export['failed'] as List).length;
    final name = switch (export['kind']) {
      'xmp' => tr('XMP files'),
      'jpeg' => tr('JPEG files'),
      _ => 'Immich',
    };
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${tr('{what}: {done} of {total} done', {'what': name, 'done': done, 'total': total})}'
              '${failed > 0 ? ', ${tr('{n} failed', {'n': failed})}' : ''}',
            ),
          ),
          if (failed > 0)
            TextButton(onPressed: onRetry, child: Text(tr('Retry'))),
          if (onSave != null && done > 0 && done + failed == total)
            TextButton(onPressed: onSave, child: Text(tr('Save here'))),
        ],
      ),
    );
  }
}

class _ShareDialog extends StatefulWidget {
  const _ShareDialog(this.name);

  final String name;

  @override
  State<_ShareDialog> createState() => _ShareDialogState();
}

class _ShareDialogState extends State<_ShareDialog> {
  late final _title = TextEditingController(text: widget.name);
  final _password = TextEditingController();
  int _days = 30;

  @override
  void dispose() {
    _title.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Penned(tr('Share a gallery')),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 14,
        children: [
          TextField(
            controller: _title,
            maxLength: 200,
            decoration: InputDecoration(
              labelText: tr('Title'),
              counterText: '',
            ),
          ),
          Row(
            children: [
              Expanded(child: Text(tr('Link valid for'))),
              Choice(
                label: tr('Link valid for'),
                value: _days,
                options: [
                  for (final d in [7, 30, 90, 365])
                    (d, tr('{n} days', {'n': d})),
                ],
                onChanged: (v) => setState(() => _days = v),
              ),
            ],
          ),
          TextField(
            controller: _password,
            decoration: InputDecoration(
              labelText: tr('Password (optional)'),
              helperText: tr('At least 4 characters'),
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(tr('Cancel')),
      ),
      ListenableBuilder(
        listenable: Listenable.merge([_title, _password]),
        builder: (context, _) {
          final n = _password.text.length;
          final valid = _title.text.trim().isNotEmpty && (n == 0 || n >= 4);
          return FilledButton(
            onPressed: valid
                ? () => Navigator.pop(context, (
                    _title.text.trim(),
                    _days,
                    _password.text,
                  ))
                : null,
            child: Text(tr('Create the link')),
          );
        },
      ),
    ],
  );
}
