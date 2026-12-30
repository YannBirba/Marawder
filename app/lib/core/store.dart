import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';
import 'package:uuid/uuid.dart';

import 'edit_math.dart';
import 'models.dart';

String newId() => const Uuid().v7();

typedef LocalFile = ({
  String id,
  String photoId,
  String role,
  String name,
  int size,
  String? sha256,
  String uri,
});

typedef NewFile = ({
  String role,
  String name,
  int size,
  String uri,
  String sourceKey,
});

typedef NewPhoto = ({String name, List<NewFile> files});

/// Everything this device knows. Decisions are written here first.
class Store {
  Store(String path) : _db = sqlite3.open(path) {
    _db.execute('pragma journal_mode = wal; pragma foreign_keys = on;');
    if (_db.userVersion == 0) {
      _db.execute(_schema);
      _db.userVersion = 1;
    }
  }

  final Database _db;

  static const _schema = '''
create table settings (key text primary key, value text not null) without rowid;
create table libraries (
  id text primary key, json text not null, revision integer not null default 0);
create table shoots (
  id text primary key,
  library_id text not null references libraries(id) on delete cascade,
  name text not null, shot_on text not null,
  kept_only integer not null default 0,
  copy_first integer not null default 0,
  -- Previews and bursts are done, the server can be told.
  ready integer not null default 1,
  safe_notified integer not null default 1);
create table photos (
  id text primary key,
  library_id text not null references libraries(id) on delete cascade,
  shoot_id text not null references shoots(id) on delete cascade,
  stack_id text, name text not null, captured_at integer,
  camera text not null default '', width integer not null default 0,
  height integer not null default 0, state text not null default 'announced',
  announced integer not null default 0,
  remote_preview integer not null default 0,
  local_preview integer not null default 0,
  preview_sent integer not null default 0,
  sharpness real, local_reasons text, analysis text,
  verdict integer not null default 0, stars integer not null default 0,
  color integer not null default 0, decided_at integer not null default 0,
  decision_pending integer not null default 0,
  edit text, edit_pending integer not null default 0);
create index photos_by_shoot on photos (shoot_id, captured_at, name);
create index photos_by_stack on photos (stack_id);
create table files (
  id text primary key,
  photo_id text not null references photos(id) on delete cascade on update cascade,
  role text not null, name text not null, size integer not null,
  sha256 text, uri text, source_key text, received integer not null default 0,
  error text);
create index files_by_photo on files (photo_id);
create index files_by_source on files (source_key);
''';

  void close() => _db.close();

  T transaction<T>(T Function() work) {
    _db.execute('begin immediate');
    try {
      final result = work();
      _db.execute('commit');
      return result;
    } catch (_) {
      _db.execute('rollback');
      rethrow;
    }
  }

  // Settings

  String? setting(String key) =>
      _db.select('select value from settings where key = ?', [
            key,
          ]).firstOrNull?['value']
          as String?;

  void set(String key, String? value) => value == null
      ? _db.execute('delete from settings where key = ?', [key])
      : _db.execute('insert or replace into settings values (?, ?)', [
          key,
          value,
        ]);

  /// Forgets the account, not how this device was set. Photos not yet sent stay
  /// on their card.
  void clear() => _db.execute(
    'delete from files; delete from photos; delete from shoots; '
    "delete from libraries; delete from settings where key not in "
    "('language', 'pause', 'suggestions', 'vibrations', 'sounds', 'bold');",
  );

  // Libraries and shoots

  List<Library> libraries() => [
    for (final r in _db.select('select json from libraries order by id'))
      Library(jsonDecode(r['json'] as String) as Map<String, dynamic>),
  ];

  void saveLibraries(List<Map<String, dynamic>> all) => transaction(() {
    for (final l in all) {
      _db.execute(
        'insert into libraries (id, json) values (?, ?) '
        'on conflict (id) do update set json = excluded.json',
        [l['id'], jsonEncode(l)],
      );
    }
    final marks = List.filled(all.length, '?').join(',');
    _db.execute('delete from libraries where id not in ($marks)', [
      for (final l in all) l['id'],
    ]);
  });

