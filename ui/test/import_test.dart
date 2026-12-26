// Songs and Bibles from other programs. The operator contract runs the same two tasks.
import 'dart:async';

import 'package:fixnum/fixnum.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/client.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart';
import 'package:mypresenter_ui/design/widgets.dart';
import 'package:mypresenter_ui/l10n/strings.dart';
import 'package:mypresenter_ui/platform/backup.dart';
import 'package:mypresenter_ui/settings/import.dart';
import 'package:mypresenter_ui/state/show.dart';

import 'support.dart';

class _Folders implements BackupPort {
  String? picked;
  @override
  String? read(String name) => null;
  @override
  void write(String name, String? contents) {}
  @override
  String? folder(String title) => picked;
}

/// A booth that reads songs and Bibles as the core does.
class ImportBooth {
  ImportBooth(this.core, {this.language = 'en', bool firstRun = false, bool empty = false}) {
    info = SetupInfo(settings: Settings(firstRun: firstRun, audio: AudioSettings(), api: ApiSettings(), backup: BackupSettings(), operator: OperatorSettings(language: language)));
    core.protocolMinor = 87;
    core.answer = _answer;
    final start = snapshot();
    if (empty) start.presentations.clear();
    show = ShowController(core)..onSnapshot(start);
    backupPort = folders;
    chooseFiles = (_) async => files;
    addTearDown(() {
      backupPort = null;
      chooseFiles = (_) async => const [];
    });
  }
  final FakeCore core;
  final String language;
  late SetupInfo info;
  late final ShowController show;
  final folders = _Folders();
  var files = <String>[];
  var sources = [SongSource(program: 'OpenLP', path: r'C:\Users\Booth\AppData\Roaming\openlp\data\songs\songs.sqlite',
    songs: 53, titles: ['Abide with Me', 'Amazing Grace', 'Be Thou My Vision'])];
  final read = <Request>[];
  Completer<Response>? songs;
  bool unreadable = false;
  var bibles = [BibleInfo(abbreviation: 'TB', name: 'Terjemahan Baru', language: 'id', books: 66),
    BibleInfo(abbreviation: 'KJV', name: 'King James Version', language: 'en', books: 66)];

  /// One part of the import: the booth tells every client about the new songs.
  void arrive(int n) {
    for (var i = 0; i < n; i++) {
      final id = 'new-${show.lib.value.presentations.length}';
      show.onEvent(Event(presentationChanged: PresentationChanged(id: id, revision: Int64.ONE,
          summary: PresentationSummary(id: id, name: 'Song $id', library: 'Song', slides: 4, revision: Int64.ONE))));
    }
  }

  Response? _answer(Request r) {
    if (r.hasGetSetup()) return Response(setup: info);
    if (r.hasSetSettings()) return Response(setup: info = info.deepCopy()..settings = r.setSettings.settings);
    if (r.hasListBibles()) return Response(bibles: BibleList(bibles: bibles));
    if (r.hasSearchLibrary()) {
      return Response(libraryHits: LibraryHits(hits: [
        for (final p in show.lib.value.presentations.values) LibraryHit(id: p.id, name: p.name, library: p.library, slides: p.slides)]));
    }
    if (r.hasImportSongs()) {
      if (r.importSongs.paths.isEmpty) return Response(importReport: ImportReport(sources: sources));
      read.add(r.deepCopy());
    }
    if (r.hasImportBible()) {
      final change = r.importBible;
      if (change.remove.isNotEmpty) {
        bibles = [for (final b in bibles) if (b.abbreviation != change.remove) b];
      } else if (!change.hasInfo()) {
        if (unreadable) throw CoreError(ErrorCode.ERROR_CODE_REJECTED, 'BIBLE_NOT_READ');
        return Response(bibles: BibleList(bibles: [BibleInfo(abbreviation: 'TB', name: 'Alkitab', language: '', books: 27)]));
      } else {
        bibles = [...bibles, change.info.deepCopy()..added = true..books = 27];
      }
      return Response(bibles: BibleList(bibles: bibles));
    }
    return null;
  }
}

/// Takes a picture of a step when a design review asks for it.
Future<void> Function(WidgetTester tester, String name)? shot;

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) { await tester.pump(const Duration(milliseconds: 100)); }
}

Finder button(String label) => find.byWidgetPredicate((w) => w is MpButton && w.label == label);

Future<void> press(WidgetTester tester, String label) async {
  await tester.ensureVisible(button(label).last);
  await tester.pump();
  await tester.tap(button(label).last);
  await settle(tester);
}

Future<S> openLibrarySettings(WidgetTester tester, ImportBooth booth) async {
  await tester.pumpWidget(app(booth.show, locale: Locale(booth.language)));
  await settle(tester);
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.comma);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await settle(tester);
  final s = await S.delegate.load(Locale(booth.language));
  await tester.tap(find.text(s.setLibrary).last);
  await settle(tester);
  return s;
}

Future<void> _leave(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 40));
}

