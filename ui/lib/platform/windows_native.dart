import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart' show MethodChannel;

String browserLanguage() => 'en';
bool get browserInputPending => false;
void saveBrowserLanguage(String language) {}
void bindBrowserFieldNames(String? Function() name) {}

Future<bool> openSite(String address) async {
  if (Platform.isMacOS) {
    return await const MethodChannel('mypresenter/desktop').invokeMethod<bool>('website', address) ?? false;
  }
  if (!Platform.isWindows) return false;
  final open = DynamicLibrary.open('shell32.dll').lookupFunction<
      IntPtr Function(IntPtr, Pointer<Utf16>, Pointer<Utf16>, Pointer<Utf16>, Pointer<Utf16>, Int32),
      int Function(int, Pointer<Utf16>, Pointer<Utf16>, Pointer<Utf16>, Pointer<Utf16>, int)>('ShellExecuteW');
  return using((arena) => open(0, nullptr, address.toNativeUtf16(allocator: arena), nullptr, nullptr, 1) > 32);
}

typedef _SpiC = Int32 Function(Uint32 action, Uint32 param, Pointer<Int32> value, Uint32 winIni);
typedef _SpiD = int Function(int action, int param, Pointer<Int32> value, int winIni);

const _spiGetClientAreaAnimation = 0x1042;

/// Windows Settings > Accessibility > Visual effects > "Animation effects" is off. Flutter's Windows
/// embedder passes only High Contrast to the framework (checked in the 3.50.2 engine source,
/// flutter_windows_engine.cc), so the app asks Windows itself. False on other platforms.
bool windowsAnimationsOff() {
  if (!Platform.isWindows) return false;
  final spi = DynamicLibrary.open('user32.dll').lookupFunction<_SpiC, _SpiD>('SystemParametersInfoW');
  return using((arena) {
    final on = arena<Int32>();
    return spi(_spiGetClientAreaAnimation, 0, on, 0) != 0 && on.value == 0;
  });
}

// GetOpenFileNameW's OPENFILENAMEW (commdlg.h), 64-bit layout.
final class _OpenFileName extends Struct {
  @Uint32()
  external int lStructSize;
  external Pointer hwndOwner, hInstance;
  external Pointer<Utf16> lpstrFilter, lpstrCustomFilter;
  @Uint32()
  external int nMaxCustFilter, nFilterIndex;
  external Pointer<Utf16> lpstrFile;
  @Uint32()
  external int nMaxFile;
  external Pointer<Utf16> lpstrFileTitle;
  @Uint32()
  external int nMaxFileTitle;
  external Pointer<Utf16> lpstrInitialDir, lpstrTitle;
  @Uint32()
  external int flags;
  @Uint16()
  external int nFileOffset, nFileExtension;
  external Pointer<Utf16> lpstrDefExt;
  @IntPtr()
  external int lCustData;
  external Pointer lpfnHook;
  external Pointer<Utf16> lpTemplateName;
  external Pointer pvReserved;
  @Uint32()
  external int dwReserved, flagsEx;
}

typedef _OpenC = Int32 Function(Pointer<_OpenFileName>);
typedef _OpenD = int Function(Pointer<_OpenFileName>);

/// Use one filter for the native pickers. Windows expects NUL-separated
/// names and globs. NSOpenPanel receives the equivalent file extensions.
Future<List<String>> _choose(String title, String filter, {bool multiple = false}) async {
  if (Platform.isMacOS) {
    final extensions = filter.split('\u0000')[1].split(';').map((glob) => glob.substring(2)).toList();
    return await const MethodChannel('mypresenter/desktop').invokeListMethod<String>('choose', {
      'title': title, if (!extensions.contains('*')) 'extensions': extensions, 'multiple': multiple,
    }) ?? const [];
  }
  if (!Platform.isWindows) return const [];
  return Isolate.run(() => _pickFiles(title, filter, multiple: multiple));
}

Future<String?> pickPicture(String title) =>
    pickDeckFile(title, filter: 'Pictures\u0000*.png;*.jpg;*.jpeg;*.bmp;*.gif\u0000');

const _mediaFilter = 'Pictures and videos\u0000*.png;*.jpg;*.jpeg;*.bmp;*.gif;*.webp;*.mp4;*.mov;*.m4v;*.wmv;*.avi;*.mkv;*.webm\u0000';

Future<String?> pickMedia(String title) => pickDeckFile(title, filter: _mediaFilter);
Future<List<String>> pickSlidePictures(String title) =>
    _choose(title, 'PNG, JPEG\u0000*.png;*.jpg;*.jpeg\u0000', multiple: true);
Future<List<String>> pickMediaFiles(String title) => _choose(title, _mediaFilter, multiple: true);
/// Songs and Bibles of other programs. OpenSong files have no extension.
Future<List<String>> pickAnyFiles(String title) => _choose(title, '*.*\u0000*.*\u0000', multiple: true);
Future<String?> pickMediaDuringShow(String title) => pickMedia(title);
Future<String?> pickVideo(String title) =>
    pickDeckFile(title, filter: 'Video\u0000*.mp4;*.mov;*.m4v;*.wmv;*.avi;*.mkv;*.webm;*.mpg;*.mpeg\u0000');
Future<String?> pickPlanAttachment(String title) =>
    pickDeckFile(title, filter: 'PDF, PNG, JPG, WebP, MP4\u0000*.pdf;*.png;*.jpg;*.jpeg;*.webp;*.mp4\u0000');
Future<String?> pickDeckFile(String title, {String filter = 'PDF or PowerPoint\u0000*.pdf;*.pptx\u0000'}) async =>
    (await _choose(title, filter)).firstOrNull;

List<String> _pickFiles(String title, String filter, {bool multiple = false}) {
  if (!Platform.isWindows) return const [];
  final open = DynamicLibrary.open('comdlg32.dll').lookupFunction<_OpenC, _OpenD>('GetOpenFileNameW');
  return using((arena) {
    final max = multiple ? 32768 : 1024;
    final file = arena<Uint16>(max).cast<Utf16>();
    final ofn = arena<_OpenFileName>();
    ofn.ref
      ..lStructSize = sizeOf<_OpenFileName>()
      // pairs of name and pattern, NUL-separated, ending in two NULs
      ..lpstrFilter = filter.toNativeUtf16(allocator: arena)
      ..lpstrFile = file
      ..nMaxFile = max
      ..lpstrTitle = title.toNativeUtf16(allocator: arena)
      ..flags = 0x00001000 | 0x00000800 | 0x00080000 | (multiple ? 0x00000200 : 0);
    if (open(ofn) == 0) return const [];
    final first = file.toDartString();
    if (!multiple || ofn.ref.nFileOffset <= first.length) return [first];
    final prefix = first.endsWith('\\') ? first : '$first\\';
    final paths = <String>[];
    final buffer = file.cast<Uint16>();
    for (var i = ofn.ref.nFileOffset; i < max && buffer[i] != 0;) {
      final name = (buffer + i).cast<Utf16>().toDartString();
      paths.add('$prefix$name');
      i += name.length + 1;
    }
    return paths;
  });
}
