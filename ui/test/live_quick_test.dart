import 'dart:async';

import 'package:fixnum/fixnum.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart' show Response, Request, Done, ErrorCode, PresentationChanged, PresentationOp, Event, GeneratedMessageGenericExtensions;
import 'package:mypresenter_ui/api/client.dart' show CoreError;
import 'package:mypresenter_ui/edit/song_order.dart' show SongCard;
import 'package:mypresenter_ui/design/widgets.dart';
import 'package:mypresenter_ui/edit/live_add.dart';
import 'package:mypresenter_ui/edit/live_lyrics.dart';
import 'package:mypresenter_ui/edit/storyboard.dart';
import 'package:mypresenter_ui/editors/output_preview.dart';
import 'package:mypresenter_ui/show/air_pane.dart';
import 'package:mypresenter_ui/show/playlist_pane.dart';
import 'package:mypresenter_ui/show/slide_tile.dart';

import 'editors_fixture.dart' show editorLooks;
import 'live_safety_test.dart' show live, key, done;
import 'object_menu_test.dart' show secondary, menu, shortcut;
import 'support.dart';

Finder _inside(Type pane, Finder target) => find.descendant(of: find.byType(pane), matching: target);
Future<void> _select(WidgetTester t, String label) async {
  await t.ensureVisible(menu(label));
  await t.tap(menu(label));
  await t.pumpAndSettle();
}

class _OrderCore extends FakeCore {
  final accepted = Completer<Response>();
  @override
  Future<Response> request(Request r, {Duration timeout = const Duration(seconds: 5)}) =>
      r.hasEditRundown() ? accepted.future : super.request(r, timeout: timeout);
}

