import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;

import '../api/pb/api.pb.dart' hide Align;
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../settings/fields.dart' show ChoiceMenu;
import '../settings/setup.dart';
import '../show/media_preview.dart';
import '../show/output_status.dart' show liveOutputName;
import '../state/slides.dart';
import 'canvas.dart' show CanvasFrame;
import 'draw.dart' show Checker, LyricSample;
import 'look_editor.dart' show songPreviewPlan, slideBefore, withCardBackground, audience, screenLayers, OutputOverview, OutputCue, slideOutput, ownLayout, speakerPosition, previewsCountdown, presetLabel;
import 'output_picture.dart';
import 'fields.dart' show SlidePager, slidePosition;

/// Open the layout for this card only, from either preview of the same output.
class CardLayoutLink extends StatelessWidget {
  const CardLayoutLink({super.key, required this.screen, required this.onOpen, required this.child});
  final String screen;
  final VoidCallback? onOpen;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (onOpen == null) return child;
    final t = MpTheme.of(context);
    final action = S.of(context).layoutOpen;
    return MpTooltipBoundary(child: MpTooltip(message: action,
      child: Pressable(onPressed: onOpen, semanticLabel: '$action · $screen',
        builder: (context, st) => FocusRing(show: st.focused, child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(MpRadius.control),
            border: Border.all(color: st.pressed ? t.c.text1 : st.hovered ? t.c.selectStroke : t.c.stroke)),
          child: child,
        )),
      ),
    ));
  }
}

/// A card in Edit and the verse picker show the same output from the booth.
/// Changes of screen and slide are local selections. They never send a Live cue.
class OutputPreview extends StatefulWidget {
  const OutputPreview({super.key, required this.setup, required this.order, required this.start,
    required this.screen, required this.look, required this.stage, required this.background,
    required this.segment, required this.open, required this.onSelect, this.media, this.expanded = false, this.upcoming, this.title,
    this.content, this.imageOnly = false, this.quiet = false, this.showEditButton = true, this.pageLabel});
  final (Presentation, PresentationItem)? content;
  final bool imageOnly, showEditButton;
  /// Where the text is not what someone is choosing: its font and its size are reported in the editor.
  final bool quiet;
  final SetupController setup;
  final List<SlideRef> order;
  final int start;
  final String? screen;
  final LookInfo? look;
  final StageLayoutInfo? stage;
  final String background;
  final SegmentMedia? segment;
  final MediaItem? media;
  final bool expanded;
  final OutputCue? upcoming;
  final String? title;
  /// Hosts with their own transport can pass the position of a single draft.
  final String? pageLabel;
  final void Function(String screen, int page)? open;
  final void Function(String screen, int page) onSelect;

  @override
  State<OutputPreview> createState() => OutputPreviewState();
}

class OutputPreviewState extends State<OutputPreview> {
  late int _page = widget.start;
  int _retry = 0;
  bool _overview = false;
  final _toggle = FocusNode(debugLabel: 'Compare screens');

  @override
  void dispose() {
    _toggle.dispose();
    super.dispose();
  }

  void _toggleOverview() {
    setState(() => _overview = !_overview);
    _toggle.requestFocus();
  }

  late String? _screen = widget.screen;

