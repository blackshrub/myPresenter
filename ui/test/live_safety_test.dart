// The rules of layout v2 that protect a live service (owner, 2026-12-11), on the Sunday rundown and a
// fake core: Live keeps its cue controls; an edit in Edit is in Live at once and never airs by itself; media
// removed while on air stays; F1 to F6 clear in both tabs; Start again asks while something is on
// air; Space walks across items and segments.
import 'dart:async';
import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:fixnum/fixnum.dart';
import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide Action, Element;
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/client.dart' show CoreError, Link;
import 'package:mypresenter_ui/api/pb/api.pb.dart' hide Align;
import 'package:mypresenter_ui/design/icons.dart';
import 'package:mypresenter_ui/design/widgets.dart';
import 'package:mypresenter_ui/editors/output_preview.dart' show OutputPreview;
import 'package:mypresenter_ui/editors/output_picture.dart' show DraftPicture;
import 'package:mypresenter_ui/show/air_pane.dart' show LevelMeter, MultiView;
import 'package:mypresenter_ui/edit/live_lyrics.dart' show LiveLyricsPane;
import 'package:mypresenter_ui/help/help_panel.dart' show HelpPanel;
import 'package:mypresenter_ui/platform/recovery.dart' show EditRecovery;
import 'package:mypresenter_ui/show/output_status.dart';
import 'package:mypresenter_ui/show/segment_status.dart' show SegmentPart, SegmentPeek;
import 'package:mypresenter_ui/edit/segment_media.dart' show SegmentEditor;
import 'package:mypresenter_ui/edit/rundown_details.dart' show nextSunday;
import 'package:mypresenter_ui/edit/storyboard.dart' show EditInspector, Storyboard;
import 'package:mypresenter_ui/show/chrome.dart' show clockNow;
import 'package:mypresenter_ui/state/show.dart';
import 'package:mypresenter_ui/show/playlist_pane.dart' show MpActionMenu, MpMenu;
import 'package:mypresenter_ui/show/service_map.dart' show RundownPicker, ServiceProgress, ServiceSessionButton;

import 'editors_fixture.dart' show editorLooks;
import 'support.dart';

Future<void> key(WidgetTester tester, LogicalKeyboardKey k, {bool alt = false}) async {
  if (alt) await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
  await tester.sendKeyEvent(k);
  if (alt) await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
  await tester.pump();
}

Future<void> chooseContent(WidgetTester tester, String type) async {
  final picker = find.byWidgetPredicate((w) => w is MpButton && (w.semanticLabel?.startsWith('Content type: ') ?? false));
  if (tester.widget<MpButton>(picker).semanticLabel == 'Content type: $type') return;
  await tester.tap(picker);
  await tester.pumpAndSettle();
  await tester.tap(find.descendant(of: find.byType(MpMenu), matching: find.widgetWithText(MpButton, type == 'Text' ? 'Text…' : type)));
  await tester.pumpAndSettle();
}

Future<void> done(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 10));
}

/// Live on the Sunday rundown with [t] on air; the core's EditRundown requests are kept in [edits] and
/// come back as RundownChanged events, as the real core sends them.
Future<(ShowController, FakeCore, List<EditRundown>)> live(WidgetTester tester, Telemetry t,
    {FakeCore? fake, Locale locale = const Locale('en')}) async {
  window(tester, const Size(1920, 1032));
  final (show, core) = await loadedRundown(tester, fake: fake);
  final edits = <EditRundown>[];
  core.answer = (r) {
    if (!r.hasEditRundown()) return null;
    edits.add(r.editRundown);
    final next = r.editRundown.replace.deepCopy()..revision = Int64(edits.length + 1);
    show.onEvent(Event(rundownChanged: RundownChanged(id: next.id, revision: next.revision, rundown: next)));
    return Response(done: Done(id: next.id, revision: next.revision));
  };
  show.onTelemetry(t);
  await tester.pumpWidget(app(show, locale: locale));
  await tester.pump();
  core.sent.clear();
  return (show, core, edits);
}

class _ImportingCore extends FakeCore {
  final copied = Completer<Response>();
  final imports = <String>[];

  @override
  Future<Response> request(Request r, {Duration timeout = const Duration(seconds: 5)}) {
    if (!r.hasImportMedia()) return super.request(r, timeout: timeout);
    imports.add(r.importMedia.path);
    return copied.future;
  }
}

class _PreparingSongCore extends FakeCore {
  final review = Completer<void>();

  @override
  Future<Response> request(Request r, {Duration timeout = const Duration(seconds: 5)}) async {
    if (r.hasProposeSong()) await review.future;
    return super.request(r, timeout: timeout);
  }
}

class _DelayedSaveCore extends FakeCore {
  final saved = Completer<Response>();
  EditRundown? edit;
  @override
  Future<Response> request(Request r, {Duration timeout = const Duration(seconds: 5)}) {
    if (!r.hasEditRundown()) return super.request(r, timeout: timeout);
    edit = r.editRundown;
    return saved.future;
  }
}

