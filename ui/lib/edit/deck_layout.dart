part of 'storyboard.dart';

bool _layoutAvailable(ShowController show, Doc doc) =>
    show.core.protocolMinor >= 56 &&
    doc.presentation.deck.editableSource &&
    doc.presentation.deck.pictures == DeckPictures.DECK_PICTURES_RENDERER;

typedef _ObjectEdit = ({Map<int, Rect> changes, Map<int, DeckInsert> inserts, Set<int> deleted, int? selected, Map<int, DeckStyle> styles, DeckPageEdit? settings});

/// IDs from the booth are bounded to 128. New objects use session-local
/// IDs so deleting an earlier picture never retargets a later move.
class _PagePositions {
  var changes = <int, Rect>{};
  var inserts = <int, DeckInsert>{};
  var deleted = <int>{};
  var styles = <int, DeckStyle>{};
  DeckPageEdit? settings;
  final undo = <_ObjectEdit>[], redo = <_ObjectEdit>[];
  int? selected, _typing;
  int _next = 128;

  bool get modified => styles.isNotEmpty || settings != null || changes.isNotEmpty || inserts.isNotEmpty || deleted.isNotEmpty;

  _ObjectEdit _snapshot() => (changes: {...changes}, inserts: {...inserts}, deleted: {...deleted}, selected: selected, styles: {...styles}, settings: settings);

  void pageEdit(DeckPageEdit? edit) {
    if (settings == edit) return;
    _record();
    settings = edit;
  }

  void format(int id, DeckStyle value) {
    if (styles[id] == value) return;
    _record();
    styles[id] = value;
  }

  void _record({int? typing}) {
    if (typing == null || typing != _typing) {
      undo.add(_snapshot());
      if (undo.length > 150) undo.removeAt(0);
    }
    _typing = typing;
    redo.clear();
  }

  void change(int id, Rect? next) {
    if (changes[id] == next) return;
    _record();
    selected = id;
    if (next == null) {
      changes.remove(id);
    } else {
      changes[id] = next;
    }
  }

  void add(Size page, bool light, Iterable<Rect> occupied) {
    _record();
    final id = _next++;
    selected = id;
    // Prefer an empty line near the middle. Do not cover a title when
    // there is room above or below it.
    final rect =
        [
          for (final y in [.5, .68, .32, .82, .18])
            Rect.fromCenter(
              center: Offset(page.width / 2, page.height * y),
              width: page.width * .6,
              height: page.height * .14,
            ),
        ].firstWhere(
          (r) => !occupied.any(r.overlaps),
          orElse: () => Rect.fromCenter(
            center: page.center(Offset(0, (inserts.length % 5) * page.height * .07)),
            width: page.width * .6,
            height: page.height * .14,
          ),
        );
    inserts[id] = DeckInsert(rect: listOf(rect), size: (page.height * .056).clamp(12.0, 160.0), light: light);
  }

  void update(int id, {String? text, bool? light}) {
    final item = inserts[id];
    if (item == null) return;
    _record(typing: text == null ? null : id);
    inserts[id] = item.deepCopy()
      ..text = text ?? item.text
      ..light = light ?? item.light;
  }

  DeckInsert box(int id, int page) {
    final item = inserts[id]!.deepCopy()..page = page;
    if (changes[id] case final rect?) {
      item.size *= rect.width / item.rect[2];
      item.rect
        ..clear()
        ..addAll(listOf(rect));
    }
    return item;
  }

  void remove(int id) {
    _record();
    changes.remove(id);
    if (inserts.remove(id) == null) deleted.add(id);
    selected = null;
  }

  void step(bool forward) {
    final from = forward ? redo : undo;
    if (from.isEmpty) return;
    (forward ? undo : redo).add(_snapshot());
    final snapshot = from.removeLast();
    changes = snapshot.changes;
    inserts = snapshot.inserts;
    deleted = snapshot.deleted;
    selected = snapshot.selected;
    styles = snapshot.styles;
    settings = snapshot.settings;
    _typing = null;
  }
}

class _DeckLayout extends StatefulWidget {
  const _DeckLayout({
    required super.key,
    required this.draft,
    required this.load,
    required this.poster,
    required this.advanced,
    required this.overflow,
    required this.editText,
    this.cached,
    required this.busy,
    required this.changed,
  });
  final _PagePositions draft;
  final Future<DeckPagePreview> Function() load;
  final Widget poster;
  final bool advanced;
  final bool overflow;
  final ValueChanged<int> editText;
  final DeckPagePreview? cached;
  final bool busy;
  final void Function({bool typing}) changed;

