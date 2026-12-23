import 'dart:async';

import 'package:flutter/widgets.dart';
import '../api/pb/api.pb.dart' show Correction, LyricSectionRename, LyricSplit, Presentation, Slide, SongProposal;
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../show/keys.dart';
import '../show/playlist_pane.dart' show MpActionMenu;
import '../state/slides.dart' show SlideRef, groupsInOrder, sectionTitle;

String? lyricConnectionMessage(S s, String message) => switch (message) {
  'The lyric checker is busy. Try again.' => s.lyricCheckerBusy,
  'Lyric rules are unavailable. Try again.' || 'Lyric rules are still loading.' => s.lyricRulesUnavailable,
  'Internet connection unavailable. Reconnect and try again.' => s.lyricInternetUnavailable,
  'The online lyric service is unavailable. Try again.' => s.lyricReferenceUnavailable,
  _ => null,
};

enum LyricScope {
  all(wording: true, screens: true),
  wordingOnly(wording: true),
  slideBreaks(screens: true);

  const LyricScope({this.wording = false, this.screens = false});
  final bool wording, screens;

  String activity(S s) => switch (this) {
    LyricScope.all => s.lyricReviewAllBusy,
    LyricScope.wordingOnly => s.lyricReviewWordsBusy,
    LyricScope.slideBreaks => s.lyricReviewBreaksBusy,
  };
}

/// One click reviews everything. The disclosure limits the review to a single task.
class RefineButton extends StatelessWidget {
  const RefineButton({super.key, required this.choose});
  final ValueChanged<LyricScope>? choose;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: t.c.bgControl,
        borderRadius: BorderRadius.circular(MpRadius.control),
        border: Border.all(color: choose == null ? t.c.strokeSubtle : t.c.strokeStrong),
      ),
      child: Padding(
        padding: const EdgeInsets.all(1),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Flexible(child: MpButton(
            label: s.lyricCheck, tooltip: s.refineTip, icon: MpIcons.sparkle,
            iconColor: t.c.accent, kind: ButtonKind.ghost, strong: true,
            onPressed: choose == null ? null : () => choose!(LyricScope.all),
          )),
          Container(height: t.height(18), width: 1, color: t.c.selectStroke.withValues(alpha: .58)),
          MpActionMenu(
            icon: MpIcons.chevron, label: s.lyricOptions,
            trigger: (focus, toggle) => MpButton(
              icon: MpIcons.chevron, tooltip: s.lyricOptionsTip, focusNode: focus,
              kind: ButtonKind.ghost, onPressed: choose == null ? null : toggle,
            ),
            items: (close) => [
              LyricScopeMenu(choose: (scope) {
                close();
                choose?.call(scope);
              }),
            ],
          ),
        ]),
      ),
    );
  }
}

class LyricScopeMenu extends StatelessWidget {
  const LyricScopeMenu({super.key, required this.choose});
  final ValueChanged<LyricScope> choose;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    return SizedBox(
      width: 344,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (scope, label, hint, icon) in [
          (LyricScope.wordingOnly, s.lyricScopeWords, s.lyricScopeWordsHint, MpIcons.text),
          (LyricScope.slideBreaks, s.lyricScopeSlides, s.lyricScopeSlidesHint, MpIcons.layers),
        ])
          Pressable(
            autofocus: scope == LyricScope.wordingOnly,
            onPressed: () => choose(scope),
            builder: (context, state) => FocusRing(show: state.focused, child: Container(
              padding: const EdgeInsets.symmetric(vertical: MpSpace.s2, horizontal: MpSpace.s3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(MpRadius.control),
                color: state.pressed ? t.c.bgControlPress : state.hovered ? t.c.bgControlHover : null,
              ),
              child: Row(children: [
                MpIcon(icon, color: t.c.text2, size: 18),
                const SizedBox(width: MpSpace.s3),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label, style: t.bodyStrong),
                  const SizedBox(height: MpSpace.s0),
                  Text(hint, style: t.caption.copyWith(color: t.c.text3)),
                ])),
              ]),
            )),
          ),
      ]),
    );
  }
}

/// Announce a real operation, never an estimated percentage. Only the small arc repaints per frame.
class LyricProgress extends StatefulWidget {
  const LyricProgress({super.key, required this.activity, this.detail, this.cancel});
  final String activity;
  final String? detail;
  final VoidCallback? cancel;

  @override
  State<LyricProgress> createState() => _LyricProgressState();
}

