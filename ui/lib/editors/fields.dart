import 'package:flutter/services.dart' show LogicalKeyboardKey, TextInputAction;
import 'package:flutter/widgets.dart';

import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../settings/fields.dart';
import '../show/keys.dart';
import '../show/playlist_pane.dart' show MpActionMenu;
import '../state/slides.dart' show SlideRef, deckPageCount;
import '../state/verse_pages.dart' show VersePages;
import 'layout.dart';

/// Page counts stay stable while the operator advances individual builds.
String slidePosition(S s, List<SlideRef>? order, int index, int count, {required bool compact}) {
  final ref = order?.elementAtOrNull(index);
  final cue = ref?.deckPosition;
  final pages = cue == null ? count : ref!.lastDeckPage ?? deckPageCount(order!);
  final page = cue?.page ?? index + 1;
  final step = cue?.step;
  if (compact) return step == null ? '$page / $pages' : '$page.$step / $pages';
  return [s.edSlideN(page, pages), if (step != null) '${s.deckStepName} $step'].join(' · ');
}

/// The same way to change slides in every preview: step with the arrows, or open the position between them.
class SlidePager extends StatelessWidget {
  const SlidePager({super.key, required this.order, required this.count, required this.index, required this.select,
    this.compact = false, this.label, this.move});
  final List<SlideRef>? order;
  final int count, index;
  final ValueChanged<int> select;
  final bool compact;
  /// The position where the host counts in another way, such as the parts of a reading.
  final String? label;
  /// A host with slides to skip decides where an arrow goes.
  final VoidCallback? Function(int step)? move;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context), s = S.of(context);
    VoidCallback? to(int step) => move != null ? move!(step)
        : index + step < 0 || index + step >= count ? null : () => select(index + step);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      MpButton(icon: MpIcons.left, tooltip: s.prevSlideTip, kind: ButtonKind.ghost, onPressed: to(-1)),
      SizedBox(width: (compact ? 92 : 152) * t.textScale, child: SlidePicker(order: order, count: count, index: index,
        position: label ?? slidePosition(s, order, index, count, compact: compact), select: select)),
      MpButton(icon: MpIcons.right, tooltip: s.nextSlideTip, kind: ButtonKind.ghost, onPressed: to(1)),
    ]);
  }
}

/// The same page picker for output previews and the layout editor. A
/// repeated chorus keeps its own position even when the words are identical.
class SlidePicker extends StatelessWidget {
  const SlidePicker({super.key, required this.order, required this.count, required this.index,
    required this.position, required this.select});
  final List<SlideRef>? order;
  final int count, index;
  final String position;
  final ValueChanged<int> select;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    String number(int i) {
      final ref = order?.elementAtOrNull(i);
      final deck = ref?.deckPosition;
      if (deck != null) return [deck.page, ?deck.step].join('.');
      final reading = ref?.reading;
      return reading == null ? '${i + 1}' : '${reading.page}.${reading.part}';
    }
    String heading(int i) {
      final ref = order?.elementAtOrNull(i);
      if (ref == null) return s.planSlide(i + 1);
      final verse = VersePages.supported(ref.slide);
      final section = verse ? ref.slide.elements.last.text.text : ref.sectionLabel;
      final deck = ref.deckPosition;
      return [ref.reading == null ? s.planSlide(deck?.page ?? i + 1) : number(i),
          if (deck?.step != null) '${s.deckStepName} ${deck!.step}', if (!ref.enabled) s.runOmitted, section]
          .where((s) => s.isNotEmpty).join(' · ');
    }
    String detail(int i) {
      final ref = order?.elementAtOrNull(i);
      if (ref == null) return '';
      final verse = VersePages.supported(ref.slide);
      final text = (verse ? ref.slide.elements.first.text.text : ref.text).replaceAll(RegExp(r'\s+'), ' ').trim();
      // The selected tooltip resolves before the first menu opens. Load the
      // local font even if the operator never opens the lyrics editor.
      ensureEditorFont(text);
      return text;
    }
    return ChoiceMenu<int>(
      label: s.layoutChooseSlide, selected: index, selectedLabel: position, onSelect: select,
      values: [for (var i = 0; i < count; i++) (i, number(i))],
      searchHint: s.layoutSlideSearch, rowHeading: heading, details: detail,
    );
  }
}

