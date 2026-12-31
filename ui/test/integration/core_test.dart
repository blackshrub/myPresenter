// The Show workspace against the real core: keys in, telemetry back. Runs only when told where the core
// and a library are; otherwise it is skipped:
//   MYPRESENTER_CORE=<target>/release/mypresenter MYPRESENTER_LIBRARY=<library.json> \
//     [MYPRESENTER_SHOT=<png path>] [MYPRESENTER_BIBLES=<dir>] flutter test test/integration
// The Bibles default to the repo's data/bibles. The search part needs the free ones of tools/bibles/free.sh <dir>.
// The core needs its FFmpeg libraries on the library path. Sound goes nowhere (settings audio.output "").
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/client.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart';
import 'package:mypresenter_ui/settings/fields.dart' show ChoiceMenu;
import 'package:mypresenter_ui/show/air_pane.dart' show programScreen;
import 'package:mypresenter_ui/show/search.dart';
import 'package:mypresenter_ui/state/show.dart';

import '../support.dart';
import 'real_core.dart';
import 'shm.dart';

void main() {
  final binding = LiveTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('Show workspace drives the real core', (tester) async {
    final port = await startCore();

    await loadFonts();
    // The church PC's window, maximized: the surface and the MediaQuery the layout classes read.
    await binding.setSurfaceSize(const Size(1920, 1032));
    window(tester, const Size(1920, 1032));
    addTearDown(() => binding.setSurfaceSize(null));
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
    await tester.pumpWidget(RepaintBoundary(key: const Key('shot'), child: app(show)));

    Future<void> until(String what, bool Function() ok, {int ms = 3000}) async {
      final sw = Stopwatch()..start();
      while (!ok()) {
        if (sw.elapsedMilliseconds > ms) fail('timed out waiting for $what');
        await tester.pump(const Duration(milliseconds: 5));
      }
    }

    Future<void> key(LogicalKeyboardKey k, {bool ctrl = false, bool alt = false}) async {
      if (ctrl) await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      if (alt) await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyEvent(k);
      if (alt) await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      if (ctrl) await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    }

    await until('the library', () => show.lib.value.presentations.length > 100, ms: 10000);
    await until('the playlist on the core', () => show.playlistId.value != null && show.air.value.playlist == show.playlistId.value, ms: 5000);
    await until('documents for the playlist', () => show.next != null && show.doc(show.next!.presentationId) != null, ms: 10000);
    stdout.writeln('library: ${show.lib.value.presentations.length} presentations; playlist "${show.playlist!.name}" with ${show.playlist!.items.length} items');

    // Space, 12 times: each time the core must put on air exactly the slide the NEXT tag showed.
    final latencies = <int>[];
    final sw = Stopwatch()..start();
    var shownAt = 0;
    void stamp() => shownAt = sw.elapsedMicroseconds; // runs inside the telemetry handler
    show.air.addListener(stamp);
    for (var i = 0; i < 12; i++) {
      final want = show.nextShown!;
      final sent = sw.elapsedMicroseconds;
      await key(LogicalKeyboardKey.space);
      await until('slide ${want.index} of ${want.presentationId}', () => want.shownBy(show.air.value));
      latencies.add(shownAt - sent);
      await until('settled', () => show.pending.value == null);
    }
    show.air.removeListener(stamp);
    latencies.sort();
    stdout.writeln(
      'Space to telemetry, 12 presses: min ${latencies.first ~/ 1000} ms, median ${latencies[6] ~/ 1000} ms, '
      'max ${latencies.last ~/ 1000} ms (the core applies commands once per 29.97 fps frame)',
    );

    // Previews: the frames the Windows app shows as textures, read here straight from shared memory.
    // On a song (text on every slide, while the server has none of the church's pictures), with the
    // media layer cleared, so the program picture changes only with the slide.
    final song = show.playlist!.items.indexWhere((it) => show.lib.value.presentations[it.presentation.presentationId]?.library == 'Song');
    if (song >= 0) {
      final first = show.itemTarget(song)!;
      await show.send(first);
      await until('the first song on air', () => first.shownBy(show.air.value));
    }
    Future<void> noMedia() async {
      if (show.air.value.background == null) return;
      await key(LogicalKeyboardKey.f3);
      await until('media cleared', () => show.air.value.background == null);
    }

    await noMedia();
    final program = programScreen(show.lib.value)!;
    PreviewRequest ask(List<LiveCommand> next) =>
        PreviewRequest(screenId: program.id, next: next, width: 640, height: 360, maxFps: 30);
    // A screen the core does not draw (the church's Multiview has output "none") gets an empty name.
    final nowhere = PreviewRequest(screenId: 'no-such-screen', width: 64, height: 36);
    final reader = await previewReader(client.uri);
    Future<List<PreviewInfo>> askFor(Target next) async => (await reader.request(
      Request(setPreviews: SetPreviews(previews: [ask([]), ask(next.commands), nowhere])),
    )).previews.previews;
    final infos = await askFor(show.nextShown!);
    expect(infos.map((i) => i.name.isEmpty), [false, false, true]);
    final pv = [for (final i in infos.take(2)) ShmPreview.open(i)];
    addTearDown(() {
      for (final p in pv) {
        p.close();
      }
    });
    await until('preview frames', () => pv.every((p) => p.sequence > 0));
    Future<Uint8List> fresh(ShmPreview p) async {
      final s = p.sequence;
      await until('a newer preview frame', () => p.sequence >= s + 2);
      return p.latest()!;
    }

    bool same(Uint8List a, Uint8List b) {
      for (var i = 0; i < a.length; i++) {
        if (a[i] != b[i]) return false;
      }
      return true;
    }

    // The program picture once a transition has ended (a slide video never stops: then the last one).
    Future<Uint8List> still(ShmPreview p) async {
      var last = await fresh(p);
      for (var i = 0; i < 60; i++) {
        final now = await fresh(p);
        if (same(now, last)) return now;
        last = now;
      }
      return last;
    }

    Future<void> png(String? path, Uint8List rgba, PreviewInfo i) async {
      if (path == null) return;
      final done = Completer<ui.Image>();
      ui.decodeImageFromPixels(rgba, i.width, i.height, ui.PixelFormat.rgba8888, done.complete);
      final img = await done.future;
      File(path).writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      stdout.writeln('preview: $path');
    }

    final seq0 = pv[0].sequence, clock = Stopwatch()..start();
    final changed = <int>[];
    for (var i = 0; i < 6; i++) {
      final want = show.nextShown!;
      if (i > 0) await askFor(want); // the Next follows the NEXT tag; same screen and size, same memory
      await noMedia(); // a slide's own media action may have started a background again
      final nextPic = await fresh(pv[1]);
      final before = await still(pv[0]);
      // The Next tells whether the picture will change (a picture slide whose file is missing does not).
      final visible = frameDiff(nextPic, before) > 1;
      var seen = pv[0].sequence;
      final sent = Stopwatch()..start();
      await key(LogicalKeyboardKey.space);
      if (visible) {
        await until('the program preview to change', () {
          final s = pv[0].sequence;
          if (s == seen) return false;
          seen = s;
          return !same(pv[0].latest()!, before);
        });
        changed.add(sent.elapsedMilliseconds);
      }
      await until('slide ${want.index} on air', () => want.shownBy(show.air.value));
      await until('settled', () => show.pending.value == null);
      if (show.air.value.background != null) {
        // The slide started a background video, which the Next leaves black until it is on air.
        stdout.writeln('Next preview vs program: not compared, the slide started ${show.air.value.background}');
        continue;
      }
      final after = await still(pv[0]);
      final (toAfter, toBefore) = (frameDiff(nextPic, after), frameDiff(nextPic, before));
      stdout.writeln('Next preview vs program: ${toAfter.toStringAsFixed(2)} after Space, ${toBefore.toStringAsFixed(2)} before');
      expect(toAfter, lessThanOrEqualTo(toBefore), reason: 'the Next preview shows the slide Space puts on air');
      if (visible && changed.length == 1) {
        final shot = env['MYPRESENTER_SHOT']?.replaceFirst(RegExp(r'\.png$'), '');
        await png(shot == null ? null : '$shot-preview-next.png', nextPic, infos[1]);
        await png(shot == null ? null : '$shot-preview-program.png', after, infos[0]);
      }
    }
    expect(changed, isNotEmpty, reason: 'at least one Space changed the picture');
    changed.sort();
    final fps = (pv[0].sequence - seq0) / clock.elapsedMicroseconds * 1e6;
    stdout.writeln(
      'Space to a changed program preview in shared memory, ${changed.length} presses: min ${changed.first} ms, '
      'median ${changed[changed.length ~/ 2]} ms, max ${changed.last} ms; program preview ${fps.toStringAsFixed(1)} frames/s',
    );

    final onAir = show.air.value;
    await key(LogicalKeyboardKey.f2);
    await until('slide cleared', () => show.air.value.slide == null);
    expect(find.text('Slide cleared'), findsOneWidget);
    await key(LogicalKeyboardKey.space);
    await until('the cleared slide back', () => show.air.value.slide == onAir.slide);
    expect(find.text('Slide cleared'), findsNothing);

    final looks = show.lib.value.looks;
    final before = show.air.value.look;
    final other = looks.firstWhere((l) => l != before);
    await key(LogicalKeyboardKey(LogicalKeyboardKey.digit1.keyId + looks.indexOf(other)), alt: true);
    await until('look $other', () => show.air.value.look == other);
    await key(LogicalKeyboardKey.keyZ, ctrl: true);
    await until('look back by Undo', () => show.air.value.look == before);

    await key(LogicalKeyboardKey.f1);
    await until('everything cleared', () => show.air.value.slide == null);
    await key(LogicalKeyboardKey.keyZ, ctrl: true);
    await until('Undo after Clear all', () => show.air.value.slide == onAir.slide);

    final stopped = show.timers.value.where((t) => !t.running).toList();
    stdout.writeln('timers: ${show.timers.value.map((t) => '${t.name} ${t.seconds}s${t.running ? ' running' : ''}').join(', ')}');
    if (stopped.isNotEmpty && find.text('Start').evaluate().isNotEmpty) {
      await tester.tap(find.text('Start').first);
      await until('a timer running', () => show.timers.value.where((t) => t.running).length > show.timers.value.length - stopped.length);
    }

    await key(LogicalKeyboardKey.keyM);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.enterText(find.byType(EditableText), 'Tes 1 2');
    await tester.testTextInput.receiveAction(TextInputAction.done); // Enter in the field
    await until('stage message', () => show.air.value.message == 'Tes 1 2');
    await key(LogicalKeyboardKey.f6);
    await until('message hidden', () => show.air.value.message == null);

    Future<void> screenshot(String? path) async {
      if (path == null) return;
      await tester.pump(const Duration(milliseconds: 200));
      final ro = tester.renderObject<RenderRepaintBoundary>(find.byKey(const Key('shot')));
      final img = await ro.toImage();
      File(path).writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      stdout.writeln('screenshot: $path');
    }

    final shot = env['MYPRESENTER_SHOT'];

    // Scripture through Ctrl+K: lookups, a Bible with only the New Testament, word search, then Enter puts the
    // passage in the playlist after the live item as next, and Space shows it.
    // The translation picker can contain its own filter during dismissal.
    final field = find.descendant(of: find.byType(SearchPalette), matching: find.byType(EditableText));
    Future<void> type(String text) async {
      await until('one search field', () => field.evaluate().length == 1);
      await tester.enterText(field, text);
      await tester.pump(const Duration(milliseconds: 120)); // the palette waits 100 ms for typing to stop
    }

    bool shows(Pattern text) => find.textContaining(text).evaluate().isNotEmpty;
    final items = show.playlist!.items.length;
    final live = show.liveItem;
    await key(LogicalKeyboardKey.keyK, ctrl: true);
    await until('the palette', () => field.evaluate().isNotEmpty);
    await until('the Bibles', () => show.bibles.value.isNotEmpty, ms: 20000);
    if (!show.bibles.value.any((b) => b.abbreviation == 'TSI')) {
      return markTestSkipped('from here on this test needs MYPRESENTER_BIBLES, a folder of tools/bibles/free.sh');
    }
    stdout.writeln('bibles: ${show.bibles.value.map((b) => '${b.abbreviation} (${b.books} books)').join(', ')}');
    Future<void> chooseBible(String name) async {
      final menu = find.byWidgetPredicate((w) => w is ChoiceMenu<String> && w.label == 'Translation');
      await tester.tap(menu);
      final entry = find.textContaining(RegExp('^$name · '));
      await until('the translation menu', () => entry.evaluate().isNotEmpty);
      await tester.ensureVisible(entry.first);
      await tester.tap(entry.first);
      await until('the $name translation', () => show.bible.value == name && field.evaluate().length == 1);
    }

    var sw2 = Stopwatch()..start();
    await type('yoh 3:16-17');
    await until('Yohanes 3:16-17 in the first Bible', () => shows('Yohanes 3:16-17') && shows('Dia memberikan Anak'));
    stdout.writeln('lookup yoh 3:16-17 drawn after ${sw2.elapsedMilliseconds} ms (100 ms of it is the typing pause)');
    await chooseBible('TSI');
    await until('Yohanes 3:16-17 in TSI', () => shows('Yohanes 3:16-17') && shows('kasih Allah sangat luar biasa'));
    await type('mzm 23');
    await until('TSI does not have Psalms yet', () => shows('TSI has no') && !shows('only Matthew to Revelation'));
    await chooseBible('AGS');
    await type('mzm 23');
    await until('AGS says it has only Matthew to Revelation', () => shows('AGS has only Matthew to Revelation'));
    await type('1 kor 13:4');
    await until('1 Korintus 13:4 in AGS', () => shows('Korintus 13:4') && show.bible.value == 'AGS' && shows('1 verse'));
    await chooseBible('TSI');
    sw2 = Stopwatch()..start();
    await type('mengasihi');
    // Other panes can already contain "Song" while the search is still waiting.
    final results = find.descendant(of: find.byType(SearchPalette), matching: find.byType(ListView));
    await until('results for mengasihi', () => find.descendant(of: results,
        matching: find.textContaining(RegExp('Bible · TSI|Song'))).evaluate().isNotEmpty, ms: 5000);
    stdout.writeln('songs and verses for "mengasihi" drawn after ${sw2.elapsedMilliseconds} ms');
    final list = find.descendant(of: results, matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(find.textContaining('Showing the first 50 verses'), 300, scrollable: list);
    await type('yoh 3:16-17');
    await until('the passage again', () => shows('Yohanes 3:16-17') && shows('kasih Allah sangat luar biasa'));
    await screenshot(shot?.replaceFirst(RegExp(r'\.png$'), '-scripture.png'));
    await tester.testTextInput.receiveAction(TextInputAction.done); // Enter in the field
    await until('the passage in the playlist', () => show.playlist!.items.length == items + 1 && field.evaluate().isEmpty);
    final at = (live ?? -1) + 1;
    final added = show.playlist!.items[at].presentation;
    expect(added.name, 'Yohanes 3:16-17 (TSI)');
    expect(show.cue.value?.presentationId, added.presentationId);
    expect(shows('Next in the rundown · Yohanes 3:16-17 (TSI). Press Space to show it.'), isTrue);
    await key(LogicalKeyboardKey.space);
    await until('the passage on air', () => show.air.value.presentationId == added.presentationId && show.air.value.slide == 0);
    expect(shows('Next in the rundown · Yohanes 3:16-17 (TSI). Press Space to show it.'), isFalse);
    stdout.writeln('on air: ${added.name}, slide 1 of ${show.air.value.slides}, item ${at + 1} of ${items + 1}');
    // A long verse can use several slides. Check all pages against the saved card.
    final scripture = (await show.loadDoc(added.presentationId))!;
    final pages = scripture.orderForItem(added);
    expect(pages.length, greaterThanOrEqualTo(2));
    expect(show.air.value.slides, pages.length);
    // Like most of the church's scripture presentations, the first slide switches to the Ayat look.
    await until('the Ayat look', () => show.air.value.look == 'Ayat');
    await until('telemetry settles', () => show.pending.value == null);

    // A song outside the playlist, found by a line from the middle of it: it opens as "Not in playlist"
    // with its first slide cued; nothing goes on air until Space, and after its last slide Space goes
    // on with the playlist after the item that was live.
    final inPlaylist = {for (final it in show.playlist!.items) it.presentation.presentationId};
    final lib = show.lib.value.presentations.values.where((p) => p.library == 'Song' && p.slides >= 3 && !inPlaylist.contains(p.id));
    late PresentationSummary outside;
    late String line;
    for (final p in lib) {
      final doc = (await client.request(Request(getPresentation: GetPresentation(id: p.id)))).presentation.presentation;
      final lines = [
        for (final sl in doc.groups.expand((g) => g.slides).skip(2))
          for (final e in sl.elements.where((e) => e.hasText())) ...e.text.text.split('\n').map((l) => l.trim()).where((l) => l.split(' ').length >= 4),
      ];
      if (lines.isEmpty) continue;
      (outside, line) = (p, lines.first.split(' ').take(4).join(' '));
      break;
    }
    final place = show.place;
    final wasOnAir = (show.air.value.presentationId, show.air.value.slide);
    await key(LogicalKeyboardKey.keyK, ctrl: true);
    await until('the palette again', () => field.evaluate().isNotEmpty);
    final row = find.bySemanticsLabel(RegExp('^${RegExp.escape(outside.name)}, Song'));
    sw2 = Stopwatch()..start();
    await tester.enterText(field, line);
    await until('${outside.name} found by a line', () => row.evaluate().isNotEmpty, ms: 5000);
    stdout.writeln('a lyric line (4 words) found its song after ${sw2.elapsedMilliseconds} ms, 100 ms of it the typing pause');
    await screenshot(shot?.replaceFirst(RegExp(r'\.png$'), '-palette.png'));
    await tester.tap(row.first);
    await until('the song in Show', () => field.evaluate().isEmpty && show.temp.value == outside.id);
    expect(shows('Not in rundown'), isTrue);
    expect(show.cue.value?.presentationId, outside.id);
    await tester.pump(const Duration(milliseconds: 500));
    expect((show.air.value.presentationId, show.air.value.slide), wasOnAir, reason: 'nothing went on air by itself');
    await key(LogicalKeyboardKey.space);
    await until('the song on air', () => show.tempLive);
    expect(show.place, place, reason: 'the core keeps its place in the playlist');
    expect(show.liveItem, isNull);
    await until('telemetry settles', () => show.pending.value == null);
    await screenshot(shot?.replaceFirst(RegExp(r'\.png$'), '-not-in-playlist.png'));
    final after = show.next;
    for (var i = 0; i < 60 && show.tempLive; i++) {
      await key(LogicalKeyboardKey.space);
      await until('settled', () => show.pending.value == null);
    }
    expect(show.temp.value, isNull, reason: 'the song had its turn');
    expect(show.air.value.item, isNot(place), reason: 'Space went on with the playlist');
    stdout.writeln('${outside.name} played outside the playlist; then item ${show.air.value.item} (was ${(place ?? -1)}); next before it was ${after?.presentationId}');

    await until('telemetry settles', () => show.pending.value == null);
    await screenshot(shot);
    expect(client.link.value, Link.ok);
  }, skip: noCore != null, timeout: const Timeout(Duration(minutes: 4)));

  // A saved song belongs to the operator. Review can suggest changes without modifying it.
  testWidgets('manual lyrics stay intact until review and each accepted correction can be undone', (tester) async {
    final port = await startCoreWithLyricCatalog();
    late final ShowController show;
    final events = <PresentationChanged>[];
    final client = CoreClient(
      Uri.parse('ws://127.0.0.1:$port/api'),
      onSnapshot: (s) => show.onSnapshot(s),
      onEvent: (e) {
        if (e.hasPresentationChanged()) events.add(e.presentationChanged);
        show.onEvent(e);
      },
      onTelemetry: (t) => show.onTelemetry(t),
    );
    show = ShowController(client);
    await client.start();
    addTearDown(client.close);
    final connected = Stopwatch()..start();
    while (!show.ready.value) {
      if (connected.elapsed > const Duration(seconds: 30)) fail('no snapshot from the core');
      await tester.pump(const Duration(milliseconds: 20));
    }

    final song = (await client.request(Request(listPresentations: ListPresentations()))).presentations.items.firstWhere((p) => p.library == 'Song');
    final got = (await client.request(Request(getPresentation: GetPresentation(id: song.id)))).presentation;
    var revision = got.revision;
    final slide = got.presentation.groups.expand((g) => g.slides).firstWhere((s) => s.elements.any((e) => e.hasText()));
    final element = slide.elements.indexWhere((e) => e.hasText());
    Future<PresentationChanged> edit(PresentationOp op) async {
      events.clear();
      final r = await client.request(Request(editPresentation: EditPresentation(id: song.id, baseRevision: revision, ops: [op])));
      revision = r.done.revision;
      return events.lastWhere((e) => e.id == song.id);
    }

    final sw = Stopwatch()..start();
    while (true) {
      try {
        await client.request(Request(getSuggestions: GetSuggestions(presentationId: song.id)));
        break;
      } on CoreError {
        if (sw.elapsed > const Duration(seconds: 60)) rethrow;
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      }
    }
    const raw = 'Indah rencanaMu Tuhan, dikalvari ';
    final typed = await edit(PresentationOp(setSlideText: SlideText(slideId: slide.id, element: element, text: raw)));
    expect(typed.ops.single.setSlideText.text, raw);
    expect(typed.corrections, isEmpty);
    final review = (await client.request(
      Request(checkLyrics: CheckLyrics(presentationId: song.id, skipSections: true)),
      timeout: const Duration(seconds: 33),
    )).lyricReview;
    expect(review.baseRevision, revision);
    final words = review.suggestions.where((c) => c.slideId == slide.id && c.element == element);
    expect(words.map((c) => c.rule), containsAll(['god.hyphen', 'di.split']));
    final accepted = await edit(PresentationOp(applySuggestion: words.singleWhere((c) => c.rule == 'di.split')));
    expect(accepted.ops.single.setSlideText.text, 'Indah rencanaMu Tuhan, di Kalvari ');
    final correction = accepted.corrections.single;
    expect(correction.auto, isFalse);
    final reverted = await edit(PresentationOp(undoCorrections: UndoCorrections(ids: [correction.id])));
    expect(reverted.ops.single.setSlideText.text, raw);
    final back = (await client.request(Request(getPresentation: GetPresentation(id: song.id)))).presentation;
    final now = back.presentation.groups.expand((g) => g.slides).firstWhere((s) => s.id == slide.id).elements[element].text.text;
    expect(now, raw, reason: 'Undo must restore the input exactly, including spaces');
  }, skip: noCore != null, timeout: const Timeout(Duration(minutes: 2)));
}
