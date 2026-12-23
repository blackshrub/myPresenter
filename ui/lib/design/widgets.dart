import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart' show PointerDeviceKind, kDoubleTapTimeout, kPrimaryButton;
import 'package:flutter/rendering.dart' show RenderParagraph, RenderProxyBox;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'icons.dart';
import 'motion.dart';
import 'theme.dart';

export 'motion.dart';

/// Keep focus inside the control, clear of the on-air and next cue indicators.
class FocusRing extends StatelessWidget {
  const FocusRing({super.key, required this.show, required this.child, this.radius = MpRadius.control, this.gap = 0, this.reach = 0});
  final bool show;
  final Widget child;
  /// How far the ring goes past the left and right edges of the child.
  final double radius, gap, reach;

  @override
  Widget build(BuildContext context) {
    // Keep the subtree (including nested controls and their focus nodes) mounted on focus changes.
    final focus = show ? Focus.maybeOf(context, createDependency: false) : null;
    return TapRegion(
      enabled: focus != null && focus is! FocusScopeNode,
      // A canvas can request focus on pointer down. Let Flutter apply that
      // request before returning the keys to the workspace on a neutral click.
      onTapOutside: (_) {
        if (focus == null || !focus.hasPrimaryFocus) return;
        scheduleMicrotask(() {
          if (context.mounted && focus.hasPrimaryFocus) focus.unfocus();
        });
      },
      child: CustomPaint(
        foregroundPainter: show ? _FocusSurface(MpTheme.of(context), radius, gap, reach) : null,
        child: child,
      ),
    );
  }
}

class _FocusSurface extends CustomPainter {
  _FocusSurface(this.theme, this.radius, this.inset, this.reach);
  final MpTheme theme;
  final double radius, inset, reach;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTRB(-reach, 0, size.width + reach, size.height).deflate(inset + 2);
    if (rect.isEmpty) return;
    final c = theme.c;
    final edge = RRect.fromRectAndRadius(rect, Radius.circular(math.max(0, radius - 2)));
    final paint = Paint()..style = PaintingStyle.stroke;
    // Both edges remain visible over bright buttons and arbitrary slide art.
    canvas.drawRRect(edge, paint..color = c.focusInner..strokeWidth = 4);
    canvas.drawRRect(edge, paint..color = c.text1..strokeWidth = 2);
  }

  @override
  bool shouldRepaint(_FocusSurface old) => old.theme != theme || old.inset != inset || old.radius != radius || old.reach != reach;
}

/// Hover, press and keyboard focus for anything clickable. Enter activates it; Space does not inside
/// the Show workspace, where Space always sends the next slide (guidelines.md, conflicts).
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.builder,
    this.onPressed,
    this.onDoubleTap,
    this.focusNode,
    this.autofocus = false,
    this.semanticLabel,
    this.selected,
    this.button = true,
    this.revealOnHover = false,
    this.cursor = SystemMouseCursors.click,
  });

  final Widget Function(BuildContext context, PressState s) builder;
  final VoidCallback? onPressed, onDoubleTap;
  final FocusNode? focusNode;
  final bool autofocus;
  final String? semanticLabel;
  final bool? selected;
  final bool button;

  /// Use actual pointer entry for controls hidden at rest. A mouse can arrive after a touch
  /// before Flutter switches back to keyboard and mouse focus highlights.
  final bool revealOnHover;
  final MouseCursor cursor;

  @override
  State<Pressable> createState() => _PressableState();
}

class PressState {
  const PressState({this.hovered = false, this.pressed = false, this.focused = false, this.enabled = true, this.touched = false});
  final bool hovered, pressed, focused, enabled, touched;

  /// Only a tap on this card replaces hover. Returning from an editor or using
  /// a touch control elsewhere must not expose Remove on a different card.
  bool revealsActions(bool selected) => hovered || focused || (selected && touched);
}

class _PressableState extends State<Pressable> {
  var _hovered = false, _pressed = false, _focused = false, _touched = false;
  DateTime? _lastTap;

  // The first click acts at once; a second click within the double-click time runs onDoubleTap
  // (GestureDetector's own double-tap detection would hold every single click back by 300 ms).
  void _tap() {
    final now = DateTime.now();
    final second = widget.onDoubleTap != null && _lastTap != null && now.difference(_lastTap!) < kDoubleTapTimeout;
    _lastTap = second ? null : now;
    (second ? widget.onDoubleTap : widget.onPressed)?.call();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    // Keep the source card identifiable while the pointer moves into its menu.
    final menuOpen = widget.revealOnHover && MenuController.maybeIsOpenOf(context) == true;
    final content = Semantics(
      button: widget.button,
      enabled: enabled,
      selected: widget.selected,
      label: widget.semanticLabel,
      child: FocusableActionDetector(
        focusNode: widget.focusNode,
        autofocus: widget.autofocus,
        // Disabled controls stay focusable so their tooltip can say why (design-system.md, states).
        mouseCursor: enabled ? widget.cursor : SystemMouseCursors.basic,
        onShowHoverHighlight: widget.revealOnHover ? null : _hover,
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onPressed?.call()),
          // WidgetsApp uses a separate intent for Return on the Web.
          ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(onInvoke: (_) => widget.onPressed?.call()),
        },
        child: Listener(
          onPointerDown: enabled ? (event) {
            if (event.buttons == kPrimaryButton) {
              setState(() {
                _pressed = true;
                _touched = widget.revealOnHover && event.kind != PointerDeviceKind.mouse;
              });
            }
          } : null,
          onPointerUp: (_) => _release(),
          onPointerCancel: (_) => _release(),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapCancel: _release,
            onTap: enabled ? _tap : null,
            child: widget.builder(
              context,
              PressState(hovered: (_hovered || menuOpen) && enabled, pressed: _pressed && enabled, focused: _focused, enabled: enabled, touched: _touched),
            ),
          ),
        ),
      ),
    );
    if (!widget.revealOnHover) return content;
    return MouseRegion(onEnter: (_) => _hover(true), onExit: (_) => _hover(false), child: content);
  }

  void _hover(bool value) {
    if (mounted && _hovered != value) {
      setState(() {
        _hovered = value;
        _touched = false;
      });
    }
  }

  void _release() {
    if (mounted && _pressed) setState(() => _pressed = false);
  }
}

