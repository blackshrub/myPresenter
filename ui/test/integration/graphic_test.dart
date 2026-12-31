import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/client.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart';
import 'package:mypresenter_ui/state/show.dart';

import 'real_core.dart';
import 'shm.dart';

void main() {
  final binding = LiveTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets(
    'A timed name changes only Broadcast and clears without a slide command',
    (tester) async {
      final fixture = '${Directory.current.parent.path}/core/tests/data/church-autolook.json';
      final port = await startCore(library: fixture);
      late final ShowController show;
      final client = CoreClient(
        Uri.parse('ws://127.0.0.1:$port/api'),
        onSnapshot: (v) => show.onSnapshot(v),
        onEvent: (v) => show.onEvent(v),
        onTelemetry: (v) => show.onTelemetry(v),
      );
      show = ShowController(client);
      await client.start();
      addTearDown(client.close);
      Future<void> until(String what, bool Function() ready) async {
        final timer = Stopwatch()..start();
        while (!ready()) {
          if (timer.elapsed.inSeconds > 15) fail('Timed out waiting for $what');
          await tester.pump(const Duration(milliseconds: 40));
        }
      }

      await until('screen list', () => show.boothConnected && show.lib.value.screens.isNotEmpty);
      String id(String name) => show.lib.value.screens.singleWhere((s) => s.name == name).id;
      final response = await client.request(
        Request(
          setPreviews: SetPreviews(
            previews: [
              for (final name in ['Broadcast', 'Screen', 'Stage Screen'])
                PreviewRequest(screenId: id(name), width: 640, height: 360, maxFps: 15),
            ],
          ),
        ),
      );
      final displays = response.previews.previews.map(ShmPreview.open).toList();
      for (final monitor in displays) {
        addTearDown(monitor.close);
      }
      await until('first pictures', () => displays.every((p) => p.sequence >= 2));
      final before = displays.map((p) => p.latest()!).toList();
      final initial = show.air.value;
      final graphic = LiveGraphic(
        screenId: id('Broadcast'),
        headline: 'Pdt. Andreas Gunawan',
        detail: 'Gembala Sidang',
        seconds: 3,
      );
      expect(await show.takeGraphic(graphic), isTrue);
      await until('confirmed graphic', () => show.air.value.graphic?.headline == graphic.headline);
      await tester.pump(const Duration(milliseconds: 550));
      final image = displays.first.latest()!;
      expect(frameDiff(before[0], image), greaterThan(0.4));
      final half = image.length ~/ 2;
      expect(frameDiff(before[0].sublist(0, half), image.sublist(0, half)), 0);
      expect(frameDiff(before[1], displays[1].latest()!), 0);
      // A clock may change on stage. The entire graphic area must stay clean.
      final stage = displays.last;
      final start = (stage.info.height * .74).floor() * stage.info.width * 4;
      expect(frameDiff(before.last.sublist(start), stage.latest()!.sublist(start)), 0);
      expect(show.air.value.slide, initial.slide);
      expect(show.air.value.presentationId, initial.presentationId);
      await until('expiry', () => show.air.value.graphic == null);
      await until('blank broadcast', () => frameDiff(before[0], displays[0].latest()!) == 0);
      final held = LiveGraphic(screenId: graphic.screenId, headline: 'Same speaker', top: true);
      expect(await show.takeGraphic(held), isTrue);
      await until('first title', () => show.air.value.graphic?.headline == held.headline);
      final first = show.air.value.graphic!;
      expect(first.takeId, isNotEmpty);
      expect(first.top, isTrue);
      await until('graphic above the lyrics', () =>
          frameDiff(before[0].sublist(0, half), displays.first.latest()!.sublist(0, half)) > 0.4);
      expect(frameDiff(before[0].sublist(half), displays.first.latest()!.sublist(half)), 0);
      await show.clear(Layer.LAYER_PROPS);
      await until('clear titles', () => show.air.value.graphic == null);
      await show.undo(fromLive: true);
      await until('restore title', () => show.air.value.graphic != null);
      expect(show.air.value.graphic!.takeId, isNot(first.takeId));
      expect(show.air.value.graphic!.headline, held.headline);
      await show.clear(Layer.LAYER_PROPS);
      await until('clear restored title', () => show.air.value.graphic == null);
      expect(await show.takeGraphic(held), isTrue);
      await until('repeat visit', () => show.air.value.graphic != null && show.air.value.graphic!.takeId != first.takeId);
      final second = show.air.value.graphic!;
      await show.undo(fromLive: true);
      await expectLater(
        client.live(LiveCommand(prop: Prop(on: false, graphic: first))),
        throwsA(isA<CoreError>().having((e) => e.code, 'code', ErrorCode.ERROR_CODE_STALE_REVISION)),
      );
      expect(show.air.value.graphic, second);
      expect(await show.hideGraphic(second), isTrue);
      await until('hidden current title', () => show.air.value.graphic == null);
      await until('broadcast recovered', () => frameDiff(before[0], displays[0].latest()!) == 0);
      expect(show.air.value.active, initial.active);
      expect(show.air.value.slide, initial.slide);
      expect(show.air.value.presentationId, initial.presentationId);
    },
    skip: noCore != null,
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
