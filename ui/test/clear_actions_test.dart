import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide Image;
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/client.dart' show Link;
import 'package:mypresenter_ui/api/pb/api.pb.dart';
import 'package:mypresenter_ui/design/widgets.dart';
import 'package:mypresenter_ui/show/air_pane.dart';
import 'package:mypresenter_ui/show/playlist_pane.dart' show MpActionMenu;
import 'package:mypresenter_ui/show/slide_tile.dart' show OnAirTag, SlideTile;
import 'package:mypresenter_ui/show/slides_pane.dart' show LiveNextCue;
import 'package:mypresenter_ui/state/show.dart';

import 'support.dart';

void main() {
  setUpAll(loadFonts);

  Finder moreMenu(String label) => find.byWidgetPredicate((w) => w is MpActionMenu && w.label == label);

  for (final (locale, all, slide, black, more, music, message, background) in const [
    ('en', 'Clear all', 'Clear slide', 'Black screen', 'More screen controls', 'Clear audio', 'Clear Stage message', 'Clear background'),
    ('id', 'Kosongkan semua', 'Kosongkan slide', 'Layar hitam', 'Kontrol layar lainnya', 'Kosongkan audio', 'Kosongkan pesan Stage', 'Kosongkan latar'),
  ]) {
    testWidgets('One large clear button stays in place and its menu holds the rest ($locale)', (tester) async {
      window(tester, const Size(1366, 768));
      final core = FakeCore()..protocolMinor = 74;
      final show = ShowController(core)
        ..onSnapshot(snapshot())
        ..onTelemetry(telemetry(slide: 2, item: 1));
      await tester.pumpWidget(app(show, locale: Locale(locale)));
      await tester.pumpAndSettle();
      core.sent.clear();
      final button = find.widgetWithText(MpButton, all);
      final place = tester.getRect(button);
      expect(tester.widget<MpButton>(button).destructive, isTrue);
      expect(find.text(slide), findsNothing);
      expect(find.text(black), findsNothing);

      show.onTelemetry(telemetry(slide: 2, item: 1, audio: 'Piano', message: 'On stage'));
      await tester.pumpAndSettle();
      expect(tester.getRect(button), place);
      await tester.tap(moreMenu(more));
      await tester.pumpAndSettle();
      for (final label in [slide, black, music, message]) {
        expect(find.text(label), findsOneWidget);
      }
      expect(find.text(background), findsNothing, reason: 'only active layers can be cleared');
      for (final key in ['F2', 'F7', 'F5', 'F6']) {
        expect(find.text(key), findsOneWidget);
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.f1);
      expect(core.sent.single.clear_8, Layer.LAYER_ALL);
      core.sent.clear();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text(music), findsNothing);

      await tester.tap(moreMenu(more));
      await tester.pumpAndSettle();
      await tester.tap(find.text(slide));
      await tester.pumpAndSettle();
      expect(core.sent.single.clear_8, Layer.LAYER_SLIDE);

      core.link.value = Link.lost;
      await tester.pumpAndSettle();
      expect(moreMenu(more), findsNothing);
      expect(tester.getRect(button), place);
      expect(tester.widget<MpButton>(button).onPressed, isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
    });
  }

  testWidgets('A background that F3 took off stays visible above Audience and comes back with one press', (tester) async {
    window(tester, const Size(1920, 1032));
    final core = FakeCore()..protocolMinor = 82;
    final show = ShowController(core)..onSnapshot(snapshot())..onTelemetry(telemetry(slide: 2, item: 1, background: 'art.jpg'));
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    core.sent.clear();
    final state = find.widgetWithText(MpButton, 'Background off');
    expect(state, findsNothing);
    Telemetry air({bool off = false, int slide = 2}) =>
        telemetry(slide: slide, item: 1, background: off ? null : 'art.jpg')..backgroundHidden = off;
    await tester.sendKeyEvent(LogicalKeyboardKey.f3);
    expect(core.sent.single.clear_8, Layer.LAYER_BACKGROUND);
    show.onTelemetry(air(off: true));
    await tester.pumpAndSettle();
    expect(state, findsOneWidget);

    // Later slides and newer undo steps do not matter: one command puts back the background alone.
    await show.clear(Layer.LAYER_AUDIO);
    show.onTelemetry(air(off: true, slide: 3));
    await tester.pumpAndSettle();
    await tester.tap(state);
    await tester.pumpAndSettle();
    expect(core.sent.last.hasShowBackground(), isTrue);
    show.onTelemetry(air(slide: 3));
    await tester.pumpAndSettle();
    expect(state, findsNothing);
    show.onTelemetry(air(off: true, slide: 3));
    await tester.pumpAndSettle();
    core.sent.clear();
    await tester.sendKeyEvent(LogicalKeyboardKey.f3);
    await tester.pumpAndSettle();
    expect(core.sent.single.hasShowBackground(), isTrue, reason: 'F3 again does the same');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('Next shows the same slide again after a clear and after the black screen', (tester) async {
    window(tester, const Size(1920, 1032));
    final (show, core) = await loadedRundown(tester);
    core.protocolMinor = 74;
    show.onTelemetry(rundownTelemetry(slide: 2));
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    core.sent.clear();
    final next = find.descendant(of: find.byType(LiveNextCue), matching: find.byType(MpButton));
    String label() => tester.widget<MpButton>(next).label!;
    expect(label(), 'Next');
    expect(find.text('Live'), findsWidgets);
    final marks = tester.widgetList(find.byType(OnAirTag)).length;
    expect(marks, greaterThan(1), reason: 'the header, the rundown and the slide');

    // F7: the slide stays current, so nothing may call it Live.
    show.onTelemetry(rundownTelemetry(slide: 2)..standby = true);
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(OnAirTag), matching: find.text('Live')), findsNothing);
    expect(find.descendant(of: find.byType(OnAirTag), matching: find.text('Black screen')), findsNWidgets(marks));
    expect(label(), 'Show again');
    expect(find.text('Space · Show again'), findsOneWidget, reason: 'the key line names what Space does now');
    expect(show.next!.index, 2, reason: 'the same slide, not the one after it');
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect([for (final sent in core.sent) sent.hasStandby() && !sent.standby], [true, true],
      reason: 'a second press before the booth answers does not advance');
    show.onTelemetry(rundownTelemetry(slide: 2)..standbyLogo = true);
    await tester.pumpAndSettle();
    expect(label(), 'Next');
    expect(show.next!.index, isNot(2));

    // F2 or F1: the core shows the cleared slide again on Next.
    core.sent.clear();
    show.onTelemetry(rundownTelemetry()..presentationId = 'a');
    await tester.pumpAndSettle();
    expect(label(), 'Show again');
    await tester.tap(next);
    await tester.pump();
    expect(core.sent.single.hasNext(), isTrue);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('Enter does not repeat a control that the pointer pressed', (tester) async {
    window(tester, const Size(1920, 1032));
    final (show, core) = await loadedRundown(tester);
    show.onTelemetry(rundownTelemetry(slide: 2));
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    final slide = find.descendant(of: find.byType(SlideTile), matching: find.text('4'));
    for (final (control, sent) in [
      (find.text('Clear all'), LiveCommand(clear_8: Layer.LAYER_ALL)),
      (slide, goSlide('a', 3)),
    ]) {
      final node = Focus.of(tester.element(control));
      core.sent.clear();
      // A browser puts its focus on the control under the pointer.
      final press = await tester.startGesture(tester.getCenter(control), kind: PointerDeviceKind.mouse);
      node.requestFocus();
      await tester.pump();
      await press.up();
      await tester.pump();
      expect(core.sent, hasLength(1));
      expect(node.hasPrimaryFocus, isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(core.sent, hasLength(1), reason: '$sent once');
    }

    // The keyboard path keeps the focused control.
    show.onTelemetry(rundownTelemetry(slide: 3));
    core.sent.clear();
    final node = Focus.of(tester.element(find.text('Clear all')));
    node.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(core.sent.single.clear_8, Layer.LAYER_ALL);
    expect(node.hasPrimaryFocus, isTrue);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('A held Clear all cannot clear a new slide after reconnecting', (tester) async {
    window(tester, const Size(1024, 560));
    final (show, core) = await loadedRundown(tester);
    show.onTelemetry(rundownTelemetry(slide: 2));
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    core.sent.clear();
    final clear = find.widgetWithText(MpButton, 'Clear all');
    for (final startOnline in [true, false]) {
      if (!startOnline) {
        core.link.value = Link.lost;
        await tester.pumpAndSettle();
      }
      final press = await tester.startGesture(tester.getCenter(clear), kind: PointerDeviceKind.mouse);
      if (startOnline) {
        core.link.value = Link.lost;
        await tester.pumpAndSettle();
      }
      show.onTelemetry(rundownTelemetry(slide: startOnline ? 4 : 2));
      core.link.value = Link.ok;
      await tester.pumpAndSettle();
      await press.up();
      await tester.pumpAndSettle();
      expect(core.sent, isEmpty);
    }
    await tester.tap(clear);
    await tester.pumpAndSettle();
    expect(core.sent.single.clear_8, Layer.LAYER_ALL);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('Space works when a disconnect closes the layer menu', (tester) async {
    window(tester, const Size(1024, 560));
    final (show, core) = await loadedRundown(tester);
    show.onTelemetry(rundownTelemetry(slide: 2, audio: 'Walk-in'));
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    core.sent.clear();
    await tester.tap(moreMenu('More screen controls'));
    await tester.pumpAndSettle();
    expect(find.text('Clear audio'), findsOneWidget);
    core.link.value = Link.lost;
    await tester.pumpAndSettle();
    expect(find.text('Clear audio'), findsNothing);
    show.onTelemetry(rundownTelemetry(slide: 4));
    core.link.value = Link.ok;
    await tester.pumpAndSettle();
    expect(core.sent, isEmpty);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(core.sent.single.hasGoSlide(), isTrue);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('Clear all remains available with only a stage timer on air', (tester) async {
    window(tester, const Size(1366, 768));
    final core = FakeCore();
    final show = ShowController(core)
      ..onSnapshot(snapshot())
      ..onTelemetry(telemetry(id: '')..stageTimer = StageTimerState());
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    core.sent.clear();
    final controls = find.byType(Clears);
    final all = find.descendant(of: controls, matching: find.widgetWithText(MpButton, 'Clear all'));
    expect(tester.widget<MpButton>(all).tooltip, contains('Stops music and the Stage timer. The session stays live.'));
    await tester.tap(all);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.f1);
    await tester.pump();
    expect(core.sent.map((command) => command.clear_8), [Layer.LAYER_ALL, Layer.LAYER_ALL]);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });
}
