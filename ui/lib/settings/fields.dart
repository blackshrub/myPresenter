import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../design/dialog.dart' show LiveKeys;
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../platform/windows.dart' show browserInputPending, openSite;
import '../show/playlist_pane.dart' show MpMenu;

/// The overlay page Settings and the first run share (prototype .sheet): a left navigation and a
/// scrolling body on the panel colour, over a 45 % black scrim. Esc and the close button close it.
class Sheet extends StatefulWidget {
  const Sheet({super.key, required this.label, required this.nav, required this.body, required this.onClose, this.footer, this.page});
  final String label;
  final int? page;
  final Widget nav, body;
  final Widget? footer;
  final VoidCallback? onClose;

  @override
  State<Sheet> createState() => _SheetState();
}

class _SheetState extends State<Sheet> {
  // Autofocus alone yields to an already focused toolbar button. Explicitly
  // take the keys, including when the macOS Settings menu opens the sheet.
  final _scope = FocusScopeNode(debugLabel: 'settings');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_scope.hasFocus) _scope.requestScopeFocus();
    });
  }

  @override
  void dispose() {
    _scope.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final size = MediaQuery.sizeOf(context);
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): () => widget.onClose?.call()},
      child: FocusScope(
        node: _scope,
        child: ColoredBox(
          color: const Color(0x73000000),
          child: Center(
            child: Semantics(
              scopesRoute: true,
              explicitChildNodes: true,
              namesRoute: true,
              label: widget.label,
              child: MpArrive(panel: true, origin: Alignment.bottomCenter, child: Container(
                width: (size.width - 48).clamp(0, t.textScale > 1.2 ? 1080 : 904),
                height: (size.height - 120).clamp(0, t.textScale > 1.2 ? 720 : 496),
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: t.c.bgPanel,
                  border: Border.all(color: t.c.stroke),
                  borderRadius: BorderRadius.circular(MpRadius.overlay),
                  boxShadow: MpShadow.dialog,
                ),
                child: Stack(
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          width: t.textScale > 1.2 ? 268 : 216,
                          color: t.c.bgBase,
                          padding: const EdgeInsets.symmetric(vertical: MpSpace.s3, horizontal: MpSpace.s1),
                          child: widget.nav,
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(child: MpPaneChange(depth: widget.page ?? 0, child: KeyedSubtree(key: ValueKey(widget.page), child: widget.body))),
                              ?widget.footer,
                            ],
                          ),
                        ),
                      ],
                    ),
                    Positioned(
                      top: MpSpace.s2,
                      right: MpSpace.s3,
                      child: MpButton(
                        icon: MpIcons.x,
                        kind: ButtonKind.ghost,
                        tooltip: '${S.of(context).close} (Esc)',
                        onPressed: widget.onClose,
                      ),
                    ),
                  ],
                ),
              )),
            ),
          ),
        ),
      ),
    );
  }
}

/// A group label in the sheet's navigation ("This computer").
class NavGroup extends StatelessWidget {
  const NavGroup(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(MpSpace.s1, MpSpace.s2, MpSpace.s1, MpSpace.s0),
      child: Semantics(header: true, child: Text(text, style: t.label.copyWith(color: t.c.text3))),
    );
  }
}

/// Keep the current page and Close above the scrolling form, including at large text sizes.
class SheetPage extends StatelessWidget {
  const SheetPage({super.key, required this.title, required this.children});
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          constraints: BoxConstraints(minHeight: t.height(56)),
          padding: EdgeInsets.fromLTRB(MpSpace.s4, MpSpace.s1, t.height(56), MpSpace.s1),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.c.strokeSubtle))),
          child: Semantics(header: true, child: Text(title, style: t.title)),
        ),
        Expanded(child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(MpSpace.s4, MpSpace.s3, MpSpace.s4, MpSpace.s6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final (i, child) in children.indexed) ...[
              if (i != 0) const SizedBox(height: MpSpace.s2),
              child,
            ],
          ]),
        )),
      ],
    );
  }
}

/// Attribution and the official site stay with the routing controls.
class NdiNotice extends StatelessWidget {
  const NdiNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    return SiteLine(text: s.ndiTrademark, link: 'ndi.video', label: s.ndiWebsite, address: 'https://ndi.video/', style: t.caption);
  }
}

/// A line of text with a link to a website. If the OS has no default
/// browser, the operator can copy the address.
class SiteLine extends StatefulWidget {
  const SiteLine({super.key, required this.text, required this.link, required this.label, required this.address, required this.style});
  final String text, link, label, address;
  final TextStyle style;

  @override
  State<SiteLine> createState() => _SiteLineState();
}