/// One caption line in a box as high as the line, placed by its letters: the same gap above a capital and
/// below the baseline. Left to the font, Segoe UI sits a pixel low, and in a box this small that shows.
class _BoxLine extends StatelessWidget {
  const _BoxLine(this.text);
  final Text text;

  @override
  Widget build(BuildContext context) {
    final line = MediaQuery.textScalerOf(context).scale(MpFont.lhCaption);
    return SizedBox(height: line, child: Baseline(
      baseline: line * .75, baselineType: TextBaseline.alphabetic, child: text,
    ));
  }
}

/// A key name on a control ("F1", "Ctrl+1"): non-essential text, text-3.
class KeyCap extends StatelessWidget {
  const KeyCap(this.keys, {super.key, this.dim = false, this.onAccent = false});
  final String keys;
  final bool dim;

  /// On a selected (accent) control the key cap takes the on-accent colour.
  final bool onAccent;

  static const arrows = {'↑': MpIcons.arrowUp, '↓': MpIcons.arrowDown, '←': MpIcons.arrowLeft, '→': MpIcons.arrowRight};

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final color = onAccent ? t.c.onAccent : (dim ? t.c.text4 : t.c.text3);
    final style = t.caption.copyWith(color: color);
    final display = kIsWeb ? keys : keys.replaceAll('Cmd+', '⌘').replaceAll('Option+', '⌥').replaceAll('⌘Shift+', '⇧⌘');
    // Arrows are drawn as icons, the rest as text: "Ctrl+↓" is a text run and an arrow.
    final parts = RegExp('[↑↓←→]|[^↑↓←→]+').allMatches(display).map((m) => m[0]!).toList();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        border: Border.all(color: onAccent ? t.c.onAccent.withValues(alpha: 0.4) : t.c.stroke),
        borderRadius: BorderRadius.circular(3),
      ),
      child: parts.any(arrows.containsKey)
          ? Semantics(
              label: keys,
              child: ExcludeSemantics(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final p in parts)
                      arrows[p] == null
                          ? _BoxLine(Text(p, style: style))
                          : SizedBox(
                              height: t.height(MpFont.lhCaption),
                              child: Center(child: MpIcon(arrows[p]!, size: 12, color: color)),
                            ),
                  ],
                ),
              ),
            )
          : _BoxLine(Text(display, semanticsLabel: keys, style: style)),
    );
  }
}

enum TagKind { live, next, neutral, warn }

/// LIVE, NEXT and neutral tags. LIVE and NEXT are always words as well as colours (WCAG 1.4.1).
class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.kind = TagKind.neutral});
  final String text;
  final TagKind kind;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final (bg, fg) = switch (kind) {
      TagKind.live => (t.c.live, t.c.onLive),
      TagKind.next => (t.c.next, t.c.onNext),
      TagKind.warn => (t.c.warn, t.c.onWarn),
      TagKind.neutral => (t.c.bgControl, t.c.text2),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(3)),
      child: _BoxLine(Text(
        text,
        style: kind == TagKind.neutral ? t.label.copyWith(color: fg) : t.tag.copyWith(color: fg),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      )),
    );
  }
}

/// A bounded panel can have more than one list. Keep each thumb attached
/// to its own viewport, including when a mouse wheel is not available.
class MpPanelList extends StatefulWidget {
  const MpPanelList({super.key, required this.padding, required this.children});
  final EdgeInsets padding;
  final List<Widget> children;

  @override
  State<MpPanelList> createState() => _MpPanelListState();
}

class _MpPanelListState extends State<MpPanelList> {
  final _scroll = ScrollController(keepScrollOffset: false);

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RawScrollbar(
    controller: _scroll, thumbVisibility: true, interactive: true,
    thickness: 6, thumbColor: MpTheme.of(context).c.text3, radius: const Radius.circular(3),
    child: ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      child: ListView(controller: _scroll, shrinkWrap: true, padding: widget.padding, children: widget.children),
    ),
  );
}

/// Standard controls have a fill. Quiet controls use an outline. Ghost controls have neither.
enum ButtonKind { standard, primary, ghost, quiet }

/// Buttons: 32 epx (40 for live controls), fill steps for hover and press, focus
/// visual, disabled in text-4 and still focusable. [busy] holds the pressed fill until the core confirms.
class MpButton extends StatelessWidget {
  const MpButton({
    super.key,
    this.label,
    this.overline,
    this.subline,
    this.icon,
    this.leading,
    this.expanded,
    this.iconGap = MpSpace.s1,
    this.trailingIcon,
    this.iconColor,
    this.destructive = false,
    this.keys,
    this.keyCap = false,
    this.onPressed,
    this.kind = ButtonKind.standard,
    this.large = false,
    this.strong = false,
    this.italic = false,
    this.busy = false,
    this.selected = false,
    this.tooltip,
    this.semanticLabel,
    this.expand = false,
    this.wrapLabel = false,
    this.maxLabelLines,
    this.autofocus = false,
    this.focusNode,
  });

  final String? label;
  /// Short context above a single-line choice, such as a slide number and section.
  final String? overline;
  /// The same below the choice, for a list where the name is read first.
  final String? subline;
  final MpIcons? icon, trailingIcon;
  final Widget? leading;
  /// For an inline disclosure. A navigation link keeps a fixed arrow.
  final bool? expanded;
  final double iconGap;
  final Color? iconColor;
  /// The shortcut, named in the tooltip.
  final String? keys;
  /// Also print [keys] on the button: only the clears, Next, menus and Ctrl+K do (copy.md).
  final bool keyCap;
  final VoidCallback? onPressed;
  final ButtonKind kind;
  /// Style the action that deletes or discards work, including its icon.
  final bool destructive;
  final bool large, strong, italic, busy, selected, expand, wrapLabel;
  /// A wrapped label with a user-provided name can otherwise fill a whole pane.
  /// Use with the full label in the tooltip and the semantic name.
  final int? maxLabelLines;
  final String? tooltip, semanticLabel;

