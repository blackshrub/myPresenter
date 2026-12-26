import 'dart:convert';
import 'dart:io';

import 'package:fixnum/fixnum.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide Action, Element;
import 'package:flutter_test/flutter_test.dart' hide group;
import 'package:mypresenter_ui/api/client.dart' show CoreError;
import 'package:mypresenter_ui/api/pb/api.pb.dart' hide Align;
import 'package:mypresenter_ui/design/widgets.dart';
import 'package:mypresenter_ui/edit/lyric_languages.dart';
import 'package:mypresenter_ui/l10n/strings_en.dart';
import 'package:mypresenter_ui/l10n/strings_id.dart';
import 'package:mypresenter_ui/edit/lyrics.dart' show lyricsOf;
import 'package:mypresenter_ui/editors/draw.dart' show drawFamily;
import 'package:mypresenter_ui/edit/storyboard.dart' show EditInspector, Storyboard;
import 'package:mypresenter_ui/editors/output_picture.dart' show DraftPicture;
import 'package:mypresenter_ui/edit/edit_screen.dart' show LyricsEditor;
import 'package:mypresenter_ui/show/playlist_pane.dart' show MpMenu;
import 'package:mypresenter_ui/state/slides.dart';
import 'package:mypresenter_ui/state/show.dart' show ShowController;

import 'support.dart';
import 'editors_fixture.dart' show editorLooks;

const english = [
  'In the stillness of the morning',
  'I can hear Your gentle call',
  'Every breath becomes a prayer',
  'Every step a song of praise',
];
const indo = ['Dalam heningnya pagi', 'Kudengar panggilan-Mu', 'Tiap napasku menjadi doa', 'Tiap langkahku memuji-Mu'];

