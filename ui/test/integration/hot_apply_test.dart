// Every setting applies while running, against the real core (owner, 2026-12-11: never close and
// reopen the app): an NDI output renamed in Edit > Outputs leaves the network under its old name and appears
// under the new one while the other output keeps sending; the API moves to another address and the
// app follows; the frame rate changes and the clock runs at the new one; ProPresenter is imported
// again with a slide on air, which stays until the operator moves on; the system health sets the
// frame rate to vMix's (a fake vMix on this computer) and shows Fixed at once. No window opens (no
// --displays). Skipped unless told where the core is:
//   MYPRESENTER_CORE=<target>/release/mypresenter flutter test test/integration/hot_apply_test.dart
// The NDI test also needs MYPRESENTER_NDI_WATCH=<target>/release/ndi_watch and the NDI runtime in the
// environment (with an NDI_CONFIG_DIR that finds sources on 127.0.0.1); the import test needs
// MYPRESENTER_PP=<a ProPresenter folder> (a few of its songs are copied for the test, never kept).
// With MYPRESENTER_SHOT the window (1920 x 1032) is saved as <shot>-rename.png, -moved.png, -rate.png,
// -health.png.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide Element;
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/client.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart' hide Align;
import 'package:mypresenter_ui/health/gauge.dart';
import 'package:mypresenter_ui/screens/screens_screen.dart';
import 'package:mypresenter_ui/settings/fields.dart' show Sheet;
import 'package:mypresenter_ui/state/show.dart';

import '../support.dart';
import 'real_core.dart';

