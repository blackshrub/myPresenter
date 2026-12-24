// A pedal and OSC against the real core: the page of Settings learns a key, and the same key then changes the slide
// on the screens. The core of Linux has a "Test pedal" that takes MIDI messages from a UDP port. On a Mac pedal.swift
// makes a MIDI device with that name, so the core opens it the way it opens a real one.
// With MYPRESENTER_SHOT the window (1920 x 1032) is saved as <shot>-*.png.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/client.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart' hide Align, Image;
import 'package:mypresenter_ui/settings/controllers.dart' show ControllersPanel;
import 'package:mypresenter_ui/settings/fields.dart' show ChoiceMenu, CommitField, Sheet;
import 'package:mypresenter_ui/state/show.dart';

import '../support.dart';
import 'real_core.dart';

Future<int> _freePort() async {
  final socket = await RawDatagramSocket.bind('127.0.0.1', 0);
  final port = socket.port;
  socket.close();
  return port;
}

Future<void> _macPedal(int port) async {
  final pedal = await Process.start('/usr/bin/swift', ['-suppress-warnings', 'test/integration/pedal.swift', '$port']);
  addTearDown(pedal.kill);
  pedal.stderr.transform(utf8.decoder).listen(stdout.write);
  await pedal.stdout.transform(utf8.decoder).transform(const LineSplitter()).firstWhere((line) => line == 'ready')
      .timeout(const Duration(seconds: 60));
}

List<int> _osc(String address) {
  List<int> text(String s) { final b = [...utf8.encode(s), 0]; while (b.length % 4 != 0) { b.add(0); } return b; }
  return [...text(address), ...text(',')];
}