class _SiteLineState extends State<SiteLine> {
  bool _copy = false;
  bool _copied = false;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    return Wrap(
      spacing: MpSpace.s1,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(widget.text, style: widget.style.copyWith(color: t.c.text3)),
        if (_copy)
          MpButton(tooltip: _copied ? s.siteCopiedTip : s.siteCopyTip, label: _copied ? s.phoneCopied : s.phoneCopy, kind: ButtonKind.ghost,
            icon: _copied ? MpIcons.check : MpIcons.link,
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: widget.address));
              if (mounted) setState(() => _copied = true);
            })
        else
          Semantics(link: true, child: Pressable(
            button: false, semanticLabel: widget.label,
            onPressed: () async {
              if (!await openSite(widget.address) && mounted) setState(() => _copy = true);
            },
            builder: (_, state) => FocusRing(show: state.focused, child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
              child: Text(widget.link, semanticsLabel: '', style: widget.style.copyWith(
                decoration: TextDecoration.underline,
                color: state.hovered || state.focused ? t.c.text1 : t.c.text2,
              )),
            )),
          )),
      ],
    );
  }
}

/// A paragraph at reading width (about 62 characters).
class Para extends StatelessWidget {
  const Para(this.text, {super.key, this.hint = false});
  final String text;
  final bool hint;
  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: Text(text, style: hint ? t.body.copyWith(color: t.c.text3) : t.body),
    );
  }
}

/// Put the label above the control when both no longer fit on one row.
class FieldRow extends StatelessWidget {
  const FieldRow({super.key, required this.label, required this.child, this.labelWidth = 180,
    this.maxWidth = 560, this.minControlWidth = 252});
  final String label;
  final Widget child;
  final double labelWidth, maxWidth, minControlWidth;
  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: LayoutBuilder(builder: (context, box) {
        if (box.maxWidth < labelWidth + minControlWidth * t.textScale) {
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: t.label), const SizedBox(height: MpSpace.s0), child,
          ]);
        }
        return Row(children: [
          SizedBox(width: labelWidth, child: Text(label, style: t.body)),
          const SizedBox(width: MpSpace.s2),
          Expanded(child: child),
        ]);
      }),
    );
  }
}

/// Keep both actions in place when a longer token replaces the mask.
class ApiTokenRow extends StatelessWidget {
  const ApiTokenRow({super.key, required this.token, required this.shown, required this.toggle,
    required this.onCopied, this.copied = false});
  final String token;
  final bool shown, copied;
  final VoidCallback toggle, onCopied;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    return FieldRow(
      label: s.setToken, labelWidth: 128, minControlWidth: 386,
      child: Row(children: [
        Expanded(child: Text(shown ? token : '••••-••••-••••-••••',
          style: t.bodyStrong.copyWith(fontFeatures: const [FontFeature.tabularFigures()]))),
        const SizedBox(width: MpSpace.s1),
        MpButton(tooltip: shown ? s.setHideTokenTip : s.setShowTokenTip, label: shown ? s.setHideToken : s.setShowToken,
          kind: ButtonKind.quiet, onPressed: token.isEmpty ? null : toggle),
        const SizedBox(width: MpSpace.s1),
        MpButton(tooltip: copied ? s.setCopiedTip : s.setCopyTip, label: copied ? s.setCopied : s.setCopy,
          kind: ButtonKind.quiet, onPressed: token.isEmpty ? null : () async {
            await Clipboard.setData(ClipboardData(text: token));
            if (context.mounted) onCopied();
          }),
      ]),
    );
  }
}

/// A plain notice with an icon (restart needed, where things are saved, results of a check).
class Notice extends StatelessWidget {
  const Notice(this.text, {super.key, this.icon = MpIcons.doc, this.color, this.boxed = false});
  final String text;
  final MpIcons icon;
  final Color? color;
  final bool boxed;
  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(padding: const EdgeInsets.only(top: 2), child: MpIcon(icon, color: color ?? t.c.text2)),
        const SizedBox(width: MpSpace.s1),
        Expanded(child: Text(text, style: boxed ? t.body : t.caption.copyWith(color: t.c.text2))),
      ],
    );
    if (!boxed) return ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: row);
    return Semantics(
      liveRegion: true,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 760),
        padding: const EdgeInsets.all(MpSpace.s2),
        decoration: BoxDecoration(
          color: t.c.bgRaised,
          border: Border.all(color: t.c.stroke),
          borderRadius: BorderRadius.circular(MpRadius.overlay),
        ),
        child: row,
      ),
    );
  }
}

