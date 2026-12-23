// The Edit workspace against the real core and the church's library: what can harm people or cannot be
// undone. A word typed with an error is corrected, stored, and shown corrected in the field, and the
// same correction is not recorded again; splitting a slide of the song on air keeps the same words on
// air; a pasted lyric becomes a saved song made like the library's songs. Runs like core_test.dart:
//   MYPRESENTER_CORE=<target>/release/mypresenter MYPRESENTER_LIBRARY=<library.json> \
//     [MYPRESENTER_SHOT=<png path>] flutter test test/integration/edit_test.dart
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide Element;
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/client.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart';
import 'package:mypresenter_ui/design/widgets.dart' show MpButton;
import 'package:mypresenter_ui/edit/edit_screen.dart';
import 'package:mypresenter_ui/edit/lyrics.dart';
import 'package:mypresenter_ui/edit/storyboard.dart' show Storyboard;
import 'package:mypresenter_ui/state/show.dart';
import 'package:mypresenter_ui/state/slides.dart' show slidesInOrder;

import '../support.dart';
import 'real_core.dart';

void main() {
  final binding = LiveTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets(
    'Edit workspace with the real core: corrections, a split on air, a pasted song',
    (tester) async {
      // Only an import marks a song as checked against a hymnal (owner, 16 Dec 2026): the API refuses the mark.
      final data = jsonDecode(File(env['MYPRESENTER_LIBRARY']!).readAsStringSync()) as Map<String, dynamic>;
      for (final p in data['presentations'] as List) {
        if (p['library'] == 'Song') p['verified'] = true;
      }
      final folder = Directory.systemTemp.createTempSync('mp-edit');
      addTearDown(() => folder.deleteSync(recursive: true));
      final library = File('${folder.path}/library.json')..writeAsStringSync(jsonEncode(data));
      final port = await startCoreWithLyricCatalog(library: library.path);
      await loadFonts();
      await binding.setSurfaceSize(const Size(1920, 1032));
      window(tester, const Size(1920, 1032));
      addTearDown(() => binding.setSurfaceSize(null));
      EditableText.debugDeterministicCursor = true;
      addTearDown(() => EditableText.debugDeterministicCursor = false);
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
      await tester.pumpWidget(RepaintBoundary(key: const Key('shot'), child: app(show)));

      Future<void> until(String what, bool Function() ok, {int ms = 5000}) async {
        final sw = Stopwatch()..start();
        while (!ok()) {
          if (sw.elapsedMilliseconds > ms) fail('timed out waiting for $what');
          await tester.pump(const Duration(milliseconds: 10));
        }
      }

      Future<void> key(LogicalKeyboardKey k, {bool ctrl = false}) async {
        if (ctrl) await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(k);
        if (ctrl) await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      }

      Future<Presentation> stored(String id) async =>
          (await client.request(Request(getPresentation: GetPresentation(id: id)))).presentation.presentation;

      final shot = env['MYPRESENTER_SHOT']?.replaceFirst(RegExp(r'\.png$'), '');
      Future<void> screenshot(String name) async {
        if (shot == null) return;
        await tester.pump(const Duration(milliseconds: 300));
        final ro = tester.renderObject<RenderRepaintBoundary>(find.byKey(const Key('shot')));
        final img = await ro.toImage();
        final path = '$shot-$name.png';
        File(path).writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
        stdout.writeln('screenshot: $path');
      }

      await until('the library', () => show.lib.value.presentations.length > 100, ms: 10000);
      await until('the playlist', () => show.playlistId.value != null && show.playlist!.items.isNotEmpty, ms: 5000);
      // the spelling net loads after the Bibles; GetSuggestions says when it is there
      final anySong = show.lib.value.presentations.values.firstWhere((p) => p.library == 'Song');
      for (final sw = Stopwatch()..start(); ;) {
        try {
          await client.request(Request(getSuggestions: GetSuggestions(presentationId: anySong.id)));
          break;
        } on CoreError {
          if (sw.elapsed > const Duration(seconds: 60)) fail('the spelling net never loaded');
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
        }
      }

      // A song of a playlist on air, at a slide with slides with text before it. Picked by kind and place,
      // never by name (staff change the playlists in ProPresenter every week): the first song of 6 slides
      // or more whose first text line is Indonesian, because the typed "dikalvari" below is an Indonesian
      // rule and the spelling net leaves English lines alone (engine::spelling, Lang::English).
      const english = {'the', 'and', 'of', 'to', 'is', 'my', 'your', 'you', 'his', 'in', 'we', 'our', 'be', 'for', 'with', 'are', 'me', 'i'};
      bool indonesian(String line) => !line.toLowerCase().split(RegExp(r"[^a-z']+")).any(english.contains);
      var (item, playlist) = (-1, '');
      for (final pl in show.lib.value.allPlaylists) {
        for (final (i, it) in pl.items.indexed) {
          final p = show.lib.value.presentations[it.presentation.presentationId];
          if (p == null || p.library != 'Song' || p.slides < 6) continue;
          final first = (await stored(p.id)).groups.expand(textSlides).firstOrNull;
          if (first != null && indonesian(shown(first.elements[textBox(first)].text.text).split('\n').first)) {
            (item, playlist) = (i, pl.id);
            break;
          }
        }
        if (item >= 0) break;
      }
      expect(item, isNonNegative, reason: 'an Indonesian song with 6 slides or more in a playlist');
      if (show.playlistId.value != playlist) {
        await show.selectPlaylist(playlist);
        await until('the playlist', () => show.playlistId.value == playlist && show.playlist != null);
      }
      final items = show.playlist!.items;
      final id = items[item].presentation.presentationId;
      show.viewed.value = item;
      await until('its document', () => show.doc(id) != null);
      final order = show.doc(id)!.order;
      final k = order.indexWhere((s) => s.index >= 3 && s.text.isNotEmpty);
      await show.send(show.slideTarget(item, id, k));
      await until('slide ${k + 1} on air', () => show.air.value.presentationId == id && show.air.value.slide == k);
      final onAirId = order[k].slide.id;
      final onAirText = order[k].text;
      stdout.writeln(
        'on air: ${show.lib.value.presentations[id]!.name}, slide ${k + 1}: ${onAirText.split('\n').first}',
      );

      // Ctrl+E opens it in Edit with the cursor in the lyrics.
      await key(LogicalKeyboardKey.keyE, ctrl: true);
      final editor = find.byType(LyricsEditor);
      await until(
        'the editor',
        () => editor.evaluate().isNotEmpty && tester.widget<LyricsEditor>(editor).controller.text.isNotEmpty,
      );
      final field = tester.widget<LyricsEditor>(editor).controller;
      expect(find.text('Changes to the live slide stay off the screens until you select Apply to Live'), findsOneWidget);

      // Typing as the operator does: a click puts the cursor somewhere, then one key at a time at the
      // cursor (which the core's corrections move).
      Future<void> type(String keys, {int? at}) async {
        if (at != null) field.selection = TextSelection.collapsed(offset: at);
        for (var i = 0; i < keys.length; i++) {
          final v = field.value;
          final o = v.selection.baseOffset;
          tester.testTextInput.updateEditingValue(
            TextEditingValue(
              text: v.text.replaceRange(o, o, keys[i]),
              selection: TextSelection.collapsed(offset: o + 1),
            ),
          );
          await tester.pump(const Duration(milliseconds: 60));
        }
      }

      // A delayed autosave can arrive just after Next. The booth must reject it
      // even if the client still thinks this slide is off air.
      final editorState = tester.widget<EditScreen>(find.byType(EditScreen)).edit;
      expect(editorState.selectedSlideId, onAirId);
      final initial = (await client.request(Request(getPresentation: GetPresentation(id: id)))).presentation;
      final active = initial.presentation.groups.expand(textSlides).firstWhere((s) => s.id == onAirId);
      final activeBox = textBox(active);
      final words = active.elements[activeBox].text.text;
      final guarded = EditPresentation(
        id: id, baseRevision: initial.revision, protectLiveLyrics: true,
        ops: [PresentationOp(setSlideText: SlideText(slideId: onAirId, element: activeBox, text: 'Uji $words'))],
      );
      try {
        await client.request(Request(editPresentation: guarded));
        fail('The booth accepted an automatic edit to the live lyric');
      } on CoreError catch (e) {
        expect(e.code, ErrorCode.ERROR_CODE_REJECTED);
        expect(e.message, 'LIVE_LYRICS_CHANGED');
      }
      Future<String> currentWords() async => (await stored(id)).groups.expand(textSlides)
          .firstWhere((s) => s.id == onAirId).elements[activeBox].text.text;
      expect(await currentWords(), words);
      final original = field.value;
      final where = original.selection.baseOffset;
      final changed = TextEditingValue(
        text: original.text.replaceRange(where, where, 'Uji '),
        selection: TextSelection.collapsed(offset: where + 4),
      );
      field.value = changed;
      await tester.pump(const Duration(milliseconds: 1150));
      expect(await currentWords(), words);
      await tester.tap(find.text('Cancel'));
      await until('draft canceled', () => !editorState.liveDraft.value);
      expect(field.text, original.text);
      for (final value in [changed, original]) {
        field.value = value;
        await until('live approval', () => find.text('Apply to Live').evaluate().isNotEmpty);
        await tester.tap(find.text('Apply to Live'));
        await until('live approval acknowledged', () => !editorState.liveDraft.value && !editorState.edits.busy.value);
        expect(shown(await currentWords()), value == changed ? 'Uji ${shown(words)}' : shown(words));
        expect(show.air.value.slide, k);
      }
      stdout.writeln('Live lyric: rejected stale autosave, held typing, canceled, applied and restored.');

      // The first slide with text: a glued "di" typed at the end of its first line.
      final p0 = await stored(id);
      final first = p0.groups.expand(textSlides).first;
      final box = textBox(first);
      final firstLine = shown(first.elements[box].text.text).split('\n').first;
      var at = field.text.indexOf(firstLine) + firstLine.length;
      events.clear();
      await type(' dikalvari ', at: at);
      await until('the raw words stored', () => events.any((e) => e.ops.any((o) => o.hasSetSlideText() && o.setSlideText.text.contains('dikalvari'))));
      expect(editorState.suggestions.value, isEmpty);
      expect(events.expand((e) => e.corrections), isEmpty);
      expect(field.text, contains('dikalvari'));
      await tester.tap(find.byWidgetPredicate((w) => w is MpButton && w.tooltip?.split('. ').first == 'Review options'));
      await until('the scope menu', () => find.text('Check words and spelling').evaluate().isNotEmpty);
      await tester.tap(find.text('Check words and spelling'));
      await until('a proposed correction', () => editorState.suggestions.value.any(
        (c) => c.slideId == first.id && c.before == 'dikalvari' && c.after == 'di Kalvari',
      ), ms: 35000);
      var now = (await stored(id)).groups.expand((g) => g.slides).firstWhere((s) => s.id == first.id);
      expect(now.elements[box].text.text, contains('dikalvari'), reason: 'Review cannot change the stored text');
      field.selection = TextSelection.collapsed(offset: field.text.indexOf('dikalvari') + 1);
      await tester.pump();
      final accept = find.byWidgetPredicate((w) => w is MpButton && w.tooltip?.split('. ').first == 'Accept' && w.keys == 'Alt+Enter');
      await tester.tap(accept);
      await until('the accepted wording in the field', () => field.text.contains('di Kalvari') && !field.text.contains('dikalvari'));
      await tester.showKeyboard(editor);
      await type('Tuhan ', at: field.text.indexOf('di Kalvari ') + 'di Kalvari '.length);
      await until('the following word stored', () => events.any((e) => e.ops.any(
        (o) => o.hasSetSlideText() && o.setSlideText.text.contains('di Kalvari Tuhan'),
      )));
      final again = [
        for (final e in events)
          for (final c in e.corrections)
            if (c.slideId == first.id && c.before == 'dikalvari') c,
      ];
      expect(again, hasLength(1), reason: 'the correction is recorded once');
      now = (await stored(id)).groups.expand((g) => g.slides).firstWhere((s) => s.id == first.id);
      expect(now.elements[box].text.text, contains('di Kalvari Tuhan'));
      stdout.writeln('typed: stored "${now.elements[box].text.text.split('\n').first}"');
      await screenshot('edit');

      // Splitting the first slide (a blank line after its first line) adds a slide before the one on
      // air: the same words stay on air, one slide further on.
      final secondLine = shown(now.elements[box].text.text).split('\n').elementAtOrNull(1);
      if (secondLine != null) {
        final before = show.air.value.slide!;
        at = field.text.indexOf('\n$secondLine');
        events.clear();
        await type('\n', at: at);
        await until('the split stored', () => events.any((e) => e.ops.any((o) => o.hasReplace())));
        final after = await stored(id);
        // the order the core plays (slides_in_order): a selected arrangement the song does not have
        // plays every group once; ProPresenter saves one in 1,284 of the church's 1,340 presentations
        final playing = [for (final r in slidesInOrder(after)) r.slide.id];
        final places = [
          for (final (i, x) in playing.indexed)
            if (x == onAirId) i,
        ];
        final want = places.reduce((a, b) => (a - before).abs() <= (b - before).abs() ? a : b);
        expect(want, greaterThan(before), reason: 'the split slide plays before the one on air');
        await until('the slide on air moved with its words', () => show.air.value.slide == want);
        stdout.writeln('split: slide on air ${before + 1} -> ${want + 1}, the same slide');
      }

      // A verified song (Kunci): a pronoun swap is held, nothing of it is stored, and "Put the words back"
      // puts them back.
      final mu = RegExp(r'(\w+)-Mu\b').firstMatch(field.text);
      if (mu != null) {
        expect(find.text('Verified'), findsNothing); // there is no operator switch
        final word = mu[0]!, swapped = '${mu[1]}ku', at = mu.start;
        final kept = (await stored(id)).groups
            .expand((g) => g.slides)
            .map((s) => s.elements.map((e) => e.text.text).join())
            .join();
        tester.testTextInput.updateEditingValue(
          TextEditingValue(
            text: field.text.replaceRange(at, at + word.length, swapped),
            selection: TextSelection.collapsed(offset: at + swapped.length),
          ),
        );
        await until('the meaning warning', () => find.textContaining('may change the song’s meaning').evaluate().isNotEmpty);
        final held = (await stored(id)).groups
            .expand((g) => g.slides)
            .map((s) => s.elements.map((e) => e.text.text).join())
            .join();
        expect(held, kept, reason: 'nothing stored while the warning waits');
        await screenshot('edit-verified');
        final n = events.length;
        await tester.tap(find.text('Restore original words'));
        await until(
          'the words back',
          () =>
              field.text.substring(at).startsWith(word) && find.textContaining('may change the song’s meaning').evaluate().isEmpty,
        );
        await until('stored as before', () => events.skip(n).any((e) => e.ops.any((o) => o.hasReplace())));
        final back = (await stored(id)).groups
            .expand((g) => g.slides)
            .map((s) => s.elements.map((e) => e.text.text).join())
            .join();
        expect(back, contains(word));
        expect(back, isNot(contains(swapped)));
        stdout.writeln('verified: "$word" to "$swapped" held, then put back');
      }

      // Paste lyrics: a real song of the library, written as people paste it (labels in Indonesian, a
      // repeat as a label on its own line, straight apostrophes).
      final summaries = show.lib.value.presentations.values.where((p) => p.library == 'Song').toList();
      Presentation? source;
      const known = {'Verse 1', 'Verse 2', 'Verse 3', 'Chorus', 'Bridge'};
      for (final s in summaries.take(150)) {
        final p = await stored(s.id);
        final names = p.groups.map((g) => g.name).toList();
        if (names.toSet().containsAll(['Verse 1', 'Verse 2', 'Chorus']) &&
            names.every(known.contains) &&
            names.toSet().length == names.length &&
            p.groups.every((g) => g.slides.isNotEmpty && g.slides.every((x) => textBox(x) >= 0))) {
          source = p;
          break;
        }
      }
      expect(source, isNotNull, reason: 'a song with Verse 1, Verse 2 and Chorus');
      final src = source!;
      String label(String name) =>
          const {'Verse 1': 'Bait 1', 'Verse 2': 'Bait 2', 'Verse 3': 'Bait 3', 'Chorus': 'Reff'}[name] ?? name;
      final lines = {
        for (final g in src.groups)
          g.name: [for (final s in g.slides) ...shown(s.elements[textBox(s)].text.text).split('\n')]
              .map((l) => l.replaceAll('’', "'"))
              .toList(),
      };
      final pasted = StringBuffer();
      for (final g in src.groups) {
        pasted.write('${label(g.name)}:\n${lines[g.name]!.join('\n')}\n\n');
      }
      pasted.write('Reff\n');
      await tester.tap(find.text('Back to rundown'));
      await until('rundown', () => find.text('Library').evaluate().isNotEmpty);
      await tester.tap(find.text('Library').first);
      await until('song library', () => find.text('Create song').evaluate().isNotEmpty);
      await tester.tap(find.text('Create song'));
      await tester.pump(const Duration(milliseconds: 100));
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.getData') return {'text': pasted.toString()};
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await tester.tap(find.byType(EditableText).last);
      await key(LogicalKeyboardKey.keyV, ctrl: true);
      await until('the whole clipboard text', () => tester.widget<LyricsEditor>(editor).controller.text == pasted.toString());
      await until('the proposed order', () => find.text('Song order').evaluate().isNotEmpty, ms: 43000);
      await screenshot('paste');
      final saved = events.length;
      await tester.tap(find.text('Save in Songs'));
      await until('the song saved', () => events.skip(saved).any((e) => e.ops.any((o) => o.hasReplace())), ms: 5000);
      final made = events.skip(saved).firstWhere((e) => e.ops.any((o) => o.hasReplace()));
      final song = await stored(made.id);
      stdout.writeln(
        'pasted "${src.name}" saved as "${song.name}": ${song.groups.map((g) => '${g.name} ${g.slides.length}').join(', ')}',
      );
      expect(song.library, 'Song');
      expect(song.groups.map((g) => g.name).toList(), [for (final g in src.groups) g.name]);
      for (final g in song.groups) {
        final want = lines[g.name]!;
        expect(g.slides.length, (want.length + 1) ~/ 2, reason: '${g.name}: two lines per slide');
        for (final s in g.slides) {
          expect(s.elements.single.text.text.split('\n').length, lessThanOrEqualTo(2));
        }
      }
      // the spelling net went over it: the straight apostrophes people paste become the house’s
      final straight = "'".allMatches(pasted.toString()).length;
      final left = song.groups
          .expand((g) => g.slides)
          .map((s) => "'".allMatches(s.elements.single.text.text).length)
          .fold(0, (a, b) => a + b);
      if (straight > 0) expect(left, lessThan(straight));
      final playing = song.arrangements.firstWhere((a) => a.id == song.selectedArrangement).groups;
      final chorus = song.groups.firstWhere((g) => g.name == 'Chorus').id;
      expect(playing.last, chorus, reason: 'the Reff on its own line plays the chorus again');
      expect(playing.length, src.groups.length + 1);
      // made like the library's songs: their text style and the look their slides start with
      final style = src.groups.first.slides.first.elements[textBox(src.groups.first.slides.first)].text;
      final mine = song.groups.first.slides.first.elements.single.text;
      stdout.writeln('style: ${mine.font} ${mine.size} (the source song: ${style.font} ${style.size})');
      expect(mine.font, isNotEmpty);
      expect(song.groups.first.slides.first.actions.where((a) => a.hasAudienceLook()), isNotEmpty);
      // the editor now has the new song open
      await until(
        'the new song in the editor',
        () => editor.evaluate().isNotEmpty && tester.widget<LyricsEditor>(editor).controller.text.contains('[Chorus]'),
      );
      await screenshot('edit-new-song');
      await tester.tap(find.text('Back to rundown'));
      await until('the song library', () => find.text('Create song').evaluate().isNotEmpty);
      expect(find.byType(Storyboard), findsNothing, reason: 'Back restores the page that opened the song');
      expect(show.playlistId.value, playlist);
      expect(show.air.value.presentationId, id, reason: 'the new song does not replace the live one');
      expect(client.link.value, Link.ok);
    },
    skip: noCore != null,
    timeout: const Timeout(Duration(minutes: 4)),
  );
}