  int revision(String library) =>
      _db.select('select revision from libraries where id = ?', [
            library,
          ]).firstOrNull?['revision']
          as int? ??
      0;

  static const _waiting = '''
exists (select 1 from files f where f.photo_id = p.id and f.uri is not null
  and f.received = 0) and p.state <> 'trashed'
  and (s.kept_only = 0 or p.verdict = 1)''';

  List<Shoot> shoots(String library, {String? only}) => [
    for (final r in _db.select(
      '''
select s.*, count(p.id) total, coalesce(sum(p.verdict = 1), 0) kept,
  coalesce(sum(p.verdict = 2), 0) rejected,
  coalesce(sum($_waiting), 0) waiting,
  (select c.id from photos c where c.shoot_id = s.id and c.state <> 'trashed'
    and (c.local_preview = 1 or c.remote_preview = 1)
    order by c.verdict = 1 desc, c.stars desc, c.captured_at limit 1) cover
from shoots s left join photos p on p.shoot_id = s.id and p.state <> 'trashed'
where s.library_id = ? ${only == null ? '' : 'and s.id = ?'}
group by s.id having count(p.id) > 0 order by s.shot_on desc, s.id desc''',
      [library, ?only],
    ))
      Shoot(
        id: r['id'] as String,
        libraryId: library,
        name: r['name'] as String,
        shotOn: r['shot_on'] as String,
        keptOnly: r['kept_only'] == 1,
        total: r['total'] as int,
        kept: r['kept'] as int,
        rejected: r['rejected'] as int,
        waiting: r['waiting'] as int,
        coverId: r['cover'] as String?,
      ),
  ];

  void renameShoot(String id, String name) =>
      _db.execute('update shoots set name = ? where id = ?', [name, id]);

  // Photos

  static const _photo = '''
select p.*, (select f.uri from files f where f.photo_id = p.id and f.uri not like 'sent:%'
  order by case f.role when 'raw' then 0 when 'heic' then 1 else 2 end limit 1) source
from photos p''';

  List<Photo> photos(String shoot) => _read(
    "$_photo where p.shoot_id = ? and p.state <> 'trashed' "
    'order by p.captured_at is null, p.captured_at, p.name',
    [shoot],
  );

  /// A few photos that tell what a shoot is about: one of each burst, the best
  /// first, never the cover.
  List<Photo> samples(String shoot, {String? not, int limit = 4}) => _read(
    "$_photo where p.shoot_id = ? and p.id <> ? and p.state <> 'trashed' "
    'and p.verdict <> 2 and (p.local_preview = 1 or p.remote_preview = 1) '
    'group by coalesce(p.stack_id, p.id) '
    'order by p.stars desc, p.captured_at limit ?',
    [shoot, not ?? '', limit],
  );

  List<Photo> trashed(String library) => _read(
    "$_photo where p.library_id = ? and p.state = 'trashed' order by p.name",
    [library],
  );

  Photo? photo(String id) => _read('$_photo where p.id = ?', [id]).firstOrNull;

  List<Photo> _read(String sql, List<Object?> values) =>
      _db.select(sql, values).map(_toPhoto).toList();

