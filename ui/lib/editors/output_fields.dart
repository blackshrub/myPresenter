part of 'look_editor.dart';

/// Values stay in the layout's own pixels even on a smaller projector.
class OutputBoxFields extends StatelessWidget {
  const OutputBoxFields({super.key, required this.rect, required this.onChanged, required this.canvas, this.keepRatio = false,
    this.layoutSize, this.alignment = Alignment.topLeft});
  final Alignment alignment;
  final GlobalKey<EditCanvasState> canvas;
  final Size? layoutSize;
  final bool keepRatio;
  final Rect rect;
  final ValueChanged<Rect>? onChanged;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final values = [rect.width, rect.height, rect.left, rect.top];
    final labels = [s.outputWidth, s.outputHeight, s.outputLeft, s.outputTop];
    return LayoutBuilder(builder: (context, box) {
      final two = box.maxWidth >= 170 * t.textScale;
      final width = two ? (box.maxWidth - MpSpace.s2) / 2 : box.maxWidth;
      return Wrap(spacing: MpSpace.s2, runSpacing: MpSpace.s1, children: [
        if (layoutSize case final size?)
          Text(s.layoutCoordinates(size.width.round(), size.height.round()), style: t.caption.copyWith(color: t.c.text2)),
        SizedBox(width: box.maxWidth, child: _PlacementMenu(
          onPlace: onChanged == null ? null : (anchor) => canvas.currentState?.place(anchor))),
        for (final (i, label) in labels.indexed)
          SizedBox(width: width, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: t.caption.copyWith(color: t.c.text2)),
            const SizedBox(height: MpSpace.s0),
            NumberField(name: label, value: values[i], min: i < 2 ? 1 : null, width: width, onCommit: onChanged == null ? null : (v) {
              final size = [...values]..[i] = v;
              if (keepRatio && i < 2 && !rect.isEmpty) {
                if (i == 0) {
                  size[1] = v / rect.size.aspectRatio;
                } else {
                  size[0] = v * rect.size.aspectRatio;
                }
              }
              // Typing a narrower width should keep centred words centred
              // and right-aligned labels on their right edge. Drag handles
              // still fix the opposite edge. Explicit coordinates are absolute.
              final origin = alignment.alongSize(rect.size) - alignment.alongSize(Size(size[0], size[1]));
              onChanged!(Rect.fromLTWH(size[2] + origin.dx, size[3] + origin.dy, size[0], size[1]));
            }),
          ])),
      ]);
    });
  }
}

/// One action on the inspector reveals nine screen positions. The small
/// diagrams also work in a narrow panel and do not rely on colour or dragging.
class _PlacementMenu extends StatelessWidget {
  const _PlacementMenu({required this.onPlace});
  final ValueChanged<Alignment>? onPlace;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final labels = [
      s.placeTopLeft, s.placeTopCentre, s.placeTopRight,
      s.placeMidLeft, s.layoutCenterBox, s.placeMidRight,
      s.placeBottomLeft, s.placeBottomCentre, s.placeBottomRight,
    ];
    return MpActionMenu(
      label: s.outputPlace, icon: MpIcons.safe, maxWidth: 232,
      trigger: (focus, toggle) => MpButton(tooltip: s.placeTip, label: s.outputPlace, icon: MpIcons.safe, focusNode: focus,
        wrapLabel: true, kind: ButtonKind.quiet, expand: true, onPressed: onPlace == null ? null : toggle),
      items: (close) {
        Widget cell(int i) {
          final anchor = Alignment((i%3-1).toDouble(), (i~/3-1).toDouble());
          return MpTooltip(message: labels[i], child: Pressable(
            autofocus: i == 4, semanticLabel: labels[i],
            onPressed: () { close(); onPlace?.call(anchor); },
            builder: (_, st) => FocusRing(show: st.focused, child: Container(
              width: 70, height: 46, alignment: Alignment.center,
              decoration: BoxDecoration(color: st.pressed ? t.c.bgControlPress : st.hovered ? t.c.select : null,
                borderRadius: BorderRadius.circular(MpRadius.control)),
              child: Container(
                width: 40, height: 26, alignment: anchor, padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(border: Border.all(color: t.c.text3), borderRadius: BorderRadius.circular(3)),
                child: ColoredBox(color: t.c.text1, child: const SizedBox(width: 12, height: 8)),
              ),
            )),
          ));
        }
        return [
          for (var row = 0; row < 3; row++)
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [for (var col = 0; col < 3; col++) cell(row*3+col)]),
        ];
      },
    );
  }
}

