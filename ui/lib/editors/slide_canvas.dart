import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide Element;

import '../api/pb/api.pb.dart' hide Align, Image;
import '../api/pb/api.pb.dart' as pb show Image;
import '../api/pb/api.pb.dart' as pb show Align;
import '../design/icons.dart';
import '../design/layout.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../edit/edit_controller.dart';
import '../l10n/strings.dart';
import '../platform/windows.dart' show pickPicture;
import '../settings/fields.dart';
import '../settings/setup.dart';
import '../show/air_pane.dart' show programScreen;
import '../show/keys.dart';
import '../show/output_status.dart' show screenLabel;
import '../show/playlist_pane.dart' show Watch;
import '../show/slide_tile.dart' show OnAirTag;
import '../state/show.dart' show Note, StatusNote;
import '../state/slides.dart' show deckFormat, slideKind, slidesInOrder;
import 'canvas.dart';
import 'draw.dart';
import 'fields.dart';
import 'font_picker.dart';
import 'look_editor.dart' show OutputColourWell;
import 'layout.dart';
import 'output_picture.dart';
import 'look_editor.dart' show audience, broadcastOutputId, cardPreset, ownLayout, lowerThird, presetLabel, screenLayers;

/// The slide canvas (Edit, docs/ui/editors.md 3): pictures and text boxes of a designed slide, saved as
/// you go; on air, a change reaches the screens when it is finished (decision E5): a drop, a field,
/// a finished word, or 1 s after the last nudge. Never half way through a drag.
class SlideCanvasPane extends StatefulWidget {
  const SlideCanvasPane({super.key, required this.edit, required this.setup, this.onOpenLayout, this.item, this.segment, this.allowPrivate = false});
  final EditController edit;
  final SetupController setup;
  final PresentationItem? item;
  final SegmentMedia? segment;
  final bool allowPrivate;
  final void Function(String screen, int page, String? preset)? onOpenLayout;

  @override
  State<SlideCanvasPane> createState() => SlideCanvasPaneState();
}

class SlideCanvasPaneState extends State<SlideCanvasPane> {
  var _slide = 0;
  var _sel = 0;
  var _safe = true;
  var _showPreviews = false;
  String? _mask = '';
  (String, int, Rect)? _drag;

  /// The text box a style or place change was made to, as it was: "Same change there" offers it.
  (String, int, TextBox)? _offer;
  // each step: the selection then, and the slides' elements as they were
  final _undo = <(int, List<(String, List<Element>)>)>[], _redo = <(int, List<(String, List<Element>)>)>[];
  String? _merge;
  var _mergedAt = DateTime(0);
  final _canvas = GlobalKey<EditCanvasState>();
  final _root = FocusNode(debugLabel: 'slide canvas');
  final _textFocus = FocusNode(debugLabel: 'Slide text');

  EditController get e => widget.edit;

  @override
  void initState() {
    super.initState();
    if (e.canvasSlide != null) _slide = _slides.indexWhere((sl) => sl.id == e.canvasSlide);
    e.id.addListener(_opened);
    if (widget.setup.looks.value == null) widget.setup.loadLooks();
    if (widget.setup.usage.value == null) widget.setup.loadUsage();
  }

  @override
  void dispose() {
    e.id.removeListener(_opened);
    _root.dispose();
    _textFocus.dispose();
    super.dispose();
  }

  void _opened() => setState(() {
    _slide = _sel = 0;
    _drag = null;
    _offer = null;
    _undo.clear();
    _redo.clear();
  });

  List<Slide> get _slides => [for (final g in e.doc?.groups ?? const <Group>[]) ...g.slides];

  void _remember(List<String> slideIds, {String? merge}) {
    final now = DateTime.now();
    if (merge != null && merge == _merge && now.difference(_mergedAt) < const Duration(seconds: 1) && _undo.isNotEmpty) {
      _mergedAt = now;
      return;
    }
    final byId = {for (final s in _slides) s.id: s};
    _undo.add((_sel, [for (final id in slideIds) if (byId[id] case final s?) (id, [for (final x in s.elements) x.deepCopy()])]));
    _redo.clear();
    _merge = merge;
    _mergedAt = now;
  }

  /// Changes the selected slide's elements: [finished] sends at once (a drop, a field); false waits for a
  /// pause. A drag only updates a private render request until the drop.
  void _change(void Function(List<Element>) f, {bool finished = true, String? merge, bool offer = false}) {
    final sl = _slides[_slide];
    _remember([sl.id], merge: merge);
    final before = _sel < sl.elements.length && sl.elements[_sel].hasText() ? sl.elements[_sel].text.deepCopy() : null;
    final els = [for (final x in sl.elements) x.deepCopy()];
    f(els);
    e.setElements(sl.id, els, finished: finished);
    if (offer && before != null && (_offer == null || _offer!.$1 != sl.id || _offer!.$2 != _sel)) {
      setState(() => _offer = (sl.id, _sel, before));
    } else if (!offer) {
      setState(() => _offer = null);
    }
  }

