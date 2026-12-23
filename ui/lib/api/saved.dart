import 'package:protobuf/protobuf.dart' show GeneratedMessage;

import 'pb/optional_fields.dart';

/// After a lost reply compare what the booth can store. Rust omits implicit
/// proto3 defaults. An explicit mute (volume = 0) and an unset volume must
/// still differ. A wire round trip also rounds layout coordinates to float32.
bool sameSavedValue(GeneratedMessage draft, GeneratedMessage saved) {
  if (draft == saved) return true;
  if (draft.runtimeType != saved.runtimeType) return false;
  GeneratedMessage normalized(GeneratedMessage message) {
    final copy = message.createEmptyInstance()..mergeFromBuffer(message.writeToBuffer());
    _omitDefaults(copy);
    return copy;
  }
  return normalized(draft) == normalized(saved);
}

void _omitDefaults(GeneratedMessage message) {
  final optional = optionalFields[message.runtimeType];
  for (final tag in message.info_.fieldInfo.keys) {
    final value = message.getFieldOrNull(tag);
    if (value == null) continue;
    if (value is GeneratedMessage) {
      _omitDefaults(value);
    } else if (value is List) {
      for (final child in value.whereType<GeneratedMessage>()) {
        _omitDefaults(child);
      }
    } else if (optional?.contains(tag) != true && !message.info_.oneofs.containsKey(tag) &&
        value == message.getDefaultForField(tag)) {
      message.clearField(tag);
    }
  }
}
