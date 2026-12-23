import 'dart:io';

import 'profile.dart';

void forget(String Function(String saved) withoutDrafts) {}

({String? Function() read, void Function(String) write, Future<void> Function() drain, void Function() Function(void Function()) listen})? storage(void Function() onError) {
  final base = boothFolder;
  if (base == null) return null;
  final folder = Directory(base)..createSync(recursive: true);
  final file = File('${folder.path}/editor-v1.json');
  final tmp = File('${file.path}.$pid.tmp');
  Future<void>? pending;
  String? latest;
  Future<void> save() async {
    // Keep only the newest edit while a previous write is in flight.
    while (latest != null) {
      final bytes = latest!;
      latest = null;
      try {
        if (bytes.isEmpty) {
          if (await file.exists()) await file.delete();
        } else {
          await tmp.writeAsString(bytes);
          await tmp.rename(file.path);
        }
      } on FileSystemException {
        onError();
      }
    }
    pending = null;
  }
  return (
    read: () => file.existsSync() && file.lengthSync() <= 4 * 1024 * 1024 ? file.readAsStringSync() : null,
    write: (bytes) {
      latest = bytes;
      pending ??= save();
    },
    drain: () => pending ?? Future.value(),
    listen: (_) => () {},
  );
}