/// Settings > Import and backups > Import songs, from a program that the booth found by itself.
Future<void> importSongs(WidgetTester tester, FakeCore core, {String language = 'en'}) async {
  window(tester, const Size(1920, 1032));
  final booth = ImportBooth(core, language: language);
  final s = await openLibrarySettings(tester, booth);
  await shot?.call(tester, 'settings');
  await press(tester, s.songImport);
  expect(booth.read, isEmpty, reason: 'opening the window imports nothing');
  await shot?.call(tester, 'songs-choose');

  // The booth adds the songs in parts, and the window counts them.
  final answer = Completer<Response>();
  final before = booth.show.lib.value.presentations.length;
  core.later = (r) {
    if (!r.hasImportSongs() || r.importSongs.paths.isEmpty) return null;
    booth.read.add(r.deepCopy());
    return answer.future;
  };
  await press(tester, s.songImportFrom('OpenLP', 53));
  expect(booth.read.single.importSongs.paths, [booth.sources.single.path]);
  expect(find.text(s.songImporting(0)), findsOneWidget);
  booth.arrive(48);
  await settle(tester);
  expect(find.text(s.songImportOf(48, 53)), findsOneWidget);
  await shot?.call(tester, 'songs-busy');
  answer.complete(Response(importReport: ImportReport(presentations: 48, already: 3, skipped: 2, unread: ['Broken.xml', 'Notes.xml'])));
  await settle(tester);
  expect(find.text(s.songImportDone(48)), findsOneWidget);
  expect(find.text(s.songImportAlready(3)), findsOneWidget);
  expect(find.text('Broken.xml'), findsOneWidget);
  expect(find.text(s.songImportBackup), findsOneWidget, reason: 'the way back');
  expect(booth.show.lib.value.presentations, hasLength(before + 48));
  await shot?.call(tester, 'songs-done');

  // Files from another place, after "Import more songs". A closed file window changes nothing.
  await press(tester, s.songImportMore);
  await press(tester, s.importFiles);
  expect(booth.read, hasLength(1));
  await press(tester, s.close);
  expect(find.text(s.songImportHint), findsNothing);
  await _leave(tester);
}

/// Settings > Import and backups: add a Bible under a name of your own, find it in the list, remove it.
Future<void> importBible(WidgetTester tester, FakeCore core, {String language = 'en'}) async {
  window(tester, const Size(1920, 1032));
  final booth = ImportBooth(core, language: language)..files = [r'D:\Alkitab\Alkitab Terjemahan Baru Edisi 2.xml'];
  final s = await openLibrarySettings(tester, booth);
  await press(tester, s.bibleAdd);
  await shot?.call(tester, 'bible-choose');
  await press(tester, s.bibleFile);
  expect(find.text(s.bibleSomeBooks(27)), findsOneWidget);
  // The church has TB already: the file cannot take its place.
  expect(find.text(s.bibleExists('TB')), findsOneWidget);
  expect(tester.widget<MpButton>(button(s.bibleAdd).last).onPressed, isNull);
  await shot?.call(tester, 'bible-taken');
  Future<void> type(String field, String text) async {
    await tester.enterText(find.descendant(of: find.byWidgetPredicate((w) => w is MpTextField && w.name == field),
        matching: find.byType(EditableText)), text);
    await tester.pump();
  }
  await type(s.bibleName, 'Terjemahan Baru Edisi 2');
  await type(s.bibleShort, 'TB2');
  await type(s.bibleCopyright, 'LAI 2023');
  await tester.tap(find.text(s.bibleOtherLanguage));
  await settle(tester);
  await tester.tap(find.text(s.songLanguage('id')).last);
  await settle(tester);
  await shot?.call(tester, 'bible-names');
  await press(tester, s.bibleAdd);
  expect(booth.show.bibles.value.last.name, 'Terjemahan Baru Edisi 2');
  expect(booth.show.bibles.value.last.language, 'id');
  final row = find.textContaining('TB2 · Terjemahan Baru Edisi 2');
  expect(row, findsOneWidget);
  await tester.ensureVisible(row);
  await settle(tester);
  await shot?.call(tester, 'bible-list');

  // Cancel keeps it. A second try removes it, and the translation of the search falls back to one that exists.
  booth.show.bible.value = 'TB2';
  final remove = find.byWidgetPredicate((w) => w is MpButton && w.tooltip == s.bibleRemoveTip('Terjemahan Baru Edisi 2'));
  await tester.tap(remove);
  await settle(tester);
  await shot?.call(tester, 'bible-remove');
  await tester.sendKeyEvent(LogicalKeyboardKey.escape);
  await settle(tester);
  expect(row, findsOneWidget);
  await tester.tap(remove);
  await settle(tester);
  await press(tester, s.bibleRemove);
  expect(row, findsNothing);
  expect(booth.show.bible.value, 'TB');
  await _leave(tester);
}

