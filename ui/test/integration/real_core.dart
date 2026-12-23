// Starts the core under test with silent local settings: sound goes nowhere (audio.output ""), the API
// listens on 127.0.0.1 only and no window opens (no --displays). It reads MYPRESENTER_CORE,
// MYPRESENTER_LIBRARY and MYPRESENTER_BIBLES (default: the repo's data/bibles) and is killed when the
// test ends. Supervised runs must exit normally when the operator window closes.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/state/show.dart' show Air, Target;

extension ConfirmedTarget on Target {
  bool shownBy(Air air) {
    if (item != null && item != air.item) return false;
    return presentationId.isEmpty
        ? item != null
        : presentationId == air.presentationId && index == air.slide;
  }
}

/// The environment, plus `--dart-define`s for runs where it may not reach the app (flutter test -d windows).
final env = {
  ...Platform.environment,
  for (final (k, v) in [
    ('MYPRESENTER_CORE', const String.fromEnvironment('MYPRESENTER_CORE')),
    ('MYPRESENTER_LIBRARY', const String.fromEnvironment('MYPRESENTER_LIBRARY')),
    ('MYPRESENTER_SHOT', const String.fromEnvironment('MYPRESENTER_SHOT')),
  ])
    if (v.isNotEmpty) k: v,
};

/// Skip reason for tests that need a core, or null when one is set up.
final String? noCore = env['MYPRESENTER_CORE'] == null || env['MYPRESENTER_LIBRARY'] == null
    ? 'set MYPRESENTER_CORE and MYPRESENTER_LIBRARY to run against the real core'
    : null;

/// The core's API port. [library] replaces MYPRESENTER_LIBRARY (a test's own fixture); [environment]
/// adds to the core's environment (the help tests point it at a fake model server).
Future<int> startCore({String? library, Map<String, String> environment = const {}}) async =>
    (await runCore(library: library, environment: environment)).port;

/// Let the real review worker run its spelling rules on the isolated test
/// network. An empty catalog response supplies no suggested wording.
Future<int> startCoreWithLyricCatalog({String? library}) async {
  final catalog = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => catalog.close(force: true));
  catalog.listen((request) {
    request.response
      ..headers.contentType = ContentType.json
      ..write('{"results":[]}')
      ..close();
  });
  return startCore(library: library, environment: {'MP_LYRIC_SEARCH': 'http://127.0.0.1:${catalog.port}'});
}

/// A core under test: its API port, the folder with its settings.json, the process, and every line
/// it printed so far.
typedef CoreRun = ({int port, Directory dir, Process process, List<String> lines});

/// Starts a core with its settings in [dir] (a new temporary folder, removed when the test ends, when
/// null). [settings] is written to settings.json first unless [write] is false: on a new computer the
/// core writes the file itself, and a restart keeps the one there. Its API listens on a port of its own
/// choosing either way. With [store] the library is a store in [dir] (library.db), filled first from
/// the ProPresenter folder [store] names when it is not empty, instead of a library file.
Future<CoreRun> runCore({
  String? library,
  Directory? dir,
  Map<String, Object?>? settings,
  bool write = true,
  bool supervised = false,
  Map<String, String> environment = const {},
  String? store,
}) async {
  final own = dir == null;
  dir ??= Directory.systemTemp.createTempSync('mp-ui-it');
  // Port 0: the core takes a free port and names it in its "api:" line. A port found free here first
  // was handed to two tests running side by side, and the second core could not listen.
  if (write) {
    File('${dir.path}/settings.json').writeAsStringSync(
      jsonEncode(
        settings ??
            {
              'api': {'listen': '127.0.0.1:0'},
              'audio': {'output': ''},
            },
      ),
    );
  }
  final core = await Process.start(
    env['MYPRESENTER_CORE']!,
    [
      '--settings', '${dir.path}/settings.json', //
      if (store == null) ...['--library', library ?? env['MYPRESENTER_LIBRARY']!] //
      else ...['--store', '${dir.path}/library.db', '--backup-dir', '${dir.path}/backups', if (store.isNotEmpty) ...['--import', store]],
      '--seconds', '0',
      if (supervised) '--supervised',
      '--api', '127.0.0.1:0',
      '--bibles', env['MYPRESENTER_BIBLES'] ?? '${Directory.current.parent.path}/data/bibles',
      '--imports', '${dir.path}/imports', // imported decks' pictures stay in the test's folder
    ],
    environment: {
      'WGPU_BACKEND': env['WGPU_BACKEND'] ?? (Platform.isMacOS ? 'metal' : 'vulkan'),
      if (Platform.isMacOS) ...{
        'MYPRESENTER_TEST_PROFILE': dir.absolute.path,
        'ANTHROPIC_API_KEY': '',
        'OBS_WEBSOCKET_PASSWORD': '',
      },
      ...environment,
    },
  );
  final ready = Completer<int>();
  final lines = <String>[];
  core.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen((l) {
    lines.add(l);
    final port = RegExp(r'^api: ws://127\.0\.0\.1:(\d+)/').firstMatch(l)?.group(1);
    if (port != null && !ready.isCompleted) ready.complete(int.parse(port));
  });
  core.stderr.transform(utf8.decoder).transform(const LineSplitter()).listen(lines.add);
  unawaited(core.exitCode.then((code) {
    if (!ready.isCompleted) {
      ready.completeError(StateError('The test core stopped before opening its API (exit $code). ${lines.lastOrNull ?? ''}'));
    }
  }));
  addTearDown(() async {
    core.kill();
    // Windows keeps the SQLite files locked until the process has exited.
    await core.exitCode.timeout(const Duration(seconds: 20));
    if (own) dir!.deleteSync(recursive: true);
  });
  final port = await ready.future.timeout(const Duration(seconds: 60));
  if (supervised) {
    addTearDown(() async {
      await core.stdin.close();
      // The installed supervisor gives the core 20 seconds to finish.
      expect(await core.exitCode.timeout(const Duration(seconds: 20)), 0);
    });
  }
  return (port: port, dir: dir, process: core, lines: lines);
}
