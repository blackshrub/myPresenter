// The Help panel on a fake core that streams the assistant's answers: the guide's drift check, the
// panel's golden, the approval guarantees (nothing runs without the click, the click runs exactly the
// shown set, a changed plan needs a new approval, a removal asks twice, nothing runs while another
// confirmation is open), the keys, the emergency card and the local log.
import 'dart:async';
import 'dart:io';
import 'dart:ui' show AppExitResponse, PointerDeviceKind;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/client.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart';
import 'package:mypresenter_ui/design/widgets.dart' show KeyCap, MpButton, Pressable, Tag;
import 'package:mypresenter_ui/help/guide.dart' show searchGuide;
import 'package:mypresenter_ui/help/help_controller.dart';
import 'package:mypresenter_ui/l10n/strings_en.dart';
import 'package:mypresenter_ui/settings/setup.dart';
import 'package:mypresenter_ui/show/chrome.dart' show clockNow;
import 'package:mypresenter_ui/state/show.dart';

import '../tool/gen_guide.dart' as gen;
import 'support.dart';

/// A fake core whose assistant answers are pushed by the test.
class HelpCore extends FakeCore implements HelpSource {
  final _answers = StreamController<HelpAnswer>.broadcast(sync: true);
  @override
  Stream<HelpAnswer> get helpAnswers => _answers.stream;
  final asked = <AskHelp>[];
  final requests = <Request>[];
  Diagnosis Function(HelpSymptom)? diagnosis;
  bool rejectLive = false;

  @override
  Future<Response> live(LiveCommand c) {
    if (!rejectLive) return super.live(c);
    sent.add(c);
    return Future.error(CoreError(ErrorCode.ERROR_CODE_REJECTED, 'Unavailable output'));
  }

  HelpCore() {
    answer = (r) {
      requests.add(r);
      if (r.hasAskHelp()) {
        asked.add(r.askHelp);
        return Response(done: Done());
      }
      if (r.hasDiagnose()) return Response(diagnosis: diagnosis?.call(r.diagnose.symptom) ?? Diagnosis());
      return null;
    };
  }

  void say(String text, {HelpProposal? proposal, bool done = false}) {
    final id = asked.last.askId;
    _answers.add(HelpAnswer(askId: id, text: text));
    if (done || proposal != null) _answers.add(HelpAnswer(askId: id, done: true, proposal: proposal));
  }
}

class _HelpClient extends CoreClient {
  _HelpClient() : super(Uri.parse('ws://127.0.0.1/'));
  final booth = HelpCore();
  String epoch = 'first';
  @override
  String get session => epoch;
  @override
  Stream<HelpAnswer> get helpAnswers => booth.helpAnswers;
  @override
  Future<Response> request(Request r, {Duration timeout = const Duration(seconds: 5)}) =>
      booth.request(r, timeout: timeout);
  @override
  Future<Response> live(LiveCommand c) => booth.live(c);
}

HelpAction look(String name) => HelpAction(
  kind: HelpActionKind.HELP_ACTION_KIND_SET_LOOK,
  name: name,
  live: true,
  liveCommand: LiveCommand(setLook: name),
);

HelpAction message(String text) => HelpAction(
  kind: HelpActionKind.HELP_ACTION_KIND_STAGE_MESSAGE,
  text: text,
  live: true,
  liveCommand: LiveCommand(stageMessage: StageMessage(text: text)),
);

Future<(ShowController, HelpCore)> start(WidgetTester tester, {Size size = const Size(1920, 1032)}) async {
  window(tester, size);
  final core = HelpCore();
  final show = ShowController(core)..onSnapshot(snapshot());
  show.onTelemetry(telemetry(slide: 2, item: 1));
  core.sent.clear();
  await tester.pumpWidget(app(show));
  await tester.pump();
  return (show, core);
}

Future<void> openHelp(WidgetTester tester) async {
  await tester.tap(find.text('Help').first);
  await tester.pump();
  await tester.pump();
}

Future<void> askQ(WidgetTester tester, String q) async {
  await tester.enterText(find.byType(EditableText).last, q);
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pump();
}

Future<void> exitAfterHelp(WidgetTester tester) async {
  AppExitResponse? response;
  tester.binding.handleRequestAppExit().then((value) => response = value);
  // Writes complete in real time. Pump their continuations on the widget test clock.
  final elapsed = Stopwatch()..start();
  while (response == null && elapsed.elapsed < const Duration(seconds: 5)) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2)));
    await tester.pump();
  }
  expect(response, AppExitResponse.exit);
}