void main() {
  setUpAll(loadFonts);

  for (final language in ['en', 'id']) {
    testWidgets('songs of another program join the library ($language)', (tester) => importSongs(tester, FakeCore(), language: language));
    testWidgets('a Bible file becomes a translation, and can go again ($language)',
        (tester) => importBible(tester, FakeCore(), language: language));
  }

  testWidgets('a church moves once: the empty library offers it, a library with songs does not', (tester) async {
    window(tester, const Size(1920, 1032));
    final booth = ImportBooth(FakeCore(), empty: true);
    await tester.pumpWidget(app(booth.show));
    await settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.f12);
    await settle(tester);
    final s = await S.delegate.load(const Locale('en'));
    await tester.tap(find.text(s.inspectorLibrary).first);
    await settle(tester);
    expect(button(s.songImport), findsOneWidget);
    await shot?.call(tester, 'library-empty');
    booth.files = [r'D:\Songs\Amazing Grace.xml'];
    await press(tester, s.songImport);
    await press(tester, s.importFiles);
    expect(booth.read.single.importSongs.paths, booth.files);
    booth.arrive(3);
    await press(tester, s.close);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(button(s.songImport), findsNothing);
    await shot?.call(tester, 'library-filled');
    await _leave(tester);
  });

  testWidgets('a closed window keeps the import running and tells the result', (tester) async {
    window(tester, const Size(1920, 1032));
    final booth = ImportBooth(FakeCore());
    final s = await openLibrarySettings(tester, booth);
    final answer = Completer<Response>();
    booth.core.later = (r) => r.hasImportSongs() && r.importSongs.paths.isNotEmpty ? answer.future : null;
    await press(tester, s.songImport);
    await press(tester, s.songImportFrom('OpenLP', 53));
    await press(tester, s.close);
    await press(tester, s.songImport);
    expect(find.text(s.songImporting(0)), findsOneWidget, reason: 'opened again, it shows the same import');
    await press(tester, s.close);
    answer.completeError(CoreError(ErrorCode.ERROR_CODE_CORE_UNAVAILABLE, 'gone'));
    await settle(tester);
    expect(booth.show.note.value?.arg, s.songImportStopped);
    await _leave(tester);
  });

  testWidgets('a file without a Bible is explained, and another can be chosen', (tester) async {
    window(tester, const Size(1920, 1032));
    final booth = ImportBooth(FakeCore())..files = ['D:/notes.xml']..unreadable = true;
    final s = await openLibrarySettings(tester, booth);
    await press(tester, s.bibleAdd);
    await press(tester, s.bibleFile);
    expect(find.text(s.bibleUnreadable), findsOneWidget);
    booth.unreadable = false;
    booth.folders.picked = 'D:/usfm';
    await press(tester, s.importFolder);
    expect(find.text('usfm'), findsOneWidget);
    await _leave(tester);
  });

  testWidgets('a window closed during the import shows the unread files at its next opening', (tester) async {
    window(tester, const Size(1920, 1032));
    final core = FakeCore();
    final booth = ImportBooth(core);
    final s = await openLibrarySettings(tester, booth);
    await press(tester, s.songImport);
    final answer = Completer<Response>();
    core.later = (r) => r.hasImportSongs() && r.importSongs.paths.isNotEmpty ? answer.future : null;
    await press(tester, s.songImportFrom('OpenLP', 53));
    await press(tester, s.close);
    answer.complete(Response(importReport: ImportReport(presentations: 48, skipped: 1, unread: ['Broken.xml'])));
    await settle(tester);
    expect(find.textContaining(s.songImportDoneUnread(48, 1)), findsOneWidget);
    await press(tester, s.songImport);
    expect(find.text('Broken.xml'), findsOneWidget);
    await press(tester, s.close);
    await press(tester, s.songImport);
    expect(find.text('Broken.xml'), findsNothing, reason: 'seen once');
    await press(tester, s.close);
    await _leave(tester);
  });

  testWidgets('the first start offers the songs of another program', (tester) async {
    window(tester, const Size(1920, 1032));
    final booth = ImportBooth(FakeCore(), firstRun: true, empty: true);
    await tester.pumpWidget(app(booth.show));
    await settle(tester);
    final s = await S.delegate.load(const Locale('en'));
    expect(find.text(s.frLibSongsFound('OpenLP (53 songs)')), findsOneWidget);
    await shot?.call(tester, 'first-start');
    // Songs were found, so this choice is ready without a click.
    for (var step = 0; step < 4 && find.text(s.songImportHint).evaluate().isEmpty; step++) {
      await shot?.call(tester, 'first-start-$step');
      final next = find.byWidgetPredicate((w) => w is MpButton && w.kind == ButtonKind.primary && w.onPressed != null);
      await tester.tap(next.last);
      await settle(tester);
    }
    expect(booth.info.settings.firstRun, isFalse);
    expect(button(s.songImportFrom('OpenLP', 53)), findsOneWidget);
    await shot?.call(tester, 'first-start-songs');
    await _leave(tester);
  });
}
