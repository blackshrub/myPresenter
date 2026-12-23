// The automatic look and the announcement loop against the real core, on real slides from the church's
// library (core/tests/data/church-autolook.json, with its own test playlist). Skipped unless told where
// the core is (the library is the fixture, whatever MYPRESENTER_LIBRARY says):
//   MYPRESENTER_CORE=<target>/release/mypresenter MYPRESENTER_LIBRARY=<any> [MYPRESENTER_SHOT=<png>] \
//     flutter test test/integration/autolook_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/client.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart';
import 'package:mypresenter_ui/state/show.dart';

import '../support.dart';
import 'real_core.dart';

void main() {
  final binding = LiveTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('the look follows the slides, a pick holds, a loop goes on by itself, a look is renamed', (tester) async {
    final fixture = '${Directory.current.parent.path}/core/tests/data/church-autolook.json';
    final port = await startCore(library: fixture);
    await loadFonts();
    await binding.setSurfaceSize(const Size(1920, 1032));
    window(tester, const Size(1920, 1032));
    addTearDown(() => binding.setSurfaceSize(null));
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

    Future<void> until(String what, bool Function() ok, {int ms = 3000}) async {
      final sw = Stopwatch()..start();
      while (!ok()) {
        if (sw.elapsedMilliseconds > ms) fail('timed out waiting for $what (air: look ${show.air.value.look}, auto ${show.air.value.lookAuto})');
        await tester.pump(const Duration(milliseconds: 5));
      }
    }

    await until('the test playlist on the core', () => show.playlistId.value == 'test-ibadah' && show.air.value.playlist == 'test-ibadah', ms: 10000);
    Future<void> item(int i) async {
      final target = show.itemTarget(i)!;
      await until('documents', () => show.doc(target.presentationId) != null, ms: 5000);
      await show.send(target);
      await until('item $i on air', () => target.shownBy(show.air.value));
    }

    // Two pictures in the Song library without a look of their own: the full-picture look, Khotbah here.
    await item(1);
    await until('the automatic look', () => show.air.value.look == 'Khotbah' && show.air.value.lookAuto);
    expect(show.air.value.kind, ContentKind.CONTENT_KIND_FULL_PICTURE);
    await tester.pump(const Duration(milliseconds: 50));
    // the service strip: the preset follows the content
    expect(find.text('Display'), findsOneWidget);
    expect(find.text('Presentations'), findsWidgets);

    // A song without a look of its own: back to Lirik. The operator's pick holds within it; Auto ends it.
    await item(2);
    await until('Lirik for lyrics', () => show.air.value.look == 'Lirik' && show.air.value.lookAuto);
    await tester.tap(find.text('Display').first);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.bySemanticsLabel(RegExp(r'^(Khotbah|Presentations)\. ')).first);
    await until('the pick', () => show.air.value.look == 'Khotbah' && show.air.value.lookPicked);
    await show.send(show.nextShown!);
    await until('the next slide', () => show.air.value.slide == 1);
    expect((show.air.value.look, show.air.value.lookPicked), ('Khotbah', true));
    await tester.tap(find.text('Follow card'));
    await until('Auto', () => show.air.value.look == 'Lirik' && !show.air.value.lookPicked);

    // WOW - SLD BREAK TIME 2: each picture goes on after 7 s; the NEXT monitor counts down.
    await item(6);
    await until('the countdown', () => (show.advance.value?.seconds ?? 0) > 5);
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.textContaining(RegExp(r' · In \d+s')), findsOneWidget);
    final shot = env['MYPRESENTER_SHOT']?.replaceFirst(RegExp(r'\.png$'), '');
    if (shot != null) {
      final ro = tester.renderObject<RenderRepaintBoundary>(find.byKey(const Key('shot')));
      final img = await ro.toImage();
      File('$shot-autolook.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      stdout.writeln('screenshot: $shot-autolook.png');
    }
    final sw = Stopwatch()..start();
    await until('the loop going on by itself', () => show.air.value.slide == 1, ms: 9000);
    stdout.writeln('the second picture came up ${sw.elapsedMilliseconds} ms after the countdown showed more than 5 s');

    // Renaming a look: the strip, the slides and the live show follow; the same request back undoes it.
    Future<void> rename(String from, String to) async {
      final r = await client.request(Request(renameLook: RenameLook(from: from, to: to)));
      expect(r.hasError(), isFalse, reason: r.error.message);
      await until('$to on air', () => show.lib.value.looks.contains(to) && show.air.value.look == to);
    }

    await rename('Khotbah', 'Pengumuman');
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Posters & videos'), findsWidgets);
    expect(show.lib.value.looks.contains('Khotbah'), isFalse);
    await rename('Pengumuman', 'Khotbah');

    // Renaming a stage layout live: BREAK TIME 2's slides put "Slide" on the Stage Screen; it is
    // "Khotbah" on air at once, in the Stage panel too, and the request back undoes it.
    Future<void> renameStage(String from, String to) async {
      final r = await client.request(Request(renameStageLayout: RenameStageLayout(from: from, to: to)));
      expect(r.hasError(), isFalse, reason: r.error.message);
      await until('$to on the stage', () => show.lib.value.stageLayouts.contains(to) && show.air.value.stage.values.contains(to));
    }

    await tester.tap(find.text('Screens'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.textContaining(' · Slide'), findsWidgets);
    await renameStage('Slide', 'Khotbah');
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.textContaining(' · Khotbah'), findsWidgets);
    expect(show.lib.value.stageLayouts.contains('Slide'), isFalse);
    await renameStage('Khotbah', 'Slide');
  }, skip: noCore != null);
}
