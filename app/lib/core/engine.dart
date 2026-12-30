import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'api.dart';
import 'models.dart';
import 'notifier.dart';
import 'previews.dart';
import 'quick_check.dart';
import 'source.dart';
import 'store.dart';

enum Trouble {
  none,
  offline,
  loggedOut,
  cardMissing,
  serverDiskFull,
  serverError,
}

/// Moves everything between the card, this device and the server.
///
/// Each step reads what is left to do from the store, so stopping at any moment
/// is harmless. Two lanes run side by side: reading previews, and the network.
class Engine extends ChangeNotifier {
  Engine(
    this.store,
    this.previews,
    this.notifier, {
    required this.copies,
    this.api,
  }) {
    previews.api = api;
  }

  final Store store;
  final Previews previews;
  final Notifier notifier;

  /// Originals copied from a card, until the server has them.
  final Directory copies;
  Api? api;

  Trouble trouble = Trouble.none;
  DateTime? _troubleSince;
  bool _stuckNotified = false;
  bool _reading = false, _syncing = false, _again = false, _closed = false;
  int _failures = 0;
  Timer? _timer, _soon;
  DateTime _lastPull = DateTime(0);
  DateTime _lastActivity = DateTime(0);

  /// Exports and analyses, as last reported by the server, per library.
  final Map<String, Map<String, dynamic>> activity = {};
  Map<String, dynamic> features = {};

  /// Files still to be sent. Without a server, none ever will be.
  int get _left => api == null ? 0 : store.outstanding().files;

  bool get busy => _reading || _left > 0;

  void start() {
    _timer ??= Timer.periodic(const Duration(seconds: 20), (_) => wake());
    wake();
  }

  /// Call after any local change. Several calls in a row cost one round.
  void wake({bool pull = false}) {
    if (_closed) return;
    if (pull) _lastPull = DateTime(0);
    _soon?.cancel();
    _soon = Timer(const Duration(milliseconds: 400), () {
      unawaited(_read());
      unawaited(_sync());
    });
  }

  /// Retries at once, also what was given up on.
  void retry() {
    store.retryFailed();
    _failures = 0;
    wake(pull: true);
  }

  // Lane 1: previews from the card

  Future<void> _read() async {
    if (_reading || _closed) return;
    _reading = true;
    try {
      while (!_closed) {
        final batch = store.needingPreview(12);
        if (batch.isEmpty) break;
        await _keepAlive();
        var missing = false;
        await Future.wait([
          for (final p in batch)
            previews
                .ensure(p)
                .then<void>(
                  (_) {},
                  onError: (Object e) {
                    if (e is SourceMissing) {
                      missing = true;
                    } else if (store.photo(p.id)?.localPreview ==
                        LocalPreview.pending) {
                      store.previewDone(p.id, ok: false);
                    }
                  },
                ),
        ]);
        notifyListeners();
        if (missing) {
          _setTrouble(Trouble.cardMissing);
          return;
        }
        if (batch.any(
          (p) => store.photo(p.id)?.localPreview == LocalPreview.pending,
        )) {
          // Previews left on disk by an interrupted run: read them again.
          for (final p in batch) {
            for (final size in PreviewSize.values) {
              final f = previews.file(p.id, size);
              if (f.existsSync()) f.deleteSync();
            }
          }
        }
        _groupBursts();
      }
      _groupBursts();
      if (!await _copy()) {
        _setTrouble(Trouble.cardMissing);
      } else if (api == null) {
        _setTrouble(Trouble.none);
      }
    } finally {
      _reading = false;
      if (!_closed) {
        notifyListeners();
        unawaited(_sync());
      }
    }
  }

  Future<bool> _copy() async {
    var any = false;
    for (;;) {
      final batch = store.toCopy(copies.path, 4);
      if (batch.isEmpty || _closed) break;
      any = true;
      await _keepAlive();
      for (final f in batch) {
        final target = '${copies.path}/${f.id}-${f.name}';
        try {
          store.copied(f.id, target, await copyOriginal(f.uri, target));
        } on SourceMissing {
          return false;
        }
      }
      notifyListeners();
    }
    if (any) notifier.cardCanBeUnplugged();
    return true;
  }

  void _deleteCopies() {
    for (final path in store.copiesToDelete(copies.path)) {
      final file = File(path);
      if (file.existsSync()) file.deleteSync();
      store.copyDeleted(path);
    }
  }