/// The service guard (setup-and-settings.md, ia.md): what is locked, and the one explicit way in.
class LockBanner extends StatelessWidget {
  const LockBanner({super.key, required this.text, required this.unlock, required this.onUnlock, this.onLock});
  final String text, unlock;
  final VoidCallback onUnlock;
  final VoidCallback? onLock;
  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    return Semantics(
      liveRegion: true,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 1000),
        padding: const EdgeInsets.symmetric(horizontal: MpSpace.s2, vertical: MpSpace.s1),
        decoration: BoxDecoration(
          color: t.highContrast ? t.c.bgRaised : Color.alphaBlend(t.c.warn.withValues(alpha: 0.09), t.c.bgRaised),
          border: Border.all(color: t.highContrast ? t.c.stroke : Color.lerp(t.c.stroke, t.c.warn, 0.45)!),
          borderRadius: BorderRadius.circular(MpRadius.control),
        ),
        child: Row(
          children: [
            MpIcon(onLock == null ? MpIcons.lock : MpIcons.unlock, color: t.highContrast ? t.c.text1 : t.c.warn),
            const SizedBox(width: MpSpace.s2),
            Expanded(child: Text(text, style: t.body)),
            const SizedBox(width: MpSpace.s2),
            if (onLock == null)
              MpButton(label: unlock, tooltip: '$unlock. ${s.lockUnlockTip}', onPressed: onUnlock)
            else
              MpButton(label: s.edLockAgain, tooltip: s.lockAgainTip, onPressed: onLock),
          ],
        ),
      ),
    );
  }
}

/// A still frame lets the operator compare choices without a wall of moving
/// text. Only the pointed or keyboard-highlighted example plays, once.
class VisualChoice extends StatelessWidget {
  const VisualChoice({super.key, required this.name, required this.selected, this.tip,
    required this.onPressed, required this.picture, this.highlighted = false, this.duration, this.ratio, this.title, this.lines = 2});
  final String name;
  /// Shorter than the name, where the picture says the rest.
  final String? title;
  final int lines;
  final String? tip;
  final bool selected, highlighted;
  final VoidCallback onPressed;
  final Widget Function(double progress) picture;
  /// A fixed shape keeps the pictures of a row level when one name takes two lines.
  final double? ratio;
  final Duration? duration;

  Widget _frame(Widget picture) => ratio == null ? Expanded(child: picture) : AspectRatio(aspectRatio: ratio!, child: picture);

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final button = Pressable(
      semanticLabel: name, selected: selected, onPressed: onPressed,
      builder: (context, state) {
        final play = duration != null && !t.reducedMotion && highlighted;
        return FocusRing(show: state.focused || highlighted && !state.hovered, radius: MpRadius.card,
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: selected ? t.c.select : state.hovered ? t.c.bgControlHover : t.c.bgRaised,
              border: Border.all(color: selected || state.hovered ? t.c.selectStroke : t.c.strokeSubtle),
              borderRadius: BorderRadius.circular(MpRadius.card),
            ),
            child: ExcludeSemantics(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _frame(Stack(fit: StackFit.expand, children: [
                RepaintBoundary(child: play ? TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1), duration: duration!,
                  builder: (context, value, _) => picture(value),
                ) : picture(.58)),
                if (selected) Positioned(top: MpSpace.s0, right: MpSpace.s0, child: DecoratedBox(
                  decoration: BoxDecoration(color: t.c.bgPanel, shape: BoxShape.circle),
                  child: Padding(padding: const EdgeInsets.all(MpSpace.s0), child: MpIcon(MpIcons.check, color: t.c.text1)))),
              ])),
              Padding(padding: EdgeInsets.symmetric(horizontal: lines == 1 ? 6 : MpSpace.s1, vertical: 6),
                child: Text(title ?? name, style: t.label.copyWith(color: t.c.text1), maxLines: lines, overflow: TextOverflow.ellipsis)),
            ])),
          ));
      },
    );
    // Lyric previews keep their guidance below the grid, clear of the animated words.
    return tip == null ? button : MpTooltip(message: tip!, excludeFromSemantics: true, child: button);
  }
}

/// A button that shows the chosen value and opens the choices under it (a Windows combo box).
class ChoiceMenu<T> extends StatefulWidget {
  const ChoiceMenu({super.key, required this.label, required this.values, required this.selected, this.onSelect, this.onVisibilityChanged,
    this.width, this.icon, this.iconFor, this.placeholder = '', this.selectedLabel, this.searchable = true, this.searchHint, this.emptySearch, this.details,
    this.rowHeading, this.rowDetail, this.beside = false, this.kind = ButtonKind.standard, this.onPreview, this.previewLabel,
    this.tileBuilder, this.searchActions, this.tooltip, this.disclosure = false, this.flush = false, this.group,
    this.footer, this.controller, this.focusNode});
  final ButtonKind kind;
  final MpIcons? icon;
  final MpIcons? Function(T)? iconFor;
  final Widget Function(T value, String name, bool highlighted, VoidCallback choose)? tileBuilder;
  /// Switch between groups in the popup without changing the saved choice.
  final String Function(T value)? group;
  final Widget Function(ValueChanged<T> choose)? searchActions;
  final String? tooltip;
  final bool disclosure, flush;
  /// An action on the chosen value, under the choices.
  final Widget Function(VoidCallback close)? footer;
  /// A host that opens the choices from another place, or returns the focus to them.
  final MenuController? controller;
  final FocusNode? focusNode;
  final String label;
  final List<(T, String)> values;
  final T? selected;
  final ValueChanged<T>? onSelect;
  final ValueChanged<bool>? onVisibilityChanged;
  /// A temporary choice. Only a click or Enter commits [onSelect].
  final ValueChanged<T?>? onPreview;
  final String Function(String name)? previewLabel;
  final double? width;
  final String placeholder;
  /// The resolved value of a rule can be more useful than the rule's menu label.
  final String? selectedLabel;
  /// Numeric choices such as a slide count are easier to scan in order.
  final bool searchable;
  /// Let the operator see the inspector and its live sample while browsing.
  final bool beside;
  final String? searchHint, emptySearch;
  final String Function(T)? details;
  // Long slide lists need context while choosing, but only the position
  // belongs on the trigger. Resolve each line when the menu needs it.
  final String Function(T)? rowHeading;
  /// A second line below the name, for a list where the name is read first.
  final String Function(T)? rowDetail;

