import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../core/i18n.dart';
import '../core/shoots.dart';
import '../core/source.dart';
import 'app.dart';
import 'ink.dart';
import 'pieces.dart';
import 'shoot.dart';
import 'theme.dart';
import 'widgets.dart';
import 'wax.dart';

Future<void> startImport(BuildContext context) async {
  final app = App.read(context);
  final navigator = Navigator.of(context);
  final messenger = ScaffoldMessenger.of(context);
  try {
    final from = Platform.isAndroid
        ? await showModalBottomSheet<_From>(
            context: context,
            builder: (_) => const _FromSheet(),
          )
        : _From.folder;
    if (from == null) return;
    final folder = from == _From.folder ? await pickFolder() : null;
    if (from == _From.folder && folder == null) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(tr('Looking for photos…')),
        duration: const Duration(minutes: 5),
      ),
    );
    final files = folder != null
        ? await listFolder(folder)
        : await listPhonePhotos(
            from == _From.phoneLately
                ? DateTime.now().subtract(const Duration(days: 30))
                : null,
          );
    if (files == null) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              tr('Allow access to your photos in the Android settings.'),
            ),
          ),
        );
      return;
    }
    final fresh = <SourceFile>[];
    for (final f in files) {
      final key = sourceKey(f);
      app.store.isKnown(key) ? app.store.relink(key, f.uri) : fresh.add(f);
    }
    app.engine.wake();
    messenger.clearSnackBars();
    if (fresh.isEmpty) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            files.isEmpty
                ? tr('No photo found here.')
                : tr('All these photos are already imported.'),
          ),
        ),
      );
      return;
    }
    await navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => ImportScreen(
          proposeShoots(pairFiles(fresh), Duration(hours: app.pauseHours)),
          known: files.length - fresh.length,
        ),
      ),
    );
  } catch (_) {
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(content: Text(tr('This folder cannot be opened.'))),
      );
  }
}

enum _From { folder, phoneLately, phoneAll }

class _FromSheet extends StatelessWidget {
  const _FromSheet();

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (from, icon, title) in [
          (_From.folder, Icons.sd_card_outlined, tr('Memory card or folder')),
          (_From.phoneLately, Icons.smartphone, tr('This phone, last 30 days')),
          (
            _From.phoneAll,
            Icons.photo_library_outlined,
            tr('This phone, every photo'),
          ),
        ])
          ListTile(
            leading: Icon(icon),
            title: Text(title),
            minTileHeight: 56,
            onTap: () => Navigator.pop(context, from),
          ),
      ],
    ),
  );
}

class ImportScreen extends StatefulWidget {
  const ImportScreen(this.shoots, {super.key, this.known = 0});

  final List<ProposedShoot> shoots;
  final int known;

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  late final _shoots = widget.shoots;
  final _names = <ProposedShoot, TextEditingController>{};
  bool _keptOnly = false, _copyFirst = false;

  TextEditingController _name(ProposedShoot s) => _names[s] ??=
      TextEditingController(text: s.name.isEmpty ? _defaultName(s) : s.name);

  /// Two shoots of the same day are told apart by their time.
  String _defaultName(ProposedShoot s) {
    final day = shortDay(s.start);
    return _shoots.where((o) => shortDay(o.start) == day).length > 1
        ? '$day, ${hour(s.start)}'
        : tr('Shoot of {day}', {'day': day});
  }

  void _merge(int i) => setState(() {
    _shoots[i - 1].photos.addAll(_shoots[i].photos);
    _names.remove(_shoots.removeAt(i))?.dispose();
  });

  Future<void> _split(int i) async {
    final shoot = _shoots[i];
    final at = await showDialog<int>(
      context: context,
      builder: (_) => _SplitDialog(shoot),
    );
    if (at == null) return;
    setState(() {
      final rest = shoot.photos.sublist(at);
      shoot.photos = shoot.photos.sublist(0, at);
      _shoots.insert(i + 1, ProposedShoot(rest));
    });
  }

  void _import() {
    final app = App.read(context);
    final chosen = _shoots.where((s) => s.selected).toList();
    String? first;
    for (final s in chosen) {
      final name = _name(s).text.trim();
      final id = app.store.addShoot(
        app.library!.id,
        name.isEmpty ? _defaultName(s) : name,
        s.start,
        _keptOnly,
        [for (final p in s.photos) p.toNew()],
        copyFirst: _copyFirst,
      );
      first ??= id;
    }
    app.engine.wake();
    Navigator.pushReplacement(
      context,
      MaterialPageRoute<void>(builder: (_) => ShootScreen(first!)),
    );
  }

