import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:protobuf/protobuf.dart';

import 'recovery_native.dart' if (dart.library.js_interop) 'recovery_web.dart' as platform;

typedef DraftData = Map<String, dynamic>;

/// Only the active editor on this device. This never sends a command or stores a
/// passcode, gateway cookie, live cue, file contents or pending command queue.
class EditRecovery {
  EditRecovery(this._write, {String? initial}) {
    if (initial == null || initial.length > limit) return;
    try {
      final saved = jsonDecode(initial) as DraftData;
      _lastRundown = saved['rundown'] as String?;
      _practiced = saved['practiced'] == true;
      if (saved['v'] == 1 && (saved['expires'] as int) > DateTime.now().millisecondsSinceEpoch) {
        _values.addAll(saved['editor'] as DraftData);
      }
    } catch (_) {
      // An obsolete snapshot must never prevent the operator from opening Live.
    }
  }

  static const limit = 1024 * 1024;
  final void Function(String bytes) _write;
  final _values = <String, dynamic>{};
  String? _lastRundown;
  bool _practiced = false;
  Timer? _timer;
  VoidCallback? _stop;
  Future<void> Function()? _drain;
  bool _closed = false;
  final available = ValueNotifier(true);

  static EditRecovery? open() {
    try {
      late final EditRecovery cache;
      final storage = platform.storage(() {
        if (!cache._closed) cache.available.value = false;
      });
      if (storage == null) return null;
      final initial = storage.read();
      cache = EditRecovery(storage.write, initial: initial);
      cache._drain = storage.drain;
      if (initial != null && cache._values.isEmpty) storage.write(cache._pack(const {}));
      cache._stop = storage.listen(cache.flush);
      return cache;
    } catch (_) {
      return null;
    }
  }

  /// Signing out removes the drafts. The last rundown is only an id and stays.
  static void forgetBrowser() => platform.forget((saved) => EditRecovery((_) {}, initial: saved)._pack(const {}));

  /// The rundown opened last on this computer or in this browser. It does not
  /// expire with the drafts, as many churches open the app once a week.
  String? get lastRundown => _lastRundown;
  set lastRundown(String? id) {
    if (_closed || id == _lastRundown) return;
    _lastRundown = id;
    _schedule();
    flush(); // one click, and the app can close right after it
  }

  /// The practice was finished or hidden on this computer or in this browser. Live no longer offers it.
  bool get practiced => _practiced;
  void rememberPracticed() {
    if (_closed || _practiced) return;
    _practiced = true;
    _schedule();
    flush();
  }

  DraftData? read(String key) {
    final v = _values[key];
    return v is DraftData ? v : null;
  }

  void set(String key, DraftData? value) {
    if (_closed) return;
    if (value == null) {
      if (_values.remove(key) == null) return;
    } else {
      _values[key] = value;
    }
    _schedule();
  }

  // A trailing write is bounded even during continuous typing or scrubbing.
  void _schedule() => _timer ??= Timer(const Duration(milliseconds: 350), flush);

  /// Empty when there is nothing to keep.
  String _pack(DraftData editor) => editor.isEmpty && _lastRundown == null && !_practiced ? '' : jsonEncode({
    'v': 1,
    'rundown': ?_lastRundown,
    if (_practiced) 'practiced': true,
    'expires': DateTime.now().add(const Duration(days: 3)).millisecondsSinceEpoch,
    'editor': editor,
  }, toEncodable: (v) => base64Encode((v as GeneratedMessage).writeToBuffer()));

  void flush() {
    if (_closed || _timer == null) return;
    _timer!.cancel();
    _timer = null;
    try {
      final bytes = _pack(_values);
      if (bytes.length > limit || (bytes.length > limit ~/ 3 && utf8.encode(bytes).length > limit)) {
        _write(_pack(const {}));
        available.value = false;
        return;
      }
      _write(bytes);
      available.value = true;
    } catch (_) {
      available.value = false;
    }
  }

  Future<void> finish() async {
    flush();
    // A stalled drive must not prevent Windows from closing the app.
    await _drain?.call().timeout(const Duration(seconds: 2), onTimeout: () {});
  }

  void dispose() {
    _stop?.call();
    flush();
    _closed = true;
    available.dispose();
  }
}

T? readDraftMessage<T extends GeneratedMessage>(Object? data, T Function(List<int>) decode) {
  if (data is T) return data;
  if (data is! String) return null;
  try {
    return decode(base64Decode(data));
  } catch (_) {
    return null;
  }
}

double draftOffset(Object? value) => value is num && value.isFinite && value > 0 ? value.toDouble() : 0;

DraftData draftField(TextEditingController field) => {
  'text': field.text,
  'start': field.selection.baseOffset,
  'end': field.selection.extentOffset,
};

TextEditingValue? readDraftField(Object? value) {
  if (value is! DraftData || value['text'] is! String) return null;
  final text = value['text'] as String;
  int offset(String key) => value[key] is int ? (value[key] as int).clamp(0, text.length) : text.length;
  return TextEditingValue(
    text: text,
    selection: TextSelection(baseOffset: offset('start'), extentOffset: offset('end')),
  );
}
