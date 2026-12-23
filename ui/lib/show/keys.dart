import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../api/pb/api.pb.dart' show Layer;
import '../design/dialog.dart' show LiveKeys, WorkspaceWindow;

class LiveStep extends Intent {
  const LiveStep({this.previous = false});
  final bool previous;
}

/// The keys of the actions that show their key: on a button, in a tooltip, in the Ctrl+K palette
/// (docs/ui/ia.md, keyboard map). The show's shortcut table binds these activators and every label
/// reads them through [keyName], so the key shown is always the key bound.
abstract final class Keys {
  static const liveArrows = <ShortcutActivator, Intent>{
    SingleActivator(LogicalKeyboardKey.arrowRight, includeRepeats: false): LiveStep(),
    SingleActivator(LogicalKeyboardKey.arrowLeft, includeRepeats: false): LiveStep(previous: true),
  };

  static const clear = <Layer, SingleActivator>{
    Layer.LAYER_ALL: SingleActivator(LogicalKeyboardKey.f1, includeRepeats: false),
    Layer.LAYER_SLIDE: SingleActivator(LogicalKeyboardKey.f2, includeRepeats: false),
    Layer.LAYER_BACKGROUND: SingleActivator(LogicalKeyboardKey.f3, includeRepeats: false),
    Layer.LAYER_PROPS: SingleActivator(LogicalKeyboardKey.f4, includeRepeats: false),
    Layer.LAYER_AUDIO: SingleActivator(LogicalKeyboardKey.f5, includeRepeats: false),
    Layer.LAYER_MESSAGES: SingleActivator(LogicalKeyboardKey.f6, includeRepeats: false),
  };

  /// Advance the service while a text field owns Space.
  static const advance = SingleActivator(LogicalKeyboardKey.f8, includeRepeats: false);

  /// Standby on or off: screens other than Stage show the logo or black. Works while typing, like the clears.
  static const standby = SingleActivator(LogicalKeyboardKey.f7, includeRepeats: false);

  /// Live | Edit (owner, layout v2).
  static const mode = SingleActivator(LogicalKeyboardKey.f12, includeRepeats: false);
  // Use Control on both platforms. Command+Tab belongs to macOS.
  static const modeTab = SingleActivator(LogicalKeyboardKey.tab, control: true, includeRepeats: false);

  /// Live, then Edit's pages: rundown, lyrics, screens.
  static const workspace = [
    _Command(LogicalKeyboardKey.digit1, desktopOnly: true),
    _Command(LogicalKeyboardKey.digit2, desktopOnly: true),
    _Command(LogicalKeyboardKey.digit3, desktopOnly: true),
    _Command(LogicalKeyboardKey.digit4, desktopOnly: true),
  ];

  /// Display presets: Alt+1 to Alt+5 the first five, Alt+6 back to Auto.
  static const look = [
    SingleActivator(LogicalKeyboardKey.digit1, alt: true, includeRepeats: false),
    SingleActivator(LogicalKeyboardKey.digit2, alt: true, includeRepeats: false),
    SingleActivator(LogicalKeyboardKey.digit3, alt: true, includeRepeats: false),
    SingleActivator(LogicalKeyboardKey.digit4, alt: true, includeRepeats: false),
    SingleActivator(LogicalKeyboardKey.digit5, alt: true, includeRepeats: false),
    SingleActivator(LogicalKeyboardKey.digit6, alt: true, includeRepeats: false),
  ];