  void undo() => _step(_undo, _redo);
  void redo() => _step(_redo, _undo);

  void _step(List<(int, List<(String, List<Element>)>)> from, List<(int, List<(String, List<Element>)>)> to) {
    if (from.isEmpty) return;
    final (sel, back) = from.removeLast();
    final byId = {for (final s in _slides) s.id: s};
    to.add((_sel, [for (final (id, _) in back) if (byId[id] case final s?) (id, [for (final x in s.elements) x.deepCopy()])]));
    _sel = sel; // the selection comes back with the element
    for (final (id, els) in back) {
      e.setElements(id, els, finished: true);
    }
    _merge = null;
    setState(() => _offer = null);
    e.show.say(StatusNote(Note.editor, arg: S.of(context).edEditUndone));
  }

  /// The other slides with a text box in the same place of their drawing order. The prototype offers
  /// these: the spec's "same place and style" would miss the
  /// church's decks, whose boxes differ by a few pixels from slide to slide.
  List<Slide> _same() {
    final o = _offer;
    if (o == null) return const [];
    return [for (final s in _slides) if (s.id != o.$1 && o.$2 < s.elements.length && s.elements[o.$2].hasText()) s];
  }

  void _sameChange() {
    final o = _offer;
    if (o == null) return;
    final now = _slides.firstWhere((s) => s.id == o.$1).elements[o.$2].text;
    final others = _same();
    _remember([for (final s in others) s.id]);
    for (final s in others) {
      final els = [for (final x in s.elements) x.deepCopy()];
      final b = els[o.$2].text;
      b
        ..rect.clear()
        ..rect.addAll(now.rect)
        ..font = now.font
        ..size = now.size
        ..bold = now.bold
        ..allCaps = now.allCaps
        ..color.clear()
        ..color.addAll(now.color)
        ..align = now.align
        ..valign = now.valign;
      now.hasStroke() ? b.stroke = now.stroke.deepCopy() : b.clearStroke();
      e.setElements(s.id, els, finished: true);
    }
    setState(() => _offer = null);
    e.show.say(StatusNote(Note.editor, arg: S.of(context).edSameDone(others.length), undo: true, onUndo: () async => undo()));
  }

  void _addText() {
    final s = S.of(context);
    _change((els) => els.add(Element(
      text: TextBox(rect: [460, 440, 1000, 200], font: 'OpenSans-Bold', size: 60, color: [1, 1, 1, 1], align: pb.Align.ALIGN_CENTER, valign: VAlign.V_ALIGN_MIDDLE, text: s.edNewText),
    )));
    setState(() => _sel = _slides[_slide].elements.length - 1);
    _startText();
  }

  Future<void> _addPicture() async {
    final slide = _slides[_slide];
    final path = await pickPicture(S.of(context).edAddPic);
    if (!mounted || path == null || !identical(slide, _slides[_slide])) return;
    // pictures go behind the text, above the background picture
    final at = _slides[_slide].elements.indexWhere((x) => x.hasText());
    final i = at < 0 ? _slides[_slide].elements.length : at;
    _change((els) => els.insert(i, Element(image: pb.Image(rect: [560, 315, 800, 450], path: path, opacity: 1))));
    setState(() => _sel = i);
  }

  void _reorder(int dir) {
    final j = _sel + dir;
    if (j < 0 || j >= _slides[_slide].elements.length) return;
    _change((els) => els.insert(j, els.removeAt(_sel)));
    setState(() => _sel = j);
    _canvas.currentState?.focusItem(j);
  }

  void _delete() {
    final s = S.of(context);
    final el = _slides[_slide].elements[_sel];
    _change((els) => els.removeAt(_sel));
    setState(() => _sel = (_sel - 1).clamp(0, 1 << 20));
    e.show.say(StatusNote(Note.editor, arg: s.edDeleted(el.hasText() ? s.edTextBox : s.edPicture), undo: true, onUndo: () async => undo()));
  }

