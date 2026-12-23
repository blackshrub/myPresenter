import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show Scrollable, ScrollableState, Size, ValueKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/client.dart' show CoreError, Link;
import 'package:mypresenter_ui/api/pb/api.pb.dart' as pb;
import 'package:mypresenter_ui/design/widgets.dart' show MpDisclosureRow, MpSwitch;
import 'package:mypresenter_ui/edit/edit_screen.dart' show EditScreen, LyricsEditor;
import 'package:mypresenter_ui/editors/drafts.dart';
import 'package:mypresenter_ui/platform/recovery.dart';
import 'package:mypresenter_ui/settings/setup.dart';
import 'package:mypresenter_ui/show/air_pane.dart' show EditLiveCue;
import 'package:mypresenter_ui/show/slide_tile.dart' show SlideTile, Tally;
import 'package:mypresenter_ui/show/playlist_pane.dart' show RailEntry, RundownRail;
import 'package:mypresenter_ui/show/slides_pane.dart' show LiveNextCue;
import 'package:mypresenter_ui/state/show.dart';

import 'editors_fixture.dart' show editorLooks;
import 'live_safety_test.dart' show done, key, live;
import 'support.dart';

class _SlowPresets extends FakeCore {
  final replies = <Completer<pb.Response>>[];

  @override
  Future<pb.Response> request(pb.Request r, {Duration timeout = const Duration(seconds: 5)}) {
    if (!r.hasGetLooks() && !r.hasGetUsage()) return super.request(r, timeout: timeout);
    final next = Completer<pb.Response>();
    replies.add(next);
    return next.future;
  }
}

