import 'dart:convert';

import 'edit_math.dart';

enum Verdict { undecided, keep, reject }

enum PhotoColor { none, red, yellow, green, blue, purple }

class Decision {
  const Decision({
    this.verdict = Verdict.undecided,
    this.stars = 0,
    this.color = PhotoColor.none,
  });

  final Verdict verdict;
  final int stars;
  final PhotoColor color;

  /// Giving a star to an undecided photo keeps it.
  Decision withStars(int value) => Decision(
    verdict: value > 0 && verdict == Verdict.undecided ? Verdict.keep : verdict,
    stars: value,
    color: color,
  );

  Decision withVerdict(Verdict value) =>
      Decision(verdict: value, stars: stars, color: color);

  Decision withColor(PhotoColor value) =>
      Decision(verdict: verdict, stars: stars, color: value);

  @override
  bool operator ==(Object other) =>
      other is Decision &&
      other.verdict == verdict &&
      other.stars == stars &&
      other.color == color;

  @override
  int get hashCode => Object.hash(verdict, stars, color);
}

class Library {
  Library(this.json);

  final Map<String, dynamic> json;

  String get id => json['id'] as String;
  String get name => json['name'] as String;
  bool get isManaged => json['kind'] == 'managed';
  bool get canSort => json['role'] != 'viewer';
  bool get isOwner => json['role'] == 'owner';
  bool get canWriteXmp => json['can_write_xmp'] == true;
  bool get canDelete => json['can_delete'] == true;
  bool get hasImmich => json['immich'] == true;
  int get trashDays => json['trash_days'] as int? ?? 30;
}

class Shoot {
  Shoot({
    required this.id,
    required this.libraryId,
    required this.name,
    required this.shotOn,
    required this.keptOnly,
    this.total = 0,
    this.kept = 0,
    this.rejected = 0,
    this.waiting = 0,
    this.coverId,
  });

  final String id, libraryId, name, shotOn;

  /// Send only the originals of kept photos.
  final bool keptOnly;
  final int total, kept, rejected;

  /// Originals this device still has to send.
  final int waiting;
  final String? coverId;

  int get undecided => total - kept - rejected;
}

class Photo {
  Photo({
    required this.id,
    required this.libraryId,
    required this.shootId,
    required this.stackId,
    required this.name,
    required this.capturedAt,
    required this.camera,
    required this.state,
    required this.hasRemotePreview,
    required this.localPreview,
    required this.sourceUri,
    required this.decision,
    required this.decidedAt,
    required this.edit,
    required this.sharpness,
    required this.reasons,
    required this.serverAnalysis,
    required this.suggestedBest,
    this.width = 0,
    this.height = 0,
  });

  final String id, libraryId, shootId, name, camera;
  final String? stackId;

  /// Camera wall clock, stored as UTC.
  final DateTime? capturedAt;

  /// `announced`, `not_sent`, `received` or `trashed`.
  final String state;
  final bool hasRemotePreview;
  final LocalPreview localPreview;

  /// Where this device can read the original, if it can.
  final String? sourceUri;
  final Decision decision;
  final int decidedAt;
  final EditSettings edit;
  final double? sharpness;
  final List<String> reasons;
  final bool serverAnalysis, suggestedBest;
  final int width, height;

  bool get isRaw => roleOf(name) == 'raw';
}

enum LocalPreview { pending, ready, failed }

const _extensions = {
  'raw': '3fr arw cr2 cr3 crw dng erf fff iiq kdc mef mos mrw nef nrw orf pef raf raw rw2 rwl sr2 srf srw x3f',
  'jpeg': 'jpg jpeg',
  'heic': 'heic heif hif',
};

/// `raw`, `jpeg`, `heic`, or null for anything else.
String? roleOf(String name) {
  final dot = name.lastIndexOf('.');
  if (dot < 0) return null;
  final extension = name.substring(dot + 1).toLowerCase();
  for (final MapEntry(:key, :value) in _extensions.entries) {
    if (value.split(' ').contains(extension)) return key;
  }
  return null;
}

List<String> decodeReasons(String? json) =>
    json == null ? const [] : (jsonDecode(json) as List).cast<String>();