  @override
  State<_DeckLayout> createState() => _DeckLayoutState();
}

class _DeckLayoutState extends State<_DeckLayout> {
  final _canvas = GlobalKey<EditCanvasState>();
  bool _effects = false;
  int? _format;
  int _serial = 0;

  void _refreshStyle() {
    widget.changed();
    final n = ++_serial;
    setState(() { _page = _open(refresh: true, serial: n); });
  }
  final _text = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  late Future<DeckPagePreview> _page = _open();
  final _pixels = <int, Uint8List>{};
  _PagePositions get draft => widget.draft;

  Future<DeckPagePreview> _open({bool refresh = false, int serial = 0}) async {
    final page = refresh ? await widget.load() : widget.cached ?? await widget.load();
    if (serial != _serial || !mounted) return page;
    for (final layer in page.layers) {
      _pixels[layer.element] = Uint8List.fromList(layer.png);
    }
    return page;
  }

  void _place(DeckLayer layer, Rect rect, Size page) {
    if (widget.busy) return;
    final start = rectOf(layer.rect);
    final old = draft.changes[layer.element] ?? start;
    var width = rect.width.clamp(1.0, page.width * 2);
    var height = rect.height.clamp(1.0, page.height * 2);
    if (layer.kind != DeckLayer_Kind.SHAPE && rect.size != old.size) {
      // The handles round in screen coordinates. Preserve the exact source
      // ratio, also for keyboard nudges and single-field edits.
      final font = draft.inserts[layer.element]?.size;
      final minimum = (1.0 / start.shortestSide).clamp(font == null ? 0.0 : 4.001 / font, double.infinity);
      final maximum = (page.width * 2 / start.width)
          .clamp(0.0, page.height * 2 / start.height)
          .clamp(0.0, font == null ? double.infinity : 1023.9 / font);
      if (minimum > maximum) return;
      final scale = (rect.width != old.width ? width / start.width : height / start.height).clamp(minimum, maximum);
      width = start.width * scale;
      height = start.height * scale;
    }
    final next = Rect.fromLTWH(
      rect.left.clamp(1 - width, page.width - 1),
      rect.top.clamp(1 - height, page.height - 1),
      width,
      height,
    );
    draft.change(layer.element, next == start ? null : next);
    widget.changed();
  }

  Widget _colour(int rgb, ValueChanged<int> onChange) => OutputColourWell(
    color: [for (final shift in [16, 8, 0]) ((rgb >> shift) & 255) / 255, 1],
    onChanged: widget.busy ? null : (values) =>
      onChange(values.take(3).fold<int>(0, (v, c) => (v << 8) | (c * 255).round())),
  );

