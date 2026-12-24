// Settings, Cameras: what the booth finds, one press to add it, and after that a background like any other.
import 'dart:convert';

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart' hide Element;
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/client.dart' show CoreError;
import 'package:mypresenter_ui/api/pb/api.pb.dart' hide Align, Image;
import 'package:mypresenter_ui/backgrounds/browser.dart' show BackgroundBrowser, BackgroundTile;
import 'package:mypresenter_ui/backgrounds/camera.dart' show CameraPicture;
import 'package:mypresenter_ui/design/icons.dart' show MpIcons;
import 'package:mypresenter_ui/design/theme.dart' show MpColor, MpTheme;
import 'package:mypresenter_ui/design/widgets.dart' show MpButton;
import 'package:mypresenter_ui/l10n/strings.dart' show S;
import 'package:mypresenter_ui/settings/cameras.dart' show CamerasPanel, cameraName, cameraRate;
import 'package:mypresenter_ui/settings/setup.dart' show SetupController;

import 'settings_test.dart' show SetupCore, ctrl, done, settle, setupLoaded, tapIn, type;
import 'support.dart';

final _png = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==');
const _ndi = 'ndi:BOOTH-PC (Camera 1)', _usb = 'device:USB Video';

/// A 1.88 booth with an NDI source on the network and a capture stick in the computer.
class CameraCore extends SetupCore {
  CameraCore({this.ndi = true}) { protocolMinor = 88; info.settings.ensureCameras(); }
  final bool ndi;
  final found = [FoundCamera(source: _ndi, name: 'BOOTH-PC (Camera 1)', ndi: true), FoundCamera(source: _usb, name: 'USB Video')];
  final silent = <String>{};
  bool onAir = false;

  @override
  Future<Response> request(Request r, {Duration timeout = const Duration(seconds: 5)}) async {
    final list = info.settings.cameras.list;
    if (r.hasFindCameras()) {
      requests.add(r);
      return Response(cameras: CameraList(found: found, ndiAvailable: ndi, states: [
        for (final c in list) if (!silent.contains(c.source)) CameraState(id: c.id, width: 1920, height: 1080, fps: 29.97)]));
    }
    if (r.hasRenderBackground()) {
      requests.add(r);
      final camera = list.where((c) => 'camera:${c.id}' == r.renderBackground.path).firstOrNull;
      if (camera == null) throw CoreError(ErrorCode.ERROR_CODE_NOT_FOUND, 'no camera');
      return Response(backgroundPicture: silent.contains(camera.source) ? BackgroundPicture(pending: true, onAir: onAir) : BackgroundPicture(jpeg: _png, onAir: onAir));
    }
    if (r.hasGetLooks()) {
      return Response(looks: looks.deepCopy()..backgrounds.addAll([for (final c in list) BackgroundChoice(path: 'camera:${c.id}', name: c.name)]));
    }
    final answer = await super.request(r, timeout: timeout);
    // The core gives a new camera its id.
    if (r.hasSetSettings()) for (final c in info.settings.cameras.list) { if (c.id.isEmpty) c.id = 'id${c.source.length}'; }
    return answer;
  }

  List<Camera> get saved => info.settings.cameras.list;
}

Finder _button(String name) => find.descendant(of: find.byType(CamerasPanel),
  matching: find.byWidgetPredicate((w) => w is MpButton && (w.semanticLabel == name || w.label == name)));

Future<void> _press(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f.first);
  await tester.pump();
  await tester.tap(f.first);
  await settle(tester);
}

Future<void> _open(WidgetTester tester) async {
  await ctrl(tester, LogicalKeyboardKey.comma);
  await settle(tester);
  await tapIn(tester, 'More connections');
  await tapIn(tester, 'Cameras');
  await settle(tester);
}

/// Settings, Cameras: add what was found, name it, give it another source, and remove it.
Future<List<Request>> cameraBehindLyrics(WidgetTester tester) async {
  window(tester, const Size(1920, 1032));
  final core = CameraCore();
  final (show, _) = await setupLoaded(tester, core: core);
  await tester.pumpWidget(app(show));
  await settle(tester);
  await _open(tester);
  await _press(tester, _button('Add · BOOTH-PC (Camera 1)'));
  expect(core.saved.single.source, _ndi);
  expect(core.saved.single.name, 'Camera 1', reason: 'the name people know, without the computer');
  expect(_button('Add · BOOTH-PC (Camera 1)'), findsNothing, reason: 'it is in the list above now');
  expect(find.text('Picture received · 1920 × 1080 · 30 frames per second'), findsOneWidget);
  final id = core.saved.single.id;

  await type(tester, 'Name of the camera', 'Pulpit');
  await settle(tester);
  expect(core.saved.single.name, 'Pulpit');
  await _press(tester, find.descendant(of: find.byType(CamerasPanel), matching: find.text('BOOTH-PC (Camera 1)')));
  await tester.tap(find.text('USB Video').first); // in the menu, not the row below it
  await settle(tester);
  expect((core.saved.single.id, core.saved.single.source), (id, _usb), reason: 'songs keep this camera');

  // Closed and open again: the saved camera is there.
  await tester.sendKeyEvent(LogicalKeyboardKey.escape);
  await tester.pump(const Duration(seconds: 1));
  await _open(tester);
  expect(find.descendant(of: find.byType(CamerasPanel), matching: find.byType(CameraPicture)), findsOneWidget);

  // On the screens now: a question first, and Cancel keeps it.
  core.onAir = true;
  await tester.pump(const Duration(seconds: 1));
  await settle(tester);
  await _press(tester, _button('Remove camera · Pulpit'));
  expect(find.text('Remove the camera Pulpit?'), findsOneWidget);
  await tester.tap(find.text('Cancel').last);
  await settle(tester);
  expect(core.saved, hasLength(1));
  await _press(tester, _button('Remove camera · Pulpit'));
  await tester.tap(find.text('Remove camera').last);
  await settle(tester);
  expect(core.saved, isEmpty);
  final sent = [...core.requests];
  await done(tester);
  return sent;
}

