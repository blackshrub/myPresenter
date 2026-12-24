import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

import '../api/client.dart';
import '../api/pb/api.pb.dart';
import '../l10n/strings.dart';
import '../platform/window_frame.dart' show macDesktop;
import '../show/output_status.dart';
import '../state/show.dart';

/// System health (core/src/studio.rs): the core checks that myPresenter, vMix and OBS agree and sends
/// a report when it changes. A fix runs only when the operator approves it here; the core checks the
/// finding again at once and answers with the new report.
class HealthController {
  HealthController(this.show, {this.onDisplayChange}) {
    show.onHealth = _accept;
    show.core.link.addListener(_linked);
    _linked();
  }

  final ShowController show;
  final VoidCallback? onDisplayChange;

  /// The last report; null before the first one.
  final report = ValueNotifier<HealthReport?>(null);

  // The sender updates its counters more often than Studio scans the mixer.
  // Never estimate the score locally. Hide it during a change of state, and
  // use the monitor's current readings for the detail of a confirmed warning.
  bool get waitingForOutputs {
    final r = report.value;
    final outputs = show.outputs.value;
    if (!_connected || r == null || outputs.isEmpty) return false;
    bool reported(HealthCheck kind) =>
        r.findings.any((f) => f.kind == kind && f.state != FixState.FIX_STATE_FIXED);
    return outputs.any((o) => o.audioGap) != reported(HealthCheck.HEALTH_CHECK_OUTPUT_AUDIO_GAP) ||
        outputs.any((o) => o.videoDelay) != reported(HealthCheck.HEALTH_CHECK_OUTPUT_VIDEO_OVERRUN);
  }

  HealthFinding? currentFinding(HealthFinding finding, S s) {
    if (finding.kind == HealthCheck.HEALTH_CHECK_DISPLAY_UNAVAILABLE) {
      final screen = show.lib.value.screens.where((x) => 'display.${x.id}' == finding.id).firstOrNull;
      if (screen != null) return finding.deepCopy()..subject = liveOutputName(s, screen);
    }
    // The mixer names its own inputs. Everywhere else the subject is one of our screens.
    if (finding.app == StudioApp.STUDIO_APP_MYPRESENTER && screenLabel(s, finding.subject) != finding.subject) {
      return finding.deepCopy()..subject = screenLabel(s, finding.subject);
    }
    final outputs = show.outputs.value;
    final audio = finding.kind == HealthCheck.HEALTH_CHECK_OUTPUT_AUDIO_GAP;
    if (outputs.isEmpty || finding.state == FixState.FIX_STATE_FIXED ||
        !audio && finding.kind != HealthCheck.HEALTH_CHECK_OUTPUT_VIDEO_OVERRUN) {
      return finding;
    }
    final screens = <String>[];
    var worst = 0;
    for (final output in outputs) {
      if (audio ? !output.audioGap : !output.videoDelay) continue;
      final screen = show.lib.value.screens.where((x) => x.id == output.screenId).firstOrNull;
      screens.add(screen == null ? output.screenId : liveOutputName(s, screen));
      final value = audio ? output.gapMillis : output.videoOverrunPermille;
      if (value > worst) worst = value;
    }
    if (screens.isEmpty) return null;
    return finding.deepCopy()
      ..subject = screens.join(', ')
      ..actual = audio ? worst.toString() : (worst / 10).toStringAsFixed(1);
  }

  /// What the operator still has to look at.
  List<HealthFinding> openFindings(S s) => [
    for (final f in report.value?.findings ?? const <HealthFinding>[])
      if (f.state != FixState.FIX_STATE_FIXED && !isStreamAdvice(f)) ?currentFinding(f, s),
  ];

  /// Screens that no device takes. A screen that a mixer waits for has its own finding.
  List<String> unseenScreens(S s) => [
    if (_connected)
      for (final o in outputsInUse(show))
        if (!o.receiving && report.value?.findings.any((f) => f.id == 'no_receiver.${o.screenId}') != true)
          o.receiverName(s, show.lib.value),
  ];

  /// Requests on their way: finding ids, 'safe' (all safe fixes), 'check', and 'undo ' plus an id.
  final busy = ValueNotifier<Set<String>>(const {});

  /// Why the last request got no report.
  final problem = ValueNotifier<String?>(null);

  var _connected = false;
  int _session = 0;
  int _request = 0;
  bool get connected => _connected;

