import 'package:fixnum/fixnum.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/client.dart' show Link;
import 'package:mypresenter_ui/api/pb/api.pb.dart';
import 'package:mypresenter_ui/state/show.dart';

import 'support.dart';

class _BrowserShow extends ShowController {
  _BrowserShow(super.core);

  @override
  bool get liveControlsAvailable => core.link.value == Link.ok;
}

void main() {
  setUpAll(loadFonts);

  testWidgets('Losing Live control hides the message editor and holds its draft', (tester) async {
    window(tester, const Size(1920, 1032));
    final core = FakeCore();
    final show = _BrowserShow(core)
      ..onSnapshot(snapshot())
      ..onTelemetry(telemetry(slide: 2, item: 1, message: 'On stage'));
    await tester.pumpWidget(app(show));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
    await tester.pumpAndSettle();
    final input = find.byType(EditableText);
    await tester.enterText(input, 'Next reading');
    final more = find.text('More messages');
    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(find.text('10 menit lagi'), findsOneWidget);

    core.link.value = Link.lost;
    await tester.pumpAndSettle();
    expect(input, findsNothing);
    expect(more, findsNothing);
    expect(find.text('10 menit lagi'), findsNothing);
    expect(find.text('On Stage · “On stage”'), findsOneWidget);
    expect(find.text('Last known data. Live controls are paused.'), findsWidgets);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(core.sent, isEmpty);

    core.link.value = Link.ok;
    await tester.pumpAndSettle();
    expect(more.hitTestable(), findsOneWidget);
    expect(tester.widget<EditableText>(input).controller.text, 'Next reading');
    expect(core.sent, isEmpty);
    await tester.tap(find.text('Show').last);
    await tester.pump();
    expect(core.sent.single.stageMessage.text, 'Next reading');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('Stage timer uses only booth state, ignores imported timers and protects a paused run', (tester) async {
    window(tester, const Size(1366, 768));
    final core = FakeCore()..protocolMinor = 32;
    final show = _BrowserShow(core)
      ..onSnapshot(snapshot()..timers.clear())
      ..onTelemetry(telemetry(slide: 2, item: 1, timers: []));
    final id = Int64(42);
    void update(double seconds, {bool running = true}) {
      show.onTelemetry(telemetry(slide: 2, item: 1, timers: [])
          ..stageTimer = StageTimerState(runId: id, remaining: seconds, running: running));
    }
    Future<void> tap(Finder f) async {
      await tester.tap(f);
      await tester.pumpAndSettle();
    }
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    await tap(find.byKey(const ValueKey('stage-timer')));
    final input = find.byType(EditableText);
    expect(tester.getSemantics(input), isSemantics(
      isTextField: true, hasEnabledState: true, isEnabled: true, label: 'Minutes or mm:ss', value: '30:00',
    ), reason: 'The label, value and enabled state must belong to one input on Web.');
    await tester.enterText(input, '2:60');
    await tester.pumpAndSettle();
    expect(find.textContaining('Enter a duration'), findsOneWidget);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(tester.widget<EditableText>(input).focusNode.hasFocus, isTrue);
    expect(core.sent, isEmpty);
    await tester.enterText(input, '3');
    await tester.pumpAndSettle();
    core.link.value = Link.lost;
    await tester.pumpAndSettle();
    expect(input, findsNothing);
    expect(find.text('Start timer'), findsNothing);
    core.link.value = Link.ok;
    await tester.pumpAndSettle();
    expect(tester.widget<EditableText>(input).controller.text, '3');
    await tap(find.text('Start timer'));
    expect(core.sent.single.stageTimer, StageTimerCommand(startSeconds: 180));
    expect(find.text('Pause'), findsNothing);
    update(179.7);
    await tester.pumpAndSettle();
    expect(find.text('03:00'), findsNWidgets(2));
    await tap(find.text('Pause'));
    expect(core.sent.last.stageTimer, StageTimerCommand(runId: id, pause: Empty()));
    update(178.8, running: false);
    await tester.pumpAndSettle();
    expect(find.text('02:59'), findsNWidgets(2));
    await tap(find.text('Resume'));
    expect(core.sent.last.stageTimer, StageTimerCommand(runId: id, resume: Empty()));
    update(-1.1);
    await tester.pumpAndSettle();
    expect(find.text('−00:01'), findsNWidgets(2));
    expect(await show.controlStageTimer(StageTimerCommand(runId: Int64(41), end: Empty())), isFalse);
    expect(core.sent, hasLength(3));
    await tap(find.text('End timer'));
    expect(core.sent.last.stageTimer, StageTimerCommand(runId: id, end: Empty()));
    show.onTelemetry(telemetry(slide: 2, item: 1, timers: []));
    await tester.pumpAndSettle();
    expect(find.text('Start timer'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Start timer'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('Losing Live control shows the timer readout until the draft can be used', (tester) async {
    window(tester, const Size(1920, 1032));
    final core = FakeCore();
    final show = _BrowserShow(core)
      ..onSnapshot(snapshot())
      ..onTelemetry(telemetry(slide: 2, item: 1));
    await tester.pumpWidget(app(show));
    await tester.tap(find.byKey(const ValueKey('stage-timer')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('25:00'));
    await tester.pumpAndSettle();
    final input = find.byType(EditableText);
    await tester.enterText(input, '2:05');

    core.link.value = Link.lost;
    await tester.pumpAndSettle();
    expect(input, findsNothing);
    expect(find.text('25:00'), findsOneWidget);
    expect(find.text('Last known data. Live controls are paused.'), findsWidgets);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(core.sent, isEmpty);

    core.link.value = Link.ok;
    await tester.pumpAndSettle();
    expect(tester.widget<EditableText>(input).controller.text, '2:05');
    await tester.tap(input);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(core.sent.single.timer, TimerCommand(name: 'P&W', op: TimerOp.TIMER_OP_SET, seconds: 125));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });
}
