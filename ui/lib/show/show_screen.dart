import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../api/client.dart' show Link;
import '../api/pb/api.pb.dart' show Layer, Presentation, TimerOp;
import '../design/icons.dart';
import '../design/dialog.dart' show LiveKeys, confirm;
import '../backgrounds/browser.dart' show canMakeBackgrounds;
import '../backgrounds/maker.dart' show openMaker;
import '../platform/recovery.dart';
import '../design/layout.dart';
import '../design/logo.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../edit/edit_controller.dart';
import '../edit/edit_screen.dart';
import '../edit/paste.dart';
import '../edit/live_add.dart';
import '../edit/live_lyrics.dart';
import '../edit/lyrics.dart' show newId;
import '../edit/lyric_languages.dart';
import '../edit/setlist.dart';
import '../edit/storyboard.dart';
import '../editors/drafts.dart' show Drafts;
import '../edit/song_order.dart';
import '../editors/look_editor.dart' show OutputCue, outputCue, presetLabel;
import '../help/help_controller.dart';
import '../help/help_panel.dart';
import '../health/gauge.dart';
import '../health/health.dart';
import '../l10n/strings.dart';
import '../plan/file_sync.dart';
import '../plan/plan.dart' show Finding, FindingKind;
import '../firstrun/first_run.dart';
import '../screens/screens_screen.dart';
import '../settings/import.dart';
import '../settings/settings_sheet.dart';
import '../settings/setup.dart';
import '../state/rundown.dart' show segmentsOf;
import '../state/show.dart';
import 'air_pane.dart';
import 'output_status.dart' show liveOutputs, screenLabel;
import 'chrome.dart';
import 'deck_remote.dart';
import 'edit_nav.dart';
import 'keys.dart';
import '../platform/window_frame.dart';
import 'playlist_pane.dart';
import 'previews.dart';
import 'graphic.dart';
import 'service_map.dart' show ServiceProgress;
import 'practice.dart';
import 'search.dart';
import 'slide_tile.dart' show Standby;
import 'slides_pane.dart';
import 'slide_selection.dart';
import 'strip.dart';
import 'verse_panel.dart';

part 'edit_recovery.dart';

/// True while a text field has the keys: single-letter keys, Space and arrows then type, F1 to F6 still
/// clear (docs/ui/ia.md, keyboard map; WCAG 2.1.4).
bool get typing {
  final context = FocusManager.instance.primaryFocus?.context;
  return context != null && context.mounted && context.findAncestorWidgetOfExactType<EditableText>() != null;
}

class _AdvanceWhileEditing extends Intent {
  const _AdvanceWhileEditing();
}

class _Clear extends Intent {
  const _Clear(this.layer);
  final Layer layer;
}

class _Standby extends Intent {
  const _Standby();
}

class _Digit extends Intent {
  const _Digit(this.d);
  final String d;
}

class _GoTo extends Intent {
  const _GoTo();
}

class _Cancel extends Intent {
  const _Cancel();
}

class _Jump extends Intent {
  const _Jump(this.letter);
  final String letter;
}

class _Look extends Intent {
  const _Look(this.n);
  final int n;
}

class _CueStep extends Intent {
  const _CueStep(this.step);
  final int step;
}

class _Simple extends Intent {
  const _Simple(this.what);
  final String what;
}

/// Ctrl+K opens the palette from every workspace, also from a text field (Plan's search, the lyrics).
class _Search extends Intent {
  const _Search();
}

/// ? opens Help (outside text fields); F9 opens its Emergency part from anywhere.
class _Help extends Intent {
  const _Help(this.tab);
  final HelpTab? tab;
}

/// Live | Edit. Permit a switch while typing, never behind another panel.
class _Mode extends Intent {
  const _Mode({this.tab = false});
  final bool tab;
}

/// Ctrl+1 Live; Ctrl+2 to Ctrl+4 Edit's pages.
class _Page extends Intent {
  const _Page(this.index);
  final int index;
}

/// An action that is skipped while a text field has the keys, so the key reaches the field.
class _Act<T extends Intent> extends Action<T> {
  _Act(this.run, {this.whileTyping = false, this.when});
  final void Function(T) run;
  final bool whileTyping;
  final bool Function()? when;

  @override
  bool isEnabled(T intent) => (whileTyping || !typing) && (when?.call() ?? true);

  @override
  Object? invoke(T intent) {
    run(intent);
    return null;
  }
}

const _letters = ['C', 'V', 'B', 'P', 'E', 'T', 'O', 'R'];

/// The operator window on one grid (layout v2): title bar, service map, three rails, footer with the
/// service strip and the clears, in two modes, Live and Edit, plus the ProPresenter keyboard map.
/// Auto-repeat never drives the screens: holding Space sends one slide.
class ShowScreen extends StatefulWidget {
  const ShowScreen({super.key, required this.show, required this.setup});
  final ShowController show;
  final SetupController setup;

  @override
  State<ShowScreen> createState() => _ShowScreenState();
}

class _ShowScreenState extends State<ShowScreen> {
  // A scope, so that a text field giving up the keys (Esc, Enter) hands focus back here, inside the
  // show's shortcuts, rather than to the app's root scope above them.
  final _root = FocusScopeNode(debugLabel: 'show');
  final _messageFocus = FocusNode(debugLabel: 'message');
  final _messageText = TextEditingController();
  final _tileSize = ValueNotifier<int>(tileFit);
  final _digits = ValueNotifier<String>('');
  late final _numberScope = Listenable.merge([
    c.playlistId, c.run, c.viewed, c.temp, _mode, _search, _settings, _help.open,
  ]);
  final _typingIn = ValueNotifier<String?>(null);
  final _search = ValueNotifier<bool>(false);
  FocusNode? _searchOrigin;
  bool _animateSearch = false;
  final _panelBehindHelp = ValueNotifier<bool>(false);
  FocusNode? _helpOrigin;
  PasteLocation? _scriptureTarget;
  Timer? _digitTimer;

  /// Live or Edit (F12).
  final _mode = ValueNotifier<Mode>(Mode.live);
  bool _animateMode = false;

  // Hybrid Windows devices can switch between fingers, a pen and a mouse
  // without changing platforms. Only the monitors need to redraw on a switch.
  final _directInput = ValueNotifier(false);
  void _pointerChanged(PointerEvent event) {
    _directInput.value = event.kind == PointerDeviceKind.touch || event.kind == PointerDeviceKind.stylus ||
        event.kind == PointerDeviceKind.invertedStylus;
  }

  /// A pointer can leave the browser's focus on the control it pressed. Give the keys back to the
  /// workspace, so that Enter does not repeat a slide or a clear. A text field or an open menu keeps them.
  void _releaseKeys() => scheduleMicrotask(() {
    // Selecting slides and an open tool have keys of their own.
    if (_liveSlides.currentState?.active == true || _tool.value != null) return;
    if (mounted && _workspaceExposed && !typing && _root.hasFocus && !_root.hasPrimaryFocus) _root.requestScopeFocus();
  });
  Widget _outputControls(Widget child) => Listener(onPointerUp: (_) => _inPanel ? _inPanel = false : _releaseKeys(), child: child);

  /// A panel beside the slides keeps the keys of its rows and fields. Its own listener hears the click first.
  bool _inPanel = false;
  Widget? _keepsKeys(Widget? panel) => panel == null ? null : Listener(onPointerUp: (_) => _inPanel = true, child: panel);

  // A menu gives focus back to its button. Only the keyboard needs it there.
  void _outputMenu(bool open) {
    _liveMenuOpen = open;
    if (!open && HardwareKeyboard.instance.logicalKeysPressed.isEmpty) _releaseKeys();
  }

  /// Edit's page. shortcut: the pages of the old workspaces (rundown, lyrics, screens) until Edit's
  /// storyboard and inspector land.
  final _editPage = ValueNotifier<EditPage>(EditPage.rundown);
  final _editorStorage = PageStorageBucket();
  bool _openedEdit = false, _restoring = false;
  late final Listenable _editorChanges = Listenable.merge([
    _ev.kind, _ev.plan.selectedItem, _ev.plan.playlistId, _ev.preset, _ev.paste, _ev.cardStyle,
    _ev.library, _ev.target, _ev.filmstrip, _ev.previewVersion, _edit.id, _edit.previewScreen, _mode,
  ]);
  late final Listenable _wordChanges = Listenable.merge([_edit.field, _edit.model, _edit.liveDraft, _edit.edits.busy, _edit.failure, _edit.edits.confirming]);
  final _pasteKey = GlobalKey<PastePaneState>();
  // A song created from a missing setlist title returns to that list.
  ({PasteLocation song, PasteLocation list, String text, String title})? _fromSetlist;
  final _readingKey = GlobalKey<LiturgyPaneState>();
  Presentation? _readingDraft;
  final _languageDraft = ValueNotifier<({Doc doc, String? slideId, String? screen, int occurrence})?>(null);
  final _languageKey = GlobalKey<LyricLanguagesPaneState>();
  final _cardLayout = GlobalKey<CardDisplayPaneState>();
  Drafts? _outputDrafts;
  var _presetEditor = GlobalKey<ScreensScreenState>();

  // A fresh editor can recover an unsaved preset only if its original still
  // matches. Device choices, Undo, sample slides and Live unlocks stay behind.
  void _resetBoothEditors() {
    _outputDrafts?.dispose();
    _outputDrafts = null;
    _presetEditor = GlobalKey<ScreensScreenState>();
    _ev.presetExample = null;
  }

  SongCard? _orderCard;
  EditKind _editorOrigin = EditKind.rundown;
  String? _returnItem;
  bool _leavingEditor = false;

  bool get _songEditor => _ev.kind.value == EditKind.lyrics && _ev.cardStyle.value == null || _ev.paste.value?.kind == AddTextKind.song;
  bool get _presetPage => c.core.protocolMinor >= 23 && _ev.kind.value == EditKind.preset;
  bool get _hasDraft => _languageDraft.value != null || _edit.liveDraft.value ||
      _ev.kind.value == EditKind.lyrics && (_edit.failure.value != null || _edit.edits.conflict.value != null ||
          _edit.edits.confirming.value != null) ||
      _ev.cardStyle.value != null || _ev.paste.value != null || _presetPage;

  /// Edit's storyboard, inspector and rail: what is open there.
  late final _ev = EditView(c, openBible: (target) {
    _scriptureTarget = target;
    _openSearch();
  });

  /// The service strip's tool open in the drawer, one at a time.
  final _tool = ValueNotifier<StripTool?>(null);
  final _liveOrder = ValueNotifier<SongCard?>(null);
  Widget? _quick;
  final _liveSlides = GlobalKey<SlideSelectionState>();
  final _displayTool = GlobalKey<LiveDisplayToolState>();

  /// A segment the service map asked the rundown to show.
  final _reveal = ValueNotifier<int?>(null);

  /// Settings is open (the gear, Ctrl+,), on this section.
  final _settings = ValueNotifier<String?>(null);
  late final _edit = EditController(c);
  late final _previews = Previews(c, _mode)..start();
  late final _health = HealthController(c, onDisplayChange: widget.setup.refreshDisplays);
  final _editorFocus = FocusNode(debugLabel: 'lyrics');
  bool _practicing = false, _practiceHidden = false;
  bool _readinessOpen = false;
  bool _controlMenuOpen = false;
  bool _liveMenuOpen = false;
  bool _testingRemote = false;
  final _readinessKey = GlobalKey<HealthGaugeState>();
  final _readinessAnchor = LayerLink(), _readinessEdge = LayerLink();
  Timer? _checkTimer;
  bool _checkingRundown = false;

  late final _help = HelpController(
    c,
    confirmation: _edit.edits.confirming,
    onSettingsSaved: widget.setup.acceptSettings,
    workspace: () => _mode.value == Mode.live ? 'show' : const ['plan', 'edit', 'screens'][_editPage.value.index],
  );

  ShowController get c => widget.show;

  /// Single keys drive the show only in Live, and not while Help or the palette holds the keys (Esc
  /// gives them back). F1 to F6 clear in any case.
  bool get _sheetOpen => _settings.value != null || widget.setup.firstRun.value;
  bool get _menuOpen => _readinessOpen || _controlMenuOpen || _liveMenuOpen || _testingRemote || MpActionMenu.anyOpen;
  bool get _workspaceVisible => !_help.open.value && !_search.value && !_sheetOpen;
  bool get _workspaceExposed => _workspaceVisible && !_menuOpen;
  bool get _liveWorkspace => _mode.value == Mode.live && _workspaceExposed;
  // A Readiness jump or a field losing focus can leave the keys with
  // the workspace instead of the open file picker in the inspector.
  bool get _canCancelMediaPicker => _mode.value == Mode.edit && _workspaceExposed &&
      (_ev.kind.value == EditKind.rundown || _ev.kind.value == EditKind.template) &&
      !_hasDraft && _ev.library.value && _ev.mediaTarget.value != null;
  bool get _inShow => _liveWorkspace && c.liveControlsAvailable;

  // A message or Stage timer can outlive the cleared slide. F8 in Edit
  // must never start a hidden cue when there is no transport to operate.
  bool get _editTransport {
    final a = c.air.value;
    return a.active && (a.slide != null || a.playingMedia != null || a.segmentOnAir) ||
        // The slide was cleared, or it is on its way back.
        a.presentationId.isNotEmpty && a.slide == null && (c.nextRestores || c.pending.value != null);
  }

  late final _checkInputs = Listenable.merge([
    _mode, _ev.kind, _ev.plan.playlistId, c.playlistId, c.lib, c.air, c.core.link,
    c.displayVersion, _ev.plan.check, _ev.plan.visualChecking,
  ]);

  void _editingRundown() => c.editingRundown = _ev.plan.id;