  /// Takes the keyboard focus when it appears (a dialog's safe answer).
  final bool autofocus;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final button = Pressable(
      onPressed: busy ? null : onPressed,
      autofocus: autofocus,
      focusNode: focusNode,
      selected: selected ? true : null,
      // The tooltip's first sentence is the name; the rest says what happens (docs/ui/copy.md#tooltips).
      semanticLabel: semanticLabel ?? (label == null ? tooltip?.split('. ').first : null),
      builder: (context, s) {
        final enabled = onPressed != null;
        final Color fill;
        final clear = kind == ButtonKind.ghost || kind == ButtonKind.quiet;
        final danger = destructive || icon == MpIcons.trash;
        final primary = !danger && kind == ButtonKind.primary && (enabled || busy) && !selected;
        if (danger && enabled && (s.hovered || s.pressed || selected)) {
          // A regular grey hover would leave the red label with too little contrast.
          fill = t.destructiveSurface(pressed: s.pressed);
        } else if (primary) {
          fill = s.pressed || busy ? t.c.text3 : (s.hovered ? t.c.text2 : t.c.text1);
        } else if (!enabled) {
          fill = selected ? t.c.select : (clear ? const Color(0x00000000) : t.c.bgRaised);
        } else if (s.pressed || busy) {
          fill = t.c.bgControlPress;
        } else if (selected) {
          fill = s.hovered ? t.c.bgControlPress : t.c.select;
        } else if (s.hovered) {
          fill = t.c.bgControlHover;
        } else if (danger && enabled && !t.highContrast && kind == ButtonKind.standard) {
          fill = Color.alphaBlend(t.c.live.withValues(alpha: 0.12), t.c.bgControl);
        } else {
          fill = clear ? const Color(0x00000000) : t.c.bgControl;
        }
        final fg = primary ? t.c.bgMat : !enabled && !busy ? t.c.text4 :
            danger ? t.destructiveForeground :
            kind == ButtonKind.quiet && !selected ? t.c.text2 : t.c.text1;
        final border = selected ? t.c.selectStroke : primary || kind == ButtonKind.ghost
            ? null : danger && enabled && !t.highContrast
            ? Color.lerp(t.c.stroke, t.c.err, strong ? 0.58 : 0.42)!
            : strong && enabled ? t.c.strokeStrong : enabled ? t.c.stroke : t.c.strokeSubtle;
        final duration = s.pressed ? Duration.zero : t.dur(MpMotion.durPress);
        final line = label == null ? null : Text(
          label!, maxLines: wrapLabel ? maxLabelLines : 1,
          overflow: wrapLabel && maxLabelLines == null ? null : TextOverflow.ellipsis,
          semanticsLabel: semanticLabel == null ? null : '',
        );
        Widget context(String text, TextStyle style) => Text(text, style: style, maxLines: 1, overflow: TextOverflow.ellipsis,
          semanticsLabel: semanticLabel == null ? null : '');
        final title = (overline ?? subline) == null || line == null ? line : Column(
          mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (overline != null) context(overline!, t.label),
            line,
            if (subline != null) context(subline!, t.caption),
          ],
        );
        final working = primary ? t.c.bgMat : t.c.text1;
        return FocusRing(
          show: s.focused,
          child: TweenAnimationBuilder<double>(
            // Wide rows and menu items stay anchored at the label edge.
            tween: Tween(end: s.pressed && !expand && !large && !t.reducedMotion ? .98 : 1),
            duration: duration,
            curve: MpMotion.easeOut,
            builder: (_, scale, child) => Transform.scale(scale: scale, transformHitTests: false, child: child),
            child: AnimatedContainer(
              // A fixed height cannot animate to the open height of a wrapping label.
              key: ValueKey(wrapLabel),
              duration: duration,
              curve: MpMotion.easeOut,
              height: (overline ?? subline) != null ? t.twoLines(48) : wrapLabel ? null : t.height(large ? MpHeight.controlLg : MpHeight.control),
              padding: EdgeInsets.symmetric(horizontal: label == null ? 0 : (expand ? MpSpace.s1 : MpSpace.s2), vertical: wrapLabel ? MpSpace.s0 : 0),
              constraints: BoxConstraints(minWidth: t.height(large ? MpHeight.controlLg : MpHeight.control),
                minHeight: wrapLabel ? t.height(large ? MpHeight.controlLg : MpHeight.control) : 0),
              decoration: BoxDecoration(
                color: fill,
                gradient: !primary || t.highContrast || s.pressed || busy ? null : LinearGradient(
                  begin: Alignment.topCenter, end: Alignment.bottomCenter,
                  colors: [fill, Color.lerp(fill, t.c.text3, .18)!],
                ),
                border: Border.all(color: border ?? const Color(0x00000000)),
                borderRadius: BorderRadius.circular(MpRadius.button),
              ),
              child: DefaultTextStyle(
                style: (strong || primary ? t.bodyStrong : t.body).copyWith(color: fg, fontStyle: italic ? FontStyle.italic : null),
                child: Row(
                  mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
                  mainAxisAlignment: label == null || !expand ? MainAxisAlignment.center : MainAxisAlignment.start,
                  children: [
                    if (icon != null || expanded != null || leading != null)
                      if (busy) MpActivity(color: working)
                      else if (leading != null) Opacity(opacity: enabled ? 1 : .45, child: leading)
                      else if (expanded != null) MpDisclosureIcon(open: expanded!, color: iconColor ?? fg)
                      else if (icon == MpIcons.check && selected) MpTick(checked: true, enter: true, color: iconColor ?? fg)
                      else MpIcon(icon!, color: enabled ? iconColor ?? fg : fg),
                    if ((icon != null || expanded != null || leading != null) && label != null) SizedBox(width: iconGap),
                    if (title != null)
                      Flexible(
                        fit: expand ? FlexFit.tight : FlexFit.loose,
                        child: busy && icon == null && leading == null
                            ? Stack(alignment: Alignment.center, children: [
                                Opacity(opacity: 0, alwaysIncludeSemantics: true, child: title),
                                Positioned.fill(child: Center(child: MpActivity(color: working))),
                              ])
                            : title,
                      ),
                    if (trailingIcon != null) ...[
                      const SizedBox(width: MpSpace.s1),
                      MpIcon(trailingIcon!, color: primary ? fg : enabled ? t.c.text2 : t.c.text4),
                    ],
                    if (keys != null && keyCap) ...[const SizedBox(width: MpSpace.s1), KeyCap(keys!, dim: !enabled, onAccent: primary)],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
    final control = expanded == null ? button : Semantics(expanded: expanded, child: button);
    final name = tooltip ?? semanticLabel ?? label;
    // A tooltip is "Name. What happens. Undo.": the key goes right after the name.
    final end = name?.indexOf('. ') ?? -1;
    final tip = keys == null || keyCap || name == null || name.contains(keys!) ? tooltip
        : end > 0 ? '${name.substring(0, end)} (${keys!})${name.substring(end)}' : '$name (${keys!})';
    return tip == null ? control : MpTooltip(
      message: tip, excludeFromSemantics: tip == (semanticLabel ?? label ?? tooltip?.split('. ').first), child: control,
    );
  }
}

/// The same section cue follows a song from its order to the tabs and slide captions.
class MpPartMark extends StatelessWidget {
  const MpPartMark(this.color, {super.key, this.height = 16});

  static const width = 4.0;
  final Color color;
  final double height;

  static Color fill(Color color, Color base, {required bool hovered}) =>
      Color.alphaBlend(color.withValues(alpha: color.a * (hovered ? .16 : .065)), base);

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(color: t.highContrast ? t.c.text1 : color, borderRadius: BorderRadius.circular(width / 2)),
      child: SizedBox(width: width, height: height),
    );
  }
}

/// One-click chips (stage message presets, arrangement): 26 epx.
class MpChip extends StatelessWidget {
  const MpChip({super.key, required this.label, this.onPressed, this.leading, this.outline, this.tint, this.trailing, this.compact = false});
  final String label;
  final VoidCallback? onPressed;
  final Widget? leading, trailing;
  final bool compact;

  /// The on-air section carries a solid rule, even in High Contrast.
  final Color? outline;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return Pressable(
      onPressed: onPressed,
      semanticLabel: label,
      builder: (context, s) => FocusRing(
        show: s.focused,
        // The on-air marker and available width change on the same frame.
        child: AnimatedContainer(
          duration: s.pressed ? Duration.zero : t.dur(MpMotion.durPress),
          curve: MpMotion.easeOut,
          height: t.height(26),
          decoration: BoxDecoration(
            color: s.pressed ? t.c.bgControlPress : tint != null && !t.highContrast
                ? MpPartMark.fill(tint!, t.c.bgRaised, hovered: s.hovered)
                : s.hovered ? t.c.bgControlHover : outline != null ? t.c.bgControl : t.c.bgRaised,
            border: Border.all(color: t.highContrast || s.hovered ? t.c.selectStroke : const Color(0x00000000)),
            borderRadius: BorderRadius.circular(MpRadius.control),
          ),
          child: DecoratedBox(position: DecorationPosition.foreground, decoration: outline == null ? const BoxDecoration() : BoxDecoration(
            border: Border(bottom: BorderSide(color: outline!, width: 3)),
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: compact ? MpSpace.s0 : MpSpace.s1),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (leading != null) ...[leading!, const SizedBox(width: MpSpace.s0)],
              Flexible(
                child: Text(label, semanticsLabel: '', style: t.body.copyWith(color: s.enabled ? t.c.text1 : t.c.text4), maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              if (trailing != null) ...[const SizedBox(width: MpSpace.s0), trailing!],
            ]),
          )),
        ),
      ),
    );
  }
}

/// One row for a group of secondary controls. The summary remains visible
/// when closed, including for keyboard and read-only operators.
class MpDisclosureRow extends StatelessWidget {
  const MpDisclosureRow({super.key, required this.label, this.open, required this.onPressed,
    this.summary, this.icon, this.focusNode, this.flush = false});
  final String label;
  final String? summary;
  final bool? open;
  /// Line up the text with the labels around the row. Only the hover and focus surface reaches past them.
  final bool flush;
  final MpIcons? icon;
  final FocusNode? focusNode;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final detail = summary ?? '';
    final title = [label, if (detail.isNotEmpty) detail].join(' · ');
    return Semantics(
      expanded: onPressed == null ? null : open,
      child: Pressable(
        semanticLabel: title, focusNode: focusNode, onPressed: onPressed,
        builder: (context, state) => FocusRing(show: state.focused, reach: flush ? MpSpace.s1 : 0, child: Stack(clipBehavior: Clip.none, children: [
          Positioned(top: 0, bottom: 0, left: flush ? -MpSpace.s1 : 0, right: flush ? -MpSpace.s1 : 0,
            child: AnimatedContainer(
              duration: state.pressed ? Duration.zero : t.dur(MpMotion.durPress),
              curve: MpMotion.easeOut,
              decoration: BoxDecoration(
                color: state.pressed ? t.c.bgControlPress : state.hovered ? t.c.bgControlHover : null,
                borderRadius: BorderRadius.circular(MpRadius.control),
              ),
            )),
          Container(
            constraints: BoxConstraints(minHeight: t.height(40)),
            padding: EdgeInsets.symmetric(horizontal: flush ? 0 : MpSpace.s1, vertical: MpSpace.s1),
            child: Row(children: [
              if (icon != null) ...[MpIcon(icon!, color: state.enabled ? t.c.text2 : t.c.text4), const SizedBox(width: MpSpace.s1)],
              Expanded(child: Wrap(
                alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center,
                spacing: MpSpace.s1,
                children: [
                  Text(label, style: open == true && state.enabled ? t.bodyStrong :
                    t.body.copyWith(color: state.enabled ? t.c.text1 : t.c.text4), semanticsLabel: ''),
                  if (detail.isNotEmpty) MpTooltip(message: detail, onlyWhenClipped: true, excludeFromSemantics: true,
                    child: Text(detail, style: t.caption.copyWith(color: t.c.text2), semanticsLabel: '',
                      maxLines: 2, overflow: TextOverflow.ellipsis)),
                ],
              )),
              if (onPressed != null) ...[
                const SizedBox(width: MpSpace.s1),
                if (open == null) MpIcon(MpIcons.right, color: t.c.text3)
                else MpDisclosureIcon(open: open!, color: t.c.text3, vertical: true),
              ],
            ]),
          ),
        ])),
      ),
    );
  }
}

/// One of a small set of mutually exclusive choices.
class Segmented<T> extends StatelessWidget {
  const Segmented({super.key, required this.values, required this.selected, required this.onSelect, this.label});
  final List<(T, String)> values;
  final T? selected;
  final ValueChanged<T>? onSelect;
  final String Function(T)? label;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return Container(
      padding: const EdgeInsets.all(MpSpace.sMinus1),
      decoration: BoxDecoration(
        color: t.c.bgRaised,
        border: Border.all(color: t.c.stroke),
        borderRadius: BorderRadius.circular(MpRadius.seg),
      ),
      child: MpSelectionTrack(
        count: values.length, index: values.indexWhere((item) => item.$1 == selected), gap: MpSpace.sMinus1,
        decoration: BoxDecoration(color: t.c.select, border: Border.all(color: t.c.selectStroke), borderRadius: BorderRadius.circular(MpRadius.seg - 2)),
        child: Row(children: [
          for (final (i, (v, name)) in values.indexed) ...[
            if (i > 0) const SizedBox(width: MpSpace.sMinus1),
            Expanded(
              child: Pressable(
                onPressed: onSelect == null ? null : () => onSelect!(v),
                selected: v == selected,
                semanticLabel: name,
                builder: (context, s) {
                  final on = v == selected;
                  final segment = FocusRing(
                    show: s.focused,
                    child: AnimatedContainer(
                      duration: s.pressed ? Duration.zero : t.dur(MpMotion.durPress),
                      curve: MpMotion.easeOut,
                      height: t.height(MpHeight.control) - 6,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: s.pressed ? t.c.bgControlPress : !on && s.hovered ? t.c.bgControl : const Color(0x00000000),
                        borderRadius: BorderRadius.circular(MpRadius.seg - 2),
                        border: Border.all(color: const Color(0x00000000)),
                      ),
                      child: Text(
                        name,
                        semanticsLabel: '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.body.copyWith(fontWeight: MpFont.wMedium,
                          color: !s.enabled ? t.c.text4 : on || s.hovered ? t.c.text1 : t.c.text2),
                      ),
                    ),
                  );
                  return label == null ? segment : MpTooltip(message: label!(v), child: segment);
                },
              ),
            ),
          ],
        ]),
      ),
    );
  }
}

