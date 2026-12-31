// Key behaviours of the Show workspace against a fake core: what each key sends, the tally the operator
// sees, and the "sent" state while the core has not confirmed.
import 'dart:async';
import 'dart:io';

import 'package:fixnum/fixnum.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide Action, Element, Image;
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/client.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart';
import 'package:mypresenter_ui/design/widgets.dart';
import 'package:mypresenter_ui/show/playlist_pane.dart' show MpActionMenu, RailEntry;
import 'package:mypresenter_ui/health/panel.dart' show HealthPanel;
import 'package:mypresenter_ui/show/air_pane.dart';
import 'package:mypresenter_ui/show/chrome.dart' show ModeTabs;
import 'package:mypresenter_ui/app.dart';
import 'package:mypresenter_ui/show/slide_tile.dart';
import 'package:mypresenter_ui/show/slides_pane.dart';
import 'package:mypresenter_ui/show/strip.dart';
import 'package:mypresenter_ui/platform/scene.dart' show WebFeed;
import 'package:mypresenter_ui/state/show.dart';

import 'editors_fixture.dart' show editorLooks;
import 'support.dart';

class _LoadingReading extends FakeCore {
  final ready = Completer<void>();

  @override
  Future<Response> request(Request r, {Duration timeout = const Duration(seconds: 5)}) async {
    if (r.hasGetPresentation() && r.getPresentation.id == 'r') await ready.future;
    return super.request(r, timeout: timeout);
  }
}

class _StampedCore extends FakeCore {
  _StampedCore() { protocolMinor = 55; }
  int frame = 100;

  @override
  Future<Response> live(LiveCommand c) async {
    final at = ++frame;
    final reply = await super.live(c);
    reply.done.liveFrame = Int64(at);
    return reply;
  }
}

Tally tallyOf(WidgetTester tester, int index) =>
    tester.widget<SlideTile>(gridSlides(index)).tally;

Future<(ShowController, FakeCore)> showing(WidgetTester tester, {int? slide = 2, int item = 1, String id = 'a', Size size = const Size(1920, 1032)}) async {
  window(tester, size);
  final (show, core) = await loaded(tester);
  show.onTelemetry(telemetry(id: id, slide: slide, item: item));
  await tester.pumpWidget(app(show));
  await tester.pump();
  return (show, core);
}

/// Unmounts and lets the status line and sent timers run out, so no timer outlives the test.
Future<void> done(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 10));
}

Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pump();
}