  void _accept(HealthReport next) {
    if (!_connected) return;
    final current = report.value;
    if (current != null && current.checkedMs > next.checkedMs) return;
    report.value = next;
    problem.value = null;
    if (next.hasBooth() && !next.booth.stale && current != null &&
        !listEquals(current.booth.displays, next.booth.displays)) {
      onDisplayChange?.call();
    }
  }

  // A new connection (the core started again) brings a fresh report; a slow link does not.
  void _linked() {
    final up = show.core.link.value == Link.ok || show.core.link.value == Link.slow;
    if (up == _connected) return;
    _connected = up;
    _session++;
    if (up) {
      refresh();
    } else {
      report.value = null;
      busy.value = const {};
      problem.value = null;
    }
  }

  bool get canCaptureProgram => _connected && show.core.protocolMinor >= 62 && !show.remoteReadOnly;
  // Start over can leave the previous segment in telemetry. Only a matching
  // visit still belongs to the run after the operator clears the outputs.
  bool get canTestSignal => !kIsWeb && canCaptureProgram && !show.air.value.active &&
      show.serviceClock.value == null && show.pending.value == null;

  Future<bool> testSignal(String screenId) async {
    if (!canTestSignal || screenId.isEmpty || busy.value.isNotEmpty) return false;
    final session = _session;
    final previous = report.value?.sources.expand((s) => s.paths)
        .where((p) => p.screenId == screenId && p.canTest).firstOrNull;
    if (previous == null) return false;
    await _ask(Request(testSignal: screenId), 'testSignal');
    return session == _session && report.value?.sources.expand((s) => s.paths).any((p) =>
        p.screenId == screenId && p.patternAtMs > previous.patternAtMs) == true;
  }

  Future<Uint8List?> programReturn(String name) async {
    if (!canCaptureProgram || name.isEmpty) return null;
    final session = _session;
    try {
      final response = await show.core.request(Request(getHealth: GetHealth(programReturn: true)),
          timeout: const Duration(seconds: 10));
      if (session != _session || !canCaptureProgram || !response.hasHealth()) return null;
      final src = response.health.sources.where((x) => x.app == StudioApp.STUDIO_APP_OBS &&
          x.program == name && x.reachable).firstOrNull;
      if (src == null || src.returnJpeg.isEmpty) return null;
      return Uint8List.fromList(src.returnJpeg);
    } on Exception {
      return null;
    }
  }

  Future<void> refresh({bool recheck = false}) =>
      _ask(Request(getHealth: GetHealth(recheck: recheck)), recheck ? 'check' : null);

  /// The operator approved this finding's fix.
  Future<void> apply(String id) => _ask(Request(applyFixes: ApplyFixes(ids: [id])), id);

  /// The operator approved every safe fix.
  Future<void> applySafe() => _ask(Request(applyFixes: ApplyFixes(allSafe: true)), 'safe');

  Future<void> undo(String id) => _ask(Request(undoFix: UndoFix(id: id)), 'undo $id');

  Future<void> _ask(Request r, String? key) async {
    if (!_connected || busy.value.isNotEmpty) return;
    final session = _session;
    final request = ++_request;
    final previous = report.value;
    if (key != null) busy.value = {...busy.value, key};
    void failed(String message) {
      if (session != _session || request != _request) return;
      if (r.hasGetHealth()) {
        // A push can answer the check while a slow request is still in flight.
        if (!identical(report.value, previous)) return;
        report.value = null;
      }
      if (!r.hasTestSignal()) problem.value = message;
    }
    try {
      // fixes wait for OBS and vMix (2 s each at most) and are checked again before the answer
      final res = await show.core.request(r, timeout: const Duration(seconds: 35));
      // A late answer to the initial scan must not restore a score cleared
      // by a newer check, even when there is no longer a timestamp to compare.
      if (session != _session || request != _request) return;
      if (res.hasHealth()) {
        _accept(res.health);
      } else if (key != null) {
        failed('');
      }
    } on CoreError catch (e) {
      failed(e.message);
    } finally {
      if (session == _session && key != null) busy.value = {...busy.value}..remove(key);
    }
  }

  void dispose() {
    _session++;
    _connected = false;
    show.core.link.removeListener(_linked);
    show.onHealth = null;
  }
}

/// Open findings with a safe automatic fix: what "Apply safe fixes" runs.
int safeCount(HealthReport r) => r.findings
    .where((f) => f.safe && (f.state == FixState.FIX_STATE_OPEN || f.state == FixState.FIX_STATE_FAILED))
    .length;