  Photo _toPhoto(Row r) {
    final analysis = r['analysis'] == null
        ? null
        : jsonDecode(r['analysis'] as String) as Map<String, dynamic>;
    final captured = r['captured_at'] as int?;
    return Photo(
      id: r['id'] as String,
      libraryId: r['library_id'] as String,
      shootId: r['shoot_id'] as String,
      stackId: r['stack_id'] as String?,
      name: r['name'] as String,
      capturedAt: captured == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(captured, isUtc: true),
      camera: r['camera'] as String,
      state: r['state'] as String,
      hasRemotePreview: r['remote_preview'] == 1,
      localPreview: LocalPreview.values[r['local_preview'] as int],
      sourceUri: r['source'] as String?,
      decision: _decision(r),
      decidedAt: r['decided_at'] as int,
      edit: r['edit'] == null
          ? EditSettings.none
          : EditSettings.fromJson(
              jsonDecode(r['edit'] as String) as Map<String, dynamic>,
            ),
      sharpness: r['sharpness'] as double?,
      // The server's analysis is finer: it replaces the app's.
      reasons: analysis != null
          ? (analysis['reasons'] as List).cast<String>()
          : decodeReasons(r['local_reasons'] as String?),
      serverAnalysis: analysis != null,
      suggestedBest: analysis?['best_in_stack'] == true,
      width: r['width'] as int,
      height: r['height'] as int,
    );
  }

  static Decision _decision(Row r) => Decision(
    verdict: Verdict.values[r['verdict'] as int],
    stars: r['stars'] as int,
    color: PhotoColor.values[r['color'] as int],
  );

  /// Always later than the decision it replaces, even if this clock is slow.
  void decide(String photo, Decision d, {DateTime? now}) => _db.execute(
    'update photos set verdict = ?, stars = ?, color = ?, '
    'decided_at = max(?, decided_at + 1), decision_pending = 1 where id = ?',
    [
      d.verdict.index,
      d.stars,
      d.color.index,
      (now ?? DateTime.now()).millisecondsSinceEpoch,
      photo,
    ],
  );

  void setEdit(String photo, EditSettings edit) => _db.execute(
    'update photos set edit = ?, edit_pending = 1 where id = ?',
    [edit.isNone ? null : jsonEncode(edit.toJson()), photo],
  );

  // Import

  bool isKnown(String sourceKey) => _db.select(
    'select 1 from files where source_key = ? limit 1',
    [sourceKey],
  ).isNotEmpty;

  /// Points known files at a card that came back under another address.
  void relink(String sourceKey, String uri) => _db.execute(
    'update files set uri = ?, error = null where source_key = ? and received = 0',
    [uri, sourceKey],
  );

  String addShoot(
    String library,
    String name,
    DateTime day,
    bool keptOnly,
    List<NewPhoto> photos, {
    bool copyFirst = false,
  }) => transaction(() {
    final shoot = newId();
    _db.execute('insert into shoots values (?, ?, ?, ?, ?, ?, 0, 0)', [
      shoot,
      library,
      name,
      day.toIso8601String().substring(0, 10),
      keptOnly ? 1 : 0,
      copyFirst ? 1 : 0,
    ]);
    for (final p in photos) {
      final id = newId();
      _db.execute(
        'insert into photos (id, library_id, shoot_id, name) values (?, ?, ?, ?)',
        [id, library, shoot, p.name],
      );
      for (final f in p.files) {
        _db.execute(
          'insert into files (id, photo_id, role, name, size, uri, source_key) '
          'values (?, ?, ?, ?, ?, ?, ?)',
          [newId(), id, f.role, f.name, f.size, f.uri, f.sourceKey],
        );
      }
    }
    return shoot;
  });

  List<Photo> needingPreview(int limit) => _read(
    '$_photo join shoots s on s.id = p.shoot_id where p.local_preview = 0 '
    'and s.ready = 0 order by s.id, p.name limit ?',
    [limit],
  );

  void previewDone(
    String photo, {
    required bool ok,
    DateTime? capturedAt,
    String camera = '',
    int width = 0,
    int height = 0,
    double? sharpness,
    List<String> reasons = const [],
  }) => _db.execute(
    'update photos set local_preview = ?, captured_at = coalesce(captured_at, ?), '
    "camera = case camera when '' then ? else camera end, "
    'width = max(width, ?), height = max(height, ?), sharpness = ?, '
    'local_reasons = ? where id = ?',
    [
      ok ? 1 : 2,
      capturedAt?.millisecondsSinceEpoch,
      camera,
      width,
      height,
      sharpness,
      jsonEncode(reasons),
      photo,
    ],
  );

