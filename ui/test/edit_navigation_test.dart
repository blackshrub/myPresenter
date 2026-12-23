import 'dart:async';
import 'dart:io';

import 'package:fixnum/fixnum.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/client.dart' show CoreError, Link;
import 'package:mypresenter_ui/api/pb/api.pb.dart'
    show DisplayPreset, ErrorCode, Event, GeneratedMessageGenericExtensions, PresentationChanged, Request, Response;
import 'package:mypresenter_ui/design/widgets.dart';
import 'package:mypresenter_ui/state/show.dart' show itemLabel;
import 'package:mypresenter_ui/edit/edit_screen.dart' show EditScreen, LyricPreviewHead;
import 'package:mypresenter_ui/edit/storyboard.dart';
import 'package:mypresenter_ui/editors/output_preview.dart' show CardLayoutLink, OutputPreview;
import 'package:mypresenter_ui/plan/plan.dart' show CheckRun, Finding, FindingKind;
import 'package:mypresenter_ui/settings/fields.dart' show CommitField;
import 'package:mypresenter_ui/show/playlist_pane.dart' show MpActionMenu, MpMenu;
import 'package:mypresenter_ui/show/chrome.dart' show SearchField;
import 'package:mypresenter_ui/editors/canvas.dart' show EditCanvas;
import 'package:mypresenter_ui/editors/fields.dart' show SlidePicker;
import 'package:mypresenter_ui/editors/output_picture.dart' show DraftPicture;
import 'package:mypresenter_ui/api/pb/api.pb.dart' as pb;

import 'editors_fixture.dart' show editorLooks;
import 'live_safety_test.dart' show done, key, live;
import 'support.dart';

class _DelayedCard extends FakeCore {
  Completer<void>? waitForReading;
  bool failOnce = false;

  @override
  Future<Response> request(Request r, {Duration timeout = const Duration(seconds: 5)}) async {
    if (r.hasGetPresentation() && r.getPresentation.id == 'r') {
      final delay = waitForReading;
      waitForReading = null;
      if (delay != null) await delay.future;
      if (failOnce) {
        failOnce = false;
        throw CoreError(ErrorCode.ERROR_CODE_CORE_UNAVAILABLE, 'offline');
      }
    }
    return super.request(r, timeout: timeout);
  }
}

class _BibleCore extends FakeCore {
  String? firstVerse;
  bool singleVerse = false;
  pb.FitText? measured;
  int parts = 2;
  @override
  Future<Response> request(Request r, {Duration timeout = const Duration(seconds: 5)}) async {
    if (r.hasGetLooks()) return Response(looks: editorLooks());
    if (r.hasFitText() && r.fitText.hasVerse()) {
      measured = r.fitText;
      return Response(textFit: pb.TextFit(verseParts: parts, constrainedScreens: ['Broadcast']));
    }
    final response = await super.request(r, timeout: timeout);
    if (!response.hasPresentation() || response.presentation.presentation.id != 'r') return response;
    final copy = response.deepCopy();
    final p = copy.presentation.presentation..bibleReference = 'Luke 2:10–12';
    if (singleVerse) {
      p.groups.removeRange(1, p.groups.length);
      final slides = p.groups.first.slides;
      slides.removeRange(1, slides.length);
    }
    for (final (i, slide) in p.groups.first.slides.indexed) {
      slide.size.addAll([1920, 1080]);
      slide.label = 'Luke 2:${10 + i}';
      if (i == 0 && firstVerse != null) slide.elements.first.text.text = firstVerse!;
      slide.elements.first.text..name = 'Scripture verse'..rect.addAll([190, 120, 1540.25, 660]);
      slide.elements.add(pb.Element(text: pb.TextBox(name: 'Scripture reference',
        text: slide.label, rect: [190, 804, 1540, 130])));
    }
    return copy;
  }
}

