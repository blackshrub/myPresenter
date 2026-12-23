part of 'look_editor.dart';

/// Selects the text background in the Elements list: it is not one of the slide's elements, so
/// it sits outside their indexes.
const _textBackground = 1 << 20;

String shapeName(S s, ShapeForm f) => switch (f) {
  ShapeForm.SHAPE_FORM_ELLIPSE => s.shapeEllipse,
  ShapeForm.SHAPE_FORM_TRIANGLE => s.shapeTriangle,
  ShapeForm.SHAPE_FORM_RIGHT_TRIANGLE => s.shapeRightTriangle,
  ShapeForm.SHAPE_FORM_DIAMOND => s.shapeDiamond,
  ShapeForm.SHAPE_FORM_POLYGON => s.shapePolygon,
  ShapeForm.SHAPE_FORM_STAR => s.shapeStar,
  ShapeForm.SHAPE_FORM_ARROW => s.shapeArrow,
  ShapeForm.SHAPE_FORM_DOUBLE_ARROW => s.shapeDoubleArrow,
  ShapeForm.SHAPE_FORM_CHEVRON => s.shapeChevron,
  ShapeForm.SHAPE_FORM_CROSS => s.shapeCross,
  ShapeForm.SHAPE_FORM_HEART => s.shapeHeart,
  ShapeForm.SHAPE_FORM_BUBBLE => s.shapeBubble,
  ShapeForm.SHAPE_FORM_LINE => s.shapeLine,
  _ => s.shapeRectangle,
};

/// The form of a shape element, for its icon. Null for text and pictures.
ShapeForm? _shapeForm(Element e) => e.hasShape() ? e.shape.style.form : null;

/// A shape's picture at icon size, for menus and the element list.
class _ShapeIcon extends StatelessWidget {
  const _ShapeIcon(this.form, this.color, {this.size = 22});
  final double size;
  final ShapeForm form;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final line = form == ShapeForm.SHAPE_FORM_LINE;
    final wide = {ShapeForm.SHAPE_FORM_ARROW, ShapeForm.SHAPE_FORM_DOUBLE_ARROW, ShapeForm.SHAPE_FORM_RECTANGLE}.contains(form);
    final shape = Shape(color: [color.r, color.g, color.b, 1], style: ShapeStyle(form: form,
      radius: form == ShapeForm.SHAPE_FORM_BUBBLE ? 4 : 0));
    final k = size / 22;
    return SizedBox(width: size, height: size, child: Center(child: SizedBox(
      width: k * (line || wide ? 22 : 18), height: line ? 2 : k * (wide ? 13 : 18),
      child: CustomPaint(painter: ShapePainter(shape)))));
  }
}

extension on _OutputEditorState {
  /// The common shapes as tiles: one click places one.
  Widget _shapeGallery(BuildContext context, VoidCallback close, String id, Slide source) {
    final s = S.of(context), t = MpTheme.of(context);
    return Padding(padding: const EdgeInsets.fromLTRB(MpSpace.s1, MpSpace.s0, MpSpace.s1, MpSpace.s1), child: Wrap(
      spacing: MpSpace.s0, runSpacing: MpSpace.s0, children: [
        for (final form in addShapeForms)
          MpButton(leading: _ShapeIcon(form, t.c.text2), tooltip: shapeName(s, form), semanticLabel: shapeName(s, form),
            kind: ButtonKind.ghost, onPressed: () { close(); _addShape(id, source, form); }),
      ]));
  }

  void _addShape(String id, Slide source, ShapeForm form) {
    final size = source.size.length == 2 ? Size(source.size[0], source.size[1]) : audience;
    if (form == ShapeForm.SHAPE_FORM_RECTANGLE) {
      _add(id, source, 'shape', S.of(context));
      return;
    }
    final unit = size.height / 1080;
    final preferred = switch (form) {
      ShapeForm.SHAPE_FORM_LINE => Size(600 * unit, 8 * unit),
      ShapeForm.SHAPE_FORM_ARROW || ShapeForm.SHAPE_FORM_DOUBLE_ARROW => Size(440 * unit, 180 * unit),
      ShapeForm.SHAPE_FORM_BUBBLE => Size(480 * unit, 320 * unit),
      _ => Size(300 * unit, 300 * unit),
    };
    final rect = _vacant(size, preferred, _rects(id, source), id: id);
    _insert(id, source, Element(shape: Shape(rect: listOf(rect), color: [1, 1, 1, 1], style: ShapeStyle(form: form,
      radius: form == ShapeForm.SHAPE_FORM_BUBBLE ? 40 * unit : 0))));
  }