  bool get _twoLines => rowHeading != null || rowDetail != null;
  int get _columns => tileBuilder == null ? 1 : 3;
  double _rowHeight(MpTheme t) => tileBuilder != null ? t.height(136) :
      !_twoLines ? t.height(MpHeight.control) : t.twoLines(48);
  double _width(MpTheme t) => (tileBuilder != null ? 556 : !_twoLines ? 380 : 468) * t.textScale;

  double _searchHeight(MpTheme t, double available) {
    if (!_twoLines && tileBuilder == null) return 326 * t.textScale;
    // When scrolling to a repeat, keep its neighbours' numbers with their text.
    final field = t.height(MpHeight.control) + 3 * MpSpace.s1 + 2 + (previewLabel == null ? 0 : t.height(32)) +
        (group == null ? 0 : t.height(MpHeight.control) + MpSpace.s1);
    final row = _rowHeight(t);
    final limit = tileBuilder == null ? 6 : (values.length / _columns).ceil().clamp(1, 4);
    return field + row * ((available - field) / row).floor().clamp(1, limit);
  }

  String? _tip(T v) {
    final more = details?.call(v);
    if (rowHeading == null) return more;
    final heading = rowHeading!(v);
    return more == null || more.isEmpty ? heading : '$heading\n$more';
  }

  Widget _choice(T v, String name, {required bool current, required VoidCallback choose,
      bool autofocus = false, bool search = false}) {
    final more = details?.call(v);
    final heading = rowHeading?.call(v);
    final below = rowDetail?.call(v);
    final twoLines = heading != null && more != null && more.isNotEmpty;
    final full = twoLines ? '$heading\n$more' : below != null ? '$name\n$below' : heading;
    Widget choice(String text) => MpButton(
      label: text, overline: twoLines ? heading : null, subline: below,
      icon: iconFor?.call(v), trailingIcon: v == selected ? MpIcons.check : null,
      semanticLabel: full, tooltip: full ?? more ?? (search && onPreview == null ? name : null),
      kind: ButtonKind.ghost, wrapLabel: !search && heading == null && below == null, expand: true,
      selected: current, autofocus: autofocus, onPressed: choose,
    );
    return twoLines ? previewText(more, choice) : choice(heading ?? name);
  }

  @override
  State<ChoiceMenu<T>> createState() => _ChoiceMenuState<T>();
}

class _ChoiceMenuState<T> extends State<ChoiceMenu<T>> {
  late final _menu = widget.controller ?? MenuController();
  late final _trigger = widget.focusNode ?? FocusNode();

  @override
  void initState() {
    super.initState();
    LiveKeys.editing.addListener(_menu.close); // F12 leaves no open menu over Live
  }

  void _close() {
    _menu.close();
    _trigger.requestFocus();
  }

