import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../api/client.dart' show Link;
import '../api/pb/api.pb.dart' show PlaylistItem, SegmentControl_Action;
import '../design/dialog.dart';
import '../design/icons.dart';
import '../design/layout.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../settings/setup.dart' show serviceOn;
import '../state/rundown.dart';
import '../state/show.dart';
import 'playlist_pane.dart';

/// Where a segment stands in this run.
enum SegState { done, current, ahead, skipped }

/// The segments of the shown rundown with their state.
List<(SegmentView, SegState)> segmentStates(ShowController c, String untitled) {
  final items = c.playlist?.items ?? const <PlaylistItem>[];
  final segs = segmentsOf(items, untitled: untitled);
  final live = c.liveItem;
  final position = c.livePositionFor(c.playlistId.value);
  final done = c.done.value;
  final current = position == null ? null : segs.indexWhere((g) => g.items.contains(position));
  return [
    for (final (k, g) in segs.indexed)
      () {
        final playable = [for (final i in g.items) if (playableItem(items[i])) i];
        final active = playable.where((i) => !c.isSkipped(i));
        final omitted = g.items.isNotEmpty && g.items.every(c.isSkipped);
        final all = active.isNotEmpty && active.every((i) => done.contains(i) && i != live);
        final state = k == current ? SegState.current : omitted ? SegState.skipped : all ? SegState.done : SegState.ahead;
        return (g, state);
      }(),
  ];
}