void main() {
  testWidgets('End Live follows the confirmed run and refuses a changed position', (t) async {
    window(t, const Size(1366, 768));
    final (show, core) = await loadedRundown(t, fake: FakeCore()..protocolMinor = 69);
    final at = rundownTelemetry(slide: 1)
      ..time = 100
      ..boothSecond = 36000
      ..segment = SegmentState(segmentId: 'g3', rundownId: 'r1', itemId: 'i3',
          runStarted: 100, started: 100, itemStarted: 100)
      ..cuePreview = CuePreview(position: Int64(12), revision: show.lib.value.rundown('r1')!.revision);
    show.onTelemetry(at);
    await t.pumpWidget(app(show));
    await t.pump();
    final tabs = find.byType(ModeTabs);
    expect(find.descendant(of: tabs, matching: find.text('00:00')), findsOneWidget);
    expect(find.text('Start again'), findsNothing);
    expect(find.text('End Live'), findsOneWidget);
    final end = t.widget<MpButton>(find.ancestor(of: find.text('End Live'), matching: find.byType(MpButton)));
    expect(end.destructive, isTrue, reason: 'it interrupts control (design-system.md)');
    expect(end.icon!.fill, isTrue, reason: 'an outline looks like an empty checkbox');
    await t.tap(find.text('End Live'));
    await t.pump(const Duration(milliseconds: 300));
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pump(const Duration(milliseconds: 300));
    expect(core.sent, isEmpty);
    await t.tap(find.text('End Live'));
    await t.pump(const Duration(milliseconds: 300));
    show.onTelemetry(at..time = 3761..cuePreview.position = Int64(13));
    await t.pump();
    expect(find.descendant(of: tabs, matching: find.text('1:01:01')), findsOneWidget);
    await t.tap(find.text('End Live').last);
    await t.pump(const Duration(milliseconds: 300));
    expect(core.sent, isEmpty);
    await t.tap(find.text('End Live'));
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(find.text('End Live').last);
    await t.pump();
    expect(core.sent.single.segmentControl.action, SegmentControl_Action.END_LIVE);
    expect(core.sent.single.segmentControl.runChange.fromPosition, Int64(13));
    await press(t, LogicalKeyboardKey.digit2);
    expect(find.text('Go to slide 2'), findsOneWidget);
    show.onTelemetry(rundownTelemetry()..cuePreview = CuePreview(position: Int64(14), restore: false));
    await t.pump();
    expect(find.text('End Live'), findsNothing);
    expect(show.liveSeconds.value, isNull);
    expect(show.previous, isNull, reason: 'Previous cannot bring back the retired slide');
    expect(find.text('Go to slide 2'), findsNothing);
    await press(t, LogicalKeyboardKey.enter);
    await press(t, LogicalKeyboardKey.arrowLeft);
    await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await press(t, LogicalKeyboardKey.space);
    await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    expect(core.sent, hasLength(1));
    await done(t);
  });

  test('A display rename preserves the loaded rundown and templates', () {
    final show = ShowController(FakeCore())..onSnapshot(sundayRundownSnapshot());
    final before = show.lib.value;
    show.onEvent(Event(lookRenamed: LookRenamed(from: 'Lirik', to: 'Lirik Kecil')));
    show.onEvent(Event(stageLayoutRenamed: StageLayoutRenamed(from: 'Slide', to: 'Slide stage')));
    final after = show.lib.value;
    expect(after.rundowns, same(before.rundowns));
    expect(after.templates, same(before.templates));
    expect(after.looks, contains('Lirik Kecil'));
    expect(after.stageLayouts, contains('Slide stage'));
  });

  testWidgets('Start selects an unassigned booth before the first cue, never while browsing', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await loaded(tester);
    show.onTelemetry(telemetry(id: ''));
    show.onTelemetry(Telemetry());
    await tester.pumpWidget(app(show));
    await tester.pump();
    expect(core.sent, isEmpty);
    core.hold = true;
    await press(tester, LogicalKeyboardKey.space);
    expect(core.sent, [LiveCommand(selectPlaylist: 'pl')]);
    core.hold = false;
    core.release();
    await tester.pump();
    expect(core.sent, [LiveCommand(selectPlaylist: 'pl'), goItem(1)]);
    final monitors = find.byType(MultiView);
    expect(find.descendant(of: monitors, matching: find.text('Nothing on air')), findsNothing);
    expect(find.descendant(of: monitors, matching: find.text('Sending…')), findsOneWidget);
    show.onTelemetry(telemetry(item: 1, slide: 0));
    await tester.pump();
    expect(find.descendant(of: monitors, matching: find.text('Sending…')), findsNothing);
    await press(tester, LogicalKeyboardKey.space);
    expect(core.sent.last, goSlide('a', 1));
    expect(core.sent.where((x) => x.hasSelectPlaylist()), hasLength(1));
    await done(tester);
  });

  testWidgets('A failed rundown selection cannot send an item or advance the service count', (tester) async {
    final core = FakeCore();
    final show = ShowController(core)..onSnapshot(sundayRundownSnapshot());
    show.onTelemetry(rundownTelemetry(item: '', id: ''));
    show.onTelemetry(Telemetry());
    final before = show.run.value;
    core.link.value = Link.lost;
    await show.startOver();
    expect(show.run.value, before);
    expect(core.sent, [LiveCommand(selectRundown: 'r1')]);
    core.sent.clear();
    await show.goNext();
    expect(core.sent, [LiveCommand(selectRundown: 'r1')]);
    expect(show.pending.value, isNull);
    core.sent.clear();
    core.link.value = Link.ok;
    await show.goNext();
    expect(core.sent, [LiveCommand(selectRundown: 'r1'), LiveCommand(goItemId: 'i1')]);
    await done(tester);
  });

  testWidgets('Space sends the slide marked NEXT, and only once while held', (tester) async {
    final (_, core) = await showing(tester);
    expect(tallyOf(tester, 2), Tally.live);
    expect(tallyOf(tester, 3), Tally.next);

    // A repeated Space must not reach the focused button through WidgetsApp.
    Focus.of(tester.element(find.text('Edit').first)).requestFocus();
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
    for (var i = 0; i < 5; i++) {
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.space);
    }
    await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
    await tester.pump();

    expect(core.sent, [goSlide('a', 3)]);
    expect(find.byType(SlideTile), findsWidgets);
    await done(tester);
  });

  testWidgets('The first cue keeps both its title and slide number in a small window', (tester) async {
    window(tester, const Size(800, 600));
    final (show, core) = await loaded(tester);
    const title = 'Nyanyian pembuka ibadah syukur bersama seluruh jemaat';
    show.onSnapshot(snapshot()..presentations.firstWhere((p) => p.id == 'a').name = title);
    await tester.pumpWidget(app(show, locale: const Locale('id')));
    await tester.pumpAndSettle();
    final cue = find.byType(LiveNextCue);
    expect(find.descendant(of: cue, matching: find.text(title)), findsOneWidget);
    // The test font can need the compact number instead of the word "slide".
    final caption = find.descendant(of: cue, matching: find.textContaining(RegExp(r' · (slide |#)1$')));
    expect(caption, findsOneWidget);
    final text = find.descendant(of: caption, matching: find.byType(RichText));
    expect(tester.renderObject<RenderParagraph>(text).didExceedMaxLines, isFalse);
    expect(tester.getRect(caption).right, lessThan(tester.getRect(find.text('Mulai')).left));
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('A cue cancels a pending hint and F12 returns to Live without rearming the old button', (tester) async {
    final (_, core) = await showing(tester);
    final hint = find.textContaining('Show cards on the screens');
    await press(tester, LogicalKeyboardKey.tab);
    await press(tester, LogicalKeyboardKey.space);
    await tester.pump(const Duration(milliseconds: 550));
    expect(hint, findsNothing);
    expect(core.sent, [goSlide('a', 3)]);
    final plate = find.descendant(of: find.byType(ModeTabs), matching: find.byKey(const ValueKey('selection-plate')));
    final before = tester.getRect(plate);
    await press(tester, LogicalKeyboardKey.f12);
    final after = tester.getRect(plate);
    expect(after.left, greaterThan(before.left));
    await tester.pumpAndSettle();
    expect(tester.getRect(plate), after);
    await tester.tap(find.text('Library').first);
    await tester.pumpAndSettle();
    await press(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 550));
    expect(hint, findsNothing);
    expect(FocusManager.instance.primaryFocus, isA<FocusScopeNode>());
    await press(tester, LogicalKeyboardKey.tab);
    final focused = FocusManager.instance.primaryFocus!.context!.findAncestorWidgetOfExactType<MpTooltip>()!;
    final explanation = find.text(focused.message);
    await tester.pump(const Duration(milliseconds: 550));
    expect(explanation, findsOneWidget, reason: 'deliberate keyboard focus still explains the command');
    await press(tester, LogicalKeyboardKey.escape);
    expect(explanation, findsNothing);
    expect(core.sent, hasLength(1));
    await done(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('Repeating the live slide sends a fresh take and waits for its confirmation', (tester) async {
    final (show, core) = await showing(tester);
    const hint = StatusNote(Note.editor, arg: 'Select this slide again');
    show.say(hint, untilTake: true);
    await tester.pump();
    final live = find.byWidgetPredicate((w) => w is SlideTile && w.tally == Tally.live);
    await tester.tap(live);
    await tester.pump();
    expect(core.sent, [goSlide('a', 2)]);
    show.onTelemetry(telemetry(slide: 2, item: 1));
    expect(show.note.value, hint, reason: 'the previous frame can arrive again before the take');
    final confirmed = Event(live: LiveEvent(slideChanged: GoSlide(presentationId: 'a', index: 2)));
    show.onEvent(confirmed);
    expect(show.note.value, isNull);
    show.clickCues = true;
    await tester.tap(live);
    await tester.pump();
    expect(core.sent, hasLength(1), reason: 'keep the explicit cue-first preference');
    await tester.tap(live);
    await tester.pump();
    expect(core.sent, [goSlide('a', 2), goSlide('a', 2)]);
    const warning = StatusNote(Note.refused, arg: 'The booth rejected a later change.');
    show.say(warning);
    show.onEvent(confirmed);
    expect(show.note.value, warning);
    await done(tester);
  });

  testWidgets('The same preset can win again while a saved layout awaits a take', (tester) async {
    final (show, core) = await showing(tester);
    core.protocolMinor = 51;
    core.answer = (r) => r.hasGetLooks() ? Response(looks: editorLooks()) : null;
    Telemetry picked() => telemetry(slide: 2, item: 1)..look = 'Ayat'..lookPicked = true;
    show.onTelemetry(picked()..revisedSlide = 2);
    show.say(const StatusNote(Note.editor, arg: 'Select this slide again.'), untilTake: true);
    await tester.pumpAndSettle();
    expect(tallyOf(tester, 2), Tally.revised);
    expect(find.textContaining('Select slide 3 to update'), findsOneWidget);
    expect(find.text('Display saved'), findsOneWidget);
    expect(find.text('Select this slide again.'), findsNothing);
    await tester.pump(const Duration(seconds: 9));
    expect(find.text('Display saved'), findsNothing);
    await tester.tap(find.text('Display'));
    await tester.pumpAndSettle();
    final scripture = find.byWidgetPredicate((w) => w is MpButton && w.label == 'Scripture');
    await tester.tap(scripture);
    await tester.pump();
    expect(core.sent.single.setDisplayPreset, 'Ayat');
    expect(tallyOf(tester, 2), Tally.revised, reason: 'wait for the booth');
    show.onTelemetry(picked());
    await tester.pumpAndSettle();
    expect(tallyOf(tester, 2), Tally.live);
    expect(find.textContaining('Select slide 3 to update'), findsNothing);
    await tester.tap(scripture);
    await tester.pump();
    expect(core.sent, hasLength(1), reason: 'a duplicate click must not create another Undo step');
    await done(tester);
  });

  testWidgets('The visible Next button sends the target shown while browsing a different song', (tester) async {
    final (_, core) = await showing(tester);
    await tester.tap(find.text('Lagu Kedua').first);
    await tester.pump();
    expect(find.text('Next cue'), findsOneWidget);
    await tester.tap(find.widgetWithText(MpButton, 'Next').last);
    await tester.pump();
    expect(core.sent, [goSlide('a', 3)]);
    await done(tester);
  });

  testWidgets('Browsing can prepare and cancel the next cue without changing the live slide', (tester) async {
    final (show, core) = await showing(tester);
    await tester.tap(find.text('Lagu Kedua').first);
    await tester.pump();
    await tester.tap(find.text('Cue from slide 1'));
    await tester.pump();
    expect(show.next?.item, 2);
    expect(tallyOf(tester, 0), Tally.next);
    await tester.tap(find.byWidgetPredicate((w) => w is MpButton && w.semanticLabel == 'Cancel cue'));
    await tester.pump();
    expect(show.next?.item, 1);
    expect(core.sent, isEmpty);
    await press(tester, LogicalKeyboardKey.space);
    expect(core.sent, [goSlide('a', 3)]);
    await done(tester);
  });

  testWidgets('The centre goes on into the next card: its slides are in view, one press takes one, and it rises in place', (tester) async {
    final (show, core) = await showing(tester, slide: 8);
    await tester.pumpAndSettle();
    expect(belowSlides(0), findsWidgets);
    expect(tester.widget<SlideTile>(belowSlides(0).first).tally, Tally.next, reason: 'Space crosses into the next card');
    expect(belowSlides(0).first.hitTestable(), findsOneWidget);
    final second = belowSlides(1).first, place = tester.getRect(second);
    await tester.tap(second);
    await tester.pumpAndSettle();
    expect(core.sent.last.goSlide, GoSlide(item: 2, presentationId: 'b', index: 1));
    expect(tester.getRect(second), place, reason: 'nothing moves under the pointer before the booth answers');

    show.onTelemetry(telemetry(id: 'b', slide: 1, item: 2));
    await tester.pump();
    expect(tester.getRect(gridSlides(1)), place, reason: 'it stays under the pointer, at the same size');
    await tester.pumpAndSettle();
    expect(tallyOf(tester, 1), Tally.live);
    expect(tester.getRect(gridSlides(1)), place, reason: 'a second press on the same place takes the same slide');
    // The card before it is still there, above.
    final last = aboveSlides(8), above = tester.getRect(last);
    expect(above.bottom, lessThan(place.top));
    expect(above.size, place.size);
    await tester.tap(last);
    expect(core.sent.last.goSlide, GoSlide(item: 1, presentationId: 'a', index: 8));
    show.onTelemetry(telemetry(slide: 8, item: 1));
    await tester.pumpAndSettle();
    expect(tester.getRect(gridSlides(8)), above, reason: 'the way back does not move the slides either');
    await done(tester);
  });

  testWidgets('A slide pressed far down the list goes to its place in one movement', (tester) async {
    window(tester, const Size(1280, 560));
    final rundown = snapshot();
    final items = rundown.playlists.first.items;
    items.insert(2, items.removeAt(1)); // the long song stands below the short one
    final show = ShowController(FakeCore())..onSnapshot(rundown);
    show.onTelemetry(telemetry(id: 'b', slide: 0, item: 1));
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    final list = find.descendant(of: find.byType(SlidesPane), matching: find.byType(CustomScrollView));
    // Scroll until the short song and the first slides of the long one have gone up out of view.
    Finder long(int i) => find.descendant(of: find.byType(SliverMainAxisGroup).first,
        matching: find.byWidgetPredicate((w) => w is SlideTile && w.slide.index == i));
    for (var i = 0; i < 25 && !(gridSlides().hitTestable().evaluate().isEmpty && long(1).hitTestable().evaluate().isEmpty); i++) {
      await tester.drag(list, const Offset(0, -60));
      await tester.pumpAndSettle();
    }
    final index = [for (var i = 0; i < 9; i++) i].firstWhere((i) => long(i).hitTestable().evaluate().isNotEmpty);
    expect(index, greaterThan(1));
    final place = tester.getRect(long(index)).top;
    await tester.tap(long(index));
    await tester.pumpAndSettle();
    expect(tester.getRect(long(index)).top, place, reason: 'nothing moves before the booth answers');
    show.onTelemetry(telemetry(slide: index, item: 2));
    final tops = <double>[];
    for (var i = 0; i < 40; i++) {
      await tester.pump(i == 0 ? Duration.zero : const Duration(milliseconds: 16));
      tops.add(tester.getRect(gridSlides(index)).top);
    }
    expect(tops.first, moreOrLessEquals(place, epsilon: 24), reason: 'it starts where the operator pressed it');
    final way = (tops.last - tops.first).sign;
    for (var i = 1; i < tops.length; i++) {
      expect((tops[i] - tops[i - 1]) * way, greaterThanOrEqualTo(-1), reason: 'frame $i goes back: $tops');
    }
    await done(tester);
  });

  testWidgets('Cards further down come while the operator scrolls, without the skipped ones', (tester) async {
    final (show, _) = await showing(tester, slide: 0);
    final names = <String>{};
    for (var i = 0; i < 12; i++) {
      names.addAll([for (final e in find.descendant(of: find.byType(SliverMainAxisGroup), matching: find.byType(RegionHeader)).evaluate())
        (e.widget as RegionHeader).title]);
      await tester.drag(find.descendant(of: find.byType(SlidesPane), matching: find.byType(CustomScrollView)), const Offset(0, -500));
      await tester.pumpAndSettle();
    }
    final all = show.playlist!.items;
    expect(names, {for (var i = 2; i < all.length; i++) if (show.playable(i) && !show.isSkipped(i)) itemLabel(all[i], show.lib.value.presentations)});
    expect(show.air.value.slide, 0, reason: 'scrolling sends nothing');
    await done(tester);
  });

  testWidgets('Click to prepare also protects the first card across the song boundary', (tester) async {
    window(tester, const Size(1500, 800)); // no room at the side, and the grid has a place after the ninth slide
    final (show, core) = await loaded(tester);
    show.clickCues = true;
    show.onTelemetry(telemetry(id: 'b', slide: 0, item: 2));
    show.onTelemetry(telemetry(slide: 8, item: 1));
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    final next = find.byWidgetPredicate((w) => w is SlideTile && w.tally == Tally.next);
    expect(next.hitTestable(), findsOneWidget);
    expect(show.done.value, contains(2), reason: 'history is kept when a song is used again');
    expect(find.bySemanticsLabel(RegExp('Lagu Kedua.*Next, done')), findsNothing);
    expect(tester.widget<SlideTile>(belowSlides(0).first).tally, Tally.next);
    expect(find.descendant(of: find.byType(SliverMainAxisGroup), matching: find.text('Lagu Kedua')), findsWidgets,
        reason: 'the name of the next card stands above its slides');
    await tester.tap(next);
    await tester.pump();
    expect(core.sent, isEmpty);
    expect(show.cue.value?.item, 2);
    await tester.tap(next);
    await tester.pump();
    expect(core.sent, [goItem(2)]);
    await done(tester);
  });

  testWidgets('Live reveals the last slide after a delayed document and respects later manual scrolling', (tester) async {
    window(tester, const Size(800, 600));
    final core = _LoadingReading();
    final show = ShowController(core)..onSnapshot(snapshot()..playlists.first.items.removeLast());
    Telemetry last() => telemetry(id: 'r', item: 4, slide: 2);
    show.onTelemetry(last());
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    expect(show.cachedDoc('r'), isNull);
    core.sent.clear();
    // Large cards: only then the grid scrolls.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    for (var i = 0; i < 3; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.equal);
    }
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    core.ready.complete();
    await tester.pumpAndSettle();
    final grid = find.descendant(of: find.byType(SlidesPane), matching: find.byType(CustomScrollView));
    final current = find.byWidgetPredicate((w) => w is SlideTile && w.tally == Tally.live);
    expect(tester.getRect(current).bottom, lessThanOrEqualTo(tester.getRect(grid).bottom));
    await tester.drag(grid, const Offset(0, 440));
    await tester.pumpAndSettle();
    final scroll = tester.widget<CustomScrollView>(grid).controller!;
    expect(scroll.offset, 0);
    show.onTelemetry(last());
    await tester.pumpAndSettle();
    expect(scroll.offset, 0);
    final back = find.byWidgetPredicate((w) => w is MpButton && w.semanticLabel == 'Back to Live');
    expect(back.hitTestable(), findsOneWidget);
    await tester.tap(back);
    await tester.pumpAndSettle();
    expect(tester.getRect(current).bottom, lessThanOrEqualTo(tester.getRect(grid).bottom));
    expect(back, findsNothing);
    await tester.drag(grid, const Offset(0, 440));
    await tester.pumpAndSettle();
    expect(scroll.offset, 0);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(tester.getRect(current).bottom, lessThanOrEqualTo(tester.getRect(grid).bottom));
    expect(show.cue.value, isNull);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Each Live monitor has a direct eye. Only confirmed visibility follows a slide change', (tester) async {
    window(tester, const Size(1024, 560));
    final (show, core) = await loaded(tester);
    core.protocolMinor = 31;
    show.onSnapshot(snapshot()..screens.add(ScreenInfo(id: 'side', name: 'Side screen')));
    Telemetry state(int slide, {bool hidden = false}) => telemetry(slide: slide, item: 1,
      outputs: [OutputState(screenId: 'bc', receivers: 1)])..hiddenOutputs.addAll([if (hidden) 'bc']);
    show.onTelemetry(state(2));
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    core.sent.clear();
    Finder eye(String id) => find.byKey(ValueKey('visibility-$id'));
    final bc = eye('bc');
    final picture = find.byType(Monitor).at(1);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    expect(bc.hitTestable(), findsNothing);
    expect(eye('bg'), findsNothing, reason: 'BG Only is not a Live destination.');
    expect(eye('side').hitTestable(), findsOneWidget, reason: 'An extra output needs no preview stream.');
    expect(tester.getRect(eye('side')).bottom, lessThanOrEqualTo(tester.getRect(find.byType(MultiView)).bottom));
    final mainSize = tester.getSize(find.byType(Monitor).first);
    expect(mainSize.aspectRatio, closeTo(16 / 9, .001));
    await mouse.moveTo(tester.getCenter(picture));
    await tester.pumpAndSettle();
    expect(bc.hitTestable(), findsOneWidget);
    expect(tester.getSize(bc), const Size.square(40));
    expect(tester.getRect(bc).bottom, lessThanOrEqualTo(tester.getRect(picture).top),
        reason: 'The eye must not cover the picture, even on a small clock or confidence monitor.');
    expect(eye('scr').hitTestable(), findsNothing);
    expect(core.sent, isEmpty);
    core.hold = true;
    await mouse.moveTo(tester.getCenter(bc));
    await tester.pump(const Duration(milliseconds: 560));
    final bubble = find.textContaining('Hide picture on Broadcast');
    expect(tester.getRect(bubble).right, lessThan(tester.getRect(find.byType(MultiView)).left));
    await mouse.down(tester.getCenter(bc));
    await mouse.up();
    await tester.pump();
    expect(core.sent.single.setOutputVisible, SetOutputVisible(screenId: 'bc', visible: false));
    expect(show.hiddenOutputs.value, isEmpty);
    expect(show.changingOutputs.value, {'bc'});
    expect(find.byType(HealthPanel), findsNothing);
    await mouse.down(tester.getCenter(bc));
    await mouse.up();
    expect(core.sent, hasLength(1));
    core.release();
    core.hold = false;
    await tester.pump();
    show.onTelemetry(state(2, hidden: true));
    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(bc.hitTestable(), findsOneWidget);
    expect(tester.widget<Monitor>(picture).hint, 'Content hidden');
    expect(find.descendant(of: find.byType(ServiceStrip), matching: find.text('Broadcast')), findsOneWidget);
    expect(tester.widget<Monitor>(find.byType(Monitor).first).text, isNotEmpty);
    await press(tester, LogicalKeyboardKey.space);
    expect(core.sent.last, goSlide('a', 3));
    show.onTelemetry(state(3, hidden: true));
    await tester.pump();
    expect(tester.widget<Monitor>(picture).text, isEmpty);
    await tester.tap(bc);
    await tester.pump();
    expect(core.sent.last.setOutputVisible, SetOutputVisible(screenId: 'bc', visible: true));
    expect(show.hiddenOutputs.value, {'bc'});
    show.onTelemetry(state(3));
    await tester.pumpAndSettle();
    expect(tester.widget<Monitor>(picture).text, contains('Baris tiga chorus'));
    expect(bc.hitTestable(), findsOneWidget, reason: 'Touch on a Windows tablet keeps the eye in reach.');
    await mouse.moveTo(const Offset(8, 8));
    await tester.pumpAndSettle();
    expect(bc.hitTestable(), findsNothing);
    expect(core.sent, hasLength(3));
    show.onTelemetry(state(3, hidden: true)..hiddenOutputs.add('st'));
    await tester.pump();
    expect(find.descendant(of: find.byType(ServiceStrip), matching: find.text('2 hidden')), findsOneWidget);
    expect(eye('st').hitTestable(), findsOneWidget);
    expect(bc.hitTestable(), findsOneWidget);
    await done(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('The first touch on a hybrid monitor reveals the eyes without hiding content or inspecting the receiver', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await loaded(tester);
    core.protocolMinor = 33;
    show.onTelemetry(telemetry(slide: 1, item: 1, outputs: [OutputState(screenId: 'bc', receivers: 1)]));
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    core.sent.clear();
    final bc = find.byKey(const ValueKey('visibility-bc'));
    final stage = find.byKey(const ValueKey('visibility-st'));
    expect(bc.hitTestable(), findsNothing);
    await tester.tapAt(tester.getCenter(bc));
    await tester.pumpAndSettle();
    expect(core.sent, isEmpty);
    expect(find.byType(HealthPanel), findsNothing);
    expect(bc.hitTestable(), findsOneWidget);
    expect(stage.hitTestable(), findsOneWidget);
    await tester.tap(bc);
    await tester.pump();
    expect(core.sent.single.setOutputVisible, SetOutputVisible(screenId: 'bc', visible: false));
    await done(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('Panggung fits beside its clock and eye, and reduced motion keeps the mode change immediate', (tester) async {
    window(tester, const Size(1366, 768));
    await tester.runAsync(loadFonts);
    final snapshot = sundayRundownSnapshot();
    snapshot.screens.firstWhere((s) => s.stage).name = 'Panggung';
    final core = FakeCore()..protocolMinor = 46;
    final show = ShowController(core)..onSnapshot(snapshot)..onTelemetry(rundownTelemetry(slide: 2));
    await tester.pumpWidget(MpApp(show: show, locale: const Locale('id'), animationsOff: () => true));
    await tester.pumpAndSettle();
    core.sent.clear();
    final monitor = find.byType(MultiView);
    final label = find.descendant(of: monitor, matching: find.text('Panggung'));
    final timer = find.byKey(const ValueKey('stage-timer'));
    final eye = find.byKey(const ValueKey('visibility-st'));
    final text = find.descendant(of: label, matching: find.byType(RichText));
    expect(tester.renderObject<RenderParagraph>(text).didExceedMaxLines, isFalse);
    expect(tester.getRect(label).right, lessThanOrEqualTo(tester.getRect(timer).left));
    expect(tester.getRect(timer).right, lessThanOrEqualTo(tester.getRect(eye).left));
    final before = tester.getRect(timer);
    show.onTelemetry(rundownTelemetry());
    await tester.pumpAndSettle();
    expect(tester.getRect(timer), before);
    final track = find.descendant(of: find.byType(ModeTabs), matching: find.byKey(const ValueKey('selection-plate')));
    await press(tester, LogicalKeyboardKey.f12);
    final destination = tester.getRect(track);
    await tester.pumpAndSettle();
    expect(tester.getRect(track), destination);
    await press(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    expect(tester.getRect(timer), before);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Stage preserves the timer, tally and eye when two NDI monitors share a narrow row', (tester) async {
    window(tester, const Size(1024, 560));
    final (show, core) = await loaded(tester);
    core.protocolMinor = 32;
    show.onTelemetry(telemetry(slide: 0, item: 1, outputs: [
      OutputState(screenId: 'bc', receivers: 1, program: true),
      OutputState(screenId: 'st', receivers: 1, preview: true),
    ])..stageTimer = StageTimerState(remaining: -75, running: true));
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    final pane = find.byType(MultiView);
    Finder within(String label) => find.descendant(of: pane, matching: find.text(label));
    final timer = find.byKey(const ValueKey('stage-timer'));
    final eye = find.byKey(const ValueKey('visibility-st'));
    final stage = find.byType(Monitor).at(2);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(stage));
    addTearDown(mouse.removePointer);
    await tester.pumpAndSettle();
    expect(eye.hitTestable(), findsOneWidget);
    expect(tester.getRect(eye).overlaps(tester.getRect(timer)), isFalse);
    expect(tester.getSize(timer).width, greaterThanOrEqualTo(40));
    expect(tester.getSize(within('Stage')).width, greaterThan(25));
    final time = within('−01:15');
    expect(tester.getTopRight(time).dx - tester.getTopLeft(time).dx, greaterThan(33));
    expect(tester.getRect(within('vMix PVW')).top, greaterThanOrEqualTo(tester.getRect(stage).bottom));
    expect(tester.getCenter(within('vMix PGM')).dy, closeTo(tester.getCenter(within('vMix PVW')).dy, 1));
    await tester.tap(timer);
    await tester.pumpAndSettle();
    expect(find.text('Pause'), findsOneWidget);
    expect(core.sent, isEmpty);
    await press(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await mouse.moveTo(tester.getCenter(eye));
    await tester.pump();
    await mouse.down(tester.getCenter(eye));
    await mouse.up();
    await tester.pump();
    expect(core.sent.single.setOutputVisible, SetOutputVisible(screenId: 'st', visible: false));
    expect(find.text('Pause'), findsNothing);
    await done(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('A focused eye works with Enter, preserves Space and is disabled after disconnect', (tester) async {
    window(tester, const Size(1120, 720), text: 1.35);
    final (show, core) = await loaded(tester);
    core.protocolMinor = 31;
    show.onTelemetry(telemetry(slide: 0, item: 1));
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    core.sent.clear();
    final eye = find.byKey(const ValueKey('visibility-st'));
    final ring = find.descendant(of: eye, matching: find.byType(FocusRing));
    Focus.of(tester.element(ring)).requestFocus();
    await tester.pumpAndSettle();
    expect(eye.hitTestable(), findsOneWidget);
    await press(tester, LogicalKeyboardKey.enter);
    expect(core.sent.single.setOutputVisible.screenId, 'st');
    expect(core.sent.single.setOutputVisible.visible, isFalse);
    show.onTelemetry(telemetry(slide: 0, item: 1)..hiddenOutputs.add('st'));
    await tester.pump();
    await press(tester, LogicalKeyboardKey.space);
    expect(core.sent.last, goSlide('a', 1));
    core.link.value = Link.lost;
    await tester.pump();
    await press(tester, LogicalKeyboardKey.enter);
    expect(core.sent, hasLength(2));
    expect(show.hiddenOutputs.value, {'st'});
    await done(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('An extra output explains a missing receiver and drops stale status on reconnect', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await loaded(tester);
    core.protocolMinor = 32;
    show.onSnapshot(snapshot()..screens.add(ScreenInfo(id: 'side', name: 'Side screen')));
    show.onTelemetry(telemetry(slide: 1, item: 1, outputs: [OutputState(screenId: 'side')]));
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    final extra = find.byKey(const ValueKey('inspect-side'));
    expect(find.descendant(of: extra, matching: find.text('Not connected to a screen')), findsOneWidget);
    core.link.value = Link.connecting;
    await tester.pump();
    expect(extra, findsNothing);
    expect(find.text('Not connected to a screen'), findsNothing);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Touch, monitor and Screens share confirmed visibility and exclude preview-only destinations', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await loaded(tester);
    core.protocolMinor = 31;
    core.answer = (r) => r.hasGetSetup() ? Response(setup: SetupInfo(screensInUse: [
      OutputScreen(id: 'scr', output: 'display:1'),
      OutputScreen(id: 'bc', output: 'ndi:Broadcast'),
      OutputScreen(id: 'st', output: 'display:2'),
      OutputScreen(id: 'bg', output: 'none'),
    ])) : null;
    show.onTelemetry(telemetry(slide: 1, item: 1));
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    core.sent.clear();
    final bc = find.byKey(const ValueKey('visibility-bc'));
    expect(bc.hitTestable(), findsOneWidget);
    expect(find.byKey(const ValueKey('visibility-bg')), findsNothing);
    await tester.tap(bc);
    await tester.pump();
    expect(core.sent.single.setOutputVisible, SetOutputVisible(screenId: 'bc', visible: false));
    show.onTelemetry(telemetry(slide: 1, item: 1)..hiddenOutputs.add('bc'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Display'));
    await tester.pumpAndSettle();
    // The warning in the strip opens the relevant switches directly.
    final toggle = find.byWidgetPredicate((w) => w is MpSwitch && w.label == 'Broadcast');
    expect(tester.widget<MpSwitch>(toggle).value, isFalse);
    expect(find.byWidgetPredicate((w) => w is MpSwitch && w.label == 'BG Only'), findsNothing);
    await tester.tap(toggle);
    await tester.pump();
    expect(core.sent.last.setOutputVisible, SetOutputVisible(screenId: 'bc', visible: true));
    show.onTelemetry(telemetry(slide: 1, item: 1));
    await tester.pumpAndSettle();
    expect(tester.widget<MpSwitch>(toggle).value, isTrue);
    await press(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(toggle, findsNothing);
    final screens = find.byWidgetPredicate((w) => w is MpButton && w.label == 'Screens');
    expect(tester.widget<MpButton>(screens).focusNode!.hasFocus, isTrue);
    await press(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(screens, findsNothing);
    expect(tester.widgetList<Monitor>(find.byType(Monitor)).elementAt(1).text, isNotEmpty);
    expect(core.sent, hasLength(2));
    await done(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('F1 can blank a standby clock before a service starts', (tester) async {
    final (show, core) = await showing(tester, id: '', slide: 0);
    expect(show.air.value.active, isFalse);
    core.sent.clear();
    await press(tester, LogicalKeyboardKey.f2);
    expect(core.sent, isEmpty);
    await press(tester, LogicalKeyboardKey.f1);
    expect(core.sent.single.clear_8, Layer.LAYER_ALL);
    await done(tester);
  });

  testWidgets('The monitor follows the confirmed words while the grid offers the saved lyric', (tester) async {
    final (show, core) = await showing(tester);
    Telemetry frame(int revision) => telemetry(slide: 2, item: 1)..onAirRevision = Int64(revision);
    show.onTelemetry(frame(1));
    final next = (await show.loadDoc('a'))!.presentation.deepCopy();
    next.groups[1].slides[0].elements.first.text.text = 'Approved correction';
    show.onEvent(Event(presentationChanged: PresentationChanged(id: 'a', revision: Int64(2),
      ops: [PresentationOp(replace: next)])));
    show.onTelemetry(frame(1)..revisedSlide = 2);
    await tester.pumpAndSettle();
    Finder monitor(String text) => find.descendant(of: find.byType(MultiView), matching: find.textContaining(text));
    expect(show.gridOrder(show.liveItem, 'a')[2].text, contains('Approved correction'));
    expect(monitor('Baris satu chorus'), findsWidgets);
    expect(monitor('Approved correction'), findsNothing);
    // A late client cannot infer the old words from the new library.
    show.onTelemetry(telemetry());
    show.onTelemetry(frame(1)..revisedSlide = 2);
    await tester.pumpAndSettle();
    expect(show.onAirSlide, isNull);
    expect(monitor('Approved correction'), findsNothing);
    show.onTelemetry(frame(2));
    await tester.pumpAndSettle();
    expect(monitor('Approved correction'), findsWidgets);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Live describes the actual monitor picture without announcing the missing-preview fallback', (tester) async {
    final (show, _) = await showing(tester);
    show.onTelemetry(telemetry());
    await tester.pump();
    final pane = tester.widget<MultiView>(find.byType(MultiView));
    final image = File('test/fixtures/media-poster.jpg').readAsBytesSync();
    final fallback = find.bySemanticsLabel(RegExp('No preview'));
    expect(fallback, findsWidgets);
    pane.previews.pictures.value = {
      for (final id in ['scr', 'bc', 'st']) id: WebFeed(image),
    };
    await tester.pump();
    expect(fallback, findsNothing);
    expect(find.bySemanticsLabel(RegExp('Broadcast as it is on air')), findsOneWidget);
    show.onTelemetry(telemetry(slide: 2, item: 1));
    await tester.pump();
    expect(find.bySemanticsLabel(RegExp('Broadcast as it is on air\nBaris satu chorus')), findsOneWidget);
    show.onTelemetry(telemetry(slide: 2, item: 1)..hiddenOutputs.add('bc'));
    await tester.pump();
    expect(find.bySemanticsLabel(RegExp('Broadcast as it is on air')), findsNothing);
    expect(find.bySemanticsLabel(RegExp('Broadcast · Content hidden')), findsOneWidget);
    await done(tester);
  });

  testWidgets('Output labels, aspect and visibility follow the booth, independent of the cue', (tester) async {
    final (show, core) = await showing(tester);
    final snap = snapshot();
    snap.screens.first
      ..name = 'Main LED'
      ..width = 2560
      ..height = 1080;
    show.onSnapshot(snap);
    show.onTelemetry(telemetry(slide: 2, item: 1)..hiddenOutputs.add('bc'));
    await tester.pump();
    final monitors = tester.widgetList<Monitor>(find.byType(Monitor)).toList();
    expect(find.text('Main LED'), findsOneWidget);
    expect(monitors.first.aspect, 2560 / 1080);
    expect(monitors.first.text, contains('Baris satu chorus'));
    expect(monitors[1].text, isEmpty);
    expect(monitors[1].hint, 'Content hidden');
    expect(find.descendant(of: find.byType(ServiceStrip), matching: find.text('Broadcast')), findsOneWidget);
    show.onTelemetry(telemetry(slide: 3, item: 1));
    await tester.pump();
    expect(tester.widgetList<Monitor>(find.byType(Monitor)).elementAt(1).text, contains('Baris tiga chorus'));
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Live tools keep the current and next slides bright and leave slide controls active', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await loaded(tester);
    show.onTelemetry(telemetry(slide: 2, item: 1));
    await tester.pumpWidget(MpApp(show: show, locale: const Locale('en'), animationsOff: () => true));
    await tester.pumpAndSettle();
    final shades = find.byType(LiveShade);
    bool shaded(Tally tally) => tester.widget<LiveShade>(find.ancestor(
      of: find.byWidgetPredicate((w) => w is SlideTile && w.tally == tally).first, matching: shades,
    )).active;
    expect(tester.widgetList<LiveShade>(shades).any((w) => w.active), isFalse);
    await tester.tap(find.text('Display'));
    await tester.pumpAndSettle();
    expect(shaded(Tally.live), isFalse);
    expect(shaded(Tally.next), isFalse);
    expect(shaded(Tally.none), isTrue);
    await tester.tap(find.byWidgetPredicate((w) => w is SlideTile && w.slide.index == 0).first);
    await tester.pump();
    expect(core.sent, [goSlide('a', 0)]);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(tester.widgetList<LiveShade>(shades).any((w) => w.active), isFalse);
    await done(tester);
  });

  testWidgets('The comparison button previews one preset with the on-air slide and next cue without sending it', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await loaded(tester);
    final renders = <RenderOutput>[];
    core.protocolMinor = 81;
    final looks = editorLooks();
    looks.looks.firstWhere((l) => l.name == 'Lirik').directions.add(SongDirection(scene: 'silk'));
    core.answer = (request) {
      if (request.hasGetLooks()) return Response(looks: looks);
      if (request.hasRenderOutput()) renders.add(request.renderOutput);
      return null;
    };
    show.onTelemetry(telemetry(slide: 6, item: 1));
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Display'));
    await tester.pumpAndSettle();
    expect(renders.map((r) => r.screenId), ['scr', 'bc', 'st']);
    expect(renders.map((r) => r.preset.name), everyElement('Lirik'));
    renders.clear();
    await tester.tap(find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Preview Scripture')));
    await tester.pumpAndSettle();
    expect(find.text('Preview · Scripture'), findsOneWidget);
    expect(renders, hasLength(3));
    final order = show.orderOf(1, 'a');
    for (final r in renders) {
      expect(r.preset.name, 'Ayat');
      expect(r.slide, order[6].slide);
      expect(r.next, order[7].slide);
      expect(r.plan.page, 6);
      expect(r.plan.occurrence, 2);
      expect(r.plan.pages, hasLength(order.length));
      expect(r.plan.pages[5].text, isEmpty);
      expect(r.plan.defaults.single.scene, 'silk');
    }
    expect(core.sent, isEmpty);
    renders.clear();
    await tester.tap(find.byWidgetPredicate((w) => w is Pressable && (w.semanticLabel?.startsWith('Enlarge preview · Broadcast') ?? false)));
    await tester.pumpAndSettle();
    expect(renders.single.screenId, 'bc');
    expect(renders.single.width, greaterThan(384));
    expect(renders.single.preset.name, 'Ayat');
    expect(renders.single.plan.occurrence, 2);
    await press(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    final previous = find.byWidgetPredicate((w) => w is Pressable && (w.semanticLabel?.startsWith('Enlarge preview · Broadcast') ?? false));
    expect(tester.widget<Pressable>(previous).focusNode!.hasFocus, isTrue);
    expect(find.text('Preview · Scripture'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tester.tap(find.text('All screens'));
    await tester.pumpAndSettle();
    expect(find.text('Preview · Scripture'), findsOneWidget);
    expect(core.sent, isEmpty);
    await tester.tap(find.byWidgetPredicate((w) => w is MpButton && w.label == 'Scripture'));
    await tester.pump();
    expect(core.sent.single.setDisplayPreset, 'Ayat');
    await tester.pump();
    expect(find.text('Active preset · Scripture'), findsOneWidget);
    show.onTelemetry(telemetry(slide: 2, item: 1)..look = ''..lookPicked = false);
    await tester.pumpAndSettle();
    expect(find.text('Using the card’s layout'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is MpTooltip && w.message.startsWith('Using the card’s layout (Alt+')), findsOneWidget);
    expect(find.textContaining('Active preset ·'), findsNothing);
    await done(tester);
  });

  testWidgets('A narrow Live window shows the selected preview without scrolling past the list', (tester) async {
    window(tester, const Size(1024, 600));
    final (show, core) = await loaded(tester);
    final renders = <RenderOutput>[];
    core.protocolMinor = 47;
    core.answer = (r) {
      if (r.hasGetLooks()) return Response(looks: editorLooks());
      if (r.hasRenderOutput()) renders.add(r.renderOutput);
      return null;
    };
    show.onTelemetry(telemetry(slide: 2, item: 1));
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    final next = tester.getRect(find.widgetWithText(MpButton, 'Next'));
    await tester.tap(find.text('Display'));
    await tester.pumpAndSettle();
    final preview = find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Preview Scripture'));
    expect(renders, isEmpty, reason: 'Do not render an invisible set of previews');
    await tester.tap(preview);
    await tester.pumpAndSettle();
    expect(renders.map((r) => r.screenId), ['scr', 'bc', 'st']);
    expect(renders.map((r) => r.preset.name), everyElement('Ayat'));
    expect(renders.every((r) => !r.hasPlan()), isTrue, reason: 'Older booths do not know song plans');
    expect(tester.getRect(find.widgetWithText(MpButton, 'Next')), next);
    final broadcast = find.byWidgetPredicate((w) => w is Pressable &&
        (w.semanticLabel?.startsWith('Enlarge preview · Broadcast') ?? false));
    expect(broadcast.hitTestable(), findsOneWidget);
    await tester.tap(broadcast);
    await tester.pumpAndSettle();
    expect(renders.last.width, greaterThan(384));
    await press(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(tester.widget<Pressable>(broadcast).focusNode!.hasFocus, isTrue);
    await press(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(tester.widget<MpButton>(preview).focusNode!.hasFocus, isTrue);
    expect(core.sent, isEmpty);
    await press(tester, LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply Scripture until the next card'));
    await tester.pumpAndSettle();
    expect(core.sent.single.setDisplayPreset, 'Ayat');
    await done(tester);
  });

  testWidgets('Live preset comparison uses the remaining time and follows hidden segment layers', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await loaded(tester);
    core.protocolMinor = 31;
    final renders = <RenderOutput>[];
    core.answer = (r) {
      if (r.hasGetLooks()) return Response(looks: editorLooks());
      if (r.hasRenderOutput()) renders.add(r.renderOutput);
      return null;
    };
    final source = SegmentMedia(
      countdown: SegmentCountdown(seconds: 900, targetMinute: 540, followServiceStart: true,
        positions: [OverlayPlacement(screenId: 'bc')], finishText: 'Welcome'),
      logo: SegmentLogo(path: 'mark.png'), backgroundPath: 'hall.jpg', musicTracks: ['intro.mp3'],
    );
    Future<void> update(int seconds, {bool visible = true, bool paused = false, bool layers = false}) async {
      show.onTelemetry(telemetry(slide: 2, item: 1)..segment = SegmentState(
        media: source, countdown: TimerState(remaining: seconds.toDouble(), running: !paused && seconds > 0),
        countdownVisible: visible, logoVisible: layers, backgroundVisible: layers,
      ));
      await tester.pump(); // schedule the 60 ms coalesced render
      await tester.pumpAndSettle();
    }
    await update(125);
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    core.sent.clear();
    await tester.tap(find.text('Display'));
    await tester.pumpAndSettle();
    final first = renders.singleWhere((p) => p.screenId == 'bc');
    expect(first.segment.countdown.seconds, 125);
    expect(first.segment.countdown.hasTargetMinute(), isFalse);
    expect(first.segment.countdown.followServiceStart, isFalse);
    expect(first.segment.musicTracks, isEmpty);
    expect(first.segment.hasLogo(), isFalse);
    expect(first.segment.backgroundPath, isEmpty);
    expect(first.countdownFinished, isFalse);
    expect(renders.singleWhere((p) => p.screenId == 'scr').hasSegment(), isFalse);
    renders.clear();
    await update(124, paused: true);
    expect(renders.map((p) => p.screenId), unorderedEquals(['bc', 'st']));
    expect(renders.map((p) => p.segment.countdown.seconds), everyElement(124));
    renders.clear();
    await update(124);
    expect(renders, isEmpty, reason: 'An unchanged picture does not need another render.');
    await update(0, layers: true);
    final end = renders.singleWhere((p) => p.screenId == 'bc');
    expect(end.countdownFinished, isTrue);
    expect(end.segment.countdown.finishText, 'Welcome');
    expect(end.segment.logo.path, 'mark.png');
    expect(end.segment.backgroundPath, 'hall.jpg');
    renders.clear();
    await update(0, visible: false);
    expect(renders, hasLength(3));
    expect(renders.any((p) => p.hasSegment()), isFalse);
    expect(source.countdown.seconds, 900);
    expect(source.countdown.targetMinute, 540);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Deck pages use cached stills, retain text on failure and advance from the chosen page', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await loaded(tester);
    final jpeg = File('test/fixtures/media-poster.jpg').readAsBytesSync();
    final requests = <String>[];
    final doc = Presentation(id: 'deck', name: 'Message', library: 'PPT', groups: [
      Group(id: 'pages', name: 'Slides', slides: [
        for (final (i, file) in ['first.png', 'missing.png', 'first.png'].indexed)
          Slide(id: 'page$i', label: 'Page ${i + 1}', enabled: true, size: [1920, 1080],
            sourceText: SourceText(paragraphs: ['Paragraph $i']),
            elements: [Element(image: Image(path: file, rect: [0, 0, 1920, 1080], opacity: 1))],
            actions: i != 0 ? [] : [
              Action(audienceLook: 'Liturgi'), Action(stageLayout: StageLayoutAction(name: 'Liturgi', screenId: 'st')),
            ],
          ),
      ]),
    ]);
    core.protocolMinor = 25;
    core.answer = (r) {
      if (r.hasGetPresentation() && r.getPresentation.id == doc.id) return Response(presentation: PresentationDoc(presentation: doc));
      if (!r.hasMediaPoster()) return null;
      final poster = r.mediaPoster;
      expect(poster.motion, isFalse);
      requests.add(poster.path);
      return poster.path == 'missing.png' ? Response(done: Done()) : Response(mediaPoster: MediaPoster(jpeg: jpeg));
    };
    show.onTelemetry(telemetry(slide: 2, item: 1));
    await tester.pumpWidget(app(show));
    await tester.runAsync(() => precacheImage(MemoryImage(jpeg), tester.element(find.byType(Overlay).first)));
    await show.openPresentation('deck');
    await tester.pumpAndSettle();
    expect(requests, ['first.png', 'missing.png']);
    expect(find.text('Preview unavailable'), findsOneWidget);
    expect(find.text('Paragraph 1'), findsOneWidget);
    expect(find.text('Paragraph 0'), findsNothing);
    expect(find.text('Liturgi'), findsOneWidget);
    expect(find.descendant(of: find.byType(SlideTile), matching: find.byType(RawImage)), findsNWidgets(2));
    expect(core.sent, isEmpty);
    expect(show.next?.index, 0);
    await tester.tap(find.text('Page 2'));
    show.onTelemetry(telemetry(id: 'deck', slide: 1, item: 1));
    await tester.pumpAndSettle();
    expect(core.sent.single, goSlide('deck', 1));
    expect(show.next?.index, 2);
    expect(tallyOf(tester, 2), Tally.next);
    show.cueItem(2);
    await tester.pumpAndSettle();
    await show.goToNumber(2);
    expect(show.cue.value, isNull);
    show.cueItem(1);
    await show.send(show.slideTarget(2, 'b', 2));
    expect(show.cue.value?.item, 1, reason: 'an independent prepared card survives');
    show.cueTemp();
    await tester.pumpAndSettle();
    expect(requests, ['first.png', 'missing.png'], reason: 'revisiting pages reuses successful and failed previews');
    await done(tester);
  });

  testWidgets('Follow card restores Stage even if the slide preset was already automatic', (tester) async {
    final (show, core) = await showing(tester);
    final data = telemetry(slide: 2, item: 1);
    data.stageLayouts.single..picked = true..layout = 'Multiview';
    show.onTelemetry(data);
    await tester.tap(find.text('Display'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Follow card'));
    await tester.pump();
    expect(core.sent.single.hasAutoDisplayPreset(), isTrue);
    expect(show.note.value?.note, Note.lookAuto);
    show.onTelemetry(telemetry(slide: 2, item: 1)..look = 'Ayat'..lookPicked = true);
    await tester.pump();
    expect(show.note.value, isNull, reason: 'A later choice supersedes the return to the card layout');
    await done(tester);
  });

  testWidgets('Timer accepts minutes and seconds, validates, cancels and offers Undo after confirmation', (tester) async {
    final (show, core) = await showing(tester);
    await tester.tap(find.byKey(const ValueKey('stage-timer')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('25:00'));
    await tester.pumpAndSettle();
    final input = find.byType(EditableText);
    await tester.enterText(input, '2:60');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.textContaining('Enter a duration'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.escape);
    expect(input, findsNothing);
    expect(core.sent, isEmpty);
    await tester.tap(find.text('25:00'));
    await tester.pumpAndSettle();
    await tester.enterText(input, '2:05');
    // A different operator can start the timer while this value is still a draft.
    show.onTelemetry(telemetry(slide: 2, item: 1, timers: [
      TimerState(name: 'Khotbah', remaining: 2100),
      TimerState(name: 'P&W', remaining: 1499, running: true),
    ]));
    await tester.pumpAndSettle();
    final editing = tester.widget<EditableText>(input);
    expect(editing.focusNode.hasFocus, isTrue);
    expect(editing.controller.text, '2:05');
    core.hold = true;
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(core.sent.single.timer, TimerCommand(name: 'P&W', op: TimerOp.TIMER_OP_SET, seconds: 125));
    expect(find.text('Undo'), findsNothing);
    core.release();
    show.onTelemetry(telemetry(slide: 2, item: 1, timers: [TimerState(name: 'P&W', remaining: 125)]));
    await tester.pumpAndSettle();
    expect(input, findsNothing);
    expect(find.text('02:05'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pump();
    expect(core.sent.last.hasUndo(), isTrue);
    await done(tester);
  });

  testWidgets('The music menu holds Space and dismisses, then play, next and stop use booth commands', (tester) async {
    window(tester, const Size(1093, 566));
    final (show, core) = await loaded(tester);
    show.onTelemetry(telemetry(slide: 2, item: 1));
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    final audio = find.descendant(of: find.byType(ServiceStrip), matching:
        find.byWidgetPredicate((w) => w is Pressable && (w.semanticLabel?.startsWith('Audio') ?? false)));
    expect(audio, findsNothing);
    show.onTelemetry(telemetry(slide: 2, item: 1, audio: r'D:\Audio\Piano 01.mp3'));
    await tester.pumpAndSettle();
    await tester.tap(audio);
    await tester.pumpAndSettle();
    show.onTelemetry(telemetry(slide: 2, item: 1));
    await tester.pumpAndSettle();
    final music = find.textContaining('Music: Walk-in');
    expect(music, findsOneWidget);
    expect(find.ancestor(of: music, matching: find.byType(MpActionMenu)), findsNothing);
    expect(find.text('Play').hitTestable(), findsOneWidget);
    final more = snapshot();
    more.audioPlaylists.add(more.audioPlaylists.single.deepCopy()..id = 'second'..name = 'Closing');
    show.onSnapshot(more);
    await tester.pumpAndSettle();
    await tester.tap(music);
    await tester.pumpAndSettle();
    expect(find.text('Closing'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.space);
    expect(core.sent, isEmpty);
    await press(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Play'));
    await tester.pump();
    expect(core.sent.single.playAudio, AudioItem(playlistId: 'au', index: 0));
    show.onTelemetry(telemetry(slide: 2, item: 1, audio: r'D:\Audio\Piano 01.mp3'));
    await tester.pump();
    await tester.tap(find.text('Next track'));
    await tester.pump();
    expect(core.sent.last.playAudio, AudioItem(playlistId: 'au', index: 1));
    await tester.tap(find.text('Stop'));
    await tester.pump();
    expect(core.sent.last.clear_8, Layer.LAYER_AUDIO);
    await press(tester, LogicalKeyboardKey.escape);
    await press(tester, LogicalKeyboardKey.space);
    expect(core.sent.last, goSlide('a', 3));
    await done(tester);
  });

  testWidgets('The bottom bar shows what sounds: moving bars and a name that runs when it is long', (tester) async {
    const title = 'Bapa Engkau Sungguh Baik, Kau Setia Selamanya (Instrumental Piano)';
    var reduced = false;
    Future<(ShowController, FakeCore)> open(Size size) async {
      window(tester, size);
      final (show, core) = await loadedRundown(tester);
      await tester.pumpWidget(MpApp(show: show, locale: const Locale('en'), animationsOff: () => reduced));
      return (show, core);
    }

    Telemetry air(double peak) => rundownTelemetry(slide: 1, audio: 'https://youtu.be/one')
      ..segment = SegmentState(rundownId: 'r1', segmentId: 'g3', itemId: 'i3', musicActive: true,
          media: SegmentMedia(musicTracks: ['https://youtu.be/one'], musicTitles: {'https://youtu.be/one': title}.entries))
      ..audioState = AudioState(peakLeft: peak, peakRight: peak, deviceOk: true);
    final strip = find.byType(ServiceStrip);
    final name = find.descendant(of: strip, matching: find.text(title));
    final bars = find.byWidgetPredicate((w) => '${w.runtimeType}' == '_SoundBars');
    final (show, _) = await open(const Size(1366, 768));
    show.onTelemetry(air(-12));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(bars, findsOneWidget);
    expect(name, findsNWidgets(2), reason: 'a second copy follows the end of the line');
    final start = tester.getTopLeft(name.first).dx;
    await tester.pump(const Duration(seconds: 4));
    expect(tester.getTopLeft(name.first).dx, lessThan(start - 30));

    // Reduced motion: the name ends in an ellipsis, and the bars follow the level without a clock.
    reduced = true;
    tester.binding.handleAccessibilityFeaturesChanged();
    await tester.pumpWidget(const SizedBox());
    final (calm, _) = await open(const Size(1366, 768));
    calm.onTelemetry(air(-12));
    await tester.pumpAndSettle();
    expect(bars, findsOneWidget);
    expect(name, findsOneWidget);

    // A small window keeps the bars. The name stays in the tooltip and for a screen reader.
    tester.view.physicalSize = const Size(800, 600);
    await tester.pumpAndSettle();
    expect(bars, findsOneWidget);
    expect(name, findsNothing);
    final part = find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == 'Audio: $title');
    expect(tester.widget<MpTooltip>(find.ancestor(of: part, matching: find.byType(MpTooltip)).first).message, contains(title));
    await done(tester);
  });

  testWidgets('Next skips disabled slides, then goes into the next item', (tester) async {
    final (show, core) = await showing(tester, slide: 4);
    expect(tallyOf(tester, 6), Tally.next, reason: 'slide 6 is disabled');
    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(core.sent.last, goSlide('a', 6));

    show.onTelemetry(telemetry(slide: 8, item: 1)); // the last slide of song A
    await tester.pump();
    final sent = core.sent.length;
    await press(tester, LogicalKeyboardKey.pageDown);
    expect(core.sent, hasLength(sent), reason: 'an unarmed remote must not run the service');
    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(core.sent.last, goItem(2), reason: 'song B is item 2; item 0 is a section');
    await done(tester);
  });

  testWidgets('Removing the card on air keeps Space, Previous and Stage at its former position', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await loadedRundown(tester, fake: FakeCore()..protocolMinor = 56);
    final state = rundownTelemetry(id: 'r', slide: 2, item: 'i4')
      ..segment = SegmentState(rundownId: 'r1', segmentId: 'g3', itemId: 'i4');
    show.onTelemetry(state);
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    final plan = show.lib.value.rundown('r1')!.deepCopy();
    plan.segments[2].items.removeAt(1);
    plan.segments[2].items.insert(1, Item(id: 'note', stageNote: 'Prepare for the closing song'));
    show.onEvent(Event(rundownChanged: RundownChanged(id: 'r1', rundown: plan)));
    expect(show.liveItem, isNull);
    expect(show.air.value.presentationId, 'r');
    expect(show.reachedNotes, ['Prepare for the closing song']);
    expect(show.next?.item, flat(plan).ids.indexOf('i5'));
    expect(show.previous?.index, 1, reason: 'Previous still steps through the reading on air');
    show.onTelemetry(state.deepCopy()..slide = 0);
    expect(show.previous?.item, flat(plan).ids.indexOf('i3'));
    show.onTelemetry(state);
    expect(show.next?.item, flat(plan).ids.indexOf('i5'));
    await press(tester, LogicalKeyboardKey.keyM);
    await tester.pumpAndSettle();
    expect(find.text('Berikutnya: Lagu Kedua'), findsOneWidget);
    expect(find.text('Berikutnya: Lagu Pembuka'), findsNothing);
    await press(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(core.sent, isEmpty);
    show.onTelemetry(state.deepCopy()..progress.skipped.add('i5'));
    await press(tester, LogicalKeyboardKey.space);
    expect(core.sent.single.goItemId, 'i6');
    show.onTelemetry(rundownTelemetry(id: 'b', item: 'i6', slide: 0));
    expect(show.liveItem, flat(plan).ids.indexOf('i6'));
    await done(tester);
  });

  testWidgets('Joining after the live card disappeared never cues the beginning or end by guesswork', (tester) async {
    final (show, core) = await loadedRundown(tester, fake: FakeCore()..protocolMinor = 56);
    final state = rundownTelemetry(id: 'r', slide: 2, item: 'gone')
      ..segment = SegmentState(rundownId: 'r1', segmentId: 'g3', itemId: 'gone');
    show.onTelemetry(state);
    expect(show.next, isNull);
    show.onTelemetry(state.deepCopy()..slide = 0);
    expect(show.previous, isNull);
    expect(show.next?.index, 1, reason: 'the remaining slides on air still work');
    show.cueItem(flat(show.lib.value.rundown('r1')!).ids.indexOf('i5'));
    await show.goNext();
    expect(core.sent.single.goItemId, 'i5');
    await done(tester);
  });

  testWidgets('The footer only offers Space while there is a target to send', (tester) async {
    final (show, core) = await showing(tester, id: 'r', slide: 1, item: 4);
    expect(find.text('Space · Next slide'), findsOneWidget);
    show.onTelemetry(telemetry(id: 'r', slide: 2, item: 4));
    await tester.pump();
    expect(show.next, isNull);
    expect(find.text('Space · Next slide'), findsNothing);
    expect(find.textContaining(' · Search'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.space);
    expect(core.sent, isEmpty);
    show.cueItem(1);
    await tester.pump();
    expect(find.text('Space · Next slide'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.space);
    expect(core.sent.last, goItem(1));
    await done(tester);
  });

  testWidgets('Live arrows step from a focused slide, but stay inside its open context menu', (tester) async {
    final (show, core) = await showing(tester);
    final tile = find.byWidgetPredicate((w) => w is SlideTile && w.slide.index == 2);
    final button = find.descendant(of: tile, matching: find.byType(GestureDetector)).first;
    Focus.of(tester.element(button)).requestFocus();
    await tester.pumpAndSettle();
    await press(tester, LogicalKeyboardKey.arrowLeft);
    expect(core.sent.single, goSlide('a', 1));
    show.onTelemetry(telemetry(id: 'a', slide: 1, item: 1));
    await tester.pumpAndSettle();
    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(core.sent.last, goSlide('a', 2));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await press(tester, LogicalKeyboardKey.f10);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    expect(MpActionMenu.anyOpen, isTrue);
    await press(tester, LogicalKeyboardKey.arrowLeft);
    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(core.sent.length, 2);
    await press(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(MpActionMenu.anyOpen, isFalse);
    await done(tester);
  });

  testWidgets('Previous and the clicked slide go live; browsing the playlist never cues', (tester) async {
    final (show, core) = await showing(tester);
    await press(tester, LogicalKeyboardKey.arrowLeft);
    expect(core.sent.last, goSlide('a', 1));

    await tester.tap(find.text('Lagu Kedua').first);
    await tester.pump();
    expect(show.viewed.value, 2);
    expect(core.sent.length, 1, reason: 'a click in the playlist only shows the item');
    expect(find.text('Back to Live · Lagu Pembuka'), findsOneWidget);
    expect(find.text('Click to go live. Right-click to cue.'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is MpTooltip && w.message.startsWith('Show this section from slide 3')), findsOneWidget);

    final chorus = find.widgetWithText(SlideTile, 'Lagu kedua chorus');
    await tester.pumpAndSettle();
    final previewPosition = tester.getCenter(chorus);
    await tester.tap(chorus);
    await tester.pump();
    expect(core.sent.sublist(1), [LiveCommand(goSlide: GoSlide(item: 2, presentationId: 'b', index: 2))],
        reason: 'A slow booth must never take the opening slide first');
    final moved = show.slideTarget(2, 'b', 2).withItem(4);
    expect(moved.commands.single.goSlide.item, 4);
    show.onTelemetry(telemetry(id: 'b', item: 2, slide: 2));
    await tester.pumpAndSettle();
    expect(tallyOf(tester, 2), Tally.live);
    expect(tester.getCenter(chorus), previewPosition, reason: 'The target stays under the pointer as the preview goes live.');
    await done(tester);
  });

  testWidgets('Tally follows the rundown occurrence when a song is used twice', (tester) async {
    window(tester, const Size(1920, 1032));
    final (show, core) = await loadedRundown(tester);
    show.onTelemetry(rundownTelemetry(id: 'b', slide: 0, item: 'i5'));
    show.showLiveItem();
    await tester.pumpWidget(app(show));
    await tester.pump();
    expect(tallyOf(tester, 0), Tally.live);

    final reprise = show.playlist!.items.lastIndexWhere((item) => item.hasPresentation() && item.presentation.presentationId == 'b');
    show.viewed.value = reprise;
    await tester.pump();
    expect(tallyOf(tester, 0), Tally.none);
    expect(tallyOf(tester, 1), Tally.none);
    expect(core.sent, isEmpty);

    show.cueItem(reprise);
    await tester.pump();
    expect(tallyOf(tester, 0), Tally.next);
    await press(tester, LogicalKeyboardKey.space);
    expect(core.sent.single.goItemId, 'i6');
    show.onTelemetry(rundownTelemetry(id: 'b', slide: 0, item: 'i6'));
    await tester.pump();
    expect(tallyOf(tester, 0), Tally.live);
    await done(tester);
  });

  testWidgets('Space hints follow the prepared cue and disappear after the slide returns', (tester) async {
    final (show, core) = await showing(tester);
    show.cueItem(1);
    show.say(const StatusNote(Note.scriptureAdded, arg: 'John 3:16', presentationId: 'a'));
    await tester.pump();
    expect(find.textContaining('John 3:16'), findsOneWidget);
    show.cueItem(2);
    await tester.pump();
    expect(find.textContaining('John 3:16'), findsNothing);
    await press(tester, LogicalKeyboardKey.f2);
    show.onTelemetry(telemetry(slide: null, item: 1));
    await tester.pump();
    expect(find.text('Slide cleared'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.space);
    expect(core.sent.last, goItem(2));
    show.onTelemetry(telemetry(id: show.presentationOf(2)!, slide: 0, item: 2));
    await tester.pump();
    expect(find.textContaining('Slide cleared'), findsNothing);
    expect(show.note.value, isNull);
    await done(tester);
  });

  testWidgets('Clears send their layer, say what happened, and offer Undo', (tester) async {
    final (show, core) = await showing(tester);
    await press(tester, LogicalKeyboardKey.f5);
    expect(core.sent, isEmpty, reason: 'no audio on air: F5 does nothing');

    await press(tester, LogicalKeyboardKey.f2);
    expect(core.sent, [LiveCommand(clear_8: Layer.LAYER_SLIDE)]);
    expect(find.text('Slide cleared'), findsOneWidget);

    show.onTelemetry(telemetry(slide: null, item: 1));
    await tester.pump();
    expect(find.text('Show again'), findsOneWidget);
    final card = find.byWidgetPredicate((w) => w is RailEntry && w.next);
    expect(find.descendant(of: card, matching: find.text('Cleared')), findsOneWidget, reason: 'the rundown says the same as the slide');
    expect(find.text('Undo'), findsNothing, reason: 'Show again does the same');
    expect(tallyOf(tester, 2), Tally.cleared);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(core.sent.last, LiveCommand(undo: Empty()));
    await done(tester);
  });

  testWidgets('F1 clears everything even while typing; Space types there', (tester) async {
    final (_, core) = await showing(tester);
    await press(tester, LogicalKeyboardKey.keyM);
    await tester.pump();
    expect(find.textContaining('Typing in Message to Stage'), findsOneWidget);

    await tester.enterText(find.byType(EditableText), 'Ulangi chorus');
    await press(tester, LogicalKeyboardKey.space);
    expect(core.sent, isEmpty, reason: 'Space in a text field does not send a slide');

    await press(tester, LogicalKeyboardKey.f1);
    expect(core.sent, [LiveCommand(clear_8: Layer.LAYER_ALL)]);

    await press(tester, LogicalKeyboardKey.escape);
    expect(find.textContaining('Typing in'), findsNothing);
    await press(tester, LogicalKeyboardKey.space);
    expect(core.sent.last, goSlide('a', 3), reason: 'after Esc the keys drive the show again');
    await done(tester);
  });

  testWidgets('Group letters and slide numbers jump within the song', (tester) async {
    final (show, core) = await showing(tester, slide: 0);
    await press(tester, LogicalKeyboardKey.keyC);
    expect(core.sent.last, goSlide('a', 2));

    show.onTelemetry(telemetry(slide: 2, item: 1));
    await tester.pump();
    await press(tester, LogicalKeyboardKey.keyC);
    expect(core.sent.last, goSlide('a', 6), reason: 'C again finds the next chorus');

    await press(tester, LogicalKeyboardKey.digit9);
    expect(find.text('Go to slide 9'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.enter);
    expect(core.sent.last, goSlide('a', 8));
    expect(find.text('Go to slide 9'), findsNothing);
    await done(tester);
  });

  testWidgets('A typed number belongs only to the current card and ignores key repeats', (tester) async {
    final (show, core) = await showing(tester, slide: 0);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.digit2);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.digit2);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.digit2);
    await tester.pump();
    expect(find.text('Go to slide 2'), findsOneWidget);
    show.viewed.value = 2;
    await tester.pump();
    expect(find.text('Go to slide 2'), findsNothing);
    await press(tester, LogicalKeyboardKey.enter);
    expect(core.sent, isEmpty);
    await press(tester, LogicalKeyboardKey.numpad1);
    core.link.value = Link.lost;
    core.link.value = Link.ok;
    await tester.pump();
    expect(find.text('Go to slide 1'), findsNothing);
    await press(tester, LogicalKeyboardKey.numpadEnter);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Two quick C presses and Space follow both choruses before the booth replies', (tester) async {
    final (show, core) = await showing(tester, slide: 0);
    core.hold = true;
    await press(tester, LogicalKeyboardKey.keyC);
    await press(tester, LogicalKeyboardKey.keyC);
    await press(tester, LogicalKeyboardKey.space);
    expect(core.sent, [goSlide('a', 2), goSlide('a', 6), goSlide('a', 7)]);
    expect(tallyOf(tester, 0), Tally.live);
    show.onTelemetry(telemetry(item: 1, slide: 2));
    expect(show.pending.value?.index, 7);
    core.release();
    await tester.pump();
    show.onTelemetry(telemetry(item: 1, slide: 7));
    await tester.pump();
    expect(tallyOf(tester, 7), Tally.live);
    expect(show.pending.value, isNull);
    await done(tester);
  });

  testWidgets('An earlier frame after Done does not redirect a fast Space to the first chorus', (tester) async {
    window(tester, const Size(1366, 768));
    final core = _StampedCore();
    final show = ShowController(core)..onSnapshot(snapshot());
    show.onTelemetry(telemetry(item: 1, slide: 0)..frame = Int64(core.frame));
    await tester.pumpWidget(app(show));
    await tester.pump();
    core.sent.clear();
    await press(tester, LogicalKeyboardKey.keyC);
    final earlier = core.frame;
    await press(tester, LogicalKeyboardKey.keyC);
    show.onTelemetry(telemetry(item: 1, slide: 2)..frame = Int64(earlier));
    await tester.pump();
    expect(tallyOf(tester, 2), Tally.live);
    expect(show.pending.value?.index, 6);
    await press(tester, LogicalKeyboardKey.space);
    expect(core.sent, [goSlide('a', 2), goSlide('a', 6), goSlide('a', 7)]);
    // Two commands can run during one frame. Use the final position
    // even if another operator selected a different slide in that frame.
    show.onTelemetry(telemetry(item: 1, slide: 4)..frame = Int64(core.frame));
    expect(show.pending.value, isNull);
    expect(show.air.value.slide, 4);
    // A replay can report the same position before the reply arrives.
    core.hold = true;
    final replay = show.goToNumber(5);
    show.onTelemetry(telemetry(item: 1, slide: 4)..frame = Int64(core.frame));
    expect(show.pending.value?.index, 4);
    core.release();
    await replay;
    expect(show.pending.value, isNull);
    await done(tester);
  });

  testWidgets('A slow core shows the grey sent frame; LIVE moves only when the core reports it', (tester) async {
    final (show, core) = await showing(tester);
    core.hold = true;
    await press(tester, LogicalKeyboardKey.space);
    await tester.pump(const Duration(milliseconds: 100));
    expect(tallyOf(tester, 3), Tally.none, reason: 'no sent flash for a short round trip');
    expect(show.nextShown, show.next);
    expect(tallyOf(tester, 4), Tally.next, reason: 'the grid and Next must agree before confirmation');
    await tester.pump(const Duration(milliseconds: 100));
    expect(tallyOf(tester, 3), Tally.sent);
    expect(tallyOf(tester, 2), Tally.live, reason: 'never an optimistic live');

    core.link.value = Link.slow;
    await tester.pump();
    expect(find.text('Waiting for the core…'), findsOneWidget);

    core.release();
    show.onTelemetry(telemetry(slide: 3, item: 1));
    await tester.pump();
    expect(tallyOf(tester, 3), Tally.live);
    expect(tallyOf(tester, 4), Tally.next);
    await done(tester);
  });

  testWidgets('A lost connection does not claim to know what is on screen', (tester) async {
    final (_, core) = await showing(tester);
    core.link.value = Link.lost;
    await tester.pump();
    expect(find.textContaining('Connection lost. Reconnecting…'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.space);
    await tester.pump();
    expect(find.text('No confirmation. Check Live before you retry.'), findsOneWidget);
    await done(tester);
  });

  testWidgets('Monitor labels show vMix tally, receiver counts and a missing receiver, once', (tester) async {
    final (show, _) = await showing(tester);
    expect(find.text('vMix PGM'), findsOneWidget);
    expect(tester.widget<Text>(find.text('vMix PGM')).semanticsLabel, 'On air at the receiver');
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(find.byType(Monitor).first));
    addTearDown(mouse.removePointer);
    await tester.pump(const Duration(milliseconds: 560));
    expect(find.textContaining('\nOn air at the receiver'), findsOneWidget);
    expect(find.text('1 receiver'), findsOneWidget);
    expect(find.text('Not connected to a screen'), findsNothing, reason: 'BG Only has no monitor');
    show.onTelemetry(telemetry(slide: 2, item: 1, outputs: [OutputState(screenId: 'scr', receivers: 1, preview: true), OutputState(screenId: 'bc')]));
    await tester.pump();
    expect(tester.widget<Text>(find.text('vMix PVW')).semanticsLabel, 'Preview at the receiver');
    expect(find.textContaining('\nOn air at the receiver'), findsNothing);
    expect(find.text('Not connected to a screen'), findsOneWidget, reason: 'on the Broadcast monitor');
    await done(tester);
  });

  testWidgets('Reached stage notes come first under Message to stage and send only when chosen', (tester) async {
    window(tester, const Size(1920, 1032));
    final (show, core) = await loaded(tester);
    final s = snapshot();
    s.playlists.first.items.insert(2, PlaylistItem(stageNote: 'Jangan lupa doa syafaat'));
    show.onSnapshot(s);
    show.onTelemetry(telemetry(slide: 0, item: 1));
    await tester.pumpWidget(app(show));
    await tester.pump();
    core.sent.clear();
    expect(show.reachedNotes, ['Jangan lupa doa syafaat']);
    await press(tester, LogicalKeyboardKey.keyM); // the Message tool
    await press(tester, LogicalKeyboardKey.escape); // the keys back from its field
    expect(find.text('Jangan lupa doa syafaat'), findsNWidgets(2)); // rundown row and chip
    expect(show.next!.item, 1, reason: 'Next steps over the note');
    await tester.tap(find.text('Jangan lupa doa syafaat').last);
    await tester.pump();
    expect(core.sent, [LiveCommand(stageMessage: StageMessage(text: 'Jangan lupa doa syafaat'))]);
    await done(tester);
  });

  testWidgets('M opens the Message tool in the drawer, also in a short window', (tester) async {
    window(tester, const Size(1093, 566));
    final (show, _) = await loaded(tester);
    show.onTelemetry(telemetry(slide: 2, item: 1));
    await tester.pumpWidget(app(show));
    await tester.pump();
    expect(find.byType(EditableText), findsNothing, reason: 'tools stay closed until asked');
    await press(tester, LogicalKeyboardKey.keyM);
    await tester.pump();
    expect(find.textContaining('Typing in Message to Stage'), findsOneWidget);
    await done(tester);
  });

  testWidgets('The open stage tool follows an omission, a prepared jump and its cancellation', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await loadedRundown(tester, fake: FakeCore()..protocolMinor = 46);
    final snap = sundayRundownSnapshot();
    snap.rundowns.first.segments[4].items.single.planningTitle = 'Reff penutup';
    show.onSnapshot(snap);
    show.onTelemetry(rundownTelemetry(slide: 0));
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    core.sent.clear();
    await press(tester, LogicalKeyboardKey.keyM);
    await tester.pumpAndSettle();
    expect(find.text('Berikutnya: Bacaan Alkitab'), findsOneWidget);
    await tester.enterText(find.byType(EditableText), 'My draft');
    show.onTelemetry(rundownTelemetry(slide: 0)..progress.skipped.add('i4'));
    await tester.pumpAndSettle();
    expect(find.text('Berikutnya: Bacaan Alkitab'), findsNothing);
    expect(find.text('Berikutnya: Lagu Kedua'), findsOneWidget);
    show.cueItem(flat(snap.rundowns.first).ids.indexOf('i6'));
    await tester.pumpAndSettle();
    expect(find.text('Berikutnya: Lagu Kedua'), findsNothing);
    expect(find.text('Berikutnya: Reff penutup'), findsOneWidget);
    show.cue.value = null;
    await tester.pumpAndSettle();
    expect(find.text('Berikutnya: Lagu Kedua'), findsOneWidget);
    show.onTelemetry(rundownTelemetry(id: 'b', slide: 2, item: 'i5')
      ..segment = SegmentState(rundownId: 'r1', segmentId: 'g3', itemId: 'i5',
          nextItemId: 'i3', media: SegmentMedia(advance: true, repeat: true)));
    await tester.pumpAndSettle();
    expect(find.text('Berikutnya: Lagu Pembuka'), findsOneWidget);
    expect(find.text('Berikutnya: Reff penutup'), findsNothing);
    expect(find.text('My draft'), findsOneWidget);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Stage suggestions are unique and More messages keeps Space off the outputs', (tester) async {
    window(tester, const Size(1093, 566));
    final (show, core) = await loadedRundown(tester);
    show.onTelemetry(rundownTelemetry(slide: 0, message: '5 menit lagi'));
    await tester.pumpWidget(app(show));
    await tester.pump();
    core.sent.clear();
    await press(tester, LogicalKeyboardKey.keyM);
    await tester.pumpAndSettle();
    expect(find.text('Berikutnya: Lagu Kedua'), findsOneWidget);
    expect(find.text('On Stage · “5 menit lagi”'), findsOneWidget);
    await tester.tap(find.text('More messages'));
    await tester.pumpAndSettle();
    expect(find.text('Ganti mic'), findsOneWidget);
    expect(find.text('Esc · Close'), findsOneWidget);
    for (final _ in morePresets.skip(1)) {
      await press(tester, LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }
    expect(find.text(morePresets.last).hitTestable(), findsOneWidget);
    await press(tester, LogicalKeyboardKey.space);
    await press(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Ganti mic'), findsNothing);
    expect(core.sent, isEmpty);
    await press(tester, LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await press(tester, LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await press(tester, LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(core.sent, [LiveCommand(stageMessage: StageMessage(text: '10 menit lagi'))]);
    expect(find.text('Ganti mic'), findsNothing);
    await done(tester);
  });

  testWidgets('Live in Indonesian keeps the next cue and clear action at 200% text', (tester) async {
    window(tester, const Size(1366, 768), text: 2.0);
    final semantics = tester.ensureSemantics();
    try {
      final (show, _) = await loaded(tester);
      show.onTelemetry(telemetry(slide: 2, item: 1));
      await tester.pumpWidget(app(show, locale: const Locale('id')));
      await tester.pump();
      expect(find.text('Berikut'), findsWidgets);
      expect(find.bySemanticsLabel(RegExp('Kosongkan semua')), findsWidgets);
      expect(find.textContaining('Spasi · Slide berikutnya'), findsOneWidget);
      await done(tester);
    } finally {
      semantics.dispose();
    }
  });
}
