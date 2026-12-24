import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../api/client.dart' show Link;
import '../api/pb/api.pb.dart' show ErrorCode, OutputState, PlaylistItem;
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../show/media_preview.dart' show clipTime;
import '../show/output_status.dart';
import '../show/playlist_pane.dart' show Watch;
import 'plan.dart';

/// The short mark of a card that needs attention, the same in Edit and in Live.
Map<int, String> cardIssueLabels(S s, PlanController plan, Map<int, Finding> issues) => {
  for (final MapEntry(key: index, value: f) in issues.entries)
    index: ?switch (f.kind) {
      FindingKind.media => s.libraryMissingFile,
      FindingKind.mediaDecode => s.clipDecode,
      FindingKind.mediaRange => s.clipInvalid,
      FindingKind.countdownStart => s.segClockMissing,
      FindingKind.notInLibrary => plan.show.receivingCanva(plan.playlist?.items.elementAtOrNull(index)?.presentation.presentationId ?? '')
          ? null : s.notInLibrary,
      FindingKind.empty => s.planCheckNoSlides,
      FindingKind.unplacedFile => s.readyPlaceFile,
      FindingKind.waitingForFile => s.readyWaitingFile,
      FindingKind.missingSong => s.readyMissingSong,
      FindingKind.laptopNoCode => s.laptopNoCodeShort,
      FindingKind.unchecked => s.lyricUnchecked,
      _ => null,
    },
};

/// The file's name. A synced file carries an ID; the card's name says more than that.
(String, bool) _file(Finding f) {
  final file = f.text.split(RegExp(r'[\\/]')).last;
  return (file, !RegExp(r'^[0-9a-f-]{32,}\.', caseSensitive: false).hasMatch(file));
}

/// What a finding says: what is wrong and what Sunday shows if it stays (docs/ui/copy.md).
String findingText(S s, Finding f, {String itemName = ''}) {
  final (file, named) = _file(f);
  if (f.segmentId.isNotEmpty && f.kind != FindingKind.countdownStart) {
    return '${s.segMedia} · ${switch (f.kind) {
      FindingKind.media => s.segMissingFile(file),
      FindingKind.musicDownloading => s.segMusicDownloading(f.value.round(), f.limit.round()),
      FindingKind.musicFailed => s.segMusicFailed(f.text),
      FindingKind.camera => f.text.isEmpty ? s.camFindGone : s.camFindSilent(f.text),
      _ => s.clipFindDecode(file),
    }}';
  }
  final on = screenLabel(s, f.screen);
  final screen = on.isEmpty ? '' : '$on · ';
  return switch (f.kind) {
    FindingKind.wrap => s.planFindWrap(f.text, on, f.value.round()),
    FindingKind.textFloor => s.planFindFloor(f.value.round(), on),
    FindingKind.safeArea => s.planFindSafe(f.value.round(), on),
    FindingKind.ledMask => '$screen${s.planFindMask(f.value.round(), f.text)}',
    FindingKind.contrast when f.video => '$screen${s.planFindContrastAt(f.value.round(), _clock(s, f), f.limit.round())}',
    FindingKind.contrast => '$screen${s.planFindContrast(f.value.round(), f.limit.round())}',
    FindingKind.media when f.slide != null && named => '$screen${s.planFindMedia(file)}',
    FindingKind.media => '$screen${!named || file == itemName ? s.planFindItemMediaSame : s.planFindItemMedia(file)}',
    FindingKind.mediaDecode => '$screen${s.clipFindDecode(file)}',
    FindingKind.mediaRange => s.clipFindRange(file),
    FindingKind.countdownStart => s.segClockNeeded,
    FindingKind.mediaReview => f.text.isEmpty ? s.planFindMediaReview : s.clipReview,
    FindingKind.font when f.slides.isNotEmpty => s.planFindDeckFont(f.text, slideNumbers(f.slides)),
    FindingKind.font => '$screen${s.planFindFont(f.text)}',
    FindingKind.mayDiffer when f.slideId.startsWith('canva-') && f.slides.isNotEmpty =>
      canvaReviewText(s, f.slides),
    FindingKind.mayDiffer when f.slides.isNotEmpty => '${s.planFindMayDiffer(file)} · ${slideNumbers(f.slides)}',
    FindingKind.mayDiffer => s.planFindMayDiffer(file),
    FindingKind.spelling when f.text == f.after => s.planFindSpellingUnsure(f.text),
    FindingKind.spelling => s.planFindSpelling(f.text, f.after),
    FindingKind.pronoun => s.planFindPronoun(f.text, f.after),
    FindingKind.scripture => s.planFindScripture(f.text),
    FindingKind.notInLibrary => s.planFindMissing(f.text),
    FindingKind.empty => s.planFindEmpty(f.text),
    FindingKind.stageScreen when f.screen.isEmpty => s.planFindStageScreenNone(f.text),
    FindingKind.stageScreen => s.planFindStageScreen(f.text, on),
    FindingKind.planPlacementMissing => s.planPlacementMissing,
    FindingKind.unplacedFile => s.readyFileAvailable(f.text),
    FindingKind.waitingForFile => s.readyWaitingFile,
    FindingKind.missingSong => s.readyMissingSong,
    FindingKind.laptopNoCode => s.readyLaptopNoCode,
    FindingKind.unchecked => s.planFindUnchecked,
    FindingKind.musicDownloading => s.segMusicDownloading(f.value.round(), f.limit.round()),
    FindingKind.musicFailed => s.segMusicFailed(f.text),
    FindingKind.camera => '$screen${f.text.isEmpty ? s.camFindGone : s.camFindSilent(f.text)}',
  };
}

