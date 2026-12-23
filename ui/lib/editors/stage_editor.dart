import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide Element;

import '../api/pb/api.pb.dart' hide Align;
import '../api/pb/api.pb.dart' as pb show Align, Image;
import '../api/client.dart' show CoreError;
import '../design/icons.dart';
import '../design/layout.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../platform/windows.dart' show pickPicture;
import '../settings/fields.dart';
import '../show/output_status.dart' show screenLabel;
import '../state/show.dart' show Note, StatusNote;
import '../settings/setup.dart';
import '../show/playlist_pane.dart' show MpActionMenu, Watch;
import 'canvas.dart';
import 'draft_words.dart';
import 'drafts.dart';
import 'draw.dart';
import 'fields.dart';
import 'font_picker.dart';
import 'look_editor.dart' show OutputColourWell;
import 'layout.dart';
import 'look_editor.dart' show ChangeList, kindName;
import 'stage_draw.dart';

/// Screens, Stage layouts: one stage layout on a canvas the size of the stage screen that shows it
/// (decision E4: after the cutover the layout is that size, so what is placed is what the projector
/// shows), its elements front first, and the selected element's properties. Waits for Apply.
class StageEditor extends StatefulWidget {
  const StageEditor({super.key, required this.drafts, required this.layoutId, required this.locked});
  final Drafts drafts;
  final String layoutId;
  final bool locked;

  @override
  State<StageEditor> createState() => _StageEditorState();
}

class _StageEditorState extends State<StageEditor> {
  var _sel = 0;
  var _onScreen = true; // seen on the stage screen, not at the layout's own size
  var _safe = false;
  var _message = true;
  final _canvas = GlobalKey<EditCanvasState>();
  final _elements = ScrollController();

  @override
  void dispose() {
    _elements.dispose();
    super.dispose();
  }