void main() {
  test('Preset refresh ignores stale replies and stale failures', () async {
    final core = _SlowPresets()..protocolMinor = 35;
    final show = ShowController(core)..onSnapshot(sundayRundownSnapshot());
    final setup = SetupController(show);
    addTearDown(setup.dispose);
    final first = setup.loadLooks();
    show.displayVersion.value++;
    final third = setup.loadLooks();
    core.replies[2].complete(pb.Response(looks: pb.LookList(looks: [pb.LookInfo(name: 'Current')])));
    await third;
    core.replies[1].completeError(CoreError(pb.ErrorCode.ERROR_CODE_CORE_UNAVAILABLE, 'old failure'));
    core.replies[0].complete(pb.Response(looks: pb.LookList()));
    await first;
    expect(setup.looks.value!.looks.single.name, 'Current');
    expect(setup.presetsUnavailable.value, isFalse);
  });

  test('an older library scan cannot overwrite newer counts or report an obsolete error', () async {
    final core = _SlowPresets()..protocolMinor = 66;
    final show = ShowController(core)..onSnapshot(sundayRundownSnapshot());
    final setup = SetupController(show);
    addTearDown(setup.dispose);
    final first = setup.loadUsage();
    final second = setup.loadUsage();
    final latest = setup.loadUsage();
    core.replies[2].complete(pb.Response(usage: pb.Usage(looks: [pb.LookUsage(name: 'Songs', own: 8)])));
    await latest;
    core.replies[1].completeError(CoreError(pb.ErrorCode.ERROR_CODE_CORE_UNAVAILABLE, 'old failure'));
    core.replies[0].complete(pb.Response(usage: pb.Usage()));
    await Future.wait([first, second]);
    expect(setup.usage.value!.looks.single.own, 8);
    expect(setup.error.value, isNull);
  });

  testWidgets('Effective booth rules keep audience, stage, older booths and disabled automation separate', (tester) async {
    const picture = pb.ContentKind.CONTENT_KIND_FULL_PICTURE;
    const deck = pb.ContentKind.CONTENT_KIND_PRESENTATION;
    final core = FakeCore()..protocolMinor = 36;
    final setup = SetupController(ShowController(core));
    addTearDown(setup.dispose);
    setup.info.value = pb.SetupInfo(autoLearned: [pb.KindChoice(kind: picture, name: 'Learned')]);
    expect(setup.displayFor(deck), 'Learned');
    setup.looks.value = pb.LookList(effectiveAuto: pb.AutoSettings(on: true, choices: [
      pb.KindChoice(kind: picture, name: 'Audience'),
      pb.KindChoice(kind: picture, screenId: 'stage', name: 'Speaker'),
    ]));
    expect(setup.displayFor(picture, screen: 'stage'), 'Speaker');
    expect(setup.displayFor(deck), 'Audience');
    expect(setup.displayFor(deck, screen: 'stage'), isNull);
    expect(setup.displayFor(picture, screen: 'other'), isNull);
    setup.looks.value = pb.LookList(effectiveAuto: pb.AutoSettings(on: false,
      choices: [pb.KindChoice(kind: picture, name: 'Audience')]));
    expect(setup.displayFor(picture), isNull);
    setup.looks.value = pb.LookList();
    expect(setup.displayFor(picture), 'Learned');
  });

  testWidgets('Refresh restores the card preset picker on first entry and recovers a failed load in place', (tester) async {
    window(tester, const Size(1366, 768));
    final recovery = EditRecovery((_) {})
      ..set('place', {'plan': 'r1', 'item': 'i3', 'kind': 'rundown'});
    var requests = 0;
    final core = FakeCore()..protocolMinor = 35;
    core.answer = (r) {
      if (!r.hasGetLooks()) return null;
      if (++requests == 1) throw CoreError(pb.ErrorCode.ERROR_CODE_CORE_UNAVAILABLE, 'test offline');
      return pb.Response(looks: editorLooks());
    };
    final show = ShowController(core, recovery: recovery)
      ..onSnapshot(sundayRundownSnapshot())
      ..onTelemetry(rundownTelemetry(slide: 0));
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    core.sent.clear();
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    expect(requests, 1);
    expect(find.widgetWithText(MpDisclosureRow, 'Display preset'), findsNothing);
    await tester.tap(find.text('Reload display presets'));
    await tester.pumpAndSettle();
    expect(requests, 2);
    expect(find.text('Edit layout'), findsOneWidget);
    await tester.tap(find.widgetWithText(MpDisclosureRow, 'Display preset'));
    await tester.pumpAndSettle();
    expect(find.text('Automatic · Songs'), findsNWidgets(2), reason: 'the row and the choice');
    await key(tester, LogicalKeyboardKey.escape);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await key(tester, LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Live keeps the playing card in view without taking over a manual scroll or a preview', (tester) async {
    final (show, core, _) = await live(tester, rundownTelemetry(slide: 0));
    final plan = show.lib.value.rundown('r1')!.deepCopy();
    final items = plan.segments[2].items;
    for (var i = 0; i < 9; i++) {
      items.insert(1, items.first.deepCopy()..id = 'extra$i');
    }
    await show.editRundown(plan);
    await tester.pumpAndSettle();
    show.onTelemetry(rundownTelemetry(id: 'r', item: 'i4', slide: 0));
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(880, 612);
    await tester.pumpAndSettle();
    final rail = find.descendant(of: find.byType(RundownRail), matching: find.byType(Scrollable)).first;
    final playing = find.byWidgetPredicate((w) => w is RailEntry && w.live);
    final position = tester.state<ScrollableState>(rail).position;
    expect(position.pixels, greaterThan(0));
    expect(tester.getRect(rail).contains(tester.getCenter(playing)), isTrue);

    position.jumpTo(0);
    await tester.pumpAndSettle();
    show.onTelemetry(rundownTelemetry(id: 'r', item: 'i4', slide: 1));
    await tester.pumpAndSettle();
    expect(position.pixels, 0, reason: 'pages in the same card leave a manual scroll alone');
    show.viewed.value = flat(show.lib.value.rundown('r1')!).ids.indexOf('i3');
    show.onTelemetry(rundownTelemetry(id: 'b', item: 'i5', slide: 0));
    await tester.pumpAndSettle();
    expect(position.pixels, 0, reason: 'keep the preview in view');
    show.showLiveItem();
    await tester.pumpAndSettle();
    expect(tester.getRect(rail).contains(tester.getCenter(playing)), isTrue);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('An inserted Bible reading returns to the actual sermon page and never takes it automatically', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(id: 'r', item: 'i4', slide: 0));
    core.protocolMinor = 35;
    show.lib.value.presentations['r']!.library = 'PPT';
    final handleEdit = core.answer;
    core.answer = (request) {
      if (request.hasMakeScripture()) {
        return pb.Response(presentation: pb.PresentationDoc(presentation: reading()..id = 'inserted'));
      }
      if (!request.hasEditRundown()) return handleEdit?.call(request);
      // A saved card receives its permanent ID from the core.
      final saved = request.deepCopy();
      for (final item in saved.editRundown.replace.segments[2].items.where((i) => i.id.isEmpty)) {
        item.id = 'new-reading';
      }
      return handleEdit?.call(saved);
    };
    await show.addScripture('John 10:10', 'John 10:10');
    final card = edits.single.replace.segments[2].items.firstWhere((i) => i.presentation.presentationId == 'inserted');
    expect(show.interruptedPage, isNull);
    expect(core.sent, isEmpty);

    // The sermon advanced after the operator prepared the reading.
    show.onTelemetry(rundownTelemetry(id: 'r', item: 'i4', slide: 1));
    show.onTelemetry(rundownTelemetry(id: 'inserted', item: card.id, slide: 0));
    await tester.pumpAndSettle();
    final back = show.interruptedPage!;
    expect(back.index, 1);
    expect(show.previous, back);
    expect(show.next!.presentationId, 'inserted');
    expect(find.text('Return to presentation · slide 2'), findsOneWidget);
    show.onTelemetry(rundownTelemetry(id: 'inserted', item: card.id, slide: 1));
    await tester.pumpAndSettle();
    expect(show.previous!.presentationId, 'inserted');

    // Another edit moves the deck during the reading. Use card and page
    // IDs to recover its new position, and ignore an outdated button.
    final updated = show.lib.value.rundown('r1')!.deepCopy();
    final items = updated.segments[2].items;
    items.insert(0, items.removeLast());
    await show.editRundown(updated);
    await tester.pumpAndSettle();
    expect(show.interruptedPage!.item, back.item! + 1);
    show.resumePage(back);
    expect(core.sent, isEmpty);
    show.clickCues = true;
    show.onTelemetry(rundownTelemetry(id: 'inserted', item: card.id, slide: 2));
    await tester.pumpAndSettle();
    expect(show.next, isNull);
    expect(show.afterBoundary?.presentationId, 'b');
    await key(tester, LogicalKeyboardKey.space);
    expect(core.sent, isEmpty, reason: 'do not leave a sermon on the last verse');
    await tester.tap(find.text('Cue presentation · slide 2'));
    await tester.pumpAndSettle();
    expect(core.sent, isEmpty);
    expect(show.next, show.interruptedPage);
    await tester.tap(find.text('Return to presentation · slide 2'));
    await tester.pump();
    expect(core.sent.single.goSlide, pb.GoSlide(itemId: 'i4', presentationId: 'r', index: 1));
    show.onTelemetry(rundownTelemetry(id: 'r', item: 'i4', slide: 1));
    await tester.pumpAndSettle();
    expect(show.interruptedPage, isNull);
    expect(find.text('Return to presentation · slide 2'), findsNothing);
    show.resumePage(back);
    expect(core.sent, hasLength(1), reason: 'the old button cannot replay the page');
    await done(tester);
  });

  testWidgets('Start again opens the service when a legacy connection keeps a PDF on screen', (tester) async {
    final (show, core, _) = await live(tester, rundownTelemetry(id: 'r', item: 'i4', slide: 2));
    core.protocolMinor = 34;
    show.lib.value.presentations['r']!.library = 'PPT';
    final opening = show.itemTarget(1)!;
    expect(show.needsClick(opening), isTrue);
    await show.startOver();
    show.onTelemetry(rundownTelemetry(id: 'r', item: '', slide: 2, done: const [])..progress.run = 2);
    await tester.pump();
    expect(show.nextShown, opening);
    core.sent.clear();
    await key(tester, LogicalKeyboardKey.space);
    expect(core.sent, [pb.LiveCommand(goItemId: 'i1')]);
    await done(tester);
  });

  testWidgets('End Live drops the tally. An early Start again reply keeps one opening slide', (tester) async {
    final (show, core, _) = await live(tester, rundownTelemetry(slide: 2));
    final snapshot = sundayRundownSnapshot();
    snapshot.rundowns.first.segments.removeRange(0, 2);
    show.onSnapshot(snapshot);
    show.onTelemetry(rundownTelemetry(slide: 2, done: const []));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lagu Kedua').first);
    await tester.pumpAndSettle();
    final back = find.text('Back to Live · Lagu Pembuka');
    expect(back, findsOneWidget);
    show.onTelemetry(rundownTelemetry(done: const ['i3'])..segment = pb.SegmentState(runEnded: true));
    await tester.pumpAndSettle();
    expect(back, findsNothing);
    expect(find.text('Nothing on air'), findsOneWidget);
    expect(core.sent, isEmpty);
    await show.startOver();
    expect(core.sent.single.hasStartOver(), isTrue);
    show.onTelemetry(rundownTelemetry(item: '', done: const [])..progress.run = 2);
    await tester.pumpAndSettle();
    expect(show.viewed.value, show.next!.item);
    final tiles = tester.widgetList<SlideTile>(find.byType(SlideTile)).toList();
    expect(tiles, hasLength(9));
    expect(tiles.first.tally, Tally.next);
    expect(tiles.skip(1).every((tile) => tile.tally == Tally.none), isTrue);
    expect(core.sent, hasLength(1));
    await done(tester);
  });

  testWidgets('Lyrics always separates confirmed and pending Live positions, including F8 and a disconnect', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0));
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lagu Kedua').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit lyrics').first);
    await tester.pumpAndSettle();
    expect(find.byType(LyricsEditor), findsOneWidget);
    final current = find.byType(EditLiveCue);
    expect(find.bySemanticsLabel('Live · Lagu Pembuka · Slide 1 of 9'), findsOneWidget);
    expect(find.descendant(of: find.byType(LiveNextCue), matching: find.text('F8')), findsOneWidget);
    await key(tester, LogicalKeyboardKey.f8);
    expect(core.sent.single.goSlide.presentationId, 'a');
    expect(core.sent.single.goSlide.index, 1);
    expect(find.descendant(of: current, matching: find.text('Slide 1 of 9')), findsOneWidget);
    show.onTelemetry(rundownTelemetry(slide: 1));
    await tester.pumpAndSettle();
    expect(find.descendant(of: current, matching: find.text('Slide 2 of 9')), findsOneWidget);
    core.link.value = Link.lost;
    await tester.pumpAndSettle();
    expect(current, findsNothing);
    expect(find.byType(LiveNextCue), findsNothing);
    expect(edits, isEmpty);
    await done(tester);
  });

  testWidgets('Edit keeps the local cue and hidden output visible and opens its switch without sending', (tester) async {
    await tester.runAsync(loadFonts);
    final data = rundownTelemetry(slide: 0)..hiddenOutputs.add('bc');
    data.outputs.where((o) => o.screenId == 'bc').single.receivers = 0;
    final (show, core, _) = await live(tester, data, fake: FakeCore()..protocolMinor = 75);
    final jump = show.slideTarget(show.liveItem, 'a', 3);
    show.cue.value = jump;
    await tester.pumpAndSettle();
    expect(find.text('Stage still follows Live.'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('inspect-bc')), matching: find.text('Not connected to a screen')), findsOneWidget);
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    expect(find.text('Cued · Screens unchanged'), findsOneWidget);
    expect(find.bySemanticsLabel('Hidden · Broadcast'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Hidden · Broadcast'));
    await tester.pumpAndSettle();
    final toggle = find.byWidgetPredicate((w) => w is MpSwitch && w.label == 'Broadcast');
    expect(tester.widget<MpSwitch>(toggle).value, isFalse);
    expect(show.cue.value, jump);
    expect(core.sent, isEmpty);
    await tester.tap(toggle);
    await tester.pump();
    expect(core.sent.single.setOutputVisible, pb.SetOutputVisible(screenId: 'bc', visible: true));
    expect(tester.widget<MpSwitch>(toggle).value, isFalse);
    show.onTelemetry(rundownTelemetry(slide: 0));
    await tester.pumpAndSettle();
    expect(tester.widget<MpSwitch>(toggle).value, isTrue);
    await key(tester, LogicalKeyboardKey.escape);
    await key(tester, LogicalKeyboardKey.escape);
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    expect(find.text('Hidden · Broadcast'), findsNothing);
    expect(show.cue.value, jump);
    expect(core.sent, hasLength(1));
    await done(tester);
  });

  testWidgets('Edit names the live rundown, including when editing elsewhere, and drops stale tallies', (tester) async {
    final (show, core, _) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 36);
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    final tally = find.byWidgetPredicate((w) => w is RailEntry && w.live && w.name == 'Ibadah Minggu');
    expect(tally, findsOneWidget);
    expect(find.textContaining('Next in Live · Ibadah Minggu'), findsOneWidget);
    await tester.tap(find.text('Library').first);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Live · Lagu Pembuka · Slide 1 of 9'), findsOneWidget);
    tester.view.physicalSize = const Size(1093, 566);
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(LiveNextCue), matching: find.textContaining('Lagu Pembuka')), findsOneWidget);
    expect(tally, findsOneWidget);
    core.link.value = Link.lost;
    await tester.pump();
    expect(tally, findsNothing);
    core.link.value = Link.ok;
    show.onTelemetry(rundownTelemetry(id: ''));
    await tester.pump();
    expect(tally, findsNothing);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Next in Edit advances only the live song, never the selected card', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0));
    await key(tester, LogicalKeyboardKey.f12);
    await tester.tap(find.text('Bacaan Alkitab').first);
    await tester.pumpAndSettle();
    await key(tester, LogicalKeyboardKey.space);
    expect(core.sent, isEmpty);
    final advance = find.descendant(of: find.byType(LiveNextCue), matching: find.text('Advance Live'));
    await tester.tap(advance);
    await tester.pump();
    expect(core.sent.single.goSlide.presentationId, 'a');
    expect(core.sent.single.goSlide.index, 1);
    expect(edits, isEmpty);
    show.onTelemetry(rundownTelemetry(slide: 1));
    await tester.pump();
    expect(find.text('Edit slides'), findsOneWidget);
    show.onTelemetry(rundownTelemetry(message: 'Two minutes'));
    await tester.pump();
    expect(advance, findsNothing);
    // The screen was cleared: Edit offers the same way back as Live, also while the slide returns.
    expect(find.descendant(of: find.byType(LiveNextCue), matching: find.text('Show again')), findsOneWidget);
    await key(tester, LogicalKeyboardKey.f8);
    expect(core.sent, hasLength(2));
    expect(core.sent.last.hasNext(), isTrue);
    expect(find.byType(LiveNextCue), findsOneWidget);
    await done(tester);
  });

  testWidgets('A title-only draft recovers as a separate song after a restart without touching Live', (tester) async {
    window(tester, const Size(1366, 768));
    String disk = '';
    final recovery = EditRecovery((s) => disk = s);
    final core = FakeCore()..protocolMinor = 56;
    final show = ShowController(core, recovery: recovery)
      ..onSnapshot(sundayRundownSnapshot())
      ..onTelemetry(rundownTelemetry(slide: 0));
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit lyrics').first);
    await tester.pumpAndSettle();
    core.answer = (r) {
      if (r.hasEditPresentation()) throw CoreError(pb.ErrorCode.ERROR_CODE_SAVE_FAILED, 'disk');
      return null;
    };
    final edit = tester.widget<EditScreen>(find.byType(EditScreen)).edit;
    final words = edit.field.text;
    await edit.rename('Evening song');
    await tester.pump();
    recovery.flush();
    expect(recovery.read('words')?['title'], 'Evening song');
    final saved = disk;
    await done(tester);

    final fresh = EditRecovery((_) {}, initial: saved);
    final next = FakeCore()..protocolMinor = 56;
    var writes = 0;
    next.answer = (r) {
      if (r.hasEditPresentation()) writes++;
      return null;
    };
    final reopened = ShowController(next, recovery: fresh)
      ..onSnapshot(sundayRundownSnapshot())
      ..onTelemetry(rundownTelemetry(slide: 0));
    await tester.pumpWidget(app(reopened));
    await tester.pumpAndSettle();
    expect(find.text('Open draft'), findsNothing);
    next.sent.clear();
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    expect(find.textContaining('Evening song'), findsOneWidget);
    await tester.tap(find.text('Open draft'));
    await tester.pumpAndSettle();
    expect(find.text('Evening song'), findsOneWidget);
    expect(tester.widget<LyricsEditor>(find.byType(LyricsEditor)).controller.text, words);
    expect(writes, 0);
    expect(next.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Refresh restores an unsaved song and cursor only in Edit and preserves them across Live', (
    tester,
  ) async {
    window(tester, const Size(1366, 768));
    String disk = '';
    final seed = EditRecovery((s) => disk = s)
      ..set('place', {
        'plan': 'r1',
        'item': 'i4',
        'kind': 'rundown',
        'compose': 'song',
        'segment': 'g3',
        'destination': 'r1',
      })
      ..set('compose', {
        'text': {'text': 'A new song', 'start': 2, 'end': 2},
        'name': {'text': 'Morning'},
      });
    seed.dispose();
    for (var pass = 0; pass < 2; pass++) {
      final recovery = EditRecovery((s) => disk = s, initial: disk);
      final core = FakeCore()..protocolMinor = 33;
      final show = ShowController(core, recovery: recovery)
        ..onSnapshot(sundayRundownSnapshot())
        ..onTelemetry(rundownTelemetry(slide: 0));
      await tester.pumpWidget(app(show));
      await tester.pumpAndSettle();
      expect(find.byType(LyricsEditor), findsNothing);
      core.sent.clear();
      await key(tester, LogicalKeyboardKey.f12);
      await tester.pumpAndSettle();
      final field = tester.widget<LyricsEditor>(find.byType(LyricsEditor)).controller;
      expect(field.text, pass == 0 ? 'A new song' : 'My edited line');
      expect(field.selection.baseOffset, pass == 0 ? 2 : 5);
      field.value = const TextEditingValue(text: 'My edited line', selection: TextSelection.collapsed(offset: 5));
      await tester.pump();
      await key(tester, LogicalKeyboardKey.f12);
      await key(tester, LogicalKeyboardKey.f12);
      await tester.pumpAndSettle();
      expect(tester.widget<LyricsEditor>(find.byType(LyricsEditor)).controller.text, 'My edited line');
      expect(core.sent, isEmpty);
      await done(tester);
    }
  });

  test('Preset recovery retains the draft, rejects a changed base and never applies it', () {
    final setup = SetupController(ShowController(FakeCore()));
    final look = pb.LookInfo(id: 'lead', name: 'Lead');
    String saved = '';
    final cache = EditRecovery((s) => saved = s);
    final first = Drafts(setup, cardLook: look)..editLook(look, (v) => v.name = 'Edited');
    cache.set('draft', first.recoveryData(look));
    cache.dispose();
    final recovery = EditRecovery((_) {}, initial: saved);
    final restored = Drafts(setup, cardLook: look);
    expect(restored.recover(look, recovery.read('draft')!), isTrue);
    expect(restored.look('lead')!.name, 'Edited');
    expect(look.name, 'Lead');
    expect(restored.recover(pb.LookInfo(id: 'lead', name: 'Another'), recovery.read('draft')!), isFalse);
    recovery.dispose();
    first.dispose();
    restored.dispose();
    setup.dispose();
  });

  test('A restart opens the last opened rundown, else the nearest date, and follows the booth first', () async {
    String day(int days) => DateTime.now().add(Duration(days: days)).toIso8601String().substring(0, 10);
    String disk = '';
    ShowController open({bool deleted = false, bool archived = false}) {
      final s = sundayRundownSnapshot();
      final past = s.rundowns.first..date = day(-7);
      s.rundowns.add(past.deepCopy()..id = 'next'..date = day(2));
      if (!deleted) s.rundowns.add(past.deepCopy()..id = 'later'..date = day(9)..archived = archived);
      return ShowController(FakeCore(), recovery: EditRecovery((v) => disk = v, initial: disk))..onSnapshot(s);
    }

    final first = open();
    expect(first.playlistId.value, 'next');
    first.onTelemetry(pb.Telemetry());
    first.recovery!.flush();
    expect(disk, isEmpty); // the app's own choice does not come back next week
    await first.selectPlaylist('later');
    first.recovery!.flush();

    // A church opens the app once a week, after the drafts expired.
    disk = disk.replaceFirst(RegExp(r'"expires":\d+'), '"expires":1');
    expect(open().playlistId.value, 'later');
    expect(open(deleted: true).playlistId.value, 'next');
    expect(open(archived: true).playlistId.value, 'next');

    final joined = open()..onTelemetry(rundownTelemetry(slide: 0));
    expect(joined.playlistId.value, 'r1');
    joined.recovery!.flush();
    expect(open().playlistId.value, 'r1');
  });

  test('A malformed, expired or oversized draft cannot block Live or resurrect an old draft', () {
    for (final input in ['{', '{"v":1,"expires":1,"editor":{"place":{}}}']) {
      final recovery = EditRecovery((_) {}, initial: input);
      expect(recovery.read('place'), isNull);
      recovery.dispose();
    }
    var value = 'old';
    final recovery = EditRecovery((s) => value = s)
      ..set('place', {'text': 'x' * EditRecovery.limit})
      ..flush();
    expect(value, isEmpty);
    expect(recovery.available.value, isFalse);
    recovery.dispose();
  });

  test('Browsing documents bounds the recent cache and keeps the active rundown', () async {
    final core = FakeCore();
    final show = ShowController(core)
      ..onSnapshot(sundayRundownSnapshot())
      ..onTelemetry(rundownTelemetry(slide: 0));
    await show.loadDoc('a');
    core.answer = (request) => !request.hasGetPresentation()
        ? null
        : pb.Response(
            presentation: pb.PresentationDoc(presentation: pb.Presentation(id: request.getPresentation.id)),
          );
    for (var i = 0; i < 100; i++) {
      await show.loadDoc('other-$i');
    }
    expect(show.cachedDoc('other-0'), isNull);
    expect(show.cachedDoc('other-99'), isNotNull);
    expect(show.cachedDoc('a'), isNotNull);
    expect(core.sent, isEmpty);
  });
}
