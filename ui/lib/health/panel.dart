import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:flutter/widgets.dart' as widgets show Image;
import 'package:intl/intl.dart';

import '../api/pb/api.pb.dart';
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../platform/backup.dart' show backupPort;
import '../settings/backup.dart';
import '../show/output_status.dart';
import '../show/playlist_pane.dart' show Watch;
import 'gauge.dart';
import 'health.dart';

/// The system part of Readiness: the screens, the score, "Apply safe fixes", "Check again", then each
/// finding with what is wrong, what it does, and Apply or the steps; fixed ones show "Fixed" with Undo.
/// "Technical details" holds the terms, the measurements and what the check cannot read.
class HealthPanel extends StatelessWidget {
  const HealthPanel({super.key, required this.health, this.screenId, this.onClose, this.onSettings, this.width = 520, this.showOutputs = true});
  final HealthController health;
  final String? screenId;
  final VoidCallback? onClose;
  final ValueChanged<String>? onSettings;
  final double width;

  /// Off where Readiness already shows the screens above the rundown.
  final bool showOutputs;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final locale = Localizations.localeOf(context).toString();
    final height = MediaQuery.sizeOf(context).height;
    return Semantics(
      scopesRoute: onClose != null,
      namesRoute: onClose != null,
      explicitChildNodes: true,
      label: s.healthTitle,
      child: Container(
        width: width,
        constraints: BoxConstraints(maxHeight: math.max(240, height - 120)),
        clipBehavior: onClose == null ? Clip.none : Clip.antiAlias,
        decoration: onClose == null ? null : BoxDecoration(
          color: t.c.bgRaised,
          border: Border.all(color: t.c.stroke),
          borderRadius: BorderRadius.circular(MpRadius.overlay),
          boxShadow: MpShadow.flyout,
        ),
        child: Watch([health.report, health.busy, health.problem, health.show.core.link, health.show.outputs, health.show.lib], (context) {
          final r = health.report.value;
          final problem = health.problem.value;
          final failure = problem == null || problem.isEmpty ? s.planCheckNoReply : s.healthNoReport(problem);
          final busy = health.busy.value;
          final pending = health.waitingForOutputs;
          final findings = [
            for (final f in r?.findings ?? const <HealthFinding>[]) ?health.currentFinding(f, s),
          ];
          final advice = findings.where(isStreamAdvice).toList();
          final active = findings.where((f) => f.state != FixState.FIX_STATE_FIXED && !isStreamAdvice(f));
          final syncFailed = r != null && r.hasBackup() && cloudBackupFailed(r.backup);
          final open = active.length + (syncFailed ? 1 : 0);
          final ordered = [
            ...active.where((f) => f.critical),
            ...active.where((f) => !f.critical),
            ...findings.where((f) => f.state == FixState.FIX_STATE_FIXED),
          ];
          final checked = !pending && r != null && r.checkedMs > 0 && r.level != HealthLevel.HEALTH_LEVEL_UNSPECIFIED;
          final time = checked
              ? DateFormat('HH.mm').format(health.show.boothTimeOfDay(r.checkedMs.toInt()))
              : '';
          final safe = r == null ? 0 : safeCount(r);
          final details = [
            for (final f in active) ?technicalDetail(s, f),
            if (r != null) _sources(s, r, locale),
          ].where((line) => line.isNotEmpty);
          // In Readiness this is one of several checks. A high score here
          // says nothing about missing files or unused NDI destinations.
          final embedded = onClose == null;
          final labels = <Widget>[
            Text(
              checked ? s.readinessSystemScore('${r.score}') : s.healthTitle,
              style: (embedded ? t.body : t.subtitle).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
            ),
            Semantics(
              liveRegion: true,
              child: Text(
                [
                  if (!health.connected)
                    s.healthOffline
                  else if (!checked && problem == null)
                    s.healthChecking
                  else if (!checked)
                    failure
                  else if (open > 0)
                    s.healthCount(open)
                  else if (r.level == HealthLevel.HEALTH_LEVEL_CRITICAL)
                    s.healthCritical
                  else if (r.level == HealthLevel.HEALTH_LEVEL_WARNING)
                    s.healthWarning
                  else if (!embedded && advice.isEmpty && r.notChecked.isEmpty && problem == null &&
                      health.show.outputs.value.every((o) => o.receiving && !o.interrupted))
                    s.healthNothing,
                  if (checked) s.healthCheckedAt(time),
                ].join(' · '),
                style: t.caption,
              ),
            ),
          ];
          final summary = <Widget>[
            Padding(
              padding: embedded
                  ? const EdgeInsets.fromLTRB(MpSpace.s2 + MpSpace.s1, MpSpace.s0, MpSpace.s2, MpSpace.s0)
                  : const EdgeInsets.fromLTRB(MpSpace.s3, MpSpace.s3, MpSpace.s1, MpSpace.s2),
              child: Row(
                crossAxisAlignment: embedded ? CrossAxisAlignment.center : CrossAxisAlignment.start,
                children: [
                  HealthRing(report: pending ? null : r, size: embedded ? 16 : 40),
                  SizedBox(width: embedded ? MpSpace.s1 : MpSpace.s2),
                  Expanded(
                    child: embedded
                        ? Wrap(spacing: MpSpace.s2, crossAxisAlignment: WrapCrossAlignment.center, children: labels)
                        : Column(crossAxisAlignment: CrossAxisAlignment.start, children: labels),
                  ),
                  MpButton(
                    icon: MpIcons.reset,
                    kind: ButtonKind.ghost,
                    tooltip: s.healthRecheckTip,
                    busy: busy.contains('check'),
                    onPressed: busy.isNotEmpty || !health.connected ? null : () => health.refresh(recheck: true),
                  ),
                  if (onClose != null)
                    MpButton(icon: MpIcons.x, kind: ButtonKind.ghost, tooltip: s.closeTip, onPressed: onClose),
                ],
              ),
            ),
            // A single fix already has a button beside its effect.
            if (!kIsWeb && safe > 1)
              Padding(
                padding: const EdgeInsets.fromLTRB(MpSpace.s3, 0, MpSpace.s3, MpSpace.s2),
                child: MpButton(
                  label: s.healthApplySafe(safe),
                  icon: MpIcons.check,
                  strong: true,
                  busy: busy.contains('safe'),
                  tooltip: s.healthSafeFixesTip(safe),
                  onPressed: busy.isNotEmpty ? null : health.applySafe,
                ),
              ),
          ];
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!embedded) ...[...summary, Container(height: 1, color: t.c.stroke)],
              Flexible(
                child: MpPanelList(
                  padding: EdgeInsets.symmetric(vertical: embedded ? MpSpace.s0 : MpSpace.s1),
                  children: [
                    if (embedded) ...[
                      if (showOutputs) ReceiverStatus(show: health.show, screenId: screenId),
                      if (showOutputs && health.show.outputs.value.isNotEmpty) Container(height: 1, color: t.c.stroke),
                      ...summary,
                    ],
                    if (checked && problem != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(MpSpace.s3, 0, MpSpace.s3, MpSpace.s2),
                        child: MpBanner(text: failure),
                      ),
                    if (kIsWeb && findings.any((f) => f.undo || f.fix == FixKind.FIX_KIND_AUTOMATIC))
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3),
                        child: Text(s.healthLocalOnly, style: t.caption),
                      ),
                    if (!embedded) ReceiverStatus(show: health.show, screenId: screenId),
                    for (final (i, f) in ordered.indexed) ...[
                      if (i > 0)
                        Container(
                          height: 1,
                          margin: const EdgeInsets.symmetric(horizontal: MpSpace.s3),
                          color: t.c.strokeSubtle,
                        ),
                      _FindingRow(key: ValueKey(f.id), finding: f, health: health, locale: locale, onSettings: onSettings),
                    ],
                    // Keep the first repair within reach even with studio signals and a synced backup.
                    if (checked && problem == null && health.connected)
                      for (final source in r.sources)
                        if (source.setUp && source.reachable && (screenId == null || source.paths.any((x) => x.screenId == screenId)) &&
                            (source.hasStreaming() || source.hasRecording() ||
                                source.program.isNotEmpty || source.hasPresenterActive()))
                          _StudioSignal(source, health, screenId),
                    if (r != null && r.hasBackup())
                      Padding(padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3, vertical: MpSpace.s2),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: MpSpace.s1, children: [
                          BackupStatus(r.backup),
                          if (syncFailed)
                            if (onSettings != null && backupPort != null)
                              MpButton(label: s.healthBackupSync, tooltip: s.healthBackupSyncTip,
                                  onPressed: () => onSettings!('backupSync'))
                            else if (onSettings != null || !active.any((f) => f.id == 'library_backup_failed'))
                              Text(s.healthBackupBooth, style: t.body),
                        ])),
                    if (r != null && (details.isNotEmpty || advice.isNotEmpty || r.notChecked.isNotEmpty || checked && r.hasBooth()))
                      _Supplement(
                        key: const ValueKey('details'),
                        icon: MpIcons.gear,
                        label: s.healthDetails,
                        tooltip: s.healthDetailsTip,
                        children: [
                          for (final line in details) _section(Text(line, style: t.caption)),
                          if (checked && problem == null && r.hasBooth() && !r.booth.stale)
                            _Measurements(report: r, screens: health.show.lib.value.screens),
                          if (advice.isNotEmpty) ...[
                            _section(SectionLabel(s.healthStreamAdvice(advice.length))),
                            _section(Text(s.healthStreamScope, style: t.caption)),
                            for (final f in advice)
                              _FindingRow(key: ValueKey(f.id), finding: f, health: health, locale: locale),
                          ],
                          if (r.notChecked.isNotEmpty) ...[
                            _section(SectionLabel(s.healthNotCheckedCount(r.notChecked.length))),
                            for (final n in r.notChecked) _section(Text(notCheckedText(s, locale, n), style: t.caption)),
                          ],
                        ],
                      ),
                  ],
                ),
              ),
            ],
          );
        }),
      ),
    );
  }

  Widget _section(Widget child) =>
      Padding(padding: const EdgeInsets.fromLTRB(MpSpace.s3, 0, MpSpace.s3, MpSpace.s1), child: child);

  /// What was read: "OBS 33.0.3, obs-websocket 5.7.6 · vMix: no answer · Ethernet 2500 Mbit/s".
  String _sources(S s, HealthReport r, String locale) => r.sources
      .where((x) => x.app != StudioApp.STUDIO_APP_MYPRESENTER)
      .map((x) {
        if (!x.setUp && x.app == StudioApp.STUDIO_APP_OBS && x.version.isNotEmpty) {
          if (x.savedRate && x.fpsDenominator > 0 && x.fpsNumerator > 0 && r.hasBooth() && !r.booth.stale) {
            return s.healthProfileSource;
          }
          final rate = double.tryParse(x.version);
          return s.healthSavedProfile(rate == null ? x.version : NumberFormat('0.##', locale).format(rate));
        }
        if (!x.setUp) return s.healthNotSetUp(appName(s, x.app));
        return x.reachable ? x.version : s.healthNoAnswer(appName(s, x.app));
      })
      .where((value) => value.isNotEmpty)
      .join(' · ');
}