/// On/off switch with a stroke-strong track edge (≥ 3:1). [hug] keeps the switch right after its
/// label, for switches placed side by side.
class MpSwitch extends StatelessWidget {
  const MpSwitch({super.key, required this.value, required this.onChanged, required this.label, this.labelLines = 1, this.minHeight = 0, this.focusNode, this.hug = false});
  final FocusNode? focusNode;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String label;
  final int labelLines;
  final double minHeight;
  final bool hug;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return Semantics(
      toggled: value,
      child: Pressable(
        focusNode: focusNode,
        onPressed: onChanged == null ? null : () => onChanged!(!value),
        semanticLabel: label,
        button: false,
        builder: (context, s) => ConstrainedBox(
          constraints: BoxConstraints(minHeight: math.max(minHeight, 24)),
          child: Row(mainAxisSize: hug ? MainAxisSize.min : MainAxisSize.max, children: [
            Flexible(fit: hug ? FlexFit.loose : FlexFit.tight, child: Text(label, semanticsLabel: '',
              style: s.enabled ? t.body : t.body.copyWith(color: t.c.text4),
              maxLines: labelLines, overflow: TextOverflow.ellipsis)),
            const SizedBox(width: MpSpace.s1),
            FocusRing(
              show: s.focused,
              radius: 10,
              child: AnimatedContainer(
                duration: s.pressed ? Duration.zero : t.dur(MpMotion.durMenu),
                curve: MpMotion.easeOut,
                width: 40,
                height: 20,
                padding: const EdgeInsets.all(2),
                alignment: value ? Alignment.centerRight : Alignment.centerLeft,
                decoration: BoxDecoration(
                  color: value
                      ? !s.enabled ? t.c.text4 : s.pressed ? t.c.text3 : s.hovered ? t.c.text2 : t.c.text1
                      : s.pressed ? t.c.bgControlPress : s.hovered ? t.c.bgControlHover : t.c.bgRaised,
                  border: Border.all(color: !s.enabled ? t.c.text4 : value ? t.c.text1 : t.c.strokeStrong),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: AnimatedContainer(
                  duration: s.pressed ? Duration.zero : t.dur(MpMotion.durMenu),
                  curve: MpMotion.easeOut,
                  width: t.reducedMotion ? 14 : s.pressed ? 18 : s.hovered ? 16 : 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: value ? t.c.bgBase : !s.enabled ? t.c.text4 : t.c.text2,
                    borderRadius: BorderRadius.circular(7),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// The name of each text field's purpose, for the status bar's "where keys go".
final fieldNames = Expando<String>('field name');

/// A single-line field. Esc leaves it and gives the keys back to the show.
class MpTextField extends StatefulWidget {
  const MpTextField({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.name,
    this.hint,
    this.onSubmitted,
    this.onEditingComplete,
    this.onChanged,
    this.onEscape,
    this.selectAllOnFocus,
    this.readOnly = false,
    this.obscureText = false,
    this.disableAutofill = false,
    this.keyboardType = TextInputType.text,
    this.textInputAction,
    this.large = false,
    this.wrapLines,
  }) : assert(wrapLines == null || wrapLines > 0 && !obscureText);
  final TextEditingController controller;
  final FocusNode focusNode;
  final String name;
  final String? hint;
  final bool? selectAllOnFocus;
  final bool obscureText;
  final bool disableAutofill;
  final bool readOnly;
  final TextInputType keyboardType;
  final TextInputAction? textInputAction;
  final bool large;
  /// Space for one logical line that wraps visually. Enter still submits.
  final int? wrapLines;
  final ValueChanged<String>? onSubmitted, onChanged;
  final VoidCallback? onEscape, onEditingComplete;

  // Clearing is an edit inside this field. Keep the insertion point and
  // editing connection through a click. Tab and activation still work.
  static Widget clearButton(TextEditingController text, FocusNode field, {
    required String tooltip,
    String? label,
    String? semanticLabel,
    bool enabled = true,
    VoidCallback? onClear,
  }) => TextFieldTapRegion(
    child: Semantics(
      container: true,
      identifier: 'mp-clear-search',
      child: MpButton(
        icon: label == null ? MpIcons.x : null,
        label: label, tooltip: tooltip, semanticLabel: semanticLabel,
        kind: label == null ? ButtonKind.ghost : ButtonKind.quiet,
        onPressed: !enabled ? null : () {
          text.clear();
          field.requestFocus();
          onClear?.call();
        },
      ),
    ),
  );

  /// On Web the engine queues a blur when a button takes DOM focus. Allow
  /// it to finish before reattaching the input or the next query is lost.
  static Future<void> refocus(FocusNode field) async {
    if (!kIsWeb) {
      field.requestFocus();
      return;
    }
    field.unfocus();
    // Finish the pointer event first. Its focus changes run in microtasks,
    // so the current frame can still expose the old input as focused.
    await Future<void>.delayed(Duration.zero);
    await WidgetsBinding.instance.endOfFrame;
    if (field.context?.mounted == true && field.canRequestFocus) field.requestFocus();
  }

  @override
  State<MpTextField> createState() => _MpTextFieldState();
}

class _MpTextFieldState extends State<MpTextField> {
  @override
  void initState() {
    super.initState();
    widget.focusNode.addListener(_rebuild);
    widget.controller.addListener(_rebuild);
  }

  @override
  void didUpdateWidget(MpTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusNode != oldWidget.focusNode) {
      oldWidget.focusNode.removeListener(_rebuild);
      widget.focusNode.addListener(_rebuild);
    }
    if (widget.controller != oldWidget.controller) {
      oldWidget.controller.removeListener(_rebuild);
      widget.controller.addListener(_rebuild);
    }
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_rebuild);
    widget.controller.removeListener(_rebuild);
    super.dispose();
  }

  void _rebuild() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    fieldNames[widget.focusNode] = widget.name;
    ensureEditorFont(widget.controller.text);
    final focused = widget.focusNode.hasFocus;
    final wrap = widget.wrapLines;
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): widget.onEscape ?? widget.focusNode.unfocus},
      child: Semantics(
        // Keep the same Web input when a nearby Clear button appears or disappears.
        container: true,
        // EditableText owns the field role. A second role creates a second input on Web.
        enabled: !widget.readOnly,
        label: widget.name,
        hint: widget.controller.text.isEmpty && widget.hint != widget.name ? widget.hint : null,
        onTap: widget.readOnly ? null : widget.focusNode.requestFocus,
        child: MouseRegion(cursor: SystemMouseCursors.text, child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: widget.readOnly ? null : widget.focusNode.requestFocus,
          child: Container(
            height: t.height(widget.large ? MpHeight.controlLg + MpSpace.s0 : MpHeight.control) +
                ((wrap ?? 1) - 1) * t.height(MpFont.lhBody),
            // Keep the editing surface fixed when the focus ring gains a pixel.
            padding: EdgeInsets.symmetric(horizontal: MpSpace.s1 - (focused ? 1 : 0), vertical: focused ? 0 : 1),
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              color: widget.readOnly ? t.c.bgPanel : focused ? t.c.bgControl : t.c.bgBase,
              border: Border.all(color: focused ? t.c.accent : t.c.strokeStrong, width: focused ? 2 : 1),
              borderRadius: BorderRadius.circular(MpRadius.control),
            ),
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                if (widget.controller.text.isEmpty && widget.hint != null)
                  ExcludeSemantics(child: IgnorePointer(
                    child: Text(widget.hint!, style: t.body.copyWith(color: t.c.text3), maxLines: 1, overflow: TextOverflow.ellipsis),
                  )),
                EditableText(
                  controller: widget.controller,
                  focusNode: widget.focusNode,
                  style: t.body,
                  cursorColor: t.c.text1,
                  backgroundCursorColor: t.c.text4,
                  selectionColor: t.c.accentTint,
                  selectAllOnFocus: widget.selectAllOnFocus,
                  maxLines: wrap == null ? 1 : null,
                  inputFormatters: wrap == null ? null : [FilteringTextInputFormatter.singleLineFormatter],
                  readOnly: widget.readOnly,
                  obscureText: widget.obscureText,
                  // These are booth fields. Browser autofill leaves invisible
                  // forms with old search terms and drafts in the reading order.
                  autofillHints: null,
                  enableSuggestions: !widget.disableAutofill,
                  autocorrect: !widget.disableAutofill,
                  keyboardType: widget.keyboardType,
                  textInputAction: widget.textInputAction ?? (wrap == null ? null : TextInputAction.done),
                  onEditingComplete: widget.onEditingComplete,
                  onChanged: widget.onChanged,
                  onSubmitted: widget.onSubmitted,
                ),
              ],
            ),
          ),
        )),
      ),
    );
  }
}

