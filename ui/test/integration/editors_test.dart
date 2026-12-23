// The editors' Apply against the real core, with a song on air (docs/ui/editors.md): a look's lower
// third restyled, a stage layout element moved and the on-air slide's text box moved (decision E5, one
// change at the drop) each reach the outputs without a skipped frame. The core redraws only the outputs
// whose picture changed (dirty tracking) and reports the frames skipped in the second after each change.
// Every real-core test sends NDI (the fixture has NDI screens): on the server run it inside `unshare -n`
// with only lo up. Skipped unless told where the core is:
//   MYPRESENTER_CORE=<target>/release/mypresenter flutter test test/integration/editors_test.dart
import 'dart:io';

import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/client.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart' hide Align;
import 'package:mypresenter_ui/state/show.dart';

import 'real_core.dart';

void main() {
  final binding = LiveTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  final noCore = env['MYPRESENTER_CORE'] == null;
  final fixture = '${Directory.current.parent.path}/core/tests/data/church-autolook.json';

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

  testWidgets('an editor Apply on air skips no frame: a look, a stage layout, a slide on air', (tester) async {
    final core = await runCore(library: fixture);
    late final ShowController show;
    Telemetry? current;
    final client = CoreClient(
      Uri.parse('ws://127.0.0.1:${core.port}/api'),
      onSnapshot: (s) => show.onSnapshot(s),
      onEvent: (e) => show.onEvent(e),
      onTelemetry: (t) {
        current = t;
        show.onTelemetry(t);
      },
    );
    show = ShowController(client);
    await client.start();
    addTearDown(client.close);
    // The library can arrive before the first confirmed Live position.
    await until(tester, 'the library and Live position', () => show.ready.value && client.link.value == Link.ok, ms: 20000);

    // a song on air, in the Lirik look
    final song = show.lib.value.presentations.values.firstWhere((p) => p.library.toLowerCase() == 'song' && p.slides > 1);
    await client.live(LiveCommand(goSlide: GoSlide(presentationId: song.id, index: 1)));
    await until(tester, 'the song on air', () => show.air.value.presentationId == song.id && show.air.value.slide == 1, ms: 5000);
    await wait(tester, 1500);

    // Keep measuring the remaining edits and the next take if one misses its frame budget.
    final reports = <String>[];
    Future<void> measured(String what) async {
      final before = core.lines.where((l) => l.contains('after the change at')).length;
      await until(tester, 'the apply of $what', () => core.lines.any((l) => l.startsWith('editor apply: $what')), ms: 5000);
      await until(tester, 'the report after $what', () => core.lines.where((l) => l.contains('after the change at')).length > before, ms: 5000);
      final report = core.lines.lastWhere((l) => l.contains('after the change at'));
      stdout.writeln('${core.lines.lastWhere((l) => l.startsWith('editor apply: $what'))} | $report');
      reports.add('$what | $report');
    }

    // 1. the look on air: the Broadcast lower third smaller, with the soft band
    final looks = (await client.request(Request(getLooks: GetLooks()))).looks;
    final lirik = looks.looks.firstWhere((l) => l.name == show.air.value.look);
    final edited = lirik.deepCopy()
      ..entrance = Entrance.ENTRANCE_WORDS
      ..entranceDurationMs = 1440
      ..revealDirection = RevealDirection.REVEAL_DIRECTION_CENTER
      ..afterMotion = AfterMotion.AFTER_MOTION_GROW
      ..motionAmount = MotionAmount.MOTION_AMOUNT_STANDARD
      ..lyricDefault = true;
    for (final r in edited.screens.where((r) => r.hasTemplate())) {
      for (final e in r.template.elements.where((e) => e.hasText())) {
        e.text.size -= 5;
      }
      r.band = Band(kind: BandKind.BAND_KIND_SOFT);
    }
    await client.request(Request(editLook: EditLook(look: edited)));
    await measured('look ${lirik.name}');

    final saved = (await client.request(Request(getLooks: GetLooks()))).looks.looks.firstWhere((l) => l.id == edited.id);
    expect((saved.entrance, saved.entranceDurationMs, saved.revealDirection, saved.afterMotion, saved.motionAmount, saved.lyricDefault),
        (edited.entrance, 1440, edited.revealDirection, edited.afterMotion, edited.motionAmount, true));

    // 2. the stage layout on the stage screen: its first element 10 px to the right
    final stage = show.air.value.stage.entries.firstWhere((e) => show.lib.value.screens.any((s) => s.id == e.key && s.name != 'Multiview')).value;
    final layout = looks.stageLayouts.firstWhere((l) => l.name == stage);
    final moved = layout.deepCopy();
    moved.elements.first.rect[0] += 10;
    await client.request(Request(editStageLayout: EditStageLayout(layout: moved)));
    await measured('stage layout ${layout.name}');

    // 3. the slide on air: its text box dropped 10 px lower, one change (decision E5)
    final doc = (await client.request(Request(getPresentation: GetPresentation(id: song.id)))).presentation;
    final slide = Doc(doc.presentation, doc.revision).order[1].slide;
    final els = [for (final e in slide.elements) e.deepCopy()];
    final box = els.indexWhere((e) => e.hasText());
    els[box].text.rect[1] += 10;
    await client.request(
      Request(
        editPresentation: EditPresentation(
          id: song.id,
          baseRevision: doc.revision,
          ops: [PresentationOp(setSlideElements: SlideElements(slideId: slide.id, elements: els))],
        ),
      ),
    );
    await measured('slide elements of ${song.id}');
    final after = (await client.request(Request(getPresentation: GetPresentation(id: song.id)))).presentation;
    expect(after.revision, doc.revision + Int64(1), reason: 'one change, one revision');

    // A saved animation belongs to the next take. Changes to the live preset never replay the line.
    expect(current!.entrance, lirik.entrance);
    await client.live(LiveCommand(goSlide: GoSlide(presentationId: song.id, index: 0)));
    await until(tester, 'the next lyric animating', () => show.air.value.slide == 0 &&
        current!.entrance == edited.entrance && current!.transitionProgress > 0 && current!.transitionProgress < 1);
    await until(tester, 'the fully readable lyric', () => current!.transitionProgress == 1);
    expect(reports, hasLength(3));
    expect(reports, everyElement(contains(': 0 frames skipped')));
  }, skip: noCore);
}