void main() {
  setUpAll(loadFonts);

  testWidgets('Cameras: add, name, change the source and remove', (tester) async {
    final sent = await cameraBehindLyrics(tester);
    expect(sent.where((r) => r.hasFindCameras()), isNotEmpty);
    expect(sent.where((r) => r.hasSetSettings()), hasLength(4));
  });

  testWidgets('Cameras: an empty page says what to do, and a camera that starts appears by itself', (tester) async {
    window(tester, const Size(1920, 1032));
    final core = CameraCore(ndi: false);
    final late = [...core.found];
    core.found.clear();
    final (show, _) = await setupLoaded(tester, core: core);
    await tester.pumpWidget(app(show));
    await settle(tester);
    await _open(tester);
    expect(find.textContaining('No camera found'), findsOneWidget);
    expect(find.textContaining('install NDI Tools'), findsOneWidget);
    core.found.add(late.last);
    await tester.pump(const Duration(seconds: 2));
    await settle(tester);
    expect(_button('Add · USB Video'), findsOneWidget);
    await _press(tester, _button('Add · USB Video'));
    core.silent.add(_usb);
    await tester.pump(const Duration(seconds: 2));
    await settle(tester);
    expect(find.textContaining('Check the cable'), findsNothing, reason: 'a camera may take a moment');
    for (var i = 0; i < 3; i++) { await tester.pump(const Duration(seconds: 2)); }
    await settle(tester);
    expect(find.textContaining('Check the cable'), findsOneWidget);
    await done(tester);
    final asked = core.requests.length;
    await tester.pump(const Duration(seconds: 10));
    expect(core.requests, hasLength(asked), reason: 'a closed page asks for nothing');
  });

  testWidgets('Cameras: an older booth has no such page', (tester) async {
    window(tester, const Size(1920, 1032));
    final core = CameraCore()..protocolMinor = 87;
    final (show, _) = await setupLoaded(tester, core: core);
    await tester.pumpWidget(app(show));
    await settle(tester);
    await ctrl(tester, LogicalKeyboardKey.comma);
    await settle(tester);
    expect(find.text('Cameras'), findsNothing);
    await done(tester);
  });

  testWidgets('Background library: cameras are a group of their own, to choose and not to edit', (tester) async {
    window(tester, const Size(1920, 1032));
    final core = CameraCore();
    core.info.settings.cameras.list.add(Camera(id: 'a1', name: 'Pulpit', source: _ndi));
    final (show, _) = await setupLoaded(tester, core: core);
    final setup = SetupController(show);
    await tester.runAsync(setup.load);
    await setup.loadLooks();
    String? got;
    await tester.pumpWidget(WidgetsApp(color: MpColor.bgBase, locale: const Locale('en'), supportedLocales: S.supportedLocales,
      localizationsDelegates: const [S.delegate, GlobalWidgetsLocalizations.delegate],
      builder: (_, _) => MpTheme(textScale: 1, reducedMotion: true, highContrast: false, child: Overlay(initialEntries: [OverlayEntry(builder: (_) =>
        BackgroundBrowser(setup: setup, title: 'Background', onSelect: (v) => got = v, onClose: () {}))]))));
    await settle(tester);
    await tester.tap(find.text('Cameras').first);
    await settle(tester);
    final tile = find.byWidgetPredicate((w) => w is BackgroundTile && w.name == 'Pulpit');
    expect(find.descendant(of: tile, matching: find.byType(CameraPicture)), findsOneWidget);
    await tester.tap(tile);
    await settle(tester);
    expect(find.byWidgetPredicate((w) => w is MpButton && (w.icon == MpIcons.trash || w.icon == MpIcons.play || w.icon == MpIcons.pause)), findsNothing);
    expect(got, 'camera:a1');

    // One press from the group to the page that adds, names and removes them.
    String? page;
    setup.openSettings = (v) => page = v;
    await tester.enterText(find.byType(EditableText).first, 'Pulpit');
    await settle(tester);
    await tester.enterText(find.byType(EditableText).first, '');
    await settle(tester);
    await tester.tap(find.text('Cameras').first);
    await settle(tester);
    await tester.tap(find.text('Manage cameras'));
    expect(page, 'cameras');
    await done(tester);
  });

  test('The frame rate of a camera stays still while it is measured', () {
    expect([for (final fps in [28.97, 29.97, 31.0, 23.98, 25.1, 59.94, 48.9, 15.2]) cameraRate(fps)], [30, 30, 30, 24, 25, 60, 50, 15]);
  });

  test('A camera gets the name people know', () {
    expect(cameraName(FoundCamera(name: 'BOOTH-PC (Camera 1)', ndi: true)), 'Camera 1');
    expect(cameraName(FoundCamera(name: 'Cam Link 4K (USB)')), 'Cam Link 4K (USB)');
  });
}