  void _startText() {
    final el = _slides[_slide].elements[_sel];
    if (!el.hasText()) return;
    // Type into one field. Drawing an EditableText on top of the server
    // image would lay out the same line again with the operator's fonts.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _textFocus.context == null) return;
      _textFocus.requestFocus();
      Scrollable.ensureVisible(_textFocus.context!);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  static final _boundary = RegExp(r'[\s.,;:!?…)\]"”’-]$');

  void _typed(String v) {
    _change((els) => els[_sel].text.text = v, finished: v.isEmpty || _boundary.hasMatch(v), merge: 'text $_sel');
  }

  KeyEventResult _key(KeyEvent ev) {
    if (ev is! KeyDownEvent) return KeyEventResult.ignored;
    final typing = FocusManager.instance.primaryFocus?.context?.findAncestorStateOfType<EditableTextState>() != null;
    if (typing) return KeyEventResult.ignored;
    final k = HardwareKeyboard.instance;
    if (Keys.undo.accepts(ev, k)) {
      undo();
      return KeyEventResult.handled;
    }
    if (Keys.redo.accepts(ev, k)) {
      redo();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) => Watch([e.model, e.show.air, widget.setup.looks, widget.setup.info, widget.setup.usage], (context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final lc = LayoutClass.current(context);
    final p = e.doc;
    final slides = _slides;
    if (p == null || slides.isEmpty) return const SizedBox.shrink();
    _slide = _slide.clamp(0, slides.length - 1);
    final sl = slides[_slide];
    _sel = sl.elements.isEmpty ? 0 : _sel.clamp(0, sl.elements.length - 1);
    final el = sl.elements.isEmpty ? null : sl.elements[_sel];

    // the look the slide shows in: its own choice, else the one its kind gets
    final kind = slideKind(p, sl);
    final own = sl.actions.where((a) => a.hasAudienceLook()).lastOrNull?.audienceLook;
    final card = widget.item;
    final resolved = cardPreset(widget.setup, kind, card ?? PresentationItem(), own, plainByDefault: p.library.toLowerCase() == 'liturgi');
    final look = resolved.look;
    final preset = ownLayout(card) || look == null || look.name.isEmpty ? null : look.name;
    final label = preset == null ? s.inspectorAppearance : presetLabel(s, preset);
    final autoName = preset == null || own == null || resolved.assigned != null ? null :
        cardPreset(widget.setup, kind, card ?? PresentationItem(), null).look?.name;
    final outs = widget.setup.info.value?.screensInUse.where((o) => o.name != 'BG Only').toList() ?? const <OutputScreen>[];
    ScreenLookInfo row(String id) => look?.screens.where((x) => x.screenId == id).firstOrNull ?? ScreenLookInfo(screenId: id, foreground: true, background: true);
    final broadcastId = broadcastOutputId(outs);
    bool isBroadcast(OutputScreen o) => !o.stage && (broadcastId == null ? lowerThird(row(o.id)) : o.id == broadcastId);
    final aud = [for (final o in outs) if (!o.stage && !isBroadcast(o)) o];
    final thirds = [for (final o in outs) if (isBroadcast(o)) o];
    final top = aud.where((o) => row(o.id).foreground && !row(o.id).background).firstOrNull;
    final below = aud.where((o) => row(o.id).background && !row(o.id).foreground).firstOrNull;
    final masks = widget.setup.usage.value?.masks ?? const <MaskInfo>[];
    final mask = _mask == '' ? masks.firstOrNull : masks.where((m) => m.name == _mask).firstOrNull;
    final maskLine = mask == null || mask.half.length != 4 ? null : (name: mask.name, half: Rect.fromLTRB(mask.half[0], mask.half[1], mask.half[2], mask.half[3]));
    final liveId = e.liveSlideId;
    final arranged = card == null ? slidesInOrder(p) : e.show.doc(p.id)?.orderForItem(card);
    final page = arranged?.indexWhere((r) => r.slide.id == sl.id) ?? -1;
    final onAir = liveId == sl.id;

    // warnings: past the safe area, under a mask the wall shows
    final warns = <String>[];
    if (el != null && el.hasText()) {
      final r = rectOf(el.text.rect);
      final past = [96 - r.left, r.right - 1824, 54 - r.top, r.bottom - 1026].fold<double>(0, (a, b) => b > a ? b : a);
      if (past > 0) warns.add(s.edSafeWarn(past.round()));
      // vMix keys the text output over the background one: a mask darkens text the wall shows only on an output that shows both
      final matters = aud.any((o) => row(o.id).foreground && row(o.id).props);
      if (maskLine != null && matters && !(maskLine.half.contains(r.topLeft) && maskLine.half.contains(r.bottomRight))) {
        warns.add(s.edMaskWarn(maskLine.name));
      }
    }

    Widget item(Element x) {
      return switch (x.whichKind()) {
        Element_Kind.text => DrawText(x.text),
        Element_Kind.image => DrawPicture(x.image.path, opacity: x.image.hasOpacity() ? x.image.opacity : 1),
        Element_Kind.video => DrawPicture(x.video.path),
        Element_Kind.shape => ColoredBox(color: modelColor(x.shape.color, const Color(0x00000000))),
        _ => const SizedBox.shrink(),
      };
    }

    Rect rectOfEl(Element x) => rectOf(switch (x.whichKind()) {
      Element_Kind.text => x.text.rect,
      Element_Kind.image => x.image.rect,
      Element_Kind.video => x.video.rect,
      Element_Kind.shape => x.shape.rect,
      _ => const <double>[],
    });
    void setRectOf(Element x, Rect r) {
      final l = switch (x.whichKind()) {
        Element_Kind.text => x.text.rect,
        Element_Kind.image => x.image.rect,
        Element_Kind.video => x.video.rect,
        _ => x.shape.rect,
      };
      l
        ..clear()
        ..addAll(listOf(r));
    }

    final output = programScreen(e.show.lib.value);
    final booth = widget.setup.core.protocolMinor >= 23 && output != null;
    // The main canvas edits the original slide. The output strip below it
    // applies the card, screen and segment exactly once.
    RenderOutput original(Slide page, int width) => RenderOutput(
      screenId: output!.id, width: width, title: p.name, slide: page,
      preset: DisplayPreset(look: LookInfo(screens: [
        ScreenLookInfo(screenId: output.id, foreground: true, background: true),
      ])),
    );
    var draft = sl;
    if (_drag case (final id, final i, final rect) when id == sl.id && i < sl.elements.length) {
      draft = sl.deepCopy();
      setRectOf(draft.elements[i], rect);
    }
    Widget surface(Widget? frame) => EditCanvas(
      key: _canvas,
      size: audience,
      label: s.edCanvasLabel(1920, 1080),
      safe: _safe,
      mask: maskLine,
      selected: sl.elements.isEmpty ? null : _sel,
      under: [
        Positioned.fill(child: ColoredBox(color: sl.background.length == 4 ? modelColor(sl.background) : const Color(0xFF000000))),
        if (frame != null) Positioned.fill(child: frame),
      ],
      items: [
        for (final x in sl.elements)
          CanvasItem(rect: rectOfEl(x), label: x.hasText() ? s.edTextBox : s.edPicture, child: frame == null ? item(x) : const SizedBox.shrink()),
      ],
      onSelect: (i) => setState(() => _sel = i),
      onCancelDrag: () => setState(() => _drag = null),
      onRect: (i, r, how) {
        if (how == CanvasChange.drag) {
          setState(() => _drag = (sl.id, i, r));
          return;
        }
        _drag = null;
        _change((els) => setRectOf(els[i], r), finished: how == CanvasChange.drop,
          merge: how == CanvasChange.key ? 'nudge $i' : null, offer: true);
      },
      onReorder: _reorder,
      onDelete: _delete,
      onEnter: _startText,
      onCanvasKey: (ev) {
        if (ev is! KeyDownEvent) return KeyEventResult.ignored;
        final k = HardwareKeyboard.instance;
        if (Keys.addText.accepts(ev, k)) {
          _addText();
          return KeyEventResult.handled;
        }
        if (Keys.addPicture.accepts(ev, k)) {
          _addPicture();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
    );

    final canvas = !booth ? surface(null) : DraftPicture(
      key: ValueKey(p.id), core: widget.setup.core, request: original(draft, 1280),
      dragging: _drag != null, editingSlide: true,
      waiting: DraftWaiting(child: Center(child: Text(s.outputLoading, style: t.subtitle))),
      builder: (context, frame, info, failed) {
        final note = failed ? s.layoutFailed : info?.mediaMissing == true ? s.layoutMissing :
            info?.textTooLarge == true ? s.layoutTextLarge :
            info != null && info.missingFonts.isNotEmpty ? s.layoutFontMissing(info.missingFonts.first) : null;
        return Column(children: [
          Expanded(child: Center(child: surface(frame))),
          SizedBox(height: t.height(18), child: note == null ? null : Semantics(liveRegion: true,
            child: MpTooltip(message: note, onlyWhenClipped: true,
              child: Text(note, style: t.caption.copyWith(color: t.c.warn), maxLines: 1, overflow: TextOverflow.ellipsis)))),
        ]);
      },
    );

    Widget thumbnail(RenderOutput request) => DraftPicture(
      core: widget.setup.core, request: request, delay: const Duration(milliseconds: 220), editingSlide: true,
      builder: (context, frame, info, failed) => frame ?? Center(child: MpIcon(
        failed ? MpIcons.warn : MpIcons.monitor, color: failed ? t.c.warn : t.c.text3)),
    );
    final segment = widget.segment;
    final path = card?.backgroundPath.isNotEmpty == true ? card!.backgroundPath :
        segment?.backgroundPath.isNotEmpty == true ? null :
        sl.actions.where((a) => a.hasMedia() && !a.media.foreground).lastOrNull?.media.path;
    const previewWidth = 200.0;
    Widget shot(OutputScreen screen, {OutputScreen? under}) {
      final name = under == null ? screenLabel(s, screen.name) : s.edOver(screenLabel(s, screen.name), screenLabel(s, under.name));
      final target = e.show.lib.value.screens.where((o) => o.id == screen.id).firstOrNull;
      final ratio = target != null && target.width > 0 && target.height > 0 ? target.width / target.height : 16 / 9;
      Widget layer(OutputScreen out) => thumbnail(RenderOutput(screenId: out.id, width: 400, slide: sl,
        title: p.name, preset: DisplayPreset(look: look), segment: segment, backgroundPath: path));
      return SizedBox(width: previewWidth, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(height: previewWidth * 9 / 16, child: Center(child: AspectRatio(aspectRatio: ratio,
          child: ColoredBox(color: const Color(0xff000000), child: Stack(fit: StackFit.expand, children: [
            if (booth) ...[
              if (under != null) layer(under) else if (screen.alpha) const Checker(),
              layer(screen),
            ] else if (look != null) CanvasFrame(size: audience, child: Stack(children: [
              if (under != null) ...screenLayers(look, row(under.id), sl),
              ...screenLayers(look, row(screen.id), sl, keyed: under == null && screen.alpha),
            ])),
          ]))))),
        const SizedBox(height: MpSpace.s0),
        Text(name, style: t.caption, maxLines: 1, overflow: TextOverflow.ellipsis),
      ]));
    }
    final shots = [
      if (top != null && below != null && (!booth || top.alpha)) ...[
        shot(top, under: below), for (final o in thirds) shot(o), shot(below),
      ] else for (final o in [...aud, ...thirds]) shot(o),
    ];
    final themed = look == null ? null : thirds.where((o) => row(o.id).foreground).firstOrNull;

    // A second row of output thumbnails can leave no room to edit the slide.
    // Keep the Live warning and preset shortcut beside the canvas at all sizes.
    final window = MediaQuery.sizeOf(context);
    final width = window.width - EdLayout.slides(lc) - EdLayout.props(lc) - 2 * EdLayout.pad - 2;
    final inInspector = window.height < 700 * t.textScale ||
        shots.length * (previewWidth + MpSpace.s2) > width + MpSpace.s2;
    final previewLabel = preset == null ? s.edPreview : s.edOnScreens(label);
    final previews = Wrap(spacing: MpSpace.s2, runSpacing: MpSpace.s1, children: shots);

    final centre = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (onAir) ...[
          Container(
            padding: const EdgeInsets.all(MpSpace.s2),
            decoration: BoxDecoration(
              color: t.highContrast ? t.c.bgRaised : Color.alphaBlend(t.c.live.withValues(alpha: 0.10), t.c.bgRaised),
              border: Border.all(color: t.c.live),
              borderRadius: BorderRadius.circular(MpRadius.card),
            ),
            child: Row(children: [const OnAirTag(), const SizedBox(width: MpSpace.s1), Expanded(child: Text(s.edOnAirSlide, style: t.body))]),
          ),
          const SizedBox(height: MpSpace.s1),
        ],
        Wrap(
          spacing: MpSpace.s0,
          runSpacing: MpSpace.s1,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            MpButton(label: s.edAddText, icon: MpIcons.text, keys: keyName(Keys.addText), tooltip: s.addTextTip, onPressed: _addText),
            MpButton(label: s.edAddPic, icon: MpIcons.image, keys: keyName(Keys.addPicture), tooltip: s.addPictureTip, onPressed: _addPicture),
            ...arrangeButtons(context, selected: _sel, count: sl.elements.length, alignToSafe: true,
              align: (how) => _canvas.currentState?.align(how), reorder: _reorder, delete: _delete),
            const SizedBox(width: MpSpace.s1),
            OverlayToggle(icon: MpIcons.safe, label: s.edSafe, on: _safe, onChanged: (v) => setState(() => _safe = v)),
            if (masks.isNotEmpty)
              SizedBox(
                width: 200,
                child: ChoiceMenu<String?>(
                  label: s.edMask,
                  values: [(null, s.edOff), for (final m in masks) (m.name, m.name)],
                  selected: mask?.name,
                  onSelect: (v) => setState(() => _mask = v),
                ),
              ),
          ],
        ),
        const SizedBox(height: MpSpace.s2),
        Expanded(
          child: LayoutBuilder(
            builder: (context, c) => Align(
              alignment: Alignment.topCenter,
              child: SizedBox(width: (c.maxHeight * 16 / 9).clamp(0.0, c.maxWidth), child: canvas),
            ),
          ),
        ),
        if (look != null) ...[
          const SizedBox(height: MpSpace.s2),
          if (!inInspector && shots.isNotEmpty) ...[
            SectionLabel(previewLabel, icon: MpIcons.layers),
            previews,
          ],
          if (themed != null) ...[
            const SizedBox(height: MpSpace.s1),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: MpSpace.s1,
              children: [
                MpIcon(MpIcons.broadcast, color: t.c.text2),
                if (preset != null) Text(s.edThemedOn(themed.name, label), style: t.caption),
                if (widget.onOpenLayout != null && page >= 0 && (preset != null || widget.allowPrivate))
                  MpButton(tooltip: preset == null ? s.editCardLayoutTip : s.editPresetTip(label), label: preset == null ? s.layoutOpen : s.layoutEditPreset(label), icon: MpIcons.pencil, onPressed: () {
                    e.canvasSlide = sl.id;
                    widget.onOpenLayout!(themed.id, page, preset);
                  }),
              ],
            ),
          ],
        ],
        const SizedBox(height: MpSpace.s2),
      ],
    );

