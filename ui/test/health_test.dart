// System health in the UI: the gauge in the title bar and its findings panel. The report is the one
// the core makes from the real scans of 2026-12-11 (core/tests/studio.rs, the_real_scan): vMix's
// master is 30 fps, so myPresenter's 29.97 is the finding; OBS at 30 and 14 Mbit/s pass. Fixes are
// sent only on a click; the golden shows the panel in English and its fix states.
import 'dart:async';
import 'dart:io';

import 'package:fixnum/fixnum.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide Action, Element;
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/client.dart' show CoreError, Link;
import 'package:mypresenter_ui/api/pb/api.pb.dart' hide Align;
import 'package:mypresenter_ui/design/theme.dart';
import 'package:mypresenter_ui/design/widgets.dart';
import 'package:mypresenter_ui/health/gauge.dart';
import 'package:mypresenter_ui/health/health.dart';
import 'package:mypresenter_ui/health/panel.dart';
import 'package:mypresenter_ui/l10n/strings.dart';
import 'package:mypresenter_ui/plan/plan.dart' show Finding, FindingKind;
import 'package:mypresenter_ui/plan/check.dart' show findingText;
import 'package:mypresenter_ui/show/air_pane.dart' show TallyLabel;
import 'package:mypresenter_ui/show/chrome.dart';
import 'package:mypresenter_ui/show/strip.dart' show ServiceStrip;
import 'package:mypresenter_ui/state/show.dart';

import 'plan_test.dart' show PlanCore;
import 'support.dart';

const _broadcast = 'f0d9b569-1302-47f0-831b-571ff12c1214';
final _checked = Int64(DateTime(2026, 12, 11, 13, 42).millisecondsSinceEpoch);

HealthFinding _f(
  String id,
  HealthCheck kind,
  StudioApp app,
  int weight,
  String subject,
  String actual,
  String expected, {
  bool automatic = true,
  bool safe = false,
  bool critical = false,
  FixState state = FixState.FIX_STATE_OPEN,
  bool undo = false,
}) => HealthFinding(
  id: id,
  kind: kind,
  app: app,
  weight: weight,
  critical: critical,
  subject: subject,
  actual: actual,
  expected: expected,
  fix: automatic ? FixKind.FIX_KIND_AUTOMATIC : FixKind.FIX_KIND_MANUAL,
  safe: safe,
  state: state,
  undo: undo,
  appliedMs: state == FixState.FIX_STATE_OPEN ? Int64.ZERO : _checked,
);

/// What the core reports from the real scans (OBS 33.0.3 on the streaming PC, vMix closed).
HealthReport realReport() => HealthReport(
  score: 75,
  level: HealthLevel.HEALTH_LEVEL_WARNING,
  checkedMs: _checked,
  findings: [
    _f(
      'frame_rate.mypresenter',
      HealthCheck.HEALTH_CHECK_FRAME_RATE,
      StudioApp.STUDIO_APP_MYPRESENTER,
      15,
      'myPresenter',
      '29.97',
      '30',
    ),
    _f(
      'ndi_source.obs.$_broadcast',
      HealthCheck.HEALTH_CHECK_NDI_SOURCE,
      StudioApp.STUDIO_APP_OBS,
      10,
      'NDI™ Source, NDI™ Source 2, NDI™ Source 3, NDI™ Source PIP',
      'BOOTH-PC (booth-pc - NDI 1)',
      'BOOTH-PC (myPresenter Broadcast)',
    ),
  ],
  notChecked: [
    NotChecked(kind: HealthCheck.HEALTH_CHECK_ENCODER, app: StudioApp.STUDIO_APP_OBS, expected: '570'),
    NotChecked(kind: HealthCheck.HEALTH_CHECK_KEYFRAME, app: StudioApp.STUDIO_APP_OBS, expected: '2'),
  ],
  sources: [
    StudioSource(app: StudioApp.STUDIO_APP_MYPRESENTER, setUp: true, reachable: true),
    StudioSource(app: StudioApp.STUDIO_APP_VMIX, setUp: true, reachable: true, version: 'vMix 30.0.0.42'),
    StudioSource(
      app: StudioApp.STUDIO_APP_OBS,
      setUp: true,
      reachable: true,
      version: 'OBS 33.0.3, obs-websocket 5.7.6',
    ),
    StudioSource(app: StudioApp.STUDIO_APP_NETWORK, setUp: true, reachable: true, version: 'Ethernet 2500 Mbit/s'),
  ],
);

/// After "Apply safe fixes" and an approved switch while OBS streams.
HealthReport afterFixes() => HealthReport(
  score: 65,
  level: HealthLevel.HEALTH_LEVEL_CRITICAL,
  checkedMs: _checked,
  findings: [
    _f(
      'ndi_source.obs.$_broadcast',
      HealthCheck.HEALTH_CHECK_NDI_SOURCE,
      StudioApp.STUDIO_APP_OBS,
      10,
      'NDI™ Source, NDI™ Source 2',
      'BOOTH-PC (booth-pc - NDI 1)',
      'BOOTH-PC (myPresenter Broadcast)',
      state: FixState.FIX_STATE_WAITING,
    ),
    _f(
      'sample_rate.obs',
      HealthCheck.HEALTH_CHECK_SAMPLE_RATE,
      StudioApp.STUDIO_APP_OBS,
      5,
      'OBS',
      '44100',
      '48000',
      safe: true,
      state: FixState.FIX_STATE_RESTART,
      undo: true,
    ),
    _f(
      'alpha.screen',
      HealthCheck.HEALTH_CHECK_ALPHA,
      StudioApp.STUDIO_APP_MYPRESENTER,
      20,
      'Screen',
      'off',
      'Lirik, Not Show Broadcast',
      safe: true,
      critical: true,
      state: FixState.FIX_STATE_FAILED,
    )..note = 'the core did not answer',
    _f(
      'resolution.vmix.screen',
      HealthCheck.HEALTH_CHECK_RESOLUTION,
      StudioApp.STUDIO_APP_MYPRESENTER,
      10,
      'Screen',
      '1280x720',
      '1920x1080',
      automatic: false,
    ),
    _f(
      'frame_rate.obs',
      HealthCheck.HEALTH_CHECK_FRAME_RATE,
      StudioApp.STUDIO_APP_OBS,
      15,
      'OBS',
      '25',
      '30',
      safe: true,
      state: FixState.FIX_STATE_FIXED,
      undo: true,
    ),
  ],
);