/// The computer's own numbers, from the same sample as the findings.
class _Measurements extends StatelessWidget {
  const _Measurements({required this.report, required this.screens});
  final HealthReport report;
  final List<ScreenInfo> screens;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final b = report.booth;
    final locale = Localizations.localeOf(context).toString();
    final number = NumberFormat('0.#', locale);
    final count = NumberFormat.decimalPattern(locale).format;
    String ms(int us) => number.format(us / 1000);
    final fps = NumberFormat('0.##', locale);
    final activeRates = <String>[], savedRates = <String>[];
    for (final src in report.sources) {
      if (src.fpsNumerator == 0 || src.fpsDenominator == 0 || !src.reachable && !src.savedRate) continue;
      final rate = fps.format(src.fpsNumerator / src.fpsDenominator);
      final app = appName(s, src.app);
      (src.savedRate ? savedRates : activeRates).add(s.healthAppRate(app, rate));
    }
    final obs = report.sources.where((src) => src.app == StudioApp.STUDIO_APP_OBS &&
        src.reachable && !src.savedRate && src.renderSeconds > 0 && src.renderFrames > 0).firstOrNull;
    final displays = <String>[];
    for (final link in b.displays) {
      final screen = screens.where((x) => x.id == link.screenId).firstOrNull;
      if (screen == null) continue;
      final state = link.windowFailed || link.sdiProblem != SdiProblem.SDI_PROBLEM_UNSPECIFIED ? s.healthDisplayFailed
          : link.signal.isNotEmpty ? link.signal
          : link.width == 0 || link.height == 0 ? s.scrMonitorOff : '${link.width} × ${link.height}';
      displays.add('${liveOutputName(s, screen)} · $state');
    }
    final audio = switch (b.audio) {
      AudioSink.AUDIO_SINK_DISABLED || AudioSink.AUDIO_SINK_UNHEARD => s.healthDeviceOff,
      AudioSink.AUDIO_SINK_STARTING => s.healthDeviceOpening,
      AudioSink.AUDIO_SINK_PLAYING => s.healthDeviceActive,
      AudioSink.AUDIO_SINK_UNAVAILABLE => s.healthDeviceMissing,
      _ => null,
    };
    Widget reading(String name, String value, {String? detail}) => LayoutBuilder(
      builder: (context, constraints) {
        final label = Text(name, style: t.label);
        final content = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(value, style: t.body.copyWith(color: t.c.text1)),
          if (detail != null && detail.isNotEmpty) Text(detail, style: t.caption),
        ]);
        final row = constraints.maxWidth >= 380 * t.textScale
            ? Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic,
                children: [SizedBox(width: 116 * t.textScale, child: label), Expanded(child: content)])
            : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [label, content]);
        return Semantics(
          container: true,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(MpSpace.s1, MpSpace.s1, MpSpace.s1, MpSpace.s2),
            child: row,
          ),
        );
      },
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: MpSpace.s2),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SectionLabel(s.healthBooth),
        if (displays.isNotEmpty)
          reading(s.healthDisplays, displays.join('\n'), detail: s.healthDisplayLimit),
        if (activeRates.isNotEmpty || savedRates.isNotEmpty)
          reading(s.healthRates, activeRates.isEmpty ? s.healthSavedRates(savedRates.join(' · ')) : activeRates.join(' · '),
            detail: activeRates.isNotEmpty && savedRates.isNotEmpty ? s.healthSavedRates(savedRates.join(' · ')) : null),
        if (obs != null)
          reading(s.healthRenderTitle, s.healthRenderCount(
            count(obs.renderMissed), count(obs.renderFrames), count(obs.renderSeconds))),
        if (b.adapter.isNotEmpty)
          reading(s.healthGraphics, b.adapter, detail: [
            if (b.softwareRenderer) s.healthProcessor,
            b.vulkanVideo ? s.healthGpuReady : s.healthGpuInactive,
            s.healthGraphicsCache(count(b.textureCacheMib)),
          ].join('\n')),
        if (b.frames > 0)
          reading(s.healthFrameTime, s.healthFrameP99(ms(b.workP99Us), ms(b.frameBudgetUs)),
            detail: [
              s.healthFrameCount(count(b.frames), count(b.missed)),
              if (b.frameBudgetUs > 0 && b.peakWorkUs > b.frameBudgetUs)
                b.peakReadbackUs >= 100 && b.peakReadbackUs <= b.peakWorkUs && !b.softwareRenderer
                    ? s.healthFrameReadback(ms(b.peakWorkUs), ms(b.peakReadbackUs))
                    : s.healthFramePeak(ms(b.peakWorkUs)),
              s.healthFrameTip,
            ].join('\n')),
        reading(s.healthDecoding,
          b.acceleratedVideos + b.softwareVideos + b.failedVideos > 0
              ? s.healthDecodeCounts(count(b.acceleratedVideos), count(b.softwareVideos))
              : s.healthDecodeNone,
          detail: b.failedVideos > 0 ? s.healthDecodeError(count(b.failedVideos)) : null),
        if (audio != null) reading(s.healthDevice, audio),
      ]),
    );
  }
}