    final props = <Widget>[
      PanelRow(label: s.displayPreset, child: Text(resolved.assigned != null || preset == null && look != null ? label :
        own != null ? s.edChosenHere(label) : s.edAutoNow(look == null ? '—' : label), style: t.body)),
      if (autoName != null && autoName.isNotEmpty && own != autoName)
        Padding(
          padding: const EdgeInsets.only(left: EdLayout.label, top: MpSpace.s0),
          child: Align(
            alignment: Alignment.centerLeft,
            child: MpButton(
              tooltip: s.useAutoTip(presetLabel(s, autoName)),
              label: s.edUseAuto(presetLabel(s, autoName)), wrapLabel: true,
              onPressed: () {
                final next = p.deepCopy();
                next.groups.expand((g) => g.slides).firstWhere((x) => x.id == sl.id).actions.removeWhere((a) => a.hasAudienceLook());
                e.model.value = next;
                e.edits.replace(next, finished: true);
              },
            ),
          ),
        ),
      if (inInspector && look != null && shots.isNotEmpty) ...[
        const SizedBox(height: MpSpace.s1),
        MpDisclosureRow(label: previewLabel, icon: MpIcons.layers, open: _showPreviews,
          onPressed: () => setState(() => _showPreviews = !_showPreviews)),
        MpReveal(visible: _showPreviews, child: previews),
      ],
      const SizedBox(height: EdLayout.gap),
      if (el != null) ..._elementProps(context, el, warns, p.name),
    ];