void main() {
  final binding = LiveTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  final noCore = env['MYPRESENTER_CORE'] == null;
  final fixture = '${Directory.current.parent.path}/core/tests/data/church-autolook.json';

  Future<(ShowController, CoreClient)> open(WidgetTester tester, int port, {void Function(Telemetry)? onTelemetry, bool withApp = true}) async {
    await loadFonts();
    await binding.setSurfaceSize(const Size(1920, 1032));
    window(tester, const Size(1920, 1032));
    addTearDown(() => binding.setSurfaceSize(null));
    late final ShowController show;
    final client = CoreClient(
      Uri.parse('ws://127.0.0.1:$port/api'),
      onSnapshot: (s) => show.onSnapshot(s),
      onEvent: (e) => show.onEvent(e),
      onTelemetry: (t) {
        show.onTelemetry(t);
        onTelemetry?.call(t);
      },
    );
    show = ShowController(client);
    await client.start();
    addTearDown(client.close);
    if (withApp) await tester.pumpWidget(RepaintBoundary(key: const Key('shot'), child: app(show)));
    return (show, client);
  }

  Future<void> until(WidgetTester tester, String what, bool Function() ok, {int ms = 5000}) async {
    final sw = Stopwatch()..start();
    while (!ok()) {
      if (sw.elapsedMilliseconds > ms) fail('timed out waiting for $what');
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  Future<void> wait(WidgetTester tester, int ms) async {
    final sw = Stopwatch()..start();
    while (sw.elapsedMilliseconds < ms) {
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  Future<void> screenshot(WidgetTester tester, String suffix) async {
    final shot = env['MYPRESENTER_SHOT'];
    if (shot == null) return;
    await tester.pump(const Duration(milliseconds: 200));
    final path = shot.replaceFirst(RegExp(r'\.png$'), '-$suffix.png');
    final img = await tester.renderObject<RenderRepaintBoundary>(find.byKey(const Key('shot'))).toImage();
    File(path).writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
    stdout.writeln('screenshot: $path');
  }

  Future<void> tapText(WidgetTester tester, String text, {Type within = Sheet}) async {
    final matches = find.descendant(of: find.byType(within), matching: find.text(text));
    // Settings can show the navigation rail while GetSetup is still pending.
    await until(tester, '$text in $within', () => matches.evaluate().isNotEmpty);
    final f = matches.first;
    await tester.ensureVisible(f);
    await tester.pump();
    // Newly revealed fields are laid out before the clip reaches the row.
    await until(tester, '$text is visible', () => f.hitTestable().evaluate().isNotEmpty);
    await tester.tap(f);
    await tester.pump();
  }

  Future<void> ctrl(WidgetTester tester, LogicalKeyboardKey k) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(k);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
  }

  Future<void> openOutputs(WidgetTester tester) async {
    await tester.sendKeyEvent(LogicalKeyboardKey.f12);
    await until(tester, 'Edit', () => find.text('Outputs').evaluate().isNotEmpty);
    await tester.tap(find.text('Outputs').first);
    await until(tester, 'output settings', () => find.text('Add output').evaluate().isNotEmpty);
  }

  Future<void> type(WidgetTester tester, String field, String text) async {
    final f = find.descendant(of: find.bySemanticsLabel(field).last, matching: find.byType(EditableText));
    await tester.tap(f);
    await tester.enterText(f, text);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
  }

  Map<String, Object?> ndiScreen(String id, String name) => {
    'id': id,
    'name': name,
    'stage': false,
    'output': 'ndi:$name',
    'width': 1280,
    'height': 720,
    'fps': 29.97,
    'premultiplied_alpha': false,
    'alpha': false,
  };

  testWidgets('Stage drafts mirror the configured replacement and another active monitor', (tester) async {
    final core = await runCore(library: fixture, settings: {
      'api': {'listen': '127.0.0.1:0'},
      'audio': {'output': ''},
      'stage': {'fallback_screen': 'stream'},
      'screens': [
        ndiScreen('room', 'Screen'),
        ndiScreen('stream', 'Broadcast'),
        for (final id in ['stage', 'aux']) {...ndiScreen(id, id), 'stage': true},
      ],
    });
    final (show, client) = await open(tester, core.port, withApp: false);
    await until(tester, 'the snapshot', () => show.ready.value, ms: 20000);
    final info = (await client.request(Request(getSetup: GetSetup()))).setup;
    expect(info.stageFallbackScreen, 'stream');

    // A red room screen, a blank stream and a green second monitor.
    Future<List<int>> picture(String source, {String screen = 'stage'}) async {
      final draft = RenderOutput(screenId: screen, width: 320,
        slide: Slide(id: 'draft', size: [640, 360], enabled: true, elements: [
          Element(shape: Shape(rect: [0, 0, 640, 360], color: [1, 0, 0, 1])),
        ]),
        preset: DisplayPreset(
          look: LookInfo(name: 'Draft', screens: [
            ScreenLookInfo(screenId: 'room', foreground: true, background: true),
            ScreenLookInfo(screenId: 'stream', foreground: false),
          ]),
          stage: StageLayoutInfo(id: 'draft', name: 'Stage', size: [640, 360], elements: [
            StageElementInfo(rect: [0, 0, 640, 360], link: StageLink(outputScreen: source)),
          ], screens: [
            StageVariant(screenId: 'aux', background: [0, 1, 0, 1]),
          ]),
        ),
      );
      final reply = await client.request(Request(renderOutput: draft));
      expect(reply.hasError(), isFalse, reason: reply.error.message);
      expect(reply.outputPicture.png, isNotEmpty);
      return reply.outputPicture.png;
    }

    final room = await picture('room');
    final stream = await picture('stream');
    final aux = await picture('room', screen: 'aux');
    expect(room, isNot(stream));
    expect(aux, isNot(stream));
    expect(await picture('aux'), aux);
    expect(await picture('missing'), stream);
    expect(await picture('stage'), stream);
  }, skip: noCore);

  testWidgets('a renamed NDI output leaves under its old name and comes under the new one; the other keeps sending', (tester) async {
    final watch = env['MYPRESENTER_NDI_WATCH']!;
    final tag = '$pid';
    final (steady, before, after) = ('Steady $tag', 'Before $tag', 'After $tag');
    final core = await runCore(
      library: fixture,
      settings: {
        'api': {'listen': '127.0.0.1:0'},
        'audio': {'output': ''},
        'ndi': {'still_every_frame': true}, // so that a lost frame shows
        'screens': [ndiScreen('steady', steady), ndiScreen('renamed', before)],
      },
    );
    // the sources NDI lists, as they come and go
    final seen = <String>[];
    final sources = await Process.start(watch, ['sources', '40']);
    addTearDown(sources.kill);
    sources.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen(seen.add);
    bool listed(String name) => seen.isNotEmpty && seen.last.contains('myPresenter $name');
    final (show, _) = await open(tester, core.port);
    await until(tester, 'both NDI sources', () => listed(steady) && listed(before), ms: 30000);
    // the output that does not change, received the whole time; without a receiver it sends once a
    // second, so one is there before the one that counts
    final early = await Process.start(watch, ['frames', 'myPresenter $steady', '15']);
    addTearDown(early.kill);
    await wait(tester, 2000);
    final frames = await Process.start(watch, ['frames', 'myPresenter $steady', '12']);
    addTearDown(frames.kill);
    final framesOut = frames.stdout.transform(utf8.decoder).join();
    await until(tester, 'the snapshot', () => show.ready.value, ms: 20000);
    await wait(tester, 3000);

    await openOutputs(tester);
    await until(tester, 'the outputs', () => find.text(before).evaluate().isNotEmpty);
    await tapText(tester, before, within: ScreensScreen);
    await type(tester, 'Name', after);
    expect(find.text('After renaming, select the new NDI source in vMix or OBS'), findsOneWidget);
    await screenshot(tester, 'rename');
    await tapText(tester, 'Apply', within: ScreensScreen);
    await until(tester, 'the new source and the old one gone', () => listed(after) && !listed(before), ms: 20000);
    final changed = core.lines.where((l) => l.startsWith('screens set up again')).toList();
    expect(changed.single, contains('$after (NDI)'));
    await until(tester, 'the report of the second after the change', () => core.lines.any((l) => l.startsWith('after the change')), ms: 5000);
    final report = core.lines.firstWhere((l) => l.startsWith('after the change'));
    stdout.writeln('core: ${changed.single}\ncore: $report');
    expect(report, contains(': 0 frames skipped'));
    final got = (await framesOut.timeout(const Duration(seconds: 30))).trim();
    stdout.writeln('ndi_watch: $got');
    final m = RegExp(r'frames: (\d+), largest gap ([\d.]+) ms, largest timecode step ([\d.]+)').firstMatch(got)!;
    expect(int.parse(m.group(1)!), greaterThan(330), reason: '12 s at 29.97');
    // every frame of the steady output came: its timecodes (the frames' clock times) never skip one;
    // the arrival gap is NDI's delivery on this computer, reported above
    expect(double.parse(m.group(3)!), lessThan(1.5));
  }, skip: noCore || env['MYPRESENTER_NDI_WATCH'] == null);

  testWidgets('the API moves to the network and the app follows', (tester) async {
    final core = await runCore(library: fixture);
    final (show, client) = await open(tester, core.port);
    await until(tester, 'the initial playlist and connection', () =>
        client.link.value == Link.ok && show.air.value.playlist != null &&
        show.air.value.playlist == show.playlistId.value, ms: 20000);
    final before = client.uri.port;
    final links = <Link>[];
    client.link.addListener(() => links.add(client.link.value));
    await ctrl(tester, LogicalKeyboardKey.comma);
    await until(tester, 'Settings', () => find.text('More connections').evaluate().isNotEmpty);
    await tapText(tester, 'More connections');
    await tapText(tester, 'Local API');
    await tapText(tester, 'Allow local network');
    await until(tester, 'the app on the new address', () => client.uri.port != before && client.link.value == Link.ok, ms: 10000);
    final info = (await client.request(Request(getSetup: GetSetup()))).setup;
    expect(info.listening, '0.0.0.0:${client.uri.port}');
    expect(info.settings.api.listen, '0.0.0.0:0');
    expect(links, isNot(contains(Link.lost)), reason: 'a move is not a lost core');
    expect(core.lines.any((l) => l.startsWith('api: ws://0.0.0.0:${client.uri.port}/api (moved from 127.0.0.1:$before)')), isTrue);
    await until(tester, 'the address shown', () => find.text('0.0.0.0:${client.uri.port}').evaluate().isNotEmpty);
    await screenshot(tester, 'moved');
    final old = await Socket.connect('127.0.0.1', before).then<String>((s) {
      s.destroy();
      return 'open';
    }, onError: (Object _) => 'closed');
    expect(old, 'closed', reason: 'the old address is closed');
  }, skip: noCore);

  testWidgets('the frame rate changes while running: the clock runs at the new rate from the next frame', (tester) async {
    final core = await runCore(library: fixture);
    final ticks = <(int, double, int)>[]; // frame, clock time, the core's wall clock (ms) at that frame
    final (show, client) = await open(tester, core.port, onTelemetry: (t) => ticks.add((t.frame.toInt(), t.time, t.wallClockMs.toInt())));
    await until(tester, 'the snapshot', () => show.ready.value, ms: 20000);
    await wait(tester, 1500);
    await openOutputs(tester);
    await tapText(tester, '29.97', within: ScreensScreen);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('59.94').last);
    await tester.pump();
    await screenshot(tester, 'rate');
    await tapText(tester, 'Apply', within: ScreensScreen);
    await until(tester, 'the new rate', () => core.lines.any((l) => l.startsWith('rate: 59.94 fps from frame')), ms: 5000);
    final from = int.parse(RegExp(r'from frame (\d+)').firstMatch(core.lines.firstWhere((l) => l.startsWith('rate: 59.94')))!.group(1)!);
    await wait(tester, 2500);
    final old = ticks.where((x) => x.$1 < from).toList(), now = ticks.where((x) => x.$1 >= from).toList();
    double step(List<(int, double, int)> l) => (l.last.$2 - l.first.$2) / (l.last.$1 - l.first.$1);
    double perSecond(List<(int, double, int)> l) => (l.last.$1 - l.first.$1) / ((l.last.$3 - l.first.$3) / 1e3);
    stdout.writeln(
      'before: ${(step(old) * 1e3).toStringAsFixed(4)} ms a frame, ${perSecond(old).toStringAsFixed(2)} frames/s; '
      'after: ${(step(now) * 1e3).toStringAsFixed(4)} ms, ${perSecond(now).toStringAsFixed(2)} frames/s',
    );
    expect(step(old), closeTo(1001 / 30000, 1e-6));
    expect(step(now), closeTo(1001 / 60000, 1e-6));
    expect(perSecond(now), closeTo(59.94, 1.0), reason: 'frames a second by the computer\'s wall clock');
    // the clock time goes on across the change: frame `from` comes one old frame after the one before it
    final last = old.last, first = now.first;
    final due = last.$2 + (from - last.$1) * 1001 / 30000;
    expect(first.$2, closeTo(due + (first.$1 - from) * 1001 / 60000, 1e-6));
    await until(tester, 'the report after the change', () => core.lines.any((l) => l.contains('after the change at')), ms: 5000);
    for (final l in core.lines.where((l) => l.startsWith(RegExp('rate: |screens set up again|after the change')))) {
      stdout.writeln('core: $l');
    }
    expect(core.lines.lastWhere((l) => l.contains('after the change at')), contains(': 0 frames skipped'));
    expect(core.lines.where((l) => l.startsWith('screens set up again')), isEmpty, reason: 'retiming keeps the existing outputs');
    final screens = (await client.request(Request(getSetup: GetSetup()))).setup.screensInUse;
    expect(screens, isNotEmpty);
    expect(screens.map((s) => s.fps), everyElement(closeTo(60000 / 1001, 1e-6)));
    final saved = jsonDecode(File('${core.dir.path}/settings.json').readAsStringSync()) as Map<String, dynamic>;
    expect(saved['frame_rate'], '59.94');
  }, skip: noCore);

  testWidgets('the system health sets the frame rate to vMix\'s: live, and the panel says Fixed at once', (tester) async {
    // vMix on this computer: its web API (no inputs) and its settings file with a 30 fps master
    final vmix = await HttpServer.bind('127.0.0.1', 0);
    vmix.listen((req) {
      req.response
        ..headers.contentType = ContentType('text', 'xml')
        ..write('<vmix><version>30.0.0.42</version><inputs></inputs><overlays></overlays><preview>0</preview><active>0</active></vmix>')
        ..close();
    });
    addTearDown(() => vmix.close(force: true));
    final appData = Directory.systemTemp.createTempSync('mp-vmix-');
    addTearDown(() => appData.deleteSync(recursive: true));
    File('${appData.path}/StudioCoast_Pty_Ltd/vMix64.exe_Url_test/30.0.0.42/user.config')
      ..createSync(recursive: true)
      ..writeAsStringSync(
        '<configuration><userSettings><vMix.My.MySettings>'
        '<setting name="FrameRate" serializeAs="String"><value>333333</value></setting>'
        '<setting name="OutputSize" serializeAs="String"><value>1920x1080</value></setting>'
        '<setting name="SampleRate" serializeAs="String"><value>48000</value></setting>'
        '</vMix.My.MySettings></userSettings></configuration>',
      );
    final core = await runCore(
      library: fixture,
      settings: {
        'studio': {
          'vmix': {'url': 'http://127.0.0.1:${vmix.port}/api'},
        },
      },
      environment: {'LOCALAPPDATA': appData.path},
    );
    final ticks = <(int, double)>[]; // frame, clock time
    final (show, _) = await open(tester, core.port, onTelemetry: (t) => ticks.add((t.frame.toInt(), t.time)));
    await until(tester, 'the snapshot', () => show.ready.value, ms: 20000);
    const fix = 'The new frame rate applies to all outputs immediately.';
    await tester.tap(find.byType(HealthGauge));
    await until(tester, 'the frame-rate finding', () => find.text(fix).evaluate().isNotEmpty, ms: 15000);
    final apply = find.text('Set myPresenter to 30 FPS');
    await until(tester, 'the visible fix', () => apply.hitTestable().evaluate().isNotEmpty);
    final clicked = Stopwatch()..start();
    await tester.tap(apply);
    await until(tester, 'the new rate', () => core.lines.any((l) => l.startsWith('rate: 30 fps from frame')), ms: 5000);
    final live = clicked.elapsedMilliseconds;
    await until(tester, 'Fixed', () => find.text('Fixed').evaluate().isNotEmpty, ms: 5000);
    final fixed = clicked.elapsedMilliseconds;
    expect(find.text('The frame rate changed from 29.97 FPS to 30 FPS'), findsOneWidget);
    expect(find.textContaining('myPresenter sends 29.97 FPS'), findsNothing);
    await screenshot(tester, 'health');
    final from = int.parse(RegExp(r'from frame (\d+)').firstMatch(core.lines.firstWhere((l) => l.startsWith('rate: 30 fps')))!.group(1)!);
    await until(tester, 'the report after the change', () => core.lines.any((l) => l.contains('after the change at')), ms: 5000);
    await wait(tester, 1000);
    final now = ticks.where((x) => x.$1 >= from).toList();
    stdout.writeln('health fix: on air at 30 fps $live ms after the click, Fixed shown after $fixed ms; ${core.lines.lastWhere((l) => l.contains('after the change at'))}');
    expect((now.last.$2 - now.first.$2) / (now.last.$1 - now.first.$1), closeTo(1 / 30, 1e-6));
    expect(core.lines.lastWhere((l) => l.contains('after the change at')), contains(': 0 frames skipped'));
    final saved = jsonDecode(File('${core.dir.path}/settings.json').readAsStringSync()) as Map<String, dynamic>;
    expect(saved['frame_rate'], '30');
  }, skip: noCore);

  testWidgets('ProPresenter imported again with a slide on air: it stays until the operator moves on', (tester) async {
    final pp = env['MYPRESENTER_PP']!;
    final songs = Directory('$pp/Libraries/Song').listSync().whereType<File>().where((f) => f.path.endsWith('.pro')).toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    final temp = Directory.systemTemp.createTempSync('mp-ui-pp');
    addTearDown(() => temp.deleteSync(recursive: true));
    Directory folder(String name, Iterable<File> files) {
      final d = Directory('${temp.path}/$name/Libraries/Song')..createSync(recursive: true);
      for (final f in files) {
        f.copySync('${d.path}/${f.uri.pathSegments.last}');
      }
      return Directory('${temp.path}/$name');
    }

    // MYPRESENTER_PP_SONGS: how many songs the second import brings (3; more to time a big library)
    final many = int.tryParse(env['MYPRESENTER_PP_SONGS'] ?? '') ?? 3;
    final first = folder('first', songs.take(2)), again = folder('again', songs.skip(2).take(many));
    final core = await runCore(store: first.path);
    final (show, client) = await open(tester, core.port, withApp: false);
    await until(tester, 'the first library', () => show.ready.value && show.lib.value.presentations.length == 2, ms: 30000);
    await until(tester, 'the first Live position', () => client.link.value == Link.ok);
    final onAir = show.lib.value.presentations.keys.first;
    await client.live(LiveCommand(goSlide: GoSlide(presentationId: onAir, index: 1)));
    await until(tester, 'a slide on air', () => show.air.value.presentationId == onAir && show.air.value.slide == 1);

    // An interrupted export may have a Libraries folder with only zero-byte files.
    final broken = folder('broken', const []);
    File('${broken.path}/Libraries/Song/empty.pro').createSync();
    await expectLater(
      client.request(Request(importPropresenter: ImportProPresenter(folder: broken.path))),
      throwsA(isA<CoreError>().having((e) => e.code, 'code', ErrorCode.ERROR_CODE_REJECTED)),
    );
    expect(show.lib.value.presentations, hasLength(2));
    expect(show.lib.value.presentations, contains(onAir));
    expect((show.air.value.presentationId, show.air.value.slide), (onAir, 1));

    final r = await client.request(Request(importPropresenter: ImportProPresenter(folder: again.path)), timeout: const Duration(minutes: 5));
    expect(r.importReport.presentations, many);
    await until(tester, 'the new library', ms: 30000, () => show.lib.value.presentations.length == many && !show.lib.value.presentations.containsKey(onAir));
    expect((show.air.value.presentationId, show.air.value.slide), (onAir, 1), reason: 'the slide on air stayed');
    await until(tester, 'the core\'s line', () => core.lines.any((l) => l.startsWith('library:')));
    stdout.writeln('core: ${core.lines.firstWhere((l) => l.startsWith('library:'))}');
    await until(tester, 'the report of the second after', () => core.lines.any((l) => l.startsWith('after the change')), ms: 5000);
    final report = core.lines.firstWhere((l) => l.startsWith('after the change'));
    stdout.writeln('core: $report');
    expect(report, contains(': 0 frames skipped'));
    final next = show.lib.value.presentations.keys.first;
    await client.live(LiveCommand(goSlide: GoSlide(presentationId: next, index: 0)));
    await until(tester, 'the next one from the new library', () => show.air.value.presentationId == next);
    expect(Directory('${core.dir.path}/backups').listSync().where((f) => f.path.endsWith('.db')), isNotEmpty,
        reason: 'the library before the import was backed up');
  }, skip: noCore || env['MYPRESENTER_PP'] == null);
}
