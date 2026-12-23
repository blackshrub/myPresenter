import 'dart:io';

/// The same per-user directory as core::settings::data_dir().
String? get boothFolder {
  final env = Platform.environment;
  if (Platform.isMacOS) {
    final test = env['MYPRESENTER_TEST_PROFILE'];
    if (test != null && test.startsWith('/')) return test;
    return '${env['HOME']!}/Library/Application Support/myPresenter';
  }
  final home = env['LOCALAPPDATA'];
  return Platform.isWindows && home != null && home.isNotEmpty ? '$home/myPresenter' : null;
}