/// 1, 2, 3, 7 as "1–3, 7".
String canvaReviewText(S s, List<int> steps) =>
    steps.length == 1 && steps.first == 1 ? s.canvaFirstStill : s.canvaReview(slideNumbers(steps));

String slideNumbers(List<int> n) {
  final out = <String>[];
  var i = 0;
  while (i < n.length) {
    var j = i;
    while (j + 1 < n.length && n[j + 1] == n[j] + 1) {
      j++;
    }
    out.add(i == j ? '${n[i]}' : '${n[i]}–${n[j]}');
    i = j + 1;
  }
  return out.join(', ');
}

String _clock(S s, Finding f) => clipTime(f.backgroundMs, precise: true, separator: s.localeName == 'id' ? ',' : '.');

String _contrastTarget(S s, Finding f) => [
  if (f.screen.isNotEmpty) screenLabel(s, f.screen),
  if (f.video) _clock(s, f),
].join(' · ');

/// The pre-service check's results above the playlist: one group per item, each line jumps to its
/// slide. Failures (the slide plays without something) carry the crossed circle, the rest the triangle.
class CheckPanel extends StatelessWidget {
  const CheckPanel({
    super.key, required this.plan, required this.maxHeight, this.onJump, this.repairMedia, this.replaceFromLibrary = false,
    this.repairing, this.priorityItem, this.showClose = true, this.canJump = true, this.canCheck = true,
    this.showOutputStatus = true, this.showUnchecked = false,
  });
  final PlanController plan;
  final double maxHeight;
  final ValueChanged<Finding>? onJump;
  final VoidCallback? Function(CheckRun, Finding)? repairMedia;
  final bool replaceFromLibrary;
  final Finding? repairing;
  final int? priorityItem;
  final bool showClose, canJump, canCheck;
  final bool showOutputStatus, showUnchecked;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    return Watch([
      plan.check, plan.visualChecking, plan.show.lib, plan.show.displayVersion, plan.show.air, plan.show.laptopLink,
      if (showOutputStatus) plan.show.outputs, plan.core.link, ?plan.materials,
    ], (context) {
      final run = plan.check.value?.playlistId == plan.id ? plan.check.value : null;
      if (run == null && !showUnchecked) return const SizedBox.shrink();
      final items = plan.playlist?.items ?? const <PlaylistItem>[];
      final stale = run != null && plan.checkIsStale(run);
      final filesOnly = run?.filesOnly ?? true;
      final coverage = plan.coverage;
      final findings = [...?run?.findings, if (!stale) ...coverage.waiting];
      // An edit without known findings waits for the next answer. It never reads as "found".
      final running = run != null && (run.running || run.kept && findings.isEmpty);
      final outputs = showOutputStatus ? plan.show.outputs.value : const <OutputState>[];
      final missing = [
        for (final o in outputs)
          if (!o.receiving) o.receiverName(s, plan.show.lib.value),
      ];
      final disconnected = plan.core.link.value == Link.lost || plan.core.link.value == Link.connecting;
      final readiness = plan.readiness;
      final checking = plan.visualChecking.value;
      final failed = run?.error != null && !stale && !disconnected;
      final unauthorized = failed && run!.error?.code == ErrorCode.ERROR_CODE_UNAUTHORIZED;
      final liveFiles = plan.filesOnlyWhileLive;
      final filesCurrent = filesOnly && run != null && !stale && !failed && !running && !disconnected;
      final filesChecked = liveFiles && filesCurrent;
      final repeatFiles = filesChecked && findings.isEmpty;
      final checkLabel = switch ((liveFiles, failed, filesOnly)) {
        (true, _, _) => repeatFiles ? null : s.planCheckFilesLive,
        (_, true, _) => s.planRecheck,
        (_, _, true) => s.planCheckContent,
        _ => null,
      };
      // Keep repair actions prominent when a check has already found a problem.
      final needsCheck = showUnchecked && checkLabel != null && (findings.isEmpty || failed || stale);
      final ndiStatus = switch ((outputs.isEmpty, disconnected, missing.isEmpty)) {
        (true, _, _) => null,
        (_, true, _) => s.planNdiUnknown,
        (_, _, true) => s.planNdiReady(outputs.length),
        _ => s.planNdiMissing(missing.join(', ')),
      };
      final String title;
      if (disconnected) {
        title = s.planReadinessUnavailable;
      } else if (stale) {
        title = s.planReadinessPrevious;
      } else if (run == null) {
        title = plan.show.remoteReadOnly ? s.planCheckMonitor : s.readyUnchecked;
      } else if (running) {
        title = filesOnly ? s.planCheckingFiles : s.planChecking;
      } else if (checking && (failed || findings.isEmpty && filesOnly)) {
        title = s.planChecking;
      } else if (failed) {
        title = switch (run.error!.code) {
          ErrorCode.ERROR_CODE_UNAUTHORIZED => plan.show.remoteReadOnly ? s.planCheckMonitor : s.planCheckAtBooth,
          ErrorCode.ERROR_CODE_CORE_UNAVAILABLE => s.planCheckNoReply,
          ErrorCode.ERROR_CODE_CHECK_DEFERRED => liveFiles ? s.planCheckWaitLive : s.planCheckBusy,
          _ => s.planCheckFailed,
        };
      } else if (filesOnly && findings.isEmpty) {
        title = s.planFilesClear;
      } else if (readiness != null && readiness.total > 0) {
        title = '${s.planScoreLabel} · ${s.planReadinessCount(readiness.clear, readiness.total)}';
      } else if (findings.isEmpty && run.slides == 0) {
        title = s.planCheckNoSlides;
      } else if (findings.isEmpty) {
        title = s.planCheckOk(run.slides);
      } else {
        title = s.readyThings({for (final f in findings) f.thing}.length);
      }
      final rows = <Widget>[];
      (int, String)? group;
      var files = const <Finding>[];
      final blocked = {for (final f in findings) if (f.fails && f.item != priorityItem) f.item};
      final byCard = <(int, String), List<Finding>>{};
      for (final f in [
        ...findings.where((f) => f.item == priorityItem),
        ...findings.where((f) => blocked.contains(f.item)),
        ...findings.where((f) => f.item != priorityItem && !blocked.contains(f.item)),
      ]) {
        (byCard[(f.item, f.segmentId)] ??= []).add(f);
      }
      // Keep all destinations. A long reading can wrap on every slide and
      // screen, which must not bury a missing file or unreadable text.
      final ordered = [
        for (final card in byCard.values) ...[
          ...card.where((f) => f.fails),
          ...card.where((f) => !f.fails && f.kind != FindingKind.wrap),
          ...card.where((f) => f.kind == FindingKind.wrap),
        ],
      ];
      // Each screen keeps its own measurement, time and direct jump even
      // when several backgrounds make the same slide difficult to read.
      final grouped = <(FindingKind, int, int?, String, String), List<Finding>>{};
      List<Finding>? groupFor(Finding f) {
        if (f.slide == null || f.screen.isEmpty ||
            f.kind != FindingKind.wrap && f.kind != FindingKind.contrast &&
                f.kind != FindingKind.safeArea && f.kind != FindingKind.textFloor) {
          return null;
        }
        final line = f.kind == FindingKind.wrap ? f.text : '';
        return grouped[(f.kind, f.item, f.slide, f.slideId, line)] ??= [];
      }
      for (final f in ordered) {
        groupFor(f)?.add(f);
      }
      final lib = plan.show.lib.value;
      final places = stale || ordered.isEmpty ? null : lib.cardPlaces(items);
      String cardName(int index) => switch (items.elementAtOrNull(index)) { null => '', final item => itemLabel(item, lib.presentations) };
      void jump(Finding target) {
        plan.jump(target);
        onJump?.call(target);
      }
      final canOpen = canJump && !stale && !disconnected;
      VoidCallback? repairOf(Finding f) => run == null || failed || stale || disconnected ? null : repairMedia?.call(run, f);
      Widget repairButton(Finding f, String name, VoidCallback repair) {
        final background = replaceFromLibrary && items[f.item].hasPresentation();
        return MpButton(
          tooltip: background ? s.checkReplaceBackgroundTip : replaceFromLibrary ? s.checkReplaceFileTip : s.checkFindFileTip,
          label: background ? s.replaceCardBackground : replaceFromLibrary ? s.clipReplace : s.planFindFile,
          icon: background ? MpIcons.layers : replaceFromLibrary ? MpIcons.doc : MpIcons.search,
          semanticLabel: background ? s.replaceCardBackgroundFor(name) :
              replaceFromLibrary ? s.clipReplaceFor(name) : s.planFindFileFor(name),
          large: true,
          kind: ButtonKind.quiet,
          busy: identical(repairing, f),
          onPressed: repairing == null ? repair : null,
        );
      }
      // One file that several cards miss is one repair.
      final shared = <Object, Map<int, Finding>>{};
      for (final f in ordered) {
        if (f.thing is String) (shared[f.thing] ??= {})[f.item] ??= f;
      }
      shared.removeWhere((_, cards) => cards.length < 2);
      if (!(filesOnly && (stale || disconnected))) {
        for (final cards in shared.values) {
          final path = cards.values.first.text;
          final title = s.readyFileMissing(isVideo(path) ? 'video' : 'image', cards.length);
          final repair = cards.values.map((f) => (f, repairOf(f))).where((x) => x.$2 != null).firstOrNull;
          rows.add(_SharedFinding(findings: [...cards.values], itemName: title, title: title, nameOf: cardName, jump: canOpen ? jump : null,
              action: repair == null ? null : repairButton(repair.$1, title, repair.$2!)));
        }
      }
      for (final f in ordered) {
        if (filesOnly && (stale || disconnected)) break;
        if (shared.containsKey(f.thing)) continue;
        final item = items.elementAtOrNull(f.item);
        final segment = f.segmentId.isEmpty ? null : lib.rundown(plan.id)?.segments
            .where((s) => s.id == f.segmentId).firstOrNull;
        final title = segment?.name ?? cardName(f.item);
        final at = f.segmentId.isNotEmpty ? null : places?[f.item];
        final place = at == null || at.segment.isEmpty ? null : '${at.segment} · ${at.position}';
        final name = place == null ? title : '$title · $place';
        if ((f.item, f.segmentId) != group) {
          group = (f.item, f.segmentId);
          files = [for (final x in byCard[group]!) if (x.kind == FindingKind.media && x.slide != null && x.segmentId.isEmpty &&
              _file(x).$2 && !shared.containsKey(x.thing)) x];
          rows.add(
            Padding(
              padding: const EdgeInsets.fromLTRB(MpSpace.s1, MpSpace.s1, MpSpace.s1, 2),
              child: Semantics(header: true, label: name, excludeSemantics: true,
                child: Row(children: [
                  Flexible(child: MpTooltip(message: title, onlyWhenClipped: true,
                    child: Text(title, style: t.label, maxLines: 1, overflow: TextOverflow.ellipsis))),
                  if (place != null) Flexible(child: MpTooltip(message: place, onlyWhenClipped: true,
                    child: Text('  ·  $place', style: t.caption, maxLines: 1, overflow: TextOverflow.ellipsis))),
                ])),
            ),
          );
        }
        final repair = repairOf(f);
        final enabled = canOpen && item != null;
        final screens = groupFor(f);
        if (screens != null && screens.length > 1) {
          if (identical(f, screens.first)) {
            rows.add(_SharedFinding(findings: screens, itemName: name, jump: enabled ? jump : null));
          }
          continue;
        }
        // Several missing files on one card: the sentence once, then a line per slide.
        final listed = files.length > 1 && files.contains(f);
        if (listed && identical(f, files.first)) {
          rows.add(Padding(
            padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1, vertical: MpSpace.s0),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(padding: const EdgeInsets.only(top: 2), child: MpIcon(MpIcons.err, color: t.c.err)),
              const SizedBox(width: MpSpace.s1),
              Expanded(child: Text(s.planFindMediaList, style: t.body)),
            ]),
          ));
        }
        final row = _FindingRow(finding: f, itemName: name, listed: listed, showNavigation: repair == null,
            onPressed: enabled ? () => jump(f) : null);
        rows.add(
          repair == null ? row : Row(
            children: [
              Expanded(child: row),
              const SizedBox(width: MpSpace.s1),
              repairButton(f, name, repair),
            ],
          ),
        );
      }
      return Container(
        margin: const EdgeInsets.fromLTRB(MpSpace.s3, 0, MpSpace.s3, MpSpace.s2),
        constraints: BoxConstraints(maxHeight: maxHeight),
        decoration: BoxDecoration(
          color: t.c.bgRaised,
          border: Border.all(color: t.c.stroke),
          borderRadius: BorderRadius.circular(MpRadius.overlay),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(MpSpace.s2, MpSpace.s1, MpSpace.s1, MpSpace.s1),
              child: Row(
                children: [
                  if (failed && !checking) ...[
                    MpIcon(MpIcons.warn, color: t.c.warn),
                    const SizedBox(width: MpSpace.s2),
                  ] else if (!filesOnly) ...[
                    _ReadinessMeter(counts: readiness),
                    const SizedBox(width: MpSpace.s2),
                  ],
                  Expanded(
                    child: Semantics(
                      liveRegion: true,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: t.bodyStrong),
                          if (coverage.activities > 0 && !stale && !disconnected && !running && !failed)
                            Text(s.readyNoScreens(coverage.activities), style: t.caption),
                          if (!failed && !disconnected && liveFiles && filesOnly && !running && !plan.show.remoteReadOnly)
                            Text(filesChecked ? s.planCheckAfterLive : s.planCheckWaitLive, style: t.caption)
                          else if (showUnchecked && filesCurrent && findings.isEmpty && !checking)
                            Text(s.readySlidesPending, style: t.caption),
                          if (failed && findings.isNotEmpty)
                            Text(s.planReadinessPrevious, style: t.caption)
                          else if (!failed && checking && !running && (!filesOnly || findings.isNotEmpty))
                            Text(s.planChecking, style: t.caption),
                          if (readiness != null && readiness.clear < readiness.total)
                            Wrap(
                              spacing: MpSpace.s3,
                              runSpacing: MpSpace.s0,
                              children: [
                                if (readiness.blocked > 0)
                                  _ReadinessLabel(icon: MpIcons.err, color: t.c.err, text: s.planReadinessBlocked(readiness.blocked)),
                                if (readiness.review > 0)
                                  _ReadinessLabel(icon: MpIcons.warn, color: t.c.warn, text: s.planReadinessReview(readiness.review)),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (canCheck && !plan.show.remoteReadOnly && !unauthorized && (!running || stale) && !disconnected) ...[
                    const SizedBox(width: MpSpace.s2),
                    MpButton(
                      label: checkLabel,
                      icon: needsCheck ? null : filesOnly && !failed && !filesChecked ? MpIcons.check : MpIcons.reset,
                      tooltip: checkLabel != null ? null : repeatFiles ? s.planRecheckFiles : s.planRecheck,
                      kind: checkLabel == null ? ButtonKind.ghost : needsCheck ? ButtonKind.primary : ButtonKind.quiet,
                      large: needsCheck,
                      busy: checking, onPressed: checking ? null : () => plan.runCheck(keepResult: !liveFiles),
                    ),
                  ],
                  if (showClose) MpButton(
                    icon: MpIcons.x,
                    kind: ButtonKind.ghost,
                    tooltip: s.closeTip,
                    onPressed: () => plan.check.value = null,
                  ),
                ],
              ),
            ),
            if (stale && !run.running)
              Padding(
                padding: const EdgeInsets.fromLTRB(MpSpace.s2, 0, MpSpace.s2, MpSpace.s1),
                child: Text(s.planCheckOld, style: t.caption),
              ),
            if (ndiStatus != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(MpSpace.s2, MpSpace.s0, MpSpace.s2, MpSpace.s1),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MpIcon(disconnected || missing.isNotEmpty ? MpIcons.warn : MpIcons.monitor,
                      color: disconnected || missing.isNotEmpty ? t.c.warn : t.c.text2),
                    const SizedBox(width: MpSpace.s1),
                    Expanded(child: Semantics(liveRegion: true, child: Text(ndiStatus, style: t.caption))),
                  ],
                ),
              ),
            if (rows.isNotEmpty) ...[
              Container(height: 1, color: t.c.strokeSubtle),
              Flexible(
                child: MpPanelList(
                  // A new report starts at the top; a finished song only updates its row.
                  key: ValueKey((run?.playlistId, run?.revision, run?.filesOnly, run?.slides, run?.ms, run?.error)),
                  padding: const EdgeInsets.fromLTRB(MpSpace.s1, MpSpace.s1, MpSpace.s1, MpSpace.s1),
                  children: rows,
                ),
              ),
            ],
          ],
        ),
      );
    });
  }
}

