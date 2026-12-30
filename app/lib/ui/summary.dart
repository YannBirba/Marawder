import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart' as selector;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as path;

import '../core/i18n.dart';
import '../core/models.dart';
import '../core/source.dart';
import 'app.dart';
import 'home.dart';
import 'theme.dart';
import 'widgets.dart';

/// Where a shoot ends: the counts, then what to do next. Nothing starts alone.
class SummaryScreen extends StatefulWidget {
  const SummaryScreen(this.shootId, {super.key});

  final String shootId;

  @override
  State<SummaryScreen> createState() => _SummaryScreenState();
}

class _SummaryScreenState extends State<SummaryScreen> {
  bool _busy = false;
  Timer? _follow;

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

  Future<void> _export(String kind, List<Photo> photos) => _run((app) async {
    await app.api.post('libraries/${app.library!.id}/exports', {
      'kind': kind,
      'photo_ids': [for (final p in photos) p.id],
    });
    return tr('Started. The result shows below.');
  });

  Future<void> _cleanUp(Library library, List<Photo> rejected) async {
    if (!await confirm(
      context,
      tr('Move {n} photos to the trash?', {'n': rejected.length}),
      App.read(context).isDemo
          ? tr('In the demo, no file is ever deleted.')
          : tr(
              'They can be restored for {days} days, then they are deleted for good.',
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
    final request = await showDialog<(String, int, String)>(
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
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('The gallery is ready')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Text(tr('This link is shown only once.')),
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
        appBar: AppBar(),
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
      appBar: AppBar(title: Text(shoot.name)),
      body: MapBackground(
        seed: 8,
        child: Column720(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              Text(
                shoot.undecided == 0
                    ? tr('Every photo is sorted')
                    : tr('{n} photos still to sort', {'n': shoot.undecided}),
                style: text.displaySmall,
              ),
              const SizedBox(height: 16),
              ProgressLine(shoot, height: 14),
              const SizedBox(height: 10),
              Wrap(
                spacing: 24,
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
                    (shoot.undecided, tr('Undecided'), Hue.soft),
                  ])
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '$n ',
                            style: TextStyle(
                              fontFamily: headline,
                              fontSize: 34,
                              color: color,
                            ),
                          ),
                          TextSpan(text: label, style: text.titleMedium),
                        ],
                      ),
                    ),
                ],
              ),
              const TransferStatus(),
              if (app.isDemo) ...[
                const SizedBox(height: 16),
                Text(
                  tr(
                    'Demo: no photo is copied anywhere. Do not format your card.',
                  ),
                  style: text.titleMedium,
                ),
              ] else if (card.safe + card.onlyOnCard > 0) ...[
                const SizedBox(height: 16),
                _CardStatus(card.safe, card.onlyOnCard),
              ],
              const SizedBox(height: 20),
              if (library.canSort) ...[
                _Action(
                  icon: Icons.label_outline,
                  title: tr('Write XMP files'),
                  text: tr(
                    'Stars, colors and rejections, for Lightroom, darktable and others.',
                  ),
                  blocked: app.isDemo
                      ? tr('Needs a server.')
                      : !library.canWriteXmp
                      ? tr('Not allowed in this library.')
                      : judged.isEmpty
                      ? tr('No sorted photo has reached the server yet.')
                      : null,
                  onTap: _busy ? null : () => _export('xmp', judged),
                ),
                _Action(
                  icon: Icons.photo_library_outlined,
                  title: tr('Export {n} JPEG files', {
                    'n': app.isDemo ? kept.length : keptThere.length,
                  }),
                  text: tr('Kept photos, with your edits.'),
                  blocked: app.isDemo
                      ? tr('Needs a server.')
                      : editing?['enabled'] != true
                      ? tr('This feature is turned off on the server.')
                      : keptThere.isEmpty
                      ? tr('No kept photo has reached the server yet.')
                      : null,
                  onTap: _busy ? null : () => _export('jpeg', keptThere),
                ),
                _Action(
                  icon: Icons.link,
                  title: tr('Share a gallery'),
                  text: tr(
                    'A web page with the kept photos, behind a secret link.',
                  ),
                  blocked: app.isDemo
                      ? tr('Needs a server.')
                      : kept.isEmpty
                      ? tr('Keep a photo first.')
                      : null,
                  onTap: _busy ? null : () => _share(shoot, kept),
                ),
                if (library.hasImmich)
                  _Action(
                    icon: Icons.cloud_upload_outlined,
                    title: tr('Send to Immich'),
                    text: tr('Kept photos, with their XMP file if it exists.'),
                    blocked: keptThere.isEmpty
                        ? tr('No kept photo has reached the server yet.')
                        : null,
                    onTap: _busy ? null : () => _export('immich', keptThere),
                  ),
              ],
              if (library.isOwner)
                _Action(
                  icon: Icons.delete_outline,
                  title: tr('Clean up the rejected photos'),
                  text: tr('{n} photos to the trash.', {'n': rejected.length}),
                  blocked: !library.canDelete
                      ? tr('Not allowed in this library.')
                      : rejected.isEmpty
                      ? tr('Nothing to clean up.')
                      : null,
                  onTap: _busy ? null : () => _cleanUp(library, rejected),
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
      Icon(
        onlyOnCard == 0
            ? Icons.verified_outlined
            : Icons.sd_card_alert_outlined,
        color: onlyOnCard == 0 ? Hue.moss : Hue.oxblood,
        size: 30,
      ),
      Expanded(
        child: Text(
          onlyOnCard == 0
              ? tr(
                  'All {n} photos are on the server and checked. You can format the card.',
                  {'n': safe},
                )
              : tr(
                  '{n} photos are safe, {m} exist only on the card. Do not format it.',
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

  final IconData icon;
  final String title, text;

  /// Why it cannot be used now. The action stays visible.
  final String? blocked;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Material(
      color: Hue.sheet,
      child: ListTile(
        minVerticalPadding: 12,
        enabled: blocked == null,
        leading: Icon(icon),
        title: Text(title, style: const TextStyle(fontSize: 19)),
        subtitle: Text(
          blocked ?? text,
          style: const TextStyle(fontSize: 15, color: Hue.soft),
        ),
        onTap: onTap,
      ),
    ),
  );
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
    title: Text(tr('Share a gallery')),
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
          DropdownButtonFormField<int>(
            initialValue: _days,
            decoration: InputDecoration(labelText: tr('Closes after')),
            items: [
              for (final d in [7, 30, 90, 365])
                DropdownMenuItem(
                  value: d,
                  child: Text(tr('{n} days', {'n': d})),
                ),
            ],
            onChanged: (v) => _days = v!,
          ),
          TextField(
            controller: _password,
            decoration: InputDecoration(
              labelText: tr('Password (optional)'),
              helperText: tr('4 characters or more'),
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