void main() {
  testWidgets('The peak reset stays easy to hit and only clears the local indicator', (tester) async {
    final (show, core, _) = await live(tester, rundownTelemetry(slide: 0, audio: 'Piano.mp3'));
    await tester.pumpAndSettle();
    await tester.tap(find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel?.startsWith('Audio') == true).first);
    await tester.pumpAndSettle();
    final meter = find.byType(LevelMeter);
    final center = tester.getCenter(meter);
    show.clip.value = true;
    await tester.pumpAndSettle();
    final reset = find.descendant(of: meter, matching: find.byType(Pressable));
    expect(tester.getSize(reset).height, greaterThanOrEqualTo(40));
    expect(tester.getCenter(meter), center);
    await tester.tapAt(tester.getTopLeft(reset) + const Offset(10, 5));
    await tester.pumpAndSettle();
    expect(show.clip.value, isFalse);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('The monitor follows confirmed output while browsing, correcting and reconnecting', (tester) async {
    await tester.runAsync(loadFonts);
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 2), fake: FakeCore()..protocolMinor = 46);
    tester.view.physicalSize = const Size(1366, 768);
    await tester.pumpAndSettle();
    Finder inMonitor(String text) => find.descendant(of: find.byType(MultiView), matching: find.textContaining(text));
    final edit = find.byWidgetPredicate((w) => w is MpButton && w.semanticLabel == 'Edit lyrics · slide 3');
    expect(inMonitor('Lagu Pembuka'), findsOneWidget);
    expect(inMonitor('Slide 3 of 9'), findsOneWidget);
    expect(find.text('Next cue · Chorus · slide 4'), findsOneWidget);
    expect(find.text('Baris tiga chorus'), findsOneWidget);
    await tester.tap(edit);
    await tester.pumpAndSettle();
    expect(tester.widget<LiveLyricsPane>(find.byType(LiveLyricsPane)).slideId, 'a3');
    expect(find.text('Chorus · Slide 3'), findsOneWidget);
    expect(find.descendant(of: find.byType(LiveLyricsPane), matching: find.textContaining('Baris satu chorus')), findsOneWidget);
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(LiveLyricsPane), findsNothing);
    show.onTelemetry(rundownTelemetry(slide: 6));
    await tester.pumpAndSettle();
    await tester.tap(find.byWidgetPredicate((w) => w is MpButton && w.semanticLabel == 'Edit lyrics · slide 7'));
    await tester.pumpAndSettle();
    expect(find.text('Chorus · 2 · Slide 7'), findsOneWidget);
    show.onTelemetry(rundownTelemetry(slide: 2));
    await tester.pumpAndSettle();
    expect(find.text('Chorus · 2 · Slide 7'), findsOneWidget, reason: 'the editor stays on the chosen repeat');
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    show.viewed.value = 7;
    show.cueItem(7);
    final cue = show.cue.value;
    await tester.pumpAndSettle();
    expect(edit, findsNothing);
    expect(inMonitor('Lagu Pembuka'), findsOneWidget);
    expect(inMonitor('Lagu Kedua'), findsNothing);
    expect(find.text('Baris tiga chorus'), findsNothing, reason: 'a different card needs its own name');
    core.link.value = Link.lost;
    await tester.pumpAndSettle();
    expect(find.widgetWithText(Tag, 'Live'), findsNothing);
    expect(find.widgetWithText(Tag, 'Next'), findsNothing);
    expect(inMonitor('Last known cue'), findsOneWidget);
    await tester.tap(inMonitor('Emergency'));
    await tester.pumpAndSettle();
    expect(find.text('What’s wrong?'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.escape);
    core.link.value = Link.ok;
    await tester.pumpAndSettle();
    expect(inMonitor('Lagu Pembuka'), findsOneWidget);
    expect(show.viewed.value, 7);
    expect(show.cue.value, cue);
    expect(edits, isEmpty);
    expect(core.sent, isEmpty);
    await done(tester);
  });
  for (final lang in ['id', 'en']) {
    testWidgets('The finish estimate uses booth time, protects a pending edit and follows omissions ($lang)', (tester) async {
      await tester.runAsync(loadFonts);
      final id = lang == 'id';
      window(tester, id ? const Size(1366, 768) : const Size(1152, 720));
      final snapshot = sundayRundownSnapshot();
      final r = snapshot.rundowns.first..startMinute = 9 * 60..targetEndMinute = 10 * 60 + 30;
      r.segments[3].items.add(Item(id: 'sermon', placeholder: 'Sermon', durationSeconds: 240));
      for (final item in r.segments.expand((g) => g.items)) {
        if (!item.hasDurationSeconds()) {
          item.durationSeconds = switch (item.id) {
            'i3' => 1800, 'i6' || 'i7' => 180, _ => 0,
          };
        }
      }
      final core = FakeCore()..protocolMinor = 45;
      final show = ShowController(core)..onSnapshot(snapshot);
      Telemetry status() => rundownTelemetry(slide: 0)
        ..time = 193
        ..boothSecond = 36000
        ..segment = SegmentState(rundownId: r.id, segmentId: 'g3', itemId: 'i3', started: 10, itemStarted: 13);
      show.onTelemetry(status());
      await tester.pumpWidget(app(show, locale: Locale(lang)));
      await tester.pumpAndSettle();
      core.sent.clear();
      final label = id ? 'Selesai sekitar 10.37' : 'Est. finish 10.37';
      expect(find.text('10.00.00'), findsOneWidget);
      final estimate = ServiceTiming.from(show)!;
      expect(estimate.laterSegments, 3);
      expect(estimate.difference, 7 * 60);
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      // The strip and the open sheet.
      expect(find.text(id ? 'Terlambat 7 menit' : '7 min late'), findsNWidgets(2));
      expect(find.text(id ? 'Sisa 3 segmen' : '3 segments left'), findsOneWidget);
      await key(tester, LogicalKeyboardKey.space);
      expect(core.sent, isEmpty);
      await tester.tap(find.text(id ? 'Ubah perkiraan' : 'Update estimate'));
      await tester.pumpAndSettle();
      final other = status()..segment.itemStarted = 192;
      show.onTelemetry(other);
      await tester.pumpAndSettle();
      expect(find.textContaining(id ? 'Kartu tayang sudah berubah' : 'The live card changed'), findsOneWidget);
      await key(tester, LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(MpMenu), findsNothing);
      expect(core.sent, isEmpty);
      expect(await show.changeRun(estimate, SegmentControl_Action.CHANGE_ESTIMATE, seconds: 12), isFalse);
      window(tester, const Size(1024, 600));
      show.onTelemetry(status()..boothSecond = 19 * 3600 + 25 * 60);
      await tester.pumpAndSettle();
      final end = find.text(id ? 'Selesai sekitar 20.02' : 'Est. finish 20.02');
      final late = find.text(id ? 'Terlambat 572 menit' : '572 min late');
      expect(tester.renderObject<RenderParagraph>(end).didExceedMaxLines, isFalse);
      expect(tester.getRect(end).overlaps(tester.getRect(late)), isFalse);
      show.cueItem(flat(r).ids.indexOf('i6'));
      show.onTelemetry(status()..progress.skipped.addAll(['sermon', 'i6']));
      await tester.pumpAndSettle();
      expect(show.cue.value, isNull, reason: 'An omitted segment must disarm an earlier local cue');
      expect(ServiceTiming.from(show)?.difference, 0);
      expect(ServiceTiming.from(show)?.laterSegments, 1);
      expect(find.text(id ? 'Dilewati' : 'Skipped'), findsWidgets);
      final night = r.deepCopy()..revision = Int64(2)..startMinute = 23 * 60..targetEndMinute = 30;
      show.onEvent(Event(rundownChanged: RundownChanged(id: night.id, rundown: night, revision: night.revision)));
      show.onTelemetry(status()..boothSecond = 0);
      expect(ServiceTiming.from(show)?.difference, 7 * 60);
      show.onTelemetry(status()..boothSecond = 23 * 3600 + 59 * 60);
      expect(ServiceTiming.from(show)?.difference, 6 * 60);
      await tester.pumpAndSettle();
      final nextDay = find.text(id ? 'Selesai sekitar 00.36 +1' : 'Est. finish 00.36 +1');
      expect(tester.renderObject<RenderParagraph>(nextDay).didExceedMaxLines, isFalse);
      core.link.value = Link.lost;
      await tester.pumpAndSettle();
      expect(ServiceTiming.from(show), isNull);
      expect(tester.takeException(), isNull);
      await done(tester);
    });
  }

  testWidgets('End video shows the exact next card and does not cross a sermon on Space', (tester) async {
    final state = rundownTelemetry(slide: 0, id: 'clip', item: 'i2')
      ..time = 20..boothSecond = 7000..deckBoundary = true
      ..segment = SegmentState(rundownId: 'r1', segmentId: 'g2', itemId: 'i2', started: 8, itemStarted: 8);
    final (show, core, _) = await live(tester, state, fake: FakeCore()..protocolMinor = 45);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Service timing'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Skip playing video…'));
    await tester.pumpAndSettle();
    expect(find.text('Cue for Space'), findsNothing);
    await key(tester, LogicalKeyboardKey.space);
    expect(core.sent, isEmpty);
    final take = find.descendant(of: find.byType(MpMenu), matching: find.text('Show ${songA().name} now'));
    await tester.tap(take);
    await tester.pumpAndSettle();
    expect(core.sent.single.goItemId, 'i3');
    expect(show.air.value.presentationId, 'clip');
    await done(tester);
  });

  testWidgets('New rundown suggests a free Sunday, counts every card and keeps an explicit second service', (tester) async {
    window(tester, const Size(1366, 768));
    final core = _DelayedSaveCore()..protocolMinor = 42;
    final data = sundayRundownSnapshot();
    final date = nextSunday();
    final day = DateTime.parse(date);
    String shown(DateTime value) => "${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}";
    data.rundowns.first..date = date..startMinute = 480;
    final sections = data.templates.first.segments;
    sections.first.items.add(sections[1].items.removeAt(0));
    final show = ShowController(core)..onSnapshot(data)..onTelemetry(rundownTelemetry(slide: 2));
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    core.sent.clear();
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add rundown').first);
    await tester.pumpAndSettle();
    Finder field(String name) => find.byWidgetPredicate((w) => w is MpTextField && w.name == name);
    final dateField = field('Date (dd/mm/yyyy)');
    expect(tester.widget<MpTextField>(dateField).controller.text, shown(DateTime(day.year, day.month, day.day + 7)));
    expect(find.text('6 segments · 2 cards'), findsNWidgets(2));
    await tester.enterText(dateField, shown(day));
    await tester.pumpAndSettle();
    expect(find.text('A rundown already uses this name and date. Change one of them.'), findsOneWidget);
    final times = find.text('Service times (optional)');
    await tester.tap(times);
    await tester.pumpAndSettle();
    await tester.enterText(field('Start time'), '19:00');
    await tester.enterText(field('End time'), '20:30');
    await tester.pumpAndSettle();
    expect(find.text('A rundown already uses this name and date. Change one of them.'), findsNothing);
    await tester.tap(times);
    await tester.pumpAndSettle();
    expect(field('Start time'), findsNothing);
    expect(find.text('19:00–20:30'), findsOneWidget);
    await tester.tap(find.text('Create rundown'));
    await tester.pump();
    final created = core.edit!.create_5;
    expect((created.date, created.startMinute, created.targetEndMinute), (date, 1140, 1230));
    final saved = data.rundowns.first.deepCopy()
      ..id = 'night'..startMinute = created.startMinute..targetEndMinute = created.targetEndMinute;
    show.onEvent(Event(rundownChanged: RundownChanged(id: saved.id, revision: saved.revision, rundown: saved)));
    core.saved.complete(Response(done: Done(id: saved.id, revision: saved.revision)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Service details'));
    await tester.pumpAndSettle();
    expect(tester.widget<MpTextField>(field('Start time')).controller.text, '19:00');
    expect(tester.widget<MpTextField>(field('End time')).controller.text, '20:30');
    await key(tester, LogicalKeyboardKey.escape);
    expect(show.liveItem, isNotNull);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('A new service keeps its own ID across a lost reply and opens the confirmed rundown', (tester) async {
    final (show, core, _) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 46);
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add rundown').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byWidgetPredicate((w) => w is MpTextField && w.name == 'Service name'), 'Baptism');
    await tester.pumpAndSettle();
    final writes = <EditRundown>[];
    core.answer = (r) {
      if (!r.hasEditRundown()) return null;
      writes.add(r.editRundown);
      core.link.value = Link.lost;
      throw CoreError(ErrorCode.ERROR_CODE_CORE_UNAVAILABLE, 'connection closed');
    };
    await tester.tap(find.text('Create rundown'));
    await tester.pump();
    expect(writes.single.id, isNotEmpty);
    expect(writes.single.baseRevision, Int64.ZERO);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.text('Reconnect to save. Your draft is still here.'), findsOneWidget);
    final doc = Rundown(id: writes.single.id, name: 'Baptism', date: writes.single.create_5.date,
        revision: Int64.ONE, templateId: 't1', segments: [Segment(id: 'b', name: 'Baptism songs')]);
    show.onEvent(Event(rundownChanged: RundownChanged(id: doc.id, rundown: doc, revision: doc.revision)));
    await tester.pump();
    core.link.value = Link.ok;
    await tester.pumpAndSettle();
    expect(find.text('Create rundown'), findsNothing);
    expect(find.text('connection closed'), findsNothing);
    expect(tester.widget<Storyboard>(find.byType(Storyboard)).view.plan.id, doc.id);
    expect(writes, hasLength(1));
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Edit and Live count a timed Stage note from a template and ignore untimed reminders', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 47);
    final plan = show.lib.value.rundown('r1')!.deepCopy();
    for (final item in plan.segments.expand((group) => group.items)) {
      item.durationSeconds = 60;
    }
    plan.segments[3].items.addAll([
      Item(id: 'timed', stageNote: 'Prayer', durationSeconds: 90, level: ItemLevel.ITEM_LEVEL_TEMPLATE),
      Item(id: 'reminder', stageNote: 'Stand by', level: ItemLevel.ITEM_LEVEL_TEMPLATE),
    ]);
    show.onEvent(Event(rundownChanged: RundownChanged(id: plan.id, rundown: plan)));
    show.onTelemetry(rundownTelemetry(slide: 0)
      ..boothSecond = 36000..time = 10
      ..segment = SegmentState(rundownId: plan.id, segmentId: 'g3', itemId: 'i3', started: 10, itemStarted: 10));
    final estimate = ServiceTiming.from(show)!;
    expect((estimate.missing, estimate.remaining), (0, 390));
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Service details'));
    await tester.pumpAndSettle();
    expect(find.text('8:30'), findsOneWidget);
    await tester.tap(find.text('Planned card durations'));
    await tester.pumpAndSettle();
    expect(find.text('1:30'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.escape);
    expect(core.sent, isEmpty);
    expect(edits, isEmpty);
    await done(tester);
  });

  testWidgets('Details resolve each simultaneous change without discarding the other fields', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 47);
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Service details'));
    await tester.pumpAndSettle();
    Finder field(String name) => find.byWidgetPredicate((w) => w is MpTextField && w.name == name);
    await tester.enterText(field('Service name'), 'My title');
    await tester.tap(find.text('Planned card durations'));
    await tester.pumpAndSettle();
    await tester.enterText(field('Planned card durations · Bacaan Alkitab'), '3:45');
    final latest = show.lib.value.rundown('r1')!.deepCopy()..name = 'From myPlan'..revision += Int64.ONE;
    latest.segments[2].items[1].durationSeconds = 540;
    show.onEvent(Event(rundownChanged: RundownChanged(id: latest.id, revision: latest.revision, rundown: latest)));
    await tester.pumpAndSettle();
    expect(find.text('Use saved value'), findsOneWidget);
    expect(tester.widget<MpButton>(find.widgetWithText(MpButton, 'Save changes')).onPressed, isNull);
    await tester.tap(find.text('Use saved value'));
    await tester.pumpAndSettle();
    expect(tester.widget<MpTextField>(field('Service name')).controller.text, 'From myPlan');
    expect(find.text('9:00'), findsOneWidget);
    await tester.tap(find.text('Keep my draft'));
    await tester.pumpAndSettle();
    expect(edits, isEmpty);
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(edits.single.replace.name, 'From myPlan');
    expect(edits.single.replace.segments[2].items[1].durationSeconds, 225);
    expect(edits.single.baseRevision, latest.revision);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('A removed card keeps its own duration draft until restored or explicitly discarded', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 47);
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    Future<void> click(String label) async {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    await click('Service details');
    Finder field(String name) => find.byWidgetPredicate((w) => w is MpTextField && w.name == name);
    await tester.enterText(field('Service name'), 'Retain this');
    await click('Planned card durations');
    final duration = field('Planned card durations · Bacaan Alkitab');
    await tester.enterText(duration, '3:45');
    final doc = show.lib.value.rundown('r1')!.deepCopy();
    final removed = doc.segments[2].items[1];
    Future<void> publish() async {
      doc.revision += Int64.ONE;
      show.onEvent(Event(rundownChanged: RundownChanged(id: doc.id, revision: doc.revision, rundown: doc.deepCopy())));
      await tester.pumpAndSettle();
    }
    doc.segments[2].items.removeAt(1);
    await publish();
    expect(find.textContaining('“Bacaan Alkitab” to 3:45'), findsOneWidget);
    expect(tester.widget<MpButton>(find.widgetWithText(MpButton, 'Save changes')).onPressed, isNull);
    doc.segments[2].items.add(removed);
    await publish();
    expect(find.text('Discard this duration'), findsNothing);
    expect(tester.widget<MpTextField>(duration).controller.text, '3:45');
    doc.segments[2].items.removeLast();
    await publish();
    await click('Discard this duration');
    expect(edits, isEmpty);
    await click('Save changes');
    expect(edits.single.replace.name, 'Retain this');
    expect(edits.single.replace.segments[2].items, doc.segments[2].items);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('A duration draft survives a myPlan rename and Enter confirms the exact saved value', (tester) async {
    final (show, core, _) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 46);
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Service details'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Planned card durations'));
    await tester.pumpAndSettle();
    final duration = find.byWidgetPredicate((w) => w is MpTextField && w.name == 'Planned card durations · Bacaan Alkitab');
    await tester.enterText(duration, '3:75');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(tester.widget<MpTextField>(duration).focusNode.hasFocus, isTrue);
    await tester.enterText(duration, '3:45');
    void change(Rundown rd) => show.onEvent(Event(rundownChanged: RundownChanged(
      id: rd.id, rundown: rd, revision: rd.revision,
    )));
    final latest = show.lib.value.rundown('r1')!.deepCopy()..name = 'New myPlan title'..revision = Int64(2);
    change(latest);
    await tester.pump();
    final saved = <Rundown>[];
    core.answer = (r) {
      if (!r.hasEditRundown()) return null;
      final next = r.editRundown.replace.deepCopy()..revision = Int64(3);
      saved.add(next);
      change(next);
      throw CoreError(ErrorCode.ERROR_CODE_CORE_UNAVAILABLE, 'connection closed');
    };
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(saved.single.name, latest.name);
    expect(saved.single.segments.expand((g) => g.items).singleWhere((i) => i.id == 'i4').durationSeconds, 225);
    expect(find.text('Save changes'), findsNothing);
    expect(find.text('connection closed'), findsNothing);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('First rundown opens Edit even when the creation event precedes the save reply', (tester) async {
    await tester.runAsync(loadFonts);
    window(tester, const Size(1366, 768));
    final core = _DelayedSaveCore()..protocolMinor = 26;
    final show = ShowController(core)..onSnapshot(Snapshot())..onTelemetry(Telemetry());
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    Future<void> tap(String label) async {
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }
    Future<void> fill(String name, String value) async {
      await tester.enterText(find.byWidgetPredicate((w) => w is MpTextField && w.name == name), value);
      await tester.pump();
    }

    expect(find.text('Prepare your first service'), findsOneWidget);
    expect(find.byType(ServiceSessionButton), findsNothing);
    await tap('Add rundown');
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(core.edit, isNull);
    // Enter on a web button dispatches ButtonActivateIntent.
    Actions.invoke(tester.element(find.text('Add rundown').last), const ButtonActivateIntent());
    await tester.pumpAndSettle();
    final first = tester.widget<MpTextField>(find.byWidgetPredicate((w) => w is MpTextField && w.name == 'First segment'));
    expect(first.hint, 'New segment');
    await fill('Service name', 'Night service');
    await tap('Service times (optional)');
    await fill('Start time', '23:15');
    await fill('End time', '00:30');
    expect(find.text('Service length · 1 h 15 min'), findsOneWidget);
    expect(find.textContaining('following day'), findsOneWidget);
    // Save is still pending. The confirmation indicator continues to animate.
    await tester.tap(find.text('Create rundown').last);
    await tester.pump(const Duration(milliseconds: 150));
    final next = core.edit!.replace.deepCopy()..id = 'night'..revision = Int64.ONE;
    expect(next.segments.single.name, first.hint);
    next.segments.single.id = 'g';
    expect(rundownSchedule(next), endsWith('23:15–00:30 (+1)'));
    show.onEvent(Event(rundownChanged: RundownChanged(id: next.id, revision: next.revision, rundown: next)));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Create rundown'), findsOneWidget, reason: 'keep the sheet until save is confirmed');
    expect(find.text('A rundown already uses this name and date. Change one of them.'), findsNothing);
    core.saved.complete(Response(done: Done(id: next.id, revision: next.revision)));
    await tester.pumpAndSettle();
    expect(find.byType(Storyboard), findsOneWidget);
    expect(find.text('New segment'), findsWidgets);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Restored position does not put a countdown or the saved card on air', (tester) async {
    final (show, core, _) = await live(tester, rundownTelemetry(id: ''), fake: FakeCore()..protocolMinor = 30);
    final plan = show.lib.value.rundown('r1')!.deepCopy();
    plan.segments[2].media = SegmentMedia(countdown: SegmentCountdown(seconds: 900));
    await show.editRundown(plan);
    await tester.pumpAndSettle();
    expect(show.place, isNotNull);
    expect(show.liveItem, isNull);
    expect(find.text('Countdown 15:00'), findsOneWidget);
    expect(find.text('Start countdown'), findsNothing);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('File sync keeps the rundown open and reserves only the chosen placeholder', (tester) async {
    await tester.runAsync(loadFonts);
    final (show, core, edits) = await live(tester, rundownTelemetry(id: '', item: '', done: const []),
        fake: FakeCore()..protocolMinor = 68);
    window(tester, const Size(1366, 768));
    final plan = show.lib.value.rundown('r1')!.deepCopy()..revision += Int64.ONE;
    final card = plan.segments[2].items[1]
      ..placeholder = 'Khotbah'
      ..libraryCategory = 'PPT'
      ..operatorNote = 'Check microphone';
    show.onEvent(Event(rundownChanged: RundownChanged(id: plan.id, revision: plan.revision, rundown: plan)));
    show.viewed.value = 6;
    final previous = core.answer;
    var bytes = 100;
    core.answer = (r) => r.hasGetPlanSync() ? Response(planSync: PlanSync(connected: true, files: [
      PlanTransfer(documentId: plan.id, itemId: card.id, id: 'pdf', version: 'v1', name: 'Bahan.pdf',
          bytes: 200, transferred: bytes, active: true, selected: true, count: 1),
      PlanTransfer(name: 'Poster.png', outgoing: true, bytes: 100, transferred: 25, active: true, count: 1),
    ])) : previous?.call(r);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('To booth · 50%'), findsWidgets);
    show.cueItem(6);
    expect(core.sent, isEmpty);
    final menu = find.byWidgetPredicate((w) => w is MpButton && w.semanticLabel == 'File sync · 2');
    await tester.tap(menu);
    await tester.pumpAndSettle();
    expect(find.textContaining('To myPlan · 25%'), findsOneWidget);
    bytes = 160;
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.textContaining('To booth · 80%'), findsWidgets);
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Poster.png'), findsNothing);
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(MpMenu), matching: find.text('Bahan.pdf')));
    await tester.pumpAndSettle();
    expect(find.byType(EditInspector), findsOneWidget);
    expect(find.text('Check microphone'), findsWidgets);
    final view = tester.widget<Storyboard>(find.byType(Storyboard)).view;
    expect(view.editableCards, isNot(contains(card.id)));
    expect(view.editableCards, contains(plan.segments[2].items.first.id));
    await view.plan.remove(6);
    expect(show.note.value?.note, Note.fileSyncReserved);
    expect(edits, isEmpty);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('A Canva transfer occupies the right card and cannot be cued before the verified deck arrives', (tester) async {
    const id = 'canva-p0123456789abcdef0123456789abcdef';
    Telemetry status(int percent, {bool failed = false}) => rundownTelemetry(id: '', item: '', done: const [])
      ..canvaSync = CanvaSync(presentationId: id, busy: !failed, transferPercent: percent, error: failed ? 'Canva: transfer' : '');
    final (show, core, _) = await live(tester, status(46), fake: FakeCore()..protocolMinor = 56);
    final plan = show.lib.value.rundown('r1')!.deepCopy()..revision += Int64.ONE;
    final card = plan.segments[2].items[1]
      ..presentation = PresentationItem(name: 'Khotbah', presentationId: id)
      ..libraryCategory = 'PPT';
    show.onEvent(Event(rundownChanged: RundownChanged(id: plan.id, revision: plan.revision, rundown: plan)));
    show.viewed.value = 6;
    await tester.pumpAndSettle();
    expect(find.text('Syncing · 46%'), findsOneWidget);
    expect(show.canPlayCard(show.playlist!.items[6]), isFalse);
    show.cueItem(6);
    expect(core.sent, isEmpty);
    show.onTelemetry(status(46, failed: true));
    await tester.pumpAndSettle();
    expect(find.textContaining('will retry automatically'), findsOneWidget);
    show.onTelemetry(status(82));
    await tester.pumpAndSettle();
    expect(find.text('Syncing · 82%'), findsOneWidget);
    show.onEvent(Event(presentationChanged: PresentationChanged(id: id, revision: Int64.ONE,
        summary: PresentationSummary(id: id, revision: Int64.ONE, name: card.presentation.name, library: 'PPT', slides: 37))));
    await tester.pumpAndSettle();
    expect(show.canPlayCard(show.playlist!.items[6]), isTrue);
    expect(find.textContaining('Syncing'), findsNothing);
    await done(tester);
  });

  testWidgets('Edit saves a Stage timer on each segment without starting Live or changing the audience clock', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(id: '', item: '', done: const []),
        fake: FakeCore()..protocolMinor = 56);
    final plan = show.lib.value.rundown('r1')!.deepCopy();
    plan.segments[2].media = SegmentMedia(countdown: SegmentCountdown(seconds: 900), musicTracks: ['worship.wav']);
    show.onEvent(Event(rundownChanged: RundownChanged(id: plan.id, revision: plan.revision, rundown: plan)));
    show.viewed.value = null;
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    await editBoard(tester, pictures: false);
    await tester.pumpAndSettle();
    Finder action(String name) => find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel?.startsWith('Stage timer · ') == true &&
        w.semanticLabel!.endsWith(', $name'));
    final field = find.byWidgetPredicate((w) => w is MpTextField && w.name == 'Minutes or mm:ss');
    Future<void> press(Finder target) async {
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }
    // A segment without a timer offers it in its menu, not in the heading.
    Future<void> fromMenu(String name) async {
      await press(find.byWidgetPredicate((w) => w is MpButton && w.semanticLabel == 'Actions for $name'));
      await press(find.text('Set Stage timer'));
    }
    final pw = action('Praise & Worship');
    expect(pw, findsNothing);
    expect(find.textContaining('Stage timer'), findsNothing);
    await fromMenu('Praise & Worship');
    expect(tester.widget<MpTextField>(field).focusNode.hasFocus, isTrue);
    await tester.enterText(field, '0');
    await tester.pump();
    expect(tester.widget<MpButton>(find.widgetWithText(MpButton, 'Save timer')).onPressed, isNull);
    await tester.enterText(field, '30');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    final media = edits.single.replace.segments[2].media;
    expect(media.stageTimerSeconds, 1800);
    expect(media.countdown.seconds, 900);
    expect(media.musicTracks.single, 'worship.wav');
    expect(edits.single.hasApplyCountdown(), isFalse);
    expect(find.text('Stage timer · 30:00'), findsOneWidget);
    expect(pw, findsOneWidget);
    await fromMenu('Firman');
    await tester.enterText(field, '40:00');
    await tester.pump();
    await press(find.text('Save timer'));
    expect(edits.last.replace.segments[3].media.stageTimerSeconds, 2400);
    expect(edits.last.replace.segments[2].media.stageTimerSeconds, 1800);
    await press(action('Firman'));
    expect(tester.widget<MpTextField>(field).controller.text, '40:00');
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(field, findsNothing);
    expect(edits, hasLength(2));
    await press(pw);
    await press(find.text('Remove timer'));
    final updated = edits.last.replace.segments[2].media;
    expect(updated.hasStageTimerSeconds(), isFalse);
    expect(updated.countdown.seconds, 900);
    expect(core.sent, isEmpty);
    expect(show.stageTimer.value, isNull);
    await done(tester);
  });

  testWidgets('The segment window keeps the running service in reach and waits while Live is in view', (tester) async {
    final (_, core, _) = await live(tester, rundownTelemetry(slide: 1), fake: FakeCore()..protocolMinor = 84);
    Future<void> press(LogicalKeyboardKey k) async { await key(tester, k); await tester.pumpAndSettle(); }
    List<String?> shown() => tester.widgetList<Text>(find.descendant(of: find.byType(SegmentEditor), matching: find.byType(Text)))
        .map((w) => w.data).toList();
    await press(LogicalKeyboardKey.f12);
    await editBoard(tester, pictures: false);
    await tester.tap(find.byWidgetPredicate((w) => w is MpButton && w.semanticLabel == 'Music, background & countdown, Opening'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(SegmentEditor), matching: find.text('Countdown')));
    await tester.pumpAndSettle();
    final before = shown();

    await press(LogicalKeyboardKey.f8);
    expect(core.sent, hasLength(1), reason: 'F8 shows the next slide');
    await tester.tap(find.text('Clear all'));
    await tester.pumpAndSettle();
    expect(core.sent, hasLength(2), reason: 'the strip stays in reach');
    expect(find.byType(SegmentEditor), findsOneWidget);

    await press(LogicalKeyboardKey.f12);
    expect(find.byType(SegmentEditor), findsNothing, reason: 'Live is in view');
    await press(LogicalKeyboardKey.space);
    expect(core.sent, hasLength(3), reason: 'Live has its keys');
    await press(LogicalKeyboardKey.f12);
    expect(shown(), before);
    await press(LogicalKeyboardKey.escape);
    expect(find.byType(SegmentEditor, skipOffstage: false), findsNothing);
    await done(tester);
  });

  testWidgets('Segment headings expose only active settings and open their own panel before a card is selected', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(id: '', item: '', done: const []), fake: FakeCore()..protocolMinor = 31);
    final plan = show.lib.value.rundown('r1')!.deepCopy()..revision += Int64.ONE;
    plan.segments.first.media = SegmentMedia(advance: false, seconds: 13);
    plan.segments[2].media = SegmentMedia(
      advance: true, seconds: 8, repeat: true, countdown: SegmentCountdown(seconds: 900),
      musicTracks: [r'D:\Audio\Intro.mp3', '/music/Outro.mp3'], musicVolumePercent: 35,
    );
    show.onEvent(Event(rundownChanged: RundownChanged(id: plan.id, revision: plan.revision, rundown: plan)));
    show.viewed.value = null;
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    await editBoard(tester, pictures: false);
    await tester.pumpAndSettle();
    Finder action(String label) => find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, label));
    Finder section(String text) => find.descendant(of: find.byType(Storyboard), matching: find.text(text));
    Future<void> open(Finder target, {bool editor = true}) async {
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
      expect(find.byType(SegmentEditor), editor ? findsOneWidget : findsNothing);
    }
    Future<void> dismiss() async {
      await key(tester, LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(SegmentEditor), findsNothing);
    }

    expect(section('Music, background & countdown').hitTestable(), findsNothing);
    expect(find.byWidgetPredicate((w) => w is MpButton && w.icon == MpIcons.segmentMedia &&
        w.tooltip?.startsWith('Music, background & countdown. Opens the settings of “') == true), findsNWidgets(6));
    final shortcut = find.byWidgetPredicate((w) => w is MpButton && w.semanticLabel == 'Music, background & countdown, Opening');
    final add = find.byWidgetPredicate((w) => w is MpButton && w.semanticLabel == 'Add to Opening');
    expect(shortcut.hitTestable(), findsOneWidget);
    final button = find.descendant(of: shortcut, matching: find.byType(MpIcon));
    final focus = Focus.of(tester.element(button));
    final menu = find.byWidgetPredicate((w) => w is MpButton && w.semanticLabel == 'Actions for Opening');
    // Every segment keeps its actions in the same place, empty or filled and however long its name is.
    Finder named(String label) => find.byWidgetPredicate((w) => w is MpButton && w.semanticLabel == label);
    for (final name in ['Pre-service', 'Praise & Worship', 'Firman']) {
      expect(tester.getRect(named('Actions for $name')).right, tester.getRect(menu).right, reason: name);
      expect(tester.getRect(named('Music, background & countdown, $name')).right, tester.getRect(shortcut).right, reason: name);
    }
    await open(menu, editor: false);
    await tester.tap(section('Music, background & countdown').last);
    await tester.pumpAndSettle();
    expect(find.byType(SegmentEditor), findsOneWidget);
    await dismiss();
    Focus.of(tester.element(find.descendant(of: add, matching: find.byType(MpIcon)))).requestFocus();
    await tester.pumpAndSettle();
    await key(tester, LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(focus.hasPrimaryFocus, isTrue);
    expect(shortcut.hitTestable(), findsOneWidget);
    expect(find.bySemanticsLabel('Music, background & countdown, Opening'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(SegmentEditor), findsOneWidget);
    await dismiss();
    expect(focus.hasPrimaryFocus, isTrue);
    expect(find.textContaining('13 s'), findsNothing);
    expect(section('Play automatically · 8 s · Repeating'), findsOneWidget);
    expect(find.text('8 s per slide'), findsNothing);
    final firman = find.byWidgetPredicate((w) => w is MpButton && w.semanticLabel == 'Music, background & countdown, Firman');
    await open(firman);
    expect(find.text('Play automatically'), findsNothing, reason: 'an empty segment starts with its music');
    await tester.tap(find.text('Slide & card timing'));
    await tester.pumpAndSettle();
    expect(find.text('Play automatically'), findsOneWidget);
    expect(find.text('Seconds per slide'), findsNothing);
    await dismiss();
    final timer = section('Countdown 15:00');
    final origin = Focus.of(tester.element(timer));
    origin.requestFocus();
    await tester.pumpAndSettle();
    await key(tester, LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Show countdown'), findsOneWidget);
    expect(find.text('Hide countdown'), findsNothing);
    await tester.tap(find.text('At zero'));
    await tester.pumpAndSettle();
    expect(find.text('Hide countdown'), findsOneWidget);
    await dismiss();
    expect(origin.hasPrimaryFocus, isTrue);

    await open(section('Music · 2 tracks'));
    expect(find.text('The music continues when you change cards in this segment'), findsOneWidget);
    expect(find.text('Intro.mp3'), findsOneWidget);
    await tester.tap(action('Actions for Intro.mp3'));
    await tester.pumpAndSettle();
    expect(find.text('Move Intro.mp3 up'), findsNothing);
    await tester.tap(find.text('Move Intro.mp3 down'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Outro.mp3')).dy, lessThan(tester.getTopLeft(find.text('Intro.mp3')).dy));
    await tester.tap(find.text('Cancel').last);
    await tester.pumpAndSettle();
    expect(find.text('Discard segment changes?'), findsOneWidget);
    await tester.tap(find.text('Discard changes'));
    await tester.pumpAndSettle();
    expect(find.byType(SegmentEditor), findsNothing);
    expect(edits, isEmpty);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('The live segment title follows booth time and sound while browsing. Preview clicks cannot cue', (tester) async {
    final media = SegmentMedia(advance: true, seconds: 10, countdown: SegmentCountdown(seconds: 900),
      musicTracks: [r'D:\Music\A.mp3', '/music/B.mp3'], musicVolumePercent: 45);
    final segment = SegmentState(
      rundownId: 'r1', segmentId: 'g3', itemId: 'i3', started: 12, media: media,
      countdownVisible: true, countdown: TimerState(remaining: 285, running: true),
      advancing: true, musicActive: true, trackIndex: 1,
    );
    final (show, core, _) = await live(tester, rundownTelemetry(slide: 0)..segment = segment.deepCopy(),
      fake: FakeCore()..protocolMinor = 31);
    final r = show.lib.value.rundown('r1')!.deepCopy()..revision += Int64.ONE;
    r.segments[2].media = media.deepCopy();
    show.onEvent(Event(rundownChanged: RundownChanged(id: r.id, revision: r.revision, rundown: r)));
    show.viewed.value = show.playlist!.items.lastIndexWhere((i) => i.hasPresentation());
    Future<void> update() async {
      show.onTelemetry(rundownTelemetry(slide: 0)..segment = segment.deepCopy());
      await tester.pumpAndSettle();
    }
    await update();
    expect(find.text('04:45'), findsOneWidget);
    expect(find.text('Loading music…'), findsOneWidget);
    expect(find.text('Music playing'), findsNothing);
    segment.musicReady = true;
    await update();
    final music = find.text('Music playing · 2/2');
    final pointer = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await pointer.addPointer(location: Offset.zero);
    await pointer.moveTo(tester.getCenter(music));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(find.byType(SegmentPeek), findsOneWidget);
    expect(tester.getRect(find.byType(SegmentPeek)).overlaps(tester.getRect(find.text('04:45'))), isFalse);
    expect(find.text('B.mp3'), findsOneWidget);
    expect(find.textContaining('Volume 45%'), findsOneWidget);
    final card = tester.getCenter(find.byType(SegmentPeek));
    await pointer.moveTo(card);
    await pointer.down(card);
    await pointer.up();
    await pointer.removePointer();
    await tester.pumpAndSettle();
    expect(find.byType(SegmentPeek), findsNothing);
    expect(core.sent, isEmpty);
    await tester.tap(find.text('Segment controls'));
    await tester.pumpAndSettle();
    expect(find.text('Track 2 of 2 · B.mp3'), findsOneWidget);
    segment.trackIndex = 0;
    await update();
    expect(find.text('Music playing · 1/2'), findsOneWidget);
    expect(find.text('Track 1 of 2 · A.mp3'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Track 1 of 2 · A.mp3'), findsNothing);
    segment..musicPaused = true..paused = true;
    segment.countdown..remaining = 284..running = false;
    await update();
    expect(find.text('04:44'), findsOneWidget);
    expect(find.text('Music paused for video'), findsOneWidget);
    expect(find.text('Slide changes paused'), findsOneWidget);
    segment..musicPaused = false..musicActive = false..paused = false..advancing = false;
    await update();
    expect(find.text('Music stopped'), findsOneWidget);
    expect(find.text('Waiting for operator'), findsOneWidget);
    segment..musicFailed = true..countdownVisible = false..clearCountdown();
    await update();
    expect(find.text('Music unavailable'), findsOneWidget);
    expect(find.text('04:44'), findsNothing);
    segment..musicFailed = false..musicActive = true..countdownVisible = true
      ..countdown = TimerState(remaining: 281, running: true);
    segment.media.musicVolumePercent = 0;
    await update();
    expect(find.text('Music muted'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    expect(find.text('04:41'), findsOneWidget);
    segment.countdown.remaining = 280;
    await update();
    expect(find.text('04:40'), findsOneWidget);
    core.link.value = Link.lost;
    await tester.pumpAndSettle();
    expect(find.text('04:40'), findsNothing);
    expect(find.text('Music playing'), findsNothing);
    expect(core.sent, isEmpty);
    expect(tester.takeException(), isNull);
    await done(tester);
  });

  testWidgets('Live segment controls stay in place while video pauses the music', (tester) async {
    await tester.runAsync(loadFonts);
    final media = SegmentMedia(advance: true, repeat: true, seconds: 7,
      countdown: SegmentCountdown(seconds: 900), musicTracks: ['music.wav']);
    final segment = SegmentState(rundownId: 'r1', segmentId: 'g3', itemId: 'i3', started: 10, media: media,
      countdownVisible: true, countdown: TimerState(remaining: 900, running: true),
      advancing: true, musicActive: true, musicReady: true);
    Telemetry snapshot() => rundownTelemetry(slide: 0)..segment = segment.deepCopy();
    final (show, core, _) = await live(tester, snapshot(), fake: FakeCore()..protocolMinor = 38,
      locale: const Locale('id'));
    window(tester, const Size(1366, 768));
    final copy = show.lib.value.rundown('r1')!.deepCopy()..revision += Int64.ONE;
    copy.segments[2].media = media.deepCopy();
    show.onEvent(Event(rundownChanged: RundownChanged(id: copy.id, revision: copy.revision, rundown: copy)));
    await tester.pumpAndSettle();
    Rect control(String text) => tester.getRect(find.widgetWithText(MpButton, text));
    final pause = control('Jeda pergantian slide');
    final menu = control('Kontrol segmen');
    final status = tester.getTopLeft(find.text('Musik diputar')).dy;
    segment..paused = true..advancing = false..musicPaused = true;
    show.onTelemetry(snapshot());
    await tester.pumpAndSettle();
    expect(control('Lanjutkan pergantian slide'), pause);
    expect(control('Kontrol segmen'), menu);
    expect(tester.getTopLeft(find.text('Musik dijeda')).dy, status);
    expect(find.bySemanticsLabel(RegExp('Musik dijeda selama video')), findsWidgets);
    expect(tester.takeException(), isNull);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Slide interval and Repeat segment follow automatic playback without blocking other changes', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 1, item: 'i3'),
      fake: FakeCore()..protocolMinor = 30);
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    Future<void> open() async {
      final board = tester.widget<Storyboard>(find.byType(Storyboard));
      board.view.openSegmentMedia(show.lib.value.rundown('r1')!.segments[2], part: SegmentPart.sequence);
      await tester.pumpAndSettle();
    }
    Future<void> click(String label) async {
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }
    final field = find.byWidgetPredicate((w) => w is MpTextField && w.name == 'Seconds per slide');
    final input = find.descendant(of: field, matching: find.byType(EditableText));
    final loop = find.byWidgetPredicate((w) => w is MpSwitch && w.label == 'Repeat segment');
    void collapsed() {
      expect(field, findsNothing);
      expect(loop, findsNothing);
      expect(find.text('In Live, press Space to show the next slide or picture'), findsOneWidget);
      expect(find.text('Enter a whole number from 1 to 86,400 seconds'), findsNothing);
    }
    await open();
    collapsed();
    await click('Play automatically');
    expect(find.text('In Live, press Space to show the next slide or picture'), findsNothing);
    expect(tester.widget<MpTextField>(field).controller.text, '10');
    await tester.enterText(input, '0');
    await tester.pumpAndSettle();
    expect(find.text('Enter a whole number from 1 to 86,400 seconds'), findsWidgets);
    await click('Play automatically');
    collapsed();
    await click('Play automatically');
    await tester.enterText(input, '7');
    await tester.pumpAndSettle();
    await click('Repeat segment');
    await click('Play automatically');
    collapsed();
    await click('Play automatically');
    expect(tester.widget<MpTextField>(field).controller.text, '7');
    expect(tester.widget<MpSwitch>(loop).value, isTrue);
    await click('Save segment');
    SegmentMedia saved() => edits.last.replace.segments[2].media;
    expect(saved().advance, isTrue);
    expect(saved().repeat, isTrue);
    expect(saved().seconds, 7);
    await open();
    await tester.enterText(input, '0');
    await tester.pumpAndSettle();
    expect(find.text('Enter a whole number from 1 to 86,400 seconds'), findsWidgets);
    await click('Play automatically');
    collapsed();
    await click('Save segment');
    expect(saved().hasAdvance(), isTrue);
    expect(saved().advance, isFalse);
    expect(saved().repeat, isFalse);
    expect(saved().seconds, 7);
    await open();
    collapsed();
    await click('Play automatically');
    expect(tester.widget<MpTextField>(field).controller.text, '7');
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Segment art browses pictures, recovers the library and keeps per-screen placements in the draft', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0),
        fake: FakeCore()..protocolMinor = 81);
    final bytes = File('test/fixtures/media-poster.jpg').readAsBytesSync();
    final original = core.answer;
    var requests = 0;
    final posters = <String>{};
    core.answer = (r) {
      if (r.hasListMedia()) {
        if (++requests == 1) throw CoreError(ErrorCode.ERROR_CODE_CORE_UNAVAILABLE, 'offline');
        return Response(mediaShelf: MediaShelf(assets: [
          MediaAsset(path: 'removed.png', name: 'Old logo', missing: true),
          MediaAsset(path: 'church.png', name: 'Church logo', collection: 'Graphics'),
          MediaAsset(path: r'C:\Archive\mark.png', name: 'Mark'),
          MediaAsset(path: '/today/mark.png', name: 'Mark'),
          MediaAsset(path: 'motion.mp4', name: 'Opening film', video: true),
        ]));
      }
      if (r.hasMediaPoster()) {
        posters.add(r.mediaPoster.path);
        return Response(mediaPoster: MediaPoster(jpeg: bytes, width: 320, height: 180));
      }
      return original?.call(r);
    };
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    final board = tester.widget<Storyboard>(find.byType(Storyboard));
    requests = 0;
    board.view.openSegmentMedia(show.lib.value.rundown('r1')!.segments[2], part: SegmentPart.logo);
    await tester.pumpAndSettle();
    Future<void> press(Finder target) async {
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }
    Future<void> click(String label) => press(find.text(label).last);
    Finder toggle(String label) => find.byWidgetPredicate((w) => w is MpSwitch && w.label == label);
    await press(toggle('Show logo'));
    expect(find.text('Could not load the media library. Try again.'), findsOneWidget);
    await click('Reload media library');
    expect(find.text('Opening film'), findsNothing);
    expect(find.text('Church logo'), findsOneWidget);
    await click('Missing · Old logo');
    expect(posters, isNot(contains('removed.png')));
    expect(find.text('Church logo'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(tester.widget<MpSwitch>(toggle('Show logo')).value, isFalse);
    await press(toggle('Show logo'));
    final search = find.byWidgetPredicate((w) => w is MpTextField && w.name == 'Find a picture');
    await tester.enterText(search, 'MARK.PNG');
    await tester.pumpAndSettle();
    expect(find.text('Archive'), findsOneWidget);
    expect(find.text('today'), findsOneWidget);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Mark'), findsNWidgets(2));
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Church logo'), findsOneWidget);
    await tester.enterText(search, 'graphics');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(tester.widget<MpSwitch>(toggle('Show logo')).value, isTrue);
    expect(posters, contains('church.png'));
    await click('Output screen');
    await click('All except Stage');
    await click('Choose screens');
    expect(tester.widget<MpSwitch>(toggle('Audience')).value, isTrue);
    expect(tester.widget<MpSwitch>(toggle('Broadcast')).value, isTrue);
    final preview = find.descendant(of: find.byType(SegmentEditor), matching: find.byType(DraftPicture));
    RenderOutput picture() => tester.widget<DraftPicture>(preview).request!;
    expect(picture().plan.hasPage(), isTrue);
    expect(picture().plan.pages, hasLength(show.orderOf(null, 'a').length));
    expect(picture().plan.pages[picture().plan.page].section, 'Verse 1');
    final screenBefore = tester.getTopLeft(preview);
    await click('Position and size');
    expect(tester.getTopLeft(preview), screenBefore);
    await click('Position and size');
    await press(toggle('Broadcast'));
    await click('Choose screens');
    await click('All except Stage');
    await click('All except Stage');
    await click('Choose screens');
    expect(tester.widget<MpSwitch>(toggle('Broadcast')).value, isFalse);
    expect(toggle('Stage'), findsNothing);
    expect(toggle('BG Only'), findsNothing);
    await press(find.descendant(of: find.byType(SegmentEditor), matching: find.text('Background')).last);
    await press(toggle('Use segment background'));
    await tester.enterText(find.byWidgetPredicate((w) => w is MpTextField && w.name == 'Search photos and videos'), 'motion.mp4');
    await tester.pumpAndSettle();
    expect(find.text('Church logo'), findsNothing);
    await click('Opening film');
    SegmentMedia shown() => picture().segment;
    expect(shown().logo.path, 'church.png');
    await press(toggle('Preview background only'));
    expect(picture().hasPlan(), isFalse);
    expect(shown().hasLogo(), isFalse);
    expect(shown().backgroundPath, 'motion.mp4');
    await press(toggle('Preview background only'));
    expect(picture().hasPlan(), isTrue);
    expect(shown().backgroundPath, 'motion.mp4');
    expect(shown().logo.path, 'church.png');
    await click('Save segment');
    final saved = edits.single.replace.segments[2].media;
    expect(saved.logo.path, 'church.png');
    expect(saved.logo.positions.map((p) => p.screenId), ['scr']);
    expect(saved.backgroundPath, 'motion.mp4');
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Segment timing repairs only selected stops and preserves trim, sound and per-picture duration', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 1, item: 'i3'),
        fake: FakeCore()..protocolMinor = 36);
    final snapshot = sundayRundownSnapshot();
    final segment = snapshot.rundowns.first.segments[2];
    segment.media = SegmentMedia(advance: true, seconds: 5, repeat: true);
    segment.items[1].presentation.timing = CardTiming(onEnd: MediaEnd.MEDIA_END_LOOP, seconds: 9);
    segment.items.addAll([
      Item(id: 'clip', media: MediaItem(name: 'News', path: 'news.mp4', standalone: true,
        playback: MediaPlayback(startMs: 2000, endMs: 8000, volumePercent: 70, onEnd: MediaEnd.MEDIA_END_HOLD))),
      Item(id: 'photo', media: MediaItem(name: 'Dinner', path: 'dinner.jpg', standalone: true,
        playback: MediaPlayback(imageSeconds: 7, onEnd: MediaEnd.MEDIA_END_NEXT))),
    ]);
    show.onSnapshot(snapshot);
    show.onTelemetry(rundownTelemetry(slide: 1, item: 'i3'));
    core.sent.clear();
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    final board = tester.widget<Storyboard>(find.byType(Storyboard));
    board.view.openSegmentMedia(show.lib.value.rundown('r1')!.segments[2]);
    await tester.pumpAndSettle();
    Future<void> click(String text) async {
      final target = find.text(text).last;
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }
    const warning = 'Automatic playback stops at this card';
    expect(find.text(warning), findsNWidgets(2));
    await click('Use segment timing');
    expect(find.text(warning), findsOneWidget);
    await click('Undo');
    expect(find.text(warning), findsNWidgets(2));
    await click('Use segment timing');
    await click('Cancel');
    expect(find.text('Discard segment changes?'), findsOneWidget);
    await click('Keep editing');
    expect(find.text(warning), findsOneWidget);
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Discard segment changes?'), findsOneWidget);
    await click('Keep editing');
    await tester.tap(find.widgetWithText(MpButton, 'Use segment timing').first);
    await tester.pumpAndSettle();
    expect(find.text(warning), findsNothing);
    await click('Save segment');
    final saved = edits.single.replace.segments[2];
    expect(saved.items[1].presentation.hasTiming(), isFalse);
    expect(saved.items[3].media.playback, segment.items[3].media.playback.deepCopy()..onEnd = MediaEnd.MEDIA_END_INHERIT);
    expect(saved.items[4], segment.items[4]);
    expect(saved.media.repeat, isTrue);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('A countdown deadline passes on the booth clock while the editor stays open', (tester) async {
    final before = rundownTelemetry(slide: 1, item: 'i3')..boothSecond = 5 * 3600 - 1;
    final (show, core, edits) = await live(tester, before, fake: FakeCore()..protocolMinor = 46);
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    final board = tester.widget<Storyboard>(find.byType(Storyboard));
    board.view.openSegmentMedia(show.lib.value.rundown('r1')!.segments[2]);
    await tester.pumpAndSettle();
    for (final label in ['Countdown', 'Show countdown', 'Duration', 'Specific time']) {
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }
    final field = find.byWidgetPredicate((w) => w is MpTextField && w.name == 'End time today (hh:mm)');
    expect(tester.widget<MpTextField>(field).controller.text, '05:15');
    expect(find.text('It is now 04.59 at the booth'), findsOneWidget);
    await tester.enterText(field, '05:00');
    await tester.pumpAndSettle();
    Future<void> switchModes() async {
      for (final label in ['Specific time', 'Duration', 'Duration', 'Specific time']) {
        await tester.tap(find.text(label).last);
        await tester.pumpAndSettle();
      }
    }
    await switchModes();
    expect(tester.widget<MpTextField>(field).controller.text, '05:00');
    final warning = find.text('This time has passed. The countdown will end immediately.');
    expect(warning, findsNothing);
    show.onTelemetry(before.deepCopy()..boothSecond = 5 * 3600);
    await tester.pump();
    expect(warning, findsOneWidget);
    expect(find.text('It is now 05.00 at the booth'), findsOneWidget);
    core.link.value = Link.lost;
    await tester.pump();
    expect(warning, findsNothing);
    expect(find.text('It is now 05.00 at the booth'), findsNothing);
    expect(tester.widget<MpTextField>(field).controller.text, '05:00');
    core.link.value = Link.ok;
    show.onTelemetry(before.deepCopy()..boothSecond = 23 * 3600 + 55 * 60);
    await tester.pump();
    await tester.enterText(field, '');
    await switchModes();
    // 15 minutes from 23.55 cannot be a target today. Do not suggest 00.10.
    expect(tester.widget<MpTextField>(field).controller.text, isEmpty);
    expect(find.text('Enter a time from 00:00 to 23:59'), findsOneWidget);
    expect(edits, isEmpty);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('A lost Live countdown receipt confirms storage without replaying the command', (tester) async {
    final initial = rundownTelemetry(slide: 1, item: 'i3')
      ..segment = SegmentState(rundownId: 'r1', segmentId: 'g3', itemId: 'i3', started: 41);
    final (show, core, edits) = await live(tester, initial, fake: FakeCore()..protocolMinor = 47);
    final answer = core.answer!;
    core.answer = (request) {
      final reply = answer(request);
      if (request.hasEditRundown()) throw CoreError(ErrorCode.ERROR_CODE_CORE_UNAVAILABLE, 'connection closed');
      return reply;
    };
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    final view = tester.widget<Storyboard>(find.byType(Storyboard)).view;
    view.openSegmentMedia(show.lib.value.rundown('r1')!.segments[2]);
    await tester.pumpAndSettle();
    for (final action in ['Countdown', 'Show countdown', 'Save & start countdown']) {
      await tester.tap(find.text(action).last);
      await tester.pumpAndSettle();
    }
    expect(edits.single.applyCountdown.started, 41);
    expect(show.lib.value.rundown('r1')!.segments[2].media.hasCountdown(), isTrue);
    expect(find.text('Save & start countdown'), findsNothing);
    expect(find.textContaining('connection closed'), findsNothing);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  for (final minor in [28, 30]) {
    testWidgets('Segment editor saves the active countdown in one click on 1.$minor', (tester) async {
      final initial = rundownTelemetry(slide: 1, item: 'i3')
        ..segment = SegmentState(rundownId: 'r1', segmentId: 'g3', itemId: 'i3', started: 41);
      final (show, core, edits) = await live(tester, initial, fake: FakeCore()..protocolMinor = minor);
      await key(tester, LogicalKeyboardKey.f12);
      await tester.pumpAndSettle();
      Future<void> click(String label) async {
        await tester.tap(find.text(label).last);
        await tester.pumpAndSettle();
      }
      Future<void> open() async {
        final board = tester.widget<Storyboard>(find.byType(Storyboard));
        board.view.openSegmentMedia(show.lib.value.rundown('r1')!.segments[2], part: SegmentPart.sequence);
        await tester.pumpAndSettle();
        expect(find.text('Slide & card timing'), findsOneWidget);
        expect(find.text('Click or spacebar'), findsNothing);
        final auto = find.text('Play automatically');
        final duration = find.text('Seconds per slide');
        final loop = find.text('Repeat segment');
        expect(duration, findsNothing);
        expect(loop, findsNothing);
        final save = find.byWidgetPredicate((w) => w is MpButton && w.label == 'Save segment');
        expect(tester.widget<MpButton>(save).onPressed, isNull);
        await click('Play automatically');
        expect(tester.getCenter(auto).dy, lessThan(tester.getCenter(duration).dy));
        expect(tester.getCenter(duration).dy, lessThan(tester.getCenter(loop).dy));
        expect(tester.widget<MpButton>(save).onPressed, isNotNull);
        await click('Play automatically');
        expect(duration, findsNothing);
        expect(loop, findsNothing);
        expect(tester.widget<MpButton>(save).onPressed, isNull);
        await click('Countdown');
        await click('Show countdown');
      }
      await open();
      expect(edits, isEmpty);
      await click('Save & start countdown');
      final first = edits.single.replace.segments[2].media;
      expect(first.hasCountdown(), isTrue);
      show.onTelemetry(initial.deepCopy()..segment = (initial.segment.deepCopy()
        ..media = first
        ..countdown = TimerState(remaining: 897, running: true)
        ..countdownVisible = true));
      await tester.pumpAndSettle();
      await open();
      await click('Save & stop countdown');
      expect(edits.length, 2);
      expect(edits.last.replace.segments[2].media.hasCountdown(), isFalse);
      expect(show.air.value.slide, 1);
      if (minor >= 30) {
        expect(core.sent, isEmpty, reason: 'The save and the clock use a single command.');
        for (final edit in edits) {
          expect(edit.applyCountdown.segmentId, 'g3');
          expect(edit.applyCountdown.started, 41);
        }
      } else {
        expect(edits.any((e) => e.hasApplyCountdown()), isFalse);
        expect(core.sent.map((c) => c.segmentControl.rundownRevision), [Int64(2), Int64(3)]);
        expect(core.sent.every((c) => c.segmentControl.action == SegmentControl_Action.APPLY_MEDIA), isTrue);
      }
      expect(tester.takeException(), isNull);
      await done(tester);
    });
  }

  testWidgets('A Live monitor opens its receiver status and holds Space until Escape', (tester) async {
    await tester.runAsync(loadFonts);
    final t = rundownTelemetry(slide: 0);
    t.outputs[1].receivers = 0;
    final (show, core, _) = await live(tester, t);
    window(tester, const Size(1366, 768));
    await tester.pumpAndSettle();
    final monitor = find.byKey(const ValueKey('inspect-bc'));
    await tester.tap(monitor);
    await tester.pumpAndSettle();
    final panel = find.byType(ReceiverStatus);
    Finder inPanel(String text) => find.descendant(of: panel, matching: find.text(text));
    expect(inPanel('Broadcast'), findsOneWidget);
    expect(inPanel('Not connected to a screen'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.space);
    expect(core.sent, isEmpty);
    show.onTelemetry(rundownTelemetry(slide: 0));
    await tester.pumpAndSettle();
    expect(inPanel('1 receiver'), findsOneWidget);
    expect(inPanel('Not connected to a screen'), findsNothing, reason: 'BG Only is not a screen that a service uses');
    final gap = rundownTelemetry(slide: 0);
    gap.outputs[1].recentAudioGap = Int64(12837);
    show.onTelemetry(gap);
    await tester.pumpAndSettle();
    expect(inPanel('1 receiver\nAudio gap · 268 ms'), findsOneWidget);
    final delayed = rundownTelemetry(slide: 0);
    delayed.outputs[1]..videoOverrunPermille = 25..dropped = Int64(31);
    show.onTelemetry(delayed);
    await tester.pumpAndSettle();
    expect(inPanel('1 receiver\nSkipped frames · 2.5%'), findsOneWidget);
    final both = delayed.deepCopy();
    both.outputs[1].recentAudioGap = Int64(12837);
    show.onTelemetry(both);
    await tester.pumpAndSettle();
    expect(inPanel('1 receiver\nAudio gap · 268 ms\nSkipped frames · 2.5%'), findsOneWidget);
    final healthy = rundownTelemetry(slide: 0);
    healthy.outputs[1].dropped = Int64(31);
    show.onTelemetry(healthy);
    await tester.pumpAndSettle();
    expect(inPanel('1 receiver'), findsOneWidget);
    show.onTelemetry(delayed);
    await tester.pumpAndSettle();
    expect(inPanel('1 receiver\nSkipped frames · 2.5%'), findsOneWidget);
    show.onTelemetry(rundownTelemetry(slide: 0));
    await tester.pumpAndSettle();
    expect(inPanel('1 receiver'), findsOneWidget);
    await tester.tap(inPanel('Screen receivers'));
    await tester.pumpAndSettle();
    expect(inPanel('Broadcast'), findsNothing);
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(panel, findsNothing);
    expect(core.sent, isEmpty);
    await key(tester, LogicalKeyboardKey.space);
    expect(core.sent, [LiveCommand(goSlide: GoSlide(presentationId: 'a', itemId: 'i3', index: 1))]);
    await done(tester);
  });

  testWidgets('The rundown picker holds Space until it closes', (tester) async {
    final (_, core, _) = await live(tester, rundownTelemetry(slide: 0));
    await tester.tap(find.byType(RundownPicker));
    await tester.pumpAndSettle();
    expect(find.byType(MpMenu), findsOneWidget);
    await key(tester, LogicalKeyboardKey.space);
    expect(core.sent, isEmpty);
    await key(tester, LogicalKeyboardKey.escape);
    expect(find.byType(MpMenu), findsNothing);
    await key(tester, LogicalKeyboardKey.space);
    expect(core.sent, hasLength(1));
    await done(tester);
  });

  testWidgets('Clearing a slide keeps F1 available for each remaining layer without a false LIVE badge', (tester) async {
    final current = rundownTelemetry(slide: 1);
    final (show, core, _) = await live(tester, current, fake: FakeCore()..protocolMinor = 31);
    final card = show.liveItem;
    expect(card, isNotNull);
    expect(show.onAirItem, card);
    expect(find.widgetWithText(Tag, 'Live'), findsWidgets);
    final cleared = current.deepCopy()..clearSlide();
    final segment = SegmentState(rundownId: 'r1', segmentId: 'g3', itemId: 'i3', started: 5);
    for (final t in [
      cleared.deepCopy()..segment = (segment.deepCopy()..countdownVisible = true
        ..media = SegmentMedia(countdown: SegmentCountdown(seconds: 900))..countdown = TimerState(remaining: 70, running: true)),
      cleared.deepCopy()..segment = (segment.deepCopy()..logoVisible = true),
      cleared.deepCopy()..segment = (segment.deepCopy()..backgroundVisible = true),
      cleared.deepCopy()..segment = (segment.deepCopy()..musicActive = true),
      cleared.deepCopy()..stageAfterClear = true,
    ]) {
      show.onTelemetry(t);
      await tester.pumpAndSettle();
      expect(show.liveItem, card);
      expect(show.onAirItem, isNull);
      expect(find.widgetWithText(Tag, 'Live'), findsNothing);
      expect(show.air.value.has(Layer.LAYER_BACKGROUND), t.segment.backgroundVisible);
      expect(show.air.value.has(Layer.LAYER_AUDIO), t.segment.musicActive);
      await key(tester, LogicalKeyboardKey.f1);
      expect(core.sent.single.clear_8, Layer.LAYER_ALL);
      core.sent.clear();
    }
    show.onTelemetry(cleared..segment = (segment..media = SegmentMedia(repeat: true, countdown: SegmentCountdown(seconds: 900))));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(Tag, 'Live'), findsNothing);
    expect(find.text('Repeating'), findsNothing);
    await key(tester, LogicalKeyboardKey.f1);
    expect(core.sent, isEmpty, reason: 'An empty clear must not obscure the previous undo.');
    await key(tester, LogicalKeyboardKey.space);
    expect(core.sent, hasLength(1));
    await done(tester);
  });

  testWidgets('New timing on a live song repeats that page and ignores a late click on an older page', (tester) async {
    final current = rundownTelemetry(slide: 3)
      ..segment = SegmentState(rundownId: 'r1', segmentId: 'g3', itemId: 'i3', started: 12);
    final (show, core, _) = await live(tester, current, fake: FakeCore()..protocolMinor = 50);
    final saved = show.lib.value.rundown('r1')!.deepCopy();
    saved.segments[2].media = SegmentMedia(advance: true, seconds: 7);
    await show.editRundown(saved);
    await tester.pumpAndSettle();
    expect(core.sent, isEmpty);
    expect(find.text('Restart card'), findsNothing);
    final replay = find.widgetWithText(MpButton, 'Replay slide');
    final old = tester.widget<MpButton>(replay).onPressed!;
    show.onTelemetry(current.deepCopy()..slide = 4);
    old();
    await tester.pumpAndSettle();
    expect(core.sent, isEmpty);
    await tester.tap(replay);
    await tester.pump();
    expect(core.sent.single.goSlide, GoSlide(presentationId: 'a', itemId: 'i3', index: 4));
    expect(core.sent.single.expected.revision, show.lib.value.rundown('r1')!.revision);
    show.onTelemetry(current.deepCopy()..slide = 4..segment = (current.segment.deepCopy()
      ..media = saved.segments[2].media..advancing = true));
    await tester.pumpAndSettle();
    expect(replay, findsNothing);
    expect(show.air.value.slide, 4);
    await done(tester);
  });

  testWidgets('New segment timing waits for an explicit restart and cannot restart a stale card', (tester) async {
    final current = rundownTelemetry(slide: 1)
      ..segment = SegmentState(rundownId: 'r1', segmentId: 'g3', itemId: 'i3', started: 12);
    final (show, core, _) = await live(tester, current, fake: FakeCore()..protocolMinor = 36);
    window(tester, const Size(1366, 768));
    final saved = show.lib.value.rundown('r1')!.deepCopy();
    saved.segments[2].media = SegmentMedia(advance: true, repeat: true, seconds: 3);
    await show.editRundown(saved);
    await tester.pumpAndSettle();
    expect(core.sent, isEmpty);
    expect(show.air.value.slide, 1);
    expect(find.textContaining('3 s per slide'), findsOneWidget);
    expect(find.text('Apply media'), findsNothing);
    final take = find.widgetWithText(MpButton, 'Restart card');
    final oldTap = tester.widget<MpButton>(take).onPressed!;
    show.onTelemetry(current.deepCopy()..segment = (current.segment.deepCopy()..started = 18));
    oldTap();
    await tester.pumpAndSettle();
    expect(core.sent, isEmpty);
    await tester.tap(take);
    await tester.pump();
    expect(core.sent.single.goItemId, 'i3');
    show.onTelemetry(rundownTelemetry(slide: 0)..segment = (current.segment.deepCopy()
      ..started = 18..media = saved.segments[2].media..advancing = true));
    await tester.pumpAndSettle();
    expect(take, findsNothing);
    expect(core.sent, hasLength(1));
    expect(tester.takeException(), isNull);
    await done(tester);
  });

  testWidgets('Saved countdown appears in Live and uses the confirmed card without replaying it', (tester) async {
    final current = rundownTelemetry(slide: 1, item: 'i3')
      ..segment = SegmentState(rundownId: 'r1', segmentId: 'g3', itemId: 'i3', started: 41);
    final (show, core, _) = await live(tester, current, fake: FakeCore()..protocolMinor = 28);
    final saved = show.lib.value.rundown('r1')!.deepCopy();
    saved.segments[2].media = SegmentMedia(countdown: SegmentCountdown(seconds: 900));
    await show.editRundown(saved);
    await tester.pumpAndSettle();
    expect(find.text('Start countdown'), findsOneWidget);
    expect(find.textContaining('Countdown 15:00'), findsOneWidget);
    expect(core.sent, isEmpty);
    expect(show.air.value.slide, 1);
    await tester.tap(find.text('Start countdown'));
    await tester.pump();
    final apply = core.sent.single.segmentControl;
    expect(apply.action, SegmentControl_Action.APPLY_MEDIA);
    expect(apply.started, 41);
    expect(apply.rundownRevision, Int64(2));
    expect(apply.segmentId, 'g3');
    expect(find.text('Start countdown'), findsOneWidget);
    show.onTelemetry(current.deepCopy()..segment = (current.segment.deepCopy()
      ..media = saved.segments[2].media
      ..countdown = TimerState(remaining: 898, running: true)
      ..countdownVisible = true));
    await tester.pumpAndSettle();
    expect(find.text('Start countdown'), findsNothing);
    expect(find.text('14:58'), findsOneWidget);
    expect(show.air.value.slide, 1);
    expect(tester.takeException(), isNull);
    await done(tester);
  });

  testWidgets('Scheduled media stays with its segment. An older booth never gets a new command', (tester) async {
    final current = rundownTelemetry(slide: 1, item: 'i3')
      ..segment = SegmentState(rundownId: 'r1', segmentId: 'g3', itemId: 'i3', started: 42);
    final (show, core, _) = await live(tester, current, fake: FakeCore()..protocolMinor = 27);
    final saved = show.lib.value.rundown('r1')!.deepCopy();
    saved.segments[4].media = SegmentMedia(countdown: SegmentCountdown(seconds: 600));
    saved.segments[3].media = SegmentMedia(countdown: SegmentCountdown(seconds: 120));
    await show.editRundown(saved);
    await tester.pumpAndSettle();
    expect(find.text('Countdown 10:00'), findsOneWidget);
    expect(find.text('Add a card to this segment to play its media'), findsOneWidget);
    expect(find.text('Start countdown'), findsNothing);
    saved.segments[2].media = SegmentMedia(countdown: SegmentCountdown(seconds: 900));
    await show.editRundown(saved);
    await tester.pumpAndSettle();
    expect(find.textContaining('Applies when another card'), findsOneWidget);
    expect(find.text('Start countdown'), findsNothing);
    expect(core.sent, isEmpty);
    expect(tester.takeException(), isNull);
    await done(tester);
  });

  testWidgets('Action menus release focus on outside clicks and keep Escape after reopening', (tester) async {
    final (_, core, _) = await live(tester, rundownTelemetry(slide: 0, item: 'i3'));
    final button = find.byWidgetPredicate((w) => w is MpActionMenu && w.label == 'Slide preview size');
    final ring = find.descendant(of: button, matching: find.byWidgetPredicate((w) => w is FocusRing && w.show));
    Future<void> click() async {
      await tester.tap(button);
      await tester.pumpAndSettle();
    }
    await click();
    await click();
    expect(find.byType(MpMenu), findsNothing);
    expect(ring, findsNothing);
    await click();
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(MpMenu), findsNothing);
    expect(ring, findsOneWidget);
    await key(tester, LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(MpMenu), findsOneWidget);
    await key(tester, LogicalKeyboardKey.space);
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(MpMenu), findsNothing);
    expect(ring, findsOneWidget);
    await tester.tapAt(const Offset(1900, 879));
    await tester.pumpAndSettle();
    expect(ring, findsNothing);
    expect(core.sent, isEmpty);
    await key(tester, LogicalKeyboardKey.space);
    expect(core.sent, hasLength(1));
    await done(tester);
  });

  testWidgets('The service timeline follows the confirmed segment while the operator browses', (tester) async {
    final (show, core, _) = await live(tester, rundownTelemetry(slide: 0, item: 'i3'));
    final progress = find.byType(ServiceProgress);
    final segment = find.descendant(of: progress, matching: find.bySemanticsLabel('Praise & Worship. Current segment.'));
    expect(segment, findsOneWidget);
    show.viewed.value = show.playlist!.items.lastIndexWhere((i) => i.hasPresentation() && i.presentation.name == 'Lagu Kedua');
    await tester.pump();
    expect(segment, findsOneWidget);
    expect(core.sent, isEmpty);
    final sizes = find.byWidgetPredicate((w) => w is MpActionMenu && w.label == 'Slide preview size');
    await tester.tap(sizes);
    await tester.pumpAndSettle();
    await key(tester, LogicalKeyboardKey.space);
    expect(core.sent, isEmpty);
    expect(find.text('Medium previews'), findsOneWidget);
    expect(find.text('Large previews'), findsOneWidget);
    await tester.tap(find.text('Small previews'));
    await tester.pumpAndSettle();
    expect(find.byType(MpMenu), findsNothing);
    expect(segment, findsOneWidget);
    tester.view.physicalSize = const Size(1093, 566);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    await tester.pumpAndSettle();
    expect(segment, findsOneWidget);
    expect(find.descendant(of: progress, matching: find.text('Firman')), findsOneWidget);
    expect(find.descendant(of: progress, matching: find.bySemanticsLabel('Next segment: Firman')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await done(tester);
  });

  testWidgets('Live tools open the preparation panel without sending a cue or moving Next', (tester) async {
    final (_, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 35);
    final next = tester.getRect(find.widgetWithText(MpButton, 'Next'));
    await tester.tap(find.text('Live tools'));
    await tester.pumpAndSettle();
    expect(find.text('Stage timer'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.space);
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(MpMenu), findsNothing);
    await tester.tap(find.text('Live tools'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Prepare media'));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.widgetWithText(MpButton, 'Next')), next);
    expect(find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Paste file path')), findsOneWidget);
    expect(core.sent, isEmpty);
    expect(edits, isEmpty);
    await done(tester);
  });

  testWidgets('Live prepares and adds a video while the lyrics can advance', (tester) async {
    final importer = _ImportingCore()..protocolMinor = 12;
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: importer);
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.getData') return {'text': r'"D:\Downloads\Donor Darah.mp4"'};
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));

    final next = find.widgetWithText(MpButton, 'Next');
    final nextBefore = tester.getRect(next);
    if (find.text('Live tools').evaluate().isNotEmpty) {
      await tester.tap(find.text('Live tools'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Prepare media'));
    await tester.pumpAndSettle();
    await tester.tap(find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Paste file path')));
    await tester.pump();
    expect(importer.imports, [r'D:\Downloads\Donor Darah.mp4']);
    expect(find.text('Preparing the file…'), findsOneWidget);
    expect(edits, isEmpty);
    expect(tester.getRect(next), nextBefore, reason: 'opening the tool keeps Next in the same place');

    await tester.tap(next);
    await tester.pump();
    expect(core.sent.single.hasGoSlide(), isTrue);
    expect(core.sent.single.goSlide.presentationId, 'a');
    show.onTelemetry(rundownTelemetry(slide: 1));
    core.sent.clear();

    importer.copied.complete(Response(done: Done(id: r'D:\Library\Donor Darah.mp4')));
    await tester.pumpAndSettle();
    expect(edits, isEmpty);
    expect(show.air.value.slide, 1);
    expect(find.text('Donor Darah.mp4'), findsOneWidget);
    await tester.tap(find.text('Add after Lagu Pembuka'));
    await tester.pumpAndSettle();
    final items = edits.single.replace.segments[2].items;
    expect(items[0].presentation.name, 'Lagu Pembuka');
    expect(items[1].media.path, r'D:\Library\Donor Darah.mp4');
    expect(items[1].media.standalone, isTrue);
    expect(core.sent, isEmpty);
    expect(show.air.value.slide, 1);
    await key(tester, LogicalKeyboardKey.space);
    expect(core.sent.single.goSlide.presentationId, 'a');
    await done(tester);
  });

  testWidgets('Practice stays isolated from the real core, including keyboard clears', (tester) async {
    final (_, core, _) = await live(tester, Telemetry());
    await tester.tap(find.text('Help'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(HelpPanel), matching: find.text('5-minute practice')));
    await tester.pumpAndSettle();
    expect(find.text('Practice without outputs'), findsOneWidget);
    await tester.tap(find.widgetWithText(MpButton, 'Start'));
    await tester.pumpAndSettle();
    expect(find.text('Select Chorus above the slides'), findsOneWidget);
    await tester.tap(find.text('Chorus').first);
    await tester.pump();
    expect(find.text('Press F1, or select Clear all below'), findsOneWidget);
    await tester.tap(find.text('Clear all'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(MpButton, 'Show again'), findsOneWidget);
    expect(find.text('Press Esc to close practice'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.escape);
    expect(find.text('Practice without outputs'), findsNothing);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Live offers the practice beside Start until the operator hides it, and never during a service', (tester) async {
    final saved = <String>[];
    final memory = EditRecovery(saved.add);
    final core = FakeCore();
    final show = ShowController(core, recovery: memory)..onSnapshot(sundayRundownSnapshot());
    window(tester, const Size(1920, 1032));
    await tester.pumpWidget(app(show));
    show.onTelemetry(Telemetry());
    await tester.pumpAndSettle();
    final offer = find.text('5-minute practice');
    expect(offer, findsOneWidget);
    show.onTelemetry(rundownTelemetry(slide: 0));
    await tester.pumpAndSettle();
    expect(offer, findsNothing);
    show.onTelemetry(Telemetry());
    await tester.pumpAndSettle();
    await tester.tap(find.byWidgetPredicate((w) => w is MpButton && w.semanticLabel == 'Hide the practice'));
    await tester.pumpAndSettle();
    expect(offer, findsNothing);
    final later = EditRecovery((_) {}, initial: saved.last);
    expect(later.practiced, isTrue);
    later.dispose();
    await done(tester);
  });

  testWidgets('Practice uses the Live controls for a verse, repair, lyrics and the next service without touching the booth', (tester) async {
    await tester.runAsync(loadFonts);
    final (show, core, edits) = await live(tester, Telemetry());
    window(tester, const Size(1366, 768));
    Future<void> tap(String label) async {
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }

    await tap('Help');
    await tap('5-minute practice');
    await tap('1. Start a song and repeat the chorus');
    await tap('2. Insert a Bible verse');
    await tap('Search');
    await key(tester, LogicalKeyboardKey.escape);
    expect(find.byType(EditableText), findsNothing);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await key(tester, LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.enterText(find.byType(EditableText).first, 'yoh 11:35');
    await tester.pump(const Duration(milliseconds: 350));
    await tap('Preview slides');
    await tap('3');
    expect(find.text('Maka\nYohanes 11:35'), findsOneWidget);
    await tap('2');
    await tap('Fit to screens');
    await tap('Results');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('The verse is next. Press Space to show it.'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.space);
    expect(find.text('Yohanes 11:35 is on the practice screen'), findsOneWidget);

    await tap('Next exercise');
    await tap('Find file…');
    await tap('Cancel');
    await tap('Find file…');
    await tap('Use Welcome.png');
    expect(find.text('The sample image is ready. The rundown passed the check.'), findsOneWidget);

    await tap('Next exercise');
    expect(tester.widget<MpButton>(find.widgetWithText(MpButton, 'Apply')).onPressed, isNull);
    await tap('Position on screen');
    await key(tester, LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tap('Apply');
    expect(find.text('The lyrics are centered on the practice screen'), findsOneWidget);

    await tap('Next exercise');
    await key(tester, LogicalKeyboardKey.f1);
    await tester.tap(find.byType(ServiceSessionButton));
    await tester.pumpAndSettle();
    expect(find.text('The first song is ready. Press Space to start the second service.'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.space);
    expect(find.text('The second service started on the first slide'), findsOneWidget);
    await tap('Close practice');
    expect(show.air.value.presentationId, isEmpty);
    expect(core.sent, isEmpty);
    expect(edits, isEmpty);
    await done(tester);
  });

  testWidgets('Practice closes a pending repair when the booth goes live and shields Live until acknowledged', (tester) async {
    final (show, core, edits) = await live(tester, Telemetry());
    for (final label in ['Help', '5-minute practice', '1. Start a song and repeat the chorus', '3. Find a missing image', 'Find file…']) {
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }
    expect(find.text('Use Welcome.png'), findsOneWidget);
    show.onTelemetry(rundownTelemetry(slide: 0));
    await tester.pumpAndSettle();
    expect(find.text('Use Welcome.png'), findsNothing);
    expect(find.text('The booth is live. Practice has stopped.'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.f1);
    await key(tester, LogicalKeyboardKey.space);
    expect(core.sent, isEmpty);
    expect(edits, isEmpty);
    await tester.tap(find.text('Back to Live'));
    await tester.pumpAndSettle();
    expect(find.text('The booth is live. Practice has stopped.'), findsNothing);
    expect(show.air.value.slide, 0);
    await done(tester);
  });

  testWidgets('Paste adds the latest song draft to its original segment without going live', (tester) async {
    final booth = _PreparingSongCore()..protocolMinor = 81;
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: booth);
    final previous = core.answer;
    final saved = <EditPresentation>[];
    final proposals = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.getData') return {'text': 'First draft'};
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    core.answer = (r) {
      if (r.hasRenderOutput() && r.renderOutput.hasPlan() && !r.renderOutput.plan.hasPage()) {
        expect(r.renderOutput.plan.pages.single.text, 'First draft');
        return Response(outputPicture: OutputPicture(cues: [
          SongCue(scene: 'latar:lorong-katedral', energy: 0.5, motion: TextMotion(entrance: Entrance.ENTRANCE_FADE)),
        ]));
      }
      if (r.hasProposeSong()) {
        proposals.add(r.proposeSong.text);
        expect(r.proposeSong.autoReflow, isTrue);
        expect(r.proposeSong.reportSectionIssues, isTrue);
        if (r.proposeSong.text.endsWith('\nReff')) {
          return Response(songProposal: SongProposal(sectionIssue: SongSectionIssue(line: 2, heading: 'Reff', ambiguous: true)));
        }
        final proposal = songB()..id = 'pasted'..name = r.proposeSong.text;
        return Response(songProposal: SongProposal(presentation: proposal));
      }
      if (r.hasEditPresentation()) saved.add(r.editPresentation);
      return previous?.call(r);
    };
    await key(tester, LogicalKeyboardKey.f12);
    final add = find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == 'Add to Praise & Worship');
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pump();
    await tester.tap(find.text('Create song'));
    await tester.pump();
    final field = find.byType(EditableText).last;
    await tester.tap(field);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final hint = find.text('Suggested motion · Cathedral aisle · Fade');
    expect(hint, findsOneWidget);
    final submit = find.widgetWithText(MpButton, 'Add to Praise & Worship');
    expect(submit, findsNothing);
    expect(core.sent, isEmpty);
    booth.review.complete();
    await tester.pump(const Duration(milliseconds: 300));
    expect(hint, findsNothing);
    expect(proposals, ['First draft']);
    final prepare = find.widgetWithText(MpButton, 'Refine lyrics');
    expect(tester.widget<MpButton>(submit).onPressed, isNotNull);
    const ambiguous = 'First draft\nReff';
    await tester.enterText(field, ambiguous);
    await tester.pump(const Duration(milliseconds: 300));
    expect(submit, findsNothing);
    expect(proposals, ['First draft']);
    await tester.tap(prepare);
    await tester.pump();
    expect(find.text('Line 2 matches several sections (Reff). Add the section number.'), findsOneWidget);
    await tester.tap(find.text('Go to line 2'));
    await tester.pump();
    final selection = tester.widget<EditableText>(field).controller.selection;
    expect(selection.textInside(ambiguous), 'Reff');
    await tester.enterText(field, 'Latest draft');
    await tester.pump(const Duration(milliseconds: 300));
    expect(submit, findsNothing);
    expect(proposals, ['First draft', ambiguous]);
    await tester.tap(prepare);
    await tester.pump();
    await tester.tap(submit);
    await tester.pump();
    expect(saved.single.ops.single.replace.name, 'Latest draft');
    final segment = edits.single.replace.segments.singleWhere((g) => g.id == 'g3');
    expect(segment.items.last.presentation.presentationId, 'pasted');
    expect(show.air.value.presentationId, 'a');
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('A pasted setlist selects exact names and asks before adding a variant', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0));
    final previous = core.answer;
    final searched = <String>[];
    core.answer = (r) {
      if (!r.hasSearchLibrary() || r.searchLibrary.query.isEmpty) return previous?.call(r);
      final title = r.searchLibrary.query;
      searched.add(title);
      return Response(libraryHits: LibraryHits(hits: switch (title) {
        'Lagu Pembuka' => [LibraryHit(id: 'a', name: title, title: true)],
        'Lagu Kedua' => [
          LibraryHit(id: 'b', name: title, line: 'Versi ibadah', title: true),
          LibraryHit(id: 'other', name: title, line: 'Versi lama', title: true),
        ],
        _ => [],
      }));
    };
    await key(tester, LogicalKeyboardKey.f12);
    final add = find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == 'Add to Praise & Worship');
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pump();
    await tester.tap(find.text('Paste song list'));
    await tester.pump();
    final field = find.byType(EditableText).last;
    await tester.enterText(field, '1. Lagu Pembuka\n2) Lagu Kedua\n• Lagu Pembuka');
    await tester.pump(const Duration(milliseconds: 300));
    expect(searched, ['Lagu Pembuka', 'Lagu Kedua']);
    final submit = find.widgetWithText(MpButton, 'Add 3 songs to Praise & Worship');
    expect(tester.widget<MpButton>(submit).onPressed, isNull);
    await tester.tap(find.text('Choose a version'));
    await tester.pump();
    await tester.tap(find.textContaining('Versi ibadah'));
    await tester.pump();
    await tester.tap(submit);
    await tester.pump();
    final segment = edits.single.replace.segments.singleWhere((g) => g.id == 'g3');
    final added = segment.items.skip(segment.items.length - 3).toList();
    expect(added.map((i) => i.presentation.presentationId), ['a', 'b', 'a']);
    expect(added.map((i) => i.id).toSet(), hasLength(3));
    expect(show.air.value.presentationId, 'a');
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Fix a missing setlist title without losing a manual version or changing Live', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0));
    final previous = core.answer;
    var offline = false;
    core.answer = (r) {
      if (!r.hasSearchLibrary() || r.searchLibrary.query.isEmpty) return previous?.call(r);
      if (offline) throw CoreError(ErrorCode.ERROR_CODE_CORE_UNAVAILABLE, 'connection closed');
      final title = r.searchLibrary.query;
      return Response(libraryHits: LibraryHits(hits: switch (title) {
        'Kidung' => [
          LibraryHit(id: 'a', name: 'Kidung', title: true, line: 'Morning version'),
          LibraryHit(id: 'b', name: 'Kidung', title: true, line: 'Evening version'),
        ],
        'Amin' => [LibraryHit(id: 'end', name: title, title: true)],
        _ => [],
      }));
    };
    await key(tester, LogicalKeyboardKey.f12);
    final add = find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == 'Add to Praise & Worship');
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pump();
    await tester.tap(find.text('Paste song list'));
    await tester.pump();
    final field = find.byType(EditableText).last;
    const input = '1. Kidung\n2) Amni\tAmin\n3. Kidung';
    await tester.enterText(field, input);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Choose a version').first);
    await tester.pump();
    await tester.tap(find.textContaining('Evening version'));
    await tester.pump();
    await tester.tap(find.text('Choose a version'));
    await tester.pump();
    await tester.tap(find.textContaining('Morning version'));
    await tester.pump();
    expect(find.text('2 of 3 ready'), findsOneWidget);
    await tester.tap(find.text('Edit title'));
    await tester.pump();
    final editor = tester.widget<EditableText>(field);
    expect(editor.focusNode.hasFocus, isTrue);
    expect(editor.controller.selection.textInside(editor.controller.text), 'Amni');
    offline = true;
    await tester.enterText(field, input.replaceFirst('Amni', 'Amin'));
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.text('Evening version'), findsOneWidget);
    expect(find.text('Morning version'), findsOneWidget);
    expect(find.text('Edit title'), findsNothing);
    expect(edits, isEmpty);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('Library unavailable'), findsOneWidget);
    expect(find.textContaining('connection closed'), findsNothing);
    expect(edits, isEmpty);
    offline = false;
    await tester.tap(find.text('Try again'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('3 of 3 ready'), findsOneWidget);
    await tester.tap(find.text('Add 3 songs to Praise & Worship'));
    await tester.pump();
    final segment = edits.single.replace.segments.singleWhere((g) => g.id == 'g3');
    final added = segment.items.skip(segment.items.length - 3);
    expect(added.map((v) => v.presentation.presentationId), ['b', 'end', 'a']);
    expect(added.map((v) => v.id).toSet(), hasLength(3));
    final view = tester.widget<EditInspector>(find.byType(EditInspector)).view;
    expect(view.plan.selectedItem.value, flat(view.activePlan!).ids.indexOf(added.first.id));
    expect(find.text('3 songs added to Praise & Worship'), findsOneWidget);
    expect(show.air.value.presentationId, 'a');
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('A pasted setlist adds the songs it found and keeps the missing title', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0));
    final previous = core.answer;
    core.answer = (r) {
      if (!r.hasSearchLibrary() || r.searchLibrary.query.isEmpty) return previous?.call(r);
      final title = r.searchLibrary.query;
      return Response(libraryHits: LibraryHits(hits: title == 'Lagu Pembuka' ? [LibraryHit(id: 'a', name: title, title: true)] : []));
    };
    await key(tester, LogicalKeyboardKey.f12);
    final add = find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == 'Add to Praise & Worship');
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pump();
    await tester.tap(find.text('Paste song list'));
    await tester.pump();
    final field = find.byType(EditableText).last;
    await tester.enterText(field, 'Lagu Baru\nLagu Pembuka');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('1 of 2 ready'), findsOneWidget);
    await tester.tap(find.text('Add one song to Praise & Worship'));
    await tester.pump(const Duration(milliseconds: 300));
    final segment = edits.single.replace.segments.singleWhere((g) => g.id == 'g3');
    expect(segment.items.last.presentation.presentationId, 'a');
    expect(tester.widget<EditableText>(field).controller.text, 'Lagu Baru');
    expect(find.text('0 of 1 ready'), findsOneWidget);
    expect(show.air.value.presentationId, 'a');
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Create a missing setlist song with its title, then add the list in pasted order', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0));
    final previous = core.answer;
    final saved = <EditPresentation>[];
    core.answer = (r) {
      if (r.hasSearchLibrary() && r.searchLibrary.query.isNotEmpty) {
        final title = r.searchLibrary.query;
        final id = title == 'Lagu Pembuka' ? 'a' : title == 'Lagu Baru' && saved.isNotEmpty ? 'new' : null;
        return Response(libraryHits: LibraryHits(hits: [if (id != null) LibraryHit(id: id, name: title, title: true)]));
      }
      if (r.hasProposeSong()) {
        return Response(songProposal: SongProposal(presentation: songB()..id = 'new'..name = r.proposeSong.name));
      }
      if (r.hasEditPresentation()) saved.add(r.editPresentation);
      return previous?.call(r);
    };
    await key(tester, LogicalKeyboardKey.f12);
    final add = find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == 'Add to Praise & Worship');
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pump();
    await tester.tap(find.text('Paste song list'));
    await tester.pump();
    await tester.enterText(find.byType(EditableText).last, 'Lagu Baru\nLagu Pembuka');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('1 of 2 ready'), findsOneWidget);
    await tester.tap(find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == 'Create song · Lagu Baru'));
    await tester.pump();
    // The new song has the pasted title and goes to the Library only.
    expect(tester.widgetList<EditableText>(find.byType(EditableText)).map((e) => e.controller.text), contains('Lagu Baru'));
    expect(find.text('Add to Praise & Worship'), findsNothing);
    await tester.enterText(find.byType(EditableText).last, 'Bait satu');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.widgetWithText(MpButton, 'Refine lyrics'));
    await tester.pump();
    await tester.tap(find.widgetWithText(MpButton, 'Save in Songs'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(saved.single.ops.single.replace.name, 'Lagu Baru');
    expect(edits, isEmpty);
    await tester.pump(const Duration(milliseconds: 300));
    // Back on the list, the new song is found. Both songs go to the segment in pasted order.
    expect(find.text('2 of 2 ready'), findsOneWidget);
    await tester.tap(find.text('Add 2 songs to Praise & Worship'));
    await tester.pump(const Duration(milliseconds: 300));
    final segment = edits.single.replace.segments.singleWhere((g) => g.id == 'g3');
    final added = segment.items.map((i) => i.presentation.presentationId).toList();
    expect(added.sublist(added.length - 2), ['new', 'a']);
    expect(show.air.value.presentationId, 'a');
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Lyrics in a pasted setlist identify a version and leave a tie open', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0));
    final previous = core.answer;
    core.answer = (r) {
      if (r.hasSearchLibrary() && r.searchLibrary.query == 'Lagu Kedua') {
        return Response(libraryHits: LibraryHits(hits: [
          LibraryHit(id: 'a', name: 'Lagu Kedua', title: true),
          LibraryHit(id: 'b', name: 'Lagu Kedua', title: true),
        ]));
      }
      if (r.hasGetPresentation() && const {'a', 'b'}.contains(r.getPresentation.id)) {
        final line = r.getPresentation.id == 'b' ? 'Kasih-Mu hadir di antara kami' : 'Damai-Mu hadir di antara kami';
        return Response(presentation: PresentationDoc(presentation: Presentation(groups: [
          Group(slides: [Slide(elements: [Element(text: TextBox(text: line))])]),
        ])));
      }
      return previous?.call(r);
    };
    await key(tester, LogicalKeyboardKey.f12);
    final add = find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == 'Add to Praise & Worship');
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pump();
    await tester.tap(find.text('Paste song list'));
    await tester.pump();
    final field = find.byType(EditableText).last;
    final submit = find.widgetWithText(MpButton, 'Add one song to Praise & Worship');
    await tester.enterText(field, '1. Lagu Kedua\nHadir di antara kami');
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.widget<MpButton>(submit).onPressed, isNull);
    await tester.enterText(field, '1. Lagu Kedua\nKASIH-MU hadir di antara kami!');
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.widget<MpButton>(submit).onPressed, isNotNull);
    expect(find.text('Kasih-Mu hadir di antara kami'), findsOneWidget);
    await tester.tap(submit);
    await tester.pump();
    final segment = edits.single.replace.segments.singleWhere((g) => g.id == 'g3');
    expect(segment.items.last.presentation.presentationId, 'b');
    expect(show.air.value.presentationId, 'a');
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Add content chooses a destination only when no card or single segment identifies it', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 33);
    await key(tester, LogicalKeyboardKey.f12);
    final view = tester.widget<EditInspector>(find.byType(EditInspector)).view;
    final add = find.descendant(of: find.byType(EditInspector), matching: find.text('Add content'));
    view.plan.selectItem(null);
    await tester.pumpAndSettle();
    expect(find.text('Choose a segment'), findsOneWidget);
    expect(find.text('Add to Pengumuman'), findsNothing);
    final firman = find.widgetWithText(MpDisclosureRow, 'Firman');
    await tester.tap(firman);
    await tester.pumpAndSettle();
    expect(find.text('Destination · Firman'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(tester.widget<MpDisclosureRow>(firman).focusNode?.hasFocus, isTrue);
    await tester.tap(firman);
    await tester.pumpAndSettle();
    expect(find.text('Destination · Firman'), findsOneWidget);
    expect(find.text('Presentations'), findsOneWidget);
    final original = core.answer;
    core.answer = (request) => request.hasSearchLibrary()
        ? Response(libraryHits: LibraryHits(hits: [LibraryHit(id: 'deck1', name: 'Lukas', library: 'PPT', slides: 3)]))
        : original?.call(request);
    show.onEvent(Event(presentationChanged: PresentationChanged(
      id: 'deck1', summary: PresentationSummary(id: 'deck1', name: 'Lukas', library: 'PPT'),
    )));
    await tester.pump(const Duration(milliseconds: 280));
    await tester.pumpAndSettle();
    expect(find.text('Lukas'), findsOneWidget);
    expect(find.text('Destination · Firman'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    view.plan.selectItem(1);
    await tester.pump();
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.text('Destination · Pre-service'), findsOneWidget);
    expect(find.text('Posters & videos'), findsOneWidget);
    expect(show.air.value.presentationId, 'a');
    expect(edits, isEmpty);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('A short Library keeps the collection, placement and existing media uses in reach', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0),
        fake: FakeCore()..protocolMinor = 36);
    tester.view.physicalSize = const Size(1024, 560);
    final snapshot = sundayRundownSnapshot();
    final picture = MediaItem(name: 'Welcome', path: 'Welcome.png', standalone: true);
    snapshot.rundowns.first.segments.last.items.add(Item(id: 'poster', media: picture));
    show.onSnapshot(snapshot);
    show.onTelemetry(rundownTelemetry(slide: 0));
    final poster = File('test/fixtures/media-poster.jpg').readAsBytesSync();
    final answer = core.answer;
    core.answer = (r) {
      if (r.hasMediaPoster()) return Response(mediaPoster: MediaPoster(jpeg: poster));
      if (r.hasListMedia()) {
        return Response(mediaShelf: MediaShelf(assets: [
          MediaAsset(name: picture.name, path: picture.path, collection: 'Sunday'),
        ]));
      }
      return answer?.call(r);
    };
    core.sent.clear();
    await key(tester, LogicalKeyboardKey.f12);
    await tester.tap(find.text('Library').first);
    await tester.pump();
    await tester.tap(find.text('Posters & videos'));
    await tester.pumpAndSettle();
    final add = find.widgetWithText(MpButton, 'Add to rundown…');
    final used = find.text('Used on 1 card');
    expect(find.widgetWithText(MpButton, 'Sunday').hitTestable(at: const Alignment(0, .9)), findsOneWidget);
    expect(used.hitTestable(), findsOneWidget);
    expect(add.hitTestable(at: const Alignment(0, .9)), findsOneWidget);
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.byType(MpMenu), findsOneWidget);
    await key(tester, LogicalKeyboardKey.escape);
    await tester.tap(used);
    await tester.pumpAndSettle();
    await key(tester, LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    final view = tester.widget<Storyboard>(find.byType(Storyboard)).view;
    expect(view.plan.selectedItem.value, flat(snapshot.rundowns.first).ids.indexOf('poster'));
    expect(show.air.value.presentationId, 'a');
    expect(edits, isEmpty);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('A media collection appears after saving and filters the current shelf', (tester) async {
    final (show, core, _) = await live(tester, rundownTelemetry(slide: 0));
    core.protocolMinor = 33;
    var reads = 0;
    final assets = [
      MediaAsset(path: 'C:/Media/Lighting.png', name: 'Lighting', missing: true),
      MediaAsset(path: 'C:/Media/Welcome.png', name: 'Welcome', missing: true),
    ];
    final edits = <SetMediaCollection>[];
    core.answer = (request) {
      if (request.hasSetMediaCollection()) {
        final edit = request.setMediaCollection;
        edits.add(edit.deepCopy());
        assets.firstWhere((asset) => asset.path == edit.paths.single).collection = edit.collection;
      } else {
        if (!request.hasListMedia()) return null;
        reads++;
      }
      return Response(mediaShelf: MediaShelf(assets: assets.map((asset) => asset.deepCopy())));
    };
    await key(tester, LogicalKeyboardKey.f12);
    await tester.tap(find.text('Library').first);
    await tester.pump();
    await tester.tap(find.text('Posters & videos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('No collection'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create collection'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).last, 'Christmas');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(edits.single.paths, [assets.first.path]);
    expect(edits.single.collection, 'Christmas');
    await tester.tap(find.text('All collections'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(MpMenu), matching: find.text('Christmas')));
    await tester.pumpAndSettle();
    expect(find.text('Welcome'), findsNothing);
    expect(find.text('Lighting'), findsWidgets);
    final before = reads;
    assets.add(MediaAsset(path: 'C:/Media/Star.png', name: 'Star', collection: 'Christmas', missing: true));
    for (var i = 0; i < 5; i++) {
      show.onEvent(Event(mediaShelfChanged: Empty()));
      await tester.pump(const Duration(milliseconds: 30));
    }
    expect(reads, before);
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(reads, before + 1);
    expect(find.text('Star'), findsWidgets);
    await tester.enterText(find.byType(EditableText).last, 'Wel');
    await tester.pumpAndSettle();
    expect(find.text('No matches in Christmas'), findsOneWidget);
    await tester.tap(find.text('Show matches'));
    await tester.pumpAndSettle();
    expect(find.text('Welcome'), findsWidgets);
    expect(find.text('Star'), findsNothing);
    expect(find.text('Wel'), findsOneWidget);
    expect(tester.widget<EditableText>(find.byType(EditableText).last).focusNode.hasFocus, isTrue);
    expect(reads, before + 1);
    await tester.enterText(find.byType(EditableText).last, 'xyz');
    await tester.pumpAndSettle();
    expect(find.text('Show matches'), findsNothing);
    expect(find.text('Welcome'), findsNothing);
    expect(show.air.value.presentationId, 'a');
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('A one-time text cue stays in the chosen rundown and keeps the live slide', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0));
    core.protocolMinor = 14;
    final previous = core.answer;
    Presentation? saved;
    core.answer = (r) {
      if (r.hasEditPresentation()) saved = r.editPresentation.ops.single.replace;
      return previous?.call(r);
    };
    await key(tester, LogicalKeyboardKey.f12);
    final add = find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == 'Add to Praise & Worship');
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pumpAndSettle();
    await chooseContent(tester, 'Text');
    await tester.enterText(find.byType(EditableText).last, 'Please wait in the lobby.');
    await tester.pump();
    await tester.tap(find.widgetWithText(MpButton, 'Add to Praise & Worship'));
    await tester.pumpAndSettle();
    expect(saved!.library, 'Teks rundown');
    expect(saved!.groups.single.slides.single.elements.single.text.text, 'Please wait in the lobby.');
    expect(edits.single.replace.segments.singleWhere((g) => g.id == 'g3').items.last.presentation.presentationId, saved!.id);
    await tester.tap(find.text('Add presentation'));
    await tester.pumpAndSettle();
    expect(find.text('Import PDF or PowerPoint…'), findsOneWidget, reason: 'a completed draft does not override the next segment’s category');
    expect(show.air.value.presentationId, 'a');
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Cancel protects text drafts and returns to the selected category and segment', (tester) async {
    final (_, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 25);
    final previous = core.answer;
    var saved = false;
    core.answer = (r) {
      if (r.hasEditPresentation()) saved = true;
      return previous?.call(r);
    };
    await key(tester, LogicalKeyboardKey.f12);
    final add = find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == 'Add to Praise & Worship');
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pumpAndSettle();
    await chooseContent(tester, 'Liturgy');
    final newLiturgy = find.widgetWithText(MpButton, 'Create liturgy');
    await tester.tap(newLiturgy);
    await tester.pumpAndSettle();
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(newLiturgy, findsOneWidget, reason: 'empty drafts close without a confirmation');
    await tester.tap(newLiturgy);
    await tester.pumpAndSettle();
    final cancel = find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Cancel'));
    for (final type in ['Liturgy', 'Text', 'Paste song list']) {
      if (type == 'Text') await chooseContent(tester, 'Text');
      if (type == 'Paste song list') {
        await chooseContent(tester, 'Songs');
        await tester.tap(find.text('Paste song list'));
        await tester.pumpAndSettle();
      }
      await tester.enterText(find.byType(EditableText).last, 'Draft for $type');
      await tester.pumpAndSettle();
      await key(tester, LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(tester.widget<EditableText>(find.byType(EditableText).last).controller.text, 'Draft for $type');
      await tester.tap(cancel);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard changes'));
      await tester.pumpAndSettle();
      if (type != 'Paste song list') expect(newLiturgy, findsOneWidget);
    }
    expect(edits, isEmpty);
    expect(saved, isFalse);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('An interrupted search continues in the same segment and stays out of the others', (tester) async {
    final (_, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 25);
    await key(tester, LogicalKeyboardKey.f12);
    Future<void> add(String segment) async {
      final button = find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == 'Add to $segment');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
    }
    TextEditingController search() => tester.widget<EditableText>(
      find.descendant(of: find.byType(EditInspector), matching: find.byType(EditableText))).controller;
    await add('Praise & Worship');
    await chooseContent(tester, 'Liturgy');
    await tester.enterText(find.descendant(of: find.byType(EditInspector), matching: find.byType(EditableText)), 'kasih');
    await tester.pumpAndSettle();
    // Another card opens before the operator has added anything.
    tester.widget<EditInspector>(find.byType(EditInspector)).view.review('i1');
    await tester.pumpAndSettle();
    expect(find.text('Create liturgy'), findsNothing);
    await add('Praise & Worship');
    expect(find.text('Create liturgy'), findsOneWidget, reason: 'the type of content comes back too');
    expect(search().text, 'kasih');
    expect(search().selection.textInside('kasih'), 'kasih', reason: 'typing starts a new search');
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await add('Penutup');
    expect(search().text, isEmpty);
    expect(edits, isEmpty);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  for (final type in ['Text', 'Liturgy']) {
    testWidgets('Preview a new $type card on Stage and return to its saved slide without cueing', (tester) async {
      final (_, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 48);
      final answer = core.answer;
      core.answer = (r) => r.hasEditPresentation()
          ? Response(done: Done(id: r.editPresentation.id, revision: Int64.ONE)) : answer?.call(r);
      tester.view.physicalSize = const Size(1024, 560);
      await key(tester, LogicalKeyboardKey.f12);
      final inspector = tester.widget<EditInspector>(find.byType(EditInspector));
      inspector.setup.looks.value = editorLooks();
      final add = find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == 'Add to Praise & Worship');
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder.first);
        await tester.tap(finder.first);
        await tester.pumpAndSettle();
      }
      Finder button(String label) => find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, label));
      await tap(add);
      await chooseContent(tester, type);
      final reading = type == 'Liturgy';
      if (reading) {
        await tap(find.widgetWithText(MpButton, 'Create liturgy'));
        await tester.enterText(find.byType(EditableText).first, 'Doa');
      }
      await tester.enterText(find.byType(EditableText).last, 'Mari berdoa.\n\nAmin.');
      await tester.pumpAndSettle();
      if (reading) {
        await tap(find.text('Enlarge one screen'));
        await tap(button('Next slide'));
        await key(tester, LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.text('Discard changes'), findsNothing);
        await tap(find.text('Enlarge one screen'));
      }
      await tap(button('Compare screens'));
      await tap(find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel?.startsWith('Stage ·') == true));
      final frame = tester.widgetList<DraftPicture>(find.byType(DraftPicture)).singleWhere((w) => w.request?.width == 1120);
      expect(frame.request!.screenId, 'st');
      expect(frame.request!.slide.elements.single.text.text, reading ? 'Amin.' : 'Mari berdoa.\n\nAmin.');
      expect(frame.request!.next.id, 'b1', reason: 'Stage shows the same next card across the empty sermon segment after saving.');
      expect(edits, isEmpty);
      await tap(find.widgetWithText(MpButton, 'Add to Praise & Worship'));
      final card = edits.single.replace.segments.singleWhere((s) => s.id == 'g3').items.last;
      final view = inspector.view;
      expect(view.previewFor((planId: 'r1', itemId: card.id, name: card.presentation.name)),
          (screen: 'st', page: reading ? 1 : 0));
      expect(core.sent, isEmpty);
      await done(tester);
    });
  }

  testWidgets('Reading preview follows the caret inside a part and finds the source line again', (tester) async {
    final (_, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 48);
    tester.view.physicalSize = const Size(1024, 560);
    await key(tester, LogicalKeyboardKey.f12);
    tester.widget<EditInspector>(find.byType(EditInspector)).setup.looks.value = editorLooks();
    Future<void> tap(Finder target) async {
      await tester.ensureVisible(target.first);
      await tester.tap(target.first);
      await tester.pumpAndSettle();
    }
    await tap(find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == 'Add to Praise & Worship'));
    await chooseContent(tester, 'Liturgy');
    await tap(find.widgetWithText(MpButton, 'Create liturgy'));
    final field = find.byType(EditableText).last;
    const words = 'Leader:\r\nOne voice\r\nTwo voices\r\nAll voices\r\n\r\nOne voice\r\nTwo voices\r\nAll voices\r\n\r\nAll: Amen.';
    await tester.enterText(field, words);
    await tester.pumpAndSettle();
    await tap(find.text('Split for Broadcast'));
    await tap(find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel?.startsWith('Enlarge one screen · Broadcast') == true));
    await tap(find.text('Go to text'));
    final editor = tester.widget<EditableText>(field);
    expect(editor.focusNode.hasFocus, isTrue);
    Future<void> select(int offset, String expected) async {
      editor.controller.selection = TextSelection.collapsed(offset: offset);
      await tester.pumpAndSettle();
      final frame = tester.widgetList<DraftPicture>(find.byType(DraftPicture)).singleWhere((w) => w.request?.width == 1120);
      expect(frame.request!.slide.elements.single.text.text, expected);
    }
    final value = editor.controller.text;
    await select(value.length, 'All: Amen.');
    await select(value.lastIndexOf('All voices'), 'All voices');
    expect(find.text('Slide 2 · Part 2/2'), findsOneWidget);
    await select(value.indexOf('All voices') + 2, 'All voices');
    expect(find.text('Slide 1 · Part 2/2'), findsOneWidget);
    await tap(find.text('Go to text'));
    expect(editor.controller.selection.baseOffset, value.indexOf('All voices'));
    await select(0, 'Leader:\nOne voice\nTwo voices');
    expect(core.sent, isEmpty);
    expect(edits, isEmpty);
    await done(tester);
  });

  testWidgets('Library liturgy preserves words and adds its saved slides to the chosen segment', (tester) async {
    await tester.runAsync(loadFonts);
    final previousClock = clockNow;
    clockNow = () => DateTime(2026, 12, 13, 8, 18, 34);
    addTearDown(() => clockNow = previousClock);
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 14);
    final previous = core.answer;
    Presentation? saved;
    core.answer = (r) {
      if (r.hasEditPresentation()) {
        saved = r.editPresentation.ops.single.replace;
        return Response(done: Done(id: saved!.id, revision: Int64.ONE));
      }
      if (r.hasSearchLibrary()) {
        final liturgy = saved;
        return Response(libraryHits: LibraryHits(hits: [
          if (r.searchLibrary.library == 'Liturgi' && liturgy != null)
            LibraryHit(id: liturgy.id, name: liturgy.name, library: liturgy.library, slides: 4, title: true),
        ]));
      }
      return previous?.call(r);
    };
    tester.view.physicalSize = const Size(1366, 768);
    await key(tester, LogicalKeyboardKey.f12);
    await tester.tap(find.text('Library').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(MpButton, 'Liturgy'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(MpButton, 'Create liturgy'));
    await tester.pumpAndSettle();
    final fields = find.byType(EditableText);
    await tester.enterText(fields.first, 'Doa bertanggapan');
    await tester.enterText(fields.last,
      'Pemimpin: Syukur bagi-Mu.\nJemaat: Dengar doa kami.\n\nKami berharap kepada-Mu.\nBersama: Amin.');
    await tester.pumpAndSettle();
    expect(find.text('4 slides'), findsOneWidget);
    if (Platform.isLinux) {
      await expectLater(find.byType(Overlay).first, matchesGoldenFile('goldens/liturgy_author_1366.png'));
    }

    tester.view.physicalSize = const Size(1093, 566);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(saved!.library, 'Liturgi');
    expect(saved!.groups.single.slides.map((s) => s.elements.single.text.text), [
      'Pemimpin: Syukur bagi-Mu.', 'Jemaat: Dengar doa kami.', 'Jemaat:\nKami berharap kepada-Mu.', 'Bersama: Amin.',
    ]);
    expect(edits, isEmpty);
    expect(find.text('Doa bertanggapan'), findsWidgets);

    tester.view.physicalSize = const Size(1920, 1032);
    tester.platformDispatcher.textScaleFactorTestValue = 1;
    await tester.pumpAndSettle();
    await tester.tap(find.text(show.lib.value.rundown('r1')!.name).first);
    await tester.pumpAndSettle();
    final add = find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == 'Add to Praise & Worship');
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pumpAndSettle();
    await chooseContent(tester, 'Liturgy');
    await tester.tap(find.text('Doa bertanggapan').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(MpButton, 'Add to Praise & Worship'));
    await tester.pumpAndSettle();
    expect(edits.single.replace.segments.singleWhere((g) => g.id == 'g3').items.last.presentation.presentationId, saved!.id);

    // The panel stays open for the next one.
    await tester.tap(find.widgetWithText(MpButton, 'Create liturgy'));
    await tester.pumpAndSettle();
    await tester.enterText(fields.first, 'Call to worship');
    await tester.enterText(fields.last, 'Leader: We gather here.\nAll: Thanks be to God.');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(MpButton, 'Add to Praise & Worship'));
    await tester.pumpAndSettle();
    expect(saved!.groups.single.slides.map((s) => s.label), ['Leader', 'All']);
    expect(edits.last.replace.segments.singleWhere((g) => g.id == 'g3').items.last.presentation.presentationId, saved!.id);
    expect(edits, hasLength(2));
    expect(show.air.value.presentationId, 'a');
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('A sermon PDF fills the only myPlan card and opens its slides without airing or duplicating them', (tester) async {
    await tester.runAsync(loadFonts);
    window(tester, const Size(1366, 768));
    final core = FakeCore()..protocolMinor = 29;
    final show = ShowController(core);
    final file = PlanAttachment(id: 'pdf', itemId: 'sermon', version: 'v1', name: 'Sermon.pdf', mime: 'application/pdf');
    final deck = reading()..id = 'plan-deck-pdf-v1'..name = 'Sermon'..library = 'PPT';
    final initial = Rundown(id: 'service', revision: Int64.ONE, name: 'Sunday', segments: [
      Segment(id: 'message', name: 'Khotbah', items: [
        Item(id: file.itemId, placeholder: 'Slide khotbah', operatorNote: 'Start after the reading.', libraryCategory: 'PPT'),
      ]),
    ]);
    var imports = 0;
    core.answer = (request) {
      if (request.hasListPlanAttachments()) return Response(planAttachments: PlanAttachmentList(files: [file]));
      if (request.hasImportPlanAttachment()) {
        imports++;
        expectSync(request.importPlanAttachment.card.itemId, file.itemId);
        show.onEvent(Event(presentationChanged: PresentationChanged(id: deck.id, revision: Int64.ONE,
          summary: PresentationSummary(id: deck.id, name: deck.name, library: deck.library, slides: 3, revision: Int64.ONE))));
        return Response(deckImported: DeckImported(presentationId: deck.id, slides: 3));
      }
      if (request.hasEditRundown()) {
        final saved = request.editRundown.replace.deepCopy()..revision = Int64(2);
        show.onEvent(Event(rundownChanged: RundownChanged(id: saved.id, revision: saved.revision, rundown: saved)));
        return Response(done: Done(id: saved.id, revision: saved.revision));
      }
      if (request.hasGetPresentation()) return Response(presentation: PresentationDoc(presentation: deck, revision: Int64.ONE));
      return null;
    };
    show.onSnapshot(Snapshot(rundowns: [initial]));
    show.onTelemetry(Telemetry());
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    core.sent.clear();
    expect(find.text('Add a card in Edit before you start'), findsNothing);
    await tester.tap(find.text('Open card'));
    await tester.pumpAndSettle();
    expect(find.text('Start after the reading.'), findsOneWidget);
    await tester.tap(find.text('Use in card'));
    await tester.pumpAndSettle();
    final segment = show.lib.value.rundown(initial.id)!.segments.single;
    expect(segment.name, 'Khotbah');
    expect(segment.items.single.id, file.itemId);
    expect(segment.items.single.presentation.presentationId, deck.id);
    expect(segment.items.single.operatorNote, 'Start after the reading.');
    expect(find.text('Mark as reviewed'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    expect(show.viewedId, deck.id);
    expect(find.text('Open in Live'), findsNothing);
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    expect(find.text(file.name), findsOneWidget);
    expect(find.text('Add after card'), findsNothing);
    expect(imports, 1);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('myPlan attachments fill a placeholder or follow its selected card while Live stays on air', (tester) async {
    await tester.runAsync(loadFonts);
    final previousClock = clockNow;
    clockNow = () => DateTime(2026, 12, 13, 8, 18, 34);
    addTearDown(() => clockNow = previousClock);
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 15);
    final snapshot = sundayRundownSnapshot();
    final prepared = snapshot.rundowns.singleWhere((r) => r.id == 'r1').segments.singleWhere((g) => g.id == 'g4');
    prepared.items.add(Item(id: 'mp-teaching', placeholder: 'Slide Firman', operatorNote: 'Putar sesudah slide donor darah.'));
    final welcome = snapshot.rundowns.singleWhere((r) => r.id == 'r1').segments.singleWhere((g) => g.id == 'g6');
    welcome.items.first.operatorNote = 'Video menyusul gambar ini.';
    show.onSnapshot(snapshot);
    show.onTelemetry(rundownTelemetry(slide: 0));
    final pdf = PlanAttachment(id: 'pdf', version: 'pdf1', name: 'Khotbah Minggu.pdf', mime: 'application/pdf');
    final video = PlanAttachment(id: 'video', version: 'vid1', name: 'Video donor darah.mp4', mime: 'video/mp4');
    final imported = <ImportPlanAttachment>[];
    final previous = core.answer;
    core.answer = (request) {
      if (request.hasListPlanAttachments()) {
        final source = request.listPlanAttachments;
        final files = source.documentId != 'r1' ? <PlanAttachment>[] : switch (source.itemId) {
          'mp-teaching' => [pdf],
          'i7' => [video],
          _ => <PlanAttachment>[],
        };
        return Response(planAttachments: PlanAttachmentList(files: files));
      }
      if (request.hasImportPlanAttachment()) {
        imported.add(request.importPlanAttachment);
        return request.importPlanAttachment.attachmentId == 'pdf'
          ? Response(deckImported: DeckImported(presentationId: 'khotbah', slides: 8))
          : Response(done: Done(id: '/managed/Video donor darah.mp4'));
      }
      return previous?.call(request);
    };
    core.sent.clear();
    tester.view.physicalSize = const Size(1366, 768);
    await key(tester, LogicalKeyboardKey.f12);
    await tester.ensureVisible(find.text('Slide Firman').first);
    await tester.tap(find.text('Slide Firman').first);
    await tester.pumpAndSettle();
    final use = find.byWidgetPredicate((w) => w is MpButton && w.semanticLabel == 'Use in card · Khotbah Minggu.pdf');
    expect(use, findsOneWidget);
    if (Platform.isLinux) {
      await expectLater(find.byType(Overlay).first, matchesGoldenFile('goldens/edit_myplan_attachment_1366.png'));
    }
    await tester.ensureVisible(use);
    await tester.tap(use);
    await tester.pumpAndSettle();
    expect(imported.single.card.itemId, 'mp-teaching');
    final filled = edits.single.replace.segments.singleWhere((g) => g.id == 'g4').items.single;
    expect(filled.id, 'mp-teaching');
    expect(filled.presentation.presentationId, 'khotbah');
    expect(filled.operatorNote, 'Putar sesudah slide donor darah.');
    expect(core.sent, isEmpty);

    await tester.ensureVisible(find.text('Pengumuman 01.jpg').first);
    await tester.tap(find.text('Pengumuman 01.jpg').first);
    await tester.pumpAndSettle();
    final after = find.byWidgetPredicate((w) => w is MpButton && w.semanticLabel == 'Add after card · Video donor darah.mp4');
    await tester.ensureVisible(after);
    await tester.tap(after);
    await tester.pumpAndSettle();
    expect(imported.last.card.itemId, 'i7');
    final sequence = edits.last.replace.segments.singleWhere((g) => g.id == 'g6').items;
    expect(sequence.map((item) => item.id), ['i7', 'myplan-video-vid1']);
    expect(sequence.last.operatorNote, sequence.first.operatorNote);
    expect(sequence.last.media.path, '/managed/Video donor darah.mp4');
    expect(find.text('myPlan · 2 cards to review'), findsOneWidget,
        reason: 'the inserted video inherits the note without creating another request');
    final inserted = find.descendant(of: find.byType(Storyboard), matching: find.text('Video donor darah')).last;
    await tester.ensureVisible(inserted);
    await tester.tap(inserted);
    await tester.pumpAndSettle();
    expect(find.text('Video menyusul gambar ini.'), findsOneWidget);
    expect(find.text('Mark as reviewed'), findsNothing);
    expect(find.text('Reviewed'), findsNothing);
    expect(core.sent, isEmpty);
    expect(show.air.value.presentationId, 'a');
    await done(tester);
  });

  for (final sameSegment in [true, false]) {
  testWidgets('A myPlan clip keeps its card identity and splits an offline deck (same segment: $sameSegment)', (tester) async {
    final deck = Presentation(id: 'local-deck', name: 'Khotbah PDF', library: 'PPT', groups: [
      Group(id: 'pages', name: 'Pages', slides: [for (var i = 1; i <= 4; i++) slide('page$i', 'Page $i')]),
    ]);
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 19);
    final snapshot = sundayRundownSnapshot();
    snapshot.presentations.add(PresentationSummary(id: deck.id, name: deck.name, library: deck.library, slides: 4, revision: Int64(1)));
    final schedule = snapshot.rundowns.first;
    schedule.segments.singleWhere((g) => g.id == 'g4').items.add(Item(id: 'local-deck-card', durationSeconds: 120,
      presentation: PresentationItem(presentationId: deck.id, name: deck.name), operatorNote: 'Use the prepared deck.'));
    final request = sameSegment ? schedule.segments.singleWhere((g) => g.id == 'g4') : schedule.segments.last;
    request.items.add(Item(id: 'attachment-request', durationSeconds: 30, placeholder: 'Video titipan',
      operatorNote: 'Show before page 3.', placement: PlanPlacement(anchorItemId: 'local-deck-card',
        position: sameSegment ? PlanPosition.PLAN_POSITION_AFTER : PlanPosition.PLAN_POSITION_BEFORE,
        slideIndex: sameSegment ? 1 : 2)));
    show.onSnapshot(snapshot);
    final previous = core.answer;
    core.answer = (r) {
      if (r.hasListPlanAttachments()) {
        return Response(planAttachments: PlanAttachmentList(files: [
          if (r.listPlanAttachments.itemId == 'attachment-request')
            PlanAttachment(id: 'video', version: 'v1', name: 'Video titipan.mp4', mime: 'video/mp4'),
        ]));
      }
      if (r.hasImportPlanAttachment()) return Response(done: Done(id: '/local/clip.mp4'));
      if (r.hasGetPresentation() && r.getPresentation.id == deck.id) {
        return Response(presentation: PresentationDoc(presentation: deck, revision: Int64(1)));
      }
      return previous?.call(r);
    };
    show.onTelemetry(rundownTelemetry(id: deck.id, item: 'local-deck-card', slide: 1));
    await key(tester, LogicalKeyboardKey.f12);
    await tester.ensureVisible(find.text('Video titipan').first);
    await tester.tap(find.text('Video titipan').first);
    await tester.pumpAndSettle();
    final insert = find.byWidgetPredicate((w) => w is MpButton &&
        w.semanticLabel == 'Insert at requested position · Video titipan.mp4');
    await tester.ensureVisible(insert);
    await tester.tap(insert);
    await tester.pumpAndSettle();
    expect(edits, isEmpty);
    expect(find.text('Live still has this presentation selected. Switch to another card in Live before you insert the attachment.'), findsOneWidget);

    show.onTelemetry(rundownTelemetry(id: 'a', item: 'i3', slide: 0));
    await tester.pump();
    await tester.ensureVisible(insert);
    await tester.tap(insert);
    await tester.pumpAndSettle();
    final saved = edits.single.replace;
    final cards = saved.segments.singleWhere((g) => g.id == 'g4').items;
    expect(cards.map((card) => card.id), ['local-deck-card', 'attachment-request', 'myplan-continue-video-v1']);
    expect(cards.map((card) => card.durationSeconds), [60, 30, 60]);
    expect(cards.first.presentation.presentationId, deck.id);
    expect(cards.last.presentation.presentationId, deck.id);
    expect(cards.first.presentation.slideRange.lastSlideId, 'page2');
    expect(cards.last.presentation.slideRange.firstSlideId, 'page3');
    expect(cards[1].operatorNote, 'Show before page 3.');
    expect(cards[1].media.path, '/local/clip.mp4');
    expect(cards[1].placement.anchorItemId, sameSegment ? cards.first.id : cards.last.id);
    expect(cards[1].placement.slideIndex, sameSegment ? 1 : 0);
    expect(saved.segments.last.items.where((card) => card.id == 'attachment-request'), isEmpty);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  }
  testWidgets('The presentation search keeps its room when every import source shows', (tester) async {
    // The current protocol offers a file, Canva, Google Drive and the speaker's laptop at once.
    await tester.runAsync(loadFonts);
    final (_, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 77);
    tester.view.physicalSize = const Size(1366, 768);
    final previous = core.answer;
    core.answer = (r) => r.hasSearchLibrary()
        ? Response(libraryHits: LibraryHits(hits: [
            LibraryHit(id: 'a', name: r.searchLibrary.library == 'PPT' ? 'Sunday sermon' : 'A song', library: r.searchLibrary.library, slides: 2),
          ]))
        : previous?.call(r);
    await key(tester, LogicalKeyboardKey.f12);
    final target = find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == 'Add to Praise & Worship');
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
    expect(find.text('A song'), findsOneWidget);
    await tester.tap(find.byWidgetPredicate((w) => w is MpButton && w.semanticLabel == 'Content type: Songs'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(MpMenu), matching: find.widgetWithText(MpButton, 'Presentations')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50)); // while the create button changes to the import button
    await tester.pumpAndSettle();
    expect(find.text('Sunday sermon'), findsOneWidget);
    expect(tester.getSize(find.byType(MpTextField).last).width, greaterThan(200));
    await tester.tap(find.text("Speaker's laptop"));
    await tester.pumpAndSettle();
    expect(edits.single.replace.segments.expand((g) => g.items).where((i) => i.laptop == "Speaker's laptop"), hasLength(1));
    await done(tester);
  });

  testWidgets('Browse presentations without a filename, inspect pages and return to the same deck before adding', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 33);
    final previous = core.answer;
    final queries = <String>[];
    final loaded = <String>{};
    core.answer = (r) {
      if (r.hasSearchLibrary()) {
        final q = r.searchLibrary;
        if (q.library != 'PPT') return Response(libraryHits: LibraryHits());
        queries.add(q.query);
        return Response(libraryHits: LibraryHits(hits: [
          if (q.query.isEmpty) for (int i = 0; i < 40; i++)
            LibraryHit(id: 'pdf-$i', name: 'Service $i', library: 'PPT', slides: 2),
        ]));
      }
      if (r.hasGetPresentation() && r.getPresentation.id.startsWith('pdf-')) {
        final id = r.getPresentation.id;
        loaded.add(id);
        return Response(presentation: PresentationDoc(presentation: Presentation(id: id, library: 'PPT', groups: [
          Group(name: 'Pages', slides: [
            for (int i = 1; i <= 2; i++)
              Slide(id: '$id-$i', enabled: true, elements: [Element(text: TextBox(text: 'Page $i of Service ${id.substring(4)}'))]),
          ]),
        ])));
      }
      return previous?.call(r);
    };
    await key(tester, LogicalKeyboardKey.f12);
    final target = find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == 'Add to Praise & Worship');
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).last, 'a previous lyric');
    await chooseContent(tester, 'Presentations');
    await tester.pump(const Duration(milliseconds: 120));
    await tester.pumpAndSettle();
    expect(queries, ['']);
    expect(loaded, isNotEmpty);
    expect(loaded.length, lessThan(20));
    expect(find.text('Service 0'), findsOneWidget);
    await tester.tap(find.byType(EditableText).last);
    for (var i = 0; i < 14; i++) {
      await key(tester, LogicalKeyboardKey.arrowDown);
    }
    await tester.pumpAndSettle();
    final row = find.text('Service 14').hitTestable();
    expect(row, findsOneWidget);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.text('Page 2 of Service 14'), findsOneWidget);
    expect(find.bySemanticsLabel('Enlarge preview, Slide 2 of 2, Pages, Page 2 of Service 14'), findsOneWidget,
        reason: 'Announce the page number, section and contents only once.');
    expect(find.text('Import PDF or PowerPoint…'), findsNothing);
    tester.platformDispatcher.textScaleFactorTestValue = 1.25;
    await tester.pumpAndSettle();
    await tester.tap(find.text('Page 1 of Service 14').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Slide 1 of 2'), findsOneWidget);
    final previousSlide = find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Previous slide'));
    final nextSlide = find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Next slide'));
    expect(tester.widget<MpButton>(previousSlide).onPressed, isNull);
    await key(tester, LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.text('Slide 2 of 2'), findsOneWidget);
    expect(tester.widget<MpButton>(nextSlide).onPressed, isNull);
    await tester.tap(previousSlide);
    await tester.pumpAndSettle();
    expect(find.text('Slide 1 of 2'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Slide 1 of 2'), findsNothing);
    expect(find.text('Page 1 of Service 14'), findsOneWidget);
    // A Web semantics button can lose primary focus on a pointer move.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(row, findsOneWidget);
    expect(edits, isEmpty);
    await tester.tap(find.widgetWithText(MpButton, 'Add to Praise & Worship'));
    await tester.pumpAndSettle();
    expect(edits.single.replace.segments.expand((s) => s.items).where((i) =>
        i.presentation.presentationId == 'pdf-14'), hasLength(1));
    expect(show.air.value.presentationId, 'a');
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('The add panel opens the segment category and Enter adds the highlighted match', (tester) async {
    final (_, core, edits) = await live(tester, rundownTelemetry(slide: 0));
    final previous = core.answer;
    final categories = <String>[];
    core.answer = (r) {
      if (r.hasListMedia()) {
        return Response(mediaShelf: MediaShelf(assets: [MediaAsset(name: 'Video pengumuman', path: 'D:/Media/Video.mp4', video: true)]));
      }
      if (!r.hasSearchLibrary()) return previous?.call(r);
      categories.add(r.searchLibrary.library);
      final title = r.searchLibrary.query;
      return Response(libraryHits: LibraryHits(hits: title == 'Slide Fir'
          ? [LibraryHit(id: 'r', name: 'Slide Firman', library: 'PPT', title: true, rank: 1)]
          : []));
    };
    await key(tester, LogicalKeyboardKey.f12);
    Finder add(String name) => find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == 'Add to $name');
    await tester.ensureVisible(add('Firman'));
    await tester.tap(add('Firman'));
    await tester.pumpAndSettle();
    expect(categories.last, 'PPT');
    await tester.enterText(find.byType(EditableText).last, 'Slide Fir');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    final segment = edits.single.replace.segments.singleWhere((g) => g.id == 'g4');
    expect(segment.items.single.presentation.presentationId, 'r');
    await tester.ensureVisible(add('Pengumuman'));
    await tester.tap(add('Pengumuman'));
    await tester.pumpAndSettle();
    expect(find.text('Video pengumuman'), findsOneWidget);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('The card menu moves one card to another segment and stays off air', (tester) async {
    final (_, core, edits) = await live(tester, Telemetry(), fake: FakeCore()..protocolMinor = 75);
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    final card = find.descendant(of: find.byType(Storyboard), matching: find.text('Lagu Kedua')).first;
    await tester.tap(card, kind: PointerDeviceKind.mouse, buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move to segment'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(MpButton, 'Praise & Worship'), findsNothing, reason: 'the card is there already');
    await tester.tap(find.widgetWithText(MpButton, 'Firman'));
    await tester.pumpAndSettle();
    final segments = edits.single.replace.segments;
    expect(segments.singleWhere((g) => g.id == 'g4').items.last.presentation.presentationId, 'b');
    expect(segments.singleWhere((g) => g.id == 'g3').items.map((i) => i.presentation.presentationId), isNot(contains('b')));
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Card appearance keeps the preview and reserves shared changes for Display presets', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await loadedRundown(tester, fake: FakeCore()..protocolMinor = 31);
    final edits = <EditRundown>[];
    core.answer = (r) {
      expect(r.hasEditDisplayPreset(), isFalse);
      if (r.hasEditRundown()) edits.add(r.editRundown);
      return r.hasGetLooks() ? Response(looks: editorLooks()) : null;
    };
    show.onTelemetry(rundownTelemetry(slide: 0));
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(Storyboard), matching: find.text('Lagu Pembuka')).first);
    await tester.pumpAndSettle();
    Finder inPanel(Finder target) => find.descendant(of: find.byType(EditInspector), matching: target);
    final appearance = inPanel(find.widgetWithText(MpDisclosureRow, 'Display preset'));
    expect(inPanel(find.text('Automatic · Songs')), findsOneWidget);
    expect(inPanel(find.text('Background')), findsOneWidget);
    expect(inPanel(find.text('Slide timing')), findsNothing);
    expect(inPanel(find.textContaining('Music, background')), findsNothing);
    final preview = inPanel(find.byType(OutputPreview));
    final initial = tester.widget<OutputPreview>(preview);
    await tester.tap(appearance);
    await tester.pumpAndSettle();
    expect(tester.widget<OutputPreview>(preview), same(initial),
      reason: 'Opening the choices should not rebuild the selected slide.');
    expect(find.text('Automatic · Songs'), findsNWidgets(2), reason: 'the choice has the same words as the row');
    // The shared preset opens from the same list, and its tooltip says that every card changes.
    final shortcut = find.text('Edit preset “Songs”');
    expect(shortcut, findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is MpButton && w.label == 'Edit preset “Songs”' && w.tooltip!.contains('every card')), findsOneWidget);
    expect(inPanel(find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Edit this card’s layout'))), findsOneWidget);
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(shortcut, findsNothing);
    expect(tester.widget<MpDisclosureRow>(appearance).focusNode!.hasFocus, isTrue);
    final view = tester.widget<Storyboard>(find.byType(Storyboard)).view;
    await tester.tap(appearance);
    await tester.pumpAndSettle();
    await tester.ensureVisible(shortcut);
    await tester.tap(shortcut);
    await tester.pumpAndSettle();
    expect(view.presetExample?.title, 'Lagu Pembuka');
    expect(view.presetExample?.name, 'Lirik');
    expect(find.text('Unlock preset'), findsOneWidget);
    await tester.tap(find.text('Back to card'));
    await tester.pumpAndSettle();
    expect(inPanel(find.byType(OutputPreview)), findsOneWidget);
    await tester.tap(find.text('Display presets'));
    await tester.pumpAndSettle();
    expect(view.presetExample?.title, 'Lagu Pembuka');
    expect(view.presetExample?.name, 'Lirik');
    expect(edits, isEmpty);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('A library background changes one use of the song in Edit', (tester) async {
    final (_, core, edits) = await live(tester, rundownTelemetry(slide: 0));
    final previous = core.answer;
    const path = 'D:/Media/Latar.jpg';
    core.answer = (r) => r.hasListMedia()
        ? Response(mediaShelf: MediaShelf(assets: [MediaAsset(name: 'Latar', path: path)]))
        : previous?.call(r);
    await key(tester, LogicalKeyboardKey.f12);
    await tester.tap(find.text('Lagu Kedua').first);
    await tester.pump();
    final choose = find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Choose a background for this card'));
    expect(choose, findsNothing);
    final disclosure = find.widgetWithText(MpDisclosureRow, 'Card settings');
    await tester.ensureVisible(disclosure);
    await tester.tap(disclosure);
    await tester.pumpAndSettle();
    await tester.ensureVisible(choose);
    await tester.tap(choose);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Latar'));
    await tester.pump();
    await tester.tap(find.text('Use as background'));
    await tester.pumpAndSettle();
    final changed = edits.single.replace.segments.expand((g) => g.items);
    expect(changed.singleWhere((i) => i.id == 'i5').presentation.backgroundPath, path);
    expect(changed.singleWhere((i) => i.id == 'i6').presentation.hasBackgroundPath(), isFalse);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('A blank language follows the preview. A saved language leads the handoff.', (tester) async {
    await tester.runAsync(loadFonts);
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 75);
    tester.view.physicalSize = const Size(1024, 560);
    await key(tester, LogicalKeyboardKey.f12);
    final preview = find.byType(OutputPreview);
    final paging = find.descendant(of: preview, matching: find.text('1 / 9'));
    final target = tester.getRect(paging);
    await tester.pumpAndSettle();
    expect(tester.getRect(paging), target, reason: 'A late preview warning must not move navigation');
    final order = find.descendant(of: find.byType(MpDisclosureRow), matching: find.text('Song order'));
    final add = find.descendant(of: find.byType(MpDisclosureRow), matching: find.text('Add content'));
    expect(tester.getTopLeft(add).dy, lessThan(560), reason: 'Add content stays in place while the settings scroll');
    final language = find.text('Sung in');
    void checkLanguage(Finder field, String name) {
      final button = find.ancestor(of: field, matching: find.byType(MpButton));
      final node = tester.getSemantics(button);
      expect(node.label, name);
      expect(node.tooltip, contains('on this card'));
      expect(node.tooltip, isNot(contains('Sung in')));
      expect(tester.widget<MpButton>(button).tooltip, 'Sung in. ${node.tooltip}');
    }
    // Without a language it is a quiet row beside Song order.
    final row = tester.getSemantics(find.ancestor(of: language, matching: find.byType(MpDisclosureRow)));
    expect(row.label, 'Sung in · Not chosen');
    expect(row.tooltip, contains('on this card'));
    expect(tester.getTopLeft(language).dx, tester.getTopLeft(order).dx);
    expect(tester.getTopLeft(language).dy, greaterThan(tester.getBottomLeft(preview).dy));
    expect(find.descendant(of: preview, matching: find.text('1 / 9')).hitTestable(), findsOneWidget);
    await tester.ensureVisible(language);
    await tester.pumpAndSettle();
    await tester.tap(language);
    await tester.pumpAndSettle();
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    final saved = find.text('Sung in · English');
    await tester.ensureVisible(saved);
    await tester.pumpAndSettle();
    expect(saved.hitTestable(), findsOneWidget);
    checkLanguage(saved, 'Sung in · English');
    expect(tester.getTopLeft(saved).dy, lessThan(tester.getTopLeft(preview).dy));
    expect(edits.single.replace.segments[2].items.first.sungLanguage, 'en');
    expect(show.lib.value.rundown('r1')!.segments[2].items.first.sungLanguage, 'en');
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Sung in stays on one card and a display mismatch asks for review', (tester) async {
    final base = docs['b']!;
    addTearDown(() => docs['b'] = base);
    final bilingual = base.deepCopy();
    for (final slide in bilingual.groups.expand((g) => g.slides)) {
      slide.lyricLanguages = LyricLanguages(source: 'id', primary: 'id',
        translations: [LyricTranslation(language: 'en', text: 'Light of the world')]);
    }
    docs['b'] = bilingual;
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 42);
    final snapshot = sundayRundownSnapshot();
    final rundown = snapshot.rundowns.first;
    rundown.segments[2].items.last..libraryCategory = 'Song'..sungLanguage = 'en';
    show.onSnapshot(snapshot);
    show.onTelemetry(rundownTelemetry(slide: 0));
    await tester.pumpAndSettle();
    final review = find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == 'myPlan · 1 card to review');
    await tester.tap(review);
    await tester.pumpAndSettle();
    expect(find.text('Sung in · English'), findsOneWidget);
    const message = 'The display uses a different main language. Check the lyrics.';
    expect(find.text(message), findsOneWidget);
    await tester.tap(find.text('Mark as reviewed'));
    await tester.pumpAndSettle();
    expect(review, findsNothing);
    final changed = rundown.deepCopy()..revision = Int64(2);
    changed.segments[2].items.last.sungLanguage = 'id';
    show.onEvent(Event(rundownChanged: RundownChanged(id: changed.id, revision: changed.revision, rundown: changed)));
    await tester.pumpAndSettle();
    expect(review, findsOneWidget);
    expect(find.text(message), findsNothing);
    expect(find.text('Sung in · Indonesian'), findsOneWidget);
    expect(show.doc('b')!.presentation.groups.first.slides.first.lyricLanguages.primary, 'id');
    expect(changed.segments[4].items.single.sungLanguage, isEmpty);
    await tester.tap(find.text('Mark as reviewed'));
    await tester.pumpAndSettle();
    expect(review, findsNothing);
    final summary = show.lib.value.presentations['b']!.deepCopy()..revision = Int64(2);
    show.onEvent(Event(presentationChanged: PresentationChanged(id: 'b', revision: Int64(2), summary: summary)));
    await tester.pumpAndSettle();
    expect(review, findsOneWidget);
    expect(edits, isEmpty);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('myPlan reading changes while the operator prepares slides block the stale save', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 42);
    final snapshot = sundayRundownSnapshot();
    final doc = snapshot.rundowns.first;
    doc.segments[3].items.add(Item(id: 'creed', placeholder: 'Creed', libraryCategory: 'Liturgi',
        liturgyText: 'We believe.'));
    show.onSnapshot(snapshot);
    show.onTelemetry(rundownTelemetry(slide: 0));
    final answer = core.answer;
    core.answer = (r) {
      expectSync(r.hasEditPresentation(), isFalse);
      return answer?.call(r);
    };
    await tester.pumpAndSettle();
    await tester.tap(find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == 'myPlan · 1 card to review'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Prepare slides'));
    await tester.pumpAndSettle();
    final changed = doc.deepCopy()..revision = Int64(2);
    changed.segments[3].items.single.liturgyText = 'I believe.';
    show.onEvent(Event(rundownChanged: RundownChanged(id: changed.id, revision: changed.revision, rundown: changed)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save to card'));
    await tester.pumpAndSettle();
    expect(find.text('The reading or card changed. Check the latest text from myPlan.'), findsOneWidget);
    expect(find.text('We believe.'), findsWidgets);
    expect(edits, isEmpty);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('myPlan reading prepares slides in the original card and rechecks revisions', (tester) async {
    await tester.runAsync(loadFonts);
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 42);
    final snapshot = sundayRundownSnapshot();
    const text = 'Aku percaya kepada Allah,\nBapa yang Mahakuasa.\n\nDan kepada Yesus Kristus.';
    final card = Item(id: 'creed', placeholder: 'Pengakuan Iman', libraryCategory: 'Liturgi',
        durationSeconds: 95, liturgyText: text, operatorNote: 'After the prayer');
    snapshot.rundowns.first.segments[3].items.add(card);
    show.onSnapshot(snapshot);
    show.onTelemetry(rundownTelemetry(slide: 0));
    final answer = core.answer;
    final created = <Presentation>[];
    core.answer = (r) {
      if (r.hasEditPresentation()) {
        created.add(r.editPresentation.ops.single.replace);
        return Response(done: Done(id: created.last.id, revision: Int64.ONE));
      }
      if (r.hasGetPresentation() && created.isNotEmpty && r.getPresentation.id == created.last.id) {
        return Response(presentation: PresentationDoc(presentation: created.last, revision: Int64.ONE));
      }
      return answer?.call(r);
    };
    await tester.pumpAndSettle();
    Future<void> tap(Finder f) async {
      await tester.ensureVisible(f.first);
      await tester.tap(f.first);
      await tester.pumpAndSettle();
    }
    final review = find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == 'myPlan · 1 card to review');
    await tap(review);
    expect(find.text('After the prayer'), findsOneWidget);
    await tap(find.text('Reading text'));
    expect(find.text(text), findsWidgets);
    await tap(find.text('Prepare slides'));
    expect(find.text(text), findsWidgets);
    await tap(find.text('Save to card'));
    final applied = edits.single.replace.segments[3].items.single;
    expect(applied.id, card.id);
    expect(applied.liturgyText, text);
    expect(applied.operatorNote, card.operatorNote);
    expect(applied.durationSeconds, 95);
    expect(applied.presentation.presentationId, created.single.id);
    expect(created.single.groups.single.slides, hasLength(2));
    await tap(find.text('Mark as reviewed'));
    expect(review, findsNothing);
    final changed = edits.single.replace.deepCopy()..revision = Int64(3);
    changed.segments[3].items.single.liturgyText = '$text\nJemaat: Amin.';
    show.onEvent(Event(rundownChanged: RundownChanged(id: changed.id, revision: changed.revision, rundown: changed)));
    await tester.pumpAndSettle();
    expect(review, findsOneWidget);
    expect(find.text('Prepare slides'), findsNothing);
    expect(created, hasLength(1));
    expect(edits, hasLength(1));
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('A myPlan note opens from Live, is read-only and follows the card through a move', (tester) async {
    await tester.runAsync(loadFonts);
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 29);
    final snapshot = sundayRundownSnapshot();
    final saved = snapshot.rundowns.first;
    const text = 'Show after the blood donation slide.';
    saved.segments[2].items.last
      ..operatorNote = text
      ..clarification = PlanClarification(question: 'Old question');
    show.onSnapshot(snapshot);
    show.onTelemetry(rundownTelemetry(slide: 0));
    await tester.pumpAndSettle();
    final review = find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == 'myPlan · 1 card to review');
    await tester.tap(review);
    await tester.pumpAndSettle();
    expect(find.text(text), findsOneWidget);
    expect(find.text('Old question'), findsNothing);
    expect(find.text('Ask the PIC'), findsNothing);
    expect(find.text('Attach file in myPlan'), findsNothing);
    expect(find.descendant(of: find.byType(EditInspector), matching: find.byType(EditableText)), findsNothing);
    expect(review, findsOneWidget, reason: 'opening a card is not a confirmation');
    await tester.tap(find.text('Mark as reviewed'));
    await tester.pumpAndSettle();
    expect(review, findsNothing);
    expect(edits, isEmpty);
    expect(core.sent, isEmpty);
    final window = flat(saved);
    final index = window.ids.indexOf('i5');
    expect(window.node.items[index].operatorNote, text);
    expect(window.node.items[window.ids.indexOf('i6')].operatorNote, isEmpty);
    final original = saved.segments.expand((s) => s.items).singleWhere((card) => card.id == 'i5');
    original
      ..durationSeconds = 0
      ..placement = PlanPlacement(anchorItemId: 'i6', position: PlanPosition.PLAN_POSITION_BEFORE, slideIndex: 0)
      ..clarification = PlanClarification(question: 'Which version?', answer: 'Sunday');
    final moved = rundownAfter(window, [PlaylistOp(move: ItemMove(from: index, to: index + 1))]);
    expect(flat(moved).node.items[index + 1].operatorNote, text);
    expect(moved.segments.expand((s) => s.items).singleWhere((card) => card.id == 'i5'), original);
    final undone = rundownAfter(window, [
      PlaylistOp(remove: index),
      PlaylistOp(insert: ItemInsert(index: index, item: window.node.items[index])),
    ], restore: original);
    expect(flat(undone).node.items[index].operatorNote, text);
    expect(undone.segments.expand((s) => s.items).singleWhere((card) => card.id == 'i5'), original);
    await key(tester, LogicalKeyboardKey.f12);
    show.onTelemetry(rundownTelemetry(id: 'b', slide: 0, item: 'i5'));
    await tester.pumpAndSettle();
    expect(find.textContaining(text), findsOneWidget);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('A late file and each revised myPlan handoff need review even when the card is offscreen', (tester) async {
    await tester.runAsync(loadFonts);
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 29);
    window(tester, const Size(1093, 566));
    final previous = core.answer;
    var version = 'one';
    core.answer = (r) {
      expectSync(r.hasPublishPlanAttachment(), isFalse);
      if (!r.hasListPlanAttachments()) return previous?.call(r);
      final query = r.listPlanAttachments;
      expectSync(query.itemId, isEmpty, reason: 'one list per document');
      return Response(planAttachments: PlanAttachmentList(files: [
        if (query.documentId == 'r1' && version.isNotEmpty)
          PlanAttachment(id: 'new', itemId: 'i7', version: version, name: 'Poster.pdf', mime: 'application/pdf'),
      ]));
    };
    final review = find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == 'myPlan · 1 card to review');
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(review);
    await tester.pumpAndSettle();
    expect(find.text('Poster.pdf'), findsOneWidget);
    expect(find.descendant(of: find.byType(Storyboard), matching: find.text('Pengumuman 01.jpg')).hitTestable(),
        findsOneWidget, reason: 'the rundown and inspector both reveal the card');
    expect(find.text('Add after card'), findsOneWidget);
    await tester.tap(find.text('Mark as reviewed'));
    await tester.pumpAndSettle();
    expect(review, findsNothing);
    await key(tester, LogicalKeyboardKey.f12);
    version = 'two';
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(review);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mark as reviewed'));
    await tester.pumpAndSettle();
    expect(review, findsNothing);
    final changed = sundayRundownSnapshot().rundowns.first..revision = Int64(2);
    changed.segments.last.items.first.operatorNote = 'After the prayer.';
    show.onEvent(Event(rundownChanged: RundownChanged(id: changed.id, revision: changed.revision, rundown: changed)));
    await tester.pumpAndSettle();
    expect(review, findsOneWidget);
    expect(find.text('After the prayer.'), findsOneWidget);
    await tester.tap(find.text('Mark as reviewed'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reviewed'));
    await tester.pumpAndSettle();
    expect(review, findsOneWidget);
    expect(edits, isEmpty);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Live has no editing: no remove or rename, and Delete or Alt+arrows change nothing', (tester) async {
    final (_, core, edits) = await live(tester, rundownTelemetry(slide: 0));
    expect(find.text('Lagu Kedua'), findsWidgets);
    expect(find.bySemanticsLabel(RegExp('^Remove ')), findsNothing);
    expect(find.byType(EditableText), findsNothing, reason: 'no field until a strip tool asks for one');
    await tester.tap(find.text('Bacaan Alkitab').first); // browsing the rundown
    await tester.pump();
    for (final k in [LogicalKeyboardKey.delete, LogicalKeyboardKey.backspace]) {
      await key(tester, k);
    }
    await key(tester, LogicalKeyboardKey.arrowDown, alt: true);
    expect(edits, isEmpty);
    expect(core.sent, isEmpty, reason: 'a click in the rundown only shows the item');
    await done(tester);
  });

  testWidgets('An item added in Edit is a card in Live at once and never goes on air by itself', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0));
    await key(tester, LogicalKeyboardKey.f12);
    await tester.tap(find.descendant(of: find.byType(EditInspector), matching: find.text('Add content')));
    await tester.pump();
    // the library's answer: one reading, added to the segment of the selected card
    core.answer = (r) => r.hasSearchLibrary()
        ? Response(libraryHits: LibraryHits(hits: [LibraryHit(id: 'r', name: 'Bacaan Alkitab', library: 'Ayat', slides: 3)]))
        : (r.hasEditRundown() ? () {
            edits.add(r.editRundown);
            final next = r.editRundown.replace.deepCopy()..revision = Int64(2);
            show.onEvent(Event(rundownChanged: RundownChanged(id: next.id, revision: next.revision, rundown: next)));
            return Response(done: Done(id: next.id, revision: next.revision));
          }() : null);
    await tester.enterText(find.byType(EditableText).last, 'bacaan');
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('Add to Praise & Worship'));
    await tester.pump();
    await tester.pump();
    expect(edits, hasLength(1));
    final segments = edits.single.replace.segments;
    final worship = segments.singleWhere((segment) => segment.id == 'g3');
    expect(worship.items.last.presentation.name, 'Bacaan Alkitab');
    expect(worship.items, hasLength(4));
    expect(segments.last.items.single.media.name, 'Pengumuman 01.jpg',
        reason: 'Edit names the current segment and inserts there, without modifying the last segment');
    expect(core.sent, isEmpty, reason: 'nothing goes on air by itself');

    await key(tester, LogicalKeyboardKey.f12); // back to Live
    expect(find.text('Bacaan Alkitab'), findsNWidgets(2), reason: 'the new card is in the rundown at once');
    expect(show.air.value.presentationId, 'a', reason: 'the song on air stays');
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('A picture removed while on air stays on air until the operator moves on', (tester) async {
    final t = rundownTelemetry(id: '', slide: null, item: 'i7', done: const ['i1', 'i2', 'i3', 'i4', 'i5', 'i6'])..background = r'D:\Media\Pengumuman 01.jpg';
    final (show, core, edits) = await live(tester, t);
    expect(show.liveItem, isNotNull);
    await key(tester, LogicalKeyboardKey.f12);
    final poster = find.descendant(of: find.byType(Storyboard), matching: find.text('Pengumuman 01.jpg')).last;
    await tester.ensureVisible(poster);
    await tester.tap(poster);
    await tester.pump();
    expect(find.bySemanticsLabel('Remove Pengumuman 01.jpg'), findsNothing);
    await tester.tap(find.bySemanticsLabel('Actions for Pengumuman 01.jpg'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove Pengumuman 01.jpg'));
    await tester.pump();
    await tester.pump();
    expect(edits, hasLength(1));
    expect(edits.single.replace.segments.last.items, isEmpty);
    expect(core.sent, isEmpty, reason: 'no clear: the picture stays on the screens');
    expect(show.air.value.background, r'D:\Media\Pengumuman 01.jpg');
    await done(tester);
  });

  testWidgets('F1 to F6 clear in Live and in Edit', (tester) async {
    final t = rundownTelemetry(slide: 1, message: 'Ulangi chorus', audio: r'D:\Audio\Piano 01.mp3', props: ['VIGNETE 1'])
      ..background = r'D:\Media\bg.mp4';
    final (_, core, _) = await live(tester, t);
    const keys = [
      (LogicalKeyboardKey.f2, Layer.LAYER_SLIDE),
      (LogicalKeyboardKey.f3, Layer.LAYER_BACKGROUND),
      (LogicalKeyboardKey.f4, Layer.LAYER_PROPS),
      (LogicalKeyboardKey.f5, Layer.LAYER_AUDIO),
      (LogicalKeyboardKey.f6, Layer.LAYER_MESSAGES),
      (LogicalKeyboardKey.f1, Layer.LAYER_ALL),
    ];
    for (final edit in [false, true]) {
      if (edit) await key(tester, LogicalKeyboardKey.f12);
      core.sent.clear();
      for (final (k, _) in keys) {
        await key(tester, k);
      }
      expect(core.sent, [for (final (_, l) in keys) LiveCommand(clear_8: l)], reason: edit ? 'in Edit' : 'in Live');
    }
    await done(tester);
  });

  testWidgets('Start again asks first while something is on air; Keep going changes nothing', (tester) async {
    final (show, core, _) = await live(tester, rundownTelemetry(slide: 0));
    await tester.tap(find.byType(ServiceSessionButton));
    await tester.pump();
    expect(find.text('Start the service again?'), findsOneWidget);
    await tester.tap(find.text('Keep going'));
    await tester.pump();
    expect(core.sent, isEmpty);

    await tester.tap(find.byType(ServiceSessionButton));
    await tester.pump();
    await tester.tap(find.text('Start again').last);
    await tester.pump();
    expect(core.sent, [LiveCommand(startOver: Empty())]);
    expect(show.air.value.presentationId, 'a', reason: 'the screens keep what is on air');

    core.sent.clear();
    await key(tester, LogicalKeyboardKey.space);
    expect(core.sent, [LiveCommand(goItemId: 'i1')], reason: 'Space starts the new service instead of advancing the closing slide');

    // nothing on air: it goes at once
    show.onTelemetry(rundownTelemetry(id: '', item: '', done: const []));
    await tester.pump();
    core.sent.clear();
    await tester.tap(find.byType(ServiceSessionButton));
    await tester.pump();
    expect(find.text('Start the service again?'), findsNothing);
    expect(core.sent, [LiveCommand(startOver: Empty())]);
    await done(tester);
  });

  testWidgets('Space walks across items and segments, past an empty segment, naming items by id', (tester) async {
    // Lagu Kedua's last slide in Praise & Worship; Firman is empty; Penutup's Lagu Kedua is next
    final (show, core, _) = await live(tester, rundownTelemetry(id: 'b', slide: 2, item: 'i5', done: const ['i1', 'i2', 'i3', 'i4']));
    await key(tester, LogicalKeyboardKey.space);
    expect(core.sent, [LiveCommand(goItemId: 'i6')]);

    // within an item the slide names its item
    show.onTelemetry(rundownTelemetry(id: 'b', slide: 0, item: 'i6'));
    await tester.pump();
    core.sent.clear();
    await key(tester, LogicalKeyboardKey.space);
    expect(core.sent, [LiveCommand(goSlide: GoSlide(presentationId: 'b', index: 1, itemId: 'i6'))]);

    // the last item of the rundown on to the picture in Pengumuman
    show.onTelemetry(rundownTelemetry(id: 'b', slide: 2, item: 'i6'));
    await tester.pump();
    core.sent.clear();
    await key(tester, LogicalKeyboardKey.space);
    expect(core.sent, [LiveCommand(goItemId: 'i7')]);
    await done(tester);
  });

  testWidgets('Edit: a card dragged into another segment; a segment added, renamed and moved; template items stay', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0));
    await key(tester, LogicalKeyboardKey.f12);
    // Bacaan Alkitab (Praise & Worship) dropped on Lagu Kedua in Penutup: before it
    final from = tester.getCenter(find.text('Bacaan Alkitab').first);
    final to = tester.getCenter(find.text('Lagu Kedua').last);
    final g = await tester.startGesture(from);
    await tester.pump(const Duration(milliseconds: 50));
    for (var k = 1; k <= 10; k++) {
      await g.moveTo(Offset.lerp(from, to, k / 10)!);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await tester.pump();
    await tester.pump();
    expect(edits, hasLength(1));
    String names(Segment x) => x.items.map((i) => i.hasPresentation() ? i.presentation.name : i.media.name).join(', ');
    expect(names(edits.last.replace.segments[4]), 'Bacaan Alkitab, Lagu Kedua');
    expect(names(edits.last.replace.segments[2]), 'Lagu Pembuka, Lagu Kedua');
    expect(core.sent, isEmpty);

    await tester.ensureVisible(find.text('Add segment'));
    await tester.pump();
    await tester.tap(find.text('Add segment'));
    await tester.pumpAndSettle();
    expect(edits, hasLength(1), reason: 'opening a field must not create a placeholder');
    await tester.enterText(find.byType(EditableText).last, 'Batal');
    await key(tester, LogicalKeyboardKey.delete);
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(edits, hasLength(1));
    await tester.tap(find.text('Add segment'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).last, '  Pengumpulan  ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(edits, hasLength(2));
    expect(edits.last.replace.segments.last.name, 'Pengumpulan');
    Finder actions(String name) => find.byWidgetPredicate((w) => w is MpActionMenu && w.label == 'Actions for $name');
    await tester.ensureVisible(actions('Pengumpulan'));
    await tester.pump();
    await tester.tap(actions('Pengumpulan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rename'));
    await tester.pump();
    final rename = find.byWidgetPredicate((w) => w is MpTextField && w.name == 'Segment name');
    expect(tester.widget<MpTextField>(rename).focusNode.hasFocus, isTrue);
    await tester.enterText(rename, 'Persembahan');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.pump();
    expect(edits.last.replace.segments.last.name, 'Persembahan');
    await tester.ensureVisible(actions('Persembahan'));
    await tester.pump();
    await tester.tap(actions('Persembahan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move up'));
    await tester.pump();
    await tester.pump();
    expect(edits.last.replace.segments.map((x) => x.name).toList().sublist(5), ['Persembahan', 'Pengumuman']);
    // Pre-service holds the template's picture: it cannot be removed here
    await tester.ensureVisible(actions('Pre-service'));
    await tester.tap(actions('Pre-service'));
    await tester.pumpAndSettle();
    final removes = find.byWidgetPredicate((w) => w is MpButton && w.label == 'Remove segment' && w.onPressed == null);
    expect(removes, findsWidgets);
    expect(show.lib.value.rundown('r1')!.segments.first.items.single.level, ItemLevel.ITEM_LEVEL_TEMPLATE);
    await done(tester);
  });
}
