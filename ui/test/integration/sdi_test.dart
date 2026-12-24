// An SDI card against the real core: the Outputs page finds the card, sends the congregation screen to it as key and
// fill, and says what the card sends. The card is a simulated driver (core/tests/decklink), so no hardware is
// needed; core/tests/sdi.rs checks its pictures.
// With MYPRESENTER_SHOT the window (1920 x 1032) is saved as <shot>-sdi.png.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/client.dart';
import 'package:mypresenter_ui/screens/screens_screen.dart' show ScreensScreen;
import 'package:mypresenter_ui/state/show.dart';

import '../support.dart';
import 'real_core.dart';

void main() {
  final binding = LiveTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('An SDI card takes the lyrics as key and fill', (tester) async {
    await loadFonts();
    await binding.setSurfaceSize(const Size(1920, 1032));
    window(tester, const Size(1920, 1032));
    addTearDown(() => binding.setSurfaceSize(null));
    final folder = Directory.systemTemp.createTempSync('mp-sdi');
    addTearDown(() => folder.deleteSync(recursive: true));
    final driver = '${folder.path}/driver.so';
    final built = Process.runSync('sh', ['../core/tests/decklink/build.sh', driver]);
    expect(built.exitCode, 0, reason: '${built.stderr}');
    final core = await runCore(store: '', supervised: true, environment: {'MYPRESENTER_DECKLINK': driver}, settings: {
      'api': {'listen': '127.0.0.1:0'}, 'audio': {'output': ''}, 'operator': {'language': env['MYPRESENTER_LANG'] ?? 'en'},
    });
    late final ShowController show;
    final client = CoreClient(Uri.parse('ws://127.0.0.1:${core.port}/api'),
      onSnapshot: (v) => show.onSnapshot(v), onEvent: (v) => show.onEvent(v), onTelemetry: (v) => show.onTelemetry(v));
    show = ShowController(client);
    await client.start();
    addTearDown(client.close);
    await tester.pumpWidget(RepaintBoundary(key: const Key('shot'), child: app(show)));

    Future<void> shot() async {
      final file = env['MYPRESENTER_SHOT'];
      if (file == null) return;
      final image = await tester.renderObject<RenderRepaintBoundary>(find.byKey(const Key('shot'))).toImage();
      File(file.replaceFirst(RegExp(r'\.png$'), '-sdi.png')).writeAsBytesSync((await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
    }
    Future<void> until(String what, bool Function() ready) async {
      final timer = Stopwatch()..start();
      while (!ready()) {
        if (timer.elapsed.inSeconds > 15) {
          await shot();
          fail('Timed out waiting for $what');
        }
        await tester.pump(const Duration(milliseconds: 20));
      }
    }
    Future<void> press(Finder f) async {
      await until('$f', () => f.hitTestable().evaluate().isNotEmpty);
      await tester.tap(f.hitTestable().last);
      await tester.pump(const Duration(milliseconds: 400));
    }
    Finder page(String text) => find.descendant(of: find.byType(ScreensScreen), matching: find.text(text));

    await until('the booth', () => show.boothConnected && show.lib.value.screens.isNotEmpty);
    await tester.sendKeyEvent(LogicalKeyboardKey.f12);
    await tester.pump(const Duration(milliseconds: 400));
    await press(find.text('Outputs'));
    await press(page('NDI'));
    await press(find.text('SDI · UltraStudio 4K Mini'));
    await press(page('Off'));
    await press(find.text('Key and fill'));
    await press(page('Apply'));
    // The core opens the card and reports the signal, at the frame rate of all outputs.
    final signal = find.descendant(of: find.byType(ScreensScreen), matching: find.textContaining('SDI signal: 1080p'));
    await until('the signal of the card', () => signal.evaluate().isNotEmpty);
    for (var i = 0; i < 40; i++) { await tester.pump(const Duration(milliseconds: 20)); }
    await shot();
    final saved = (jsonDecode(File('${core.dir.path}/settings.json').readAsStringSync())['screens'] as List).single;
    expect((saved['output'], saved['alpha'], saved['key']), ('sdi:1a2b3c4d', true, null), reason: 'the card comes back after a restart');
    // The core ends when this window closes. It lets go of the card first, and runCore checks a normal end.
  }, skip: noCore != null || !Platform.isLinux); // the simulated driver builds on Linux only
}