class _LyricProgressState extends State<LyricProgress> {
  late final Timer _clock;
  int _seconds = 0;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 1), (timer) => setState(() => _seconds = timer.tick));
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final cancel = widget.cancel;
    return LayoutBuilder(builder: (context, box) {
      final compact = box.maxWidth / t.textScale < 420;
      return MpArrive(child: Row(children: [
        MpActivity(color: t.c.accent, size: 18),
        const SizedBox(width: MpSpace.s2),
        Expanded(child: Semantics(liveRegion: true, child: Column(
          mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.activity, style: t.bodyStrong),
            if (widget.detail case final detail?) Text(detail, style: t.caption),
          ],
        ))),
        if (_seconds > 0) ...[
          const SizedBox(width: MpSpace.s2),
          ExcludeSemantics(child: Text(s.lyricReviewElapsed(_seconds),
            style: t.caption.copyWith(color: t.c.text3, fontFeatures: const [FontFeature.tabularFigures()]))),
        ],
        if (cancel != null) ...[
          const SizedBox(width: MpSpace.s2),
          MpButton(label: compact ? null : s.lyricReviewCancel, icon: compact ? MpIcons.x : null,
            tooltip: s.lyricReviewCancelTip, kind: ButtonKind.quiet, onPressed: cancel),
        ],
      ]));
    });
  }
}

/// One pending choice at a time, in the same position on a new or saved song.
/// A repeated review keeps the source text visible next to its slides.
class LyricDecisions extends StatefulWidget {
  const LyricDecisions({
    super.key, required this.song, required this.changes, required this.fit,
    required this.focus, required this.decide, required this.close,
    this.busy = false, this.live = false, this.canSaveBreaksLive = false, this.word, this.reference,
  });

  final Presentation song;
  final List<Object> changes;
  final SongProposal? fit;
  final Correction? word;
  final String? reference;
  final bool live, busy, canSaveBreaksLive;
  final ValueChanged<Object> focus;
  final void Function(Object change, bool apply) decide;
  final VoidCallback close;

  @override
  State<LyricDecisions> createState() => _LyricDecisionsState();
}

class _LyricDecisionsState extends State<LyricDecisions> {
  int _index = 0;
  Object? _pending;
  int get _current => _index.clamp(0, widget.changes.length - 1);

  @override
  void initState() {
    super.initState();
    _reveal();
  }

