part of 'look_editor.dart';

/// Sweep the left edges where a box can fit. Shrink only a single-line timer,
/// never the text or notes that the speaker is already reading.
Rect? _freeStrip(Rect safe, Size size, List<Rect> occupied, {required bool timer}) {
  final pad = safe.shortestSide * .005;
  final obstacles = occupied.where(safe.overlaps).map((r) => r.inflate(pad)).toList()
    ..sort((a, b) => a.top.compareTo(b.top));
  final right = safe.right - size.width;
  final starts = <double>{right, safe.left, for (final r in obstacles) r.right, for (final r in obstacles) r.left - size.width};
  Rect? best;
  for (final x in starts) {
    if (x < safe.left || x > right) continue;
    var y = safe.top;
    for (var i = 0; i <= obstacles.length; i++) {
      final obstacle = obstacles.elementAtOrNull(i);
      if (obstacle != null && (obstacle.left >= x + size.width || obstacle.right <= x || obstacle.bottom <= y)) continue;
      final space = (obstacle?.top ?? safe.bottom) - y;
      if (space >= size.height) return Rect.fromLTWH(x, y, size.width, size.height);
      if (timer && space >= size.height / 3 && space > (best?.height ?? 0)) {
        best = Rect.fromLTWH(x, y, size.width, space);
      }
      if (obstacle == null || obstacle.bottom >= safe.bottom) break;
      y = obstacle.bottom;
    }
  }
  return best;
}

StageElementInfo? _textOverlap(StageLayoutInfo layout, int index) {
  final layer = layout.elements[index];
  if (!layer.element.hasText()) return null;
  final a = rectOf(layer.rect);
  for (final (i, other) in layout.elements.indexed) {
    if (index == i || !other.element.hasText() || layout.layers.hidden.contains(i)) continue;
    final b = rectOf(other.rect);
    final shared = a.intersect(b);
    if (!shared.isEmpty && shared.width * shared.height > .1 * math.min(a.width * a.height, b.width * b.height)) {
      return other;
    }
  }
  return null;
}

/// A Stage layout has one base for existing installations. Editing a monitor in
/// a multi-monitor booth leaves every other monitor on its previous layout.
StageLayoutInfo _stageFor(StageLayoutInfo base, String screenId) {
  final own = base.screens.where((x) => x.screenId == screenId).firstOrNull;
  return StageLayoutInfo(
    id: base.id, name: base.name, size: base.size,
    speakerMonitor: own?.speakerMonitor ?? (base.hasSpeakerMonitor() ? base.speakerMonitor : null),
    background: own?.background ?? base.background,
    elements: own?.elements ?? base.elements,
    layers: own == null ? base.hasLayers() ? base.layers : null : own.hasLayers() ? own.layers : null,
  );
}

void _putStage(StageLayoutInfo base, StageLayoutInfo edited, String screenId, bool separate) {
  final previous = base.screens.indexWhere((x) => x.screenId == screenId);
  if (separate || previous >= 0) {
    final variant = StageVariant(
      screenId: screenId, speakerMonitor: edited.speakerMonitor, background: edited.background, elements: edited.elements,
      layers: edited.hasLayers() ? edited.layers : null,
    );
    if (previous >= 0) {
      base.screens[previous] = variant;
    } else {
      base.screens.add(variant);
    }
  } else {
    if (edited.hasSpeakerMonitor()) { base.speakerMonitor = edited.speakerMonitor; } else { base.clearSpeakerMonitor(); }
    base.background..clear()..addAll(edited.background);
    base.elements..clear()..addAll(edited.elements);
    if (edited.hasLayers()) {
      base.layers = edited.layers;
    } else {
      base.clearLayers();
    }
  }
}

/// Keep visibility and position locks attached to the same element after a
/// reorder or deletion. Index zero is the back of the composition.
void _moveFlags(LayerSettings layers, int from, int? to) {
  for (final list in [layers.hidden, layers.locked]) {
    final changed = <int>[];
    for (final i in list) {
      if (i == from) {
        if (to != null) changed.add(to);
      } else if (i > from && (to == null || i <= to)) {
        changed.add(i - 1);
      } else if (to != null && i < from && i >= to) {
        changed.add(i + 1);
      } else {
        changed.add(i);
      }
    }
    list..clear()..addAll(changed..sort());
  }
}

enum _StagePattern {
  pair, notes, pictures, song, host, timer, mirror;

  String label(S s, {required bool confidence}) => switch (this) {
    song when confidence => s.confidenceLeader,
    pair => s.outputStagePair, notes => s.outputStageNotes,
    pictures => s.outputStagePreview, song => s.outputStageSong,
    host => s.confidenceHost, timer => s.outputStageTime, mirror => s.outputStageMirror,
  };

