/// Access to the folder picked by the user, through `MainActivity.kt`.
library;

import 'package:flutter/services.dart';

const _channel = MethodChannel('step0/files');

typedef CardFile = ({String name, String uri, int size});

Future<String?> pickFolder() => _channel.invokeMethod<String>('pickFolder');

Future<List<CardFile>> listFiles(String folder) async {
  final files = await _channel.invokeListMethod<Map>('list', folder);
  return [
    for (final f in files!)
      (
        name: f['name'] as String,
        uri: f['uri'] as String,
        size: f['size'] as int,
      ),
  ]..sort((a, b) => a.name.compareTo(b.name));
}

/// Opens a file and hands over the descriptor: the caller closes it.
Future<int> openFd(String uri) async =>
    (await _channel.invokeMethod<int>('openFd', uri))!;

Future<Uint8List> readBytes(String uri) async =>
    (await _channel.invokeMethod<Uint8List>('read', uri))!;

Future<String> cacheDir() async =>
    (await _channel.invokeMethod<String>('cacheDir'))!;

Future<String> deviceName() async =>
    (await _channel.invokeMethod<String>('device'))!;