  List<Widget> _shapeFields(BuildContext context, Shape shape, void Function(void Function(Shape)) set,
      Rect rect, ValueChanged<Rect>? position, Size? layoutSize) {
    final s = S.of(context);
    final st = shape.style;
    final form = st.form;
    final line = form == ShapeForm.SHAPE_FORM_LINE;
    void style(void Function(ShapeStyle) change) => set((x) => change(x.ensureStyle()));
    final edit = !locked;
    final fill = st.noFill ? 2 : st.hasGradient() ? 1 : 0;
    final outline = st.hasOutline() ? st.outline.width : 0.0;
    return [
      const SizedBox(height: MpSpace.s1),
      _field(context, s.shapeForm, ChoiceMenu<ShapeForm>(label: s.shapeForm, selected: form,
        values: [for (final f in shapeForms) (f, shapeName(s, f))],
        onSelect: edit ? (f) => style((x) => x.form = f) : null)),
      if (form == ShapeForm.SHAPE_FORM_POLYGON)
        _field(context, s.shapeSides, NumberField(key: const ValueKey('sides'), name: s.shapeSides,
          value: (st.points == 0 ? 6 : st.points).toDouble(), min: 3, max: 12,
          onCommit: edit ? (v) => style((x) => x.points = v.round()) : null)),
      if (form == ShapeForm.SHAPE_FORM_STAR) ...[
        _field(context, s.shapePoints, NumberField(key: const ValueKey('points'), name: s.shapePoints,
          value: (st.points == 0 ? 5 : st.points).toDouble(), min: 3, max: 12,
          onCommit: edit ? (v) => style((x) => x.points = v.round()) : null)),
        _field(context, s.shapeDepth, NumberField(name: s.shapeDepth, unit: '%',
          value: ((1 - (st.inner > 0 ? st.inner : .45)) * 100).roundToDouble(), min: 5, max: 95,
          onCommit: edit ? (v) => style((x) => x.inner = 1 - v / 100) : null)),
      ],
      if (form == ShapeForm.SHAPE_FORM_RECTANGLE || form == ShapeForm.SHAPE_FORM_BUBBLE)
        _field(context, s.shapeCorner, NumberField(name: s.shapeCorner, unit: 'px', value: st.radius, min: 0, max: 1080,
          onCommit: edit ? (v) => style((x) => x.radius = v) : null)),
      if (line)
        _field(context, s.shapeThickness, NumberField(name: s.shapeThickness, unit: 'px', value: rect.height, min: 1, max: 200,
          onCommit: edit && position != null ? (v) => position(Rect.fromCenter(center: rect.center, width: rect.width, height: v)) : null)),
      _field(context, s.shapeFill, Segmented<int>(selected: fill, values: [
        (0, s.shapeFillColour), (1, s.shapeGradient), if (!line) (2, s.shapeNoFill),
      ], onSelect: edit ? (v) => style((x) {
        x.noFill = v == 2;
        if (v == 1 && !x.hasGradient()) {
          x.gradient = pb.Gradient(color: const [0.06, 0.12, 0.3, 1], angle: 90);
        } else if (v != 1) {
          x.clearGradient();
        }
      }) : null), wide: true),
      MpReveal(visible: fill != 2, child: OutputColourWell(color: shape.color, opacity: true,
        onChanged: edit && fill != 2 ? (c) => set((x) => x.color..clear()..addAll(c)) : null)),
      MpReveal(visible: fill == 1, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: MpSpace.s1),
        OutputColourWell(header: (well) => _field(context, s.shapeGradientEnd, well), color: st.gradient.color, opacity: true,
          onChanged: edit && fill == 1 ? (c) => style((x) => x.gradient.color..clear()..addAll(c)) : null),
        _field(context, s.shapeGradientKind, Segmented<bool>(selected: st.gradient.radial,
          values: [(false, s.shapeLinear), (true, s.shapeRadial)],
          onSelect: edit && fill == 1 ? (v) => style((x) => x.gradient.radial = v) : null)),
        if (!st.gradient.radial)
          _field(context, s.shapeAngle, NumberField(name: s.shapeAngle, unit: '°', value: st.gradient.angle, min: 0, max: 359,
            onCommit: edit && fill == 1 ? (v) => style((x) => x.gradient.angle = v) : null)),
      ])),
      if (!line) ...[
        _field(context, s.edOutline, NumberField(name: s.edOutline, unit: 'px', value: outline, min: 0, max: 100,
          onCommit: edit ? (v) => style((x) {
            if (v <= 0) { x.clearOutline(); return; }
            x.outline = Stroke(width: v, color: x.hasOutline() ? x.outline.color : const [1, 1, 1, 1]);
          }) : null)),
        MpReveal(visible: outline > 0, child: OutputColourWell(color: st.outline.color, opacity: true,
          onChanged: edit && outline > 0 ? (c) => style((x) => x.outline.color..clear()..addAll(c)) : null)),
      ],
      MpReveal(visible: line || outline > 0, child: _field(context, s.shapeLineStyle, Segmented<Dash>(selected: st.dash,
        values: [(Dash.DASH_SOLID, s.shapeSolid), (Dash.DASH_DASHED, s.shapeDashed), (Dash.DASH_DOTTED, s.shapeDotted)],
        onSelect: edit && (line || outline > 0) ? (v) => style((x) => x.dash = v) : null), wide: true)),
      _field(context, s.presetOpacity, NumberField(name: s.presetOpacity, unit: '%',
        value: ((st.hasOpacity() ? st.opacity : 1) * 100).roundToDouble(), min: 0, max: 100,
        onCommit: edit ? (v) => style((x) => v >= 100 ? x.clearOpacity() : x.opacity = v / 100) : null)),
      _line(context),
      _section(context, s.layoutPosition, [
        OutputBoxFields(canvas: _canvas, rect: rect, layoutSize: layoutSize, onChanged: edit ? position : null),
        _field(context, s.shapeRotation, Row(children: [
          NumberField(name: s.shapeRotation, unit: '°', value: st.rotation, min: -360, max: 360,
            onCommit: edit ? (v) => style((x) => x.rotation = v) : null),
          const SizedBox(width: MpSpace.s1),
          MpButton(icon: MpIcons.flipH, semanticLabel: s.shapeFlipH, tooltip: s.shapeFlipHTip, selected: st.flipX, kind: ButtonKind.ghost,
            onPressed: edit ? () => style((x) => x.flipX = !st.flipX) : null),
          MpButton(icon: MpIcons.flipV, semanticLabel: s.shapeFlipV, tooltip: s.shapeFlipVTip, selected: st.flipY, kind: ButtonKind.ghost,
            onPressed: edit ? () => style((x) => x.flipY = !st.flipY) : null),
        ])),
      ], summary: '${rect.width.round()} × ${rect.height.round()}'),
      _section(context, s.shapeEffects, [
        MpSwitch(label: s.shapeShadow, value: st.hasShadow(), onChanged: edit ? (v) => style((x) {
          if (v) {
            x.shadow = pb.Shadow(color: const [0, 0, 0, .5], offset: const [6, 8], blur: 16);
          } else {
            x.clearShadow();
          }
        }) : null),
        MpReveal(visible: st.hasShadow(), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          OutputColourWell(color: st.shadow.color, opacity: true,
            onChanged: edit && st.hasShadow() ? (c) => style((x) => x.shadow.color..clear()..addAll(c)) : null),
          _field(context, s.outputShadowBlur, NumberField(name: s.outputShadowBlur, unit: 'px', value: st.shadow.blur, min: 0, max: 200,
            onCommit: edit && st.hasShadow() ? (v) => style((x) => x.shadow.blur = v) : null)),
          for (final (i, name) in [s.outputShadowX, s.outputShadowY].indexed)
            _field(context, name, NumberField(name: name, unit: 'px', value: st.shadow.offset.elementAtOrNull(i) ?? 0,
              min: -300, max: 300, onCommit: edit && st.hasShadow() ? (v) => style((x) {
                while (x.shadow.offset.length < 2) { x.shadow.offset.add(0); }
                x.shadow.offset[i] = v;
              }) : null)),
        ])),
        _field(context, s.shapeSoften, NumberField(name: s.shapeSoften, unit: 'px', value: st.blur, min: 0, max: 100,
          onCommit: edit ? (v) => style((x) => x.blur = v) : null)),
      ]),
    ];
  }

  /// The box or fade behind the main text: it follows the text's width and lines.
  List<Widget> _bandFields(BuildContext context, String id, ScreenLookInfo row, Slide source) {
    final s = S.of(context), t = MpTheme.of(context);
    final band = row.band;
    final boxed = band.kind != BandKind.BAND_KIND_SOFT;
    final main = mainText(source.elements);
    final size = main < 0 ? 50.0 : source.elements[main].text.size;
    final colour = bandColour(band);
    final padding = band.padding.length == 2 ? band.padding : [for (final v in bandPadding(band.kind)) (size * v).roundToDouble()];
    final edit = !locked;
    void set(void Function(Band) change) => _change(id, (r) {
      if (!r.hasTemplate()) _makeTemplate(r, id, source);
      change(r.ensureBand());
    });
    return [
      const SizedBox(height: MpSpace.s1),
      Text(s.textBackgroundHint, style: t.caption.copyWith(color: t.c.text2)),
      const SizedBox(height: MpSpace.s1),
      _field(context, s.textBackgroundStyle, Segmented<BandKind>(selected: band.kind,
        values: [(BandKind.BAND_KIND_SOLID, s.textBackgroundBox),
          if (setup.core.protocolMinor >= 77) ...[(BandKind.BAND_KIND_RIBBON, s.textBackgroundLines), (BandKind.BAND_KIND_GLASS, s.textBackgroundGlass)],
          (BandKind.BAND_KIND_SOFT, s.textBackgroundFade)],
        onSelect: edit ? (k) => set((b) {
          final next = switchBand(b, k, size);
          b..kind = k..radius = next.radius;
          b.color..clear()..addAll(next.color);
        }) : null), wide: true),
      OutputColourWell(header: (well) => _field(context, s.edColour, well), color: colour, opacity: true,
        onChanged: edit ? (c) => set((b) => b.color..clear()..addAll(c)) : null),
      MpReveal(visible: boxed, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _field(context, s.shapeCorner, NumberField(name: s.shapeCorner, unit: 'px', value: band.radius, min: 0, max: 300,
          onCommit: edit && boxed ? (v) => set((b) => b.radius = v) : null)),
        for (final (i, name) in [s.textBackgroundSides, s.textBackgroundEnds].indexed)
          _field(context, name, NumberField(name: name, unit: 'px', value: padding[i], min: 0, max: 400,
            onCommit: edit && boxed ? (v) => set((b) {
              if (b.padding.length != 2) b.padding..clear()..addAll(padding);
              b.padding[i] = v;
            }) : null)),
      ])),
      const SizedBox(height: MpSpace.s2),
      MpButton(label: s.textBackgroundRemove, tooltip: s.textBackgroundRemoveTip, icon: MpIcons.trash, kind: ButtonKind.quiet, destructive: true,
        onPressed: edit ? () {
          _change(id, (r) => r.band = Band());
          _inspect(-1);
        } : null),
    ];
  }

  /// Adds the text background behind the main text and opens it.
  void _addBand(String id, Slide source) {
    _change(id, (r) {
      if (!r.hasTemplate()) _makeTemplate(r, id, source);
      r.band = defaultBand(BandKind.BAND_KIND_SOLID, 0);
    });
    _inspect(_textBackground);
  }
}
