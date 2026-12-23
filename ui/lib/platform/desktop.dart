import 'package:web_socket/web_socket.dart';

import 'desktop_web.dart' if (dart.library.io) 'desktop_native.dart' as platform;

/// Process ownership is independent of the shared WebSocket protocol and UI.
abstract interface class DesktopCore {
  static DesktopCore? installed() => platform.installed();
  Future<WebSocket> connect(Uri uri);
  bool accepts(String session);
  Future<void> reveal();
  Future<void> updating();
  Future<bool> stop(String session);
}