  @override
  void dispose() {
    LiveKeys.editing.removeListener(_menu.close);
    if (_menu.isOpen) {
      widget.onPreview?.call(null);
      widget.onVisibilityChanged?.call(false);
    }
    if (widget.focusNode == null) _trigger.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shown = widget.selectedLabel ?? widget.values.where((v) => v.$1 == widget.selected).firstOrNull?.$2 ?? widget.placeholder;
    final enabled = widget.onSelect != null && widget.values.isNotEmpty;
    return RawMenuAnchor(
      controller: _menu,
      childFocusNode: _trigger,
      builder: (context, menu, _) {
        final toggle = !enabled ? null : () => menu.isOpen ? _close() : menu.open();
        final button = widget.disclosure ? MpTooltip(message: widget.tooltip ?? widget.label,
          child: MpDisclosureRow(label: widget.label, summary: shown, icon: widget.icon, flush: widget.flush,
            open: menu.isOpen, focusNode: _trigger, onPressed: toggle),
        ) : MpButton(
          label: shown, icon: widget.selected == null ? widget.icon : widget.iconFor?.call(widget.selected as T) ?? widget.icon,
          kind: widget.kind, selected: menu.isOpen,
          tooltip: widget.tooltip ?? (widget.selected == null ? null : widget._tip(widget.selected as T)),
          trailingIcon: MpIcons.chevron, expand: true,
          focusNode: _trigger,
          semanticLabel: shown == widget.label || shown.startsWith('${widget.label} · ') ? shown : '${widget.label}: $shown',
          onPressed: toggle,
        );
        return Semantics(
          expanded: menu.isOpen,
          child: CallbackShortcuts(
            bindings: {
              if (enabled && !menu.isOpen) ...{
                const SingleActivator(LogicalKeyboardKey.arrowDown): () => menu.open(),
                const SingleActivator(LogicalKeyboardKey.arrowDown, alt: true): () => menu.open(),
              },
            },
            child: TooltipRest(when: () => _menu.isOpen, child: widget.width == null ? button : SizedBox(width: widget.width, child: button)),
          ),
        );
      },
      onOpen: () => widget.onVisibilityChanged?.call(true),
      onClose: () {
        widget.onPreview?.call(null);
        widget.onVisibilityChanged?.call(false);
      },
      overlayBuilder: (context, info) {
        final search = widget.tileBuilder != null || widget.onPreview != null || widget.searchable && widget.values.length > (widget.searchHint != null ? 8 : 10);
        final t = MpTheme.of(context);
        final above = (info.anchorRect.top - MpSpace.s0).clamp(0.0, info.overlaySize.height);
        // F1 and Next stay in reach under an open menu.
        final strip = LiveKeys.strip?.call(context) ?? 0;
        final floor = info.overlaySize.height - (info.anchorRect.bottom <= info.overlaySize.height - strip ? strip : 0);
        final below = (floor - info.anchorRect.bottom - MpSpace.s0).clamp(0.0, info.overlaySize.height);
        final room = info.anchorRect.left - MpSpace.s2;
        final viewport = widget.beside && search && room >= widget._width(t)
            ? Scrollable.maybeOf(this.context)?.context.findRenderObject() as RenderBox? : null;
        // Keep a side menu within its own scrollable panel, clear of Live commands.
        final bounds = viewport == null ? null :
            (viewport.localToGlobal(Offset.zero, ancestor: Overlay.of(this.context).context.findRenderObject()) & viewport.size);
        final side = bounds != null && bounds.height >= t.height(180);
        final height = search ? widget._searchHeight(t, side ? bounds.height : above > below ? above : below)
            : widget._rowHeight(t) * (widget.values.length + (widget.footer == null ? 0 : 1)) + 2 * MpSpace.s0;
        final opensDown = below >= height || below >= above;
        final maxWidth = (info.overlaySize.width - MpSpace.s1).clamp(0.0, info.overlaySize.width);
        final minWidth = info.anchorRect.width.clamp(0.0, maxWidth);
        final menuWidth = !widget._twoLines ? 360.0 : widget._width(t);
        final preferredWidth = (search ? widget._width(t) : menuWidth).clamp(minWidth, maxWidth);
        final alignRight = info.anchorRect.left + preferredWidth > maxWidth;
        final origin = side ? Alignment.centerRight : Alignment(alignRight ? 1 : -1, opensDown ? -1 : 1);
        final edge = alignRight ? info.overlaySize.width - info.anchorRect.right : info.anchorRect.left;
        final inset = edge.clamp(0.0, maxWidth - preferredWidth);
        return Positioned(
          left: side ? null : alignRight ? null : inset,
          right: side ? info.overlaySize.width - room : alignRight ? inset : null,
          top: side ? (info.anchorRect.center.dy - height / 2).clamp(bounds.top, bounds.bottom - height.clamp(0, bounds.height)) :
              opensDown ? info.anchorRect.bottom + MpSpace.s0 : null,
          bottom: side || opensDown ? null : info.overlaySize.height - info.anchorRect.top + MpSpace.s0,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: minWidth, maxWidth: maxWidth - inset,
                maxHeight: side ? bounds.height : opensDown ? below : above),
            child: CallbackShortcuts(
              bindings: {const SingleActivator(LogicalKeyboardKey.escape): _close},
              child: search ? FocusScope(
                autofocus: true, child: TapRegion(
                  groupId: info.tapRegionGroupId,
                  behavior: HitTestBehavior.opaque,
                  consumeOutsideTaps: true,
                  onTapOutside: (_) => _close(),
                  child: MpArrive(origin: origin, animate: widget.tileBuilder == null,
                    child: _SearchChoices<T>(menu: widget, close: _close, height: height)),
                ),
              ) : MpMenu(anchor: info, controller: _menu, origin: origin, maxWidth: menuWidth, children: [
                  for (final (i, (v, name)) in widget.values.indexed)
                    widget._choice(v, name, current: v == widget.selected,
                      autofocus: v == widget.selected || i == 0 && widget.selected == null,
                      choose: () {
                        _close();
                        widget.onSelect?.call(v);
                      },
                    ),
                  if (widget.footer case final footer?) ...[_menuLine(t), footer(_close)],
              ]),
            ),
          ),
        );
      },
    );
  }
}

Widget _menuLine(MpTheme t) => Container(height: 1, color: t.c.stroke, margin: const EdgeInsets.symmetric(vertical: MpSpace.s0));

