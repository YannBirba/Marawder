import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:raw_preview/raw_preview.dart';

import 'card.dart';
import 'extract.dart';
import 'measure.dart';
import 'viewer.dart';

void main() => runApp(
  MaterialApp(
    title: 'Marawder étape 0',
    theme: ThemeData.dark(),
    home: const Home(),
  ),
);

const _rawExtensions = {
  'cr2', 'cr3', 'crw', 'nef', 'nrw', 'arw', 'dng', 'raf', 'orf', 'rw2', 'pef',
  'srw', //
};

String _extension(CardFile f) => f.name.split('.').last.toLowerCase();

class Home extends StatefulWidget {
  const Home({super.key});

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  List<CardFile> _raws = [];
  List<CardFile> _heics = [];
  List<Extracted> _done = [];
  String _status = 'Branche ta carte, puis choisis le dossier DCIM.';
  String _report = '';
  String _swipe = '';
  int _jobs = 2;
  bool _busy = false;

  Future<void> _guard(Future<void> Function() work) async {
    setState(() => _busy = true);
    try {
      await work();
    } catch (e) {
      _status = 'Erreur : $e';
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _choose() => _guard(() async {
    final folder = await pickFolder();
    if (folder == null) return;
    setState(() => _status = 'Lecture du dossier…');
    final watch = Stopwatch()..start();
    final files = await listFiles(folder);
    _raws = [...files.where((f) => _rawExtensions.contains(_extension(f)))];
    _heics = [
      ...files.where((f) => const {'heic', 'heif'}.contains(_extension(f))),
    ];
    _done = [];
    _report = _swipe = '';
    _status =
        '${_raws.length} RAW, ${_heics.length} HEIC sur '
        '${files.length} fichiers, listés en ${watch.elapsedMilliseconds} ms';
  });

  Future<void> _run() => _guard(() async {
    final folder = Directory('${await cacheDir()}/previews');
    if (folder.existsSync()) folder.deleteSync(recursive: true);
    folder.createSync();
    final results = List<Extracted?>.filled(_raws.length, null);
    var next = 0, finished = 0;
    final total = Stopwatch()..start();
    await Future.wait(
      List.generate(_jobs, (_) async {
        while (next < _raws.length) {
          final i = next++;
          final file = _raws[i];
          try {
            results[i] = await extract(
              await openFd(file.uri),
              file.name,
              folder.path,
              i,
            );
          } catch (e) {
            results[i] = (
              name: file.name,
              extractMillis: 0,
              writeMillis: 0,
              error: '$e',
              path: null,
              rotation: 0,
              description: '',
            );
          }
          if (mounted) {
            setState(() => _status = '${++finished} / ${_raws.length}');
          }
        }
      }),
    );
    total.stop();
    _done = results.cast<Extracted>();
    _report = await _summary(total.elapsed);
    _status = 'Extraction terminée.';
  });

  Future<String> _summary(Duration total) async {
    final ok = _done.where((r) => r.error == null).toList();
    final failed = _done.where((r) => r.error != null).toList();
    final extract = [for (final r in ok) r.extractMillis];
    final write = [for (final r in ok) r.writeMillis];
    final bytes = _raws.fold<int>(0, (sum, f) => sum + f.size);
    final kinds = <String, int>{};
    final size = RegExp(r' \d+ KB$');
    for (final r in ok) {
      final kind = r.description.replaceFirst(size, '');
      kinds[kind] = (kinds[kind] ?? 0) + 1;
    }
    final seconds = total.inMilliseconds / 1000;
    return [
      'Appareil : ${await deviceName()}',
      'LibRaw $librawVersion, $_jobs en parallèle',
      '${_done.length} RAW (${bytes ~/ (1 << 20)} Mo) en '
          '${seconds.toStringAsFixed(1)} s, soit '
          '${(_done.length / (seconds == 0 ? 1 : seconds)).toStringAsFixed(1)} par seconde',
      'Extraction : médiane ${percentile(extract, .5)} ms, '
          '95 % sous ${percentile(extract, .95)} ms',
      'Écriture : médiane ${percentile(write, .5)} ms',
      for (final e in kinds.entries) '  ${e.value} × ${e.key}',
      'Échecs : ${failed.length}',
      for (final r in failed.take(5)) '  ${r.name} : ${r.error}',
      ...await _checkHeic(),
    ].join('\n');
  }

  /// Can this phone display HEIC files? One of the step 0 questions.
  Future<List<String>> _checkHeic() async {
    final lines = <String>[];
    for (final file in _heics.take(3)) {
      final watch = Stopwatch()..start();
      try {
        final codec = await ui.instantiateImageCodec(
          await readBytes(file.uri),
          targetWidth: 2048,
        );
        final frame = await codec.getNextFrame();
        lines.add(
          'HEIC ${file.name} : lu, ${frame.image.width}x'
          '${frame.image.height}, ${watch.elapsedMilliseconds} ms',
        );
        frame.image.dispose();
        codec.dispose();
      } catch (e) {
        lines.add('HEIC ${file.name} : illisible ($e)');
      }
    }
    return lines;
  }

  Future<void> _view() async {
    final photos = _done.where((r) => r.path != null).toList();
    final swipe = await Navigator.of(context)
        .push<String>(MaterialPageRoute(builder: (_) => Viewer(photos)));
    if (swipe != null) setState(() => _swipe = swipe);
  }

  @override
  Widget build(BuildContext context) {
    final report = [_report, _swipe].where((s) => s.isNotEmpty).join('\n');
    return Scaffold(
      appBar: AppBar(title: const Text('Marawder étape 0')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          FilledButton(
            onPressed: _busy ? null : _choose,
            child: const Text('1. Choisir le dossier'),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              const Expanded(child: Text('Fichiers en parallèle')),
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 1, label: Text('1')),
                  ButtonSegment(value: 2, label: Text('2')),
                  ButtonSegment(value: 4, label: Text('4')),
                ],
                selected: {_jobs},
                onSelectionChanged: _busy
                    ? null
                    : (s) => setState(() => _jobs = s.first),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _busy || _raws.isEmpty ? null : _run,
            child: const Text('2. Extraire les aperçus'),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _busy || _done.every((r) => r.path == null)
                ? null
                : _view,
            child: const Text('3. Faire défiler'),
          ),
          const SizedBox(height: 16),
          Text(_status),
          if (report.isNotEmpty) ...[
            const Divider(),
            SelectableText(report),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () =>
                  unawaited(Clipboard.setData(ClipboardData(text: report))),
              icon: const Icon(Icons.copy),
              label: const Text('Copier le rapport'),
            ),
          ],
        ],
      ),
    );
  }
}
