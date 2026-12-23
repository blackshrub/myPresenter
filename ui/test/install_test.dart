// The installed program's behaviour in the window (docs/install/README.md): closing asks first only
// when the supervisor started the window and something is on air; "Restart to update" works on any
// day and asks first while something is on air.
import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:fixnum/fixnum.dart';
import 'package:flutter/widgets.dart' hide Action, Element;
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart' show Request, Response, SegmentState;
import 'package:mypresenter_ui/app.dart';
import 'package:mypresenter_ui/design/icons.dart';
import 'package:mypresenter_ui/platform/recovery.dart';
import 'package:mypresenter_ui/show/chrome.dart' show clockNow, UpdateIcon;
import 'package:mypresenter_ui/state/show.dart';

import 'support.dart';

void main() {
  setUpAll(loadFonts);

  testWidgets('Quit reveals the booth, keeps Live on cancel and waits for the matching core', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, _) = await loaded(tester);
    show.onTelemetry(telemetry(slide: 2, item: 1));
    var revealed = 0, stops = 0;
    await tester.pumpWidget(MpApp(show: show, supervised: true,
      beforeExitDialog: () async { revealed++; },
      stopCore: () async => ++stops > 1,
    ));
    await tester.pumpAndSettle();
    final request = tester.binding.handleRequestAppExit();
    await tester.pumpAndSettle();
    expect(revealed, 1);
    await tester.tap(find.text('Keep running'));
    expect(await request, AppExitResponse.cancel);
    expect(stops, 0);
    await tester.pumpAndSettle();
    final retry = tester.binding.handleRequestAppExit();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Close and stop outputs'));
    expect(await retry, AppExitResponse.cancel);
    expect(stops, 1);
    await tester.pumpAndSettle();
    show.onTelemetry(telemetry(look: null));
    expect(await tester.binding.handleRequestAppExit(), AppExitResponse.exit);
    expect(stops, 2);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('Closing asks first while something is on air, only under the supervisor', (tester) async {
    window(tester, const Size(1920, 1032));
    final (show, _) = await loaded(tester);
    show.onTelemetry(telemetry(slide: 2, item: 1));
    await tester.pumpWidget(MpApp(show: show, animationsOff: () => true, supervised: true));
    await tester.pump();

    var asked = tester.binding.handleRequestAppExit();
    await tester.pump();
    await tester.pump();
    expect(find.text('Close myPresenter?'), findsOneWidget);
    await tester.tap(find.text('Keep running'));
    expect(await asked, AppExitResponse.cancel);
    await tester.pump();
    expect(find.text('Close myPresenter?'), findsNothing);

    asked = tester.binding.handleRequestAppExit();
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('Close and stop outputs'));
    expect(await asked, AppExitResponse.exit);
    await tester.pump();

    show.onTelemetry(telemetry(look: null)); // nothing on air: closes at once
    expect(await tester.binding.handleRequestAppExit(), AppExitResponse.exit);

    show.onTelemetry(telemetry(slide: 2, item: 1));
    await tester.pumpWidget(MpApp(show: show, animationsOff: () => true)); // started by hand: never asks
    expect(await tester.binding.handleRequestAppExit(), AppExitResponse.exit);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('Clear all keeps quit and restart guarded until End Live', (tester) async {
    window(tester, const Size(1366, 768));
    final core = _Recording()..protocolMinor = 70;
    final show = ShowController(core)..onSnapshot(snapshot());
    final cleared = telemetry(look: null)
      ..segment = SegmentState(runStarted: 0)
      ..updateReady = '0.4.7';
    cleared.ensureCuePreview().position = Int64(92);
    show.onTelemetry(cleared);
    expect(show.air.value.active, isFalse);
    expect(show.air.value.serviceActive, isTrue);
    await tester.pumpWidget(MpApp(show: show, animationsOff: () => true, supervised: true));
    await tester.pumpAndSettle();
    final quit = tester.binding.handleRequestAppExit();
    await tester.pumpAndSettle();
    expect(find.text('End Live and close'), findsOneWidget);
    await tester.tap(find.text('Keep running'));
    expect(await quit, AppExitResponse.cancel);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(UpdateIcon));
    await tester.pumpAndSettle();
    expect(find.textContaining('Restarting ends Live'), findsOneWidget);
    expect(core.asked.where((r) => r.hasApplyUpdate()), isEmpty);
    await tester.tap(find.text('Restart now'));
    await tester.pumpAndSettle();
    final apply = core.asked.singleWhere((r) => r.hasApplyUpdate()).applyUpdate;
    expect(apply.confirmedPosition, Int64(92));
    expect(apply.version, '0.4.7');
    show.onTelemetry(telemetry(look: null)..segment = SegmentState(runEnded: true));
    await tester.pumpAndSettle();
    expect(show.air.value.serviceActive, isFalse);
    expect(await tester.binding.handleRequestAppExit(), AppExitResponse.exit);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('A second operator takes a slide while restart waits for drafts', (tester) async {
    window(tester, const Size(1920, 1032));
    final core = _Recording()..protocolMinor = 65;
    final recovery = _Saving();
    final show = ShowController(core, recovery: recovery)..onSnapshot(snapshot());
    await tester.pump();
    show.onTelemetry(telemetry()..updateReady = '0.2.0');
    await tester.pumpWidget(app(show));
    await tester.pump();
    await tester.tap(find.text('Restart to update'));
    await tester.pump();
    final live = telemetry(slide: 2, item: 1)..updateReady = '0.2.0';
    live.ensureCuePreview().position = Int64(42);
    show.onTelemetry(live);
    recovery.saved.complete();
    await tester.pumpAndSettle();
    expect(core.asked.where((r) => r.hasApplyUpdate()), isEmpty);
    expect(find.text('Restart to update?'), findsOneWidget);
    await tester.tap(find.text('Keep running'));
    await tester.pumpAndSettle();
    expect(core.asked.where((r) => r.hasApplyUpdate()), isEmpty);
    await tester.tap(find.text('Restart to update'));
    await tester.pumpAndSettle();
    final changed = telemetry(slide: 3, item: 1)..updateReady = '0.2.0';
    changed.ensureCuePreview().position = Int64(43);
    show.onTelemetry(changed);
    await tester.tap(find.text('Restart now'));
    await tester.pumpAndSettle();
    expect(core.asked.where((r) => r.hasApplyUpdate()), isEmpty);
    expect(show.note.value?.note, Note.updateChanged);
    await tester.tap(find.text('Restart to update'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restart now'));
    await tester.pumpAndSettle();
    final accepted = core.asked.singleWhere((r) => r.hasApplyUpdate()).applyUpdate;
    expect(accepted.version, '0.2.0');
    expect(accepted.confirmedPosition, Int64(43));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  test('An idle restart belongs to the same download and booth session', () async {
    final core = _Recording()..protocolMinor = 65;
    final show = ShowController(core)..onSnapshot(snapshot());
    show.onTelemetry(telemetry()..updateReady = '0.2.0');
    await show.restartToUpdate(() async {
      show.onTelemetry(telemetry()..updateReady = '0.2.1');
      return true;
    });
    await show.restartToUpdate(() async {
      core.session = 'new booth';
      return true;
    });
    expect(core.asked.where((r) => r.hasApplyUpdate()), isEmpty);
    await show.restartToUpdate(() async => true);
    final idle = core.asked.singleWhere((r) => r.hasApplyUpdate()).applyUpdate;
    expect(idle.version, '0.2.1');
    expect(idle.hasConfirmedPosition(), isFalse);
  });

  testWidgets('Restart to update works on a Saturday; on air it asks first', (tester) async {
    clockNow = () => DateTime(2026, 12, 12, 10, 0); // a Saturday: updates run on any day (owner)
    addTearDown(() => clockNow = DateTime.now);
    window(tester, const Size(1920, 1032));
    final core = _Recording();
    var accepted = 0;
    final show = ShowController(core, onUpdateAccepted: () async { accepted++; })..onSnapshot(snapshot());
    await tester.pump();
    show.onTelemetry(telemetry(look: null));
    await tester.pumpWidget(app(show));
    await tester.pump();
    expect(find.text('Restart to update'), findsNothing);
    expect(find.byType(UpdateIcon), findsNothing);
    int applies() => core.asked.where((r) => r.hasApplyUpdate()).length;

    // nothing on air: one click, no question
    show.onTelemetry(telemetry(look: null)..updateReady = '0.2.0');
    await tester.pump();
    final badge = find.byType(UpdateIcon);
    expect(badge, findsOneWidget);
    expect(tester.widget<MpIcon>(find.descendant(of: badge, matching: find.byType(MpIcon))).icon, MpIcons.download);
    expect(find.bySemanticsLabel(RegExp(r'Restart to update.*0\.2\.0')), findsOneWidget);
    await tester.tap(find.text('Restart to update'));
    await tester.pump();
    expect(find.text('Restart to update?'), findsNothing);
    expect(applies(), 1);
    expect(accepted, 1);

    // on air: the button stays; the question says what the screens do, and only Restart now goes on
    show.onTelemetry(telemetry(slide: 2, item: 1)..updateReady = '0.2.0');
    await tester.pump();
    await tester.tap(find.text('Restart to update'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Restart to update?'), findsOneWidget);
    expect(find.textContaining('All outputs stop during restart.'), findsOneWidget);
    await tester.tap(find.text('Keep running'));
    await tester.pump();
    expect(badge, findsOneWidget);
    expect(find.text('Restart to update?'), findsNothing);
    expect(applies(), 1);
    expect(accepted, 1);
    await tester.tap(find.text('Restart to update'));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('Restart now'));
    await tester.pump();
    expect(applies(), 2);
    expect(accepted, 2);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });
}

class _Saving extends EditRecovery {
  _Saving() : super((_) {});
  final saved = Completer<void>();
  @override
  Future<void> finish() => saved.future;
}

/// A fake core that keeps every request it is sent.
class _Recording extends FakeCore {
  final asked = <Request>[];
  @override
  Future<Response> request(Request r, {Duration timeout = const Duration(seconds: 5)}) {
    asked.add(r);
    return super.request(r, timeout: timeout);
  }
}