void main() {
  for (final key in ['C', '4']) {
    testWidgets('A pending song order accepts $key only after the booth saves the visible repeat', (t) async {
      final core = _OrderCore()..protocolMinor = 35;
      final (show, _) = await loadedRundown(t, fake: core);
      show.onTelemetry(rundownTelemetry(id: 'b', slide: 2, item: 'i5')..slides = 3);
      final card = SongCard.at(show, 'r1', show.liveItem)!;
      final before = card.current.item!;
      final after = before.deepCopy()..groupOrder.addAll(['b-v', 'b-c', 'b-c']);
      final saved = card.save(before, after);
      final pressed = key == 'C' ? show.jump(key) : show.goToNumber(4);
      expect(core.sent, isEmpty);
      core.accepted.complete(Response(done: Done(id: 'r1')));
      await saved;
      await pressed;
      expect(core.sent.single.goSlide.index, 3);
      expect(core.sent.single.goSlide.itemId, 'i5');
      await done(t);
    });
  }

  for (final accept in [true, false]) {
    testWidgets('New Chorus is visible before Save, and a waiting Next follows confirmation = $accept', (t) async {
      final core = _OrderCore()..protocolMinor = 35;
      final (show, _) = await loadedRundown(t, fake: core);
      show.onTelemetry(rundownTelemetry(id: 'b', slide: 2, item: 'i5')..slides = 3);
      final card = SongCard.at(show, 'r1', show.liveItem)!;
      final before = card.current.item!;
      final after = before.deepCopy()..groupOrder.addAll(['b-v', 'b-c', 'b-c']);
      final saved = card.save(before, after);
      expect(show.gridOrder(show.liveItem, 'b').length, 4);
      expect(show.gridLiveSlide, 2);
      expect(show.next?.index, 3);
      final pressed = show.goNext();
      expect(core.sent, isEmpty);
      if (accept) {
        core.accepted.complete(Response(done: Done(id: 'r1')));
        await saved;
        await pressed;
        expect(core.sent.single.goSlide.index, 3);
        expect(core.sent.single.goSlide.itemId, 'i5');
      } else {
        final failure = expectLater(saved, throwsA(isA<CoreError>()));
        core.accepted.completeError(CoreError(ErrorCode.ERROR_CODE_STALE_REVISION, 'changed'));
        await failure;
        await pressed;
        expect(core.sent, isEmpty);
        expect(show.gridOrder(show.liveItem, 'b').length, 3);
      }
      await done(t);
    });
  }

  testWidgets('Inserting a lyric keeps an explicitly prepared repeat on its original words', (t) async {
    final (show, core) = await loadedRundown(t, fake: FakeCore()..protocolMinor = 35);
    show.onTelemetry(rundownTelemetry(slide: 2)..slides = 9);
    final song = (await show.loadDoc('a'))!.presentation.deepCopy();
    show.cue.value = show.slideTarget(show.liveItem, 'a', 6);
    song.groups[0].slides.insert(1, slide('inserted', 'A new slide'));
    show.onEvent(Event(presentationChanged: PresentationChanged(id: 'a', revision: Int64(2),
      ops: [PresentationOp(replace: song)])));
    expect(show.gridLiveSlide, 3);
    expect(show.cue.value?.index, 7);
    expect(show.gridOrder(show.liveItem, 'a')[7].slide.id, 'a3');
    expect(core.sent, isEmpty);
    await done(t);
  });
  testWidgets('A live lyric draft stays on the same slide across F8, Space types, menus never advance', (t) async {
    final (show, core, edits) = await live(t, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 35);
    t.view.physicalSize = const Size(1366, 768);
    await t.pumpAndSettle();
    await secondary(t, find.byType(SlideTile).first);
    await key(t, LogicalKeyboardKey.f8);
    expect(core.sent, isEmpty);
    await _select(t, 'Edit lyrics');
    expect(find.byType(MultiView), findsOneWidget);
    final field = _inside(LiveLyricsPane, find.byType(EditableText));
    expect(field, findsOneWidget);
    await t.enterText(field, 'Words still in progress');
    await key(t, LogicalKeyboardKey.space);
    await t.pump(const Duration(seconds: 1));
    expect(core.sent, isEmpty);
    expect(find.text('Apply to Live'), findsOneWidget);
    await shortcut(t, LogicalKeyboardKey.keyA);
    expect(t.widget<EditableText>(field).controller.selection.textInside('Words still in progress'), 'Words still in progress');
    await t.sendKeyDownEvent(LogicalKeyboardKey.f8);
    await t.sendKeyRepeatEvent(LogicalKeyboardKey.f8);
    await t.sendKeyUpEvent(LogicalKeyboardKey.f8);
    await t.pump();
    expect(core.sent.single.goSlide.index, 1);
    show.onTelemetry(rundownTelemetry(slide: 1));
    await t.pumpAndSettle();
    expect(t.widget<EditableText>(field).controller.text, 'Words still in progress');
    expect(find.text('Save changes'), findsOneWidget);
    expect(edits, isEmpty);
    await done(t);
  });

  testWidgets('Open insert, appearance and the current segment plus menu without changing Live', (t) async {
    final (show, core, edits) = await live(t, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 35);
    t.view.physicalSize = const Size(1366, 768);
    final other = core.answer;
    core.answer = (r) => r.hasGetLooks() ? Response(looks: editorLooks()) : other?.call(r);
    await t.pumpAndSettle();
    await secondary(t, find.byType(SlideTile).at(1));
    await _select(t, 'Insert slide after this one');
    expect(_inside(LiveLyricsPane, find.byType(EditableText)), findsOneWidget);
    await key(t, LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.byType(RundownRail), findsOneWidget);
    await secondary(t, find.byType(SlideTile).first);
    await _select(t, 'Card appearance');
    expect(_inside(LiveCardAppearance, find.byType(OutputPreview)), findsOneWidget);
    expect(_inside(LiveCardAppearance, find.text('Automatic · Songs')), findsOneWidget);
    await key(t, LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    final plus = find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Add to Praise & Worship'));
    await t.tap(plus);
    await t.pumpAndSettle();
    expect(menu('Add song'), findsOneWidget);
    expect(menu('Add content'), findsOneWidget);
    await _select(t, 'Add text');
    expect(t.widget<LiveAddPane>(find.byType(LiveAddPane)).segmentId, 'g3');
    expect(find.byType(MultiView), findsOneWidget);
    expect(show.air.value.slide, 0);
    expect(show.cue.value, isNull);
    expect(core.sent, isEmpty);
    expect(edits, isEmpty);
    await done(t);
  });

  testWidgets('Add a song targets the clicked segment even when the show advances', (t) async {
    final (show, core, edits) = await live(t, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 35);
    t.view.physicalSize = const Size(1024, 720);
    await t.pumpAndSettle();
    await secondary(t, _inside(RundownRail, find.text('Firman')).first);
    await _select(t, 'Add song');
    expect(t.widget<LiveAddPane>(find.byType(LiveAddPane)).segmentId, 'g4');
    await key(t, LogicalKeyboardKey.f8);
    expect(core.sent.single.goSlide.index, 1);
    show.onTelemetry(rundownTelemetry(slide: 1));
    await t.pumpAndSettle();
    expect(t.widget<LiveAddPane>(find.byType(LiveAddPane)).segmentId, 'g4');
    expect(edits, isEmpty);
    await done(t);
  });
}
