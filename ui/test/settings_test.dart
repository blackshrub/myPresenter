// Settings, the first run and the Screens workspace against a fake core that answers the setup API the
// way the real one does (the real one: test/integration/settings_test.dart). Golden images are Linux
// renders like test/golden_test.dart's; regenerate with
//   flutter test --update-goldens test/settings_test.dart
// and review the diff.
import 'dart:async';
import 'dart:io';

import 'package:fixnum/fixnum.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide Action, Element;
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/client.dart' show CoreError;
import 'package:mypresenter_ui/api/pb/api.pb.dart' hide Align;
import 'package:mypresenter_ui/design/theme.dart';
import 'package:mypresenter_ui/design/dialog.dart' show confirm;
import 'package:mypresenter_ui/design/widgets.dart' show MpButton, Pressable;
import 'package:mypresenter_ui/firstrun/first_run.dart';
import 'package:mypresenter_ui/l10n/strings.dart';
import 'package:mypresenter_ui/platform/backup.dart';
import 'package:mypresenter_ui/screens/screens_screen.dart';
import 'package:mypresenter_ui/settings/fields.dart';
import 'package:mypresenter_ui/settings/settings_sheet.dart' show SettingsSheet, deviceChoices, deviceFor, chooseDevice;
import 'package:mypresenter_ui/settings/setup.dart';
import 'package:mypresenter_ui/show/chrome.dart' show clockNow, Mode, ModeTabs, UpdateIcon;
import 'package:mypresenter_ui/state/show.dart';
import 'package:mypresenter_ui/state/slides.dart' show jumpLettersOn;

import 'support.dart';

const _stage = 'st';

SetupInfo setupInfo({bool firstRun = false}) => SetupInfo(
  settings: Settings(
    api: ApiSettings(listen: '127.0.0.1:4710', token: 'ABCD-EFGH-JKLM-NPQR-STUV'),
    audio: AudioSettings(output: 'Radial', channels: [1, 2], delayMs: 100, gainDb: 0),
    backup: BackupSettings(keep: 30),
    auto: AutoSettings(on: true),
    operator: OperatorSettings(language: 'en', jumpLetters: true),
    firstRun: firstRun,
    frameRate: '29.97',
  ),
  listening: '127.0.0.1:4710',
  backups: [
    BackupFile(path: r'D:\mypresenter\backups\library-20261210-170000Z.db', bytes: Int64(41000000), timeMs: Int64(1797008400000)),
    BackupFile(path: r'D:\mypresenter\backups\library-20261209-170000Z.db', bytes: Int64(40900000), timeMs: Int64(1796922000000)),
  ],
  audioDevices: [
    AudioDeviceInfo(id: 'r', name: 'Radial USB Pro (2 out)', channels: 2),
    AudioDeviceInfo(id: 'k', name: 'Speakers (Realtek)', channels: 8, isDefault: true),
  ],
  displays: [
    DisplayInfo(id: r'\\?\DISPLAY#LG', name: 'LG FULL HD', width: 1920, height: 1080, primary: true),
    DisplayInfo(id: r'\\?\DISPLAY#DP', name: 'Generic PnP Monitor', x: 1920, width: 1920, height: 1080),
    DisplayInfo(id: r'\\?\DISPLAY#DVI', name: 'Generic PnP Monitor', x: 3840, width: 1024, height: 768),
  ],
  ndiAvailable: true,
  helpKey: true,
  autoLearned: [
    KindChoice(kind: ContentKind.CONTENT_KIND_FULL_PICTURE, name: 'Khotbah'),
    KindChoice(kind: ContentKind.CONTENT_KIND_LYRICS, name: 'Lirik'),
    KindChoice(kind: ContentKind.CONTENT_KIND_SCRIPTURE, name: 'Ayat'),
    KindChoice(kind: ContentKind.CONTENT_KIND_FULL_PICTURE, screenId: _stage, name: 'Slide'),
    KindChoice(kind: ContentKind.CONTENT_KIND_LYRICS, screenId: _stage, name: 'Lirik'),
  ],
  propresenter: r'C:\Users\Operator\Documents\ProPresenter',
  propresenterPresentations: 1340,
  screensInUse: [
    OutputScreen(id: 'scr', name: 'Screen', output: 'ndi:VMix', width: 1920, height: 1080, fps: 30000 / 1001, alpha: true, premultipliedAlpha: true),
    OutputScreen(id: 'bc', name: 'Broadcast', output: 'ndi:Broadcast', width: 1920, height: 1080, fps: 30000 / 1001, alpha: true, premultipliedAlpha: true),
    OutputScreen(id: 'bg', name: 'BG Only', output: 'ndi:BG Only', width: 1920, height: 1080, fps: 60000 / 1001),
    OutputScreen(id: _stage, name: 'Stage Screen', stage: true, output: r'display:\\?\DISPLAY#DVI', width: 1024, height: 768, fps: 60, stageLayout: 'Lirik'),
  ],
);

LookList lookList() => LookList(
  looks: [
    LookInfo(
      id: 'lirik',
      name: 'Lirik',
      screens: [
        ScreenLookInfo(screenId: 'scr', foreground: true, props: true, messages: true),
        ScreenLookInfo(screenId: 'bc', foreground: true, themed: true),
        ScreenLookInfo(screenId: 'bg', background: true, props: true),
      ],
    ),
    LookInfo(id: 'ayat', name: 'Ayat', screens: [ScreenLookInfo(screenId: 'scr', foreground: true, background: true)]),
    LookInfo(id: 'khotbah', name: 'Khotbah', screens: [ScreenLookInfo(screenId: 'scr', foreground: true, background: true)]),
  ],
  backgrounds: [
    BackgroundChoice(path: 'latar:malam-natal', name: 'Malam Natal kita'),
    BackgroundChoice(path: 'latar:biru-tenang', name: 'Calm Blue'),
    BackgroundChoice(path: 'latar:fajar-hangat', name: 'Warm Dawn'),
  ],
  stageLayouts: [
    for (final n in ['Multiview', 'Full', 'Slide', 'Lirik']) StageLayoutInfo(id: n.toLowerCase(), name: n, size: [1920, 1080]),
  ],
);

/// Answers the setup API: GetSetup, SetSettings (keeps what it is sent), NewToken, the looks.
class SetupCore extends FakeCore {
  SetupCore({bool firstRun = false}) : info = setupInfo(firstRun: firstRun);
  SetupInfo info;
  bool rejectSave = false;
  Completer<void>? holdSave;
  Completer<Response>? libraryReply;
  Completer<Response>? displayReply;
  Completer<Response>? toneReply;
  BoothAccess access = BoothAccess(accessId: 'ABCD1234', passcode: '458127', name: 'Auditorium', enabled: true);
  LookList looks = lookList();
  final requests = <Request>[];

  @override
  Future<Response> request(Request r, {Duration timeout = const Duration(seconds: 5)}) async {
    requests.add(r);
    if (r.hasGetSetup() && displayReply != null) return displayReply!.future;
    if (r.hasGetSetup()) return Response(setup: info);
    if (r.hasGetBoothAccess()) return Response(boothAccess: access);
    if (r.hasSetBoothAccess()) {
      final change = r.setBoothAccess;
      access = access.deepCopy();
      if (change.hasEnabled()) access.enabled = change.enabled;
      if (change.hasDisconnectDevice()) access.devices.removeWhere((d) => d.id == change.disconnectDevice);
      return Response(boothAccess: access);
    }
    if (r.hasSetSettings()) {
      if (rejectSave) throw CoreError(ErrorCode.ERROR_CODE_REJECTED, 'Write failed');
      final saved = info = info.deepCopy()..settings = r.setSettings.settings;
      final hold = holdSave;
      holdSave = null;
      if (hold != null) await hold.future;
      return Response(setup: saved);
    }
    if (r.hasNewToken()) {
      info = info.deepCopy()..settings.api.token = 'WXYZ-2345-6789-ABCD-EFGH';
      return Response(setup: info);
    }
    if (r.hasGetLooks()) return Response(looks: looks);
    if (r.hasEditLook()) {
      looks = looks.deepCopy();
      final i = looks.looks.indexWhere((l) => l.id == r.editLook.look.id);
      looks.looks[i] = r.editLook.look;
      return Response(done: Done());
    }
    if (r.hasImportPropresenter() || r.hasRestoreBackup()) {
      if (libraryReply case final reply?) return reply.future;
      return Response(importReport: ImportReport(presentations: 1340));
    }
    if (r.hasPlayTestTone() && toneReply != null) return toneReply!.future;
    if (r.hasPlayTestTone() || r.hasIdentifyDisplays() || r.hasRenameLook() || r.hasRenameStageLayout()) return Response(done: Done());
    return super.request(r, timeout: timeout);
  }

  List<T> asked<T>(T? Function(Request) pick) => [for (final r in requests) ?pick(r)];
}

Future<(ShowController, SetupCore)> setupLoaded(WidgetTester tester, {bool firstRun = false, SetupCore? core}) async {
  core ??= SetupCore(firstRun: firstRun);
  final show = ShowController(core)..onSnapshot(snapshot());
  await tester.pump();
  return (show, core);
}

Future<void> settle(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pump(const Duration(milliseconds: 250));
}

Future<void> done(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 10));
}

/// Sends an output to an SDI card as key and fill, and reads what the page says about the card.
Future<List<Request>> sdiOutput(WidgetTester tester) async {
  window(tester, const Size(1920, 1032));
  final (show, core) = await setupLoaded(tester);
  core.protocolMinor = 89;
  await tester.pumpWidget(app(show));
  await settle(tester);
  Future<void> openOutput() async {
    await tester.tap(find.text('Outputs').first);
    await settle(tester);
    await tapIn(tester, 'Broadcast', within: ScreensScreen);
    await settle(tester);
  }
  await tester.sendKeyEvent(LogicalKeyboardKey.f12);
  await settle(tester);
  await openOutput();
  await tapIn(tester, 'NDI', within: ScreensScreen);
  await settle(tester);
  expect(find.textContaining('SDI'), findsNothing, reason: 'a church without a card sees nothing of it');
  await tester.sendKeyEvent(LogicalKeyboardKey.escape);
  await settle(tester);

  // the driver finds two cards
  core.info = core.info.deepCopy()..sdiCards.addAll([
    SdiCard(id: '1a2b3c4d', name: 'UltraStudio 4K Mini', keyAndFill: true), SdiCard(id: '81:0', name: 'DeckLink Mini Monitor'),
  ]);
  show.onEvent(Event(health: HealthReport(checkedMs: Int64(1), booth: BoothHealth())));
  show.onEvent(Event(health: HealthReport(checkedMs: Int64(2), booth: BoothHealth(displays: [DisplayLink(screenId: _stage)]))));
  await settle(tester);
  Future<void> choose(String now, String next) async {
    await tapIn(tester, now, within: ScreensScreen);
    await settle(tester);
    await tester.tap(find.text(next).last);
    await settle(tester);
  }
  await choose('NDI', 'SDI · DeckLink Mini Monitor');
  await tapIn(tester, 'Off', within: ScreensScreen);
  await settle(tester);
  expect(find.text('Key and fill'), findsNothing, reason: 'this card has one connector');
  await tester.sendKeyEvent(LogicalKeyboardKey.escape);
  await settle(tester);
  await choose('SDI · DeckLink Mini Monitor', 'SDI · UltraStudio 4K Mini');
  await choose('Off', 'Key and fill');
  expect(find.textContaining('Pre Multiplied Key'), findsOneWidget);
  await tapIn(tester, 'Apply', within: ScreensScreen);
  await settle(tester);
  final sent = core.requests.where((r) => r.hasSetSettings()).toList();

  var at = 2;
  Future<void> report(DisplayLink link) async {
    show.onEvent(Event(health: HealthReport(score: 100, checkedMs: Int64(++at), level: HealthLevel.HEALTH_LEVEL_OK,
      booth: BoothHealth(displays: [link..screenId = 'bc']))));
    await settle(tester);
  }
  await report(DisplayLink(width: 1920, height: 1080, signal: '1080p29.97'));
  expect(find.text('SDI signal: 1080p29.97'), findsOneWidget);
  if (Platform.isLinux) await expectLater(find.byType(Overlay).first, matchesGoldenFile('goldens/outputs_sdi.png'));
  await report(DisplayLink(sdiProblem: SdiProblem.SDI_PROBLEM_IN_USE));
  expect(find.text('Another program uses this card. Close that program.'), findsOneWidget);
  await done(tester);
  return sent;
}

