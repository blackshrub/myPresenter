import 'package:fixnum/fixnum.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide Element, Image;
import 'package:flutter_test/flutter_test.dart';

import 'package:mypresenter_ui/api/client.dart' show Link;
import 'package:mypresenter_ui/api/pb/api.pb.dart';
import 'package:mypresenter_ui/design/widgets.dart';
import 'package:mypresenter_ui/show/service_map.dart' show RundownPicker;
import 'package:mypresenter_ui/state/show.dart';

import 'show_test.dart' show done, press;
import 'support.dart';

Telemetry _deck(int index, {String visit = 'first'}) =>
    rundownTelemetry(id: 'r', item: 'i4', slide: index)
      ..deckBoundary = true
      ..deckNavigation = DeckNavigation(token: visit, previous: index > 0 ? index - 1 : null, next: index < 2 ? index + 1 : null);

Future<(ShowController, FakeCore)> _open(WidgetTester tester, {double width = 1366, String lang = 'en', int protocol = 35}) async {
  window(tester, Size(width, 768));
  final core = FakeCore()..protocolMinor = protocol;
  final snapshot = sundayRundownSnapshot();
  final service = snapshot.rundowns.first;
  final card = service.segments[2].items.removeAt(1);
  service.segments[3].items.add(card);
  snapshot.presentations.firstWhere((d) => d.id == 'r')..library = 'PPT'..name = 'Sermon slides';
  final show = ShowController(core)..onSnapshot(snapshot);
  await tester.pump();
  show.onTelemetry(_deck(0));
  await tester.pumpWidget(app(show, locale: Locale(lang)));
  await tester.pumpAndSettle();
  core.sent.clear();
  return (show, core);
}

Future<void> tapLabel(WidgetTester tester, String title) async {
  await tester.tap(find.text(title).first);
  await tester.pumpAndSettle();
}

Future<void> _enable(WidgetTester tester) async {
  await tapLabel(tester, 'Slide remote');
  await tapLabel(tester, 'Enable slide remote');
}