  void _select(int index) {
    setState(() => _sel = index);
    // Canvas selection, Add and reordering can all move beyond the visible rows.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_elements.hasClients || _sel != index) return;
      final pos = _elements.position;
      final height = MpTheme.of(context).height(_ElementList.rowHeight);
      final start = index * height;
      final end = start + height - pos.viewportDimension;
      if (start < pos.pixels) {
        pos.jumpTo(start.clamp(0.0, pos.maxScrollExtent));
      } else if (end > pos.pixels) {
        pos.jumpTo(end.clamp(0.0, pos.maxScrollExtent));
      }
    });
  }

  Drafts get d => widget.drafts;
  SetupController get setup => d.setup;

  @override
  void didUpdateWidget(StageEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.layoutId != widget.layoutId) _sel = 0;
  }

  /// The stage screen this layout is drawn on: a drawn one that starts on it or picks it, else the
  /// first drawn stage screen.
  OutputScreen? _screen(String name) {
    final outs = setup.info.value?.screensInUse ?? const <OutputScreen>[];
    final drawn = outs.where((o) => o.stage && o.output != 'none');
    final auto = setup.info.value?.autoLearned ?? const <KindChoice>[];
    return drawn.where((o) => o.stageLayout == name || auto.any((k) => k.screenId == o.id && k.name == name)).firstOrNull ?? drawn.firstOrNull;
  }

  @override
  Widget build(BuildContext context) => Watch([setup.looks, setup.usage, setup.info, setup.show.docsVersion, setup.show.timers, d], (context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final lc = LayoutClass.current(context);
    final base = d.appliedStage(widget.layoutId);
    if (base == null) return const SizedBox.shrink();
    final draft = d.stage(widget.layoutId)!;
    final locked = widget.locked;
    final outs = setup.info.value?.screensInUse ?? const <OutputScreen>[];
    final screen = _screen(base.name);
    final lw = draft.size.length == 2 && draft.size[0] > 0 ? draft.size[0] : 1920.0;
    final lh = draft.size.length == 2 && draft.size[1] > 0 ? draft.size[1] : 1080.0;
    final same = screen == null || (screen.width == lw.round() && screen.height == lh.round());
    final onScreen = _onScreen && !same;
    final (sx, sy) = onScreen ? (screen.width / lw, screen.height / lh) : (1.0, 1.0);
    final ts = sx < sy ? sx : sy;
    final size = Size(lw * sx, lh * sy);
    final sel = draft.elements.isEmpty ? -1 : _sel.clamp(0, draft.elements.length - 1);
    final sources = setup.show.lib.value.contentScreens.where((o) => !o.stage);
    final names = {for (final o in outs) o.id: screenLabel(s, o.name), for (final o in sources) o.id: screenLabel(s, o.name)};

    // samples: the slides of a presentation of the kind this layout is automatic for
    final auto = setup.info.value?.autoLearned ?? const <KindChoice>[];
    final kinds = [for (final k in auto) if (screen != null && k.screenId == screen.id && k.name == base.name) k.kind];
    final usage = setup.usage.value;
    final typical = usage?.looks.where((u) => kinds.contains(u.autoKind) && u.typical.isNotEmpty).firstOrNull?.typical;
    final slides = [
      for (final r in typical == null ? const [] : setup.show.doc(typical)?.order ?? const [])
        if (r.slide.elements.any((e) => (e.hasText() && e.text.text.trim().isNotEmpty) || e.hasImage())) r.slide,
    ];
    final at = slides.length > 3 ? 2 : 0;
    final samples = StageSamples(
      boothSecond: setup.show.boothSecond,
      current: slides.elementAtOrNull(at),
      next: slides.elementAtOrNull(at + 1),
      timers: {for (final x in setup.show.timers.value) x.name: x.seconds},
      message: _message,
    );

    // where it applies
    final counts = {for (final k in usage?.kinds ?? const <KindCount>[]) k.kind: k.slides};
    final unsent = outs.where((o) => o.stage && o.output == 'none' && o.stageLayout == base.name).firstOrNull;
    final use = kinds.isNotEmpty
        ? kinds.map((k) => s.edStageUse(kindName(s, k), counts[k] ?? 0)).join(' ')
        : (unsent != null ? s.edStageUnsent(unsent.name) : s.edStageNoUse);
    final changes = d.stageChanges(base.id, (k, [a = '', b = '']) {
      if (k == 'element') {
        final i = int.tryParse(a) ?? 0;
        return i < draft.elements.length ? stageElementName(s, draft.elements[i], screen: (id) => names[id] ?? id) : a;
      }
      return draftWord(s, k, a, b);
    });

    void edit(void Function(StageLayoutInfo) f, {String? merge}) => d.editStage(base, f, merge: merge);
    void setRect(int i, Rect r) => edit((x) {
      final back = Rect.fromLTWH(r.left / sx, r.top / sy, r.width / sx, r.height / sy);
      final e = x.elements[i];
      e.rect
        ..clear()
        ..addAll(listOf(back));
      if (e.hasElement() && e.element.hasText()) {
        e.element.text.rect
          ..clear()
          ..addAll(listOf(back));
      } else if (e.hasElement() && e.element.hasImage()) {
        e.element.image.rect..clear()..addAll(listOf(back));
      }
    }, merge: 'rect $i');
    void reorder(int dir) {
      final j = sel + dir;
      if (sel < 0 || j < 0 || j >= draft.elements.length) return;
      edit((x) {
        final e = x.elements.removeAt(sel);
        x.elements.insert(j, e);
      });
      _select(j);
    }

    void delete() {
      if (sel < 0) return;
      final name = stageElementName(s, draft.elements[sel], screen: (id) => names[id] ?? id);
      edit((x) => x.elements.removeAt(sel));
      _select((sel - 1).clamp(0, 1 << 20));
      setup.show.say(StatusNote(Note.editor, arg: s.edDeleted(name), undo: true, onUndo: () async => d.undo()));
    }

    void add(StageLink link) {
      final text = link.hasSlideImage() || link.hasOutputScreen()
          ? null
          : Element(
              text: TextBox(
                font: 'OpenSans-Bold',
                size: 60,
                color: [1, 1, 1, 1],
                align: pb.Align.ALIGN_CENTER,
                valign: VAlign.V_ALIGN_MIDDLE,
                scale: TextScale.TEXT_SCALE_GROW_AND_SHRINK,
                text: link.hasNone() ? s.edALabel : '',
              ),
            );
      final r = [lw * 0.34, lh * 0.36, lw * 0.31, lh * 0.28];
      text?.text.rect.addAll(r);
      edit((x) => x.elements.add(StageElementInfo(rect: r, link: link, element: text)));
      _select(draft.elements.length);
    }

    final timers = setup.show.lib.value.timers;
    final adds = <(String, StageLink)>[
      (s.edACur, StageLink(slideText: SlideTextLink())),
      (s.edANext, StageLink(slideText: SlideTextLink(next: true))),
      (s.edACurPic, StageLink(slideImage: false)),
      (s.edANextPic, StageLink(slideImage: true)),
      for (final n in timers) (s.edATimer(n), StageLink(timer: n)),
      (s.edAClock, StageLink(clock: Empty())),
      (s.edAMsg, StageLink(message: Empty())),
      for (final o in sources) (s.edAOut(screenLabel(s, o.name)), StageLink(outputScreen: o.id)),
      (s.edALabel, StageLink(none: Empty())),
    ];

    final canvas = EditCanvas(
      key: _canvas,
      size: size,
      label: s.edCanvasLabel(size.width.round(), size.height.round()),
      editable: !locked,
      safe: _safe,
      alignToSafe: false,
      selected: sel < 0 ? null : sel,
      under: [Positioned.fill(child: ColoredBox(color: draft.background.length == 4 ? modelColor(draft.background) : const Color(0xFF000000)))],
      items: [
        for (final e in draft.elements)
          CanvasItem(
            rect: Rect.fromLTWH(e.rect[0] * sx, e.rect[1] * sy, e.rect[2] * sx, e.rect[3] * sy),
            layoutRect: rectOf(e.rect),
            label: stageElementName(s, e, screen: (id) => names[id] ?? id),
            child: stageElementView(e, ts, samples, rect: Rect.fromLTWH(0, 0, e.rect[2] * sx, e.rect[3] * sy)),
          ),
      ],
      onSelect: _select,
      onRect: (i, r, how) => setRect(i, r),
      onReorder: reorder,
      onDelete: delete,
    );

    final sizes = !same ? [(true, s.edSeenScreen(screenLabel(s, screen.name), screen.width, screen.height)),
      (false, s.edSeenLayout(lw.round(), lh.round()))] : <(bool, String)>[];
    final toolbar = Wrap(
      spacing: MpSpace.s0,
      runSpacing: MpSpace.s1,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (!locked) MpActionMenu(
          label: s.edAdd, icon: MpIcons.plus,
          trigger: (focus, toggle) => MpButton(focusNode: focus, tooltip: s.addToStageTip, label: s.edAdd,
            icon: MpIcons.plus, onPressed: toggle),
          items: (close) => [
            if (setup.core.protocolMinor >= 14)
              MpButton(tooltip: s.stagePictureTip, label: s.edPicture, icon: MpIcons.image, kind: ButtonKind.ghost, expand: true, onPressed: () async {
                close();
                final file = await pickPicture(s.edChoosePicture);
                if (!mounted || widget.locked || file == null) return;
                try {
                  final path = await setup.show.importMedia(file, background: true);
                  if (!mounted || widget.locked) return;
                  final rect = [lw * 0.2, lh * 0.2, lw * 0.6, lh * 0.6];
                  edit((x) => x.elements.add(StageElementInfo(rect: rect, link: StageLink(none: Empty()),
                    element: Element(image: pb.Image(rect: rect, path: path, opacity: 1)))));
                  _select(draft.elements.length);
                } on CoreError catch (e) {
                  if (mounted) setup.show.say(StatusNote(Note.refused, arg: e.message));
                }
              }),
            for (final (name, link) in adds)
              MpButton(
                tooltip: s.addItemTip(name),
                label: name,
                kind: ButtonKind.ghost,
                expand: true,
                onPressed: () {
                  close();
                  add(link);
                },
              ),
          ],
        ),
        if (!locked) ...arrangeButtons(
          context, selected: sel, count: draft.elements.length, alignToSafe: false,
          align: (how) => _canvas.currentState?.align(how),
          reorder: reorder,
          delete: delete,
        ),
        if (!locked) const SizedBox(width: MpSpace.s1),
        if (!same && lc.compact)
          ChoiceMenu<bool>(label: s.edPreview, width: 226, values: sizes, selected: _onScreen,
            onSelect: (v) => setState(() => _onScreen = v))
        else if (!same)
          SizedBox(
            width: 380,
            child: Segmented<bool>(
              values: sizes,
              selected: _onScreen,
              onSelect: (v) => setState(() => _onScreen = v),
            ),
          ),
        OverlayToggle(icon: MpIcons.safe, label: s.edSafe, on: _safe, onChanged: (v) => setState(() => _safe = v)),
        OverlayToggle(icon: MpIcons.chat, label: s.edSampleMsg, on: _message, onChanged: (v) => setState(() => _message = v)),
      ],
    );

    final centre = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          MpIcon(MpIcons.stage, color: t.c.text2),
          const SizedBox(width: MpSpace.s1),
          Expanded(child: Text(use, style: t.bodyStrong)),
        ]),
        if (changes.isNotEmpty) ...[
          const SizedBox(height: MpSpace.s1),
          ConstrainedBox(constraints: BoxConstraints(maxHeight: t.height(lc.compact ? 68 : 112)),
            child: SingleChildScrollView(primary: false, child: ChangeList(changes))),
        ],
        SizedBox(height: lc.compact ? MpSpace.s1 : EdLayout.gap),
        toolbar,
        SizedBox(height: lc.compact ? MpSpace.s1 : EdLayout.gap),
        Expanded(
          child: LayoutBuilder(
            builder: (context, c) {
              final w = (c.maxHeight * size.width / size.height).clamp(0.0, c.maxWidth);
              return Align(alignment: Alignment.topCenter, child: SizedBox(width: w, child: canvas));
            },
          ),
        ),
        const SizedBox(height: MpSpace.s1),
        Text(
          onScreen
              ? s.edStretch(screenLabel(s, screen.name), (sx * 100).round(), (sy * 100).round(), (ts * 100).round())
              : (screen != null && same ? s.edAsShown(screenLabel(s, screen.name), screen.width, screen.height) : ''),
          style: t.caption,
        ),
      ],
    );

    final elements = SingleChildScrollView(
      key: ValueKey(widget.layoutId), controller: _elements, reverse: true,
      child: _ElementList(
        names: [for (final e in draft.elements) (stageElementIcon(e), stageElementName(s, e, screen: (id) => names[id] ?? id))],
        selected: sel,
        onSelect: (i) {
          _select(i);
          _canvas.currentState?.focusItem(i);
        },
        onMove: locked ? null : reorder,
      ),
    );
    final side = LayoutBuilder(builder: (context, bounds) {
      // Keep whole rows above the divider. A short list leaves more room for properties.
      final row = t.height(_ElementList.rowHeight);
      final rows = (bounds.maxHeight * .4 / row).round();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionLabel('${s.edElements} · ${s.edFrontFirst}', icon: MpIcons.layers),
          if (sel < 0) Expanded(child: elements) else ...[
            ConstrainedBox(constraints: BoxConstraints(maxHeight: row * rows), child: elements),
            Container(height: 1, color: t.c.stroke, margin: const EdgeInsets.only(top: MpSpace.s0, bottom: MpSpace.s1)),
            Expanded(child: SingleChildScrollView(primary: false,
              child: _props(context, draft.elements[sel], sel, ts, screen, names, sources, locked, edit))),
          ],
        ],
      );
    });

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: Padding(padding: const EdgeInsets.only(right: EdLayout.gap, bottom: EdLayout.gap), child: centre)),
        SizedBox(width: EdLayout.stageSide(lc), child: side),
      ],
    );
  });

  Widget _props(
    BuildContext context,
    StageElementInfo e,
    int i,
    double ts,
    OutputScreen? screen,
    Map<String, String> names,
    Iterable<ScreenInfo> sources,
    bool locked,
    void Function(void Function(StageLayoutInfo), {String? merge}) edit,
  ) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final fonts = setup.usage.value?.fonts ?? const <FontInfo>[];
    final text = e.hasElement() && e.element.hasText() ? e.element.text : null;
    void el(void Function(StageElementInfo) f) => edit((x) => f(x.elements[i]));
    void style(void Function(TextBox) f) => el((x) => f(x.element.text));
    final timers = setup.show.lib.value.timers;
    final links = <(String, StageLink)>[
      ('cur', StageLink(slideText: SlideTextLink())),
      ('next', StageLink(slideText: SlideTextLink(next: true))),
      ('curpic', StageLink(slideImage: false)),
      ('nextpic', StageLink(slideImage: true)),
      for (final n in timers) ('timer:$n', StageLink(timer: n)),
      ('clock', StageLink(clock: Empty())),
      ('message', StageLink(message: Empty())),
      for (final o in sources) ('out:${o.id}', StageLink(outputScreen: o.id)),
      ('none', StageLink(none: Empty())),
      if (e.link.hasOther()) ('other', e.link),
    ];
    final cur = links.where((l) => l.$2 == e.link).firstOrNull?.$1;
    final font = text == null ? null : fonts.where((f) => f.name == text.font).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelRow(
          label: s.edShows,
          child: ChoiceMenu<String>(
            label: s.edShows,
            values: [for (final (k, l) in links) (k, stageElementName(s, StageElementInfo(link: l, element: e.element), screen: (id) => names[id] ?? id))],
            selected: cur,
            // Keep an imported source visible without offering it as a new choice.
            selectedLabel: cur == null ? stageElementName(s, e, screen: (id) => names[id] ?? id) : null,
            onSelect: locked
                ? null
                : (k) => el((x) {
                    x.link = links.firstWhere((l) => l.$1 == k).$2;
                    if (!x.hasElement() && !x.link.hasSlideImage() && !x.link.hasOutputScreen()) {
                      x.element = Element(text: TextBox(rect: x.rect, font: 'OpenSans-Bold', size: 60, color: [1, 1, 1, 1], scale: TextScale.TEXT_SCALE_GROW_AND_SHRINK));
                    }
                  }),
          ),
        ),
        if (e.link.hasOutputScreen() && !names.containsKey(e.link.outputScreen) && sources.isNotEmpty)
          WarnLine(s.edFallback(sources.first.name)),
        if (text != null) ...[
          if (e.link.hasNone())
            PanelRow(
              label: s.edLabelText,
              child: locked ? Text(text.text, style: t.body)
                  : CommitField(value: text.text, name: s.edLabelText, onCommit: (v) => style((b) => b.text = v)),
            ),
          PanelRow(
            label: s.edFont,
            child: FontPicker(
              core: setup.core, fonts: fonts, selected: text.font, sample: text.text, bold: text.bold, italic: text.italic, caps: text.allCaps,
              onSelect: locked ? null : (v) => style((b) => b.font = v),
            ),
          ),
          if (font != null && !font.installed) WarnLine(s.edNotInstalled),
          PanelRow(
            label: s.edSize,
            child: Row(
              children: [
                NumberField(value: text.size, name: s.edSize, unit: 'px', min: 8, max: 400, onCommit: locked ? null : (v) => style((b) => b.size = v)),
                const SizedBox(width: MpSpace.s1),
                if (screen != null) Flexible(child: Text(s.edOnProjector(screenLabel(s, screen.name), (text.size * ts).round()), style: t.caption)),
              ],
            ),
          ),
          OutputColourWell(header: (well) => PanelRow(label: s.edColour, child: well), color: text.color, onChanged: locked ? null : (c) => style((b) => b.color..clear()..addAll(c))),
          PanelRow(
            label: s.edAlign,
            child: Segmented<pb.Align>(
              values: [(pb.Align.ALIGN_LEFT, s.edLeft), (pb.Align.ALIGN_CENTER, s.edCentre), (pb.Align.ALIGN_RIGHT, s.edRight)],
              selected: text.align,
              onSelect: locked ? null : (v) => style((b) => b.align = v),
            ),
          ),
          PanelRow(
            label: s.edValign,
            child: Segmented<VAlign>(
              values: [(VAlign.V_ALIGN_TOP, s.edTop), (VAlign.V_ALIGN_MIDDLE, s.edMiddle), (VAlign.V_ALIGN_BOTTOM, s.edBottom)],
              selected: text.valign,
              onSelect: locked ? null : (v) => style((b) => b.valign = v),
            ),
          ),
          PanelRow(
            label: s.edFit,
            child: ChoiceMenu<TextScale>(
              label: s.edFit,
              values: [(TextScale.TEXT_SCALE_GROW_AND_SHRINK, s.edFitGrow), (TextScale.TEXT_SCALE_SHRINK_TO_FIT, s.edFitShrink), (TextScale.TEXT_SCALE_FIXED, s.edFitFixed)],
              selected: text.scale,
              onSelect: locked ? null : (v) => style((b) => b.scale = v),
            ),
          ),
        ],
        PanelRow(
          label: s.edPosition,
          child: RectFields(
            rect: rectOf(e.rect),
            onChanged: locked
                ? null
                : (r) => el((x) {
                    x.rect
                      ..clear()
                      ..addAll(listOf(r));
                    if (x.hasElement() && x.element.hasText()) {
                      x.element.text.rect
                        ..clear()
                        ..addAll(listOf(r));
                    }
                  }),
          ),
        ),
      ],
    );
  }
}

