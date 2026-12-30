import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:marawder/core/fr.dart';
import 'package:marawder/core/i18n.dart';

void main() {
  // Every quoted text that looks like a sentence must be translated, whether
  // it is given to tr() directly or through a switch.
  test('no text is missing from the French interface', () {
    final missing = <String>{};
    void check(String source) {
      final text = source.replaceAll(r'\n', '\n');
      if (!french.containsKey(text)) missing.add(text);
    }

    final literal = RegExp(r"""tr\(\s*'((?:[^'\\]|\\.)+)'""");
    final branch = RegExp(r"""=>\s*'([A-Za-z][^'\n]*)'\s*,""");
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final code = f.readAsStringSync();
      for (final m in literal.allMatches(code)) {
        check(m[1]!);
      }
      if (!f.path.contains('/ui/')) continue;
      for (final block in RegExp(
        r'tr\(\s*switch[\s\S]*?\n\}?\s*\}\)',
      ).allMatches(code)) {
        for (final m in branch.allMatches(block[0]!)) {
          check(m[1]!);
        }
      }
    }
    expect(missing, isEmpty);
  });

  test('translations keep every placeholder', () {
    final holes = RegExp(r'\{\w+\}');
    Set<String?> of(String s) => holes.allMatches(s).map((m) => m[0]).toSet();
    for (final MapEntry(:key, :value) in french.entries) {
      final original = key.replaceAll('|1', '');
      expect(of(original).containsAll(of(value)), isTrue, reason: key);
      if (!key.endsWith('|1')) expect(of(value), of(original), reason: key);
    }
  });

  test('plurals, dates and sizes', () {
    setLanguage('fr');
    expect(tr('{n} photos', {'n': 1}), '1 photo');
    expect(longDate('2026-08-01'), '1er août 2026');
    expect(bytes(2500000000), '2,5 Go');
    setLanguage('en');
    expect(tr('Sort {n} photos', {'n': 1}), 'Sort 1 photo');
    expect(bytes(900), '900 B');
  });
}
