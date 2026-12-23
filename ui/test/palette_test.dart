// Ctrl+K, the command palette, against a fake core that searches the library and the Bible: the
// keyboard path, each kind of result, and a song outside the playlist that is cued but never sent.
import 'dart:async';
import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:fixnum/fixnum.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide Action, Element;
import 'package:flutter_test/flutter_test.dart' hide group;
import 'package:mypresenter_ui/api/client.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart';
import 'package:mypresenter_ui/design/icons.dart' show MpIcons;
import 'package:mypresenter_ui/design/widgets.dart' show MpButton, Pressable;
import 'package:mypresenter_ui/edit/storyboard.dart' show EditInspector, LibraryPage, Storyboard;
import 'package:mypresenter_ui/help/guide.dart' show searchGuide;
import 'package:mypresenter_ui/l10n/strings.dart' show lookupS;
import 'package:mypresenter_ui/screens/screens_screen.dart' show ScreensScreen;
import 'package:mypresenter_ui/plan/plan.dart' show matchIn;
import 'package:mypresenter_ui/show/chrome.dart' show clockNow;
import 'package:mypresenter_ui/show/keys.dart';
import 'package:mypresenter_ui/show/search.dart';
import 'package:mypresenter_ui/show/slide_tile.dart';
import 'package:mypresenter_ui/state/show.dart';

import 'support.dart';

/// Not in the playlist: a song whose first slide is switched off, and a reading in the Ayat library.
Presentation songC() => Presentation(
  id: 'c',
  name: 'Lagu Ketiga',
  library: 'Song',
  groups: [
    group('c-v', 'Verse', [
      slide('c0', 'Slide yang dimatikan', enabled: false),
      slide('c1', 'Ia di siksa bagi kita\nSetiap ayat-Mu kupegang'),
      slide('c2', 'Kasih-Mu besar\nS\u2019gala puji bagi-Mu'),
    ]),
  ],
);

Presentation readingB() => Presentation(
  id: 'r2',
  name: 'Ayat Pagi',
  library: 'Ayat',
  groups: [group('r2-g', 'Group', [slide('r2a', 'Bacaan pagi satu'), slide('r2b', 'Bacaan pagi dua')])],
);

final extra = {for (final p in [songC(), readingB()]) p.id: p};

/// Answers library and Bible searches the way the core ranks them, and applies playlist edits.
class PaletteCore extends FakeCore {
  late ShowController show;
  final requests = <Request>[];
  final made = <String, Presentation>{};
  Completer<void>? waitForReading;
  Completer<void>? waitForLibrary;
  var revision = 1;

  @override
  Future<Response> request(Request r, {Duration timeout = const Duration(seconds: 5)}) async {
    requests.add(r);
    final more = {...extra, ...made};
    if (r.hasGetPresentation() && more.containsKey(r.getPresentation.id)) {
      return Response(presentation: PresentationDoc(presentation: more[r.getPresentation.id], revision: Int64(1)));
    }
    if (r.hasSearchLibrary()) {
      if (waitForLibrary case final wait?) await wait.future;
      final q = r.searchLibrary.query;
      final hits = <LibraryHit>[];
      for (final p in [...docs.values, ...more.values]) {
        final lines = [for (final s in p.groups.expand((g) => g.slides)) ...s.elements.where((e) => e.hasText()).expand((e) => e.text.text.split('\n'))];
        final rank = titleRank(p.name, q);
        final line = lines.where((l) => matchIn(l, q) != null).firstOrNull;
        if (rank == null && line == null) continue;
        hits.add(
          LibraryHit(id: p.id, name: p.name, library: p.library, slides: slideCount(p), line: rank == null ? line : lines.first, title: rank != null, rank: rank ?? 3),
        );
      }
      hits.sort((a, b) => a.rank != b.rank ? a.rank - b.rank : a.name.compareTo(b.name));
      return Response(libraryHits: LibraryHits(hits: hits, total: hits.length));
    }
    if (r.hasListBibles()) {
      return Response(bibles: BibleList(bibles: [BibleInfo(abbreviation: 'TB', name: 'Terjemahan Baru', books: 66)]));
    }
    if (r.hasLookupScripture()) {
      if (!r.lookupScripture.reference.startsWith('yoh')) throw CoreError(ErrorCode.ERROR_CODE_BAD_REQUEST, 'not a reference');
      return Response(
        scripture: Scripture(label: 'Yohanes 3:16', bible: 'TB', verses: [Verse(book: 'Yohanes', chapter: 3, verse: 16, text: 'Ayat contoh untuk tes pertama.')]),
      );
    }
    if (r.hasSearchScripture()) {
      final hit = ScriptureHit(label: 'Mazmur 119:105', reference: 'Mazmur 119:105', text: 'Ayat contoh untuk tes kata.');
      return Response(scriptureHits: ScriptureHits(hits: [if (r.searchScripture.query.contains('ayat')) hit]));
    }
    if (r.hasMakeScripture()) {
      if (waitForReading case final wait?) await wait.future;
      final parts = r.makeScripture.slideParts;
      final p = Presentation(id: 'mzm', name: 'Mazmur 119:105', library: 'Ayat', groups: [group('m', 'Group', [
        for (var i = 0; i < (parts == 0 ? 1 : parts); i++) slide('m$i', 'Ayat contoh ${i + 1}'),
      ])]);
      if (!r.makeScripture.preview) made[p.id] = p;
      return Response(presentation: PresentationDoc(presentation: p, revision: Int64(1)));
    }
    if (r.hasEditPlaylist()) {
      revision++;
      show.onEvent(Event(playlistChanged: PlaylistChanged(id: r.editPlaylist.id, revision: Int64(revision), ops: r.editPlaylist.ops)));
      return Response(done: Done(revision: Int64(revision)));
    }
    return super.request(r, timeout: timeout);
  }
}