/// The layout's elements, front first (`role=listbox`): ↑/↓ select, Alt+↑/↓ reorder.
class _ElementList extends StatelessWidget {
  static const rowHeight = 28.0;
  const _ElementList({required this.names, required this.selected, required this.onSelect, this.onMove});
  final List<(MpIcons, String)> names;
  final int selected;
  final ValueChanged<int> onSelect;
  final ValueChanged<int>? onMove;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final order = [for (var i = names.length - 1; i >= 0; i--) i];
    return Semantics(
      container: true,
      label: S.of(context).edElements,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final i in order)
            Focus(
              onKeyEvent: (n, e) {
                if (e is KeyUpEvent) return KeyEventResult.ignored;
                final up = e.logicalKey == LogicalKeyboardKey.arrowUp, down = e.logicalKey == LogicalKeyboardKey.arrowDown;
                if (!up && !down) return KeyEventResult.ignored;
                if (HardwareKeyboard.instance.isAltPressed) {
                  onMove?.call(up ? 1 : -1); // up the list is to the front
                } else {
                  final p = order.indexOf(i) + (down ? 1 : -1);
                  if (p >= 0 && p < order.length) onSelect(order[p]);
                }
                return KeyEventResult.handled;
              },
              child: Pressable(
                onPressed: () => onSelect(i),
                selected: i == selected,
                semanticLabel: names[i].$2,
                builder: (context, st) => FocusRing(
                  show: st.focused,
                  child: Container(
                    height: t.height(rowHeight),
                    padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1),
                    decoration: BoxDecoration(
                      color: st.pressed ? t.c.bgControlPress : i == selected ? t.c.select : (st.hovered ? t.rowHover : null),
                      borderRadius: BorderRadius.circular(MpRadius.control),
                    ),
                    child: Row(
                      children: [
                        MpIcon(names[i].$1, color: t.c.text2),
                        const SizedBox(width: MpSpace.s1),
                        Expanded(child: MpTooltip(message: names[i].$2, onlyWhenClipped: true, excludeFromSemantics: true,
                          child: Text(names[i].$2, semanticsLabel: '', style: i == selected ? t.bodyStrong : t.body,
                            maxLines: 1, overflow: TextOverflow.ellipsis))),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