void main() {
  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets('A PDF preview can recover on the same page without importing or airing it', (tester) async {
    final deck = reading()..library = 'PPT';
    final slide = deck.groups.first.slides.first;
    slide.size..clear()..addAll([1920, 3162]);
    slide.elements..clear()..add(pb.Element(image: pb.Image(
      path: 'imports/001.png', opacity: 1, rect: [0, 0, 1920, 3162])));
    slide.sourceText = pb.SourceText(paragraphs: ['Search layer only']);
    final fake = FakeCore()..protocolMinor = 33;
    final bytes = File('test/fixtures/media-poster.jpg').readAsBytesSync();
    final frames = <pb.RenderOutput>[];
    final posters = <String>[];
    var imports = 0;
    Response? answer(Request r) {
      if (r.hasImportPlanAttachment()) imports++;
      if (r.hasGetPresentation() && r.getPresentation.id == deck.id) {
        return Response(presentation: pb.PresentationDoc(presentation: deck));
      }
      if (r.hasRenderOutput() && r.renderOutput.slide.id == slide.id) {
        frames.add(r.renderOutput);
        if (frames.length == 1) throw CoreError(ErrorCode.ERROR_CODE_CORE_UNAVAILABLE, 'timeout');
        return Response(outputPicture: pb.OutputPicture(png: bytes));
      }
      if (r.hasMediaPoster()) {
        posters.add(r.mediaPoster.path);
        return Response(mediaPoster: pb.MediaPoster(jpeg: bytes));
      }
      return null;
    }
    fake.answer = answer;
    final (_, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: fake);
    final previous = core.answer;
    core.answer = (r) => answer(r) ?? previous?.call(r);
    await key(tester, LogicalKeyboardKey.f12);
    await tap(tester, find.descendant(of: find.byType(Storyboard), matching: find.text(deck.name)).first);
    final retry = find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Retry preview'));
    // The fallback poster is scheduled after the failed output frame.
    await tester.pump(Duration.zero);
    expect(posters, contains('imports/001.png'));
    expect(find.text('Search layer only'), findsNothing);
    expect(retry, findsOneWidget);
    await tap(tester, retry);
    await tester.pump(Duration.zero);
    final picture = find.descendant(of: find.byType(OutputPreview), matching: find.byType(RawImage));
    for (var i = 0; i < 30 && picture.evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    expect(frames, hasLength(2));
    expect(picture, findsOneWidget);
    expect(frames.last, frames.first);
    expect(retry, findsNothing);
    expect(imports, 0);
    expect(edits, isEmpty);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('An exact PDF page beats a text hit and follows the slide editor in both directions', (tester) async {
    final deck = reading()
      ..library = 'PPT'
      ..deck = pb.DeckImport(pictures: pb.DeckPictures.DECK_PICTURES_PDF, file: 'Sermon.pdf');
    deck.groups.first
      ..name = 'Slides'
      ..slides.clear()
      ..slides.addAll([for (var i = 1; i <= 30; i++) pb.Slide(
        id: 'page-$i', size: [1920, 1080], enabled: true,
        elements: [pb.Element(image: pb.Image(path: 'imports/$i.png', opacity: 1, rect: [0, 0, 1920, 1080]))],
        sourceText: pb.SourceText(paragraphs: [i == 9 ? 'Romans 8:28' : 'Page $i']),
      )]);
    final fake = FakeCore()..protocolMinor = 46;
    final bytes = File('test/fixtures/media-poster.jpg').readAsBytesSync();
    Response? answer(Request r) {
      if (r.hasGetPresentation() && r.getPresentation.id == deck.id) {
        return Response(presentation: pb.PresentationDoc(presentation: deck, revision: Int64.ONE));
      }
      if (r.hasMediaPoster()) return Response(mediaPoster: pb.MediaPoster(jpeg: bytes));
      if (r.hasRenderOutput()) return Response(outputPicture: pb.OutputPicture(png: bytes));
      return null;
    }
    fake.answer = answer;
    final (_, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: fake);
    final previous = core.answer;
    core.answer = (r) => answer(r) ?? previous?.call(r);
    await key(tester, LogicalKeyboardKey.f12);
    await tap(tester, find.descendant(of: find.byType(Storyboard), matching: find.text(deck.name)).first);
    final picker = find.byType(SlidePicker);
    await tap(tester, picker);
    await tester.enterText(find.byWidgetPredicate((w) => w is MpTextField && w.focusNode.hasFocus), '28');
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(tester.widget<SlidePicker>(picker).index, 27);
    await tap(tester, find.text('Edit slides'));
    expect(find.text('PDF'), findsOneWidget);
    expect(find.text('Slide 28 of 30'), findsOneWidget);
    await tap(tester, find.text('28').hitTestable().first);
    await key(tester, LogicalKeyboardKey.arrowDown);
    await key(tester, LogicalKeyboardKey.arrowDown);
    expect(find.text('Slide 30 of 30'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.home);
    await tester.pumpAndSettle();
    expect(find.text('1').hitTestable(), findsWidgets);
    await key(tester, LogicalKeyboardKey.end);
    await tester.pumpAndSettle();
    expect(find.text('30').hitTestable(), findsWidgets);
    await tap(tester, find.text('Back to rundown'));
    expect(tester.widget<SlidePicker>(picker).index, 29);
    expect(core.sent, isEmpty);
    expect(edits, isEmpty);
    await done(tester);
  });

  for (final pictures in [false, true]) {
    testWidgets('Edit arrow keys preview adjacent cards in ${pictures ? 'pictures' : 'list'} without changing Live', (tester) async {
      if (pictures) {
        tester.binding.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue);
      }
      final next = pictures ? LogicalKeyboardKey.arrowRight : LogicalKeyboardKey.arrowDown;
      final previous = pictures ? LogicalKeyboardKey.arrowLeft : LogicalKeyboardKey.arrowUp;
      final (_, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 56);
      tester.view.physicalSize = const Size(1093, 566);
      await key(tester, LogicalKeyboardKey.f12);
      await tester.pumpAndSettle();
      if (pictures) await tap(tester, find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Show pictures')));
      final board = find.byType(Storyboard);
      final view = tester.widget<Storyboard>(board).view;
      final reading = find.descendant(of: board, matching: find.text('Bacaan Alkitab'));
      await tap(tester, reading);
      await key(tester, next);
      await tester.pumpAndSettle();
      expect(view.plan.selectedItem.value, 7);
      await key(tester, next);
      await tester.pumpAndSettle();
      expect(view.plan.selectedItem.value, 10, reason: 'skip segment headings, including the empty segment');
      expect(find.descendant(of: board, matching: find.text('Lagu Kedua')).last.hitTestable(), findsOneWidget);
      await key(tester, previous);
      await tester.pumpAndSettle();
      expect(view.plan.selectedItem.value, 7);
      await tap(tester, find.descendant(of: find.byType(EditInspector), matching: find.text('Lagu Kedua')).first);
      await key(tester, previous);
      expect(view.plan.selectedItem.value, 7);
      expect(tester.widget<MpTextField>(find.byType(MpTextField).first).focusNode.hasFocus, isTrue);
      await key(tester, LogicalKeyboardKey.escape);
      expect(edits, isEmpty);
      expect(core.sent, isEmpty);
      await done(tester);
    });
  }

  testWidgets('Edit lyrics follows a newly selected song even before the inspector repaints', (tester) async {
    final (_, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 56);
    await key(tester, LogicalKeyboardKey.f12);
    final board = find.byType(Storyboard);
    Finder row(String name) => find.descendant(of: board, matching: find.text(name)).first;
    await tap(tester, row('Lagu Kedua'));
    // Both pointer events can arrive before the next frame on a busy booth.
    await tester.tap(row('Lagu Pembuka'));
    await tester.tap(find.text('Edit lyrics'));
    await tester.pumpAndSettle();
    final editor = tester.widget<EditScreen>(find.byType(EditScreen));
    expect(editor.card!.songId, 'a');
    expect(editor.edit.doc!.id, editor.card!.songId);
    expect(find.text('Song order'), findsOneWidget);
    await tap(tester, find.text('Back to rundown'));
    await tester.tap(row('Bacaan Alkitab'));
    await tester.tap(find.text('Edit lyrics'));
    await tester.pumpAndSettle();
    expect(find.byType(EditScreen), findsNothing, reason: 'the new card uses a different action');
    expect(find.text('Edit slides'), findsOneWidget);
    expect(core.sent, isEmpty);
    expect(edits, isEmpty);
    await done(tester);
  });

  testWidgets('Back to rundown restores the song or reading and the scroll position', (tester) async {
    final (_, core, _) = await live(tester, rundownTelemetry(slide: 0));
    final search = find.byType(SearchField);
    final searchRect = tester.getRect(search);
    await key(tester, LogicalKeyboardKey.f12);
    for (final (name, action) in [('Lagu Kedua', 'Edit lyrics'), ('Bacaan Alkitab', 'Edit slides')]) {
      final song = find.descendant(of: find.byType(Storyboard), matching: find.text(name)).first;
      await tap(tester, song);
      final before = tester.getTopLeft(song);
      await tap(tester, find.text(action));
      expect(tester.getRect(search), searchRect, reason: 'Opening the editor must not move search');
      expect(find.byType(Storyboard), findsNothing);
      final preview = tester.widget<EditScreen>(find.byType(EditScreen)).previews.only.value!.single;
      expect(preview.$1, 'edit');
      expect(preview.$2.next.single.goSlide.index, 0, reason: 'show the first slide without another click');
      expect(find.text('Paste lyrics'), findsNothing);
      expect(find.text('Verified'), findsNothing);
      expect(find.text('Song order'), name == 'Lagu Kedua' ? findsOneWidget : findsNothing);
      expect(find.textContaining(name == 'Lagu Kedua' ? 'Typing in Lyrics' : 'Typing in Slides'), findsOneWidget);
      await tap(tester, find.text('Back to rundown'));
      expect(tester.getRect(search), searchRect);
      expect(find.text(action), findsOneWidget);
      expect(tester.getTopLeft(song), before);
    }
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Translations keep the chosen repeat, stage cue and draft across both layout editors', (tester) async {
    final before = docs['a']!;
    addTearDown(() => docs['a'] = before);
    final song = docs['a'] = songA();
    for (final slide in song.groups.expand((g) => g.slides)) {
      final count = slide.elements.first.text.text.split('\n').length;
      slide.lyricLanguages = pb.LyricLanguages(source: 'id', primary: 'id', translations: [
        pb.LyricTranslation(language: 'en', text: List.filled(count, 'Together we sing').join('\n')),
      ]);
    }
    final (_, core, edits) = await live(tester, rundownTelemetry(id: 'b', item: 'i5', slide: 0),
      fake: FakeCore()..protocolMinor = 48);
    final previous = core.answer;
    final looks = editorLooks();
    looks.looks.firstWhere((l) => l.name == 'Lirik').id = 'mypresenter-preset-Lirik';
    core.answer = (r) => r.hasGetLooks() ? Response(looks: looks) : previous?.call(r);
    await key(tester, LogicalKeyboardKey.f12);
    await tap(tester, find.descendant(of: find.byType(Storyboard), matching: find.text('Lagu Pembuka')).first);
    final view = tester.widget<Storyboard>(find.byType(Storyboard)).view;
    OutputPreview preview() => tester.widget<OutputPreview>(find.byType(OutputPreview));
    pb.RenderOutput frame() => tester.widget<DraftPicture>(find.byType(DraftPicture)).request!;
    preview().onSelect('st', 7);
    await tester.pumpAndSettle();
    await tap(tester, find.text('Edit lyrics'));
    expect(frame().screenId, 'st');
    expect(frame().slide.id, 'a4');
    expect(frame().next.id, 'a7'); // The first chorus leads to a5.
    final field = find.byWidgetPredicate((w) => w is MpTextField && w.name == 'English line 7');
    final input = find.descendant(of: field, matching: find.byType(EditableText));
    final wide = tester.view.physicalSize;
    tester.view.physicalSize = const Size(1024, 560);
    await tester.pumpAndSettle();
    expect(input.hitTestable(), findsOneWidget);
    expect(frame().screenId, 'st');
    expect(frame().next.id, 'a7');
    tester.view.physicalSize = wide;
    await tester.pumpAndSettle();
    await tester.enterText(input, 'A new draft for both choruses');
    await tester.pumpAndSettle();
    final controller = tester.widget<EditableText>(input).controller;
    final caret = controller.selection;
    await tap(tester, find.byType(CardLayoutLink));
    expect(view.cardStyle.value?.start, 7);
    expect(view.cardStyle.value?.screen, 'st');
    expect(view.cardStyle.value?.sample?.lyricLanguages.translations.first.text, startsWith('A new draft'));
    expect(find.text('Back to lyric draft'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(tester.widget<EditableText>(input).controller, same(controller));
    expect(controller.selection, caret);
    expect(frame().next.id, 'a7');
    preview().onSelect('bc', 0);
    await tester.pumpAndSettle();
    await tap(tester, find.byWidgetPredicate((w) => w is MpActionMenu && w.label == 'Edit layout'));
    await tap(tester, find.text('Edit preset “Songs”'));
    expect(view.presetExample?.screen, 'bc');
    expect(view.presetExample?.page, 7);
    expect(view.presetExample?.slides[7].slide.lyricLanguages.translations.first.text, startsWith('A new draft'));
    await tap(tester, find.text('Back to lyric draft'));
    expect(frame().slide.id, 'a4');
    expect(frame().screenId, 'bc');
    expect(frame().next.id, 'a7');
    expect(controller.text, 'A new draft for both choruses');
    await tap(tester, find.text('Back to rundown'));
    await tap(tester, find.text('Keep editing'));
    expect(controller.text, 'A new draft for both choruses');
    await tap(tester, find.text('Back to rundown'));
    await tap(tester, find.text('Discard lyric draft'));
    expect(preview().screen, 'bc');
    expect(preview().start, 7);
    await tap(tester, find.text('Edit lyrics'));
    expect(frame().screenId, 'bc');
    expect(frame().next.id, 'a7');
    expect(tester.widget<EditableText>(input).controller.text, 'Together we sing');
    expect(core.sent, isEmpty);
    expect(edits, isEmpty);
    await done(tester);
  });

  testWidgets('F12 starts on the live refrain and keeps an explicit preview separate from Live', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 6), fake: FakeCore()..protocolMinor = 50);
    final previous = core.answer;
    core.answer = (r) => r.hasGetLooks() ? Response(looks: editorLooks()) : previous?.call(r);
    await key(tester, LogicalKeyboardKey.f12);
    OutputPreview preview() => tester.widget<OutputPreview>(find.byType(OutputPreview));
    expect(preview().start, 6);
    show.onTelemetry(rundownTelemetry(slide: 7));
    await tester.pumpAndSettle();
    expect(preview().start, 6, reason: 'Live cannot move the inspector while it is open');
    await key(tester, LogicalKeyboardKey.f12);
    await key(tester, LogicalKeyboardKey.f12);
    expect(preview().start, 7);
    await tap(tester, find.text('Edit lyrics'));
    expect(preview().start, 7);
    await tap(tester, find.byKey(const ValueKey('edit-slide-2')));
    expect(preview().start, 2);
    await key(tester, LogicalKeyboardKey.escape);
    await key(tester, LogicalKeyboardKey.f12);
    show.onTelemetry(rundownTelemetry(slide: 8));
    await tester.pumpAndSettle();
    await key(tester, LogicalKeyboardKey.f12);
    expect(preview().start, 2);
    expect(show.air.value.slide, 8);
    expect(core.sent, isEmpty);
    expect(edits, isEmpty);
    await done(tester);
  });

  testWidgets('Lyrics opens the same output and repeated chorus in the preset and returns without going live', (tester) async {
    final (_, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 31);
    final previous = core.answer;
    final looks = editorLooks();
    looks.looks.firstWhere((l) => l.name == 'Lirik').id = 'mypresenter-preset-Lirik';
    core.answer = (r) => r.hasGetLooks() ? Response(looks: looks) : previous?.call(r);
    await key(tester, LogicalKeyboardKey.f12);
    await tap(tester, find.descendant(of: find.byType(Storyboard), matching: find.text('Lagu Pembuka')).first);
    final view = tester.widget<Storyboard>(find.byType(Storyboard)).view;
    await tap(tester, find.text('Edit lyrics'));
    await tap(tester, find.text('Audience'));
    await tap(tester, find.text('Broadcast').last);
    await tap(tester, find.byKey(const ValueKey('edit-slide-7')));
    OutputPreview preview() => tester.widget<OutputPreview>(find.byType(OutputPreview));
    expect(preview().start, 7);
    final request = tester.widget<DraftPicture>(find.byType(DraftPicture)).request!;
    expect(request.slide.id, 'a4');
    expect(request.next.id, 'a7');
    expect(request.screenId, 'bc');
    EditScreen lyrics() => tester.widget<EditScreen>(find.byType(EditScreen));
    expect(lyrics().previews.only.value, isEmpty);
    expect(find.text('Edit preset “Songs”'), findsNothing);
    await tap(tester, find.byWidgetPredicate((w) => w is MpActionMenu && w.label == 'Edit layout'));
    await tap(tester, find.text('Edit preset “Songs”'));
    expect(view.presetExample?.screen, 'bc');
    expect(view.presetExample?.page, 7);
    expect(view.presetExample?.slides[8].group.name, 'Bridge');
    await tap(tester, find.text('Back to lyrics'));
    expect(preview().screen, 'bc');
    expect(preview().start, 7);
    expect(lyrics().editorFocus.hasFocus, isTrue);
    await tap(tester, find.byType(CardLayoutLink));
    expect(view.cardStyle.value?.screen, 'bc');
    expect(view.cardStyle.value?.start, 7);
    expect(view.cardStyle.value?.item.itemId, 'i3');
    expect(view.presetExample, isNull);
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(preview().start, 7);
    await tap(tester, find.text('Back to rundown'));
    expect(find.text('Edit lyrics'), findsOneWidget);
    expect(preview().screen, 'bc');
    expect(preview().start, 7);
    preview().onSelect('scr', 2);
    await tester.pumpAndSettle();
    await tap(tester, find.text('Edit lyrics'));
    expect(preview().screen, 'scr');
    expect(preview().start, 2);
    expect(tester.widget<DraftPicture>(find.byType(DraftPicture)).request!.slide.id, 'a3');
    expect(core.sent, isEmpty);
    expect(edits, isEmpty);
    await done(tester);
  });

  testWidgets('Lyrics marks measured wraps only for the checked screen, slide occurrence and revision', (tester) async {
    final (_, core, _) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 31);
    core.answer = (r) => r.hasGetLooks() ? Response(looks: editorLooks()) : null;
    await key(tester, LogicalKeyboardKey.f12);
    await tap(tester, find.descendant(of: find.byType(Storyboard), matching: find.text('Lagu Pembuka')).first);
    final view = tester.widget<Storyboard>(find.byType(Storyboard)).view;
    await tap(tester, find.text('Edit lyrics'));
    final lyrics = tester.widget<EditScreen>(find.byType(EditScreen));
    final card = lyrics.card!;
    final plan = view.plan;
    final revision = lyrics.edit.edits.savedRevision(card.songId)!;
    final check = CheckRun(card.planId, plan.playlist!.revision,
      session: '', displayVersion: view.show.displayVersion.value,
      presentations: {card.songId: revision},
      findings: [
        Finding(FindingKind.wrap, card.current.index, slide: 7, slideId: 'a4', screen: 'Screen'),
        Finding(FindingKind.wrap, card.current.index + 1, slide: 3, slideId: 'a4', screen: 'Screen'),
      ]);
    plan.check.value = check;
    await tester.pump();
    Finder tile(int index) => find.byKey(ValueKey('edit-slide-$index'));
    Finder badge(int index) => find.descendant(of: tile(index),
      matching: find.byWidgetPredicate((w) => w is MpTooltip && w.message.contains('The text wraps.')));
    final warning = find.textContaining('The text wraps.');
    await tap(tester, tile(3));
    expect(badge(3), findsNothing);
    expect(warning, findsNothing);
    await tap(tester, tile(7));
    expect(badge(7), findsOneWidget);
    expect(warning, findsOneWidget);
    await tap(tester, find.text('Audience'));
    await tap(tester, find.text('Broadcast').last);
    expect(warning, findsNothing);
    await tap(tester, find.text('Broadcast'));
    await tap(tester, find.text('Audience').last);
    expect(warning, findsOneWidget);
    view.show.displayVersion.value++;
    await tester.pump();
    expect(warning, findsNothing);
    expect(badge(7), findsNothing);
    await done(tester);
  });

  testWidgets('A private lyric layout never changes the shared preset', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 31);
    final previous = core.answer;
    final looks = editorLooks();
    final frame = pb.OutputPicture(png: File('test/fixtures/media-poster.jpg').readAsBytesSync());
    core.answer = (r) => r.hasGetLooks() ? Response(looks: looks) :
        r.hasRenderOutput() ? Response(outputPicture: frame) : previous?.call(r);
    final snapshot = sundayRundownSnapshot();
    snapshot.rundowns.first.segments[2].media = pb.SegmentMedia(countdown: pb.SegmentCountdown(
      seconds: 900, positions: [pb.OverlayPlacement(screenId: 'bc')],
    ));
    snapshot.rundowns.first.segments[2].items.first.presentation.displayOverride =
        DisplayPreset(look: looks.looks.firstWhere((l) => l.name == 'Lirik').deepCopy(), stage: looks.stageLayouts.first.deepCopy());
    show.onSnapshot(snapshot);
    show.onTelemetry(rundownTelemetry(slide: 0));
    await tester.pumpAndSettle();
    await key(tester, LogicalKeyboardKey.f12);
    await tap(tester, find.descendant(of: find.byType(Storyboard), matching: find.text('Lagu Pembuka')).first);
    await tap(tester, find.text('Edit lyrics'));
    final options = find.byWidgetPredicate((w) => w is MpButton && (w.tooltip?.startsWith(RegExp(r'(Edit layout|Layout)\. Opens the layout editor for this card\.')) ?? false));
    expect(find.text('Edit preset “Songs”'), findsNothing);
    await tap(tester, options);
    expect(find.text('Back to rundown'), findsNothing);
    expect(find.textContaining(RegExp(r'^This card has \d+ slides\. The preset stays the same\.$')), findsOneWidget);
    await tap(tester, find.text('All screens'));
    expect(find.textContaining('Countdown start', findRichText: true), findsOneWidget);
    expect(find.textContaining(RegExp('Broadcast.*Countdown start'), findRichText: true), findsOneWidget);
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tap(tester, find.text('Back to lyrics'));
    expect(options, findsOneWidget);
    expect(core.sent, isEmpty);
    expect(edits, isEmpty);
    await done(tester);
  });

  testWidgets('Consecutive lyric slides stay under the pointer during selection', (tester) async {
    final (_, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: _BibleCore()..protocolMinor = 31);
    await key(tester, LogicalKeyboardKey.f12);
    await tap(tester, find.descendant(of: find.byType(Storyboard), matching: find.text('Lagu Pembuka')).first);
    await tap(tester, find.text('Edit lyrics'));
    Finder row(int i) => find.byKey(ValueKey('edit-slide-$i'));
    final marker = find.descendant(of: row(0), matching: find.byType(MpPartMark));
    expect(tester.getSize(marker), const Size(MpPartMark.width, 16));
    final first = tester.getCenter(row(0)), second = tester.getCenter(row(1));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.tapAt(first, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(find.text('1 slide selected'), findsOneWidget);
    expect(tester.getCenter(row(1)), second);
    await tester.tapAt(second, kind: PointerDeviceKind.mouse);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.text('2 slides selected'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.escape);
    expect(find.text('2 slides selected'), findsNothing);
    expect(tester.getCenter(row(0)), first);
    expect(core.sent, isEmpty);
    expect(edits, isEmpty);
    await done(tester);
  });

  testWidgets('Verse typography previews without editing and a chosen word starts the next slide', (tester) async {
    final fake = _BibleCore()..protocolMinor = 44..singleVerse = true
        ..firstVerse = 'Hari ini kami datang membawa pujian bagi Tuhan penuh syukur dan sukacita';
    final (_, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: fake);
    window(tester, const Size(1024, 560));
    Finder button(String name) => find.byWidgetPredicate((w) => w is MpButton && (w.label == name || tipNamed(w.tooltip, name)));
    await key(tester, LogicalKeyboardKey.f12);
    await tap(tester, find.descendant(of: find.byType(Storyboard), matching: find.text('Bacaan Alkitab')).first);
    await tap(tester, button('Verse layout'));
    final canvas = find.byType(EditCanvas).first;
    pb.RenderOutput picture() => tester.widget<DraftPicture>(find.ancestor(of: canvas, matching: find.byType(DraftPicture)).first).request!;
    String family() {
      final p = picture();
      final screen = p.preset.look.screens.firstWhere((r) => r.screenId == p.screenId);
      return screen.template.elements.firstOrNull?.text.font ?? '';
    }
    final original = family();
    Finder menuButton(String label) => find.byWidgetPredicate((w) => w is MpButton && w.semanticLabel?.startsWith(label) == true);
    Future<void> search(String label, String text) async {
      final input = find.byWidgetPredicate((w) => w is MpTextField && w.name == label);
      await tester.enterText(find.descendant(of: input, matching: find.byType(EditableText)), text);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();
    }
    await tap(tester, menuButton('Font:'));
    await search('Search fonts', 'georg');
    expect(family(), 'Georgia');
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(family(), original);
    expect(find.byType(EditCanvas), findsWidgets);
    await tap(tester, menuButton('Font:'));
    await search('Search fonts', 'georg');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Search fonts'), findsNothing);
    expect(family(), 'Georgia');
    await tap(tester, menuButton('Split verse:'));
    await tap(tester, find.text('2 slides').last);
    expect(menuButton('Font: Georgia'), findsOneWidget);
    await tap(tester, button('Slide breaks'));
    expect(button('Back to Verse text'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(menuButton('Font: Georgia'), findsOneWidget);
    expect(find.text('Discard changes'), findsNothing);
    await tap(tester, button('Slide breaks'));
    await tap(tester, menuButton('Start of slide 2'));
    await search('Find a starting word', 'syukur');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(picture().slide.elements.first.text.text, 'syukur dan sukacita');
    expect(family(), 'Georgia');
    await tap(tester, button('Back to Verse text'));
    expect(menuButton('Font: Georgia'), findsOneWidget);
    await tap(tester, button('Slide breaks'));
    await tap(tester, menuButton('Split verse:'));
    await tap(tester, find.text('8 slides').last);
    for (var page = 1; page < 8; page++) {
      await tap(tester, button('Next slide'));
    }
    Finder portion(int i, int total) => find.byWidgetPredicate((w) =>
        w is Pressable && w.selected == true && w.semanticLabel?.startsWith('Slide $i of $total,') == true);
    expect(portion(8, 8).hitTestable(), findsOneWidget);
    await tap(tester, find.byWidgetPredicate((w) => w is MpButton && w.tooltip?.startsWith('Undo display change') == true));
    expect(portion(2, 2).hitTestable(), findsOneWidget);
    fake.parts = 1;
    await tap(tester, menuButton('Split verse:'));
    await tap(tester, find.text('Fit to all screens').last);
    expect(button('1 slide'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(edits, isEmpty);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Fit verse to screens checks the draft and leaves the current split intact on failure', (tester) async {
    final fake = _BibleCore()..protocolMinor = 44..firstVerse = '16 Hari ini kami datang';
    final (_, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: fake);
    Finder button(String label) => find.byWidgetPredicate((w) => w is MpButton && (w.label == label || tipNamed(w.tooltip, label)));
    await key(tester, LogicalKeyboardKey.f12);
    await tap(tester, find.descendant(of: find.byType(Storyboard), matching: find.text('Bacaan Alkitab')).first);
    await tap(tester, button('Verse layout'));
    await tap(tester, find.text('1 slide').last);
    await tap(tester, find.text('Fit to all screens').last);
    expect(fake.measured!.verse.elements.first.text.text, '16 Hari ini kami datang');
    expect(fake.measured!.preset.hasLook(), isTrue);
    expect(button('Slide breaks'), findsOneWidget);
    expect(find.text('2 slides'), findsOneWidget);
    fake.parts = 0;
    await tap(tester, find.text('2 slides').last);
    await tap(tester, find.text('Fit to all screens').last);
    expect(find.text('2 slides'), findsOneWidget);
    expect(find.textContaining('Enlarge the text box on Broadcast'), findsWidgets);
    expect(edits, isEmpty);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Verse breaks name the exact word, follow its destination and leave unsplit pages usable', (tester) async {
    final (_, core, edits) = await live(tester, rundownTelemetry(slide: 0),
        fake: _BibleCore()..protocolMinor = 31..firstVerse = 'Hari ini kami datang');
    Finder button(String label) => find.byWidgetPredicate((w) => w is MpButton && (w.label == label || tipNamed(w.tooltip, label)));
    await key(tester, LogicalKeyboardKey.f12);
    await tap(tester, find.descendant(of: find.byType(Storyboard), matching: find.text('Bacaan Alkitab')).first);
    await tap(tester, button('Verse layout'));
    await tap(tester, find.text('1 slide').last);
    await tap(tester, find.text('2 slides').last);
    await tap(tester, button('Slide breaks'));
    // The same words can also appear on the rendered screen.
    Finder part(String words) => find.byWidgetPredicate((w) =>
        w is Pressable && w.semanticLabel?.endsWith(', $words') == true);
    expect(part('Hari ini'), findsOneWidget);
    final up = button('Move “kami” to slide 1');
    final down = button('Move “ini” to slide 2');
    expect(tester.getCenter(up).dy, tester.getCenter(down).dy);
    await tap(tester, down);
    expect(part('ini kami datang'), findsOneWidget);
    final canvas = find.byType(EditCanvas).first;
    DraftPicture draft() => tester.widget<DraftPicture>(find.ancestor(of: canvas, matching: find.byType(DraftPicture)).first);
    expect(draft().request!.slide.elements.first.text.text, 'ini kami datang');
    await tap(tester, find.byWidgetPredicate((w) => w is MpButton && w.tooltip?.startsWith('Undo display change') == true));
    expect(part('Hari ini'), findsOneWidget);
    await tap(tester, button('Move “kami” to slide 1'));
    expect(draft().request!.slide.elements.first.text.text, 'Hari ini kami');
    await tap(tester, button('Next slide'));
    await tap(tester, button('Next slide'));
    expect(draft().request!.slide.id, 'r2');
    expect(find.text('Arrange text'), findsOneWidget);
    expect(find.text('Slide breaks'), findsNothing);
    expect(edits, isEmpty);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('New song previews change screens without changing the draft or the live slide', (tester) async {
    final (_, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: _BibleCore()..protocolMinor = 31);
    core.answer = (r) => r.hasProposeSong()
        ? Response(songProposal: pb.SongProposal(presentation: songB()..id = 'new-song')) : null;
    await key(tester, LogicalKeyboardKey.f12);
    await tap(tester, find.text('Library').first);
    await tap(tester, find.text('Create song'));
    await tap(tester, find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Lyric settings')));
    expect(find.text('Lines per slide'), findsOneWidget);
    expect(find.text('Ayat'), findsNothing);
    expect(find.text('Songs'), findsNothing);
    await tap(tester, find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Lyric settings')));
    await tester.enterText(find.byType(EditableText).last, 'Lagu kedua baris satu');
    await tester.pumpAndSettle();
    await tap(tester, find.text('Refine lyrics'));
    OutputPreview preview() => tester.widget<OutputPreview>(find.byType(OutputPreview));
    expect(preview().screen, 'scr');
    final order = preview().order.map((p) => p.slide.id).toList();
    await tap(tester, find.descendant(of: find.byType(LyricPreviewHead), matching: find.text('Audience')));
    await tap(tester, find.textContaining('Broadcast').last);
    expect(preview().screen, 'bc');
    expect(preview().order.map((p) => p.slide.id), order);
    expect(find.text('Save in Songs'), findsOneWidget);
    expect(edits, isEmpty);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Scripture uses the selected page, a booth draft during drag, and a block behind the words', (tester) async {
    final (_, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: _BibleCore()..protocolMinor = 31);
    await key(tester, LogicalKeyboardKey.f12);
    await tap(tester, find.descendant(of: find.byType(Storyboard), matching: find.text('Bacaan Alkitab')).first);
    Finder button(String label) => find.byWidgetPredicate((w) => w is MpButton && (w.label == label || tipNamed(w.tooltip, label)));
    await tap(tester, button('Next slide'));
    await tap(tester, button('Verse layout'));
    expect(find.byType(EditScreen), findsNothing);
    final canvas = find.byType(EditCanvas).first;
    EditCanvas scene() => tester.widget<EditCanvas>(canvas);
    DraftPicture draft() => tester.widget<DraftPicture>(find.ancestor(of: canvas, matching: find.byType(DraftPicture)).first);
    expect(draft().request!.slide.id, 'r2');
    await tap(tester, find.text('Verse text').first);
    final before = scene().items.first.rect;
    final scale = tester.getSize(canvas).width / scene().size.width;
    final handle = tester.getTopLeft(canvas) + before.centerRight * scale;
    final pointer = await tester.startGesture(handle, kind: PointerDeviceKind.mouse);
    await pointer.moveBy(const Offset(-50, 0));
    await tester.pump();
    expect(draft().dragging, isTrue);
    final held = draft().request!.deepCopy();
    expect(held.preset.look.screens.firstWhere((x) => x.screenId == 'scr').template.elements.first.text.rect[2], lessThan(before.width));
    await pointer.up();
    await tester.pumpAndSettle();
    expect(draft().dragging, isFalse);
    expect(draft().request, held);
    await tester.tapAt(tester.getTopLeft(canvas) + const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(draft().request, held);
    await tap(tester, find.text('Verse text').first);
    final reference = scene().items[1].rect;
    await tap(tester, find.byWidgetPredicate((w) => w is MpActionMenu && w.label == 'Arrange Verse text'));
    await tap(tester, button('Copy text style'));
    await tap(tester, find.text('Verse reference').first);
    await tap(tester, find.byWidgetPredicate((w) => w is MpActionMenu && w.label == 'Arrange Verse reference'));
    await tap(tester, button('Paste text style'));
    expect(scene().items[1].rect, reference);
    final styled = draft().request!.preset.look.screens.firstWhere((x) => x.screenId == 'scr').template.elements;
    expect(styled[1].text.name, 'Scripture reference');
    expect(styled[1].text.font, styled.first.text.font);
    expect(styled[1].text.size, styled.first.text.size);
    expect(draft().request!.slide.elements[1].text.text, 'Luke 2:11');
    await tap(tester, find.text('Verse text').first);
    await tap(tester, button('Add element'));
    await tap(tester, button('Rectangle'));
    expect(scene().items.map((x) => x.label), ['Rectangle', 'Verse text', 'Verse reference']);
    expect(scene().items.first.rect, scene().items[1].rect);
    expect(scene().selected, 0);
    await tap(tester, button('Move layer forward'));
    expect(scene().items[1].label, 'Rectangle');
    expect(scene().selected, 1);
    await tap(tester, button('Move layer back'));
    expect(scene().selected, 0);
    await tap(tester, find.byWidgetPredicate((w) => w is MpActionMenu && w.label == 'Arrange Rectangle'));
    await tap(tester, button('Lock position and size'));
    expect(scene().items.first.locked, isTrue);
    expect(button('Move layer forward'), findsNothing);
    await tap(tester, button('Unlock position and size').first);
    expect(scene().items.first.locked, isFalse);
    await tap(tester, find.text('Verse text').first);
    expect(scene().selected, 1);
    await tester.tap(find.text('Rectangle').first, kind: PointerDeviceKind.mouse, buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    expect(scene().selected, 1, reason: 'Opening the context menu leaves the active layer in place');
    await tap(tester, button('Lock position and size'));
    expect(scene().items.first.locked, isTrue);
    expect(scene().items[1].locked, isFalse);
    expect(edits, isEmpty);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Ctrl+E from a revised Bible card selects the saved page in the layout editor', (tester) async {
    final report = rundownTelemetry(id: 'r', item: 'i4', slide: 0)..revisedSlide = 1;
    final (show, core, edits) = await live(tester, report, fake: _BibleCore()..protocolMinor = 51);
    show.showLiveItem();
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await key(tester, LogicalKeyboardKey.keyE);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    final draft = find.ancestor(of: find.byType(EditCanvas), matching: find.byType(DraftPicture));
    expect(tester.widget<DraftPicture>(draft.first).request!.slide.id, 'r2');
    expect(edits, isEmpty);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Ctrl+E from a Bible card opens the current page without lyric editing or a Live command', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(id: 'r', item: 'i4', slide: 1),
        fake: _BibleCore()..protocolMinor = 31);
    show.showLiveItem();
    await tester.pumpAndSettle();
    expect(show.viewedId, 'r');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await key(tester, LogicalKeyboardKey.keyE);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.byType(EditScreen), findsNothing);
    final draft = find.ancestor(of: find.byType(EditCanvas), matching: find.byType(DraftPicture));
    expect(tester.widget<DraftPicture>(draft.first).request!.slide.id, 'r2');
    await tap(tester, find.text('All screens'));
    await tap(tester, find.textContaining('Broadcast', findRichText: true).first);
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    final preview = tester.widget<OutputPreview>(find.byType(OutputPreview));
    expect(preview.screen, 'bc');
    expect(preview.start, 1);
    final image = find.byType(CardLayoutLink);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(image));
    await tester.pump(const Duration(milliseconds: 610));
    await tester.pump();
    expect(tester.getRect(image).overlaps(tester.getRect(find.text('Edit this card’s layout'))), isFalse);
    await mouse.removePointer();
    await tester.pumpAndSettle();
    await tap(tester, find.text('Verse layout'));
    final reopened = tester.widget<DraftPicture>(draft.first).request!;
    expect(reopened.screenId, 'bc');
    expect(reopened.slide.id, 'r2');
    await tap(tester, find.text('Back to rundown'));
    final view = tester.widget<Storyboard>(find.byType(Storyboard)).view;
    final plan = view.plan;
    plan.jump(Finding(FindingKind.wrap, plan.selectedItem.value!, slide: 0, slideId: 'r1', screen: 'Screen'));
    await tester.pumpAndSettle();
    await tap(tester, find.text('Verse layout'));
    final fromCheck = tester.widget<DraftPicture>(draft.first).request!;
    expect(fromCheck.screenId, 'scr');
    expect(fromCheck.slide.id, 'r1');
    await tap(tester, find.text('Back to rundown'));
    expect(view.previewFor((planId: 'another', itemId: 'i4', name: 'Reading')), isNull);
    expect(core.sent, isEmpty);
    expect(edits, isEmpty);
    await done(tester);
  });

  testWidgets('Late and failed opens cannot expose the previous card or replace a newer choice', (tester) async {
    final core = _DelayedCard();
    await live(tester, rundownTelemetry(slide: 0), fake: core);
    await key(tester, LogicalKeyboardKey.f12);
    Finder card(String name) => find.descendant(of: find.byType(Storyboard), matching: find.text(name)).first;
    EditScreen editor() => tester.widget<EditScreen>(find.byType(EditScreen));
    await tap(tester, card('Lagu Kedua'));
    await tap(tester, find.text('Edit lyrics'));
    await tap(tester, find.text('Back to rundown'));
    await tap(tester, card('Bacaan Alkitab'));
    final delay = Completer<void>();
    core.waitForReading = delay;
    await tap(tester, find.text('Edit slides'));
    expect(find.text('Opening card…'), findsOneWidget);
    expect(find.text('Paste lyrics'), findsNothing);
    expect(editor().previews.only.value, isEmpty);
    await tap(tester, find.text('Back to rundown'));
    await tap(tester, card('Lagu Kedua'));
    await tap(tester, find.text('Edit lyrics'));
    delay.complete();
    await tester.pumpAndSettle();
    expect(editor().edit.id.value, 'b');
    expect(find.textContaining('Typing in Lyrics'), findsOneWidget);
    await tap(tester, find.text('Back to rundown'));
    await tap(tester, card('Bacaan Alkitab'));
    core.failOnce = true;
    await tap(tester, find.text('Edit slides'));
    expect(find.text('Could not open this card. Try again.'), findsOneWidget);
    expect(find.text('Saved. Changes appear in Live.'), findsNothing);
    expect(find.text('Paste lyrics'), findsNothing);
    await tap(tester, find.text('Try again'));
    expect(editor().edit.id.value, 'r');
    expect(find.textContaining('Typing in Slides'), findsOneWidget);
    await tap(tester, find.text('Back to rundown'));
    expect(find.text('Edit slides'), findsOneWidget);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('A rename follows the library in Edit and Live and keeps the PIC title for the other use', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0));
    final library = sundayRundownSnapshot();
    library.rundowns.first.segments[4].items.single.planningTitle = '  Closing reprise  ';
    show.onSnapshot(library);
    show.onTelemetry(rundownTelemetry(slide: 0));
    await key(tester, LogicalKeyboardKey.f12);
    final uses = show.playlist!.items.where((it) => it.presentation.presentationId == 'b').toList();
    final summary = show.lib.value.presentations['b']!.deepCopy()..name = 'New song title';
    show.onEvent(Event(presentationChanged: PresentationChanged(id: summary.id, summary: summary, revision: summary.revision)));
    await tester.pumpAndSettle();
    expect(uses.map((it) => itemLabel(it, show.lib.value.presentations)), ['New song title', 'Closing reprise']);
    expect(uses.first.presentation.name, 'Lagu Kedua', reason: 'no edit to the stored card');
    expect(find.text('New song title'), findsWidgets);
    expect(find.text('Closing reprise'), findsWidgets);
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    expect(find.text('New song title'), findsWidgets);
    expect(find.text('Closing reprise'), findsWidgets);
    expect(edits, isEmpty);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('A renamed reprise keeps its segment in lyrics and its title in the card layout', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 56);
    window(tester, const Size(1024, 600));
    final previous = core.answer;
    final looks = editorLooks();
    core.answer = (r) => r.hasGetLooks() ? Response(looks: looks) : previous?.call(r);
    final snapshot = sundayRundownSnapshot();
    final plan = snapshot.rundowns.first;
    plan.segments[4].items.single.planningTitle = 'Closing reprise';
    show.onSnapshot(snapshot);
    show.onTelemetry(rundownTelemetry(slide: 0));
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    final board = find.byType(Storyboard);
    final view = tester.widget<Storyboard>(board).view;
    await tap(tester, find.descendant(of: board, matching: find.text('Closing reprise')).first);
    await tap(tester, find.text('Edit lyrics'));
    expect(find.text('Lagu Kedua'), findsOneWidget);
    expect(find.text('Lyrics for all cards'), findsOneWidget);
    expect(find.text('Closing reprise'), findsOneWidget);
    expect(find.bySemanticsLabel('Song title in the library, Lagu Kedua'), findsOneWidget);
    expect(find.text('Penutup'), findsOneWidget);
    final moved = plan.deepCopy()..revision += Int64.ONE;
    moved.segments[2].items.add(moved.segments[4].items.removeAt(0));
    show.onEvent(Event(rundownChanged: pb.RundownChanged(id: plan.id, revision: moved.revision, rundown: moved)));
    await tester.pumpAndSettle();
    expect(find.text('Praise & Worship'), findsOneWidget);
    expect(find.text(' · 4'), findsOneWidget);
    await tap(tester, find.byWidgetPredicate((w) => w is MpButton && (w.tooltip?.startsWith(RegExp(r'(Edit layout|Layout)\. Opens the layout editor for this card\.')) ?? false)));
    expect(view.cardStyle.value?.item.itemId, 'i6');
    expect(view.cardStyle.value?.item.name, 'Closing reprise');
    expect(find.text('Closing reprise'), findsOneWidget);
    await tap(tester, find.text('Back to lyrics'));
    await tap(tester, find.text('Back to rundown'));
    expect(view.plan.selectedItem.value, 8);
    expect(core.sent, isEmpty);
    expect(edits, isEmpty);
    await done(tester);
  });

  testWidgets('Rename one card inline, cancel, restore the source and keep the other use untouched', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 46);
    window(tester, const Size(1366, 768));
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    final board = find.byType(Storyboard);
    final panel = find.byType(EditInspector);
    Finder title(Finder area, String name) => find.descendant(of: area, matching: find.text(name)).first;
    final field = find.byWidgetPredicate((w) => w is MpTextField && w.name == 'Card title');
    final card = show.lib.value.rundowns.first.segments[2].items.last.deepCopy();
    await tap(tester, title(board, 'Lagu Kedua'));
    await tap(tester, title(panel, 'Lagu Kedua'));
    final initial = tester.widget<MpTextField>(field).controller;
    expect(initial.selection.textInside(initial.text), 'Lagu Kedua');
    await tester.enterText(field, 'Discard this');
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(field, findsNothing);
    expect(edits, isEmpty);
    await tap(tester, title(board, 'Lagu Kedua'));
    expect(find.descendant(of: board, matching: field), findsOneWidget);
    await tester.enterText(field, '   ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Enter a name'), findsOneWidget);
    expect(edits, isEmpty);
    await tester.enterText(field, '  Song before the reading  ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(edits, hasLength(1));
    expect(edits.single.replace.segments[2].items.last, card.deepCopy()..planningTitle = 'Song before the reading');
    expect(edits.single.replace.segments[4].items.single.hasPlanningTitle(), isFalse);
    expect(title(board, 'Song before the reading'), findsOneWidget);
    await tap(tester, title(panel, 'Song before the reading'));
    await tap(tester, find.text('Use original title'));
    expect(tester.widget<MpTextField>(field).controller.text, 'Lagu Kedua');
    await tap(tester, find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Save name')));
    expect(edits, hasLength(2));
    expect(edits.last.replace.segments[2].items.last, card);
    await tester.tap(title(board, 'Bacaan Alkitab'), kind: PointerDeviceKind.mouse, buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    await tap(tester, find.text('Rename card'));
    expect(tester.widget<MpTextField>(field).controller.text, 'Bacaan Alkitab');
    await tester.enterText(field, 'Do not submit');
    await tap(tester, find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Cancel')));
    expect(field, findsNothing);
    expect(edits, hasLength(2));
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Inline name drafts use the card id and never overwrite an incoming myPlan title', (tester) async {
    await tester.runAsync(loadFonts);
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 46);
    window(tester, const Size(1024, 600));
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    final board = find.byType(Storyboard);
    await tap(tester, find.descendant(of: board, matching: find.text('Bacaan Alkitab')).first);
    await tap(tester, find.descendant(of: find.byType(EditInspector), matching: find.text('Bacaan Alkitab')).first);
    final field = find.byWidgetPredicate((w) => w is MpTextField && w.name == 'Card title');
    await tester.enterText(field, 'Local draft');
    final next = show.lib.value.rundowns.first.deepCopy();
    next.revision += Int64.ONE;
    next.segments[2].items[1].planningTitle = 'Revised by PIC';
    show.onEvent(Event(rundownChanged: pb.RundownChanged(id: next.id, revision: next.revision, rundown: next)));
    await tester.pumpAndSettle();
    expect(find.textContaining('The saved name is now'), findsOneWidget);
    expect(tester.widget<MpTextField>(field).controller.text, 'Local draft');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(edits, isEmpty);
    expect(find.text('Revised by PIC'), findsWidgets);
    expect(find.text('Replace with draft'), findsOneWidget);
    await tap(tester, find.descendant(of: board, matching: find.text('Lagu Kedua')).first);
    expect(find.text('Edit lyrics'), findsOneWidget);
    expect(find.textContaining('Title draft available'), findsOneWidget);
    await tap(tester, find.descendant(of: find.byType(EditInspector), matching: find.text('Lagu Kedua')).first);
    await tester.enterText(field, 'Another unsaved title');
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tap(tester, find.descendant(of: board, matching: find.text('Revised by PIC')).first);
    expect(find.textContaining('Title draft available'), findsNothing);
    expect(find.descendant(of: find.byType(EditInspector), matching: find.text('Open draft')), findsOneWidget);
    await tap(tester, find.descendant(of: find.byType(EditInspector), matching: find.text('Revised by PIC')).first);
    expect(tester.widget<MpTextField>(field).controller.text, 'Local draft');
    // A new edit can land between pointer down and pointer up.
    final press = await tester.startGesture(tester.getCenter(find.text('Replace with draft')));
    await tester.pump();
    final later = next.deepCopy()..revision += Int64.ONE;
    later.segments[2].items[1].planningTitle = 'Second PIC edit';
    show.onEvent(Event(rundownChanged: pb.RundownChanged(id: later.id, revision: later.revision, rundown: later)));
    await tester.pumpAndSettle();
    await press.up();
    await tester.pumpAndSettle();
    expect(edits, isEmpty, reason: 'The operator only reviewed the previous title.');
    expect(find.textContaining('The saved name is now “Second PIC edit”'), findsOneWidget);
    await tap(tester, find.text('Keep saved name'));
    expect(field, findsNothing);
    expect(find.text('Open draft'), findsNothing);
    expect(edits, isEmpty);
    expect(show.lib.value.rundown(next.id)!.segments[2].items[1].planningTitle, 'Second PIC edit');
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Card title Undo outlives the toast and stays inside Edit', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 47);
    window(tester, const Size(1152, 720));
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    final board = find.byType(Storyboard);
    await tap(tester, find.descendant(of: board, matching: find.text('Bacaan Alkitab')).first);
    await tap(tester, find.descendant(of: find.byType(EditInspector), matching: find.text('Bacaan Alkitab')).first);
    await tester.enterText(find.byWidgetPredicate((w) => w is MpTextField && w.name == 'Card title'), 'Reading');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 12));
    await tester.pumpAndSettle();
    expect(show.note.value, isNull);
    expect(find.text('Undo'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsNothing);
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    await tap(tester, find.text('Undo'));
    expect(edits, hasLength(2));
    expect(edits.last.replace.segments[2].items[1].planningTitle, isEmpty);
    expect(find.text('Change undone'), findsOneWidget);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('A file swap with the same title retires Undo and cannot receive the old draft', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 46);
    window(tester, const Size(1152, 720));
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    final board = find.byType(Storyboard);
    final field = find.byWidgetPredicate((w) => w is MpTextField && w.name == 'Card title');
    Finder title(String text) => find.descendant(of: find.byType(EditInspector), matching: find.text(text)).first;
    await tap(tester, find.descendant(of: board, matching: find.text('Bacaan Alkitab')).first);
    await tap(tester, title('Bacaan Alkitab'));
    await tester.enterText(field, 'Reading');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(show.note.value?.undo, isTrue);
    await tap(tester, title('Reading'));
    await tester.enterText(field, 'Text for the old file');
    final next = show.lib.value.rundown('r1')!.deepCopy();
    next.revision += Int64.ONE;
    final items = next.segments[2].items;
    items[1].presentation = items.last.presentation.deepCopy();
    show.onEvent(Event(rundownChanged: pb.RundownChanged(id: next.id, revision: next.revision, rundown: next)));
    await tester.pumpAndSettle();
    expect(show.note.value?.undo, isNot(true));
    expect(tester.widget<Storyboard>(board).view.plan.lastEdit, isNull);
    expect(find.textContaining('The source changed.'), findsOneWidget);
    expect(find.text('Replace with draft'), findsNothing);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(tester.widget<MpTextField>(field).controller.text, 'Text for the old file');
    await key(tester, LogicalKeyboardKey.tab);
    await key(tester, LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(field, findsNothing);
    expect(title('Reading'), findsOneWidget);
    expect(edits, hasLength(1));
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('A library title cannot show Saved or switch to another card after a disk failure', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 56);
    window(tester, const Size(1366, 768));
    final previous = core.answer;
    final attempts = <String>[];
    var full = true;
    core.answer = (r) {
      if (!r.hasEditPresentation()) return previous?.call(r);
      final request = r.editPresentation;
      attempts.add(request.ops.single.setName);
      if (full) throw CoreError(ErrorCode.ERROR_CODE_SAVE_FAILED, 'raw storage error');
      final revision = request.baseRevision + Int64.ONE;
      show.onEvent(Event(presentationChanged: PresentationChanged(id: request.id,
        revision: revision, ops: request.ops, summary: show.lib.value.presentations[request.id]!.deepCopy()
          ..revision = revision..name = attempts.last)));
      return Response(done: pb.Done(id: request.id, revision: revision));
    };
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    await tap(tester, find.descendant(of: find.byType(Storyboard), matching: find.text('Lagu Kedua')).first);
    await tap(tester, find.text('Edit lyrics'));
    await tap(tester, find.text('Lagu Kedua').first);
    final field = find.descendant(of: find.byType(CommitField), matching: find.byType(EditableText));
    await tester.enterText(field, 'New library name');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(attempts, ['New library name', 'New library name']);
    expect(find.text('New library name'), findsOneWidget);
    expect(find.text('Saved'), findsNothing);
    expect(find.textContaining('raw storage'), findsNothing);
    expect(find.textContaining('Check the drive'), findsOneWidget);
    expect(show.lib.value.presentations['b']!.name, 'Lagu Kedua');
    await key(tester, LogicalKeyboardKey.f12);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await key(tester, LogicalKeyboardKey.keyE);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(tester.widget<EditScreen>(find.byType(EditScreen)).card!.itemId, 'i5');
    full = false;
    await tap(tester, find.text('Retry save'));
    expect(attempts, hasLength(3));
    expect(find.textContaining('Check the drive'), findsNothing);
    expect(find.text('Saved'), findsOneWidget);
    await tap(tester, find.text('Back to rundown'));
    expect(show.lib.value.presentations['b']!.name, 'New library name');
    expect(core.sent, isEmpty);
    expect(edits, isEmpty);
    await done(tester);
  });

  testWidgets('A failed disk write keeps the card name as a draft until the booth commits the retry', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 50);
    window(tester, const Size(1024, 560));
    final complete = core.answer!;
    final attempts = <Int64>[];
    core.answer = (r) {
      if (r.hasEditRundown()) {
        attempts.add(r.editRundown.baseRevision);
        if (attempts.length == 1) throw CoreError(ErrorCode.ERROR_CODE_SAVE_FAILED, 'failed write');
      }
      return complete(r);
    };
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    Finder title(String text) => find.descendant(of: find.byType(EditInspector), matching: find.text(text)).first;
    await tap(tester, find.descendant(of: find.byType(Storyboard), matching: find.text('Lagu Kedua')).first);
    await tap(tester, title('Lagu Kedua'));
    final field = find.byWidgetPredicate((w) => w is MpTextField && w.name == 'Card title');
    await tester.enterText(field, 'Khotbah Minggu');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.textContaining('Check the drive'), findsOneWidget);
    expect(find.textContaining('Name confirmed'), findsNothing);
    expect(tester.widget<MpTextField>(field).controller.text, 'Khotbah Minggu');
    expect(show.note.value?.undo, isNot(true));
    expect(edits, isEmpty);
    await tap(tester, find.text('Retry save'));
    expect(attempts, [attempts.first, attempts.first]);
    expect(edits, hasLength(1));
    expect(title('Khotbah Minggu'), findsOneWidget);
    expect(find.textContaining('Check the drive'), findsNothing);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('An interrupted title save recovers on the right card and retries only on request', (tester) async {
    await tester.runAsync(loadFonts);
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 42);
    window(tester, const Size(1152, 720));
    final complete = core.answer!;
    int requests = 0;
    core.answer = (r) {
      if (!r.hasEditRundown()) return complete(r);
      requests++;
      if (requests == 2) return complete(r);
      if (requests == 3) complete(r);
      throw CoreError(ErrorCode.ERROR_CODE_CORE_UNAVAILABLE, 'connection closed');
    };
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    Finder card(String name) => find.descendant(of: find.byType(Storyboard), matching: find.text(name)).first;
    Finder title(String name) => find.descendant(of: find.byType(EditInspector), matching: find.text(name)).first;
    final field = find.byWidgetPredicate((w) => w is MpTextField && w.name == 'Card title');
    await tap(tester, card('Lagu Kedua'));
    await tap(tester, title('Lagu Kedua'));
    await tester.enterText(field, 'Khotbah Minggu');
    await tap(tester, card('Bacaan Alkitab'));
    expect(requests, 1);
    expect(edits, isEmpty);
    await tap(tester, card('Lagu Kedua'));
    expect(tester.widget<MpTextField>(field).controller.text, 'Khotbah Minggu');
    expect(find.textContaining('connection closed'), findsNothing);
    await tester.tapAt(const Offset(7, 220));
    await tester.pumpAndSettle();
    expect(requests, 1);
    await tap(tester, find.text('Retry save'));
    expect(requests, 2);
    expect(edits, hasLength(1));
    expect(title('Khotbah Minggu'), findsOneWidget);
    await tap(tester, title('Khotbah Minggu'));
    await tester.enterText(field, 'Renungan Adven');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(field, findsNothing);
    expect(title('Renungan Adven'), findsOneWidget);
    expect(show.note.value?.arg, 'Name confirmed at the booth');
    expect(find.text('Retry save'), findsNothing);
    expect(requests, 3);
    expect(edits, hasLength(2));
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Rename from the picture view preserves a waiting card, its notes and concurrent edits', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 46);
    window(tester, const Size(1152, 720));
    final doc = show.lib.value.rundowns.first.deepCopy();
    final waiting = doc.segments[2].items.last
      ..placeholder = 'Waiting for file'
      ..libraryCategory = 'PPT'
      ..operatorNote = 'Use a dark background';
    void receive() {
      doc.revision += Int64.ONE;
      show.onEvent(Event(rundownChanged: pb.RundownChanged(id: doc.id, revision: doc.revision, rundown: doc.deepCopy())));
    }
    receive();
    await key(tester, LogicalKeyboardKey.f12);
    await tap(tester, find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Show pictures')));
    final card = find.descendant(of: find.byType(Storyboard), matching: find.text('Waiting for file'));
    await tester.ensureVisible(card);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(card));
    await mouse.moveTo(tester.getCenter(card));
    await tester.pumpAndSettle();
    await tap(tester, find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == 'Actions for Waiting for file'));
    await tap(tester, find.text('Rename card'));
    final field = find.byWidgetPredicate((w) => w is MpTextField && w.name == 'Card title');
    expect(find.descendant(of: find.byType(EditInspector), matching: field), findsOneWidget);
    await tester.enterText(field, 'x' * 161);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Use up to 160 characters'), findsOneWidget);
    expect(edits, isEmpty);
    await tester.enterText(field, 'Sunday sermon');
    doc.segments[1].name = 'New opening';
    waiting.operatorNote = 'Check the revised pages';
    receive();
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(edits.single.baseRevision, doc.revision);
    expect(edits.single.replace.segments[1].name, 'New opening');
    expect(edits.single.replace.segments[2].items.last, waiting.deepCopy()..placeholder = 'Sunday sermon');
    expect(core.sent, isEmpty);
    await mouse.removePointer();
    await done(tester);
  });

  testWidgets('Renaming a laptop card changes its name, as in myPlan', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 75);
    window(tester, const Size(1366, 768));
    final doc = show.lib.value.rundowns.first.deepCopy();
    final laptop = pb.Item(id: 'guest', laptop: "Speaker's laptop", speaker: 'Ibu Maria');
    doc.segments[2].items.add(laptop);
    doc.revision += Int64.ONE;
    show.onEvent(Event(rundownChanged: pb.RundownChanged(id: doc.id, revision: doc.revision, rundown: doc.deepCopy())));
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    Finder title(Type area) => find.descendant(of: find.byType(area), matching: find.text("Speaker's laptop")).first;
    await tap(tester, title(Storyboard));
    await tap(tester, title(EditInspector));
    final field = find.byWidgetPredicate((w) => w is MpTextField && w.name == 'Card title');
    await tester.enterText(field, 'Laptop Ibu Maria');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(edits.single.replace.segments[2].items.last, laptop.deepCopy()..laptop = 'Laptop Ibu Maria');
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('A locked title opens the exact template card and explains which services change', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 46);
    final templateEdits = <pb.Template>[];
    final answer = core.answer;
    core.answer = (r) {
      if (!r.hasEditTemplate()) return answer?.call(r);
      final t = r.editTemplate.replace.deepCopy()..revision += Int64.ONE;
      templateEdits.add(t);
      show.onEvent(Event(templateChanged: pb.TemplateChanged(id: t.id, revision: t.revision, template: t)));
      return Response(done: pb.Done(id: t.id, revision: t.revision));
    };
    await key(tester, LogicalKeyboardKey.f12);
    await tap(tester, find.descendant(of: find.byType(Storyboard), matching: find.text('welcome.jpg')).first);
    final rename = find.descendant(of: find.byType(EditInspector), matching:
        find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == 'Rename card · welcome.jpg'));
    expect(rename, findsNothing);
    await tap(tester, find.text('Edit in template'));
    await tap(tester, rename);
    expect(find.textContaining('every service that uses this template card'), findsOneWidget);
    final field = find.byWidgetPredicate((w) => w is MpTextField && w.name == 'Card title');
    await tester.enterText(field, 'Welcome screen');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(templateEdits.single.segments.first.items.single.planningTitle, 'Welcome screen');
    expect(templateEdits.single.segments[1].items.single.planningTitle, isEmpty);
    expect(edits, isEmpty);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Inline names validate in the header and a disconnection cannot submit a draft', (tester) async {
    await tester.runAsync(loadFonts);
    final (_, core, edits) = await live(tester, rundownTelemetry(slide: 0),
        fake: FakeCore()..protocolMinor = 46, locale: const Locale('id'));
    window(tester, const Size(1024, 600));
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    Finder trigger(String name) => find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == name);
    Finder field(String name) => find.byWidgetPredicate((w) => w is MpTextField && w.name == name);
    final service = trigger('Ganti nama ibadah · Ibadah Minggu');
    final group = trigger('Ganti nama segmen · Praise & Worship');
    final titleFlags = tester.getSemantics(service).flagsCollection;
    expect(titleFlags.isButton, isTrue);
    expect(titleFlags.isHeader, isFalse);
    await tap(tester, service);
    await tester.enterText(field('Nama ibadah'), 'a' * 161);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Gunakan maksimal 160 karakter'), findsOneWidget);
    final error = tester.getBottomLeft(find.text('Gunakan maksimal 160 karakter'));
    expect(tester.getTopLeft(group).dy, greaterThan(error.dy));
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tap(tester, group);
    await tester.enterText(field('Nama segmen'), 'Pujian Jemaat');
    final beforeLoss = tester.widget<MpTextField>(field('Nama segmen')).controller;
    beforeLoss.selection = const TextSelection.collapsed(offset: 6);
    core.link.value = Link.lost;
    await tester.pump();
    expect(service, findsNothing);
    expect(group, findsNothing);
    expect(field('Nama segmen'), findsNothing);
    expect(edits, isEmpty);
    core.link.value = Link.ok;
    await tester.pumpAndSettle();
    final resumed = tester.widget<MpTextField>(field('Nama segmen')).controller;
    expect(resumed.text, 'Pujian Jemaat');
    expect(resumed.selection, const TextSelection.collapsed(offset: 6));
    resumed.selection = const TextSelection(baseOffset: 7, extentOffset: 13);
    core.link.value = Link.lost;
    await tester.pump();
    core.link.value = Link.ok;
    await tester.pumpAndSettle();
    final reopened = tester.widget<MpTextField>(field('Nama segmen')).controller;
    expect(reopened.selection.textInside(reopened.text), 'Jemaat');
    await key(tester, LogicalKeyboardKey.tab);
    expect(field('Nama segmen'), findsOneWidget, reason: 'Tab moves to Save before it can leave the editor.');
    expect(edits, isEmpty);
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(group, findsOneWidget);
    expect(edits, isEmpty);
    expect(core.sent, isEmpty);
    await done(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('Card metadata resolves an arrangement name without showing imported IDs', (tester) async {
    final (show, core, _) = await live(tester, rundownTelemetry(slide: 0));
    const unknownId = '8fe3972a-f006-4abc-bf46-6754c8114b5d';
    final library = sundayRundownSnapshot();
    final songs = library.rundowns.first.segments[2].items;
    songs.first.presentation.arrangement = 'arr';
    songs.last.presentation.arrangement = unknownId;
    show.onSnapshot(library);
    show.onTelemetry(rundownTelemetry(slide: 0));
    await tester.pumpAndSettle();
    expect(find.textContaining(unknownId), findsNothing);
    expect(find.textContaining('slides · Minggu'), findsWidgets);
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    final board = find.byType(Storyboard);
    expect(find.descendant(of: board, matching: find.textContaining('slides · Minggu')), findsWidgets);
    expect(find.textContaining(unknownId), findsNothing);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('A new song draft survives F12 and Ctrl+Tab, and only an explicit discard closes it', (tester) async {
    final (_, core, _) = await live(tester, rundownTelemetry(slide: 0));
    await key(tester, LogicalKeyboardKey.f12);
    await tap(tester, find.text('Library').first);
    await tap(tester, find.text('Create song'));
    const line = 'New words to keep';
    await tester.enterText(find.byType(EditableText).last, line);
    final words = tester.widget<EditableText>(find.byType(EditableText).last);
    words.controller.selection = const TextSelection.collapsed(offset: 5);
    await key(tester, LogicalKeyboardKey.escape);
    expect(find.text('Keep editing'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.escape);
    expect(find.text('Discard changes'), findsNothing);
    expect(words.focusNode.hasFocus, isTrue);
    expect(words.controller.selection.baseOffset, 5);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await key(tester, LogicalKeyboardKey.tab);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    expect(find.text(line), findsNothing);
    await key(tester, LogicalKeyboardKey.f12);
    expect(find.text(line), findsOneWidget);
    await tap(tester, find.text('Back to rundown'));
    await tap(tester, find.text('Keep editing'));
    expect(find.text(line), findsOneWidget);
    await tap(tester, find.text('Back to rundown'));
    await tap(tester, find.text('Discard changes'));
    expect(find.text(line), findsNothing);
    expect(find.text('Create song'), findsOneWidget);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Segment arrow opens one menu. Outside closes it and Escape cancels rename', (tester) async {
    final (_, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 14);
    await key(tester, LogicalKeyboardKey.f12);
    final actions = find.byWidgetPredicate((w) => w is MpActionMenu && w.label == 'Actions for Praise & Worship');
    await tap(tester, actions);
    expect(find.text('Rename'), findsOneWidget);
    await tester.tapAt(const Offset(92, 25));
    await tester.pumpAndSettle();
    expect(find.text('Rename'), findsNothing);
    expect(find.byType(Storyboard), findsOneWidget, reason: 'outside click must not activate Live');
    for (final cancel in [true, false]) {
      await tap(tester, actions);
      await tap(tester, find.text('Rename'));
      final field = find.descendant(of: find.byType(Storyboard), matching: find.byType(EditableText));
      await tester.enterText(field, 'Renamed');
      if (cancel) {
        await key(tester, LogicalKeyboardKey.escape);
      } else {
        await tester.tapAt(const Offset(420, 70));
      }
      await tester.pumpAndSettle();
      expect(field, findsNothing);
      expect(edits.length, cancel ? 0 : 1);
    }
    expect(edits.single.replace.segments[2].name, 'Renamed');
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Every Edit menu opens the same card and preserves the selected output and repeat', (tester) async {
    final (_, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 56);
    window(tester, const Size(1366, 768));
    await key(tester, LogicalKeyboardKey.f12);
    final board = find.byType(Storyboard);
    final view = tester.widget<Storyboard>(board).view;
    final song = find.descendant(of: board, matching: find.text('Lagu Kedua')).last;
    final row = find.ancestor(of: song, matching: find.byWidgetPredicate((w) => w is Pressable && w.revealOnHover));
    Finder menu(String label) => find.descendant(of: find.byType(MpMenu), matching: find.text(label));
    List<String> commands() => tester.widgetList<MpButton>(
        find.descendant(of: find.byType(MpMenu), matching: find.byType(MpButton))).map((w) => w.label!).toList();
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    final start = view.plan.selectedItem.value;
    await tester.tap(song, kind: PointerDeviceKind.mouse, buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    final all = commands();
    expect(all.take(3), ['Edit lyrics', 'Edit layout', 'Song order']);
    expect(all, containsAllInOrder(['Display preset', 'Card details', 'Rename card', 'Remove Lagu Kedua']));
    expect(view.plan.selectedItem.value, start);
    await key(tester, LogicalKeyboardKey.escape);
    final node = tester.widget<Pressable>(row).focusNode!;
    expect(node.hasFocus, isTrue);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await key(tester, LogicalKeyboardKey.f10);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    expect(commands(), all);
    await key(tester, LogicalKeyboardKey.escape);
    await tester.longPress(song);
    await tester.pumpAndSettle();
    expect(commands(), all);
    await key(tester, LogicalKeyboardKey.escape);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.moveTo(tester.getCenter(song));
    await tester.pumpAndSettle();
    final visibleTitles = find.text('Lagu Kedua').evaluate().length;
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Lagu Kedua'), findsNWidgets(visibleTitles), reason: 'an unclipped title needs no duplicate tooltip');
    final more = find.descendant(of: row, matching: find.bySemanticsLabel('Actions for Lagu Kedua'));
    await tap(tester, more);
    expect(commands(), all);
    await mouse.moveTo(tester.getCenter(menu('Remove Lagu Kedua')));
    await tester.pumpAndSettle();
    expect(more, findsOneWidget, reason: 'the menu must keep its source visible among identical titles');
    expect(view.plan.selectedItem.value, start);
    await tap(tester, menu('Edit lyrics'));
    expect(tester.widget<EditScreen>(find.byType(EditScreen)).card!.itemId, 'i6');
    await tap(tester, find.text('Back to rundown'));
    expect(song.hitTestable(), findsOneWidget, reason: 'the return keeps the same occurrence in reach');
    tester.view.physicalSize = const Size(1920, 1032);
    await tester.pumpAndSettle();
    await tester.tap(song, kind: PointerDeviceKind.mouse, buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    final compact = commands();
    for (final label in ['Edit lyrics', 'Edit layout', 'Song order', 'Display preset', 'Card details']) {
      expect(compact, isNot(contains(label)));
    }
    expect(compact, containsAllInOrder(['Select card', 'Select cards of this type', 'Rename card', 'Remove Lagu Kedua']));
    await key(tester, LogicalKeyboardKey.escape);
    tester.view.physicalSize = const Size(1366, 768);
    await tester.pumpAndSettle();
    tester.widget<OutputPreview>(find.byType(OutputPreview)).onSelect('bc', 2);
    await tester.pumpAndSettle();
    await tester.tap(song, kind: PointerDeviceKind.mouse, buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    await tap(tester, menu('Edit layout'));
    expect(view.cardStyle.value?.item.itemId, 'i6');
    expect(view.cardStyle.value?.screen, 'bc');
    expect(view.cardStyle.value?.start, 2);
    await mouse.removePointer();
    expect(edits, isEmpty);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  for (final pictures in [false, true]) {
    testWidgets('Edit double-click selects immediately, then opens the song once in ${pictures ? 'pictures' : 'list'}', (tester) async {
      final (_, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 56);
      await key(tester, LogicalKeyboardKey.f12);
      if (pictures) await tap(tester, find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Show pictures')));
      final board = find.byType(Storyboard);
      final view = tester.widget<Storyboard>(board).view;
      final song = find.descendant(of: board, matching: find.text('Lagu Kedua')).first;
      await tester.ensureVisible(song);
      await tester.pumpAndSettle();
      final point = tester.getCenter(song);
      await tester.tapAt(point, kind: PointerDeviceKind.mouse);
      await tester.pump(const Duration(milliseconds: 80));
      expect(view.plan.selectedItem.value, sundayIndex('b'));
      expect(find.byType(EditScreen), findsNothing);
      await tester.tapAt(point, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      expect(find.byType(MpTextField), findsNothing);
      expect(tester.widget<EditScreen>(find.byType(EditScreen)).card!.itemId, 'i5');
      await tap(tester, find.text('Back to rundown'));
      expect(view.plan.selectedItem.value, sundayIndex('b'));
      expect(edits, isEmpty);
      expect(core.sent, isEmpty);
      await done(tester);
    });
  }

  testWidgets('A menu cannot remove a different card after reordering or after a lost connection', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 56);
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    final board = find.byType(Storyboard);
    final row = find.descendant(of: board, matching: find.text('Bacaan Alkitab')).first;
    Future<VoidCallback> removeAction() async {
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.tap(row, kind: PointerDeviceKind.mouse, buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();
      final name = find.descendant(of: find.byType(MpMenu), matching: find.text('Remove Bacaan Alkitab'));
      final color = DefaultTextStyle.of(tester.element(name)).style.color!;
      expect(color.r, greaterThan(color.g * 1.6));
      return tester.widget<MpButton>(find.ancestor(of: name, matching: find.byType(MpButton))).onPressed!;
    }
    final old = await removeAction();
    final doc = show.lib.value.rundown('r1')!.deepCopy()..revision += Int64.ONE;
    final cards = doc.segments[2].items;
    cards.insert(0, cards.removeAt(1));
    show.onEvent(Event(rundownChanged: pb.RundownChanged(id: doc.id, revision: doc.revision, rundown: doc)));
    await tester.pumpAndSettle();
    expect(find.byType(MpMenu), findsNothing);
    old();
    final beforeDisconnect = await removeAction();
    core.link.value = Link.lost;
    await tester.pumpAndSettle();
    expect(find.byType(MpMenu), findsNothing);
    beforeDisconnect();
    expect(edits, isEmpty);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('A verse action opens card layout with no lyric editor or write', (tester) async {
    final (_, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: _BibleCore()..protocolMinor = 56);
    await key(tester, LogicalKeyboardKey.f12);
    final board = find.byType(Storyboard);
    final row = find.descendant(of: board, matching: find.text('Bacaan Alkitab')).first;
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(row));
    await mouse.moveTo(tester.getCenter(row));
    await tester.pumpAndSettle();
    await tap(tester, find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == 'Verse layout · Bacaan Alkitab'));
    expect(find.byType(EditScreen), findsNothing);
    expect(find.byType(EditCanvas), findsWidgets);
    await tester.pumpWidget(const SizedBox());
    await mouse.removePointer();
    expect(edits, isEmpty);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Hover and touch expose tools without a delete target in either card view', (tester) async {
    final (_, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 14);
    await key(tester, LogicalKeyboardKey.f12);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(52, 24));
    final actions = find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == 'Actions for Bacaan Alkitab');
    final remove = find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == 'Remove Bacaan Alkitab');
    for (final pictures in [false, true]) {
      if (pictures) await tap(tester, find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Show pictures')));
      final card = find.descendant(of: find.byType(Storyboard), matching: find.text('Bacaan Alkitab'));
      await tester.ensureVisible(card);
      await tester.pumpAndSettle();
      expect(actions, findsNothing);
      expect(remove, findsNothing);
      await tap(tester, card);
      expect(actions, findsOneWidget, reason: 'one tap exposes the action on a touch screen');
      await mouse.moveTo(tester.getCenter(card));
      await tester.pumpAndSettle();
      expect(actions, findsOneWidget);
      expect(remove, findsNothing);
      await mouse.moveTo(tester.getCenter(find.text('welcome.jpg').first));
      await tester.pumpAndSettle();
      expect(actions, findsNothing);
      expect(find.bySemanticsLabel('Remove welcome.jpg'), findsNothing);
      await tap(tester, find.text('Edit slides'));
      await tap(tester, find.text('Back to rundown'));
      expect(actions, findsNothing, reason: 'returning to a selected card does not count as touching it');
      await tap(tester, find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Select cards')));
      await mouse.moveTo(tester.getCenter(card));
      await tester.pumpAndSettle();
      expect(actions, findsNothing);
      await key(tester, LogicalKeyboardKey.escape);
      await mouse.moveTo(const Offset(32, 23));
      await tester.pumpAndSettle();
    }
    await mouse.removePointer();
    expect(edits, isEmpty);
    expect(core.sent, isEmpty);
    await done(tester);
  });
}
