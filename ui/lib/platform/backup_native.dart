import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

import 'package:flutter/services.dart' show MethodChannel;

import 'backup.dart';
import 'profile.dart';

BackupPort? open() {
  final home = boothFolder;
  if (home == null || !Platform.isMacOS && Platform.environment['MP_BOOTH_SYNC'] != '1') return null;
  return _Local('$home/sync');
}

class _Local implements BackupPort {
  _Local(this.path);
  final String path;

  @override
  String? read(String name) {
    try {
      final file = File('$path/$name');
      if (name == 'heartbeat') {
        return DateTime.now().difference(file.lastModifiedSync()).inSeconds < 30 ? 'on' : null;
      }
      if (file.existsSync() && file.lengthSync() <= 65536) return file.readAsStringSync();
    } on FileSystemException {
      // The service may have just removed a transient file.
    }
    return null;
  }

  @override
  void write(String name, String? contents) {
    final file = File('$path/$name');
    if (contents == null) {
      if (file.existsSync()) file.deleteSync();
      return;
    }
    file.parent.createSync(recursive: true);
    final temp = File('$path/.$name.$pid.tmp');
    temp.writeAsStringSync(contents, flush: true);
    temp.renameSync(file.path);
  }

  @override
  Future<String?> folder(String title) async {
    if (Platform.isMacOS) {
      final paths = await const MethodChannel('mypresenter/desktop')
          .invokeListMethod<String>('choose', {'title': title, 'folder': true});
      return paths?.firstOrNull;
    }
    return _browse(title);
  }

  String? _browse(String title) => using((arena) {
    final shell = DynamicLibrary.open('shell32.dll');
    final browse = shell.lookupFunction<Pointer Function(Pointer<_BrowseInfo>), Pointer Function(Pointer<_BrowseInfo>)>(
      'SHBrowseForFolderW',
    );
    final pathOf = shell.lookupFunction<Int32 Function(Pointer, Pointer<Utf16>), int Function(Pointer, Pointer<Utf16>)>(
      'SHGetPathFromIDListW',
    );
    final free = DynamicLibrary.open('ole32.dll')
        .lookupFunction<Void Function(Pointer), void Function(Pointer)>('CoTaskMemFree');
    final info = arena<_BrowseInfo>();
    final path = arena<Uint16>(260).cast<Utf16>();
    info.ref
      ..owner = DynamicLibrary.open('user32.dll')
          .lookupFunction<Pointer Function(), Pointer Function()>('GetActiveWindow')()
      ..title = title.toNativeUtf16(allocator: arena)
      ..display = arena<Uint16>(260).cast<Utf16>()
      ..flags = 0x51;
    final item = browse(info);
    if (item == nullptr) return null;
    try {
      return pathOf(item, path) == 0 ? null : path.toDartString();
    } finally {
      free(item);
    }
  });
}

final class _BrowseInfo extends Struct {
  external Pointer owner, root;
  external Pointer<Utf16> display, title;
  @Uint32()
  external int flags;
  external Pointer callback;
  @IntPtr()
  external int param;
  @Int32()
  external int image;
}