  void _scheduleCheck() {
    _checkTimer?.cancel();
    final live = _mode.value == Mode.live;
    final plan = live ? _ev.plan.liveChecks : _ev.plan;
    if (!mounted || _checkingRundown || plan.visualChecking.value || !live && _ev.kind.value != EditKind.rundown) return;
    // The file check runs by itself in both workspaces, also during a service. Only an idle Edit draws the slides.
    final files = plan.checkFilesNeeded;
    if (!files && (live || serviceOn(c.air.value) || !plan.checkVisualNeeded)) return;
    _checkTimer = Timer(Duration(milliseconds: files ? 120 : 900), () async {
      _checkingRundown = true;
      try {
        if (files) {
          await plan.checkFiles();
        } else if (!serviceOn(c.air.value) && plan.checkVisualNeeded) {
          await plan.runCheck(keepResult: true, background: true);
        }
      } finally {
        _checkingRundown = false;
        if (mounted) _scheduleCheck();
      }
    });
  }

  @override
  void initState() {
    super.initState();
    widget.setup.openSettings = (page) => _settings.value = page;
    LiveKeys.run = _liveKey;
    LiveKeys.go = _modeKey;
    LiveKeys.tabs = _modeTabs;
    LiveKeys.strip = _runningStrip;
    LiveKeys.above.value = LiveKeys.fromEdit = 0;
    _mode.addListener(_modeSeen);
    _modeSeen();
    FocusManager.instance.addListener(_focusChanged);
    _checkInputs.addListener(_scheduleCheck);
    _numberScope.addListener(_cancelNumber);
    if (!kIsWeb && c.onUpdateAccepted != null) {
      widget.setup.info.addListener(_startupUpdate);
      c.updateReady.addListener(_startupUpdate);
      _startupUpdate();
    }
    c.librarySession.addListener(_resetBoothEditors);
    c.core.link.addListener(_numberLinkChanged);
    _ev.plan.playlistId.addListener(_editingRundown);
    if (c.recovery != null) {
      _editorChanges.addListener(_rememberPlace);
      _wordChanges.addListener(_rememberWords);
      _edit.field.scrolled = _rememberWords;
      c.recovery!.available.addListener(_storageChanged);
    }
    if (kIsWeb) {
      _editAllowed = _canEdit;
      c.core.link.addListener(_editAccessChanged);
    }
    _scheduleCheck();
  }

  // Only the first check can offer a restart. Later downloads stay in the toolbar.
  bool _startupChecked = false;

