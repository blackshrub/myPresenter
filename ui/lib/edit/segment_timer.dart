part of 'storyboard.dart';

class _StageTimerButton extends StatelessWidget {
  const _StageTimerButton({required this.segment, required this.open, this.iconOnly = false});
  final Segment segment;

  /// Under the name of a block of pictures: the time itself is in the tooltip.
  final bool iconOnly;
  final ValueChanged<Segment> open;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final label = '${s.liveStageTimer} · ${clipTime(segment.media.stageTimerSeconds * 1000).padLeft(5, '0')}';
    return MpTooltip(message: iconOnly ? '$label. ${s.stageTimerTip(segment.name)}' : s.stageTimerTip(segment.name), excludeFromSemantics: true, child: Pressable(
      semanticLabel: '$label, ${segment.name}', onPressed: () => open(segment),
      builder: (_, state) => ExcludeSemantics(child: _SegmentFact(state, icon: MpIcons.clock, small: iconOnly, label: iconOnly ? null : label)),
    ));
  }
}

void _openStageTimer(BuildContext context, EditView view, Segment segment) {
  final planId = view.plan.id;
  if (planId == null) return;
  final original = segment.deepCopy();
  final s = S.of(context);
  final key = GlobalKey<_SegmentTimerFormState>();
  openReview(context, s.setStageTimer, (close) => MpArrive(panel: true, child: _SegmentTimerForm(
    key: key, view: view, planId: planId, original: original, close: close,
  )), width: 440 * MpTheme.of(context).textScale, canClose: () => key.currentState?._saving != true);
}

class _SegmentTimerForm extends StatefulWidget {
  const _SegmentTimerForm({super.key, required this.view, required this.planId, required this.original, required this.close});
  final EditView view;
  final String planId;
  final Segment original;
  final VoidCallback close;

  @override
  State<_SegmentTimerForm> createState() => _SegmentTimerFormState();
}

class _SegmentTimerFormState extends State<_SegmentTimerForm> {
  final _focus = FocusNode();
  late final _before = widget.original.media.stageTimerSeconds;
  late final _duration = TextEditingController(text: _before > 0 ? clipTime(_before * 1000) : '30:00');
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _focus.requestFocus();
  }

  @override
  void dispose() {
    _focus.dispose();
    _duration.dispose();
    super.dispose();
  }

  Future<void> _save(int? seconds) async {
    if (_saving || seconds == _before) return;
    final s = S.of(context);
    setState(() { _saving = true; _error = null; });
    final media = widget.original.media.deepCopy();
    if (seconds == null) {
      media.clearStageTimerSeconds();
    } else {
      media.stageTimerSeconds = seconds;
    }
    try {
      await widget.view.saveSegmentMedia(widget.planId, widget.original,
        sameSavedValue(media, SegmentMedia()) ? null : media, s, null, const {},
        confirmation: seconds == null ? s.stageTimerRemoved : s.stageTimerSaved);
      if (!mounted) return;
      _saving = false;
      widget.close();
    } on CoreError catch (e) {
      if (mounted) setState(() { _saving = false; _error = e.message; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final show = widget.view.show;
    final seconds = parseStageDuration(_duration.text);
    final issue = _error ?? (seconds == null ? s.segTimeError : null);
    final canSave = !_saving && seconds != null && seconds != _before;
    return BlockSemantics(child: SingleChildScrollView(child: Column(
      mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          MpIcon(MpIcons.clock, size: 20, color: t.c.accent),
          const SizedBox(width: MpSpace.s2),
          Expanded(child: Semantics(header: true, child: Text('${s.liveStageTimer} · ${widget.original.name}', style: t.subtitle))),
        ]),
        const SizedBox(height: MpSpace.s1),
        Watch([show.liveSegment, show.lib], (context) {
          final live = show.liveSegment.value;
          final onAir = live?.rundownId == widget.planId && live?.segmentId == widget.original.id;
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(onAir ? s.segmentStageTimerLive : s.segmentStageTimerHint, style: t.body.copyWith(color: t.c.text2)),
            if (!show.lib.value.screens.any((screen) => screen.stage))
              Text(s.helpCauseNoStage, style: t.caption.copyWith(color: t.c.warn)),
          ]);
        }),
        const SizedBox(height: MpSpace.s3),
        Text(s.stageTimerLength, style: t.label),
        const SizedBox(height: MpSpace.s1),
        MpTextField(name: s.stageTimerLength, controller: _duration, focusNode: _focus,
          large: true, readOnly: _saving, keyboardType: TextInputType.datetime, selectAllOnFocus: true,
          onChanged: (_) => setState(() => _error = null), onEscape: widget.close,
          onSubmitted: (value) {
            final time = parseStageDuration(value);
            if (time != null) _save(time);
          }),
        if (issue != null) ...[
          const SizedBox(height: MpSpace.s1),
          Semantics(liveRegion: true, child: Text(issue, style: t.caption.copyWith(color: t.c.warn))),
        ],
        const SizedBox(height: MpSpace.s4),
        Wrap(alignment: WrapAlignment.end, spacing: MpSpace.s1, runSpacing: MpSpace.s1, children: [
          if (_before > 0) MpButton(tooltip: s.removeTimerTip, label: s.removeStageTimer, destructive: true, kind: ButtonKind.ghost,
            onPressed: _saving ? null : () => _save(null)),
          MpButton(tooltip: s.cancelTip, label: s.editCancel, kind: ButtonKind.quiet, onPressed: _saving ? null : widget.close),
          MpButton(tooltip: s.saveTimerTip, label: s.saveStageTimer, kind: ButtonKind.primary, busy: _saving,
            onPressed: canSave ? () => _save(seconds) : null),
        ]),
      ],
    )));
  }
}