/// A read-only timeline tied to the confirmed cue, even while the operator browses another item. Under each
/// segment stands its time: how long it took, how long it has left, or when it starts. The end of the
/// service closes the strip.
class ServiceProgress extends StatelessWidget {
  const ServiceProgress({super.key, required this.show, this.onMenu});
  final ShowController show;
  final ValueChanged<bool>? onMenu;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    return Watch([show.lib, show.playlistId, show.air, show.viewed, show.done, show.skipped, show.core.link, show.serviceClock, show.liveSegment], (context) {
      final segments = segmentStates(show, s.segmentUntitled).where((pair) => pair.$2 != SegState.skipped).toList();
      // One segment has no sequence to show. Its heading stays in the rail.
      if (segments.length < 2) return const SizedBox.shrink();
      // The strip has its second line from the start when the rundown has lengths: it never grows in a service.
      final timed = show.lib.value.rundown(show.playlistId.value)?.segments.any((g) => g.items.any((it) => it.hasDurationSeconds())) ?? false;
      final times = [for (final (i, time) in segmentTimes(show, [for (final pair in segments) pair.$1.items]).indexed)
        timed ? _timeOf(s, segments[i].$2, time) : (text: '', tip: '', over: false)];
      final active = segments.indexWhere((pair) => pair.$2 == SegState.current);
      final viewedItem = show.viewed.value;
      final viewedSeg = active == -1 && viewedItem != null
          ? segments.indexWhere((pair) => pair.$1.items.contains(viewedItem))
          : -1;
      final next = active == -1 ? segments.indexWhere((pair) => pair.$2 == SegState.ahead) : active + 1;
      final onAir = show.onAirItem != null || show.air.value.segmentOnAir;
      final lastKnown = show.core.link.value == Link.lost || show.core.link.value == Link.connecting;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3),
        height: t.height(timed ? MpHeight.controlLg + MpSpace.s1 : MpHeight.control),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.c.strokeRegion))),
        child: Row(children: [Expanded(child: LayoutBuilder(builder: (context, box) {
          final timeStyle = t.caption.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
          Widget step(int at) {
            final (segment, state) = segments[at];
            final time = times[at];
            final isViewed = viewedSeg >= 0 && segments[viewedSeg].$1 == segment;
            final marked = state == SegState.done || state == SegState.current && (onAir || lastKnown);
            final status = switch (state) {
              SegState.current => lastKnown ? s.segmentLastKnown : onAir ? s.segmentOnAir : s.cleared,
              SegState.done => s.segmentDone,
              SegState.skipped => s.runOmitted,
              SegState.ahead => s.segmentAhead,
            };
            return MpTooltip(
              message: [segment.name, status, if (time.tip.isNotEmpty) time.tip].join(' · '),
              excludeFromSemantics: true,
              child: Semantics(
                label: ['${segment.name}. $status.', if (time.tip.isNotEmpty) '${time.tip}.'].join(' '),
                child: ExcludeSemantics(
                  child: Align(alignment: Alignment.centerLeft, child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: MpSpace.s0, vertical: MpSpace.sMinus1),
                    decoration: isViewed ? BoxDecoration(
                      color: t.c.bgRaised,
                      borderRadius: BorderRadius.circular(MpRadius.control),
                      border: Border.all(color: t.c.strokeSubtle),
                    ) : null,
                    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(mainAxisSize: MainAxisSize.min, children: [
                    if (marked) ...[
                      MpIcon(
                        state == SegState.done ? MpIcons.check : lastKnown ? MpIcons.warn : MpIcons.dot,
                        color: state == SegState.done ? t.c.text3 : lastKnown ? t.c.warn : t.c.live, size: 14),
                      const SizedBox(width: MpSpace.s0),
                    ],
                    Flexible(child: Text(segment.name,
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: state == SegState.current || isViewed
                          ? t.bodyStrong.copyWith(color: state == SegState.current ? t.c.text1 : t.c.text2)
                          : t.caption.copyWith(color: t.c.text3))),
                    ]),
                    // Under the name, also when a mark stands before it.
                    if (timed) Padding(padding: EdgeInsets.only(left: marked ? 14 + MpSpace.s0 : 0), child: Text(time.text, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: timeStyle.copyWith(color: time.over ? t.c.warn : state == SegState.current ? t.c.text1 : t.c.text3))),
                    ]),
                  )),
                ),
              ),
            );
          }
          // Account for the checkmarks and the actual type, including wide characters.
          // Stop measuring as soon as the compact view is inevitable.
          const separator = 12 + 2 * MpSpace.s0;
          var needed = separator * (segments.length - 1);
          final widths = <double>[];
          final painter = TextPainter(
            textDirection: Directionality.of(context), textScaler: MediaQuery.textScalerOf(context), maxLines: 1,
          );
          for (final (index, (segment, state)) in segments.indexed) {
            if (needed > box.maxWidth) break;
            final viewed = index == viewedSeg;
            painter
              ..text = TextSpan(text: segment.name, style: state == SegState.current || viewed ? t.bodyStrong : t.caption)
              ..layout();
            final name = painter.width + (state == SegState.ahead ? 0 : 14 + MpSpace.s0);
            painter
              ..text = TextSpan(text: times[index].text, style: timeStyle)
              ..layout();
            final width = math.max(name, painter.width + (state == SegState.ahead ? 0 : 14 + MpSpace.s0)).ceilToDouble() + 2 * MpSpace.s0 + (viewed ? 2 : 0);
            widths.add(width);
            needed += width;
          }
          painter.dispose();
          if (needed > box.maxWidth) {
            final current = active < 0 ? null : segments[active];
            final upcoming = next < 0 || next >= segments.length ? null : segments[next];
            final currentWidth = current == null ? 0.0 : active < widths.length ? widths[active] + MpSpace.s0
                : TextPainter.computeWidth(
                    text: TextSpan(text: current.$1.name, style: t.bodyStrong), textDirection: Directionality.of(context),
                    textScaler: MediaQuery.textScalerOf(context), maxLines: 1,
                  ).ceilToDouble() + 14 + 4 * MpSpace.s0;
            final reserve = upcoming == null ? 0.0 : (box.maxWidth * .36).clamp(0.0, t.height(144));
            return Row(children: [
              if (current != null)
                ConstrainedBox(constraints: BoxConstraints(maxWidth: currentWidth.clamp(0.0, box.maxWidth - reserve)),
                  child: step(active)),
              if (upcoming != null) ...[
                MpIcon(MpIcons.right, size: 14, color: t.c.text3),
                const SizedBox(width: MpSpace.s0),
                Expanded(
                  child: MpTooltip(
                    message: s.segmentNext(upcoming.$1.name),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(upcoming.$1.name, semanticsLabel: s.segmentNext(upcoming.$1.name),
                        style: t.caption, maxLines: 1, overflow: TextOverflow.ellipsis),
                      if (times[next].text.isNotEmpty) Text(times[next].text, style: timeStyle, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ]),
                  ),
                ),
              ],
              if (current == null && upcoming == null) Text(s.segmentDone, style: t.caption),
            ]);
          }
          final spare = (box.maxWidth - needed) / (segments.length - 1).clamp(1, segments.length);
          return Row(children: [
            for (final index in Iterable<int>.generate(segments.length)) ...[
              if (index > 0) ...[
                Container(width: 12 + spare, height: 1, color: t.c.strokeRegion,
                  margin: EdgeInsets.fromLTRB(MpSpace.s0, 0, MpSpace.s0, timed ? 16 * t.textScale : 0)),
              ],
              SizedBox(
                width: widths[index],
                child: step(index),
              ),
            ],
          ]);
        })), if (show.playlistId.value case final id?) ServiceClock(show, id, onMenu, strip: true)]),
      );
    });
  }

  ({String text, String tip, bool over}) _timeOf(S s, SegState state, SegmentTime time) {
    String minutes(int seconds) => '${(seconds / 60).ceil()}';
    if (time.left case final left?) {
      return left < 0 ? (text: s.stripOver(minutes(-left)), tip: s.stripOver(minutes(-left)), over: true)
          : (text: s.stripLeft(minutes(left)), tip: s.stripLeft(minutes(left)), over: false);
    }
    if (time.spent case final spent?) {
      return (text: s.rdMinutes(minutes(spent)), tip: s.stripSpent(minutes(spent)), over: false);
    }
    if (time.start case final start? when state != SegState.done) {
      final clock = clockLabel(s, start, compact: true);
      return (text: clock, tip: s.stripStart(clock), over: false);
    }
    return (text: '', tip: '', over: false);
  }
}