  @override
  void didUpdateWidget(OutputPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.start != oldWidget.start) _page = widget.start;
    if (widget.screen != oldWidget.screen) _screen = widget.screen;
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final screens = widget.setup.show.lib.value.contentScreens;
    final screen = screens.where((x) => x.id == _screen).firstOrNull ?? screens.firstOrNull;
    if (screen == null || widget.order.isEmpty) return const SizedBox.shrink();
    final index = _page.clamp(0, widget.order.length - 1);
    void select(String id, int page) {
      setState(() { _page = page; _screen = id; });
      widget.onSelect(id, page);
    }
    final ref = widget.order[index];
    final sample = ref.forScreen(screen);
    final content = widget.content;
    final output = content == null ? null : slideOutput(widget.setup, content.$1, content.$2, sample.slide, screen.id);
    final look = output == null ? widget.look : output.look;
    final row = look?.screens.where((r) => r.screenId == screen.id).firstOrNull;
    final background = widget.background.isNotEmpty ? widget.background : widget.segment?.backgroundPath.isNotEmpty == true ? null :
        sample.slide.actions.where((a) => a.hasMedia() && !a.media.foreground).lastOrNull?.media.path;
    final following = widget.order.skip(index + 1).where((ref) => ref.enabled).firstOrNull;
    final cue = following == null ? widget.upcoming : null;
    final plan = songPreviewPlan(widget.setup, content?.$1.library, widget.order, index);
    final request = RenderOutput(
      plan: plan, screenId: screen.id, title: plan == null ? widget.title : content!.$1.name,
      previous: plan == null ? null : slideBefore(widget.setup, widget.order, index)?.forScreen(screen).slide,
      slide: withCardBackground(sample.slide, widget.background), section: sample.group.name,
      speakerPosition: widget.setup.core.protocolMinor >= 56 ? speakerPosition(widget.order, index, s,
        deck: content?.$1.library == 'PPT') : null,
      nextTitle: widget.upcoming?.title,
      nextSection: following?.group.name ?? cue?.section, playback: widget.media?.playback,
      next: following?.forScreen(screen).slide ?? cue?.slide, nextPlayback: cue?.playback,
      nextPreset: cue == null ? null : DisplayPreset(look:cue.look), width: widget.expanded ? 1120 : 720,
      preset: DisplayPreset(look: look, stage: output?.stage ?? widget.stage), backgroundPath: background, segment: widget.segment,
    );
    final choose = widget.open == null ? null : () => widget.open!(screen.id, index);
    final count = widget.order.length;
    final reading = ref.reading;
    final step = ref.deckPosition?.step;
    final pageName = widget.pageLabel ?? (reading == null ? slidePosition(s, widget.order, index, count, compact: false)
        : s.readingPosition(reading.page, reading.part, ref.group.slides.length));
    final compare = widget.expanded && screens.length > 1;
    String displayName(ScreenInfo screen) => liveOutputName(s, screen);
    final outputs = [for (final screen in screens) (screen.id, displayName(screen))];
    final layout = request.preset.stage.name;
    final screenName = !widget.expanded && screen.stage && layout.isNotEmpty && layout != look?.name &&
        !ownLayout(content?.$2)
        ? '${displayName(screen)} · ${presetLabel(s, layout)}' : displayName(screen);
    final name = '$screenName · $pageName';
    final picker = LayoutBuilder(builder: (context, bounds) {
      if (screens.length == 1) return Text(screenName, style: t.label, overflow: TextOverflow.ellipsis);
      final tabs = widget.expanded && bounds.maxWidth > (t.height(72) + 24) * outputs.length &&
          outputs.every((x) => x.$2.length * t.height(8) + 24 < bounds.maxWidth / outputs.length);
      return tabs
          ? Segmented<String>(values: outputs, selected: screen.id, onSelect: (v) => select(v, index))
          : ChoiceMenu<String>(label: s.scrScreen, selected: screen.id, values: outputs, selectedLabel: screenName,
              icon: MpIcons.monitor, onSelect: (v) => select(v, index));
    });
    final paging = SlidePager(order: widget.order, count: count, index: index, compact: !widget.expanded,
      label: widget.expanded ? pageName : reading == null ? null : '${reading.page}.${reading.part}', select: (i) => select(screen.id, i));
    final timerPreview = previewsCountdown(request, screen, row);
    final page = sample.slide.hasSourceText() ? sample.pageImage : null;
    final image = DraftPicture(key: ValueKey(_retry), core: widget.setup.core, request: request, editingSlide: widget.imageOnly,
        waiting: DraftWaiting(child: Center(child: Text(s.outputLoading, style: t.caption, textAlign: TextAlign.center))),
        builder: (context, frame, info, failed) {
      final notice = failed ? s.layoutFailed : info?.mediaMissing == true ? s.layoutMissing :
          widget.quiet ? null : info?.textTooLarge == true ? s.layoutTextLarge :
          info != null && info.missingFonts.isNotEmpty ? s.layoutFontMissing(info.missingFonts.first) :
          info != null && info.outsideSafePx > 0 ? s.edSafeWarn(info.outsideSafePx) : null;
      final aspect = screen.width > 0 && screen.height > 0 ? screen.width / screen.height : 16 / 9;
      final picture = ClipRRect(
        borderRadius: BorderRadius.circular(widget.expanded ? 0 : MpRadius.control),
        child: ColoredBox(
          color: t.c.bgMat,
          child: Stack(fit: StackFit.expand, children: [
            if (screen.alpha) const Checker(),
            if (frame != null) frame
            else if (widget.media case final media? when !screen.stage)
              MediaPreview(core: widget.setup.core, path: media.path, at: media.playback.startMs,
                fill: media.playback.fill, label: media.name)
            else if (failed && page != null && !screen.stage && row?.foreground != false &&
                row?.design.pictureLayers.hidden.contains(0) != true)
              MediaPreview(core: widget.setup.core, path: page, fill: false, label: pageName, retry: false)
            else if (!screen.stage && sample.slide.hasLyricLanguages() && row?.foreground != false && (failed || row == null))
              LyricSample(ref: sample, design: row?.design)
            else if (failed && page == null && sample.text.trim().isNotEmpty && row?.foreground != false)
              Center(child: Text(sample.text, maxLines: 4, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: t.tile))
            else if (failed)
              Center(child: Text(s.inspectorPreviewUnavailable, style: t.caption))
            else if (look != null && row != null && !screen.stage)
              CanvasFrame(size: audience, child: Stack(children: screenLayers(look, row, sample.slide, standIn: false)))
            else Center(child: Text(sample.text, maxLines: 5, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: t.tile)),
          ]),
        ),
      );
      final framed = Center(
        heightFactor: widget.expanded ? null : 1,
        child: AspectRatio(
          aspectRatio: aspect,
          child: choose == null
              ? Semantics(label: '${s.outputExampleOnly} $name. ${sample.text}', image: true, excludeSemantics: true, child: picture)
              : CardLayoutLink(screen: name, onOpen: choose, child: picture),
        ),
      );
      final warning = notice == null ? null : Expanded(child: Semantics(liveRegion: true,
        child: MpTooltip(message: notice, onlyWhenClipped: true, child: Text(notice,
          style: t.caption.copyWith(color: t.c.warn), maxLines: 2, overflow: TextOverflow.ellipsis))));
      final retry = notice == null || page == null || !failed && info?.mediaMissing != true ? null :
          MpButton(icon: MpIcons.reset, tooltip: s.clipRetryTip, kind: ButtonKind.quiet, onPressed: () => setState(() => _retry++));
      final preview = Column(mainAxisSize: widget.imageOnly ? MainAxisSize.min : MainAxisSize.max,
        crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (widget.imageOnly && !widget.expanded) Flexible(child: framed) else Expanded(child: framed),
        if (notice != null && (widget.expanded || widget.imageOnly))
          Padding(padding: const EdgeInsets.only(top: MpSpace.s1), child: Row(children: [warning!, ?retry])),
      ]);
      if (widget.expanded || widget.imageOnly) return preview;
      // The booth renders after this appears. Keep the pager and the settings below in place, also with
      // a warning, which takes the line of the section name, or on a screen of another shape.
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        LayoutBuilder(builder: (context, box) => SizedBox(
          height: math.min(box.maxWidth * 9 / 16, math.max(136, MediaQuery.sizeOf(context).height * .26)), child: preview)),
        const SizedBox(height: MpSpace.s0),
        SizedBox(height: t.twoLines(MpHeight.control), child: Row(children: [
          warning ?? Expanded(child: Text(timerPreview ? s.segStartView : reading != null ? pageName : step != null ? '${s.deckStepName} $step' :
              sample.sectionLabel.isNotEmpty ? sample.sectionLabel : sample.text.split('\n').first.trim(), maxLines: 1,
            overflow: TextOverflow.ellipsis, style: t.caption.copyWith(color: t.c.text2))),
          ?retry,
          if (count > 1) paging,
        ])),
      ]);
    });
    if (widget.imageOnly) {
      if (!timerPreview) return image;
      return Column(mainAxisSize: MainAxisSize.min, children: [
        Flexible(child: image),
        Text(s.segStartView, style: t.caption),
      ]);
    }
    final showLayout = choose != null && widget.showEditButton;
    final editLayout = MpButton(
      icon: MpIcons.pencil, label: widget.expanded ? null : s.layoutEditCard,
      tooltip: s.editCardLayoutTip, semanticLabel: s.layoutOpen, kind: ButtonKind.ghost, onPressed: choose,
    );
    final preview = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (!widget.expanded) ...[
        // The output and its layout are one choice. Navigate the content under the picture.
        LayoutBuilder(builder: (context, bounds) {
          if (showLayout && bounds.maxWidth < 300 * t.textScale) {
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [picker, editLayout]);
          }
          return Row(children: [
            Expanded(child: picker),
            if (showLayout) ...[const SizedBox(width: MpSpace.s1), editLayout],
          ]);
        }),
        const SizedBox(height: MpSpace.s1),
        image,
      ] else Row(children: [
        if (compare) ...[
          MpButton(icon: MpIcons.grid, tooltip: s.compareScreensTip, focusNode: _toggle,
            selected: _overview, kind: ButtonKind.quiet, onPressed: _toggleOverview),
          const SizedBox(width: MpSpace.s1),
        ],
        Expanded(child: compare && _overview
            ? Text(s.outputOverview, style: t.label, overflow: TextOverflow.ellipsis) : picker),
        if (count > 1) ...[const SizedBox(width: MpSpace.s1), paging],
        if (showLayout) editLayout,
      ]),
      const SizedBox(height: MpSpace.s1),
      if (compare && _overview)
        Expanded(child: OutputOverview(setup: widget.setup, screens: screens, request: request, current: ref, following: following,
          choose: (id) { select(id, index); _toggleOverview(); }))
      else if (widget.expanded) Expanded(child: image),
      if (widget.expanded && !_overview && timerPreview)
        Text(s.segStartView, style: t.caption.copyWith(color: t.c.text2), textAlign: TextAlign.center),
    ]);
    return CallbackShortcuts(bindings: {if (compare && _overview) const SingleActivator(LogicalKeyboardKey.escape): _toggleOverview},
      child: preview);
  }
}