  void _groupBursts() {
    for (final shoot in store.toGroup()) {
      final bursts = findBursts(
        store.photos(shoot),
        (p) => p.capturedAt,
        (p) => p.camera,
      );
      store.groupBursts(shoot, [
        for (final b in bursts) [for (final p in b) p.id],
      ]);
    }
  }

  // Lane 2: network

  Future<void> _sync() async {
    if (_syncing) {
      _again = true;
      return;
    }
    final api = this.api;
    if (api == null || _closed) return;
    _syncing = true;
    try {
      do {
        _again = false;
        await _sendJudgments(api);
        await _pull(api);
        final hashing = await _hashAndAnnounce(api);
        await _sendPreviews(api);
        final sent = hashing ? false : await _sendOriginals(api);
        if (hashing || sent) _again = true;
        _deleteCopies();
        _announceSafe();
      } while (_again && !_closed);
      _failures = 0;
      _setTrouble(Trouble.none);
    } on ApiException catch (e) {
      _setTrouble(switch (e) {
        ApiException(status: 0) => Trouble.offline,
        ApiException(status: 401) => Trouble.loggedOut,
        ApiException(status: 507) => Trouble.serverDiskFull,
        _ => Trouble.serverError,
      });
      _retryLater();
    } on SourceMissing {
      _setTrouble(Trouble.cardMissing);
      _retryLater();
    } finally {
      _syncing = false;
      await _keepAlive();
      if (!_closed) notifyListeners();
    }
  }

  void _retryLater() {
    _failures++;
    // The 20-second timer retries too; this makes the first retry quicker.
    if (_failures == 1) wake();
  }

  Future<void> _sendJudgments(Api api) async {
    for (;;) {
      final batch = store.pendingDecisions();
      if (batch == null) break;
      await api.post('libraries/${batch.$1}/decisions', {
        'decisions': batch.$2,
      });
      store.decisionsSent(batch.$2);
    }
    for (final MapEntry(key: (library, state), value: ids)
        in store.statesToSend().entries) {
      await api.post('libraries/$library/photos/state', {
        'state': state,
        'photo_ids': ids,
      });
      store.setState(ids, state);
    }
    for (final (photo, edit) in store.pendingEdits()) {
      edit == null
          ? await api.delete('photos/$photo/edit')
          : await api.put('photos/$photo/edit', jsonDecode(edit) as Object);
      store.editSent(photo, edit);
    }
  }

  Future<void> _pull(Api api) async {
    if (DateTime.now().difference(_lastPull).inSeconds < 15) return;
    final me = await api.get('me');
    features = {
      for (final f in (me['features'] as List).cast<Map<String, dynamic>>())
        f['name'] as String: f,
    };
    store.saveLibraries((me['libraries'] as List).cast());
    for (final library in store.libraries()) {
      if (library.json['revision'] == store.revision(library.id)) continue;
      bool more;
      do {
        final page = await api.get('libraries/${library.id}/changes', {
          'since': '${store.revision(library.id)}',
        });
        store.applyChanges(library.id, page);
        more = page['has_more'] as bool;
        notifyListeners();
      } while (more && !_closed);
    }
    _lastPull = DateTime.now();
    if (_lastPull.difference(_lastActivity).inSeconds > 60) {
      await refreshActivity();
    }
  }

  /// Also finds out what deserves a notification: finished exports and analyses.
  Future<void> refreshActivity() async {
    final api = this.api;
    if (api == null) return;
    _lastActivity = DateTime.now();
    for (final library in store.libraries()) {
      final now = await api.get('libraries/${library.id}/activity');
      final before = activity[library.id];
      activity[library.id] = now;
      if (before == null) continue;
      bool over(Map<String, dynamic> e) =>
          (e['done'] as int) + ((e['failed'] as List?)?.length ?? 0) >=
          (e['total'] as int);
      Map<String, bool> states(
        Map<String, dynamic> a,
        String list,
        String key,
      ) => {
        for (final e in (a[list] as List).cast<Map<String, dynamic>>())
          e[key] as String: over(e),
      };
      final exports = states(before, 'exports', 'id');
      for (final MapEntry(:key, :value) in states(
        now,
        'exports',
        'id',
      ).entries) {
        if (value && exports[key] == false) notifier.exportReady();
      }
      final analyses = states(before, 'analysis', 'shoot_id');
      for (final MapEntry(:key, :value) in states(
        now,
        'analysis',
        'shoot_id',
      ).entries) {
        if (value && analyses[key] == false) notifier.analysisDone();
      }
    }
    if (!_closed) notifyListeners();
  }

