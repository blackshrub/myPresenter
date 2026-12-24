// Settings, Screens and the first run against the real core: a gain change is applied (the meter after
// the device's gain drops by as much) and survives a restart, a new token replaces the old one in
// settings.json, a look's text backdrop edited in Screens reaches telemetry, and the first run on a
// computer without a settings file writes one. Sound goes to the core's null device, no window opens
// (no --displays), and Identify is never pressed. Skipped unless told where the core is (the library is
// core/tests/data/church-autolook.json):
//   MYPRESENTER_CORE=<target>/release/mypresenter [MYPRESENTER_SHOT=<png path>] \
//     flutter test test/integration/settings_test.dart
// With MYPRESENTER_SHOT the window (1920 x 1032) is saved as <shot>-settings.png, -screens.png and
// -first-run.png.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/client.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart' hide Align;
import 'package:mypresenter_ui/editors/look_editor.dart' show OutputOverview;
import 'package:mypresenter_ui/screens/screens_screen.dart';
import 'package:mypresenter_ui/settings/fields.dart' show Sheet;
import 'package:mypresenter_ui/state/show.dart';

import '../support.dart';
import 'real_core.dart';

void main() {
  final binding = LiveTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  final skip = env['MYPRESENTER_CORE'] == null ? 'set MYPRESENTER_CORE to run against the real core' : null;
  final fixture = '${Directory.current.parent.path}/core/tests/data/church-autolook.json';

  /// The app on a core at [port], with every telemetry frame also handed to [onTelemetry].
  Future<(ShowController, CoreClient)> open(WidgetTester tester, int port, {void Function(Telemetry)? onTelemetry}) async {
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
    await tester.pumpWidget(RepaintBoundary(key: const Key('shot'), child: app(show)));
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
    await wait(tester, 200);
    final path = shot.replaceFirst(RegExp(r'\.png$'), '-$suffix.png');
    final img = await tester.renderObject<RenderRepaintBoundary>(find.byKey(const Key('shot'))).toImage();
    File(path).writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
    stdout.writeln('screenshot: $path');
  }

  Future<void> tapText(WidgetTester tester, String text, {Type within = Sheet}) async {
    final f = find.descendant(of: find.byType(within), matching: find.text(text)).first;
    await tester.ensureVisible(f);
    await tester.pump();
    await tester.tap(f);
    await tester.pump();
  }

  Future<void> ctrl(WidgetTester tester, LogicalKeyboardKey k) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(k);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
  }

  Map<String, dynamic> file(Directory dir) => jsonDecode(File('${dir.path}/settings.json').readAsStringSync()) as Map<String, dynamic>;

  /// The loudest left peak the meter reports while the test tone plays (it plays 2 s).
  Future<double> tone(WidgetTester tester, List<(int, double)> peaks, Future<void> Function() play) async {
    await play();
    final from = DateTime.now().millisecondsSinceEpoch + 400; // past the device delay and the fade-in
    await wait(tester, 1500);
    return peaks.where((p) => p.$1 >= from).fold<double>(-120, (a, p) => math.max(a, p.$2));
  }

  testWidgets('The booth restores the operator language, shortcut and display preferences', (tester) async {
    final first = await runCore(library: fixture);
    final (show, client) = await open(tester, first.port);
    await until(tester, 'the snapshot', () => show.ready.value, ms: 20000);
    await ctrl(tester, LogicalKeyboardKey.comma);
    final sheet = find.byType(Sheet);
    await until(tester, 'the General page', () => sheet.evaluate().isNotEmpty && find.text('Bahasa Indonesia').evaluate().isNotEmpty);
    await tapText(tester, 'Shortcuts');
    const label = 'Use Ctrl+Tab to switch between Live and Edit';
    await until(tester, 'the shortcut', () => find.text(label).evaluate().isNotEmpty);
    await tapText(tester, label);
    await tapText(tester, 'Appearance');
    await until(tester, 'operator appearance', () => find.text('115%').evaluate().isNotEmpty);
    await tapText(tester, '115%');
    await tapText(tester, 'Increase contrast');
    await tapText(tester, 'Reduce motion');
    await tapText(tester, 'General');
    await until(tester, 'language', () => find.text('Bahasa Indonesia').evaluate().isNotEmpty);
    await tapText(tester, 'Bahasa Indonesia');
    await until(tester, 'confirmed language', () => find.text('Pintasan').evaluate().isNotEmpty);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await until(tester, 'settings closed', () => sheet.evaluate().isEmpty);
    await client.close();
    first.process.kill();
    await first.process.exitCode;
    final second = await runCore(library: fixture, dir: first.dir, write: false);
    final reboot = CoreClient(Uri.parse('ws://127.0.0.1:${second.port}/api'));
    await reboot.start();
    addTearDown(reboot.close);
    await until(tester, 'the restarted core', () => reboot.link.value == Link.ok, ms: 20000);
    final saved = (await reboot.request(Request(getSetup: GetSetup()))).setup.settings;
    expect(saved.operator.language, 'id');
    expect(saved.operator.hasCtrlTab() && !saved.operator.ctrlTab, isTrue);
    expect(saved.operator.textPercent, 115);
    expect(saved.operator.highContrast && saved.operator.reduceMotion, isTrue);
    expect(saved.audio.output, isEmpty);
    expect(saved.api.listen, '127.0.0.1:0');
  }, skip: skip != null);

  testWidgets('Settings and Screens: gain applies and survives a restart, a new token, a look backdrop on air', (tester) async {
    final dir = Directory.systemTemp.createTempSync('mp-ui-settings');
    addTearDown(() => dir.deleteSync(recursive: true));
    final settings = {
      'api': {'listen': '127.0.0.1:0'},
      'audio': {'output': 'null'}, // the core's device paced by the PC clock: the meter reads its sound
    };
    final first = await runCore(library: fixture, dir: dir, settings: settings);
    final peaks = <(int, double)>[];
    var backdrop = TextBackdrop.TEXT_BACKDROP_SLIDE;
    void meter(Telemetry t) {
      peaks.add((DateTime.now().millisecondsSinceEpoch, t.audioState.peakLeft));
      backdrop = t.textBackdrop; // the look on air's
    }

    final (show, client) = await open(tester, first.port, onTelemetry: meter);
    await until(tester, 'the snapshot', () => show.ready.value, ms: 20000);

    // Settings, Audio: the tone at 0 dB, then at -12 dB
    await ctrl(tester, LogicalKeyboardKey.comma);
    await until(tester, 'Settings', () => find.byType(Sheet).evaluate().isNotEmpty && find.text('Audio').evaluate().isNotEmpty);
    await tapText(tester, 'Audio');
    await until(tester, 'the device', () => find.text('Play test sound').evaluate().isNotEmpty);
    await wait(tester, 500); // the null device opens on a helper thread
    final loud = await tone(tester, peaks, () => tapText(tester, 'Play test sound'));
    expect(loud, closeTo(-18, 1), reason: '1 kHz at -18 dBFS through the device at 0 dB');
    final gain = find.descendant(of: find.bySemanticsLabel('Gain (dB)').last, matching: find.byType(EditableText));
    await tester.tap(gain);
    await tester.enterText(gain, '-12');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await until(tester, 'the gain in settings.json', () => (file(dir)['audio'] as Map)['gain_db'] == -12);
    final quiet = await tone(tester, peaks, () => tapText(tester, 'Play test sound'));
    expect(quiet, closeTo(loud - 12, 1), reason: 'the new gain applies to the sound at once');
    await screenshot(tester, 'settings');

    // Remote control: New token replaces the shown token and the one in the file
    await tapText(tester, 'More connections');
    await tapText(tester, 'Local API');
    expect(find.text('Show'), findsNothing);
    expect(find.text('Replace token'), findsNothing);
    await tapText(tester, 'Allow local network');
    await until(tester, 'the network address', () =>
        client.uri.port != first.port && client.link.value == Link.ok && find.text('Show').evaluate().isNotEmpty, ms: 10000);
    await tapText(tester, 'Show');
    final before = file(dir)['api']['token'] as String;
    expect(find.text(before), findsOneWidget);
    await tapText(tester, 'Replace token');
    await tester.tap(find.text('Replace token').last);
    await tester.pump();
    await until(tester, 'a new token in settings.json', () => file(dir)['api']['token'] != before);
    final made = file(dir)['api']['token'] as String;
    await until(tester, 'the new token shown', () => find.text(made).evaluate().isNotEmpty);
    expect(find.text(before), findsNothing);
    final networkPort = client.uri.port;
    await tapText(tester, 'This computer only');
    await until(tester, 'local access restored', () =>
        client.uri.port != networkPort && client.link.value == Link.ok &&
        find.text('Replace token').evaluate().isEmpty && file(dir)['api']['listen'] == '127.0.0.1:0', ms: 10000);

    // Screens: Lirik on air, its backdrop softened; telemetry reports it once applied
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await client.live(LiveCommand(setLook: 'Lirik'));
    await until(tester, 'Lirik on air', () => show.air.value.look == 'Lirik');
    expect(backdrop, TextBackdrop.TEXT_BACKDROP_SLIDE);
    await ctrl(tester, LogicalKeyboardKey.digit4);
    await until(tester, 'the output list', () => find.descendant(of: find.byType(ScreensScreen), matching: find.text('Screen')).evaluate().isNotEmpty);
    await until(tester, 'the display preset', () => find.text('Safe area').evaluate().isNotEmpty);
    await tapText(tester, 'Safe area', within: ScreensScreen);
    await until(tester, 'the text background menu', () => find.text('Follow the slide').hitTestable().evaluate().isNotEmpty);
    await tapText(tester, 'Follow the slide', within: ScreensScreen);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('Softened background').last);
    await tester.pump();
    await screenshot(tester, 'screens');
    final inputs = show.lib.value.screens;
    final beforeCompare = (show.air.value.presentationId, show.air.value.slide, show.air.value.look);
    await tapText(tester, 'All screens', within: ScreensScreen);
    final images = find.descendant(of: find.byType(OutputOverview), matching: find.byType(RawImage));
    await until(tester, 'a rendered preview for each output', () =>
        images.evaluate().length == inputs.length && tester.widgetList<RawImage>(images).every((img) => img.image != null));
    await screenshot(tester, 'compare');
    await tapText(tester, 'Show saved layout', within: ScreensScreen);
    await until(tester, 'saved screen previews', () => images.evaluate().length == inputs.length);
    await tapText(tester, 'Show changes', within: ScreensScreen);
    await until(tester, 'draft screen previews', () => images.evaluate().length == inputs.length);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await until(tester, 'back in the editor', () => find.byType(OutputOverview).evaluate().isEmpty);
    expect((show.air.value.presentationId, show.air.value.slide, show.air.value.look), beforeCompare);
    Future<LookInfo> lyrics() async => (await client.request(Request(getLooks: GetLooks())))
        .looks.looks.firstWhere((l) => l.name == 'Lirik');
    bool softened(ScreenLookInfo row) => row.design.textBackdrop == TextBackdrop.TEXT_BACKDROP_SOFTEN;
    expect((await lyrics()).screens.where(softened), isEmpty, reason: 'draft only');
    final version = show.displayVersion.value;
    await tapText(tester, 'Save preset', within: ScreensScreen);
    await until(tester, 'the saved display preset', () => show.displayVersion.value != version);
    final saved = await lyrics();
    expect(saved.screens.where(softened), hasLength(1), reason: 'only the selected output changes');
    expect(backdrop, TextBackdrop.TEXT_BACKDROP_SLIDE, reason: 'telemetry reports the preset-wide default');
    // Older clients also set the preset-wide backdrop.
    await client.request(Request(editLook: EditLook(look: saved.deepCopy()..textBackdrop = TextBackdrop.TEXT_BACKDROP_SOFTEN)));
    await until(tester, 'telemetry reporting the softened backdrop', () => backdrop == TextBackdrop.TEXT_BACKDROP_SOFTEN);
    expect((await lyrics()).textBackdrop, TextBackdrop.TEXT_BACKDROP_SOFTEN);

    // a restart reads the gain from the file and applies it
    first.process.kill();
    await first.process.exitCode;
    final second = await runCore(library: fixture, dir: dir, write: false);
    final again = CoreClient(
      Uri.parse('ws://127.0.0.1:${second.port}/api'),
      onTelemetry: (t) => peaks.add((DateTime.now().millisecondsSinceEpoch, t.audioState.peakLeft)),
    );
    await again.start();
    addTearDown(again.close);
    await until(tester, 'the restarted core', () => again.link.value == Link.ok, ms: 20000);
    final setup = (await again.request(Request(getSetup: GetSetup()))).setup;
    expect(setup.settings.audio.gainDb, -12);
    await wait(tester, 500);
    final after = await tone(tester, peaks, () => again.request(Request(playTestTone: PlayTestTone())));
    expect(after, closeTo(loud - 12, 1), reason: 'the saved gain applies after a restart');
  }, skip: skip != null);

  testWidgets('First run on a new computer writes settings.json', (tester) async {
    final dir = Directory.systemTemp.createTempSync('mp-ui-firstrun');
    addTearDown(() => dir.deleteSync(recursive: true));
    final core = await runCore(library: fixture, dir: dir, write: false);
    expect(file(dir)['first_run'], isTrue, reason: 'the core wrote the file and marked it');
    final (show, _) = await open(tester, core.port);
    await until(tester, 'the first run', () => find.text('Welcome to myPresenter').evaluate().isNotEmpty, ms: 20000);
    await tapText(tester, 'Bahasa Indonesia');
    // Existing ProPresenter installations default to import and skip Output.
    await until(tester, 'library choices in Indonesian', () => find.text('Mulai kosong').evaluate().isNotEmpty);
    await tapText(tester, 'Mulai kosong');
    await until(tester, 'Indonesian', () => find.text('Lanjut: Output').evaluate().isNotEmpty);
    await screenshot(tester, 'first-run');
    for (final step in ['Output', 'Audio']) {
      await tapText(tester, 'Lanjut: $step');
    }
    await tapText(tester, 'Simpan pengaturan');
    await until(tester, 'saved', () => find.text('Pengaturan tersimpan di komputer ini').evaluate().isNotEmpty);
    await tapText(tester, 'Mulai myPresenter');
    final saved = file(dir);
    expect(saved.containsKey('first_run'), isFalse, reason: 'finished');
    expect(saved['operator']['language'], 'id');
    expect(saved['api']['token'], isNotEmpty);
    expect(show.ready.value, isTrue);
  }, skip: skip != null);
}