/// One session action. Reset progress is only available outside an active run.
class ServiceSessionButton extends StatelessWidget {
  const ServiceSessionButton({super.key, required this.show});
  final ShowController show;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Watch([show.liveSegment, show.air, show.playlistId, show.run, show.lib, show.pending, show.core.link, show.done, show.skipped], (context) {
      final live = show.liveSegment.value;
      if (show.core.protocolMinor >= 69 && live != null && !live.runEnded) {
        final visit = ServiceTiming.from(show);
        final position = show.air.value.preview?.position;
        if (visit == null || position == null) return const SizedBox.shrink();
        return MpButton(
          label: s.endLive, icon: MpIcons.stop, tooltip: s.endLiveBtnTip, semanticLabel: s.endLive,
          kind: ButtonKind.quiet, large: true,
          onPressed: show.pending.value != null ? null : () async {
            final go = await confirm(Overlay.of(context), title: s.endLiveTitle, body: s.endLiveBody,
                keep: s.keepGoing, act: s.endLive, destructive: true);
            if (!go || !context.mounted) return;
            if (!await show.changeRun(visit, SegmentControl_Action.END_LIVE, fromPosition: position)) {
              show.say(StatusNote(Note.editor, arg: s.endLiveChanged));
            }
          },
        );
      }
      if (show.core.protocolMinor >= 69 && show.done.value.isEmpty && show.skipped.value.isEmpty) {
        return const SizedBox.shrink();
      }
      return _restart(context, s);
    });
  }

  Widget _restart(BuildContext context, S s) {
    return MpButton(
      label: LayoutClass.current(context).wideOrMore ? s.startOverShort : null,
      icon: MpIcons.reset,
      tooltip: s.startOverBtnTip,
      semanticLabel: s.startOver,
      kind: ButtonKind.quiet,
      onPressed: () async {
        if (serviceOn(show.air.value) || show.core.protocolMinor >= 69) {
          final go = await confirm(Overlay.of(context),
            title: s.startOverTitle, body: serviceOn(show.air.value) ? s.startOverBody : s.resetRunBody,
            keep: s.keepGoing, act: s.startOver, destructive: true);
          if (!go) return;
        }
        if (show.liveSeconds.value == null) await show.startOver();
      },
    );
  }
}

/// The rundown's name; a click lists the others to show instead (picking, not editing).
class RundownPicker extends StatefulWidget {
  const RundownPicker({super.key, required this.show, this.onVisibilityChanged});
  final ShowController show;
  final ValueChanged<bool>? onVisibilityChanged;

  @override
  State<RundownPicker> createState() => _RundownPickerState();
}

class _RundownPickerState extends State<RundownPicker> {
  final _menu = MenuController();
  final _button = FocusNode(debugLabel: 'choose rundown');

  void _close() {
    _menu.close();
    _button.requestFocus();
  }

