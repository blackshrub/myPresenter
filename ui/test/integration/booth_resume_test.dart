import 'dart:io';

import 'package:fixnum/fixnum.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/client.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart' as pb;
import 'package:mypresenter_ui/editors/stage_draw.dart' show StageSamples, stageElementView;
import 'package:mypresenter_ui/state/show.dart';

import '../support.dart' show songA;
import 'real_core.dart';

void main() {
  final binding = LiveTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  Future<void> until(WidgetTester t, String what, bool Function() ok) async {
    final timer = Stopwatch()..start();
    while (!ok()) {
      if (timer.elapsed.inSeconds >= 15) fail('Timed out waiting for $what');
      await t.pump(const Duration(milliseconds: 30));
    }
  }

  Future<(CoreClient, ShowController)> connect(WidgetTester t, int port, {void Function(pb.Telemetry)? observe}) async {
    late final ShowController show;
    final client = CoreClient(
      Uri.parse('ws://127.0.0.1:$port/api'),
      onSnapshot: (s) => show.onSnapshot(s),
      onEvent: (e) => show.onEvent(e),
      onTelemetry: (e) {
        show.onTelemetry(e);
        observe?.call(e);
      },
    );
    show = ShowController(client);
    await client.start();
    addTearDown(client.close);
    await until(t, 'booth', () => client.protocolMinor >= 49 && show.boothConnected);
    return (client, show);
  }

  Future<pb.Presentation> addServices(CoreClient client, List<String> ids) async {
    final song = songA();
    await client.request(pb.Request(editPresentation: pb.EditPresentation(
      id: song.id, ops: [pb.PresentationOp(replace: song)],
    )));
    for (final id in ids) {
      await client.request(pb.Request(editRundown: pb.EditRundown(id: id, replace: pb.Rundown(
        name: id,
        segments: [pb.Segment(
          id: 'worship', name: 'Worship',
          items: [pb.Item(id: 'opening', presentation: pb.PresentationItem(presentationId: song.id, name: song.name))],
        )],
      ))));
    }
    return song;
  }

  testWidgets(
    'Opening a library leaves its timers idle and a countdown respects its overrun setting',
    (t) async {
      final booth = await runCore(supervised: true);
      pb.Telemetry? first;
      final (_, show) = await connect(t, booth.port, observe: (v) => first ??= v);
      await until(t, 'first timer report', () => first != null);
      expect(show.lib.value.timers, containsAll(['Khotbah', 'Persembahan']));
      expect(first!.timers.where((x) => x.running), isEmpty);
      final field = pb.StageElementInfo(rect: [0, 0, 240, 80], link: pb.StageLink(timer: 'Khotbah'));
      Future<void> drawStageTimer() async {
        final samples = StageSamples(timers: {for (final x in show.timers.value) x.name: x.seconds});
        await t.pumpWidget(Directionality(
          textDirection: TextDirection.ltr,
          child: Center(child: stageElementView(field, 1, samples)),
        ));
      }
      await drawStageTimer();
      expect(find.text('40:00'), findsOneWidget, reason: 'Stage and its editor show the full countdown before the first start.');
      // The two countdowns in the test library have opposite overrun settings.
      for (final name in ['Persembahan', 'Khotbah']) {
        expect(await show.setTimeLeft(name, 1), isTrue);
        expect(await show.timer(name, pb.TimerOp.TIMER_OP_START), isTrue);
      }
      TimerView timer(String name) => show.timers.value.firstWhere((x) => x.name == name);
      await until(t, 'the second countdown to run over', () =>
          show.timers.value.any((x) => x.name == 'Khotbah' && x.seconds < 0));
      expect(timer('Khotbah').running, isTrue);
      await drawStageTimer();
      expect(find.textContaining('-00:'), findsOneWidget);
      expect(timer('Persembahan').seconds, 0);
      expect(timer('Persembahan').running, isFalse);
      expect(await show.setTimeLeft('Persembahan', 30), isTrue);
      await until(t, 'the stopped countdown to update', () => timer('Persembahan').seconds == 30);
      expect(timer('Persembahan').running, isFalse);
    },
    skip: noCore != null,
    timeout: const Timeout(Duration(minutes: 1)),
  );

  testWidgets(
    'Saved card settings apply on a repeat and on Next without leaving the live song',
    (t) async {
      final booth = await runCore(store: '');
      late pb.Telemetry state;
      final (client, show) = await connect(t, booth.port, observe: (v) => state = v);
      final song = await addServices(client, ['service']);
      pb.Rundown? plan() => show.lib.value.rundown('service');
      await until(t, 'new service', () => plan() != null);
      await show.selectPlaylist('service');
      await show.loadDoc(song.id);
      await until(t, 'selected service', () => show.air.value.playlist == 'service');
      final index = flat(plan()!).ids.indexOf('opening');
      await show.send(show.slideTarget(index, song.id, 6));
      await until(t, 'second chorus', () => show.air.value.slide == 6);
      final started = state.segment.started;
      final cardStarted = state.segment.itemStarted;
      Future<void> save(pb.Entrance entrance) async {
        final copy = pb.Rundown.fromBuffer(plan()!.writeToBuffer());
        final current = copy.revision;
        final card = copy.segments.single.items.single.presentation;
        card.displayOverride = pb.DisplayPreset(look: pb.LookInfo(
          id: 'card:opening', name: 'This song', entrance: entrance, entranceDurationMs: 1800,
        ));
        await client.request(pb.Request(editRundown: pb.EditRundown(
          id: copy.id, baseRevision: current, replace: copy,
        )));
        await until(t, 'saved', () => plan()!.revision == current + Int64.ONE);
        expect(plan()!.segments.single.items.single.presentation.displayOverride.look.entrance, entrance);
      }

      await save(pb.Entrance.ENTRANCE_WORDS);
      expect(state.entrance, pb.Entrance.ENTRANCE_NONE);
      expect(state.slide, 6);
      await show.send(show.slideTarget(index, song.id, 6));
      await until(t, 'same slide with new words', () => state.slide == 6 &&
          state.entrance == pb.Entrance.ENTRANCE_WORDS && state.transitionProgress > 0 && state.transitionProgress < 1);
      await save(pb.Entrance.ENTRANCE_LINES);
      expect(state.entrance, pb.Entrance.ENTRANCE_WORDS);
      final beforeNext = state.frame;
      final taken = await client.live(pb.LiveCommand(next: pb.Empty()));
      expect(taken.done.hasLiveFrame(), isTrue);
      await until(t, 'updated next slide', () => state.slide == 7 && state.entrance == pb.Entrance.ENTRANCE_LINES);
      expect(taken.done.liveFrame > beforeNext && state.frame >= taken.done.liveFrame, isTrue);
      show.cue.value = show.slideTarget(index, song.id, 8);
      await save(pb.Entrance.ENTRANCE_OFF);
      expect(show.cue.value?.index, 8);
      expect(show.cue.value?.expected?.revision, plan()!.revision);
      await show.send(show.cue.value!);
      await until(t, 'no animation', () => state.slide == 8 && state.entrance == pb.Entrance.ENTRANCE_NONE);
      expect(state.segment.started, started);
      expect(state.segment.itemStarted, cardStarted);
      expect(state.progress.itemId, 'opening');
    },
    skip: noCore != null,
    timeout: const Timeout(Duration(minutes: 1)),
  );

  testWidgets(
    'Selecting a saved position does not transfer the live tally between identical opening songs',
    (t) async {
      final booth = await runCore(store: '');
      final (client, show) = await connect(t, booth.port);
      final song = await addServices(client, ['morning', 'evening']);
      final (_, observer) = await connect(t, booth.port);
      await until(t, 'both services', () => show.lib.value.rundown('evening') != null &&
          observer.lib.value.rundown('evening') != null);
      await show.loadDoc(song.id);
      int opening(String id) => flat(show.lib.value.rundown(id)!).ids.indexOf('opening');
      for (final (id, page) in [('morning', 6), ('evening', 3)]) {
        await show.selectPlaylist(id);
        await until(t, 'selected $id', () => show.air.value.playlist == id && observer.air.value.playlist == id);
        await show.send(show.slideTarget(opening(id), song.id, page));
        await until(t, 'live $id', () => observer.liveSegment.value?.rundownId == id &&
            show.air.value.slide == page && observer.air.value.slide == page && show.pending.value == null);
      }
      await show.selectPlaylist('morning');
      await until(t, 'morning selected again', () =>
          show.air.value.playlist == 'morning' && observer.air.value.playlist == 'morning');
      for (final c in [show, observer]) {
        expect(c.place, opening('morning'));
        expect(c.air.value.slide, 3);
        expect(c.onAirItem, isNull);
        expect(c.onAirRundown?.id, 'evening');
        expect(c.onAirItemFor('evening'), opening('evening'));
      }
      await show.send(show.slideTarget(opening('morning'), song.id, 3), explicit: true);
      await until(t, 'same page taken in morning', () => observer.onAirRundown?.id == 'morning' &&
          observer.onAirItem == opening('morning'));
      expect(observer.onAirItemFor('evening'), isNull);
    },
    skip: noCore != null,
    timeout: const Timeout(Duration(minutes: 1)),
  );

  testWidgets(
    'A delayed take cannot target a different service with the same card and song IDs',
    (t) async {
      final booth = await runCore(store: '');
      final (client, show) = await connect(t, booth.port);
      final (other, _) = await connect(t, booth.port);
      final song = await addServices(client, ['morning', 'evening']);
      await until(t, 'both services', () => show.lib.value.rundown('evening') != null);
      await show.selectPlaylist('morning');
      await until(t, 'first service', () => show.air.value.playlist == 'morning');
      await show.loadDoc(song.id);
      final index = flat(show.lib.value.rundown('morning')!).ids.indexOf('opening');
      final page = show.slideTarget(index, song.id, 3).commands.single;
      final first = show.itemTarget(index)!.commands.single;
      await other.live(pb.LiveCommand(selectRundown: 'evening'));
      await until(t, 'other operator', () => show.air.value.playlist == 'evening');
      final stale = throwsA(isA<CoreError>().having((e) => e.code, 'code', pb.ErrorCode.ERROR_CODE_STALE_REVISION));
      await expectLater(client.live(page), stale);
      await expectLater(client.live(first), stale);
      expect(show.air.value.active, isFalse);
      await show.send(show.slideTarget(index, song.id, 3));
      await until(t, 'fresh take', () => show.air.value.slide == 3);
      expect(show.air.value.playlist, 'evening');
    },
    skip: noCore != null,
    timeout: const Timeout(Duration(minutes: 1)),
  );

  testWidgets(
    'Clearing the later service must not revive the earlier service after a restart',
    (t) async {
      final original = await runCore(store: '');
      final (client, show) = await connect(t, original.port);
      final song = await addServices(client, ['morning', 'evening']);
      await until(t, 'both services', () => show.lib.value.rundown('evening') != null);
      await show.loadDoc(song.id);
      for (final entry in {'morning': 3, 'evening': 7}.entries) {
        await show.selectPlaylist(entry.key);
        await until(t, 'selected service', () => show.air.value.playlist == entry.key);
        final i = flat(show.lib.value.rundown(entry.key)!).ids.indexOf('opening');
        await show.send(show.slideTarget(i, song.id, entry.value));
        await until(t, 'confirmed slide', () => show.air.value.slide == entry.value);
        await t.pump(const Duration(milliseconds: 250));
      }
      await show.clear(pb.Layer.LAYER_SLIDE);
      await until(t, 'cleared service', () => show.air.value.slide == null);
      await t.pump(const Duration(milliseconds: 450));
      await client.close();
      original.process.kill(ProcessSignal.sigkill);
      await original.process.exitCode;
      final restarted = await runCore(store: '', dir: original.dir, write: false);
      final (_, restored) = await connect(t, restarted.port);
      await until(t, 'both services from disk', () => restored.lib.value.rundown('evening') != null);
      for (final id in ['morning', 'evening']) {
        final progress = restored.lib.value.rundown(id)!.progress;
        expect(progress.itemId, 'opening', reason: 'Keep the card history for $id');
        expect(progress.hasResume(), isFalse, reason: 'No obsolete resume for $id');
      }
      expect(restored.resumeOffer.value, isNull);
      expect(restored.air.value.active, isFalse);
    },
    skip: noCore != null,
    timeout: const Timeout(Duration(minutes: 2)),
  );

  testWidgets(
    'A supervised retake keeps hidden screens and a manual restart waits for a take',
    (t) async {
      final started = DateTime.now().millisecondsSinceEpoch;
      final original = await runCore(store: '');
      final (client, show) = await connect(t, original.port);
      final song = await addServices(client, ['service']);
      await until(t, 'new service', () => show.lib.value.rundown('service') != null);
      await show.selectPlaylist('service');
      await client.live(
        pb.LiveCommand(
          goSlide: pb.GoSlide(presentationId: song.id, itemId: 'opening', index: 6),
        ),
      );
      await until(t, 'second chorus', () => show.air.value.slide == 6);
      await t.pump(const Duration(milliseconds: 450));
      final screen = show.lib.value.contentScreens.first.id;
      await show.setOutputVisible(screen, false);
      await until(t, 'output hidden after the take', () => show.hiddenOutputs.value.contains(screen));
      await show.setStandby(true);
      await until(t, 'standby', () => show.standby.value);
      await t.pump(const Duration(milliseconds: 450));
      await client.close();
      original.process.kill(ProcessSignal.sigkill);
      await original.process.exitCode;

      final retakenAt = DateTime.now().millisecondsSinceEpoch;
      final automatic = await runCore(store: '', dir: original.dir, write: false, takeAgainSince: started);
      final (supervisor, retaken) = await connect(t, automatic.port);
      await until(t, 'retake', () => retaken.air.value.slide == 6);
      expect(retaken.hiddenOutputs.value, contains(screen));
      expect(retaken.standby.value, isTrue);
      await t.pump(const Duration(milliseconds: 450));
      await supervisor.close();
      automatic.process.kill(ProcessSignal.sigkill);
      await automatic.process.exitCode;

      final restarted = await runCore(store: '', dir: original.dir, write: false);
      final (controller, restored) = await connect(t, restarted.port);
      await until(t, 'resume offer', () => restored.resumeOffer.value != null);
      final saved = restored.resumeOffer.value!;
      expect(saved.progress.resume.confirmedMs.toInt(), greaterThanOrEqualTo(retakenAt));
      expect(saved.progress.resume.occurrence, 2);
      expect(saved.progress.resume.hidden, contains(screen));
      expect(restored.air.value.active, isFalse);
      expect(restored.standby.value, isTrue);
      expect(await restored.prepareRecovery(saved), isFalse);
      await restored.setOutputVisible(screen, false);
      await until(t, 'output hidden before resuming', () => restored.hiddenOutputs.value.contains(screen));
      await restored.loadDoc(song.id);
      expect(await restored.prepareRecovery(saved), isTrue);
      expect(restored.air.value.active, isFalse);
      expect(restored.cue.value!.index, 6);
      await restored.send(restored.cue.value!);
      await until(t, 'confirmed position', () => restored.air.value.slide == 6);
      expect(restored.hiddenOutputs.value, contains(screen));
      expect(restored.standby.value, isFalse);
      await controller.close();
    },
    skip: noCore != null,
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