/// Keep hints outside a group of monitors or a multi-row segment heading.
class MpTooltipBoundary extends InheritedWidget {
  const MpTooltipBoundary({super.key, required super.child});

  @override
  bool updateShouldNotify(MpTooltipBoundary oldWidget) => false;
}

/// A control whose menu is open needs no hint: that would cover the menu.
class TooltipRest extends InheritedWidget {
  const TooltipRest({super.key, required this.when, required super.child});
  final bool Function() when;

  @override
  bool updateShouldNotify(TooltipRest oldWidget) => false;
}

/// Keep focus immediate. Show a hint only if the operator pauses on a control.
class MpTooltip extends StatefulWidget {
  const MpTooltip({super.key, required this.message, required this.child, this.onlyWhenClipped = false, this.preview,
    this.excludeFromSemantics = false});
  final bool onlyWhenClipped;
  /// The child already announces the complete message.
  final bool excludeFromSemantics;

  /// A non-interactive preview, mounted only while visible. Keep the text
  /// alternative in [message] and the action on the original control.
  final Widget? preview;
  final String message;
  final Widget child;

  @override
  State<MpTooltip> createState() => _MpTooltipState();
}

class _MpTooltipState extends State<MpTooltip> {
  static _MpTooltipState? _active;
  /// A click or a closing menu also moves the focus. Only a move with these keys asks what the control does.
  static final _moves = {LogicalKeyboardKey.tab, LogicalKeyboardKey.arrowUp, LogicalKeyboardKey.arrowDown,
    LogicalKeyboardKey.arrowLeft, LogicalKeyboardKey.arrowRight};
  final _portal = OverlayPortalController();
  Timer? _delay;
  Offset? _pointer;
  bool _overTip = false;
  BuildContext? _textContext;