/// Large libraries stay inside the choice popup. Build only the visible rows.
class _SearchChoices<T> extends StatefulWidget {
  const _SearchChoices({required this.menu, required this.close, required this.height});
  final double height;
  final ChoiceMenu<T> menu;
  final VoidCallback close;

  @override
  State<_SearchChoices<T>> createState() => _SearchChoicesState<T>();
}

class _SearchChoicesState<T> extends State<_SearchChoices<T>> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  final _list = ScrollController();
  // Keep the grid, the search field and all other samples still as the cursor moves.
  final _highlight = ValueNotifier<int?>(null);
  int? _focusedTile;
  String? _group;
  List<(T, String)> get _values {
    final menu = widget.menu;
    final group = menu.group;
    return group == null ? menu.values : menu.values.where((v) => group(v.$1) == _group).toList();
  }
  int _pick = 0;
  bool _filtered = false;
  bool _keyboard = false;

  @override
  void initState() {
    super.initState();
    _group = widget.menu.group?.call(widget.menu.selected ?? widget.menu.values.first.$1);
    _pick = _currentIndex();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focus.requestFocus();
      _reveal(widget.menu._rowHeight(MpTheme.of(context)));
    });
  }

  int _currentIndex() {
    final at = _values.indexWhere((v) => v.$1 == widget.menu.selected);
    return at < 0 ? 0 : at;
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    _list.dispose();
    _highlight.dispose();
    super.dispose();
  }

  void _choose(T value) {
    widget.close();
    widget.menu.onSelect?.call(value);
  }

  void _filter(String value, double height) {
    _pick = value.trim().isEmpty ? _currentIndex() : 0;
    _keyboard = value.trim().isNotEmpty;
    _highlight.value = _keyboard ? _pick : null;
    _filtered = true;
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _reveal(height); });
  }

  // A fast first keystroke can land on the page after Flutter has focused
  // the search field but before the browser input takes over. Losing the
  // leading digit sends "14" to slide 4. Leave IME and shortcuts alone.
  KeyEventResult _openingKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || event.synthesized || !_focus.hasPrimaryFocus ||
        !browserInputPending || !_text.value.composing.isCollapsed) {
      return KeyEventResult.ignored;
    }
    final keys = HardwareKeyboard.instance;
    final char = event.character;
    if (keys.isControlPressed || keys.isAltPressed || keys.isMetaPressed ||
        char == null || char.runes.length != 1 || char.trim().isEmpty) {
      return KeyEventResult.ignored;
    }
    final value = _text.text + char;
    _text.value = TextEditingValue(text: value, selection: TextSelection.collapsed(offset: value.length));
    _filter(value, widget.menu._rowHeight(MpTheme.of(context)));
    return KeyEventResult.handled;
  }

  void _move(int step, List<(T, String)> matches, double height) {
    if (matches.isEmpty) return;
    _keyboard = true;
    _pick = (_pick + step).clamp(0, matches.length - 1);
    if (widget.menu.tileBuilder == null) {
      setState(() {});
    } else {
      _highlight.value = _pick;
    }
    widget.menu.onPreview?.call(matches[_pick].$1);
    _reveal(height);
  }

  void _reveal(double height) {
    if (!_list.hasClients) return;
    final top = (_pick ~/ widget.menu._columns) * height;
    final bottom = top + height - _list.position.viewportDimension;
    if (top < _list.offset) {
      _list.jumpTo(top);
    } else if (bottom > _list.offset) {
      _list.jumpTo(bottom.clamp(0.0, _list.position.maxScrollExtent));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final menu = widget.menu;
    return Container(
      width: menu._width(t), height: widget.height, padding: const EdgeInsets.all(MpSpace.s1),
      decoration: BoxDecoration(
        color: t.c.bgPanel, border: Border.all(color: t.c.strokeStrong),
        borderRadius: BorderRadius.circular(MpRadius.overlay), boxShadow: MpShadow.flyout,
      ),
      child: ValueListenableBuilder(
        valueListenable: _text,
        builder: (_, field, _) {
          final query = field.text.trim().toLowerCase();
          final words = query.split(RegExp(r'\s+'));
          final values = _values;
          final matches = query.isEmpty ? values : values.where((v) {
            final label = v.$2.toLowerCase();
            if (words.every(label.contains)) return true;
            if (menu.details == null) return false;
            final more = menu._tip(v.$1)!.toLowerCase();
            return words.every((word) => label.contains(word) || more.contains(word));
          }).toList();
          // Enter chooses the first result. A page number or an exact name
          // takes precedence over the same string buried in another row.
          if (query.isNotEmpty && matches.length > 1) {
            final exact = matches.indexWhere((v) => v.$2.trim().toLowerCase() == query);
            final first = exact >= 0 ? exact : matches.indexWhere((v) => v.$2.trimLeft().toLowerCase().startsWith(query));
            if (first > 0) matches.insert(0, matches.removeAt(first));
          }
          final height = menu._rowHeight(t);
          final hint = menu.searchHint ?? S.of(context).search;
          if (_filtered && menu.onPreview != null) {
            _filtered = false;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && field.text == _text.text) menu.onPreview?.call(matches.elementAtOrNull(_pick)?.$1);
            });
          }
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (menu.group case final group?) ...[
              Segmented<String>(
                values: [for (final name in menu.values.map((v) => group(v.$1)).toSet()) (name, name)],
                selected: _group,
                onSelect: (name) {
                  if (name == _group) return;
                  setState(() => _group = name);
                  _text.clear();
                  _filter('', height);
                  _focus.requestFocus();
                },
              ),
              const SizedBox(height: MpSpace.s1),
            ],
            Row(children: [
              Expanded(child: Focus(
                canRequestFocus: false, onKeyEvent: _openingKey,
                child: CallbackShortcuts(
                  bindings: {
                    const SingleActivator(LogicalKeyboardKey.arrowUp): () => _move(-menu._columns, matches, height),
                    const SingleActivator(LogicalKeyboardKey.arrowDown): () => _move(menu._columns, matches, height),
                    if (menu.tileBuilder != null && field.text.isEmpty) ...{
                      const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _move(-1, matches, height),
                      const SingleActivator(LogicalKeyboardKey.arrowRight): () => _move(1, matches, height),
                    },
                  },
                  child: MpTextField(
                    controller: _text, focusNode: _focus, name: hint, hint: hint,
                    onChanged: (value) => _filter(value, height),
                    onEscape: widget.close,
                    // With no result, leave the current input connection intact.
                    // Re-requesting focus on Web can leave the caret visible but
                    // the keyboard disconnected until the menu is reopened.
                    onEditingComplete: matches.isEmpty ? _text.clearComposing : null,
                    onSubmitted: matches.isEmpty ? null : (_) {
                      if (_pick < matches.length) _choose(matches[_pick].$1);
                    },
                  ),
                ),
              )),
              if (field.text.isNotEmpty)
                MpButton(icon: MpIcons.x, kind: ButtonKind.ghost, tooltip: S.of(context).clearSearch,
                  onPressed: () {
                    _text.clear();
                    _filter('', height);
                    _focus.requestFocus();
                  }),
              if (menu.searchActions != null) menu.searchActions!(_choose),
            ]),
            const SizedBox(height: MpSpace.s1),
            Expanded(child: matches.isEmpty
                ? Semantics(liveRegion: true, child: Text(menu.emptySearch ?? S.of(context).noMatch(field.text.trim()),
                    style: t.caption, maxLines: 2, overflow: TextOverflow.ellipsis))
                : RawScrollbar(
                  controller: _list, thumbVisibility: true, thumbColor: t.c.text3,
                  radius: const Radius.circular(3), thickness: 4,
                  child: menu.tileBuilder != null ? GridView.builder(
                    key: ValueKey((_group, query)), controller: _list, itemCount: matches.length,
                    scrollCacheExtent: ScrollCacheExtent.pixels(height),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: menu._columns, mainAxisExtent: height),
                    itemBuilder: (_, index) {
                      final (value, name) = matches[index];
                      Widget tile(bool active) => menu.tileBuilder!(value, name, active, () => _choose(value));
                      return Focus(canRequestFocus: false, includeSemantics: false, onFocusChange: (focused) {
                        // Tab moves real focus. Keep the sample and spoken hint
                        // on the same tile as Enter, just as for arrow keys.
                        if (focused) {
                          _focusedTile = _pick = index;
                          _keyboard = true;
                          _highlight.value = index;
                        } else if (_focusedTile == index) {
                          _focusedTile = null;
                          if (_keyboard && _highlight.value == index) _highlight.value = null;
                        }
                      }, child: MouseRegion(onHover: (_) {
                        _keyboard = false;
                        _pick = index;
                        _highlight.value = index;
                      }, onExit: (_) {
                        if (!_keyboard && _highlight.value == index) {
                          _pick = _focusedTile ?? index;
                          _highlight.value = _focusedTile;
                        }
                      }, child: Padding(padding: const EdgeInsets.all(MpSpace.s0),
                        child: ValueListenableBuilder(
                          valueListenable: _highlight,
                          child: tile(false),
                          builder: (_, active, child) => active == index ? tile(true) : child!,
                        ))));
                    },
                  ) : ListView.builder(
                    key: ValueKey(query), controller: _list, itemCount: matches.length,
                    padding: const EdgeInsets.only(right: MpSpace.s0),
                    itemExtent: height,
                    itemBuilder: (_, index) {
                      final (value, name) = matches[index];
                      final button = menu._choice(value, name, current: index == _pick,
                        search: true, choose: () => _choose(value));
                      if (menu.onPreview == null) return button;
                      // A keyboard scroll can put a new row below a stationary
                      // pointer. Only real mouse movement may change the choice.
                      return MouseRegion(onHover: (_) {
                        if (_pick == index) return;
                        setState(() => _pick = index);
                        menu.onPreview!(value);
                      }, child: button);
                    },
                  ))),
            if (menu.footer case final footer?) ...[_menuLine(t), footer(widget.close)],
            if (menu.previewLabel != null && matches.isNotEmpty)
              Padding(padding: const EdgeInsets.all(MpSpace.s1), child: ValueListenableBuilder(
                valueListenable: _highlight,
                builder: (_, _, _) => Semantics(liveRegion: true,
                  child: Text(menu.previewLabel!(matches[_pick.clamp(0, matches.length - 1)].$2),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: t.caption)))),
          ]);
        },
      ),
    );
  }
}

