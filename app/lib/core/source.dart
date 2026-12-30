import 'dart:async';
import 'dart:convert';
import 'dart:ffi' hide Size;
import 'dart:ffi' as ffi show Size;
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:ffi/ffi.dart';
import 'package:file_selector/file_selector.dart' as selector;
import 'package:flutter/services.dart';
import 'package:path/path.dart' as path;
import 'package:raw_preview/raw_preview.dart';

import 'api.dart';
import 'models.dart';

typedef SourceFile = ({
  String uri,
  String folder,
  String name,
  int size,
  DateTime modified,
});

const platformChannel = MethodChannel('marawder/platform');

/// Asks for a card or a folder. Null when the user cancels.
Future<String?> pickFolder() => Platform.isAndroid
    ? platformChannel.invokeMethod<String>('pickFolder')
    : selector.getDirectoryPath();

List<SourceFile> _fromAndroid(List<Map>? files) => [
  for (final f in files!)
    if (roleOf(f['name'] as String) != null)
      (
        uri: f['uri'] as String,
        folder: f['folder'] as String,
        name: f['name'] as String,
        size: f['size'] as int,
        modified: DateTime.fromMillisecondsSinceEpoch(f['modified'] as int),
      ),
];

/// Photos taken with this phone. Null when access to them is refused.
Future<List<SourceFile>?> listPhonePhotos(DateTime? since) async {
  final allowed = await platformChannel.invokeMethod<bool>('allowPhotos');
  if (allowed != true) return null;
  return _fromAndroid(
    await platformChannel.invokeListMethod<Map>(
      'listPhotos',
      since?.millisecondsSinceEpoch ?? 0,
    ),
  );
}

/// Every photo below a folder, subfolders included.
Future<List<SourceFile>> listFolder(String root) async {
  if (root.startsWith('content:')) {
    return _fromAndroid(
      await platformChannel.invokeListMethod<Map>('list', root),
    );
  }
  return Isolate.run(() async {
    final files = <SourceFile>[];
    final entries = Directory(root)
        .list(recursive: true, followLinks: false)
        .handleError((_) {}, test: (e) => e is FileSystemException);
    await for (final e in entries) {
      final name = path.basename(e.path);
      if (e is! File || name.startsWith('.') || roleOf(name) == null) continue;
      final stat = e.statSync();
      files.add((
        uri: e.path,
        folder: path.dirname(e.path),
        name: name,
        size: stat.size,
        modified: stat.modified,
      ));
    }
    return files;
  });
}

class SourceMissing implements Exception {
  const SourceMissing();
}

/// An open original that any isolate can read. Close it when done.
class Readable {
  Readable._(this.path, this.fd);

  final String? path;
  final int? fd;

  static Future<Readable> open(String uri) async {
    if (!uri.startsWith('content:')) {
      if (!File(uri).existsSync()) throw const SourceMissing();
      return Readable._(uri, null);
    }
    try {
      return Readable._(
        null,
        await platformChannel.invokeMethod<int>('openFd', uri),
      );
    } on PlatformException {
      throw const SourceMissing();
    }
  }

  void close() {
    if (fd != null) _close(fd!);
  }

  RawPreview rawPreview() =>
      fd != null ? readPreviewFromFd(fd!) : readPreview(path!);

  Stream<Uint8List> chunks() async* {
    if (path != null) {
      yield* File(path!)
          .openRead()
          .map((c) => c is Uint8List ? c : Uint8List.fromList(c));
      return;
    }
    const size = 1 << 20;
    final buffer = malloc<Uint8>(size);
    try {
      // The position is given on each call, so a retry starts from zero.
      for (var at = 0; ;) {
        final n = _pread(fd!, buffer, size, at);
        if (n < 0) throw const SourceMissing();
        if (n == 0) return;
        yield Uint8List.fromList(buffer.asTypedList(n));
        at += n;
      }
    } finally {
      malloc.free(buffer);
    }
  }

  Future<Uint8List> readAll() async {
    final all = BytesBuilder(copy: false);
    await chunks().forEach(all.add);
    return all.takeBytes();
  }
}

final _libc = DynamicLibrary.process();
final _close = _libc.lookupFunction<Int32 Function(Int32), int Function(int)>(
  'close',
);
final _pread = _libc
    .lookupFunction<
      IntPtr Function(Int32, Pointer<Uint8>, ffi.Size, Int64),
      int Function(int, Pointer<Uint8>, int, int)
    >('pread64');

/// Runs [work] on an open original in another isolate.
Future<T> withOriginal<T>(
  String uri,
  FutureOr<T> Function(Readable) work,
) async {
  final readable = await Readable.open(uri);
  try {
    return await _isolated(readable, work);
  } on FileSystemException {
    throw const SourceMissing();
  } finally {
    readable.close();
  }
}

// Apart, so that the isolate receives these two values and nothing else.
Future<T> _isolated<T>(Readable r, FutureOr<T> Function(Readable) work) =>
    Isolate.run(() => work(r));

Future<String> hashOriginal(String uri) =>
    withOriginal(uri, (r) async => '${await sha256.bind(r.chunks()).first}');

/// Copies an original onto this device and returns its hash.
Future<String> copyOriginal(String uri, String target) =>
    withOriginal(uri, _copier(target));

Future<String> Function(Readable) _copier(String target) => (r) async {
  final digest = _DigestSink();
  final input = sha256.startChunkedConversion(digest);
  final tmp = File('$target.part')..parent.createSync(recursive: true);
  final out = tmp.openSync(mode: FileMode.write);
  try {
    await for (final chunk in r.chunks()) {
      input.add(chunk);
      out.writeFromSync(chunk);
    }
    out.flushSync();
  } finally {
    out.closeSync();
  }
  input.close();
  tmp.renameSync(target);
  return '${digest.value}';
};

class _DigestSink implements Sink<Digest> {
  late Digest value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}

/// Sends one original in one request, reading it as it goes.
Future<String> sendOriginal(
  String uri,
  int size,
  Uri target,
  Map<String, String> headers,
) => withOriginal(uri, _sender(size, target, headers));

Future<String> Function(Readable) _sender(
  int size,
  Uri target,
  Map<String, String> headers,
) => (r) async {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 20)
    ..idleTimeout = const Duration(seconds: 5);
  try {
    final request = await client.putUrl(target);
    headers.forEach(request.headers.set);
    request.headers.contentType = ContentType.binary;
    request
      ..followRedirects = false
      ..contentLength = size;
    // A stalled connection must not hold the card forever.
    await request.addStream(r.chunks()).timeout(const Duration(minutes: 30));
    final response = await request.close().timeout(const Duration(minutes: 5));
    final body = await response.expand((c) => c).toList();
    if (response.statusCode != 200) {
      throw ApiException(
        response.statusCode,
        errorCode(response.statusCode, body),
      );
    }
    return (jsonDecode(utf8.decode(body)) as Map)['status'] as String;
  } on FileSystemException {
    throw const SourceMissing();
  } on SocketException {
    throw ApiException(0, 'unreachable');
  } on HttpException {
    // Fewer or more bytes than announced: the file changed since it was hashed.
    throw ApiException(0, 'unreachable');
  } on TimeoutException {
    throw ApiException(0, 'unreachable');
  } on HandshakeException {
    throw ApiException(0, 'unreachable');
  } finally {
    client.close(force: true);
  }
};