/// The app's one colour control: a well that opens a free picker (field, hue, hex, HSB),
/// and the major colours for one click. Dragging updates the well locally, with one
/// render and one undo entry when the pointer lifts.
class OutputColourWell extends StatefulWidget {
  const OutputColourWell({super.key, required this.color, required this.onChanged, this.opacity = false, this.header, this.swatches = true});
  final List<double> color;
  final ValueChanged<List<double>>? onChanged;
  final bool opacity;
  /// The major colours stand beside the well. False, for several wells in a row: they are in the palette that it opens.
  final bool swatches;
  /// Align the well with neighbouring fields, then give the palette the entire panel.
  final Widget Function(Widget well)? header;
  // Owner, 18 Dec 2026: plain major colours, not colours picked for the operator.
  static const choices = ['#ffffff', '#000000', '#e53935', '#fb8c00', '#fdd835', '#43a047', '#1e88e5', '#8e24aa'];

  @override
  State<OutputColourWell> createState() => _OutputColourWellState();
}

class _OutputColourWellState extends State<OutputColourWell> {
  bool _open = false;
  double _hue = 214, _saturation = 0;
  final _button = FocusNode();
  // Escape leaves a text field first, then the palette. Tab can still leave the panel.
  final _scope = FocusScopeNode(traversalEdgeBehavior: TraversalEdgeBehavior.parentScope);
  HSVColor? _drag;
  bool get enabled => widget.onChanged != null;