/// Outputs, a monitor output, Advanced settings, For a video switcher: each choice once, with Apply.
Future<List<Request>> switcherColour(WidgetTester tester) async {
  window(tester, const Size(1920, 1032));
  final (show, core) = await setupLoaded(tester);
  core.protocolMinor = 26;
  core.info.screensInUse.firstWhere((o) => o.id == 'bc')
    ..output = 'display:hdmi'
    ..alpha = false;
  await tester.pumpWidget(app(show));
  await settle(tester);
  await tester.sendKeyEvent(LogicalKeyboardKey.f12);
  await settle(tester);
  await tester.tap(find.text('Outputs').first);
  await settle(tester);
  await tapIn(tester, 'Broadcast', within: ScreensScreen);
  await settle(tester);
  expect(find.text('For a video switcher').hitTestable(), findsNothing, reason: 'most churches never need it');
  await tapIn(tester, 'Advanced settings', within: ScreensScreen);
  await settle(tester);
  var now = 'Off';
  for (final next in ['Lyrics on black', 'Lyrics on green', 'Off']) {
    await tapIn(tester, now, within: ScreensScreen);
    await settle(tester);
    await tester.tap(find.text(next).last);
    await settle(tester);
    expect(find.textContaining('Backgrounds do not show on this output'), next == 'Off' ? findsNothing : findsOneWidget);
    await tapIn(tester, 'Apply', within: ScreensScreen);
    await settle(tester);
    now = next;
  }
  final sent = core.requests.where((r) => r.hasSetSettings()).toList();
  await done(tester);
  return sent;
}

Future<void> ctrl(WidgetTester tester, LogicalKeyboardKey k) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(k);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pump();
}

Future<void> type(WidgetTester tester, String field, String text) async {
  await tester.tap(find.bySemanticsLabel(field).last);
  await tester.pump();
  await tester.enterText(find.descendant(of: find.bySemanticsLabel(field).last, matching: find.byType(EditableText)), text);
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pump();
}

/// [text] inside the open sheet (the workspace behind it has the same words), scrolled into view.
Future<void> tapIn(WidgetTester tester, String text, {Type within = Sheet}) async {
  final f = find.descendant(of: find.byType(within), matching: find.text(text)).first;
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await tester.pump();
}

