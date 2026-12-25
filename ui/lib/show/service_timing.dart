part of 'playlist_pane.dart';

/// A booth clock in seconds as the operator reads it, 10.05.
String clockLabel(S s, int value, {bool compact = false}) {
  final minute = (value % 86400) ~/ 60;
  final clock = '${(minute ~/ 60).toString().padLeft(2, '0')}.${(minute % 60).toString().padLeft(2, '0')}';
  return value >= 86400 ? compact ? '$clock +1' : s.runNextDay(clock) : clock;
}

String _drift(S s, int seconds, {bool compact = false}) {
  final minutes = seconds.abs() ~/ 60;
  if (minutes == 0) return compact ? '' : s.runOnTime;
  final time = s.rdMinutes('$minutes');
  return compact ? '${seconds > 0 ? '+' : '−'}$time' : seconds > 0 ? s.runLate(time) : s.runEarly(time);
}

List<String> _markIds(ShowController c, Iterable<Item> cards, bool restore) =>
    [for (final it in cards) if (c.skipped.value.contains(it.id) == restore) it.id];

Future<bool> _omit(ShowController c, ServiceTiming visit, List<String> ids, bool restore) =>
    c.changeRun(visit, restore ? SegmentControl_Action.RESTORE_ITEMS : SegmentControl_Action.SKIP_ITEMS, cards: ids);

/// The time of the service. It ends the strip of segments. While the tools of a segment stand there, or
/// nothing says when the service ends, it is in the rundown rail. Only the clock and an open timing popover
/// listen to the tick.
class ServiceClock extends StatelessWidget {
  const ServiceClock(this.c, this.id, this.onMenu, {super.key, this.strip = false});
  final ShowController c;
  final String id;
  final ValueChanged<bool>? onMenu;

  /// At the end of the strip, in two short lines.
  final bool strip;

  /// Whether the end of the strip has it now.
  static bool inStrip(ShowController c) => ServiceTiming.from(c)?.finish != null && !segmentHasTools(c) &&
      segmentsOf(c.playlist?.items ?? const [], untitled: '').length > 1;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    return RundownDetailsButton(key: ValueKey(id), show: c, id: id, onVisibilityChanged: onMenu,
      timingTrigger: (open) => Watch([c.serviceClock, c.liveSegment, c.run, c.lib, c.air, c.core.link], (context) {
        final visit = ServiceTiming.from(c);
        if (visit == null || inStrip(c) != strip) return const SizedBox.shrink();
        final end = visit.finish;
        final drift = visit.difference;
        final label = end == null ? s.runSheet : s.runFinishShort(clockLabel(s, end, compact: true));
        final detail = end == null ? serviceDuration(visit.elapsed) : drift == null ? '' : _drift(s, drift, compact: true);
        final warn = (drift ?? 0) >= 60;
        final title = [s.runSheet, if (end != null) s.runFinish(clockLabel(s, end)), if (drift != null) _drift(s, drift),
            s.runAfter(visit.laterSegments)].join(' · ');
        return Padding(padding: strip ? const EdgeInsets.only(left: MpSpace.s1) : const EdgeInsets.symmetric(horizontal: MpSpace.s1),
          child: MpActionMenu(label: title, icon: MpIcons.clock, maxWidth: 402, large: true, alignRight: strip,
            onVisibilityChanged: onMenu,
            trigger: (focus, toggle) => strip ? MpTooltip(message: title, child: Pressable(
              focusNode: focus, onPressed: toggle, semanticLabel: title, builder: (_, st) => FocusRing(show: st.focused,
                child: Container(
                  constraints: BoxConstraints(minHeight: t.height(MpHeight.controlLg)),
                  decoration: BoxDecoration(color: st.pressed ? t.c.bgControlPress : st.hovered ? t.c.bgControlHover : null,
                    borderRadius: BorderRadius.circular(MpRadius.button)),
                  padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1),
                  child: ExcludeSemantics(child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min, children: [
                      Text(label, style: t.bodyStrong.copyWith(color: warn ? t.c.warn : t.c.text1, fontFeatures: const [FontFeature.tabularFigures()])),
                      if (drift != null) Text(_drift(s, drift), style: t.caption.copyWith(color: warn ? t.c.warn : t.c.text3,
                        fontFeatures: const [FontFeature.tabularFigures()])),
                    ])),
                )),
            )) : MpTooltip(message: title, child: Pressable(
              focusNode: focus, onPressed: toggle, semanticLabel: title, builder: (_, st) => FocusRing(
                show: st.focused,
                child: Container(
                  constraints: BoxConstraints(minHeight: t.height(MpHeight.controlLg)),
                  decoration: BoxDecoration(color: st.pressed ? t.c.bgControlPress : st.hovered ? t.c.bgControlHover : null,
                    borderRadius: BorderRadius.circular(MpRadius.button)),
                  padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1),
                  child: ExcludeSemantics(child: Row(children: [
                    MpIcon(MpIcons.clock, color: t.c.text2),
                    const SizedBox(width: MpSpace.s1),
                    // A long delay can use the second line inside the same
                    // target. Keep the minutes of the finish time visible.
                    Expanded(child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: MpSpace.s1,
                      children: [
                        Text(label, style: t.body.copyWith(color: t.c.text2,
                          fontFeatures: const [FontFeature.tabularFigures()])),
                        if (detail.isNotEmpty)
                          Text(detail, style: t.label.copyWith(color: warn ? t.c.warn : t.c.text2,
                            fontFeatures: const [FontFeature.tabularFigures()])),
                      ],
                    )),
                    const SizedBox(width: MpSpace.s0),
                    MpIcon(MpIcons.chevron, size: 14, color: t.c.text3),
                  ])),
                ),
              ),
            )),
            items: (close) => [_TimingSheet(c, close, () { close(); open(); })],
          ),
        );
      }),
    );
  }
}