  /// Shoots whose photos are all read but whose bursts are not grouped yet.
  List<String> toGroup() => [
    for (final r in _db.select(
      'select id from shoots s where ready = 0 and not exists '
      '(select 1 from photos p where p.shoot_id = s.id and local_preview = 0)',
    ))
      r['id'] as String,
  ];

  void groupBursts(String shoot, List<List<String>> bursts) => transaction(() {
    for (final burst in bursts) {
      final id = newId();
      for (final photo in burst) {
        _db.execute('update photos set stack_id = ? where id = ?', [id, photo]);
      }
    }
    _db.execute('update shoots set ready = 1 where id = ?', [shoot]);
  });

  // Sending

  /// Files to bring onto this device before the card is unplugged.
  List<LocalFile> toCopy(String folder, int limit) => _files(
    's.copy_first = 1 and f.uri is not null and f.received = 0 '
    'and substr(f.uri, 1, ?) <> ? order by s.id, p.name limit ?',
    [folder.length, folder, limit],
  );

  void copied(String file, String uri, String sha256) => _db.execute(
    'update files set uri = ?, sha256 = ? where id = ?',
    [uri, sha256, file],
  );

  /// Local copies that are no longer needed, by path.
  List<String> copiesToDelete(String folder) => [
    for (final r in _db.select(
      'select uri from files where received = 1 and substr(uri, 1, ?) = ?',
      [folder.length, folder],
    ))
      r['uri'] as String,
  ];

  /// The file can no longer be read here, but it counted as coming from a card.
  void copyDeleted(String uri) =>
      _db.execute("update files set uri = 'sent:' || uri where uri = ?", [uri]);

  List<LocalFile> _files(String where, List<Object?> values) => [
    for (final r in _db.select(
      'select f.* from files f join photos p on p.id = f.photo_id '
      'join shoots s on s.id = p.shoot_id where $where',
      values,
    ))
      (
        id: r['id'] as String,
        photoId: r['photo_id'] as String,
        role: r['role'] as String,
        name: r['name'] as String,
        size: r['size'] as int,
        sha256: r['sha256'] as String?,
        uri: r['uri'] as String,
      ),
  ];

  List<LocalFile> toHash(int limit) => _files(
    's.ready = 1 and f.sha256 is null and f.uri is not null and f.received = 0 '
    'and f.error is null order by s.id, p.name limit ?',
    [limit],
  );

  void hashed(String file, String sha256) =>
      _db.execute('update files set sha256 = ? where id = ?', [sha256, file]);

  /// One shoot and up to [limit] of its photos, as the server expects them.
  (String, Map<String, dynamic>)? toAnnounce(int limit) {
    final rows = _db.select(
      'select p.*, s.name shoot_name, s.shot_on from photos p '
      'join shoots s on s.id = p.shoot_id where p.announced = 0 and s.ready = 1 '
      'and not exists (select 1 from files f where f.photo_id = p.id and f.sha256 is null) '
      'order by s.id, p.name limit ?',
      [limit],
    );
    if (rows.isEmpty) return null;
    final first = rows.first;
    return (
      first['library_id'] as String,
      {
        'shoot': {
          'id': first['shoot_id'],
          'name': first['shoot_name'],
          'shot_on': first['shot_on'],
        },
        'photos': [
          for (final r in rows.where((r) => r['shoot_id'] == first['shoot_id']))
            {
              'id': r['id'],
              'stack_id': r['stack_id'],
              'name': r['name'],
              'captured_at': r['captured_at'] == null
                  ? null
                  : DateTime.fromMillisecondsSinceEpoch(
                      r['captured_at'] as int,
                      isUtc: true,
                    ).toIso8601String(),
              'camera': r['camera'],
              'width': r['width'],
              'height': r['height'],
              'files': [
                for (final f in _db.select(
                  'select * from files where photo_id = ?',
                  [r['id']],
                ))
                  {
                    'id': f['id'],
                    'name': f['name'],
                    'size': f['size'],
                    'sha256': f['sha256'],
                  },
              ],
            },
        ],
      },
    );
  }