  @override
  void didUpdateWidget(MpTooltip oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A shortcut can move to a different occurrence while the pointer rests.
    if (widget.message.isEmpty && oldWidget.message.isNotEmpty) _hide();
  }

  void _schedule(int milliseconds) {
    _delay?.cancel();
    if (_portal.isShowing || widget.message.isEmpty) return;
    // A Space or F-key during the delay must cancel the pending hint too.
    if (_delay == null) FocusManager.instance.addEarlyKeyEventHandler(_key);
    _delay = Timer(Duration(milliseconds: milliseconds), _show);
  }

  void _cancel() {
    if (_delay == null) return;
    _delay!.cancel();
    _delay = null;
    FocusManager.instance.removeEarlyKeyEventHandler(_key);
  }

  void _hide() {
    _cancel();
    if (_active != this) return;
    _overTip = false;
    _active = null;
    if (mounted && _portal.isShowing) _portal.hide();
  }

  KeyEventResult _key(KeyEvent event) {
    if (event is KeyDownEvent) _hide();
    // Keep keyboard commands, including Escape in a dialog, on their usual path.
    return KeyEventResult.ignored;
  }

  void _show() {
    if (!mounted || widget.message.isEmpty ||
        context.getInheritedWidgetOfExactType<TooltipRest>()?.when() == true) {
      return _hide();
    }
    // Showing a hover overlay can detach a focused Web input and select
    // its entire draft, even under a stationary pointer after dismissal.
    if (kIsWeb && _pointer != null) {
      final focus = FocusManager.instance.primaryFocus?.context;
      if (focus != null && focus.mounted && focus.findAncestorWidgetOfExactType<EditableText>() != null) return _hide();
    }
    if (widget.onlyWhenClipped && _textContext?.mounted == true) {
      var paragraph = _textContext!.findRenderObject();
      // A Text with a separate semantic label wraps its paragraph.
      while (paragraph is RenderProxyBox) {
        paragraph = paragraph.child;
      }
      if (paragraph is RenderParagraph && paragraph.hasSize && !paragraph.didExceedMaxLines) return _hide();
    }
    if (_active != this) {
      _active?._hide();
      _active = this;
    }
    _portal.show();
  }