  @override
  void dispose() {
    _scope.dispose();
    _button.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() => _open = !_open);
    _button.requestFocus();
    if (!_open && _button.context != null) {
      Scrollable.ensureVisible(_button.context!, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart);
    }
  }

  @override
  void didUpdateWidget(OutputColourWell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!enabled) {
      _open = false;
      _drag = null;
    }
  }

  HSVColor get _value {
    final c = HSVColor.fromColor(modelColor(widget.color));
    // RGB cannot encode hue at zero saturation or saturation at zero brightness.
    // Keep both while the operator enters H, S and B in that order.
    return _drag ?? (c.value == 0 ? c.withHue(_hue).withSaturation(_saturation)
        : c.saturation == 0 ? c.withHue(_hue) : c);
  }

  void _apply(HSVColor value) {
    if (!enabled) return;
    setState(() { _hue = value.hue; _saturation = value.saturation; _drag = null; });
    final values = colorList(value.toColor());
    if (hexOf(values) != hexOf(widget.color) || (values[3] - (widget.color.elementAtOrNull(3) ?? 1)).abs() > .002) {
      widget.onChanged!(values);
    }
  }

  void _hex(String hex) {
    final c = colorOfHex(hex);
    if (c != null) _apply(HSVColor.fromColor(modelColor(c)).withAlpha(_value.alpha));
  }

  Widget _gradient({required double height, bool hue = false}) {
    final v = _value;
    final base = HSVColor.fromAHSV(1,v.hue,1,1).toColor();
    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      HSVColor at(Offset p) {
        final x = (p.dx / width).clamp(0.0,1.0);
        final y = (p.dy / height).clamp(0.0,1.0);
        if (hue) return v.withHue(x * 359.99);
        return v.withSaturation(x).withValue(1-y);
      }
      void move(Offset p) => setState(() => _drag = at(p));
      return ExcludeSemantics(child: MouseRegion(cursor: enabled ? SystemMouseCursors.precise : SystemMouseCursors.basic,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: enabled ? (p) => _apply(at(p.localPosition)) : null,
          onPanStart: enabled ? (p) => move(p.localPosition) : null,
          onPanUpdate: enabled ? (p) => move(p.localPosition) : null,
          onPanEnd: enabled ? (_) => _apply(_value) : null,
          onPanCancel: () => setState(() => _drag = null),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(MpRadius.control),
            child: SizedBox(height: height, child: Stack(fit: StackFit.expand, children: [
              if (hue)
                DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: [
                  for (var i = 0; i <= 6; i++) HSVColor.fromAHSV(1,i*60.0,1,1).toColor(),
                ])))
              else ...[
                DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: [const Color(0xffffffff),base]))),
                const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(
                  begin: Alignment.topCenter,end: Alignment.bottomCenter,colors: [Color(0x00000000),Color(0xff000000)]))),
              ],
              Positioned(
                left: ((hue ? v.hue/360 : v.saturation) * width - 7).clamp(0.0,math.max(0.0,width - 14)),
                top: ((hue ? .5 : 1-v.value) * height - 7).clamp(0.0,height - 14),
                child: Container(width: 14,height: 14,decoration: BoxDecoration(shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xffffffff),width: 2),
                  boxShadow: const [BoxShadow(blurStyle: BlurStyle.outer, blurRadius: 2, color: Color(0xcc000000))])),
              ),
            ])),
          ),
        ),
      ));
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context), t = MpTheme.of(context);
    final v = _value;
    final hex = hexOf(colorList(v.toColor()));
    final amount = widget.opacity ? '${(v.alpha * 100).round()}%' : null;
    final value = [hex.toUpperCase(), ?amount].join('  ·  ');
    Widget header(Widget child) => widget.header?.call(child) ?? child;
    Widget swatch(String code, double size) {
      final colour = modelColor(colorOfHex(code)!);
      final current = hex == code;
      return MpTooltip(message: code, child: Pressable(
        onPressed: !enabled ? null : () => _hex(code), semanticLabel: code, selected: current,
        builder: (context, st) => FocusRing(show: st.focused, child: Container(
          width: size, height: size,
          decoration: BoxDecoration(color: colour, borderRadius: BorderRadius.circular(MpRadius.control),
            border: Border.all(color: st.hovered ? t.c.text2 : t.c.strokeStrong, width: st.hovered ? 2 : 1)),
          child: current ? Center(child: MpIcon(MpIcons.check, size: 16,
            color: colour.computeLuminance() > .3 ? const Color(0xff141414) : const Color(0xffffffff))) : null,
        )),
      ));
    }
    if (!enabled) {
      // A locked preset has a colour value but no palette to open.
      return header(SizedBox(height: t.height(32), child: Row(children: [
        Container(width: 16, height: 16, decoration: BoxDecoration(color: v.toColor().withAlpha(255),
          borderRadius: BorderRadius.circular(3), border: Border.all(color: t.c.strokeStrong))),
        const SizedBox(width: MpSpace.s1),
        Flexible(child: Text(value, style: t.caption)),
      ])));
    }
    final well = MpTooltip(message: s.outputCustomColour, child: Pressable(
      focusNode: _button, onPressed: _toggle,
      semanticLabel: '${s.outputCustomColour} $value', selected: _open,
      builder: (context, st) => FocusRing(show: st.focused, child: Semantics(expanded: _open, child: Container(
        padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1),
        height: t.height(32),
        decoration: BoxDecoration(color: st.pressed ? t.c.bgControlPress : st.hovered || _open ? t.c.bgControlHover : t.c.bgControl,
          border: Border.all(color: t.c.stroke), borderRadius: BorderRadius.circular(MpRadius.control)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 16,height: 16,decoration: BoxDecoration(color: v.toColor().withAlpha(255),
            borderRadius: BorderRadius.circular(3),border: Border.all(color: t.c.strokeStrong))),
          const SizedBox(width: MpSpace.s1),
          SizedBox(width: 62 * t.textScale,
            child: Text(hex.toUpperCase(), semanticsLabel: '', style: t.caption.copyWith(color: t.c.text1))),
          if (amount != null) SizedBox(width: 48 * t.textScale,
            child: Text('·  $amount', semanticsLabel: '', style: t.caption)),
          if (widget.header != null) const Spacer(),
          MpDisclosureIcon(open: _open, color: t.c.text2, vertical: true),
        ]),
      ))),
    ));
    final short = MediaQuery.sizeOf(context).height < 650;
    final gap = short ? MpSpace.s0 : MpSpace.s1;
    return CallbackShortcuts(bindings: {
      if (_open) const SingleActivator(LogicalKeyboardKey.escape, includeRepeats: false): _toggle,
    }, child: FocusScope(node: _scope, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      LayoutBuilder(builder: (context, box) {
        const choices = OutputColourWell.choices;
        final cell = t.height(29);
        if (widget.header == null && box.maxWidth >= (amount == null ? 120 : 168) * t.textScale + choices.length * (cell + MpSpace.s0)) {
          return Wrap(spacing: MpSpace.s0, crossAxisAlignment: WrapCrossAlignment.center,
            children: [well, for (final c in choices) swatch(c, cell)]);
        }
        final size = math.min(cell, (box.maxWidth - (choices.length - 1) * MpSpace.s0) / choices.length);
        final major = Wrap(spacing: MpSpace.s0, runSpacing: MpSpace.s0,
          children: [for (final c in choices) swatch(c, math.max(24, size))]);
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          header(well),
          if (widget.header == null) const SizedBox(height: MpSpace.s1),
          if (widget.swatches) major else MpReveal(visible: _open, child: Padding(padding: const EdgeInsets.only(top: MpSpace.s1), child: major)),
        ]);
      }),
      MpReveal(visible: _open, keepInView: true, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(height: short ? MpSpace.s0 : MpSpace.s2),
        _gradient(height: short ? 68 : 122),
        SizedBox(height: gap),
        _gradient(height: 24, hue: true),
        SizedBox(height: gap),
        LayoutBuilder(builder: (context, constraints) {
          final width = constraints.maxWidth;
          final pair = width >= 178*t.textScale;
          final cell = pair ? (width - MpSpace.s1)/2 : width;
          final hsb = width >= 270*t.textScale ? (width - 2*MpSpace.s1)/3 : cell;
          Widget field(String label, double size, Widget control) => SizedBox(width: size, child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: t.caption), const SizedBox(height: MpSpace.s0), control,
            ]));
          Widget channel(String label, double n, double max, HSVColor Function(double) change, double size) => field(
            label, size, NumberField(value: n, name: label, min: 0, max: max, width: size,
              onCommit: enabled ? (x) => _apply(change(x)) : null));
          return Wrap(spacing: MpSpace.s1, runSpacing: gap, children: [
            field('HEX', !widget.opacity && hsb < cell ? width : cell, CommitField(
              key: ValueKey(hex),value: hex,name: '${s.edColour} hex',
              check: (x) => colorOfHex(x) == null ? s.outputColourHelp : null,onCommit: _hex)),
            if (widget.opacity) channel('${s.edOpacity} (%)', v.alpha*100, 100, (x) => v.withAlpha(x/100), cell),
            channel('${s.outputHue} (°)', v.hue, 360, v.withHue, hsb),
            channel('${s.outputSaturation} (%)', v.saturation*100, 100, (x) => v.withSaturation(x/100), hsb),
            channel('${s.outputBrightness} (%)', v.value*100, 100, (x) => v.withValue(x/100), hsb),
          ]);
        }),
        if (widget.header == null) const SizedBox(height: MpSpace.s1),
      ])),
      if (widget.header != null) const SizedBox(height: MpSpace.s1),
    ])));
  }
}
