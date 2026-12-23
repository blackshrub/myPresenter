// Every button says what a press does before anyone presses it (owner, 18 December 2026; docs/ui/copy.md#tooltips).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every button has a tooltip that says what happens', () {
    final en = jsonDecode(File('lib/l10n/app_en.arb').readAsStringSync()) as Map<String, dynamic>;
    final found = <String>[];
    final files = Directory('lib').listSync(recursive: true).whereType<File>().where((f) =>
        f.path.endsWith('.dart') && !f.path.endsWith('.g.dart') && !f.path.contains('/l10n/') && !f.path.contains('/api/'));
    for (final file in files) {
      final src = file.readAsStringSync();
      for (final m in RegExp(r'\bMpButton(?:\.\w+)?\((?!\{)').allMatches(src)) {
        var i = m.end, depth = 1;
        while (depth > 0 && i < src.length) {
          final c = src[i++];
          if ('([{'.contains(c)) depth++;
          if (')]}'.contains(c)) depth--;
        }
        final call = src.substring(m.start, i);
        final where = '${file.path}:${'\n'.allMatches(src.substring(0, m.start)).length + 1}';
        final tip = RegExp(r'\btooltip:\s*([^,\n]+)').firstMatch(call);
        if (tip == null) {
          found.add('$where has no tooltip');
          continue;
        }
        // A tooltip from one string must be a sentence: the name alone does not say what happens.
        final keys = [for (final k in RegExp(r'\bs\.(\w+)').allMatches(tip[1]!)) k[1]!];
        final text = keys.length == 1 ? en[keys.single] : null;
        if (text is String && !text.contains('.')) found.add('$where only names the action: "$text"');
      }
    }
    expect(found, isEmpty, reason: 'Write "Name. What happens. Undo." (docs/ui/copy.md#tooltips):\n${found.join('\n')}');
  });
}
