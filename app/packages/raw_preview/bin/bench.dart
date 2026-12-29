// Measures preview extraction on a folder of RAW files.
//
//   dart run raw_preview:bench <folder> [--out <folder>] [--jobs <n>]
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:raw_preview/raw_preview.dart';

const _extensions = {
  'cr2', 'cr3', 'crw', 'nef', 'nrw', 'arw', 'dng', 'raf', 'orf', 'rw2', 'pef',
  'srw', //
};

typedef Result = ({String name, int millis, String? error, String description});

Result _extract(String path, String? out) {
  final name = path.split(Platform.pathSeparator).last;
  final watch = Stopwatch()..start();
  try {
    final p = readPreview(path);
    final millis = watch.elapsedMilliseconds;
    if (out != null) {
      final header = p.format == PreviewFormat.rgb8
          ? 'P6\n${p.width} ${p.height}\n255\n'.codeUnits
          : const <int>[];
      final ext = p.format == PreviewFormat.jpeg ? 'jpg' : 'ppm';
      File('$out/$name.$ext').writeAsBytesSync([...header, ...p.bytes]);
    }
    return (
      name: name,
      millis: millis,
      error: null,
      description:
          '${p.cameraModel}, ${p.format.name} ${p.width}x${p.height}, '
          '${p.bytes.length ~/ 1024} KB, rotate ${p.rotationDegrees}',
    );
  } on RawPreviewException catch (e) {
    return (
      name: name,
      millis: watch.elapsedMilliseconds,
      error: e.message,
      description: '',
    );
  }
}

Future<void> main(List<String> args) async {
  String? option(String flag) {
    final i = args.indexOf(flag);
    return i >= 0 && i + 1 < args.length ? args[i + 1] : null;
  }

  if (args.isEmpty || args.first.startsWith('--')) {
    stderr.writeln('Usage: bench <folder> [--out <folder>] [--jobs <n>]');
    exitCode = 64;
    return;
  }
  final out = option('--out');
  if (out != null) Directory(out).createSync(recursive: true);
  final jobs = max(1, int.tryParse(option('--jobs') ?? '') ?? 1);

  final files =
      Directory(args.first)
          .listSync(recursive: true)
          .whereType<File>()
          .map((f) => f.path)
          .where((p) => _extensions.contains(p.split('.').last.toLowerCase()))
          .toList()
        ..sort();
  if (files.isEmpty) {
    stderr.writeln('No RAW file found in ${args.first}');
    exitCode = 66;
    return;
  }

  final results = <Result>[];
  var next = 0;
  final total = Stopwatch()..start();
  await Future.wait(
    List.generate(jobs, (_) async {
      while (next < files.length) {
        final path = files[next++];
        results.add(await Isolate.run(() => _extract(path, out)));
      }
    }),
  );
  total.stop();

  results.sort((a, b) => a.name.compareTo(b.name));
  for (final r in results) {
    stdout.writeln(
      '${r.millis.toString().padLeft(6)} ms  ${r.name}  '
      '${r.error == null ? r.description : 'FAILED: ${r.error}'}',
    );
  }
  final times = [for (final r in results) r.millis]..sort();
  int percentile(double q) => times[((times.length - 1) * q).round()];
  final failures = results.where((r) => r.error != null).length;
  stdout.writeln(
    '\nLibRaw $librawVersion, ${files.length} files, $jobs job(s), '
    '$failures failure(s)\nmedian ${percentile(.5)} ms, '
    '95th percentile ${percentile(.95)} ms, '
    '${(files.length * 1000 / max(1, total.elapsedMilliseconds)).toStringAsFixed(1)} files/s',
  );
  if (failures > 0) exitCode = 1;
}
