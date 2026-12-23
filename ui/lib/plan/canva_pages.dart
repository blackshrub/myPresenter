part of 'import.dart';

String _videoMetadata(S s, CanvaMediaPage page) {
  final seconds = (page.millis / 1000).toStringAsFixed(1);
  final duration = s.mediaDuration(s.localeName.startsWith('id') ? seconds.replaceAll('.', ',') : seconds);
  return 'MP4 · $duration\n${page.audio ? s.canvaAudioTrack : s.canvaSilent}';
}

/// One large still and a bounded strip of nearby pages. Large designs only
/// decode the visible thumbnails. The arrow keys never leave the review.
class _CanvaPages extends StatelessWidget {
  const _CanvaPages({required this.pages, required this.thumbnails, required this.index,
    required this.select, required this.limit});

  final List<CanvaMediaPage> pages;
  final List<Uint8List> thumbnails;
  final int index;
  final ValueChanged<int>? select;
  final double limit;
  static const stripHeight = 52.0;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    Widget picture(int i, {bool small = false}) {
      final bytes = thumbnails[i];
      final fallback = Center(child: small ? MpIcon(MpIcons.image, color: t.c.text3) :
          Text(s.libraryPosterUnavailable, style: t.body, textAlign: TextAlign.center));
      if (bytes.isEmpty) return fallback;
      return Image.memory(bytes, fit: BoxFit.contain, excludeFromSemantics: true,
        errorBuilder: (_, _, _) => fallback);
    }

    Widget tile(int i, double width) {
      final active = index == i;
      final name = s.mediaPageCount(i + 1, pages.length);
      return SizedBox(width: width, child: MpTooltip(message: name, child: Pressable(
        selected: active, semanticLabel: pages[i].motion ? '$name · ${s.canvaVideo}' : name,
        onPressed: select == null ? null : () => select!(i),
        builder: (_, state) => FocusRing(show: state.focused, child: AnimatedContainer(
          duration: t.dur(MpMotion.durPress), curve: MpMotion.easeOut,
          padding: const EdgeInsets.all(MpSpace.sMinus1),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(MpRadius.control),
            border: Border.all(width: 2, color: active ? t.c.accent : state.hovered ? t.c.strokeStrong : t.c.stroke),
            color: t.c.bgBase,
          ),
          child: ExcludeSemantics(child: ClipRRect(borderRadius: BorderRadius.circular(4), child: Stack(
            fit: StackFit.expand, children: [
              picture(i, small: true),
              if (!active && !state.hovered) const ColoredBox(color: Color(0x38000000)),
              if (pages[i].motion) Positioned(right: 2, bottom: 2, child: DecoratedBox(
                decoration: BoxDecoration(color: t.c.bgBase, shape: BoxShape.circle),
                child: Padding(padding: const EdgeInsets.all(2), child: MpIcon(MpIcons.play, size: 13, color: t.c.text1)))),
            ],
          ))),
        )),
      )));
    }

    return LayoutBuilder(builder: (context, box) {
      final arrow = t.height(MpHeight.controlLg);
      final width = box.maxWidth;
      final available = width - 2 * (arrow + MpSpace.s1);
      final count = math.min(pages.length, ((available + MpSpace.s1) / 78).floor().clamp(1, 5));
      final first = (index - count ~/ 2).clamp(0, pages.length - count);
      final size = math.min(84.0, (available - (count - 1) * MpSpace.s1) / count);
      return Column(mainAxisSize: MainAxisSize.min, children: [
        ClipRRect(borderRadius: BorderRadius.circular(MpRadius.card),
          child: ColoredBox(color: t.c.bgBase, child: SizedBox(width: width, height: math.min(limit, width * 9 / 16),
            child: picture(index)))),
        if (pages.length > 1) ...[
          const SizedBox(height: MpSpace.s2),
          SizedBox(height: math.max(arrow, stripHeight), child: Row(children: [
            MpButton(icon: MpIcons.left, large: true, kind: ButtonKind.quiet, tooltip: s.canvaEarlierTip,
              onPressed: index == 0 || select == null ? null : () => select!(index - 1)),
            const Spacer(),
            if (size >= 40)
              for (int i = first; i < first + count; i++) ...[
                if (i > first) const SizedBox(width: MpSpace.s1),
                tile(i, size),
              ],
            const Spacer(),
            MpButton(icon: MpIcons.right, large: true, kind: ButtonKind.quiet, tooltip: s.canvaLaterTip,
              onPressed: index == pages.length - 1 || select == null ? null : () => select!(index + 1)),
          ])),
        ],
      ]);
    });
  }
}

class _CanvaFormat extends StatelessWidget {
  const _CanvaFormat({required this.label, required this.detail, required this.icon,
    required this.selected, required this.choose});
  final String label, detail;
  final MpIcons icon;
  final bool selected;
  final VoidCallback? choose;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final canChoose = choose != null;
    final active = selected && canChoose;
    Widget line(PressState state) => FocusRing(show: state.focused, radius: MpRadius.card,
      child: AnimatedContainer(
        duration: t.dur(MpMotion.durPress), curve: MpMotion.easeOut,
        padding: const EdgeInsets.all(MpSpace.s2),
        decoration: BoxDecoration(
          color: state.pressed ? t.c.bgControlPress : active ? t.c.accentTint :
            state.hovered ? t.c.bgControlHover : t.c.bgPanel,
          borderRadius: BorderRadius.circular(MpRadius.card),
          border: Border.all(color: active ? t.c.accent : state.hovered ? t.c.strokeStrong : t.c.stroke),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 2),
            child: MpIcon(icon, size: 18, color: active ? t.c.accent : t.c.text2)),
          const SizedBox(width: MpSpace.s2),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: t.bodyStrong),
            const SizedBox(height: MpSpace.s0),
            Text(detail, style: t.caption.copyWith(color: active ? t.c.text2 : t.c.text3)),
          ])),
          if (canChoose) ...[
            const SizedBox(width: MpSpace.s1),
            Container(width: 18, height: 18, decoration: BoxDecoration(shape: BoxShape.circle,
              color: active ? t.c.accent : null, border: Border.all(color: active ? t.c.accent : t.c.strokeStrong)),
              child: active ? MpIcon(MpIcons.check, color: t.c.onAccent, size: 13) : null),
          ],
        ]),
      ));
    if (!canChoose) return line(const PressState());
    return Pressable(onPressed: choose, selected: selected, builder: (_, state) => line(state));
  }
}