void main() {
  setUpAll(loadFonts);
  setUp(() {
    clockNow = () => DateTime(2026, 12, 13, 7, 30, 15); // the title bar clock, pinned for the golden
    EditableText.debugDeterministicCursor = true;
  });
  final log = File('${Directory.systemTemp.createTempSync('mp-help').path}/help-log.jsonl');
  setUp(() => helpLogPath = log.path);

  test('an unwritable log does not block the next decision or app exit', () async {
    final core = HelpCore();
    final show = ShowController(core)..onSnapshot(snapshot());
    final help = HelpController(show, confirmation: ValueNotifier<Object?>(null), workspace: () => 'show');
    addTearDown(help.dispose);
    final file = File('${log.parent.path}/recovered.jsonl')..createSync();
    helpLogPath = '${file.path}/no-directory.jsonl';
    help.cancel(Proposal(HelpProposal(id: 'lost')));
    helpLogPath = file.path;
    help.cancel(Proposal(HelpProposal(id: 'saved')));
    expect(await help.didRequestAppExit(), AppExitResponse.exit);
    expect(file.readAsLinesSync().single, contains('"proposal":"saved"'));
  });

  test('a guide search lists the page with the words side by side first', () {
    expect(searchGuide('id', 'Ikuti teks').first.title, 'Preset tampilan');
    expect(searchGuide('id', 'Baris yang Anda ketik').first.title, 'Preset tampilan');
    expect(searchGuide('en', 'Typed lines').first.title, 'Display presets');
    for (final lang in ['id', 'en']) {
      expect(searchGuide(lang, 'audio').first.slug, '07-audio', reason: 'a matching heading precedes incidental mentions');
    }
  });

  test('guide.g.dart matches docs/guide', () {
    // Git on Windows checks files out with CRLF; compare the text, not the line endings.
    String lf(String s) => s.replaceAll('\r\n', '\n');
    expect(lf(File('lib/help/guide.g.dart').readAsStringSync()), lf(gen.generate(Directory('../docs/guide'))));
  });

  testWidgets('The guide opens at the matching paragraph and clearing keeps the keyboard in search', (tester) async {
    final (_, core) = await start(tester, size: const Size(1024, 560));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).last, 'guide');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Help · Guide'));
    await tester.pumpAndSettle();
    final input = find.byType(EditableText).last;
    final field = tester.getSemantics(input).id;
    // A replacement semantics node creates a new, empty input in Chromium.
    for (final query in ['f', 'fu', 'full scale']) {
      await tester.enterText(input, query);
      await tester.pump();
      expect(tester.getSemantics(input).id, field, reason: 'Typing must keep the same web input when Clear appears.');
    }
    await tester.pumpAndSettle();
    final paragraph = find.text('Clip shows when the sound reached full scale.', findRichText: true).hitTestable();
    expect(paragraph, findsOneWidget);
    await tester.tap(find.text('Keys'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guide'));
    await tester.pumpAndSettle();
    expect(paragraph, findsOneWidget);
    final hits = searchGuide('en', 'Live');
    await tester.enterText(input, 'Live');
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    final selected = find.widgetWithText(Pressable, hits[1].title);
    expect(tester.widget<Pressable>(selected).selected, isTrue);
    expect(tester.widget<EditableText>(input).focusNode.hasFocus, isTrue);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(tester.widget<Pressable>(selected).selected, isTrue);
    expect(tester.widget<EditableText>(input).focusNode.hasFocus, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(tester.widget<Pressable>(find.widgetWithText(Pressable, hits.first.title)).selected, isTrue);
    await tester.enterText(input, 'unknownxyz');
    await tester.pumpAndSettle();
    expect(find.textContaining('No results for'), findsOneWidget);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(tester.widget<EditableText>(input).focusNode.hasFocus, isTrue);
    final beforeClear = tester.getSemantics(input).id;
    final clear = find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Clear search'));
    expect(tester.getSemantics(clear).rect.size, tester.getSize(clear));
    final mouse = await tester.startGesture(tester.getCenter(clear), kind: PointerDeviceKind.mouse);
    await tester.pump();
    expect(tester.widget<EditableText>(input).focusNode.hasPrimaryFocus, isTrue,
        reason: 'Pressing Clear must not disconnect the editor before the click.');
    await mouse.up();
    await mouse.removePointer();
    await tester.pumpAndSettle();
    expect(tester.getSemantics(input).id, beforeClear);
    expect(tester.widget<EditableText>(input).focusNode.hasFocus, isTrue);
    expect(find.text('How myPresenter works').hitTestable(), findsWidgets);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(EditableText), findsNothing);
    expect(core.sent, isEmpty);
  });

  testWidgets('a guide subheading shows as a heading, without its ### marks', (tester) async {
    await start(tester, size: const Size(1024, 560));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).last, 'guide');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Help · Guide'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).last, 'Speaker initials');
    await tester.pumpAndSettle();
    expect(find.text('Fill a text from the rundown'), findsOneWidget);
    expect(find.textContaining('###', findRichText: true), findsNothing);
  });

  testWidgets('a guide link reveals the matching topic and Enter keeps the article open', (tester) async {
    final (_, core) = await start(tester, size: const Size(1024, 560));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '?');
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    await askQ(tester, 'Check a screen');
    core.say('[Check the monitors](14-previews.md)', done: true);
    await tester.pumpAndSettle();
    final link = find.widgetWithText(Pressable, 'Check the monitors');
    expect(tester.getSemantics(link).label, 'Check the monitors');
    final target = tester.getRect(link);
    expect(target.height, greaterThanOrEqualTo(24));
    await tester.tapAt(Offset(target.center.dx, target.top + 1));
    await tester.pumpAndSettle();
    final topic = find.text('Screens in the On air pane').hitTestable();
    expect(topic, findsNWidgets(2), reason: 'both the selected topic and the article title are visible');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(topic, findsNWidgets(2));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(topic, findsNothing);
    expect(core.sent, isEmpty);
  });

  testWidgets('Ask follows a new question but preserves the reading position in a streaming answer', (tester) async {
    final (_, core) = await start(tester, size: const Size(1024, 560));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '?');
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    const question = 'How do I put a Bible verse on screen?';
    await tester.tap(find.text(question));
    await tester.pumpAndSettle();
    expect(core.asked.single.question, question);
    core.say(List.generate(42, (i) => '${i + 1}. Read this step.').join('\n'));
    await tester.pumpAndSettle();
    final scroll = Scrollable.of(tester.element(find.text(question))).position;
    expect(scroll.extentAfter, 0);
    scroll.jumpTo(100);
    await tester.pump();
    core.say('\n43. Check the result.', done: true);
    await tester.pumpAndSettle();
    expect(scroll.pixels, 100);
    await askQ(tester, 'How do I clear?');
    await tester.pumpAndSettle();
    expect(scroll.extentAfter, 0);
    expect(core.sent, isEmpty);
  });

  testWidgets('the answer streams in, a proposal waits for the click, and Run runs exactly its actions', (tester) async {
    final (show, core) = await start(tester);
    await openHelp(tester);
    expect(find.text('How do I put a Bible verse on screen?'), findsOneWidget, reason: 'suggested first questions');

    await askQ(tester, 'Change to the scripture look and tell the stage 5 minutes');
    expect(core.asked.single.question, 'Change to the scripture look and tell the stage 5 minutes');
    expect(core.asked.single.workspace, 'show');
    core.say('I propose two changes');
    await tester.pump();
    expect(find.textContaining('I propose two'), findsOneWidget);
    expect(find.text('Writing the answer…'), findsOneWidget);
    core.say('.', proposal: HelpProposal(id: 'p1', actions: [look('Ayat'), message('5 menit lagi')]));
    await tester.pump();
    expect(find.text('Apply preset “Ayat”. The screens change immediately.'), findsOneWidget);
    expect(find.text('Show “5 menit lagi” on Stage'), findsOneWidget);
    expect(find.widgetWithText(Tag, 'Live'), findsWidgets, reason: 'the actions on air carry the LIVE marker');

    // a typed "yes" is a new question, never an approval
    await askQ(tester, 'yes');
    expect(core.asked.length, 2);
    expect(core.sent, isEmpty, reason: 'no action without the click');
    expect(core.asked.last.history.length, 2, reason: 'the conversation goes with the question');

    await tester.tap(find.text('Run'));
    await tester.pumpAndSettle();
    expect(core.sent, [LiveCommand(setDisplayPreset: 'Ayat'), LiveCommand(stageMessage: StageMessage(text: '5 menit lagi'))]);
    expect(find.text('Done: Apply preset “Ayat”. The screens change immediately.'), findsOneWidget);
    expect(find.text('Run'), findsNothing, reason: 'one approval, one run');
    await exitAfterHelp(tester);
    final events = log.readAsLinesSync().map((l) => RegExp(r'"event":"(\w+)"').firstMatch(l)![1]).toList();
    expect(events, containsAllInOrder(['proposed', 'approved', 'done', 'done']));
    await tester.pump(const Duration(seconds: 10)); // the status line's 8 s
  });

  testWidgets('a refused live action never reports success in Help or the action log', (tester) async {
    final (show, core) = await start(tester);
    await openHelp(tester);
    await askQ(tester, 'Show a message on Stage');
    final action = message('Bersiap');
    core.say('One change.', proposal: HelpProposal(id: 'refused', actions: [action]));
    await tester.pumpAndSettle();
    core.rejectLive = true;
    await tester.tap(find.text('Run'));
    await tester.pumpAndSettle();
    expect(core.sent, [LiveCommand(stageMessage: StageMessage(text: 'Bersiap'))]);
    expect(show.note.value?.note, Note.refused);
    expect(find.text(SEn().helpRan(describe(SEn(), action))), findsNothing);
    expect(find.textContaining('Unavailable output'), findsWidgets);
    await exitAfterHelp(tester);
    final events = log.readAsLinesSync().where((l) => l.contains('"proposal":"refused"')).toList();
    expect(events.last, contains('"event":"failed"'));
    expect(events.any((e) => e.contains('"event":"done"')), isFalse);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('a late or repeated answer cannot replace a newer proposal or reopen a closed one', (tester) async {
    final core = HelpCore();
    final show = ShowController(core)..onSnapshot(snapshot());
    final h = HelpController(show, confirmation: ValueNotifier<Object?>(null), workspace: () => 'show');
    addTearDown(h.dispose);
    final first = await h.ask('Use Ayat');
    final earlier = core.asked.last.askId;
    final latest = await h.ask('Use Khotbah instead');
    final last = core.asked.last.askId;
    core.say('Latest', proposal: HelpProposal(id: 'latest', actions: [look('Khotbah')]));
    core._answers.add(HelpAnswer(askId: earlier, done: true, proposal: HelpProposal(id: 'old', actions: [look('Ayat')])));
    expect(first.proposal?.phase, Phase.replaced);
    expect(latest.proposal?.open, isTrue);
    h.cancel(latest.proposal!);
    core._answers.add(HelpAnswer(askId: last, done: true, proposal: HelpProposal(id: 'dup', actions: [look('Ayat')])));
    expect(latest.proposal?.phase, Phase.cancelled);

    await h.ask('One more question');
    final stale = core.asked.last.askId;
    h.newConversation();
    final fresh = await h.ask('Ask again');
    core.say('New conversation', proposal: HelpProposal(id: 'new', actions: [look('Khotbah')]));
    core._answers.add(HelpAnswer(askId: stale, done: true, proposal: HelpProposal(id: 'late', actions: [look('Ayat')])));
    expect(fresh.proposal?.open, isTrue);
    expect(h.turns, [fresh]);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('a lost connection ends the stream and a late proposal cannot survive reconnect', (tester) async {
    final (_, core) = await start(tester);
    await openHelp(tester);
    await askQ(tester, 'Use Ayat');
    core.say('Checking.');
    await tester.pump();
    expect(find.text(SEn().helpWriting), findsOneWidget);
    core.link.value = Link.lost;
    await tester.pump();
    expect(find.text(SEn().helpWriting), findsNothing);
    expect(find.text(SEn().helpCoreLost), findsOneWidget);
    core.link.value = Link.ok;
    core.say('Old answer', proposal: HelpProposal(id: 'after-loss', actions: [look('Ayat')]));
    await tester.pump();
    expect(find.text('Run'), findsNothing);
    expect(core.sent, isEmpty);
    await askQ(tester, 'Try again');
    core.say('New answer', proposal: HelpProposal(id: 'new', actions: [look('Ayat')]));
    await tester.pumpAndSettle();
    expect(find.text('Run').hitTestable(), findsOneWidget);
  });

  testWidgets('a booth restart retires open approvals and stops a running sequence', (tester) async {
    final core = _HelpClient()..link.value = Link.ok;
    final show = ShowController(core)..onSnapshot(snapshot());
    final h = HelpController(show, confirmation: ValueNotifier<Object?>(null), workspace: () => 'show');
    final old = await h.ask('Change the look');
    core.booth.say('One change.', proposal: HelpProposal(id: 'old', actions: [look('Ayat')]));
    show.onSnapshot(snapshot());
    expect(old.proposal!.open, isTrue, reason: 'another snapshot from the same process is safe');
    core.epoch = 'second';
    show.onSnapshot(snapshot());
    await h.run(old.proposal!, SEn());
    expect(core.booth.sent, isEmpty, reason: 'a click already queued must not hit the replacement booth');
    final next = await h.ask('Change and send');
    expect(core.booth.asked.last.history, isEmpty);
    core.booth.say('Two changes.', proposal: HelpProposal(id: 'new', actions: [look('Ayat'), message('Stop')]));
    core.booth.hold = true;
    final running = h.run(next.proposal!, SEn());
    expect(core.booth.sent, hasLength(1));
    core.epoch = 'third';
    show.onSnapshot(snapshot());
    core.booth.release();
    await running;
    expect(core.booth.sent, hasLength(1), reason: 'the second action belongs to the previous booth');
    expect(show.note.value, isNull, reason: 'the late reply cannot create a receipt on the new booth');
    expect(next.proposal!.phase, Phase.failed);
    h.dispose();
    await core.close();
  });

  testWidgets('audio approvals preserve other settings and reject a changed target', (tester) async {
    final core = HelpCore();
    final show = ShowController(core)..onSnapshot(snapshot());
    final audio = AudioSettings(output: 'original', gainDb: -12, delayMs: 33, ndi: true);
    final before = Settings(audio: audio, frameRate: '30');
    var current = before.deepCopy()
      ..frameRate = '60'
      ..audio.output = 'new device';
    var writes = 0;
    core.answer = (r) {
      if (r.hasGetSetup()) return Response(setup: SetupInfo(settings: current.deepCopy()));
      if (r.hasSetSettings()) {
        current = r.setSettings.settings.deepCopy();
        writes++;
        return Response(setup: SetupInfo(settings: current.deepCopy()));
      }
      return Response(done: Done());
    };
    final setup = SetupController(show);
    addTearDown(setup.dispose);
    await tester.pump();
    final h = HelpController(show, confirmation: ValueNotifier<Object?>(null),
        workspace: () => 'show', onSettingsSaved: setup.acceptSettings);
    final gain = HelpAction(kind: HelpActionKind.HELP_ACTION_KIND_SET_SETTING,
        name: 'audio_gain_db', text: '-3', target: '-12', settings: before.deepCopy()..audio.gainDb = -3);
    final delay = HelpAction(kind: HelpActionKind.HELP_ACTION_KIND_SET_SETTING,
        name: 'audio_delay_ms', text: '150', target: '33', settings: before.deepCopy()..audio.delayMs = 150);
    final p = Proposal(HelpProposal(id: 'audio', actions: [gain, delay]));
    final approval = h.run(p, SEn());
    final preference = setup.save((s) => s.audio.ndi = false);
    await approval;
    expect(await preference, isTrue);
    expect(p.phase, Phase.done);
    expect(current.audio.ndi, isFalse);
    expect(setup.settings, current);
    expect(current.frameRate, '60');
    expect(current.audio.output, 'new device');
    expect(current.audio.gainDb, -3, reason: 'the second action must not restore the first gain');
    expect(current.audio.delayMs, 150);
    current.audio.gainDb = -6;
    final stale = Proposal(HelpProposal(id: 'stale', actions: [gain]));
    await h.run(stale, SEn());
    expect(stale.phase, Phase.failed);
    expect(stale.results.single.text, SEn().helpSettingChanged);
    expect(current.audio.gainDb, -6);
    expect(writes, 3);
    h.dispose();
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('a changed plan needs a new approval; a removal asks twice', (tester) async {
    final (show, core) = await start(tester);
    await openHelp(tester);
    await askQ(tester, 'scripture look');
    core.say('One change.', proposal: HelpProposal(id: 'p1', actions: [look('Ayat')]));
    await tester.pump();
    await askQ(tester, 'no, Khotbah instead');
    core.say('One change.', proposal: HelpProposal(id: 'p2', actions: [look('Khotbah')]));
    await tester.pump();
    expect(find.text('A newer proposal replaced this one'), findsOneWidget);
    expect(find.text('Run'), findsOneWidget, reason: 'only the new proposal can run');
    await tester.tap(find.text('Run'));
    await tester.pumpAndSettle();
    expect(core.sent, [LiveCommand(setDisplayPreset: 'Khotbah')]);

    final pl = show.lib.value.playlist('pl')!;
    final remove = HelpAction(
      kind: HelpActionKind.HELP_ACTION_KIND_REMOVE_ITEM,
      name: 'Lagu Kedua',
      position: 3,
      destructive: true,
      editPlaylist: EditPlaylist(id: 'pl', baseRevision: pl.revision, ops: [PlaylistOp(remove: 2)]),
    );
    await askQ(tester, 'remove the second song');
    core.say('One change.', proposal: HelpProposal(id: 'p3', actions: [remove]));
    await tester.pumpAndSettle();
    final before = core.requests.where((r) => r.hasEditPlaylist()).length;
    final first = tester.getRect(find.widgetWithText(MpButton, 'Run'));
    await tester.tap(find.text('Run'));
    await tester.pumpAndSettle();
    expect(find.text('Remove this card from the rundown?'), findsOneWidget);
    expect(core.requests.where((r) => r.hasEditPlaylist()).length, before, reason: 'the first click only asks again');
    final red = DefaultTextStyle.of(tester.element(find.text('Remove card'))).style.color!;
    expect(red.r, greaterThan(red.g * 1.6));
    expect(tester.getRect(find.widgetWithText(MpButton, 'Remove card')).overlaps(first), isFalse);
    expect(Focus.of(tester.element(find.text('Cancel'))).hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Remove card'), findsNothing);
    expect(core.requests.where((r) => r.hasEditPlaylist()).length, before);
    await askQ(tester, 'remove the second song');
    core.say('One change.', proposal: HelpProposal(id: 'p4', actions: [remove]));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Run'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove card'));
    await tester.pump();
    expect(core.requests.where((r) => r.hasEditPlaylist()).length, before + 1);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('Undo in Help cannot replace a later rundown edit', (tester) async {
    final (show, core) = await loadedRundown(tester, fake: HelpCore());
    final h = HelpController(show, confirmation: ValueNotifier<Object?>(null), workspace: () => 'edit');
    addTearDown(h.dispose);
    final before = show.lib.value.rundown('r1')!;
    var writes = 0;
    void publish(Rundown next) {
      next.revision = show.lib.value.rundown('r1')!.revision + 1;
      show.onEvent(Event(rundownChanged: RundownChanged(id: next.id, revision: next.revision, rundown: next)));
    }
    core.answer = (r) {
      if (!r.hasEditRundown()) return null;
      writes++;
      final next = r.editRundown.replace.deepCopy();
      publish(next);
      return Response(done: Done(id: next.id, revision: next.revision));
    };
    final after = before.deepCopy();
    after.segments[2].items.removeAt(1);
    final proposal = Proposal(HelpProposal(id: 'r', actions: [HelpAction(
      kind: HelpActionKind.HELP_ACTION_KIND_REMOVE_ITEM,
      name: 'Reading',
      destructive: true,
      editRundown: EditRundown(id: before.id, baseRevision: before.revision, replace: after),
    )]));
    await h.run(proposal, SEn());
    await h.run(proposal, SEn());
    expect(writes, 1);
    final elsewhere = show.lib.value.rundown('r1')!.deepCopy()..name = 'Renamed elsewhere';
    publish(elsewhere);
    await show.undo();
    expect(writes, 1);
    expect(show.lib.value.rundown('r1')!.name, 'Renamed elsewhere');
    expect(show.note.value?.note, Note.planChanged);
    await tester.pump(const Duration(seconds: 10));
  });

  test('nothing runs while a confirmation is open elsewhere', () async {
    final core = HelpCore();
    final show = ShowController(core)..onSnapshot(snapshot());
    core.sent.clear();
    final held = ValueNotifier<Object?>('a held change in Edit');
    final h = HelpController(show, confirmation: held, workspace: () => 'edit');
    final p = Proposal(HelpProposal(id: 'p', actions: [look('Ayat')]));
    await h.run(p, SEn());
    expect((p.blocked, p.phase), (true, Phase.pending));
    expect(core.sent, isEmpty);
    held.value = null;
    await h.run(p, SEn());
    expect(core.sent, [LiveCommand(setDisplayPreset: 'Ayat')]);
  });

  testWidgets('keys: ? and F9 open Help, F1 still clears, Space stays with Help, Esc gives the keys back', (tester) async {
    final (show, core) = await start(tester);
    // closed: the show keeps every key
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(core.sent.length, 1, reason: 'Space sends the next slide while Help is closed');
    core.sent.clear();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '?');
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    await tester.pump();
    expect(find.text('Press Esc to close Help. The output controls stay active.'), findsOneWidget);

    // The Next button remains clickable. The guarded shortcuts are absent.
    expect(find.text('F8'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.sendKeyEvent(LogicalKeyboardKey.f8);
    expect(core.sent, isEmpty);
    await tester.sendKeyEvent(LogicalKeyboardKey.f1);
    await tester.pump();
    expect(core.sent, [LiveCommand(clear_8: Layer.LAYER_ALL)]);

    // F9 works while typing: Emergency
    await tester.sendKeyEvent(LogicalKeyboardKey.f9);
    await tester.pump();
    await tester.pump();
    expect(find.text('Blank or black screen'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.text('Blank or black screen'), findsNothing);
    core.sent.clear();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(core.sent.length, 1, reason: 'Esc gave the keys back to the show');
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('Help draws inline arrow shortcuts even when the operator font lacks arrows', (tester) async {
    await start(tester);
    await openHelp(tester);
    await tester.tap(find.text('Keys'));
    await tester.pumpAndSettle();
    for (final key in ['→', '←']) {
      expect(find.byWidgetPredicate((w) => w is KeyCap && w.keys == key), findsOneWidget);
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('emergency checks the core now, even with a cached reply', (tester) async {
    final (_, core) = await start(tester, size: const Size(1024, 560));
    final s = SEn();
    core.roundTrip.value = const Duration(milliseconds: 12345);
    core.diagnosis = (_) => throw CoreError(ErrorCode.ERROR_CODE_CORE_UNAVAILABLE, 'timed out');
    await tester.sendKeyEvent(LogicalKeyboardKey.f9);
    await tester.pumpAndSettle();
    await tester.tap(find.text(s.helpSymFrozen));
    await tester.pumpAndSettle();
    expect(find.text(s.lostBanner).hitTestable(), findsOneWidget);
    expect(find.textContaining('The core answers in'), findsNothing);

    core.diagnosis = (_) => Diagnosis();
    await tester.tap(find.text(s.helpOtherSymptoms));
    await tester.pumpAndSettle();
    await tester.tap(find.text(s.helpSymFrozen));
    await tester.pumpAndSettle();
    expect(find.text(s.helpCoreAnswers(12345)), findsNothing);
    expect(find.textContaining('The core answers in').hitTestable(), findsOneWidget);
    expect(core.requests.where((r) => r.hasDiagnose()).map((r) => r.diagnose.symptom),
        [HelpSymptom.HELP_SYMPTOM_FROZEN, HelpSymptom.HELP_SYMPTOM_FROZEN]);
    expect(core.asked, isEmpty);
    expect(core.sent, isEmpty);
  });

  testWidgets('emergency refuses a changed fix and checks the exact slide after a take', (tester) async {
    final (show, core) = await start(tester);
    final h = HelpController(show, confirmation: ValueNotifier<Object?>(null), workspace: () => 'show');
    addTearDown(h.dispose);
    final s = SEn();
    var serial = 0;
    int? current = 3;
    core.diagnosis = (_) => Diagnosis(causes: [
      if (current == null)
        HelpCause(kind: HelpCauseKind.HELP_CAUSE_KIND_NOTHING_ON_AIR)
      else
        HelpCause(
          kind: HelpCauseKind.HELP_CAUSE_KIND_ON_AIR, name: 'Lagu Pembuka', number: current,
          fix: HelpProposal(id: 'check-${serial++}', actions: [
            HelpAction(kind: HelpActionKind.HELP_ACTION_KIND_PREVIOUS, name: 'Lagu Pembuka',
                position: current - 1, live: true, liveCommand: LiveCommand(previous: Empty())),
          ]),
        ),
    ]);
    Future<void> check() => h.diagnose(HelpSymptom.HELP_SYMPTOM_WRONG_SLIDE, 'Wrong slide on air');
    await check();
    current = 4; // Another operator took a slide before Enter.
    final stale = h.runFix(s);
    await tester.pump();
    expect(core.sent, isEmpty);
    await stale;
    expect(h.emergency!.fix, isNull);
    expect(h.emergency!.fixed, isFalse);

    for (final after in <int?>[null, 4, 2]) {
      current = 3;
      core.sent.clear();
      await check();
      final run = h.runFix(s);
      await tester.pump();
      expect(core.sent, hasLength(1));
      current = after;
      await tester.pump(const Duration(milliseconds: 500));
      await run;
      expect(h.emergency!.fixed, after == 2);
      expect(h.emergency!.fix, isNull);
      await tester.pump(const Duration(seconds: 10));
    }
  });

  testWidgets('emergency: the cause and effect are in view before Enter, Esc cancels and the check confirms a fix', (tester) async {
    final (show, core) = await start(tester, size: const Size(1024, 560));
    core.diagnosis = (s) => Diagnosis(
      causes: [
        if (core.sent.isEmpty)
          HelpCause(
            kind: HelpCauseKind.HELP_CAUSE_KIND_SLIDE_CLEARED,
            name: 'Lagu Pembuka',
            number: 3,
            fix: HelpProposal(
              id: 'f1',
              actions: [
                HelpAction(
                  kind: HelpActionKind.HELP_ACTION_KIND_SHOW_SLIDE,
                  name: 'Lagu Pembuka',
                  position: 3,
                  live: true,
                  liveCommand: LiveCommand(goSlide: GoSlide(presentationId: 'a', index: 2, item: 1)),
                ),
              ],
            ),
          ),
      ],
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.f9);
    await tester.pump();
    await tester.pump();
    Rect target(String label) => tester.getRect(find.ancestor(of: find.text(label), matching: find.byType(Pressable)).first);
    final lastRow = target(SEn().helpSymStage);
    await tester.tap(find.text('Blank or black screen'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Slide cleared (F2) · “Lagu Pembuka”, slide 3').hitTestable(), findsOneWidget);
    expect(find.text('Show slide 3 of “Lagu Pembuka” again').hitTestable(), findsOneWidget);
    expect(find.text('Run').hitTestable(), findsOneWidget);
    expect(target('Run').top, greaterThan(lastRow.bottom), reason: 'a second click on Stage must not approve a live fix');
    expect(find.text('Cancel').hitTestable(), findsOneWidget);
    expect(find.text(SEn().helpEscCancel), findsOneWidget);
    expect(find.text(SEn().helpOutputKeys), findsOneWidget);
    expect(core.sent, isEmpty, reason: 'never auto-run');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text(SEn().helpCancelled).hitTestable(), findsOneWidget);
    expect(find.text('Run'), findsNothing);
    expect(core.sent, isEmpty);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter); // Other problems
    await tester.pumpAndSettle();
    expect(find.text(SEn().helpEmergencyIntro), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter); // first symptom
    await tester.pumpAndSettle();
    expect(find.text('Run').hitTestable(), findsOneWidget);
    expect(core.sent, isEmpty);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter); // Run has the focus
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(core.sent, [LiveCommand(goSlide: GoSlide(presentationId: 'a', index: 2, item: 1))]);
    expect(find.text('Fixed. The slide is on air again.').hitTestable(), findsOneWidget);
    expect(find.text(SEn().helpNoCause), findsNothing);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('no key, offline and the core not answering say so plainly', (tester) async {
    final (show, core) = await start(tester);
    await openHelp(tester);
    await askQ(tester, 'How do I clear?');
    core._answers.add(HelpAnswer(askId: core.asked.last.askId, done: true, problem: HelpProblem.HELP_PROBLEM_NO_KEY));
    await tester.pump();
    expect(find.textContaining('The assistant needs an Anthropic key.'), findsOneWidget);
    await askQ(tester, 'again');
    core._answers.add(HelpAnswer(askId: core.asked.last.askId, done: true, problem: HelpProblem.HELP_PROBLEM_OFFLINE));
    await tester.pump();
    expect(find.textContaining('The assistant is offline.'), findsOneWidget);
    core.link.value = Link.lost;
    core.answer = (r) => throw CoreError(ErrorCode.ERROR_CODE_CORE_UNAVAILABLE, 'not connected');
    await askQ(tester, 'and now?');
    await tester.pump();
    expect(find.textContaining('The core isn’t responding.'), findsOneWidget);
  });

  testWidgets('golden: the Help panel answering, with a proposal', (tester) async {
    final (show, core) = await start(tester);
    await openHelp(tester);
    await askQ(tester, 'How do I put a Bible verse on screen?');
    core.say('1. Press Ctrl+K.\n2. Type the reference, for example Yoh 3:16-18.\n3. Press Enter.\n\n'
        'The passage becomes the next card in the rundown. Choose a Bible in **Translation**.', done: true);
    await askQ(tester, 'Apply the Ayat preset');
    core.say('This changes the display preset on every screen.', proposal: HelpProposal(id: 'p', actions: [look('Ayat')]));
    await tester.pumpAndSettle();
    await expectLater(find.byType(Overlay).first, matchesGoldenFile('goldens/help_panel.png'));
  }, skip: !Platform.isLinux); // goldens are Linux renders
}