  @override
  void dispose() {
    for (final c in _names.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final chosen = _shoots.where((s) => s.selected).toList();
    final photos = chosen.fold(0, (n, s) => n + s.photos.length);
    final size = chosen.fold(0, (n, s) => n + s.bytes);
    return Scaffold(
      appBar: AppBar(),
      body: Column720(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          children: [
            Text(
              tr('{n} shoots found', {'n': _shoots.length}),
              style: text.displaySmall,
            ),
            if (widget.known > 0)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  tr('{n} files already imported, skipped.', {
                    'n': widget.known,
                  }),
                  style: text.bodyMedium?.copyWith(color: Hue.soft),
                ),
              ),
            const SizedBox(height: 16),
            for (final (i, s) in _shoots.indexed) _shoot(i, s, text),
            const SizedBox(height: 12),
            if (!App.of(context).isDemo)
              More(
                title: tr('Upload options'),
                child: Column(
                  children: [
                    RadioGroup<bool>(
                      groupValue: _keptOnly,
                      onChanged: (v) => setState(() => _keptOnly = v!),
                      child: Column(
                        children: [
                          RadioListTile(
                            value: false,
                            title: Text(tr('Send everything')),
                            subtitle: Text(
                              tr('The safest: rejected photos are kept too.'),
                            ),
                          ),
                          RadioListTile(
                            value: true,
                            title: Text(tr('Send kept photos only')),
                            subtitle: Text(
                              tr('The others stay on the card only.'),
                            ),
                          ),
                        ],
                      ),
                    ),
                    SwitchListTile(
                      value: _copyFirst,
                      onChanged: (v) => setState(() => _copyFirst = v),
                      title: Text(tr('Copy to this device first')),
                      subtitle: Text(
                        tr(
                          'You can unplug the card sooner. Needs {size} of free space.',
                          {'size': bytes(size)},
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column720(
            width: 420,
            asBar: true,
            child: SealButton(
              onTap: photos == 0 ? null : _import,
              emblem: Emblem.prints,
              label: tr('Import {n} photos', {'n': photos}),
            ),
          ),
        ),
      ),
    );
  }

  Widget _shoot(int i, ProposedShoot s, TextTheme text) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Press(
          depth: 0.2,
          selected: s.selected,
          label: _name(s).text,
          onTap: () => setState(() => s.selected = !s.selected),
          child: SizedBox.square(
            dimension: 58,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Hue.soft, width: 1.4),
                  ),
                ),
                AnimatedScale(
                  scale: s.selected ? 1 : 0,
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOutBack,
                  child: Seal(size: 50, seed: i * 5.0),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 200),
            opacity: s.selected ? 1 : 0.45,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _name(s),
                  enabled: s.selected,
                  style: text.headlineSmall,
                  maxLength: 200,
                  minLines: 1,
                  maxLines: 2,
                  textInputAction: TextInputAction.done,
                  decoration: InputDecoration(
                    counterText: '',
                    isDense: true,
                    filled: false,
                    border: const UnderlineInputBorder(),
                    hintText: tr('Name of the shoot'),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${tr('{n} photos', {'n': s.photos.length})}, ${bytes(s.bytes)}\n'
                  '${shortDay(s.start)}, ${hour(s.start)} – ${hour(s.end)}',
                  style: const TextStyle(color: Hue.soft),
                ),
              ],
            ),
          ),
        ),
        if (i > 0 || s.photos.length > 1)
          PopupMenuButton<VoidCallback>(
            tooltip: tr('Merge or split'),
            onSelected: (act) => act(),
            itemBuilder: (_) => [
              if (i > 0)
                PopupMenuItem(
                  value: () => _merge(i),
                  child: Text(tr('Merge with the previous one')),
                ),
              if (s.photos.length > 1)
                PopupMenuItem(
                  value: () => unawaited(_split(i)),
                  child: Text(tr('Split')),
                ),
            ],
          ),
      ],
    ),
  );
}

/// Proposes the longest pauses first: that is where people want to cut.
class _SplitDialog extends StatelessWidget {
  const _SplitDialog(this.shoot);

  final ProposedShoot shoot;

  @override
  Widget build(BuildContext context) {
    final p = shoot.photos;
    final cuts = [for (var i = 1; i < p.length; i++) i]
      ..sort(
        (a, b) => p[b].time
            .difference(p[b - 1].time)
            .compareTo(p[a].time.difference(p[a - 1].time)),
      );
    final best = cuts.take(8).toList()..sort();
    return SimpleDialog(
      title: Text(tr('Where does the new shoot start?')),
      children: [
        for (final i in best)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, i),
            child: Text(
              tr(
                'At {time}, after a pause of {minutes} min ({n} photos before)',
                {
                  'time': hour(p[i].time),
                  'minutes': p[i].time.difference(p[i - 1].time).inMinutes,
                  'n': i,
                },
              ),
            ),
          ),
      ],
    );
  }
}
