// The installed desktop texture adapter against the real core. Opens the test window. Use
// -d macos for Apple silicon or -d windows for Windows.
//   MYPRESENTER_CORE=<release>\mypresenter.exe MYPRESENTER_LIBRARY=<library.json> \
//     [MYPRESENTER_SHOT=<png path>] flutter test integration_test -d windows
// The core gets silent local settings (test/integration/real_core.dart).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mypresenter_ui/api/client.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart' show Layer;
import 'package:mypresenter_ui/platform/monitor_native.dart';
import 'package:mypresenter_ui/show/previews.dart';
import 'package:mypresenter_ui/state/show.dart';

import '../test/support.dart';
import '../test/integration/real_core.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  void checkPreview({required bool everyFrame}) => testWidgets(
    everyFrame ? 'the program texture keeps up with continuous frames' : 'slide changes wake a still program texture',
    (tester) async {
      // The production core repeats a still image twice a second. Exercise
      // continuous delivery separately with the core's frame benchmark.
      final port = await startCore(environment: {if (everyFrame) 'MYPRESENTER_EVERY_FRAME': '1'});
      late final ShowController show;
      final client = CoreClient(
        Uri.parse('ws://127.0.0.1:$port/api'),
        onSnapshot: (s) => show.onSnapshot(s),
        onEvent: (e) => show.onEvent(e),
        onTelemetry: (t) => show.onTelemetry(t),
      );
      show = ShowController(client);
      await client.start();
      addTearDown(client.close);
      await tester.pumpWidget(RepaintBoundary(key: const Key('shot'), child: app(show)));

      Future<void> until(String what, bool Function() ok, {int ms = 5000}) async {
        final sw = Stopwatch()..start();
        while (!ok()) {
          if (sw.elapsedMilliseconds > ms) fail('timed out waiting for $what');
          await tester.pump(const Duration(milliseconds: 5));
        }
      }

      expect(await previewTexturesAvailable, isTrue, reason: 'the runner registers PreviewTextures');
      await until('the library', () => show.lib.value.presentations.isNotEmpty, ms: 15000);
      await until('the playlist on the core', () =>
          show.playlistId.value != null && show.air.value.playlist == show.playlistId.value);
      await until(
        'documents for the playlist',
        () => show.next != null && show.doc(show.next!.presentationId) != null,
        ms: 15000,
      );
      // A song (text on every slide) with the media layer cleared: the program picture changes only with the slide.
      final song = show.playlist!.items.indexWhere(
        (it) => show.lib.value.presentations[it.presentation.presentationId]?.library == 'Song',
      );
      if (song >= 0) {
        final first = show.itemTarget(song)!;
        await show.send(first);
        await until('the first song on air', () => first.shownBy(show.air.value));
      }
      Future<void> noMedia() async {
        if (show.air.value.background == null) return;
        await show.clear(Layer.LAYER_BACKGROUND);
        await until('media cleared', () => show.air.value.background == null);
      }

      await noMedia();

      await until(
        'textures on the live monitors',
        () => find.byType(Texture).evaluate().length >= 2,
        ms: 10000,
      );
      final program = tester.widgetList<Texture>(find.byType(Texture)).first.textureId; // the first monitor
      // [frames shown, fingerprint of the last one], from the runner; no pixel comes to Dart.
      Future<List<int>> frames() async => (await previewChannel.invokeListMethod<int>('frames', program))!;
      Future<List<int>> after(List<int> before, String what, {int ms = 3000}) async {
        final sw = Stopwatch()..start();
        while (true) {
          final f = await frames();
          if (f[0] > before[0] && f[1] != before[1]) return f;
          if (sw.elapsedMilliseconds > ms) fail('timed out waiting for $what');
          await tester.pump(const Duration(milliseconds: 2));
        }
      }

      // The picture once it stops changing (a transition has ended).
      Future<List<int>> still() async {
        var last = await frames();
        for (var i = 0; i < 100; i++) {
          await tester.pump(const Duration(milliseconds: 100));
          final f = await frames();
          if (f[0] > last[0] && f[1] == last[1]) return f;
          last = f;
        }
        fail('the program picture never settled');
      }

      final shot = env['MYPRESENTER_SHOT'];
      void report(String line) {
        debugPrint(line);
        if (shot != null) File('$shot.metrics').writeAsStringSync('$line\n', mode: FileMode.append);
      }
      if (everyFrame) {
        final first = await frames();
        final clock = Stopwatch()..start();
        await tester.pump(const Duration(seconds: 2));
        final shownPerSecond = ((await frames())[0] - first[0]) / clock.elapsedMilliseconds * 1000;
        report('program texture: ${shownPerSecond.toStringAsFixed(1)} frames/s under continuous load');
        expect(shownPerSecond, greaterThan(20), reason: 'the program texture follows the 29.97 fps output');
        return;
      }

      final changed = <int>[];
      for (var i = 0; i < 6; i++) {
        await noMedia(); // a slide's own media action may have started a background again
        final want = show.nextShown!;
        final before = await still();
        final sw = Stopwatch()..start();
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await after(before, 'the program texture to show slide ${want.index}');
        changed.add(sw.elapsedMilliseconds);
        await until('slide ${want.index} on air', () => want.shownBy(show.air.value));
        await until('settled', () => show.pending.value == null);
      }
      changed.sort();
      report(
        'program texture: Space to a changed texture, ${changed.length} presses: '
        'min ${changed.first} ms, median ${changed[changed.length ~/ 2]} ms, max ${changed.last} ms',
      );

      if (shot != null) {
        await still();
        await tester.pump(const Duration(milliseconds: 200));
        final ro = tester.renderObject<RenderRepaintBoundary>(find.byKey(const Key('shot')));
        final img = await ro.toImage();
        File(shot).writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
        debugPrint('screenshot: $shot');
      }

      // The detached monitor uses the very same program texture. Hiding it must
      // discard the last picture, including any delivery already in flight.
      final monitor = MonitorWindow();
      expect(await monitor.open('myPresenter · Audience', 'Full screen', 'Pin', 'Exit'), isTrue);
      try {
        for (var i = 0; i < 2; i++) {
          for (var n = 0; n < 50; n++) {
            expect(await monitor.update(program, 'Audience', false), isTrue);
            if (monitor.lastFrame != null) break;
            await tester.pump(const Duration(milliseconds: 100));
          }
          expect(monitor.lastFrame, isNotNull);
          expect(await monitor.update(program, 'Audience', true), isTrue);
          await tester.pump(const Duration(milliseconds: 100));
          expect(await monitor.update(program, 'Audience', true), isTrue);
          expect(monitor.lastFrame, isNull);
        }
      } finally {
        monitor.close();
      }
      expect(await monitor.update(program, 'Audience', false), isFalse);
    },
    skip: !(Platform.isWindows || Platform.isMacOS) || noCore != null,
    timeout: const Timeout(Duration(minutes: 3)),
  );

  checkPreview(everyFrame: false);
  checkPreview(everyFrame: true);
}