/// Technical details stay below the repairs and Live faults.
class _Supplement extends StatefulWidget {
  const _Supplement({super.key, required this.label, required this.icon, required this.children, required this.tooltip});
  final String label;
  final MpIcons icon;
  final List<Widget> children;
  final String tooltip;

  @override
  State<_Supplement> createState() => _SupplementState();
}

class _SupplementState extends State<_Supplement> {
  bool open = false;

  @override
  Widget build(BuildContext context) {
    final row = MpDisclosureRow(
      icon: widget.icon,
      label: widget.label,
      open: open,
      onPressed: () => setState(() => open = !open),
    );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: MpSpace.s2),
        child: MpTooltip(message: widget.tooltip, child: Semantics(container: true, child: row)),
      ),
      MpReveal(visible: open, keepInView: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: widget.children)),
    ]);
  }
}

class _FindingRow extends StatefulWidget {
  const _FindingRow({super.key, required this.finding, required this.health, required this.locale, this.onSettings});
  final ValueChanged<String>? onSettings;
  final HealthFinding finding;
  final HealthController health;
  final String locale;

  @override
  State<_FindingRow> createState() => _FindingRowState();
}

class _FindingRowState extends State<_FindingRow> {
  var _steps = false;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final f = widget.finding;
    final h = widget.health;
    final text = healthText(s, widget.locale, f);
    final fixed = f.state == FixState.FIX_STATE_FIXED;
    final automatic = f.fix == FixKind.FIX_KIND_AUTOMATIC;
    final busy = h.busy.value;
    final advice = isStreamAdvice(f);
    final (icon, color, status) = switch (f.state) {
      FixState.FIX_STATE_FIXED => (MpIcons.check, t.c.ok, s.healthFixed),
      _ when advice => (MpIcons.dot, t.c.text3, s.healthSuggestion),
      _ when f.critical => (MpIcons.err, t.c.err, s.healthCritical),
      _ => (MpIcons.warn, t.c.warn, s.healthWarning),
    };
    final when = f.appliedMs > 0
        ? DateFormat('HH.mm').format(h.show.boothTimeOfDay(f.appliedMs.toInt()))
        : '';
    final state = switch (f.state) {
      FixState.FIX_STATE_WAITING => switch (f.app) {
        StudioApp.STUDIO_APP_VMIX => s.healthWaitVmix,
        StudioApp.STUDIO_APP_MYPRESENTER => s.healthWaitLive, // our own fixes wait only for Live
        _ => s.healthWaitObs,
      },
      FixState.FIX_STATE_RESTART => s.healthRestartObs, // only OBS: our own fixes apply at once
      FixState.FIX_STATE_FAILED => s.healthFailed(f.note),
      FixState.FIX_STATE_FIXED => when.isEmpty ? null : s.healthFixedAt(when),
      _ => null,
    };
    // A finding can name several long inputs. Read them only once when the title already does.
    final app = appName(s, f.app);
    final subject = f.subject.isEmpty || f.subject == app || text.title.contains(f.subject) || technicalDetail(s, f) != null
        ? app : '$app · ${f.subject}';
    final canUndo = !kIsWeb && f.undo;
    final fix = text.fix;
    final prefix = f.kind == HealthCheck.HEALTH_CHECK_NDI_SOURCE ? '$app · ' : '';
    final applyTip = text.action == null || fix == null
        ? s.healthFixTip
        : '$prefix$fix${fix.endsWith('.') ? '' : '.'} ${s.healthUndoIfAvailable}';
    final canApply = !kIsWeb && automatic && (f.state == FixState.FIX_STATE_OPEN || f.state == FixState.FIX_STATE_FAILED);
    final fixDescription = canApply && f.kind == HealthCheck.HEALTH_CHECK_FRAME_RATE && f.app == StudioApp.STUDIO_APP_MYPRESENTER
        ? s.healthRateImmediate : fix;
    final open = fixed ? null : widget.onSettings;
    final audio = f.kind == HealthCheck.HEALTH_CHECK_AUDIO_SINK;
    final folder = f.id == 'library_backup_failed';
    return Semantics(
      container: true,
      label: [status, subject].join(', '),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(MpSpace.s3, MpSpace.s2, MpSpace.s3, MpSpace.s2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: MpIcon(icon, color: color),
            ),
            const SizedBox(width: MpSpace.s1),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!advice) Row(
                    children: [
                      Flexible(
                        child: MpTooltip(message: subject, onlyWhenClipped: true, excludeFromSemantics: true,
                          child: Text(subject, semanticsLabel: '', style: t.caption, maxLines: 2, overflow: TextOverflow.ellipsis)),
                      ),
                      if (fixed) ...[const SizedBox(width: MpSpace.s1), Tag(s.healthFixed)],
                    ],
                  ),
                  if (!advice) const SizedBox(height: 2),
                  Text(text.title, style: fixed ? t.body.copyWith(color: t.c.text2) : advice ? t.body : t.bodyStrong),
                  if (!fixed) ...[
                    const SizedBox(height: 2),
                    Text(text.effect, style: t.body.copyWith(color: t.c.text2)),
                    if (folder && open == null) Text(s.healthBackupBooth, style: t.body),
                  ],
                  if (!fixed && fixDescription != null) ...[
                    const SizedBox(height: MpSpace.s1),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: MpSpace.s2, vertical: MpSpace.s0),
                      decoration: BoxDecoration(
                        color: t.c.bgPanel,
                        borderRadius: BorderRadius.circular(MpRadius.control),
                        border: Border.all(color: t.c.strokeSubtle),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: MpIcon(MpIcons.arrowRight, size: 13, color: t.c.text3),
                          ),
                          const SizedBox(width: MpSpace.s1),
                          Expanded(child: Text(fixDescription, style: t.caption.copyWith(color: t.c.text1))),
                        ],
                      ),
                    ),
                  ],
                  if (state != null) ...[
                    const SizedBox(height: MpSpace.s1),
                    Semantics(
                      liveRegion: true,
                      child: Text(state, style: t.caption.copyWith(color: t.c.text1)),
                    ),
                  ],
                  if (canApply || canUndo || (open != null && (audio || folder)) || (!fixed && text.steps.isNotEmpty)) ...[
                    const SizedBox(height: MpSpace.s1),
                    Wrap(
                      spacing: MpSpace.s1,
                      runSpacing: MpSpace.s1,
                      children: [
                        if (canApply)
                          MpButton(
                            tooltip: applyTip,
                            label: text.action ?? s.healthApply,
                            busy: busy.contains(f.id),
                            onPressed: busy.isNotEmpty ? null : () => h.apply(f.id),
                          ),
                        if (audio && open != null)
                          MpButton(label: s.audioSettings, tooltip: s.audioSettingsTip, onPressed: () => open('audio')),
                        if (folder && open != null)
                          MpButton(label: s.healthBackupFolder, tooltip: s.healthBackupFolderTip, onPressed: () => open('backupFolder')),
                        if (canUndo)
                          MpButton(
                            tooltip: s.healthUndoTip,
                            label: s.undo,
                            icon: MpIcons.undo,
                            kind: ButtonKind.quiet,
                            busy: busy.contains('undo ${f.id}'),
                            onPressed: busy.isNotEmpty ? null : () => h.undo(f.id),
                          ),
                        if (!fixed && text.steps.isNotEmpty)
                          MpButton(
                            tooltip: _steps ? s.healthHideStepsTip : s.healthShowStepsTip,
                            label: _steps ? s.healthHideSteps : s.healthSteps,
                            expanded: _steps,
                            kind: ButtonKind.quiet,
                            onPressed: () => setState(() => _steps = !_steps),
                          ),
                      ],
                    ),
                  ],
                  if (!fixed) MpReveal(visible: _steps, keepInView: true,
                    child: Padding(
                      padding: const EdgeInsets.only(top: MpSpace.s1),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final (i, step) in text.steps.indexed)
                            Padding(
                              padding: const EdgeInsets.only(bottom: MpSpace.s0),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SizedBox(
                                    width: 20,
                                    child: Text(
                                      '${i + 1}.',
                                      style: t.body.copyWith(
                                        color: t.c.text2,
                                        fontFeatures: const [FontFeature.tabularFigures()],
                                      ),
                                    ),
                                  ),
                                  Expanded(child: Text(step, style: t.body)),
                                ],
                              ),
                            ),
                        ],
                      ),
                    )),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Values come from the current OBS or vMix response. A missing flag is unknown.