/// A one-line field that hands its text over on Enter or when it loses focus; [check] returns the
/// sentence to show under it when the text is not acceptable.
class CommitField extends StatefulWidget {
  const CommitField({super.key, required this.value, required this.name, required this.onCommit,
    this.check, this.hint, this.width, this.autofocus = false, this.onCancel, this.onEditing});
  final String value, name;
  final ValueChanged<String> onCommit;
  /// Lets an Apply button reflect the value being typed before this field loses focus.
  final void Function(bool changed, bool valid)? onEditing;
  /// A temporary editor also ends when the value is unchanged or the operator presses Escape.
  final VoidCallback? onCancel;
  final String? Function(String)? check;
  final String? hint;
  final double? width;
  final bool autofocus;

  @override
  State<CommitField> createState() => _CommitFieldState();
}

class _CommitFieldState extends State<CommitField> {
  late final _text = TextEditingController(text: widget.value);
  final _focus = FocusNode();
  String? _problem;
  bool _finished = false;
  String? _submitted;

  @override
  void initState() {
    super.initState();
    _text.addListener(() {
      // Validate on submission first, then clear the warning while the operator corrects it.
      if (!_focus.hasFocus || !mounted || (widget.onEditing == null && _problem == null)) return;
      final value = _text.text.trim();
      final error = widget.check?.call(value);
      if (_problem != error) setState(() => _problem = error);
      widget.onEditing?.call(value != widget.value, error == null);
    });
    _focus.addListener(() {
      if (_focus.hasFocus) {
        _submitted = null;
      } else if (_focus.canRequestFocus) {
        // An interruption such as F9 excludes the whole panel from focus.
        // It must not commit the draft, especially a live audio level.
        _commit(_text.text, leaving: true);
      }
    });
    if (widget.autofocus) {
      _text.selection = TextSelection(baseOffset: 0, extentOffset: _text.text.length);
      _focus.requestFocus();
    }
  }