Future<(ShowController, PaletteCore)> palette(WidgetTester tester, {Size size = const Size(1920, 1032)}) async {
  window(tester, size);
  final core = PaletteCore();
  final snap = snapshot()
    ..presentations.addAll([
      for (final p in extra.values)
        PresentationSummary(id: p.id, name: p.name, library: p.library, revision: Int64(1), slides: slideCount(p)),
    ]);
  final show = ShowController(core)..onSnapshot(snap);
  core.show = show;
  show.onTelemetry(telemetry(slide: 2, item: 1)); // Lagu Pembuka, slide 3, is on air
  core.sent.clear();
  await tester.pumpWidget(app(show));
  await tester.pump();
  return (show, core);
}

Future<void> key(WidgetTester tester, LogicalKeyboardKey k, {bool ctrl = false}) async {
  if (ctrl) await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(k);
  if (ctrl) await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pump();
}

final field = find.descendant(of: find.byType(SearchPalette), matching: find.byType(EditableText));

Future<void> type(WidgetTester tester, String text) async {
  await tester.enterText(field, text);
  await tester.pump(const Duration(milliseconds: 100)); // the palette waits 80 ms for typing to stop
  await tester.pump();
}

/// The rows in the order drawn, by their title.
List<String> rows(WidgetTester tester) {
  final list = find.descendant(of: find.byType(SearchPalette), matching: find.byType(ListView));
  final titles = tester.widgetList<Text>(find.descendant(of: list, matching: find.byType(Text))).toList();
  return [for (final t in titles) ?t.data];
}

double top(WidgetTester tester, String text) => tester.getTopLeft(find.descendant(of: find.byType(SearchPalette), matching: find.text(text)).first).dy;

Future<void> done(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 10));
}