  /// Records the server's answer. When it already had the photo under another
  /// identifier, ours is replaced and our newer decision is kept.
  void announced(String localId, Map<String, dynamic> remote) =>
      transaction(() {
        final id = remote['id'] as String;
        if (id != localId) {
          final mine = _db.select('select * from photos where id = ?', [
            localId,
          ]).first;
          final oldShoot = mine['shoot_id'] as String;
          _ensureShoot(
            remote['shoot_id'] as String,
            mine['library_id'] as String,
          );
          if (_db.select('select 1 from photos where id = ?', [id]).isEmpty) {
            _db.execute('update photos set id = ?, shoot_id = ? where id = ?', [
              id,
              remote['shoot_id'],
              localId,
            ]);
          } else {
            _db.execute(
              'update photos set verdict = ?, stars = ?, color = ?, decided_at = ?, '
              'decision_pending = 1 where id = ? and decided_at < ?',
              [
                mine['verdict'],
                mine['stars'],
                mine['color'],
                mine['decided_at'],
                id,
                mine['decided_at'],
              ],
            );
            _db.execute(
              'update files set photo_id = ? where photo_id = ? and uri is not null',
              [id, localId],
            );
            _db.execute('delete from photos where id = ?', [localId]);
          }
          _db.execute(
            'delete from shoots where id = ? and not exists '
            '(select 1 from photos where shoot_id = shoots.id)',
            [oldShoot],
          );
        }
        _db.execute('update photos set announced = 1 where id = ?', [id]);
        _applyPhoto(remote);
      });

  List<String> previewsToSend(int limit) => [
    for (final r in _db.select(
      'select id from photos where announced = 1 and preview_sent = 0 '
      'and remote_preview = 0 and local_preview = 1 order by shoot_id, name limit ?',
      [limit],
    ))
      r['id'] as String,
  ];

  void previewSent(String photo, {required bool complete}) => _db.execute(
    'update photos set preview_sent = 1, remote_preview = max(remote_preview, ?) '
    'where id = ?',
    [complete ? 1 : 0, photo],
  );

  List<LocalFile> toSend(int limit) => _files(
    'p.announced = 1 and f.error is null and f.uri is not null '
    "and f.received = 0 and p.state <> 'trashed' "
    'and (s.kept_only = 0 or p.verdict = 1) order by s.id, p.name limit ?',
    [limit],
  );

  void received(String file) => _db.execute(
    'update files set received = 1, error = null where id = ?',
    [file],
  );

  void fileFailed(String file, String error) =>
      _db.execute('update files set error = ? where id = ?', [error, file]);

  void rehash(String file) =>
      _db.execute('update files set sha256 = null where id = ?', [file]);

  void retryFailed() => _db.execute('update files set error = null');

  List<({String name, String error})> failedFiles() => [
    for (final r in _db.select(
      'select name, error from files where error is not null order by name',
    ))
      (name: r['name'] as String, error: r['error'] as String),
  ];

  /// Files and bytes this device still has to send.
  ({int files, int bytes}) outstanding() {
    final r = _db
        .select(
          'select count(*) n, coalesce(sum(f.size), 0) b from files f '
          'join photos p on p.id = f.photo_id join shoots s on s.id = p.shoot_id '
          "where f.uri is not null and f.received = 0 and p.state <> 'trashed' "
          'and (s.kept_only = 0 or p.verdict = 1)',
        )
        .first;
    return (files: r['n'] as int, bytes: r['b'] as int);
  }

