import 'dart:io';

import 'fr.dart';

bool _french = false;

/// `en`, `fr`, or null to follow the system.
void setLanguage(String? code) =>
    _french = (code ?? Platform.localeName).toLowerCase().startsWith('fr');

/// Texts are written in English in the code and translated in `fr.dart`.
/// A test checks that none is missing. With `{n}` equal to 1, the singular
/// written under the same text followed by `|1` is used if there is one.
String tr(String text, [Map<String, Object> values = const {}]) {
  final one =
      values['n'] == 1 || (!values.containsKey('n') && values['i'] == 1);
  var result = _french
      ? (one ? french['$text|1'] : null) ?? french[text] ?? text
      : (one ? englishOne[text] : null) ?? text;
  values.forEach(
    (key, value) => result = result.replaceAll('{$key}', '$value'),
  );
  return result;
}

/// English singulars.
const englishOne = {
  '{n} photos': '{n} photo',
  '{n} photos still to sort': '{n} photo still to sort',
  'Sort {n} photos': 'Sort {n} photo',
  '{n} files left to send': '{n} file left to send',
  '{n} files could not be sent.': '{n} file could not be sent.',
  '{n} JPEG files saved.': '{n} JPEG file saved.',
  'Move {n} photos to the trash?': 'Move {n} photo to the trash?',
  '{n} photos moved to the trash.': '{n} photo moved to the trash.',
  '{n} photos restored.': '{n} photo restored.',
  '{n} stars': '{n} star',
  '{n} photos sorted': '{n} photo sorted',
  '{n} photos to sort': '{n} photo to sort',
  'Import {n} photos': 'Import {n} photo',
  '{n} files already imported, skipped.': '{n} file already imported, skipped.',
  'Sending {n} files, {size}': 'Sending {n} file, {size}',
  'Export {n} photos as JPEG': 'Export {n} photo as JPEG',
  '{n} photos, restorable for {days} days.':
      '{n} photo, restorable for {days} days.',
  'All {n} photos are safe on the server. You can format the card.':
      'The photo is safe on the server. You can format the card.',
  '{n} shoots found': '{n} shoot found',
};

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', //
  'August', 'September', 'October', 'November', 'December',
];
const _mois = [
  'janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', //
  'août', 'septembre', 'octobre', 'novembre', 'décembre',
];

/// `2026-12-29` as `29 December 2026`.
String longDate(String iso) {
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  final day = _french && d.day == 1 ? '1er' : '${d.day}';
  return '$day ${(_french ? _mois : _months)[d.month - 1]} ${d.year}';
}

String shortDay(DateTime d) => longDate(d.toIso8601String().substring(0, 10));

String hour(DateTime d) =>
    '${'${d.hour}'.padLeft(2, '0')}:${'${d.minute}'.padLeft(2, '0')}';

String bytes(int n) {
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  const unites = ['o', 'Ko', 'Mo', 'Go', 'To'];
  var value = n.toDouble(), i = 0;
  while (value >= 1000 && i < 4) {
    value /= 1000;
    i++;
  }
  final number = value.toStringAsFixed(value < 10 && i > 1 ? 1 : 0);
  return '${_french ? number.replaceAll('.', ',') : number} '
      '${(_french ? unites : units)[i]}';
}
