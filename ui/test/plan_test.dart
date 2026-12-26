// The Plan workspace against a fake core that answers search, playlist edits and the check the way
// the real one does (the real one: test/integration/plan_test.dart), and what playlist edits do to
// the Show workspace's live item. Its golden images are Linux renders like test/golden_test.dart's;
// regenerate with flutter test --update-goldens test/plan_test.dart and review the diff.

import 'dart:async';
import 'dart:io';

import 'package:fixnum/fixnum.dart';
import 'package:flutter/semantics.dart' show DebugSemanticsDumpOrder;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide Action, Element, Image;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/client.dart' show CoreError, Link;
import 'package:mypresenter_ui/api/pb/api.pb.dart' hide Align;
import 'package:mypresenter_ui/design/theme.dart';
import 'package:mypresenter_ui/design/widgets.dart';
import 'package:mypresenter_ui/health/gauge.dart';
import 'package:mypresenter_ui/health/health.dart';
import 'package:mypresenter_ui/l10n/strings.dart';
import 'package:mypresenter_ui/l10n/strings_en.dart' show SEn;
import 'package:mypresenter_ui/plan/check.dart' show CheckPanel;
import 'package:mypresenter_ui/plan/plan.dart';
import 'package:mypresenter_ui/edit/storyboard.dart';
import 'package:mypresenter_ui/settings/settings_sheet.dart';
import 'package:mypresenter_ui/show/playlist_pane.dart' show MpMenu;
import 'package:mypresenter_ui/state/show.dart';

import 'support.dart';

/// Song A with a second arrangement: chorus and bridge only.
Presentation songA2() => songA()..arrangements.add(Arrangement(id: 'short', name: 'Singkat', groups: ['a-c', 'a-b']));

/// The speaker's deck the fake import brings in: picture slides with their text kept beside them.
Presentation importedDeck() {
  final texts = [
    ['BERANI MELANGKAH', 'Seminar Pemuda • Sesi 2: Iman yang Bertindak'],
    ['EMPAT LANGKAH PRAKTIS', 'Mulai dari hal kecil', 'Cari teman seperjalanan'],
    ['KASIH ITU SABAR', 'Kasih itu sabar; kasih itu murah hati'],
  ];
  return Presentation(
    id: 'deck',
    name: 'berani-melangkah',
    library: 'Song',
    groups: [
      Group(
        id: 'deck-g',
        name: 'Slides',
        slides: [
          for (final (i, t) in texts.indexed)
            Slide(
              id: 'deck-s${i + 1}',
              label: t.first,
              enabled: true,
              size: [1920, 1080],
              elements: [Element(image: Image(name: 'Slide', rect: [0, 0, 1920, 1080], path: 'C:/imports/${i + 1}.png'))],
              sourceText: SourceText(paragraphs: t),
            ),
        ],
      ),
    ],
  );
}

/// A fake core that also searches, applies playlist edits (the event before the answer, as the real
/// core sends them) and answers the check with [findings].
class PlanCore extends FakeCore {
  late ShowController show;
  final requests = <Request>[];
  var revision = 1;
  var findings = <CheckFinding>[];
  var suggestions = <Correction>[];
  var imported = false;
  Future<void>? holdCheck;
  bool deferBackgroundCheck = false;

  @override
  Future<Response> request(Request r, {Duration timeout = const Duration(seconds: 5)}) async {
    requests.add(r);
    if (r.hasGetPresentation() && r.getPresentation.id == 'a') {
      return Response(
        presentation: PresentationDoc(presentation: songA2(), revision: Int64(1)),
      );
    }
    if (r.hasSearchLibrary()) {
      final q = fold(r.searchLibrary.query).$1;
      final hits = <LibraryHit>[];
      for (final p in [songA2(), songB(), reading(), if (imported) importedDeck()]) {
        final lines = [
          for (final s in p.groups.expand((g) => g.slides)) ...[
            ...s.elements.where((e) => e.hasText()).expand((e) => e.text.text.split('\n')),
            ...s.sourceText.paragraphs,
          ],
        ];
        final title = fold(p.name).$1.contains(q);
        final line = title ? lines.first : lines.where((l) => fold(l).$1.contains(q)).firstOrNull;
        if (title || line != null) {
          hits.add(
            LibraryHit(
              id: p.id,
              name: p.name,
              library: p.library,
              slides: slideCount(p),
              line: line,
              title: title && q.isNotEmpty,
            ),
          );
        }
      }
      return Response(
        libraryHits: LibraryHits(hits: hits, total: hits.length),
      );
    }
    if (r.hasEditPlaylist()) {
      final e = r.editPlaylist;
      if (e.baseRevision != Int64(revision)) throw StateError('stale ${e.baseRevision}');
      revision++;
      show.onEvent(
        Event(
          playlistChanged: PlaylistChanged(id: e.id, revision: Int64(revision), ops: e.ops),
        ),
      );
      return Response(done: Done(revision: Int64(revision)));
    }
    if (r.hasCheckPlaylist() || r.hasCheckRundownFiles()) {
      final filesOnly = r.hasCheckRundownFiles();
      final id = (filesOnly ? r.checkRundownFiles : r.checkPlaylist).playlistId;
      final revision = show.lib.value.playlist(id)!.revision;
      if (!filesOnly && holdCheck != null) await holdCheck;
      if (!filesOnly && r.checkPlaylist.background && deferBackgroundCheck) {
        throw CoreError(ErrorCode.ERROR_CODE_CHECK_DEFERRED, 'waiting for idle outputs');
      }
      return Response(
        playlistCheck: PlaylistCheck(
          playlistId: id,
          revision: revision,
          findings: filesOnly ? findings.where((f) => f.kind == CheckKind.CHECK_KIND_MEDIA_MISSING) : findings,
          slides: filesOnly ? 0 : 14,
          milliseconds: 230,
        ),
      );
    }
    if (r.hasGetPresentation() && r.getPresentation.id == 'deck') {
      return Response(presentation: PresentationDoc(presentation: importedDeck(), revision: Int64(1)));
    }
    if (r.hasImportDeck()) {
      imported = true;
      // a deck in fonts this PC lacks, drawn by our renderer
      return Response(
        deckImported: DeckImported(
          presentationId: 'deck',
          revision: Int64(1),
          slides: 8,
          deck: DeckImport(
            file: r.importDeck.path.split(RegExp(r'[\\/]')).last,
            pictures: DeckPictures.DECK_PICTURES_RENDERER,
            missingFonts: [
              MissingFont(family: 'Oswald', slides: [1, 2, 3, 4, 5, 6, 7, 8]),
              MissingFont(family: 'Merriweather', slides: [1, 2, 3, 5, 7]),
            ],
          ),
        ),
      );
    }
    if (r.hasGetSuggestions()) {
      return Response(
        suggestions: Suggestions(
          presentationId: r.getSuggestions.presentationId,
          revision: Int64(1),
          items: r.getSuggestions.presentationId == 'a' ? suggestions : [],
        ),
      );
    }
    return super.request(r, timeout: timeout);
  }

  List<PlaylistOp> get edits => [for (final r in requests.where((r) => r.hasEditPlaylist())) ...r.editPlaylist.ops];
}

Future<PlanCore> planning(WidgetTester tester, {Size size = const Size(1920, 1032), int? liveItem = 2}) async {
  window(tester, size);
  final core = PlanCore();
  final show = ShowController(core)..onSnapshot(snapshot());
  core.show = show;
  if (liveItem != null) show.onTelemetry(telemetry(id: 'b', slide: 0, item: liveItem));
  await tester.pumpWidget(app(show));
  await tester.pump();
  await key(tester, LogicalKeyboardKey.digit2, ctrl: true);
  await tester.pump();
  core.sent.clear(); // the playlist selection
  return core;
}

Future<void> key(
  WidgetTester tester,
  LogicalKeyboardKey k, {
  bool ctrl = false,
  bool alt = false,
  bool shift = false,
}) async {
  if (ctrl) await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  if (alt) await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
  if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyEvent(k);
  if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  if (alt) await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
  if (ctrl) await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pump();
}

/// In Edit's storyboard only.
Finder plan(Finder f) => find.descendant(of: find.byType(Storyboard), matching: f);

Finder field(String name) => find.descendant(
  of: find.byWidgetPredicate((w) => w is MpTextField && w.name == name),
  matching: find.byType(EditableText),
);

/// The playlist as the fake core holds it now, by item label.
List<String> items(PlanCore core) => [for (final it in core.show.playlist!.items) itemLabel(it)];

Future<void> done(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 10));
}

