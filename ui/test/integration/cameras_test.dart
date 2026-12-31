// A camera of the settings against the real core: Settings shows its picture, a song card takes it as its
// background from the library, and the congregation screen shows it moving behind the lyrics. The core draws a
// test picture in place of a camera ("device:lavfi:"), so no hardware is needed.
// With MYPRESENTER_SHOT the window (1920 x 1032) is saved as <shot>-settings.png, -library.png and -live.png.
// MYPRESENTER_CAMERA replaces the test picture by another lavfi graph. The Mac release tests the packaged core, and
// the FFmpeg that we ship cannot draw a test picture, so this test does not run there. Linux runs it in every check.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/client.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart' hide Align, Image;
import 'package:mypresenter_ui/backgrounds/browser.dart' show BackgroundField, BackgroundTile;
import 'package:mypresenter_ui/backgrounds/camera.dart' show CameraPicture;
import 'package:mypresenter_ui/design/icons.dart' show MpIcon;
import 'package:mypresenter_ui/settings/fields.dart' show Sheet;
import 'package:mypresenter_ui/state/show.dart';

import '../support.dart';
import 'real_core.dart';
import 'shm.dart';

void main() {
  final binding = LiveTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('A camera from Settings plays behind the lyrics of a song', (tester) async {
    await loadFonts();
    await binding.setSurfaceSize(const Size(1920, 1032));
    window(tester, const Size(1920, 1032));
    addTearDown(() => binding.setSurfaceSize(null));
    final core = await runCore(store: '', settings: {
      'api': {'listen': '127.0.0.1:0'}, 'audio': {'output': ''}, 'operator': {'language': 'en'},
      'cameras': [
        {'id': 'front', 'name': 'Pulpit', 'source': 'device:lavfi:${env['MYPRESENTER_CAMERA'] ?? 'testsrc2=size=1280x720:rate=30,realtime'}'},
        {'id': 'choir', 'name': 'Choir', 'source': 'device:lavfi:no-such-camera'},
      ],
    });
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
    Future<void> press(Finder f) async {
      await until('$f', () => f.hitTestable().evaluate().isNotEmpty);
      await tester.tap(f.hitTestable().first);
      await tester.pump(const Duration(milliseconds: 50));
    }
    Future<void> shot(String name) async {
      final file = env['MYPRESENTER_SHOT'];
      if (file == null) return;
      for (var i = 0; i < 40; i++) { await tester.pump(const Duration(milliseconds: 20)); }
      final image = await tester.renderObject<RenderRepaintBoundary>(find.byKey(const Key('shot'))).toImage();
      File(file.replaceFirst(RegExp(r'\.png$'), '-$name.png')).writeAsBytesSync(
        (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
    }
    Finder picture(Finder of) => find.descendant(of: find.descendant(of: of, matching: find.byType(CameraPicture)), matching: find.byType(Image));

    await until('the booth', () => show.boothConnected && show.lib.value.screens.isNotEmpty);
    final song = songA();
    await client.request(Request(editPresentation: EditPresentation(id: song.id, ops: [PresentationOp(replace: song)])));
    await client.request(Request(editRundown: EditRundown(id: 'service', replace: Rundown(name: 'Sunday service', segments: [
      Segment(id: 'worship', name: 'Worship', items: [Item(id: 'opening', presentation: PresentationItem(presentationId: song.id, name: song.name))])]))));
    await until('the service', () => show.lib.value.rundown('service') != null);
    await show.selectPlaylist('service');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.comma);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await press(find.text('More connections'));
    await press(find.descendant(of: find.byType(Sheet), matching: find.text('Cameras')));
    await until('the size of the picture', () => find.textContaining('1280 × 720').evaluate().isNotEmpty);
    await until('the picture', () => picture(find.byType(Sheet)).evaluate().isNotEmpty);
    await until('the advice for the other camera', () => find.textContaining('Check the cable').evaluate().isNotEmpty);
    await shot('settings');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump(const Duration(milliseconds: 400));

    // A song card, its background, the group of the cameras.
    await tester.sendKeyEvent(LogicalKeyboardKey.f12);
    await press(find.text(song.name));
    await shot('card');
    await press(find.byType(BackgroundField));
    await press(find.text('Cameras'));
    final tile = find.byWidgetPredicate((w) => w is BackgroundTile && w.name == 'Pulpit');
    await until('the camera in the library', () => picture(tile).evaluate().isNotEmpty);
    await shot('library');
    await press(tile);
    await until('the saved choice', () => find.byType(BackgroundTile).evaluate().isEmpty &&
        show.lib.value.rundown('service')!.writeToJson().contains('camera:front'));
    await shot('chosen');
    await tester.sendKeyEvent(LogicalKeyboardKey.f12);

    // On air: the picture moves on the congregation screen, behind words that stay.
    final screen = show.lib.value.screens.firstWhere((s) => !s.stage && s.name != 'Broadcast').id;
    final reader = await previewReader(client.uri);
    final previews = (await reader.request(Request(setPreviews: SetPreviews(previews: [
      PreviewRequest(screenId: screen, width: 640, height: 360, maxFps: 15)])))).previews.previews;
    final monitor = ShmPreview.open(previews.single);
    addTearDown(monitor.close);
    await client.live(LiveCommand(goSlide: GoSlide(presentationId: song.id, itemId: 'opening', index: 0)));
    var onAir = false;
    for (final timer = Stopwatch()..start(); !onAir && timer.elapsed.inSeconds < 15; await tester.pump(const Duration(milliseconds: 100))) {
      onAir = (await client.request(Request(renderBackground: RenderBackground(session: 'camera', path: 'camera:front', width: 320)))).backgroundPicture.onAir;
    }
    expect(onAir, isTrue);
    await tester.pump(const Duration(seconds: 2));
    final first = monitor.latest()!;
    await tester.pump(const Duration(seconds: 1));
    expect(frameDiff(first, monitor.latest()!), greaterThan(.4), reason: 'a live picture moves');
    await shot('live');

    // The same card with a camera that sends nothing: the words get the automatic background of the song, not black.
    final silent = show.lib.value.rundown('service')!.deepCopy();
    for (final d in silent.segments.single.items.single.presentation.displayOverride.look.directions) { d.scene = 'camera:choir'; }
    await client.request(Request(editRundown: EditRundown(id: 'service', baseRevision: silent.revision, replace: silent)));
    await client.live(LiveCommand(goSlide: GoSlide(presentationId: song.id, itemId: 'opening', index: 1)));
    await tester.pump(const Duration(seconds: 5));
    final automatic = monitor.latest()!;
    var light = 0;
    for (var i = 0; i < automatic.length; i += 4) { if (automatic[i] + automatic[i + 1] + automatic[i + 2] > 24) light++; }
    expect(light / (automatic.length / 4), greaterThan(.3), reason: 'an automatic background, not black');
    // The slides of the operator show the same background, without a sign of the camera behind the words.
    await until('the automatic background on the slides', () => find.byType(CameraPicture).evaluate().isNotEmpty &&
        find.descendant(of: find.byType(CameraPicture), matching: find.byType(Image)).evaluate().isNotEmpty);
    expect(find.descendant(of: find.byType(CameraPicture), matching: find.byType(MpIcon)), findsNothing);
    // The song title names the camera, and leads to its page.
    await until('the camera beside the song title', () => find.text('No picture from Choir').evaluate().isNotEmpty);
    await shot('silent');
    await tester.tap(find.text('No picture from Choir'));
    await until('the page of the cameras', () => find.textContaining('Check the cable').evaluate().isNotEmpty);
  }, skip: noCore != null || Platform.isMacOS, timeout: const Timeout(Duration(minutes: 2)));
}