  static const SingleActivator cueNext = _Command(LogicalKeyboardKey.arrowDown, desktopOnly: true);
  static const SingleActivator cuePrevious = _Command(LogicalKeyboardKey.arrowUp, desktopOnly: true);
  static const SingleActivator smaller = _Command(LogicalKeyboardKey.minus, desktopOnly: true);
  static const SingleActivator larger = _Command(LogicalKeyboardKey.equal, desktopOnly: true);
  static const SingleActivator smallerNumpad = _Command(LogicalKeyboardKey.numpadSubtract, desktopOnly: true);
  static const SingleActivator largerNumpad = _Command(LogicalKeyboardKey.numpadAdd, desktopOnly: true);
  static const SingleActivator find = _Command(LogicalKeyboardKey.keyF, desktopOnly: true);
  static const SingleActivator section = _Command(LogicalKeyboardKey.keyN, shift: true, desktopOnly: true);
  static const SingleActivator edit = _Command(LogicalKeyboardKey.keyE, desktopOnly: true);
  static const SingleActivator redoShift = _Command(LogicalKeyboardKey.keyZ, shift: true);
  static const SingleActivator applyNumpad = _Command(LogicalKeyboardKey.numpadEnter);
  static const SingleActivator search = _Command(LogicalKeyboardKey.keyK);
  static const SingleActivator settings = _Command(LogicalKeyboardKey.comma);
  static const SingleActivator undo = _Command(LogicalKeyboardKey.keyZ);
  static const SingleActivator selectAll = _Command(LogicalKeyboardKey.keyA);
  static const SingleActivator copy = _Command(LogicalKeyboardKey.keyC);
  static const acceptSuggestion = SingleActivator(LogicalKeyboardKey.enter, alt: true, includeRepeats: false);
  static const moveEarlier = SingleActivator(LogicalKeyboardKey.arrowUp, alt: true);
  static const moveLater = SingleActivator(LogicalKeyboardKey.arrowDown, alt: true);
  static const moveLeft = SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true);
  static const moveRight = SingleActivator(LogicalKeyboardKey.arrowRight, alt: true);
  static const liveItem = _Command(LogicalKeyboardKey.keyL, desktopOnly: true);
  static const message = SingleActivator(LogicalKeyboardKey.keyM, includeRepeats: false);
  static const help = CharacterActivator('?', includeRepeats: false);
  static const emergency = SingleActivator(LogicalKeyboardKey.f9, includeRepeats: false);

  /// The editors (docs/ui/editors.md, Keys): Apply in Screens, redo, before and after in the look
  /// editor, add a text box or picture on the slide canvas.
  static const SingleActivator apply = _Command(LogicalKeyboardKey.enter);
  static SingleActivator get redo => _mac
      ? redoShift
      : const SingleActivator(LogicalKeyboardKey.keyY, control: true, includeRepeats: false);
  static const compare = CharacterActivator('\\', includeRepeats: false);
  static const addText = SingleActivator(LogicalKeyboardKey.keyT, includeRepeats: false);
  static const addPicture = SingleActivator(LogicalKeyboardKey.keyP, includeRepeats: false);
  static const alignLeft = SingleActivator(LogicalKeyboardKey.keyA, alt: true);
  static const alignCentre = SingleActivator(LogicalKeyboardKey.keyH, alt: true);
  static const alignRight = SingleActivator(LogicalKeyboardKey.keyD, alt: true);
  static const alignTop = SingleActivator(LogicalKeyboardKey.keyW, alt: true);
  static const alignMiddle = SingleActivator(LogicalKeyboardKey.keyV, alt: true);
  static const alignBottom = SingleActivator(LogicalKeyboardKey.keyS, alt: true);
  static const forward = _Command(LogicalKeyboardKey.bracketRight, desktopOnly: true);
  static const backward = _Command(LogicalKeyboardKey.bracketLeft, desktopOnly: true);
  static const delete = SingleActivator(LogicalKeyboardKey.delete);
}

bool get _mac => defaultTargetPlatform == TargetPlatform.macOS;

/// Keep the booth's Ctrl bindings. Browser commands such as Cmd+L and Cmd+1
/// belong to the browser. The installed app also accepts the Mac equivalents.
class _Command extends SingleActivator {
  const _Command(super.trigger, {super.shift, this.desktopOnly = false}) : super(control: true, includeRepeats: false);
  final bool desktopOnly;
  bool get command => _mac && (!desktopOnly || !kIsWeb);

  @override
  bool accepts(KeyEvent event, HardwareKeyboard state) => super.accepts(event, state) ||
      command && SingleActivator(trigger, meta: true, shift: shift, includeRepeats: false).accepts(event, state);
}

String keyName(ShortcutActivator a) => switch (a) {
  CharacterActivator(:final character) => character,
  SingleActivator(:final trigger) => [
    if (a.meta || a is _Command && a.command) 'Cmd' else if (a.control) 'Ctrl',
    if (a.alt) _mac ? 'Option' : 'Alt',
    if (a.shift) 'Shift',
    _arrows[trigger] ?? trigger.keyLabel,
  ].join('+'),
  _ => '',
};

final _arrows = {
  LogicalKeyboardKey.arrowUp: '↑',
  LogicalKeyboardKey.arrowDown: '↓',
  LogicalKeyboardKey.arrowLeft: '←',
  LogicalKeyboardKey.arrowRight: '→',
  LogicalKeyboardKey.space: 'Space',
  LogicalKeyboardKey.tab: 'Tab',
  LogicalKeyboardKey.escape: 'Esc',
  LogicalKeyboardKey.enter: 'Enter',
  LogicalKeyboardKey.bracketRight: ']',
  LogicalKeyboardKey.bracketLeft: '[',
  LogicalKeyboardKey.delete: 'Delete',
};

/// Keep editor actions local. Unbound shortcuts cannot cue content behind
/// the draft. Tab traversal and the booth's emergency clears still work.
class EditorKeys extends StatelessWidget {
  const EditorKeys({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    // F1 to F8 run the service, also while a name is typed.
    onKeyEvent: (_, e) => LiveKeys.run?.call(e) == true ? KeyEventResult.handled : e.logicalKey == LogicalKeyboardKey.tab || Keys.clear.values.any((k) => k.trigger == e.logicalKey)
        ? KeyEventResult.ignored : KeyEventResult.skipRemainingHandlers,
    child: Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.enter, includeRepeats: false): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.numpadEnter, includeRepeats: false): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space, includeRepeats: false): ActivateIntent(),
      },
      child: DefaultTextEditingShortcuts(child: child),
    ),
  );
}

/// A window that a page of Edit draws itself, in an [OverlayPortal]. It behaves like every other window of the
/// workspace: the strip of a running service stays in reach, F1 to F8 work, and F12 goes to Live and back.
class EditorWindow extends StatefulWidget {
  const EditorWindow({super.key, required this.child});
  final Widget child;

  @override
  State<EditorWindow> createState() => _EditorWindowState();
}

class _EditorWindowState extends State<EditorWindow> {
  final _window = WorkspaceWindow();

  @override
  void dispose() {
    _window.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Positioned.fill(child: _window.wrap(BlockSemantics(child: EditorKeys(
    child: LiveKeys.over(LiveKeys.clear(widget.child))))));
}
