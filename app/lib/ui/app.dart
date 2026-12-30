import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import '../core/api.dart';
import '../core/engine.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import '../core/notifier.dart';
import '../core/previews.dart';
import '../core/shoots.dart';
import '../core/source.dart';
import '../core/store.dart';
import 'system_notifier.dart';
import 'touch.dart';

/// What every screen needs. One instance for the whole app.
class App extends ChangeNotifier {
  App._(this.store, this.previews, this.engine) {
    setLanguage(store.setting('language'));
    engine.addListener(notifyListeners);
  }

  static Future<App> open({Directory? folder, Notifier? notifier}) async {
    final base = folder ?? await getApplicationSupportDirectory();
    await base.create(recursive: true);
    if (Platform.isLinux) {
      // The database holds this device's token.
      await Process.run('chmod', ['700', base.path]);
    }
    final store = Store('${base.path}/marawder.db');
    final previews = Previews(Directory('${base.path}/previews'), store);
    final server = store.setting('server'), token = store.setting('token');
    final app = App._(
      store,
      previews,
      Engine(
        store,
        previews,
        notifier ?? await SystemNotifier.create(store),
        copies: Directory('${base.path}/copies'),
        api: server == null || token == null
            ? null
            : Api(Uri.parse(server), token),
      ),
    );
    vibrates = app.flag('vibrations');
    sounds = app.flag('sounds');
    if (app.isConnected || app.isDemo) app.engine.start();
    return app;
  }

  final Store store;
  final Previews previews;
  final Engine engine;

  bool get isConnected => engine.api != null;

  /// Sorting without a server: everything stays on this device.
  bool get isDemo => store.setting('demo') == '1';
  Api get api => engine.api!;

  Library? get library {
    final all = store.libraries();
    final id = store.setting('library');
    return all.where((l) => l.id == id).firstOrNull ?? all.firstOrNull;
  }

  void selectLibrary(String id) {
    store.set('library', id);
    notifyListeners();
  }

  /// After a change made outside [decide]: shows it, and asks the server.
  void refresh() {
    engine.wake(pull: true);
    notifyListeners();
  }

  bool flag(String key, {bool or = true}) =>
      store.setting(key) == null ? or : store.setting(key) == '1';

  void setFlag(String key, bool value) {
    store.set(key, value ? '1' : '0');
    if (key == 'vibrations') vibrates = value;
    if (key == 'sounds') sounds = value;
    notifyListeners();
  }

  int get pauseHours => int.tryParse(store.setting('pause') ?? '') ?? 3;

  void changeSetting(String key, String? value) {
    store.set(key, value);
    if (key == 'language') setLanguage(value);
    notifyListeners();
  }

  Future<void> login(Uri server, String email, String password) =>
      _connect(server, 'login', {'email': email, 'password': password});

  Future<void> pair(Uri link) async {
    final server = parseAddress(link.queryParameters['server'] ?? '');
    final code = link.queryParameters['code'];
    if (link.scheme != 'marawder' || server == null || code == null) {
      throw ApiException(422, 'not_a_marawder_code');
    }
    await _connect(server, 'pair', {'code': code});
  }

  Future<void> _connect(
    Uri server,
    String path,
    Map<String, String> body,
  ) async {
    if (!isAllowedAddress(server)) throw ApiException(0, 'https_needed');
    final answer = await Api(
      server,
      null,
    ).post(path, {...body, 'device': await _deviceName()});
    final token = answer['token'];
    if (token is! String) throw ApiException(200, 'not_marawder');
    // Another server or account: its photos have nothing to do with ours.
    store
      ..clear()
      ..set('server', '$server')
      ..set('token', token);
    engine.previews.api = engine.api = Api(server, token);
    engine
      ..start()
      ..wake(pull: true);
    notifyListeners();
  }

  Directory get _demoFolder => Directory('${engine.copies.parent.path}/demo');

  Future<void> startDemo() async {
    store.clear();
    store.saveLibraries([
      {
        'id': 'demo',
        'name': tr('Demo'),
        'kind': 'managed',
        'role': 'owner',
        'can_delete': true,
      },
    ]);
    // Written as files, so that they are read like those of a card.
    final folder = _demoFolder..createSync(recursive: true);
    final all = await AssetManifest.loadFromAssetBundle(rootBundle);
    for (final asset in all.listAssets()) {
      if (!asset.startsWith('assets/demo/')) continue;
      final bytes = await rootBundle.load(asset);
      await File('${folder.path}/${path.basename(asset)}').writeAsBytes(
        bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
      );
    }
    final photos = pairFiles(await listFolder(folder.path));
    // Each shoot takes the photos up to a number.
    var from = 0;
    for (final (name, day, to) in [
      (tr('Birds of the lagoon'), DateTime(2026, 5, 14), 11),
      (tr('Northern lights from space'), DateTime(2026, 6, 2), 16),
      (tr('Night launch'), DateTime(2026, 6, 20), 20),
      (tr('The osprey nest'), DateTime(2026, 7, 8), 24),
    ]) {
      store.addShoot('demo', name, day, false, [
        for (final p in photos)
          if (int.parse(p.files.first.name.substring(5, 7)) case final n
              when n > from && n <= to)
            p.toNew(),
      ]);
      from = to;
    }
    store.set('demo', '1');
    engine.start();
    notifyListeners();
  }

  /// Leaves a server or the demo.
  Future<void> disconnect() async {
    try {
      await engine.api?.post('logout', {});
    } on ApiException {
      // The device can still be removed from the "My account" page.
    }
    store.clear();
    engine.previews.api = engine.api = null;
    engine.activity.clear();
    await previews.clear();
    for (final folder in [engine.copies, _demoFolder]) {
      if (folder.existsSync()) folder.deleteSync(recursive: true);
    }
    notifyListeners();
  }

  static Future<String> _deviceName() async {
    if (Platform.isAndroid) {
      return await platformChannel.invokeMethod<String>('device') ?? 'Android';
    }
    return '${Platform.localHostname} (${Platform.operatingSystem})';
  }

  /// Decides and wakes the engine. Returns the decision it replaced.
  Decision decide(Photo photo, Decision decision) {
    store.decide(photo.id, decision);
    engine.wake();
    notifyListeners();
    return photo.decision;
  }

  static App of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// Without rebuilding when something changes.
  static App read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

class AppScope extends InheritedNotifier<App> {
  const AppScope({super.key, required App app, required super.child})
    : super(notifier: app);
}