  void _leave() {
    if (!_portal.isShowing) return _hide();
    _delay?.cancel();
    if (!_overTip) {
      // Allow the pointer to cross the small gap to read the tooltip.
      _delay = Timer(const Duration(milliseconds: 150), _hide);
    }
  }

  @override
  void dispose() {
    _cancel();
    if (_active == this) _active = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    // A tooltip may show the complete label of a truncated control. Text
    // already exposes the whole string, even when only one line fits.
    final label = switch (widget.child) {
      Text text => text.semanticsLabel ?? text.data,
      Pressable button => button.semanticLabel,
      Semantics node => node.properties.label,
      _ => null,
    };
    // Keep the full visual tooltip. Announce only the explanation when
    // the control already names the action, with or without a chosen value.
    final message = widget.message;
    String? help = widget.excludeFromSemantics || label == message ? null : message;
    if (help != null && label != null) {
      final end = message.indexOf('. ');
      if (end > 0) {
        final title = message.substring(0, end);
        if (label == title || label.startsWith('$title · ')) help = message.substring(end + 2);
      }
    }
    return Semantics(
      tooltip: help,
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (focused) {
          if (!focused) {
            _hide();
          } else if (_pointer == null && HardwareKeyboard.instance.logicalKeysPressed.any(_moves.contains)) {
            // Keep the ring immediate. A quick Tab through the toolbar must
            // not cover the workspace with a succession of descriptions.
            _schedule(400);
          }
        },
        child: MouseRegion(
          onEnter: (event) {
            if (event.buttons != 0) return; // no new tooltip under a drag proxy
            _pointer = event.position;
            _schedule(500);
          },
          onHover: (event) => _pointer = event.position,
          onExit: (_) {
            _pointer = null;
            _leave();
          },
          child: Listener(
            onPointerDown: (_) => _hide(),
            onPointerSignal: (_) => _hide(),
            child: OverlayPortal(
              overlayLocation: OverlayChildLocation.rootOverlay,
              controller: _portal,
              overlayChildBuilder: (_) {
                final target = context.findRenderObject()! as RenderBox;
                final overlay = Overlay.of(context, rootOverlay: true).context.findRenderObject()! as RenderBox;
                final topLeft = target.localToGlobal(Offset.zero, ancestor: overlay);
                final region = context.getElementForInheritedWidgetOfExactType<MpTooltipBoundary>()?.findRenderObject();
                final avoid = region is RenderBox && region.hasSize
                    ? region.localToGlobal(Offset.zero, ancestor: overlay) & region.size
                    : null;
                final anchor = _pointer == null
                    ? topLeft & target.size
                    : overlay.globalToLocal(_pointer!) & Size.zero;
                return Positioned.fill(
                  child: CustomSingleChildLayout(
                    delegate: _TooltipLayout(anchor, topLeft & target.size, avoid, preview: widget.preview != null),
                    child: MouseRegion(
                      opaque: widget.preview != null,
                      hitTestBehavior: widget.preview == null ? HitTestBehavior.translucent : HitTestBehavior.opaque,
                      onEnter: (_) {
                        _overTip = true;
                        _delay?.cancel();
                      },
                      onExit: (_) {
                        _overTip = false;
                        if (_pointer == null) _leave();
                      },
                      // A click on a preview must never cue the slide underneath.
                      child: Listener(
                        onPointerDown: widget.preview == null ? null : (_) => _hide(),
                        onPointerSignal: widget.preview == null ? null : (_) => _hide(),
                        behavior: widget.preview == null ? HitTestBehavior.deferToChild : HitTestBehavior.opaque,
                        child: IgnorePointer(child: TweenAnimationBuilder<double>(
                          duration: t.dur(MpMotion.durPress),
                          curve: MpMotion.easeOut,
                          tween: Tween(begin: .55, end: 1),
                          builder: (_, opacity, child) => Opacity(opacity: opacity, child: child),
                          child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: MpSpace.s2, vertical: MpSpace.s1),
                          decoration: BoxDecoration(
                            color: t.c.bgControl,
                            border: Border.all(color: t.c.strokeStrong),
                            borderRadius: BorderRadius.circular(MpRadius.control),
                            boxShadow: MpShadow.tooltip,
                          ),
                          child: widget.preview ?? Text(widget.message, style: t.caption.copyWith(color: t.c.text1)),
                        ))),
                      ),
                    ),
                  ),
                );
              },
              child: widget.onlyWhenClipped ? Builder(builder: (context) {
                _textContext = context;
                return widget.child;
              }) : widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Keep a bubble clear of its control and the window edges. At the top of
/// the workspace it opens below the toolbar, away from the other actions.
class _TooltipLayout extends SingleChildLayoutDelegate {
  const _TooltipLayout(this.anchor, this.control, this.avoid, {required this.preview});
  final Rect anchor, control;
  final Rect? avoid;
  final bool preview;
  static const _edge = MpSpace.s1;
  static const _gap = MpSpace.s3;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) => BoxConstraints(
    maxWidth: math.min(360, math.max(0, constraints.maxWidth - 2 * _edge)),
    maxHeight: math.max(0, constraints.maxHeight - 2 * _edge),
  );

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    // Keep the whole toolbar available as focus moves along it.
    if (preview || control.top < childSize.height + _gap + _edge && avoid == null) {
      final group = avoid ?? control;
      final x = control.center.dx - childSize.width / 2;
      final left = x.clamp(_edge, math.max(_edge, size.width - _edge - childSize.width)).toDouble();
      final below = group.bottom + MpSpace.s1;
      if (below + childSize.height <= size.height - _edge) return Offset(left, below);
      final above = group.top - MpSpace.s1 - childSize.height;
      if (above >= _edge) return Offset(left, above);
    }
    if (avoid case final region?) {
      final left = region.left - _gap - childSize.width;
      final right = region.right + _gap;
      final y = (anchor.center.dy - childSize.height / 2).clamp(_edge, math.max(_edge, size.height - _edge - childSize.height)).toDouble();
      if (left >= _edge) return Offset(left, y);
      if (right + childSize.width <= size.width - _edge) return Offset(right, y);
    }
    final above = anchor.top - childSize.height - _gap;
    final besideRight = control.right + _gap;
    final besideLeft = control.left - _gap - childSize.width;
    final right = size.width - anchor.right > anchor.left;
    final double x;
    if (above >= _edge) {
      x = anchor.center.dx - childSize.width / 2;
    } else if (besideRight + childSize.width <= size.width - _edge) {
      x = besideRight;
    } else if (besideLeft >= _edge) {
      x = besideLeft;
    } else {
      x = right ? anchor.right + _gap : anchor.left - childSize.width - _gap;
    }
    final y = above >= _edge ? above : anchor.center.dy - childSize.height / 2;
    return Offset(
      x.clamp(_edge, math.max(_edge, size.width - _edge - childSize.width)),
      y.clamp(_edge, math.max(_edge, size.height - _edge - childSize.height)),
    );
  }

  @override
  bool shouldRelayout(_TooltipLayout oldDelegate) => oldDelegate.anchor != anchor ||
      oldDelegate.control != control || oldDelegate.avoid != avoid || oldDelegate.preview != preview;
}

/// A persistent condition (core not answering): a crossed-circle icon and plain bright text.
class MpBanner extends StatelessWidget {
  const MpBanner({super.key, required this.text, this.icon = MpIcons.err});
  final String text;
  final MpIcons icon;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(MpSpace.s2),
        decoration: BoxDecoration(
          color: t.c.bgRaised,
          border: Border.all(color: t.c.stroke),
          borderRadius: BorderRadius.circular(MpRadius.overlay),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            MpIcon(icon, color: icon == MpIcons.warn ? t.c.warn : t.c.err),
            const SizedBox(width: MpSpace.s1),
            Expanded(child: Text(text, style: t.body)),
          ],
        ),
      ),
    );
  }
}