  /// Text values stay linked to the on-air slide. The editor uses the same
  /// positions for its small diagrams and for the layout it saves.
  List<StageElementInfo> elements(Size size, String output, {bool confidence = false}) {
    final w = size.width, h = size.height;
    const white = [1.0,1.0,1.0,1.0], blue = [.52,.79,1.0,1.0], amber = [1.0,.79,.39,1.0];
    StageElementInfo box(StageLink link, double x, double y, double width, double height, double font,
        {List<double> color = white, pb.Align align = pb.Align.ALIGN_CENTER}) {
      final rect = [x*w, y*h, width*w, height*h];
      return StageElementInfo(rect: rect, link: link,
        element: font == 0 ? null : Element(text: TextBox(
          rect: rect, font: 'Noto Sans', size: font * h / 1080, bold: true, color: color,
          align: align, valign: VAlign.V_ALIGN_MIDDLE,
        )),
      );
    }
    StageLink text({bool next = false, bool notes = false}) =>
        StageLink(slideText: SlideTextLink(next: next, notes: notes));
    final now = StageLink(clock: Empty());
    final clock = box(now, .735, .025, .23, .084, 63, align: pb.Align.ALIGN_RIGHT);
    final title = box(StageLink(title: Empty()), .035, .025, .66, .084, 54, color: blue, align: pb.Align.ALIGN_LEFT);
    final live = StageLink(outputScreen: output);
    return switch (this) {
      pair => [
        title, clock,
        box(text(), .04, .145, .92, .455, 94),
        box(text(next: true), .04, .64, .92, .32, 68, color: blue),
      ],
      notes => [
        title, clock,
        box(text(), .04, .14, .92, .46, 89, align: pb.Align.ALIGN_LEFT),
        box(text(notes: true), .04, .66, .92, .29, 57, align: pb.Align.ALIGN_LEFT, color: amber),
      ],
      pictures => [
        title, clock,
        box(live, .035, .14, .59, .59, 0),
        box(StageLink(slideImage: true), .65, .14, .315, .315, 0),
        if (confidence) ...[
          box(StageLink(countdown: Empty()), .65, .477, .315, .126, 94, color: amber),
          box(StageLink(videoRemaining: Empty()), .65, .626, .315, .092, 66, color: blue),
        ] else box(StageLink(videoRemaining: Empty()), .65, .495, .315, .15, 90, color: blue),
        box(text(notes: true), .035, .765, .93, .20, 51, align: pb.Align.ALIGN_LEFT, color: amber),
      ],
      song => [
        box(StageLink(section: false), .04, .036, .65, .092, 56, color: amber, align: pb.Align.ALIGN_LEFT),
        clock,
        box(text(), .04, .15, .92, .375, 94, align: pb.Align.ALIGN_LEFT),
        box(StageLink(section: true), .04, .56, .92, .075, 48, color: amber, align: pb.Align.ALIGN_LEFT),
        box(text(next: true), .04, .655, .92, .305, 68, color: blue, align: pb.Align.ALIGN_LEFT),
      ],
      host => [
        box(StageLink(countdown: Empty()), .04, .026, .40, .118, 94, color: amber, align: pb.Align.ALIGN_LEFT),
        clock,
        box(StageLink(title: Empty()), .04, .205, .92, .265, 120, align: pb.Align.ALIGN_LEFT),
        box(StageLink(nextTitle: Empty()), .04, .508, .92, .197, 82, color: blue, align: pb.Align.ALIGN_LEFT),
        box(StageLink(message: Empty()), .04, .765, .92, .185, 66, color: amber, align: pb.Align.ALIGN_LEFT),
      ],
      timer => [
        title,
        box(text(), .04, .15, .92, .45, 92),
        box(StageLink(countdown: Empty()), .04, .68, .46, .26, 144, color: amber),
        box(now, .54, .68, .42, .26, 116, color: blue, align: pb.Align.ALIGN_RIGHT),
      ],
      mirror => [box(live, 0, 0, 1, 1, 0)],
    };
  }
}

/// Use the same feedback for text positions and Stage layouts. A selected
/// diagram stays readable when the preset is locked.
class _LayoutChoice extends StatelessWidget {
  const _LayoutChoice({required this.label, required this.selected, required this.content, required this.onSelect,
    this.height});
  final String label;
  final Widget content;
  final bool selected;
  final VoidCallback? onSelect;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final enabled = onSelect != null;
    return Pressable(semanticLabel: label, selected: selected, onPressed: onSelect,
      builder: (context, st) {
        final hover = st.hovered && enabled;
        final picture = AnimatedContainer(
          duration: st.pressed ? Duration.zero : t.dur(MpMotion.durPress), curve: MpMotion.easeOut,
          decoration: BoxDecoration(
            color: st.pressed && enabled ? t.c.bgControlPress : selected ? t.c.select : hover ? t.c.bgControlHover : t.c.bgMat,
            border: Border.all(color: selected ? t.c.text2 : hover ? t.c.selectStroke : t.c.stroke),
            borderRadius: BorderRadius.circular(MpRadius.control),
          ),
          child: Stack(fit: StackFit.expand, children: [
            Padding(padding: const EdgeInsets.all(6), child: content),
            if (selected) Positioned(right: 2, top: 2, child: DecoratedBox(
              decoration: BoxDecoration(color: t.c.text1, shape: BoxShape.circle),
              child: Padding(padding: const EdgeInsets.all(2),
                child: MpTick(checked: true, enter: true, size: 11, color: t.c.bgBase)),
            )),
          ]),
        );
        final preview = AnimatedScale(
          scale: st.pressed && enabled && !t.reducedMotion ? 0.975 : 1,
          duration: st.pressed ? Duration.zero : t.dur(MpMotion.durPress),
          curve: MpMotion.easeOut, child: picture,
        );
        return FocusRing(show: st.focused, child: Column(children: [
          if (height == null) AspectRatio(aspectRatio: 1.82, child: preview)
          else SizedBox(height: height, width: double.infinity, child: preview),
          const SizedBox(height: MpSpace.s0),
          Text(label, style: (selected ? t.label : t.caption).copyWith(
            color: !enabled && !selected ? t.c.text4 : selected ? t.c.text1 : t.c.text2),
            maxLines: 3, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis),
        ]));
      });
  }
}

