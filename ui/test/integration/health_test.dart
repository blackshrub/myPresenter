// System health against the real core: the core reads a fake vMix web API given in its settings,
// reports that vMix's input receives the ProPresenter output our Broadcast screen replaces, and
// switches it only after ApplyFixes; the new report marks it fixed. Runs like the other real-core
// tests (MYPRESENTER_CORE, MYPRESENTER_LIBRARY; the library is the church fixture whatever it says).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/client.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart';
import 'package:mypresenter_ui/health/health.dart';
import 'package:mypresenter_ui/state/show.dart';

import 'real_core.dart';

void main() {
  test('health: found, not changed without approval, fixed after ApplyFixes', () async {
    // vMix's web API: one NDI input that receives ProPresenter's broadcast output from this computer
    final host = Platform.localHostname.toUpperCase();
    var title = '$host (booth-pc - NDI 1)';
    final calls = <Map<String, String>>[];
    final vmix = await HttpServer.bind('127.0.0.1', 0);
    vmix.listen((req) {
      if (req.uri.queryParameters.containsKey('Function')) {
        calls.add(req.uri.queryParameters);
        if (req.uri.queryParameters['Function'] == 'NDISelectSourceByName') title = req.uri.queryParameters['Value']!;
      }
      req.response
        ..headers.contentType = ContentType('text', 'xml')
        ..write(
          '<vmix><version>28.0.0.42</version><inputs><input key="k1" number="1" type="NDI" title="$title">$title</input>'
          '</inputs><overlays><overlay number="1" /></overlays><preview>1</preview><active>0</active></vmix>',
        )
        ..close();
    });
    addTearDown(() => vmix.close(force: true));
    final (:port, dir: _, process: _, lines: _) = await runCore(
      library: '${Directory.current.parent.path}/core/tests/data/church-autolook.json',
      settings: {
        'api': {'listen': '127.0.0.1:0'},
        'audio': {'output': ''},
        'studio': {
          'vmix': {'url': 'http://127.0.0.1:${vmix.port}/api'},
        },
      },
    );
    late final ShowController show;
    final client = CoreClient(
      Uri.parse('ws://127.0.0.1:$port/api'),
      onSnapshot: (s) => show.onSnapshot(s),
      onEvent: (e) => show.onEvent(e),
      onTelemetry: (t) => show.onTelemetry(t),
    );
    show = ShowController(client);
    final health = HealthController(show);
    addTearDown(client.close);
    await client.start();

    const id = 'ndi_source.vmix.f0d9b569-1302-47f0-831b-571ff12c1214';
    HealthFinding? finding() => health.report.value?.findings.where((f) => f.id == id).firstOrNull;
    for (var i = 0; i < 100 && finding() == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect(finding(), isNotNull, reason: '${health.report.value}');
    expect(finding()!.safe, isFalse, reason: 'a source switch is never in "apply all safe"');
    // The first mixer scan can precede the first rendered frame. An
    // operator must still be able to inspect the machine before a service.
    for (var i = 0; i < 12 && (health.report.value?.booth.frames ?? 0) == 0; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      await health.refresh(recheck: true);
    }
    final sample = health.report.value!.booth;
    expect(sample.stale, isFalse);
    expect(sample.frames, greaterThan(0));
    expect(sample.adapter, isNotEmpty);
    expect(sample.frameBudgetUs, greaterThan(0));
    expect(sample.peakWorkUs, greaterThanOrEqualTo(sample.workP99Us));
    expect(sample.peakReadbackUs, lessThanOrEqualTo(sample.peakWorkUs));
    final own = health.report.value!.sources.singleWhere((s) => s.app == StudioApp.STUDIO_APP_MYPRESENTER);
    expect(own.fpsNumerator, greaterThan(0));
    expect(own.fpsDenominator, greaterThan(0));
    expect(own.savedRate, isFalse);
    expect((1000000 * own.fpsDenominator / own.fpsNumerator).round(), sample.frameBudgetUs);
    expect(sample.audio, AudioSink.AUDIO_SINK_DISABLED);
    expect(show.boothSecond, inInclusiveRange(0, 86399));
    expect(show.serviceClock.value, isNull, reason: 'Scanning must not start a service');
    expect(calls, isEmpty, reason: 'Checking the machine must not change a mixer source');
    await health.applySafe();
    expect(calls, isEmpty, reason: 'nothing changes in vMix without approving this finding');

    await health.apply(id);
    expect(calls.single['Input'], 'k1');
    expect(calls.single['Value'], '$host (myPresenter Broadcast)');
    expect(finding()?.state, FixState.FIX_STATE_FIXED, reason: '${health.report.value}');
  }, skip: noCore);
}