// Matches the saved profile advice in studio::score. Never demote a live
// bitrate measurement, a failed change or another zero-weight finding.
bool isStreamAdvice(HealthFinding f) =>
    f.app == StudioApp.STUDIO_APP_OBS && f.weight == 0 && !f.critical &&
    f.state == FixState.FIX_STATE_OPEN && f.fix == FixKind.FIX_KIND_MANUAL &&
    const {
      HealthCheck.HEALTH_CHECK_BITRATE,
      HealthCheck.HEALTH_CHECK_ENCODER,
      HealthCheck.HEALTH_CHECK_KEYFRAME,
    }.contains(f.kind);

/// What a finding says, in the operator's language (docs/ui/copy.md): what is wrong, what it does to
/// the picture or sound, and the fix the Apply button runs or the steps a person takes.
class HealthText {
  const HealthText(this.title, this.effect, {this.fix, this.action, this.steps = const []});
  final String title, effect;
  final String? fix, action;
  final List<String> steps;
}

/// Numbers in the PC's regional format: 29.97 in English, 29,97 in Indonesian.
class _Values {
  _Values(String locale) : _n = NumberFormat('0.##', locale);
  final NumberFormat _n;

  String number(String v) => double.tryParse(v) == null ? v : _n.format(double.parse(v));
  String thousandth(String v) => double.tryParse(v) == null ? v : _n.format(double.parse(v) / 1000);

  /// kbit/s to the upload the stream needs: 1.5 times the bitrate, in Mbit/s.
  String upload(String kbps) => double.tryParse(kbps) == null ? kbps : _n.format(double.parse(kbps) * 1.5 / 1000);
}

/// "BOOTH-PC (myPresenter Broadcast)" -> "myPresenter Broadcast".
String ndiSender(String name) {
  final i = name.indexOf(' (');
  return i < 0 || !name.endsWith(')') ? name : name.substring(i + 2, name.length - 1);
}

/// OBS's and DistroAV's own labels for what the core reports.
String _obsLabel(HealthCheck check, String v) => switch ((check, v)) {
  (HealthCheck.HEALTH_CHECK_NDI_BANDWIDTH, 'highest') => 'Highest',
  (HealthCheck.HEALTH_CHECK_NDI_BANDWIDTH, 'lowest') => 'Lowest',
  (HealthCheck.HEALTH_CHECK_NDI_BANDWIDTH, 'audio_only') => 'Audio Only',
  (HealthCheck.HEALTH_CHECK_NDI_LATENCY, 'normal') => 'Normal (safe)',
  (HealthCheck.HEALTH_CHECK_NDI_LATENCY, 'low') => 'Low',
  (HealthCheck.HEALTH_CHECK_NDI_LATENCY, 'lowest') => 'Lowest (unbuffered)',
  (HealthCheck.HEALTH_CHECK_NDI_SYNC, 'network') => 'Network',
  (HealthCheck.HEALTH_CHECK_NDI_SYNC, 'source_timing') => 'Source Timing',
  _ => v,
};

/// "NV12 709 Partial" as OBS writes it ("NV12, Rec. 709, Limited"); an NDI source as DistroAV does.
String _colour(String v, {required bool source}) => v
    .split(' ')
    .map(
      (p) => switch (p) {
        '709' || '601' => source ? 'BT.$p' : 'Rec. $p',
        '2100' => 'BT.2100',
        'Partial' => 'Limited',
        _ => p,
      },
    )
    .join(', ');

String _when(String ms) {
  final when = DateTime.fromMillisecondsSinceEpoch(int.tryParse(ms) ?? 0);
  return '${operatorDate(when)} · ${DateFormat('HH.mm', 'en_US').format(when)}';
}

/// The terms a technician asks for. The finding itself says it in plain words.
String? technicalDetail(S s, HealthFinding f) => switch (f.kind) {
  HealthCheck.HEALTH_CHECK_LINK_SPEED => s.healthLinkDetail(f.subject, f.actual),
  HealthCheck.HEALTH_CHECK_ALPHA => s.healthAlphaDetail(f.subject),
  _ => null,
};