  /// Returns true while there is more to do, so that previews, which other
  /// devices are waiting for, always leave before the originals.
  Future<bool> _hashAndAnnounce(Api api) async {
    final files = store.toHash(20);
    for (final f in files) {
      if (_closed) return false;
      await _keepAlive();
      store.hashed(f.id, await hashOriginal(f.uri));
    }
    for (;;) {
      final batch = store.toAnnounce(50);
      if (batch == null) break;
      final answer = await api.post('libraries/${batch.$1}/photos', batch.$2);
      for (final MapEntry(:key, :value)
          in (answer['photos'] as Map<String, dynamic>).entries) {
        final remote = value as Map<String, dynamic>;
        if (remote['id'] != key) _movePreviews(key, remote['id'] as String);
        store.announced(key, remote);
      }
      notifyListeners();
    }
    return files.isNotEmpty;
  }

  void _movePreviews(String from, String to) {
    for (final size in PreviewSize.values) {
      final source = previews.file(from, size),
          target = previews.file(to, size);
      if (!source.existsSync()) continue;
      target.parent.createSync(recursive: true);
      source.renameSync(target.path);
    }
  }

  Future<void> _sendPreviews(Api api) async {
    for (;;) {
      final batch = store.previewsToSend(8);
      if (batch.isEmpty || _closed) return;
      await _keepAlive();
      await _parallel(batch, 4, (id) async {
        var complete = true;
        for (final size in PreviewSize.values) {
          final file = previews.file(id, size);
          if (!file.existsSync()) {
            // The cache was emptied: the server will read the original instead.
            complete = false;
            continue;
          }
          await api.putBytes(
            'photos/$id/previews/${size.name}',
            await file.readAsBytes(),
          );
        }
        store.previewSent(id, complete: complete);
      });
      notifyListeners();
    }
  }

  Future<bool> _sendOriginals(Api api) async {
    final batch = store.toSend(6);
    if (batch.isEmpty) return false;
    await _keepAlive();
    await _parallel(batch, 3, (f) async {
      try {
        await sendOriginal(
          f.uri,
          f.size,
          api.url('files/${f.id}/content'),
          api.headers,
        );
        store.received(f.id);
      } on ApiException catch (e) {
        if (e.isTemporary || e.status == 401) rethrow;
        if (e.code == 'hash_mismatch' && _rehashed.add(f.id)) {
          // Read badly once, or changed since: look at the file again.
          store.rehash(f.id);
          store.hashed(f.id, await hashOriginal(f.uri));
        }
        store.fileFailed(f.id, e.code);
      }
      notifyListeners();
    });
    return true;
  }

  final _rehashed = <String>{};

  /// Lets the others finish before reporting the first failure.
  static Future<void> _parallel<T>(
    List<T> items,
    int width,
    Future<void> Function(T) work,
  ) async {
    final queue = [...items];
    Object? failure;
    Future<void> lane() async {
      while (queue.isNotEmpty && failure == null) {
        try {
          await work(queue.removeAt(0));
        } catch (e) {
          failure ??= e;
        }
      }
    }

    await Future.wait([for (var i = 0; i < width; i++) lane()]);
    if (failure != null) throw failure!;
  }

  void _announceSafe() {
    for (final shoot in store.transfersDone()) {
      final status = store.cardStatus(shoot.id);
      store.safeNotified(shoot.id);
      notifier.transferDone(shoot.name, status.safe, status.onlyOnCard);
    }
  }

  void _setTrouble(Trouble value) {
    if (value == Trouble.none) {
      _troubleSince = null;
      _stuckNotified = false;
    } else {
      _troubleSince ??= DateTime.now();
      final long =
          DateTime.now().difference(_troubleSince!) >
          const Duration(minutes: 10);
      if (long && !_stuckNotified && _left > 0) {
        _stuckNotified = true;
        notifier.uploadStuck(value);
      }
    }
    if (trouble == value) return;
    trouble = value;
    if (!_closed) notifyListeners();
  }

  bool _kept = false;

  /// On Android, asks the system not to stop us while there is work.
  Future<void> _keepAlive() async {
    if (!Platform.isAndroid) return;
    final left = _left;
    final wanted = !_closed && (_reading || (left > 0 && _failures < 30));
    if (!wanted && !_kept) return;
    _kept = wanted;
    await notifier.progress(wanted ? left : null);
  }

  @override
  void dispose() {
    _closed = true;
    _timer?.cancel();
    _soon?.cancel();
    super.dispose();
  }
}
