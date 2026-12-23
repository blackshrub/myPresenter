// Goldens of layout v2's main screens at 1920 x 1032 and 1366 x 768, compared by eye with the approved
// prototype (docs/ui/ia.md). Rendered on Linux with Selawik; regenerate with
// flutter test --update-goldens test/v2_golden_test.dart and review the diff.
import 'dart:io';

import 'package:fixnum/fixnum.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart';
import 'package:mypresenter_ui/design/widgets.dart' show MpButton, MpChip, MpPartMark, MpSwitch;
import 'package:mypresenter_ui/show/chrome.dart';
import 'package:mypresenter_ui/show/keys.dart';
import 'package:mypresenter_ui/show/slide_tile.dart' show MpCard;
import 'package:mypresenter_ui/show/slides_pane.dart' show SlidesPane;
import 'package:mypresenter_ui/show/strip.dart' show ServiceStrip;
import 'package:mypresenter_ui/state/show.dart' show goSlide, ShowController;

import 'editors_fixture.dart' show editorLooks;
import 'support.dart';

void main() {
  final linux = Platform.isLinux;
  setUpAll(loadFonts);
  setUp(() => clockNow = () => DateTime(2026, 12, 13, 8, 18, 34));

  for (final (name, size) in [('live_1920', Size(1920, 1032)), ('live_1366', Size(1366, 768))]) {
    testWidgets('Live: a song on air, $name', (tester) async {
      window(tester, size);
      final (show, _) = await loadedSunday(tester);
      final a = sundayIndex('a');
      show.done.value = {1, 3};
      show.viewed.value = a;
      show.onTelemetry(
        telemetry(
          slide: 0,
          item: a,
          timers: [TimerState(name: 'P&W', remaining: 2486, running: true), TimerState(name: 'Khotbah', remaining: 2400)],
        ),
      );
      await tester.pumpWidget(app(show));
      await tester.pump(const Duration(milliseconds: 200));
      await expectLater(find.byType(Overlay).first, matchesGoldenFile('goldens/v2_$name.png'));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
    }, skip: !linux);
  }

  testWidgets('The Live strip fits the presentation preset and skips the imported Slides group', (tester) async {
    window(tester, const Size(1366, 768));
    final deck = Presentation(id: 'a', name: 'Opening', library: 'PPT', deck: DeckImport(file: 'Opening.pdf'), groups: [
      Group(id: 'pages', name: 'Slides', slides: [slide('p1', 'Part 1'), slide('p2', 'Part 2')]),
    ]);
    final core = FakeCore()..protocolMinor = 33;
    core.answer = (r) => r.hasGetPresentation() && r.getPresentation.id == deck.id
        ? Response(presentation: PresentationDoc(presentation: deck)) : null;
    final show = ShowController(core)..onSnapshot(snapshot())..onTelemetry(telemetry(slide: 0, item: 1, look: 'Khotbah'));
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    final strip = find.byType(ServiceStrip);
    final preset = find.descendant(of: strip, matching: find.text('Presentations'));
    expect(tester.renderObject<RenderParagraph>(preset).didExceedMaxLines, isFalse);
    expect(find.descendant(of: strip, matching: find.textContaining('slide 2')), findsOneWidget);
    expect(find.descendant(of: strip, matching: find.textContaining('Slides ·')), findsNothing);
    show.onTelemetry(telemetry(slide: 0, item: 1, look: 'Pengumuman'));
    await tester.pumpAndSettle();
    Finder media(String name) => find.descendant(of: strip, matching: find.text(name));
    expect(tester.renderObject<RenderParagraph>(media('Posters & videos')).didExceedMaxLines, isFalse);
    tester.view.physicalSize = const Size(1024, 560);
    await tester.pumpAndSettle();
    expect(tester.renderObject<RenderParagraph>(media('Media')).didExceedMaxLines, isFalse);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('Live: the Display tool open, one card per preset with the three screens', (tester) async {
    window(tester, const Size(1920, 1032));
    final (show, core) = await loadedSunday(tester);
    core.answer = (r) => r.hasGetLooks() ? Response(looks: editorLooks()) : null;
    final a = sundayIndex('a');
    show.viewed.value = a;
    show.onTelemetry(telemetry(slide: 0, item: a));
    await tester.pumpWidget(app(show));
    await tester.pump();
    await tester.tap(find.text('Display').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await expectLater(find.byType(Overlay).first, matchesGoldenFile('goldens/v2_live_display.png'));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }, skip: !linux);

  testWidgets('Live matches each section tab to the marks and fills of its slide captions', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, _) = await loaded(tester);
    show.onTelemetry(telemetry(slide: 0, item: 1));
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    (Color, Color) section(Finder parent) {
      final mark = find.descendant(of: parent, matching: find.byType(MpPartMark));
      expect(tester.getSize(mark), const Size(4, 16));
      final surface = find.descendant(of: parent, matching: find.byType(AnimatedContainer)).first;
      final fill = tester.widget<AnimatedContainer>(surface).decoration! as BoxDecoration;
      return (tester.widget<MpPartMark>(mark).color, fill.color!);
    }
    final cards = find.byWidgetPredicate((w) => w is MpCard && w.bar != null);
    final tabs = find.byWidgetPredicate((w) => w is MpChip && w.tint != null);
    expect(section(cards.at(0)), section(tabs.at(0)));
    expect(section(cards.at(1)), section(tabs.at(0)));
    expect(section(cards.at(2)), section(tabs.at(1)));
    expect(section(cards.at(0)).$2, isNot(section(cards.at(2)).$2));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('The minimum window keeps song sections whole and jumps to the selected repeat', (tester) async {
    window(tester, const Size(1024, 560));
    final (show, core) = await loaded(tester);
    show.onTelemetry(telemetry(slide: 0, item: 1));
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    final bridge = find.widgetWithText(MpChip, 'Bridge');
    expect(bridge.hitTestable(), findsOneWidget);
    expect(tester.getRect(bridge).right, lessThanOrEqualTo(tester.getRect(find.byType(SlidesPane)).right));
    show.onTelemetry(telemetry(slide: 0, item: 1)
      ..slides = 12
      ..groupOrder.addAll(['a-v1', 'a-c', 'a-v2', 'a-c', 'a-b', 'a-c', 'a-b']));
    await tester.pumpAndSettle();
    core.sent.clear();
    final more = find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'More song sections'));
    await tester.tap(more);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(core.sent, isEmpty);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(MpButton, 'Bridge · 2'));
    await tester.pumpAndSettle();
    expect(core.sent, [goSlide('a', 11)]);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('Live: output visibility is independent and preset shortcuts follow the visible order', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await loadedSunday(tester);
    core.protocolMinor = 14;
    final looks = editorLooks();
    core.answer = (r) => r.hasGetLooks() ? Response(looks: looks) : null;
    final snap = sundaySnapshot()
      ..looks.clear()
      ..looks.addAll(['Lirik', 'Tanpa Siaran', 'Ayat', 'Khotbah']);
    show.onSnapshot(snap);
    final item = sundayIndex('a');
    show.viewed.value = item;
    show.onTelemetry(telemetry(slide: 0, item: item));
    await tester.pumpWidget(app(show));
    await tester.pump();
    await tester.tap(find.text('Display').first);
    await tester.pumpAndSettle();
    expect(find.text('Hide content on Broadcast'), findsNothing);
    final broadcast = find.byWidgetPredicate((w) => w is MpSwitch && w.label == 'Broadcast');
    expect(broadcast, findsNothing);
    await tester.tap(find.text('Screens'));
    await tester.pumpAndSettle();
    await tester.tap(broadcast);
    await tester.pump();
    expect(core.sent.last.setOutputVisible.screenId, 'bc');
    expect(core.sent.last.setOutputVisible.visible, isFalse);
    await tester.tap(find.text('Presets'));
    await tester.pumpAndSettle();
    core.sent.clear();
    final second = Keys.look[1];
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(second.trigger);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pump();
    expect(core.sent.single.setDisplayPreset, 'Ayat');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  for (final (name, size) in [('edit_1920', Size(1920, 1032)), ('edit_1366', Size(1366, 768))]) {
    testWidgets('Edit: the rundown as a storyboard, a card open in the inspector, $name', (tester) async {
      window(tester, size);
      final (show, core) = await loadedRundown(tester);
      core.answer = (r) => r.hasGetLooks() ? Response(looks: editorLooks()) : null;
      if (name == 'edit_1366') {
        final rundown = show.lib.value.rundown('r1')!.deepCopy()..revision += Int64(1);
        rundown.segments.expand((s) => s.items).firstWhere((i) => i.id == 'i5').operatorNote =
            'Tampilkan sesudah slide pengumuman donor darah.';
        show.onEvent(Event(rundownChanged: RundownChanged(id: rundown.id, revision: rundown.revision, rundown: rundown)));
      }
      show.onTelemetry(rundownTelemetry(slide: 0));
      await tester.pumpWidget(app(show));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.f12);
      await tester.pump();
      await tester.tap(find.text('Lagu Kedua').first);
      await tester.pump(const Duration(milliseconds: 200));
      await expectLater(find.byType(Overlay).first, matchesGoldenFile('goldens/v2_$name.png'));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
    }, skip: !linux);
  }

  testWidgets('Edit: Ctrl+click and checkbox mode apply one display change to the selected cards', (tester) async {
    window(tester, const Size(1366, 768), text: 1.5);
    final (show, core) = await loadedRundown(tester);
    core.protocolMinor = 14;
    final looks = editorLooks();
    final ayat = looks.looks.firstWhere((look) => look.name == 'Ayat');
    final requests = <EditRundown>[];
    core.answer = (r) {
      if (r.hasGetLooks()) return Response(looks: looks);
      if (r.hasEditRundown()) {
        final edit = r.editRundown;
        requests.add(edit.deepCopy());
        final changed = edit.replace.deepCopy()..revision = edit.baseRevision + Int64.ONE;
        show.onEvent(Event(rundownChanged: RundownChanged(id: edit.id, revision: changed.revision, rundown: changed)));
        return Response(done: Done(id: edit.id, revision: changed.revision));
      }
      return null;
    };
    show.onTelemetry(rundownTelemetry(slide: 0));
    await tester.pumpWidget(app(show, locale: const Locale('id')));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lagu Kedua').first);
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.tap(find.text('Bacaan Alkitab').first);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.text('2 kartu dipilih'), findsOneWidget);
    if (linux) {
      await expectLater(find.byType(Overlay).first, matchesGoldenFile('goldens/v2_edit_card_selection_id.png'));
    }
    await tester.tap(find.text('Otomatis menurut jenis konten').last);
    await tester.pumpAndSettle();
    expect(find.text('Sembunyikan konten di Broadcast'), findsNothing);
    await tester.tap(find.text('Ayat Alkitab').last);
    await tester.pumpAndSettle();
    final changed = requests.single.replace.segments.expand((s) => s.items).toList();
    expect(changed.where((i) => i.hasPresentation() && i.presentation.displayPresetId == ayat.id).map((i) => i.id),
      unorderedEquals(['i4', 'i5']));
    expect(core.sent, isEmpty, reason: 'card preparation stays off air');
    await tester.tap(find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Selesai memilih kartu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Pilih kartu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lagu Kedua').first);
    await tester.pumpAndSettle();
    expect(find.text('1 kartu dipilih'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('Edit: the media library shows reusable items and file errors without sending a cue', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await loadedRundown(tester);
    core.protocolMinor = 14;
    final requested = <String>[];
    var motionPreviews = 0;
    final poster = File('test/fixtures/media-poster.jpg').readAsBytesSync();
    core.answer = (r) {
      if (r.hasMediaPoster()) {
        if (r.mediaPoster.motion) {
          motionPreviews++;
          return Response(mediaPoster: MediaPoster(jpeg: poster, motionFrames: [poster, poster]));
        }
        requested.add(r.mediaPoster.path);
        if (r.mediaPoster.path.contains('Arsip')) return Response(done: Done());
        return Response(mediaPoster: MediaPoster(jpeg: poster, duration: 78));
      }
      if (!r.hasListMedia()) return null;
      return Response(mediaShelf: MediaShelf(assets: [
        MediaAsset(name: 'Pembukaan', path: 'D:\\Media\\Pembukaan.mp4', video: true),
        MediaAsset(name: 'Sambutan', path: 'D:\\Media\\Sambutan.mp4', video: true),
        MediaAsset(name: 'Pengumuman', path: 'D:\\Media\\Pengumuman.png', missing: true),
        MediaAsset(name: 'CMG Blue', path: 'CMG Blue.mp4', video: true, background: true),
        for (var i = 1; i < 40; i++) MediaAsset(name: 'Arsip $i', path: 'D:\\Media\\Arsip $i.mp4', video: true),
      ]));
    };
    show.onTelemetry(rundownTelemetry(slide: 0));
    await tester.pumpWidget(app(show));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.f12);
    await tester.pump();
    await tester.tap(find.text('Library').first);
    await tester.pump();
    await tester.tap(find.text('Posters & videos'));
    await tester.pumpAndSettle();
    await tester.runAsync(() => precacheImage(MemoryImage(poster), tester.element(find.text('Posters & videos'))));
    await tester.pumpAndSettle();
    expect(requested, containsAll(['D:\\Media\\Pembukaan.mp4', 'D:\\Media\\Sambutan.mp4']));
    expect(requested.where((path) => path.endsWith('Pembukaan.mp4')), hasLength(1), reason: 'the card and detail share the result');
    expect(requested, isNot(contains('D:\\Media\\Arsip 39.mp4')));
    await tester.tap(find.text('Pembukaan').first);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Import file…'), findsOneWidget);
    expect(find.text('Praise & Worship'), findsNothing);
    expect(find.text('File missing'), findsOneWidget);
    expect(core.sent, isEmpty);
    await expectLater(find.byType(Overlay).first, matchesGoldenFile('goldens/v2_library_media_1366.png'));
    expect(motionPreviews, 0, reason: 'the grid shows still posters');
    expect(find.text('CMG Blue'), findsNothing);
    await tester.tap(find.text('Backgrounds'));
    await tester.pumpAndSettle();
    expect(find.text('CMG Blue'), findsWidgets);
    expect(find.text('Pembukaan'), findsNothing);
    await tester.tap(find.text('Play preview'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final timeline = find.byKey(const ValueKey('clip-timeline'));
    expect(timeline.hitTestable(), findsOneWidget);
    expect(motionPreviews, inInclusiveRange(1, 2), reason: 'only the current second and the next are buffered');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(timeline, findsNothing);
    final stopped = motionPreviews;
    await tester.tap(find.text('Posters & videos'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    expect(motionPreviews, stopped);
    expect(core.sent, isEmpty, reason: 'the preview stays off air');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }, skip: !linux);
}
