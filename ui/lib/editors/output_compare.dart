part of 'look_editor.dart';

/// Compare the same cue, output, and background frame. Displaying a version
/// only requests renders. Opening it puts one reversible edit in the draft.
class _CompareLayouts extends StatefulWidget {
  const _CompareLayouts({
    required this.setup, required this.screens, required this.current, required this.original,
    required this.draft, required this.onSelect, required this.onBack, required this.pages,
    required this.history, required this.onRestore, required this.retry,
  });
  final SetupController setup;
  final List<ScreenInfo> screens;
  final ScreenInfo current;
  final RenderOutput original;
  final DisplayPreset draft;
  final Future<List<PresetVersion>>? history;
  final ValueChanged<String> onSelect;
  final VoidCallback onBack, retry;
  final ValueChanged<DisplayPreset>? onRestore;
  final Widget pages;

  @override
  State<_CompareLayouts> createState() => _CompareLayoutsState();
}

class _CompareLayoutsState extends State<_CompareLayouts> {
  int _version = 0;

  @override
  void didUpdateWidget(_CompareLayouts oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.history != widget.history) _version = 0;
  }

  ScreenDesign _design(RenderOutput sample) => sample.preset.look.screens
      .where((row) => row.screenId == widget.current.id).firstOrNull?.design ?? ScreenDesign();

  List<double> _margins(ScreenDesign design) => design.safeMargins.length == 4
      ? design.safeMargins : const [.05, .05, .05, .05];

  Widget _picture(String name, RenderOutput sample, ScreenDesign other) {
    final t = MpTheme.of(context), s = S.of(context);
    final screen = widget.current;
    final design = _design(sample);
    final margins = _margins(design);
    final previous = _margins(other);
    final drawGuide = !screen.stage && !listEquals(margins, previous);
    final edges = [s.edLeft, s.edTop, s.edRight, s.edBottom];
    final floor = design.minimumTextPercent;
    final changes = [
      if (drawGuide)
        for (final (i, value) in margins.indexed)
          if ((previous[i] - value).abs() > .0001) '${edges[i]} ${(value * 100).round()}%',
      if (!screen.stage && floor != other.minimumTextPercent)
        '${s.layoutMinPercent} ${floor == 0 ? '–' : '$floor%'}',
    ];
    final size = screen.width > 0 && screen.height > 0 ? Size(screen.width.toDouble(), screen.height.toDouble()) : audience;
    return DraftPicture(core: widget.setup.core, request: sample,
      builder: (context, frame, info, failed) {
        final issue = failed ? s.layoutFailed : info?.mediaMissing == true ? s.layoutMissing :
            info?.textTooLarge == true ? s.layoutTextLarge :
            info != null && info.missingFonts.isNotEmpty ? s.layoutFontMissing(info.missingFonts.first) :
            info != null && info.outsideSafePx > 0 ? s.edSafeWarn(info.outsideSafePx) : null;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Semantics(header: true, child: Text(name, style: t.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis)),
          const SizedBox(height: MpSpace.s1),
          Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(MpRadius.card),
            child: ColoredBox(color: t.c.bgBase, child: Center(
              child: info == null || frame == null
                ? failed ? Text(s.clipUnavailable, style: t.caption) : DraftWaiting(child: Text(s.outputLoading, style: t.caption))
                : CanvasFrame(size: size, safe: drawGuide, safeLabel: false,
                    margins: EdgeInsets.fromLTRB(margins[0], margins[1], margins[2], margins[3]),
                    child: Stack(fit: StackFit.expand, children: [if (screen.alpha) const Checker(), frame])),
            )))),
          if (changes.isNotEmpty) Padding(padding: const EdgeInsets.only(top: MpSpace.s1),
            child: Text(changes.join(' · '), style: t.caption.copyWith(color: t.c.text2), maxLines: 2,
                overflow: TextOverflow.ellipsis)),
          const SizedBox(height: MpSpace.s1),
          SizedBox(height: t.height(18), child: issue == null ? null : Semantics(liveRegion: true,
            child: MpTooltip(message: issue, onlyWhenClipped: true, excludeFromSemantics: true,
              child: Text(issue, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.caption.copyWith(color: t.c.warn))))),
        ]);
      });
  }

  Widget _display(BoxConstraints bounds, List<PresetVersion>? saved) {
    final t = MpTheme.of(context), s = S.of(context);
    final selected = saved?.elementAtOrNull(_version);
    final edited = widget.original.deepCopy()..preset = selected?.preset ?? widget.draft;
    if (edited.hasNextPreset() && edited.nextPreset.look.id == edited.preset.look.id) {
      edited.nextPreset.look = edited.preset.look;
    }
    final vertical = bounds.maxWidth < 720 && bounds.maxHeight > bounds.maxWidth * .78;
    final stamp = DateFormat('dd/MM/yyyy HH.mm.ss');
    String date(PresetVersion entry) {
      final utc = DateTime.fromMillisecondsSinceEpoch(entry.replacedMs.toInt(), isUtc: true);
      if (!entry.hasBoothOffsetMinutes()) return '${stamp.format(utc)} UTC';
      return stamp.format(utc.add(Duration(minutes: entry.boothOffsetMinutes)));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (selected != null && saved != null) ...[
        Row(mainAxisAlignment: saved.length > 1 ? MainAxisAlignment.spaceBetween : MainAxisAlignment.end, children: [
          if (saved.length > 1) ...[
            Flexible(flex: bounds.maxWidth >= 850 ? 1 : 2, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 360),
              child: ChoiceMenu<int>(label: s.layoutPrevious, selected: _version, values: [
                for (final (i, version) in saved.indexed) (i, '${i + 1} · ${s.layoutVersionLabel(date(version))}'),
              ], onSelect: (i) => setState(() => _version = i)))),
            const SizedBox(width: MpSpace.s2),
          ],
          if (bounds.maxWidth >= (saved.length == 1 ? 500 : 850)) ...[
            Expanded(flex: 2, child: Text(s.layoutHistoryHint, maxLines: 3, overflow: TextOverflow.ellipsis,
                style: t.caption.copyWith(color: t.c.text2))),
            const SizedBox(width: MpSpace.s3),
          ],
          MpButton(tooltip: s.openInEditorTip, label: s.layoutVersionDraft, kind: ButtonKind.primary, onPressed: widget.onRestore == null
              ? null : () => widget.onRestore!(selected.preset)),
        ]),
        const SizedBox(height: MpSpace.s2),
      ],
      Expanded(child: Flex(direction: vertical ? Axis.vertical : Axis.horizontal, children: [
        Expanded(child: _picture(s.layoutSavedView, widget.original, _design(edited))),
        const SizedBox(height: MpSpace.s3, width: MpSpace.s3),
        Expanded(child: _picture(selected == null ? s.edWithChanges : s.layoutVersionLabel(date(selected)), edited, _design(widget.original))),
      ])),
      const SizedBox(height: MpSpace.s2),
      widget.pages,
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context), s = S.of(context);
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): widget.onBack},
      child: LayoutBuilder(builder: (context, bounds) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Align(alignment: Alignment.centerLeft,
              child: MpButton(tooltip: s.closeCompareTip, icon: MpIcons.x, label: s.layoutEndCompare, autofocus: true,
                  kind: ButtonKind.quiet, onPressed: widget.onBack))),
            if (bounds.maxWidth > 700)
              Text(widget.history == null ? s.layoutCompareScreens : s.layoutPrevious,
                  style: t.subtitle, textAlign: TextAlign.center),
            Expanded(child: Align(alignment: Alignment.centerRight, child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 268),
              child: widget.screens.length == 1
                  ? MpTooltip(message: screenLabel(s, widget.current.name), onlyWhenClipped: true,
                      child: Text(screenLabel(s, widget.current.name), style: t.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis))
                  : ChoiceMenu<String>(label: s.outputDestinations, selected: widget.current.id, values: [
                      for (final screen in widget.screens) (screen.id, screenLabel(s, screen.name)),
                    ], onSelect: widget.onSelect),
            ))),
          ]),
          const SizedBox(height: MpSpace.s2),
          Expanded(child: widget.history == null ? _display(bounds, null) :
            FutureBuilder<List<PresetVersion>>(future: widget.history, builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.done && snapshot.data?.isNotEmpty == true) {
                return _display(bounds, snapshot.data);
              }
              return Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 380),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Semantics(liveRegion: true, child: Text(snapshot.hasError ? s.layoutReadFailed
                      : snapshot.hasData ? s.layoutEmptyHistory : s.outputLoading,
                      style: t.body, textAlign: TextAlign.center)),
                  if (snapshot.hasError) ...[
                    const SizedBox(height: MpSpace.s2),
                    MpButton(tooltip: s.tryAgainTip, icon: MpIcons.reset, label: s.editReflowRetry, onPressed: widget.retry),
                  ],
                ])));
            })),
        ]);
      }),
    );
  }
}