/// A layer switch (Slides, Background, Props...): `role=switch` semantics; on is a raised fill with a
/// check, so the state never rests on colour alone; blue is kept for keyboard focus.
class LayerChip extends StatelessWidget {
  const LayerChip({super.key, required this.label, required this.on, required this.onChanged, this.semanticLabel});
  final String label;
  final bool on;
  final ValueChanged<bool>? onChanged;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return Semantics(
      toggled: on,
      child: Pressable(
        onPressed: onChanged == null ? null : () => onChanged!(!on),
        semanticLabel: semanticLabel ?? label,
        button: false,
        builder: (context, st) => FocusRing(
          show: st.focused,
          child: Container(
            height: t.height(26),
            padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1),
            decoration: BoxDecoration(
              color: on ? t.c.bgControlPress : (st.hovered ? t.c.bgControlHover : t.c.bgRaised),
              border: Border.all(color: on ? t.c.strokeStrong : t.c.stroke),
              borderRadius: BorderRadius.circular(MpRadius.control),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (on) ...[MpIcon(MpIcons.check, color: t.c.text1, size: 14), const SizedBox(width: MpSpace.s0)],
                Text(label, style: t.body.copyWith(color: onChanged == null ? t.c.text2 : t.c.text1)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A label and its control in a style panel.
class PanelRow extends StatelessWidget {
  const PanelRow({super.key, required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: MpSpace.s1),
      child: Row(
        children: [
          SizedBox(width: EdLayout.label, child: Text(label, style: t.body.copyWith(color: t.c.text2))),
          Expanded(child: child),
        ],
      ),
    );
  }
}

/// A number field that commits on Enter or when it loses focus.
class NumberField extends StatelessWidget {
  const NumberField({super.key, required this.value, required this.name, required this.onCommit, this.unit, this.width = 72, this.min, this.max});
  final double value;
  final String name;
  final ValueChanged<double>? onCommit;
  final String? unit;
  final double width;
  final double? min, max;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: width,
          child: Semantics(
            label: onCommit == null ? '$name, ${value.round()}' : null,
            excludeSemantics: onCommit == null,
            child: ExcludeFocus(excluding: onCommit == null, child: IgnorePointer(
              ignoring: onCommit == null,
              child: CommitField(
                key: ValueKey('$name ${value.round()}'),
                value: '${value.round()}',
                name: name,
                check: (v) => double.tryParse(v.replaceAll(',', '.'))?.isFinite == true ? null : s.edEnterNumber,
                onCommit: (v) {
                  final n = double.tryParse(v.replaceAll(',', '.'));
                  if (n != null && n.isFinite) onCommit?.call(n.clamp(min ?? -1e6, max ?? 1e6).toDouble());
                },
              ),
            )),
          ),
        ),
        if (unit != null) ...[const SizedBox(width: MpSpace.s0), Text(unit!, style: t.caption)],
      ],
    );
  }
}

/// X, Y, W and H in slide pixels.
class RectFields extends StatelessWidget {
  const RectFields({super.key, required this.rect, required this.onChanged});
  final Rect rect;
  final ValueChanged<Rect>? onChanged;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final v = [rect.left, rect.top, rect.width, rect.height];
    // Keep X with Y and W with H, even if the panel could fit three fields.
    return LayoutBuilder(builder: (context, box) {
      const gap = MpSpace.s1;
      final columns = box.maxWidth >= 4 * 80 + 3 * gap ? 4 : 2;
      final width = ((box.maxWidth + gap) / columns - gap - 16).clamp(56.0, 108.0);
      return Wrap(spacing: gap, runSpacing: MpSpace.s0, children: [
        for (final (i, n) in ['X', 'Y', 'W', 'H'].indexed)
          Row(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(width: 16, child: Text(n, style: t.caption)),
            NumberField(
              value: v[i],
              name: '${s.edPosition} $n',
              width: width,
              min: i >= 2 ? 10 : null,
              onCommit: onChanged == null ? null : (x) {
                final w = [...v]..[i] = x;
                onChanged!(Rect.fromLTWH(w[0], w[1], w[2], w[3]));
              },
            ),
          ]),
      ]);
    });
  }
}