class _StageGallery extends StatelessWidget {
  const _StageGallery({required this.size, required this.choices, required this.onSelect, required this.confidence, required this.selected});
  final Size size;
  final Map<_StagePattern, List<StageElementInfo>> choices;
  final _StagePattern? selected;
  final bool confidence;
  final ValueChanged<List<StageElementInfo>>? onSelect;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);

    return LayoutBuilder(builder: (context, c) {
      final columns = c.maxWidth < 180 * t.textScale ? 1 : choices.length == 3 && c.maxWidth >= 306 * t.textScale ? 3 : 2;
      final w = (c.maxWidth - MpSpace.s2 * (columns - 1)) / columns;
      return Wrap(spacing: MpSpace.s2, runSpacing: MpSpace.s2, children: [
        for (final MapEntry(key: kind, value: parts) in choices.entries)
          SizedBox(width: w, child: _LayoutChoice(label: kind.label(s, confidence: confidence),
            selected: selected == kind,
            onSelect: onSelect == null || selected == kind ? null : () => onSelect!(parts),
            content: CustomPaint(painter: _StageDiagram(parts, size, onSelect == null ? t.c.text4 : t.c.text2,
              onSelect == null ? t.c.text4 : t.c.focusOuter)))),
      ]);
    });
  }
}

class _StageDiagram extends CustomPainter {
  _StageDiagram(this.boxes, this.size, this.ink, this.tint);
  final List<StageElementInfo> boxes;
  final Size size;
  final Color ink, tint;

  @override
  void paint(Canvas canvas, Size target) {
    final paint = Paint();
    final sx = target.width / size.width, sy = target.height / size.height;
    for (final item in boxes) {
      final [x,y,w,h] = item.rect;
      final box = Rect.fromLTWH(x*sx, y*sy, w*sx, h*sy);
      final link = item.link;
      final fg = link.hasSlideText() && link.slideText.next || link.hasCountdown() || link.hasNextTitle() || link.hasSection() ? tint : ink;
      if (link.hasSlideImage() || link.hasOutputScreen()) {
        canvas.drawRRect(RRect.fromRectAndRadius(box, const Radius.circular(2)), paint..color = tint.withValues(alpha: .30));
        final small = box.deflate(box.height * .14);
        canvas.drawPath(Path()..moveTo(small.left, small.bottom)..lineTo(small.center.dx - small.width * .12, small.top + small.height * .36)
          ..lineTo(small.center.dx + small.width * .05, small.center.dy)..lineTo(small.center.dx + small.width * .25, small.top)
          ..lineTo(small.right,small.bottom)..close(), paint..color = tint);
        continue;
      }
      if (link.hasClock() || link.hasCountdown() || link.hasVideoRemaining()) {
        final style = TextStyle(color: fg, fontFamily: MpFont.text.first, fontSize: math.max(6, math.min(box.height * .9, box.width * .30)),
            fontWeight: MpFont.wStrong, height: 1);
        final p = TextPainter(text: TextSpan(text: link.hasClock() ? '10:25' : '05:00', style: style),
          textDirection: TextDirection.ltr)..layout();
        p.paint(canvas, Offset(box.right - p.width, box.center.dy - p.height*.5));
        p.dispose();
        continue;
      }
      final n = !link.hasSlideText() ? 1 : box.height > target.height * .35 ? 3 : 2;
      final alignLeft = item.element.text.align == pb.Align.ALIGN_LEFT;
      for (int i=0; i<n; i++) {
        final width = box.width * (n == 1 ? .48 : i==n-1 ? .58 : .87);
        final r = Rect.fromLTWH(alignLeft ? box.left : box.center.dx - width/2,
          box.top + (i+.5) * box.height/n - 1, width, math.min(3.0, box.height/(2*n)));
        canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(1)), paint..color = fg);
      }
    }
  }

  @override
  bool shouldRepaint(_StageDiagram oldDelegate) =>
      oldDelegate.size != size || oldDelegate.ink != ink || oldDelegate.tint != tint || !listEquals(oldDelegate.boxes, boxes);
}
