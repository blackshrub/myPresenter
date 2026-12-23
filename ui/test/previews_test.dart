import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart';
import 'package:mypresenter_ui/api/preview_pacing.dart';
import 'package:mypresenter_ui/platform/monitor_native.dart';
import 'package:mypresenter_ui/show/chrome.dart' show Mode;
import 'package:mypresenter_ui/show/previews.dart';
import 'package:mypresenter_ui/state/show.dart' show ShowController;

import 'support.dart';

void main() {
  test('Web waits for repeated lag and recovers in steps without a new measurement request', () {
    final pacing = PreviewPacing();
    addTearDown(pacing.dispose);
    var updates = 0;
    pacing.addListener(() => updates++);
    // Clocks are unrelated. One delayed picture must not replace the feed.
    pacing.frame(0, 621.0);
    pacing.frame(300, 621.1);
    pacing.frame(325, 621.3);
    expect(pacing.value, PreviewSize.normal);
    for (var i = 4; i < 7; i++) {
      pacing.frame(i * 100 + 200, 621 + i / 10);
    }
    expect(pacing.value, PreviewSize.reduced);
    pacing.liveResponse(1000, const Duration(milliseconds: 590));
    expect(updates, 1, reason: 'do not renegotiate while switching feeds');
    pacing.liveResponse(3000, const Duration(milliseconds: 540));
    expect(pacing.value, PreviewSize.small);
    for (var i = 3; i <= 13; i++) { pacing.frame(i * 1000, 621.0 + i); }
    expect(pacing.value, PreviewSize.reduced);
    for (var i = 14; i <= 23; i++) { pacing.frame(i * 1000, 621.0 + i); }
    expect(pacing.value, PreviewSize.normal);
    expect(updates, 4);
    pacing.liveResponse(25000, const Duration(milliseconds: 500));
    pacing.reset();
    expect(pacing.value, PreviewSize.normal);
  });

  test('A sustained Web delay is not a new optimum after the feed changes size', () {
    final pacing = PreviewPacing();
    addTearDown(pacing.dispose);
    final requests = <PreviewSize>[];
    pacing.addListener(() => requests.add(pacing.value));
    pacing.frame(0, 400);
    var tick = 0;
    void sample(int lag, int count) {
      for (var i = 0; i < count; i++) {
        tick++;
        pacing.frame(tick * 1000 + lag, 400.0 + tick);
      }
    }
    sample(240, 25);
    expect(requests, [PreviewSize.reduced]);
    sample(620, 1);
    sample(220, 1);
    expect(pacing.value, PreviewSize.reduced);
    sample(640, 25);
    expect(requests, [PreviewSize.reduced, PreviewSize.small]);
    sample(220, 25);
    expect(requests, [PreviewSize.reduced, PreviewSize.small, PreviewSize.reduced]);
    // The queued 220 ms drains when delivery catches up. At the tenth
    // sample only 9.78 seconds have passed on the browser's clock.
    sample(0, 10);
    expect(pacing.value, PreviewSize.reduced);
    sample(0, 1);
    expect(pacing.value, PreviewSize.normal);
  });

  test('A clock that runs 0.01% faster for two hours does not cause a network alarm', () {
    final pacing = PreviewPacing();
    addTearDown(pacing.dispose);
    for (var i = 0; i < 7200; i++) {
      pacing.frame(i * 1000 + i ~/ 10, 620.0 + i);
    }
    expect(pacing.value, PreviewSize.normal);
  });

  test('Web quality preserves the exact Next commands and never enlarges a request', () {
    final original = PreviewRequest(screenId: 'screen', width: 640, height: 360, maxFps: 30,
      next: [LiveCommand(goSlide: GoSlide())]);
    final limited = PreviewSize.small.limit(original);
    expect((limited.width, limited.height, limited.maxFps), (256, 160, 2));
    expect(limited.next, original.next);
    expect((original.width, original.height, original.maxFps), (640, 360, 30));
    final small = PreviewRequest(width: 100, height: 80, maxFps: 1);
    expect(PreviewSize.normal.limit(small), small);
  });

  test('Web stops hidden pictures but keeps a detached monitor, never its draft', () {
    final pictures = [
      for (final id in ['scr', 'bc', 'st']) (id, PreviewRequest(screenId: id)),
      ('next', PreviewRequest(screenId: 'scr', next: [LiveCommand(goSlide: GoSlide())])),
    ];
    List<String> visible(bool hidden, {String? detached, Set<String> muted = const {}}) =>
        PreviewSize.normal.visible(pictures, tabHidden: hidden, detached: detached, hiddenOutputs: muted)
            .map((entry) => entry.$1).toList();
    expect(visible(true), isEmpty);
    expect(visible(true, detached: 'scr'), ['scr']);
    expect(visible(true, detached: 'scr', muted: {'scr'}), isEmpty);
    expect(visible(false, muted: {'scr'}), ['bc', 'st', 'next']);
    expect(visible(false), ['scr', 'bc', 'st', 'next']);
  });

  testWidgets('A detached monitor reports the last copied frame, even after the texture closes', (tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    var frameMs = 0;
    messenger.setMockMethodCallHandler(previewChannel, (call) async {
      expect(call.method, 'popout');
      final args = call.arguments as List<Object?>;
      return args.first == 'update' ? frameMs : true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(previewChannel, null));
    final window = MonitorWindow();
    expect(await window.open('Broadcast', 'Full screen', 'Pin', 'Return'), isTrue);
    expect(await window.update(17, 'Broadcast', false), isTrue);
    expect(window.lastFrame, isNull);
    frameMs = 1785601234567;
    await window.update(17, 'Broadcast', false);
    await tester.pump(const Duration(seconds: 5));
    expect(await window.update(null, 'Lost', false), isTrue);
    expect(window.lastFrame?.millisecondsSinceEpoch, frameMs);
    frameMs = -1;
    expect(await window.update(null, 'Lost', false), isFalse);
  });

  // One test: a second one in this file would await previewTexturesAvailable, completed in the first
  // test's fake zone, and never resume.
  testWidgets('Live restores the three monitors while a preset draft stays open and adds a connected laptop',
      (tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(previewChannel, (call) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(previewChannel, null));
    final core = FakeCore();
    final snap = snapshot();
    snap.playlists.single.items.add(PlaylistItem(laptop: "Speaker's laptop"));
    final card = snap.playlists.single.items.length - 1;
    final show = ShowController(core)..onSnapshot(snap);
    await tester.pump();
    final sent = <List<PreviewRequest>>[];
    List<String> ids(List<PreviewRequest> previews) => [for (final p in previews) p.screenId];
    core.answer = (r) {
      if (!r.hasSetPreviews()) return null;
      sent.add(r.setPreviews.previews);
      return Response();
    };
    final mode = ValueNotifier(Mode.live);
    final monitors = Previews(show, mode);
    addTearDown(() {
      monitors.dispose();
      mode.dispose();
    });
    await monitors.start();
    await tester.pump();
    expect(ids(sent.single), ['scr', 'bc', 'st']);
    mode.value = Mode.edit;
    monitors.only.value = const [];
    await tester.pump();
    expect(ids(sent.last), ['scr'], reason: 'the footer of Edit still shows what is on air');
    expect(sent.last.single.width, 160);
    mode.value = Mode.live;
    await tester.pump();
    expect(sent.last, sent.first);
    // The hidden editor can still finish loading or change its selected screen.
    monitors.only.value = [('bg', PreviewRequest(screenId: 'bg'))];
    await tester.pump();
    expect(sent, hasLength(3));
    mode.value = Mode.edit;
    await tester.pump();
    expect(ids(sent.last), ['bg', 'scr']);
    mode.value = Mode.live;
    await tester.pump();
    expect(sent.last, sent.first);
    // The laptop card in Live shows the connected laptop before the operator takes it.
    LaptopStatus status(LaptopState state) => LaptopStatus(code: '4821', url: 'https://presenter.gkbj.org/laptop', state: state);
    show.onTelemetry(telemetry()..laptop = status(LaptopState.LAPTOP_STATE_CONNECTING));
    await tester.pump();
    expect(sent.last, hasLength(3), reason: 'no picture yet: the card would show the slide on air');
    show.onTelemetry(telemetry()..laptop = status(LaptopState.LAPTOP_STATE_CONNECTED));
    await tester.pump();
    final laptop = sent.last.last;
    expect(sent.last, hasLength(4));
    expect(laptop.screenId, 'scr');
    expect(laptop.next, show.itemTarget(card)!.commands);
    expect(laptop.maxFps, 15);
    show.onTelemetry(telemetry()..laptop = status(LaptopState.LAPTOP_STATE_CONNECTING));
    await tester.pump();
    expect(sent.last, hasLength(4), reason: 'a dropped laptop keeps its last picture while it connects again');
    show.onTelemetry(telemetry()..laptop = status(LaptopState.LAPTOP_STATE_WAITING));
    await tester.pump();
    expect(sent.last, hasLength(3), reason: 'the speaker stopped sharing');
  });
}