    return Focus(
      focusNode: _root,
      onKeyEvent: (_, ev) => _key(ev),
      child: ColoredBox(
        color: t.c.bgPanel,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: EdLayout.slides(lc),
              child: _Strip(
                title: p.name,
                library: p.hasDeck() ? deckFormat(p.deck) : p.library,
                liveId: liveId,
                preview: !booth ? null : (page) => AspectRatio(
                  aspectRatio: 16/9, child: thumbnail(original(page, 240))),
                slides: slides,
                selected: _slide,
                onSelect: (i) => setState(() {
                  _slide = i;
                  e.canvasSlide = slides[i].id;
                  _sel = 0;
                  _offer = null;
                  _drag = null;
                }),
              ),
            ),
            Container(width: 1, color: t.c.stroke),
            Expanded(child: Padding(padding: const EdgeInsets.fromLTRB(EdLayout.pad, EdLayout.pad, EdLayout.pad, 0), child: centre)),
            Container(width: 1, color: t.c.stroke),
            SizedBox(
              width: EdLayout.props(lc),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(EdLayout.pad),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(header: true, child: Text(s.edSlideN(_slide + 1, slides.length), style: t.subtitle)),
                    const SizedBox(height: MpSpace.s2),
                    ...props,
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  });

  List<Widget> _elementProps(BuildContext context, Element el, List<String> warns, String presentation) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final fonts = widget.setup.usage.value?.fonts ?? const <FontInfo>[];
    void style(void Function(TextBox) f) => _change((els) => f(els[_sel].text), offer: true);
    if (!el.hasText()) {
      final path = el.hasImage() ? el.image.path : el.hasVideo() ? el.video.path : '';
      final rawName = path.isEmpty ? '—' : path.split(RegExp(r'[\\/]')).last;
      final isUuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}(\.[^.]+)?$', caseSensitive: false).hasMatch(rawName);
      final ext = rawName.contains('.') ? rawName.split('.').last.toUpperCase() : '';
      final displayName = isUuid ? (ext.isEmpty ? s.edPicture : '${s.edPicture} ($ext)') : rawName;
      return [
        SectionLabel(s.edPicture),
        PanelRow(label: s.edFile, child: MpTooltip(message: rawName, onlyWhenClipped: !isUuid,
          child: Text(displayName, style: t.body, maxLines: 1, overflow: TextOverflow.ellipsis))),
        if (el.hasImage())
          Padding(
            padding: const EdgeInsets.only(left: EdLayout.label, bottom: MpSpace.s1),
            child: Align(
              alignment: Alignment.centerLeft,
              child: MpButton(
                tooltip: s.replaceTip,
                label: s.edReplace,
                onPressed: () async {
                  final item = _slides[_slide].elements[_sel];
                  final picked = await pickPicture(s.edReplace);
                  if (!mounted || picked == null || _sel < 0 || _sel >= _slides[_slide].elements.length) return;
                  if (identical(item, _slides[_slide].elements[_sel])) _change((els) => els[_sel].image.path = picked);
                },
              ),
            ),
          ),
        if (el.hasImage())
          PanelRow(
            label: s.edOpacity,
            child: NumberField(
              value: (el.image.hasOpacity() ? el.image.opacity : 1) * 100,
              name: s.edOpacity,
              unit: '%',
              min: 0,
              max: 100,
              onCommit: (v) => _change((els) => els[_sel].image.opacity = v / 100),
            ),
          ),
        if (el.hasImage())
          PanelRow(label: s.edPosition, child: RectFields(rect: rectOf(el.image.rect), onChanged: (r) => _change((els) => els[_sel].image.rect..clear()..addAll(listOf(r))))),
      ];
    }
    final b = el.text;
    final font = fonts.where((f) => f.name == b.font).firstOrNull;
    final same = _same();
    return [
      SectionLabel('${s.edTextBox} · ${s.edEnterEdit}'),
      EditorTextArea(
        key: ValueKey('${_slides[_slide].id} $_sel'),
        text: b.text, focus: _textFocus, onEscape: () => _canvas.currentState?.focusItem(_sel),
        name: s.edTextBox,
        onChanged: _typed,
      ),
      const SizedBox(height: MpSpace.s1),
      PanelRow(
        label: s.edFont,
        child: FontPicker(
          core: widget.setup.core, fonts: fonts, selected: b.font, sample: b.text, bold: b.bold, italic: b.italic, caps: b.allCaps,
          onSelect: (v) => style((x) => x.font = v),
        ),
      ),
      if (font != null && !font.installed) WarnLine(s.edNotInstalled),
      PanelRow(label: s.edSize, child: NumberField(value: b.size, name: s.edSize, unit: 'px', min: 8, max: 300, onCommit: (v) => style((x) => x.size = v))),
      Padding(padding: const EdgeInsets.only(bottom: MpSpace.s1),
        child: MpSwitch(value: b.allCaps, label: s.edCaps, onChanged: (v) => style((x) => x.allCaps = v))),
      OutputColourWell(header: (well) => PanelRow(label: s.edColour, child: well), color: b.color, onChanged: (c) => style((x) => x.color..clear()..addAll(c))),
      PanelRow(
        label: s.edOutline,
        child: NumberField(
          value: b.hasStroke() ? b.stroke.width : 0,
          name: s.edOutline,
          unit: 'px',
          min: 0,
          max: 12,
          onCommit: (v) => style((x) => v <= 0 ? x.clearStroke() : x.stroke = Stroke(width: v, color: x.hasStroke() && x.stroke.color.isNotEmpty ? x.stroke.color : [0, 0, 0, 1])),
        ),
      ),
      PanelRow(
        label: s.edAlign,
        child: Segmented<pb.Align>(
          values: [(pb.Align.ALIGN_LEFT, s.edLeft), (pb.Align.ALIGN_CENTER, s.edCentre), (pb.Align.ALIGN_RIGHT, s.edRight)],
          selected: b.align,
          onSelect: (v) => style((x) => x.align = v),
        ),
      ),
      PanelRow(
        label: s.edValign,
        child: Segmented<VAlign>(
          values: [(VAlign.V_ALIGN_TOP, s.edTop), (VAlign.V_ALIGN_MIDDLE, s.edMiddle), (VAlign.V_ALIGN_BOTTOM, s.edBottom)],
          selected: b.valign,
          onSelect: (v) => style((x) => x.valign = v),
        ),
      ),
      PanelRow(label: s.edPosition, child: RectFields(rect: rectOf(b.rect), onChanged: (r) => style((x) => x.rect..clear()..addAll(listOf(r))))),
      for (final w in warns) WarnLine(w),
      if (same.isNotEmpty) ...[
        const SizedBox(height: MpSpace.s1),
        Text(s.edSameBox(same.length, presentation), style: t.body),
        const SizedBox(height: MpSpace.s0),
        Align(alignment: Alignment.centerLeft, child: MpButton(tooltip: s.sameChangeTip, label: s.edSameChange, onPressed: _sameChange)),
      ],
    ];
  }
}