void main() {
  testWidgets('A late click cannot step a page revisited after Back', (tester) async {
    final (show, core) = await _open(tester, protocol: 63);
    expect(show.deckPage.value, isNull, reason: 'Wait for a confirmed booth position');
    Telemetry at(int slide, int position) => _deck(slide)
      ..cuePreview = CuePreview(position: Int64(position), revision: Int64(12));
    show.onTelemetry(at(0, 41));
    final old = show.deckPage.value!;
    show.onTelemetry(at(1, 42));
    show.onTelemetry(at(0, 43));
    expect(await show.stepDeck(old, previous: false), isFalse);
    expect(core.sent, isEmpty);
    await show.stepDeck(show.deckPage.value!, previous: false);
    expect(core.sent.single.expected, RundownTarget(
      fromPosition: Int64(43), rundownId: 'r1', revision: Int64(12), run: 1,
    ));
    show.onTelemetry(_deck(1)..clearRundown()..clearProgress()
      ..cuePreview = CuePreview(position: Int64(44)));
    expect(show.deckPage.value!.expected, RundownTarget(fromPosition: Int64(44)));
    await done(tester);
  });

  testWidgets('Older booths keep rundown guards and can still step a standalone deck', (tester) async {
    final (show, core) = await _open(tester, protocol: 62);
    show.onTelemetry(_deck(0)..cuePreview = CuePreview(position: Int64(4), revision: Int64(9)));
    expect(show.deckPage.value!.expected?.fromPosition, Int64(4));
    show.onTelemetry(_deck(1)..clearRundown()..clearProgress()
      ..cuePreview = CuePreview(position: Int64(5)));
    expect(await show.stepDeck(show.deckPage.value!, previous: false), isTrue);
    expect(core.sent.single.hasExpected(), isFalse);
    await done(tester);
  });

  testWidgets('Space leaves announcement slides that have a slide remote and no stop', (tester) async {
    final (show, core) = await _open(tester, protocol: 79);
    show.onTelemetry(_deck(2)..deckBoundary = false
      ..cuePreview = CuePreview(itemId: 'i6', presentationId: 'b', slide: 0,
        position: Int64(9), revision: Int64.ONE, presentationRevision: Int64.ONE));
    await tester.pumpAndSettle();
    expect(show.deckPage.value?.token, 'first', reason: 'the remote still turns its slides');
    expect(show.afterBoundary, isNull);
    expect(show.next?.presentationId, 'b');
    await press(tester, LogicalKeyboardKey.space);
    expect(core.sent.single.hasNext(), isTrue);
    await done(tester);
  });

  testWidgets('Phone pairing uses the current visit, confirmed pages and revokes unseen codes', (tester) async {
    final (show, core) = await _open(tester, protocol: 52);
    final calls = <DeckPhone>[];
    core.answer = (r) {
      if (!r.hasDeckPhone()) return null;
      calls.add(r.deckPhone);
      return Response(done: Done(id: 'http://192.168.1.30:43210/#TEST-PAIR'));
    };
    final semantics = tester.ensureSemantics();
    await tapLabel(tester, 'Slide remote');
    await tapLabel(tester, 'Pair phone or tablet');
    expect(calls.single.token, 'first');
    expect(find.bySemanticsLabel('QR code for this presentation'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(calls.last.stop, isTrue);
    await tapLabel(tester, 'Slide remote');
    await tapLabel(tester, 'Pair phone or tablet');
    show.onTelemetry(_deck(1)..deckNavigation = DeckNavigation(token: 'first',
      previous: 0, next: 2, phoneConnected: true, page: 1, pages: 2));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('QR code for this presentation'), findsNothing);
    expect(find.text('Disconnect phone'), findsOneWidget);
    await tapLabel(tester, 'Enable slide remote');
    expect(calls, hasLength(3));
    expect(find.textContaining('1 / 2'), findsWidgets);
    await press(tester, LogicalKeyboardKey.pageDown);
    expect(core.sent.single.deckStep.fromSlide, 1);
    show.onTelemetry(_deck(2, visit: 'replacement'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Phone connected'), findsNothing);
    semantics.dispose();
    await done(tester);
  });

  testWidgets('Probe cannot take a slide live. A Page key works during Edit without following Next', (tester) async {
    final (show, core) = await _open(tester);
    await press(tester, LogicalKeyboardKey.pageDown);
    expect(core.sent, isEmpty);
    await tapLabel(tester, 'Slide remote');
    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(find.textContaining('Use a remote'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.pageDown);
    await press(tester, LogicalKeyboardKey.pageUp);
    expect(find.text('Detected'), findsNWidgets(2));
    expect(core.sent, isEmpty);
    await tapLabel(tester, 'Enable slide remote');
    await press(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    final destination = show.itemTarget(show.liveItem! + 2)!;
    show.cue.value = destination;
    await press(tester, LogicalKeyboardKey.pageUp);
    expect(core.sent, isEmpty, reason: 'first slide');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.pageDown);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.pageDown);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.pageDown);
    await tester.pump();
    expect(core.sent.single.deckStep, DeckStep(token: 'first', fromSlide: 0, previous: false));
    await tester.pump(const Duration(milliseconds: 250));
    await press(tester, LogicalKeyboardKey.pageDown);
    expect(core.sent, hasLength(1), reason: 'ACK alone cannot advance the remote');
    show.onTelemetry(_deck(1));
    await tester.pump();
    expect(show.note.value, isNull, reason: 'The first-page hint belongs to the previous slide.');
    await press(tester, LogicalKeyboardKey.pageDown);
    expect(core.sent.last.deckStep.fromSlide, 1);
    show.onTelemetry(_deck(2));
    await tester.pump(const Duration(milliseconds: 220));
    await press(tester, LogicalKeyboardKey.pageDown);
    expect(core.sent, hasLength(2), reason: 'last slide');
    expect(show.cue.value, destination);
    await press(tester, LogicalKeyboardKey.pageUp);
    expect(core.sent.last.deckStep.previous, isTrue);
    expect(core.sent.last.deckStep.fromSlide, 2);
    expect(show.cue.value, destination);
    await done(tester);
  });

  testWidgets('Slideshow keys cannot reload or arm the remote from the test panel', (tester) async {
    final (_, core) = await _open(tester);
    await tapLabel(tester, 'Slide remote');
    for (final key in [
      LogicalKeyboardKey.enter, LogicalKeyboardKey.f5, LogicalKeyboardKey.keyB,
      LogicalKeyboardKey.keyW, LogicalKeyboardKey.arrowDown, LogicalKeyboardKey.arrowUp,
    ]) {
      await press(tester, key);
      expect(find.textContaining('Use a remote'), findsOneWidget);
    }
    await press(tester, LogicalKeyboardKey.pageDown);
    expect(find.textContaining('Use a remote'), findsOneWidget, reason: 'one working button is not a working pair');
    await press(tester, LogicalKeyboardKey.pageUp);
    expect(find.text('Detected'), findsNWidgets(2));
    expect(find.textContaining('Use a remote'), findsNothing);
    expect(core.sent, isEmpty);
    await press(tester, LogicalKeyboardKey.tab);
    await press(tester, LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Enable slide remote'), findsNothing);
    await press(tester, LogicalKeyboardKey.pageDown);
    expect(core.sent.single.deckStep.fromSlide, 0);
    await done(tester);
  });

  testWidgets('A single slide offers the phone preview without enabling a physical clicker', (tester) async {
    final (show, core) = await _open(tester, protocol: 56);
    show.onTelemetry(_deck(0)..slides = 1..deckNavigation = DeckNavigation(token: 'one'));
    core.answer = (r) {
      if (!r.hasDeckPhone()) return null;
      expect(r.deckPhone.token, 'one');
      return Response(done: Done(id: 'https://presenter.gkbj.org/a123'));
    };
    await tester.pumpAndSettle();
    await tapLabel(tester, '1 / 1');
    expect(find.text('Enable slide remote'), findsNothing);
    await tapLabel(tester, 'Show QR code and link');
    expect(find.text('/a123'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await press(tester, LogicalKeyboardKey.pageDown);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('A one-page PDF explains why there is no remote and clears the tip on disconnect', (tester) async {
    final (show, core) = await _open(tester);
    show.onTelemetry(_deck(0)..slides = 1..deckNavigation = DeckNavigation(token: 'one'));
    await tester.pumpAndSettle();
    expect(find.text('Slide remote'), findsNothing);
    await press(tester, LogicalKeyboardKey.pageDown);
    expect(show.note.value?.arg, contains('one slide'));
    core.link.value = Link.lost;
    await tester.pump();
    expect(show.note.value?.note, isNot(Note.slideRemote));
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Remote fails closed on handoff, pause, disconnect, missed frame and new visit', (tester) async {
    final (show, core) = await _open(tester);
    await _enable(tester);
    await tapLabel(tester, 'Remote on · 1 / 3');
    await press(tester, LogicalKeyboardKey.pageDown);
    expect(core.sent, isEmpty);
    await _enable(tester);
    core.link.value = Link.lost;
    core.link.value = Link.ok;
    await press(tester, LogicalKeyboardKey.pageDown);
    expect(core.sent, isEmpty);
    await _enable(tester);
    show.onTelemetry(_deck(0, visit: 'second'));
    await press(tester, LogicalKeyboardKey.pageDown);
    expect(core.sent, isEmpty);
    await _enable(tester);
    await press(tester, LogicalKeyboardKey.pageDown);
    expect(core.sent.single.deckStep.token, 'second');
    show.onTelemetry(_deck(1, visit: 'second'));
    await tester.pump(const Duration(milliseconds: 75));
    await press(tester, LogicalKeyboardKey.pageDown);
    expect(core.sent, hasLength(1), reason: 'contact bounce');
    await tester.pump(const Duration(milliseconds: 230));
    await press(tester, LogicalKeyboardKey.pageDown);
    await tester.pump(const Duration(seconds: 2));
    await press(tester, LogicalKeyboardKey.pageDown);
    expect(core.sent, hasLength(2), reason: 'no telemetry, no further step');
    await _enable(tester);
    show.onTelemetry(rundownTelemetry(slide: 0));
    await tester.pumpAndSettle();
    await press(tester, LogicalKeyboardKey.pageDown);
    expect(core.sent, hasLength(2));
    expect(find.text('Slide remote'), findsNothing);
    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(core.sent.last.hasGoSlide(), isTrue, reason: 'operator still has control');
    await done(tester);
  });

  testWidgets('Only a deliberate click can leave a sermon, including a prepared cue', (tester) async {
    final (show, core) = await _open(tester);
    await press(tester, LogicalKeyboardKey.arrowLeft);
    expect(core.sent, isEmpty);
    final at = show.liveItem!;
    final after = show.itemTarget(at + 2)!;
    show.cue.value = after;
    await press(tester, LogicalKeyboardKey.space);
    expect(core.sent.single.goSlide.index, 1, reason: 'Space stays on the deck');
    show.onTelemetry(_deck(1));
    show.onTelemetry(_deck(2));
    await tester.pumpAndSettle();
    expect(show.nextShown, isNull);
    expect(show.afterBoundary, after);
    await press(tester, LogicalKeyboardKey.space);
    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(core.sent, hasLength(1));
    await tapLabel(tester, 'Open card');
    expect(show.viewed.value, at + 2);
    expect(find.text('Cue this card'), findsNothing);
    expect(find.text('End of segment'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.space);
    await show.goToNumber(2);
    expect(core.sent, hasLength(1), reason: 'opening the destination does not put it on air');
    await show.clickSlide(at + 2, after.presentationId, 0);
    expect(core.sent, hasLength(2));
    expect(core.sent.last.goSlide.itemId, 'i6');
    await done(tester);
  });

  testWidgets('A page without neighbours cannot be armed. Click to prepare still needs a second click', (tester) async {
    final (show, core) = await _open(tester);
    await tapLabel(tester, 'Slide remote');
    show.onTelemetry(_deck(2)..deckNavigation = DeckNavigation(token: 'single'));
    await tester.pumpAndSettle();
    expect(find.text('Enable slide remote'), findsNothing);
    expect(find.text('Slide remote'), findsNothing);
    await press(tester, LogicalKeyboardKey.pageDown);
    await press(tester, LogicalKeyboardKey.space);
    expect(core.sent, isEmpty);
    final next = show.afterBoundary!;
    show.clickCues = true;
    await show.clickTarget(next);
    await press(tester, LogicalKeyboardKey.space);
    expect(show.nextShown, isNull);
    expect(core.sent, isEmpty);
    await show.clickTarget(next);
    expect(core.sent, hasLength(1));
    await done(tester);
  });

  testWidgets('Song section hints require a second click to leave the sermon', (tester) async {
    final (show, core) = await _open(tester);
    show.clickCues = true;
    show.onTelemetry(_deck(2));
    await tester.pumpAndSettle();
    await tapLabel(tester, 'Open card');
    const prepare = 'Select once to cue. Select again to go live.';
    expect(find.text(prepare), findsWidgets);
    expect(find.byWidgetPredicate((w) => w is MpTooltip && w.message == prepare), findsWidgets);
    expect(find.byWidgetPredicate((w) => w is MpTooltip && w.message.contains('Press Space to show.')), findsNothing);
    await tapLabel(tester, 'Chorus');
    expect(show.cue.value?.index, 2);
    expect(find.byWidgetPredicate((w) => w is MpTooltip && w.message == 'Show this section from slide 3'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.space);
    expect(core.sent, isEmpty);
    await tapLabel(tester, 'Chorus');
    expect(core.sent.single.goSlide.itemId, 'i6');
    expect(core.sent.single.goSlide.index, 2);
    await done(tester);
  });

  testWidgets('A manual operator step stays available for clips in the sermon segment', (tester) async {
    final (show, core) = await _open(tester);
    final snapshot = sundayRundownSnapshot();
    final service = snapshot.rundowns.first;
    final card = service.segments[2].items.removeAt(1);
    final clip = service.segments.last.items.removeAt(0);
    service.segments[3].items.addAll([card, clip]);
    show.onSnapshot(snapshot);
    show.onTelemetry(_deck(2));
    await tester.pumpAndSettle();
    core.sent.clear();
    expect(show.next?.item, show.liveItem! + 1);
    await press(tester, LogicalKeyboardKey.space);
    expect(core.sent.single.goItemId, 'i7');
    await done(tester);
  });

  testWidgets('Service name and times fit beside the myPlan badge and media action at 800 px', (tester) async {
    await tester.runAsync(loadFonts);
    final (show, core) = await _open(tester, width: 800);
    final data = sundayRundownSnapshot();
    final r = data.rundowns.first
      ..name = 'Sunday worship'
      ..startMinute = 540
      ..targetEndMinute = 595;
    r.segments[3].items.add(r.segments[2].items.removeAt(1)..operatorNote = 'Show after the reading.');
    show.onSnapshot(data);
    show.onTelemetry(_deck(2));
    await tester.pumpAndSettle();
    expect(find.byWidgetPredicate((w) => w is MpButton && w.semanticLabel == 'myPlan · 1 card to review'), findsOneWidget);
    final picker = find.byType(RundownPicker);
    final lines = tester.renderObjectList<RenderParagraph>(
      find.descendant(of: picker, matching: find.byType(RichText)),
    ).toList();
    expect(lines, hasLength(2));
    for (final line in lines) {
      expect(line.didExceedMaxLines, isFalse, reason: line.text.toPlainText());
    }
    await tester.tap(picker);
    await tester.pumpAndSettle();
    await press(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Compact remote test closes with Escape and outside click. An old booth is safe', (tester) async {
    final (show, core) = await _open(tester, width: 800, lang: 'id');
    final trigger = find.byWidgetPredicate((w) => w is MpButton && w.tooltip?.startsWith('Remote slide') == true);
    await tester.tap(trigger);
    await tester.pumpAndSettle();
    expect(find.text('Aktifkan remote slide'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Aktifkan remote slide'), findsNothing);
    await tester.tap(trigger);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(270, 464));
    await tester.pumpAndSettle();
    expect(core.sent, isEmpty);
    expect(find.text('Aktifkan remote slide'), findsNothing);
    core.protocolMinor = 34;
    show.onTelemetry(_deck(2)..clearDeckNavigation()..clearDeckBoundary());
    await tester.pumpAndSettle();
    expect(trigger, findsNothing);
    await press(tester, LogicalKeyboardKey.pageDown);
    await press(tester, LogicalKeyboardKey.space);
    expect(core.sent, isEmpty);
    await done(tester);
  });
}
