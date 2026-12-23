import 'package:fixnum/fixnum.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide Action, Element;
import 'package:flutter_test/flutter_test.dart' hide group;
import 'package:mypresenter_ui/api/pb/api.pb.dart' hide Align;
import 'package:mypresenter_ui/design/widgets.dart';
import 'package:mypresenter_ui/edit/paste.dart';
import 'package:mypresenter_ui/edit/storyboard.dart' show EditInspector, Storyboard;
import 'package:mypresenter_ui/editors/output_picture.dart' show DraftPicture;
import 'package:mypresenter_ui/show/slide_tile.dart';
import 'package:mypresenter_ui/state/slides.dart';

import 'package:mypresenter_ui/show/playlist_pane.dart' show MpMenu;

import 'editors_fixture.dart' show editorLooks;
import 'support.dart';

const first =
    'Aku percaya kepada Allah,\nBapa yang Mahakuasa,\nKhalik langit dan bumi.\nDan kepada Yesus Kristus,\nAnak-Nya yang tunggal,\nTuhan kita.';
const second = 'Yang dikandung dari Roh Kudus,\nlahir dari anak dara Maria.';
const script = '$first\n\n$second';

Future<void> closeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 10));
}

void main() {
  testWidgets('Liturgi membatasi penggalan pada satu slide, termasuk sesudah disimpan', (tester) async {
    await tester.runAsync(loadFonts);
    window(tester, const Size(1366, 768));
    final (show, core) = await loadedRundown(tester, fake: FakeCore()..protocolMinor = 41);
    Presentation? saved;
    core.answer = (r) {
      if (r.hasEditPresentation()) {
        saved = r.editPresentation.ops.single.replace;
        return Response(
          done: Done(id: saved!.id, revision: Int64.ONE),
        );
      }
      if (r.hasSearchLibrary()) {
        return Response(
          libraryHits: LibraryHits(
            hits: [if (saved != null) LibraryHit(id: saved!.id, name: saved!.name, library: 'Liturgi', slides: 4, title: true)],
          ),
        );
      }
      return null;
    };
    show.onTelemetry(rundownTelemetry(slide: 0));
    await tester.pumpWidget(app(show, locale: const Locale('id')));
    await tester.pumpAndSettle();
    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder.first);
      await tester.tap(finder.first);
      await tester.pumpAndSettle();
    }

    await tester.sendKeyEvent(LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    await tap(find.text('Pustaka'));
    await tap(find.widgetWithText(MpButton, 'Liturgi'));
    await tap(find.widgetWithText(MpButton, 'Buat liturgi'));
    final fields = find.byType(EditableText);
    await tester.enterText(fields.first, 'Pengakuan Iman Rasuli');
    await tester.enterText(fields.last, script);
    await tester.pumpAndSettle();
    await tap(find.text('Bagi untuk Broadcast'));
    expect(find.text('2 slide layar jemaat · 4 penggalan'), findsOneWidget);
    Finder length(int part) => find.byKey(ValueKey('reading-length-0-$part'));
    expect(find.text('Batas slide layar jemaat'), findsOneWidget);
    await tap(length(0));
    expect(find.text('6 baris'), findsOneWidget);
    expect(find.text('7 baris'), findsNothing);
    await tap(find.text('3 baris'));
    await tap(length(1));
    expect(find.text('4 baris'), findsNothing);
    await tap(find.descendant(of: find.byType(MpMenu), matching: find.text('2 baris')));
    expect(length(2), findsNothing);
    await tap(find.text('Tuhan kita.'));
    expect(find.text('Broadcast · Penggalan 3 dari 3'), findsOneWidget);
    expect(find.textContaining('Kedua layar berganti'), findsOneWidget);
    await tap(find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Penggalan berikutnya')));
    expect(find.text('Broadcast · Penggalan 1 dari 1'), findsOneWidget);
    expect(find.byKey(const ValueKey('reading-length-0-0')), findsNothing);
    tester.view.physicalSize = const Size(960, 640);
    tester.platformDispatcher.textScaleFactorTestValue = 1.2;
    await tester.pumpAndSettle();
    await tap(find.widgetWithText(MpButton, 'Simpan ke pustaka'));
    final p = saved!;
    expect(p.liturgyScreenId, 'bc');
    expect(p.groups.map((g) => g.slides.length), [3, 1]);
    final cues = slidesInOrder(p);
    final audience = show.lib.value.screens.firstWhere((s) => s.id == 'scr');
    final broadcast = show.lib.value.screens.firstWhere((s) => s.id == 'bc');
    final lines = first.split('\n');
    expect(cues.map((c) => c.forScreen(broadcast).slide.elements.single.text.text), [
      lines.take(3).join('\n'),
      lines.skip(3).take(2).join('\n'),
      lines.last,
      second,
    ]);
    expect(cues.map((c) => c.forScreen(audience).slide.elements.single.text.text), [first, first, first, second]);
    expect(cues[0].forScreen(audience).slide, same(cues[2].forScreen(audience).slide));
    expect(core.sent, isEmpty);
    await closeApp(tester);
  });

  testWidgets('Live shows the next part and page change, reopens the same reading with no on-air edits', (tester) async {
    await tester.runAsync(loadFonts);
    window(tester, const Size(1366, 768));
    final previous = docs['r']!;
    addTearDown(() => docs['r'] = previous);
    final lines = first.split('\n');
    docs['r'] = Presentation(
      id: 'r',
      name: 'Pengakuan Iman Rasuli',
      library: 'Liturgi',
      liturgyScreenId: 'bc',
      groups: [
        group('page-1', '', [for (var i = 0; i < 6; i += 2) slide('s$i', lines.skip(i).take(2).join('\n'))]),
        group('page-2', '', [slide('s6', second)]),
      ],
    );
    for (final part in docs['r']!.groups.expand((g) => g.slides)) {
      part.size.addAll([1920, 1080]);
      part.elements.first.text
        ..rect.addAll([140, 760, 1640, 240])
        ..color.addAll([1, 1, 1, 1])
        ..size = 72;
    }
    final (show, core) = await loadedRundown(tester, fake: FakeCore()..protocolMinor = 41);
    void go(int page) => show.onTelemetry(rundownTelemetry(id: 'r', item: 'i4', slide: page));
    go(0);
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    expect(find.text('Audience stays on slide 1'), findsWidgets);
    expect(find.text('Part 2 of 3'), findsWidgets);
    expect(show.naturalNext?.index, 1);
    go(2);
    await tester.pumpAndSettle();
    expect(find.text('Both screens change'), findsWidgets);
    expect(show.naturalNext?.index, 3);
    go(3);
    await tester.pumpAndSettle();
    expect(find.byType(SlideTile), findsWidgets);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.byType(LiturgyPane), findsOneWidget);
    expect(find.text('Broadcast · Part 1 of 1'), findsOneWidget);
    expect(find.text('Unsaved'), findsNothing);
    expect(find.text('Saved'), findsOneWidget);
    await tester.tap(find.text('Go to text'));
    await tester.pumpAndSettle();
    final source = tester.widgetList<EditableText>(find.byType(EditableText)).last;
    expect(source.focusNode.hasFocus, isTrue);
    expect(source.controller.text.substring(source.controller.selection.baseOffset), second);
    expect(find.text('Save changes after this reading leaves the screen'), findsOneWidget);
    expect(tester.widget<MpButton>(find.widgetWithText(MpButton, 'Save changes')).onPressed, isNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(LiturgyPane), findsNothing);
    show.onTelemetry(rundownTelemetry(id: 'b', item: 'i5', slide: 0));
    await tester.pumpAndSettle();
    if (find.byType(EditInspector).evaluate().isEmpty) {
      await tester.sendKeyEvent(LogicalKeyboardKey.f12);
      await tester.pumpAndSettle();
    }
    tester.widget<EditInspector>(find.byType(EditInspector)).setup.looks.value = editorLooks();
    final reading = find.descendant(of: find.byType(Storyboard), matching: find.text(docs['r']!.name));
    expect(reading, findsWidgets);
    await tester.ensureVisible(reading.first);
    await tester.tap(reading.first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(MpButton, 'Edit layout'));
    await tester.pumpAndSettle();
    final thumbnails = {
      for (final picture in tester.widgetList<DraftPicture>(find.byType(DraftPicture)))
        if (picture.request?.width == 192) picture.request!.screenId: picture.request!.slide.elements.first.text.text,
    };
    // The layout inspector should show the same last reviewed reading,
    // even after Live has moved to a different card.
    expect(thumbnails['scr'], second);
    expect(thumbnails['bc'], second);
    expect(core.sent, isEmpty);
    await closeApp(tester);
  });
}
