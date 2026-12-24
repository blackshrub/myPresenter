// Settings, MIDI and OSC: a pedal shows its keys when they are pressed, and OSC has one port.
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart' hide Element;
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart' hide Align, Image;
import 'package:mypresenter_ui/design/widgets.dart';
import 'package:mypresenter_ui/settings/controllers.dart' show ControllersPanel;
import 'package:mypresenter_ui/settings/fields.dart' show ChoiceMenu;

import 'settings_test.dart' show SetupCore, ctrl, done, settle, setupLoaded, tapIn, type;
import 'support.dart';

/// A 1.89 booth with a foot pedal in the computer.
class ControllerCore extends SetupCore {
  ControllerCore({this.midi = true}) { protocolMinor = 89; info.settings.ensureControllers().oscPort = 9000; }
  final bool midi;
  final devices = ['Foot pedal'];
  String last = '', oscError = '', message = '';
  int count = 0;

  void press(String key) { last = key; count++; }

  @override
  Future<Response> request(Request r, {Duration timeout = const Duration(seconds: 5)}) async {
    if (!r.hasFindControllers()) return super.request(r, timeout: timeout);
    requests.add(r);
    return Response(controllers: ControllerList(midiAvailable: midi, devices: midi ? devices : null, lastInput: last, count: count, oscError: oscError,
      address: '192.0.2.7', lastMessage: message, messageKnown: message.startsWith('/mypresenter/'),
      lastAction: last == 'note:38' && saved.keys.any((k) => k.action == 'slides') ? 'slide/3' : ''));
  }

  ControllerSettings get saved => info.settings.controllers;
}

Finder _in(Finder f) => find.descendant(of: find.byType(ControllersPanel), matching: f);
Finder _button(String name) => _in(find.byWidgetPredicate((w) => w is MpButton && (w.semanticLabel == name || w.label == name)));

Future<void> _open(WidgetTester tester) async {
  await ctrl(tester, LogicalKeyboardKey.comma);
  await settle(tester);
  await tapIn(tester, 'More connections');
  await tapIn(tester, 'MIDI and OSC');
  await settle(tester);
}

Future<void> _choose(WidgetTester tester, Finder menu, String choice) async {
  await tester.ensureVisible(menu.first);
  await tester.pump();
  await tester.tap(menu.first);
  await settle(tester);
  await tester.tap(find.text(choice).last);
  await settle(tester);
}

Finder _menu(String label) => _in(find.byWidgetPredicate((w) => w is ChoiceMenu<String> && w.label == label));

/// Settings, MIDI and OSC: choose a pedal, press a key, choose what it does, and open the port for OSC.
Future<List<Request>> controllerKeys(WidgetTester tester) async {
  window(tester, const Size(1920, 1032));
  final core = ControllerCore()..press('note:1');
  final (show, _) = await setupLoaded(tester, core: core);
  await tester.pumpWidget(app(show));
  await settle(tester);
  await _open(tester);
  expect(core.requests.last.findControllers.learn, isFalse, reason: 'without a device there is nothing to learn');
  await _choose(tester, _menu('MIDI device'), 'Foot pedal');
  expect(core.saved.midiDevice, 'Foot pedal');
  await tester.pump(const Duration(milliseconds: 300));
  expect(core.requests.last.findControllers.learn, isTrue);
  expect(find.text('Note 1'), findsNothing, reason: 'pressed before this page opened');

  core.press('cc:64');
  await tester.pump(const Duration(milliseconds: 300));
  await settle(tester);
  expect(_in(find.text('Sustain pedal (control 64)')), findsOneWidget);
  expect(core.saved.keys, isEmpty, reason: 'a key without an action is not saved');
  await _choose(tester, _menu('What this key does · Sustain pedal (control 64)'), 'Next slide');
  expect(core.saved.keys.single, ControllerKey(input: 'cc:64', action: 'next'));
  core.press('note:36');
  await tester.pump(const Duration(milliseconds: 300));
  await settle(tester);
  await _choose(tester, _menu('What this key does · Note 36'), 'One key for each slide, from slide 1');
  await _choose(tester, _menu('What this key does · Sustain pedal (control 64)'), 'Next Chorus');
  expect([for (final k in core.saved.keys) (k.input, k.action)], [('cc:64', 'section/C'), ('note:36', 'slides')]);

  expect(_in(find.text('Notes 36 to 67')), findsOneWidget);
  // A key inside that row already has its slide.
  core.press('note:38');
  await tester.pump(const Duration(milliseconds: 300));
  await settle(tester);
  expect(_in(find.text('Slide 3')), findsOneWidget);
  expect(core.saved.keys, hasLength(2));

  final on = _in(find.byType(MpSwitch));
  await tester.ensureVisible(on);
  await tester.pump();
  await tester.tap(on);
  await settle(tester);
  expect((core.saved.osc, core.saved.oscPort), (true, 9000));
  await type(tester, 'UDP port', '9100');
  await settle(tester);
  expect(core.saved.oscPort, 9100);
  await type(tester, 'UDP port', '80');
  await settle(tester);
  expect(core.saved.oscPort, 9100, reason: 'a port that the system keeps');
  await type(tester, 'UDP port', '9100');
  await settle(tester);
  expect(_in(find.text('192.0.2.7')), findsOneWidget);
  for (final (message, shown) in [('/next', 'myPresenter does not know the last message: /next'), ('/mypresenter/next', '/mypresenter/next (Next slide)')]) {
    core.message = message;
    await tester.pump(const Duration(milliseconds: 300));
    await settle(tester);
    expect(_in(find.text(shown)), findsOneWidget);
  }
  for (final value in [false, true]) {
    await tester.ensureVisible(on);
    await tester.pump();
    await tester.tap(on);
    await settle(tester);
    expect((core.saved.osc, core.saved.oscPort), (value, 9100), reason: 'the port stays');
  }

  // Closed: the keys work again at once. Open again: everything is there.
  await tester.sendKeyEvent(LogicalKeyboardKey.escape);
  await tester.pump(const Duration(seconds: 1));
  expect(find.byType(ControllersPanel), findsNothing);
  expect(core.requests.lastWhere((r) => r.hasFindControllers()).findControllers.learn, isFalse);
  int asked() => core.requests.where((r) => r.hasFindControllers()).length;
  final before = asked();
  await tester.pump(const Duration(seconds: 5));
  expect(asked(), before, reason: 'a closed page asks for nothing');
  await _open(tester);
  expect(_in(find.text('Next Chorus')), findsOneWidget);
  await tester.ensureVisible(_button('Remove this action · Sustain pedal (control 64)'));
  await tester.tap(_button('Remove this action · Sustain pedal (control 64)'));
  await settle(tester);
  expect(core.saved.keys.single.input, 'note:36');
  final sent = [...core.requests];
  await done(tester);
  return sent;
}

