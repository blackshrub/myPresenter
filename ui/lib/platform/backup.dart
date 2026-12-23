import 'dart:async';

import 'backup_native.dart' if (dart.library.js_interop) 'backup_web.dart' as platform;

/// Only the installed launcher can request a transfer. Web operators receive
/// the public progress report and have no access to codes or disk paths.
abstract interface class BackupPort {
  String? read(String name);
  void write(String name, String? contents);
  FutureOr<String?> folder(String title);
}

BackupPort? backupPort = platform.open();