void main() {
  test('The myPlan song contract reopens as editable desktop lyrics with the same cues', () {
    final payload = jsonDecode(File('../contracts/myplan/lyrics.json').readAsStringSync());
    final doc = Presentation()..mergeFromProto3Json(payload);
    expect(doc.toProto3Json(), payload);
    expect(LyricLanguagesPane.canOpen(doc), isTrue);
    expect(lyricsOf(doc), '[Verse]\nPagi baru\n\nTerang datang\n\n[Chorus]\nBersama');
    final cues = slidesInOrder(doc);
    expect(cues.map((cue) => cue.slide.id), ['v1', 'v2', 'c1', 'blank', 'v1', 'v2']);
    expect(cues[1].text, '光来了\n(Light comes)\n(Terang datang)');
    expect(cues[2].text, '一起\n(Together)\n(Bersama)');
    expect(cues.last.slide.lyricLanguages.continuationOf, 'v1');
  });

  testWidgets('Editing a myPlan continuation keeps the authored slides and their individual layers', (tester) async {
    window(tester, const Size(1366, 768));
    final before = docs['a']!;
    addTearDown(() => docs['a'] = before);
    final song = Presentation()
      ..mergeFromProto3Json(jsonDecode(File('../contracts/myplan/lyrics.json').readAsStringSync()))
      ..id = 'a';
    song.groups.first.slides[1].label = 'Second cue';
    for (final s in song.groups.expand((g) => g.slides).where((s) => s.hasLyricLanguages())) {
      s.lyricLanguages.pairsPerSlide = 2;
    }
    docs['a'] = song;
    final (show, core) = await loadedRundown(tester, fake: FakeCore()..protocolMinor = 68);
    Presentation? saved;
    core.answer = (request) {
      if (request.hasGetLooks()) return Response(looks: editorLooks());
      if (!request.hasEditPresentation()) return null;
      saved = request.editPresentation.ops.single.replace;
      return Response(done: Done(id: 'a', revision: Int64(2)));
    };
    show.onTelemetry(rundownTelemetry(slide: 0));
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    show.onTelemetry(rundownTelemetry(id: 'b', item: 'i5', slide: 0));
    await tester.pumpAndSettle();
    final row = find.byWidgetPredicate((w) => w is MpTextField && w.name == 'English line 2');
    final field = find.descendant(of: row, matching: find.byType(EditableText));
    expect(tester.widget<EditableText>(field).controller.text, 'Light comes');
    await tester.enterText(field, 'Here comes the light');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(MpButton, 'Save changes'));
    await tester.pumpAndSettle();
    final expected = song.deepCopy();
    expected.groups.first.slides[1].lyricLanguages.translations.first.text = 'Here comes the light';
    expect(saved?.toProto3Json(), expected.toProto3Json());
  });

  test('language suggestions include uncertain and mixed text', () {
    final shared = jsonDecode(File('../contracts/myplan/languages.json').readAsStringSync()) as Map;
    expect([for (final l in shared['languages']) l['code']], songLanguages);
    for (final l in shared['languages']) {
      expect((SEn().songLanguage(l['code']), SId().songLanguage(l['code'])), (l['en'], l['id']));
    }
    for (final g in shared['guesses']) {
      expect((g['text'], detectLyricLanguage(g['text'])), (g['text'], g['code']));
    }
    expect(songLanguageChoices(SEn(), 90).map((c) => c.$1), ['id', 'en', 'zh']);
    expect(songLanguageChoices(SEn(), 90, current: 'es').last, ('es', 'Spanish'));
    expect(songLanguageChoices(SId(), 91).take(5).map((c) => c.$2), ['Indonesia', 'Inggris', 'Mandarin', 'Afrikaans', 'Batak Toba']);
    expect(detectLyricLanguage(english.join('\n')), 'en');
    expect(detectLyricLanguage(indo.join('\n')), 'id');
    expect(detectLyricLanguage('我爱你'), 'zh');
    expect(detectLyricLanguage('Alleluia'), isNull);
    expect(detectLyricLanguage('我爱你 In the morning'), isNull);
  });

  testWidgets('A new translation uses the language from this myPlan card', (tester) async {
    window(tester, const Size(1366, 768));
    final core = FakeCore()..protocolMinor = 46;
    final snap = sundayRundownSnapshot();
    snap.rundowns.first.segments[2].items.first..libraryCategory = 'Song'..sungLanguage = 'zh';
    final show = ShowController(core)..onSnapshot(snap);
    core.answer = (r) => r.hasGetLooks() ? Response(looks: editorLooks()) : null;
    show.onTelemetry(rundownTelemetry(slide: 0));
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(MpButton, 'Add translation'));
    await tester.pumpAndSettle();
    expect(find.byType(LyricLanguagesPane), findsOneWidget);
    final pane = tester.widget<LyricLanguagesPane>(find.byType(LyricLanguagesPane));
    expect(pane.card?.sungLanguage, 'zh');
    expect(find.text('Chinese'), findsWidgets);
    expect(find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Paste lyrics · English')), findsWidgets);
    expect(show.doc('a')!.presentation.groups.first.slides.first.hasLyricLanguages(), isFalse);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('A translation previews before Apply and a lost save reply is verified once', (tester) async {
    window(tester, const Size(1366, 768));
    final before = docs['a']!;
    addTearDown(() => docs['a'] = before);
    docs['a'] = Presentation(id: 'a', library: 'Song', name: 'Morning', groups: [
      group('g1', 'Verse', [slide('v1', english.join('\n'))]),
    ]);
    final (show, core) = await loadedRundown(tester, fake: FakeCore()..protocolMinor = 46);
    var writes = 0, reads = 0;
    core.answer = (r) {
      if (r.hasGetLooks()) return Response(looks: editorLooks());
      if (r.hasGetPresentation() && r.getPresentation.id == 'a' && writes > 0) {
        reads++;
        return Response(presentation: PresentationDoc(presentation: docs['a'], revision: Int64(2)));
      }
      if (!r.hasEditPresentation()) return null;
      final edit = r.editPresentation;
      writes++;
      docs['a'] = edit.ops.single.replace.deepCopy();
      show.onEvent(Event(presentationChanged: PresentationChanged(id: 'a', revision: Int64(2), ops: edit.ops,
          summary: show.lib.value.presentations['a']!.deepCopy()..revision = Int64(2))));
      throw CoreError(ErrorCode.ERROR_CODE_CORE_UNAVAILABLE, 'connection closed');
    };
    show.onTelemetry(rundownTelemetry(slide: 0));
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    Future<void> tap(Finder f) async {
      await tester.ensureVisible(f.first);
      await tester.tap(f.first);
      await tester.pumpAndSettle();
    }
    Finder button(String label) => find.widgetWithText(MpButton, label);
    await tap(button('Add translation'));
    show.onTelemetry(rundownTelemetry(id: 'b', item: 'i5', slide: 0));
    await tester.pumpAndSettle();
    await tap(find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Paste lyrics · Indonesian')));
    final bulk = find.descendant(of: find.byType(LyricsEditor), matching: find.byType(EditableText));
    await tester.enterText(bulk, '[Verse]\n${indo.join('\n')}');
    await tester.pumpAndSettle();
    final sample = tester.widget<DraftPicture>(find.byType(DraftPicture).first).request!.slide;
    expect(sample.lyricLanguages.translations.single.text, indo.join('\n'));
    expect(writes, 0);
    await tap(button('Apply'));
    tester.view.physicalSize = const Size(1024, 560);
    await tester.pumpAndSettle();
    final row = find.byWidgetPredicate((w) => w is MpTextField && w.name == 'Indonesian line 4');
    final input = find.descendant(of: row, matching: find.byType(EditableText));
    await tester.enterText(input, '');
    await tester.pumpAndSettle();
    expect(tester.widget<MpButton>(button('Save changes')).onPressed, isNull);
    await tap(button('Find empty line'));
    expect(tester.widget<EditableText>(input).focusNode.hasFocus, isTrue);
    expect(input.hitTestable(), findsOneWidget);
    await tester.enterText(input, indo.last);
    await tester.pumpAndSettle();
    expect(find.text('Unsaved'), findsOneWidget);
    expect(find.text('Find empty line'), findsNothing);
    await tap(button('Save changes'));
    expect(writes, 1);
    expect(reads, greaterThan(0));
    expect(find.byType(LyricLanguagesPane), findsNothing);
    expect(find.textContaining('connection closed'), findsNothing);
    expect(core.sent, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('Wrapped translations stay paired on Enter, paste and a jump to a distant gap', (tester) async {
    window(tester, const Size(1024, 560));
    await tester.runAsync(loadFonts);
    final before = docs['a']!;
    addTearDown(() => docs['a'] = before);
    final original = List.generate(21, (i) => i.isEven ? english.first : 'Amen');
    final words = List.generate(21, (i) => '${indo.first} kami bernyanyi bersama $i');
    final chinese = List.filled(21, '今天我们来到');
    docs['a'] = Presentation(id: 'a', library: 'Song', name: 'Morning', groups: [
      group('g1', 'Verse', [for (var i = 0; i < original.length; i++) slide('v$i', original[i])]),
    ]);
    final (show, core) = await loadedRundown(tester, fake: FakeCore()..protocolMinor = 48);
    core.answer = (r) => r.hasGetLooks() ? Response(looks: editorLooks()) : null;
    show.onTelemetry(rundownTelemetry(slide: 0));
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    Future<void> tap(String label) async {
      final button = find.byWidgetPredicate((w) => w is MpButton && (w.label == label || tipNamed(w.tooltip, label)));
      await tester.tap(button.first);
      await tester.pumpAndSettle();
    }
    Future<void> apply(List<String> lines) async {
      final bulk = find.descendant(of: find.byType(LyricsEditor), matching: find.byType(EditableText));
      await tester.enterText(bulk, lines.join('\n'));
      await tester.pumpAndSettle();
      await tap('Apply');
    }
    Finder field(String label) => find.byWidgetPredicate((w) => w is MpTextField && w.name == label);
    Finder input(String label) => find.descendant(of: field(label), matching: find.byType(EditableText));
    await tap('Add translation');
    show.onTelemetry(rundownTelemetry(id: 'b', item: 'i5', slide: 0));
    await tester.pumpAndSettle();
    await tap('Paste lyrics · Indonesian');
    await apply(words);
    await tap('Add language');
    await apply(chinese);
    final first = field('Indonesian line 1');
    expect(tester.getSize(first).height, greaterThan(32));
    expect(tester.getSize(first).height, tester.getSize(field('Chinese line 1')).height);
    await tester.showKeyboard(input('Indonesian line 1'));
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(tester.widget<EditableText>(input('Indonesian line 2')).focusNode.hasFocus, isTrue);
    expect(tester.widget<MpTextField>(first).controller.text, words.first);
    await tap('Paste lyrics · Indonesian');
    await apply(words);
    expect(find.text('2 / 21'), findsOneWidget);
    final list = find.descendant(of: find.byType(LyricLanguagesPane), matching: find.byType(ListView)).first;
    await tester.dragUntilVisible(input('Indonesian line 19'), list, const Offset(0, -190));
    await tester.enterText(input('Indonesian line 19'), '');
    await tester.pumpAndSettle();
    expect(find.text('Find empty line'), findsOneWidget);
    await tester.drag(list, const Offset(0, 3000));
    await tester.pumpAndSettle();
    await tap('Find empty line');
    final gap = input('Indonesian line 19');
    expect(gap.hitTestable(), findsOneWidget);
    expect(tester.widget<EditableText>(gap).focusNode.hasFocus, isTrue);
    await tester.enterText(gap, words[18]);
    await tester.pumpAndSettle();
    final sample = tester.widget<DraftPicture>(find.byType(DraftPicture).first).request!.slide;
    expect(sample.lyricLanguages.translations.first.text, words[18]);
    expect(sample.lyricLanguages.translations.last.text, chinese[18]);
    expect(sample.elements.first.text.text, original[18]);
    expect(core.sent, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('swap roles and pair counts without modifying the source or crossing an authored slide', (tester) async {
    await tester.runAsync(loadFonts);
    final originalFont = drawFamily;
    drawFamily = (_) => 'Segoe UI Variable Display';
    addTearDown(() => drawFamily = originalFont);
    window(tester, const Size(1366, 768));
    final before = docs['a']!;
    addTearDown(() => docs['a'] = before);
    docs['a'] = Presentation(
      id: 'a',
      library: 'Song',
      name: 'In the Morning Light',
      groups: [
        group('g1', 'Verse', [
          slide('v1', english.take(2).join('\n'), actions: [Action(audienceLook: 'Lirik')]),
        ]),
        group('g2', 'Chorus', [slide('c1', english.skip(2).join('\n'))]),
      ],
    );
    for (final c in docs['a']!.groups.expand((g) => g.slides)) {
      c.size.addAll([1920, 1080]);
      c.elements.first.text
        ..rect.addAll([140, 110, 1640, 860])
        ..color.addAll([1, 1, 1, 1])
        ..size = 92
        ..font = 'Noto Sans';
    }
    final (show, core) = await loadedRundown(tester, fake: FakeCore()..protocolMinor = 41);
    final saves = <Presentation>[];
    core.answer = (r) {
      if (r.hasGetPresentation() && r.getPresentation.id == 'a' && saves.isNotEmpty) {
        return Response(
          presentation: PresentationDoc(presentation: saves.last, revision: Int64(saves.length + 1)),
        );
      }
      if (!r.hasEditPresentation()) return null;
      expect(r.editPresentation.protectLiveLyrics, isTrue);
      final p = r.editPresentation.ops.single.replace;
      docs['a'] = p;
      saves.add(p);
      return Response(
        done: Done(id: p.id, revision: Int64(saves.length + 1)),
      );
    };
    show.onTelemetry(rundownTelemetry(slide: 0));
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder.first);
      await tester.tap(finder.first);
      await tester.pumpAndSettle();
    }

    Finder button(String label) => find.widgetWithText(MpButton, label);
    Finder menu(String label) => find.descendant(of: find.byType(MpMenu), matching: button(label));
    Future<void> open() async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
    }

    await open();
    await tap(button('Add translation'));
    expect(find.byType(LyricLanguagesPane), findsOneWidget);
    expect(tester.widget<MpButton>(button('Save changes')).onPressed, isNull);
    show.onTelemetry(rundownTelemetry(id: 'b', item: 'i5', slide: 0));
    await tester.pumpAndSettle();
    await tap(find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Paste lyrics · Indonesian')));
    final bulk = find.descendant(of: find.byType(LyricsEditor), matching: find.byType(EditableText));
    await tester.enterText(bulk, indo.take(3).join('\n'));
    await tester.pumpAndSettle();
    expect(tester.widget<MpButton>(button('Apply')).onPressed, isNull);
    await tester.enterText(bulk, '[Verse]\n${indo.take(2).join('\n')}\n\n[Chorus]\n${indo.skip(2).join('\n')}');
    await tester.pumpAndSettle();
    await tap(button('Apply'));
    await tap(button('English'));
    await tap(menu('Indonesian'));
    await tap(button('Keep song slides'));
    await tap(menu('1 pair per slide'));
    expect(find.text('Cue text only'), findsOneWidget);
    await tap(button('Indonesian · Main'));
    final removeColor = DefaultTextStyle.of(tester.element(find.text('Remove language'))).style.color!;
    expect(removeColor.r, greaterThan(removeColor.g * 1.6));
    await tap(menu('Remove language'));
    expect(find.text('Remove the “Indonesian” column?'), findsOneWidget);
    expect(DefaultTextStyle.of(tester.element(find.text('Remove language'))).style.color, removeColor);
    await tap(button('Cancel'));
    expect(find.text('Indonesian · Main'), findsOneWidget);
    await tap(button('Add language'));
    await tester.enterText(bulk, '我爱你');
    await tester.pumpAndSettle();
    await tap(button('Cancel'));
    expect(find.text('Add language'), findsOneWidget);
    tester.view.physicalSize = const Size(1024, 660);
    tester.platformDispatcher.textScaleFactorTestValue = 1.2;
    await tester.pumpAndSettle();
    await tap(button('Save changes'));
    expect(saves, hasLength(1));
    final cues = slidesInOrder(saves.first);
    expect(cues.map((c) => c.text), [for (var i = 0; i < 4; i++) '${indo[i].replaceAll('-', '-\u2060')}\n(${english[i]})']);
    expect(cues.map((c) => c.slide.elements.first.text.text), english);
    expect(cues.map((c) => c.slide.lyricLanguages.translations.single.text), indo);
    expect(cues[1].slide.actions, isEmpty);
    expect(cues[1].slide.lyricLanguages.continuationOf, 'v1');
    expect(core.sent, isEmpty);
    show.onEvent(
      Event(
        presentationChanged: PresentationChanged(id: 'a', revision: Int64(saves.length + 1)),
      ),
    );
    await tester.pumpAndSettle();
    show.onTelemetry(rundownTelemetry(slide: 1));
    tester.view.physicalSize = const Size(1366, 768);
    tester.platformDispatcher.textScaleFactorTestValue = 1;
    show.showLiveItem();
    await tester.sendKeyEvent(LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    await open();
    expect(find.byType(LyricLanguagesPane), findsOneWidget);
    expect(find.text('2 / 4'), findsOneWidget);
    show.onTelemetry(rundownTelemetry(id: 'b', item: 'i5', slide: 0));
    await tester.pumpAndSettle();
    await tap(button('1 pair per slide'));
    await tap(menu('Up to 2 pairs per slide'));
    await tap(button('Indonesian'));
    await tap(menu('English'));
    await tap(button('Save changes'));
    expect(saves, hasLength(2));
    final restored = slidesInOrder(saves.last);
    expect(restored.map((c) => c.slide.id), ['v1', 'c1']);
    expect(restored.first.text, '${english[0]}\n(${indo[0]})\n${english[1]}\n(Kudengar panggilan-\u2060Mu)');
    expect(restored.first.slide.actions.single.audienceLook, 'Lirik');
    show.onEvent(
      Event(
        presentationChanged: PresentationChanged(id: 'a', revision: Int64(saves.length + 1)),
      ),
    );
    await tester.pumpAndSettle();
    show.onTelemetry(rundownTelemetry(slide: 0));
    show.showLiveItem();
    await tester.sendKeyEvent(LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    expect(show.doc('a')!.presentation.groups.first.slides.first.hasLyricLanguages(), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    final setup = tester.widget<EditInspector>(find.byType(EditInspector)).setup;
    setup.looks.value = editorLooks();
    await tap(find.descendant(of: find.byType(Storyboard), matching: find.text('In the Morning Light')));
    await tap(find.widgetWithText(MpDisclosureRow, 'Display preset'));
    await tap(find.textContaining('Edit preset'));
    final example = tester
        .widgetList<DraftPicture>(find.byType(DraftPicture))
        .singleWhere((w) => w.request?.width == 1280)
        .request!;
    expect(example.slide.lyricLanguages.primary, 'en');
    expect(example.slide.lyricLanguages.translations.single.text, indo.take(2).join('\n'));
    await tap(find.widgetWithText(MpDisclosureRow, 'Slide text'));
    expect(find.text('Translation'), findsOneWidget);
    expect(core.sent, isEmpty);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });
}
