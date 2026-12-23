import 'dart:async';

import 'package:fixnum/fixnum.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/client.dart' show CoreError;
import 'package:mypresenter_ui/api/pb/api.pb.dart'
    show Arrangement, CheckLyrics, Correction, ErrorCode, FitSavedLyrics, GeneratedMessageGenericExtensions, LyricReferenceStatus,
        Done, Event, LyricReview, LyricSectionRename, LyricSplit, Presentation, PresentationChanged, PresentationDoc,
        PresentationItem, PresentationOp, Request, Response, RundownChanged, SlideText, SongProposal;
import 'package:mypresenter_ui/design/widgets.dart' show MpButton;
import 'package:mypresenter_ui/edit/edit_screen.dart' show EditScreen, SlideGrid;
import 'package:mypresenter_ui/edit/lyric_tools.dart';
import 'package:mypresenter_ui/edit/song_order.dart';
import 'package:mypresenter_ui/edit/storyboard.dart' show Storyboard;
import 'package:mypresenter_ui/editors/fields.dart' show SlidePicker;
import 'package:mypresenter_ui/l10n/strings_en.dart';
import 'package:mypresenter_ui/l10n/strings_id.dart';
import 'package:mypresenter_ui/plan/plan.dart' show CheckRun, Finding, FindingKind;
import 'package:mypresenter_ui/show/playlist_pane.dart' show MpMenu;
import 'package:mypresenter_ui/state/slides.dart' show arrangementTitle, groupsInOrder, songOrderSummary;

import 'package:mypresenter_ui/show/slide_selection.dart';

import 'editors_fixture.dart' show editorLooks;
import 'live_safety_test.dart' show done, key, live;
import 'support.dart';

class _SavingCore extends FakeCore {
  final saved = Completer<void>();

  @override
  Future<Response> request(Request r, {Duration timeout = const Duration(seconds: 5)}) async {
    if (r.hasEditRundown()) await saved.future;
    return super.request(r, timeout: timeout);
  }
}

class _ReviewCore extends FakeCore {
  _ReviewCore() { protocolMinor = 14; }

  final review = Completer<Response>();
  final checks = <CheckLyrics>[];
  final fits = <FitSavedLyrics>[];

  @override
  Future<Response> request(Request r, {Duration timeout = const Duration(seconds: 5)}) async {
    if (r.hasCheckLyrics()) {
      checks.add(r.checkLyrics);
      return review.future;
    }
    if (r.hasFitSavedLyrics()) {
      fits.add(r.fitSavedLyrics);
      return Response(songProposal: SongProposal(
        baseRevision: Int64(1), presentation: songB(), splits: [LyricSplit(slideId: 'b1', offsets: [4])],
      ));
    }
    return super.request(r, timeout: timeout);
  }
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _openSong(WidgetTester tester) async {
  await key(tester, LogicalKeyboardKey.f12);
  await _tap(tester, find.descendant(of: find.byType(Storyboard), matching: find.text('Lagu Kedua')).first);
  await _tap(tester, find.text('Edit lyrics'));
}

Finder _tip(String label) => find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, label));
Finder _row(String name) => find.descendant(of: find.byType(SongOrderList), matching: find.text(name));
Finder _menu(String label) => find.descendant(of: find.byType(MpMenu), matching: find.text(label));