  /// Photos read from a card on this device: safe ones, and those whose
  /// original is not on the server yet, whatever the reason. One in the trash
  /// is not called safe: it is about to be deleted.
  ({int safe, int onlyOnCard}) cardStatus(String shoot) {
    final r = _db
        .select(
          '''
select coalesce(sum(left_over = 0 and state <> 'trashed'), 0) safe,
  coalesce(sum(left_over > 0), 0) rest from (
  select p.state, sum(f.received = 0) left_over from files f join photos p on p.id = f.photo_id
  where p.shoot_id = ? and f.uri is not null group by p.id)''',
          [shoot],
        )
        .first;
    return (safe: r['safe'] as int, onlyOnCard: r['rest'] as int);
  }

  /// Shoots whose transfer is over but not announced to the user yet.
  List<({String id, String name})> transfersDone() => [
    for (final r in _db.select('''
select id, name from shoots s where safe_notified = 0 and ready = 1
and not exists (select 1 from files f join photos p on p.id = f.photo_id
  where p.shoot_id = s.id and f.uri is not null and f.received = 0
  and p.state <> 'trashed' and (s.kept_only = 0 or p.verdict <> 2))'''))
      (id: r['id'] as String, name: r['name'] as String),
  ];

  void safeNotified(String shoot) =>
      _db.execute('update shoots set safe_notified = 1 where id = ?', [shoot]);

  /// In "kept photos only" mode: the server state to set, per library.
  Map<(String, String), List<String>> statesToSend() {
    final result = <(String, String), List<String>>{};
    for (final r in _db.select(
      '''
select p.id, p.library_id, case p.verdict when 2 then 'not_sent' else 'announced' end wanted
from photos p join shoots s on s.id = p.shoot_id where s.kept_only = 1
and p.announced = 1 and p.state in ('announced', 'not_sent')
and p.state <> case p.verdict when 2 then 'not_sent' else 'announced' end limit 500''',
    )) {
      (result[(r['library_id'] as String, r['wanted'] as String)] ??= []).add(
        r['id'] as String,
      );
    }
    return result;
  }

  void setState(List<String> ids, String state) {
    for (final id in ids) {
      _db.execute('update photos set state = ? where id = ?', [state, id]);
    }
  }

  /// Unsent decisions of one library, as the server expects them.
  (String, List<Map<String, dynamic>>)? pendingDecisions() {
    final rows = _db.select(
      'select * from photos where decision_pending = 1 and announced = 1 '
      'order by library_id limit 500',
    );
    if (rows.isEmpty) return null;
    final library = rows.first['library_id'] as String;
    return (
      library,
      [
        for (final r in rows.where((r) => r['library_id'] == library))
          {
            'photo_id': r['id'],
            'verdict': Verdict.values[r['verdict'] as int].name,
            'stars': r['stars'],
            'color': PhotoColor.values[r['color'] as int].name,
            'decided_at': DateTime.fromMillisecondsSinceEpoch(
              r['decided_at'] as int,
              isUtc: true,
            ).toIso8601String(),
          },
      ],
    );
  }

  /// Unless the photo was decided again while the request was on its way.
  void decisionsSent(List<Map<String, dynamic>> sent) => transaction(() {
    for (final d in sent) {
      _db.execute(
        'update photos set decision_pending = 0 where id = ? and decided_at = ?',
        [
          d['photo_id'],
          DateTime.parse(d['decided_at'] as String).millisecondsSinceEpoch,
        ],
      );
    }
  });

  List<(String, String?)> pendingEdits() => [
    for (final r in _db.select(
      'select id, edit from photos where edit_pending = 1 and announced = 1 limit 50',
    ))
      (r['id'] as String, r['edit'] as String?),
  ];

  void editSent(String photo, String? edit) => _db.execute(
    'update photos set edit_pending = 0 where id = ? and edit is ?',
    [photo, edit],
  );

