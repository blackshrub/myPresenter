import 'dart:io';

import 'package:fixnum/fixnum.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide Action, Element;
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart' hide Align;
import 'package:mypresenter_ui/health/gauge.dart';
import 'package:mypresenter_ui/health/health.dart';
import 'package:mypresenter_ui/health/panel.dart';
import 'package:mypresenter_ui/l10n/strings.dart';
import 'package:mypresenter_ui/state/show.dart';

import 'support.dart';

class _SignalShow extends ShowController {
  _SignalShow(super.core);
  @override
  bool remoteReadOnly = false;
}

Future<void> finish(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 10));
}

void main() {
  setUpAll(loadFonts);
  test('Only a local idle operator can start a Preview signal test', () async {
    final core = FakeCore()..protocolMinor = 62;
    final show = _SignalShow(core)..onSnapshot(sundayRundownSnapshot());
    final health = HealthController(show);
    addTearDown(health.dispose);
    final live = rundownTelemetry()
      ..boothSecond = 36000
      ..segment = SegmentState(segmentId: 'g3', rundownId: 'r1', itemId: 'i3');
    show.onTelemetry(live);
    expect(health.canTestSignal, isFalse, reason: 'Clearing the picture does not end the service.');
    show.onTelemetry(live.deepCopy()..progress = RundownProgress(run: 2));
    expect(health.canTestSignal, isTrue, reason: 'The previous segment remains after Start over.');
    show.pending.value = show.slideTarget(2, 'a', 0);
    expect(health.canTestSignal, isFalse);
    show.pending.value = null;
    show.remoteReadOnly = true;
    expect(health.canTestSignal, isFalse);
    expect(health.canCaptureProgram, isFalse);
    core.answer = (request) => fail('The observer cannot ask for a Program image.');
    expect(await health.programReturn('Main camera'), isNull);
  });

  testWidgets('Two deliberate steps depend on consecutive confirmed positions', (t) async {
    final (show, core) = await loadedRundown(t, fake: FakeCore()..protocolMinor = 62);
    show.onTelemetry(
      rundownTelemetry(slide: 0)
        ..cuePreview = CuePreview(
          itemId: 'i3',
          presentationId: 'a',
          slide: 2,
          position: Int64(123),
          revision: Int64.ONE,
          presentationRevision: Int64.ONE,
        ),
    );
    final changed = rundownTelemetry(slide: 0)..cuePreview = show.air.value.preview!.deepCopy();
    changed.cuePreview.revision = Int64(7);
    show.onTelemetry(changed);
    expect(show.next, isNull);
    show.onTelemetry(changed.deepCopy()..cuePreview.revision = Int64.ONE);
    expect(show.next?.index, 2);
    await show.goNext();
    await show.goNext();
    expect(core.sent.first.hasNext(), isTrue);
    expect(core.sent.map((c) => c.expected.fromPosition.toInt()), [123, 124]);
    await finish(t);
  });

  testWidgets('Steps in the song still on air never target the selected service’s saved card', (t) async {
    final (show, core) = await loadedRundown(t, fake: FakeCore()..protocolMinor = 63);
    final frame = rundownTelemetry(slide: 2)
      ..segment = SegmentState(rundownId: 'evening', segmentId: 'g3', itemId: 'i3')
      ..cuePreview = CuePreview(itemId: 'i3', presentationId: 'a', slide: 3, position: Int64(90),
        revision: Int64.ONE, presentationRevision: Int64.ONE);
    show.onTelemetry(frame);
    expect(show.place, isNotNull);
    expect(show.liveItem, isNull);
    expect(show.next?.item, isNull);
    expect(show.next?.index, 3);
    await show.goNext();
    await show.goPrevious();
    expect(core.sent.first.hasNext(), isTrue);
    expect(core.sent.last.hasPrevious(), isTrue);
    expect(core.sent.map((c) => c.expected.rundownId), ['r1', 'r1']);
    expect(core.sent.map((c) => c.expected.fromPosition.toInt()), [90, 91]);
    await finish(t);
  });

  testWidgets('A service with no saved card can receive a preview while another service is on air', (t) async {
    final (show, core) = await loadedRundown(t, fake: FakeCore()..protocolMinor = 63);
    show.onTelemetry(rundownTelemetry(item: '', done: const [], slide: 2)
      ..segment = SegmentState(rundownId: 'evening', segmentId: 'g3', itemId: 'i3')
      ..cuePreview = CuePreview(itemId: 'i3', presentationId: 'a', slide: 3, position: Int64(90),
          revision: Int64.ONE, presentationRevision: Int64.ONE));
    expect(show.place, isNull);
    expect(show.liveItem, isNull);
    expect(show.next?.index, 3);
    expect(core.sent, isEmpty);
    await finish(t);
  });

  testWidgets('Space leaves a repeating segment at its last slide while the timer goes round', (t) async {
    window(t, const Size(1366, 768));
    final (show, core) = await loadedRundown(t, fake: FakeCore()..protocolMinor = 79);
    show.onTelemetry(rundownTelemetry(id: 'b', item: 'i5', slide: 2)
      ..advanceAt = 8
      ..segment = SegmentState(rundownId: 'r1', segmentId: 'g3', itemId: 'i5', nextItemId: 'i3',
          advancing: true, media: SegmentMedia(advance: true, repeat: true))
      ..cuePreview = CuePreview(itemId: 'i6', presentationId: 'b', slide: 0,
          position: Int64(7), revision: Int64.ONE, presentationRevision: Int64.ONE));
    await t.pumpWidget(app(show));
    await t.pumpAndSettle();
    final ids = show.lib.value.rundown('r1')!.segments.expand((g) => g.items).map((i) => i.id).toList();
    String? card(Target? target) => target == null ? null : ids[[
      for (final (i, item) in show.playlist!.items.indexed) if (!item.hasHeader()) i].indexOf(target.item!)];
    expect(card(show.next), 'i6');
    expect(card(show.automaticNext), 'i3');
    expect(find.text('When the time runs out, “Lagu Pembuka” goes on air'), findsOneWidget);
    expect(find.textContaining('In 8s'), findsNothing, reason: 'the timer does not take the next segment');
    await t.sendKeyEvent(LogicalKeyboardKey.space);
    expect(core.sent.single.hasNext(), isTrue);
    expect(core.sent.single.expected.fromPosition, Int64(7));
    await finish(t);
  });

  for (final (lang, again) in [('en', 'Cleared · Music starts again'), ('id', 'Dikosongkan · Musik mulai lagi')]) {
    testWidgets('After Clear all, Next says that the music starts again ($lang)', (t) async {
      window(t, const Size(1366, 768));
      final (show, _) = await loadedRundown(t, fake: FakeCore()..protocolMinor = 79);
      final cleared = rundownTelemetry()
        ..segment = SegmentState(rundownId: 'r1', segmentId: 'g3', itemId: 'i3')
        ..cuePreview = CuePreview(itemId: 'i3', presentationId: 'a', slide: 1, restore: true, restartsMusic: true,
            position: Int64(7), revision: Int64.ONE, presentationRevision: Int64.ONE);
      show.onTelemetry(cleared);
      await t.pumpWidget(app(show, locale: Locale(lang)));
      await t.pumpAndSettle();
      expect(find.textContaining(again), findsOneWidget);
      show.onTelemetry(cleared.deepCopy()..cuePreview.restartsMusic = false);
      await t.pumpAndSettle();
      expect(find.textContaining(again), findsNothing);
      await finish(t);
    });
  }

  testWidgets('Return from a reading follows only the confirmed visit and segment', (t) async {
    final (show, core) = await loadedRundown(t, fake: FakeCore()..protocolMinor = 62);
    Telemetry verse(int position, {String card = 'i3', int revision = 1}) =>
        rundownTelemetry(id: 'r', item: 'i4', slide: 1)
          ..cuePreview = CuePreview(
            position: Int64(position),
            revision: Int64(revision),
            returnItemId: card,
            returnSlide: 2,
          );
    show.onTelemetry(verse(123));
    final back = show.interruptedPage!;
    expect(back.expected!.fromPosition, Int64(123));
    show.clickCues = true;
    show.resumePage(back);
    expect(show.cue.value, back);
    show.onTelemetry(verse(124));
    expect(show.cue.value, isNull);
    show.resumePage(back);
    expect(show.cue.value, isNull);
    show.onTelemetry(verse(125, revision: 2));
    expect(show.interruptedPage, isNull);
    show.onTelemetry(verse(126, card: 'i6'));
    expect(show.interruptedPage, isNull);
    expect(core.sent, isEmpty);
    await finish(t);
  });

  for (final forward in [true, false]) {
    testWidgets('Two quick ${forward ? 'Next' : 'Previous'} steps return to the interrupted song', (t) async {
      final (show, core) = await loadedRundown(t, fake: FakeCore()..protocolMinor = 62);
      await show.loadDoc('r');
      show.onTelemetry(rundownTelemetry(id: 'r', item: 'i4', slide: 1)
        ..cuePreview = CuePreview(
          itemId: 'i4', presentationId: 'r', slide: 2, presentationRevision: Int64.ONE,
          returnItemId: 'i3', returnSlide: 3, position: Int64(44), revision: Int64.ONE,
        ));
      final step = forward ? show.goNext : show.goPrevious;
      await step();
      final back = forward ? show.next : show.previous;
      expect(back?.presentationId, 'a');
      expect(back?.index, 3);
      await step();
      expect(core.sent.map((c) => c.expected.fromPosition.toInt()), [44, 45]);
      expect(forward ? core.sent.last.hasNext() : core.sent.last.hasPrevious(), isTrue);
      await finish(t);
    });
  }

  testWidgets('An unconfirmed reading cannot cross a card boundary on a second key', (t) async {
    final (show, core) = await loadedRundown(t, fake: FakeCore()..protocolMinor = 62);
    await show.loadDoc('r');
    show.onTelemetry(rundownTelemetry(slide: 2)
      ..cuePreview = CuePreview(position: Int64(44), revision: Int64.ONE));
    final index = show.liveItem! + 1;
    show.pending.value = show.slideTarget(index, 'r', 2)..expected!.temporaryReading = true;
    await show.goNext();
    show.pending.value = show.slideTarget(index, 'r', 0)..expected!.temporaryReading = true;
    await show.goPrevious();
    expect(core.sent, isEmpty);
    await finish(t);
  });

  testWidgets('Changing an estimate does not start Stage or skip a clip', (t) async {
    final core = FakeCore()..protocolMinor = 62;
    final plan = sundayRundownSnapshot();
    final doc = plan.rundowns.first;
    doc.startMinute = 1430;
    doc.targetEndMinute = 15;
    for (final it in doc.segments.expand((s) => s.items)) {
      it.durationSeconds = 120;
    }
    final video = Item(
      id: 'test-video',
      durationSeconds: 600,
      media: MediaItem(name: 'Kesaksian', path: 'story.mp4', standalone: true),
    );
    doc.segments[3].items.add(video);
    final c = ShowController(core)..onSnapshot(plan);
    await t.pump();
    final live = rundownTelemetry(slide: 1)
      ..time = 100
      ..boothSecond = 86340
      ..segment = SegmentState(segmentId: 'g3', rundownId: 'r1', itemId: 'i3', itemStarted: 40);
    c.onTelemetry(live);
    final at = ServiceTiming.from(c)!;
    expect(at.finishWithout(video), at.finish! - 600);
    expect(at.target, 86400 + 900);
    expect(c.skipped.value, isEmpty);
    expect(core.sent, isEmpty);
    c.onTelemetry(live.deepCopy()..segment.estimatedSeconds = 1020);
    expect(ServiceTiming.from(c)!.finish, at.finish! + 900);
    c.onTelemetry(live.deepCopy()..cuePreview = CuePreview(revision: Int64(2)));
    expect(ServiceTiming.from(c), isNull);
    expect(await c.changeRun(at, SegmentControl_Action.CHANGE_ESTIMATE, seconds: 900), isFalse);
    c.onTelemetry(live.deepCopy()..cuePreview = CuePreview(revision: Int64.ONE));
    expect(ServiceTiming.from(c)!.finish, at.finish);
    expect(core.sent, isEmpty);
    await finish(t);
  });

  for (final lang in ['id', 'en']) {
    testWidgets('Signal path and video cue in $lang', (t) async {
      final locale = Locale(lang);
      final s = await S.delegate.load(locale);
      final scale = lang == 'id' ? 1.3 : 1.0;
      window(t, const Size(1366, 768), text: scale);
      final core = FakeCore()..protocolMinor = 62;
      final c = _SignalShow(core)..onSnapshot(sundayRundownSnapshot());
      core.sent.clear();
      await t.pump();
      final stamp = Int64(DateTime.now().millisecondsSinceEpoch);
      final live = rundownTelemetry(slide: 0)
        ..wallClockMs = stamp
        ..boothSecond = 36000
        ..cuePreview = CuePreview(
          itemId: 'i2',
          presentationId: 'media-item:i2',
          slide: 0,
          video: true,
          seconds: 138,
          position: Int64(5),
          revision: Int64.ONE,
        );
      c.onTelemetry(live);
      final source = StudioSource(
        app: StudioApp.STUDIO_APP_OBS,
        setUp: true,
        reachable: true,
        program: 'Main camera',
        observedAtMs: stamp,
        streaming: true,
        paths: [
          SignalPath(
            screenId: 'bc',
            input: 'Lyrics',
            source: 'BOOTH (myPresenter Broadcast)',
            senderObserved: true,
            lastVideoMs: 22,
            receivers: 1,
            hidden: true,
            muted: true,
          ),
        ],
      );
      final report = HealthReport(score: 100, checkedMs: stamp, level: HealthLevel.HEALTH_LEVEL_OK, sources: [source]);
      final jpeg = File('test/fixtures/media-poster.jpg').readAsBytesSync();
      core.answer = (r) => r.hasGetHealth()
          ? Response(health: report)
          : r.hasMediaPoster()
          ? Response(mediaPoster: MediaPoster(jpeg: jpeg, duration: 138, hasAudioTrack: true))
          : null;
      await t.pumpWidget(app(c, locale: locale));
      await t.pumpAndSettle();
      expect(find.textContaining(s.cuePlayVideo), findsWidgets);
      expect(find.textContaining(' · ${s.audio}'), findsWidgets);
      await t.tap(find.byType(HealthGauge));
      await t.pumpAndSettle();
      Future<void> press(String label) async {
        await t.ensureVisible(find.text(label).first);
        await t.pumpAndSettle();
        await t.tap(find.text(label).first);
        await t.pumpAndSettle();
      }

      await press(s.signalPath);
      expect(find.text(s.signalHidden), findsOneWidget);
      await press(s.signalCapture);
      expect(find.text(s.signalNoPreview), findsOneWidget);
      c.remoteReadOnly = true;
      c.onTelemetry(live.deepCopy()..boothSecond = 36001);
      await t.pumpAndSettle();
      expect(find.text(s.signalCapture), findsNothing);
      expect(find.text(s.signalHidden), findsOneWidget);
      c.onTelemetry(
        live.deepCopy()
          ..wallClockMs = stamp + Int64(20000)
          ..boothSecond = 36020,
      );
      await t.pumpAndSettle();
      expect(find.text(s.signalStale), findsOneWidget);
      expect(find.text(s.signalHidden), findsNothing);
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(find.byType(HealthPanel), findsNothing);
      expect(core.sent, isEmpty);
      await finish(t);
    });
  }
}