class _StudioSignal extends StatelessWidget {
  const _StudioSignal(this.source, this.health, this.screenId);
  final StudioSource source;
  final HealthController health;
  final String? screenId;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final x = source;
    final metrics = [
      if (x.streamSeconds > 0) ...[
        '${x.streamKbps} kbps',
        '${s.studioSkipped} ${x.streamSkipped} / ${x.streamSeconds} s',
      ],
      if (x.congestionPercent > 0) '${s.studioCongestion} ${x.congestionPercent}%',
    ];
    Widget status(String label, MpIcons icon, bool active, {bool warning = false}) {
      final color = warning ? t.c.warn : active ? t.c.text1 : t.c.text3;
      return Row(mainAxisSize: MainAxisSize.min, children: [
        MpIcon(warning ? MpIcons.warn : icon, size: 15, color: color),
        const SizedBox(width: MpSpace.s0),
        Flexible(child: Text(label, style: t.body.copyWith(color: color))),
      ]);
    }
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: MpSpace.s3, vertical: MpSpace.s0),
      padding: const EdgeInsets.all(MpSpace.s2),
      decoration: BoxDecoration(color: t.c.bgPanel, borderRadius: BorderRadius.circular(MpRadius.card),
        border: Border.all(color: t.c.stroke)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(appName(s, x.app), style: t.bodyStrong),
          if (x.program.isNotEmpty) ...[
            const SizedBox(width: MpSpace.s2),
            Expanded(child: MpTooltip(message: x.program, onlyWhenClipped: true, child: Text(
              x.program, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.end, style: t.body))),
          ],
        ]),
        const SizedBox(height: MpSpace.s1),
        Wrap(spacing: MpSpace.s2, runSpacing: MpSpace.s0, children: [
          if (x.hasStreaming())
            status(x.reconnecting ? s.studioReconnecting : x.streaming ? s.studioStreaming : s.studioStreamOff,
              MpIcons.broadcast, x.streaming, warning: x.reconnecting),
          if (x.hasRecording())
            status(x.recordingPaused ? s.studioRecordPaused : x.recording ? s.studioRecording : s.studioRecordOff,
              MpIcons.film, x.recording, warning: x.recordingPaused),
          if (x.hasPresenterActive() && x.paths.isEmpty)
            status(x.presenterActive ? s.studioNdiActive : s.studioNdiIdle, MpIcons.monitor, x.presenterActive),
        ]),
        if (metrics.isNotEmpty) ...[
          const SizedBox(height: MpSpace.s1),
          Text(metrics.join(' · '), style: t.caption.copyWith(color: t.c.text3)),
        ],
        if (x.paths.isNotEmpty)
          _SignalDetails(key: ValueKey((x.app, x.program, screenId, x.paths.map((v) => (v.source,v.input)).join())),
            source: x, health: health, screenId: screenId),
      ]),
    );
  }
}