  // Receiving

  void _ensureShoot(String id, String library) => _db.execute(
    'insert or ignore into shoots (id, library_id, name, shot_on) '
    "values (?, ?, '…', '1970-01-01')",
    [id, library],
  );

  void applyChanges(String library, Map<String, dynamic> page) =>
      transaction(() {
        for (final s in (page['shoots'] as List).cast<Map<String, dynamic>>()) {
          _db.execute(
            'insert into shoots (id, library_id, name, shot_on) values (?, ?, ?, ?) '
            'on conflict (id) do update set name = excluded.name, shot_on = excluded.shot_on',
            [s['id'], library, s['name'], s['shot_on']],
          );
        }
        for (final p in (page['photos'] as List).cast<Map<String, dynamic>>()) {
          _ensureShoot(p['shoot_id'] as String, library);
          _db.execute(
            'insert or ignore into photos (id, library_id, shoot_id, name, announced) '
            'values (?, ?, ?, ?, 1)',
            [p['id'], library, p['shoot_id'], p['name']],
          );
          _applyPhoto(p);
        }
        for (final id in (page['deleted'] as List)) {
          _db.execute('delete from photos where id = ?', [id]);
        }
        _db.execute('update libraries set revision = ? where id = ?', [
          page['revision'],
          library,
        ]);
      });

  void _applyPhoto(Map<String, dynamic> p) {
    final captured = p['captured_at'] as String?;
    _db.execute(
      'update photos set shoot_id = ?, stack_id = ?, name = ?, captured_at = ?, '
      'camera = ?, width = ?, height = ?, state = ?, remote_preview = ?, analysis = ? '
      'where id = ?',
      [
        p['shoot_id'],
        p['stack_id'],
        p['name'],
        captured == null
            ? null
            : DateTime.parse(captured).millisecondsSinceEpoch,
        p['camera'],
        p['width'],
        p['height'],
        p['state'],
        p['has_preview'] == true ? 1 : 0,
        p['analysis'] == null || (p['analysis'] as Map)['source'] != 'server'
            ? null
            : jsonEncode(p['analysis']),
        p['id'],
      ],
    );
    _db.execute(
      'update photos set edit = ? where id = ? and edit_pending = 0',
      [p['edit'] == null ? null : jsonEncode(p['edit']), p['id']],
    );
    if (p['decision'] case final Map<String, dynamic> d) {
      _db.execute(
        'update photos set verdict = ?, stars = ?, color = ?, decided_at = ?, '
        'decision_pending = 0 where id = ? and (decision_pending = 0 or decided_at < ?)',
        [
          Verdict.values.byName(d['verdict'] as String).index,
          d['stars'],
          PhotoColor.values.byName(d['color'] as String).index,
          DateTime.parse(d['decided_at'] as String).millisecondsSinceEpoch,
          p['id'],
          DateTime.parse(d['decided_at'] as String).millisecondsSinceEpoch,
        ],
      );
    }
    for (final f in (p['files'] as List).cast<Map<String, dynamic>>()) {
      if (f['role'] == 'xmp') continue;
      // Our own row, possibly under an identifier the server did not keep.
      final mine = _db.select(
        'select id from files where photo_id = ? and (id = ? or role = ?) '
        'order by id = ? desc limit 1',
        [p['id'], f['id'], f['role'], f['id']],
      ).firstOrNull;
      if (mine == null) {
        _db.execute(
          'insert into files (id, photo_id, role, name, size, received) '
          'values (?, ?, ?, ?, ?, ?)',
          [
            f['id'],
            p['id'],
            f['role'],
            f['name'],
            f['size'],
            f['received'] == true ? 1 : 0,
          ],
        );
      } else {
        _db.execute('update files set id = ?, received = ? where id = ?', [
          f['id'],
          f['received'] == true ? 1 : 0,
          mine['id'],
        ]);
      }
    }
  }
}
