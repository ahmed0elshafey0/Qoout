import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('translation map has no duplicate literal keys', () {
    // A repeated key in a const Dart map is a compilation error, not merely
    // a silently overwritten translation.
    final source = File('lib/app_localizations.dart').readAsStringSync();
    final literalEntry = RegExp(r"^\s*'((?:\\'|[^'])+)':\s*'", multiLine: true);
    final seen = <String>{};
    final duplicates = <String>[];
    for (final match in literalEntry.allMatches(source)) {
      final key = match.group(1)!;
      if (!seen.add(key)) duplicates.add(key);
    }
    expect(seen, isNotEmpty);
    expect(duplicates, isEmpty,
        reason: 'Duplicate keys in const maps break Flutter release builds');
  });
}
