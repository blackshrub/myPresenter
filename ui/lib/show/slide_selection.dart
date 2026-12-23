import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../state/slides.dart';
import 'keys.dart';
import 'playlist_pane.dart';

/// A selection belongs to one displayed sequence. A repeated chorus can
/// occur twice. The incoming card shown after the last slide is never part of it.
class SlideSelection extends StatefulWidget {
  const SlideSelection({super.key, required this.slides, required this.builder, this.scope});
  final List<SlideRef> slides;
  final Object? scope;
  final Widget Function(SlideSelectionState selection) builder;

  @override
  State<SlideSelection> createState() => SlideSelectionState();
}

class SlideSelectionState extends State<SlideSelection> {
  final _picked = <int>{};
  final _grid = FocusNode(skipTraversal: true);
  int? _anchor;
  String? _status;
  bool get active => _picked.isNotEmpty;
  bool get canDismiss => active || _status != null;
  bool contains(int i) => _picked.contains(i);

  @override
  void dispose() {
    _grid.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(SlideSelection oldWidget) {
    super.didUpdateWidget(oldWidget);
    final a = oldWidget.slides, b = widget.slides;
    if (oldWidget.scope != widget.scope || a.length != b.length ||
        !identical(a, b) && canDismiss && a.indexed.any((x) => x.$2.slide.id != b[x.$1].slide.id)) {
      _picked.clear();
      _anchor = _status = null;
    }
  }

  void all() => setState(() {
    if (widget.slides.isEmpty) return;
    _grid.requestFocus();
    _picked.addAll(Iterable<int>.generate(widget.slides.length));
    _anchor = 0;
    _status = null;
  });
  void clear() => setState(() {
    _picked.clear();
    _anchor = null;
    _status = null;
  });

  void _toggle(int i, {bool range = false}) => setState(() {
    _grid.requestFocus();
    _status = null;
    if (range && _anchor != null) {
      final a = _anchor!;
      for (int j = a < i ? a : i; j <= (a < i ? i : a); j++) {
        _picked.add(j);
      }
    } else if (!_picked.remove(i)) {
      _picked.add(i);
    }
    _anchor = _picked.isEmpty ? null : i;
  });

  void press(int i, VoidCallback? primary) {
    final k = HardwareKeyboard.instance;
    if (active || k.isControlPressed || k.isMetaPressed || k.isShiftPressed) {
      _toggle(i, range: k.isShiftPressed);
    } else {
      primary?.call();
    }
  }

  Future<void> copy([int? single]) async {
    final s = S.of(context);
    final text = [
      for (final (i, slide) in widget.slides.indexed)
        if (single == null ? contains(i) : i == single) slide.text.replaceAll('\u2060', ''),
    ].where((t) => t.isNotEmpty).join('\n\n');
    if (text.isEmpty) return;
    try {
      await Clipboard.setData(ClipboardData(text: text));
      if (mounted) setState(() => _status = s.slidesCopied);
    } on PlatformException {
      if (mounted) setState(() => _status = s.slidesCopyFailed);
    }
  }

  bool get _hasText => _picked.any((i) => widget.slides[i].text.isNotEmpty);

  Widget tile(int i, Widget child, {List<ObjectAction> actions = const []}) {
    final s = S.of(context);
    final picked = contains(i);
    final theme = MpTheme.of(context);
    return ObjectMenu(
      actions: [
        if (!active) ...actions,
        ObjectAction(picked ? s.deselectSlide : s.selectSlide, picked ? MpIcons.box : MpIcons.checkedBox, () => _toggle(i),
          startsGroup: !active && actions.isNotEmpty, tip: picked ? s.deselectSlideTip : s.selectSlideTip),
        if (widget.slides.length > 1 && _picked.length < widget.slides.length)
          ObjectAction(s.selectAllSlides, MpIcons.grid, all, keys: keyName(Keys.selectAll), tip: s.selectAllSlidesTip),
        if (picked ? _hasText : widget.slides[i].text.isNotEmpty)
          ObjectAction(s.copySlideText, MpIcons.doc, () => copy(picked ? null : i), keys: picked ? keyName(Keys.copy) : null, tip: s.copySlideTextTip),
        if (active && (!picked || _picked.length > 1))
          ObjectAction(s.cardSelectNone, MpIcons.x, clear, keys: 'Esc', tip: s.cardSelectNoneTip),
      ],
      child: Stack(fit: StackFit.passthrough, clipBehavior: Clip.none, children: [
        child,
        if (picked) Positioned(right: 4, top: 4, child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(color: theme.c.bgRaised, borderRadius: BorderRadius.circular(MpRadius.control)),
            child: MpIcon(MpIcons.checkedBox, size: 22, color: theme.c.accent),
          ),
        )),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    return CallbackShortcuts(
      bindings: {
        Keys.selectAll: all,
        if (active) Keys.copy: copy,
        if (canDismiss) const SingleActivator(LogicalKeyboardKey.escape): clear,
      },
      child: Focus(focusNode: _grid, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // A toolbar above the list moves the next row under the cursor.
        // Keep the start of the grid anchored while the operator selects.
        Expanded(child: widget.builder(this)),
        if (active || _status != null) Padding(
          padding: const EdgeInsets.symmetric(horizontal: MpSpace.s2, vertical: MpSpace.s0),
          child: Row(children: [
            Expanded(child: Semantics(liveRegion: true, child: Text(_status ?? s.slidesSelected(_picked.length),
              style: t.bodyStrong, maxLines: 2, overflow: TextOverflow.ellipsis))),
            if (active && _hasText) MpButton(icon: MpIcons.doc, tooltip: s.copySlideTextTip, semanticLabel: s.copySlideText, onPressed: copy),
            MpButton(icon: MpIcons.x, tooltip: active ? s.cardSelectNone : s.close, kind: ButtonKind.ghost, onPressed: clear),
          ]),
        ),
      ])),
    );
  }
}
