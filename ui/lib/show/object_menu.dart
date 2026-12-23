part of 'playlist_pane.dart';

/// Secondary actions reuse the same overlay, dismissal and keyboard handling
/// as a visible menu. Opening one never invokes the object's primary action.
class ObjectAction {
  const ObjectAction(this.label, this.icon, this.run, {this.keys, this.startsGroup = false, this.tip, this.key});
  final String label;
  final MpIcons icon;
  final VoidCallback run;
  final String? keys;
  final Key? key;
  final bool startsGroup;
  /// What a press does, in the form of copy.md#tooltips.
  final String? tip;
}

/// The label and its effect must still agree if the rundown changes while
/// the menu is open. Preparing a card also opens its preview in the grid.
ObjectAction? cueAction(S s, ShowController show, Target? target, {bool wholeCard = false}) {
  if (target == null || !show.canPrepare(target)) return null;
  final plan = show.playlistId.value;
  final armed = show.cue.value;
  final cancel = armed == target;
  final label = wholeCard ? s.livePrepareNext : s.cueForNext;
  final tip = wholeCard ? s.livePrepareNextTip : s.cueForNextTip;
  return ObjectAction(cancel ? s.liveCancelCue : label, cancel ? MpIcons.x : MpIcons.forward, () {
    if (!show.canPrepare(target) || show.playlistId.value != plan || show.cue.value != armed) return;
    if (!wholeCard && (show.viewedId != target.presentationId ||
        show.slideTarget(target.item, target.presentationId, target.index) != target)) {
      return;
    }
    if (wholeCard && (target.item == null || show.itemTarget(target.item!) != target)) return;
    if (cancel) {
      show.cue.value = null;
    } else if (wholeCard) {
      show.cueItem(target.item!);
    } else {
      show.cue.value = target;
    }
  }, key: ValueKey((plan, target, armed)), tip: cancel ? s.cancelCueTip : tip);
}

class ObjectMenu extends StatelessWidget {
  const ObjectMenu({super.key, required this.actions, required Widget this.child, this.leadingActions, this.autofocusFirst = true})
      : trigger = null, onOpen = null;
  const ObjectMenu.withTrigger({super.key, required this.actions, required this.trigger, this.onOpen})
      : assert(trigger != null), child = null, leadingActions = null, autofocusFirst = true;
  final VoidCallback? onOpen;
  final List<ObjectAction> actions;
  // Resolve the first playable slide only when a card menu opens.
  final List<ObjectAction> Function()? leadingActions;
  final bool autofocusFirst;
  final Widget? child;
  final Widget Function(FocusNode focus, VoidCallback toggle)? trigger;

  @override
  Widget build(BuildContext context) {
    if (actions.isEmpty && leadingActions == null) return child!;
    return MpActionMenu(
      label: actions.firstOrNull?.label ?? S.of(context).edPreview, icon: MpIcons.more, target: child,
      trigger: trigger, contextual: trigger != null, alignRight: trigger != null,
      maxWidth: trigger != null ? 296 : 360,
      onVisibilityChanged: onOpen == null ? null : (open) { if (open) onOpen!(); },
      items: (close) => [
        for (final (i, action) in [...?leadingActions?.call(), ...actions].indexed) ...[
          if (i > 0 && action.startsGroup)
            Container(height: 1, margin: const EdgeInsets.symmetric(vertical: MpSpace.s0), color: MpTheme.of(context).c.strokeSubtle),
          MpButton(
            key: action.key, icon: action.icon, label: action.label, keys: action.keys, keyCap: true, autofocus: autofocusFirst && i == 0,
            kind: ButtonKind.ghost, expand: true, wrapLabel: true, tooltip: action.tip,
            onPressed: () {
              if (!context.mounted) return;
              close();
              if (context.mounted) action.run();
            },
          ),
        ],
      ],
    );
  }
}

class _ContextTarget extends StatefulWidget {
  const _ContextTarget({required this.open, required this.object, required this.child});
  final void Function([Offset?]) open;
  final bool object;
  final Widget child;

  @override
  State<_ContextTarget> createState() => _ContextTargetState();
}

class _ContextTargetState extends State<_ContextTarget> {
  // The browser owns the menu everywhere else, especially in text fields.
  static final _hovered = <_ContextTargetState>{};
  void _enter() {
    if (_hovered.add(this) && _hovered.length == 1) BrowserContextMenu.disableContextMenu();
  }
  void _exit() {
    if (_hovered.remove(this) && _hovered.isEmpty) BrowserContextMenu.enableContextMenu();
  }
  @override
  void dispose() {
    if (kIsWeb) _exit();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final child = CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.contextMenu, includeRepeats: false): widget.open,
        const SingleActivator(LogicalKeyboardKey.f10, shift: true, includeRepeats: false): widget.open,
      },
      child: GestureDetector(
        excludeFromSemantics: true,
        behavior: HitTestBehavior.opaque,
        onSecondaryTapUp: (event) => widget.open(widget.object ? event.localPosition : null),
        child: !widget.object ? widget.child : GestureDetector(
          supportedDevices: const {PointerDeviceKind.touch, PointerDeviceKind.stylus},
          onLongPressStart: (event) => widget.open(event.localPosition),
          child: widget.child,
        ),
      ),
    );
    return kIsWeb ? MouseRegion(onEnter: (_) => _enter(), onExit: (_) => _exit(), child: child) : child;
  }
}
