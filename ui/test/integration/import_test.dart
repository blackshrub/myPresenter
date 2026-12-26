// Import deck… in Plan against the real core: a PDF becomes the PDF's own pages with their text, a PPTX
// our renderer's pictures marked as differing, with its font check; search finds their text, and the
// pre-service check reports the missing font and the deck that may differ. Skipped unless told where
// the core and a library are; the PDF needs pdfium where the core finds it:
//   MYPRESENTER_CORE=<target>/release/mypresenter MYPRESENTER_LIBRARY=<library.json> \
//     MYPRESENTER_PDFIUM=<folder with pdfium's library> flutter test test/integration/import_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/client.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart' hide Action, Align;
import 'package:mypresenter_ui/plan/plan.dart';
import 'package:mypresenter_ui/state/show.dart';

import 'real_core.dart';

void main() {
  final binding = LiveTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('Import deck: a PDF exactly, a PPTX with its font check, both searchable and checked', (tester) async {
    final port = await startCore();
    late final ShowController show;
    final client = CoreClient(
      Uri.parse('ws://127.0.0.1:$port/api'),
      onSnapshot: (s) => show.onSnapshot(s),
      onEvent: (e) => show.onEvent(e),
      onTelemetry: (t) => show.onTelemetry(t),
    );
    show = ShowController(client);
    await client.start();
    addTearDown(client.close);
    final plan = PlanController(show);
    final decks = '${Directory.current.parent.path}/tools/pptx-bench/decks';

    Future<void> until(String what, bool Function() ok, {int ms = 5000}) async {
      final sw = Stopwatch()..start();
      while (!ok()) {
        if (sw.elapsedMilliseconds > ms) fail('timed out waiting for $what');
        await tester.pump(const Duration(milliseconds: 20));
      }
    }

    await until('the library', () => show.lib.value.presentations.isNotEmpty, ms: 15000);

    Future<DeckImported> import(String file) async {
      await plan.importDeck('$decks/$file', 'PPT');
      final run = plan.importing.value!;
      expect(run.error, isNull, reason: file);
      return run.result!;
    }

    // the PDF: its own pages, exactly, with no font to check
    final pdf = await import('church30-libreoffice.pdf');
    expect(pdf.slides, 30);
    expect(pdf.deck.pictures, DeckPictures.DECK_PICTURES_PDF);
    expect(pdf.deck.missingFonts, isEmpty);

    // a PPTX in fonts this PC lacks: our renderer's pictures, the fonts and their slides listed
    final missing = await import('speaker-unknown.pptx');
    // The second PowerPoint page has five click builds. Font reports and
    // text corrections use physical pages, while Live can address each step.
    expect((missing.pptxPages, missing.slides), (8, 13));
    expect(missing.deck.pictures, DeckPictures.DECK_PICTURES_RENDERER);
    final sans = missing.deck.missingFonts.where((f) => f.family == 'Speaker Sans').single;
    expect(sans.slides, [1, 2, 3, 4, 5, 6, 7, 8]);
    expect(missing.deck.missingFonts.map((f) => f.family), contains('Speaker Serif'));

    // Corrections are immutable imports. A browser also uses the id, never the local source path.
    expect(missing.deck.editableSource, isTrue);
    expect(sans.substitutes, isNotEmpty);
    final changed = (await client.request(Request(importDeck: ImportDeck(
      library: 'PPT', sourceId: missing.presentationId,
      fonts: [FontChange(family: 'Speaker Sans', replacement: sans.substitutes.first)],
      paragraphs: [
        ParagraphChange(page: 1, paragraph: 0, original: 'BERANI MELANGKAH', replacement: 'Langkah pertama'),
        ParagraphChange(page: 2, paragraph: 0, original: 'EMPAT LANGKAH PRAKTIS', replacement: 'Langkah kedua'),
      ],
    )), timeout: const Duration(seconds: 120))).deckImported;
    expect(changed.presentationId, isNot(missing.presentationId));
    expect(changed.deck.originalId, missing.presentationId);
    expect((changed.pptxPages, changed.slides), (8, 13));
    // Page 4 has Speaker Sans only in a secondary run of a mixed-format box.
    // Report that limitation even after replacing all editable Speaker Sans fields.
    expect(changed.deck.reviewPages, contains(4));
    expect(changed.deck.missingFonts.where((f) => f.family == 'Speaker Sans').single.slides, [4]);
    final original = await show.loadDoc(missing.presentationId);
    final edited = await show.loadDoc(changed.presentationId);
    for (final deck in [original!, edited!]) {
      expect(deck.order.map((step) => step.slide.label), [
        '1', '2', '2.1', '2.2', '2.3', '2.4', '2.5', '3', '4', '5', '6', '7', '8',
      ]);
    }
    expect(original.order.first.text, contains('BERANI MELANGKAH'));
    expect(edited.order.first.text, contains('Langkah pertama'));
    expect(original.order[1].text, contains('EMPAT LANGKAH PRAKTIS'));
    expect(edited.order[1].text, contains('Langkah kedua'));
    expect(edited.order.first.slide.notes, original.order.first.slide.notes);

    // the same deck with the fonts in the file: nothing of them missing, used from the file
    final embedded = await import('speaker-embedded.pptx');
    expect(embedded.embeddedFonts, containsAll(['Oswald', 'Merriweather']));
    expect(embedded.deck.missingFonts.map((f) => f.family), isNot(contains('Oswald')));

    // search finds a picture slide by its kept text (a line of page 21 of the PDF)
    await until('the decks in the library', () => show.lib.value.presentations.containsKey(missing.presentationId));
    plan.setQuery('memberimu masa depan');
    await until('the PDF found by its text', () => (plan.hits.value?.hits ?? []).any((h) => h.id == pdf.presentationId));
    plan.setQuery('tidak ada yang mustahil');
    await until('the PPTX found by its text', () => (plan.hits.value?.hits ?? []).any((h) => h.id == missing.presentationId));

    // the pre-service check reports the deck's missing fonts with their slides, and that it may differ
    final playlist = show.lib.value.allPlaylists.first;
    plan.choosePlaylist(playlist.id);
    final before = playlist.items.length;
    await plan.insert(
      PlaylistItem(presentation: PresentationItem(name: 'speaker-unknown', presentationId: missing.presentationId)),
      at: 0,
    );
    await until('the deck in the playlist', () => (plan.playlist?.items.length ?? 0) > before);
    await plan.runCheck();
    final run = plan.check.value!;
    expect(run.error, isNull);
    final findings = run.findings!.where((f) => f.item == 0).toList();
    final font = findings.where((f) => f.kind == FindingKind.font && f.text == 'Speaker Sans').single;
    expect(font.slides, [1, 2, 3, 4, 5, 6, 7, 8]);
    expect(findings.any((f) => f.kind == FindingKind.mayDiffer && f.text == 'speaker-unknown.pptx'), isTrue);
  }, skip: noCore != null, timeout: const Timeout(Duration(minutes: 4)));

  testWidgets('Import songs and a Bible: saved with a backup, and a slide on air stays smooth', (tester) async {
    final core = await runCore(store: '');
    late final ShowController show;
    final client = CoreClient(
      Uri.parse('ws://127.0.0.1:${core.port}/api'),
      onSnapshot: (s) => show.onSnapshot(s),
      onEvent: (e) => show.onEvent(e),
      onTelemetry: (t) => show.onTelemetry(t),
    );
    show = ShowController(client);
    await client.start();
    addTearDown(client.close);
    Future<void> until(String what, bool Function() ok, {int ms = 5000}) async {
      final sw = Stopwatch()..start();
      while (!ok()) {
        if (sw.elapsedMilliseconds > ms) fail('timed out waiting for $what');
        await tester.pump(const Duration(milliseconds: 20));
      }
    }

    await until('the empty library', () => show.ready.value, ms: 15000);
    final folder = Directory('${core.dir.path}/songs')..createSync();
    void song(int n) => File('${folder.path}/Song $n').writeAsStringSync(
        '<song><title>Song $n</title><lyrics>[V1]\n Amazing grace, how sweet the sound number $n\n'
        ' That saved a wretch like me\n[C]\n I once was lost, but now am found $n\n Was blind, but now I see</lyrics></song>');
    Future<ImportReport> songs() async => (await client.request(
        Request(importSongs: ImportSongs(paths: [folder.path])), timeout: const Duration(minutes: 2))).importReport;
    song(0);
    expect((await songs()).presentations, 1);
    await until('the first song', () => show.lib.value.presentations.length == 1);
    final onAir = show.lib.value.presentations.keys.single;
    await client.live(LiveCommand(goSlide: GoSlide(presentationId: onAir, index: 0)));
    await until('a slide on air', () => show.air.value.presentationId == onAir);

    const many = 400;
    for (var n = 1; n <= many; n++) { song(n); }
    File('${folder.path}/Broken.xml').writeAsStringSync('<song><lyrics>');
    final seen = <int>{};
    void count() => seen.add(show.lib.value.presentations.length);
    show.lib.addListener(count);
    final time = Stopwatch()..start();
    final r = await songs();
    time.stop();
    show.lib.removeListener(count);
    await until('all songs', () => show.lib.value.presentations.length == many + 1);
    final booth = (await client.request(Request(getHealth: GetHealth()))).health.booth;
    stdout.writeln('import: $many songs in ${time.elapsedMilliseconds} ms, ${booth.missed} of ${booth.frames} frames missed, '
        'work p99 ${booth.workP99Us} us, ${seen.length} steps shown');
    expect(seen.length, greaterThan(3), reason: 'the window can count the songs');
    expect((r.presentations, r.already), (many, 1));
    expect(show.air.value.presentationId, onAir);
    expect(show.lib.value.presentations.values.every((p) => p.library == 'Song' && p.slides > 0), isTrue);
    expect((await songs()).presentations, 0, reason: 'a second import adds nothing');
    // Single files of ProPresenter 6 and 7 add their songs too
    final samples = Directory('../engine/tests/data/songs').absolute.uri;
    final pro = (await client.request(Request(importSongs: ImportSongs(paths: [
      for (final name in ['Amazing Grace.pro6', 'Come Thou Fount.pro']) samples.resolve(Uri.encodeComponent(name)).toFilePath()])))).importReport;
    expect((pro.presentations, pro.skipped), (2, 0));
    await until('the songs of ProPresenter', () => show.lib.value.presentations.values.map((p) => p.name).toSet()
        .containsAll({'Amazing Grace', 'Come Thou Fount'}));
    await until('the backup', () => Directory('${core.dir.path}/backups').existsSync() &&
        Directory('${core.dir.path}/backups').listSync().any((f) => f.path.endsWith('.db')));

    final file = File('${core.dir.path}/bible.xml')..writeAsStringSync('<bible n="Contoh"><b n="John"><c n="3">'
        '<v n="16">For God so loved the world</v></c></b></bible>');
    final found = (await client.request(Request(importBible: ImportBible(path: file.path)))).bibles.bibles.single;
    expect(found.books, 1);
    final own = BibleInfo(abbreviation: 'CTH', name: 'Contoh', language: 'en');
    final list = (await client.request(Request(importBible: ImportBible(path: file.path, info: own)))).bibles.bibles;
    expect(list.singleWhere((b) => b.added).abbreviation, 'CTH');
    final verse = (await client.request(Request(lookupScripture: LookupScripture(bible: 'CTH', reference: 'John 3:16')))).scripture;
    expect(verse.verses.single.text, 'For God so loved the world');
    final left = (await client.request(Request(importBible: ImportBible(remove: 'CTH')))).bibles.bibles;
    expect(left.any((b) => b.added), isFalse);
  }, skip: noCore != null);
}
