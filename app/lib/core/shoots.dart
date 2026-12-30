import 'package:path/path.dart' as path;

import 'models.dart';
import 'source.dart';
import 'store.dart';

/// A photo found on a card: its RAW file, and its JPEG if there is one.
class FoundPhoto {
  FoundPhoto(this.files);

  final List<SourceFile> files;

  DateTime get time => files.first.modified;
  int get bytes => files.fold(0, (sum, f) => sum + f.size);

  NewPhoto toNew() => (
    name: files.first.name,
    files: [
      for (final f in files)
        (
          role: roleOf(f.name)!,
          name: f.name,
          size: f.size,
          uri: f.uri,
          sourceKey: sourceKey(f),
        ),
    ],
  );
}

/// Recognizes a file already imported, even if the card's address changed.
String sourceKey(SourceFile f) =>
    '${f.name}|${f.size}|${f.modified.millisecondsSinceEpoch}';

/// Pairs the files of each shot, oldest first.
List<FoundPhoto> pairFiles(List<SourceFile> files) {
  const order = {'raw': 0, 'heic': 1, 'jpeg': 2};
  final groups = <String, List<SourceFile>>{};
  for (final f in files) {
    if (f.size == 0) continue;
    final stem = path.basenameWithoutExtension(f.name).toLowerCase();
    (groups['${f.folder}/$stem'] ??= []).add(f);
  }
  final photos = <FoundPhoto>[];
  for (final group in groups.values) {
    group.sort(
      (a, b) => order[roleOf(a.name)]!.compareTo(order[roleOf(b.name)]!),
    );
    // One file per kind: IMG_1.jpg and IMG_1.jpeg are two photos.
    final roles = <String>{};
    final kept = group.where((f) => roles.add(roleOf(f.name)!)).toList();
    photos.add(FoundPhoto(kept));
    photos.addAll([
      for (final f in group)
        if (!kept.contains(f)) FoundPhoto([f]),
    ]);
  }
  photos.sort((a, b) {
    final byTime = a.time.compareTo(b.time);
    return byTime != 0
        ? byTime
        : a.files.first.name.compareTo(b.files.first.name);
  });
  return photos;
}

class ProposedShoot {
  ProposedShoot(this.photos);

  List<FoundPhoto> photos;
  String name = '';
  bool selected = true;

  DateTime get start => photos.first.time;
  DateTime get end => photos.last.time;
  int get bytes => photos.fold(0, (sum, p) => sum + p.bytes);
}

/// A long pause between two shots starts a new shoot.
List<ProposedShoot> proposeShoots(List<FoundPhoto> photos, Duration pause) {
  final shoots = <ProposedShoot>[];
  for (final p in photos) {
    if (shoots.isEmpty || p.time.difference(shoots.last.end) > pause) {
      shoots.add(ProposedShoot([p]));
    } else {
      shoots.last.photos.add(p);
    }
  }
  return shoots;
}
