import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../tool/gen_tokens.dart' as gen;

// The Dart tokens are generated from the prototype's tokens.css, which docs/ui/tools/check-tokens.mjs
// measures for contrast. This fails when one changes without the other: run dart run tool/gen_tokens.dart.
void main() {
  test('tokens.g.dart matches docs/ui/prototype/tokens.css', () {
    String norm(String s) => s.replaceAll(RegExp(r'[\s,]'), '');
    final css = File('../docs/ui/prototype/tokens.css').readAsStringSync();
    expect(norm(File('lib/design/tokens.g.dart').readAsStringSync()), norm(gen.generate(css)));
  });
}
