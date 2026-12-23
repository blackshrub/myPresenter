// Edit's storyboard against the real core: edit the service playlist around the live item, search with
// an elided spelling, and run the pre-service check. Skipped unless told where the core and a library are:
//   MYPRESENTER_CORE=<target>/release/mypresenter MYPRESENTER_LIBRARY=<library.json> \
//     [MYPRESENTER_SHOT=<png path>] flutter test test/integration/plan_test.dart
// With MYPRESENTER_SHOT the window (1920 x 1032) is saved as <shot>-plan.png and <shot>-plan-check.png.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/client.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart' hide Action, Align;
import 'package:mypresenter_ui/design/widgets.dart';
import 'package:mypresenter_ui/health/gauge.dart';
import 'package:mypresenter_ui/l10n/strings.dart';
import 'package:mypresenter_ui/plan/check.dart' show CheckPanel, findingText;
import 'package:mypresenter_ui/plan/plan.dart';
import 'package:mypresenter_ui/edit/storyboard.dart';
import 'package:mypresenter_ui/state/show.dart';

import '../support.dart';
import 'real_core.dart';

void main() {
  final binding = LiveTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets(
    'Plan edits the playlist around the live item, finds an elided spelling and checks the service',
    (tester) async {
      final port = await startCore();
      await loadFonts();
      await binding.setSurfaceSize(const Size(1920, 1032));
      window(tester, const Size(1920, 1032));
      addTearDown(() => binding.setSurfaceSize(null));
      late final ShowController show;
      final client = CoreClient(
        Uri.parse('ws://127.0.0.1:$port/api'),
        onSnapshot: (s) => show.onSnapshot(s),
        onEvent: (e) => show.onEvent(e),
        onTelemetry: (t) => show.onTelemetry(t),
      );
      show = ShowController(client);
      await client.start();
      addTearDown(client.close);
      await tester.pumpWidget(RepaintBoundary(key: const Key('shot'), child: app(show)));

      Future<void> until(String what, bool Function() ok, {int ms = 3000}) async {
        final sw = Stopwatch()..start();
        while (!ok()) {
          if (sw.elapsedMilliseconds > ms) fail('timed out waiting for $what');
          await tester.pump(const Duration(milliseconds: 5));
        }
      }

      Future<void> key(LogicalKeyboardKey k, {bool ctrl = false, bool alt = false}) async {
        if (ctrl) await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        if (alt) await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
        await tester.sendKeyEvent(k);
        if (alt) await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
        if (ctrl) await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pump();
      }

      Future<void> screenshot(String suffix) async {
        final shot = env['MYPRESENTER_SHOT'];
        if (shot == null) return;
        await tester.pump(const Duration(milliseconds: 200));
        final path = shot.replaceFirst(RegExp(r'\.png$'), '-$suffix.png');
        final img = await tester.renderObject<RenderRepaintBoundary>(find.byKey(const Key('shot'))).toImage();
        File(path).writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
        stdout.writeln('screenshot: $path');
      }

      /// The playlist as the core holds it, asked for directly.
      Future<List<String>> onCore(String id) async {
        final r = await client.request(Request(getPlaylists: GetPlaylists()));
        final node = Lib(playlists: r.playlists.items).playlist(id)!;
        return [for (final it in node.items) itemLabel(it)];
      }

      await until('the library', () => show.lib.value.presentations.length > 100, ms: 10000);
      await until(
        'the playlist on the core',
        () => show.playlistId.value != null && show.air.value.playlist == show.playlistId.value,
        ms: 5000,
      );
      final id = show.playlistId.value!;

      // The second item that can go live on air, so items come before it.
      final playable = [
        for (var i = 0; i < show.playlist!.items.length; i++)
          if (show.playable(i)) i,
      ];
      await until('its document', () => show.doc(show.presentationOf(playable[1]) ?? '') != null, ms: 10000);
      final target = show.itemTarget(playable[1])!;
      await show.send(target);
      await until('the second item on air', () => target.shownBy(show.air.value) && show.pending.value == null);
      final live = show.liveItem!;
      final next = show.next!;
      stdout.writeln(
        'playlist "${show.playlist!.name}": live item ${live + 1} of ${show.playlist!.items.length}, NEXT ${next.presentationId} slide ${next.index}',
      );

      await key(LogicalKeyboardKey.f12); // Edit: the storyboard of the rundown on air
      await until('Edit', () => find.byType(Storyboard).evaluate().isNotEmpty);
      final plan = tester.widget<Storyboard>(find.byType(Storyboard)).view.plan;
      await tester.tap(find.descendant(of: find.byType(EditInspector), matching: find.text('Add content')));
      await tester.pump();
      final field = find.descendant(
        of: find.byWidgetPredicate((w) => w is MpTextField && w.name == 'Library'),
        matching: find.byType(EditableText),
      );

      // An elided spelling: "sgala" finds "s'gala" in titles and lyric lines.
      final sw = Stopwatch()..start();
      await tester.enterText(field, 'sgala');
      await until(
        'hits for sgala',
        () => plan.query.value == 'sgala' && (plan.hits.value?.hits.isNotEmpty ?? false),
        ms: 5000,
      );
      stdout.writeln('search "sgala": ${plan.hits.value!.total} hits drawn after ${sw.elapsedMilliseconds} ms');
      final hits = plan.hits.value!.hits;
      expect(
        hits.any((h) => h.title && h.name.toLowerCase().contains("s'gala")),
        isTrue,
        reason: 'a title with the apostrophe',
      );
      final lyric = hits.firstWhere((h) => !h.title);
      expect(RegExp(r"s['’]gala", caseSensitive: false).hasMatch(lyric.line), isTrue, reason: lyric.line);
      stdout.writeln('first lyric hit: ${lyric.name}: "${lyric.line}"');
      for (final q in ['besar setia', 'kasih', 'sgala']) {
        sw.reset();
        await tester.enterText(field, q);
        await until(
          'hits for $q',
          () =>
              plan.query.value == q &&
              plan.hits.value!.hits.isNotEmpty &&
              fold(plan.hits.value!.hits.first.name + plan.hits.value!.hits.first.line).$1.contains(fold(q).$1),
        );
        stdout.writeln('search "$q": ${plan.hits.value!.total} hits drawn after ${sw.elapsedMilliseconds} ms');
      }

      // Add puts the first result after the first card of its segment: here before the live item.
      final first = show.playlist!.items.indexWhere((it) => !it.hasHeader());
      final hit = plan.hits.value!.hits.first;
      await plan.insert(PlaylistItem(presentation: PresentationItem(name: hit.name, presentationId: hit.id)), at: first + 1);
      await until(
        'the song in the playlist',
        () => show.playlist!.items.length > first + 1 && itemLabel(show.playlist!.items[first + 1]) == hit.name,
      );
      expect(await onCore(id), [for (final it in show.playlist!.items) itemLabel(it)]);
      await until('the core moved its live item', () => show.air.value.item == live + 1);
      expect(show.liveItem, live + 1);
      expect(show.next, next.withItem(next.item! + 1), reason: 'NEXT still points at the same slide');

      // Alt+Left moves its card, Delete removes it and Ctrl+Z puts it back; the live item stays the same slide.
      await key(LogicalKeyboardKey.escape);
      await until('back to the rundown', () => field.evaluate().isEmpty);
      final card = find.descendant(of: find.byType(Storyboard), matching: find.text(hit.name));
      await tester.ensureVisible(card.first);
      await tester.pump();
      plan.selectItem(first + 1);
      await tester.tap(card.first);
      await tester.pump();
      await key(LogicalKeyboardKey.arrowLeft, alt: true);
      await until('moved up', () => itemLabel(show.playlist!.items[first]) == hit.name);
      await key(LogicalKeyboardKey.delete);
      await until('removed', () => show.air.value.item == live);
      await key(LogicalKeyboardKey.keyZ, ctrl: true);
      await until('back', () => show.air.value.item == live + 1);
      expect(await onCore(id), [for (final it in show.playlist!.items) itemLabel(it)]);
      await screenshot('plan');

      // The check plays the playlist through the core's own renderer, off the live outputs.
      sw.reset();
      await tester.tap(find.byType(HealthGauge));
      await tester.pump();
      final checkContent = find.text('Check content');
      if (checkContent.evaluate().isNotEmpty) await tester.tap(checkContent);
      await until('the check', () => !(plan.check.value?.running ?? true), ms: 120000);
      final run = plan.check.value!;
      expect(run.error, isNull);
      final kinds = <FindingKind, int>{};
      for (final f in run.findings!) {
        kinds[f.kind] = (kinds[f.kind] ?? 0) + 1;
      }
      stdout.writeln(
        'check: ${run.slides} slides in ${run.ms} ms on the core, ${sw.elapsedMilliseconds} ms with spelling; $kinds',
      );
      expect(run.slides, greaterThan(0));
      final shown = run.findings!.firstWhere((f) => f.fails, orElse: () => run.findings!.first);
      final panel = find.byType(CheckPanel);
      final item = itemLabel(plan.playlist!.items[shown.item]);
      final text = findingText(S.of(tester.element(panel)), shown, itemName: item);
      final row = find.descendant(of: panel, matching: find.textContaining(text, findRichText: true)).first;
      await tester.scrollUntilVisible(row, 80, scrollable: find.descendant(of: panel, matching: find.byType(Scrollable)));
      await tester.tap(row);
      await until('the jump', () => plan.selectedItem.value == shown.item);
      await screenshot('plan-check');

      // Back in Live, Space plays what NEXT showed before the edits.
      await key(LogicalKeyboardKey.f12);
      await until('Live', () => find.byType(Storyboard).evaluate().isEmpty);
      final second = show.nextShown!;
      expect(second.presentationId, next.presentationId);
      expect(second.index, next.index);
      await key(LogicalKeyboardKey.space);
      await until('NEXT on air', () => second.shownBy(show.air.value));
      expect(client.link.value, Link.ok);
    },
    skip: noCore != null,
    timeout: const Timeout(Duration(minutes: 5)),
  );
}