void main() {
  setUpAll(loadFonts);
  setUp(() => clockNow = () => DateTime(2026, 12, 13, 7, 30, 15));

  testWidgets('Search explains when practice is available and opens it without sending to Live', (tester) async {
    final (show, core) = await palette(tester);
    await key(tester, LogicalKeyboardKey.keyK, ctrl: true);
    await type(tester, 'rehearsal');
    expect(find.textContaining('Practice is available after Live'), findsOneWidget);
    expect(find.text('Practice without outputs'), findsNothing);
    show.onTelemetry(telemetry(id: ''));
    await type(tester, 'simulation');
    await tester.tap(find.text('Practice without outputs'));
    await tester.pumpAndSettle();
    expect(find.text('Press Space, or select Start below'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.space);
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Practice without outputs'), findsNothing);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Search opens the exact card in Edit without changing the live or prepared slide', (tester) async {
    window(tester, const Size(1366, 768));
    final core = FakeCore()..protocolMinor = 46;
    final snapshot = sundayRundownSnapshot();
    final plan = snapshot.rundowns.first;
    plan.segments[4].items.first.planningTitle = 'Reff penutup';
    final show = ShowController(core)..onSnapshot(snapshot)..onTelemetry(rundownTelemetry(slide: 2));
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    core.sent.clear();
    show.cueItem(7);
    final cue = show.cue.value;
    await key(tester, LogicalKeyboardKey.keyK, ctrl: true);
    await type(tester, 'black screen');
    expect(find.textContaining('· Emergency'), findsOneWidget);
    await type(tester, 'Reff penutup');
    expect(find.text('Open in Edit'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.keyE, ctrl: true);
    await tester.pumpAndSettle();
    expect(find.byType(SearchPalette), findsNothing);
    final view = tester.widget<Storyboard>(find.byType(Storyboard)).view;
    expect(view.plan.selectedItem.value, flat(plan).ids.indexOf('i6'));
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    expect(show.air.value.presentationId, 'a');
    expect(show.air.value.slide, 2);
    expect(show.cue.value, cue);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  test('titles rank as the core ranks them; keys read as Windows writes them', () {
    expect(titleRank('Hide background', 'hide background'), 0);
    expect(titleRank('Hide background', 'hide'), 1);
    expect(titleRank('Display: Ayat', 'ayat'), 2);
    expect(titleRank('Timer: start Khotbah', 'khotbah start'), 4);
    expect(titleRank('Besar Setia-Mu', 'setiamu'), 2);
    expect(titleRank('Bapa Kudus', 'aku'), isNull);
    expect(matchIn('Ia di siksa bagi kita', 'disiksa'), (3, 11));
    expect(matchIn('S\u2019gala puji', 'segala'), (0, 6), reason: 'the whole word marks the elision');
    expect(titleRank("S'gala Puji", 'segala puji'), 0);
    expect([keyName(Keys.clear[Layer.LAYER_BACKGROUND]!), keyName(Keys.workspace[1]), keyName(Keys.look[0]), keyName(Keys.settings), keyName(Keys.help)], [
      'F3',
      'Ctrl+2',
      'Alt+1',
      'Ctrl+,',
      '?',
    ]);
  });

  test('A card keeps its Edit position in search when another card cannot play', () {
    final plan = sundayRundownSnapshot().rundowns.first;
    final snapshot = flat(plan);
    final list = rankEntries(
      query: 'Lagu Kedua', items: snapshot.node.items, rundown: snapshot,
      playable: (i) => {'i5', 'i6'}.contains(snapshot.ids[i]), library: const {}, actions: const [],
    );
    expect(list.map((e) => e.detail), ['Praise & Worship · 3', 'Penutup · 1']);
    expect(list.map((e) => e.card?.$2), ['i5', 'i6']);
  });

  test('one ranked list: rank first, then playlist items, actions, the library, verses', () {
    final items = [item(songA()), item(songB())];
    final list = rankEntries(
      query: 'lagu',
      items: items,
      playable: (_) => true,
      library: const {},
      actions: [PaletteAction('Lagu: no action has this', () {})],
      hits: [
        LibraryHit(id: 'c', name: 'Lagu Ketiga', library: 'Song', rank: 1, title: true, line: 'Lagu ketiga'),
        LibraryHit(id: 'b', name: 'Lagu Kedua', library: 'Song', rank: 1, title: true, line: 'Lagu Kedua '),
        LibraryHit(id: 'r2', name: 'Ayat Pagi', library: 'Ayat', rank: 3, line: 'lagu pagi'),
      ],
      verses: [const PaletteEntry(EntryKind.verse, 4, 'Mazmur 1:1')],
    );
    expect([for (final e in list) (e.kind, e.title)], [
      (EntryKind.item, 'Lagu Pembuka'),
      (EntryKind.item, 'Lagu Kedua'), // in the playlist: listed once, as its item
      (EntryKind.action, 'Lagu: no action has this'),
      (EntryKind.song, 'Lagu Ketiga'),
      (EntryKind.reading, 'Ayat Pagi'),
      (EntryKind.verse, 'Mazmur 1:1'),
    ]);
    expect(list[1].detail, isEmpty);
    expect(list[3].detail, isEmpty);
    expect(list[4].detail, 'lagu pagi');
  });

  test('What opens a place ranks above what changes the screens, and an alias above letters inside a word', () {
    PaletteEntry first(String query) => rankEntries(query: query, items: const [], playable: (_) => true, library: const {}, actions: [
      PaletteAction('Apply preset · Poster', () {}, affectsOutput: true),
      PaletteAction('Add content', () {}, destination: MpIcons.plus, keywords: 'poster picture'),
      PaletteAction('Open Edit: Rundown', () {}, destination: MpIcons.pencil),
      PaletteAction('Reverse', () {}, keywords: 'undo'),
      PaletteAction('Clear all', () {}, affectsOutput: true, keys: 'F1'),
      PaletteAction('Clear search', () {}, destination: MpIcons.x),
    ]).first;
    expect(first('poster').title, 'Add content');
    expect(first('undo').title, 'Reverse');
    expect(first('clear').title, 'Clear search');
    expect(first('clear all').title, 'Clear all', reason: 'its own name');
    expect(first('f1').title, 'Clear all');
  });

  testWidgets('Search finds the words that operators use', (tester) async {
    final (_, core) = await palette(tester);
    core.protocolMinor = 60;
    await key(tester, LogicalKeyboardKey.keyK, ctrl: true);
    for (final (query, title) in [
      ('reff', 'Help · Jump in a song'), ('chorus', 'Help · Jump in a song'), ('remote', 'Help · Use a slide remote'),
      ('undo', 'Undo'), ('settings', 'Settings'), ('pengaturan', 'Settings'),
    ]) {
      await type(tester, query);
      expect(find.descendant(of: find.byType(SearchPalette), matching: find.text(title)), findsOneWidget, reason: query);
    }
    await type(tester, 'use a slide remote');
    await tester.tap(find.text('Help · Use a slide remote'));
    await tester.pumpAndSettle();
    expect(find.text('Use a slide remote'), findsWidgets, reason: 'the guide opens at the topic');
    for (final lang in ['en', 'id']) {
      final s = lookupS(Locale(lang));
      for (final topic in [s.helpJumpTopic, s.helpRemoteTopic]) {
        expect(searchGuide(lang, topic).first.slug, '02-going-live');
      }
    }
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Command changes workspace on Mac without entering slide digits or taking a cue', (tester) async {
    final (_, core) = await palette(tester, size: const Size(1366, 768));
    expect(keyName(Keys.workspace[1]), 'Cmd+2');
    expect(keyName(Keys.edit), 'Cmd+E');
    for (final k in [LogicalKeyboardKey.digit2, LogicalKeyboardKey.digit1]) {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft, platform: 'macos');
      await tester.sendKeyEvent(k, platform: 'macos');
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft, platform: 'macos');
      await tester.pumpAndSettle();
      expect(find.byType(Storyboard), k == LogicalKeyboardKey.digit2 ? findsOneWidget : findsNothing);
      expect(core.sent, isEmpty);
    }
    await done(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('Control+Tab switches Live and Edit only once per press and never takes a cue', (tester) async {
    final (_, core) = await palette(tester, size: const Size(1366, 768));
    expect(keyName(Keys.modeTab), 'Ctrl+Tab');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    for (final edit in [true, false]) {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(find.byType(Storyboard), edit ? findsOneWidget : findsNothing);
    }
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    expect(core.sent, isEmpty);
    await done(tester);
  }, variant: TargetPlatformVariant(<TargetPlatform>{TargetPlatform.macOS, TargetPlatform.windows}));

  testWidgets('Command+K, clear and Escape return to the unfinished stage message', (tester) async {
    final (_, core) = await palette(tester);
    expect(keyName(Keys.search), 'Cmd+K');
    expect(keyName(Keys.redo), 'Cmd+Shift+Z');
    await key(tester, LogicalKeyboardKey.keyM);
    await tester.pumpAndSettle();
    final message = tester.widget<EditableText>(find.byType(EditableText));
    await tester.enterText(find.byType(EditableText), 'Ulangi chorus');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft, platform: 'macos');
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK, platform: 'macos');
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft, platform: 'macos');
    await tester.pumpAndSettle();
    final input = tester.getSemantics(field).id;
    await type(tester, 'Lagu');
    expect(tester.getSemantics(field).id, input);
    await tester.tap(find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Clear search')));
    await tester.pumpAndSettle();
    expect(tester.widget<EditableText>(field).controller.text, isEmpty);
    expect(tester.widget<EditableText>(field).focusNode.hasFocus, isTrue);
    expect(tester.getSemantics(field).id, input);
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(message.focusNode.hasPrimaryFocus, isTrue);
    expect(message.controller.text, 'Ulangi chorus');
    expect(core.sent, isEmpty);
    await done(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  test('A renamed card is searchable by title and by its original filename', () {
    final item = playlistItemOf(Item(id: 'picture', planningTitle: 'Church picnic',
        media: MediaItem(name: 'DSC_9803.jpg', path: '/photos/DSC_9803.jpg', standalone: true)));
    for (final query in ['picnic', 'DSC_9803']) {
      final found = rankEntries(query: query, items: [item], playable: (_) => true, library: const {}, actions: const []);
      expect(found.single.title, 'Church picnic');
      expect(found.single.item, 0);
      if (query == 'DSC_9803') expect(found.single.detail, contains('DSC_9803.jpg'));
    }
    final deck = playlistItemOf(Item(id: 'pdf', planningTitle: 'Grace', presentation:
        PresentationItem(presentationId: 'p1', name: 'SERMON_FINAL')));
    final match = rankEntries(query: 'SERMON_FINAL.pdf', items: [deck], playable: (_) => true, library: const {},
        actions: const [], deckFile: (id) => id == 'p1' ? r'D:\Private\SERMON_FINAL.pdf' : null);
    expect(match.single.title, 'Grace');
    expect(match.single.detail, 'SERMON_FINAL.pdf');
  });

  test('Empty search with an empty rundown cannot default to clearing live output', () {
    final clear = PaletteAction('Clear all', () {});
    final go = PaletteAction('Readiness', () {}, destination: MpIcons.checkedBox);
    List<PaletteEntry> results(String q) => rankEntries(query: q, items: const [], playable: (_) => false,
      library: const {}, actions: [clear, go]);
    expect(results('').single.action, go);
    expect(results('clear').single.action, clear);
  });

  testWidgets('Destination shortcuts and task names open Edit without sending anything to the booth', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await loadedRundown(tester, fake: FakeCore()..protocolMinor = 36);
    show.onTelemetry(rundownTelemetry(slide: 0));
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    Future<void> search() async {
      await key(tester, LogicalKeyboardKey.keyK, ctrl: true);
      await tester.pumpAndSettle();
    }
    await search();
    final palette = find.byType(SearchPalette);
    await tester.tap(find.descendant(of: palette, matching: find.text('Library')));
    await tester.pumpAndSettle();
    expect(find.byType(LibraryPage), findsOneWidget);
    await search();
    await type(tester, 'projector');
    expect(rows(tester).first, 'Outputs');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.byType(ScreensScreen), findsOneWidget);
    await search();
    await type(tester, 'import pdf');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    final inspector = find.byType(EditInspector);
    await tester.tap(find.descendant(of: inspector, matching: find.text('Opening')));
    await tester.pumpAndSettle();
    expect(find.text('Import PDF or PowerPoint'), findsOneWidget);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Preview, cue and immediate commands have separate keyboard paths', (tester) async {
    window(tester, const Size(1024, 560));
    final (show, core) = await loadedRundown(tester, fake: FakeCore()..protocolMinor = 46);
    show.onTelemetry(rundownTelemetry(slide: 0)..progress.skipped.add('i4'));
    final order = flat(show.lib.value.rundown('r1')!).ids;
    final reprise = order.indexOf('i6');
    show.cueItem(reprise);
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    core.sent.clear();
    Future<void> findCard(String query) async {
      await key(tester, LogicalKeyboardKey.keyK, ctrl: true);
      await tester.pumpAndSettle();
      await type(tester, query);
      await tester.pumpAndSettle();
    }
    Future<void> preview() async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await key(tester, LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.pumpAndSettle();
    }
    await findCard('Lagu Kedua');
    expect(find.text('View card'), findsOneWidget);
    await preview();
    expect(show.viewed.value, order.indexOf('i5'));
    expect(show.next?.item, reprise);
    expect(find.byType(SearchPalette), findsNothing);
    await tester.tap(find.text('Back to Live · Lagu Pembuka'));
    await tester.pumpAndSettle();
    expect(show.viewingLive, isTrue);
    expect(show.next?.item, reprise);
    await findCard('Bacaan Alkitab');
    expect(find.descendant(of: find.byType(SearchPalette), matching: find.text('Skipped')), findsOneWidget);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(show.viewed.value, order.indexOf('i4'));
    expect(show.next?.item, reprise);
    expect(find.text('Cue this card'), findsNothing);
    await findCard('Clear all');
    expect(find.text('Changes Live'), findsOneWidget);
    await preview();
    expect(find.byType(SearchPalette), findsOneWidget);
    await key(tester, LogicalKeyboardKey.escape);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Readiness in search opens the shared panel without sending a cue', (tester) async {
    final (_, core) = await palette(tester);
    await key(tester, LogicalKeyboardKey.keyK, ctrl: true);
    await tester.pumpAndSettle();
    await type(tester, 'Readiness');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(field, findsNothing);
    expect(find.text('System health'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.escape);
    expect(find.text('System health'), findsNothing);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  for (final when in ['before', 'after']) {
    testWidgets('F9 keeps the monitors and the query when a search returns $when closing Help', (tester) async {
      final (show, core) = await palette(tester, size: const Size(1366, 768));
      final selected = find.bySemanticsLabel(RegExp(r'^Lagu Pembuka, .*Live'));
      expect(selected, findsOneWidget);
      await key(tester, LogicalKeyboardKey.keyK, ctrl: true);
      await tester.pumpAndSettle();
      final delayed = core.waitForLibrary = Completer<void>();
      await type(tester, 'Lagu Kedua');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      final selection = when == 'before'
          ? const TextSelection(baseOffset: 9, extentOffset: 5)
          : const TextSelection.collapsed(offset: 4);
      tester.widget<EditableText>(field).controller.selection = selection;
      await key(tester, LogicalKeyboardKey.f9);
      await tester.pump(const Duration(milliseconds: 200));
      expect(field, findsNothing);
      expect(find.text('Blank or black screen').hitTestable(), findsOneWidget);
      expect(find.text('Audience').hitTestable(), findsOneWidget);
      expect(selected, findsNothing, reason: 'covered cards must leave the semantics tree');
      if (when == 'before') delayed.complete();
      await tester.pump(const Duration(milliseconds: 120));
      expect(show.cue.value, isNull);
      await key(tester, LogicalKeyboardKey.escape);
      if (when == 'after') delayed.complete();
      await tester.pumpAndSettle();
      expect(show.cue.value, isNull);
      final restored = tester.widget<EditableText>(field);
      expect(restored.controller.text, 'Lagu Kedua');
      expect(restored.controller.selection, selection);
      expect(restored.focusNode.hasFocus, isTrue);
      expect(core.sent, isEmpty);
      await key(tester, LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(selected, findsOneWidget);
      await key(tester, LogicalKeyboardKey.space);
      expect(core.sent, [goSlide('a', 3)]);
      await done(tester);
    });
  }

  testWidgets('Ctrl+K opens in every workspace; Up, Down and Enter run the chosen action; Esc gives the keys back', (tester) async {
    final (show, core) = await palette(tester);
    for (final ws in [LogicalKeyboardKey.digit2, LogicalKeyboardKey.digit3, LogicalKeyboardKey.digit4, LogicalKeyboardKey.digit1]) {
      await key(tester, ws, ctrl: true);
      await tester.pump(const Duration(milliseconds: 50));
      await key(tester, LogicalKeyboardKey.keyK, ctrl: true);
      await tester.pump(const Duration(milliseconds: 200));
      expect(field, findsOneWidget, reason: 'workspace Ctrl+${ws.keyLabel}');
      expect(tester.binding.focusManager.primaryFocus?.debugLabel, 'search');
      await key(tester, LogicalKeyboardKey.escape);
      expect(field, findsNothing);
    }
    // Esc gave the keys back to the show: Space sends the next slide
    await key(tester, LogicalKeyboardKey.space);
    expect(core.sent, [goSlide('a', 3)]);
    core.sent.clear();

    await key(tester, LogicalKeyboardKey.keyK, ctrl: true);
    await tester.pump(const Duration(milliseconds: 200));
    // Browsing shows the rundown and navigation. An explicit query reveals
    // the same Live commands and shortcuts without putting them on the home list.
    expect(top(tester, 'Lagu Pembuka'), lessThan(top(tester, 'Readiness')));
    expect(find.descendant(of: find.byType(SearchPalette), matching: find.text('Clear all')), findsNothing);
    await type(tester, 'f1');
    expect(find.descendant(of: find.byType(SearchPalette), matching: find.text('Clear all')), findsOneWidget);
    final all = find.descendant(of: find.byType(SearchPalette), matching: find.text('Clear all'));
    expect(tester.getSemantics(all).label, contains('Stops music and the Stage timer. The session stays live.'));
    expect(find.descendant(of: find.byType(SearchPalette), matching: find.text('F1')), findsOneWidget);
    await type(tester, 'clear');
    expect(rows(tester).where((t) => t.startsWith('Clear')).toList(), [
      'Clear all',
      'Clear slide',
      'Clear background',
      'Clear graphics',
      'Clear audio',
      'Clear Stage message',
    ]);
    expect(find.text('Run'), findsOneWidget, reason: 'the footer says what Enter does');
    await key(tester, LogicalKeyboardKey.arrowDown);
    await key(tester, LogicalKeyboardKey.arrowUp);
    await key(tester, LogicalKeyboardKey.arrowDown);
    expect(core.sent, isEmpty, reason: 'Up and Down only choose');
    await tester.testTextInput.receiveAction(TextInputAction.done); // Enter in the field
    await tester.pump();
    expect(core.sent, [LiveCommand(clear_8: Layer.LAYER_SLIDE)]);
    expect(field, findsNothing);

    // Enter right after typing runs what was typed, not what the list showed before
    await key(tester, LogicalKeyboardKey.keyK, ctrl: true);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.enterText(field, 'open edit: rundown');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    expect(field, findsNothing);
    expect(find.text('Add rundown'), findsOneWidget, reason: 'Open Edit: Rundown ran: the storyboard and its rail');
    expect(show.cue.value, isNull);
    await done(tester);
  });

  testWidgets('Page Down covers the visible search rows and Page Up returns without taking a cue', (tester) async {
    final (show, core) = await palette(tester, size: const Size(1024, 560));
    await key(tester, LogicalKeyboardKey.keyK, ctrl: true);
    await tester.pumpAndSettle();
    await type(tester, 'a');
    final list = find.descendant(of: find.byType(SearchPalette), matching: find.byType(ListView));
    final rows = find.descendant(of: list, matching: find.byType(Pressable));
    final picked = find.descendant(of: list, matching: find.byWidgetPredicate((w) => w is Pressable && w.selected == true));
    final visible = rows.evaluate().where((row) =>
        tester.getBottomLeft(find.byWidget(row.widget)).dy <= tester.getBottomLeft(list).dy).length;
    expect(rows.evaluate().length, greaterThan(visible));
    await key(tester, LogicalKeyboardKey.pageDown);
    expect(tester.widget(picked), same(tester.widget(rows.at(visible - 1))));
    await key(tester, LogicalKeyboardKey.pageUp);
    expect(tester.widget(picked), same(tester.widget(rows.first)));
    expect(show.cue.value, isNull);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Typing keeps previous matches in place but makes them inert until the answer', (tester) async {
    final (show, core) = await palette(tester);
    await key(tester, LogicalKeyboardKey.keyK, ctrl: true);
    await tester.pumpAndSettle();
    await type(tester, 'lagu');
    final old = find.descendant(of: find.byType(SearchPalette), matching: find.text('Lagu Pembuka'));
    final row = find.ancestor(of: old, matching: find.byType(Pressable));
    expect(tester.widget<Pressable>(row).selected, isTrue);
    final position = tester.getCenter(row);
    final wait = core.waitForLibrary = Completer<void>();
    await tester.enterText(field, 'lagu ke');
    await tester.pump();
    expect(find.text('Searching…'), findsOneWidget);
    expect(tester.widget<Pressable>(row).selected, isFalse);
    expect(tester.widget<Pressable>(row).onPressed, isNull);
    expect(tester.getCenter(row), position);
    expect(old.hitTestable(), findsNothing);
    await tester.tapAt(position);
    await tester.pump(const Duration(milliseconds: 310));
    expect(find.text('Searching…'), findsOneWidget);
    wait.complete();
    await tester.pumpAndSettle();
    expect(old, findsNothing);
    expect(rows(tester), contains('Lagu Kedua'));
    expect(show.cue.value, isNull);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('An unanswered search cannot run a Live command, even after Enter or Escape', (tester) async {
    final (_, core) = await palette(tester);
    await key(tester, LogicalKeyboardKey.keyK, ctrl: true);
    await tester.pumpAndSettle();
    for (final dismiss in [false, true]) {
      final wait = core.waitForLibrary = Completer<void>();
      await type(tester, dismiss ? 'clear slide' : 'clear');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      if (dismiss) await key(tester, LogicalKeyboardKey.escape);
      wait.complete();
      await tester.pumpAndSettle();
      expect(core.sent, isEmpty);
      expect(field, dismiss ? findsNothing : findsOneWidget);
    }
    await done(tester);
  });

  testWidgets('A failed library search keeps the query and the rundown available for retry', (tester) async {
    final (_, core) = await palette(tester);
    await key(tester, LogicalKeyboardKey.keyK, ctrl: true);
    await tester.pumpAndSettle();
    final wait = core.waitForLibrary = Completer<void>();
    await type(tester, 'Lagu');
    wait.completeError(CoreError(ErrorCode.ERROR_CODE_CORE_UNAVAILABLE, 'offline'));
    await tester.pumpAndSettle();
    expect(rows(tester), contains('Lagu Pembuka'));
    expect(rows(tester), isNot(contains('Lagu Ketiga')));
    expect(find.text('Library unavailable. Check the booth connection.'), findsOneWidget);
    core.waitForLibrary = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(rows(tester), contains('Lagu Ketiga'));
    expect(tester.widget<EditableText>(field).controller.text, 'Lagu');
    expect(tester.widget<EditableText>(field).focusNode.hasFocus, isTrue);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('each kind of result shows what it is; a song shows its matching line', (tester) async {
    final (show, core) = await palette(tester);
    await key(tester, LogicalKeyboardKey.keyK, ctrl: true);
    await tester.pump(const Duration(milliseconds: 200));
    await type(tester, 'ayat');
    final order = ['Ayat Pagi', 'Apply preset · Ayat', 'Bacaan Alkitab', 'Lagu Ketiga', 'Mazmur 119:105'];
    for (var i = 1; i < order.length; i++) {
      expect(top(tester, order[i - 1]), lessThan(top(tester, order[i])), reason: '${order[i - 1]} before ${order[i]}');
    }
    for (final (title, kind) in [
      ('Ayat Pagi', 'Reading'),
      ('Apply preset · Ayat', 'Action'),
      ('Bacaan Alkitab', 'Rundown card'),
      ('Lagu Ketiga', 'Song'),
      ('Mazmur 119:105', 'Bible · TB'),
    ]) {
      expect(find.bySemanticsLabel(RegExp('^${RegExp.escape(title)}, ${RegExp.escape(kind)}')), findsOneWidget, reason: title);
    }
    expect(find.text('TB · Terjemahan Baru'), findsNothing, reason: 'The only version already labels the matching verse.');
    expect(find.descendant(of: find.byType(SearchPalette), matching: find.text('Alt+2')), findsOneWidget, reason: 'Display: Ayat is the second preset');
    expect(find.textContaining('Setiap ayat-Mu kupegang'), findsOneWidget, reason: 'the line that matched');

    // a playlist item is cued as that item
    await key(tester, LogicalKeyboardKey.arrowDown);
    await key(tester, LogicalKeyboardKey.arrowDown);
    expect(find.text('Cue'), findsOneWidget, reason: 'Bacaan Alkitab is chosen');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump(const Duration(milliseconds: 50));
    expect(show.cue.value?.item, 4);
    expect(show.viewed.value, 4);
    expect(core.sent, isEmpty);

    // a reference is one passage, inserted after the live item and cued (today's Bible path)
    await key(tester, LogicalKeyboardKey.keyK, ctrl: true);
    await tester.pump(const Duration(milliseconds: 200));
    await type(tester, 'yoh 3:16');
    expect(find.bySemanticsLabel(RegExp('^Yohanes 3:16, Bible · TB · 1 verse')), findsOneWidget);
    expect(find.text('Add and cue'), findsOneWidget);
    await type(tester, 'mzm ayat');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    expect(core.requests.where((r) => r.hasMakeScripture()).single.makeScripture.reference, 'Mazmur 119:105');
    expect(show.playlist!.items[2].presentation.name, 'Mazmur 119:105 (TB)', reason: 'after the live item');
    expect(show.cue.value?.item, 2);
    expect(core.sent, isEmpty);

    // No results includes the submitted search term.
    await key(tester, LogicalKeyboardKey.keyK, ctrl: true);
    await tester.pump(const Duration(milliseconds: 200));
    await type(tester, 'zzzz');
    expect(find.text('No results for “zzzz”. Try fewer words.'), findsOneWidget);
    await done(tester);
  });

  testWidgets('An exact passage stays compact. The query survives a rejected insert and Enter retries once', (tester) async {
    final (_, core) = await palette(tester, size: const Size(1093, 566));
    core.protocolMinor = 34;
    await key(tester, LogicalKeyboardKey.keyK, ctrl: true);
    await tester.pumpAndSettle();
    await type(tester, 'yoh 3:16');
    await tester.pumpAndSettle();
    final list = find.descendant(of: find.byType(SearchPalette), matching: find.byType(ListView));
    expect(tester.getSize(list).height, lessThan(80), reason: 'a one-line verse does not reserve three lines');
    final delayed = core.waitForReading = Completer<void>();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(field, findsNothing);
    expect(find.text('yoh 3:16'), findsOneWidget);
    delayed.completeError(CoreError(ErrorCode.ERROR_CODE_CORE_UNAVAILABLE, 'offline'));
    await tester.pumpAndSettle();
    expect(tester.widget<EditableText>(field).focusNode.hasFocus, isTrue);
    expect(tester.widget<EditableText>(field).controller.text, 'yoh 3:16');
    core.waitForReading = null;
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.byType(SearchPalette), findsNothing);
    expect(core.requests.where((r) => r.hasEditPlaylist()), hasLength(1));
    expect(core.sent, isEmpty);
    await done(tester);
  });

  for (final name in ['matching pages', 'new page breaks', 'edited text', 'edited citation', 'only the last page']) {
    testWidgets('A Bible reference in Ctrl+K distinguishes a saved reading with $name', (tester) async {
      final (show, core) = await palette(tester, size: const Size(1366, 768));
      const reference = 'Yohanes 3:16';
      final citation = name == 'edited citation' ? 'Yohanes 3:17' : reference;
      Slide page(int n, String text) => Slide(
        id: 'verse$n', enabled: true, label: '$citation · $n/2',
        elements: [
          Element(text: TextBox(name: 'Scripture verse', text: text)),
          Element(text: TextBox(name: 'Scripture reference', text: citation)),
        ],
      );
      final reading = Presentation(id: 'saved', name: '$reference (TB)', library: 'Ayat', bibleReference: '$reference TB',
        groups: [group('g', reference, [page(1, 'Ayat contoh'), page(2, name == 'edited text' ? 'untuk tes lain.' : 'untuk tes pertama.')])]);
      core.made[reading.id] = reading;
      final card = item(reading);
      if (name == 'only the last page') card.presentation.slideRange = SlideRange(firstSlideId: 'verse2');
      if (name == 'new page breaks') {
        card.presentation.slideRange = SlideRange(verses: [VerseBreaks(firstSlideId: 'verse1', sourceSlides: 2)]);
      }
      final library = snapshot()
        ..presentations.add(PresentationSummary(id: reading.id, name: reading.name, library: reading.library, slides: 2, revision: Int64.ONE))
        ..playlists.first.items.insert(2, card);
      show.onSnapshot(library);
      await tester.pumpAndSettle();
      await key(tester, LogicalKeyboardKey.keyK, ctrl: true);
      await tester.pumpAndSettle();
      await type(tester, 'yoh 3:16');
      await tester.pumpAndSettle();
      if (name != 'matching pages' && name != 'new page breaks') {
        expect(find.text('Cue saved card'), findsNothing);
        expect(find.text('Add and cue'), findsOneWidget);
        await key(tester, LogicalKeyboardKey.escape);
      } else {
        expect(find.text('Cue saved card'), findsOneWidget);
        expect(top(tester, reading.name), lessThan(top(tester, reference)));
        await key(tester, LogicalKeyboardKey.arrowDown);
        expect(find.text('Add and cue'), findsOneWidget);
        await key(tester, LogicalKeyboardKey.arrowUp);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(show.cue.value?.item, 2);
        expect(show.cue.value?.presentationId, reading.id);
        expect(show.viewed.value, 2);
      }
      expect(core.requests.where((r) => r.hasMakeScripture() || r.hasEditPlaylist()), isEmpty);
      expect(core.sent, isEmpty);
      await done(tester);
    });
  }

  testWidgets('Changing translation keeps the insertion point in the reference', (tester) async {
    final (show, core) = await palette(tester);
    core.protocolMinor = 14;
    show.bibles.value = [
      BibleInfo(abbreviation: 'TB', name: 'Terjemahan Baru', books: 66),
      BibleInfo(abbreviation: 'TB2', name: 'Terjemahan Baru 2', books: 66),
    ];
    await key(tester, LogicalKeyboardKey.keyK, ctrl: true);
    await tester.pumpAndSettle();
    await type(tester, 'yoh 3:1');
    final input = tester.widget<EditableText>(field);
    await tester.tap(find.text('TB · Terjemahan Baru'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('TB2 · Terjemahan Baru 2'));
    await tester.pumpAndSettle();
    expect(show.bible.value, 'TB2');
    expect(input.focusNode.hasPrimaryFocus, isTrue);
    expect(input.controller.selection, const TextSelection.collapsed(offset: 7));
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Find Scripture previews the chosen split without writing or taking it live', (tester) async {
    final (show, core) = await palette(tester);
    core.protocolMinor = 14;
    await key(tester, LogicalKeyboardKey.keyK, ctrl: true);
    await tester.pumpAndSettle();
    await type(tester, 'yoh 3:1');
    final input = tester.widget<EditableText>(field);
    final caret = input.controller.selection;
    final mouse = await tester.startGesture(tester.getCenter(find.text('Find Scripture')), kind: PointerDeviceKind.mouse);
    await tester.pump();
    expect(input.focusNode.hasPrimaryFocus, isTrue);
    await mouse.up();
    await mouse.removePointer();
    await tester.pumpAndSettle();
    expect(input.focusNode.hasPrimaryFocus, isTrue);
    expect(input.controller.selection, caret);
    await type(tester, 'yoh 3:16');
    await tester.tap(find.text('Preview slides'));
    await tester.pumpAndSettle();
    expect(core.requests.where((r) => r.hasMakeScripture()).single.makeScripture.preview, isTrue);
    expect(core.made, isEmpty);
    await tester.tap(find.widgetWithText(MpButton, '2'));
    await tester.pumpAndSettle();
    expect(find.text('2 slides'), findsOneWidget);
    expect(core.requests.where((r) => r.hasMakeScripture()).last.makeScripture.slideParts, 2);
    await tester.tap(find.widgetWithText(MpButton, 'Add and cue'));
    await tester.pumpAndSettle();
    expect(core.requests.where((r) => r.hasMakeScripture()).last.makeScripture.preview, isFalse);
    expect(core.requests.where((r) => r.hasMakeScripture()).last.makeScripture.slideParts, 2);
    expect(core.sent, isEmpty);
    expect(show.cue.value?.presentationId, 'mzm');
    await done(tester);
  });

  testWidgets('a song outside the playlist opens in Show as "Not in playlist" with its first slide cued; only Space sends it', (tester) async {
    final (show, core) = await palette(tester);
    await key(tester, LogicalKeyboardKey.digit2, ctrl: true); // from Plan
    await tester.pump(const Duration(milliseconds: 50));
    await key(tester, LogicalKeyboardKey.keyK, ctrl: true);
    await tester.pump(const Duration(milliseconds: 200));
    await type(tester, 'disiksa'); // the lyric says "di siksa"
    expect(rows(tester).first, 'Lagu Ketiga');
    expect(find.text('Cue without adding'), findsOneWidget);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump();

    expect(field, findsNothing);
    expect(find.text('Libraries'), findsNothing, reason: 'Show is in front');
    expect(find.text('Not in rundown · 3 slides'), findsWidgets); // its rundown row and the centre's header
    expect(show.playlist!.items.length, 6, reason: 'the playlist is unchanged');
    expect(show.cue.value, Target('c', 1, [goSlide('c', 1)]), reason: 'slide 1 is switched off');
    expect(tallyOf(tester, 1), Tally.next);
    expect(core.sent, isEmpty, reason: 'nothing goes live by itself');
    await tester.pump(const Duration(seconds: 2));
    expect(core.sent, isEmpty);

    await key(tester, LogicalKeyboardKey.space);
    expect(core.sent, [goSlide('c', 1)], reason: 'no GoItem: the core keeps its place in the playlist');
    show.onTelemetry(telemetry(id: 'c', slide: 1, item: 1));
    await tester.pump();
    expect(show.tempLive, isTrue);
    expect(show.liveItem, isNull, reason: 'Lagu Pembuka is no longer the live item');
    expect(find.bySemanticsLabel(RegExp(r'^Lagu Ketiga, Not in rundown · 3 slides, Live')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Lagu Pembuka, .*Live')), findsNothing);

    // after its last slide, Space goes on with the item after the one that was live
    show.onTelemetry(telemetry(id: 'c', slide: 2, item: 1));
    await tester.pump();
    expect(show.next, Target('b', 0, [goItem(2)], item: 2));
    await key(tester, LogicalKeyboardKey.space);
    expect(core.sent.last, goItem(2));
    show.onTelemetry(telemetry(id: 'b', slide: 0, item: 2));
    await tester.pump();
    expect(show.temp.value, isNull, reason: 'it had its turn');
    expect(find.textContaining('Not in rundown'), findsNothing);
    expect(show.viewed.value, 2, reason: 'the grid follows the live item again');
    await done(tester);
  });

  testWidgets('the whole word finds an elided lyric: "segala" finds "s\u2019gala"', (tester) async {
    final (_, _) = await palette(tester);
    await key(tester, LogicalKeyboardKey.keyK, ctrl: true);
    await tester.pump(const Duration(milliseconds: 200));
    await type(tester, 'segala puji');
    expect(rows(tester).first, 'Lagu Ketiga');
    expect(find.bySemanticsLabel(RegExp('^Lagu Ketiga, Song, S\u2019gala puji bagi-Mu')), findsOneWidget);
    await done(tester);
  });

  testWidgets('a song in the playlist is cued as its item, not opened a second time', (tester) async {
    final (show, core) = await palette(tester);
    await key(tester, LogicalKeyboardKey.keyK, ctrl: true);
    await tester.pump(const Duration(milliseconds: 200));
    await type(tester, 'lagu kedua chorus');
    expect(find.bySemanticsLabel(RegExp('^Lagu Kedua, Rundown card')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^Lagu Kedua, Song')), findsNothing);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump(const Duration(milliseconds: 50));
    expect(show.temp.value, isNull);
    expect(show.cue.value, Target('b', 0, [goItem(2)], item: 2));
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Show with a song outside the playlist on air', (tester) async {
    final (show, _) = await palette(tester);
    await show.openPresentation('c');
    show.onTelemetry(telemetry(id: 'c', slide: 1, item: 1)..slides = 3);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300)); // the rows' selection fades
    await expectLater(find.byType(Overlay).first, matchesGoldenFile('goldens/show_not_in_playlist.png'));
    await done(tester);
  }, skip: !Platform.isLinux);

  testWidgets('palette with every kind of result', (tester) async {
    final (_, _) = await palette(tester);
    await key(tester, LogicalKeyboardKey.keyK, ctrl: true);
    await tester.pump(const Duration(milliseconds: 200));
    await type(tester, 'ayat');
    await key(tester, LogicalKeyboardKey.arrowDown);
    await key(tester, LogicalKeyboardKey.arrowDown);
    await tester.pump(const Duration(milliseconds: 200));
    await expectLater(find.byType(Overlay).first, matchesGoldenFile('goldens/palette.png'));
    await done(tester);
  }, skip: !Platform.isLinux);
}

Tally tallyOf(WidgetTester tester, int index) =>
    tester.widget<SlideTile>(find.byWidgetPredicate((w) => w is SlideTile && w.slide.index == index)).tally;