  void _startupUpdate() {
    final update = widget.setup.info.value?.update;
    if (_startupChecked || update == null) return;
    // Telemetry reports a verified package immediately, even if the initial
    // settings read still says "checking". A later periodic check stays quiet.
    final target = c.updateReady.value;
    if (target.isEmpty && (update.checking || update.ready.isNotEmpty)) return;
    _startupChecked = true;
    if (target.isEmpty) return;
    bool idle() => mounted && _liveWorkspace && _root.hasFocus && !_practicing && !_hasDraft &&
        c.boothConnected && c.updateReady.value == target && c.pending.value == null &&
        !c.air.value.serviceActive;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!idle()) return;
      unawaited(c.restartToUpdate(() async {
        if (!idle()) return false;
        final s = S.of(context);
        return confirm(Overlay.of(context), title: s.restartTitle, body: s.setUpdateReady(target),
          keep: s.keepRunning, act: s.restartNow,
          cancelOnChange: Listenable.merge([c.updateReady, c.core.link, c.liveSeconds, c.pending, c.air]));
      }));
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    bool available() => mounted && !_practicing && _root.hasFocus && _workspaceExposed;
    bindWindowMenu(S.of(context),
      settings: () { if (available()) _simple(const _Simple('settings')); },
      search: () { if (available()) _openSearch(); },
      help: () { if (available()) _openHelp(); },
    );
  }

  @override
  void dispose() {
    unbindWindowMenu();
    if (LiveKeys.run == _liveKey) {
      LiveKeys.run = LiveKeys.go = null;
      LiveKeys.tabs = null;
      LiveKeys.strip = null;
    }
    FocusManager.instance.removeListener(_focusChanged);
    _checkInputs.removeListener(_scheduleCheck);
    _numberScope.removeListener(_cancelNumber);
    widget.setup.info.removeListener(_startupUpdate);
    c.updateReady.removeListener(_startupUpdate);
    c.core.link.removeListener(_numberLinkChanged);
    _ev.plan.playlistId.removeListener(_editingRundown);
    c.editingRundown = null;
    if (c.recovery != null) {
      _editorChanges.removeListener(_rememberPlace);
      _wordChanges.removeListener(_rememberWords);
      _edit.field.scrolled = null;
      c.recovery!.available.removeListener(_storageChanged);
    }
    if (kIsWeb) c.core.link.removeListener(_editAccessChanged);
    _checkTimer?.cancel();
    _root.dispose();
    _messageFocus.dispose();
    _messageText.dispose();
    _search.dispose();
    _panelBehindHelp.dispose();
    _digitTimer?.cancel();
    _digits.dispose();
    _mode.dispose();
    _directInput.dispose();
    _editPage.dispose();
    _languageDraft.dispose();
    c.librarySession.removeListener(_resetBoothEditors);
    _outputDrafts?.dispose();
    _ev.dispose();
    _tool.dispose();
    _liveOrder.dispose();
    _verseField.dispose();
    _reveal.dispose();
    widget.setup.openSettings = null;
    _settings.dispose();
    _edit.dispose();
    _previews.dispose();
    _health.dispose();
    _editorFocus.dispose();
    _help.dispose();
    super.dispose();
  }

  void _openHelp([HelpTab? tab, String topic = '']) {
    if (tab == null && _help.open.value) return _closeHelp();
    if (!_help.open.value || !_panelBehindHelp.value && (_sheetOpen || _search.value)) {
      _helpOrigin = FocusManager.instance.primaryFocus;
      _panelBehindHelp.value = _sheetOpen || _search.value;
    }
    _help.openAt(tab ?? _help.tab.value, topic: topic);
    _focusChanged();
  }

  void _closeHelp() {
    _help.open.value = false;
    _panelBehindHelp.value = false;
    _help.endEmergency(); // F9 starts a fresh check next time
    final origin = _helpOrigin;
    _helpOrigin = null;
    _root.requestScopeFocus();
    // The interrupted field can receive focus again after Visibility restores it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _help.open.value || origin == null || origin.context?.mounted != true || !origin.canRequestFocus) return;
      if (FocusManager.instance.primaryFocus == _root) _resumeFocus(origin);
    });
    _focusChanged();
  }

  /// Desktop and Web select all text on a fresh focus. Returning to a
  /// partially typed query or draft must keep its caret or selection.
  void _resumeFocus(FocusNode origin) {
    final context = origin.context;
    if (context == null || !context.mounted) return;
    final field = context.findAncestorWidgetOfExactType<EditableText>()?.controller;
    final selection = field?.selection;
    origin.requestFocus();
    if (field == null || selection == null || !selection.isValid) return;
    scheduleMicrotask(() {
      if (mounted && origin.hasPrimaryFocus && origin.context != null &&
          selection.end <= field.text.length && field.selection != selection) {
        field.selection = selection;
      }
    });
  }

  /// Keep drafts and scroll positions, but remove covered controls from the
  /// pointer, focus traversal and semantics. A palette opened *from* Help
  /// remains in front. F9 in that palette reverses the order.
  Widget _behindHelp(Widget child, {bool panel = false}) => ValueListenableBuilder<bool>(
    valueListenable: panel ? _panelBehindHelp : _help.open,
    child: child,
    builder: (_, covered, child) => Visibility(visible: !covered, maintainState: true, child: child!),
  );

  void _focusChanged() {
    final f = FocusManager.instance.primaryFocus;
    // Replacing the selected card can leave Web focus above Shortcuts.
    // F12 must work from Edit as well as Live. Reclaim only an empty ancestor
    // of this workspace, never a text field, popup or another route.
    // Under a window only a field of the strip can have it.
    if (kIsWeb && (_root.hasFocus ? !typing : f is FocusScopeNode && _root.ancestors.contains(f))) {
      scheduleMicrotask(() {
        if (mounted && FocusManager.instance.primaryFocus == f && LiveKeys.takeBack()) return;
        if (mounted && _workspaceExposed && !_root.hasFocus && FocusManager.instance.primaryFocus == f &&
            _root.ancestors.contains(f)) {
          _root.requestScopeFocus();
        }
      });
    }
    _typingIn.value = typing && f != null ? fieldNames[f] ?? '' : null;
  }

  // Enter must never send a partly typed number to another card or service.
  void _cancelNumber() {
    _digitTimer?.cancel();
    _digits.value = '';
  }

  void _numberLinkChanged() {
    if (!c.boothConnected) _cancelNumber();
  }

  /// The clears, standby and the next slide also work while a window of the overlay has the keys.
  bool _liveKey(KeyEvent event) => _keyFromAbove(event, (i) => i is _Clear || i is _Standby || i is _AdvanceWhileEditing);

  bool _modeKey(KeyEvent event) => _keyFromAbove(event, (i) => i is _Mode || i is _Page && i.index == 0);

  // The practice of the first run lies over this screen, and its windows must not reach the booth.
  bool get _inRehearsal => _practicing || widget.setup.firstRun.value && !serviceOn(c.air.value);

  bool _keyFromAbove(KeyEvent event, bool Function(Intent intent) wanted) {
    if (_inRehearsal) return false;
    for (final MapEntry(:key, value: intent) in _shortcuts.entries) {
      if (!wanted(intent) || !key.accepts(event, HardwareKeyboard.instance)) continue;
      const ActionDispatcher().invokeActionIfEnabled(_actions[intent.runtimeType]!, intent);
      return true;
    }
    return false;
  }

  void _modeSeen() => LiveKeys.editing.value = _mode.value == Mode.edit;

  double _runningStrip(BuildContext context) => !_inRehearsal && serviceOn(c.air.value)
      ? GridRow.heightOf(MpTheme.of(context), MpHeight.strip, 2) : 0;

  /// Only the strip stays in view under a page that covers the workspace. The previews behind it rest.
  Widget _coverable(Widget child) => ValueListenableBuilder(valueListenable: LiveKeys.covered, child: child,
    builder: (_, covered, child) => ExcludeSemantics(excluding: covered, child: TickerMode(enabled: !covered, child: child!)));

  void _digit(String d) {
    if (_digits.value.length >= 3) return;
    _digits.value += d;
    _digitTimer?.cancel();
    _digitTimer = Timer(const Duration(seconds: 4), _cancelNumber);
  }

  late final Map<ShortcutActivator, Intent> _shortcuts = {
    ...Keys.liveArrows,
    const SingleActivator(LogicalKeyboardKey.space, includeRepeats: false): const LiveStep(),
    const SingleActivator(LogicalKeyboardKey.space, shift: true, includeRepeats: false): const LiveStep(previous: true),
    for (final MapEntry(key: layer, value: k) in Keys.clear.entries) k: _Clear(layer),
    Keys.standby: const _Standby(),
    for (var d = 0; d <= 9; d++) ...{
      SingleActivator(LogicalKeyboardKey(LogicalKeyboardKey.digit0.keyId + d), includeRepeats: false): _Digit('$d'),
      SingleActivator(LogicalKeyboardKey(LogicalKeyboardKey.numpad0.keyId + d), includeRepeats: false): _Digit('$d'),
    },
    const SingleActivator(LogicalKeyboardKey.enter): const _GoTo(),
    const SingleActivator(LogicalKeyboardKey.numpadEnter): const _GoTo(),
    const SingleActivator(LogicalKeyboardKey.escape): const _Cancel(),
    for (final l in _letters)
      SingleActivator(LogicalKeyboardKey(LogicalKeyboardKey.keyA.keyId + l.codeUnitAt(0) - 65), includeRepeats: false):
          _Jump(l),
    for (final (i, k) in Keys.look.indexed) k: _Look(i == Keys.look.length - 1 ? 0 : i + 1),
    Keys.cueNext: const _CueStep(1),
    Keys.cuePrevious: const _CueStep(-1),
    Keys.advance: const _AdvanceWhileEditing(),
    Keys.message: const _Simple('message'),
    Keys.liveItem: const _Simple('live item'),
    Keys.undo: const _Simple('undo'),
    Keys.search: const _Search(),
    Keys.smaller: const _Simple('smaller'),
    Keys.larger: const _Simple('larger'),
    Keys.smallerNumpad: const _Simple('smaller'),
    Keys.largerNumpad: const _Simple('larger'),
    Keys.mode: const _Mode(),
    if (!kIsWeb) Keys.modeTab: const _Mode(tab: true),
    for (final (i, k) in Keys.workspace.indexed) k: _Page(i),
    Keys.settings: const _Simple('settings'),
    Keys.edit: const _Simple('edit'),
    Keys.selectAll: const _Simple('select slides'),
    Keys.copy: const _Simple('copy slides'),
    Keys.help: const _Help(null),
    Keys.emergency: const _Help(HelpTab.emergency),
  };

  /// Back to Live: the keys drive the show again.
  void _toLive() {
    _animateMode = HardwareKeyboard.instance.logicalKeysPressed.isEmpty;
    _mode.value = Mode.live;
    // Returning with F12 must not re-arm the last focused button or its hint.
    _root.requestScopeFocus();
  }

  void _rememberEditorOrigin() {
    if (_ev.kind.value == EditKind.lyrics) return;
    _editorOrigin = _ev.kind.value;
    final plan = _ev.activePlan;
    final index = _ev.plan.selectedItem.value;
    _returnItem = plan != null && index != null ? flat(plan).ids.elementAtOrNull(index) : null;
    _orderCard = _editorOrigin == EditKind.rundown || _editorOrigin == EditKind.template
        ? SongCard.at(c, _ev.plan.id, index) : null;
  }

  Future<void> _openLanguages({String? slideId, int? page, String? screen}) async {
    final id = _edit.id.value;
    if (id == null || _hasDraft || c.core.protocolMinor < 41) return;
    FocusManager.instance.primaryFocus?.unfocus();
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    await _edit.edits.flush();
    if (!mounted || _hasDraft || _edit.id.value != id || _ev.kind.value != EditKind.lyrics ||
        _edit.edits.busy.value || _edit.edits.confirming.value != null || _edit.edits.conflict.value != null) {
      return;
    }
    final doc = _edit.doc;
    final revision = _edit.edits.savedRevision(id);
    if (doc == null || revision == null || !LyricLanguagesPane.canOpen(doc)) return;
    final saved = Doc(doc, revision);
    final item = _orderCard?.current.item;
    final order = item == null ? saved.order : saved.orderForItem(item);
    final requested = page == null || page < 0 ? null : order.elementAtOrNull(page);
    final selected = slideId ?? requested?.slide.id ?? _edit.selectedSlideId;
    final pos = requested != null && requested.slide.id == selected ? requested.index
        : lyricSlideIndex(order, selected, _edit.orderSection.value);
    _languageDraft.value = (
      doc: saved, slideId: selected, screen: screen ?? _edit.previewScreen.value, occurrence: pos < 0 ? 1 : order[pos].occurrence,
    );
  }

  /// The check identifies an output and slide. On editable cards, open
  /// their private layout directly. A late reply must never take over Edit.
  Future<void> _reviewContrast(Finding finding) async {
    final plan = _ev.plan;
    final page = finding.slide;
    if (page == null || c.core.protocolMinor < 23) return;
    final card = SongCard.at(c, plan.id, finding.item);
    if (card == null || card.itemId == null || card.current.locked) return;
    final pending = widget.setup.looks.value == null ? widget.setup.loadLooks() : null;
    final doc = await c.loadDoc(card.songId);
    await pending;
    if (!mounted || doc == null || !_canEdit || _mode.value != Mode.edit || _ev.kind.value != EditKind.rundown ||
        _hasDraft || _ev.library.value || _ev.choosingCards.value || widget.setup.looks.value == null ||
        plan.id != card.planId || plan.focusFinding.value != finding || plan.selectedItem.value != finding.item ||
        plan.currentCheck == null || c.doc(card.songId) != doc) {
      return;
    }
    final current = card.current;
    final item = current.item;
    if (current.locked || item == null || current.index != finding.item) return;
    final slide = doc.orderForItem(item).elementAtOrNull(page)?.slide;
    if (slide == null || finding.slideId.isNotEmpty && slide.id != finding.slideId) return;
    final outputs = c.lib.value.screens.where((s) => !s.stage && s.name == finding.screen);
    if (outputs.length != 1) return;
    _ev.openPresentationLayout(widget.setup, S.of(context), doc.presentation, card, outputs.single.id, page, null);
  }

  Future<void> _openLyrics(String id, {bool selectLive = false, String? lyricSlide}) async {
    final modern = c.core.protocolMinor >= 23;
    final loading = modern && widget.setup.looks.value == null ? widget.setup.loadLooks() : null;
    await _edit.open(id);
    if (!mounted || _edit.id.value != id || _edit.opening.value != null) return;
    if (selectLive) _edit.selectLiveSlide();
    final doc = _edit.doc;
    final card = _orderCard;
    final item = card?.current.item;
    final at = doc == null || item == null || card?.itemId == null ? null
        : (planId: card!.planId, itemId: card.itemId!, name: doc.name);
    final last = _ev.previewFor(at);
    final page = selectLive ? c.air.value.savedSlide : _ev.plan.focusSlide.value ?? last?.page;
    final reading = doc != null && c.core.protocolMinor >= 41 && LiturgyPane.canOpen(doc);
    if (doc != null && (_edit.designed || reading)) {
      final order = item == null ? null : c.doc(id)?.orderForItem(item);
      _edit.canvasSlide = selectLive ? _edit.liveSlideId : order?.elementAtOrNull(page ?? 0)?.slide.id;
    }
    if (reading && _mode.value == Mode.edit && _ev.kind.value == EditKind.lyrics && !_hasDraft) {
      _readingDraft = doc;
      _ev.paste.value = (planId: '', segmentId: '', name: '', kind: AddTextKind.liturgy);
      return;
    }
    if (doc != null && c.core.protocolMinor >= 41 && hasLyricLanguages(doc)) {
      await _openLanguages(slideId: lyricSlide, page: page, screen: last?.screen);
      return;
    }
    if (_edit.explicitLyricReview && !_edit.designed && item != null && !selectLive) {
      if (last != null) _edit.previewScreen.value = last.screen;
      final order = c.doc(id)?.orderForItem(item);
      if (order != null && page != null) _edit.selectCardSlide(order, page);
    }
    if (!modern || doc == null || !doc.hasBibleReference() || card?.itemId == null || card?.songId != id) {
      _focusLyrics();
      return;
    }
    // The Bible supplies the words. Ctrl+E goes to this card's page breaks
    // and layout even when the presentation was still loading on key down.
    await loading;
    if (!mounted || _mode.value != Mode.edit || _ev.kind.value != EditKind.lyrics || _hasDraft ||
        _edit.id.value != id || _orderCard != card || _edit.opening.value != null) {
      return;
    }
    final current = card!.current;
    if (current.item == null) return;
    _editPage.value = EditPage.rundown;
    _ev.kind.value = _editorOrigin;
    _root.requestFocus();
    if (current.locked || widget.setup.looks.value == null) return;
    final screen = last?.screen ?? programScreen(c.lib.value)?.id;
    if (screen == null) return;
    final target = page ?? (current.active ? c.air.value.savedSlide ?? 0 : 0);
    _ev.openPresentationLayout(widget.setup, S.of(context), doc, card, screen, target, null);
  }

  void _focusLyrics() {
    // The same focus node serves Lyrics and Slides. Wait for the new field and its label.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _mode.value != Mode.edit || _ev.kind.value != EditKind.lyrics || _ev.paste.value != null ||
          _edit.opening.value != null || _editorFocus.context == null) {
        return;
      }
      _editorFocus.requestFocus();
      if (_editorFocus.hasFocus) _focusChanged();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// Finish the word being typed before returning. A held correction must stay in view.
  Future<void> _backToEdit({void Function()? openLayout, bool rememberSelection = true}) async {
    if (_leavingEditor || _mode.value != Mode.edit) return;
    if (_languageDraft.value != null) {
      await _languageKey.currentState?.requestClose();
      return;
    }
    final reading = _readingKey.currentState;
    if (reading != null && _ev.paste.value != null) {
      reading.requestClose();
      return;
    }
    final paste = _pasteKey.currentState;
    if (paste != null) {
      await paste.requestClose();
      return;
    }
    if (_ev.kind.value != EditKind.lyrics) return;
    _leavingEditor = true;
    try {
      FocusManager.instance.primaryFocus?.unfocus();
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      await _edit.edits.flush();
      if (!mounted || _mode.value != Mode.edit || _ev.kind.value != EditKind.lyrics || _edit.edits.confirming.value != null ||
          _edit.liveDraft.value || _edit.edits.busy.value || _ev.paste.value != null) {
        return;
      }
      if (openLayout != null) {
        if (_canEdit && _edit.failure.value == null && _edit.opening.value == null) openLayout();
        return;
      }
      _edit.cancelOpen();
      _editPage.value = _editorOrigin == EditKind.screens ? EditPage.screens : EditPage.rundown;
      _ev.kind.value = _editorOrigin;
      final plan = _ev.activePlan;
      final card = _orderCard;
      final current = card?.current;
      final lyrics = _edit.explicitLyricReview && !_edit.designed;
      final slide = lyrics ? _edit.selectedSlideId : _edit.canvasSlide;
      if (rememberSelection && slide != null && card != null && current?.item != null &&
          card.planId == plan?.id && card.songId == _edit.id.value && card.itemId == _returnItem) {
        final at = _ev.locationFor(current!.index, _edit.doc?.name ?? '');
        final order = c.doc(card.songId)?.orderForItem(current.item!);
        final page = order == null ? -1 : lyricSlideIndex(order, slide, lyrics ? _edit.orderSection.value : null);
        final screen = (lyrics ? _edit.previewScreen.value : null) ?? _ev.previewFor(at)?.screen ?? programScreen(c.lib.value)?.id;
        if (at != null && page >= 0 && screen != null) _ev.rememberPreview(at, screen, page);
      }
      if (_returnItem != null && plan != null) {
        final i = flat(plan).ids.indexOf(_returnItem!);
        if (i != _ev.plan.selectedItem.value) _ev.plan.selectItem(i < 0 ? null : i);
        if (i >= 0 && (_editorOrigin == EditKind.rundown || _editorOrigin == EditKind.template)) _ev.revealCard(i);
      }
      if (_mode.value == Mode.edit) _root.requestFocus();
    } finally {
      _leavingEditor = false;
    }
  }

  /// Edit on a page; the lyrics page opens on the item the operator looks at in Live (Ctrl+E) or keeps
  /// what it has open.
  void _toEdit([EditPage? page, bool viewed = false, String? lyricSlide]) {
    if (!_canEdit) return;
    if (_quick != null && !_leaveQuick()) return;
    final fromLive = _mode.value == Mode.live;
    if (fromLive) _animateMode = HardwareKeyboard.instance.logicalKeysPressed.isEmpty;
    _liveOrder.value = null;
    if (!_openedEdit) {
      _openedEdit = true;
      if (page == null && _restorePlace()) return;
    }
    if (_mode.value == Mode.edit && page == EditPage.rundown && c.core.protocolMinor >= 23) {
      if (_ev.cardStyle.value != null) { _cardLayout.currentState?.back(); return; }
      if (_presetPage) { _presetEditor.currentState?.back(); return; }
    }
    if (_hasDraft || LiveKeys.fromEdit > 0 || (page == null && _mode.value == Mode.live && _ev.kind.value != EditKind.rundown)) {
      _mode.value = Mode.edit;
      _tool.value = null;
      _root.requestFocus();
      return;
    }
    if (page == EditPage.rundown && _mode.value == Mode.edit && _songEditor) {
      unawaited(_backToEdit());
      return;
    }
    final p = page ?? _editPage.value;
    if (c.core.protocolMinor >= 14 && p == EditPage.rundown) {
      unawaited(widget.setup.ensureLooks());
    }
    final id = c.viewedId.isEmpty ? null : c.viewedId;
    if (p == EditPage.lyrics) {
      if (viewed && c.playlistId.value != null) {
        _ev.show_(EditKind.rundown, id: c.playlistId.value, opened: false);
        _ev.plan.selectItem(c.viewed.value);
      }
      final previous = _orderCard;
      _rememberEditorOrigin();
      if (!viewed && _edit.id.value != null) {
        // Ctrl+3 returns to the last editor, even if a different card is now selected.
        _orderCard = previous?.songId == _edit.id.value ? previous : null;
      } else if (_orderCard?.songId != id) {
        _orderCard = null;
      }
      if (id != null && (viewed || _edit.id.value == null)) {
        unawaited(_openLyrics(id, selectLive: viewed && c.viewed.value == c.liveItem, lyricSlide: lyricSlide));
      } else if (_edit.doc != null && (_edit.doc!.library == 'Liturgi' || hasLyricLanguages(_edit.doc!))) {
        unawaited(_openLyrics(_edit.id.value!));
      } else {
        _focusLyrics();
      }
    }
    _editPage.value = p;
    _mode.value = Mode.edit;
    _tool.value = null;
    switch (p) {
      case EditPage.rundown:
        // the storyboard of what Live shows, unless Edit has another rundown or template open
        if (_ev.kind.value != EditKind.template && _ev.kind.value != EditKind.rundown) _ev.show_(EditKind.rundown);
        if (_ev.plan.id == null) _ev.show_(EditKind.rundown);
        if (page == null && _ev.kind.value == EditKind.rundown && _ev.plan.id == c.playlistId.value &&
            _ev.plan.selectedItem.value == null && !_ev.library.value && !_ev.selectingCards && !c.viewingTemp) {
          final target = c.viewed.value ?? c.liveItem;
          final card = target == null ? null : _ev.plan.playlist?.items.elementAtOrNull(target);
          if (target != null && card != null && (card.hasPresentation() || card.hasMedia())) _ev.selectAndReveal(target);
        }
        if (fromLive && page == null) _ev.startAtLiveSlide();
        _root.requestFocus();
      case EditPage.lyrics:
        _ev.kind.value = EditKind.lyrics;
      case EditPage.screens:
        if (c.core.protocolMinor >= 23) {
          _ev.openPreset(openLookInScreens.value ?? _ev.preset.value ?? c.air.value.look ?? c.lib.value.looks.firstOrNull ?? '');
        } else {
          _ev.kind.value = EditKind.screens;
        }
        _root.requestFocus(); // Screens has no field to start in; F1 to F6 still clear
    }
  }

  bool get _canEdit => !kIsWeb || c.liveControlsAvailable;

  bool _editAllowed = false;

  void _editAccessChanged() {
    if (c.core.link.value == Link.ok && c.remoteReadOnly && _mode.value == Mode.edit) _toLive();
    // The shell can mount before Welcome grants control. Update every Edit
    // entry point together, including the first rundown and Readiness actions.
    if (_editAllowed != _canEdit) setState(() => _editAllowed = _canEdit);
  }

  /// The Edit tab while in Edit brings the storyboard back from a full-width page.
  void _setMode(Mode m) {
    if (m == Mode.live) return _toLive();
    if (LiveKeys.covered.value) return; // the page on top is Edit
    if (_mode.value == Mode.edit && _songEditor) {
      unawaited(_backToEdit());
      return;
    }
    if (_mode.value == Mode.edit && _ev.kind.value == EditKind.screens) _ev.show_(EditKind.rundown);
    _toEdit(_mode.value == Mode.edit ? EditPage.rundown : null);
  }

  /// The left rail, on a smaller window with the same share of the width, and beside the buttons of a Mac window.
  double _tabsWidth(BuildContext context) {
    final t = MpTheme.of(context), lc = LayoutClass.current(context), width = MediaQuery.sizeOf(context).width;
    final scale = width < minWindow.width ? width / minWindow.width : 1.0;
    final left = (lc.leftRail * scale).floorToDouble(), right = (lc.rightRail * scale).floorToDouble();
    return windowControlsWidth == 0 ? left : (windowControlsWidth + 56 + 60 * t.textScale).ceilToDouble().clamp(left, width - right);
  }

  /// Live and Edit, in the same place on every page.
  Widget _modeTabs(BuildContext context) => GridCell(width: _tabsWidth(context), right: !macDesktop, padding: false, child: Padding(
    padding: EdgeInsets.only(left: windowControlsWidth),
    child: Watch([_mode, c.core.link, widget.setup.info, c.liveSeconds], (context) =>
      ModeTabs(mode: _mode.value, onMode: _setMode, animate: _animateMode, canEdit: _canEdit, modeTab: widget.setup.modeTab,
        liveSeconds: c.boothConnected ? c.liveSeconds.value : null)),
  ));

  void _graphic() {
    if (c.core.protocolMinor < 49 || !c.liveControlsAvailable) return;
    _tool.value = null;
    openGraphic(context, c, widget.setup, live: _previews);
  }

  /// Opens a strip tool, or closes it when it is open (one at a time).
  void _openTool(StripTool t) {
    // A tool opened from the visible strip belongs in the centre pane.
    if (_help.open.value && !_panelBehindHelp.value) _closeHelp();
    if (kIsWeb && t == StripTool.prepareMedia) {
      // Browser sessions can pick a file already in the booth library. Never
      // offer the Windows file dialog or send an arbitrary local path.
      final plan = c.lib.value.rundown(c.playlistId.value);
      if (!c.liveControlsAvailable || plan == null) return;
      final place = c.place;
      final after = place == null ? null : flat(plan).ids.elementAtOrNull(place);
      final segment = after == null ? plan.segments.lastOrNull
          : plan.segments.where((g) => g.items.any((i) => i.id == after)).firstOrNull;
      if (segment == null) {
        final s = S.of(context);
        c.say(StatusNote(Note.editor, arg: plan.segments.isEmpty ? s.libraryAddSegmentFirst : s.rdStale));
        return;
      }
      _openQuick(LiveAddPane(
        key: GlobalKey<LiveAddPaneState>(), setup: widget.setup, planId: plan.id,
        segmentId: segment.id, afterItemId: after, kind: LiveAddKind.media, onClose: _finishQuick));
      return;
    }
    _liveOrder.value = null;
    _tool.value = _tool.value == t ? null : t;
    if (_tool.value == StripTool.message && c.liveControlsAvailable) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _tool.value == StripTool.message && c.liveControlsAvailable) _messageFocus.requestFocus();
      });
    } else {
      _root.requestFocus();
    }
  }

  void _undo() {
    if (!c.liveControlsAvailable) return;
    if (_mode.value == Mode.edit) {
      _ev.plan.undoEdit(library: _ev.kind.value == EditKind.library,
        restoreCard: !_ev.library.value && (_ev.kind.value == EditKind.rundown || _ev.kind.value == EditKind.template));
    } else if (_mode.value == Mode.live) {
      c.undo(fromLive: true);
    }
  }

  void _simple(_Simple i) {
    if (_sheetOpen || _search.value || _menuOpen) return;
    const showOnly = {'message', 'live item', 'smaller', 'larger', 'edit'};
    if (!_inShow && showOnly.contains(i.what)) return;
    switch (i.what) {
      case 'select slides':
        if (_liveWorkspace && _tool.value == null) _liveSlides.currentState?.all();
      case 'copy slides':
        if (_liveWorkspace && _tool.value == null) _liveSlides.currentState?.copy();
      case 'edit':
        _toEdit(EditPage.lyrics, true);
      case 'settings':
        if (!kIsWeb) _settings.value ??= 'general';
      case 'message':
        _openTool(StripTool.message);
      case 'live item':
        c.showLiveItem();
      case 'undo':
        _undo();
      case 'smaller':
        _tileSize.value = _tileSize.value == tileFit ? 1 : (_tileSize.value - 1).clamp(1, 3);
      case 'larger':
        _tileSize.value = _tileSize.value == tileFit ? 3 : (_tileSize.value + 1).clamp(1, 3);
    }
  }

  void _closeOverlay() {
    _settings.value = null;
    widget.setup.firstRun.value = false;
    _root.requestFocus(); // the keys go back to the show
  }

  void _openSearch({bool verses = false}) {
    if (_search.value && _panelBehindHelp.value) return _closeHelp();
    if (_sheetOpen || _search.value || _menuOpen) return;
    // Beside a sermon the key goes to the verses. The same key again opens the whole search.
    if (verses && _verseField.context != null && !_verseField.hasFocus) return _verseField.requestFocus();
    _searchOrigin = FocusManager.instance.primaryFocus;
    _animateSearch = HardwareKeyboard.instance.logicalKeysPressed.isEmpty;
    _search.value = true;
  }

  void _closeSearch({bool cancelled = false}) {
    _search.value = false;
    _scriptureTarget = null;
    final origin = _searchOrigin;
    _searchOrigin = null;
    if (cancelled && origin != null && origin.context != null && origin.canRequestFocus) {
      _resumeFocus(origin);
    } else {
      _root.requestFocus();
    }
  }

  void _startPractice() {
    if (serviceOn(c.air.value) || c.pending.value != null || _panelBehindHelp.value) return;
    if (_help.open.value) _closeHelp();
    setState(() => _practicing = true);
  }

  /// The song in view in Live, when its order can change.
  SongCard? get _songOrderCard {
    final at = c.viewed.value;
    if (!_canEdit || !c.liveControlsAvailable || at == null) return null;
    final card = SongCard.at(c, c.playlistId.value, at);
    return card == null || card.current.locked ? null : card;
  }

  /// What Ctrl+K offers besides content: the keys table's actions, the strip's tools, display presets,
  /// timers, Live and Edit's pages, each with the key that does the same (docs/ui/ia.md, command palette).
  List<PaletteAction> _paletteActions(S s) {
    final lib = c.lib.value;
    final outputs = liveOutputs(lib, widget.setup.info.value);
    final stages = outputs.where((x) => x.stage).toList();
    final program = programScreen(lib);
    final browse = _canEdit && !_hasDraft && !_songEditor && c.core.protocolMinor >= 23;
    void openEdit(void Function() open) {
      if (!_canEdit || _hasDraft || _songEditor) return;
      _toEdit(EditPage.rundown);
      open();
    }
    // The palette closes before dispatch. Return Help to the workspace
    // that launched search, never to the discarded search field.
    final origin = _searchOrigin;
    void help([HelpTab? tab, String topic = '']) {
      final wasOpen = _help.open.value;
      _openHelp(tab, topic);
      if (!wasOpen) _helpOrigin = origin;
    }
    PaletteAction clear(Layer l, String label) => PaletteAction(label, () => c.clear(l),
        affectsOutput: true, keys: keyName(Keys.clear[l]!),
        destructiveEffect: l == Layer.LAYER_ALL && c.air.value.active ? s.clearAllEffect : null);
    return [
      if (browse) ...[
        if (_ev.canChange && _ev.activePlan?.segments.isNotEmpty == true) ...[
          PaletteAction(s.libraryAddContent, () => openEdit(() => _ev.addTo(_ev.selectedSegmentId)),
            shortcut: true, destination: MpIcons.plus, keywords: s.findAddContent),
          if (!_ev.library.value && _ev.plan.importing.value == null)
            PaletteAction(kIsWeb ? s.deckUpload : s.planImportTitle,
              () => openEdit(() => _ev.addTo(_ev.selectedSegmentId, deck: true)),
              destination: MpIcons.doc, keywords: 'pdf ppt pptx powerpoint import impor upload'),
        ],
        PaletteAction(s.inspectorLibrary, () => openEdit(() => _ev.show_(EditKind.library)),
          shortcut: true, destination: MpIcons.layers, keywords: s.findLibrary),
        PaletteAction(s.displayPresets, () => openEdit(() => _ev.browsePresets(widget.setup)),
          shortcut: true, destination: MpIcons.image, keywords: '${s.findPresets} ${s.findSettings}'),
        if (_ev.canChange && c.core.protocolMinor >= 22 && _ev.selectedSegmentId != null)
          PaletteAction(s.segMedia, () => openEdit(() => WidgetsBinding.instance.addPostFrameCallback((_) {
            final segment = _ev.activePlan?.segments.where((g) => g.id == _ev.selectedSegmentId).firstOrNull;
            if (mounted && segment != null) _ev.openSegmentMedia(segment);
          })), destination: MpIcons.segmentMedia, keywords: s.findSegmentMedia),
        if (widget.setup.canImport) ...[
          PaletteAction(s.songImport, () => openSongImport(context, widget.setup), destination: MpIcons.song, keywords: s.findSongImport),
          PaletteAction(s.bibleAdd, () => openBibleImport(context, widget.setup), destination: MpIcons.book, keywords: s.findBibleImport),
        ],
        if (widget.setup.canConfigureDevices)
          PaletteAction(s.outputs, () => openEdit(() => _ev.show_(EditKind.outputs)),
            shortcut: true, destination: MpIcons.monitor, keywords: '${s.findOutputs} ${s.findSettings}'),
      ],
      // For "projector", prefer booth settings, then the audience monitor.
      // A matching window title still outranks a shared alias.
      if (_previews.supportsWindow)
        for (final output in [
          if (program != null && outputs.contains(program)) program,
          ...outputs.where((screen) => screen != program),
        ])
          PaletteAction(s.monitorOpenWindow(liveOutputName(s, output)), () => _previews.openWindow(output, s),
            keywords: s.findOutputs, destination: MpIcons.enlarge),
      if (c.liveControlsAvailable && c.boothConnected) ...[
        clear(Layer.LAYER_ALL, s.clearAll),
        clear(Layer.LAYER_SLIDE, s.clearSlideFull),
        clear(Layer.LAYER_BACKGROUND, s.clearMediaFull),
        clear(Layer.LAYER_PROPS, s.clearPropsFull),
        clear(Layer.LAYER_AUDIO, s.clearAudioFull),
        clear(Layer.LAYER_MESSAGES, s.clearMsgFull),
        if (c.canStandby)
          PaletteAction(c.standby.value ? s.cueRestoreStep : c.standbyLogo.value ? s.standbyShowLogo : s.standbyShowBlack,
            () => c.setStandby(!c.standby.value),
            affectsOutput: true, keys: keyName(Keys.standby), keywords: s.standbyKeywords),
        PaletteAction(s.actLook(s.auto), c.autoLook, affectsOutput: true, keys: keyName(Keys.look.last)),
        for (final (i, l) in widget.setup.livePresets.indexed)
          PaletteAction(s.actLook(c.core.protocolMinor >= 14 ? presetLabel(s, l) : l), () => c.setLook(l),
            affectsOutput: true, keys: i < Keys.look.length - 1 ? keyName(Keys.look[i]) : null),
        for (final st in stages)
          for (final l in lib.stageLayouts) PaletteAction('${screenLabel(s, st.name)}: $l', () => c.setStageLayout(st.id, l), affectsOutput: true),
        if (stages.isNotEmpty && c.supportsStageTimer)
          PaletteAction(s.liveStageTimer, () {
            _toLive();
            _tool.value = StripTool.timer;
          }, destination: MpIcons.timer, keywords: s.findStageTimer),
        if (c.audio.value.sounding || lib.audio.any((list) => list.items.isNotEmpty))
          PaletteAction(s.liveAudio, () {
            _toLive();
            _tool.value = StripTool.audio;
          }, destination: MpIcons.note, keywords: 'audio music musik volume'),
        if (!c.supportsStageTimer && stages.isNotEmpty) for (final name in lib.timers) ...[
          c.timers.value.any((x) => x.name == name && x.running)
              ? PaletteAction(s.actTimerPause(name), () => c.timer(name, TimerOp.TIMER_OP_STOP), affectsOutput: true)
              : PaletteAction(s.actTimerStart(name), () => c.timer(name, TimerOp.TIMER_OP_START), affectsOutput: true),
          PaletteAction(s.actTimerReset(name), () => c.timer(name, TimerOp.TIMER_OP_RESET), affectsOutput: true),
        ],
        PaletteAction(s.message, () {
          _toLive();
          _openTool(StripTool.message);
        }, keys: keyName(Keys.message), destination: MpIcons.chat),
        PaletteAction(s.undo, _undo, keys: keyName(Keys.undo), keywords: s.findUndo),
      ],
      PaletteAction(s.backToLive, () {
        _toLive();
        c.showLiveItem();
      }, keys: keyName(Keys.liveItem)),
      if (c.liveControlsAvailable && c.core.protocolMinor >= 12 && lib.rundown(c.playlistId.value) != null) PaletteAction(s.livePrepareMedia, () {
        _toLive();
        _openTool(StripTool.prepareMedia);
      }, destination: MpIcons.film),
      if (_songOrderCard case final card? when !_songEditor)
        PaletteAction(s.orderForService, () {
          _toLive();
          _liveOrder.value = card;
        }, destination: MpIcons.list, searchOnly: true, keywords: s.findSongOrder),
      if (c.liveControlsAvailable && c.core.protocolMinor >= 49 && graphicScreens(c, widget.setup).isNotEmpty)
        PaletteAction(s.graphicTitle, () {
          _toLive();
          _graphic();
        }, destination: MpIcons.layers, keywords: 'Props'),
      PaletteAction(s.planCheck, () => _readinessKey.currentState?.open(), destination: MpIcons.checkedBox,
        keywords: s.findReadiness),
      PaletteAction(s.actOpen(s.modeLive), _toLive, keys: keyName(Keys.workspace[0])),
      if (_canEdit)
        for (final p in EditPage.values)
          if (p != EditPage.screens || !browse)
            PaletteAction(s.actOpen('${s.modeEdit}: ${editPageName(s, p)}'), () => _toEdit(p),
              destination: MpIcons.pencil, keys: keyName(Keys.workspace[p.index + 1])),
      if (!kIsWeb) ...[
        PaletteAction(s.settings, () => _settings.value = 'general', keys: keyName(Keys.settings),
          destination: MpIcons.gear, keywords: '${s.setGeneral} ${s.setLanguage} ${s.setClick} ${s.setStartup} ${s.findSettings}'),
        for (final (_, page, title) in SettingsSheet.pages(widget.setup, s))
          if (page != 'general' && page != 'outputs')
            PaletteAction('${s.settings} · $title', () => _settings.value = page,
              destination: MpIcons.gear, searchOnly: true, keywords: switch (page) {
                'shortcuts' => '${s.findKeys} ${s.setJumpLetters} ${keyName(Keys.modeTab)} ${keyName(Keys.mode)}',
                'appearance' => '${s.setText} ${s.setMotion} ${s.setContrast}',
                'audio' => '${s.setDevice} ${s.setTestTone} ${s.setChannels} ${s.setGain} ${s.setDelay} ${s.setNdiAudio} ${s.findAudio}',
                'cameras' => s.findCameras,
                'controllers' => s.findControllers,
                'studio' => '${s.setStudioVmix} ${s.setStudioObs} ${s.setStudioPort}',
                'backups' => '${s.setRestore} ${s.setBackupFolder} ${s.moveRoutine} ${s.moveSync} ProPresenter',
                'remote' => 'myPlan',
                _ => '',
              }),
      ],
      if (!kIsWeb && !serviceOn(c.air.value)) PaletteAction(s.setAgain, () {
        if (!serviceOn(c.air.value)) widget.setup.firstRun.value = true;
      }),
      if (!serviceOn(c.air.value) && c.pending.value == null)
        PaletteAction(s.practiceNoOutput, _startPractice,
          destination: MpIcons.play, searchOnly: true, keywords: s.findPractice)
      else
        PaletteAction('${s.helpTitle} · ${s.practiceAfterLive}', help,
          destination: MpIcons.help, searchOnly: true, keywords: s.findPractice),
      PaletteAction(s.helpTitle, help, keys: keyName(Keys.help), destination: MpIcons.help, searchOnly: true),
      PaletteAction('${s.helpTitle} · ${s.helpGuide}', () => help(HelpTab.guide),
        destination: MpIcons.book, searchOnly: true, keywords: s.helpGuideSearch),
      PaletteAction('${s.helpTitle} · ${s.helpJumpTopic}', () => help(HelpTab.guide, s.helpJumpTopic),
        destination: MpIcons.book, searchOnly: true, keywords: s.findSongOrder),
      PaletteAction('${s.helpTitle} · ${s.helpRemoteTopic}', () => help(HelpTab.guide, s.helpRemoteTopic),
        destination: MpIcons.book, searchOnly: true, keywords: s.findSlideRemote),
      PaletteAction('${s.helpTitle} · ${s.keysTitle}', () => help(HelpTab.keys),
        destination: MpIcons.keyboard, searchOnly: true, keywords: s.findKeys),
      PaletteAction('${s.helpTitle} · ${s.helpEmergency}', () => help(HelpTab.emergency),
        keys: keyName(Keys.emergency), destination: MpIcons.help, searchOnly: true, keywords: s.findEmergency),
    ];
  }

  late final Map<Type, Action<Intent>> _actions = {
    LiveStep: _Act<LiveStep>((step) => step.previous ? c.goPrevious() : c.goNext(), when: () => _inShow),
    _AdvanceWhileEditing: _Act<_AdvanceWhileEditing>((_) => c.goNext(), whileTyping: true, when: () {
      if (!_workspaceExposed || !c.liveControlsAvailable || !c.boothConnected || c.next == null ||
          _mode.value == Mode.edit && !_editTransport) {
        return false;
      }
      final field = FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<EditableText>();
      return field == null || field.controller.value.composing.isCollapsed;
    }),
    _Clear: _Act<_Clear>((i) => c.clear(i.layer), whileTyping: true),
    _Standby: _Act<_Standby>((_) => c.setStandby(!c.standby.value), whileTyping: true, when: () => c.canStandby),
    _Digit: _Act<_Digit>((i) => _digit(i.d), when: () => _inShow),
    _GoTo: _Act<_GoTo>(
      (_) {
        final n = int.tryParse(_digits.value);
        _cancelNumber();
        if (n != null) c.goToNumber(n);
      },
      when: () => _inShow && _digits.value.isNotEmpty,
    ),
    _Cancel: _Act<_Cancel>((_) {
      if (_canCancelMediaPicker) {
        _ev.closeMediaPicker();
      } else if (_digits.value.isNotEmpty) {
        _cancelNumber();
      } else if (_liveSlides.currentState?.canDismiss == true) {
        _liveSlides.currentState!.clear();
      } else if (_quick != null && _tool.value == null) {
        _leaveQuick();
      } else if (_liveOrder.value != null) {
        _closeLiveOrder();
      } else if (_tool.value != StripTool.display || _displayTool.currentState?.back() != true) {
        _tool.value = null;
        _root.requestFocus();
      }
    }, when: () => _canCancelMediaPicker || _liveWorkspace && (_digits.value.isNotEmpty || _tool.value != null ||
        _quick != null || _liveOrder.value != null || _liveSlides.currentState?.canDismiss == true)),
    _Jump: _Act<_Jump>((i) => c.jump(i.letter), when: () => _inShow && widget.setup.jumpLetters),
    _Look: _Act<_Look>((i) {
      final looks = widget.setup.livePresets;
      if (i.n == 0) {
        c.autoLook();
      } else if (i.n <= looks.length) {
        c.setLook(looks[i.n - 1]);
      }
    }, whileTyping: true, when: () => _inShow),
    _CueStep: _Act<_CueStep>((i) => c.cueStep(i.step), when: () => _inShow),
    _Simple: _Act<_Simple>(_simple),
    _Search: _Act<_Search>((_) => _openSearch(verses: true), whileTyping: true),
    _Mode: _Act<_Mode>((intent) {
      if (!intent.tab || widget.setup.modeTab) _setMode(_mode.value == Mode.live ? Mode.edit : Mode.live);
    }, when: () => _workspaceExposed, whileTyping: true),
    _Page: _Act<_Page>((i) => i.index == 0 ? _toLive() : _toEdit(EditPage.values[i.index - 1]),
      when: () => _workspaceExposed, whileTyping: true),
    // F9 from anywhere, also while typing (as F1 to F6); ? only outside text fields
    _Help: _Act<_Help>((i) => _openHelp(i.tab), whileTyping: true, when: () => !typing || _helpKeyIsF9),
  };

  /// Set while the F9 shortcut is being matched: F9 works while typing, ? types a question mark.
  bool get _helpKeyIsF9 => HardwareKeyboard.instance.isLogicalKeyPressed(LogicalKeyboardKey.f9);

  Widget _editorSearch() {
    final search = SizedBox(width: 360, child: SearchField(onPressed: _openSearch));
    final layout = _ev.cardStyle.value?.item;
    if (layout == null && (_ev.kind.value != EditKind.lyrics || _ev.paste.value != null)) return search;
    return Watch([c.lib, _edit.id], (context) {
      final song = _orderCard;
      final planId = layout?.planId ?? song?.planId;
      final itemId = layout?.itemId ?? song?.itemId;
      if (planId == null || itemId == null || layout == null &&
          (song?.songId != _edit.id.value || song?.current.item == null)) {
        return search;
      }
      final at = c.lib.value.cardContext(planId, itemId);
      if (at == null) return search;
      final s = S.of(context);
      final t = MpTheme.of(context);
      final segment = at.segment.isEmpty ? s.segmentUntitled : at.segment;
      // The layout already names the card. Lyrics keep the library title editable.
      final alias = layout == null ? at.alias : null;
      final place = '$segment · ${at.position}';
      return LayoutBuilder(builder: (context, box) {
        final iconOnly = box.maxWidth < 300 * t.textScale;
        return Row(children: [
          if (iconOnly)
            MpButton(icon: MpIcons.search, kind: ButtonKind.ghost, onPressed: _openSearch, keys: keyName(Keys.search),
              tooltip: s.searchIconTip, semanticLabel: s.search)
          else
            SizedBox(width: (box.maxWidth * .62).clamp(0, 360), child: search),
          const SizedBox(width: MpSpace.s3),
          Expanded(child: Semantics(label: [?alias, place].join(', '), excludeSemantics: true,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (alias != null) MpTooltip(message: alias, onlyWhenClipped: true,
                child: Text(alias, style: t.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis)),
              Row(children: [
                Flexible(child: MpTooltip(message: place, onlyWhenClipped: true,
                  child: Text(segment, style: t.caption, maxLines: 1, overflow: TextOverflow.ellipsis))),
                Text(' · ${at.position}', style: t.caption),
              ]),
            ]))),
        ]);
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_practicing) {
      return PracticeScreen(booth: c.air, onFinished: c.recovery?.rememberPracticed, onClose: () {
        setState(() => _practicing = false);
        WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _root.requestFocus(); });
      });
    }
    final t = MpTheme.of(context);
    final s = S.of(context);
    final lc = LayoutClass.current(context);
    // On smaller browser windows fit the three rails without shrinking the
    // type or tap targets. Give Next the space below the rundown as well.
    final width = MediaQuery.sizeOf(context).width;
    final height = MediaQuery.sizeOf(context).height;
    final narrow = width < minWindow.width;
    final scale = narrow ? width / minWindow.width : 1.0;
    final left = (lc.leftRail * scale).floorToDouble(), right = (lc.rightRail * scale).floorToDouble();
    final headerLeft = _tabsWidth(context);
    final headerWidth = width - headerLeft - right;
    final monitorWidth = _quick != null && width < 1060 ? right.clamp(0.0, (width * .28).floorToDouble()) : right;
    // Long labels need room for a second line and the icon. Keep a full
    // third of the footer available for the next cue on compact windows.
    final clearLimit = narrow ? lc.rightRail : (width / 3).clamp(right, 480.0);
    final clearWidth = (right * t.textScale).clamp(right, clearLimit).floorToDouble();
    final status = Watch([FocusManager.instance, _settings, widget.setup.firstRun, _search, _help.open, _panelBehindHelp,
      _ev.kind, _ev.plan.playlistId, _ev.cardStyle, _ev.paste, _ev.library, _ev.choosingCards, LiveKeys.covered],
      (_) => FooterStatus(show: c, typingIn: _typingIn, mode: _mode,
        editUndo: () => !LiveKeys.covered.value && !_hasDraft && !_ev.library.value && !_ev.choosingCards.value &&
            (_ev.kind.value == EditKind.rundown || _ev.kind.value == EditKind.template) ? _ev.plan.lastEdit : null,
        closeHint: LiveKeys.covered.value || _menuOpen || _search.value && !_panelBehindHelp.value,
        sheetOpen: _sheetOpen && !_panelBehindHelp.value, helpOpen: _help.open.value));
    final workspace = Shortcuts(
      shortcuts: _shortcuts,
      child: Actions(
        actions: _actions,
        child: FocusScope(
          node: _root,
          autofocus: true,
          // A held Space must not fall through to WidgetsApp and activate a
          // focused control after the first key-down has sent the next slide.
          onKeyEvent: (_, event) => event is KeyRepeatEvent && !typing &&
              (event.logicalKey == LogicalKeyboardKey.space || event.logicalKey == LogicalKeyboardKey.enter ||
                  event.logicalKey == LogicalKeyboardKey.numpadEnter)
              ? KeyEventResult.handled : KeyEventResult.ignored,
          child: ColoredBox(
            color: t.c.bgPanel,
            child: ValueListenableBuilder<Mode>(
              valueListenable: _mode,
              builder: (context, mode, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _coverable(GridRow(
                    height: MpHeight.titlebar + (windowControlsWidth > 0 ? 4 : 0),
                    children: [
                      _modeTabs(context),
                      GridCell(
                        child: CompositedTransformTarget(link: _readinessEdge, child: WindowDragArea(child: Row(
                          children: [
                            Watch([_ev.kind, _ev.paste, _ev.cardStyle], (_) {
                              // Reserve the same leading space for the wordmark and
                              // Back to rundown so the search field stays under the pointer.
                              final leading = mode == Mode.edit && _songEditor
                                ? MpButton(icon: MpIcons.arrowLeft,
                                label: s.backToEdit, tooltip: s.backToEditSongTip,
                                large: true, strong: true, onPressed: _backToEdit)
                                : IgnorePointer(child: TitleLogo(ready: c.ready,
                                    compact: windowControlsWidth > 0 && headerWidth < 360 * t.textScale));
                              if (headerWidth < 700 * t.textScale) return leading;
                              return SizedBox(width: 188 * t.textScale,
                                child: Align(alignment: Alignment.centerLeft, child: leading));
                            }),
                            const SizedBox(width: MpSpace.s3),
                            Flexible(child: Watch([_ev.kind, _ev.paste, _ev.cardStyle], (_) {
                              if (mode != Mode.edit) return SizedBox(width: 360, child: SearchField(onPressed: _openSearch));
                              return _editorSearch();
                            })),
                            FileSyncMenu(inbox: _ev.materials, compact: headerWidth < 646 * t.textScale,
                              open: _canReviewCard ? _reviewCard : null),
                            DeckRemote(
                              key: ObjectKey(c),
                              show: c,
                              compact: headerWidth < 500 * t.textScale,
                              inLive: () => _liveWorkspace && !typing,
                              testing: (open) => _testingRemote = open,
                            ),
                          ],
                        ))),
                      ),
                      GridCell(
                        width: right,
                        left: !macDesktop,
                        child: TitleTools(
                          show: c,
                          onControlMenu: (open) => _controlMenuOpen = open,
                          health: _health,
                          readiness: Watch([c.playlistId, _ev.plan.playlistId, _ev.paste, _ev.cardStyle, _ev.kind], (_) {
                            final plan = mode == Mode.live ? _ev.plan.liveChecks : _ev.plan;
                            final gauge = HealthGauge(
                              key: _readinessKey,
                              // A wide window keeps the monitors and End Live in view beside the panel.
                              anchor: lc.wideOrMore ? _readinessEdge : _readinessAnchor,
                              health: _health,
                              plan: plan,
                              onVisibilityChanged: (open) => _readinessOpen = open,
                              onSettings: kIsWeb ? null : (section) => _settings.value = section,
                              rundown: (close, item) => RundownFindings(
                                view: _ev,
                                source: plan,
                                priorityItem: item,
                                maxHeight: HealthGauge.useColumns(context) ? double.infinity
                                    : (height - 420 - 180 * (t.textScale - 1)).clamp(height * .31, height * .48),
                                onJump: !_canEdit || _hasDraft || _songEditor ? null : (finding) {
                                  close();
                                  _closeOverlay();
                                  _ev.kind.value = EditKind.rundown;
                                  _ev.library.value = false;
                                  _ev.mediaTarget.value = null;
                                  _toEdit(EditPage.rundown);
                                  if (finding.kind == FindingKind.contrast) unawaited(_reviewContrast(finding));
                                  final segments = segmentsOf(_ev.plan.playlist?.items ?? const [], untitled: '');
                                  final index = segments.indexWhere((segment) => segment.items.contains(finding.item));
                                  if (index >= 0) {
                                    WidgetsBinding.instance.addPostFrameCallback((_) {
                                      if (mounted) _reveal.value = index;
                                    });
                                  }
                                },
                              ),
                            );
                            // Keep the panel in place when a new result changes the label width.
                            return CompositedTransformTarget(
                              link: _readinessAnchor,
                              child: Align(heightFactor: 1, alignment: Alignment.centerLeft, child: gauge),
                            );
                          }),
                          onHelp: _openHelp,
                          onSettings: () => _settings.value = 'general',
                          setup: widget.setup,
                          onUpdates: () => _settings.value = 'updates',
                        ),
                      ),
                    ],
                  )),
                  Expanded(
                    child: _coverable(Stack(
                      children: [
                        // Only unsaved work and an open window need to remain mounted while the operator runs Live.
                        if (mode == Mode.edit || _hasDraft || LiveKeys.fromEdit > 0)
                          Visibility(
                            visible: mode == Mode.edit, maintainState: true,
                            child: _behindHelp(PageStorage(bucket: _editorStorage, child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: _editBody(context, left, right),
                            ))),
                          ),
                        if (mode == Mode.live)
                          ValueListenableBuilder<StripTool?>(valueListenable: _tool, builder: (context, tool, _) =>
                            Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                              Expanded(child: _behindHelp(Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: _live(context, left, monitorWidth, tool != null, narrow ? status : null),
                              ))),
                              _monitors(t, monitorWidth),
                            ])),
                        ValueListenableBuilder<bool>(
                          valueListenable: _help.open,
                          builder: (context, open, _) => !open
                              ? const SizedBox.shrink()
                              : Positioned.fill(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                  Expanded(child: Watch([c.air, c.pending, c.core.link, _panelBehindHelp], (context) => HelpPanel(
                                    help: _help, onClose: _closeHelp,
                                    onPractice: serviceOn(c.air.value) || c.pending.value != null || _panelBehindHelp.value
                                        ? null : _startPractice,
                                  ))),
                                  // In Live the existing monitors stay interactive. In Edit
                                  // show them here instead of a fragment of the draft.
                                  if (mode == Mode.live) SizedBox(width: monitorWidth) else _monitors(t, right),
                                ])),
                        ),
                        ValueListenableBuilder<bool>(
                          valueListenable: _search,
                          builder: (context, open, _) => !open
                              ? const SizedBox.shrink()
                              : Positioned.fill(
                                  child: _behindHelp(SearchPalette(
                                    show: c, setup: widget.setup, animate: _animateSearch,
                                    segment: _scriptureTarget == null ? null : _ev.activePlan?.segments
                                        .where((g) => g.id == _scriptureTarget?.segmentId && g.hasMedia()).firstOrNull?.media,
                                    onClose: _closeSearch,
                                    onDismiss: () => _closeSearch(cancelled: true),
                                    onShow: _scriptureTarget == null ? _toLive : null,
                                    onReview: _scriptureTarget == null && _canReviewCard && c.core.protocolMinor >= 23
                                        ? _reviewCard : null,
                                    actions: _paletteActions,
                                    scriptureTarget: _scriptureTarget?.name,
                                    addToSegment: _scriptureTarget == null ? null : (reference, label, parts, format, screen, page) async {
                                      final target = _scriptureTarget!;
                                      final strings = S.of(context);
                                      final version = c.bible.value;
                                      final p = await c.prepareScripture(reference, parts: parts, format: format);
                                      final name = '$label ($version)';
                                      final itemId = newId();
                                      await _ev.insertPasted(target, Presentation(id: p.id, name: name), const [], itemId, strings);
                                      if (!mounted || screen == null || _ev.plan.id != target.planId) return;
                                      final at = (planId: target.planId, itemId: itemId, name: name);
                                      _ev.rememberPreview(at, screen, page);
                                    },
                                  ), panel: true),
                                ),
                        ),
                        // The page can stay open on reconnect. Device choices,
                        // revealed tokens and Live unlocks belong to one booth.
                        Watch([_settings, c.librarySession], (context) => _settings.value == null
                              ? const SizedBox.shrink()
                              : Positioned.fill(
                                  child: _behindHelp(SettingsSheet(
                                    key: ValueKey(c.librarySession.value),
                                    setup: widget.setup,
                                    section: _settings.value!,
                                    onSelect: (page) => _settings.value = page,
                                    onClose: _closeOverlay,
                                    onKeys: () => _openHelp(HelpTab.keys),
                                    onGuide: (topic) => _openHelp(HelpTab.guide, topic),
                                    onScreens: () {
                                      _closeOverlay();
                                      _toEdit(EditPage.screens);
                                      _ev.kind.value = EditKind.outputs;
                                    },
                                    onFirstRun: kIsWeb ? null : () {
                                      _closeOverlay();
                                      widget.setup.firstRun.value = true;
                                    },
                                  ), panel: true),
                                ),
                        ),
                        // a new computer (no settings file), or "Set up this computer again"
                        if (!kIsWeb) ValueListenableBuilder<bool>(
                          valueListenable: widget.setup.firstRun,
                          builder: (context, open, _) => !open
                              ? const SizedBox.shrink()
                              : Positioned.fill(child: _behindHelp(FirstRunSheet(
                                  setup: widget.setup, onClose: _closeOverlay,
                                  onApiSettings: () {
                                    _closeOverlay();
                                    _settings.value = 'localApi';
                                  },
                                ), panel: true)),
                        ),
                      ],
                    )),
                  ),
                  ValueListenableBuilder(valueListenable: LiveKeys.above, builder: (_, above, child) =>
                    // A click here must not take the keys from the page above.
                    ExcludeFocus(excluding: above > 0, child: child!), child: GridRow(
                    height: MpHeight.strip,
                    top: true,
                    lines: 2,
                    children: [
                      if (!narrow || mode != Mode.live) GridCell(width: left, right: true, child: status),
                      GridCell(
                        padding: false,
                        child: mode == Mode.live
                            ? ServiceStrip(show: c, open: _tool, onOpen: _openTool,
                                nextCue: Watch([...c.nextInputs, _typingIn, _search, _help.open, _settings, widget.setup.firstRun],
                                  (_) => _outputControls(LiveNextCue(show: c, typing: _typingIn.value != null, showShortcut: _workspaceVisible,
                                    practice: _practiceHidden || c.recovery?.practiced == true ? null : _startPractice,
                                    onHidePractice: () {
                                      c.recovery?.rememberPracticed();
                                      setState(() => _practiceHidden = true);
                                    }))))
                            : Padding(
                                padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3),
                                child: _editFooter(Align(
                                  alignment: Alignment.centerLeft,
                                  child: Watch([_ev.kind, _ev.paste, _ev.cardStyle, _languageDraft, c.liveSegment, _edit.liveDraft, _edit.edits.busy, _edit.failure,
                                      _edit.edits.confirming, _edit.edits.conflict, _edit.opening, _edit.model], (context) {
                                    final kind = _ev.kind.value;
                                    if (_presetPage || (kind == EditKind.lyrics && _edit.opening.value != null)) return const SizedBox.shrink();
                                    final card = _ev.cardStyle.value?.item;
                                    final segment = c.liveSegment.value;
                                    final onAir = card != null && card.planId == segment?.rundownId && card.itemId == segment?.itemId;
                                    final line = card != null && c.core.protocolMinor >= 23
                                        ? (onAir && c.core.protocolMinor < 50 ? s.segCurrent : null)
                                        : _ev.paste.value?.kind == AddTextKind.song ? s.editSongDraft(keyName(Keys.apply))
                                        : _ev.paste.value != null || _languageDraft.value != null ? null
                                        : kind == EditKind.outputs && c.core.protocolMinor >= 14 ? s.scrOutputUndo
                                        : kind == EditKind.preset || kind == EditKind.outputs ? s.presetApplyLine
                                        : kind == EditKind.lyrics && _edit.doc?.hasBibleReference() == true ? null
                                        : kind == EditKind.lyrics && _edit.failure.value != null ? null
                                        : kind == EditKind.lyrics && (_edit.edits.confirming.value != null || _edit.edits.conflict.value != null) ? s.editHeld
                                        : kind == EditKind.lyrics && _edit.liveDraft.value ? s.liveLyricsDraft
                                        : kind == EditKind.lyrics && _edit.edits.busy.value ? s.editSaving
                                        : kind == EditKind.lyrics && _edit.explicitLyricReview ? s.editHelp : kind == EditKind.lyrics ? s.editSaved : null;
                                    if (line == null || line == s.editHelp && c.hiddenOutputs.value.isNotEmpty) {
                                      return const SizedBox.shrink();
                                    }
                                    return Text(line, style: t.caption, maxLines: 2, overflow: TextOverflow.ellipsis);
                                  }),
                                )),
                              ),
                      ),
                      GridCell(width: clearWidth, left: true, padding: false, child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: narrow ? MpSpace.s1 : MpSpace.s3),
                        child: _outputControls(Clears(show: c, onMenu: _outputMenu)),
                      )),
                    ],
                  )),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return Watch([c.standby, c.standbyLogo], (_) => Standby(
      cover: !c.standby.value ? null : c.standbyLogo.value ? s.standbyLogo : s.standbyBlack,
      child: Listener(onPointerDown: _pointerChanged, onPointerHover: _pointerChanged, child: workspace),
    ));
  }

  // The operator can keep singing cues moving while editing another card.
  // Edit never binds Space to Next. The cue always comes from the Live rundown.
  Widget _editFooter(Widget status) => Watch([
    c.lib, c.songOrderVersion, c.playlistId, c.viewed, c.air, c.cue, c.skipped, c.pending, c.sentShowing,
    c.docsVersion, c.temp, c.advance, c.liveSegment, c.standby, c.core.link, c.hiddenOutputs, _search, _help.open, _settings,
    widget.setup.firstRun, _edit.failure, _edit.edits.confirming, LiveKeys.covered,
  ], (context) {
    final air = c.air.value;
    if (!c.boothConnected || !air.active && !_editTransport || !_workspaceVisible) return status;
    final t = MpTheme.of(context);
    final wide = LayoutClass.current(context).wideOrMore;
    final advance = _editTransport && c.next != null && c.liveControlsAvailable;
    if (!wide && !advance) return status;
    return LayoutBuilder(builder: (context, box) {
      final room = box.maxWidth / t.textScale;
      if (room < 222 || room < 425 && _edit.edits.confirming.value != null) return status;
      final nextWidth = room < 425 ? room : (room * .6).clamp(270.0, wide ? 510.0 : 430.0); // from 425 the button names its key
      final hidden = c.hiddenOutputs.value;
      final s = S.of(context);
      final names = [for (final sc in c.lib.value.screens) if (hidden.contains(sc.id)) liveOutputName(s, sc)];
      final detail = names.length == hidden.length ? s.liveScreensHidden(names.join(', ')) : s.liveHiddenCount(hidden.length);
      final label = s.liveHiddenCount(hidden.length);
      final named = names.length == 1 && hidden.length == 1 && names.first.isNotEmpty;
      final currentWidth = wide ? (room * .27).clamp(200.0, 340.0) : 0.0;
      final free = room - currentWidth - (advance ? nextWidth : 0) - (wide ? 3 * MpSpace.s2 + 1 : 0);
      return Row(children: [
        if (room >= 425) Expanded(child: status),
        if (hidden.isNotEmpty && free >= 48 && !LiveKeys.covered.value)
          ConstrainedBox(constraints: BoxConstraints(maxWidth: free.clamp(48.0, 210.0) * t.textScale),
            child: Semantics(liveRegion: true, child: MpButton(
              overline: named && free >= 150 ? label : null,
              label: free < 150 ? null : named ? names.first : label,
              semanticLabel: detail, large: true,
              icon: MpIcons.eyeOff, iconColor: t.c.warn, kind: ButtonKind.quiet,
              tooltip: '$detail\n${s.editReviewHiddenTip}',
              onPressed: () {
                _toLive();
                if (_tool.value != StripTool.display) _openTool(StripTool.display);
              },
            )),
          ),
        if (wide) ...[
          const SizedBox(width: MpSpace.s2),
          SizedBox(width: currentWidth * t.textScale, child: EditLiveCue(show: c, previews: _previews)),
          if (advance) Container(width: 1, height: t.height(28), color: t.c.stroke, margin: const EdgeInsets.symmetric(horizontal: MpSpace.s2)),
        ],
        if (advance) SizedBox(width: nextWidth * t.textScale, child: LiveNextCue(show: c, inEdit: true)),
      ]);
    });
  });

  // Every panel owns its close policy. In particular, a transfer, an unsaved
  // lyric or a confirmation dialog must never disappear behind a new task.
  bool _leaveQuick() {
    if (_quick is LiveLyricsPane) {
      (_quick!.key! as GlobalKey<LiveLyricsPaneState>).currentState?.requestClose();
    } else if (_quick is LiveAddPane) {
      (_quick!.key! as GlobalKey<LiveAddPaneState>).currentState?.requestClose();
    } else {
      _finishQuick();
    }
    return _quick == null;
  }

  void _finishQuick() {
    if (!mounted) return;
    setState(() => _quick = null);
    _root.requestScopeFocus();
  }

  void _openQuick(Widget pane) {
    if (!_inShow || !c.boothConnected || _quick != null && !_leaveQuick()) return;
    _liveSlides.currentState?.clear();
    _liveOrder.value = null;
    _tool.value = null;
    _root.requestScopeFocus();
    setState(() => _quick = pane);
  }

  List<ObjectAction> _addActions(String plan, String segment) {
    final s = S.of(context);
    void add(LiveAddKind kind) => _openQuick(LiveAddPane(
      key: GlobalKey<LiveAddPaneState>(), setup: widget.setup, planId: plan, segmentId: segment, kind: kind, onClose: _finishQuick));
    return [
      ObjectAction(s.liveAddSong, MpIcons.song, () => add(LiveAddKind.song), tip: s.liveAddSongTip),
      ObjectAction(s.liveAddText, MpIcons.text, () => add(LiveAddKind.text), tip: s.liveAddTextTip),
      ObjectAction(s.libraryAddContent, MpIcons.layers, () => add(LiveAddKind.content), tip: s.libraryAddContentTip),
    ];
  }

  /// The card menus name their card: bring it to the centre, as the panel follows the card there.
  void _appearance(String plan, String item) {
    final index = c.playlistId.value != plan ? -1 : flat(c.lib.value.rundown(plan)!).ids.indexOf(item);
    if (index < 0) return;
    if (c.viewingTemp || (c.viewed.value ?? c.liveItem) != index) c.viewed.value = index;
    _cardPanel(CardPanel.appearance);
  }

  CardPanel? get _panel => switch (_quick) {
    LiveLyricsPane() => CardPanel.lyrics,
    LiveCardAppearance(:final background) => background ? CardPanel.background : CardPanel.appearance,
    _ => _liveOrder.value != null ? CardPanel.order : c.versesBeside ? CardPanel.verses : null,
  };

  /// The operator opened or closed the verses beside this card. Without a choice they stand ready beside
  /// the presentation of a sermon, when the window has the room.
  (String, bool)? _versesChoice;
  final _verseField = FocusNode(debugLabel: 'verses beside the slides');

  ({String card, String presentation})? _versesFor(bool beside) {
    if (_mode.value != Mode.live || c.viewingTemp || c.playlistId.value == null) return null;
    final row = c.viewed.value ?? c.liveItem, id = row == null ? null : c.presentationOf(row);
    final plan = c.lib.value.rundown(c.playlistId.value);
    final card = row == null || plan == null ? null : flat(plan).ids.elementAtOrNull(row);
    if (id == null || card == null || !c.isPresentationDeck(id)) return null;
    final open = _versesChoice?.$1 == card ? _versesChoice!.$2 : beside && _sermon.hasMatch(c.segmentOf(row!)?.name ?? '');
    return open ? (card: card, presentation: id) : null;
  }

  static final _sermon = RegExp('khotbah|kotbah|firman|renungan|sermon|message|homily|devotion|讲道|證道|证道|信息', caseSensitive: false);

  void _closeVerses(String card) => setState(() => _versesChoice = (card, false));

  /// Opens a panel beside the slides, or closes it when it is open.
  void _cardPanel(CardPanel panel) {
    final open = _panel;
    if (panel == CardPanel.order) {
      final card = SongCard.at(c, c.playlistId.value, c.viewed.value ?? c.liveItem);
      if (_quick != null && !_leaveQuick()) return;
      _liveOrder.value = open == panel ? null : card;
      return;
    }
    if (open == panel) {
      if (panel == CardPanel.verses) return _versesFor(true) == null ? null : _closeVerses(_versesFor(true)!.card);
      _leaveQuick();
      return;
    }
    if (panel == CardPanel.verses) {
      final plan = c.lib.value.rundown(c.playlistId.value), row = c.viewed.value ?? c.liveItem;
      final card = plan == null || row == null ? null : flat(plan).ids.elementAtOrNull(row);
      if (card == null || _quick != null && !_leaveQuick()) return;
      _liveOrder.value = null;
      setState(() => _versesChoice = (card, true));
      WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _verseField.requestFocus(); });
      return;
    }
    if (!_canEdit || _hasDraft || _songEditor) return;
    _openQuick(LiveCardAppearance(
      key: ValueKey(panel), setup: widget.setup, background: panel == CardPanel.background,
      onClose: _finishQuick, onDesign: (draft) {
        if (!_canEdit || _hasDraft || _songEditor) return;
        _finishQuick();
        _ev.openSavedRundown(draft.item.planId);
        _ev.review(draft.item.itemId);
        _toEdit(EditPage.rundown);
        _ev.cardStyle.value = draft;
      },
    ));
  }

  void _closeLiveOrder() {
    _liveOrder.value = null;
    _root.requestFocus();
  }

  /// Keep the grid, the monitors and the Live transport mounted during a
  /// change of order. Never let an open editor follow a different song.
  Widget _orderPane(SongCard card, [Widget child = const SizedBox.shrink()]) => Watch([c.lib, c.viewed, c.temp, c.playlistId, c.air, c.docsVersion, c.core.link, _tool], (_) {
        final state = card.current;
        final song = c.doc(card.songId)?.presentation;
        if (state.item == null || state.locked || !c.boothConnected ||
            c.viewingTemp || c.playlistId.value != card.planId || _tool.value != null ||
            (c.viewed.value ?? c.liveItem) != state.index) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _liveOrder.value == card) _liveOrder.value = null;
          });
          return child;
        }
        if (song == null) return child;
        return SongOrder(song: song, card: card, onClose: _closeLiveOrder,
          onMenu: (open) => _liveMenuOpen = open);
      });

  /// The panel beside the slides. The show keeps the slides of a presentation there only with its verses.
  Widget? _sidePanel(Widget? quick, bool beside) {
    final order = _liveOrder.value;
    c.versesBeside = quick == null && order == null && _versesFor(beside) != null;
    if (!beside || quick is LiveAddPane) return null;
    return quick ?? (order == null ? _versePanel(true) : _orderPane(order));
  }

  /// The rundown, or the panel that takes its place.
  Widget _besideOr(Widget? quick, bool beside, Widget rundown) => quick ?? (beside ? rundown : Watch(
    [_liveOrder, c.viewed, c.temp, c.air, c.lib, c.playlistId], (context) {
      final card = _liveOrder.value;
      return card != null ? _orderPane(card, rundown) : _versePanel(false) ?? rundown;
    }));

  Widget? _versePanel(bool beside) {
    final verses = _versesFor(beside);
    return verses == null ? null : VersePanel(key: ValueKey(verses.card), show: c, card: verses.card, presentation: verses.presentation,
      field: _verseField, onClose: () => _closeVerses(verses.card));
  }

  bool get _canReviewCard => _canEdit && !_hasDraft && !_songEditor && _quick == null;

  void _reviewCard(String id, String item) {
    final plan = c.lib.value.rundown(id);
    if (!_canReviewCard || plan == null || plan.archived || !flat(plan).ids.contains(item)) return;
    _ev.openSavedRundown(id);
    _ev.review(item);
    _toEdit(EditPage.rundown);
  }

  /// The rundown, current slides and output monitors.
  List<Widget> _live(BuildContext context, double left, double right, bool toolOpen, Widget? status) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final edge = BorderSide(color: t.c.strokeRegion);
    final canReview = _canReviewCard;
    final quick = _quick;
    // A panel about the card stands beside its slides, and the rundown stays in reach. A narrow window
    // has no room for both: there it takes the place of the rundown.
    final width = MediaQuery.sizeOf(context).width, sideWidth = 408.0 * t.textScale;
    final beside = width - left - right - sideWidth >= 400 * t.textScale;
    if (quick != null && (!beside || quick is LiveAddPane)) {
      final target = quick is LiveAddPane ? 422.0 : 362.0;
      left = target.clamp(left, (width - right - 266).clamp(left, 460.0));
    }
    final quickActions = _canEdit && !toolOpen && c.core.protocolMinor >= 23;
    return [
      Container(
        width: left,
        decoration: BoxDecoration(border: Border(right: edge)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: _besideOr(quick != null && (!beside || quick is LiveAddPane) ? quick : null, beside, Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: LiveShade(active: toolOpen, child: Watch([c.playlistId, _ev.plan.playlistId], (_) => RundownRail(show: c, reveal: _reveal,
              checks: _ev.plan.liveChecks,
              addActions: quickActions ? _addActions : null,
              onAppearance: canReview && quickActions ? _appearance : null,
              onOrder: !_canEdit || toolOpen ? null : (i) {
                final link = SongCard.at(c, c.playlistId.value, i);
                if (link == null || link.current.locked || !c.liveControlsAvailable) return;
                c.viewed.value = i;
                _liveOrder.value = link;
              },
              onPicking: (open) => _liveMenuOpen = open, materials: _ev.materials,
              onReview: !canReview ? null : (item) {
                final id = c.playlistId.value;
                if (id != null) _reviewCard(id, item);
              },
            )))),
            _outputControls(GraphicAction(show: c, setup: widget.setup, edit: _graphic)),
            LiveTools(show: c, setup: widget.setup, onOpen: _openTool, onGraphic: _graphic, onMenu: (open) => _liveMenuOpen = open),
          ]))),
          if (status != null) Container(
            height: t.twoLines(48),
            decoration: BoxDecoration(border: Border(top: edge)),
            padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1),
            child: status,
          ),
        ]),
      ),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _outputControls(LiveShade(active: toolOpen, child: SegmentBar(
              show: c, onMenu: _outputMenu, fallback: ServiceProgress(show: c, onMenu: _outputMenu),
            ))),
            Expanded(
              child: Stack(
                children: [
                  _outputControls(Watch([_liveOrder, c.viewed, c.temp, c.air, c.lib, c.playlistId], (context) => SlidesPane(
                    side: _keepsKeys(_sidePanel(quick, beside)), sideWidth: sideWidth, room: width - left - right,
                    panel: _panel, onPanel: !quickActions || _hasDraft || _songEditor ? null : _cardPanel,
                    show: c, setup: widget.setup, tileSize: _tileSize, toolOpen: toolOpen, onMenu: (open) => _liveMenuOpen = open,
                    liveOrder: quick is LiveAddPane ? null : _liveOrder,
                    slideSelection: _liveSlides,
                    onEditSong: !quickActions || _hasDraft ? null : (card, line, insert) {
                      final current = card.current;
                      if (current.item == null || current.locked || current.template || !c.boothConnected) return;
                      final id = card.songId;
                      final slide = line.slide.id;
                      final doc = c.doc(id);
                      if (doc != null && hasLyricLanguages(doc.presentation)) {
                        if (id == c.viewedId && !insert) _toEdit(EditPage.lyrics, true, slide);
                        return;
                      }
                      _openQuick(LiveLyricsPane(key: GlobalKey<LiveLyricsPaneState>(), show: c, songId: id, slideId: slide,
                        card: card, occurrence: line.occurrence, insertAfter: insert, onClose: _finishQuick));
                    },
                    onAppearance: canReview && quickActions && quick == null ? _appearance : null,
                    preparedId: _ev.plan.id,
                    materials: _ev.materials, onReview: canReview ? _reviewCard : null,
                    onBoothAccess: c.remoteReadOnly ? null : () => _settings.value = 'remote',
                    previews: _previews,
                    onEditRundown: _canEdit ? (id) {
                      _ev.openSavedRundown(id);
                      _toEdit(EditPage.rundown);
                    } : null,
                    drawer: ToolDrawer(
                      show: c, setup: widget.setup, tool: _tool, displayKey: _displayTool,
                      onMenu: (open) => _liveMenuOpen = open,
                      onClose: () {
                        _tool.value = null;
                        _root.requestFocus();
                      },
                      messageFocus: _messageFocus, messageText: _messageText,
                      onAudio: kIsWeb ? null : () => _settings.value = 'audio',
                    ),
                  ))),
                  Positioned.fill(child: WaitingSplash(ready: c.ready)),
                  Positioned(
                    left: MpSpace.s3,
                    bottom: MpSpace.s3,
                    child: ValueListenableBuilder<String>(
                      valueListenable: _digits,
                      builder: (context, d, _) => d.isEmpty
                          ? const SizedBox.shrink()
                          : Container(
                              padding: const EdgeInsets.all(MpSpace.s2),
                              decoration: BoxDecoration(
                                color: t.c.bgRaised,
                                border: Border.all(color: t.c.strokeStrong),
                                borderRadius: BorderRadius.circular(MpRadius.overlay),
                                boxShadow: MpShadow.flyout,
                              ),
                              child: Text(s.goTo(d), style: t.subtitle),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ];
  }

  Widget _monitors(MpTheme t, double width) => Container(
    width: width,
    decoration: BoxDecoration(border: Border(left: BorderSide(color: t.c.strokeRegion))),
    child: _outputControls(Watch([_tool, _directInput, _panelBehindHelp], (_) => MultiView(
      show: c, previews: _previews, setup: widget.setup.info, looks: widget.setup,
      onEmergency: () => _openHelp(HelpTab.emergency),
      onStageTimer: _mode.value != Mode.live || _panelBehindHelp.value ? null : () => _openTool(StripTool.timer),
      timerOpen: _tool.value == StripTool.timer,
      directInput: _directInput.value,
      onInspect: (id) => _readinessKey.currentState?.open(screenId: id),
    ))),
  );

  /// Edit: its rail (rundowns, templates, display presets, outputs, the archive), then the storyboard
  /// with the inspector, or a page that takes the centre and the right rail (lyrics, outputs).
  List<Widget> _editBody(BuildContext context, double left, double right) {
    final t = MpTheme.of(context);
    final edge = BorderSide(color: t.c.strokeRegion);
    void lyrics(String id, {bool fromInspector = false}) {
      _rememberEditorOrigin();
      // Selection can change between two clicks before the inspector repaints.
      // Keep the document and the card together, and never reuse an action
      // for a different content type or a newly locked card.
      if (fromInspector) {
        final card = _orderCard;
        bool song(String key) => const {'Song', 'SING'}.contains(c.lib.value.presentations[key]?.library);
        if (card == null || card.current.locked || card.songId != id && (!song(id) || !song(card.songId))) return;
        id = card.songId;
      }
      _editPage.value = EditPage.lyrics;
      _ev.kind.value = EditKind.lyrics;
      unawaited(_openLyrics(id));
    }

    void openLayout(String screen, int page, String? preset) {
      final song = _edit.id.value, card = _orderCard;
      unawaited(_backToEdit(openLayout: () {
        final doc = _edit.doc;
        if (doc == null || doc.id != song || card != _orderCard) return;
        _ev.openPresentationLayout(widget.setup, S.of(context), doc, card, screen, page, preset);
      }));
    }

    final s = S.of(context);
    String lyricBack() {
      if (_languageKey.currentState?.changed == true) return s.layoutBackLyricDraft;
      return _edit.explicitLyricReview ? s.layoutBackLyrics : s.layoutBackSlides;
    }
    void focusLyrics() {
      if (_languageDraft.value == null) {
        _focusLyrics();
      } else {
        _languageKey.currentState?.restoreFocus();
      }
    }

    return [
      Watch([_ev.kind, _ev.paste, _ev.cardStyle], (context) {
        final kind = _ev.kind.value;
        return _ev.paste.value != null || _ev.cardStyle.value != null || kind == EditKind.lyrics || kind == EditKind.screens || _presetPage
            ? const SizedBox.shrink()
            : Container(
                width: left,
                decoration: BoxDecoration(border: Border(right: edge)),
                child: EditRail(view: _ev, setup: widget.setup),
              );
      }),
      Expanded(
        child: Watch([_ev.kind, _ev.paste, _ev.cardStyle, _languageDraft, c.librarySession,
          if (_ev.paste.value != null) ...[c.lib, c.docsVersion, widget.setup.looks],
        ], (context) {
          // Only one layout editor can be active. Keep the translation fields,
          // scroll offset and caret mounted but out of focus behind it.
          Widget? languages;
          Widget layer(Widget? editor) {
            if (languages == null) return editor!;
            return Stack(fit: StackFit.expand, children: [
              Visibility(visible: editor == null, maintainState: true, child: languages),
              ?editor,
            ]);
          }
          if (_languageDraft.value case final draft?) {
            final doc = draft.doc;
            final card = _orderCard;
            languages = LyricLanguagesPane(key: _languageKey, initial: doc, setup: widget.setup, slideId: draft.slideId,
              card: card, screen: draft.screen, occurrence: draft.occurrence,
              onLayout: (preview, screen, page, preset) {
                if (!_canEdit || _mode.value != Mode.edit || _languageDraft.value != draft || card != _orderCard ||
                    _ev.kind.value != EditKind.lyrics || _ev.cardStyle.value != null) {
                  return;
                }
                _ev.openPresentationLayout(widget.setup, S.of(context), preview.presentation, card, screen, page, preset,
                  preview: preview);
              },
              onClose: (saved, revision) {
                if (!mounted) return;
                if (saved != null) _edit.savedDocument(saved, revision);
                final current = card?.current;
                final item = current?.item;
                if (card != null && card.itemId != null && item != null && card == _orderCard &&
                    card.planId == _ev.plan.id && card.itemId == _returnItem) {
                  final result = saved == null ? doc : Doc(saved, revision);
                  final location = _languageKey.currentState?.location(result, item);
                  final screen = location?.screen ?? programScreen(c.lib.value)?.id;
                  if (location != null && screen != null) {
                    _edit.canvasSlide = null;
                    _ev.rememberPreview((planId: card.planId, itemId: card.itemId!, name: result.presentation.name),
                      screen, location.page);
                  }
                }
                _languageDraft.value = null;
                if (saved != null || hasLyricLanguages(doc.presentation)) {
                  unawaited(_backToEdit(rememberSelection: false));
                } else {
                  _focusLyrics();
                }
              });
            if (_ev.cardStyle.value == null && !_presetPage) return layer(null);
          }
          if (_ev.cardStyle.value case final card?) {
            return layer(CardDisplayPane(
              key: _cardLayout, setup: widget.setup, style: card,
              review: _ev.plan.focusFinding.value,
              backLabel: _ev.kind.value == EditKind.lyrics ? lyricBack() : null,
              onClose: () {
                final preview = _cardLayout.currentState?.preview;
                if (_ev.kind.value != EditKind.lyrics && preview != null) {
                  _ev.rememberPreview(card.item, preview.screen, preview.page);
                }
                c.recovery?.set('card', null);
                _ev.cardStyle.value = null;
                if (_ev.kind.value == EditKind.lyrics) { focusLyrics(); } else { _root.requestFocus(); }
              },
              save: (style, breaks) => _ev.setCardStyle(card, style, breaks, S.of(context)),
            ));
          }
          final paste = _ev.paste.value;
          if (paste != null) {
            final strings = S.of(context);
            void close() {
              if (!mounted) return;
              _fromSetlist = null;
              c.recovery?.set('compose', null);
              _ev.pasteText = '';
              _ev.manuscript = null;
              _ev.paste.value = null;
              _root.requestFocus();
            }
            if (paste.kind == AddTextKind.setlist) {
              return SetlistPane(
                core: c.core, segment: paste.name, initialText: _ev.pasteText, onText: (text) {
                  _ev.pasteText = text;
                  c.recovery?.set('compose', {'setlist': text});
                },
                onAdd: (items) => _ev.insertSetlist(paste, items, strings), onClose: close,
                onCreate: (title, lyrics) {
                  // Saved to the Library only: the list adds it with the other songs, in order.
                  final song = (planId: '', segmentId: paste.segmentId, name: paste.name, kind: AddTextKind.song);
                  _fromSetlist = (song: song, list: paste, text: _ev.pasteText, title: title);
                  c.recovery?.set('compose', null);
                  _ev.pasteText = lyrics;
                  _ev.paste.value = song;
                },
              );
            }
            final existing = paste.kind == AddTextKind.liturgy ? _readingDraft : null;
            final card = existing != null && existing.id == _orderCard?.songId ? _orderCard : null;
            final segment = _ev.activePlan?.segments.where((s) => s.id == paste.segmentId).firstOrNull;
            final media = card?.segmentMedia ?? (segment?.hasMedia() == true ? segment!.media : null);
            OutputCue? following() {
              final plan = _ev.activePlan;
              if (plan == null || plan.id != (card?.planId ?? paste.planId) || !c.lib.value.screens.any((s) => s.stage)) return null;
              // Append after the last card, or look past the existing reading
              // or myPlan placeholder without changing its place in the service.
              final board = flat(plan);
              final replaced = card?.itemId ?? _ev.manuscript?.at.itemId;
              if (replaced == null && segment == null) return null;
              final index = replaced != null ? board.ids.indexOf(replaced) : board.ids.indexOf(segment!.id) + segment.items.length;
              return outputCue(widget.setup, c.followingCard(board.node.items, index, media));
            }
            void rememberNew(String itemId, String screen, int page) {
              if (!mounted || paste.planId.isEmpty || _ev.plan.id != paste.planId) return;
              final at = _ev.manuscript?.at ?? (planId: paste.planId, itemId: itemId, name: paste.name);
              _ev.rememberPreview(at, screen, page);
            }
            if (paste.kind == AddTextKind.text) {
              return RundownTextPane(
                setup: widget.setup, media: media, segment: paste.name, onClose: close,
                onPreviewSaved: rememberNew, upcoming: following(),
                add: (p, itemId) => _ev.insertPasted(paste, p, const [], itemId, strings),
              );
            }
            if (paste.kind == AddTextKind.liturgy) {
              final at = card?.itemId == null ? null : (planId: card!.planId, itemId: card.itemId!, name: existing!.name);
              return LiturgyPane(
                draftTitle: _ev.manuscript?.at.name, draftText: _ev.manuscript?.text,
                validateTarget: _ev.manuscript == null ? null : () => _ev.checkReading(strings),
                key: _readingKey, setup: widget.setup, media: media,
                segment: paste.name.isEmpty ? null : paste.name,
                initial: existing, revision: existing == null ? null : _edit.edits.savedRevision(existing.id),
                initialSlide: existing == null ? null : _edit.canvasSlide,
                item: card?.current.item, initialScreen: _ev.previewFor(at)?.screen, upcoming: following(),
                onPreviewSaved: existing == null ? rememberNew : (_, screen, page) {
                  if (!mounted || at == null || _ev.plan.id != at.planId || card != _orderCard) return;
                  _edit.canvasSlide = _edit.doc?.groups.expand((g) => g.slides).elementAtOrNull(page)?.id;
                  _ev.rememberPreview(at, screen, page);
                },
                onUpdated: (doc, revision) {
                  if (!mounted || _edit.id.value != doc.id) return;
                  _edit.savedDocument(doc, revision);
                },
                onClose: existing == null ? close : () {
                  _readingDraft = null;
                  _ev.paste.value = null;
                  unawaited(_backToEdit());
                },
                save: (p, itemId) async {
                  if (_ev.manuscript != null) {
                    await _ev.fillReading(p, strings);
                  } else if (paste.planId.isEmpty) {
                    _ev.plan.query.value = p.name;
                    await _ev.plan.search();
                  } else {
                    await _ev.insertPasted(paste, p, const [], itemId, strings);
                  }
                },
              );
            }
            final from = _fromSetlist?.song == paste ? _fromSetlist : null;
            void backToList() {
              if (!mounted || from == null) return;
              _fromSetlist = null;
              c.recovery?.set('compose', {'setlist': from.text});
              _ev.pasteText = from.text;
              _ev.paste.value = from.list;
            }
            return PastePane(
              key: _pasteKey, backInTitle: true,
              onPreviewSaved: rememberNew, upcoming: following(),
              setup: widget.setup, media: media, segment: paste.planId.isEmpty ? null : paste.name,
              initialText: _ev.pasteText, initialName: from?.title ?? '', onText: (text) => _ev.pasteText = text,
              add: paste.planId.isEmpty ? null : (p, order, itemId) => _ev.insertPasted(paste, p, order, itemId, strings),
              onClose: from == null ? close : backToList,
              onSaved: (id) {
                if (from != null) return backToList();
                close();
                if (!mounted || paste.planId.isNotEmpty) return;
                _orderCard = null;
                lyrics(id);
              },
            );
          }
          return switch (_ev.kind.value) {
            EditKind.rundown || EditKind.template => Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: ColoredBox(color: t.c.bgBase, child: Storyboard(
                  view: _ev, reveal: _reveal, setup: widget.setup, onLive: _toLive,
                  onIssue: (item) => _readinessKey.currentState?.open(item: item),
                ))),
                Container(
                  width: right,
                  decoration: BoxDecoration(border: Border(left: edge)),
                  child: EditInspector(view: _ev, setup: widget.setup, previews: _previews,
                    onLyrics: (id) => lyrics(id, fromInspector: true), onPreset: _ev.openPreset),
                ),
              ],
            ),
            EditKind.preset => layer(ValueListenableBuilder<String?>(
              valueListenable: _ev.preset,
              builder: (context, name, _) {
                return ScreensScreen(key: _presetPage ? _presetEditor : ValueKey(name),
                  setup: widget.setup, previews: _previews, preset: name, example: _ev.presetExample, samplePlaylist: _ev.openId,
                  backLabel: _ev.presetOrigin == EditKind.lyrics ? lyricBack() : null,
                  onBack: () {
                    c.recovery?.set('preset', null);
                    final lyrics = _ev.presetOrigin == EditKind.lyrics;
                    _editPage.value = lyrics ? EditPage.lyrics : EditPage.rundown;
                    _ev.closePreset();
                    if (lyrics) { focusLyrics(); } else { _root.requestFocus(); }
                  },
                  onPresetCreated: (name) => _ev.preset.value = name);
              },
            )),
            EditKind.library => LibraryPage(view: _ev, setup: widget.setup, onEdit: lyrics),
            EditKind.lyrics => EditScreen(
              plan: _ev.plan,
              card: _orderCard, visible: _mode.value == Mode.edit,
              onNewSong: () {
                c.recovery?.set('compose', null);
                _ev.paste.value = (planId: '', segmentId: '', name: '', kind: AddTextKind.song);
              },
              edit: _edit,
              previews: _previews,
              editorFocus: _editorFocus, onOpen: _openLyrics,
              onLanguages: c.core.protocolMinor >= 41 ? _openLanguages : null,
              setup: widget.setup,
              onOpenLayout: openLayout,
            ),
            EditKind.outputs => ScreensScreen(
              key: ValueKey((EditKind.outputs, c.librarySession.value)),
              setup: widget.setup, previews: _previews, openLook: false,
              outputDrafts: _outputDrafts ??= Drafts(widget.setup), inspectAlpha: _ev.inspectAlpha, health: _health.report,
            ),
            EditKind.screens => ScreensScreen(key: ValueKey(c.librarySession.value), setup: widget.setup, previews: _previews),
          };
        }),
      ),
    ];
  }
}
