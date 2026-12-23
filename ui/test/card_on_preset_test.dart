import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart';
import 'package:mypresenter_ui/editors/look_editor.dart' show cardOver;

/// The core reads the same examples (core/src/presets/card.rs), so the preview shows what the outputs show.
void main() {
  final examples = jsonDecode(File('../contracts/presenter/card-on-preset.json').readAsStringSync()) as List;
  for (final e in examples) {
    test(e['name'], () {
      final preset = LookInfo()..mergeFromProto3Json(e['preset']), before = preset.deepCopy();
      final card = DisplayPreset()..mergeFromProto3Json(e['card']);
      final wanted = LookInfo()..mergeFromProto3Json(e['look']);
      expect(cardOver(preset, card).toProto3Json(), wanted.toProto3Json());
      expect(preset, before, reason: 'the shared preset stays as it is');
    });
  }
}
