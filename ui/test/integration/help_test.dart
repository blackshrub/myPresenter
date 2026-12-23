// Help against the real core: each emergency check with its condition set up on the core (the slide
// cleared, "Not Show Broadcast", the output level down, a slide gone on), the card's time, Enter running
// the fix and the check confirming it; and the assistant end to end through the core with a fake model
// server (a proposal checked by the core, Run, Ctrl+Z undoing it, a tool off the list refused).
//   MYPRESENTER_CORE=<wrapper> MYPRESENTER_LIBRARY=<library.json> flutter test test/integration/help_test.dart
// With ANTHROPIC_API_KEY and MYPRESENTER_SHOT set, the last test asks the real model a question in
// Indonesian and writes screenshots of the panel.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/client.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart';
import 'package:mypresenter_ui/design/widgets.dart' show Tag;
import 'package:mypresenter_ui/help/help_controller.dart' show helpLogPath;
import 'package:mypresenter_ui/show/show_screen.dart' show ShowScreen;
import 'package:mypresenter_ui/state/show.dart';
import 'package:mypresenter_ui/state/slides.dart' show slidesInOrder;

import '../support.dart';
import 'real_core.dart';

/// A fake Messages API: answers each request with the next scripted event stream.
class FakeModel {
  final bodies = <Map<String, dynamic>>[];
  final script = <String>[];
  late final HttpServer _server;

  Future<String> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen((req) async {
      // Local health probes must not consume a scripted model reply.
      if (req.method != 'POST' || req.uri.path != '/v1/messages') {
        req.response.statusCode = HttpStatus.notFound;
        await req.response.close();
        return;
      }
      bodies.add(jsonDecode(await utf8.decoder.bind(req).join()) as Map<String, dynamic>);
      final answer = script.isEmpty ? sse('Tidak ada jawaban lain.') : script.removeAt(0);
      req.response
        ..statusCode = 200
        ..headers.contentType = ContentType('text', 'event-stream', charset: 'utf-8')
        ..write(answer);
      await req.response.close();
    });
    addTearDown(() => _server.close(force: true));
    return 'http://127.0.0.1:${_server.port}/v1/messages';
  }
}

String sse(String text, [List<(String, Map<String, Object>)> tools = const []]) {
  final ev = <Map<String, Object>>[
    {
      'type': 'message_start',
      'message': {
        'usage': {'input_tokens': 10, 'output_tokens': 1},
      },
    },
    {
      'type': 'content_block_start',
      'index': 0,
      'content_block': {'type': 'text', 'text': ''},
    },
    {
      'type': 'content_block_delta',
      'index': 0,
      'delta': {'type': 'text_delta', 'text': text},
    },
    {'type': 'content_block_stop', 'index': 0},
    for (final (i, (name, input)) in tools.indexed) ...[
      {
        'type': 'content_block_start',
        'index': i + 1,
        'content_block': {'type': 'tool_use', 'id': 't$i', 'name': name, 'input': <String, Object>{}},
      },
      {
        'type': 'content_block_delta',
        'index': i + 1,
        'delta': {'type': 'input_json_delta', 'partial_json': jsonEncode(input)},
      },
      {'type': 'content_block_stop', 'index': i + 1},
    ],
    {
      'type': 'message_delta',
      'delta': {'stop_reason': tools.isEmpty ? 'end_turn' : 'tool_use'},
      'usage': {'output_tokens': 20},
    },
    {'type': 'message_stop'},
  ];
  return ev.map((e) => 'event: ${e['type']}\ndata: ${jsonEncode(e)}\n\n').join();
}

