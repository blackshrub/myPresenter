import 'dart:io';

import 'package:flutter/services.dart';

class MonitorWindow {
  static const _channel = MethodChannel('mypresenter/preview');
  static bool get supported => Platform.isWindows || Platform.isMacOS;

  Future<bool> open(String title, String full, String pin, String exit) async =>
      await _channel.invokeMethod<bool>('popout', ['open', -1, title, false, full, pin]) ?? false;
  DateTime? lastFrame;

  Future<bool> update(int? texture, String title, bool hidden) async {
    final ms = await _channel.invokeMethod<int>('popout', ['update', texture ?? -1, title, hidden]) ?? -1;
    lastFrame = ms > 0 ? DateTime.fromMillisecondsSinceEpoch(ms) : null;
    return ms >= 0;
  }

  void frame(Uint8List jpeg) {}
  void close() => _channel.invokeMethod<bool>('popout', ['close', -1, '', false]).ignore();
}