class _ReadinessLabel extends StatelessWidget {
  const _ReadinessLabel({required this.icon, required this.color, required this.text});
  final MpIcons icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      MpIcon(icon, color: color, size: 13),
      const SizedBox(width: MpSpace.s0),
      Text(text, style: MpTheme.of(context).caption),
    ],
  );
}

class _ReadinessMeter extends StatelessWidget {
  const _ReadinessMeter({required this.counts});
  final Readiness? counts;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final result = counts;
    final meter = SizedBox.square(
      dimension: t.twoLines(48),
      child: CustomPaint(
        painter: _ReadinessArc(
          counts: counts,
          track: t.c.strokeStrong,
          good: t.c.next,
          warning: t.c.warn,
          error: t.c.err,
        ),
        child: result == null ? null : Center(
          child: Semantics(
            label: s.planReadinessScore(result.score),
            excludeSemantics: true,
            child: Text('${result.score}', style: t.bodyStrong.copyWith(
              height: 1,
              color: result.score == 100 ? t.c.next : t.c.text1,
              fontFeatures: const [FontFeature.tabularFigures()],
            )),
          ),
        ),
      ),
    );
    return result == null ? meter : MpTooltip(message: s.planReadinessScoreHelp, child: meter);
  }
}

class _ReadinessArc extends CustomPainter {
  const _ReadinessArc({required this.counts, required this.track, required this.good, required this.warning, required this.error});
  final Readiness? counts;
  final Color track, good, warning, error;

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.shortestSide / 12;
    final bounds = (Offset.zero & size).deflate(width / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..color = track;
    canvas.drawOval(bounds, paint);
    final result = counts;
    if (result == null || result.total == 0) return;
    var start = -math.pi / 2;
    for (final (count, color) in [(result.clear, good), (result.review, warning), (result.blocked, error)]) {
      if (count == 0) continue;
      final arc = 2 * math.pi * count / result.total;
      final gap = count == result.total ? 0.0 : math.min(arc / 3, 0.08);
      canvas.drawArc(bounds, start + gap / 2, arc - gap, false, paint..color = color);
      start += arc;
    }
  }