class _TimingSheet extends StatefulWidget {
  const _TimingSheet(this.show, this.close, this.plan);
  final ShowController show;
  final VoidCallback close, plan;

  @override
  State<_TimingSheet> createState() => _TimingSheetState();
}

class _TimingSheetState extends State<_TimingSheet> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  ServiceTiming? _editing;
  ({ServiceTiming at, Target target, String card})? _take;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _apply(Future<bool> Function() action, {bool close = false}) async {
    if (_busy) return;
    final s = S.of(context);
    setState(() { _busy = true; _error = null; });
    final ok = await action();
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) {
        _editing = null;
      } else {
        _error = s.runChanged;
      }
    });
    if (ok && close) widget.close();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.show;
    final t = MpTheme.of(context);
    final s = S.of(context);
    return Watch([c.serviceClock, c.lib, c.air, c.liveSegment, c.skipped, c.run, c.pending, c.core.link], (context) {
      final at = ServiceTiming.from(c);
      if (at == null) return const SizedBox.shrink();
      final groups = at.rundown.segments;
      final ids = flat(at.rundown).ids;
      final items = flat(at.rundown).node.items;
      final current = ids.indexOf(at.card.id);
      if (current < 0) return const SizedBox.shrink();
      final editable = c.liveControlsAvailable && c.pending.value == null && !_busy;
      final later = groups.skip(at.segmentIndex + 1).where((g) => g.items.isNotEmpty);
      final active = items[current], name = itemLabel(active, c.lib.value.presentations);
      final group = groups[at.segmentIndex];
      String title(Segment g) => g.name.isEmpty ? s.segmentUntitled : g.name;
      final elapsed = serviceDuration(at.elapsed);
      final limit = at.estimate;
      final end = at.finish;
      final deadline = at.target;
      final difference = at.difference;
      final video = isVideo(active);
      final clips = [
        for (final it in groups.expand((g) => g.items))
          if (it.hasMedia() && ids.indexOf(it.id) > current && isVideo(items[ids.indexOf(it.id)])) it,
      ];
      int? after, inCard;
      var same = true;
      for (var i = current + 1; i < items.length; i++) {
        if (items[i].hasHeader()) same = false;
        if (c.isSkipped(i) || !c.playable(i)) continue;
        if (video) inCard ??= i;
        if (!same) { after = i; break; }
      }
      final editing = _editing;
      final taking = _take;
      final changed = editing != null && (!editing.sameVisit(at) || editing.estimate != limit) ||
          taking != null && (!taking.at.sameVisit(at) || c.isSkipped(taking.target.item) ||
          ids.elementAtOrNull(taking.target.item!) != taking.card || c.itemTarget(taking.target.item!) != taking.target);
      final prepare = taking != null && !c.needsClick(taking.target) && !at.live.advancing;
      final seconds = plannedSeconds(_text.text);
      final extension = (limit == null || limit < at.elapsed ? at.elapsed : limit) + 15 * 60;
      final proposed = seconds == null ? null : at.elapsed + seconds;
      void adjust(int? value) => _apply(() => c.changeRun(at, SegmentControl_Action.CHANGE_ESTIMATE, seconds: value));
      void review(int index) {
        final target = c.itemTarget(index);
        if (target != null) setState(() => _take = (at: at, target: target, card: ids[index]));
      }
      void back() => setState(() { _take = null; _editing = null; _error = null; });
      final rule = Container(height: 1, margin: const EdgeInsets.symmetric(vertical: MpSpace.s2), color: t.c.stroke);
      final titleStyle = t.subtitle.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
      final newTime = at.live.hasEstimatedSeconds();
      final writable = groups.expand((g) => g.items).any((it) =>
          it.level != ItemLevel.ITEM_LEVEL_TEMPLATE && (!it.hasStageNote() || it.hasDurationSeconds()));
      Widget groupRow(Segment segment) {
        final restore = segment.items.every((v) => c.skipped.value.contains(v.id));
        final marked = _markIds(c, segment.items, restore);
        final action = restore ? s.runRestore : s.runOmit;
        return Row(children: [
          Expanded(child: Text(title(segment), style: t.body.copyWith(color: restore ? t.c.text3 : t.c.text1),
            maxLines: 2, overflow: TextOverflow.ellipsis)),
          const SizedBox(width: MpSpace.s1),
          MpButton(label: action, icon: restore ? MpIcons.reset : null, kind: ButtonKind.quiet, large: true,
            tooltip: restore ? s.runRestoreTip : s.runOmitTip,
            semanticLabel: '$action · ${title(segment)}', onPressed: !editable ? null : () =>
              _apply(() => _omit(c, at, marked, restore))),
        ]);
      }

      return SizedBox(width: 384, child: Padding(padding: const EdgeInsets.fromLTRB(MpSpace.s2, 0, MpSpace.s2, MpSpace.s2),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            if (taking != null || editing != null)
              MpButton(icon: MpIcons.left, tooltip: s.runReturnTip, semanticLabel: s.runReturn, kind: ButtonKind.ghost, large: true, onPressed: back),
            Expanded(child: Text(s.runSheet, style: t.bodyStrong)),
            MpButton(icon: MpIcons.x, tooltip: s.closeTip, kind: ButtonKind.ghost, large: true, onPressed: widget.close),
          ]),
          if (changed || _error != null)
            Semantics(liveRegion: true, child: Text(_error ?? s.runChanged, style: t.body.copyWith(color: t.c.warn))),
          if (!changed && taking != null) ...[
            Text(itemLabel(items[taking.target.item!], c.lib.value.presentations), style: titleStyle),
            const SizedBox(height: MpSpace.s1),
            Text(prepare ? s.runReviewTake : s.runAfterTake, style: t.caption),
            const SizedBox(height: MpSpace.s2),
            if (prepare) ...[
              MpButton(label: s.runPrepare, icon: MpIcons.list, tooltip: s.runPrepareTip, kind: ButtonKind.quiet, large: true, onPressed: !editable ? null : () {
                c.cueItem(taking.target.item!);
                widget.close();
              }),
              const SizedBox(height: MpSpace.s1),
            ],
            MpButton(label: s.runTake(itemLabel(items[taking.target.item!], c.lib.value.presentations)),
              icon: MpIcons.play, large: true, wrapLabel: true, kind: ButtonKind.primary,
              tooltip: s.runTakeTip(itemLabel(items[taking.target.item!], c.lib.value.presentations)), onPressed: !editable ? null : () {
                widget.close();
                c.send(taking.target, explicit: true);
              }),
          ] else if (!changed && editing != null) ...[
            Text(name, style: titleStyle),
            const SizedBox(height: MpSpace.s2),
            Text(s.runUntil, style: t.label),
            const SizedBox(height: MpSpace.s0),
            Row(children: [
              Expanded(child: MpTextField(controller: _text, focusNode: _focus, name: s.runUntil, large: true,
                keyboardType: TextInputType.datetime, onChanged: (_) => setState(() {}),
                onSubmitted: (_) { if (editable && proposed != null && proposed <= 86400) adjust(proposed); })),
              const SizedBox(width: MpSpace.s1),
              MpButton(label: s.runApply, kind: ButtonKind.primary, large: true, tooltip: s.runApplyTip,
                onPressed: !editable || proposed == null || proposed > 86400 ? null : () => adjust(proposed)),
            ]),
            const SizedBox(height: MpSpace.s1),
            Text(proposed == null || proposed > 86400 ? s.runDurationError : s.runEstimateOnly,
                style: t.caption.copyWith(color: proposed == null || proposed > 86400 ? t.c.warn : t.c.text2)),
          ] else if (!changed) ...[
            if (end != null) Text(s.runFinish(clockLabel(s, end)), style: titleStyle),
            Wrap(spacing: MpSpace.s2, runSpacing: MpSpace.s0, children: [
              if (deadline != null) Text(s.runDeadline(clockLabel(s, deadline)), style: t.caption),
              if (difference != null) Text(_drift(s, difference), style: t.caption.copyWith(
                  color: difference >= 60 ? t.c.warn : t.c.text2)),
              Text(s.runAfter(at.laterSegments), style: t.caption),
            ]),
            if (at.missing > 0) ...[
              const SizedBox(height: MpSpace.s1),
              Text(s.runMissing(at.missing), style: t.body),
              if (c.liveControlsAvailable && writable) ...[
                const SizedBox(height: MpSpace.s1),
                MpButton(label: s.runSchedule, icon: MpIcons.clock, large: true, tooltip: s.runScheduleTip,
                  kind: ButtonKind.quiet, onPressed: editable ? widget.plan : null),
              ],
            ],
            rule,
            Text(title(group), style: t.label.copyWith(color: t.c.text2)),
            const SizedBox(height: MpSpace.s0),
            Text(name, style: t.bodyStrong, maxLines: 2, overflow: TextOverflow.ellipsis),
            const SizedBox(height: MpSpace.s0),
            Text([limit == null ? s.runElapsed(elapsed) : s.runBudget(elapsed, serviceDuration(limit)),
              if (newTime && at.planned != null) s.runPlanned(serviceDuration(at.planned!))].join(' · '),
                style: t.body.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
            if (c.liveControlsAvailable) ...[
              const SizedBox(height: MpSpace.s2),
              Wrap(spacing: MpSpace.s1, runSpacing: MpSpace.s0, children: [
                MpButton(label: s.runExtend, icon: MpIcons.plus, large: true, tooltip: s.runExtendTip,
                  onPressed: !editable || extension > 86400 ? null : () => adjust(extension)),
                MpButton(label: s.runUpdate, icon: MpIcons.pencil, kind: ButtonKind.quiet, large: true, tooltip: s.runUpdateTip,
                  onPressed: !editable ? null : () {
                    _text.text = limit != null && limit > at.elapsed ? serviceDuration(limit - at.elapsed) : '15';
                    _text.selection = TextSelection(baseOffset: 0, extentOffset: _text.text.length);
                    setState(() => _editing = at);
                    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _focus.requestFocus(); });
                  }),
              ]),
              if (newTime) MpButton(label: at.planned == null ? s.runClear : s.runReset, icon: MpIcons.reset,
                tooltip: at.planned == null ? s.runClearTip : s.runResetTip,
                kind: ButtonKind.ghost, large: true, onPressed: editable ? () => adjust(null) : null),
              const SizedBox(height: MpSpace.s0),
              Text(s.runEstimateOnly, style: t.caption),
              if (inCard != null || after != null) ...[
                const SizedBox(height: MpSpace.s1),
                if (inCard case final next?) MpButton(label: s.runGoCard, trailingIcon: MpIcons.right, tooltip: s.runGoCardTip,
                  kind: ButtonKind.quiet, large: true, expand: true, onPressed: editable ? () => review(next) : null),
                if (after case final next? when next != inCard)
                  Padding(
                    padding: EdgeInsets.only(top: inCard != null ? MpSpace.s1 : 0),
                    child: MpButton(label: s.runGoNext, trailingIcon: MpIcons.right, tooltip: s.runGoNextTip,
                      kind: ButtonKind.quiet, large: true, expand: true, onPressed: editable ? () => review(next) : null),
                  ),
              ],
              if (clips.isNotEmpty) ...[
                rule,
                Text(s.runSimulate, style: t.bodyStrong),
                Text(s.runSimulateOnly, style: t.caption),
                for (final clip in clips) Builder(builder: (context) {
                  final restore = c.skipped.value.contains(clip.id);
                  final finish = restore ? end : at.finishWithout(clip);
                  final label = itemLabel(items[ids.indexOf(clip.id)], c.lib.value.presentations);
                  return Padding(padding: const EdgeInsets.only(top: MpSpace.s1), child: Row(children: [
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.body),
                      Text(restore ? s.runOmitted : finish == null ? s.runWaitEstimate :
                        '${s.runIfSkip} · ${clockLabel(s, finish)}', style: t.caption),
                    ])),
                    const SizedBox(width: MpSpace.s1),
                    MpButton(label: restore ? s.runRestore : s.runOmitVideo, kind: ButtonKind.quiet, large: true,
                      tooltip: restore ? s.runRestoreTip : s.runOmitVideoTip,
                      semanticLabel: '${restore ? s.runRestore : s.runOmitVideo} · $label',
                      onPressed: !editable ? null : () => _apply(() => _omit(c, at, [clip.id], restore))),
                  ]));
                }),
              ],
              if (later.isNotEmpty) ...[
                rule,
                Text(s.runReview, style: t.bodyStrong),
                Text(s.runScope, style: t.caption),
                for (final g in later) groupRow(g),
              ],
            ],
          ],
        ])));
    });
  }
}