void main() {
  setUpAll(loadFonts);

  testWidgets('Settings: connections that few churches use stand behind one row', (tester) async {
    window(tester, const Size(1920, 1032));
    final (show, _) = await setupLoaded(tester, core: ControllerCore());
    await tester.pumpWidget(app(show));
    await settle(tester);
    await ctrl(tester, LogicalKeyboardKey.comma);
    await settle(tester);
    final rare = [find.text('MIDI and OSC'), find.text('Local API')];
    for (final open in [false, true, false]) {
      for (final page in rare) { expect(page, open ? findsOneWidget : findsNothing); }
      await tapIn(tester, 'More connections');
      await settle(tester);
    }
    await tapIn(tester, 'MIDI and OSC');
    await settle(tester);
    expect(find.byType(ControllersPanel), findsOneWidget);
    await done(tester);
  });

  testWidgets('MIDI and OSC: a pedal gets its keys by pressing them, and OSC a port', (tester) async {
    final sent = await controllerKeys(tester);
    expect(sent.where((r) => r.hasSetSettings()), isNotEmpty);
  });

  testWidgets('MIDI and OSC: the page says what is missing', (tester) async {
    window(tester, const Size(1920, 1032));
    final core = ControllerCore()..devices.clear()..oscError = 'in use';
    core.info.settings.controllers.osc = true;
    final (show, _) = await setupLoaded(tester, core: core);
    await tester.pumpWidget(app(show));
    await settle(tester);
    await _open(tester);
    expect(find.textContaining('No MIDI device found'), findsOneWidget);
    expect(find.textContaining('Another program on this computer uses this port'), findsOneWidget);
    core.devices.add('Foot pedal');
    await tester.pump(const Duration(seconds: 2));
    await settle(tester);
    await _choose(tester, _menu('MIDI device'), 'Foot pedal');
    core.devices.clear();
    await tester.pump(const Duration(milliseconds: 300));
    await settle(tester);
    expect(find.textContaining('This device is not connected'), findsOneWidget);
    expect(core.saved.midiDevice, 'Foot pedal', reason: 'it works again after the cable is back');
    await done(tester);
  });

  testWidgets('MIDI and OSC: an older booth has no such page', (tester) async {
    window(tester, const Size(1920, 1032));
    final (show, _) = await setupLoaded(tester, core: ControllerCore()..protocolMinor = 88);
    await tester.pumpWidget(app(show));
    await settle(tester);
    await ctrl(tester, LogicalKeyboardKey.comma);
    await settle(tester);
    expect(find.text('MIDI and OSC'), findsNothing);
    await done(tester);
  });
}