/// A section label inside a pane ("Clear", "Timers").
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.icon, this.trailing});
  final String text;
  final MpIcons? icon;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: MpSpace.s1),
        child: Row(
          children: [
            if (icon != null) ...[MpIcon(icon!, color: t.c.text2), const SizedBox(width: MpSpace.s1)],
            Expanded(child: Text(text, style: t.label)),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

/// The one panel header of the grid (layout v2): 40 epx, a title, a quiet fact after it, and the
/// panel's few controls at the end. Every rail, the centre and every strip tool start with it.
class RegionHeader extends StatelessWidget {
  const RegionHeader(this.title, {super.key, this.meta, this.icon, this.trailing = const [], this.optionalMeta = false, this.titleWidget});
  final Widget? titleWidget;
  final bool optionalMeta;
  final String title;
  final String? meta;
  final MpIcons? icon;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return Container(
      constraints: BoxConstraints(minHeight: t.height(MpHeight.header),
        maxHeight: titleWidget == null ? t.height(MpHeight.header) : double.infinity),
      padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3),
      child: Row(
        children: [
          if (icon != null) ...[MpIcon(icon!, color: t.c.text2), const SizedBox(width: MpSpace.s1)],
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                final hideMeta = optionalMeta && box.maxWidth < 470 * t.textScale;
                final showMeta = !hideMeta && meta != null && meta!.isNotEmpty;
                return Row(
                  children: [
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: showMeta ? box.maxWidth * 0.65 : box.maxWidth),
                      child: titleWidget ?? Semantics(header: true, child: MpTooltip(
                        message: hideMeta && meta != null ? '$title\n$meta' : title,
                        onlyWhenClipped: !hideMeta || meta == null,
                        child: Text(title, style: t.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
                      )),
                    ),
                    if (showMeta) ...[
                      const SizedBox(width: MpSpace.s1),
                      Expanded(child: MpTooltip(
                        message: meta!, onlyWhenClipped: true,
                        child: Text(meta!, style: t.caption.copyWith(color: t.c.text3), maxLines: 1, overflow: TextOverflow.ellipsis),
                      )),
                    ],
                  ],
                );
              },
            ),
          ),
          for (final w in trailing) ...[const SizedBox(width: MpSpace.s1), w],
        ],
      ),
    );
  }
}