  Widget _formatting(DeckLayer layer) {
    final t = MpTheme.of(context), s = S.of(context);
    final open = _format == layer.element;
    final style = draft.styles[layer.element] ?? DeckStyle(element: layer.element);
    void update(void Function(DeckStyle) change) {
      final edit = style.deepCopy();
      change(edit);
      draft.format(layer.element, edit);
      _refreshStyle();
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (layer.paragraphs.isNotEmpty)
        MpButton(
          tooltip: s.deckEditTextTip,
          key: const ValueKey('pptxEditWords'),
          label: s.pptxEditWords, icon: MpIcons.pencil, kind: ButtonKind.ghost, wrapLabel: true,
          onPressed: widget.busy ? null : () => widget.editText(layer.paragraphs.first),
        ),
      MpDisclosureRow(
        key: const ValueKey('pptxFormat'),
        label: s.pptxFormat, open: open,
        onPressed: () => setState(() => _format = open ? null : layer.element),
      ),
      MpResize(child: !open ? const SizedBox.shrink() : Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (layer.kind == DeckLayer_Kind.TEXT) ...[
            Row(children: [
              Expanded(child: Text(s.edSize, style: t.body)),
              NumberField(name: s.edSize, value: style.hasSize() ? style.size : layer.fontSize,
                min: 4, max: 1024, unit: 'px', onCommit: widget.busy ? null : (v) => update((e) => e.size = v)),
            ]),
            MpSwitch(key: const ValueKey('pptxBold'), label: s.layoutWeight, value: style.hasBold() ? style.bold : layer.bold,
              onChanged: widget.busy ? null : (v) => update((e) => e.bold = v)),
            MpSwitch(key: const ValueKey('pptxItalic'), label: s.layoutItalic, value: style.hasItalic() ? style.italic : layer.italic,
              onChanged: widget.busy ? null : (v) => update((e) => e.italic = v)),
          ],
          const SizedBox(height: MpSpace.s1),
          _colour(style.hasRgb() ? style.rgb : layer.rgb, (rgb) => update((e) => e.rgb = rgb)),
          const SizedBox(height: MpSpace.s2),
        ],
      )),
    ]);
  }

  Widget _outputs(DeckPagePreview page) {
    final s = S.of(context), t = MpTheme.of(context);
    final edit = draft.settings ?? DeckPageEdit();
    final alpha = edit.hasAlpha() ? edit.alpha : page.alpha;
    void change(void Function(DeckPageEdit) set) {
      final updated = edit.deepCopy();
      set(updated);
      if (updated.effect.isEmpty) updated.clearEffect();
      if (updated.transition.isEmpty) updated.clearTransition();
      if (updated.alpha == page.alpha) updated.clearAlpha();
      draft.pageEdit(updated == DeckPageEdit() ? null : updated);
      widget.changed();
    }
    const gap = SizedBox(height: MpSpace.s2);
    final transitions = [('',s.pptxKeep), ('cut',s.posterCut), ('fade',s.pptxFade), ('wipe',s.pptxWipe),
      ('push',s.pptxPush), ('split',s.pptxSplit)];
    final effects = [('',s.pptxKeep),('fade',s.pptxFade),('wipe',s.pptxWipe),
      ('circle',s.pptxCircle),('blinds',s.pptxBlinds)];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (widget.overflow) ...[
        gap,
        Text(s.deckWrap, style: t.caption.copyWith(color: t.c.warn)),
      ],
      if (page.issues.isNotEmpty) ...[
        gap,
        for (final issue in page.issues)
          Padding(padding: const EdgeInsets.only(bottom: MpSpace.s1),
            child: Text(switch (issue) {
              'media' => s.pptxMissingMedia, 'missing' => s.pptxMissingObject,
              'diagram' => s.pptxDiagram, 'motion' => s.pptxMotionCheck, _ => s.pptxMixed,
            }, style: t.caption.copyWith(color: t.c.warn))),
      ],
      if (page.videos + page.audio > 0) ...[
        gap,
        Text([
          if (page.videos > 0) s.pptxVideoCount(page.videos),
          if (page.audio > 0) s.pptxAudioCount(page.audio),
        ].join(' · '), style: t.bodyStrong),
        Text(s.pptxEmbeddedHint, style: t.caption),
        gap,
      ],
      MpDisclosureRow(key: const ValueKey('pptxOutput'), icon: MpIcons.layers,
        label: s.pptxOutput, open: _effects,
        onPressed: () => setState(() => _effects = !_effects)),
      MpResize(child: !_effects ? const SizedBox.shrink() : Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(s.pptxTransition, style: t.caption),
          ChoiceMenu<String>(key: const ValueKey('pptxTransition'), label: s.pptxTransition, placeholder: s.pptxKeep,
            selected: edit.transition, values: transitions,
            onSelect: widget.busy ? null : (name) => change((e) => e.transition = name)),
          if (page.animations > 0) ...[
            gap,
            Text(s.pptxBuild, style: t.caption),
            ChoiceMenu<String>(key: const ValueKey('pptxBuild'), label: s.pptxBuild, placeholder: s.pptxKeep,
              selected: edit.effect, values: effects,
              onSelect: widget.busy ? null : (name) => change((e) => e.effect = name)),
          ],
          gap,
          MpSwitch(key: const ValueKey('pptxAlpha'), label: s.pptxAlpha, labelLines: 3, value: alpha,
            onChanged: widget.busy ? null : (v) => change((e) => e.alpha = v)),
          if (alpha) Text(s.pptxAudience, style: t.caption),
          gap,
        ],
      )),
    ]);
  }

  Widget _editor(DeckPagePreview page) {
    final t = MpTheme.of(context), s = S.of(context);
    final size = Size(page.size[0], page.size[1]);
    final background = modelColor(page.background, const Color(0xFF000000));
    final layers = [
      for (final l in page.layers)
        if (l.kind != DeckLayer_Kind.BACKGROUND && !draft.deleted.contains(l.element)) l,
      for (final e in draft.inserts.entries)
        DeckLayer(element: e.key, kind: e.value.hasRectangleRgb() ? DeckLayer_Kind.SHAPE : DeckLayer_Kind.TEXT, label: e.value.text, rect: e.value.rect, removable: true),
    ];
    final selected = layers.indexWhere((l) => l.element == draft.selected);
    final object = selected < 0 ? null : layers[selected];
    Rect area(DeckLayer l) => draft.changes[l.element] ?? rectOf(l.rect);
    String label(DeckLayer l) => l.label.isNotEmpty
        ? l.label
        : switch (l.kind) {
            DeckLayer_Kind.TEXT => s.edTextBox,
            DeckLayer_Kind.SHAPE => s.pptxShape,
            _ => s.edPicture,
          };
    final inserted = draft.inserts[object?.element];
    if (inserted != null && !inserted.hasRectangleRgb() && inserted.text != _text.text) {
      _text.value = TextEditingValue(
        text: inserted.text,
        selection: TextSelection.collapsed(offset: inserted.text.length),
      );
    }

    Widget bitmap(DeckLayer l) {
      if (draft.inserts[l.element] case final box?) {
        if (box.hasRectangleRgb()) return ColoredBox(color: Color(0xff000000 | box.rectangleRgb));
        return previewText(
          label(l),
          (text) => ClipRect(
            child: Center(
              child: Text(
                text,
                textAlign: TextAlign.center,
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  fontFamily: 'Noto Sans',
                  fontFamilyFallback: displayFontFallback,
                  fontSize: box.size * area(l).width / box.rect[2],
                  color: box.light ? const Color(0xFFFFFFFF) : const Color(0xFF161C26),
                ),
              ),
            ),
          ),
        );
      }
      return Image.memory(
        _pixels[l.element]!,
        // A font or colour update redraws the same object. Never reuse its
        // pixels for a different layer when deleting or restoring objects.
        key: ValueKey(l.element),
        gaplessPlayback: true,
        fit: BoxFit.fill,
        filterQuality: FilterQuality.medium,
        excludeFromSemantics: true,
      );
    }

    void rectangle() {
      draft.add(size, false, layers.map(area));
      draft.inserts[draft.selected!]!.rectangleRgb = 0x2867ce;
      widget.changed();
    }

    void add() {
      draft.add(
        size,
        background.computeLuminance() < .38,
        layers.where((l) => l.kind == DeckLayer_Kind.TEXT).map(area),
      );
      widget.changed();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.requestFocus();
      });
    }

    void remove() {
      if (object == null || !object.removable || widget.busy) return;
      draft.remove(object.element);
      widget.changed();
    }

    void select(int index) => setState(() => draft.selected = layers[index].element);
    void step(bool redo) {
      if (widget.busy) return;
      final oldStyles = draft.styles;
      draft.step(redo);
      if (draft.selected != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || draft.selected == null) return;
          final ids = [
            for (final l in page.layers)
              if (l.kind != DeckLayer_Kind.BACKGROUND && !draft.deleted.contains(l.element)) l.element,
            ...draft.inserts.keys,
          ];
          final at = ids.indexOf(draft.selected!);
          if (at >= 0) _canvas.currentState?.focusItem(at);
        });
      }
      if (!mapEquals(oldStyles, draft.styles)) {
        _refreshStyle();
      } else {
        widget.changed();
      }
    }

    final surface = CallbackShortcuts(
      bindings: {
        if (object?.removable == true) const SingleActivator(LogicalKeyboardKey.delete): remove,
        Keys.undo: () => step(false),
        Keys.redoShift: () => step(true),
        const SingleActivator(LogicalKeyboardKey.keyY, control: true): () => step(true),
      },
      child: EditCanvas(
        key: _canvas,
        size: size,
        label: s.edCanvasLabel(size.width.round(), size.height.round()),
        editable: !widget.busy,
        selected: object == null ? null : selected,
        alignToSafe: false,
        lockAspect: object?.kind != DeckLayer_Kind.SHAPE,
        under: [
          Positioned.fill(child: ColoredBox(color: background)),
          for (final l in page.layers.where((l) => l.kind == DeckLayer_Kind.BACKGROUND))
            Positioned.fromRect(rect: area(l), child: bitmap(l)),
        ],
        items: [for (final l in layers) CanvasItem(rect: area(l), label: label(l), child: bitmap(l))],
        onSelect: select,
        onDeselect: () => setState(() => draft.selected = null),
        onRect: (i, r, how) {
          if (how != CanvasChange.drag) _place(layers[i], r, size);
        },
      ),
    );
    final rect = object == null ? null : area(object);
    final controls = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: MpButton(
                tooltip: s.deckAddTextTip,
                key: const ValueKey('pptxAddText'),
                icon: MpIcons.plus,
                label: s.edTextBox,
                kind: ButtonKind.ghost,
                wrapLabel: true,
                onPressed: widget.busy || page.layers.length - draft.deleted.length + draft.inserts.length >= 128
                    ? null
                    : add,
              ),
            ),
            const SizedBox(width: MpSpace.s1),
            if (widget.advanced) ...[
              MpButton(
                key: const ValueKey('pptxAddRect'),
                icon: MpIcons.box, tooltip: s.deckAddRectTip, kind: ButtonKind.ghost,
                onPressed: widget.busy || page.layers.length - draft.deleted.length + draft.inserts.length >= 128 ? null : rectangle,
              ),
              const SizedBox(width: MpSpace.s1),
            ],
            MpButton(
              icon: MpIcons.undo,
              tooltip: s.undoTip,
              kind: ButtonKind.quiet,
              onPressed: widget.busy || draft.undo.isEmpty ? null : () => step(false),
            ),
            const SizedBox(width: MpSpace.s0),
            MpButton(
              icon: MpIcons.redo,
              tooltip: s.redoTip,
              kind: ButtonKind.quiet,
              onPressed: widget.busy || draft.redo.isEmpty ? null : () => step(true),
            ),
          ],
        ),
        const SizedBox(height: MpSpace.s1),
        if (widget.advanced && object == null) _outputs(page),
        if (layers.isEmpty)
          Text(s.pptxEmpty, style: t.body)
        else ...[
          Row(
            children: [
              Expanded(
                child: ChoiceMenu<int>(
                  key: const ValueKey('deckObject'),
                  label: s.pptxObject,
                  placeholder: s.pptxChoose,
                  values: [for (final (i, l) in layers.indexed) (i, '${i + 1}  ·  ${label(l)}')],
                  selected: object == null ? null : selected,
                  onSelect: widget.busy
                      ? null
                      : (i) {
                          select(i);
                          _canvas.currentState?.focusItem(i);
                        },
                ),
              ),
              const SizedBox(width: MpSpace.s1),
              MpButton(
                key: const ValueKey('pptxDelete'),
                icon: MpIcons.trash,
                tooltip: object != null && !object.removable ? s.pptxProtected : s.pptxDelete,
                kind: ButtonKind.quiet,
                onPressed: widget.busy || object?.removable != true ? null : remove,
              ),
            ],
          ),
          const SizedBox(height: MpSpace.s2),
          MpResize(
            duration: MpMotion.durDialog,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (object != null && rect != null) ...[
                  if (widget.advanced && inserted == null && (object.kind == DeckLayer_Kind.TEXT || object.kind == DeckLayer_Kind.SHAPE))
                    _formatting(object),
                  if (inserted != null && inserted.hasRectangleRgb())
                    _colour(inserted.rectangleRgb, (rgb) {
                      draft._record();
                      draft.inserts[object.element] = inserted.deepCopy()..rectangleRgb = rgb;
                      widget.changed();
                    }),
                  if (inserted != null && !inserted.hasRectangleRgb()) ...[
                    MpTextField(
                      key: const ValueKey('pptxBoxText'),
                      controller: _text,
                      focusNode: _focus,
                      name: s.edTextBox,
                      hint: s.pptxType,
                      readOnly: widget.busy,
                      onSubmitted: (_) => _canvas.currentState?.focusItem(selected),
                      onEscape: () => _canvas.currentState?.focusItem(selected),
                      onChanged: (value) {
                        draft.update(object.element, text: value);
                        widget.changed(typing: true);
                      },
                    ),
                    const SizedBox(height: MpSpace.s1),
                    Segmented<bool>(
                      values: [(false, s.pptxDark), (true, s.pptxLight)],
                      selected: inserted.light,
                      onSelect: widget.busy
                          ? null
                          : (light) {
                              draft.update(object.element, light: light);
                              widget.changed();
                            },
                    ),
                    const SizedBox(height: MpSpace.s1),
                  ],
                  Row(
                    children: [
                      Expanded(child: Text(s.edPosition, style: t.label)),
                      MpButton(
                        icon: MpIcons.reset,
                        tooltip: s.deckRestoreObjectTip,
                        kind: ButtonKind.quiet,
                        onPressed: widget.busy || !draft.changes.containsKey(object.element)
                            ? null
                            : () {
                                draft.change(object.element, null);
                                widget.changed();
                              },
                      ),
                    ],
                  ),
                  const SizedBox(height: MpSpace.s0),
                  OutputBoxFields(
                    rect: rect,
                    canvas: _canvas,
                    keepRatio: object.kind != DeckLayer_Kind.SHAPE,
                    onChanged: widget.busy ? null : (r) => _place(object, r, size),
                  ),
                  if (object.kind != DeckLayer_Kind.SHAPE)
                    Padding(
                      padding: const EdgeInsets.only(top: MpSpace.s1),
                      child: Text(s.pptxLinked, style: t.caption),
                    ),
                  if (rect.left < -1 || rect.top < -1 || rect.right > size.width + 1 || rect.bottom > size.height + 1)
                    Semantics(
                      liveRegion: true,
                      child: Text(s.pptxOutside, style: t.caption.copyWith(color: t.c.warn)),
                    ),
                  const SizedBox(height: MpSpace.s2),
                  if (!object.removable) Text(s.pptxProtected, style: t.caption),
                ],
                Text(object == null ? s.pptxSelect : s.pptxMove, style: t.caption),
                if (object != null) ...[
                  const SizedBox(height: MpSpace.s1),
                  Text(s.pptxKeys, style: t.caption),
                ],
              ],
            ),
          ),
        ],
      ],
    );
    return _split(size.aspectRatio, surface, controls);
  }

  Widget _split(double aspect, Widget surface, Widget controls) {
    final t = MpTheme.of(context);
    final preview = ColoredBox(
      color: t.c.bgMat,
      child: Center(child: surface),
    );
    return LayoutBuilder(
      builder: (context, box) {
        final side = (254 * t.textScale).clamp(254.0, 332.0);
        if (box.maxWidth - side < 390) {
          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(height: (box.maxWidth / aspect).clamp(146.0, 310.0), child: preview),
                const SizedBox(height: MpSpace.s2),
                controls,
              ],
            ),
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: preview),
            const SizedBox(width: MpSpace.s3),
            SizedBox(
              width: side,
              child: SingleChildScrollView(child: controls),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context), s = S.of(context);
    return FutureBuilder<DeckPagePreview>(
      future: _page,
      initialData: widget.cached,
      builder: (context, result) {
        if (result.data case final page?) {
          return TweenAnimationBuilder<double>(
            tween: Tween(begin: .6, end: 1),
            duration: t.dur(MpMotion.durMenu),
            curve: MpMotion.easeOut,
            child: _editor(page),
            builder: (_, opacity, child) => Opacity(opacity: opacity, child: child),
          );
        }
        // Keep the actual imported slide and navigation in place while the
        // booth prepares the layers. Only the controls need a busy indicator.
        final status = result.hasError
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Semantics(liveRegion: true, child: Text(s.pptxFailed, style: t.body)),
                  const SizedBox(height: MpSpace.s2),
                  MpButton(
                    tooltip: s.previewRetryTip,
                    icon: MpIcons.reset,
                    label: s.layoutRefresh,
                    onPressed: () => setState(() { _page = _open(refresh: true, serial: ++_serial); }),
                  ),
                ],
              )
            : Semantics(
                liveRegion: true,
                child: Row(
                  children: [
                    MpActivity(color: t.c.accent),
                    const SizedBox(width: MpSpace.s1),
                    Flexible(child: Text(s.pptxLoading, style: t.body)),
                  ],
                ),
              );
        return _split(16 / 9, widget.poster, status);
      },
    );
  }
}