void main() {
  final linux = Platform.isLinux;
  setUpAll(loadFonts);
  setUp(() => clockNow = () => DateTime(2026, 12, 13, 7, 30, 15));
  tearDown(() => jumpLettersOn = true);

  testWidgets('a slow setup read cannot revert a saved value or reopen first run', (tester) async {
    final (show, core) = await setupLoaded(tester);
    final setup = SetupController(show);
    addTearDown(setup.dispose);
    await tester.pump();
    final old = setup.info.value!.deepCopy()..settings.firstRun = true;
    final slow = Completer<Response>();
    core.displayReply = slow;
    final read = setup.load();
    core.displayReply = null;
    expect(await setup.save((s) => s.audio.gainDb = -13), isTrue);
    slow.complete(Response(setup: old));
    await read;
    expect(setup.settings.audio.gainDb, -13);
    expect(setup.firstRun.value, isFalse);
  });

  testWidgets('queued changes recheck Live and never write the previous process configuration', (tester) async {
    final (show, core) = await setupLoaded(tester);
    final setup = SetupController(show);
    addTearDown(setup.dispose);
    await tester.pump();
    final hold = core.holdSave = Completer<void>();
    final first = setup.save((s) => s.operator.clickCues = true);
    await tester.pump();
    final idleOnly = setup.save((s) => s.audio.ndi = true, ifLive: 'Locked');
    show.onTelemetry(telemetry(slide: 1, item: 1));
    hold.complete();
    expect(await first, isTrue);
    expect(await idleOnly, isFalse);
    expect(setup.error.value, 'Locked');
    expect(core.info.settings.audio.ndi, isFalse);

    final held = core.holdSave = Completer<void>();
    final earlier = setup.save((s) => s.operator.jumpLetters = false);
    await tester.pump();
    final queued = setup.save((s) => s.operator.clickCues = false);
    final slow = core.displayReply = Completer<Response>();
    final read = setup.load();
    show.librarySession.value = 'new process';
    held.complete();
    slow.complete(Response(setup: setupInfo(firstRun: true)));
    await read;
    expect(await earlier, isFalse);
    expect(await queued, isFalse);
    expect(setup.info.value, isNull);
    expect(setup.firstRun.value, isFalse);
    expect(await setup.save((s) => s.operator.clickCues = true), isFalse);
    expect(core.requests.where((r) => r.hasSetSettings()), hasLength(2));

    core.displayReply = null;
    core.info = setupInfo()..settings.frameRate = '25';
    await setup.load();
    expect(await setup.save((s) => s.operator.clickCues = true), isTrue);
    expect(core.info.settings.frameRate, '25');
    expect(setup.error.value, isNull);
  });

  test('protected operator display cannot become an output, even with a stale assignment', () {
    final monitors = [
      DisplayInfo(primary: true, width: 3456, height: 2234),
      DisplayInfo(id: 'projector', width: 1920, height: 1080),
    ];
    final outputs = outputsFor(monitors, {'': Role.audience, 'projector': Role.stage}, [], 60);
    expect(outputs.single.output, 'display:projector');
    expect(outputs.single.stage, isTrue);
  });

  test('audio choices distinguish identical names, keep the device ID, and reject an ambiguous old name', () {
    final devices = [
      for (final id in ['a-123456', 'b-123456']) AudioDeviceInfo(name: 'USB Mixer', id: id, channels: 2),
    ];
    final choices = deviceChoices(devices).toList();
    expect(choices[0].$2, isNot(choices[1].$2));
    expect(deviceFor(devices, 'USB Mixer'), isNull);
    final audio = AudioSettings(channels: [3, 4]);
    chooseDevice(audio, devices, choices.last.$1);
    expect(audio.output, devices.last.id);
    expect(audio.channels, [1, 2]);
    expect(deviceFor(devices, audio.output), same(devices.last));
    expect(deviceFor([devices.first], audio.output), isNull);
    expect(deviceFor([AudioDeviceInfo(id: '{left}', name: 'Mixer {right}')], '{right}'), isNull);
  });

  test('Switching back from mono restores both channels and keeps valid stereo pairs', () {
    final devices = [
      AudioDeviceInfo(id: 'mono', channels: 1),
      AudioDeviceInfo(id: 'stereo', channels: 2, isDefault: true),
      AudioDeviceInfo(id: 'mixer', channels: 8),
    ];
    final audio = AudioSettings(output: 'mixer', channels: [3, 4]);
    chooseDevice(audio, devices, 'mixer');
    expect(audio.channels, [3, 4]);
    for (final target in ['stereo', 'mixer', 'default']) {
      chooseDevice(audio, devices, 'mono');
      expect(audio.channels, [1]);
      chooseDevice(audio, devices, target);
      expect(audio.channels, [1, 2]);
    }
  });

  testWidgets('A monitor refresh changes only displays and ignores a late enumeration', (tester) async {
    final (show, core) = await setupLoaded(tester);
    final setup = SetupController(show);
    addTearDown(setup.dispose);
    await tester.pump();
    final original = setup.info.value!;
    final slow = Completer<Response>();
    core.displayReply = slow;
    final first = setup.refreshDisplays();
    core.displayReply = null;
    core.info = original.deepCopy()
      ..settings.frameRate = '25'
      ..screensInUse.clear()
      ..displays.removeLast();
    await setup.refreshDisplays();
    final current = setup.info.value!;
    expect(current.displays, hasLength(2));
    expect(current.settings, original.settings);
    expect(current.screensInUse, original.screensInUse);
    slow.complete(Response(setup: original));
    await first;
    expect(setup.info.value, same(current));
    expect(core.requests.where((r) => r.hasSetSettings()), isEmpty);
  });

  testWidgets('Startup offers a verified update once after checking and Escape keeps the booth open', (tester) async {
    window(tester, const Size(1366, 768));
    final core = SetupCore();
    core.info.update = UpdateState(version: '0.4.5', checking: true);
    final show = ShowController(core, onUpdateAccepted: () async {})..onSnapshot(snapshot());
    show.onTelemetry(telemetry(look: null));
    await tester.pumpWidget(app(show));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.bySemanticsLabel('Updates · Checking for updates…'), findsOneWidget);
    expect(find.text('Restart to update?'), findsNothing);
    core.info = setupInfo()..update = UpdateState(version: '0.4.5', ready: '0.4.6');
    show.onTelemetry(telemetry(look: null)..updateReady = '0.4.6');
    await tester.pumpAndSettle();
    expect(find.text('Restart to update?'), findsOneWidget);
    expect(find.textContaining('0.4.6'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    show.onTelemetry(telemetry(look: null)..updateReady = '0.4.6');
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('Restart to update?'), findsNothing);
    expect(find.byType(UpdateIcon), findsOneWidget);
    expect(core.requests.where((r) => r.hasApplyUpdate() || r.hasCheckForUpdates()), isEmpty);
    await done(tester);
  });

  testWidgets('A booth with transfer telemetry shows progress without polling setup or offering early', (tester) async {
    window(tester, const Size(1600, 900));
    final core = SetupCore()..protocolMinor = 70;
    core.info.update = UpdateState(version: '0.4.6', checking: true);
    final show = ShowController(core, onUpdateAccepted: () async {})..onSnapshot(snapshot());
    show.onTelemetry(telemetry(look: null)..updateChecking = true..updateDownloadPercent = 35);
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    final reads = core.requests.where((r) => r.hasGetSetup());
    final initial = reads.length;
    expect(find.bySemanticsLabel('Updates · Downloading 35%'), findsOneWidget);
    await tester.pump(const Duration(seconds: 17));
    expect(reads, hasLength(initial));
    show.onTelemetry(telemetry(look: null)..updateChecking = true..updateDownloadPercent = 100);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Updates · Verifying update…'), findsOneWidget);
    expect(find.byType(UpdateIcon), findsNothing);
    expect(find.text('Restart to update?'), findsNothing);
    core.info = setupInfo()..update = UpdateState(version: '0.4.6', ready: '0.4.7');
    show.onTelemetry(telemetry(look: null)..updateChecking = false..updateReady = '0.4.7');
    await tester.pumpAndSettle();
    expect(find.text('Restart to update?'), findsOneWidget);
    await tester.tap(find.text('Keep running'));
    await tester.pumpAndSettle();
    expect(reads, hasLength(initial + 1));
    expect(core.requests.where((r) => r.hasApplyUpdate()), isEmpty);
    await done(tester);
  });

  testWidgets('Idle-only changes wait for End Live even on a cleared screen', (tester) async {
    final (show, core) = await setupLoaded(tester);
    final setup = SetupController(show);
    addTearDown(setup.dispose);
    await tester.pump();
    show.onTelemetry(telemetry(look: null)..segment = SegmentState(runStarted: 0));
    expect(await setup.save((s) => s.audio.ndi = true, ifLive: 'Locked'), isFalse);
    expect(core.requests.where((r) => r.hasSetSettings()), isEmpty);
    show.onTelemetry(telemetry(look: null)..segment = SegmentState(runEnded: true));
    expect(await setup.save((s) => s.audio.ndi = true, ifLive: 'Locked'), isTrue);
    expect(core.requests.where((r) => r.hasSetSettings()), hasLength(1));
  });

  testWidgets('A failed startup check links to Updates and a later download stays in the toolbar', (tester) async {
    window(tester, const Size(1366, 768));
    final core = SetupCore();
    core.info.update = UpdateState(version: '0.4.5', checking: true);
    final show = ShowController(core, onUpdateAccepted: () async {})..onSnapshot(snapshot());
    show.onTelemetry(telemetry(look: null));
    await tester.pumpWidget(app(show));
    await tester.pump();
    core.info = setupInfo()..update = UpdateState(version: '0.4.5', error: 'offline');
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Updates · Update check failed'));
    await tester.pumpAndSettle();
    expect(find.textContaining('offline'), findsOneWidget);
    await tapIn(tester, 'Check for updates');
    expect(core.requests.where((r) => r.hasCheckForUpdates()), hasLength(1));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    core.info = setupInfo()..update = UpdateState(version: '0.4.5', ready: '0.4.6');
    show.onTelemetry(telemetry(look: null)..updateReady = '0.4.6');
    await tester.pumpAndSettle();
    expect(find.byType(UpdateIcon), findsOneWidget);
    expect(find.text('Restart to update?'), findsNothing);
    await done(tester);
  });

  testWidgets('Startup update offer only restarts on an explicit idle confirmation', (tester) async {
    window(tester, const Size(1366, 768));
    for (final state in ['live', 'cleared', 'taken', 'confirmed']) {
      final core = SetupCore();
      core.info.update = UpdateState(version: '0.4.5', ready: '0.4.6');
      final show = ShowController(core, onUpdateAccepted: () async {})..onSnapshot(snapshot());
      final status = state == 'live' ? telemetry(slide: 2, item: 1) : telemetry(look: null);
      if (state == 'cleared') status.segment = SegmentState(runStarted: 0);
      show.onTelemetry(status..updateReady = '0.4.6');
      await tester.pumpWidget(app(show));
      await settle(tester);
      // Clear all leaves the Live session running.
      if (state == 'cleared') expect(show.liveSeconds.value, isNotNull);
      final live = state == 'live' || state == 'cleared';
      expect(find.text('Restart to update?'), live ? findsNothing : findsOneWidget);
      if (state == 'taken') {
        show.onTelemetry(telemetry(slide: 2, item: 1)..updateReady = '0.4.6');
      }
      if (state == 'confirmed') await tester.tap(find.text('Restart now'));
      await settle(tester);
      expect(find.text('Restart to update?'), findsNothing);
      expect(core.requests.where((r) => r.hasApplyUpdate()), hasLength(state == 'confirmed' ? 1 : 0));
      await done(tester);
    }
  });

  testWidgets('A searchable choice scrolls to the highlighted row and resets it after filtering', (tester) async {
    window(tester, const Size(1093, 566));
    int? chosen;
    await tester.pumpWidget(WidgetsApp(
      localizationsDelegates: S.localizationsDelegates, supportedLocales: S.supportedLocales,
      color: MpColor.bgBase,
      builder: (_, _) => MpTheme(
        textScale: 1, highContrast: false, reducedMotion: true,
        child: Overlay(initialEntries: [OverlayEntry(builder: (_) => Align(
          alignment: Alignment.bottomRight,
          child: ChoiceMenu<int>(
            label: 'Font', selected: 2, width: 185, searchHint: 'Search fonts',
            values: [for (var i = 0; i < 30; i++) (i, 'Font $i')],
            onSelect: (i) => chosen = i,
          ),
        ))]),
      ),
    ));
    await tester.tap(find.text('Font 2'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 12; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
    }
    expect(find.text('Font 14').hitTestable(), findsOneWidget);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(chosen, 14);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.enterText(find.byType(EditableText), 'zzz');
    await tester.pumpAndSettle();
    int connections() => tester.testTextInput.log.where((call) => call.method == 'TextInput.setClient').length;
    final before = connections();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(chosen, 14);
    expect(connections(), before, reason: 'Typing after an empty search stays in the same field');
    expect(tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasPrimaryFocus, isTrue);
    await tester.tap(find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Clear search')));
    await tester.pumpAndSettle();
    expect(tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasPrimaryFocus, isTrue);
    expect(find.descendant(of: find.byType(Overlay), matching: find.text('Font 2')).last.hitTestable(), findsOneWidget);
    await tester.enterText(find.byType(EditableText), '26 font');
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(chosen, 26);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(chosen, 2, reason: 'Enter keeps the current selection');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(EditableText), findsNothing);
    expect(chosen, 2);
    await done(tester);
  });

  testWidgets('Search opens an available settings page directly and keeps Live locked', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await setupLoaded(tester);
    core.info.settings.studio = StudioSettings();
    show.onTelemetry(telemetry(slide: 2, item: 1));
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    core.sent.clear();
    for (final (query, title) in [('vMix', 'Studio connections'), ('gain', 'Audio')]) {
      await ctrl(tester, LogicalKeyboardKey.keyK);
      await tester.pumpAndSettle();
      final route = find.text('Settings · $title');
      expect(route, findsNothing);
      await tester.enterText(find.byType(EditableText).last, query);
      await tester.pumpAndSettle();
      await tester.tap(route);
      await tester.pumpAndSettle();
      expect(find.descendant(of: find.byType(Sheet), matching: find.text(title)), findsWidgets);
      expect(find.text('Unlock'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(Sheet), findsNothing);
    }
    expect(core.requests.where((r) => r.hasSetSettings() || r.hasPlayTestTone()), isEmpty);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('First run separates NDI from local audio and remembers the channel pair', (tester) async {
    window(tester, const Size(1024, 560));
    final (show, core) = await setupLoaded(tester, firstRun: true);
    core.info.settings.audio = AudioSettings(output: 'k', channels: [7, 8]);
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    await tapIn(tester, 'Next: Audio');
    await tester.pumpAndSettle();
    await tapIn(tester, 'Channels, gain and delay');
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ChoiceMenu<String>, '7–8'), findsOneWidget);
    expect(find.text('Gain (dB)'), findsOneWidget);
    await type(tester, 'Gain (dB)', '40');
    expect(tester.widget<MpButton>(find.widgetWithText(MpButton, 'Save and import')).onPressed, isNull);
    expect(tester.widget<MpButton>(find.widgetWithText(MpButton, 'Play test sound')).onPressed, isNull);
    await tapIn(tester, 'Speakers (Realtek)');
    await tester.pumpAndSettle();
    await tester.tap(find.text('No local audio'));
    await tester.pumpAndSettle();
    expect(find.text('Gain (dB)'), findsNothing);
    expect(find.text('Play test sound'), findsNothing);
    expect(find.text('Channels, gain and delay'), findsNothing);
    await tapIn(tester, 'Send audio over NDI');
    await tester.pumpAndSettle();
    expect(find.text('Next: Local API'), findsNothing);
    await tapIn(tester, 'Save and import');
    await tester.pumpAndSettle();
    expect(find.text('Audio over NDI is on'), findsOneWidget);
    final saved = core.info.settings.audio;
    expect(saved.output, isEmpty);
    expect(saved.channels, [7, 8]);
    expect(saved.ndi, isTrue);
    expect(core.requests.where((r) => r.hasPlayTestTone()), isEmpty);
    await done(tester);
  });

  testWidgets('F9 over Settings preserves an unfinished gain value without applying it', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await setupLoaded(tester);
    await tester.pumpWidget(app(show));
    await settle(tester);
    await ctrl(tester, LogicalKeyboardKey.comma);
    await settle(tester);
    await tapIn(tester, 'Audio');
    await settle(tester);
    final gain = find.descendant(of: find.bySemanticsLabel('Gain (dB)').last, matching: find.byType(EditableText));
    await tester.enterText(gain, '-6');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.f9);
    await settle(tester);
    expect(find.byType(Sheet), findsNothing);
    expect(find.text('Blank or black screen').hitTestable(), findsOneWidget);
    expect(core.info.settings.audio.gainDb, 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(tester.widget<EditableText>(gain).controller.text, '-6');
    expect(tester.widget<EditableText>(gain).focusNode.hasFocus, isTrue);
    expect(core.info.settings.audio.gainDb, 0);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(core.info.settings.audio.gainDb, -6);
    await done(tester);
  });

  testWidgets('Settings: gain and the operator choices are saved; a new token replaces the shown one', (tester) async {
    window(tester, const Size(1920, 1032));
    final (show, core) = await setupLoaded(tester);
    await tester.pumpWidget(app(show));
    await settle(tester);
    await ctrl(tester, LogicalKeyboardKey.comma);
    await settle(tester);
    expect(find.byType(Sheet), findsOneWidget);

    await tester.tap(find.text('Cue, then Space'));
    await settle(tester);
    await tapIn(tester, 'Shortcuts');
    await settle(tester);
    expect(find.textContaining('C shows the next chorus'), findsOneWidget);
    await tester.tap(find.text('Show song sections with letter keys'));
    await settle(tester);
    expect((show.clickCues, jumpLettersOn), (true, false), reason: 'the core echoes the choice and the app follows it');
    expect(find.textContaining('C shows the next chorus'), findsNothing);

    await tapIn(tester, 'Audio');
    await settle(tester);
    await type(tester, 'Gain (dB)', '40');
    expect(find.text('Type a number from -60 to 12'), findsOneWidget);
    await tapIn(tester, 'Play test sound');
    expect(core.requests.where((r) => r.hasPlayTestTone()), isEmpty);
    final gain = find.descendant(of: find.bySemanticsLabel('Gain (dB)').last, matching: find.byType(EditableText));
    await tester.enterText(gain, '-6');
    await tester.pump();
    expect(find.text('Type a number from -60 to 12'), findsNothing);
    expect(core.info.settings.audio.gainDb, 0);
    final saved = core.holdSave = Completer<void>();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    await tapIn(tester, 'Play test sound');
    expect(core.requests.where((r) => r.hasPlayTestTone()), isEmpty, reason: 'the booth has not confirmed the gain');
    saved.complete();
    await settle(tester);
    expect(core.info.settings.audio.gainDb, -6);

    core.toneReply = Completer<Response>();
    await tapIn(tester, 'Play test sound');
    await tapIn(tester, 'Play test sound');
    expect(core.requests.where((r) => r.hasPlayTestTone()), hasLength(1));
    expect(find.text('Test sound played'), findsNothing);
    core.toneReply!.complete(Response(done: Done()));
    await settle(tester);
    expect(find.text('Test sound played'), findsOneWidget);

    await tapIn(tester, 'Local API');
    await settle(tester);
    expect(find.text('Channels, gain and delay'), findsNothing);
    expect(find.text('Replace token'), findsNothing);
    await tapIn(tester, 'Allow local network');
    await settle(tester);
    expect(find.text('ABCD-EFGH-JKLM-NPQR-STUV'), findsNothing, reason: 'masked until Show');
    await tapIn(tester, 'Replace token');
    await settle(tester);
    await tester.tap(find.text('Cancel').last);
    await settle(tester);
    expect(core.requests.where((r) => r.hasNewToken()), isEmpty);
    await tapIn(tester, 'Replace token');
    await settle(tester);
    await tester.tap(find.text('Replace token').last);
    await settle(tester);
    await tapIn(tester, 'Show');
    await settle(tester);
    expect(find.text('WXYZ-2345-6789-ABCD-EFGH'), findsOneWidget);
    expect(find.text('Token replaced. Update the token in each connected app.'), findsOneWidget);
    final replace = tester.getRect(find.text('Replace token'));
    expect(replace.top, greaterThan(tester.getRect(find.text('Copy')).bottom));
    await tapIn(tester, 'Hide');
    await settle(tester);
    expect(tester.getRect(find.text('Replace token')), replace);
    await tapIn(tester, 'This computer only');
    await settle(tester);
    expect(find.text('Replace token'), findsNothing);
    await tapIn(tester, 'Allow local network');
    await settle(tester);
    expect(find.text('WXYZ-2345-6789-ABCD-EFGH'), findsNothing, reason: 'network changes reset reveal');
    await done(tester);
  });

  testWidgets('Audio offers a menu only when there is another channel route', (tester) async {
    window(tester, const Size(1920, 1032));
    final (show, core) = await setupLoaded(tester);
    core.info.settings.audio = AudioSettings(output: 'r', channels: [2, 1]);
    await tester.pumpWidget(app(show));
    await settle(tester);
    Future<void> openAudio() async {
      await ctrl(tester, LogicalKeyboardKey.comma);
      await settle(tester);
      await tapIn(tester, 'Audio');
      await settle(tester);
    }
    Future<void> choose(String current, String value) async {
      await tapIn(tester, current);
      await settle(tester);
      await tester.tap(find.text(value).last);
      await settle(tester);
    }
    await openAudio();
    expect(find.widgetWithText(ChoiceMenu<String>, '2–1'), findsOneWidget);
    final gain = tester.getRect(find.text('Gain (dB)'));
    await choose('2–1', '1–2');
    expect(core.info.settings.audio.channels, [1, 2]);
    expect(find.text('1–2'), findsOneWidget);
    expect(find.widgetWithText(ChoiceMenu<String>, '1–2'), findsNothing);
    expect(tester.getRect(find.text('Gain (dB)')), gain);
    await choose('Radial USB Pro (2 out)', 'Speakers (Realtek)');
    await choose('1–2', '7–8');
    expect(core.info.settings.audio.channels, [7, 8]);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    await openAudio();
    expect(find.widgetWithText(ChoiceMenu<String>, '7–8'), findsOneWidget);
    await done(tester);
  });

  testWidgets('Settings: no local audio device keeps NDI and the saved channel pair', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await setupLoaded(tester);
    core.info.settings.audio = AudioSettings(output: 'k', channels: [7, 8], delayMs: 100);
    await tester.pumpWidget(app(show));
    await settle(tester);
    await ctrl(tester, LogicalKeyboardKey.comma);
    await settle(tester);
    await tapIn(tester, 'Audio');
    await settle(tester);
    await tapIn(tester, 'Speakers (Realtek)');
    await settle(tester);
    await tester.tap(find.text('No local audio').last);
    await settle(tester);
    expect(core.info.settings.audio.channels, [7, 8]);
    expect(find.text('Channels'), findsNothing);
    expect(find.text('Gain (dB)'), findsNothing);
    expect(find.text('Play test sound'), findsNothing);
    expect(find.text('Send audio over NDI'), findsOneWidget);
    expect(find.textContaining('Turn this off if vMix'), findsNothing);
    await tapIn(tester, 'Send audio over NDI');
    await settle(tester);
    expect(core.info.settings.audio.ndi, isTrue);
    expect(find.textContaining('Turn this off if vMix'), findsOneWidget);
    expect(find.bySemanticsLabel('Open ndi.video in the browser'), findsOneWidget);
    if (Platform.isLinux) {
      // No external browser in the widget test. Keep a copyable alternative.
      await tapIn(tester, 'ndi.video');
      await settle(tester);
      expect(find.text('Copy link'), findsOneWidget);
    }
    await done(tester);
  });

  testWidgets('Settings: booth credentials disappear when access is off and return masked', (tester) async {
    window(tester, const Size(1024, 560));
    final (show, core) = await setupLoaded(tester);
    core.protocolMinor = 16;
    core.access.entries.addAll([
      for (var i = 1; i <= 7; i++) BoothAccessEntry(device: 'Phone $i', source: 'myplan', time: Int64(1777224000 - i)),
    ]);
    await tester.pumpWidget(app(show));
    await settle(tester);
    await ctrl(tester, LogicalKeyboardKey.comma);
    await settle(tester);
    await tapIn(tester, 'Booth access');
    await settle(tester);
    await tapIn(tester, 'Show');
    expect(find.text('458127'), findsOneWidget);
    await tapIn(tester, 'Allow remote access');
    await settle(tester);
    expect(find.text('ABCD-1234'), findsNothing);
    expect(find.text('458127'), findsNothing);
    expect(find.text('Auditorium'), findsOneWidget);
    await tapIn(tester, 'Allow remote access');
    await settle(tester);
    expect(find.text('ABCD-1234'), findsOneWidget);
    expect(find.text('458127'), findsNothing);
    await tapIn(tester, 'Access history');
    await tester.pumpAndSettle();
    expect(find.text('Access history').hitTestable(), findsOneWidget);
    expect(find.text('Phone 6').hitTestable(), findsOneWidget);
    expect(find.text('Phone 7'), findsNothing);
    await tester.tap(find.text('Show all sessions').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Phone 7'), findsOneWidget);
    await tapIn(tester, 'Access history');
    await tester.pumpAndSettle();
    expect(find.text('Phone 7'), findsNothing);
    await done(tester);
  });

  for (final lang in ['en', 'id']) {
    testWidgets('Settings: fixed short code and a confirmed single device disconnect ($lang)', (tester) async {
      final id = lang == 'id';
      window(tester, const Size(1366, 768), text: id ? 1.5 : 1);
      final (show, core) = await setupLoaded(tester);
      core.protocolMinor = 67;
      core.info.settings.operator.language = lang;
      core.access = BoothAccess(enabled: true, connected: true, browserControl: true,
        name: 'Auditorium', accessId: 'PA7K2A', passcode: '0012', devices: [
          BoothDevice(id: 'ios', name: 'Maria Simanjuntak', source: 'myplan', device: 'iOS', time: Int64(1777224000)),
          BoothDevice(id: 'web', source: 'mypresenter_web', device: 'Chrome · Windows', time: Int64(1777225000)),
        ]);
      await tester.pumpWidget(app(show, locale: Locale(lang)));
      await settle(tester);
      await ctrl(tester, LogicalKeyboardKey.comma);
      await settle(tester);
      await tapIn(tester, id ? 'Akses booth' : 'Booth access');
      await settle(tester);
      expect(find.text('PA7K2A'), findsOneWidget);
      expect(find.text('••••'), findsOneWidget);
      expect(find.text(id ? 'Ganti kode akses' : 'Change passcode'), findsNothing);
      await tapIn(tester, id ? 'Tampilkan' : 'Show');
      expect(find.text('0012'), findsOneWidget);
      final disconnect = id ? 'Putuskan' : 'Disconnect';
      expect(find.bySemanticsLabel(RegExp('^$disconnect Maria Simanjuntak')), findsOneWidget);
      await tapIn(tester, disconnect);
      await settle(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);
      expect(core.requests.where((r) => r.hasSetBoothAccess()), isEmpty);
      await tapIn(tester, disconnect);
      await settle(tester);
      await tester.tap(find.text(disconnect).last);
      await settle(tester);
      expect(core.requests.where((r) => r.hasSetBoothAccess()).single.setBoothAccess,
          SetBoothAccess(disconnectDevice: 'ios'));
      expect(find.text('Maria Simanjuntak'), findsNothing);
      expect(find.textContaining('Chrome · Windows'), findsOneWidget);
      expect(find.text(id ? 'Perangkat terputus' : 'Device disconnected'), findsOneWidget);
      await done(tester);
    });
  }

  testWidgets('Settings during a service: audio is locked until Unlock, then waits for Apply', (tester) async {
    window(tester, const Size(1920, 1032));
    final (show, core) = await setupLoaded(tester);
    show.onTelemetry(telemetry(slide: 1, item: 1));
    await tester.pumpWidget(app(show));
    await settle(tester);
    await ctrl(tester, LogicalKeyboardKey.comma);
    await settle(tester);
    await tapIn(tester, 'Audio');
    await settle(tester);
    expect(find.text('Unlock'), findsOneWidget);
    if (linux) await expectLater(find.byType(Overlay).first, matchesGoldenFile('goldens/settings_audio_locked.png'));

    await tester.tap(find.text('Unlock'));
    await settle(tester);
    await tester.tap(find.text('Send audio over NDI'));
    await settle(tester);
    expect(core.asked((r) => r.hasSetSettings() ? r : null), isEmpty, reason: 'nothing changes during a service before Apply');
    await tester.tap(find.text('Apply'));
    await settle(tester);
    expect(core.info.settings.audio.ndi, isTrue);
    await done(tester);
  });

  testWidgets('Sound without an output device says so in the bottom bar and opens the Audio settings', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, _) = await setupLoaded(tester);
    Telemetry air({required bool unheard}) => telemetry(slide: 1, item: 1)
      ..audioState = AudioState(videoSounds: ['laptop:'], unheard: unheard, peakLeft: -12, peakRight: -12);
    show.onTelemetry(air(unheard: false));
    await tester.pumpWidget(app(show));
    await settle(tester);
    Finder audio(String name) => find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == 'Audio: $name');
    Finder bars() => find.byWidgetPredicate((w) => '${w.runtimeType}' == '_SoundBars');
    expect(audio("Speaker's laptop"), findsOneWidget);
    expect(bars(), findsOneWidget);
    show.onTelemetry(air(unheard: true));
    await settle(tester);
    expect(bars(), findsNothing, reason: 'nobody hears this, so it does not look like music');
    await tester.tap(audio('No device'));
    await settle(tester);
    expect(find.text('Sound plays, but no output device is selected. People hear nothing from the booth computer.'), findsOneWidget);
    expect(find.text("Speaker's laptop"), findsOneWidget, reason: 'the source has a name, not a key');
    await tester.tap(find.text('Audio settings'));
    await settle(tester);
    expect(tester.widget<SettingsSheet>(find.byType(SettingsSheet)).section, 'audio');
    expect(find.text('Output device'), findsOneWidget);
    await done(tester);
  });

  testWidgets('a pending Live setting keeps unrelated changes confirmed by the booth', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await setupLoaded(tester);
    show.onTelemetry(telemetry(slide: 1, item: 1));
    await tester.pumpWidget(app(show));
    await settle(tester);
    await ctrl(tester, LogicalKeyboardKey.comma);
    await settle(tester);
    await tapIn(tester, 'Audio');
    await tapIn(tester, 'Unlock');
    await tapIn(tester, 'Send audio over NDI');
    final setup = tester.widget<SettingsSheet>(find.byType(SettingsSheet)).setup;
    core.info = core.info.deepCopy()
      ..settings.audio.gainDb = -9
      ..settings.audio.delayMs = 270
      ..settings.api.listen = '127.0.0.1:5101';
    await setup.load();
    await settle(tester);
    expect(find.text('Pending changes'), findsOneWidget);
    await tapIn(tester, 'Apply');
    await settle(tester);
    expect(core.info.settings.audio.ndi, isTrue);
    expect(core.info.settings.audio.gainDb, -9);
    expect(core.info.settings.audio.delayMs, 270);
    expect(core.info.settings.api.listen, '127.0.0.1:5101');
    await tapIn(tester, 'Unlock');
    await tapIn(tester, 'Send audio over NDI');
    await tapIn(tester, 'Send audio over NDI');
    await settle(tester);
    expect(find.text('Pending changes'), findsNothing, reason: 'the operator reverted the only edit');
    expect(core.requests.where((r) => r.hasSetSettings()), hasLength(1));
    await done(tester);
  });

  testWidgets('a fresh booth cannot inherit a pending audio change or the previous unlock', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await setupLoaded(tester);
    show.onTelemetry(telemetry(slide: 1, item: 1));
    await tester.pumpWidget(app(show));
    await settle(tester);
    await ctrl(tester, LogicalKeyboardKey.comma);
    await settle(tester);
    await tapIn(tester, 'Audio');
    await tapIn(tester, 'Unlock');
    await tapIn(tester, 'Send audio over NDI');
    await settle(tester);
    expect(find.text('Pending changes'), findsOneWidget);
    final setup = tester.widget<SettingsSheet>(find.byType(SettingsSheet)).setup;
    show.librarySession.value = 'another booth';
    core.info = setupInfo()..settings.audio.gainDb = -9;
    await setup.load();
    await settle(tester);
    expect(find.text('Pending changes'), findsNothing);
    expect(find.text('Unlock'), findsOneWidget);
    expect(setup.settings.audio.gainDb, -9);
    expect(core.requests.where((r) => r.hasSetSettings()), isEmpty);
    await done(tester);
  });

  testWidgets('an immediate preference cannot undo a Live Apply that is still being confirmed', (tester) async {
    window(tester, const Size(1366, 768), text: 1.5);
    final (show, core) = await setupLoaded(tester);
    show.onTelemetry(telemetry(slide: 1, item: 1));
    await tester.pumpWidget(app(show));
    await settle(tester);
    await ctrl(tester, LogicalKeyboardKey.comma);
    await settle(tester);
    await tapIn(tester, 'Audio');
    await tapIn(tester, 'Unlock');
    await tapIn(tester, 'Send audio over NDI');
    final hold = core.holdSave = Completer<void>();
    await tapIn(tester, 'Apply');
    await tapIn(tester, 'Send audio over NDI');
    expect(find.text('Pending changes'), findsOneWidget);
    await tapIn(tester, 'General');
    for (final label in ['Goes live immediately', 'Cue, then Space', 'Bahasa Indonesia']) {
      final text = find.descendant(of: find.text(label), matching: find.byType(RichText));
      expect(tester.renderObject<RenderParagraph>(text).didExceedMaxLines, isFalse, reason: label);
    }
    await tapIn(tester, 'Cue, then Space');
    hold.complete();
    await settle(tester);
    final writes = core.asked((r) => r.hasSetSettings() ? r.setSettings.settings : null);
    expect(writes, hasLength(2));
    expect(writes.first.audio.ndi, isTrue);
    expect(writes.last.audio.ndi, isTrue);
    expect(writes.last.operator.clickCues, isTrue);
    expect(tester.widget<SettingsSheet>(find.byType(SettingsSheet)).setup.settings, core.info.settings);
    await done(tester);
  });

  testWidgets('pending audio stays locked when the next service starts', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await setupLoaded(tester);
    show.onTelemetry(telemetry(slide: 1, item: 1));
    await tester.pumpWidget(app(show));
    await settle(tester);
    await ctrl(tester, LogicalKeyboardKey.comma);
    await settle(tester);
    await tapIn(tester, 'Audio');
    await tapIn(tester, 'Unlock');
    await tapIn(tester, 'Send audio over NDI');
    show.onTelemetry(telemetry());
    show.onTelemetry(telemetry(slide: 2, item: 1));
    await settle(tester);
    await tapIn(tester, 'Apply');
    expect(find.text('Unlock'), findsOneWidget);
    expect(core.requests.where((r) => r.hasSetSettings()), isEmpty);
    await tapIn(tester, 'Unlock');
    await tapIn(tester, 'Apply');
    await settle(tester);
    expect(core.info.settings.audio.ndi, isTrue);
    await done(tester);
  });

  testWidgets('Live drafts stay out of other saves, Escape and Space do not send changes', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await setupLoaded(tester);
    show.onTelemetry(telemetry(slide: 1, item: 1));
    await tester.pumpWidget(app(show));
    await settle(tester);
    await ctrl(tester, LogicalKeyboardKey.comma);
    await settle(tester);
    core.sent.clear();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(core.sent, isEmpty);
    await tapIn(tester, 'Audio');
    expect(find.text('Available after the Live session ends.'), findsOneWidget);
    await tapIn(tester, 'Play test sound');
    expect(core.requests.where((r) => r.hasPlayTestTone()), isEmpty);
    await tapIn(tester, 'Unlock');
    await tapIn(tester, 'Send audio over NDI');
    await tapIn(tester, 'General');
    await tapIn(tester, 'Cue, then Space');
    await settle(tester);
    expect(core.info.settings.operator.clickCues, isTrue);
    expect(core.info.settings.audio.ndi, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    await tester.tap(find.text('Keep editing'));
    await settle(tester);
    await tapIn(tester, 'Apply');
    await settle(tester);
    expect(core.info.settings.audio.ndi, isTrue);
    expect(core.info.settings.operator.clickCues, isTrue);
    await done(tester);
  });

  testWidgets('Studio settings validate destinations and save the confirmed values', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await setupLoaded(tester);
    core.info.settings.studio = StudioSettings();
    await tester.pumpWidget(app(show));
    await settle(tester);
    await ctrl(tester, LogicalKeyboardKey.comma);
    await settle(tester);
    await tapIn(tester, 'More connections');
    await tapIn(tester, 'Studio connections');
    Future<void> enter(String name, String text) async {
      final field = find.byWidgetPredicate((w) => w is CommitField && w.name == name);
      await tester.enterText(find.descendant(of: field, matching: find.byType(EditableText)), text);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
    }

    expect(find.text('WebSocket port'), findsNothing);
    await enter('OBS computer', 'booth');
    await settle(tester);
    final requests = core.requests.where((r) => r.hasSetSettings()).length;
    await enter('WebSocket port', 'NaN');
    expect(core.requests.where((r) => r.hasSetSettings()), hasLength(requests));
    await enter('WebSocket port', '4444');
    await enter('vMix API address', 'http://127.0.0.1:8088/api');
    await settle(tester);
    expect(core.info.settings.studio, StudioSettings(obsHost: 'booth', obsPort: 4444, vmixUrl: 'http://127.0.0.1:8088/api'));
    await enter('OBS computer', '');
    await settle(tester);
    expect(find.text('WebSocket port'), findsNothing);
    expect(core.info.settings.studio.obsPort, 4444);
    await done(tester);
  });

  testWidgets('Repeat setup keeps the library, output IDs and custom API address', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await setupLoaded(tester);
    core.info.settings.screens.addAll(core.info.screensInUse);
    core.info.settings.api.listen = '192.168.10.12:4719';
    await tester.pumpWidget(app(show));
    await settle(tester);
    await ctrl(tester, LogicalKeyboardKey.comma);
    await settle(tester);
    await tapIn(tester, 'Repeat setup');
    for (final step in ['Outputs', 'Audio']) {
      await settle(tester);
      await tapIn(tester, 'Next: $step');
    }
    await settle(tester);
    await tapIn(tester, 'Save settings');
    await settle(tester);
    expect(core.requests.where((r) => r.hasImportPropresenter() || r.hasRestoreBackup()), isEmpty);
    expect(core.info.settings.screens, setupInfo().screensInUse);
    expect(find.text('Library unchanged'), findsOneWidget);
    expect(core.info.settings.api.listen, '192.168.10.12:4719');
    expect(find.text('Other computers can use the API with a token'), findsOneWidget);
    expect(find.text(core.info.settings.api.token), findsNothing);
    await done(tester);
  });

  testWidgets('Settings: automatic looks and the stage layout for pictures', (tester) async {
    window(tester, const Size(1920, 1032));
    final (show, core) = await setupLoaded(tester);
    await tester.pumpWidget(app(show));
    await settle(tester);
    await tester.tap(find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Settings')));
    await settle(tester);
    await tapIn(tester, 'Automatic presets');
    await settle(tester);
    if (linux) await expectLater(find.byType(Overlay).first, matchesGoldenFile('goldens/settings_auto.png'));
    await tester.tap(find.text('Full').last);
    await settle(tester);
    expect(
      core.info.settings.auto.choices.map((c) => (c.kind, c.screenId, c.name)),
      [(ContentKind.CONTENT_KIND_FULL_PICTURE, _stage, 'Full')],
    );
    await tapIn(tester, 'Match the preset and Stage layout to the slide');
    await settle(tester);
    expect(find.text('Full'), findsNothing);
    expect(core.info.settings.auto.choices.single.name, 'Full');
    await done(tester);
  });

  testWidgets('First run on one screen can try a service and return without a single booth command', (tester) async {
    // Exercise the booth without a folder picker. The installed app's
    // explicit folder selection is covered in backup_test.dart.
    final installed = backupPort;
    addTearDown(() => backupPort = installed);
    backupPort = null;
    window(tester, const Size(1366, 768));
    final (show, core) = await setupLoaded(tester, firstRun: true);
    core.info..clearPropresenter()..displays.removeRange(1, 3);
    core.info.displays.first.primary = false;
    await tester.pumpWidget(app(show));
    await settle(tester);
    expect(find.text('Import from ProPresenter'), findsNothing);
    core.sent.clear();
    await tapIn(tester, '5-minute practice');
    await tester.pumpAndSettle();
    expect(find.text('Practice without outputs'), findsOneWidget);
    for (final key in [LogicalKeyboardKey.f2, LogicalKeyboardKey.f4, LogicalKeyboardKey.f6, LogicalKeyboardKey.space]) {
      await tester.sendKeyEvent(key);
    }
    await settle(tester);
    expect(find.text('Select Chorus above the slides'), findsOneWidget);
    await tester.tap(find.text('Chorus').hitTestable().first);
    await settle(tester);
    // A question passes the service keys on. In practice they must not reach the booth.
    final asked = confirm(tester.state<OverlayState>(find.byType(Overlay).first), title: 'A question', body: '', keep: 'Keep', act: 'Go on');
    await settle(tester);
    for (final key in [LogicalKeyboardKey.f8, LogicalKeyboardKey.f1]) { await tester.sendKeyEvent(key); }
    await settle(tester);
    expect(core.sent, isEmpty);
    await tester.tap(find.text('Keep'));
    expect(await asked, isFalse);
    await settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.f1);
    await settle(tester);
    expect(find.text('Press Esc to close practice'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(core.sent, isEmpty);
    expect(core.requests.where((r) => r.hasSetSettings() || r.hasEditRundown()), isEmpty);
    expect(find.text('Practice without outputs'), findsNothing);
    await tapIn(tester, 'Next: Outputs');
    await settle(tester);
    expect(find.textContaining('One display detected'), findsOneWidget);
    expect(find.text('Operator'), findsOneWidget);
    for (final name in ['Next: Audio', 'Save settings']) {
      await tapIn(tester, name);
      await settle(tester);
    }
    expect(find.textContaining('Ready for practice. Audience, Stage and NDI outputs are off.'), findsOneWidget);
    expect(core.info.settings.screens, isEmpty);
    await tapIn(tester, '5-minute practice');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Back to setup'));
    await tester.pumpAndSettle();
    expect(find.text('Settings saved on this computer'), findsOneWidget);
    await tapIn(tester, 'Start myPresenter');
    await settle(tester);
    expect(find.byType(FirstRunSheet), findsNothing);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('First run assigns projector and stage by room and keeps NDI when the profile changes', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await setupLoaded(tester, firstRun: true);
    final primary = core.info.displays.removeAt(0);
    core.info.displays.add(primary);
    await tester.pumpWidget(app(show));
    await settle(tester);
    for (final label in ['Start empty', 'Next: Outputs', 'NDI and frame rate', 'Add NDI output']) {
      await tapIn(tester, label);
      await settle(tester);
    }
    await tapIn(tester, 'Operator and Audience');
    await settle(tester);
    await tester.tap(find.text('Operator, Audience and Stage').last);
    await settle(tester);
    expect(find.descendant(of: find.byType(FirstRunSheet), matching: find.text('Stage')), findsOneWidget);
    await tester.tap(find.bySemanticsLabel(RegExp(r'^Display 3: ')));
    await settle(tester);
    await tester.tap(find.text('Audience').last);
    await settle(tester);
    expect(find.text('1 Audience · 2 Stage · 3 Audience'), findsOneWidget);
    expect(find.text('Keep a display free for the operator'), findsOneWidget);
    await tapIn(tester, 'Use display 3 for the operator');
    await settle(tester);
    for (final name in ['Next: Audio', 'Save settings']) {
      await tapIn(tester, name);
      await settle(tester);
    }
    final saved = core.info.settings.screens;
    expect(saved.map((o) => (o.name, o.output, o.stage)), [
      ('Screen', r'display:\\?\DISPLAY#DP', false), ('Stage Screen', r'display:\\?\DISPLAY#DVI', true), ('NDI 1', 'ndi:NDI 1', false),
    ]);
    expect(saved[1].width, 1024);
    expect(saved[1].height, 768);
    await done(tester);
  });

  testWidgets('First run: displays become outputs, the check saves them and imports', (tester) async {
    window(tester, const Size(1920, 1032));
    final (show, core) = await setupLoaded(tester, firstRun: true);
    await tester.pumpWidget(app(show));
    await settle(tester);
    expect(find.byType(FirstRunSheet), findsOneWidget, reason: 'a computer without a settings file');
    expect(core.asked((r) => r.hasIdentifyDisplays() ? r : null), isEmpty, reason: 'Identify never runs by itself');

    await tapIn(tester, 'Start empty');
    await settle(tester);
    await tapIn(tester, 'Next: Outputs');
    await settle(tester);
    if (linux) await expectLater(find.byType(Overlay).first, matchesGoldenFile('goldens/first_run_displays.png'));
    // display 3 (the DVI monitor) becomes the stage screen
    await tester.tap(find.bySemanticsLabel(RegExp(r'^Display 3: ')));
    await settle(tester);
    await tester.tap(find.text('Stage').last);
    await settle(tester);

    expect(find.descendant(of: find.byType(FirstRunSheet), matching: find.text('Stage')), findsOneWidget);
    expect(find.text('Operator, Audience and Stage'), findsOneWidget);
    await tapIn(tester, 'Language and library');
    await settle(tester);
    await tapIn(tester, 'Import from ProPresenter');
    await settle(tester);
    expect(find.text('Next: Outputs'), findsNothing);
    for (final action in ['Next: Audio', 'Save and import']) {
      await tapIn(tester, action);
      await settle(tester);
    }
    final saved = core.asked((r) => r.hasSetSettings() ? r.setSettings.settings : null).last;
    expect(saved.firstRun, isFalse);
    expect(saved.screens, isEmpty, reason: 'importing from ProPresenter brings its own outputs');
    expect(core.asked((r) => r.hasImportPropresenter() ? r : null), hasLength(1));
    expect(find.text('Library: 1,340 presentations imported'), findsOneWidget);
    if (linux) await expectLater(find.byType(Overlay).first, matchesGoldenFile('goldens/first_run_check.png'));
    await tester.tap(find.text('Start myPresenter'));
    await settle(tester);
    expect(find.byType(FirstRunSheet), findsNothing);
    await done(tester);
  });

  testWidgets('First run stops before import if saving fails, then retries once', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await setupLoaded(tester, firstRun: true);
    core.rejectSave = true;
    await tester.pumpWidget(app(show));
    await settle(tester);
    for (final action in ['Next: Audio', 'Save and import']) {
      await tapIn(tester, action);
      await settle(tester);
    }
    expect(find.textContaining('Write failed'), findsOneWidget);
    expect(core.requests.where((r) => r.hasImportPropresenter()), isEmpty);
    expect(find.text('Settings saved on this computer'), findsNothing);
    core.rejectSave = false;
    await tapIn(tester, 'Retry save');
    await settle(tester);
    expect(find.text('Settings saved on this computer'), findsOneWidget);
    expect(core.requests.where((r) => r.hasImportPropresenter()), hasLength(1));
    await done(tester);
  });

  testWidgets('First run, start empty: the chosen displays are saved as outputs', (tester) async {
    window(tester, const Size(1920, 1032));
    final (show, core) = await setupLoaded(tester, firstRun: true);
    await tester.pumpWidget(app(show));
    await settle(tester);
    for (final action in ['Start empty', 'Next: Outputs', 'Next: Audio', 'Save settings']) {
      await tapIn(tester, action);
      await settle(tester);
    }
    final saved = core.asked((r) => r.hasSetSettings() ? r.setSettings.settings : null).last;
    expect(saved.screens.map((o) => (o.name, o.output)), [('Screen', r'display:\\?\DISPLAY#DP')]);
    expect(core.asked((r) => r.hasImportPropresenter() ? r : null), isEmpty);
    expect(saved.api.listen, '127.0.0.1:4710');
    expect(find.text('Only this computer can use the API'), findsOneWidget);
    await tapIn(tester, 'Manage API access');
    await tester.pumpAndSettle();
    expect(find.byType(FirstRunSheet), findsNothing);
    expect(find.text('This computer only'), findsOneWidget);
    expect(core.info.settings.api.listen, '127.0.0.1:4710');
    await tapIn(tester, 'Allow local network');
    await tester.pumpAndSettle();
    expect(core.info.settings.api.listen, '0.0.0.0:4710');
    expect(find.text(core.info.settings.api.token), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(Sheet), findsNothing);
    await done(tester);
  });

  testWidgets('Single projector uses the secondary display and keeps the operator screen free in Indonesian', (tester) async {
    window(tester, const Size(1152, 720));
    final (show, core) = await setupLoaded(tester, firstRun: true);
    core.info.displays.removeLast();
    await tester.pumpWidget(app(show));
    await settle(tester);
    for (final action in [
      'Bahasa Indonesia', 'Mulai kosong', 'Lanjut: Output', 'Identifikasi layar',
      'Lanjut: Audio', 'Simpan pengaturan',
    ]) {
      if (action == 'Identifikasi layar') {
        expect(find.text('Operator dan layar jemaat'), findsOneWidget);
        expect(find.widgetWithText(ChoiceMenu<Role>, 'Layar jemaat'), findsOneWidget);
        expect(find.text('Operator, layar jemaat, dan Stage'), findsNothing);
        expect(core.asked((r) => r.hasIdentifyDisplays() ? r : null), isEmpty);
      }
      await tapIn(tester, action);
      await settle(tester);
    }
    expect(find.text('Hanya komputer ini yang bisa mengakses API'), findsOneWidget);
    expect(core.asked((r) => r.hasIdentifyDisplays() ? r : null), hasLength(1));
    final saved = core.asked((r) => r.hasSetSettings() ? r.setSettings.settings : null).last;
    expect(saved.operator.language, 'id');
    expect(saved.screens.map((o) => (o.name, o.output)), [('Screen', r'display:\\?\DISPLAY#DP')]);
    expect(core.asked((r) => r.hasImportPropresenter() ? r : null), isEmpty);
    await done(tester);
  });

  testWidgets('First run on a public installation offers no internal church library', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, _) = await setupLoaded(tester, firstRun: true);
    await tester.pumpWidget(app(show));
    await settle(tester);
    expect(find.text('Use test library'), findsNothing);
    expect(find.text('Start empty'), findsOneWidget);
    await done(tester);
  });

  testWidgets('First run, the church library copy: opened from the feed, its outputs come with it', (tester) async {
    window(tester, const Size(1920, 1032));
    final (show, core) = await setupLoaded(tester, firstRun: true);
    core.info.testLibraryAvailable = true;
    await tester.pumpWidget(app(show));
    await settle(tester);
    for (final action in ['Use test library', 'Next: Audio', 'Save and import']) {
      await tapIn(tester, action);
      await settle(tester);
    }
    final saved = core.asked((r) => r.hasSetSettings() ? r.setSettings.settings : null).last;
    expect(saved.screens, isEmpty, reason: 'the copy brings the church outputs its looks refer to');
    expect(core.asked((r) => r.hasRestoreBackup() ? r.restoreBackup.testLibrary : null), [true]);
    expect(core.asked((r) => r.hasImportPropresenter() ? r : null), isEmpty);
    expect(find.text('Library: 1,340 presentations imported'), findsOneWidget);
    await done(tester);
  });

  testWidgets('Screens: a look change waits for Apply; the page is locked during a service', (tester) async {
    window(tester, const Size(1920, 1032));
    final (show, core) = await setupLoaded(tester);
    show.onTelemetry(telemetry(outputs: [OutputState(screenId: 'scr', receivers: 1, program: true), OutputState(screenId: 'bc', receivers: 1), OutputState(screenId: 'bg')]));
    await tester.pumpWidget(app(show));
    await settle(tester);
    await ctrl(tester, LogicalKeyboardKey.digit4);
    await settle(tester);
    await tapIn(tester, 'Softened background', within: ScreensScreen);
    await tapIn(tester, 'Default background', within: ScreensScreen);
    await settle(tester);
    await tester.tap(find.text('Calm Blue'));
    await settle(tester);
    expect(find.text('2 pending changes'), findsOneWidget);
    expect(core.asked((r) => r.hasEditLook() ? r : null), isEmpty);
    if (linux) await expectLater(find.byType(Overlay).first, matchesGoldenFile('goldens/screens_wide.png'));
    await tester.tap(find.text('Apply'));
    await settle(tester);
    final look = core.asked((r) => r.hasEditLook() ? r.editLook.look : null).single;
    expect((look.id, look.textBackdrop, look.background), ('lirik', TextBackdrop.TEXT_BACKDROP_SOFTEN, 'latar:biru-tenang'));
    expect(find.text('Lirik applied. It shows the next time a slide uses it.'), findsOneWidget);

    show.onTelemetry(telemetry(slide: 1, item: 1));
    await settle(tester);
    expect(find.text('Unlock outputs'), findsOneWidget);
    await done(tester);
  });

  // A stage layout gets a new name in Screens (owner, 2026-12-11): it waits for Apply like any
  // change there, then is one request; the core renames it everywhere.
  testWidgets('Screens: renaming a stage layout waits for Apply and is one request', (tester) async {
    window(tester, const Size(1920, 1032));
    final (show, core) = await setupLoaded(tester);
    await tester.pumpWidget(app(show));
    await settle(tester);
    await ctrl(tester, LogicalKeyboardKey.digit4);
    await settle(tester);
    await tapIn(tester, 'Full', within: ScreensScreen);
    await settle(tester);
    await tapIn(tester, 'Rename', within: ScreensScreen);
    await settle(tester);
    final full = find.byWidgetPredicate((w) => w is CommitField && w.value == 'Full');
    await tester.enterText(find.descendant(of: full, matching: find.byType(EditableText)), 'Pengumuman');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(find.text('1 pending change'), findsOneWidget);
    expect(core.asked((r) => r.hasRenameStageLayout() ? r : null), isEmpty);
    await tapIn(tester, 'Slide', within: ScreensScreen);
    await settle(tester);
    await tapIn(tester, 'Rename', within: ScreensScreen);
    await settle(tester);
    await tester.enterText(find.descendant(of: find.byWidgetPredicate((w) => w is CommitField && w.value == 'Slide'), matching: find.byType(EditableText)), 'Lirik');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(find.text('Stage layout Lirik already exists. Choose another name.'), findsWidgets, reason: 'a name another layout has');
    await tester.tap(find.text('Apply'));
    await settle(tester);
    expect(core.asked((r) => r.hasRenameStageLayout() ? (r.renameStageLayout.from, r.renameStageLayout.to) : null), [('Full', 'Pengumuman')]);
    await done(tester);
  });

  testWidgets('Screens: the frame rate and a renamed NDI output wait for Apply; the rename warns', (tester) async {
    window(tester, const Size(1920, 1032));
    final (show, core) = await setupLoaded(tester);
    await tester.pumpWidget(app(show));
    await settle(tester);
    await ctrl(tester, LogicalKeyboardKey.digit4);
    await settle(tester);
    await tapIn(tester, 'Outputs', within: ScreensScreen);
    await settle(tester);
    await tester.tap(find.text('29.97').first); // the frame rate menu
    await settle(tester);
    await tester.tap(find.text('59.94').last);
    await settle(tester);
    await tapIn(tester, 'Broadcast', within: ScreensScreen);
    await settle(tester);
    expect(find.text('NDI source: myPresenter Broadcast'), findsOneWidget);
    await type(tester, 'Name', 'Lower third');
    expect(find.text('After renaming, select the new NDI source in vMix or OBS'), findsOneWidget);
    expect(find.text('2 pending changes'), findsOneWidget);
    expect(core.asked((r) => r.hasSetSettings() ? r : null), isEmpty);
    await tapIn(tester, 'Apply', within: ScreensScreen);
    await settle(tester);
    final saved = core.asked((r) => r.hasSetSettings() ? r.setSettings.settings : null).single;
    expect(saved.frameRate, '59.94');
    expect(saved.screens.firstWhere((o) => o.id == 'bc').name, 'Lower third');
    await done(tester);
  });

  testWidgets('Screens: a monitor output for a video switcher shows the lyrics on black or green after Apply', (tester) async {
    final sent = await switcherColour(tester);
    expect([for (final r in sent) r.setSettings.settings.screens.firstWhere((o) => o.id == 'bc').key],
        [KeyColor.KEY_COLOR_BLACK, KeyColor.KEY_COLOR_GREEN, KeyColor.KEY_COLOR_OFF]);
  });

  testWidgets('Screens: an SDI card sends key and fill, and the page says what the card sends', (tester) async {
    final sent = await sdiOutput(tester);
    final output = sent.last.setSettings.settings.screens.firstWhere((o) => o.id == 'bc');
    expect((output.output, output.width, output.height), ('sdi:1a2b3c4d', 1920, 1080));
    expect((output.alpha, output.premultipliedAlpha, output.key), (true, false, KeyColor.KEY_COLOR_OFF));
  });

  testWidgets('Settings: a backup restored and ProPresenter imported again, both while running', (tester) async {
    window(tester, const Size(1920, 1032));
    final (show, core) = await setupLoaded(tester);
    await tester.pumpWidget(app(show));
    await settle(tester);
    await ctrl(tester, LogicalKeyboardKey.comma);
    await settle(tester);
    await tapIn(tester, 'Import and backups');
    await settle(tester);
    expect(find.textContaining('Dec 2026 ·'), findsNWidgets(2));
    if (linux) await expectLater(find.byType(Overlay).first, matchesGoldenFile('goldens/settings_backups.png'));
    await tapIn(tester, 'Backup settings');
    await settle(tester);
    expect(find.text('Backups kept'), findsOneWidget);
    await tapIn(tester, 'Backup settings');
    await settle(tester);
    await tapIn(tester, 'Restore library');
    await settle(tester);
    expect(find.textContaining('Replace the library with the backup from'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(tester);
    expect(core.requests.where((r) => r.hasRestoreBackup()), isEmpty, reason: 'Cancel has initial focus');
    expect(find.textContaining('Replace the library'), findsNothing);
    await tapIn(tester, 'Restore library');
    await settle(tester);
    await tester.tap(find.text('Restore library').last);
    await settle(tester);
    expect(core.asked((r) => r.hasRestoreBackup() ? r.restoreBackup.path : null), [setupInfo().backups.first.path]);
    expect(find.text('Restored: 1,340 presentations. The library before it is saved as a backup.'), findsOneWidget);
    await tapIn(tester, 'Import from ProPresenter');
    await settle(tester);
    expect(find.text('Replace the library with 1,340 presentations from ProPresenter?'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(core.requests.where((r) => r.hasImportPropresenter()), isEmpty);
    expect(find.byType(Sheet), findsOneWidget);
    await tapIn(tester, 'Import from ProPresenter');
    await settle(tester);
    await tester.tap(find.text('Import from ProPresenter').last);
    await settle(tester);
    expect(core.asked((r) => r.hasImportPropresenter() ? r : null), hasLength(1));
    expect(find.text('1,340 presentations imported. The library before it is saved as a backup.'), findsOneWidget);
    await done(tester);
  });

  testWidgets('A library replacement survives closing Settings and waits for a confirmed report', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await setupLoaded(tester);
    await tester.pumpWidget(app(show));
    await settle(tester);
    Future<void> backups() async {
      await ctrl(tester, LogicalKeyboardKey.comma);
      await settle(tester);
      await tapIn(tester, 'Import and backups');
      await settle(tester);
    }
    await backups();
    final pending = core.libraryReply = Completer<Response>();
    await tapIn(tester, 'Restore library');
    await settle(tester);
    await tester.tap(find.text('Restore library').last);
    await settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(find.byType(Sheet), findsNothing);
    await backups();
    expect(find.text('Restoring library…'), findsOneWidget);
    final actions = tester.widgetList<MpButton>(find.byType(MpButton)).where((b) =>
        b.label == 'Restore library' || b.label == 'Import from ProPresenter');
    expect(actions, hasLength(3));
    expect(actions.every((b) => b.onPressed == null), isTrue);
    await tapIn(tester, 'General');
    await settle(tester);
    pending.complete(Response(importReport: ImportReport(presentations: 27)));
    await settle(tester);
    expect(find.textContaining('Restored:'), findsNothing);
    await tapIn(tester, 'Import and backups');
    await settle(tester);
    expect(find.textContaining('Restored: 27 presentations.'), findsOneWidget);
    expect(core.requests.where((r) => r.hasRestoreBackup()), hasLength(1));

    core.libraryReply = Completer<Response>()..complete(Response(done: Done()));
    await tapIn(tester, 'Import from ProPresenter');
    await settle(tester);
    await tester.tap(find.text('Import from ProPresenter').last);
    await settle(tester);
    expect(find.textContaining('The booth did not confirm the change.'), findsOneWidget);
    expect(find.textContaining('presentations imported.'), findsNothing);
    expect(find.textContaining('Restored: 27'), findsNothing);
    await done(tester);
  });

  testWidgets('Screens in a compact short window, locked during a service', (tester) async {
    window(tester, const Size(1093, 566));
    final (show, _) = await setupLoaded(tester);
    show.onTelemetry(telemetry(slide: 1, item: 1));
    await tester.pumpWidget(app(show));
    await settle(tester);
    await ctrl(tester, LogicalKeyboardKey.digit4);
    await settle(tester);
    if (linux) await expectLater(find.byType(Overlay).first, matchesGoldenFile('goldens/screens_compact_short.png'));
    await done(tester);
  });

  testWidgets('Settings takes the keys from the current control and keeps the sidebar together', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await setupLoaded(tester);
    core.protocolMinor = 64;
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    core.sent.clear();
    Future<void> key(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }
    for (var i = 0; i < 3; i++) { await key(LogicalKeyboardKey.tab); }
    await ctrl(tester, LogicalKeyboardKey.comma);
    await tester.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      await key(LogicalKeyboardKey.tab);
      expect(FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<Sheet>(), isNotNull);
    }
    await key(LogicalKeyboardKey.enter);
    expect(find.text('Keyboard shortcuts'), findsOneWidget);
    expect(find.text('All shortcuts in Help').hitTestable(), findsOneWidget);
    await key(LogicalKeyboardKey.tab);
    await key(LogicalKeyboardKey.enter);
    expect(find.text('Increase contrast'), findsOneWidget);
    await key(LogicalKeyboardKey.escape);
    expect(find.byType(Sheet), findsNothing);
    expect(core.sent, isEmpty);
    await done(tester);
  }, variant: TargetPlatformVariant(<TargetPlatform>{TargetPlatform.macOS, TargetPlatform.windows}));

  testWidgets('Operator preferences follow the saved choice and leave Live undisturbed', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await setupLoaded(tester);
    core.protocolMinor = 64;
    show.onTelemetry(telemetry(slide: 2, item: 1));
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    core.sent.clear();
    const toggle = 'Use Ctrl+Tab to switch between Live and Edit';
    ModeTabs tabs() => tester.widget<ModeTabs>(find.byType(ModeTabs));
    await ctrl(tester, LogicalKeyboardKey.comma);
    await tester.pumpAndSettle();
    await tapIn(tester, 'Shortcuts');
    await tester.pumpAndSettle();
    expect(tabs().modeTab, isTrue);
    await ctrl(tester, LogicalKeyboardKey.tab);
    expect(tabs().mode, Mode.live);
    await tapIn(tester, toggle);
    await tester.pumpAndSettle();
    expect(tabs().modeTab, isFalse);
    expect(core.info.settings.operator.hasCtrlTab(), isTrue);
    await tapIn(tester, 'Appearance');
    await tester.pumpAndSettle();
    for (final option in ['115%', 'Increase contrast', 'Reduce motion']) {
      await tapIn(tester, option);
      await tester.pumpAndSettle();
    }
    final theme = MpTheme.of(tester.element(find.byType(Sheet)));
    expect(theme.textScale, closeTo(1.15, .001));
    expect(theme.highContrast && theme.reducedMotion, isTrue);
    expect(core.info.settings.operator.reduceMotion, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await ctrl(tester, LogicalKeyboardKey.tab);
    expect(tabs().mode, Mode.live);
    await tester.sendKeyEvent(LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    expect(tabs().mode, Mode.edit);
    await ctrl(tester, LogicalKeyboardKey.comma);
    await tester.pumpAndSettle();
    for (final section in ['Appearance', 'Shortcuts']) {
      await tapIn(tester, section);
      await tester.pumpAndSettle();
      await tapIn(tester, 'Restore defaults');
      await tester.pumpAndSettle();
    }
    expect(core.info.settings.operator.textPercent, 100);
    expect(core.info.settings.operator.reduceMotion || core.info.settings.operator.highContrast, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await ctrl(tester, LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(tabs().mode, Mode.live);
    expect(core.sent, isEmpty);
    await done(tester);
  }, variant: TargetPlatformVariant(<TargetPlatform>{TargetPlatform.macOS, TargetPlatform.windows}));

  testWidgets('The update action shows a complete label or the accessible badge after a resize', (tester) async {
    window(tester, const Size(1920, 1032));
    final (show, core) = await setupLoaded(tester);
    show.onTelemetry(telemetry(slide: 2, item: 1)..updateReady = '0.4.3');
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    final badge = find.byType(UpdateIcon);
    final label = find.text('Restart to update');
    final line = find.descendant(of: label, matching: find.byType(RichText));
    expect(tester.renderObject<RenderParagraph>(line).didExceedMaxLines, isFalse);
    final focus = Focus.of(tester.element(badge))..requestFocus();
    await tester.pump();
    tester.view.physicalSize = const Size(1366, 768);
    await tester.pumpAndSettle();
    expect(label, findsNothing);
    expect(badge, findsOneWidget);
    expect(focus.hasPrimaryFocus, isTrue);
    expect(find.bySemanticsLabel(RegExp(r'Restart to update.*0\.4\.3')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Restart to update?'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Restart to update?'), findsNothing);
    expect(core.requests.where((r) => r.hasApplyUpdate()), isEmpty);
    await done(tester);
  }, variant: TargetPlatformVariant(<TargetPlatform>{TargetPlatform.macOS, TargetPlatform.windows}));

  testWidgets('The Indonesian restart label fits the toolbar and wraps in narrow Settings', (tester) async {
    window(tester, const Size(1600, 900));
    final (show, core) = await setupLoaded(tester);
    core.info.settings.operator.language = 'id';
    core.info.update = UpdateState(version: '0.4.2', ready: '0.4.3');
    show.onTelemetry(telemetry()..updateReady = '0.4.3');
    await tester.pumpWidget(app(show, locale: const Locale('id')));
    await tester.pumpAndSettle();
    final action = find.text('Mulai ulang untuk memperbarui');
    final text = find.descendant(of: action, matching: find.byType(RichText));
    expect(tester.renderObject<RenderParagraph>(text).didExceedMaxLines, isFalse);
    // Still a wide window, but the translated action now needs more room than the rail has.
    tester.view.physicalSize = const Size(2000, 1000);
    tester.platformDispatcher.textScaleFactorTestValue = 1.25;
    await tester.pumpAndSettle();
    expect(action, findsNothing);
    expect(find.bySemanticsLabel(RegExp(r'Mulai ulang untuk memperbarui.*0\.4\.3')), findsOneWidget);
    tester.view.physicalSize = const Size(800, 768);
    tester.platformDispatcher.textScaleFactorTestValue = 2.25;
    await tester.pumpAndSettle();
    expect(action, findsNothing);
    await tester.tap(find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Pengaturan')));
    await tester.pumpAndSettle();
    await tapIn(tester, 'Pembaruan');
    await tester.pumpAndSettle();
    await tester.ensureVisible(action);
    await tester.pumpAndSettle();
    expect(tester.renderObject<RenderParagraph>(text).didExceedMaxLines, isFalse);
    expect(action.hitTestable(), findsOneWidget);
    await done(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('Settings lets an old test installation return to stable updates', (tester) async {
    window(tester, const Size(1024, 560));
    final (show, core) = await setupLoaded(tester);
    core.info.update = UpdateState(version: '0.4.15');
    core.info.settings.update = UpdateSettings(channel: 'beta');
    await tester.pumpWidget(app(show));
    await settle(tester);
    await ctrl(tester, LogicalKeyboardKey.comma);
    await settle(tester);
    await tapIn(tester, 'Updates');
    await settle(tester);
    await tapIn(tester, 'beta');
    await settle(tester);
    await tester.tap(find.text('Stable').last);
    await settle(tester);
    expect(core.info.settings.update.channel, 'stable');
    expect(find.text('Update channel'), findsNothing);
    expect(find.text('Update settings'), findsNothing);
    await done(tester);
  });

  testWidgets('Settings: updates and start at sign-in light up with the installer fields', (tester) async {
    // setUp's clock is Sunday 2026-12-13: Check for updates works on any day (owner)
    window(tester, const Size(1920, 1032));
    final (show, core) = await setupLoaded(tester);
    core.info = core.info.deepCopy()..update = UpdateState(version: '0.1.0-beta.1', checkedMs: Int64(1797062400000));
    await tester.pumpWidget(app(show));
    await settle(tester);
    await ctrl(tester, LogicalKeyboardKey.comma);
    await settle(tester);
    await tapIn(tester, 'Updates');
    await settle(tester);
    expect(find.text('Version 0.1.0-beta.1'), findsOneWidget);
    expect(find.text('myPresenter is up to date'), findsOneWidget);
    expect(find.bySemanticsLabel('Open the source code on GitHub in the browser'), findsOneWidget);
    if (linux) await expectLater(find.byType(Overlay).first, matchesGoldenFile('goldens/settings_updates.png'));
    await tapIn(tester, 'Check for updates');
    await settle(tester);
    expect(core.asked((r) => r.hasCheckForUpdates() ? r : null), hasLength(1));
    await tapIn(tester, 'General');
    await settle(tester);
    await tapIn(tester, 'Open myPresenter at sign-in');
    await settle(tester);
    expect(core.info.settings.startAtSignIn, isTrue);
    await done(tester);
  });

  test('a slot reads a field this copy of the generated code does not know', () {
    final known = Settings()..firstRun = true;
    expect(flagAt(known, 7), isTrue);
    final unknown = Settings();
    expect(reports(unknown, startAtSignInTag), isFalse);
    setFlagAt(unknown, startAtSignInTag, true);
    final back = Settings.fromBuffer(unknown.writeToBuffer());
    expect((reports(back, startAtSignInTag), flagAt(back, startAtSignInTag)), (true, true));
    // UpdateState { version = 1 } inside SetupInfo field 20, as the installer branch's core sends it
    final info = SetupInfo.fromBuffer([...SetupInfo(helpKey: true).writeToBuffer(), 0xa2, 0x01, 7, 0x0a, 5, ...'1.2.3'.codeUnits]);
    expect((reports(info, updateTag), textAt(info, updateTag, 1)), (true, '1.2.3'));
  });
}