/// The presentation's slides as small pictures, a listbox.
class _Strip extends StatefulWidget {
  const _Strip({this.preview, required this.title, required this.library, required this.slides,
    required this.selected, required this.liveId, required this.onSelect});
  final Widget Function(Slide slide)? preview;
  final String title, library;
  final String? liveId;
  final List<Slide> slides;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  State<_Strip> createState() => _StripState();
}

class _StripState extends State<_Strip> {
  final _scroll = ScrollController();
  final _focus = FocusNode(debugLabel: 'Slide thumbnails');
  double _extent = 0, _height = 0;
  int _last = -1;

  @override
  void dispose() {
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // Follow the actual selection, including when the inspector opens on a
  // page far below the first viewport. Scrolling by hand stays undisturbed.
  void _follow(double extent, double height) {
    if (_last == widget.selected && _extent == extent && _height == height) return;
    _last = widget.selected;
    _extent = extent;
    _height = height;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final pos = _scroll.position;
      final top = _last * _extent;
      final bottom = top + _extent - pos.viewportDimension;
      final offset = top < pos.pixels ? top : bottom > pos.pixels ? bottom : pos.pixels;
      if (offset != pos.pixels) _scroll.jumpTo(offset.clamp(pos.minScrollExtent, pos.maxScrollExtent));
    });
  }

  KeyEventResult _navigate(FocusNode _, KeyEvent event) {
    if (event is KeyUpEvent || HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isAltPressed) {
      return KeyEventResult.ignored;
    }
    final page = (_height / _extent).floor().clamp(1, widget.slides.length);
    final next = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowDown => widget.selected + 1,
      LogicalKeyboardKey.arrowUp => widget.selected - 1,
      LogicalKeyboardKey.pageDown => widget.selected + page,
      LogicalKeyboardKey.pageUp => widget.selected - page,
      LogicalKeyboardKey.home => 0,
      LogicalKeyboardKey.end => widget.slides.length - 1,
      _ => null,
    };
    if (next == null) return KeyEventResult.ignored;
    final i = next.clamp(0, widget.slides.length - 1);
    if (i != widget.selected) widget.onSelect(i);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final slides = widget.slides;
    return Padding(
      padding: const EdgeInsets.all(MpSpace.s1),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        MpTooltip(message: widget.title, onlyWhenClipped: true,
          child: Text(widget.title, style: t.bodyStrong, maxLines: 2, overflow: TextOverflow.ellipsis)),
        if (widget.library.isNotEmpty) Text(widget.library, style: t.caption, maxLines: 1, overflow: TextOverflow.ellipsis),
        const SizedBox(height: MpSpace.s1),
        Expanded(child: LayoutBuilder(builder: (context, box) {
          final number = t.height(4.0 + slides.length.toString().length.clamp(2, 5) * 8);
          final extent = (box.maxWidth - number - 2 * MpSpace.s0) * 9 / 16 + 2 * MpSpace.s0 + MpSpace.s1;
          _follow(extent, box.maxHeight);
          // One tab stop for the strip. Repeated keys move from the selected
          // page, including when the first tile has been recycled.
          return Focus(
            focusNode: _focus, onKeyEvent: _navigate,
            onFocusChange: (_) => setState(() {}),
            child: Semantics(label: s.edSlideN(widget.selected + 1, slides.length), liveRegion: _focus.hasFocus,
              child: ExcludeFocus(child: ListView.builder(
                controller: _scroll, itemExtent: extent, itemCount: slides.length,
                itemBuilder: (_, i) {
                  final sl = slides[i];
                  final selected = i == widget.selected;
                  final live = sl.id == widget.liveId;
                  return Pressable(
                    onPressed: () {
                      _focus.requestFocus();
                      if (!selected) widget.onSelect(i);
                    },
                    selected: selected,
                    semanticLabel: [s.edSlideN(i + 1, slides.length), if (live) s.live].join(', '),
                    builder: (context, st) => FocusRing(
                      show: selected && _focus.hasFocus,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: MpSpace.s1),
                        padding: const EdgeInsets.all(MpSpace.s0),
                        decoration: BoxDecoration(
                          color: st.pressed ? t.c.bgControlPress : selected ? t.c.select : st.hovered ? t.c.bgControl : null,
                          borderRadius: BorderRadius.circular(MpRadius.control),
                        ),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          SizedBox(width: number, child: Text('${i + 1}', style: t.caption)),
                          Expanded(child: Stack(fit: StackFit.expand, children: [
                            widget.preview?.call(sl) ?? CanvasFrame(
                              size: audience,
                              child: ColoredBox(color: const Color(0xFF000000),
                                child: Stack(children: [for (final e in sl.elements) positioned(e)])),
                            ),
                            if (live) Positioned(right: 0, bottom: 0, child: ExcludeSemantics(child: const OnAirTag())),
                          ])),
                        ]),
                      ),
                    ),
                  );
                },
              ))),
          );
        })),
        const SizedBox(height: MpSpace.s0),
        Text(s.edSavedAsYouGo, style: t.caption),
      ]),
    );
  }
}