class _SignalDetails extends StatefulWidget {
  const _SignalDetails({super.key, required this.source, required this.health, this.screenId});
  final StudioSource source;
  final HealthController health;
  final String? screenId;

  @override
  State<_SignalDetails> createState() => _SignalDetailsState();
}

class _SignalDetailsState extends State<_SignalDetails> {
  bool _open = false, _loading = false, _failed = false;
  Uint8List? _picture;
  String? _testing, _testFailed;
  int _request = 0;

  Future<void> _capture() async {
    final id = ++_request;
    setState(() { _loading = true; _failed = false; _picture = null; });
    final bytes = await widget.health.programReturn(widget.source.program);
    if (!mounted || id != _request) return;
    setState(() { _picture = bytes; _failed = bytes == null; _loading = false; });
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final x = widget.source;
    final show = widget.health.show;
    return Watch([show.boothClock, show.air, show.serviceClock, show.pending], (context) {
      final stamp = x.observedAtMs.toInt();
      final age = show.boothWallMs - stamp;
      final expired = stamp == 0 || show.boothWallMs > 0 && (age > 15000 || age < -2000);
      final rows = x.paths.where((p) => widget.screenId == null || p.screenId == widget.screenId);
      String reason(SignalPath p) {
        if (expired) return s.signalStale;
        if (p.hasPendingVideoMs() && p.pendingVideoMs > 1500) return s.signalSlow;
        if (!p.senderObserved || !p.hasLastVideoMs()) return s.signalSenderWait;
        if (p.lastVideoMs > 3500) return s.signalStalled;
        if (p.wrongHost || p.input.isEmpty) return s.signalSelect;
        if (p.hidden) return s.signalHidden;
        if (p.occluded) return s.signalInvisible;
        if (p.hasInProgram() && !p.inProgram) return s.signalCamera;
        if (p.receivers == 0 && !p.tally && !p.preview) return s.signalReceiverWait;
        return p.hasInProgram() ? s.signalInProgram : s.signalUnknown;
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: MpSpace.s1),
        MpButton(tooltip: s.signalPathTip, label: s.signalPath,
          expanded: _open, kind: ButtonKind.ghost, onPressed: () => setState(() {
            _open = !_open; _request++; _loading = false; _failed = false; _picture = null;
          })),
        if (!_open && rows.isNotEmpty)
          Text(expired ? s.signalStale : reason(rows.firstWhere(
            (p) => p.hidden || p.occluded || p.wrongHost || p.input.isEmpty,
            orElse: () => rows.first)), style: t.caption),
        // The booth clock ticks even while collapsed. Defer formatting the detailed paths.
        MpReveal(visible: _open, keepInView: true, child: Builder(builder: (_) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (stamp > 0) Text('${s.signalChecked} · ${DateFormat('HH.mm.ss').format(show.boothTimeOfDay(stamp))}', style: t.caption),
          if (expired) Text(s.signalStale, style: t.body)
          else ...[
            for (final p in rows) ...[
              const SizedBox(height: MpSpace.s2),
              Text([p.source, if (p.input.isNotEmpty && p.input != p.source) p.input].join(' · '), style: t.bodyStrong),
              const SizedBox(height: MpSpace.s0),
              Text(reason(p), style: t.body),
              Text([
                if (p.hasLastVideoMs() && p.lastVideoMs <= 3500) s.signalSender,
                if (p.receivers > 0) '${s.signalReceiver} × ${p.receivers}',
                if (p.alphaMismatch) s.signalAlpha,
                if (p.audioGap) s.signalAudioGap,
                if (p.muted) s.signalMuted else if (p.audioDetected) s.signalAudio else s.signalAudioUnknown,
              ].join(' · '), style: t.caption.copyWith(color: t.c.text2)),
              if (p.patternAtMs.toInt() > 0)
                Semantics(liveRegion: true, child: Text('${s.signalVerified} · ${DateFormat('HH.mm.ss').format(show.boothTimeOfDay(p.patternAtMs.toInt()))}',
                  style: t.caption)),
              if (widget.health.canTestSignal && p.canTest) ...[
                const SizedBox(height: MpSpace.s1),
                Text(s.signalTestHint, style: t.caption),
                MpButton(tooltip: _testing == p.screenId ? s.signalTestingTip : s.signalTestTip, label: _testing == p.screenId ? s.signalTesting : s.signalTest,
                  icon: MpIcons.monitor, kind: ButtonKind.ghost, busy: _testing == p.screenId,
                  onPressed: _loading || _testing != null || widget.health.busy.value.isNotEmpty ? null : () async {
                    setState(() { _testing = p.screenId; _testFailed = null; });
                    final matched = await widget.health.testSignal(p.screenId);
                    if (mounted) setState(() { _testing = null; if (!matched) _testFailed = p.screenId; });
                  }),
              ],
              if (_testFailed == p.screenId) Semantics(liveRegion: true, child: Text(s.signalFailed, style: t.caption)),
            ],
            if (widget.health.canCaptureProgram && x.app == StudioApp.STUDIO_APP_OBS && x.program.isNotEmpty) ...[
              const SizedBox(height: MpSpace.s2),
              MpButton(tooltip: s.signalCaptureTip, label: s.signalCapture, icon: MpIcons.image, kind: ButtonKind.ghost,
                onPressed: _loading ? null : _capture),
              if (_failed) Semantics(liveRegion: true, child: Text(s.signalNoPreview, style: t.caption)),
              if (_picture case final data?) ...[
                Text(s.signalLastPicture, style: t.caption),
                const SizedBox(height: MpSpace.s1),
                widgets.Image.memory(data, fit: BoxFit.contain, semanticLabel: s.signalLastPicture,
                  errorBuilder: (_, _, _) => Text(s.signalNoPreview, style: t.body)),
              ],
            ],
          ],
        ]))),
      ]);
    });
  }
}