/// The menu moves one axis at a time. Alt+key still acts directly on the canvas.
List<Widget> arrangeButtons(BuildContext context, {
  required int selected, required int count, required bool alignToSafe, void Function(String how)? align,
  ValueChanged<int>? reorder, VoidCallback? delete,
}) {
  if (count == 0) return const [];
  final s = S.of(context);
  return [
    const SizedBox(width: MpSpace.s1),
    MpActionMenu(
      label: s.alignElement, icon: MpIcons.alignCentre, maxWidth: 288,
      trigger: (focus, toggle) => MpButton(
        icon: MpIcons.alignCentre, label: s.alignElement, trailingIcon: MpIcons.chevron,
        tooltip: alignToSafe ? s.alignElementMenuTip : s.alignStageElementMenuTip, focusNode: focus, kind: ButtonKind.quiet,
        onPressed: align == null ? null : toggle,
      ),
      items: (close) => [
        for (final (icon, name, key, how) in [
          (MpIcons.alignLeft, s.edAlL, Keys.alignLeft, 'l'),
          (MpIcons.alignCentre, s.edAlC, Keys.alignCentre, 'c'),
          (MpIcons.alignRight, s.edAlR, Keys.alignRight, 'r'),
          (MpIcons.alignTop, s.edAlT, Keys.alignTop, 't'),
          (MpIcons.alignMiddle, s.edAlM, Keys.alignMiddle, 'm'),
          (MpIcons.alignBottom, s.edAlB, Keys.alignBottom, 'b'),
        ])
          MpButton(
            icon: icon, label: name, tooltip: s.alignElementTip(name), autofocus: how == 'l',
            keys: keyName(key), keyCap: true, kind: ButtonKind.ghost, expand: true,
            onPressed: align == null ? null : () { close(); align(how); },
          ),
      ],
    ),
    if (count > 1)
      Row(mainAxisSize: MainAxisSize.min, children: [
        MpButton(icon: MpIcons.forward, tooltip: s.layerForwardTip, keys: keyName(Keys.forward), kind: ButtonKind.ghost,
          onPressed: reorder == null || selected >= count - 1 ? null : () => reorder(1)),
        MpButton(icon: MpIcons.backward, tooltip: s.layerBackTip, keys: keyName(Keys.backward), kind: ButtonKind.ghost,
          onPressed: reorder == null || selected <= 0 ? null : () => reorder(-1)),
      ]),
    MpButton(icon: MpIcons.trash, tooltip: s.deleteElementTip, keys: keyName(Keys.delete), kind: ButtonKind.ghost, onPressed: delete),
  ];
}

/// A toggle button for an overlay (Safe area): pressed state with a check, no accent fill.
class OverlayToggle extends StatelessWidget {
  const OverlayToggle({super.key, required this.icon, required this.label, required this.on, required this.onChanged});
  final MpIcons icon;
  final String label;
  final bool on;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Semantics(
    toggled: on,
    child: MpButton(tooltip: S.of(context).overlayToggleTip(label), icon: on ? MpIcons.check : icon, label: label, onPressed: () => onChanged(!on)),
  );
}

/// A warning line: the amber triangle and plain text.
class WarnLine extends StatelessWidget {
  const WarnLine(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: MpSpace.s0, bottom: MpSpace.s1),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MpIcon(MpIcons.warn, color: t.c.warn),
          const SizedBox(width: MpSpace.s1),
          Expanded(child: Text(text, style: t.body)),
        ],
      ),
    );
  }
}

/// Multi-line text in the slide and output inspectors. Keep focus while the picture updates.
class EditorTextArea extends StatefulWidget {
  const EditorTextArea({super.key, required this.text, required this.name, required this.onChanged,
    this.height = 112, this.focus, this.onEscape});
  final FocusNode? focus;
  final VoidCallback? onEscape;
  final String text, name;
  final double height;
  final ValueChanged<String>? onChanged;

  @override
  State<EditorTextArea> createState() => _EditorTextAreaState();
}

class _EditorTextAreaState extends State<EditorTextArea> {
  late final _c = TextEditingController(text: widget.text);
  final _localFocus = FocusNode();
  FocusNode get _f => widget.focus ?? _localFocus;

  @override
  void didUpdateWidget(EditorTextArea oldWidget) {
    super.didUpdateWidget(oldWidget);
    // the core's corrected text, unless the operator is typing here
    if (!_f.hasFocus && widget.text != _c.text) _c.text = widget.text;
  }

  @override
  void dispose() {
    _c.dispose();
    _localFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    fieldNames[_f] = widget.name;
    return Semantics(
      enabled: widget.onChanged != null,
      label: widget.name,
      child: TapRegion(
        onTapOutside: (_) { if (_f.hasFocus) _f.unfocus(); },
        child: ListenableBuilder(listenable: _f, builder: (context, child) => FocusRing(show: _f.hasFocus,
          child: child!,
        ), child: Container(
        height: widget.height,
        padding: const EdgeInsets.all(MpSpace.s1),
        decoration: BoxDecoration(
          color: t.c.bgRaised,
          border: Border.all(color: t.c.strokeStrong),
          borderRadius: BorderRadius.circular(MpRadius.control),
        ),
        child: CallbackShortcuts(
          bindings: {const SingleActivator(LogicalKeyboardKey.escape): widget.onEscape ?? _f.unfocus},
          child: EditableText(
            autofillHints: null,
            controller: _c,
            focusNode: _f,
            readOnly: widget.onChanged == null,
            keyboardType: TextInputType.multiline,
            textInputAction: TextInputAction.newline,
            maxLines: null,
            expands: true,
            style: t.body,
            cursorColor: t.c.text1,
            backgroundCursorColor: t.c.text4,
            onChanged: widget.onChanged,
          ),
        ),
      ))),
    );
  }
}