  @override
  void didUpdateWidget(LyricDecisions oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.changes.isEmpty) return;
    final previous = _pending;
    if (previous != null && !widget.changes.contains(previous)) {
      _pending = null;
      _index = _current;
      _reveal();
    } else if (widget.word != null && oldWidget.word != widget.word) {
      final at = widget.changes.indexOf(widget.word!);
      if (at >= 0) _index = at;
    } else if (oldWidget.changes.length > widget.changes.length && !widget.busy) {
      _reveal();
    }
  }

  void _reveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.changes.isNotEmpty && !widget.busy) {
        widget.focus(widget.changes[_current]);
      }
    });
  }

  void _move(int direction) {
    setState(() => _index = (_current + direction) % widget.changes.length);
    _reveal();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.changes.isEmpty) return const SizedBox.shrink();
    final s = S.of(context);
    final t = MpTheme.of(context);
    final current = widget.changes[_current];
    final split = current is LyricSplit;
    // The checker counts occurrences in the song, not overrides on a
    // particular card. Explain its suggestion without changing any lyrics.
    final rename = current is LyricSectionRename ? current : null;
    final group = rename == null ? null : widget.song.groups.where((g) => g.id == rename.groupId).firstOrNull;
    final occurrences = group == null ? 0 : groupsInOrder(widget.song).where((g) => g.id == group.id).length;
    final excerpt = group?.slides.map((slide) => SlideRef(0, slide, group).text.trim())
        .where((text) => text.isNotEmpty).firstOrNull?.split('\n').first;
    final (label, icon, before, after) = switch (current) {
      Correction c => (s.lyricScopeWords, MpIcons.text, c.before, c.after),
      LyricSectionRename r => (
        r.after == 'Chorus' && occurrences > 1 ? s.lyricChorusReason(occurrences) : s.lyricRename(r.after),
        MpIcons.list, group == null ? r.before : sectionTitle(s, widget.song, group), r.after,
      ),
      LyricSplit x => (s.lyricScopeSlides, MpIcons.layers, s.editFitSavedCount(x.offsets.length), ''),
      _ => throw StateError('Unknown lyric suggestion'),
    };
    final checkOnly = current is Correction && before == after;
    final blocked = split && widget.live && !widget.canSaveBreaksLive;
    final note = blocked ? s.editFitSavedOnAir : widget.reference ?? (split && widget.live ? s.lyricSplitLive : null);
    final fragments = current is LyricSplit && widget.fit != null ? splitPreview(current, widget.fit!) : const <Slide>[];
    void decide(bool apply) {
      _pending = current;
      widget.decide(current, apply);
    }
    final count = widget.changes.length;
    final canAccept = !widget.busy && !blocked && (!split || fragments.length > 1);
    final accept = split ? s.editFitSavedApply : s.editAccept;
    final keep = rename != null ? s.lyricKeepLabelTip : split ? s.lyricReviewIgnore : s.editKeepTyped;
    return Container(
      decoration: BoxDecoration(
        color: t.c.bgRaised,
        borderRadius: BorderRadius.circular(MpRadius.control),
        border: Border.all(color: t.c.stroke),
      ),
      padding: const EdgeInsets.fromLTRB(MpSpace.s2, MpSpace.s0, MpSpace.s1, MpSpace.s1),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          MpIcon(icon, size: 16, color: t.c.accent),
          const SizedBox(width: MpSpace.s1),
          Expanded(child: Semantics(liveRegion: true, child: Text(label, style: t.bodyStrong))),
          if (count > 1) ...[
            MpButton(icon: MpIcons.arrowLeft, kind: ButtonKind.ghost, tooltip: s.lyricReviewPrevTip,
              onPressed: widget.busy ? null : () => _move(-1)),
            Text('${_current + 1} / $count', style: t.caption.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
            MpButton(icon: MpIcons.arrowRight, kind: ButtonKind.ghost, tooltip: s.lyricReviewNextTip,
              onPressed: widget.busy ? null : () => _move(1)),
          ],
          MpButton(icon: MpIcons.x, kind: ButtonKind.ghost, tooltip: s.lyricSuggestionsCloseTip,
            onPressed: widget.busy ? null : widget.close),
        ]),
        if (excerpt != null)
          MpTooltip(message: excerpt, onlyWhenClipped: true, child: Text('“$excerpt”',
            style: t.body.copyWith(color: t.c.text2), maxLines: 1, overflow: TextOverflow.ellipsis)),
        const SizedBox(height: MpSpace.s1),
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Expanded(child: checkOnly || split
              ? Text(checkOnly ? s.planFindSpellingUnsure(before) : before, style: t.body)
              : Semantics(liveRegion: true, label: s.editChange(before, after), excludeSemantics: true, child: Wrap(
                  spacing: MpSpace.s1, runSpacing: MpSpace.s0, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    Text(before, style: t.body.copyWith(color: t.c.text2)),
                    MpIcon(MpIcons.arrowRight, color: t.c.text3, size: 16),
                    Text(after, style: t.bodyStrong.copyWith(color: t.c.accent)),
                  ],
                ))),
          const SizedBox(width: MpSpace.s1),
          MpButton(label: s.lyricKeep, tooltip: keep, kind: ButtonKind.ghost,
            onPressed: widget.busy ? null : () => decide(false)),
          if (!checkOnly) ...[
            const SizedBox(width: MpSpace.s1),
            MpButton(icon: MpIcons.check, label: accept, tooltip: rename == null ? accept : s.lyricAcceptLabelTip(after), kind: ButtonKind.quiet,
              keys: current is Correction && widget.word == current ? keyName(Keys.acceptSuggestion) : null,
              onPressed: canAccept ? () => decide(true) : null),
          ],
        ]),
        if (fragments.isNotEmpty)
          Padding(padding: const EdgeInsets.only(top: MpSpace.s2), child: Wrap(
            spacing: MpSpace.s1, runSpacing: MpSpace.s1, children: [
              for (final (i, slide) in fragments.indexed)
                DecoratedBox(
                  decoration: BoxDecoration(color: t.c.bgPanel, borderRadius: BorderRadius.circular(MpRadius.control)),
                  child: Padding(padding: const EdgeInsets.all(MpSpace.s1), child: Text(
                    '${i + 1}   ${slide.elements.where((e) => e.hasText()).map((e) => e.text.text).join('\n')}',
                    style: t.caption.copyWith(color: t.c.text1),
                  )),
                ),
            ],
          )),
        if (note != null)
          Padding(padding: const EdgeInsets.only(top: MpSpace.s1), child: Text(
            note,
            style: t.caption.copyWith(color: blocked ? t.c.warn : t.c.text3),
          )),
      ]),
    );
  }
}

/// The first fragment retains the source slide ID. The following fragments get new IDs.
List<Slide> splitPreview(LyricSplit split, SongProposal preview) {
  for (final group in preview.presentation.groups) {
    final index = group.slides.indexWhere((slide) => slide.id == split.slideId);
    if (index >= 0) return group.slides.skip(index).take(split.offsets.length + 1).toList();
  }
  return const [];
}