  @override
  bool shouldRepaint(_ReadinessArc old) =>
      counts != old.counts || track != old.track || good != old.good || warning != old.warning || error != old.error;
}

class _SharedFinding extends StatelessWidget {
  const _SharedFinding({required this.findings, required this.itemName, required this.jump, this.title, this.nameOf, this.action});
  final List<Finding> findings;
  final String itemName;

  /// One missing file on several cards: what is missing, each card's name and the one repair.
  final String? title;
  final String Function(int item)? nameOf;
  final Widget? action;
  final ValueChanged<Finding>? jump;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final first = findings.first;
    final issue = switch (first.kind) {
      FindingKind.textFloor => s.readyFloor,
      FindingKind.safeArea => s.readyMargin,
      FindingKind.contrast => s.readyContrast,
      _ => s.readyWrapLine(first.text),
    };
    String target(Finding finding) => switch (finding.kind) {
      _ when nameOf != null => nameOf!(finding.item),
      FindingKind.textFloor => '${screenLabel(s, finding.screen)} · ${finding.value.round()}%',
      FindingKind.safeArea => '${screenLabel(s, finding.screen)} · ${finding.value.round()} px',
      FindingKind.contrast => _contrastTarget(s, finding),
      _ => s.readyWrapScreen(screenLabel(s, finding.screen), finding.value.round()),
    };
    final where = title ?? s.planSlide(first.slide! + 1);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1, vertical: MpSpace.s1),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: MpIcon(first.fails ? MpIcons.err : MpIcons.warn, color: first.fails ? t.c.err : t.c.warn),
          ),
          const SizedBox(width: MpSpace.s1),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Text.rich(TextSpan(children: [
                TextSpan(text: title == null ? '$where  ' : where, style: t.bodyStrong),
                if (title == null) TextSpan(text: issue),
              ]), style: t.body)),
              ?action,
            ]),
            const SizedBox(height: MpSpace.s1),
            Wrap(spacing: MpSpace.s1, runSpacing: MpSpace.s1, children: [
              for (final finding in findings)
                MpButton(
                  label: target(finding),
                  trailingIcon: jump == null ? null : MpIcons.right,
                  semanticLabel: [itemName, title == null ? where : target(finding), findingText(s, finding)].join('. '),
                  tooltip: findingText(s, finding),
                  wrapLabel: true,
                  onPressed: jump == null ? null : () => jump!(finding),
                ),
            ]),
          ])),
        ],
      ),
    );
  }
}

