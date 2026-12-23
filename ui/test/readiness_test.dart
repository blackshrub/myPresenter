import 'package:fixnum/fixnum.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart';
import 'package:mypresenter_ui/edit/storyboard.dart';
import 'package:mypresenter_ui/health/gauge.dart';
import 'package:mypresenter_ui/l10n/strings_en.dart';
import 'package:mypresenter_ui/plan/check.dart';
import 'package:mypresenter_ui/plan/plan.dart';
import 'package:mypresenter_ui/show/output_status.dart' show ReceiverStatus;
import 'package:mypresenter_ui/show/playlist_pane.dart' show RundownRail;
import 'package:mypresenter_ui/state/show.dart';

import 'plan_test.dart' show PlanCore, done, planning;
import 'support.dart';

void main() {
  setUpAll(loadFonts);

  testWidgets('The score counts promised material, not spoken prayers or an empty template', (tester) async {
    final core = PlanCore()..protocolMinor = 33;
    final snap = sundayRundownSnapshot();
    final doc = snap.rundowns.first;
    final cards = doc.segments[3].items;
    cards.addAll([
      Item(id: 'prayer', placeholder: 'Opening prayer', libraryCategory: 'Liturgi'),
      Item(id: 'talk', placeholder: 'Sermon', libraryCategory: 'PPT'),
      Item(id: 'upload-one', placeholder: 'Easter', libraryCategory: 'PPT'),
      Item(id: 'song', placeholder: 'Song 1', libraryCategory: 'Song'),
      Item(id: 'notes', stageNote: 'Hand over the microphone'),
      Item(id: 'clip', placeholder: 'Slides', libraryCategory: 'Media'),
    ]);
    final file = PlanAttachment(id: 'f1', version: 'v1', name: 'Slides.pdf', itemId: 'clip');
    var received = false;
    core.answer = (r) => !r.hasListPlanAttachments() ? null :
        Response(planAttachments: PlanAttachmentList(files: received && r.listPlanAttachments.documentId == doc.id ? [file] : []));
    final show = ShowController(core)..onSnapshot(snap);
    core.show = show;
    final view = EditView(show)..show_(EditKind.rundown, id: doc.id);
    addTearDown(view.dispose);
    final plan = view.plan;
    await tester.pump();
    await plan.runCheck();
    expect(plan.coverage.activities, 4);
    expect(plan.readiness, (total: 9, clear: 7, review: 0, blocked: 2, score: 77));
    received = true;
    await tester.pump(const Duration(seconds: 5));
    expect(plan.coverage.activities, 3);
    expect(plan.readiness, (total: 10, clear: 7, review: 0, blocked: 3, score: 70));
    expect(plan.cardIssues.values.map((f) => f.kind), unorderedEquals([
      FindingKind.waitingForFile, FindingKind.unplacedFile, FindingKind.missingSong,
    ]));
    final finished = doc.deepCopy()..revision = Int64(2);
    for (final card in finished.segments[3].items.where((c) => ['upload-one', 'song', 'clip'].contains(c.id))) {
      card.presentation = PresentationItem(presentationId: songA().id);
    }
    show.onEvent(Event(rundownChanged: RundownChanged(id: doc.id, revision: finished.revision, rundown: finished)));
    expect(plan.readiness, isNull, reason: 'the previous result cannot confirm a changed document');
    await plan.runCheck();
    expect(plan.readiness!.score, 100);
    expect(plan.coverage.waiting, isEmpty);
    expect(core.sent, isEmpty);
  });

  testWidgets('An operator upload is not a second handoff unless myPlan adds instructions', (tester) async {
    final core = PlanCore()..protocolMinor = 33;
    final snap = sundayRundownSnapshot();
    final doc = snap.rundowns.first;
    final card = Item(id: 'upload-test', presentation: PresentationItem(presentationId: 'plan-deck-test-v1'));
    doc.segments[3].items.add(card);
    final file = PlanAttachment(id: 'test', version: 'v1', itemId: card.id, name: 'Sermon.pdf');
    core.answer = (r) => r.hasListPlanAttachments() ? Response(planAttachments: PlanAttachmentList(files: [file])) : null;
    final show = ShowController(core)..onSnapshot(snap);
    core.show = show;
    final view = EditView(show)..show_(EditKind.rundown, id: doc.id);
    addTearDown(view.dispose);
    await tester.pump(const Duration(milliseconds: 1));
    expect(view.materials.files(doc, card), [file]);
    expect(view.materials.pending(doc, card), isNull);
    expect(view.materials.pending(doc, card.deepCopy()..operatorNote = 'Slide 2 first'), isTrue);
    expect(view.materials.pending(doc, card.deepCopy()..presentation.presentationId = 'plan-deck-test-v0'), isTrue);

    // A booth edit rotates the file version without changing the deck on this card.
    final edited = file.deepCopy()
      ..name = 'Sermon.pptx'
      ..presentationId = card.presentation.presentationId
      ..version = 'v2';
    core.answer = (r) => r.hasListPlanAttachments() ? Response(planAttachments: PlanAttachmentList(files: [edited])) : null;
    await tester.pump(const Duration(seconds: 5));
    expect(view.materials.files(doc, card), [edited]);
    expect(view.materials.pending(doc, card), isNull);
    expect(view.materials.pending(doc, card.deepCopy()..operatorNote = 'Slide 2 first'), isTrue);
  });

  testWidgets('Select a song from Readiness fills the original card in place', (tester) async {
    window(tester, const Size(1366, 768));
    final core = PlanCore()..protocolMinor = 33;
    final snap = sundayRundownSnapshot();
    final doc = snap.rundowns.first;
    final song = songA();
    final waiting = Item(id: 'missing', placeholder: 'Pembuka', libraryCategory: 'Song',
      durationSeconds: 78, operatorNote: 'Chorus first');
    doc.segments[3].items.add(waiting);
    final show = ShowController(core)..onSnapshot(snap);
    core.show = show;
    show.onTelemetry(rundownTelemetry());
    core.answer = (r) {
      if (!r.hasEditRundown()) return null;
      final saved = r.editRundown.replace.deepCopy()..revision = Int64(2);
      show.onEvent(Event(rundownChanged: RundownChanged(id: saved.id, revision: saved.revision, rundown: saved)));
      return Response(done: Done(id: saved.id, revision: saved.revision));
    };
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    core.sent.clear();
    await tester.tap(find.byType(HealthGauge));
    await tester.pumpAndSettle();
    final action = find.descendant(of: find.byType(CheckPanel), matching: find.textContaining('Select a song', findRichText: true));
    await tester.ensureVisible(action);
    await tester.pumpAndSettle();
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(find.byType(CheckPanel), findsNothing);
    expect(core.requests.lastWhere((r) => r.hasSearchLibrary()).searchLibrary.query, waiting.placeholder);
    await tester.tap(find.text('Use this song'));
    await tester.pumpAndSettle();
    final saved = core.requests.singleWhere((r) => r.hasEditRundown()).editRundown.replace;
    final cards = saved.segments[3].items;
    expect(cards.length, doc.segments[3].items.length);
    expect(cards.last, waiting.deepCopy()..planningTitle = waiting.placeholder
        ..presentation = PresentationItem(presentationId: song.id, name: song.name));
    expect(find.text('Use this song'), findsNothing);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('A shared wrap shows one source line and keeps each screen as a direct target', (tester) async {
    final core = await planning(tester, size: const Size(1366, 768));
    const line = 'The same line on two outputs';
    core.findings = [for (final (name, lines) in [('Screen', 3.0), ('Broadcast', 2.0)])
      CheckFinding(kind: CheckKind.CHECK_KIND_LOWER_THIRD_WRAP, item: 1, presentationId: 'a',
        slideId: 'a2', slide: 1, screen: name, text: line, value: lines),
    ];
    await tester.tap(find.byType(HealthGauge));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check content'));
    await tester.pumpAndSettle();
    final panel = tester.widget<CheckPanel>(find.byType(CheckPanel));
    final source = find.textContaining(line, findRichText: true);
    expect(source, findsOneWidget);
    final target = find.text('Broadcast · 2 lines');
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    expect(find.text('Audience · 3 lines'), findsOneWidget);
    await tester.tap(target);
    await tester.pumpAndSettle();
    expect(find.byType(CheckPanel), findsNothing);
    expect(panel.plan.focusFinding.value?.screen, 'Broadcast');
    expect(panel.plan.focusSlide.value, 1);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Contrast shows one action and preserves the time and the output of each slide', (tester) async {
    final core = await planning(tester, size: const Size(1366, 768));
    core.findings = [
      for (var page = 0; page < 8; page++)
        CheckFinding(kind: CheckKind.CHECK_KIND_LOWER_THIRD_WRAP, item: 1, presentationId: 'a',
          slideId: 'a$page', slide: page, screen: 'Screen', text: 'A long line on page $page', value: 2),
      for (final (name, file, value, time) in [('Screen', 'a.jpg', 24.0, 0.0), ('Broadcast', 'b.mp4', 32.0, 11.6)])
        CheckFinding(kind: CheckKind.CHECK_KIND_LOW_CONTRAST, item: 1, presentationId: 'a',
          slideId: 'a2', slide: 1, screen: name, text: file, value: value, at: time, limit: 45),
    ];
    await tester.tap(find.byType(HealthGauge));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check content'));
    await tester.pumpAndSettle();
    final panel = tester.widget<CheckPanel>(find.byType(CheckPanel));
    expect(find.textContaining('The text is hard to read.', findRichText: true), findsOneWidget);
    final target = find.text('Broadcast · 0:11.6');
    expect(target.hitTestable(), findsOneWidget, reason: 'contrast comes before a long list of wraps');
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('Broadcast · At 0:11.6, text contrast is 32')), findsOneWidget);
    await tester.tap(target);
    await tester.pumpAndSettle();
    expect(panel.plan.focusFinding.value?.screen, 'Broadcast');
    expect(panel.plan.focusFinding.value?.at, 11.6);
    expect(panel.plan.focusSlide.value, 1);
    expect(find.text('Broadcast · Slide 2'), findsOneWidget);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Readiness identifies the exact reprise and sends a shared file to the front', (tester) async {
    window(tester, const Size(1366, 768));
    final core = PlanCore()..protocolMinor = 56;
    final snap = sundayRundownSnapshot();
    final doc = snap.rundowns.first;
    final show = ShowController(core)..onSnapshot(snap)..onTelemetry(rundownTelemetry(slide: 0));
    core.show = show;
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    final plan = tester.widget<HealthGauge>(find.byType(HealthGauge)).plan!;
    final ids = flat(doc).ids;
    plan.check.value = CheckRun(doc.id, plan.playlist!.revision, session: '', displayVersion: show.displayVersion.value, findings: [
      Finding(FindingKind.media, ids.indexOf('i1'), text: 'intro.png'),
      Finding(FindingKind.media, ids.indexOf('i3'), segmentId: 'g3', text: r'D:\Backgrounds\sky.png'),
      Finding(FindingKind.media, ids.indexOf('i6'), text: 'closing.png'),
    ]);
    await tester.pumpAndSettle();
    core.sent.clear();
    final shared = find.bySemanticsLabel(RegExp('Readiness.*Lagu Kedua.*sky.png'));
    await tester.ensureVisible(shared);
    await tester.pumpAndSettle();
    await tester.tap(shared);
    await tester.pumpAndSettle();
    final panel = tester.widget<CheckPanel>(find.byType(CheckPanel));
    expect(panel.priorityItem, ids.indexOf('i3'));
    expect(find.bySemanticsLabel(RegExp('Lagu Kedua · Penutup · 1')), findsWidgets);
    expect(find.textContaining('Backgrounds', findRichText: true), findsNothing);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Several missing files on one card share one sentence and keep one line per slide', (tester) async {
    window(tester, const Size(1920, 1032));
    final core = PlanCore()..protocolMinor = 56;
    final snap = sundayRundownSnapshot();
    final doc = snap.rundowns.first;
    final show = ShowController(core)..onSnapshot(snap)..onTelemetry(rundownTelemetry(slide: 0));
    core.show = show;
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    final plan = tester.widget<HealthGauge>(find.byType(HealthGauge)).plan!;
    final item = flat(doc).ids.indexOf('i6');
    plan.check.value = CheckRun(doc.id, plan.playlist!.revision, session: '', displayVersion: show.displayVersion.value, findings: [
      for (final (i, name) in ['welcome.jpg', 'offering.png'].indexed)
        Finding(FindingKind.media, item, slide: i, slideId: 'b${i + 1}', text: 'C:\\Media\\$name'),
    ]);
    await tester.tap(find.byType(HealthGauge));
    await tester.pumpAndSettle();
    expect(find.text('The booth computer cannot find these files. The slides play without them.'), findsOneWidget);
    expect(find.text('Slide 1  welcome.jpg', findRichText: true), findsOneWidget);
    expect(tester.getRect(find.byType(CheckPanel)).right, lessThan(1440), reason: 'the monitors and End Live stay in view');
    final row = find.bySemanticsLabel(RegExp('Slide 2. The booth computer cannot find “offering.png”'));
    expect(row, findsOneWidget, reason: 'each line stays complete for a screen reader');
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.byType(CheckPanel), findsNothing, reason: 'the line leads to its slide');
    await done(tester);
  });

  testWidgets('During Live an edit is checked by itself and the cards that did not change keep their findings', (tester) async {
    window(tester, const Size(1366, 768));
    final core = PlanCore()..protocolMinor = 39;
    core.answer = (r) => r.hasGetLooks() ? Response(looks: LookList()) : null;
    final snap = sundayRundownSnapshot();
    final show = ShowController(core)..onSnapshot(snap)..onTelemetry(rundownTelemetry(slide: 0));
    core.show = show;
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    final plan = tester.widget<HealthGauge>(find.byType(HealthGauge)).plan!;
    int wire(Rundown r, String id) => r.segments.expand((g) => g.items).map((i) => i.id).toList().indexOf(id);
    List<CheckFinding> found(Rundown r) => [
      CheckFinding(kind: CheckKind.CHECK_KIND_LOW_CONTRAST, item: wire(r, 'i6'), presentationId: 'b', slideId: 'b2', slide: 1,
          screen: 'Broadcast', value: 21, limit: 45),
      CheckFinding(kind: CheckKind.CHECK_KIND_MEDIA_MISSING, item: wire(r, 'i7'), text: 'Pengumuman 01.jpg'),
    ];
    final saved = snap.rundowns.first;
    core.findings = found(saved);
    await plan.runCheck();
    await tester.pumpAndSettle();
    final mark = find.descendant(of: find.byType(RundownRail), matching: find.text('File missing'));
    expect(mark, findsNothing, reason: 'its segment is folded and carries the mark');
    final segment = find.bySemanticsLabel(RegExp('^Pengumuman, .*File missing'));
    expect(segment, findsOneWidget);
    await tester.tap(segment);
    await tester.pumpAndSettle();
    expect(mark, findsOneWidget, reason: 'the card in Live has the same mark as in Edit');
    core.requests.clear();

    // Another card arrives above both findings while the slide is on air.
    final longer = saved.deepCopy()..revision = Int64(2);
    longer.segments.first.items.add(Item(id: 'new', media: MediaItem(name: 'New', path: 'new.png', standalone: true)));
    core.findings = found(longer);
    show.onEvent(Event(rundownChanged: RundownChanged(id: 'r1', revision: Int64(2), rundown: longer)));
    Map<FindingKind, int> now() => {for (final f in plan.currentCheck?.findings ?? const <Finding>[]) f.kind: f.item};
    final ids = flat(longer).ids;
    final expected = {FindingKind.contrast: ids.indexOf('i6'), FindingKind.media: ids.indexOf('i7')};
    expect(now(), expected, reason: 'before the next answer');
    expect(plan.checkFilesNeeded, isTrue);
    await tester.pump();
    expect(mark, findsOneWidget);
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    expect(core.requests.where((r) => r.hasCheckRundownFiles()), hasLength(1));
    expect(core.requests.where((r) => r.hasCheckPlaylist()), isEmpty, reason: 'the booth draws no slides during a service');
    expect(now(), expected);
    expect(plan.checkFilesNeeded, isFalse);

    // The edit replaces the missing file: that card waits for its own answer.
    final repaired = longer.deepCopy()..revision = Int64(3);
    repaired.segments.last.items.last.media.path = r'D:\Media\here.jpg';
    core.findings = [];
    show.onEvent(Event(rundownChanged: RundownChanged(id: 'r1', revision: Int64(3), rundown: repaired)));
    expect(now().keys, [FindingKind.contrast]);
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    expect(now().keys, [FindingKind.contrast], reason: 'the file check cannot judge a slide layout');
    expect(mark, findsNothing);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Live Readiness keeps the service while Edit prepares a different rundown', (tester) async {
    window(tester, const Size(1366, 768));
    final core = PlanCore()..protocolMinor = 39;
    core.answer = (r) => r.hasGetLooks() ? Response(looks: LookList()) : null;
    final snap = sundayRundownSnapshot();
    for (final screen in snap.screens) {
      screen..width = 1280..height = 720;
    }
    snap.rundowns.add(Rundown(id: 'tomorrow', name: 'Monday', revision: Int64.ONE, segments: [
      Segment(id: 'later', name: 'Welcome', items: [
        Item(id: 'later1', media: MediaItem(name: 'Next morning', path: 'morning.png', standalone: true)),
      ]),
    ]));
    final show = ShowController(core)..onSnapshot(snap)..onTelemetry(rundownTelemetry(slide: 0));
    core.show = show;
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    core.sent.clear();
    final gauge = find.byType(HealthGauge);
    PlanController scope() => tester.widget<HealthGauge>(gauge).plan!;
    final active = scope();
    final doc = snap.rundowns.first;
    final index = flat(doc).ids.indexOf('i6');
    final wire = doc.segments.expand((g) => g.items).map((i) => i.id).toList().indexOf('i6');
    core.findings = [CheckFinding(kind: CheckKind.CHECK_KIND_LOW_CONTRAST, item: wire,
        presentationId: 'b', slideId: 'b2', slide: 1, screen: 'Broadcast', value: 21, limit: 45,
        text: 'background.mp4', at: 7.5)];
    await active.runCheck();
    final saved = active.currentCheck;
    expect(saved?.playlistId, 'r1');
    expect(saved?.findings?.single.item, index);
    await tester.sendKeyEvent(LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Monday').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next morning').first);
    await tester.pumpAndSettle();
    expect(scope().id, 'tomorrow');
    final selection = scope().selectedItem.value;
    expect(selection, isNotNull);
    core.findings.clear();
    await scope().runCheck();
    final other = scope().currentCheck;
    expect(other?.playlistId, 'tomorrow');
    await tester.sendKeyEvent(LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    expect(scope().id, 'r1');
    expect(scope().currentCheck, same(saved));
    expect(scope().materials, same(active.materials));
    await tester.tap(gauge);
    await tester.pumpAndSettle();
    expect(find.textContaining('The text is hard to read.', findRichText: true), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.sendKeyEvent(LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    expect(scope().currentCheck, same(other));
    expect(scope().selectedItem.value, selection);
    await tester.sendKeyEvent(LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    await tester.tap(gauge);
    await tester.pumpAndSettle();
    final warning = find.textContaining('The text is hard to read.', findRichText: true);
    await tester.ensureVisible(warning);
    await tester.pumpAndSettle();
    await tester.tap(warning);
    await tester.pumpAndSettle();
    final editor = tester.widget<CardDisplayPane>(find.byType(CardDisplayPane));
    expect(editor.style.item.itemId, 'i6');
    expect(editor.style.screen, 'bc');
    expect(editor.style.start, 1);
    expect(find.text('Color'), findsOneWidget, reason: 'a hidden glyph is hard to pick on the canvas');
    final samples = core.requests.where((r) => r.hasRenderOutput() && r.renderOutput.screenId == 'bc' &&
        r.renderOutput.hasBackgroundSample()).map((r) => r.renderOutput.backgroundSample);
    expect(samples, contains(BackgroundSample(path: 'background.mp4', atMs: 7500)));
    expect(scope().currentCheck, same(saved));
    expect(scope().selectedItem.value, index);
    expect(scope().focusFinding.value?.screen, 'Broadcast');
    expect(scope().focusSlide.value, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(EditInspector), findsOneWidget);
    expect(scope().selectedItem.value, index);
    expect(core.requests.where((r) => r.hasEditRundown()), isEmpty);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Readiness keeps the next action steady as receivers return and content is checked', (tester) async {
    window(tester, const Size(1366, 768));
    final core = PlanCore()..protocolMinor = 46;
    final report = HealthReport(score: 100, checkedMs: Int64(1), level: HealthLevel.HEALTH_LEVEL_OK);
    core.answer = (r) => r.hasGetHealth() ? Response(health: report) : null;
    final (show, _) = await loadedRundown(tester, fake: core);
    core.show = show;
    final live = rundownTelemetry(slide: 2);
    live.outputs
      ..clear()
      ..add(OutputState(screenId: 'bc'));
    show.onTelemetry(live);
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    core.sent.clear();
    final gauge = find.byType(HealthGauge);
    final check = find.text('Check content');
    final system = find.text('System 100');
    final receivers = find.byType(ReceiverStatus);
    await tester.tap(gauge);
    await tester.pumpAndSettle();
    final target = tester.getCenter(check);
    final panel = tester.getTopLeft(find.byType(CheckPanel));
    expect(find.textContaining('a spare screen'), findsOneWidget);
    expect(tester.getCenter(receivers).dy, lessThan(target.dy), reason: 'a screen without a picture comes before the files');
    expect(tester.getCenter(system).dy, greaterThan(target.dy));
    expect(find.text('Screen receivers'), findsNothing, reason: 'The advice is visible before opening the details');
    expect(find.bySemanticsLabel(RegExp('Readiness. 1 thing to check. .*Not connected to a screen: Broadcast')), findsOneWidget);

    final restored = live.deepCopy();
    restored.outputs.single.receivers = 1;
    show.onTelemetry(restored);
    await tester.pumpAndSettle();
    expect(tester.getCenter(check), target);
    expect(find.textContaining('a spare screen').hitTestable(), findsNothing);
    await tester.tapAt(target);
    await tester.pumpAndSettle();
    expect(find.text('Content · 7 of 7 cards ready'), findsOneWidget);
    expect(tester.getTopLeft(find.byType(CheckPanel)), panel);
    show.onTelemetry(live);
    await tester.pumpAndSettle();
    expect(find.textContaining('a spare screen'), findsOneWidget);
    expect(find.text('Content · 7 of 7 cards ready'), findsOneWidget);
    expect(tester.getTopLeft(find.byType(CheckPanel)), panel);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(receivers, findsNothing);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('The compact title says Ready or counts what to check, and never shows a bare score', (tester) async {
    window(tester, const Size(1024, 650));
    final core = PlanCore();
    core.answer = (r) => r.hasGetHealth() ? Response(
        health: HealthReport(score: 100, checkedMs: Int64(1), level: HealthLevel.HEALTH_LEVEL_OK)) : null;
    final show = ShowController(core)..onSnapshot(sundayRundownSnapshot());
    core.show = show;
    show.onTelemetry(rundownTelemetry());
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    final gauge = find.byType(HealthGauge);
    Finder label(String text) => find.descendant(of: gauge, matching: find.text(text));
    expect(label('Readiness'), findsOneWidget, reason: 'the files are not checked yet');
    final alone = rundownTelemetry();
    alone.outputs[1].receivers = 0;
    show.onTelemetry(alone);
    await tester.pumpAndSettle();
    expect(label('1 thing to check'), findsOneWidget);
    expect(find.descendant(of: gauge, matching: find.textContaining('100')), findsNothing);
    show.onTelemetry(rundownTelemetry());
    show.updateReady.value = '1.2.3';
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpAndSettle();
    expect(label('Ready'), findsOneWidget, reason: 'BG Only is not a screen that a service uses');
    await tester.tap(gauge);
    await tester.pumpAndSettle();
    expect(find.text('Slide layouts not checked'), findsOneWidget);
    expect(find.text('System 100'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(CheckPanel), findsNothing);
    expect(tester.takeException(), isNull);
    await done(tester);
  });

  testWidgets('One image that several cards miss is one finding, and one replacement repairs them all', (tester) async {
    window(tester, const Size(1920, 1032));
    final core = PlanCore()..protocolMinor = 37;
    final snapshot = sundayRundownSnapshot();
    final rundown = snapshot.rundowns.first;
    const missing = 'D:/Media/0f8d2c1e-6b7a-4c55-9a51-7d3f0c1b2a99.png';
    final songs = rundown.segments.expand((g) => g.items).where((i) => i.hasPresentation()).take(3).toList();
    for (final card in songs) {
      card.presentation.backgroundPath = missing;
    }
    final rows = rundown.segments.expand((g) => g.items).toList();
    core.findings = [for (final card in songs) CheckFinding(kind: CheckKind.CHECK_KIND_MEDIA_MISSING, item: rows.indexOf(card), text: missing)];
    final show = ShowController(core)..onSnapshot(snapshot);
    core.show = show;
    show.onTelemetry(rundownTelemetry(slide: null));
    await tester.pumpWidget(app(show, locale: const Locale('id')));
    show.onTelemetry(rundownTelemetry(slide: 0));
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(HealthGauge));
    await tester.pumpAndSettle();
    expect(find.text('1 gambar hilang di 3 kartu', findRichText: true), findsOneWidget);
    expect(find.textContaining('0f8d2c1e', findRichText: true), findsNothing, reason: 'a file ID tells the operator nothing');
    expect(find.text('Temukan file…'), findsOneWidget);
    show.onTelemetry(telemetry(id: '', item: 0)); // The card on air keeps its file, so stop first.
    final view = tester.widget<RundownFindings>(find.byType(RundownFindings)).view;
    view.show_(EditKind.rundown, id: rundown.id);
    await view.plan.runCheck(filesOnly: true);
    core.answer = (r) {
      if (r.hasImportMedia()) return Response(done: Done(id: 'D:/myPresenter/imports/media/new.png'));
      if (!r.hasEditRundown()) return null;
      final next = r.editRundown.replace.deepCopy()..revision += Int64.ONE;
      show.onEvent(Event(rundownChanged: RundownChanged(id: next.id, revision: next.revision, rundown: next)));
      return Response(done: Done(id: next.id, revision: next.revision));
    };
    final run = view.plan.check.value!;
    await view.repairCheckedMedia(run, run.findings!.first, 'D:/Downloads/new.png', SEn());
    expect(core.requests.where((r) => r.hasEditRundown()), hasLength(1));
    final saved = show.lib.value.rundown(rundown.id)!.segments.expand((g) => g.items);
    expect(saved.where((i) => i.presentation.backgroundPath == 'D:/myPresenter/imports/media/new.png'), hasLength(3));
    expect(view.plan.openThings, 0);
    await tester.pumpAndSettle();
    await done(tester);
  });
}