HealthText healthText(S s, String locale, HealthFinding f) {
  final v = _Values(locale);
  final (a, e, subject) = (f.actual, f.expected, f.subject);
  List<String> lines(String text) => text.split('\n');
  final obs = f.app == StudioApp.STUDIO_APP_OBS;
  final profile = obs && f.fix == FixKind.FIX_KIND_MANUAL;
  final issue = switch (f.kind) {
    HealthCheck.HEALTH_CHECK_FRAME_RATE when f.app == StudioApp.STUDIO_APP_MYPRESENTER => HealthText(
      s.healthFrameRateOwn(v.number(a), v.number(e)),
      s.healthFrameRateOwnEffect,
      action: s.healthSetRate(appName(s, f.app), v.number(e)),
      fix: s.healthFrameRateOwnFix(v.number(e)),
    ),
    HealthCheck.HEALTH_CHECK_FRAME_RATE when f.id == 'frame_rate.obs_input' => HealthText(
      s.healthInputRate(v.number(a), v.number(e)),
      s.healthInputEffect,
      steps: lines(s.healthInputSteps),
    ),
    HealthCheck.HEALTH_CHECK_FRAME_RATE when f.id == 'frame_rate.obs_profile' => HealthText(
      s.healthProfileRate(v.number(a), v.number(e)),
      s.healthProfileRateEffect,
      steps: lines(s.healthProfileRateSteps(v.number(e))),
    ),
    HealthCheck.HEALTH_CHECK_FRAME_RATE when profile => HealthText(
      s.healthProfileMaster(v.number(a), v.number(e)),
      s.healthProfileRateEffect,
      steps: lines(s.healthProfileRateSteps(v.number(e))),
    ),
    HealthCheck.HEALTH_CHECK_FRAME_RATE => HealthText(
      s.healthFrameRate(v.number(a), v.number(e)),
      s.healthFrameRateEffect,
      action: s.healthSetRate(appName(s, f.app), v.number(e)),
      fix: s.healthFrameRateFix(v.number(e)),
    ),
    HealthCheck.HEALTH_CHECK_RESOLUTION when f.app == StudioApp.STUDIO_APP_MYPRESENTER => HealthText(
      s.healthResolutionVmix(subject, a.replaceAll('x', ' × '), e.replaceAll('x', ' × ')),
      s.healthResolutionVmixEffect,
      steps: lines(s.healthResolutionVmixSteps(subject, e.replaceAll('x', ' × '))),
    ),
    HealthCheck.HEALTH_CHECK_RESOLUTION => HealthText(
      s.healthResolution(subject, a.replaceAll('x', ' × '), e.replaceAll('x', ' × ')),
      s.healthResolutionEffect,
      steps: lines(s.healthResolutionSteps(e.replaceAll('x', ' × '))),
    ),
    HealthCheck.HEALTH_CHECK_NDI_BANDWIDTH => HealthText(
      s.healthBandwidth(subject, _obsLabel(f.kind, a)),
      s.healthBandwidthEffect,
      fix: s.healthBandwidthFix(_obsLabel(f.kind, e)),
    ),
    HealthCheck.HEALTH_CHECK_NDI_SOURCE => HealthText(
      obs ? s.healthSourceObs(subject, ndiSender(a)) : s.healthSourceVmix(subject, ndiSender(a)),
      obs ? s.healthSourceObsEffect : s.healthSourceVmixEffect,
      action: s.healthSwitchSource(appName(s, f.app)),
      fix: s.healthSourceFix(ndiSender(e)),
    ),
    HealthCheck.HEALTH_CHECK_NDI_LATENCY => HealthText(
      s.healthLatency(subject, _obsLabel(f.kind, a)),
      s.healthLatencyEffect,
      fix: s.healthSetTo(_obsLabel(f.kind, e)),
    ),
    HealthCheck.HEALTH_CHECK_NDI_SYNC => HealthText(
      s.healthSync(subject, _obsLabel(f.kind, a)),
      s.healthSyncEffect,
      fix: s.healthSetTo(_obsLabel(f.kind, e)),
    ),
    HealthCheck.HEALTH_CHECK_ENCODER when isStreamAdvice(f) => HealthText(
      s.healthProfileEncoder(a),
      s.healthEncoderEffect,
      steps: lines(s.healthProfileEncoderSteps),
    ),
    HealthCheck.HEALTH_CHECK_ENCODER => HealthText(
      s.healthEncoder(a),
      s.healthEncoderEffect,
      steps: lines(s.healthEncoderSteps(e)),
    ),
    HealthCheck.HEALTH_CHECK_KEYFRAME => HealthText(
      s.healthKeyframe(v.number(a), v.number(e)),
      s.healthKeyframeEffect,
      steps: lines(s.healthKeyframeSteps(v.number(e))),
    ),
    HealthCheck.HEALTH_CHECK_BITRATE => HealthText(
      s.healthBitrate(v.thousandth(a), v.thousandth(e)),
      s.healthBitrateEffect,
      fix: f.fix == FixKind.FIX_KIND_AUTOMATIC ? s.healthBitrateFix(v.thousandth(e), v.upload(e)) : null,
      steps: f.fix == FixKind.FIX_KIND_AUTOMATIC ? const [] : lines(s.healthBitrateSteps(v.upload(e), e)),
    ),
    HealthCheck.HEALTH_CHECK_SAMPLE_RATE when obs => HealthText(
      profile ? s.healthProfileAudio(v.thousandth(a), v.thousandth(e)) : s.healthRateObs(v.thousandth(a), v.thousandth(e)),
      s.healthRateObsEffect,
      fix: s.healthRateObsFix(v.thousandth(e)),
    ),
    HealthCheck.HEALTH_CHECK_SAMPLE_RATE when f.app == StudioApp.STUDIO_APP_VMIX => HealthText(
      s.healthRateVmix(v.thousandth(a), v.thousandth(e)),
      s.healthRateVmixEffect,
      steps: lines(s.healthRateVmixSteps(e)),
    ),
    HealthCheck.HEALTH_CHECK_SAMPLE_RATE => HealthText(
      s.healthRateOwn(subject, v.thousandth(a)),
      s.healthRateOwnEffect(v.thousandth(e)),
      steps: lines(macDesktop ? s.healthRateOwnStepsMac(subject, e) : s.healthRateOwnSteps(subject, e)),
    ),
    HealthCheck.HEALTH_CHECK_COLOUR when f.id == 'colour.obs' => HealthText(
      profile ? s.healthProfileColor(_colour(a, source: false), _colour(e, source: false))
          : s.healthColourObs(_colour(a, source: false), _colour(e, source: false)),
      s.healthColourEffect,
      fix: s.healthSetTo(_colour(e, source: false)),
    ),
    HealthCheck.HEALTH_CHECK_COLOUR => HealthText(
      s.healthColourSource(subject, _colour(a, source: true), _colour(e, source: true)),
      s.healthColourEffect,
      fix: s.healthSetTo(_colour(e, source: true)),
    ),
    HealthCheck.HEALTH_CHECK_OBS_RENDER_LAG => HealthText(
      s.healthRenderLag(v.number(a)),
      s.healthRenderEffect,
      steps: lines(s.healthRenderSteps),
    ),
    HealthCheck.HEALTH_CHECK_SKIPPED_FRAMES => HealthText(
      s.healthSkipped(v.number(a)),
      s.healthSkippedEffect,
      steps: lines(s.healthSkippedSteps),
    ),
    HealthCheck.HEALTH_CHECK_CONGESTION => HealthText(
      s.healthCongestion(v.number(a)),
      s.healthCongestionEffect,
      steps: lines(s.healthCongestionSteps),
    ),
    HealthCheck.HEALTH_CHECK_OUTPUT_AUDIO_GAP => HealthText(
      s.healthOutputGap(subject),
      s.healthOutputGapEffect(v.number(a)),
      steps: lines(s.healthOutputGapSteps),
    ),
    HealthCheck.HEALTH_CHECK_OUTPUT_VIDEO_OVERRUN => HealthText(
      s.healthOutputVideo(subject),
      s.healthOutputVideoEffect(v.number(a)),
      steps: lines(s.healthOutputVideoSteps),
    ),
    HealthCheck.HEALTH_CHECK_RENDERER => HealthText(
      s.healthRenderer, s.healthRendererEffect, steps: lines(s.healthRendererSteps),
    ),
    HealthCheck.HEALTH_CHECK_FRAME_BUDGET => HealthText(
      s.healthSlowFrames,
      s.healthSlowEffect(v.number(a), v.number(e)),
      steps: lines(s.healthSlowSteps),
    ),
    HealthCheck.HEALTH_CHECK_AUDIO_SINK when f.id == 'audio_unheard' => HealthText(
      s.healthUnheard, s.healthUnheardEffect, steps: lines(s.healthUnheardSteps),
    ),
    HealthCheck.HEALTH_CHECK_AUDIO_SINK => HealthText(
      s.healthDeviceMissing, s.healthDeviceEffect, steps: lines(s.healthDeviceSteps),
    ),
    HealthCheck.HEALTH_CHECK_DECODER => HealthText(
      s.healthDecodeError(v.number(a)), s.healthDecodeEffect, steps: lines(s.healthDecodeSteps),
    ),
    HealthCheck.HEALTH_CHECK_CAMERA => HealthText(
      s.healthCamera(subject), s.healthCameraEffect, steps: lines(s.healthCameraSteps),
    ),
    HealthCheck.HEALTH_CHECK_RENDER_STALLED => HealthText(
      s.healthRenderStalled, s.healthRenderStalledEffect, steps: lines(s.healthRenderStalledSteps),
    ),
    HealthCheck.HEALTH_CHECK_DISPLAY_UNAVAILABLE when const {'card', 'busy', 'format', 'key'}.contains(a) => HealthText(
      s.healthSdi(subject), s.healthSdiEffect,
      steps: lines(switch (a) {
        'busy' => s.healthSdiBusySteps, 'format' => s.healthSdiFormatSteps, 'key' => s.healthSdiKeySteps, _ => s.healthSdiCardSteps,
      }),
    ),
    HealthCheck.HEALTH_CHECK_DISPLAY_UNAVAILABLE => HealthText(
      a == 'window' ? s.healthDisplayWindow(subject) : s.healthDisplayMissing(subject),
      s.healthDisplayEffect,
      steps: lines(a == 'window' ? s.healthDisplayWindowSteps : s.healthDisplaySteps),
    ),
    HealthCheck.HEALTH_CHECK_NO_RECEIVER => HealthText(
      s.healthNoReceiver(subject, e),
      s.healthNoReceiverEffect(e),
      steps: lines(s.healthNoReceiverSteps),
    ),
    HealthCheck.HEALTH_CHECK_ALPHA => HealthText(
      s.healthAlpha(subject),
      s.healthAlphaEffect(subject, e),
      fix: s.healthAlphaFix(subject),
    ),
    HealthCheck.HEALTH_CHECK_LINK_SPEED => HealthText(
      s.healthLink(v.number(a)),
      s.healthLinkEffect,
      steps: lines(macDesktop ? s.healthLinkStepsMac : s.healthLinkSteps),
    ),
    HealthCheck.HEALTH_CHECK_UNREACHABLE when obs => HealthText(
      s.healthObsDown,
      s.healthObsDownEffect(a),
      steps: lines(s.healthObsDownSteps),
    ),
    HealthCheck.HEALTH_CHECK_UNREACHABLE => HealthText(
      s.healthVmixDown,
      s.healthVmixDownEffect(a),
      steps: lines(s.healthVmixDownSteps),
    ),
    HealthCheck.HEALTH_CHECK_UNSPECIFIED when f.id == 'library_restored' => HealthText(
      s.healthRestored(_when(a)), s.healthRestoredEffect, steps: lines(s.healthRestoredSteps),
    ),
    HealthCheck.HEALTH_CHECK_UNSPECIFIED when f.id == 'library_backup_failed' => HealthText(
      s.healthNoBackup, s.healthNoBackupEffect, steps: lines(s.healthNoBackupSteps),
    ),
    HealthCheck.HEALTH_CHECK_UNSPECIFIED when f.id == 'firewall' => HealthText(
      s.healthFirewall, s.healthFirewallEffect, fix: s.healthFirewallFix,
    ),
    _ => HealthText(subject, a),
  };
  // Resolved findings carry the original measurements so that Undo can restore them.
  if (f.state != FixState.FIX_STATE_FIXED) return issue;
  final summary = f.kind == HealthCheck.HEALTH_CHECK_FRAME_RATE
      ? s.healthFixedFrameRate(v.number(a), v.number(e))
      : s.healthPreviousFinding(issue.title);
  return HealthText(summary, issue.effect);
}

/// What the check cannot read, with how to look by hand.
String notCheckedText(S s, String locale, NotChecked n) {
  final v = _Values(locale);
  return switch (n.kind) {
    HealthCheck.HEALTH_CHECK_FRAME_RATE => s.healthFrameRateVmix,
    HealthCheck.HEALTH_CHECK_ENCODER => s.healthEncoderUnknown(n.expected),
    HealthCheck.HEALTH_CHECK_BITRATE => s.healthBitrateUnknown(v.thousandth(n.expected)),
    HealthCheck.HEALTH_CHECK_KEYFRAME => s.healthKeyframeUnknown(v.number(n.expected)),
    _ => s.healthCheckUnavailable,
  };
}

String appName(S s, StudioApp app) => switch (app) {
  StudioApp.STUDIO_APP_OBS => 'OBS',
  StudioApp.STUDIO_APP_VMIX => 'vMix',
  StudioApp.STUDIO_APP_NETWORK => s.healthNetwork,
  _ => 'myPresenter',
};