class _FindingRow extends StatelessWidget {
  const _FindingRow({
    required this.finding, required this.itemName, required this.showNavigation, required this.onPressed, this.listed = false,
  });
  final Finding finding;
  final String itemName;
  final bool showNavigation;
  final VoidCallback? onPressed;

  /// The line above already says what is wrong. Show the file name only.
  final bool listed;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final f = finding;
    final text = findingText(s, f, itemName: itemName);
    final where = f.slide == null ? null : s.planSlide(f.slide! + 1);
    final contrast = f.kind == FindingKind.contrast;
    final target = contrast ? _contrastTarget(s, f) : '';
    final row = Pressable(
      onPressed: onPressed,
      semanticLabel: [if (itemName.isNotEmpty) itemName, ?where, contrast ? '${s.readyContrast} $text' : text].join('. '),
      builder: (context, st) => FocusRing(
        show: st.focused,
        child: AnimatedContainer(
          duration: t.dur(MpMotion.durPress),
          padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1, vertical: MpSpace.s0),
          decoration: BoxDecoration(
            color: st.pressed ? t.c.bgControlPress : (st.hovered ? t.c.bgControlHover : null),
            borderRadius: BorderRadius.circular(MpRadius.control),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Opacity(opacity: listed ? 0 : 1,
                  child: MpIcon(f.fails ? MpIcons.err : MpIcons.warn, color: f.fails ? t.c.err : t.c.warn)),
              ),
              const SizedBox(width: MpSpace.s1),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      if (where != null)
                        TextSpan(
                          text: '$where  ',
                          style: t.bodyStrong.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                        ),
                      if (target.isNotEmpty) TextSpan(text: '$target  ', style: t.bodyStrong),
                      TextSpan(text: contrast ? s.readyContrast : !listed ? text
                          : [if (f.screen.isNotEmpty) screenLabel(s, f.screen), _file(f).$1].join(' · ')),
                    ],
                  ),
                  semanticsLabel: '',
                  style: t.body,
                ),
              ),
              if (onPressed != null && showNavigation) ...[
                const SizedBox(width: MpSpace.s1),
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: MpIcon(MpIcons.right, color: t.c.text3),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    return contrast ? MpTooltip(message: text, excludeFromSemantics: true, child: row) : row;
  }
}