void main() {
  testWidgets('A take during a song order save uses the confirmed revision of that same card', (tester) async {
    final core = _SavingCore()..protocolMinor = 50;
    final (show, _, edits) = await live(tester, rundownTelemetry(id: 'b', slide: 2, item: 'i5'), fake: core);
    final index = show.liveItem!;
    final card = SongCard.at(show, 'r1', index)!;
    final source = card.current.item!;
    final save = card.save(source, PresentationItem(groupOrder: ['b-c', 'b-v', 'b-c']));
    final take = show.send(show.slideTarget(index, 'b', 0), explicit: true);
    await tester.pump(const Duration(milliseconds: 60));
    expect(core.sent, isEmpty);
    core.saved.complete();
    await tester.pumpAndSettle();
    await Future.wait([save, take]);
    expect(edits.single.replace.segments[2].items.last.presentation.groupOrder, ['b-c', 'b-v', 'b-c']);
    final sent = core.sent.single;
    expect((sent.goSlide.itemId, sent.goSlide.index), ('i5', 0));
    expect(sent.expected.revision, show.lib.value.rundown('r1')!.revision);
    show.onTelemetry(rundownTelemetry(id: 'b', slide: 0, item: 'i5')..groupOrder.addAll(['b-c', 'b-v', 'b-c']));
    await done(tester);
  });

  testWidgets('A second operator edit cancels a take waiting for the song order receipt', (tester) async {
    final core = _SavingCore()..protocolMinor = 50;
    final (show, _, _) = await live(tester, rundownTelemetry(id: 'b', slide: 2, item: 'i5'), fake: core);
    final respond = core.answer!;
    core.answer = (request) {
      final reply = respond(request);
      if (request.hasEditRundown()) {
        final other = show.lib.value.rundown('r1')!.deepCopy()..revision = Int64(3);
        other.segments[2].items.last.presentation.groupOrder.clear();
        show.onEvent(Event(rundownChanged: RundownChanged(id: other.id, revision: other.revision, rundown: other)));
      }
      return reply;
    };
    final index = show.liveItem!;
    final card = SongCard.at(show, 'r1', index)!;
    final save = card.save(card.current.item!, PresentationItem(groupOrder: ['b-c', 'b-v', 'b-c']));
    final take = show.send(show.slideTarget(index, 'b', 0), explicit: true);
    core.saved.complete();
    await tester.pumpAndSettle();
    await Future.wait([save, take]);
    expect(core.sent, isEmpty);
    expect(show.pending.value, isNull);
    expect(show.air.value.slide, 2);
    await done(tester);
  });

  testWidgets('Repeat a chorus three times in one edit and insert a section after Live', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(id: 'b', slide: 2, item: 'i5'));
    tester.view.physicalSize = const Size(1366, 768);
    await tester.pumpAndSettle();
    await _tap(tester, _tip('Song order'));
    Future<void> choose(String section, int at, String label) async {
      await _tap(tester, _row(section).first);
      await _tap(tester, find.byWidgetPredicate((w) => w is MpButton &&
          w.semanticLabel == 'Actions for $section at position $at'));
      await _tap(tester, _menu(label));
    }
    List<String> order() => edits.last.replace.segments[2].items.last.presentation.groupOrder;
    void confirm() => show.onTelemetry(rundownTelemetry(id: 'b', slide: 2, item: 'i5')..groupOrder.addAll(order()));
    await choose('Chorus', 2, 'Repeat twice more');
    expect(edits, hasLength(1));
    expect(order(), ['b-v', 'b-c', 'b-c', 'b-c']);
    confirm();
    await tester.pumpAndSettle();
    expect(show.gridLiveSlide, 2);
    expect(show.next?.index, 3);
    expect(_row('Chorus · 3'), findsOneWidget);
    await _tap(tester, _tip('Undo order change'));
    expect(order(), isEmpty);
    expect(_row('Chorus · 3'), findsNothing);
    confirm();
    await tester.pumpAndSettle();
    await choose('Verse', 1, 'Add after the live section');
    expect(order(), ['b-v', 'b-c', 'b-v']);
    confirm();
    await tester.pumpAndSettle();
    expect(_row('Live'), findsOneWidget);
    await _tap(tester, _row('Add section'));
    await _tap(tester, _menu('End of song'));
    await _tap(tester, _menu('Chorus'));
    expect(order(), ['b-v', 'b-c', 'b-v', 'b-c']);
    confirm();
    await tester.pumpAndSettle();
    await _tap(tester, _row('Add section'));
    await _tap(tester, _menu('Chorus'));
    expect(order(), ['b-v', 'b-c', 'b-c', 'b-v', 'b-c']);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('A wrap and a text search go to the intended chorus without changing Live', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 31);
    final answers = core.answer;
    core.answer = (r) => r.hasGetLooks() ? Response(looks: editorLooks()) : answers?.call(r);
    await key(tester, LogicalKeyboardKey.f12);
    await _tap(tester, find.descendant(of: find.byType(Storyboard), matching: find.text('Lagu Pembuka')).first);
    final plan = tester.widget<Storyboard>(find.byType(Storyboard)).view.plan;
    await _tap(tester, find.text('Edit lyrics'));
    final lyrics = tester.widget<EditScreen>(find.byType(EditScreen));
    final card = lyrics.card!;
    final words = lyrics.edit.field.text;
    plan.check.value = CheckRun(card.planId, plan.playlist!.revision,
      session: '', displayVersion: show.displayVersion.value,
      presentations: {card.songId: lyrics.edit.edits.savedRevision(card.songId)!},
      findings: [Finding(FindingKind.wrap, card.current.index, slide: 7, slideId: 'a4', screen: 'Screen')]);
    await tester.pumpAndSettle();
    await _tap(tester, find.byWidgetPredicate((w) => w is MpButton &&
        (w.semanticLabel?.startsWith('Check a line break') ?? false)));
    expect(tester.widget<SlideGrid>(find.byType(SlideGrid)).selected, 7);
    expect(find.textContaining('The text wraps.'), findsOneWidget);
    expect(_row('Chorus · 2'), findsOneWidget);
    final repeats = find.descendant(of: find.byType(SlideGrid), matching: find.text('Chorus · 2'));
    expect(repeats, findsNWidgets(2));
    await _tap(tester, repeats.first);
    expect(lyrics.edit.selectedSlideId, 'a3');
    expect(lyrics.edit.orderSection.value, 3);
    expect(tester.widget<SlideGrid>(find.byType(SlideGrid)).selected, 6);
    expect(lyrics.edit.field.text, words);
    await _tap(tester, find.text('Back to rundown'));
    await _tap(tester, find.byType(SlidePicker).first);
    expect(find.text('Search by number, section or text'), findsOneWidget);
    await tester.enterText(find.byType(EditableText).last, 'chorus 2 tiga');
    await tester.pumpAndSettle();
    expect(find.text('Slide 8 · Chorus · 2').hitTestable(), findsOneWidget);
    final line = find.text('Baris tiga chorus Baris empat chorus').hitTestable();
    expect(line, findsOneWidget);
    await tester.enterText(find.byType(EditableText).last, 'chorus tiga');
    await tester.pumpAndSettle();
    expect(find.text('Slide 4 · Chorus').hitTestable(), findsOneWidget);
    expect(find.text('Slide 8 · Chorus · 2').hitTestable(), findsOneWidget);
    expect(line, findsNWidgets(2));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(tester.widget<SlidePicker>(find.byType(SlidePicker).first).index, 7);
    expect(edits, isEmpty);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Song order protects the saved source of the live section after a split', (tester) async {
    final report = rundownTelemetry(id: 'b', slide: 1, item: 'i5')..revisedSlide = 2;
    final (_, core, edits) = await live(tester, report, fake: FakeCore()..protocolMinor = 51);
    await _tap(tester, _tip('Song order'));
    final rows = tester.widget<SongOrderList>(find.byType(SongOrderList));
    expect(rows.liveRow, 1);
    expect(rows.liveSlide, 'b3');
    await _tap(tester, _row('Chorus'));
    await key(tester, LogicalKeyboardKey.delete);
    await tester.pumpAndSettle();
    expect(find.textContaining('Show another section'), findsOneWidget);
    expect(edits, isEmpty);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Live editing follows the confirmed song order without taking or restarting a slide', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(id: 'b', slide: 2, item: 'i5'));
    tester.view.physicalSize = const Size(1366, 768);
    await tester.pumpAndSettle();
    await _tap(tester, _tip('Song order'));
    expect(_row('Live'), findsOneWidget);
    await _tap(tester, _row('Chorus'));
    await key(tester, LogicalKeyboardKey.delete);
    await tester.pumpAndSettle();
    expect(edits, isEmpty);
    expect(find.textContaining('Show another section'), findsOneWidget);
    await _tap(tester, _row('Add section'));
    await key(tester, LogicalKeyboardKey.space);
    expect(core.sent, isEmpty, reason: 'Space cannot take a slide from a menu');
    await _tap(tester, _menu('Verse'));
    final parts = edits.single.replace.segments[2].items.last.presentation.groupOrder;
    expect(parts, ['b-v', 'b-c', 'b-v']);
    expect(core.sent, isEmpty);
    expect(show.orderOf(show.liveItem, 'b'), hasLength(3), reason: 'Wait for the booth');
    expect(show.gridOrder(show.liveItem, 'b'), hasLength(5));
    expect(show.gridLiveSlide, 2);
    expect(show.next?.index, 3);
    expect(tester.widget<SlideSelection>(find.byType(SlideSelection)).slides, hasLength(5));
    show.onTelemetry(rundownTelemetry(id: 'b', slide: 2, item: 'i5')..groupOrder.addAll(parts)..slides = 5);
    await tester.pumpAndSettle();
    expect(show.next?.index, 3);
    expect(_row('Live'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(core.sent.single.goSlide.itemId, 'i5');
    expect(core.sent.single.goSlide.index, 3);
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(SongOrderList), findsNothing);
    await done(tester);
  });

  test('Order labels follow playback and preserve repeats, authored names and unnamed section numbers', () {
    final song = songB()..selectedArrangement = 'full';
    song.arrangements.addAll([
      Arrangement(id: 'full', name: 'Master', groups: ['b-v', 'b-c', 'b-c']),
      Arrangement(id: 'old', name: ' Master 2 ', groups: ['b-v']),
      Arrangement(id: 'short', name: 'Acoustic', groups: ['b-c']),
    ]);
    expect(song.arrangements.map(arrangementTitle), [null, null, 'Acoustic']);
    expect(arrangementTitle(Arrangement(id: 'uuid', name: 'uuid')), isNull);
    expect(songOrderSummary(SId(), song, PresentationItem()), 'Verse → Chorus → Chorus');
    final card = PresentationItem(arrangement: 'short');
    expect(songOrderSummary(SEn(), song, card), 'Chorus');
    card.groupOrder.addAll(['b-c', 'missing', 'b-v', 'b-c']);
    song.groups.last.name = ' ';
    expect(songOrderSummary(SId(), song, card), 'Bagian 2 → Verse → Bagian 2');
    expect(songOrderSummary(SEn(), song, card), 'Section 2 → Verse → Section 2');
  });

  test('The card override wins over a named order. Missing IDs fall back to the song', () {
    final p = songB()..selectedArrangement = 'default';
    p.arrangements.addAll([
      Arrangement(id: 'default', groups: ['b-v', 'b-c', 'b-c']),
      Arrangement(id: 'other', groups: ['b-c', 'b-v']),
    ]);
    List<String> sequence(String? id, [List<String> parts = const []]) =>
      groupsInOrder(p, id, parts).map((g) => g.id).toList();
    expect(sequence('other', ['b-v', 'gone', 'b-v']), ['b-v', 'b-v']);
    expect(sequence('other', ['gone']), ['b-c', 'b-v']);
    expect(sequence('gone'), ['b-v', 'b-c', 'b-c']);
    p.selectedArrangement = 'gone';
    expect(sequence(null), ['b-v', 'b-c']);
  });

  testWidgets('Hover keeps the lyric cue readable and the next drag target still', (tester) async {
    await tester.runAsync(loadFonts);
    final (_, core, _) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 14);
    tester.view.physicalSize = const Size(1366, 768);
    const cue = 'A new day filled with grace';
    const longCue = 'Jemaat bersama menyanyikan bagian pengulangan pada akhir bait yang panjang ini';
    final song = songB();
    song.groups.first.slides[0] = slide('b1', cue);
    song.groups.last.slides[0] = slide('b3', longCue);
    final answer = core.answer;
    core.answer = (request) => request.hasGetPresentation() && request.getPresentation.id == song.id
        ? Response(presentation: PresentationDoc(presentation: song, revision: Int64(1)))
        : answer?.call(request);
    await _openSong(tester);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    final grips = find.descendant(of: find.byType(SongOrderList), matching: find.byType(ReorderableDragStartListener));
    final lastGrip = tester.getRect(grips.last);
    final resting = tester.getRect(_row(cue));
    await mouse.moveTo(tester.getTopLeft(_row(cue)) + const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(_tip('Repeat'), findsOneWidget);
    expect(tester.renderObject<RenderParagraph>(_row(cue)).didExceedMaxLines, isFalse);
    expect(tester.getRect(grips.last), lastGrip);
    expect(tester.getRect(_row(cue)), resting);
    final label = tester.renderObject<RenderParagraph>(_row(longCue));
    final before = find.text(longCue).evaluate().length;
    await mouse.moveTo(tester.getTopLeft(_row(longCue)) + const Offset(5, 5));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 600));
    expect(label.didExceedMaxLines, isTrue);
    expect(find.text(longCue).evaluate().length, before + 1);
    await mouse.removePointer();
    await tester.pumpAndSettle();
    await done(tester);
  });

  testWidgets('A drop stays visible in its slot until the booth confirms it', (tester) async {
    final core = _SavingCore()..protocolMinor = 14;
    final (_, _, edits) = await live(tester, rundownTelemetry(slide: 0), fake: core);
    await _openSong(tester);
    final grips = find.descendant(of: find.byType(SongOrderList), matching: find.byType(ReorderableDragStartListener));
    final slot = tester.getRect(grips.first);
    final drag = await tester.startGesture(tester.getCenter(grips.last), kind: PointerDeviceKind.mouse);
    await drag.moveTo(slot.center);
    await tester.pumpAndSettle();
    // The moving copy shares the list's paint surface even over Web platform views.
    expect(_row('Chorus'), findsOneWidget);
    await drag.up();
    for (var i = 0; i < 18; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(_row('Chorus'), findsOneWidget);
    }
    expect(tester.getRect(grips.first), slot);
    expect(tester.widget<ReorderableDragStartListener>(grips.first).enabled, isFalse);
    expect(find.text('Saving order…'), findsNothing);
    // The slide grid follows the drop before the booth replies, just like the order list.
    expect(tester.widget<SlideGrid>(find.byType(SlideGrid)).tiles.first.slide.id, 'b3');
    final pending = tester.getRect(_row('Chorus'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Saving order…'), findsOneWidget);
    expect(tester.getRect(_row('Chorus')), pending);
    core.saved.complete();
    await tester.pumpAndSettle();
    expect(tester.getRect(grips.first), slot);
    expect(tester.getRect(_row('Chorus')), pending);
    expect(tester.widget<ReorderableDragStartListener>(grips.first).enabled, isTrue);
    expect(edits.single.replace.segments[2].items.last.presentation.groupOrder, ['b-c', 'b-v']);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Drag, repeat, undo and keyboard actions keep the same text and update this card only', (tester) async {
    final (_, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 14);
    await _openSong(tester);
    final edit = tester.widget<EditScreen>(find.byType(EditScreen)).edit;
    final words = edit.field.text;
    SlideGrid slides() => tester.widget<SlideGrid>(find.byType(SlideGrid));
    List<String> order() => edits.last.replace.segments[2].items.last.presentation.groupOrder;
    expect(find.text('This card only'), findsOneWidget);
    expect(slides().tiles.map((r) => r.slide.id), ['b1', 'b2', 'b3']);
    final grip = find.descendant(of: find.byType(SongOrderList), matching: find.byType(ReorderableDragStartListener));
    final drag = await tester.startGesture(tester.getCenter(grip.last));
    await tester.pump();
    await drag.moveBy(const Offset(0, -25));
    await tester.pump();
    await drag.moveBy(const Offset(0, -37));
    await tester.pump(const Duration(milliseconds: 300));
    await drag.up();
    await tester.pumpAndSettle();
    expect(order(), ['b-c', 'b-v']);
    expect(edits.single.replace.segments[4].items.single.presentation.groupOrder, isEmpty);
    expect(slides().tiles.first.slide.id, 'b3');
    expect(slides().selected, 0);
    expect(edit.selectedSlideId, 'b3');
    final action = find.byWidgetPredicate((w) => w is MpButton && w.semanticLabel == 'Actions for Chorus at position 1');
    await _tap(tester, action);
    expect(_menu('Repeat'), findsOneWidget);
    await tester.tapAt(const Offset(980, 450));
    await tester.pumpAndSettle();
    expect(find.byType(MpMenu), findsNothing);
    await _tap(tester, _row('Chorus'));
    await _tap(tester, action);
    await _tap(tester, _menu('Repeat'));
    expect(order(), ['b-c', 'b-c', 'b-v']);
    expect(slides().selected, 1);
    expect(slides().tiles.map((r) => r.slide.id), ['b3', 'b3', 'b1', 'b2']);
    final previousAnswer = core.answer;
    core.answer = (request) {
      if (request.hasCheckLyrics()) return Response(lyricReview: LyricReview());
      if (request.hasFitSavedLyrics()) {
        return Response(songProposal: SongProposal(presentation: songB(), baseRevision: Int64(1)));
      }
      return previousAnswer?.call(request);
    };
    await _tap(tester, find.text('Refine lyrics'));
    expect(find.textContaining('2 sections · 4 slides'), findsOneWidget);
    slides().onPressed!(0);
    await tester.pumpAndSettle();
    expect(edit.orderSection.value, 0);
    expect(edit.selectedSlideId, 'b3');
    await _tap(tester, _tip('Undo order change'));
    expect(order(), ['b-c', 'b-v']);
    expect(find.textContaining('2 sections · 3 slides'), findsOneWidget);
    await _tap(tester, _row('Verse'));
    await key(tester, LogicalKeyboardKey.arrowUp, alt: true);
    await tester.pumpAndSettle();
    expect(order(), ['b-v', 'b-c']);
    await _tap(tester, _row('Chorus'));
    await key(tester, LogicalKeyboardKey.delete);
    await tester.pumpAndSettle();
    expect(order(), ['b-v']);
    await _tap(tester, find.text('Add section'));
    await _tap(tester, _menu('Chorus'));
    expect(order(), ['b-v', 'b-c']);
    expect(edit.field.text, words);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('An insertion from myPlan keeps the edit on the original card and rejects a concurrent reorder', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0));
    final target = SongCard.at(show, 'r1', sundayIndex('b'))!;
    final before = target.current.item!;
    final library = sundayRundownSnapshot();
    final items = library.rundowns.first.segments[2].items;
    items.last.operatorNote = 'After the reading';
    items.insert(0, items.last.deepCopy()..id = 'added');
    show.onSnapshot(library);
    await tester.pumpAndSettle();
    final updated = PresentationItem(groupOrder: ['b-c', 'b-v']);
    await target.save(before, updated);
    await tester.pumpAndSettle();
    final saved = edits.single.replace.segments[2].items;
    expect(saved.last.id, 'i5');
    expect(saved.last.operatorNote, 'After the reading');
    expect(saved.last.presentation.groupOrder, ['b-c', 'b-v']);
    expect(saved.first.presentation.groupOrder, isEmpty);
    await expectLater(target.save(before, PresentationItem(groupOrder: ['b-v'])), throwsA(isA<CoreError>()));
    expect(edits, hasLength(1));
    expect(core.sent, isEmpty);
    await done(tester);
  });

  for (final (reason, message) in [
    ('Internet connection unavailable. Reconnect and try again.', 'Internet connection unavailable'),
    ('The lyric checker is busy. Try again.', 'Another lyric check is running'),
  ]) {
    testWidgets('Lyric review keeps the words and explains $message', (tester) async {
      final core = _ReviewCore();
      await live(tester, rundownTelemetry(slide: 0), fake: core);
      await _openSong(tester);
      final edit = tester.widget<EditScreen>(find.byType(EditScreen)).edit;
      final words = edit.field.text;
      await tester.tap(find.text('Refine lyrics'));
      await tester.pump();
      expect(core.fits, hasLength(1));
      core.review.completeError(CoreError(ErrorCode.ERROR_CODE_REJECTED, reason));
      await tester.pumpAndSettle();
      expect(find.textContaining(message), findsOneWidget);
      expect(find.byType(LyricDecisions), findsNothing);
      expect(edit.suggestions.value, isEmpty);
      expect(edit.field.text, words);
      expect(core.sent, isEmpty);
      await done(tester);
    });
  }

  testWidgets('Refine Lyrics starts both checks once. Cancel drops a late result and retains the text', (tester) async {
    final core = _ReviewCore();
    await live(tester, rundownTelemetry(slide: 0), fake: core);
    await _openSong(tester);
    final edit = tester.widget<EditScreen>(find.byType(EditScreen)).edit;
    final words = edit.field.text;
    await tester.tap(find.text('Refine lyrics'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1100));
    expect(find.byType(LyricProgress), findsOneWidget);
    expect(core.checks.single.skipSections, isFalse);
    expect(core.checks.single.skipWording, isFalse);
    expect(core.fits.single.splits, isEmpty);
    await tester.tap(find.text('Cancel review'));
    await tester.pumpAndSettle();
    expect(find.byType(LyricProgress), findsNothing);
    core.review.complete(Response(lyricReview: LyricReview(
      status: LyricReferenceStatus.LYRIC_REFERENCE_STATUS_MATCHED,
      suggestions: [Correction(slideId: 'b1', before: 'Lagu', after: 'Lagu baru')],
    )));
    await tester.pumpAndSettle();
    expect(edit.suggestions.value, isEmpty);
    expect(find.text('Reference matched'), findsNothing);
    expect(edit.field.text, words);
    await _tap(tester, _tip('Review options'));
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(LyricScopeMenu), findsNothing);
    await _tap(tester, _tip('Review options'));
    expect(find.text('Find the chorus'), findsNothing);
    await _tap(tester, find.text('Check words and spelling'));
    expect(core.checks.last.skipWording, isFalse);
    expect(core.checks.last.skipSections, isTrue);
    expect(core.fits, hasLength(1));
    expect(core.sent, isEmpty);
    await done(tester);
  });

  for (final accept in [false, true]) {
    testWidgets('Refine lyrics explains the repeated verse before ${accept ? "renaming" : "keeping"} it', (tester) async {
      final (_, core, _) = await live(tester, rundownTelemetry(slide: 0),
          fake: FakeCore()..protocolMinor = 14, locale: const Locale('id'));
      final song = songB()..id = 'draft'..selectedArrangement = 'arr';
      song.groups.first.name = 'Bait 1';
      song.groups.last.name = 'Bait 2';
      song.groups.last.slides.first.elements.first.text.text = 'Mari bernyanyi bersama';
      song.arrangements.add(Arrangement(id: 'arr', name: 'Master', groups: ['b-v', 'b-c', 'b-c']));
      core.answer = (r) => r.hasProposeSong() ? Response(songProposal: SongProposal(
        presentation: song,
        review: LyricReview(sectionRenames: [LyricSectionRename(groupId: 'b-c', before: 'Bait 2', after: 'Chorus')]),
      )) : null;
      await key(tester, LogicalKeyboardKey.f12);
      await _tap(tester, find.text('Pustaka').first);
      await _tap(tester, find.text('Buat lagu'));
      final field = find.byType(EditableText).last;
      await tester.enterText(field, 'Mari bernyanyi bersama');
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Olah lirik'));
      expect(find.text('Muncul 2 kali dalam lagu. Tandai semuanya sebagai reff (Chorus)?'), findsOneWidget);
      expect(find.text('“Mari bernyanyi bersama”'), findsOneWidget);
      expect(find.text('Master'), findsNothing);
      await _tap(tester, find.descendant(of: find.byType(LyricDecisions), matching: find.text(accept ? 'Terima' : 'Biarkan')));
      expect(find.text('Muncul 2 kali dalam lagu. Tandai semuanya sebagai reff (Chorus)?'), findsNothing);
      expect(tester.widget<EditableText>(field).controller.text, contains(accept ? '[Chorus]' : '[Bait 2]'));
      expect(tester.widget<SlideGrid>(find.byType(SlideGrid)).tiles.map((s) => s.slide.id), ['b1', 'b2', 'b3', 'b3']);
      expect(core.sent, isEmpty);
      await done(tester);
    });
  }

  testWidgets('New song edits the prepared text and retains repeats when the title or one word changes', (tester) async {
    final (_, core, _) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 14);
    final saved = <Presentation>[];
    int proposals = 0;
    core.answer = (r) {
      if (r.hasProposeSong()) {
        proposals++;
        expect(r.proposeSong.checkReferences, isTrue);
        expect(r.proposeSong.name, isEmpty);
        final proposal = songB()..id = 'draft'..name = 'Lagu kedua baris satu';
        return Response(songProposal: SongProposal(presentation: proposal));
      }
      if (r.hasEditPresentation()) {
        saved.add(r.editPresentation.ops.first.replace.deepCopy());
        return Response(done: Done(revision: Int64(1)));
      }
      if (r.hasGetPresentation() && r.getPresentation.id == 'draft' && saved.isNotEmpty) {
        return Response(presentation: PresentationDoc(presentation: saved.last, revision: Int64(1)));
      }
      return null;
    };
    await key(tester, LogicalKeyboardKey.f12);
    await _tap(tester, find.text('Library').first);
    await _tap(tester, find.text('Create song'));
    final field = find.byType(EditableText).last;
    final name = find.byWidgetPredicate((w) => w is EditableText && w.focusNode.debugLabel == 'song name');
    bool typingLyrics() => tester.widget<EditableText>(field).focusNode.hasFocus;
    await _tap(tester, name);
    expect(typingLyrics(), isFalse);
    await tester.tapAt(tester.getBottomRight(field) - const Offset(36, 35));
    await tester.pumpAndSettle();
    expect(typingLyrics(), isTrue, reason: 'The whole empty field accepts a click');
    await _tap(tester, name);
    await key(tester, LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(typingLyrics(), isTrue);
    await _tap(tester, name);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(typingLyrics(), isTrue);
    await tester.enterText(field, 'raw words');
    await tester.pumpAndSettle();
    expect(proposals, 0, reason: 'typing never runs the review early');
    expect(find.text('Save in Songs'), findsNothing);
    await _tap(tester, find.text('Refine lyrics'));
    String text() => tester.widget<EditableText>(field).controller.text;
    expect(text(), contains('[Verse]\nLagu kedua baris satu'));
    expect(find.text('Lagu kedua baris satu'), findsWidgets);
    await _tap(tester, _row('Chorus'));
    final action = find.byWidgetPredicate((w) => w is MpButton && w.semanticLabel == 'Actions for Chorus at position 2');
    await _tap(tester, action);
    await _tap(tester, _menu('Repeat'));
    SlideGrid grid() => tester.widget<SlideGrid>(find.byType(SlideGrid));
    expect(grid().tiles.map((s) => s.slide.id), ['b1', 'b2', 'b3', 'b3']);
    expect(grid().selected, 3);
    grid().onPressed!(1);
    await tester.pumpAndSettle();
    expect(tester.widget<EditableText>(field).controller.selection.baseOffset, text().indexOf('Lagu kedua baris dua'));
    final title = find.byWidgetPredicate((w) => w is EditableText && w.controller.text == 'Lagu kedua baris satu');
    await tester.enterText(title, 'Sunday song');
    await tester.pumpAndSettle();
    await tester.enterText(field, text().replaceFirst('baris dua', 'baris baru'));
    await tester.pumpAndSettle();
    expect(grid().tiles[1].text, 'Lagu kedua baris baru');
    expect(grid().tiles.map((s) => s.slide.id), ['b1', 'b2', 'b3', 'b3']);
    await _tap(tester, find.text('Save in Songs'));
    expect(proposals, 1, reason: 'manual edits never run another automatic pass');
    expect(saved.single.name, 'Sunday song');
    expect(saved.single.groups.first.slides.last.elements.first.text.text, 'Lagu kedua baris baru');
    expect(groupsInOrder(saved.single).map((g) => g.id), ['b-v', 'b-c', 'b-c']);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('A spelling warning without a replacement has no Accept action and Alt+Enter moves on', (tester) async {
    final (_, core, _) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 14);
    await _openSong(tester);
    core.answer = (r) {
      if (r.hasCheckLyrics()) {
        return Response(lyricReview: LyricReview(
          baseRevision: Int64(1),
          suggestions: [
            Correction(slideId: 'b1', before: 'Lagu', after: 'Lagu'),
            Correction(slideId: 'b2', before: 'Lagu', after: 'Nyanyian'),
          ],
        ));
      }
      if (r.hasEditPresentation() && r.editPresentation.ops.any((op) => op.hasApplySuggestion())) {
        fail('A warning cannot replace text');
      }
      return null;
    };
    await _tap(tester, find.text('Refine lyrics'));
    expect(find.text('Check how “Lagu” is written.'), findsOneWidget);
    expect(find.text('Accept'), findsNothing);
    expect(find.text('Keep'), findsOneWidget);
    final edit = tester.widget<EditScreen>(find.byType(EditScreen)).edit;
    final before = edit.field.text;
    expect(edit.atCursor!.$1.slideId, 'b1');
    final field = find.byWidgetPredicate((w) => w is EditableText && w.controller == edit.field);
    tester.widget<EditableText>(field).focusNode.requestFocus();
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await key(tester, LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pumpAndSettle();
    expect(edit.atCursor!.$1.slideId, 'b2');
    expect(edit.field.text, before);
    expect(edit.suggestions.value, hasLength(2));
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Each decision keeps the other suggestions and uses the last confirmed revision', (tester) async {
    final (show, core, _) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 14);
    await _openSong(tester);
    final applied = <FitSavedLyrics>[];
    final doc = songB();
    var revision = 1;
    Response changed(PresentationOp op) {
      final next = Int64(++revision);
      show.onEvent(Event(presentationChanged: PresentationChanged(id: 'b', revision: next, ops: [op])));
      return Response(done: Done(revision: next));
    }

    core.answer = (r) {
      if (r.hasCheckLyrics()) {
        return Response(lyricReview: LyricReview(
          status: LyricReferenceStatus.LYRIC_REFERENCE_STATUS_MATCHED,
          baseRevision: Int64(1),
          suggestions: [Correction(slideId: 'b1', before: 'Lagu', after: 'Nyanyian')],
          sectionRenames: [LyricSectionRename(groupId: 'b-v', before: 'Verse', after: 'Verse 1')],
        ));
      }
      if (r.hasEditPresentation()) {
        final op = r.editPresentation.ops.single;
        if (op.hasApplySuggestion()) {
          final box = doc.groups.first.slides.first.elements.first.text;
          box.text = box.text.replaceFirst('Lagu', 'Nyanyian');
          return changed(PresentationOp(setSlideText: SlideText(slideId: 'b1', text: box.text)));
        }
        if (op.hasRenameLyricSection()) {
          doc.groups.first.name = op.renameLyricSection.after;
          return changed(op);
        }
        fail('Unexpected edit');
      }
      if (r.hasFitSavedLyrics()) {
        final fit = r.fitSavedLyrics;
        if (fit.baseRevision == Int64.ZERO) {
          final preview = doc.deepCopy();
          for (final g in preview.groups) {
            final last = g.slides.last;
            final words = last.elements.first.text.text;
            last.elements.first.text.text = 'Lagu';
            g.slides.add(slide('${last.id}-split', words.substring(5)));
          }
          return Response(songProposal: SongProposal(
            baseRevision: Int64(1), presentation: preview,
            splits: [for (final id in ['b2', 'b3']) LyricSplit(slideId: id, offsets: [4])],
          ));
        }
        expect(fit.baseRevision.toInt(), revision);
        applied.add(fit);
        final group = doc.groups.singleWhere((g) => g.slides.last.id == fit.splits.single.slideId);
        final last = group.slides.last;
        final box = last.elements.first.text;
        group.slides.add(slide('${last.id}-split', box.text.substring(5)));
        box.text = 'Lagu';
        return changed(PresentationOp(replace: doc.deepCopy()));
      }
      return null;
    };
    await _tap(tester, find.text('Refine lyrics'));
    expect(find.text('1 / 4'), findsOneWidget);
    final edit = tester.widget<EditScreen>(find.byType(EditScreen)).edit;
    await _tap(tester, find.text('Accept'));
    expect(edit.field.text, contains('Nyanyian kedua'));
    expect(find.text('1 / 3'), findsOneWidget);
    await _tap(tester, find.text('Accept'));
    expect(edit.field.text, contains('[Verse 1]'));
    expect(find.text('1 / 2'), findsOneWidget);
    await _tap(tester, find.text('Apply breaks'));
    await _tap(tester, find.text('Apply breaks'));
    expect(applied.map((r) => r.splits.single.slideId), ['b2', 'b3']);
    expect(edit.doc!.groups.expand((g) => g.slides), hasLength(5));
    expect(find.text('Slide breaks saved'), findsOneWidget);
    expect(core.sent, isEmpty);
    await done(tester);
  });
}