void main() {
  setUpAll(loadFonts);

  test('folding and marks match the core search', () {
    expect(fold("S'gala puji").$1, 'sgala puji');
    expect(matchIn("S'gala puji bagi-Mu", 'sgala'), (0, 6));
    expect(matchIn('Besar setia-Mu Tuhan', 'setia mu'), (6, 14));
    expect(matchIn('Café Noël', 'noel'), (5, 9));
    expect(matchIn('Kasih', 'tidak'), isNull);
    expect(matchIn('Ðấng Chúa Trời', 'dang chua troi'), (0, 14));
    expect(matchIn('Tình yêu Đức Chúa', 'duc'), (9, 12));
    expect(matchIn('Święty Łaska', 'swiety laska'), (0, 12));
  });

  test('an item keeps its place through playlist edits, as the core keeps its live item', () {
    PlaylistOp ins(int at) => PlaylistOp(
      insert: ItemInsert(
        index: at,
        item: PlaylistItem(header: 'x'),
      ),
    );
    expect(itemAfter(2, [ins(0)]), 3);
    expect(itemAfter(2, [ins(3)]), 2);
    expect(itemAfter(2, [PlaylistOp(remove: 0)]), 1);
    expect(itemAfter(2, [PlaylistOp(remove: 2)]), isNull);
    expect(itemAfter(2, [PlaylistOp(move: ItemMove(from: 2, to: 5))]), 5);
    expect(itemAfter(2, [PlaylistOp(move: ItemMove(from: 4, to: 0))]), 3);
    expect(itemAfter(2, [PlaylistOp(move: ItemMove(from: 0, to: 4))]), 1);
  });

  testWidgets('Ctrl+2 opens the storyboard; the library finds an elided spelling; Add puts it at the end', (tester) async {
    final core = await planning(tester);
    expect(find.text('Add rundown'), findsOneWidget);
    await tester.tap(find.text('Add content'));
    await tester.pump();
    await tester.enterText(field('Library'), 'bait pertama');
    await tester.pump();
    expect(core.requests.last.searchLibrary.query, 'bait pertama');

    // Space and letters type in the field and never reach the show
    await key(tester, LogicalKeyboardKey.space);
    expect(core.sent, isEmpty);
    await tester.tap(find.text('Add').first); // no card chosen: at the end
    await tester.pump();
    expect(core.edits.single.insert.index, 6);
    expect(items(core).last, 'Lagu Pembuka');
    expect(find.text('Lagu Pembuka added to the rundown'), findsOneWidget);
    expect(core.sent, isEmpty, reason: 'nothing goes on air by itself');
    await done(tester);
  });

  testWidgets('Delete removes the chosen card and Ctrl+Z puts it back; Alt+Left moves it into the segment before', (tester) async {
    final core = await planning(tester);
    await tester.tap(plan(find.text('Lagu Kedua')).last); // item 2, on air: a playlist keeps the old rule
    await tester.pump();
    await key(tester, LogicalKeyboardKey.delete);
    expect(core.edits, isEmpty);
    expect(find.text('This card is live. Clear it before removing it.'), findsOneWidget);

    await tester.tap(plan(find.text('Lagu Pembuka')).last);
    await tester.pump();
    await key(tester, LogicalKeyboardKey.delete);
    expect(items(core), ['Persiapan', 'Lagu Kedua', 'Firman', 'Bacaan Alkitab', 'Hilang dari pustaka']);
    expect(core.show.liveItem, 1, reason: 'the live item moved up with the rundown');
    expect(find.text('Lagu Pembuka removed. Ctrl+Z brings it back.'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.keyZ, ctrl: true);
    expect(items(core)[1], 'Lagu Pembuka');
    expect(core.show.liveItem, 2);

    await tester.tap(plan(find.text('Bacaan Alkitab')).last);
    await tester.pump();
    await key(tester, LogicalKeyboardKey.arrowLeft, alt: true);
    expect(core.edits.last.move, ItemMove(from: 4, to: 3));
    expect(items(core).sublist(3, 5), ['Bacaan Alkitab', 'Firman']);
    await done(tester);
  });

  testWidgets('The inspector plays an item in the arrangement chosen for it', (tester) async {
    final core = await planning(tester, liveItem: null);
    await tester.tap(plan(find.text('Lagu Pembuka')).last);
    await tester.pump();
    // the arrangement on song A: "Singkat" plays chorus and bridge only
    await tester.ensureVisible(find.text('Song order'));
    await tester.tap(find.text('Song order'));
    await tester.pumpAndSettle();
    final order = find.text('Use library order');
    await tester.ensureVisible(order);
    final top = tester.getCenter(order).dy;
    await tester.tap(order);
    await tester.pump();
    expect(find.text('Verse 1 → Chorus → Verse 2 → Chorus → Bridge'), findsWidgets);
    expect(find.text('Chorus → Bridge'), findsOneWidget);
    await tester.tap(find.text('Singkat'));
    await tester.pumpAndSettle();
    expect(tester.getCenter(find.text('Singkat')).dy, top, reason: 'Undo does not push the song order down');
    expect(core.edits.last.set.item.presentation.arrangement, 'short');
    expect(core.show.orderOf(1, 'a').map((s) => s.slide.id), ['a3', 'a4', 'a7']);
    expect(core.show.itemTarget(1)!.index, 0);
    await done(tester);
  });

  testWidgets('Edit checks file presence automatically and reports into Readiness', (tester) async {
    final core = await planning(tester, size: const Size(1366, 768));
    core.findings = [
      CheckFinding(kind: CheckKind.CHECK_KIND_MEDIA_MISSING, item: 1, text: 'missing.png'),
    ];
    await key(tester, LogicalKeyboardKey.digit2, ctrl: true);
    await tester.pump(const Duration(milliseconds: 250));
    expect(core.requests.where((r) => r.hasCheckRundownFiles()), hasLength(1), reason: 'files are checked during Live too');

    core.show.onTelemetry(telemetry(id: '', item: 2));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    expect(core.requests.where((r) => r.hasCheckRundownFiles()), hasLength(1));
    expect(core.requests.where((r) => r.hasCheckPlaylist() || r.hasGetSuggestions()), isEmpty);
    expect(plan(find.textContaining('File missing')), findsOneWidget);
    final gauge = find.byWidgetPredicate((w) => w is Pressable &&
        w.semanticLabel == 'Readiness. 2 things to check. Slide layouts not checked. Checking.');
    expect(gauge, findsOneWidget);
    final issue = find.byWidgetPredicate((w) => w is MpButton &&
        (w.semanticLabel?.startsWith('Readiness.') ?? false) && (w.semanticLabel?.contains('missing.png') ?? false));
    expect(tester.widget<MpButton>(issue).tooltip, contains('missing.png'));
    await tester.tap(issue);
    await tester.pumpAndSettle();
    expect(find.byType(CheckPanel), findsOneWidget);
    expect(find.textContaining('missing.png'), findsOneWidget);
    expect(find.text('Check content'), findsOneWidget);
    expect(core.requests.where((r) => r.hasCheckPlaylist()), isEmpty);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    await tester.pumpWidget(app(core.show, locale: const Locale('id')));
    await tester.pumpAndSettle();
    expect(find.text('Periksa isi'), findsOneWidget);
    expect(tester.getRect(find.byType(CheckPanel)).width, greaterThan(400),
      reason: 'the title bar may shorten its labels, but the panel keeps its full size');
    expect(tester.takeException(), isNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(CheckPanel), findsNothing);
    tester.platformDispatcher.textScaleFactorTestValue = 1.0;
    await tester.pumpWidget(app(core.show));
    await tester.pumpAndSettle();

    await key(tester, LogicalKeyboardKey.digit1, ctrl: true);
    expect(gauge, findsOneWidget);
    await key(tester, LogicalKeyboardKey.digit2, ctrl: true);
    await tester.pump(const Duration(milliseconds: 250));
    expect(core.requests.where((r) => r.hasCheckRundownFiles()), hasLength(1));

    core.findings.clear();
    await core.request(Request(editPlaylist: EditPlaylist(id: 'pl', baseRevision: Int64(1), ops: [
      PlaylistOp(remove: items(core).indexOf('Hilang dari pustaka')),
    ])));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    expect(core.requests.where((r) => r.hasCheckRundownFiles()), hasLength(2));
    expect(plan(find.textContaining('File missing')), findsNothing);
    expect(tester.widget<HealthGauge>(find.byType(HealthGauge)).plan!.currentCheck!.findings, isEmpty);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Readiness reports file availability without giving unchecked slide layouts a score', (tester) async {
    final core = await planning(tester, size: const Size(1366, 768));
    final controller = tester.widget<HealthGauge>(find.byType(HealthGauge)).plan!;
    await controller.runCheck(filesOnly: true);
    await tester.pumpAndSettle();
    expect(find.text('Ready'), findsNothing, reason: 'one item is missing in the library');
    await core.request(Request(editPlaylist: EditPlaylist(id: 'pl', baseRevision: Int64(1), ops: [
      PlaylistOp(remove: items(core).indexOf('Hilang dari pustaka')),
    ])));
    await controller.runCheck(filesOnly: true);
    await tester.pumpAndSettle();
    expect(find.byWidgetPredicate((w) => w is Pressable && (w.semanticLabel?.contains('Slide layouts not checked') ?? false)), findsOneWidget);
    expect(controller.readiness, isNull);
    await tester.tap(find.byType(HealthGauge));
    await tester.pumpAndSettle();
    expect(find.text('Files and library items found'), findsOneWidget);
    expect(find.text('Slide layouts not checked'), findsOneWidget);
    expect(find.text('Check content'), findsOneWidget);
    expect(core.requests.where((r) => r.hasCheckPlaylist()), isEmpty);
    await key(tester, LogicalKeyboardKey.escape);
    core.link.value = Link.lost;
    await tester.pump();
    expect(find.text('Ready'), findsNothing);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Idle Edit measures the slides once and keeps readiness tied to the display settings', (tester) async {
    final core = await planning(tester);
    core.protocolMinor = 11;
    int? score() => tester.widget<HealthGauge>(find.byType(HealthGauge)).plan!.readiness?.score;
    final visual = Completer<void>();
    core.holdCheck = visual.future;
    core.deferBackgroundCheck = true;
    await key(tester, LogicalKeyboardKey.digit2, ctrl: true);
    await tester.pump(const Duration(seconds: 2));
    expect(core.requests.where((r) => r.hasCheckPlaylist()), isEmpty);

    core.show.onTelemetry(telemetry(id: '', item: 2));
    await tester.pump(const Duration(milliseconds: 150));
    expect(core.requests.where((r) => r.hasCheckRundownFiles()), hasLength(1));
    expect(core.requests.where((r) => r.hasCheckPlaylist()), isEmpty);
    await tester.pump(const Duration(milliseconds: 950));
    final checks = core.requests.where((r) => r.hasCheckPlaylist());
    expect(checks.single.checkPlaylist.background, isTrue);
    expect(score(), isNull);

    core.show.onTelemetry(telemetry(id: 'b', slide: 0, item: 2));
    visual.complete();
    await tester.pump(const Duration(seconds: 2));
    expect(checks, hasLength(1));
    expect(core.requests.where((r) => r.hasGetSuggestions()), isEmpty);

    core.deferBackgroundCheck = false;
    core.show.onTelemetry(telemetry(id: '', item: 2));
    await tester.pump(const Duration(milliseconds: 950));
    await tester.pumpAndSettle();
    expect(checks, hasLength(2));
    expect(score(), 75);

    core.show.onEvent(Event(displayConfigurationChanged: Empty()));
    await tester.pump();
    expect(score(), isNull);
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump(const Duration(milliseconds: 950));
    await tester.pumpAndSettle();
    expect(checks, hasLength(3));
    expect(score(), 75);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('The check lists what to fix in words, and a line jumps to its slide', (tester) async {
    final core = await planning(tester, liveItem: null);
    core.findings = [
      CheckFinding(
        kind: CheckKind.CHECK_KIND_LOWER_THIRD_WRAP,
        item: 1,
        presentationId: 'a',
        slideId: 'a2',
        slide: 1,
        screen: 'Broadcast',
        text: 'BARIS TIGA BAIT PERTAMA',
        value: 3,
        limit: 2,
      ),
      CheckFinding(
        kind: CheckKind.CHECK_KIND_LOW_CONTRAST,
        item: 1,
        presentationId: 'a',
        slideId: 'a3',
        slide: 2,
        screen: 'Screen',
        text: r'C:\Media\Clouds.mp4',
        value: 31,
        limit: 45,
        at: 12,
      ),
      CheckFinding(
        kind: CheckKind.CHECK_KIND_MEDIA_MISSING,
        item: 4,
        presentationId: 'r',
        slideId: 'r1',
        slide: 0,
        text: r'C:\Media\Ayat.jpg',
      ),
    ];
    core.suggestions = [
      Correction(slideId: 'a1', rule: 'god.hyphen', before: 'kasihMu', after: 'kasih-Mu'),
      Correction(slideId: 'a1', rule: 'punct.paren', before: '(', after: '('),
    ];
    await tester.tap(find.byType(HealthGauge));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check content'));
    await tester.pump();
    await tester.pump();
    final content = core.show.lib.value.playlist('pl')!.items.where((i) => i.hasMedia() || i.hasPresentation()).length;
    expect(find.text('Content · ${content - 3} of $content cards ready'), findsOneWidget);
    expect(find.text('2 to fix'), findsOneWidget);
    expect(find.text('1 to review'), findsOneWidget);
    expect(
      find.textContaining(
        'wraps to the next line on Broadcast. This slide shows 3 lines',
        findRichText: true,
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Audience · 0:12  The text is hard to read.', findRichText: true), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Audience · At 0:12, text contrast is 31')), findsOneWidget);
    expect(
      find.textContaining(
        'The booth computer cannot find “Ayat.jpg”. The slide plays without it.',
        findRichText: true,
        skipOffstage: false,
      ),
      findsOneWidget,
    );
    expect(find.textContaining('“kasihMu” is written “kasih-Mu”', findRichText: true), findsOneWidget);
    expect(find.textContaining('Check how “(” is written.', findRichText: true, skipOffstage: false), findsOneWidget);
    expect(
      find.textContaining('“Hilang dari pustaka” is not in the library', findRichText: true, skipOffstage: false),
      findsOneWidget,
    );

    final wrap = find.textContaining('wraps to the next line on Broadcast', findRichText: true);
    await tester.ensureVisible(wrap);
    await tester.pumpAndSettle();
    await tester.tap(wrap);
    await tester.pump();
    await tester.pump();
    expect(find.byType(CheckPanel), findsNothing);
    expect(core.show.viewed.value ?? 1, 1);
    expect(find.text('Lagu Pembuka'), findsWidgets, reason: 'the jump opens the item in the inspector');
    expect(find.text('Broadcast · Slide 2'), findsOneWidget);
    expect(core.sent, isEmpty, reason: 'the finding opens a preview without sending the slide');
    expect(tester.widget<HealthGauge>(find.byType(HealthGauge)).plan!.readiness!.score, (100 * (content - 3) + 50) ~/ content);
    expect(find.text('3 things to check'), findsOneWidget);
    core.show.onEvent(Event(health: HealthReport(
      score: 92, level: HealthLevel.HEALTH_LEVEL_WARNING, checkedMs: Int64(1797071700000),
    )));
    await key(tester, LogicalKeyboardKey.digit1, ctrl: true);
    expect(find.byType(Storyboard), findsNothing);
    expect(find.text('3 things to check'), findsOneWidget);
    expect(find.text('System 92'), findsNothing, reason: 'both scores are inside the panel');
    core.sent.clear();
    await tester.tap(find.byType(HealthGauge));
    await tester.pumpAndSettle();
    expect(find.byType(CheckPanel), findsOneWidget);
    expect(find.text('System 92'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(core.sent, isEmpty, reason: 'Space cannot advance from the Readiness center');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await key(tester, LogicalKeyboardKey.comma, ctrl: true);
    expect(find.byType(SettingsSheet), findsOneWidget);
    expect(find.byType(HealthGauge), findsOneWidget);
    expect(find.text('3 things to check'), findsOneWidget);
    await done(tester);
  });

  testWidgets('Rechecking a repaired file refreshes the open card even when its path is unchanged', (tester) async {
    window(tester, const Size(1366, 768));
    final core = PlanCore()..protocolMinor = 26;
    final snapshot = sundayRundownSnapshot();
    final rundown = snapshot.rundowns.first;
    final photo = rundown.segments.last.items.single.media..standalone = true;
    final wire = rundown.segments.expand((g) => g.items).length - 1;
    core.findings = [CheckFinding(kind: CheckKind.CHECK_KIND_MEDIA_DECODE, item: wire, text: photo.path)];
    final show = ShowController(core)..onSnapshot(snapshot);
    core.show = show;
    core.sent.clear();
    await tester.pumpWidget(app(show));
    await tester.pump();
    await key(tester, LogicalKeyboardKey.f12);
    final view = tester.widget<Storyboard>(find.byType(Storyboard)).view;
    await view.plan.runCheck();
    view.plan.jump(view.plan.currentCheck!.findings!.single);
    await tester.pumpAndSettle();
    int renders() => core.requests.where((r) => r.hasRenderOutput()).length;
    final before = renders();
    expect(before, 0);
    expect(find.text(SEn().clipFindDecode(photo.name)), findsOneWidget);
    expect(find.text(SEn().clipReplace), findsOneWidget);
    core.findings.clear();
    await view.plan.runCheck(keepResult: true);
    await tester.pumpAndSettle();
    await tester.pump(Duration.zero); // Run the first render scheduled by the newly mounted preview.
    expect(renders(), before + 1);
    expect(find.text(SEn().clipFindDecode(photo.name)), findsNothing);
    expect(view.plan.readiness!.score, 100);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('The check repairs one missing rundown file in place and checks again', (tester) async {
    window(tester, const Size(1366, 768));
    final core = PlanCore();
    final snapshot = sundayRundownSnapshot();
    final rundown = snapshot.rundowns.first;
    final note = rundown.segments.last.items.single..operatorNote = 'Sesudah pengumuman donor darah';
    final items = flat(rundown);
    final announcement = items.ids.indexOf('i7');
    final locked = items.ids.indexOf('i1');
    final ids = rundown.segments.expand((s) => s.items).map((i) => i.id).toList();
    final oldPath = items.node.items[announcement].media.path;
    const picked = 'C:/Downloads/Donor darah.jpg';
    const managed = 'D:/myPresenter/imports/media/Donor darah.jpg';
    final show = ShowController(core)..onSnapshot(snapshot);
    core.show = show;
    final health = HealthController(show);
    health.report.value = HealthReport(score: 92, level: HealthLevel.HEALTH_LEVEL_WARNING, checkedMs: Int64(1797071700000));
    core.findings = [
      CheckFinding(kind: CheckKind.CHECK_KIND_MEDIA_MISSING, item: ids.indexOf('i1'), text: items.node.items[locked].media.path),
      CheckFinding(kind: CheckKind.CHECK_KIND_MEDIA_MISSING, item: ids.indexOf('i4'), slideId: 'r1',
        presentationId: 'r', text: 'C:/Media/ayat.jpg'),
      CheckFinding(kind: CheckKind.CHECK_KIND_MEDIA_MISSING, item: ids.indexOf('i7'), text: oldPath),
      CheckFinding(kind: CheckKind.CHECK_KIND_LOW_CONTRAST, item: ids.indexOf('i6'),
        presentationId: 'b', slideId: 'b1', screen: 'Broadcast', value: 28, limit: 45),
    ];
    String? selection;
    final view = EditView(show, pickMediaFile: (_) => selection);
    final reveal = ValueNotifier<int?>(null);
    final language = ValueNotifier(const Locale('en'));
    view.show_(EditKind.rundown, id: rundown.id);
    core.answer = (r) {
      if (r.hasImportMedia()) {
        expect(r.importMedia.path, picked);
        return Response(done: Done(id: managed));
      }
      if (r.hasEditRundown()) {
        final next = r.editRundown.replace.deepCopy()..revision += Int64(1);
        expect(r.editRundown.baseRevision, rundown.revision);
        core.findings.removeWhere((f) => f.item == ids.indexOf('i7'));
        show.onEvent(Event(rundownChanged: RundownChanged(id: next.id, revision: next.revision, rundown: next)));
        return Response(done: Done(id: next.id, revision: next.revision));
      }
      return null;
    };
    await tester.pumpWidget(ValueListenableBuilder<Locale>(
      valueListenable: language,
      builder: (context, locale, _) => WidgetsApp(
        color: MpColor.bgBase,
        debugShowCheckedModeBanner: false,
        locale: locale,
        supportedLocales: S.supportedLocales,
        localizationsDelegates: const [S.delegate, GlobalWidgetsLocalizations.delegate],
        builder: (context, _) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(1.5)),
          child: MpTheme(
            textScale: 1.5,
            reducedMotion: true,
            highContrast: false,
            child: Center(child: SizedBox(
              width: 920,
              height: 768,
              child: Overlay(initialEntries: [
                OverlayEntry(builder: (context) => ColoredBox(
                  color: MpColor.bgBase,
                  child: Column(
                    children: [
                      SizedBox(
                        height: 58,
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: HealthGauge(
                            health: health,
                            plan: view.plan,
                            onOpen: () {
                              if (view.plan.check.value == null) unawaited(view.plan.runCheck());
                            },
                            rundown: (_, item) => RundownFindings(view: view, maxHeight: 270, priorityItem: item, onJump: (_) {}),
                          ),
                        ),
                      ),
                      Expanded(child: Storyboard(view: view, reveal: reveal)),
                    ],
                  ),
                )),
              ]),
            )),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    core.sent.clear();
    await tester.tap(find.byType(HealthGauge));
    await tester.pumpAndSettle();
    final findFile = find.text('Find file…');
    final results = find.descendant(of: find.byType(CheckPanel), matching: find.byType(Scrollable));
    await tester.scrollUntilVisible(findFile, 60, scrollable: results);
    expect(findFile, findsOneWidget);
    expect(find.text('Content · 3 of 7 cards ready'), findsOneWidget);
    expect(find.text('50'), findsOneWidget);
    expect(find.text('3 to fix'), findsOneWidget);
    expect(find.text('1 to review'), findsOneWidget);
    expect(find.text('System 92'), findsOneWidget);
    expect(find.text('4 things to check'), findsOneWidget);
    core.link.value = Link.lost;
    await tester.pump();
    expect(find.text('Rundown status unavailable'), findsOneWidget);
    expect(find.text('4 things to check'), findsNothing);
    expect(find.text('System 92'), findsNothing);
    expect(find.text('Content · 3 of 7 cards ready'), findsNothing);
    expect(findFile, findsNothing);
    core.link.value = Link.ok;
    show.onEvent(Event(health: HealthReport(
      score: 92, level: HealthLevel.HEALTH_LEVEL_WARNING, checkedMs: Int64(1797071750000),
    )));
    await tester.pump();
    await tester.ensureVisible(findFile);
    expect(tester.takeException(), isNull);
    if (Platform.isLinux) {
      await expectLater(find.byType(Overlay).first, matchesGoldenFile('goldens/plan_missing_media_1366.png'));
    }
    language.value = const Locale('id');
    await tester.pumpAndSettle();
    expect(find.text('4 hal perlu dicek'), findsOneWidget);
    expect(find.text('Sistem 92'), findsOneWidget);
    expect(find.text('Isi · 3 dari 7 kartu siap'), findsOneWidget);
    expect(find.text('Temukan file…'), findsOneWidget);
    language.value = const Locale('en');
    await tester.pumpAndSettle();

    final run = view.plan.check.value!;
    final finding = run.findings!.singleWhere((f) => f.item == announcement);
    // Tab moves from the finding to its repair action.
    final findingText = find.text('The booth computer can’t find this file. Check its location.', findRichText: true).last;
    Focus.of(tester.element(findingText)).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(Focus.of(tester.element(findFile)).hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(core.requests.where((r) => r.hasImportMedia()), isEmpty, reason: 'cancelling the picker changes nothing');

    selection = picked;
    await tester.tap(findFile);
    await tester.pump();
    final saved = show.lib.value.rundown(rundown.id)!.segments.last.items.single;
    expect(saved.id, note.id);
    expect(saved.media.name, note.media.name);
    expect(saved.media.path, managed);
    expect(saved.operatorNote, note.operatorNote);
    expect(core.requests.where((r) => r.hasCheckPlaylist()), hasLength(1),
      reason: 'the imported file and confirmed save resolve the missing-file finding directly');
    expect(core.requests.where((r) => r.hasEditRundown()), hasLength(1));
    expect(view.mediaRepairTarget(run, finding), isNull);
    expect(findFile, findsNothing);
    expect(find.text('Content · 4 of 7 cards ready'), findsOneWidget);
    expect(find.text('64'), findsOneWidget);
    expect(find.text('2 to fix'), findsOneWidget);
    expect(core.sent, isEmpty);
    final changed = show.lib.value.rundown(rundown.id)!.deepCopy()..revision += Int64(1);
    show.onEvent(Event(rundownChanged: RundownChanged(id: changed.id, revision: changed.revision, rundown: changed)));
    await tester.pump();
    expect(view.plan.check.value!.kept, isTrue, reason: 'the cards did not change, so their findings stay');
    expect(find.text('Content · 4 of 7 cards ready'), findsNothing);
    core.findings.clear();
    await tester.tap(find.text('Check content'));
    await tester.pumpAndSettle();
    expect(find.text('Content · 7 of 7 cards ready'), findsOneWidget);
    expect(find.text('100'), findsOneWidget);
    expect(find.descendant(of: find.byType(CheckPanel), matching: find.textContaining('to fix')), findsNothing);
    await tester.tap(find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Close')));
    await tester.pumpAndSettle();
    expect(find.byType(CheckPanel), findsNothing);
    expect(view.plan.readiness!.score, 100);
    await tester.tap(find.byType(HealthGauge));
    await tester.pumpAndSettle();
    expect(find.text('Content · 7 of 7 cards ready'), findsOneWidget);
    expect(core.requests.where((r) => r.hasCheckPlaylist()), hasLength(2),
      reason: 'reopening the same report reuses the confirmed result');
    // A stale response must not leave 100 in the header. Retry from the same panel.
    core.findings = [CheckFinding(kind: CheckKind.CHECK_KIND_MEDIA_DECODE, item: 99)];
    await tester.tap(find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Check again')));
    await tester.pumpAndSettle();
    expect(find.text('Rundown check failed'), findsOneWidget);
    expect(view.plan.readiness, isNull);
    expect(find.text('Content · 7 of 7 cards ready'), findsNothing);
    core.findings.clear();
    await tester.tap(find.text('Check again'));
    await tester.pumpAndSettle();
    expect(view.plan.readiness!.score, 100);
    expect(find.text('Rundown check failed'), findsNothing);
    expect(core.sent, isEmpty);
    await done(tester);
    health.dispose();
    language.dispose();
    reveal.dispose();
    view.dispose();
  });

  test('Readiness maps core card indices through empty segments and shares a missing segment file', () async {
    final core = PlanCore();
    final snapshot = sundayRundownSnapshot();
    final rundown = snapshot.rundowns.first;
    final show = ShowController(core)..onSnapshot(snapshot);
    core.show = show;
    final view = EditView(show)..show_(EditKind.rundown, id: rundown.id);
    addTearDown(view.dispose);
    final plan = view.plan;
    final rows = flat(rundown).ids;
    core.findings = [
      CheckFinding(kind: CheckKind.CHECK_KIND_MEDIA_DECODE, item: 0, text: 'first.png'),
      CheckFinding(kind: CheckKind.CHECK_KIND_MEDIA_MISSING, item: 2, segmentId: 'g3', text: 'logo.png'),
      CheckFinding(kind: CheckKind.CHECK_KIND_MEDIA_RANGE, item: 6, text: 'last.mp4'),
    ];
    await plan.runCheck(filesOnly: true);
    expect(plan.currentCheck!.findings!.single.item, rows.indexOf('i3'));
    expect(plan.readiness, isNull);
    await plan.runCheck();
    expect(plan.readiness, (total: 7, clear: 2, blocked: 5, review: 0, score: 28));
    expect(plan.cardIssues.keys.map((i) => rows[i]), unorderedEquals(['i1', 'i3', 'i4', 'i5', 'i7']));
    expect(plan.currentCheck!.findings!.length, 3);
    plan.jump(plan.currentCheck!.findings!.last);
    expect(plan.selectedItem.value, rows.indexOf('i7'));
    core.findings = [CheckFinding(kind: CheckKind.CHECK_KIND_MEDIA_DECODE, item: 7)];
    await plan.runCheck(keepResult: true);
    expect(plan.currentCheck!.error, isNotNull);
    expect(plan.readiness, isNull);
    expect(plan.cardIssues.keys.map((i) => rows[i]), unorderedEquals(['i1', 'i3', 'i4', 'i5', 'i7']));
    expect(plan.checkVisualNeeded, isFalse);
    expect(SEn().planReadinessCount(0, 1), '0 of 1 card ready');
  });

  testWidgets('Background repair keeps the reprise and filename visible and only offers usable alternatives', (tester) async {
    window(tester, const Size(1366, 768));
    final core = PlanCore()..protocolMinor = 56;
    final snapshot = sundayRundownSnapshot();
    final doc = snapshot.rundowns.first;
    const file = r'D:\Media\closing.png';
    doc.segments[4].items.single.presentation.backgroundPath = file;
    final show = ShowController(core)..onSnapshot(snapshot);
    core.show = show;
    final assets = [
      MediaAsset(name: 'Broken file', path: file, background: true),
      MediaAsset(name: 'Offline', path: 'missing.jpg', missing: true, background: true),
    ];
    core.answer = (r) => r.hasListMedia() ? Response(mediaShelf: MediaShelf(assets: assets)) : null;
    core.findings = [CheckFinding(kind: CheckKind.CHECK_KIND_MEDIA_DECODE, item: 5, text: file)];
    await tester.pumpWidget(app(show));
    await tester.pump();
    await key(tester, LogicalKeyboardKey.f12);
    final view = tester.widget<Storyboard>(find.byType(Storyboard)).view;
    await view.plan.runCheck();
    final run = view.plan.currentCheck!;
    final issue = run.findings!.single;
    final at = view.mediaRepairTarget(run, issue)!;
    expect(at.itemId, 'i6');
    view.plan.jump(issue);
    core.sent.clear();
    view.openMediaPicker(at, view.plan.playlist!.items[issue.item], repair: (run, issue));
    await tester.pumpAndSettle();
    expect(find.text('Penutup · 1  ·  closing.png'), findsOneWidget);
    expect(find.text('Broken file'), findsNothing);
    expect(find.text('Offline'), findsNothing);
    assets.add(MediaAsset(name: 'Sunrise', path: 'new.png', foreground: true));
    await tester.tap(find.text(SEn().reloadMedia));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(MpButton, SEn().libraryMediaStandalone));
    await tester.pumpAndSettle();
    expect(find.text('Sunrise').hitTestable(), findsOneWidget);
    expect(find.text('Offline'), findsNothing);
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(view.mediaTarget.value, isNull);
    expect(core.sent, isEmpty);
    expect(core.requests.where((r) => r.hasEditRundown()), isEmpty);
    await done(tester);
  });

  testWidgets('Readiness replaces a missing card from the booth library and rechecks the saved revision', (tester) async {
    final core = PlanCore()..protocolMinor = 37;
    final snapshot = sundayRundownSnapshot();
    final rundown = snapshot.rundowns.first;
    final old = rundown.segments.last.items.single;
    old.media..standalone = true..name = 'Community news'..playback = MediaPlayback(fill: true);
    final row = flat(rundown).ids.indexOf(old.id);
    final show = ShowController(core)..onSnapshot(snapshot);
    core.show = show;
    final view = EditView(show, pickMediaFile: null)..show_(EditKind.rundown, id: rundown.id);
    core.findings = [CheckFinding(kind: CheckKind.CHECK_KIND_MEDIA_MISSING, item: 6, text: old.media.path)];
    final plan = view.plan;
    await plan.checkFiles();
    final run = plan.currentCheck!;
    final issue = run.findings!.single;
    expect(issue.item, row);
    await view.chooseReplacement(run, issue, SEn(), onJump: (f) => expect(f, same(issue)));
    expect(plan.selectedItem.value, row);
    expect(view.library.value, isTrue);
    final at = view.mediaTarget.value!.at;
    expect(at.itemId, old.id);
    final asset = MediaAsset(path: 'D:/Media/found.png', name: 'found');
    await plan.runCheck(filesOnly: true);
    expect(plan.currentCheck, isNot(same(run)));
    core.answer = (r) {
      if (!r.hasEditRundown()) return null;
      final saved = r.editRundown.replace.deepCopy()..revision += Int64.ONE;
      final item = saved.segments.last.items.single;
      expect(item.id, old.id);
      expect(item.media.path, asset.path);
      expect(item.media.name, 'Community news');
      expect(item.media.playback.fill, isTrue);
      core.findings.clear();
      show.onEvent(Event(rundownChanged: RundownChanged(id: saved.id, revision: saved.revision, rundown: saved)));
      return Response(done: Done(id: saved.id, revision: saved.revision));
    };
    await view.applyPickedMedia(at, asset, SEn());
    await tester.pumpAndSettle();
    expect(view.mediaTarget.value, isNull);
    expect(view.library.value, isFalse);
    expect(plan.currentCheck!.findings, isEmpty);
    expect(plan.currentCheck!.revision, run.revision + Int64.ONE);
    expect(core.requests.where((r) => r.hasCheckRundownFiles()), hasLength(3));
    expect(core.requests.where((r) => r.hasImportMedia()), isEmpty);
    expect(core.sent, isEmpty);
    view.dispose();
    await tester.pump(const Duration(seconds: 8));
  });

  test('An open background chooser cannot overwrite a newer background', () async {
    final core = PlanCore()..protocolMinor = 37;
    final snapshot = sundayRundownSnapshot();
    final rundown = snapshot.rundowns.first;
    final show = ShowController(core)..onSnapshot(snapshot);
    core.show = show;
    final view = EditView(show, pickMediaFile: null)..show_(EditKind.rundown, id: rundown.id);
    final i = flat(rundown).ids.indexOf('i6');
    final at = view.locationFor(i, 'Closing')!;
    view.openMediaPicker(at, view.plan.playlist!.items[i]);
    final newer = rundown.deepCopy()..revision += Int64.ONE;
    newer.segments[4].items.single.presentation.backgroundPath = 'D:/Media/changed.png';
    show.onEvent(Event(rundownChanged: RundownChanged(id: newer.id, revision: newer.revision, rundown: newer)));
    await expectLater(view.applyPickedMedia(at, MediaAsset(path: 'old.png'), SEn()),
        throwsA(isA<CoreError>().having((e) => e.code, 'code', ErrorCode.ERROR_CODE_STALE_REVISION)));
    expect(core.requests.where((r) => r.hasEditRundown()), isEmpty);
    view.dispose();
  });

  test('A confirmed background repair improves readiness while appearance is still being checked', () async {
    final core = PlanCore();
    final snapshot = sundayRundownSnapshot();
    final rundown = snapshot.rundowns.first;
    const missing = 'D:/Media/Missing.png';
    rundown.segments.expand((g) => g.items).firstWhere((i) => i.id == 'i6').presentation.backgroundPath = missing;
    final item = rundown.segments.expand((s) => s.items).map((i) => i.id).toList().indexOf('i6');
    final show = ShowController(core)..onSnapshot(snapshot);
    core.show = show;
    core.findings = [CheckFinding(kind: CheckKind.CHECK_KIND_MEDIA_MISSING, item: item, text: missing)];
    final view = EditView(show)..show_(EditKind.rundown, id: rundown.id);
    core.answer = (r) {
      if (r.hasImportMedia()) return Response(done: Done(id: 'D:/myPresenter/imports/media/Replacement.png'));
      if (!r.hasEditRundown()) return null;
      final next = r.editRundown.replace.deepCopy()..revision += Int64(1);
      show.onEvent(Event(rundownChanged: RundownChanged(id: next.id, revision: next.revision, rundown: next)));
      return Response(done: Done(id: next.id, revision: next.revision));
    };
    await view.plan.runCheck();
    final run = view.plan.check.value!;
    expect(view.plan.readiness!.score, 85);
    final needsCheck = await view.repairCheckedMedia(run, run.findings!.single, 'D:/Downloads/Replacement.png', SEn());
    expect(needsCheck, isTrue);
    expect(view.plan.readiness, (total: 7, clear: 6, blocked: 0, review: 1, score: 92));
    final render = Completer<void>();
    core.holdCheck = render.future;
    core.findings.clear();
    final check = view.plan.runCheck(keepResult: true);
    expect(view.plan.readiness!.score, 92);
    expect(view.plan.check.value!.findings!.single.kind, FindingKind.mediaReview);
    render.complete();
    await check;
    expect(view.plan.readiness!.score, 100);
    view.dispose();
  });

  testWidgets('Ctrl+1 goes back to Show and gives the keys back to the show', (tester) async {
    final core = await planning(tester);
    await key(tester, LogicalKeyboardKey.digit1, ctrl: true);
    await tester.pump();
    expect(find.text('Libraries'), findsNothing);
    await key(tester, LogicalKeyboardKey.space);
    expect(core.sent, [goSlide('b', 1)]);
    await done(tester);
  });

  testWidgets('A remote edit keeps the selected card and Undo follows its segment and neighbours', (tester) async {
    final (show, core) = await loadedRundown(tester, fake: FakeCore()..protocolMinor = 35);
    show.onTelemetry(rundownTelemetry(slide: 0));
    var selections = 0, writes = 0;
    final plan = PlanController(show, onSelectionChanged: () => selections++)..choosePlaylist('r1');
    addTearDown(plan.dispose);
    Rundown current() => show.lib.value.rundown('r1')!;
    int index(String id) => flat(current()).ids.indexOf(id);
    void publish(Rundown next) {
      next.revision += Int64.ONE;
      show.onEvent(Event(rundownChanged: RundownChanged(id: next.id, revision: next.revision, rundown: next)));
    }
    core.answer = (r) {
      if (!r.hasEditRundown()) return null;
      writes++;
      final next = r.editRundown.replace.deepCopy();
      publish(next);
      return Response(done: Done(id: next.id, revision: next.revision));
    };
    plan.selectItem(index('i4'));
    final inserted = current().deepCopy();
    inserted.segments[2].items.insert(0, Item(id: 'extra', placeholder: 'Added elsewhere'));
    publish(inserted);
    expect(plan.selectedItem.value, index('i4'));
    expect(selections, 1, reason: 'the inspector for the same card stays open');
    final card = current().segments[2].items[2].deepCopy();
    await Future.wait([plan.remove(index('i4')), plan.remove(index('i4'))]);
    expect(writes, 1, reason: 'two Delete events in flight cannot erase the next card');
    expect(index('i4'), -1);
    final moved = current().deepCopy();
    final segment = moved.segments.removeAt(2);
    segment.items.insert(1, Item(id: 'new', placeholder: 'New neighbour'));
    moved.segments.add(segment);
    publish(moved);
    await plan.undoEdit();
    expect(current().segments.last.items.map((it) => it.id), ['extra', 'new', 'i3', 'i4', 'i5']);
    expect(current().segments.last.items[3], card);
    expect(plan.selectedItem.value, index('i4'));
    expect(show.note.value?.note, Note.planRestored);
    await plan.remove(index('i4'));
    final deleted = current().deepCopy();
    deleted.segments.removeLast();
    publish(deleted);
    expect(plan.selectedItem.value, isNull);
    await show.undo();
    expect(show.note.value?.note, Note.planRestoreGone);
    expect(writes, 3);
    await plan.undoEdit();
    expect(core.sent, isEmpty, reason: 'an empty Edit history cannot undo a live clear');
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('A queued edit refuses a stale row and Undo never duplicates an already restored card', (tester) async {
    final (show, core) = await loadedRundown(tester, fake: FakeCore()..protocolMinor = 35);
    final plan = PlanController(show)..choosePlaylist('r1');
    addTearDown(plan.dispose);
    final original = show.lib.value.rundown('r1')!;
    void publish(Rundown next) {
      next.revision = show.lib.value.rundown('r1')!.revision + 1;
      show.onEvent(Event(rundownChanged: RundownChanged(id: next.id, revision: next.revision, rundown: next)));
    }
    var writes = 0;
    core.answer = (r) {
      if (!r.hasEditRundown()) return null;
      writes++;
      final next = r.editRundown.replace.deepCopy();
      publish(next);
      return Response(done: Done(id: next.id, revision: next.revision));
    };
    final index = flat(original).ids.indexOf('i4');
    plan.selectItem(index);
    final pending = plan.remove(index);
    final changed = original.deepCopy();
    changed.segments[2].items.removeAt(1);
    publish(changed);
    await pending;
    expect(writes, 0);
    expect(plan.selectedItem.value, isNull, reason: 'the next card must not inherit the selection');
    expect(show.note.value?.note, Note.planChanged);
    publish(original.deepCopy());
    await plan.remove(index);
    publish(original.deepCopy());
    await plan.undoEdit();
    expect(writes, 1);
    expect(plan.selectedItem.value, index);
    expect(show.note.value?.note, Note.planAlreadyRestored);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('A card with its own background keeps it on another preset, and still shows its preset by name', (tester) async {
    window(tester, const Size(1920, 1032));
    final core = FakeCore()..protocolMinor = 84;
    final snapshot = sundayRundownSnapshot();
    final card = snapshot.rundowns.first.segments[2].items.first;
    final own = card.presentation.displayOverride = DisplayPreset(own: CardOwn(backgrounds: ['scr']), look: LookInfo(id: 'card:${card.id}',
      directions: [SongDirection(screenId: 'scr', scene: 'latar:aurora')], screens: [ScreenLookInfo(screenId: 'scr', foreground: true, background: true)]));
    final show = ShowController(core)..onSnapshot(snapshot)..onTelemetry(rundownTelemetry(slide: 0));
    final saved = <PresentationItem>[];
    core.answer = (r) {
      if (r.hasGetLooks()) return Response(looks: LookList(looks: [LookInfo(id: 'calm', name: 'Akustik')]));
      if (!r.hasEditRundown()) return null;
      final next = r.editRundown.replace.deepCopy()..revision += Int64.ONE;
      saved.add(next.segments[2].items.first.presentation);
      show.onEvent(Event(rundownChanged: RundownChanged(id: next.id, revision: next.revision, rundown: next)));
      return Response(done: Done(id: next.id, revision: next.revision));
    };
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    await key(tester, LogicalKeyboardKey.f12);
    final name = snapshot.presentations.firstWhere((p) => p.id == card.presentation.presentationId).name;
    await tester.tap(find.descendant(of: find.byType(Storyboard), matching: find.text(name)).first);
    await tester.pumpAndSettle();
    expect(find.text('This card’s display'), findsNothing);
    Future<void> pick(String choice) async {
      await tester.tap(find.text('Display preset'));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(MpMenu), matching: find.text(choice)));
      await tester.pumpAndSettle();
    }
    await pick('Akustik'); // at once, nothing of the card is replaced
    expect((saved.single.displayPresetId, saved.single.displayOverride), ('calm', own));
    await key(tester, LogicalKeyboardKey.keyZ, ctrl: true);
    await tester.pumpAndSettle();
    expect((saved.last.hasDisplayPresetId(), saved.last.displayOverride), (false, own));
    await done(tester);
  });

  testWidgets('A mixed preset change includes standalone media, confirms custom layouts and can be undone', (tester) async {
    window(tester, const Size(1366, 768));
    final core = FakeCore()..protocolMinor = 36;
    final snapshot = sundayRundownSnapshot();
    final group = snapshot.rundowns.first.segments[2];
    group.items[1].presentation.displayOverride = DisplayPreset(look: LookInfo(name: 'Reading'));
    group.items[2].media = MediaItem(name: 'Video', path: 'video.mp4', standalone: true,
      playback: MediaPlayback(startMs: 2200, endMs: 6800));
    group.items.add(Item(id: 'image', media: MediaItem(name: 'Image', path: 'photo.jpg', standalone: true)));
    final show = ShowController(core)..onSnapshot(snapshot)..onTelemetry(rundownTelemetry(slide: 0));
    void publish(Rundown value) {
      value.revision += Int64.ONE;
      show.onEvent(Event(rundownChanged: RundownChanged(id: value.id, revision: value.revision, rundown: value)));
    }
    var writes = 0;
    core.answer = (r) {
      if (r.hasGetLooks()) return Response(looks: LookList(looks: [LookInfo(id: 'deck', name: 'Khotbah')]));
      if (!r.hasEditRundown()) return null;
      writes++;
      final next = r.editRundown.replace.deepCopy();
      publish(next);
      return Response(done: Done(id: next.id, revision: next.revision));
    };
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    final view = tester.widget<Storyboard>(find.byType(Storyboard)).view;
    view.choosingCards.value = true;
    view.selectedCards.value = {'i4', 'i5', 'image'};
    await tester.pumpAndSettle();
    Future<void> ask([String choice = 'Presentations']) async {
      await tester.tap(find.text('Mixed display settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(MpMenu), matching: find.text(choice)));
      await tester.pumpAndSettle();
      expect(find.text('Change the layout of 3 cards?'), findsOneWidget);
      expect(find.text('This replaces the custom layout on one card'), findsOneWidget);
    }
    for (final (choice, action) in [
      ('Automatic by content type', 'Automatic by content type'),
      ('No preset', 'Remove preset'),
      ('Presentations', 'Apply the “Presentations” preset'),
    ]) {
      await ask(choice);
      expect(find.widgetWithText(MpButton, action), findsOneWidget);
      await key(tester, LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
    }
    expect(writes, 0);
    final setup = tester.widget<EditInspector>(find.byType(EditInspector)).setup;
    final list = setup.looks.value!;
    await ask();
    setup.looks.value = list.deepCopy()..looks.single.archived = true;
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply the “Presentations” preset'));
    await tester.pumpAndSettle();
    expect(writes, 0);
    expect(show.note.value?.arg, SEn().outputPresetConflict);
    setup.looks.value = list;
    await tester.pumpAndSettle();
    await ask();
    final updated = view.activePlan!.deepCopy()..name = 'Updated on another device';
    publish(updated);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply the “Presentations” preset'));
    await tester.pumpAndSettle();
    expect(show.note.value?.note, Note.planChanged);
    expect(writes, 0);
    await ask();
    await tester.tap(find.text('Apply the “Presentations” preset'));
    await tester.pumpAndSettle();
    expect(writes, 1);
    final changed = view.activePlan!.segments[2].items;
    expect(changed[1].presentation.displayPresetId, 'deck');
    expect(changed[1].presentation.hasDisplayOverride(), isFalse);
    expect(changed[2].media.displayPresetId, 'deck');
    expect(changed[2].media.playback, group.items[2].media.playback);
    expect(changed[3].media.displayPresetId, 'deck');
    await key(tester, LogicalKeyboardKey.keyZ, ctrl: true);
    await tester.pumpAndSettle();
    expect(writes, 2);
    expect(view.activePlan!.segments[2], group);
    expect(view.activePlan!.name, updated.name);
    view.choosingCards.value = true;
    view.selectedCards.value = {'i4', 'i5', 'image'};
    await tester.pumpAndSettle();
    final copy = find.textContaining('Copy layout from ');
    await tester.tap(copy);
    await tester.pumpAndSettle();
    expect(find.text('Change the layout of 2 cards?'), findsOneWidget);
    await tester.tap(find.widgetWithText(MpButton, 'Copy layout'));
    await tester.pumpAndSettle();
    expect(writes, 3);
    final copied = view.activePlan!.segments[2].items;
    expect(copied[1], group.items[1]);
    expect(copied[2].media.playback, group.items[2].media.playback);
    expect(copied[2].media.displayOverride.look.id, 'card:i5');
    expect(copied[3].media.displayOverride.look.id, 'card:image');
    expect(copied[3].media.displayOverride.look.name, 'Reading');
    expect(copied[3].media.path, 'photo.jpg');
    await key(tester, LogicalKeyboardKey.keyZ, ctrl: true);
    await tester.pumpAndSettle();
    expect(view.activePlan!.segments[2], group);
    await done(tester);
  });

  testWidgets('Moving a segment keeps its card selected and Undo preserves later changes', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await loadedRundown(tester, fake: FakeCore()..protocolMinor = 25);
    var commits = 0;
    void publish(Rundown value) {
      value.revision += Int64.ONE;
      show.onEvent(Event(rundownChanged: RundownChanged(id: value.id, revision: value.revision, rundown: value)));
    }
    core.answer = (r) {
      if (!r.hasEditRundown()) return null;
      commits++;
      final next = r.editRundown.replace.deepCopy();
      publish(next);
      return Response(done: Done(id: next.id, revision: next.revision));
    };
    show.onTelemetry(rundownTelemetry(slide: 0));
    await tester.pumpWidget(app(show));
    await tester.pump();
    await key(tester, LogicalKeyboardKey.f12);
    final view = tester.widget<Storyboard>(find.byType(Storyboard)).view;
    await tester.tap(plan(find.text('Bacaan Alkitab')));
    await tester.pumpAndSettle();
    final menu = plan(find.byWidgetPredicate((w) => w is MpButton && w.semanticLabel == 'Actions for Praise & Worship'));
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move down'));
    await tester.pumpAndSettle();
    expect(view.activePlan!.segments[3].id, 'g3');
    expect(flat(view.activePlan!).ids[view.plan.selectedItem.value!], 'i4');
    final changed = view.activePlan!.deepCopy();
    changed.segments.last.name = 'Edited elsewhere';
    publish(changed);
    await show.undo();
    await tester.pumpAndSettle();
    expect(commits, 1);
    expect(view.activePlan!.segments.last.name, 'Edited elsewhere');
    expect(find.text('IBADAH'), findsNothing);
    await tester.tap(find.text('ProPresenter archive'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('IBADAH'));
    await tester.tap(find.text('IBADAH'));
    await tester.pumpAndSettle();
    expect(find.text('Add content'), findsNothing);
    await tester.tap(plan(find.text('Lagu Kedua')));
    await tester.pumpAndSettle();
    await key(tester, LogicalKeyboardKey.delete);
    expect(commits, 1);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Unfiltered presentations use the complete booth index without a search', (tester) async {
    final core = FakeCore()..protocolMinor = 34;
    final show = ShowController(core);
    final library = snapshot();
    for (var i = PlanController.limit; i >= 0; i--) {
      library.presentations.add(PresentationSummary(id: 'deck-$i', library: 'PPT',
        name: 'File ${i.toString().padLeft(4, '0')}', slides: i + 1));
    }
    show.onSnapshot(library);
    final searches = <String>[];
    core.answer = (r) {
      if (!r.hasSearchLibrary()) return null;
      searches.add(r.searchLibrary.query);
      return Response(libraryHits: LibraryHits());
    };
    final plan = PlanController(show)..setLibrary('PPT');
    expect(plan.resultsCurrent, isTrue);
    expect(plan.hits.value!.hits.length, PlanController.limit + 1);
    expect(plan.hit!.id, 'deck-0');
    expect(plan.hits.value!.hits.last.slides, PlanController.limit + 1);
    expect(searches, isEmpty);
    plan.setQuery('a line from the sermon');
    plan.setQuery('');
    await tester.pump();
    expect(searches, ['a line from the sermon']);
    expect(plan.hits.value!.hits.length, PlanController.limit + 1);
    await done(tester);
  });

  testWidgets('Enlarged presentation stays on the chosen page across split and narrow library views', (tester) async {
    window(tester, const Size(1366, 768), text: 1.25);
    final (show, core) = await loadedRundown(tester, fake: FakeCore()..protocolMinor = 34);
    final doc = importedDeck()..library = 'PPT';
    core.answer = (r) {
      if (r.hasSearchLibrary()) {
        return Response(libraryHits: LibraryHits(hits: [
          if (r.searchLibrary.library == 'PPT') LibraryHit(id: doc.id, name: doc.name, library: 'PPT', slides: 3),
        ]));
      }
      if (r.hasGetPresentation() && r.getPresentation.id == doc.id) {
        return Response(presentation: PresentationDoc(presentation: doc));
      }
      return null;
    };
    show.onTelemetry(rundownTelemetry(slide: 0));
    await tester.pumpWidget(app(show));
    await tester.pump();
    await key(tester, LogicalKeyboardKey.f12);
    await tester.tap(find.text('Library'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Presentations'));
    await tester.pumpAndSettle();
    await tester.tap(find.byWidgetPredicate((w) => w is Pressable &&
        (w.semanticLabel?.startsWith('Enlarge preview, Slide 2 of 3') ?? false)));
    await tester.pumpAndSettle();
    expect(find.text('Slide 2 of 3'), findsOneWidget);
    tester.view.physicalSize = const Size(800, 600);
    await tester.pumpAndSettle();
    expect(find.text('Slide 2 of 3'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.text('Slide 3 of 3'), findsOneWidget);
    tester.view.physicalSize = const Size(1366, 768);
    await tester.pumpAndSettle();
    await key(tester, LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(find.text('Slide 2 of 3'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Slide 2 of 3'), findsNothing);
    expect(find.text('Edit slides'), findsOneWidget);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Library adds a deck to the named service after reordering without changing Live', (tester) async {
    window(tester, const Size(800, 600), text: 1.25);
    final core = FakeCore()..protocolMinor = 56;
    final doc = importedDeck()..library = 'PPT';
    final initial = sundayRundownSnapshot()
      ..presentations.add(PresentationSummary(id: doc.id, name: doc.name, library: 'PPT', slides: 3))
      ..rundowns.add(Rundown(id: 'r2', name: 'Sore', date: '2026-12-13', startMinute: 1020,
        revision: Int64.ONE, segments: [Segment(id: 'g8', name: 'Firman'), Segment(id: 'g9', name: 'Penutup')]));
    final show = ShowController(core)..onSnapshot(initial)..onTelemetry(rundownTelemetry(slide: 0));
    final edits = <Rundown>[];
    void publish(Rundown r) {
      r.revision += Int64.ONE;
      show.onEvent(Event(rundownChanged: RundownChanged(id: r.id, revision: r.revision, rundown: r)));
    }
    core.answer = (request) {
      if (request.hasSearchLibrary()) return Response(libraryHits: LibraryHits());
      if (request.hasGetPresentation() && request.getPresentation.id == doc.id) {
        return Response(presentation: PresentationDoc(presentation: doc));
      }
      if (request.hasDeckPhone()) {
        expect(request.deckPhone.presentationId, doc.id);
        return Response(done: Done(id: 'https://presenter.gkbj.org/a123'));
      }
      if (request.hasEditRundown()) {
        final changed = request.editRundown.replace.deepCopy();
        edits.add(changed);
        publish(changed);
        return Response(done: Done(id: changed.id, revision: changed.revision));
      }
      return null;
    };
    await tester.pumpWidget(app(show));
    await tester.pump();
    await key(tester, LogicalKeyboardKey.f12);
    core.sent.clear();
    await tester.tap(find.text('Library'));
    await tester.pumpAndSettle();
    // One category picker replaces the tabs when the available width is limited.
    await tester.tap(find.text('Songs'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Presentations'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(doc.name).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Speaker remote'));
    await tester.pumpAndSettle();
    expect(find.text('/a123'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(edits, isEmpty);
    final add = find.text('Add to rundown…');
    await tester.tap(add);
    await tester.pumpAndSettle();
    Finder service(String title) => find.descendant(of: find.byType(MpMenu), matching: find.text(title));
    expect(service('IBADAH'), findsNothing, reason: 'archived services cannot receive cards');
    expect(service('Sore · 13 Dec 2026 · 17:00'), findsOneWidget);
    expect(service('Firman · Suggested'), findsOneWidget);
    expect(service('Firman'), findsOneWidget, reason: 'other services do not inherit the suggestion');
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(edits, isEmpty);
    expect(add, findsOneWidget);
    await key(tester, LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    // A second operator removes the highlighted segment before Enter.
    final saved = show.lib.value.rundown('r1')!.deepCopy();
    publish(saved.deepCopy()..segments.removeWhere((g) => g.id == 'g4'));
    await tester.pumpAndSettle();
    expect(service('Firman · Segment unavailable. Select another segment.'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(edits, isEmpty, reason: 'the new row under the pointer cannot receive this deck');
    expect(find.byType(MpMenu), findsNothing);
    saved.revision = show.lib.value.rundown('r1')!.revision;
    publish(saved);
    await tester.pumpAndSettle();
    await tester.tap(add);
    await tester.pumpAndSettle();
    final moved = show.lib.value.rundown('r2')!.deepCopy();
    moved.segments.add(moved.segments.removeAt(0));
    publish(moved);
    await tester.pumpAndSettle();
    final target = find.byWidgetPredicate((w) => w is MpButton && (w.semanticLabel?.startsWith('Add to Firman, Sore') ?? false));
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
    expect(edits.single.id, 'r2');
    expect(edits.single.segments.first.items, isEmpty);
    expect(edits.single.segments.last.items.single.presentation.presentationId, doc.id);
    expect(plan(find.text(doc.name)), findsOneWidget);
    expect(add, findsNothing);
    expect(show.playlistId.value, 'r1');
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Library reveals the right occurrence without adding a card or touching Live', (tester) async {
    window(tester, const Size(1366, 768));
    final core = PlanCore()..protocolMinor = 46;
    final snapshot = sundayRundownSnapshot();
    final service = snapshot.rundowns.first;
    service.segments[4].items.single.planningTitle = 'Reff penutup';
    snapshot.rundowns.add(service.deepCopy()..id = 'archive'..archived = true);
    final show = ShowController(core)..onSnapshot(snapshot);
    core.show = show;
    show.onTelemetry(rundownTelemetry(slide: 0));
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    core.sent.clear();
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Library').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).last, 'Lagu Kedua');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add to rundown…'));
    await tester.pumpAndSettle();
    expect(find.text('Praise & Worship · Already used'), findsOneWidget);
    expect(find.text('Penutup · Already used'), findsOneWidget);
    expect(find.textContaining('Suggested'), findsNothing);
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    final locations = find.text('Used on 2 cards');
    await tester.tap(locations);
    await tester.pumpAndSettle();
    final reprise = find.byWidgetPredicate((w) => w is MpButton &&
        (w.semanticLabel?.startsWith('Open Reff penutup in Penutup') ?? false));
    expect(reprise.hitTestable(), findsOneWidget);
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(reprise, findsNothing);
    await key(tester, LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tester.tap(reprise);
    await tester.pumpAndSettle();
    final view = tester.widget<Storyboard>(find.byType(Storyboard)).view;
    expect(view.plan.selectedItem.value, flat(service).ids.indexOf('i6'));
    expect(show.playlistId.value, service.id);
    expect(show.air.value.presentationId, 'a');
    expect(core.edits, isEmpty);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  for (final id in [false, true]) {
    testWidgets('Google Drive imports into Presentations without changing Live (ID $id)', (tester) async {
      window(tester, const Size(1366, 768), text: id ? 1.3 : 1);
      final (show, core) = await loadedRundown(tester, fake: FakeCore()..protocolMinor = 60);
      final requests = <ImportDeck>[];
      core.answer = (r) {
        if (r.hasSearchLibrary()) return Response(libraryHits: LibraryHits());
        if (!r.hasImportDeck()) return null;
        requests.add(r.importDeck);
        if (requests.length == 1) throw CoreError(ErrorCode.ERROR_CODE_REJECTED, 'Drive: access');
        return Response(deckImported: DeckImported(presentationId: 'deck-drive', slides: 3,
          deck: DeckImport(file: 'Bertumbuh dalam iman.pdf', pictures: DeckPictures.DECK_PICTURES_PDF)));
      };
      show.onTelemetry(rundownTelemetry(slide: 0));
      await tester.pumpWidget(app(show, locale: Locale(id ? 'id' : 'en')));
      await tester.pumpAndSettle();
      await key(tester, LogicalKeyboardKey.f12);
      final deck = plan(find.text(id ? 'Tambah presentasi' : 'Add presentation'));
      await tester.ensureVisible(deck);
      await tester.tap(deck);
      await tester.pumpAndSettle();
      final drive = find.byWidgetPredicate((w) => w is Pressable &&
          w.semanticLabel == (id ? 'Impor dari Google Drive' : 'Import from Google Drive'));
      expect(drive, findsOneWidget);
      await tester.tap(drive);
      await tester.pumpAndSettle();
      final url = field(id ? 'Tautan file Google Drive' : 'Google Drive file link');
      expect(tester.widget<EditableText>(url).focusNode.hasFocus, isTrue);
      await tester.enterText(url, 'https://drive.google.com/file/d/private/view');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.textContaining(id ? 'Siapa saja yang memiliki link' : 'Anyone with the link'), findsOneWidget);
      const link = 'https://drive.google.com/file/d/123456789abc/view';
      await tester.enterText(url, ' $link ');
      await tester.pump();
      final submit = find.text(id ? 'Impor' : 'Import').hitTestable();
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(requests.last, ImportDeck(driveUrl: link, library: 'PPT'));
      await tester.tap(find.text(id ? 'Selesai' : 'Done').hitTestable());
      await tester.pumpAndSettle();
      expect(url, findsNothing);
      expect(core.sent, isEmpty);
      await done(tester);
    });
  }

  testWidgets('Canva prepares the public view, with no file path and no change to Live', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await loadedRundown(tester, fake: FakeCore()..protocolMinor = 52);
    final requests = <ImportDeck>[];
    core.answer = (r) {
      if (r.hasSearchLibrary()) return Response(libraryHits: LibraryHits());
      if (!r.hasImportDeck()) return null;
      requests.add(r.importDeck);
      if (requests.length == 1) throw CoreError(ErrorCode.ERROR_CODE_REJECTED, 'Canva: link');
      return Response(deckImported: DeckImported(presentationId: 'canva-x', slides: 4, canvaPages: 3, canvaClips: 2,
        deck: DeckImport(file: 'Message', pictures: DeckPictures.DECK_PICTURES_CANVA)));
    };
    show.onTelemetry(rundownTelemetry(slide: 0));
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    await editBoard(tester, pictures: false);
    final deck = plan(find.text('Add presentation'));
    await tester.ensureVisible(deck);
    final menu = plan(find.byWidgetPredicate((w) => w is MpButton && w.semanticLabel == 'Actions for Firman'));
    expect(tester.getCenter(deck).dy, closeTo(tester.getCenter(menu).dy, 2),
      reason: 'Add presentation stays on the Firman heading.');
    await tester.tap(deck);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Canva'));
    await tester.pumpAndSettle();
    final url = field('Public view link');
    expect(tester.widget<EditableText>(url).focusNode.hasFocus, isTrue);
    await tester.enterText(url, 'https://www.canva.com/design/x/y/edit');
    await tester.pump();
    await tester.tap(find.text('Prepare slides'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Use a Canva public view link'), findsOneWidget);
    await tester.enterText(url, ' https://canva.link/example ');
    await tester.pump();
    await tester.tap(find.text('Prepare slides'));
    await tester.pumpAndSettle();
    expect(requests.last, ImportDeck(canvaUrl: 'https://canva.link/example', library: 'PPT'));
    expect(find.text('3 pages · 4 steps · 2 motion clips'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(url, findsNothing);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('A first deck stays in Decks and its chosen segment after a reorder', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await loadedRundown(tester, fake: FakeCore()..protocolMinor = 25);
    var imported = false;
    final edits = <Rundown>[];
    void publish(Rundown value) {
      value.revision += Int64.ONE;
      show.onEvent(Event(rundownChanged: RundownChanged(id: value.id, revision: value.revision, rundown: value)));
    }
    core.answer = (r) {
      if (r.hasImportDeck()) {
        expect(r.importDeck.library, 'PPT');
        imported = true;
        return Response(deckImported: DeckImported(presentationId: 'new', slides: 3, deck: DeckImport(file: 'Message.pdf')));
      }
      if (r.hasSearchLibrary()) {
        return Response(libraryHits: LibraryHits(hits: [
          if (imported) for (final id in ['older', 'new']) LibraryHit(id: id, library: 'PPT', name: 'Message', slides: 3),
        ]));
      }
      if (r.hasEditRundown()) {
        final next = r.editRundown.replace.deepCopy();
        edits.add(next);
        publish(next);
        return Response(done: Done(id: next.id, revision: next.revision));
      }
      return null;
    };
    show.onTelemetry(rundownTelemetry(slide: 0));
    await tester.pumpWidget(app(show));
    await tester.pump();
    await key(tester, LogicalKeyboardKey.f12);
    final deck = plan(find.text('Add presentation'));
    await tester.ensureVisible(deck);
    await tester.tap(deck);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Import PDF or PowerPoint…'));
    await tester.pumpAndSettle();
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(field('File'), findsNothing);
    expect(tester.widget<EditableText>(field('Library')).focusNode.hasFocus, isTrue);
    await tester.tap(find.text('Import PDF or PowerPoint…'));
    await tester.pumpAndSettle();
    await tester.enterText(field('File'), r'C:\Sermons\Message.pdf');
    await tester.pump();
    await tester.tap(find.text('Import'));
    await tester.pumpAndSettle();
    expect(edits, isEmpty);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    final changed = show.lib.value.rundown('r1')!.deepCopy();
    changed.segments.insert(2, changed.segments.removeAt(3));
    publish(changed);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(MpButton, 'Add to Firman'));
    await tester.pumpAndSettle();
    final segment = edits.single.segments.firstWhere((g) => g.id == 'g4');
    expect(segment.items.single.presentation.presentationId, 'new');
    expect(field('Library'), findsNothing, reason: 'the inspector replaces the picker after adding the deck');
    expect(find.widgetWithText(MpButton, 'Add to Firman'), findsNothing);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Library offers retry after a failed search and restores the selected preview after editing', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await loadedRundown(tester, fake: FakeCore()..protocolMinor = 25);
    var offline = true;
    core.answer = (r) {
      if (!r.hasSearchLibrary()) return null;
      if (offline) throw CoreError(ErrorCode.ERROR_CODE_CORE_UNAVAILABLE, 'offline');
      if (r.searchLibrary.query == 'lax') return Response(libraryHits: LibraryHits());
      return Response(libraryHits: LibraryHits(hits: [
        for (final p in [songA(), songB()]) LibraryHit(id: p.id, name: p.name, library: 'Song', slides: slideCount(p)),
      ]));
    };
    show.onTelemetry(rundownTelemetry(slide: 0));
    await tester.pumpWidget(app(show));
    await tester.pump();
    await key(tester, LogicalKeyboardKey.f12);
    await tester.tap(find.text('Library'));
    await tester.pumpAndSettle();
    expect(find.text('Edit lyrics'), findsNothing);
    offline = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    // On Web, moving an ancestor in the DOM blurs the input and selects the whole query again.
    List<int> searchPosition() {
      var node = tester.getSemantics(field('Library'));
      final path = [node.id];
      while (node.parent != null) {
        final parent = node.parent!;
        path.add(parent.debugListChildrenInOrder(DebugSemanticsDumpOrder.traversalOrder).indexOf(node));
        node = parent;
      }
      return path;
    }
    await tester.tap(field('Library'));
    await tester.pumpAndSettle();
    final position = searchPosition();
    await tester.enterText(field('Library'), 'lax');
    await tester.pumpAndSettle();
    expect(searchPosition(), position);
    await tester.enterText(field('Library'), 'lag');
    await tester.pumpAndSettle();
    expect(searchPosition(), position);
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(tester.widget<EditableText>(field('Library')).focusNode.hasFocus, isFalse);
    await tester.tap(find.text('Library').first);
    await tester.pumpAndSettle();
    final search = tester.widget<EditableText>(field('Library'));
    expect(search.focusNode.hasFocus, isTrue, reason: 'Reopening the active Library returns the keyboard to search.');
    expect(search.controller.text, 'lag');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Back to rundown'), findsOneWidget, reason: 'Enter opens the highlighted result of a partial title search');
    await tester.tap(find.text('Back to rundown'));
    await tester.pumpAndSettle();
    await tester.tap(field('Library'));
    await key(tester, LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(find.textContaining('Lagu kedua baris satu'), findsWidgets);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Back to rundown'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Lagu kedua baris satu'), findsWidgets);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Import deck: the file goes to the chosen library, the result names the missing fonts', (tester) async {
    final core = await planning(tester);
    await tester.tap(find.text('Add content'));
    await tester.pump();
    await tester.tap(find.text('Import PDF or PowerPoint…'));
    await tester.pump();
    expect(find.text('Import PDF or PowerPoint'), findsOneWidget);
    await tester.enterText(field('File'), r'C:\Khotbah\berani-melangkah.pptx');
    await tester.pump();
    await tester.tap(find.text('Import'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final sent = core.requests.lastWhere((r) => r.hasImportDeck()).importDeck;
    expect(sent.path, r'C:\Khotbah\berani-melangkah.pptx');
    expect(sent.library, isNotEmpty);
    expect(find.textContaining('Compare with the original or use a PDF to preserve the layout.'), findsOneWidget);
    expect(find.text('Missing font Oswald. Slides 1–8 can look different.'), findsOneWidget);
    expect(find.text('Missing font Merriweather. Slides 1–3, 5, 7 can look different.'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Close').last);
    await tester.pump();
    expect(find.text('Import PDF or PowerPoint'), findsNothing);
    await done(tester);
  });
}