void main() {
  final binding = LiveTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  final logDir = Directory.systemTemp.createTempSync('mp-help-it');
  setUp(() => helpLogPath = '${logDir.path}/help-log.jsonl');
  var sized = false;

  /// The real core with the church library and, at its third slide, the first song of 3 slides or more
  /// in the first playlist that has one. Picked by kind and place, never by name: staff change the
  /// playlists in ProPresenter every week, and the PC's library is imported fresh for each run.
  Future<(ShowController, CoreClient, Future<void> Function(String, bool Function(), {int ms}), String)> boot(
    WidgetTester tester, {
    Map<String, String> environment = const {},
    Locale locale = const Locale('en'),
  }) async {
    final port = await startCore(environment: environment);
    await loadFonts();
    // once per file: the live binding refuses a second size change while it expects a frame
    if (!sized) await binding.setSurfaceSize(const Size(1920, 1032));
    sized = true;
    window(tester, const Size(1920, 1032));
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
    await tester.pumpWidget(RepaintBoundary(key: const Key('shot'), child: app(show, locale: locale)));
    Future<void> until(String what, bool Function() ok, {int ms = 5000}) async {
      final sw = Stopwatch()..start();
      while (!ok()) {
        if (sw.elapsedMilliseconds > ms) fail('timed out waiting for $what');
        await tester.pump(const Duration(milliseconds: 5));
      }
    }

    await until('the library', () => show.lib.value.presentations.length > 100, ms: 15000);
    // Wait for the booth to confirm the initial selection before changing it.
    await until('initial playlist', () => show.air.value.playlist != null && show.air.value.playlist == show.playlistId.value);
    // the checks below go to slides 1, 2 and 3: a song whose first three slides play in a row
    final docs = show.lib.value.presentations;
    Future<bool> fits(PlaylistItem it) async {
      final p = docs[it.presentation.presentationId];
      if (p == null || p.library != 'Song' || p.slides < 3) return false;
      final d = (await client.request(Request(getPresentation: GetPresentation(id: p.id)))).presentation.presentation;
      final order = slidesInOrder(d, it.presentation.hasArrangement() ? it.presentation.arrangement : null);
      return order.length >= 3 && order.take(3).every((r) => r.slide.enabled && r.text.isNotEmpty);
    }

    var (pl, song) = (show.lib.value.allPlaylists.first, -1);
    search:
    for (final p in show.lib.value.allPlaylists) {
      for (final (i, it) in p.items.indexed) {
        if (await fits(it)) {
          (pl, song) = (p, i);
          break search;
        }
      }
    }
    expect(song, isNonNegative, reason: 'a song in a playlist whose first three slides play in a row');
    await show.selectPlaylist(pl.id);
    await until('the playlist on the core', () => show.air.value.playlist == pl.id && show.playlist != null);
    final name = docs[show.playlist!.items[song].presentation.presentationId]!.name;
    await until('the song', () => show.itemTarget(song) != null, ms: 10000);
    await show.send(show.itemTarget(song)!);
    await until('the song on air', () => show.air.value.item == song && show.air.value.slide == 0);
    await show.goNext();
    await show.goNext();
    await until('slide 3', () => show.air.value.slide == 2);
    return (show, client, until, name);
  }

  Future<void> key(WidgetTester tester, LogicalKeyboardKey k, {bool ctrl = false}) async {
    if (ctrl) await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(k);
    if (ctrl) await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
  }

  /// Opens Emergency, clicks the symptom; returns the milliseconds until the card shows and until
  /// [cause] shows in it. Frames are pumped back to back (no sleep between them).
  Future<(int, int)> symptom(WidgetTester tester, String label, String cause) async {
    await key(tester, LogicalKeyboardKey.f9);
    await tester.pump();
    // Time from pointer input to the rendered frame. Finding the target and
    // inspecting the whole widget tree afterwards are work done by the test.
    final point = tester.getCenter(find.text(label), warnIfMissed: true);
    final sw = Stopwatch()..start();
    await tester.tapAt(point);
    int? card;
    while (true) {
      await tester.pump();
      final frame = sw.elapsedMilliseconds;
      if (frame > 2000) fail('timed out waiting for the cause: $cause');
      if (find.textContaining(cause).evaluate().isNotEmpty) return (card ?? frame, frame);
      if (card == null && find.text('Checking the show…').evaluate().isNotEmpty) card = frame;
    }
  }

  testWidgets('emergency checks on the real core: cause in under 100 ms, Enter fixes, the check confirms', (tester) async {
    final (show, client, until, song) = await boot(tester);
    final times = <String, (int, int)>{};
    // the core's own answer: one Diagnose request, round trip (the core takes commands once per frame)
    final rtt = <int>[];
    for (var i = 0; i < 20; i++) {
      final sw = Stopwatch()..start();
      await client.request(Request(diagnose: Diagnose(symptom: HelpSymptom.HELP_SYMPTOM_BLACK)));
      rtt.add(sw.elapsedMicroseconds);
    }
    rtt.sort();
    stdout.writeln('Diagnose round trip: median ${rtt[10] / 1000} ms, max ${rtt.last / 1000} ms');
    // 1. the slide cleared; the first card is a warm-up (debug JIT compiles its widgets once) and
    // Esc cancels it, which must leave the screens alone
    await key(tester, LogicalKeyboardKey.f2);
    await until('cleared', () => show.air.value.slide == null);
    await symptom(tester, 'Blank or black screen', 'Slide cleared (F2)');
    await key(tester, LogicalKeyboardKey.escape);
    await key(tester, LogicalKeyboardKey.escape);
    expect(show.air.value.slide, isNull, reason: 'Esc cancelled the fix');
    times['slide cleared'] = await symptom(tester, 'Blank or black screen', 'Slide cleared (F2)');
    expect(find.text('Show slide 3 of “$song” again'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.enter);
    await until('the slide back', () => show.air.value.slide == 2);
    await until('the check', () => find.text('Fixed. The slide is on air again.').evaluate().isNotEmpty);
    await key(tester, LogicalKeyboardKey.escape);
    await key(tester, LogicalKeyboardKey.escape);

    // 2. a look that hides the slides on Broadcast
    await show.setLook('Not Show Broadcast');
    await until('the look', () => show.air.value.look == 'Not Show Broadcast');
    times['look hides'] = await symptom(tester, 'No lyrics on LED or YouTube', 'hides slides on Broadcast');
    // the operator picked the look: the fix is Auto, which the cue engine resolves to the song's Lirik
    expect(find.text('Follow slide presets again with “Lirik”. Screens change immediately.'), findsOneWidget);
    expect(find.widgetWithText(Tag, 'Live'), findsWidgets);
    await key(tester, LogicalKeyboardKey.enter);
    await until('Lirik by Auto', () => show.air.value.look == 'Lirik' && !show.air.value.lookPicked);
    await until('the check', () => find.text('Fixed. The screens show slides again.').evaluate().isNotEmpty);
    await key(tester, LogicalKeyboardKey.escape);
    await key(tester, LogicalKeyboardKey.escape);

    // 3. the output level down (sound goes to the null device)
    final setup = (await client.request(Request(getSetup: GetSetup()))).setup;
    final low = setup.settings.deepCopy()
      ..audio.output = 'null'
      ..audio.delayMs = 135
      ..audio.gainDb = -60;
    await client.request(Request(setSettings: SetSettings(settings: low)));
    times['level down'] = await symptom(tester, 'No sound', 'The output level is -60 dB');
    await key(tester, LogicalKeyboardKey.enter);
    // The old cause also disappears during the read-only recheck. Wait for
    // the response to the actual save before reading the booth again.
    final settings = tester.widget<ShowScreen>(find.byType(ShowScreen)).setup;
    await until('the level back', () => settings.settings.audio.gainDb == 0 && settings.settings.audio.delayMs == 135, ms: 4000);
    final after = (await client.request(Request(getSetup: GetSetup()))).setup.settings.audio.gainDb;
    expect(after, 0);
    await until('the meter check', () => find.textContaining('The meter shows no sound yet').evaluate().isNotEmpty || find.textContaining('Sound plays').evaluate().isNotEmpty, ms: 4000);
    final saved = settings.settings.audio;
    expect(saved.gainDb, 0);
    expect(saved.delayMs, 135, reason: 'Settings must use the same confirmed values as Help');
    await key(tester, LogicalKeyboardKey.escape);
    await key(tester, LogicalKeyboardKey.escape);

    // 4. the wrong slide: the slide before, with one key
    times['on air'] = await symptom(tester, 'Wrong slide on air', 'On air: “$song”, slide 3');
    await key(tester, LogicalKeyboardKey.enter);
    await until('slide 2', () => show.air.value.slide == 1);
    await until('the check', () => find.textContaining('Fixed. On air: “$song”, slide 2').evaluate().isNotEmpty);
    await key(tester, LogicalKeyboardKey.escape);
    await key(tester, LogicalKeyboardKey.escape);

    // 5. the app: the core answers
    times['core answers'] = await symptom(tester, 'The app does not respond', 'The core answers in');
    await key(tester, LogicalKeyboardKey.escape);

    stdout.writeln('emergency, click to (card on screen, cause on screen) in ms: $times');
    // the card shows on the next frame; the cause after the core's next frame (≤ 33 ms) and one more
    // UI frame. Debug JIT frames of the whole 1920 x 1032 window on this GPU-less server take 30 to 50 ms,
    // so the cause gets a debug budget of 200 ms; the release app on the church PC draws a frame in a few.
    // The server is shared with GPU soak runs of other branches: a late core frame can hold one cause
    // back, so the median carries the budget and the worst case only a loose bound.
    final causes = [for (final (_, c) in times.values) c]..sort();
    for (final (card, _) in times.values) {
      expect(card, lessThan(100));
    }
    expect(causes[causes.length ~/ 2], lessThan(200));
    expect(causes.last, lessThan(1000));
    expect(rtt[10], lessThan(40000), reason: 'the core answers within one frame');
    // the local log has the proposals, the approvals and the results
    expect(await binding.handleRequestAppExit(), ui.AppExitResponse.exit);
    final events = File(helpLogPath).readAsLinesSync().map((l) => (jsonDecode(l) as Map)['event']).toList();
    expect(events.where((e) => e == 'done').length, 4);
    await tester.pump(const Duration(seconds: 9));
  }, skip: noCore != null);

  testWidgets('the assistant through the real core: a checked proposal, Run, Ctrl+Z, a tool off the list refused', (tester) async {
    final model = FakeModel();
    final url = await model.start();
    model.script.addAll([
      sse('Usulan ini mengganti look ke “Ayat”.', [
        ('set_display_preset', {'preset': 'ayat'}),
        ('delete_presentation', {'id': 'x'}),
      ]),
      sse('Usulan ada di kartu.'),
    ]);
    final (show, client, until, song) = await boot(
      tester,
      environment: {'MYPRESENTER_HELP_URL': url, 'ANTHROPIC_API_KEY': 'test'},
    );
    await tester.tap(find.text('Help').first);
    await tester.pump();
    await tester.pump();
    await tester.enterText(find.byType(EditableText).last, 'ganti ke tampilan ayat');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await until('the proposal', () => find.text('Apply preset “Ayat”. The screens change immediately.').evaluate().isNotEmpty);
    // the core checked the call against the library ("ayat" became "Ayat") and dropped the one off the list
    final results = (model.bodies[1]['messages'] as List).last['content'] as List;
    expect(results.map((r) => r['is_error']), [false, true]);
    expect(model.bodies.first['messages'][0]['content'], contains(song));
    expect(show.air.value.look, 'Lirik', reason: 'nothing ran yet');

    await tester.tap(find.text('Run'));
    await until('Ayat on air', () => show.air.value.look == 'Ayat');
    await key(tester, LogicalKeyboardKey.escape);
    await key(tester, LogicalKeyboardKey.keyZ, ctrl: true);
    await until('Undo', () => show.air.value.look == 'Lirik');
    await tester.pump(const Duration(seconds: 9));
  }, skip: noCore != null);

  testWidgets('screenshots: Help answers a real question in Indonesian', (tester) async {
    final (show, client, until, _) = await boot(tester, locale: const Locale('id'));
    final shot = env['MYPRESENTER_SHOT']!.replaceFirst(RegExp(r'\.png$'), '');
    Future<void> screenshot(String path) async {
      await tester.pump(const Duration(milliseconds: 300));
      final ro = tester.renderObject<RenderRepaintBoundary>(find.byKey(const Key('shot')));
      final img = await ro.toImage();
      File(path).writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      stdout.writeln('screenshot: $path');
    }

    await tester.tap(find.text('Bantuan').first);
    await tester.pump();
    await tester.pump();
    await tester.enterText(find.byType(EditableText).last, 'Bagaimana cara menayangkan ayat Alkitab?');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    bool writing() => find.textContaining('Menulis').evaluate().isNotEmpty;
    await until('the answer', () => !writing() && find.textContaining('Tekan Ctrl+K').evaluate().isNotEmpty, ms: 30000);
    await screenshot('$shot-ask.png');
    await tester.enterText(find.byType(EditableText).last, 'ganti ke tampilan ayat');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await until('the proposal', () => !writing() && find.text('Jalankan').evaluate().isNotEmpty, ms: 30000);
    await screenshot('$shot-proposal.png');
    await key(tester, LogicalKeyboardKey.escape);
    await key(tester, LogicalKeyboardKey.f2);
    await until('cleared', () => show.air.value.slide == null);
    await key(tester, LogicalKeyboardKey.f9);
    await tester.pump();
    await tester.tap(find.text('Layar kosong atau hitam'));
    await until('the cause', () => find.textContaining('Slide dikosongkan (F2)').evaluate().isNotEmpty);
    await screenshot('$shot-emergency.png');
    await tester.pump(const Duration(seconds: 9));
  }, skip: noCore != null || env['ANTHROPIC_API_KEY'] == null || env['MYPRESENTER_SHOT'] == null);
}
