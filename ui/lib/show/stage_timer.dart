import 'package:flutter/widgets.dart';

import '../api/pb/api.pb.dart' hide Align;
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../edit/media_playback.dart' show parseClipTime;
import '../l10n/strings.dart';
import '../state/show.dart';
import 'media_preview.dart' show clipTime;
import 'playlist_pane.dart' show Watch;

int? parseStageDuration(String text) {
  final raw = text.trim();
  final ms = parseClipTime(raw.contains(':') ? raw : '$raw:00');
  return ms != null && ms >= 1000 && ms <= 86400000 && ms % 1000 == 0 ? ms ~/ 1000 : null;
}

String stageTime(StageTimerState state) {
  final seconds = state.remaining.ceil();
  final clock = clipTime(seconds.abs() * 1000).padLeft(5, '0');
  return seconds < 0 ? '−$clock' : clock;
}

/// A timer starts from the Stage monitor, even with an empty rundown.
/// The booth owns both elapsed time and the identity of the active run.
class StageTimerTool extends StatefulWidget {
  const StageTimerTool({super.key, required this.show, required this.onClose});
  final ShowController show;
  final VoidCallback onClose;

  @override
  State<StageTimerTool> createState() => _StageTimerToolState();
}

class _StageTimerToolState extends State<StageTimerTool> {
  final _input = TextEditingController(text: '30:00');
  final _focus = FocusNode();
  StageTimerCommand? _sending;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_selectTime);
  }

  void _selectTime() {
    if (_focus.hasFocus) _input.selection = TextSelection(baseOffset: 0, extentOffset: _input.text.length);
  }

  @override
  void dispose() {
    _focus.dispose();
    _input.dispose();
    super.dispose();
  }

  int? get _seconds => parseStageDuration(_input.text);

  Future<void> _send(StageTimerCommand command) async {
    if (_sending != null) return;
    final c = widget.show;
    final ended = S.of(context).stageTimerEnded;
    _focus.unfocus();
    setState(() => _sending = command);
    try {
      final ok = await c.controlStageTimer(command);
      if (ok && command.hasEnd()) c.say(StatusNote(Note.editor, arg: ended, undo: true));
    } finally {
      if (mounted) setState(() => _sending = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.show;
    final t = MpTheme.of(context);
    final s = S.of(context);
    return Watch([c.stageTimer, c.lib, c.core.link, c.hiddenOutputs], (context) {
      final active = c.stageTimer.value;
      final seconds = _seconds;
      final allowed = c.liveControlsAvailable;
      final busy = _sending != null;
      final hidden = c.lib.value.screens.where((x) => x.stage).any((x) => c.hiddenOutputs.value.contains(x.id));
      final canStart = !busy && allowed && seconds != null;
      final over = active != null && active.remaining.ceil() < 0;
      final enabled = allowed && !busy;
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (!allowed || hidden) ...[
          Semantics(liveRegion: true, child: Text(!allowed
              ? c.remoteReadOnly ? s.webControlRequestHint : s.webLastData
              : s.stageTimerHidden, style: t.caption.copyWith(color: t.c.warn))),
          const SizedBox(height: MpSpace.s1),
        ],
        MpArrive(key: ValueKey(active?.runId), child: Wrap(
          spacing: MpSpace.s2, runSpacing: MpSpace.s2, crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (active == null) ...[
              if (allowed) ...[
                SizedBox(width: 160 * t.textScale, child: MpTextField(
                  name: s.stageTimerLength, controller: _input, focusNode: _focus, large: true,
                  hint: '30:00', keyboardType: TextInputType.datetime,
                  onEscape: widget.onClose, onChanged: (_) => setState(() {}),
                  onSubmitted: (_) {
                    final value = _seconds;
                    if (value == null) {
                      _focus.requestFocus();
                    } else if (c.liveControlsAvailable) {
                      _send(StageTimerCommand(startSeconds: value));
                    }
                  },
                )),
                MpButton(label: s.stageTimerStart, icon: MpIcons.play, kind: ButtonKind.primary, large: true, tooltip: s.stageTimerStartTip,
                  busy: _sending?.hasStartSeconds() ?? false,
                  onPressed: canStart ? () => _send(StageTimerCommand(startSeconds: seconds)) : null),
                Text(seconds == null ? s.segTimeError : s.stageTimerLength,
                    style: seconds == null ? t.caption.copyWith(color: t.c.warn) : t.caption),
              ],
            ] else ...[
              Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(stageTime(active), style: t.readout.copyWith(color: over ? t.c.warn : t.c.text1)),
                Text([if (over) s.timerOver, if (!active.running) s.stageTimerPaused,
                  if (!over && active.running) s.timerRunning].join(' · '), style: t.caption),
              ]),
              if (allowed) ...[
                MpButton(label: active.running ? s.pause : s.stageTimerResume,
                  icon: active.running ? MpIcons.pause : MpIcons.play, large: true,
                  tooltip: active.running ? s.stageTimerPauseTip : s.stageTimerResumeTip,
                  busy: busy && !_sending!.hasEnd(),
                  onPressed: enabled ? () => _send(active.running
                    ? StageTimerCommand(runId: active.runId, pause: Empty())
                    : StageTimerCommand(runId: active.runId, resume: Empty())) : null),
                MpButton(label: s.stageTimerEnd, kind: ButtonKind.quiet, large: true, tooltip: s.stageTimerEndTip,
                  busy: _sending?.hasEnd() ?? false,
                  onPressed: enabled ? () => _send(StageTimerCommand(runId: active.runId, end: Empty())) : null),
              ],
            ],
          ],
        )),
      ]);
    });
  }
}