HealthReport level(HealthLevel l, int score) => HealthReport(level: l, score: score, checkedMs: _checked);

Widget _board(Widget child, {Locale locale = const Locale('en')}) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: const MediaQueryData(size: Size(1400, 1700)),
    child: Localizations(
      locale: locale,
      delegates: const [S.delegate, DefaultWidgetsLocalizations.delegate],
      child: MpTheme(
        textScale: 1,
        reducedMotion: true,
        highContrast: false,
        child: Builder(
          builder: (context) => DefaultTextStyle(
            style: MpTheme.of(context).body,
            child: Overlay(
              initialEntries: [
                OverlayEntry(
                  builder: (context) => ColoredBox(
                    color: MpTheme.of(context).c.bgBase,
                    child: Padding(padding: const EdgeInsets.all(16), child: child),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  ),
);

/// A health controller fed by hand: the fake core answers GetHealth with [report] when set.
(HealthController, FakeCore) controller({HealthReport? report}) {
  final core = FakeCore();
  final requests = <Request>[];
  core.answer = (r) {
    if (!(r.hasGetHealth() || r.hasApplyFixes() || r.hasUndoFix())) return null;
    requests.add(r);
    return report == null ? Response(done: Done()) : Response(health: report);
  };
  final h = HealthController(ShowController(core));
  _requests[h] = requests;
  return (h, core);
}

final _requests = Expando<List<Request>>();

class _SlowFirstScan extends FakeCore {
  final first = Completer<Response>();
  @override
  Future<Response> request(Request r, {Duration timeout = const Duration(seconds: 5)}) {
    if (r.hasGetHealth() && !r.getHealth.recheck) return first.future;
    return super.request(r, timeout: timeout);
  }
}
List<Request> sent(HealthController h) => _requests[h]!;

void main() {
  final linux = Platform.isLinux;
  setUpAll(loadFonts);

  test('only GetHealth goes out without a click; a click sends exactly what was approved', () async {
    final (h, _) = controller(report: realReport());
    await Future<void>.delayed(Duration.zero);
    expect(sent(h).single.hasGetHealth(), isTrue, reason: 'the first report on connecting');
    expect(h.report.value?.score, 75);
    await h.apply('frame_rate.obs');
    await h.applySafe();
    await h.undo('frame_rate.obs');
    final fixes = sent(h).where((r) => r.hasApplyFixes()).map((r) => r.applyFixes).toList();
    expect(fixes.map((f) => '${f.ids.join(',')} all safe: ${f.allSafe}').toList(), [
      'frame_rate.obs all safe: false',
      ' all safe: true',
    ]);
    expect(sent(h).last.undoFix.id, 'frame_rate.obs');
    expect(safeCount(realReport()), 0, reason: "myPresenter's frame rate and the source switch are not safe");
  });

  test('disconnect clears the old score and blocks fixes until the booth answers', () async {
    final (health, core) = controller(report: realReport());
    await Future<void>.delayed(Duration.zero);
    expect(health.report.value?.score, 75);
    core.link.value = Link.lost;
    expect(health.report.value, isNull);
    await health.applySafe();
    expect(sent(health).where((r) => r.hasApplyFixes()), isEmpty);
    core.link.value = Link.ok;
    await Future<void>.delayed(Duration.zero);
    expect(sent(health).where((r) => r.hasGetHealth()), hasLength(2));
    expect(health.report.value?.score, 75);
    health.dispose();
  });

  test('A slow first scan cannot turn a failed recheck green', () async {
    final core = _SlowFirstScan();
    final health = HealthController(ShowController(core));
    final ok = level(HealthLevel.HEALTH_LEVEL_OK, 100);
    health.show.onHealth!(ok);
    core.answer = (_) => throw CoreError(ErrorCode.ERROR_CODE_CORE_UNAVAILABLE, 'Timeout');
    await health.refresh(recheck: true);
    core.first.complete(Response(health: ok));
    await Future<void>.delayed(Duration.zero);
    expect(health.report.value, isNull);
    expect(health.problem.value, 'Timeout');
    health.show.onHealth!(ok);
    core.answer = (_) => Response(done: Done());
    await health.refresh(recheck: true);
    expect(health.busy.value, isEmpty);
    expect(health.report.value, isNull);
    expect(health.problem.value, isNotNull);
    health.dispose();
  });

  test('An older health answer cannot replace a new report and a failed recheck clears the score', () async {
    final (health, core) = controller(report: realReport());
    final next = level(HealthLevel.HEALTH_LEVEL_OK, 100)..checkedMs = _checked + Int64.ONE;
    health.show.onHealth!(next);
    await Future<void>.delayed(Duration.zero);
    expect(health.report.value, next);
    core.answer = (_) => throw CoreError(ErrorCode.ERROR_CODE_CORE_UNAVAILABLE, 'Timeout');
    await health.refresh(recheck: true);
    expect(health.report.value, isNull);
    expect(health.problem.value, 'Timeout');
    expect(health.busy.value, isEmpty);
    health.show.onHealth!(next);
    expect(health.report.value, next);
    expect(health.problem.value, isNull);
    health.dispose();
  });

  test('A song added without internet asks for the lyric check and does not block the service', () async {
    final found = Finding.fromCore(CheckFinding(
      kind: CheckKind.CHECK_KIND_LYRICS_UNCHECKED, item: 2, presentationId: 'b', text: 'Lagu Kedua'))!;
    expect((found.kind, found.item, found.fails), (FindingKind.unchecked, 2, false));
    expect(findingText(await S.delegate.load(const Locale('en')), found), contains('Refine lyrics'));
    expect(findingText(await S.delegate.load(const Locale('id')), found), contains('Olah lirik'));
  });

  test('A library restored from a backup names that backup and what to check', () async {
    for (final locale in ['en', 'id']) {
      final s = await S.delegate.load(Locale(locale));
      final taken = DateTime(2026, 12, 13, 20, 5).millisecondsSinceEpoch;
      final text = healthText(s, locale, HealthFinding(id: 'library_restored', actual: '$taken'));
      expect(text.title, contains('2026 · 20.05'));
      expect(text.steps, hasLength(2));
      expect(healthText(s, locale, HealthFinding(id: 'library_backup_failed')).title, s.healthNoBackup);
    }
  });

  test('every finding and not-checked item has its own text in both languages', () async {
    for (final locale in ['en', 'id']) {
      final s = await S.delegate.load(Locale(locale));
      for (final f in [...realReport().findings, ...afterFixes().findings]) {
        final t = healthText(s, locale, f);
        expect(t.title, isNot(f.subject), reason: f.id);
        expect(t.effect, isNotEmpty);
      }
      for (final n in [...realReport().notChecked, NotChecked()]) {
        expect(notCheckedText(s, locale, n), isNot(n.kind.name));
      }
      for (final kind in [
        HealthCheck.HEALTH_CHECK_RENDERER,
        HealthCheck.HEALTH_CHECK_FRAME_BUDGET,
        HealthCheck.HEALTH_CHECK_AUDIO_SINK,
        HealthCheck.HEALTH_CHECK_DECODER,
        HealthCheck.HEALTH_CHECK_RENDER_STALLED,
      ]) {
        final issue = healthText(s, locale, HealthFinding(
          kind: kind, app: StudioApp.STUDIO_APP_MYPRESENTER, actual: '23.1', expected: '16.7',
        ));
        expect(issue.steps, isNotEmpty);
        expect(issue.fix, isNull);
        if (kind == HealthCheck.HEALTH_CHECK_FRAME_BUDGET) {
          expect(issue.effect, contains(locale == 'id' ? '23,1' : '23.1'));
        }
      }
      for (final (kind, key) in [
        (HealthCheck.HEALTH_CHECK_KEYFRAME, 'keyframe.obs'),
        (HealthCheck.HEALTH_CHECK_FRAME_RATE, 'frame_rate.obs_profile'),
      ]) {
        final issue = healthText(s, locale, HealthFinding(
          kind: kind, id: key, app: StudioApp.STUDIO_APP_OBS, actual: '5', expected: '2',
        ));
        expect(issue.title, contains('5'));
        expect(issue.title, isNot(contains('vMix')));
        expect(issue.steps.join(' '), contains('2'));
        expect(issue.fix, isNull);
      }
      final rate = healthText(s, locale, realReport().findings.first);
      final cpu = _f('encoder.obs', HealthCheck.HEALTH_CHECK_ENCODER, StudioApp.STUDIO_APP_OBS, 0,
          'OBS', 'obs_x264', '531.61', automatic: false);
      expect(isStreamAdvice(cpu), isTrue);
      expect(healthText(s, locale, cpu).title, s.healthProfileEncoder('obs_x264'));
      expect(healthText(s, locale, cpu).steps.join(' '), isNot(contains('531.61')));
      expect(isStreamAdvice(cpu.deepCopy()..critical = true), isFalse);
      expect(isStreamAdvice(cpu.deepCopy()..state = FixState.FIX_STATE_FAILED), isFalse);
      expect(isStreamAdvice(cpu.deepCopy()..kind = HealthCheck.HEALTH_CHECK_FRAME_RATE), isFalse);
      expect(rate.title, locale == 'en' ? contains('29.97 FPS') : contains('29,97 FPS'));
      final repaired = realReport().findings.first..state = FixState.FIX_STATE_FIXED;
      expect(healthText(s, locale, repaired).title, locale == 'en'
          ? 'The frame rate changed from 29.97 FPS to 30 FPS'
          : 'Frame rate berubah dari 29,97 FPS menjadi 30 FPS');
      final source = healthText(s, locale, realReport().findings[1]);
      expect(source.title, contains('booth-pc - NDI 1'));
      expect(source.fix, contains('myPresenter Broadcast'));
      final switched = realReport().findings[1]..state = FixState.FIX_STATE_FIXED;
      expect(healthText(s, locale, switched).title, s.healthPreviousFinding(source.title));
    }
    final id = await S.delegate.load(const Locale('id'));
    expect(id.healthFixed, 'Beres');
    final video = _f('output_video_overrun', HealthCheck.HEALTH_CHECK_OUTPUT_VIDEO_OVERRUN,
        StudioApp.STUDIO_APP_MYPRESENTER, 10, 'Broadcast, Stage', '2.5', '1', automatic: false);
    final delayed = healthText(id, 'id', video);
    expect(delayed.title, 'Gambar bisa tersendat di Broadcast, Stage');
    expect(delayed.effect, contains('2,5%'));
    expect(delayed.steps.last, contains('20 detik'));
    expect(delayed.fix, isNull);
  });

  for (final lang in ['en', 'id']) {
    testWidgets('Readiness follows the same Stage monitor across a disconnect in $lang', (tester) async {
      window(tester, lang == 'id' ? const Size(1366, 768) : const Size(1024, 560));
      final (show, core) = await loadedRundown(tester);
      final locale = Locale(lang);
      final s = await S.delegate.load(locale);
      final missing = level(HealthLevel.HEALTH_LEVEL_WARNING, 85)
        ..booth = BoothHealth(displays: [DisplayLink(screenId: 'st')])
        ..findings.add(_f('display.st', HealthCheck.HEALTH_CHECK_DISPLAY_UNAVAILABLE,
            StudioApp.STUDIO_APP_MYPRESENTER, 15, 'Stage Screen', 'missing', '', automatic: false));
      var reads = 0;
      final display = DisplayInfo(id: 'original', width: 1024, height: 768);
      core.answer = (r) {
        if (r.hasGetHealth()) return Response(health: missing);
        if (r.hasGetSetup()) {
          reads++;
          return Response(setup: SetupInfo(displays: [if (reads > 1) display]));
        }
        expect(r.hasSetSettings() || r.hasApplyFixes(), isFalse);
        return null;
      };
      await tester.pumpWidget(app(show, locale: locale));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(HealthGauge));
      await tester.pumpAndSettle();
      final title = s.healthDisplayMissing(s.screenStage);
      expect(find.text(title), findsOneWidget);
      expect(find.text(s.healthApply), findsNothing);
      await tester.ensureVisible(find.text(s.healthSteps));
      await tester.tap(find.text(s.healthSteps));
      await tester.pumpAndSettle();
      expect(find.text(s.healthDisplaySteps.split('\n').first), findsOneWidget);
      final before = reads;
      final connected = level(HealthLevel.HEALTH_LEVEL_OK, 100)
        ..booth = BoothHealth(displays: [DisplayLink(screenId: 'st', width: 1024, height: 768)]);
      show.onHealth!(connected);
      await tester.pumpAndSettle();
      expect(reads, before + 1);
      expect(find.text(title), findsNothing);
      await tester.ensureVisible(find.text(s.healthDetails));
      await tester.tap(find.text(s.healthDetails));
      await tester.pumpAndSettle();
      expect(find.text('${s.screenStage} · 1024 × 768'), findsOneWidget);
      expect(find.text(s.healthDisplayLimit), findsOneWidget);
      show.onHealth!(connected.deepCopy()..booth.frames = 600);
      await tester.pumpAndSettle();
      expect(reads, before + 1, reason: 'A performance sample does not enumerate devices');
      show.onHealth!(missing.deepCopy()..findings.single.actual = 'window'..booth.displays.single.windowFailed = true);
      await tester.pumpAndSettle();
      expect(find.text(s.healthDisplayWindow(s.screenStage)), findsOneWidget);
      expect(find.text('${s.screenStage} · 1024 × 768'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(HealthPanel), findsNothing);
      expect(core.sent, isEmpty);
    });

    testWidgets('Saved streaming advice stays separate from NDI and live problems in $lang', (tester) async {
      window(tester, lang == 'id' ? const Size(1366, 768) : const Size(1024, 560));
      final (show, core) = await loadedRundown(tester);
      show.onTelemetry(rundownTelemetry(slide: 0)); // Two of the three NDI feeds have receivers.
      const obs = StudioApp.STUDIO_APP_OBS;
      final profile = level(HealthLevel.HEALTH_LEVEL_OK, 100)
        ..sources.addAll([
          StudioSource(app: StudioApp.STUDIO_APP_VMIX, setUp: true, reachable: true, version: 'vMix 30.0.0.42'),
          StudioSource(app: obs, version: '60'),
        ])
        ..findings.add(_f('bitrate.obs', HealthCheck.HEALTH_CHECK_BITRATE, obs, 0, 'OBS', '2200', '17000',
            automatic: false));
      core.answer = (r) => r.hasGetHealth() ? Response(health: profile) : null;
      final locale = Locale(lang);
      final s = await S.delegate.load(locale);
      final title = s.healthStreamAdvice(1);
      final bitrate = healthText(s, lang, profile.findings.single);
      await tester.pumpWidget(app(show, locale: locale));
      await tester.pumpAndSettle();
      expect(find.textContaining('NDI'), findsNothing);
      await tester.tap(find.byType(HealthGauge));
      await tester.pumpAndSettle();
      expect(find.textContaining(s.healthCount(1)), findsNothing);
      expect(find.text(bitrate.title), findsNothing);
      final details = find.text(s.healthDetails);
      await tester.ensureVisible(details);
      if (lang == 'en') {
        Focus.of(tester.element(details)).requestFocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      } else {
        await tester.tap(details);
      }
      await tester.pumpAndSettle();
      expect(find.textContaining(s.healthSavedProfile('60')), findsOneWidget);
      expect(find.text(title), findsOneWidget);
      expect(find.text(s.healthStreamScope), findsOneWidget);
      expect(find.text(bitrate.title), findsOneWidget);
      expect(find.text(s.healthApply), findsNothing);
      await tester.ensureVisible(find.text(s.healthSteps));
      await tester.tap(find.text(s.healthSteps));
      await tester.pumpAndSettle();
      expect(find.text(bitrate.steps.last), findsOneWidget);

      final mixed = profile.deepCopy()
        ..score = 85
        ..level = HealthLevel.HEALTH_LEVEL_WARNING
        ..findings.insert(0, _f('frame_rate.obs', HealthCheck.HEALTH_CHECK_FRAME_RATE, obs, 15, 'OBS', '60', '59.94',
            automatic: false));
      show.onHealth!(mixed);
      await tester.pumpAndSettle();
      expect(find.text(s.healthStreamScope), findsOneWidget);
      // The short viewport scrolled down to the requested steps. Review the new issue above them.
      final list = find.descendant(of: find.byType(HealthPanel), matching: find.byType(ListView));
      await tester.drag(list, const Offset(0, 460));
      await tester.pumpAndSettle();
      expect(find.textContaining(s.healthCount(1)), findsOneWidget);
      expect(find.text(s.healthProfileMaster('60', lang == 'id' ? '59,94' : '59.94')), findsOneWidget);
      final live = level(HealthLevel.HEALTH_LEVEL_WARNING, 90)
        ..sources.add(StudioSource(app: obs, setUp: true, reachable: true, version: 'OBS 31.1.2'))
        ..findings.add(profile.findings.single.deepCopy()..weight = 10);
      show.onHealth!(live);
      await tester.pumpAndSettle();
      expect(find.text(title), findsNothing);
      expect(find.textContaining(s.healthCount(1)), findsOneWidget);
      expect(find.text(bitrate.title), findsOneWidget);
      expect(find.text(bitrate.steps.last), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(HealthPanel), findsNothing);
      expect(core.sent, isEmpty);
    });

    testWidgets('Frame rates distinguish saved profiles and live render loss in $lang', (tester) async {
      window(tester, lang == 'id' ? const Size(1366, 768) : const Size(1024, 560));
      final (show, core) = await loadedRundown(tester);
      final locale = Locale(lang);
      final s = await S.delegate.load(locale);
      const obs = StudioApp.STUDIO_APP_OBS;
      final report = level(HealthLevel.HEALTH_LEVEL_OK, 100)
        ..sources.addAll([
          StudioSource(app: StudioApp.STUDIO_APP_MYPRESENTER, setUp: true, reachable: true,
              fpsNumerator: 60, fpsDenominator: 1),
          StudioSource(app: StudioApp.STUDIO_APP_VMIX, setUp: true, reachable: true, version: 'vMix 30'),
          StudioSource(app: obs, setUp: true, reachable: true, version: 'OBS 31.1.2',
              fpsNumerator: 60000, fpsDenominator: 1001, renderFrames: 3596, renderMissed: 2, renderSeconds: 60),
        ])
        ..booth = BoothHealth(
          adapter: 'NVIDIA GeForce RTX 3080 Ti', workP99Us: 4710, frames: 599, missed: 1,
          frameBudgetUs: 16667, peakWorkUs: 39436, peakReadbackUs: 38882, textureCacheMib: 605,
          audio: AudioSink.AUDIO_SINK_PLAYING, softwareVideos: 1,
        );
      core.answer = (r) => r.hasGetHealth() ? Response(health: report) : null;
      await tester.pumpWidget(app(show, locale: locale));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(HealthGauge));
      await tester.pumpAndSettle();
      expect(find.text(s.healthRates), findsNothing);
      await tester.tap(find.text(s.healthDetails));
      await tester.pumpAndSettle();
      final rates = tester.getSemantics(find.text(s.healthRates)).label;
      expect(rates, contains(s.healthAppRate('myPresenter', '60')));
      expect(rates, contains(s.healthAppRate('OBS', lang == 'id' ? '59,94' : '59.94')));
      expect(rates, isNot(contains('vMix')), reason: 'A remote vMix has no readable clock');
      expect(find.text(s.healthRenderTitle), findsOneWidget);
      final peak = s.healthFrameReadback(lang == 'id' ? '39,4' : '39.4', lang == 'id' ? '38,9' : '38.9');
      expect(find.textContaining(peak), findsOneWidget);
      final saved = report.deepCopy()
        ..sources.last.setUp = false..sources.last.reachable = false
        ..sources.last.savedRate = true..sources.last.version = '60'
        ..sources.last.fpsNumerator = 60..sources.last.fpsDenominator = 1
        ..sources[1].fpsNumerator = 60..sources[1].fpsDenominator = 1..sources[1].savedRate = true
        ..booth.peakWorkUs = 7200..booth.peakReadbackUs = 750;
      show.onHealth!(saved);
      await tester.pumpAndSettle();
      expect(find.text(s.healthRenderTitle), findsNothing);
      expect(find.textContaining(peak), findsNothing);
      expect(find.text(s.healthSavedRates('vMix 60 FPS · OBS 60 FPS')), findsOneWidget);
      final mismatch = healthText(s, lang, _f('frame_rate.obs_input', HealthCheck.HEALTH_CHECK_FRAME_RATE,
          obs, 15, 'OBS', '59.94', '60', automatic: false));
      expect(mismatch.title, s.healthInputRate(lang == 'id' ? '59,94' : '59.94', '60'));
      expect(mismatch.fix, isNull);
      final lag = _f('render_lag.obs', HealthCheck.HEALTH_CHECK_OBS_RENDER_LAG, obs,
          10, 'OBS', '1.03', '1', automatic: false);
      final delayed = report.deepCopy()
        ..findings.add(lag)..score = 90..level = HealthLevel.HEALTH_LEVEL_WARNING
        ..sources.last.renderMissed = 37;
      show.onHealth!(delayed);
      await tester.pumpAndSettle();
      final title = s.healthRenderLag(lang == 'id' ? '1,03' : '1.03');
      expect(find.text(title), findsOneWidget);
      expect(find.text(s.healthApply), findsNothing);
      await tester.ensureVisible(find.text(s.healthSteps));
      await tester.tap(find.text(s.healthSteps));
      await tester.pumpAndSettle();
      expect(find.text(s.healthRenderSteps.split('\n').first), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(HealthPanel), findsNothing);
      expect(core.sent, isEmpty);
    });

    testWidgets('Booth performance is two clicks from Readiness in $lang', (tester) async {
      window(tester, lang == 'id' ? const Size(1024, 560) : const Size(1366, 768));
      final (show, core) = await loadedRundown(tester);
      if (lang == 'id') show.onTelemetry(rundownTelemetry(slide: 0));
      final report = level(HealthLevel.HEALTH_LEVEL_OK, 100)
        ..booth = BoothHealth(
          adapter: 'NVIDIA GeForce RTX 3080 Ti', vulkanVideo: true,
          workP99Us: 4310, frameBudgetUs: 16667, frames: 600, textureCacheMib: 275,
          audio: AudioSink.AUDIO_SINK_PLAYING, acceleratedVideos: 1,
        );
      core.answer = (r) => r.hasGetHealth() ? Response(health: report) : null;
      final locale = Locale(lang);
      final s = await S.delegate.load(locale);
      await tester.pumpWidget(app(show, locale: locale));
      await tester.pump();
      expect(find.descendant(of: find.byType(HealthGauge), matching: find.text(s.planCheck)), findsOneWidget);
      await tester.tap(find.byType(HealthGauge));
      await tester.pumpAndSettle();
      expect(find.text(report.booth.adapter), findsNothing);
      await tester.tap(find.text(s.healthDetails));
      await tester.pumpAndSettle();
      expect(find.text(report.booth.adapter), findsOneWidget);
      expect(find.textContaining(s.healthGpuReady), findsOneWidget);
      expect(find.textContaining(lang == 'id' ? '4,3 ms' : '4.3 ms'), findsOneWidget);
      expect(find.text(s.healthDeviceActive).hitTestable(), findsOneWidget);
      expect(find.text(s.healthDetails).hitTestable(), findsOneWidget);
      expect(tester.getBottomLeft(find.byType(HealthPanel)).dy, lessThan(tester.getTopLeft(find.byType(ServiceStrip)).dy));
      final toggle = find.ancestor(of: find.text(s.healthDetails), matching: find.byType(MpDisclosureRow));
      final disclosure = tester.getSemantics(toggle);
      expect(disclosure.label, startsWith(s.healthDetails));
      expect(disclosure.rect.height, tester.getSize(toggle).height);
      final timing = tester.getSemantics(find.text(s.healthFrameTime));
      expect(timing.label, contains(s.healthFrameTip));
      expect(timing.label, isNot(contains(report.booth.adapter)));
      expect(find.textContaining(s.healthFrameTip).hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      show.onHealth!(report.deepCopy()..booth = BoothHealth(
        adapter: 'Test GPU', softwareVideos: 1, audio: AudioSink.AUDIO_SINK_PLAYING,
      ));
      await tester.pump();
      expect(find.textContaining(s.healthGpuInactive), findsOneWidget);
      expect(find.text(s.healthDecodeCounts('0', '1')), findsOneWidget);
      expect(find.textContaining(s.healthGpuReady), findsNothing);
      show.onHealth!(report.deepCopy()..booth = BoothHealth(stale: true));
      await tester.pump();
      expect(find.text(s.healthBooth), findsNothing);
      expect(find.text(report.booth.adapter), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(HealthPanel), findsNothing);
      expect(core.sent, isEmpty);
    });
  }

  testWidgets('Compact Readiness keeps the first repair in view and the source versions reachable', (tester) async {
    window(tester, const Size(1024, 560));
    final core = PlanCore()..protocolMinor = 77;
    final (show, _) = await loadedRundown(tester, fake: core);
    core.show = show;
    core.findings = [
      for (var i = 1; i <= 3; i++)
        CheckFinding(kind: CheckKind.CHECK_KIND_LOWER_THIRD_WRAP, item: i, presentationId: 'a',
          slideId: 'a2', slide: 1, screen: 'Broadcast', text: 'Hai mari berhimpun dan bersukaria', value: 3),
    ];
    final report = realReport();
    core.answer = (r) => r.hasGetHealth() ? Response(health: report) : null;
    final live = rundownTelemetry(slide: 2);
    live.outputs
      ..clear()
      ..add(OutputState(screenId: 'bc'));
    show.onTelemetry(live);
    await tester.pumpWidget(app(show, locale: const Locale('id')));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(HealthGauge));
    await tester.pumpAndSettle();
    final repair = find.text('Atur myPresenter ke 30 FPS');
    expect(repair.hitTestable(), findsOneWidget);
    final position = tester.getCenter(repair);
    await tester.tap(find.text('Periksa isi'));
    await tester.pumpAndSettle();
    expect(find.text('Isi · 4 dari 7 kartu siap'), findsOneWidget);
    expect(repair.hitTestable(), findsOneWidget);
    expect(tester.getCenter(repair), position);
    await tester.drag(find.byType(HealthPanel), const Offset(0, -600));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Detail teknis'));
    await tester.pumpAndSettle();
    expect(find.textContaining('vMix 30.0.0.42').hitTestable(), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(HealthPanel), findsNothing);
  });

  testWidgets('Audio loss keeps the tally visible and opens one actionable finding', (tester) async {
    window(tester, const Size(1366, 768));
    final (h, _) = controller();
    final state = OutputState(receivers: 1, program: true, recentAudioGap: Int64(12837));
    final report = realReport()..findings.clear();
    report.findings.add(_f('output_audio_gap', HealthCheck.HEALTH_CHECK_OUTPUT_AUDIO_GAP,
        StudioApp.STUDIO_APP_MYPRESENTER, 10, 'Broadcast', '268', '', automatic: false));
    h.report.value = report;
    await tester.pumpWidget(_board(Align(
      alignment: Alignment.topRight,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        TallyLabel(state), const SizedBox(width: 16), TallyLabel(state, compact: true),
        const SizedBox(width: 16), HealthGauge(health: h),
      ]),
    )));
    await tester.pumpAndSettle();
    expect(find.text('PGM'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Audio interrupted')), findsNWidgets(2));
    await tester.tap(find.byType(HealthGauge));
    await tester.pumpAndSettle();
    expect(find.text('Audio interrupted on Broadcast'), findsOneWidget);
    expect(find.textContaining('268 ms'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(HealthPanel), findsNothing);
    final id = await S.delegate.load(const Locale('id'));
    final finding = healthText(id, 'id', report.findings.single);
    expect(finding.title, 'Audio terputus di Broadcast');
    expect(finding.steps.last, contains('1 menit'));
  });

  testWidgets('Sound without an output device leads from Readiness to the Audio settings', (tester) async {
    window(tester, const Size(1366, 768));
    final (h, _) = controller();
    h.report.value = level(HealthLevel.HEALTH_LEVEL_WARNING, 90)
      ..findings.add(_f('audio_unheard', HealthCheck.HEALTH_CHECK_AUDIO_SINK, StudioApp.STUDIO_APP_MYPRESENTER, 10,
          'myPresenter', '', '', automatic: false));
    final opened = <String>[];
    await tester.pumpWidget(_board(Align(alignment: Alignment.topRight, child: HealthGauge(health: h, onSettings: opened.add))));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(HealthGauge));
    await tester.pumpAndSettle();
    expect(find.text('Sound plays, but no output device is selected'), findsOneWidget);
    await tester.tap(find.text('Audio settings'));
    await tester.pumpAndSettle();
    expect(opened, ['audio']);
    expect(find.byType(HealthPanel), findsNothing);
    final id = await S.delegate.load(const Locale('id'));
    expect(healthText(id, 'id', h.report.value!.findings.single).title, 'Ada suara, tetapi perangkat output belum dipilih');
  });

  testWidgets('A delayed system scan cannot contradict the current receiver readings', (tester) async {
    window(tester, const Size(1366, 768));
    final (h, _) = controller();
    h.show.onSnapshot(snapshot());
    final ok = level(HealthLevel.HEALTH_LEVEL_OK, 100);
    h.report.value = ok;
    void video(int permille) => h.show.outputs.value = [OutputState(
      screenId: 'bc', receivers: 1, videoOverrunPermille: permille,
    )];
    video(0);
    await tester.pumpWidget(_board(Align(alignment: Alignment.topRight, child: HealthGauge(health: h))));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(HealthGauge));
    await tester.pumpAndSettle();
    expect(find.text('System 100'), findsOneWidget);
    video(48);
    await tester.pumpAndSettle();
    expect(find.text('System 100'), findsNothing);
    expect(find.text('Checking'), findsWidgets);
    expect(find.text('Video can stutter on Broadcast'), findsOneWidget);
    await tester.tap(find.text('Video can stutter on Broadcast'));
    await tester.pumpAndSettle();
    final warning = level(HealthLevel.HEALTH_LEVEL_WARNING, 90)
      ..findings.add(_f('output_video_overrun', HealthCheck.HEALTH_CHECK_OUTPUT_VIDEO_OVERRUN,
          StudioApp.STUDIO_APP_MYPRESENTER, 10, 'Broadcast, Stage', '2.6', '1', automatic: false));
    h.report.value = warning;
    video(33);
    await tester.pumpAndSettle();
    expect(find.text('System 90'), findsOneWidget);
    expect(find.textContaining('3.3%'), findsNWidgets(2));
    expect(find.textContaining('2.6%'), findsNothing);
    expect(find.text('Video can stutter on Broadcast'), findsOneWidget);
    expect(warning.findings.single.actual, '2.6');
    video(0);
    await tester.pumpAndSettle();
    expect(find.text('System 90'), findsNothing);
    expect(find.textContaining('Video can stutter'), findsNothing);
    h.report.value = ok;
    await tester.pumpAndSettle();
    expect(find.text('System 100'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(HealthPanel), findsNothing);
  });

  testWidgets('Readiness flags spare NDI feeds independently and uses booth hours before the first cue', (tester) async {
    window(tester, const Size(1366, 768));
    final (health, core) = controller();
    final show = health.show..onSnapshot(snapshot());
    final utc = DateTime.utc(2026, 12, 13, 20, 16, 59, 998);
    final report = level(HealthLevel.HEALTH_LEVEL_OK, 100)
      ..checkedMs = Int64(utc.subtract(const Duration(seconds: 5)).millisecondsSinceEpoch);
    void update({bool onPreview = false}) {
      show.onTelemetry(Telemetry(
        playlist: 'pl', // The booth has selected a plan but has no live slide yet.
        wallClockMs: Int64(utc.millisecondsSinceEpoch),
        boothSecond: 3 * 3600 + 17 * 60,
        outputs: [
          OutputState(screenId: 'scr', program: true),
          OutputState(screenId: 'bc', preview: onPreview),
        ],
      ));
    }
    update();
    await tester.pump();
    health.report.value = report;
    await tester.pumpWidget(_board(Align(alignment: Alignment.topRight, child: HealthGauge(health: health))));
    await tester.pumpAndSettle();
    expect(find.text('1 thing to check'), findsOneWidget);
    expect(show.serviceClock.value, isNull);
    expect(show.boothSecond, 3 * 3600 + 17 * 60);
    await tester.tap(find.byType(HealthGauge));
    await tester.pumpAndSettle();
    expect(find.textContaining('Checked at 03.16'), findsOneWidget);
    expect(find.textContaining('Not connected to a screen: Broadcast.'), findsOneWidget);
    expect(find.text('System 100'), findsOneWidget);
    update(onPreview: true);
    await tester.pumpAndSettle();
    expect(find.text('Ready'), findsOneWidget);
    expect(find.text('System 100'), findsOneWidget);
    expect(health.report.value, same(report));
    expect(core.sent, isEmpty);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(HealthPanel), findsNothing);
  });

  testWidgets('Readiness names the output change and keeps unchecked details separate from repairs', (tester) async {
    window(tester, const Size(1920, 1032));
    final report = realReport();
    final (h, _) = controller(report: report);
    await tester.pumpWidget(_board(Align(alignment: Alignment.topLeft, child: HealthPanel(health: h, onClose: () {}))));
    await tester.pumpAndSettle();
    final details = find.text('Technical details');
    expect(find.textContaining('NVENC'), findsNothing);
    await tester.tap(details);
    await tester.pumpAndSettle();
    expect(find.textContaining('NVENC'), findsOneWidget);
    await tester.tap(details);
    await tester.pumpAndSettle();
    expect(find.textContaining('NVENC'), findsNothing);
    expect(sent(h).where((r) => r.hasApplyFixes()), isEmpty);
    for (final (label, finding) in [
      ('Switch OBS source', report.findings.last),
      ('Set myPresenter to 30 FPS', report.findings.first),
    ]) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(sent(h).last.applyFixes, ApplyFixes(ids: [finding.id]));
    }
  });

  testWidgets('Readiness offers batch fixes only for multiple safe findings', (tester) async {
    window(tester, const Size(1140, 1520));
    final report = afterFixes();
    final (h, _) = controller(report: report);
    await tester.pumpWidget(_board(Align(alignment: Alignment.topLeft, child: HealthPanel(health: h, onClose: () {}))));
    await tester.pumpAndSettle();
    expect(find.textContaining('Apply safe fixes'), findsNothing);
    await tester.tap(find.text('Apply fix'));
    await tester.pumpAndSettle();
    expect(sent(h).last.applyFixes, ApplyFixes(ids: ['alpha.screen']));
    final both = report.deepCopy();
    both.findings.firstWhere((f) => f.id == 'sample_rate.obs').state = FixState.FIX_STATE_OPEN;
    h.report.value = both;
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply safe fixes (2)'));
    await tester.pumpAndSettle();
    expect(sent(h).last.applyFixes.allSafe, isTrue);
  });

  testWidgets('the gauge counts what to check; a click opens the panel and Esc closes it', (tester) async {
    window(tester, const Size(1400, 900));
    final (h, _) = controller();
    await tester.pumpWidget(
      _board(
        Align(
          alignment: Alignment.topRight,
          child: HealthGauge(health: h),
        ),
      ),
    );
    expect(find.text('Readiness'), findsOneWidget, reason: 'an unfinished check never reads as ready');
    h.report.value = realReport();
    await tester.pump();
    expect(find.text('2 things to check'), findsOneWidget);
    await tester.tap(find.byType(HealthGauge));
    await tester.pumpAndSettle();
    expect(find.text('myPresenter sends 29.97 FPS. The vMix setting is 30 FPS.'), findsOneWidget);
    expect(
      find.text('The new frame rate applies to all outputs immediately.'),
      findsOneWidget,
    );
    expect(find.textContaining('Apply safe fixes'), findsNothing, reason: 'nothing safe to apply');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(HealthPanel), findsNothing);
  });

  testWidgets('the title bar holds the gauge right of the clock', (tester) async {
    window(tester, const Size(1920, 120));
    final (h, _) = controller(report: realReport());
    clockNow = () => DateTime(2026, 12, 13, 7, 30, 15);
    final (show, _) = await loaded(tester);
    await tester.pumpWidget(_board(SizedBox(width: 480, child: TitleTools(show: show, health: h, onHelp: () {}, onSettings: () {}))));
    await tester.pump();
    final clock = tester.getCenter(find.text('07.30.15'));
    final gauge = tester.getCenter(find.byType(HealthGauge));
    expect(gauge.dx, greaterThan(clock.dx));
  });

  for (final (size, text) in const [
    (Size(1707, 912), 1.0),
    (Size(1366, 720), 1.0),
    (Size(1093, 566), 1.0),
    (Size(1920, 1032), 1.25),
    (Size(1920, 1032), 1.5),
    (Size(1920, 1032), 2.0),
  ]) {
    testWidgets('the title bar fits with the gauge at ${size.width.toInt()} x ${size.height.toInt()}, text ${text}x', (
      tester,
    ) async {
      window(tester, size, text: text);
      final (show, core) = await loaded(tester);
      core.answer = (r) => r.hasGetHealth() ? Response(health: level(HealthLevel.HEALTH_LEVEL_CRITICAL, 100)) : null;
      await tester.pumpWidget(app(show));
      await tester.pump();
      final button = find.byWidgetPredicate((w) => w is Pressable && (w.semanticLabel?.startsWith('Readiness.') ?? false));
      expect(button, findsOneWidget);
      expect(tester.getRect(button).height, greaterThanOrEqualTo(32));
      expect(tester.takeException(), isNull);
      final gauge = tester.getRect(find.byType(HealthGauge));
      expect(gauge.right, lessThanOrEqualTo(size.width));
    });
  }

  testWidgets('golden: the panel on the real report, the fix states, and the gauge levels', (tester) async {
    window(tester, const Size(1140, 1520));
    final (real, _) = controller();
    final (fixed, _) = controller();
    real.report.value = realReport();
    fixed.report.value = afterFixes();
    Widget gauge(HealthReport? r) {
      final (g, _) = controller();
      g.report.value = r;
      return HealthGauge(health: g);
    }

    await tester.pumpWidget(
      _board(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                for (final r in [
                  null,
                  level(HealthLevel.HEALTH_LEVEL_OK, 100),
                  level(HealthLevel.HEALTH_LEVEL_WARNING, 60),
                  level(HealthLevel.HEALTH_LEVEL_CRITICAL, 35),
                ]) ...[gauge(r), const SizedBox(width: 24)],
              ],
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HealthPanel(health: real, onClose: () {}),
                const SizedBox(width: 24),
                HealthPanel(health: fixed, onClose: () {}),
              ],
            ),
          ],
        ),
      ),
    );
    await tester.tap(find.text('Show steps').first); // the size vMix needs: the steps a person takes
    await tester.pumpAndSettle();
    await expectLater(find.byType(Column).first, matchesGoldenFile('goldens/health_panel.png'));
  }, skip: !linux);

  testWidgets('Readiness shows studio signals only for current API responses', (tester) async {
    window(tester, const Size(540, 820));
    final (health, _) = controller();
    final report = realReport();
    report.findings.removeWhere((f) => f.app == StudioApp.STUDIO_APP_OBS);
    report.sources
      ..clear()
      ..addAll([
        StudioSource(app: StudioApp.STUDIO_APP_OBS, setUp: true, reachable: true, streaming: true, recording: true,
          version: 'OBS 32', program: 'Kamera mimbar', presenterActive: true, streamSeconds: 45, streamKbps: 7528, streamSkipped: 2),
        StudioSource(app: StudioApp.STUDIO_APP_VMIX, setUp: true, reachable: true, streaming: false,
          recording: true, recordingPaused: true, program: 'Panggung utama', version: 'vMix 30'),
      ]);
    health.report.value = report;
    await tester.pumpWidget(_board(HealthPanel(health: health, onClose: () {}), locale: const Locale('id')));
    await tester.pumpAndSettle();
    expect(find.text('Sedang siaran'), findsOneWidget);
    expect(find.text('Rekaman dijeda'), findsOneWidget);
    expect(find.text('NDI myPresenter aktif'), findsOneWidget);
    expect(find.textContaining('7528 kbps'), findsOneWidget);
    health.report.value = report.deepCopy()
      ..sources.first.reachable = false
      ..sources.last.clearStreaming();
    await tester.pumpAndSettle();
    expect(find.text('Kamera mimbar'), findsNothing);
    expect(find.text('Siaran mati'), findsNothing);
    expect(find.text('Panggung utama'), findsOneWidget);
    health.report.value = level(HealthLevel.HEALTH_LEVEL_OK, 100)
      ..sources.add(StudioSource(app: StudioApp.STUDIO_APP_OBS));
    await tester.pumpAndSettle();
    expect(find.text('Kanal, gain, dan tunda'), findsNothing);
    await tester.tap(find.text('Detail teknis'));
    await tester.pumpAndSettle();
    expect(find.textContaining('OBS: belum diatur'), findsOneWidget);
  });

  testWidgets('Readiness shows confirmed booth transfer bytes and speed', (tester) async {
    window(tester, const Size(600, 820));
    final (health, _) = controller();
    health.report.value = realReport()..backup = BackupProgress(
      mode: 'event', state: 'uploading', rundown: 'Ibadah Minggu',
      done: Int64(5000000), total: Int64(20000000), speed: Int64(1250000),
    );
    await tester.pumpWidget(_board(HealthPanel(health: health, onClose: () {}), locale: const Locale('id')));
    await tester.pumpAndSettle();
    expect(find.text('Cadangan cloud · Mengunggah'), findsOneWidget);
    expect(find.textContaining('25% · 5.0 MB / 20.0 MB · 1.3 MB/s'), findsOneWidget);
    final s = S.of(tester.element(find.byType(HealthPanel)));
    expect(find.text(s.healthBackupBooth), findsNothing);
    // No settings route on Web. Direct the operator to the booth only on failure.
    health.report.value = level(HealthLevel.HEALTH_LEVEL_OK, 100)..backup = BackupProgress(mode: 'event', state: 'error');
    await tester.pumpAndSettle();
    expect(find.text(s.healthBackupBooth), findsOneWidget);
    expect(find.textContaining(s.healthCount(1)), findsOneWidget);
    expect(find.textContaining(s.healthNothing), findsNothing);
    expect(find.text(s.healthBackupSync), findsNothing);
    health.report.value = health.report.value!.deepCopy()..backup.state = 'synced';
    await tester.pumpAndSettle();
    expect(find.text(s.healthBackupBooth), findsNothing);
  });

  testWidgets('golden: the panel in Indonesian', (tester) async {
    window(tester, const Size(600, 1300));
    final (real, _) = controller();
    real.report.value = realReport();
    await tester.pumpWidget(
      _board(
        HealthPanel(health: real, onClose: () {}),
        locale: const Locale('id'),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(find.byType(HealthPanel), matchesGoldenFile('goldens/health_panel_id.png'));
  }, skip: !linux);
}