  @override
  void didUpdateWidget(CommitField old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value && !_focus.hasFocus) {
      _text.text = widget.value;
      _problem = null;
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _cancel() {
    if (_finished) return;
    _finished = true;
    _focus.unfocus();
    widget.onCancel?.call();
  }

  void _commit(String v, {bool leaving = false}) {
    if (_finished || !mounted) return;
    final name = v.trim();
    final problem = widget.check?.call(name);
    if (widget.onCancel != null && (name == widget.value.trim() || (problem != null && leaving))) {
      _cancel();
      return;
    }
    if (problem != _problem) setState(() => _problem = problem);
    if (problem == null) widget.onEditing?.call(false, true);
    if (problem != null || name == widget.value || _submitted == name) return;
    // Enter can dispatch both onSubmitted and a loss of focus in the same frame.
    _submitted = name;
    _finished = widget.onCancel != null;
    widget.onCommit(name);
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final field = MpTextField(controller: _text, focusNode: _focus, name: widget.name, hint: widget.hint,
      onSubmitted: _commit, onEscape: widget.onCancel == null ? null : _cancel);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        TapRegion(
          onTapOutside: (_) { if (_focus.hasFocus) _focus.unfocus(); },
          child: widget.width == null ? field : SizedBox(width: widget.width, child: field),
        ),
        if (_problem != null)
          Padding(
            padding: const EdgeInsets.only(top: MpSpace.s0),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                MpIcon(MpIcons.err, color: t.c.err),
                const SizedBox(width: MpSpace.s0),
                Flexible(child: Semantics(liveRegion: true, child: Text(_problem!, style: t.caption.copyWith(color: t.c.text1)))),
              ],
            ),
          ),
      ],
    );
  }
}

/// A number check for [CommitField]: the sentence for a value outside [min]..[max], or null.
String? Function(String) numberIn(BuildContext context, num min, num max) {
  final s = S.of(context);
  String show(num n) => n is int || n == n.roundToDouble() ? n.toStringAsFixed(0) : '$n';
  return (v) {
    final n = double.tryParse(v.replaceFirst('−', '-').replaceFirst(',', '.'));
    return n == null || !n.isFinite || n < min || n > max ? s.setRange(show(min), show(max)) : null;
  };
}

/// [numberIn]'s value.
double parseNumber(String v) => double.parse(v.replaceFirst('−', '-').replaceFirst(',', '.'));
