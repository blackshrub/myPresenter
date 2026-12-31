// Reads the core's preview frames straight from shared memory, as the Windows runner's
// PreviewTextures does (layout: SetPreviews in api/proto/mypresenter/api/v1/api.proto). Tests only:
// in the app no pixel passes through Dart.
import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:flutter_test/flutter_test.dart' show addTearDown;
import 'package:mypresenter_ui/api/client.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart';

/// SetPreviews replaces every monitor on its connection. A retry by the
/// operator window must never replace the test's independent frame readers.
Future<CoreClient> previewReader(Uri uri) async {
  final ready = Completer<void>();
  final reader = CoreClient(uri, onSnapshot: (_) {
    if (!ready.isCompleted) ready.complete();
  });
  addTearDown(reader.close);
  await reader.start();
  await ready.future.timeout(const Duration(seconds: 10));
  return reader;
}

class ShmPreview {
  ShmPreview._(this.info, this._read, this._close);

  /// A Linux memfd, a POSIX object on macOS, a named file mapping on Windows.
  factory ShmPreview.open(PreviewInfo info) {
    if (Platform.isMacOS) {
      final libc = DynamicLibrary.process();
      final open = libc.lookupFunction<Int32 Function(Pointer<Utf8>, Int32), int Function(Pointer<Utf8>, int)>('shm_open');
      final map = libc.lookupFunction<
        Pointer<Uint8> Function(Pointer<Void>, Size, Int32, Int32, Int32, Int64),
        Pointer<Uint8> Function(Pointer<Void>, int, int, int, int, int)
      >('mmap');
      final unmap = libc.lookupFunction<Int32 Function(Pointer<Uint8>, Size), int Function(Pointer<Uint8>, int)>('munmap');
      final close = libc.lookupFunction<Int32 Function(Int32), int Function(int)>('close');
      final fd = using((arena) => open(info.name.toNativeUtf8(allocator: arena), 0));
      if (fd < 0) throw StateError('no preview ${info.name}');
      final size = info.headerBytes + info.stride * info.height * info.slots;
      final view = map(nullptr, size, 1, 1, fd, 0); // PROT_READ, MAP_SHARED
      close(fd);
      if (view == Pointer<Uint8>.fromAddress(-1)) throw StateError('cannot map ${info.name}');
      return ShmPreview._(info, (at, n) => Uint8List.fromList((view + at).asTypedList(n)), () => unmap(view, size));
    }
    if (!Platform.isWindows) {
      final f = File(info.name).openSync();
      return ShmPreview._(info, (at, n) {
        f.setPositionSync(at);
        return f.readSync(n);
      }, f.closeSync);
    }
    final k32 = DynamicLibrary.open('kernel32.dll');
    final open = k32
        .lookupFunction<IntPtr Function(Uint32, Int32, Pointer<Utf16>), int Function(int, int, Pointer<Utf16>)>(
          'OpenFileMappingW',
        );
    final map = k32
        .lookupFunction<
          Pointer<Uint8> Function(IntPtr, Uint32, Uint32, Uint32, IntPtr),
          Pointer<Uint8> Function(int, int, int, int, int)
        >('MapViewOfFile');
    final unmap = k32.lookupFunction<Int32 Function(Pointer<Uint8>), int Function(Pointer<Uint8>)>('UnmapViewOfFile');
    final close = k32.lookupFunction<Int32 Function(IntPtr), int Function(int)>('CloseHandle');
    const fileMapRead = 4;
    final name = info.name.toNativeUtf16();
    final h = open(fileMapRead, 0, name);
    calloc.free(name);
    if (h == 0) throw StateError('no preview ${info.name}');
    final view = map(h, fileMapRead, 0, 0, 0);
    if (view == nullptr) throw StateError('cannot map ${info.name}');
    return ShmPreview._(info, (at, n) => Uint8List.fromList((view + at).asTypedList(n)), () {
      unmap(view);
      close(h);
    });
  }

  final PreviewInfo info;
  final Uint8List Function(int at, int n) _read;
  final void Function() _close;

  int get sequence => ByteData.sublistView(_read(32, 8)).getUint64(0, Endian.little);

  /// The newest whole frame as packed RGBA rows, or null before the first one.
  Uint8List? latest() {
    final (w, h, stride, slots) = (info.width, info.height, info.stride, info.slots);
    while (true) {
      final s = sequence;
      if (s == 0) return null;
      final slot = _read(info.headerBytes + ((s - 1) % slots) * stride * h, stride * h);
      if (sequence - s < slots - 1) {
        final out = Uint8List(w * h * 4);
        for (var y = 0; y < h; y++) {
          out.setRange(y * w * 4, (y + 1) * w * 4, slot, y * stride);
        }
        return out;
      }
    }
  }

  void close() => _close();
}

/// Mean absolute difference per byte of two frames of the same size, 0 to 255.
double frameDiff(Uint8List a, Uint8List b) {
  var sum = 0;
  for (var i = 0; i < a.length; i++) {
    sum += (a[i] - b[i]).abs();
  }
  return sum / a.length;
}