void main() {
  final binding = LiveTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('A pedal and an OSC message change the slide on the screens', (tester) async {
    await loadFonts();
    await binding.setSurfaceSize(const Size(1920, 1032));
    window(tester, const Size(1920, 1032));
    addTearDown(() => binding.setSurfaceSize(null));
    final midi = await _freePort(), port = await _freePort();
    if (Platform.isMacOS) await _macPedal(midi);
    final core = await runCore(store: '', environment: {'MYPRESENTER_MIDI_TEST': '$midi'}, settings: {
      'api': {'listen': '127.0.0.1:0'}, 'audio': {'output': ''}, 'operator': {'language': env['MYPRESENTER_LANG'] ?? 'en'},
      'controllers': {'midi': 'Test pedal', 'osc': true, 'osc_port': port, 'keys': [{'input': 'note:36', 'action': 'slides'}, {'input': 'program:4', 'action': 'section/C'}]},
    });
    final out = await RawDatagramSocket.bind('127.0.0.1', 0);
    addTearDown(out.close);
    void pedal(List<int> message) => out.send(message, InternetAddress.loopbackIPv4, midi);
    void osc(String action) => out.send(_osc('/mypresenter/$action'), InternetAddress.loopbackIPv4, port);
    late final ShowController show;
    final client = CoreClient(Uri.parse('ws://127.0.0.1:${core.port}/api'),
      onSnapshot: (v) => show.onSnapshot(v), onEvent: (v) => show.onEvent(v), onTelemetry: (v) => show.onTelemetry(v));
    show = ShowController(client);
    await client.start();
    addTearDown(client.close);
    await tester.pumpWidget(RepaintBoundary(key: const Key('shot'), child: app(show)));

    Future<void> until(String what, bool Function() ready) async {
      final timer = Stopwatch()..start();
      while (!ready()) {
        if (timer.elapsed.inSeconds > 15) fail('Timed out waiting for $what');
        await tester.pump(const Duration(milliseconds: 20));
      }
    }
    Future<void> shot(String name) async {
      final file = env['MYPRESENTER_SHOT'];
      if (file == null) return;
      for (var i = 0; i < 15; i++) { await tester.pump(const Duration(milliseconds: 20)); }
      final image = await tester.renderObject<RenderRepaintBoundary>(find.byKey(const Key('shot'))).toImage();
      File(file.replaceFirst(RegExp(r'\.png$'), '-$name.png')).writeAsBytesSync(
        (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
    }

    await until('the booth', () => show.boothConnected && show.lib.value.screens.isNotEmpty);
    final song = songA();
    await client.request(Request(editPresentation: EditPresentation(id: song.id, ops: [PresentationOp(replace: song)])));
    await client.live(LiveCommand(goSlide: GoSlide(presentationId: song.id, index: 0)));
    int slide() => show.air.value.presentationId == song.id ? show.air.value.slide ?? -1 : -1;
    await until('the first slide', () => slide() == 0);

    osc('next');
    await until('Next over OSC', () => slide() == 1);
    osc('slide/1');
    await until('a slide number over OSC', () => slide() == 0);
    pedal([0x90, 38, 100]);
    await until('the third key of the row', () => slide() == 2);
    osc('slide/1');
    await until('the first slide again', () => slide() == 0);
    pedal([0xC0, 4]);
    await until('the chorus', () => slide() == 2);

    // The page learns a key. Until it closes, the keys change nothing.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.comma);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    final more = find.text(env['MYPRESENTER_LANG'] == 'id' ? 'Koneksi lain' : 'More connections');
    await until('Settings', () => more.hitTestable().evaluate().isNotEmpty);
    await tester.tap(more);
    final entry = find.descendant(of: find.byType(Sheet), matching: find.textContaining(RegExp('^MIDI (and|dan) OSC')));
    await until('Settings', () => entry.hitTestable().evaluate().isNotEmpty);
    await tester.tap(entry.hitTestable().first);
    final panel = find.byType(ControllersPanel);
    Finder key(String name) => find.descendant(of: panel, matching: find.textContaining(RegExp(name)));
    await until('the saved keys', () => key('36').evaluate().isNotEmpty);
    await shot('saved');
    for (var i = 0; i < 40; i++) { await tester.pump(const Duration(milliseconds: 20)); }
    osc('previous');
    await until('the message', () => key(r'^/mypresenter/previous \(').evaluate().isNotEmpty);
    pedal([0x90, 39, 100]);
    await until('the slide of a key in the row', () => key(r'^Slide 4$').evaluate().isNotEmpty);
    await shot('row');
    pedal([0xB0, 64, 127]);
    await until('the key that was pressed', () => key(r'64\)$').evaluate().isNotEmpty);
    expect(slide(), 2);
    await shot('learned');
    if (env['MYPRESENTER_SHOT'] != null) {
      await Scrollable.ensureVisible(tester.element(find.descendant(of: panel, matching: find.byType(CommitField))), alignment: 0.6);
      await shot('osc');
    }
    await tester.ensureVisible(key(r'64\)$').first);
    final menu = find.descendant(of: panel, matching: find.byWidgetPredicate((w) => w is ChoiceMenu<String> && w.label.endsWith('64)')));
    await tester.tap(menu);
    for (var i = 0; i < 20; i++) { await tester.pump(const Duration(milliseconds: 20)); }
    await shot('actions');
    await tester.tap(find.textContaining(RegExp(r'^(Previous slide|Slide sebelumnya)$')).last);
    await until('the saved key', () => show.lib.value.screens.isNotEmpty && find.descendant(of: panel, matching: find.textContaining(RegExp(r'^(Previous slide|Slide sebelumnya)$'))).evaluate().isNotEmpty);
    for (var i = 0; i < 20; i++) { await tester.pump(const Duration(milliseconds: 20)); } // the menu closes
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await until('the page to close', () => panel.evaluate().isEmpty);
    for (var i = 0; i < 10; i++) { await tester.pump(const Duration(milliseconds: 20)); }
    pedal([0xB0, 64, 0]);
    pedal([0xB0, 64, 127]);
    await until('the learned key', () => slide() == 1);
  }, skip: noCore != null, timeout: const Timeout(Duration(minutes: 2)));
}