  @override
  void dispose() {
    widget.onVisibilityChanged?.call(false);
    _button.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final c = widget.show;
    return Watch([c.lib, c.playlistId], (context) {
      final pl = c.playlist;
      final choices = c.lib.value.allPlaylists.where((p) => p.items.isNotEmpty).toList();
      final title = pl?.name ?? (choices.isEmpty ? s.noRundown : s.rdPickRundown);
      final rundown = c.lib.value.rundown(pl?.id);
      // Older playlists carry the schedule in the title. Keep its date together
      // on the same second line used for a structured rundown.
      var name = rundown?.name ?? title;
      var detail = rundown == null ? '' : rundownSchedule(rundown);
      const separator = ' · ';
      final split = title.indexOf(separator);
      if (rundown == null && split > 0 && split + separator.length < title.length) {
        name = title.substring(0, split);
        detail = title.substring(split + separator.length);
      }
      // Never leave the end time alone on a third line.
      final schedule = detail.replaceAllMapped(RegExp(r'(\d\d:\d\d)–(\d\d:\d\d)'),
          (m) => '${m[1]}\u2060–\u2060${m[2]}');
      return RawMenuAnchor(
        controller: _menu,
        onOpen: () => widget.onVisibilityChanged?.call(true),
        onClose: () => widget.onVisibilityChanged?.call(false),
        overlayBuilder: (context, info) => Positioned(
          left: info.anchorRect.left,
          top: info.anchorRect.bottom + 4,
          bottom: MpSpace.s1,
          child: Align(
            alignment: Alignment.topLeft,
            child: CallbackShortcuts(
              bindings: {const SingleActivator(LogicalKeyboardKey.escape): _close},
              child: Shortcuts(
                shortcuts: const {
                  SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
                  SingleActivator(LogicalKeyboardKey.space): DoNothingAndStopPropagationIntent(),
                },
                child: MpMenu(
                  anchor: info, controller: _menu,
                  children: [
                    for (final p in choices)
                      MpButton(
                        label: p.name, tooltip: s.rundownOpenTip(p.name), kind: ButtonKind.ghost, expand: true,
                        selected: p.id == c.playlistId.value, trailingIcon: p.id == c.playlistId.value ? MpIcons.check : null,
                        wrapLabel: true,
                        autofocus: p.id == c.playlistId.value,
                        onPressed: () {
                          _close();
                          c.selectPlaylist(p.id);
                        },
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        child: MpTooltip(
          message: choices.isEmpty ? s.noRundown : pl == null ? s.rundownPickTip : '${pl.name}\n${s.rundownPickTip}',
          excludeFromSemantics: true,
          child: Pressable(
            focusNode: _button,
            onPressed: choices.isEmpty ? null : () => _menu.isOpen ? _close() : _menu.open(),
            semanticLabel: choices.isEmpty ? s.noRundown : '${s.rundown}: $title. ${s.rundownPickTip}',
            builder: (context, st) => FocusRing(
              show: st.focused,
              child: Container(
                constraints: BoxConstraints(minHeight: t.height(MpHeight.controlLg)),
                padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1, vertical: MpSpace.s0),
                decoration: BoxDecoration(
                  color: st.pressed ? t.c.bgControlPress : st.hovered ? t.c.bgControlHover : t.c.bgRaised,
                  borderRadius: BorderRadius.circular(MpRadius.button),
                  border: Border.all(color: t.c.stroke),
                ),
                child: LayoutBuilder(builder: (context, box) {
                  final narrow = box.maxWidth < 132 * t.textScale;
                  final lines = MediaQuery.sizeOf(context).height < 400 * t.textScale ? 1 : 2;
                  final heading = Text(name, style: t.bodyStrong, maxLines: lines, overflow: TextOverflow.ellipsis);
                  final arrow = Padding(
                    padding: const EdgeInsets.only(left: MpSpace.s0),
                    child: MpIcon(MpIcons.chevron, color: t.c.text2),
                  );
                  final label = Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (narrow && choices.isNotEmpty) Row(children: [Expanded(child: heading), arrow]) else heading,
                      if (schedule.isNotEmpty)
                        Text(schedule, semanticsLabel: detail, style: t.caption, maxLines: lines, overflow: TextOverflow.ellipsis),
                    ],
                  );
                  return ExcludeSemantics(child: narrow || choices.isEmpty ? label : Row(children: [Expanded(child: label), arrow]));
                }),
              ),
            ),
          ),
        ),
      );
    });
  }
}
