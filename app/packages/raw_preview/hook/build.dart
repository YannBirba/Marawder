// Downloads LibRaw and compiles it, with our C layer, into one native library.
import 'dart:io';

import 'package:code_assets/code_assets.dart';
import 'package:crypto/crypto.dart';
import 'package:hooks/hooks.dart';
import 'package:native_toolchain_c/native_toolchain_c.dart';

const _version = '0.22.3';
const _sha256 =
    '789f3c33466210a1a0907f747a97c715d21bbf4af712f257fcbbd90111b227e4';
const _url = 'https://www.libraw.org/data/LibRaw-$_version.tar.gz';

void main(List<String> args) async {
  await build(args, (input, output) async {
    if (!input.config.buildCodeAssets) return;
    final os = input.config.code.targetOS;
    final libraw = await _fetchLibRaw(input.outputDirectoryShared);

    await CBuilder.library(
      name: 'mw_raw',
      assetName: 'src/bindings.dart',
      language: Language.cpp,
      std: 'c++17',
      sources: ['src/mw_raw.cpp', ..._librawSources(libraw)],
      includes: ['src', libraw.path],
      defines: {if (os == OS.windows) 'LIBRAW_NODLL': null},
      libraries: [if (os == OS.windows) 'ws2_32'],
      // Android does not ship the C++ runtime with the system.
      cppLinkStdLib: os == OS.android ? 'c++_static' : null,
    ).run(input: input, output: output);

    await CBuilder.library(
      name: 'mw_jpeg',
      assetName: 'src/jpeg.dart',
      sources: ['src/mw_jpeg.c'],
      libraries: [if (os == OS.linux || os == OS.android) 'm'],
    ).run(input: input, output: output);
  });
}

/// Returns the extracted LibRaw sources, downloading them on the first build.
Future<Directory> _fetchLibRaw(Uri shared) async {
  final target = Directory.fromUri(shared.resolve('LibRaw-$_version/'));
  if (target.existsSync()) return target;

  // Several target architectures may build at once: work aside, then rename.
  final work = Directory.fromUri(shared).createTempSync('fetch-');
  try {
    final archive = File.fromUri(work.uri.resolve('libraw.tar.gz'));
    final local = Platform.environment['LIBRAW_ARCHIVE'];
    if (local != null) {
      File(local).copySync(archive.path);
    } else {
      final client = HttpClient();
      try {
        final response = await (await client.getUrl(Uri.parse(_url))).close();
        if (response.statusCode != 200) {
          throw HttpException(
            'HTTP ${response.statusCode}',
            uri: Uri.parse(_url),
          );
        }
        await response.pipe(archive.openWrite());
      } finally {
        client.close();
      }
    }
    final digest = sha256.convert(archive.readAsBytesSync()).toString();
    if (digest != _sha256) {
      throw StateError(
        'LibRaw archive has SHA-256 $digest, expected $_sha256.',
      );
    }
    // Windows 10 and later also ship a `tar` command.
    final tar = await Process.run('tar', [
      '-xzf',
      'libraw.tar.gz',
    ], workingDirectory: work.path);
    if (tar.exitCode != 0) throw StateError('tar failed: ${tar.stderr}');
    try {
      Directory.fromUri(
        work.uri.resolve('LibRaw-$_version/'),
      ).renameSync(target.path);
    } on FileSystemException {
      if (!target.existsSync()) rethrow; // Else another build won the race.
    }
    return target;
  } finally {
    if (work.existsSync()) work.deleteSync(recursive: true);
  }
}

/// The source list is read from LibRaw's own makefile, so it follows upgrades.
List<String> _librawSources(Directory libraw) {
  final makefile = File.fromUri(
    libraw.uri.resolve('Makefile.am'),
  ).readAsStringSync().replaceAll(RegExp(r'\\\r?\n'), ' ');
  final line = makefile
      .split('\n')
      .firstWhere((l) => l.startsWith('lib_libraw_a_SOURCES'));
  return [
    for (final word in line.split(RegExp(r'\s+')))
      if (word.endsWith('.cpp')) libraw.uri.resolve(word).toFilePath(),
  ];
}
