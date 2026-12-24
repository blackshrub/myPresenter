import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart' show NumberFormat;

import '../api/client.dart' show CoreError, Link;
import '../api/saved.dart' show sameSavedValue;
import '../api/pb/api.pb.dart' hide Align;
import '../design/icons.dart';
import '../design/layout.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../show/output_status.dart';
import '../settings/fields.dart';
import '../settings/setup.dart';
import '../editors/canvas.dart' show CanvasFrame;
import '../edit/lyrics.dart' show newId;
import '../editors/draw.dart' show listOf, mainText, rectOf, textAlignment;
import '../editors/stage_draw.dart' show StagePicture;
import '../show/air_pane.dart' show Monitor, TallyLabel, multiviewScreens;
import '../show/playlist_pane.dart' show Watch, MpActionMenu;
import '../show/keys.dart';
import '../show/previews.dart';
import '../state/show.dart' show Note, StatusNote;
import '../editors/drafts.dart';
import '../editors/layout.dart';
import '../editors/look_editor.dart';
import '../editors/stage_editor.dart';

/// The Screens workspace (Ctrl+4, docs/ui/ia.md, docs/ui/editors.md): a navigation pane with the
/// outputs, the looks and the stage layouts and how many slides use each; the outputs with their live
/// pictures, receivers and vMix tally; the look editor and the stage layout editor. Every change waits
/// for Apply (Ctrl+Enter), with Undo after it; during a service the page is locked until "Unlock
/// outputs" and locks again after Apply.
class ScreensScreen extends StatefulWidget {
  const ScreensScreen({super.key, required this.setup, required this.previews, this.outputDrafts, this.inspectAlpha, this.openLook = true, this.preset, this.onPresetCreated, this.example, this.samplePlaylist, this.onBack, this.backLabel, this.health});
  final String? backLabel, inspectAlpha;

  /// What the outputs really send, for the page of the outputs.
  final ValueListenable<HealthReport?>? health;
  final Drafts? outputDrafts;
  final SetupController setup;
  final Previews previews;

  /// Edit → Display presets (layout v2): this preset's three screens side by side over the look and
  /// stage layout editors, without the navigation pane (Edit's rail lists the presets).
  final String? preset;
  final ValueChanged<String>? onPresetCreated;
  final PresetExample? example;
  final String? samplePlaylist;
  final VoidCallback? onBack;

  /// Opens on the look on air (the editors); false opens on the outputs.
  final bool openLook;

  @override
  State<ScreensScreen> createState() => ScreensScreenState();
}

class ScreensScreenState extends State<ScreensScreen> {
  var _unlocked = false;
  late final Drafts _drafts = widget.outputDrafts ?? Drafts(widget.setup, presetEditor: _modern);
  bool get _outputsOnly => widget.outputDrafts != null && setup.core.protocolMinor >= 14;
  bool get _waiting => _modern ? setup.looks.value == null : _outputsOnly && setup.info.value == null;
  bool _retrying = false;
  (String, String?) _at = ('outputs', null); // ('outputs' | 'look' | 'stage', id)
  var _navigated = false; // the operator chose a page: the look on air no longer opens by itself
  String? get _selectedOutput => _drafts.selectedOutput;
  final _editingOutput = <String, bool>{};
  int _fieldRevision = 0;
  set _selectedOutput(String? value) {
    if (_drafts.selectedOutput != value) _editingOutput.clear();
    _drafts.selectedOutput = value;
  }

  void _outputInput(String field, bool changed, bool valid) {
    if (!mounted || _editingOutput[field] == (changed ? valid : null)) return;
    setState(() {
      if (changed) {
        _editingOutput[field] = valid;
      } else {
        _editingOutput.remove(field);
      }
    });
  }

  void _discardOutputs() {
    setState(() {
      _editingOutput.clear();
      _fieldRevision++;
    });
    if (_drafts.hasChanges) _drafts.discard();
  }

  late String? _presetScreen = widget.example?.screen;
  int? _restoredPage;

  void _rememberDraft() {
    final recovery = setup.show.recovery;
    if (!_modern || recovery == null || _conflict) return;
    final base = _drafts.appliedLooks.where((l) => l.id == _at.$2).firstOrNull ??
        _drafts.appliedLooks.where((l) => l.name == widget.preset).firstOrNull;
    if (base == null) return;
    recovery.set('preset', {
      ..._drafts.recoveryData(base),
      'name': base.name, 'screen': _presetScreen, 'page': _restoredPage,
    });
  }
  final _nameController = TextEditingController();
  final _nameFocus = FocusNode();
  var _confirmLeave = false;
  var _conflict = false;
  String? _notice, _switchTo;
  bool get _modern => widget.preset != null && setup.core.protocolMinor >= 23;
  PresetExample? _retainedExample;
  PresetExample? get _example => _retainedExample != null && _retainedExample?.name == widget.preset
      ? _retainedExample : widget.example?.name == widget.preset ? widget.example : null;

  void _keepExample(String name) {
    _retainedExample = _look.currentState?.exampleFor(name);
    if (_retainedExample != null) _presetScreen = _retainedExample!.screen;
  }
  late var _comparePresetScreens = widget.preset != null && setup.core.protocolMinor >= 14;
  var _presetDetails = false;
  var _applyingHere = false;
  bool get _applying => _applyingHere || _drafts.savingOutputs;
  set _applying(bool value) => _applyingHere = value;
  var _renaming = false;
  var _creatingPreset = false;
  var _showDefaults = false;
  var _showStageDefaults = false;
  final _outputList = ScrollController();
  final _root = FocusNode(debugLabel: 'screens');
  final _look = GlobalKey<LookEditorState>();

  SetupController get setup => widget.setup;
  late final String? _session;
  bool get _current => mounted && _session == setup.show.librarySession.value;
  List<OutputScreen> get _baseScreens => setup.core.protocolMinor >= 14 && setup.settings.screens.isNotEmpty
    ? setup.settings.screens : setup.info.value?.screensInUse ?? const [];
  List<OutputScreen> get _shownScreens => _drafts.screens ?? _baseScreens;
  // Keep imported routes in saved settings, including when another screen changes.
  List<OutputScreen> get _selectableScreens => _shownScreens.where((o) => o.name != 'BG Only').toList();
  bool get _onAir => serviceOn(setup.show.air.value);
  bool get _locked => _onAir && !_unlocked;

  // A remembered layout on an unsent output does not make that layout live.
  Set<String> get _liveStages => {
    if (_onAir)
      for (final o in setup.info.value?.screensInUse ?? const <OutputScreen>[])
        if (o.stage && o.output != 'none') ?setup.show.air.value.stage[o.id],
  };

  String _serviceEffect(S s) {
    if (_showDefaults) return s.scrDefaultsLive;
    final (kind, id) = _at;
    final look = kind == 'look' && id != null ? _drafts.appliedLook(id) : null;
    if (_modern) {
      if (look == null) return setup.presetsUnavailable.value ? s.layoutPresetsFailed : s.layoutLoadingPresets;
      final live = look.name == setup.show.air.value.look || _liveStages.contains(look.name);
      return live ? s.scrPresetLive : s.scrPresetLater;
    }
    // Legacy Apply commits drafts on other pages too.
    if (_drafts.looks.keys.any((key) => _at != ('look', key)) ||
        _drafts.stages.keys.any((key) => _at != ('stage', key)) ||
        _drafts.lookRenames.isNotEmpty || _drafts.stageRenames.isNotEmpty ||
        kind != 'outputs' && (_drafts.screens != null || _drafts.rate != null)) {
      return s.scrLayoutLive;
    }
    if (look != null) {
      return look.name == setup.show.air.value.look ? s.edOnAirApply : s.edNotOnAir(look.name);
    }
    final stage = kind == 'stage' && id != null ? _drafts.appliedStage(id) : null;
    if (stage != null) return _liveStages.contains(stage.name) ? s.edOnStageApply : s.edStageNotOn;
    return _locked ? s.scrLocked : s.edUnlocked;
  }

  @override
  void initState() {
    super.initState();
    _session = setup.show.librarySession.value;
    if (widget.inspectAlpha != null) _selectedOutput = widget.inspectAlpha;
    // Output routing uses the confirmed setup and the snapshot's stage names.
    // Only the layout editors need a scan of the library.
    if (!_outputsOnly) {
      setup.looks.addListener(_syncLook);
      setup.loadLooks().then((_) => _syncLook());
      setup.loadUsage();
    }
    if (_modern && setup.show.recovery != null) {
      _drafts.addListener(_rememberDraft);
      _drafts.rememberPage = (screen, page) {
        _presetScreen = screen;
        _restoredPage = page;
        _rememberDraft();
      };
    }
    setup.info.addListener(_pictures);
    setup.show.air.addListener(_serviceChanged);
    _pictures();
  }

  void _syncLook() {
    if (!_current || !widget.openLook || setup.looks.value == null) return;
    // Restoring a library can replace a preset while this page stays open.
    // A matching name can locate it, but cannot validate a pending edit.
    if (_modern && _at.$1 == 'look' && (_at.$2 == null || _drafts.appliedLook(_at.$2!) == null)) {
      if (_drafts.hasChanges) {
        setState(() {
          _conflict = true;
          _notice = S.of(context).outputPresetConflict;
        });
      } else {
        final replacement = _drafts.appliedLooks.where((l) => l.name == widget.preset).firstOrNull;
        _selectPreset(replacement?.id);
      }
      return;
    }
    // A retry may deliver the first usable list. Preserve any navigation
    // the operator made while waiting.
    if (_navigated || _at.$1 != 'outputs') return;
    final onAir = widget.preset ?? openLookInScreens.value ?? setup.show.air.value.look;
    openLookInScreens.value = null;
    final l = _drafts.appliedLooks.where((l) => l.name == onAir).firstOrNull ?? _drafts.appliedLooks.firstOrNull;
    if (l == null) return;
    final saved = setup.show.recovery?.read('preset');
    if (_modern && saved != null && saved['name'] == l.name) {
      if (_drafts.recover(l, saved)) {
        if (setup.show.lib.value.screens.any((s) => s.id == saved['screen'])) _presetScreen = saved['screen'];
        if (saved['page'] case int page) _restoredPage = page;
      } else {
        _notice = S.of(context).draftUnavailable;
      }
    }
    setState(() => _at = ('look', l.id));
  }

  void _serviceChanged() {
    if (!_onAir) _unlocked = false;
  }

  @override
  void dispose() {
    setup.show.air.removeListener(_serviceChanged);
    setup.looks.removeListener(_syncLook);
    setup.info.removeListener(_pictures);
    widget.previews.only.value = null; // the Show monitors come back
    _nameController.dispose();
    _nameFocus.dispose();
    _drafts.removeListener(_rememberDraft);
    if (widget.outputDrafts == null) _drafts.dispose();
    _root.dispose();
    _outputList.dispose();
    super.dispose();
  }

  /// A small live picture of every output, drawn by the core into shared memory (Windows app only).
  void _pictures() {
    if (setup.core.protocolMinor >= 14) {
      widget.previews.only.value = const [];
      return;
    }
    widget.previews.only.value = [
      for (final o in _baseScreens.where((o) => o.output != 'none'))
        (o.id, PreviewRequest(screenId: o.id, width: 192, height: 108, maxFps: 10)),
    ];
  }

  // A dropped reply can arrive after both layouts were committed together.
  // Read both by ID from the booth. A cached look cannot confirm the stage.
  Future<void> _savePreset(EditDisplayPreset edit) async {
    final controller = setup;
    try {
      await controller.core.request(Request(editDisplayPreset: edit));
    } on CoreError catch (error) {
      if (!await controller.show.boothReconnected(error) || !_current) rethrow;
      final result = await controller.core.request(Request(getLooks: GetLooks()));
      final preset = edit.preset;
      final look = result.looks.looks.where((l) => l.id == preset.look.id).firstOrNull;
      if (look == null || !sameSavedValue(preset.look, look)) rethrow;
      if (preset.hasStage()) {
        final stage = result.looks.stageLayouts.where((l) => l.id == preset.stage.id).firstOrNull;
        if (stage == null || !sameSavedValue(preset.stage, stage)) rethrow;
      }
    }
  }

  // The booth creates IDs for a copy. On a lost reply a matching name alone
  // is not enough. Check both designs, including the stage paired by name.
  // A rename, on the other hand, must keep the original IDs.
  Future<String> _storePresetName(LookInfo source, String name, {required bool copy}) async {
    final controller = setup;
    final stage = _drafts.appliedStages.where((s) => s.name == source.name).firstOrNull;
    try {
      final reply = await controller.core.request(copy
          ? Request(duplicateDisplayPreset: DuplicateDisplayPreset(sourceId: source.id, name: name))
          : Request(renameDisplayPreset: RenameDisplayPreset(from: source.name, to: name)));
      return copy ? reply.done.id : source.id;
    } on CoreError catch (error) {
      if (!await controller.show.boothReconnected(error) || !_current) rethrow;
      final stored = (await controller.core.request(Request(getLooks: GetLooks()))).looks;
      bool matchesId(String before, String after) => after.isNotEmpty && (copy ? after != before : after == before);
      final found = stored.looks.where((l) => l.name == name && !l.archived).singleOrNull;
      if (found == null || !matchesId(source.id, found.id)) rethrow;
      if (copy) {
        final expected = source.deepCopy()
          ..id = found.id
          ..name = name;
        if (!sameSavedValue(expected, found)) rethrow;
      }
      final paired = stored.stageLayouts.where((s) => s.name == name).singleOrNull;
      if (stage != null) {
        if (paired == null || !matchesId(stage.id, paired.id)) rethrow;
        if (copy) {
          final expected = stage.deepCopy()
            ..id = paired.id
            ..name = name;
          if (!sameSavedValue(expected, paired)) rethrow;
        }
      } else if (paired != null) {
        rethrow;
      }
      return found.id;
    }
  }

  Future<void> _apply(S s) async {
    if (_waiting || _locked || _applying) return;
    if (_modern || setup.core.protocolMinor >= 14 && _at.$1 == 'outputs') {
      _root.requestFocus();
      // A name or size field commits on blur. Include the field still being edited in this Apply.
      FocusManager.instance.applyFocusChangesIfNeeded();
    }
    if (!_drafts.hasChanges || _confirmLeave || _conflict || _editingOutput.containsValue(false)) return;
    if (_outputsOnly) {
      final controller = setup;
      final session = controller.show.librarySession.value;
      final ok = await _drafts.saveOutputs(_baseScreens, ifLive: _unlocked ? null : s.scrLocked);
      if (session != controller.show.librarySession.value) return;
      if (ok) {
        if (mounted) setState(() => _unlocked = false);
        final undo = mounted && !_locked;
        controller.show.say(StatusNote(Note.editor, arg: s.scrOutputApplied, undo: undo, onUndo: !undo ? null : () async {
          if (mounted && _drafts.restoringSaved) await _undo(s);
        }));
      } else {
        controller.show.say(StatusNote(Note.editor, arg: s.setNotSaved(controller.error.value ?? '')));
      }
      return;
    }
    setState(() => _applying = true);
    // what is on air only counts while something is (a look stays chosen after F1)
    final on = serviceOn(setup.show.air.value);
    final airLook = on ? setup.show.air.value.look : null;
    final airStages = _liveStages;
    final stageEdit = _drafts.stages.isNotEmpty;
    final names = <String>[];
    var onAir = false;
    if (!_modern) _drafts.remember(apply: true);
    try {
      if (_modern && (_drafts.looks.isNotEmpty || _drafts.stages.isNotEmpty)) {
        final edit = _drafts.presetChange;
        if (edit == null || edit.preset.look.id != _at.$2 || edit.preset.hasStage() != _drafts.stages.isNotEmpty) {
          throw CoreError(ErrorCode.ERROR_CODE_STALE_REVISION, s.outputPresetConflict);
        }
        await _savePreset(edit);
        if (!_current) return;
        final name = edit.preset.look.name;
        names.add(presetLabel(s, name));
        onAir = name == airLook || edit.preset.hasStage() && airStages.contains(name);
      }
      if (!_modern) {
        for (final l in _drafts.looks.values) {
          await setup.core.request(Request(editLook: EditLook(look: l)));
          if (!_current) return;
          names.add(l.name);
          onAir |= l.name == airLook;
        }
        for (final l in _drafts.stages.values) {
          await setup.core.request(Request(editStageLayout: EditStageLayout(layout: l)));
          if (!_current) return;
          names.add(l.name);
          onAir |= airStages.contains(l.name);
        }
      }
      for (final MapEntry(key: id, value: to) in _drafts.lookRenames.entries) {
        final source = _drafts.appliedLook(id);
        if (_modern) {
          if (source == null) throw CoreError(ErrorCode.ERROR_CODE_STALE_REVISION, s.outputPresetConflict);
          await _storePresetName(source, to, copy: false);
        } else if (source != null) {
          await setup.core.request(Request(renameLook: RenameLook(from: source.name, to: to)));
        }
        if (!_current) return;
        names.add(to);
      }
      for (final MapEntry(key: from, value: to) in _drafts.stageRenames.entries) {
        await setup.core.request(Request(renameStageLayout: RenameStageLayout(from: from, to: to)));
        if (!_current) return;
        names.add(to);
      }
      if (_drafts.screens != null || _drafts.rate != null) {
        final saved = await _drafts.writeOutputs(ifLive: _unlocked ? null : s.scrLocked);
        if (!_current) return;
        if (!saved) {
          throw CoreError(ErrorCode.ERROR_CODE_REJECTED, setup.error.value ?? '');
        }
        names.add(s.scrOutputs);
      }
      await setup.loadLooks();
      if (!_current) return;
      _drafts.applied();
      _look.currentState?.closeComparison();
      _notice = null;
      if (_modern && _at.$2 != null) {
        final name = _drafts.appliedLook(_at.$2!)?.name;
        if (name != null && widget.preset != name) {
          _keepExample(name);
          widget.onPresetCreated?.call(name);
        }
      }
      _unlocked = false; // locked again during a service
      final what = {...names}.join(', ');
      final result = !_modern && names.length > 1 ? s.editSongSaved(what)
          : onAir ? s.edAppliedOnAir(what)
          : _modern ? s.outputSaved(what)
          : stageEdit ? s.edStageSaved(what) : s.edAppliedLater(what);
      final id = _at;
      final canUndo = _drafts.canUndo && !_locked;
      setup.show.say(StatusNote(Note.editor,
        arg: result,
        undo: canUndo, onUndo: !canUndo ? null : () async {
          if (mounted && id == _at && !_locked && !_applying && (!_modern || _drafts.restoringSaved)) await _undo(s);
        }));
      setup.loadUsage(); // renames and edits change what the counts name
    } on CoreError catch (e) {
      if (!_current) return;
      await setup.loadLooks();
      if (!_current) return;
      _conflict = _modern && e.code == ErrorCode.ERROR_CODE_STALE_REVISION;
      final message = _conflict ? s.outputPresetConflict
          : _modern && e.code == ErrorCode.ERROR_CODE_CORE_UNAVAILABLE ? s.outputUnconfirmed : s.setNotSaved(e.message);
      if (_modern) _notice = message;
      setup.show.say(StatusNote(Note.editor, arg: message));
    } finally {
      if (mounted) setState(() => _applying = false);
    }
  }

  Future<void> _undo(S s) async {
    if (_locked || _applying || _confirmLeave || _conflict) return;
    final restored = _drafts.restoringSaved;
    final names = [for (final l in _drafts.appliedLooks) l.name].join(', ');
    final apply = await _drafts.undo();
    if (apply == null) return;
    setup.show.say(StatusNote(Note.editor, arg: restored ? (_outputsOnly ? s.scrRestore : s.outputRestoredDraft) : apply ? s.edApplyUndone(names) : s.edEditUndone));
  }

  KeyEventResult _key(KeyEvent e, S s) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final k = HardwareKeyboard.instance;
    final typing = FocusManager.instance.primaryFocus?.context?.findAncestorStateOfType<EditableTextState>() != null;
    if (_modern && e.logicalKey == LogicalKeyboardKey.escape && (!typing || _renaming || _creatingPreset)) {
      if (_confirmLeave || _look.currentState?.closeComparison() != true) back();
      return KeyEventResult.handled;
    }
    if (_waiting) return KeyEventResult.ignored;
    if (_showDefaults || (_modern || _outputsOnly) && (_locked || _applying || _confirmLeave || _renaming || _creatingPreset || _conflict)) return KeyEventResult.ignored;
    if (Keys.apply.accepts(e, k)) {
      _apply(s);
      return KeyEventResult.handled;
    }
    if (typing) return KeyEventResult.ignored;
    if (Keys.undo.accepts(e, k)) {
      _undo(s);
      return KeyEventResult.handled;
    }
    if (Keys.redo.accepts(e, k)) {
      _drafts.redo();
      return KeyEventResult.handled;
    }
    if (_at.$1 == 'look' && Keys.compare.accepts(e, k)) {
      _look.currentState?.flipCompare();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final lc = LayoutClass.current(context);
    return Focus(
      focusNode: _root,
      autofocus: true,
      onKeyEvent: (_, e) => _key(e, s),
      child: ColoredBox(
        color: t.c.bgPanel,
        child: Watch([setup.info, setup.looks, setup.usage, setup.error, setup.presetsUnavailable,
          setup.core.link, setup.show.air, setup.show.outputs, setup.show.lib, widget.previews.textures, _drafts], (context) {
          final locked = _locked;
          final controlsLocked = locked || _applying || _confirmLeave || _creatingPreset || _renaming ||
              _conflict || _modern && _drafts.lookRenames.isNotEmpty;
          final pending = _drafts.pending + _editingOutput.length;
          final unlock = _showDefaults ? s.scrDefaultsUnlock : _modern ? s.scrPresetUnlock : s.scrUnlock;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.preset == null && (widget.openLook || setup.core.protocolMinor < 14)) ...[
                SizedBox(width: EdLayout.nav(lc), child: _nav(context)),
                Container(width: 1, color: t.c.stroke),
              ],
              Expanded(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(EdLayout.pad, MpSpace.s3, EdLayout.pad,
                    _outputsOnly || _modern && MediaQuery.sizeOf(context).width >= 900 ? MpSpace.s2 : 0),
                  // Keep Apply beside the inspector even on a wide booth monitor.
                  child: Align(alignment: Alignment.topCenter, child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: _outputsOnly ? 1040 : double.infinity),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      if (_modern) _presetHead(context) else Row(
                        children: [
                          Expanded(child: _outputsOnly && !_waiting
                            ? _outputActions(context, controlsLocked, heading: true)
                            : _showDefaults
                              ? Text(s.presetDefaults, style: t.title, maxLines: 2, overflow: TextOverflow.ellipsis)
                              : _title(context, locked)),
                          if (_outputsOnly) ...[
                            if (pending > 0) ...[
                              MpButton(tooltip: s.discardEditsTip, label: s.setDiscard, kind: ButtonKind.quiet,
                                destructive: true, onPressed: _applying ? null : _discardOutputs),
                              const SizedBox(width: MpSpace.s2),
                            ],
                            MpButton(icon: MpIcons.undo, tooltip: s.undoTip, kind: ButtonKind.ghost,
                              onPressed: locked || _applying || !_drafts.canUndo ? null : () => _undo(s)),
                            MpButton(icon: MpIcons.redo, tooltip: s.redoTip, kind: ButtonKind.ghost,
                              onPressed: locked || _applying || !_drafts.canRedo ? null : _drafts.redo),
                          ] else if (pending > 0) ...[
                            Text(s.scrPending(pending), style: t.body),
                            const SizedBox(width: MpSpace.s2),
                            MpButton(tooltip: _drafts.presetEditor ? s.discardPresetEditsTip : s.discardEditsTip,
                              label: s.setDiscard, kind: ButtonKind.quiet, destructive: true, onPressed: _applying ? null : _drafts.discard),
                          ],
                          const SizedBox(width: MpSpace.s1),
                          MpButton(
                            label: s.setApply,
                            strong: true,
                            kind: _outputsOnly || pending > 0 ? ButtonKind.primary : ButtonKind.standard,
                            busy: _applying,
                            keys: keyName(Keys.apply), tooltip: s.applyTip,
                            onPressed: pending == 0 || _applying || locked || _editingOutput.containsValue(false) ? null : () => _apply(s),
                          ),
                        ],
                      ),
                      if (_onAir) ...[
                        const SizedBox(height: MpSpace.s2),
                        LockBanner(text: _serviceEffect(s), unlock: unlock,
                          onUnlock: () => setState(() => _unlocked = true),
                          onLock: locked ? null : () => setState(() => _unlocked = false)),
                      ],
                      const SizedBox(height: EdLayout.gap),
                      if (!_modern && widget.preset != null && setup.core.protocolMinor >= 14)
                        Align(alignment: Alignment.centerLeft, child: MpButton(
                          tooltip: _showDefaults ? s.presetBackTip : s.presetDefaultsTip,
                          label: _showDefaults ? s.presetBack : s.presetDefaults,
                          icon: _showDefaults ? MpIcons.arrowLeft : MpIcons.list, kind: ButtonKind.quiet,
                          onPressed: () => _openDefaults(!_showDefaults))),
                      if (_showDefaults)
                        Expanded(child: _defaults(context, locked || _applying))
                      else if (widget.preset != null && setup.core.protocolMinor < 23) ...[_triptych(context, locked || _applying), const SizedBox(height: EdLayout.gap)]
                      else if (widget.preset != null && _at.$1 == 'stage')
                        Align(alignment: Alignment.centerLeft, child: MpButton(
                          tooltip: s.presetBackTip,
                          label: s.presetBack, icon: MpIcons.arrowLeft, kind: ButtonKind.quiet, onPressed: () {
                            final look = _drafts.appliedLooks.where((l) => l.name == widget.preset).firstOrNull;
                            if (look != null) setState(() => _at = ('look', look.id));
                          })),
                      if (!_showDefaults && (setup.core.protocolMinor >= 23 || widget.preset == null || _presetDetails || _at.$1 != 'look'))
                        Expanded(child: _body(context, controlsLocked)),
                    ]))),
                ),
              ),
            ],
          );
        }),
      ),
    );
  }

  void back() {
    if (_applying) return;
    if (_creatingPreset || _renaming) {
      _endName();
    } else if (_showDefaults) {
      _openDefaults(false);
    } else if (_drafts.hasChanges) {
      setState(() { _confirmLeave = !_confirmLeave; _switchTo = null; });
    } else {
      widget.onBack?.call();
    }
  }

  void _selectPreset(String? id) {
    final look = id == null ? null : _drafts.appliedLook(id);
    if (id != null && look == null) return;
    if (_drafts.hasChanges) {
      setState(() { _confirmLeave = true; _switchTo = id; });
      return;
    }
    _drafts.resetHistory();
    setState(() {
      _conflict = false;
      _at = ('look', id);
      _navigated = true;
      _unlocked = false;
      _renaming = false;
      _creatingPreset = false;
      _confirmLeave = false;
      _switchTo = null;
      _showDefaults = false;
      _presetScreen = null;
      _restoredPage = null;
      _retainedExample = null;
      _notice = null;
    });
    if (look != null) widget.onPresetCreated?.call(look.name);
  }

  void _endName() {
    setState(() { _creatingPreset = false; _renaming = false; _notice = null; });
    _root.requestFocus();
  }

  void _namePreset(LookInfo look, bool copy) {
    if (_locked || _applying || setup.show.remoteReadOnly) return;
    _nameController.text = copy ? '' : presetLabel(S.of(context), _drafts.lookName(look));
    _nameController.selection = TextSelection(baseOffset: 0, extentOffset: _nameController.text.length);
    setState(() { _creatingPreset = copy; _renaming = !copy; _notice = null; });
    _nameFocus.requestFocus();
  }

  Future<void> _acceptName(LookInfo look, S s) async {
    if (_locked || _applying || setup.show.remoteReadOnly) return;
    final next = _nameController.text.trim();
    if (!_creatingPreset && next == presetLabel(s, _drafts.lookName(look))) {
      _endName();
      return;
    }
    // An imported name and its translated label can appear identical in
    // the picker. Check both operator languages, including after a switch.
    final languages = S.supportedLocales.map(lookupS).toList();
    Iterable<String> labels(String name) => [
      name.toLowerCase(),
      for (final lang in languages) presetLabel(lang, name).toLowerCase(),
    ];
    final taken = {
      for (final l in _drafts.appliedLooks) if (_creatingPreset || l.id != look.id) ...labels(l.name),
      for (final l in _drafts.appliedStages) if (_creatingPreset || l.name != look.name) ...labels(l.name),
    };
    final duplicate = legacyBroadcastPreset(next) || labels(next).any(taken.contains);
    if (next.isEmpty || next.runes.length > 64 || duplicate) {
      setState(() => _notice = duplicate ? s.scrNameTaken(next) : s.layoutNameLimit);
      _nameFocus.requestFocus();
      return;
    }
    if (_creatingPreset) {
      await _duplicatePreset(look, next);
      if (mounted && !_creatingPreset) _root.requestFocus();
    } else {
      if (next != _drafts.lookName(look)) _drafts.renameLook(look, next);
      _endName();
      if (_modern && _drafts.lookRenames.isNotEmpty) await _apply(s);
    }
  }

  Widget _presetHead(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final id = _at.$2;
    final base = id == null ? null : _drafts.appliedLook(id);
    final name = base == null ? '' : presetLabel(s, _drafts.lookName(base));
    final pending = _drafts.hasChanges;
    final locked = _locked || _applying || _confirmLeave || _conflict;
    final naming = base != null && (_creatingPreset || _renaming);
    final choices = [
      for (final l in _drafts.appliedLooks)
        if (l.id == id || !l.archived && !legacyBroadcastPreset(l.name))
          (l.id, presetLabel(s, _drafts.lookName(l))),
    ];
    final scope = base == null ? s.layoutPresetIntro : s.layoutScope(name);
    final backLabel = _showDefaults ? s.presetBack : widget.backLabel ?? (widget.example != null ? s.layoutBack : s.backToEdit);
    return LayoutBuilder(builder: (context, c) {
      final small = c.maxWidth < 1000 * t.textScale;
      if (naming) {
        final title = _creatingPreset ? s.layoutPresetCopy : s.layoutEditName;
        final label = _creatingPreset ? s.layoutPresetDuplicateName : s.layoutPresetName;
        final compact = c.maxWidth < 760 * t.textScale;
        final heading = Semantics(header: true, child: Text('$title “$name”',
          style: t.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis));
        return Align(alignment: Alignment.centerLeft, child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 880 * t.textScale),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (compact) ...[heading, const SizedBox(height: MpSpace.s1)],
            Row(children: [
              if (!compact) ...[
                ConstrainedBox(constraints: BoxConstraints(maxWidth: 274 * t.textScale), child: heading),
                const SizedBox(width: MpSpace.s2),
              ],
              Expanded(child: MpTextField(controller: _nameController, focusNode: _nameFocus,
                name: label, hint: label, readOnly: _applying, onEscape: back,
                onChanged: (_) { if (_notice != null) setState(() => _notice = null); },
                onSubmitted: (_) => _acceptName(base, s))),
              const SizedBox(width: MpSpace.s2),
              MpButton(tooltip: s.cancelTip, label: s.editCancel, kind: ButtonKind.quiet, onPressed: _applying ? null : _endName),
              const SizedBox(width: MpSpace.s1),
              MpButton(tooltip: _creatingPreset ? s.createCopyTip : s.renamePresetTip, label: _creatingPreset ? s.layoutPresetDuplicate : s.scrRename,
                kind: ButtonKind.primary, busy: _applying,
                onPressed: locked || setup.show.remoteReadOnly ? null : () => _acceptName(base, s)),
            ]),
            if (_notice case final notice?)
              Padding(padding: const EdgeInsets.only(top: MpSpace.s1), child: Semantics(liveRegion: true,
                child: Text(notice, style: t.body.copyWith(color: t.c.warn)))),
          ]),
        ));
      }
      final inline = c.maxWidth >= 1100 * t.textScale && !_confirmLeave;
      final backToCard = MpButton(tooltip: s.backAskTip(backLabel), icon: MpIcons.arrowLeft, label: backLabel,
        kind: ButtonKind.quiet, onPressed: _applying ? null : back);
      if (_waiting && !_confirmLeave) return Align(alignment: Alignment.centerLeft, child: backToCard);
      final saving = Row(mainAxisSize: MainAxisSize.min, children: [
        MpButton(icon: MpIcons.undo, tooltip: _drafts.restoringSaved ? s.outputRestoreSaved : s.undo, kind: ButtonKind.ghost,
            onPressed: locked || !_drafts.canUndo ? null : () => _undo(s)),
        MpButton(icon: MpIcons.redo, tooltip: s.redoTip, kind: ButtonKind.ghost,
            onPressed: locked || !_drafts.canRedo ? null : _drafts.redo),
        const SizedBox(width: MpSpace.s2),
        MpButton(icon: MpIcons.check, label: s.layoutPresetApply, kind: ButtonKind.primary,
            busy: _applying, keys: keyName(Keys.apply), tooltip: s.savePresetTip,
            onPressed: !pending || locked ? null : () => _apply(s)),
      ]);
      final chooser = Row(children: [
        if (!small) ...[
          Semantics(header: true, child: Text(s.displayPreset, style: t.label)),
          const SizedBox(width: MpSpace.s1),
        ],
        Flexible(child: ConstrainedBox(constraints: BoxConstraints(maxWidth: t.textScale * 268),
          child: ChoiceMenu<String>(label: s.displayPreset, selected: id, values: choices,
            onSelect: _applying || _confirmLeave ? null : (v) { if (v != id) _selectPreset(v); }))),
        const SizedBox(width: MpSpace.s1),
        if (base != null && !setup.show.remoteReadOnly) MpActionMenu(
          icon: MpIcons.more, label: s.layoutOptions, items: (close) => [
            MpButton(label: s.layoutPresetCopy, semanticLabel: s.layoutPresetCopy, icon: MpIcons.plus, expand: true, kind: ButtonKind.ghost,
              tooltip: _locked ? s.scrPresetUnlock : pending ? s.layoutSwitch : null,
              onPressed: locked || pending ? null : () { close(); _namePreset(base, true); }),
            MpButton(label: s.layoutEditName, semanticLabel: s.layoutEditName, icon: MpIcons.pencil, expand: true, kind: ButtonKind.ghost,
              tooltip: _locked ? s.scrPresetUnlock : pending ? s.layoutSwitch : null,
              onPressed: locked || pending ? null : () { close(); _namePreset(base, false); }),
            if (setup.core.protocolMinor >= 44)
              MpButton(label: s.layoutPrevious, semanticLabel: s.layoutPrevious, icon: MpIcons.clock, expand: true, kind: ButtonKind.ghost,
                tooltip: pending ? s.saveFirstTip(s.layoutPrevious) : s.previousVersionsTip,
                onPressed: _applying || pending || _confirmLeave ? null : () {
                  close();
                  _look.currentState?.previousVersions();
                }),
            if (setup.info.value != null)
              MpButton(label: s.presetDefaults, semanticLabel: s.presetDefaults, icon: MpIcons.list, expand: true, kind: ButtonKind.ghost,
                tooltip: pending ? s.saveFirstTip(s.presetDefaults) : s.presetDefaultsTip,
                onPressed: _applying || pending || _confirmLeave ? null : () { close(); _openDefaults(true); }),
            if (pending)
              MpButton(tooltip: s.discardPresetTip, label: s.segDiscard, destructive: true, icon: MpIcons.reset, expand: true, kind: ButtonKind.ghost,
                onPressed: locked ? null : () { close(); _drafts.discard(); setState(() => _notice = null); }),
          ],
        ),
      ]);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_showDefaults)
          Row(children: [backToCard, const SizedBox(width: MpSpace.s3),
            Expanded(child: Text(s.presetDefaults, style: t.title, maxLines: 2, overflow: TextOverflow.ellipsis))])
        else ...[
          Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            backToCard, const SizedBox(width: MpSpace.s3),
            if (inline) ...[
              SizedBox(width: 408 * t.textScale, child: chooser),
              Expanded(child: Text(scope, style: t.caption.copyWith(color: t.c.text2), maxLines: 3, overflow: TextOverflow.ellipsis)),
            ] else Expanded(child: chooser),
            if (!small) ...[const SizedBox(width: MpSpace.s2), saving],
          ]),
          if (!inline) const SizedBox(height: MpSpace.s1),
          if (_confirmLeave)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: MpSpace.s2, vertical: MpSpace.s1),
              decoration: BoxDecoration(
                color: t.highContrast ? t.c.bgRaised : Color.alphaBlend(t.c.warn.withValues(alpha: 0.09), t.c.bgRaised),
                border: Border.all(color: t.highContrast ? t.c.stroke : Color.lerp(t.c.stroke, t.c.warn, 0.45)!),
                borderRadius: BorderRadius.circular(MpRadius.control),
              ),
              child: Wrap(spacing: MpSpace.s2, runSpacing: MpSpace.s1, crossAxisAlignment: WrapCrossAlignment.center, children: [
                MpIcon(MpIcons.warn, color: t.highContrast ? t.c.text1 : t.c.warn),
                Semantics(liveRegion: true, child: Text(s.layoutPresetDiscard, style: t.bodyStrong)),
                MpButton(tooltip: s.keepEditingTip, label: s.layoutKeep, autofocus: true, onPressed: () => setState(() => _confirmLeave = false)),
                MpButton(tooltip: s.discardLeaveTip, label: s.segDiscard, destructive: true, kind: ButtonKind.standard, onPressed: () {
                  final id = _switchTo;
                  _drafts.discard();
                  if (id == null) { widget.onBack?.call(); } else { _selectPreset(id); }
                }),
              ]),
            )
          else if (!inline)
            Row(children: [
              Expanded(child: Text(scope, style: t.caption, maxLines: 3, overflow: TextOverflow.ellipsis)),
              if (small) saving,
            ]),
          if (_notice case final notice?)
            Wrap(spacing: MpSpace.s2, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Semantics(liveRegion: true, child: Text(notice, style: t.body.copyWith(color: t.c.warn))),
              if (_conflict) MpButton(tooltip: s.loadLatestTip, label: s.outputLoadLatest, destructive: true, kind: ButtonKind.quiet, onPressed: () {
                _drafts.discard();
                setup.show.recovery?.set('preset', null);
                setState(() { _conflict = false; _notice = null; });
                setup.loadLooks().then((_) => _syncLook());
              }),
            ]),
        ],
      ]);
    });
  }


  Future<void> _duplicatePreset(LookInfo source, String name) async {
    if (_applying || _locked || setup.show.remoteReadOnly) return;
    final s = S.of(context);
    setState(() => _applying = true);
    try {
      final id = await _storePresetName(source, name, copy: true);
      if (!_current) return;
      await setup.loadLooks();
      if (!_current) return;
      _drafts.resetHistory();
      _keepExample(name.trim());
      setState(() {
        _unlocked = false;
        _creatingPreset = false;
        _notice = null;
        _at = ('look', id);
      });
      setup.show.say(StatusNote(Note.editor, arg: s.outputSaved(name.trim())));
      setup.loadUsage();
      widget.onPresetCreated?.call(name.trim());
    } on CoreError catch (e) {
      if (_current) {
        final message = e.code == ErrorCode.ERROR_CODE_CORE_UNAVAILABLE ? s.outputUnconfirmed : s.setNotSaved(e.message);
        _notice = message;
        setup.show.say(StatusNote(Note.editor, arg: message));
      }
    } finally {
      if (mounted) setState(() => _applying = false);
    }
  }

  // The preset editor stages changes. Defaults save immediately, so unlocking
  // either surface during a service must not unlock the other.
  void _openDefaults(bool value) => setState(() {
    _showDefaults = value;
    _unlocked = false;
  });

  Widget _defaults(BuildContext context, bool locked) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final looks = _drafts.appliedLooks.where((l) => !l.archived).toList();
    final info = setup.info.value;
    if (info == null) return const SizedBox.shrink();
    final rows = [
      (ContentKind.CONTENT_KIND_LYRICS, s.librarySongs),
      (ContentKind.CONTENT_KIND_SCRIPTURE, s.libraryReadings),
      (ContentKind.CONTENT_KIND_FULL_PICTURE, s.libraryMediaStandalone),
      (ContentKind.CONTENT_KIND_PRESENTATION, s.libraryDecks),
    ];
    final stageScreens = setup.show.lib.value.screens.where((screen) => screen.stage).toList();
    final autoOn = !info.settings.hasAuto() || info.settings.auto.on;
    Future<void> change(void Function(AutoSettings) edit) async {
      if (_applying || _locked) return;
      if (setup.info.value == null) return;
      setState(() => _applying = true);
      try {
        final ok = await setup.save((settings) {
          if (!settings.hasAuto()) settings.auto = AutoSettings(on: true);
          edit(settings.auto);
        }, ifLive: _unlocked ? null : s.scrLocked);
        if (ok) _unlocked = false;
      } finally {
        if (mounted) setState(() => _applying = false);
      }
    }
    Widget field(ContentKind kind, String label, {String screen = '', required List<String> names}) {
      final chosen = info.settings.auto.choices.where((r) => r.kind == kind && r.screenId == screen).firstOrNull?.name;
      final learned = info.autoLearned.where((r) => r.kind == kind && r.screenId == screen).firstOrNull?.name;
      final menu = ChoiceMenu<String>(
        label: label, selected: names.contains(chosen) ? chosen : '',
        values: [
          ('', learned == null ? s.setAutoNone : s.layoutDefaultName(presetLabel(s, learned))),
          for (final name in names)
            if (screen.isNotEmpty || !legacyBroadcastPreset(name) || name == chosen) (name, presetLabel(s, name)),
        ],
        onSelect: locked || !autoOn ? null : (name) => change((auto) {
          auto.choices.removeWhere((c) => c.kind == kind && c.screenId == screen);
          if (name.isNotEmpty) auto.choices.add(KindChoice(kind: kind, screenId: screen, name: name));
          if (screen.isEmpty && _drafts.appliedStages.any((stage) => stage.name == name)) {
            final ids = stageScreens.map((stage) => stage.id).toSet();
            auto.choices.removeWhere((c) => c.kind == kind && ids.contains(c.screenId));
            auto.choices.addAll(ids.map((id) => KindChoice(kind: kind, screenId: id, name: name)));
          }
        }),
      );
      return Padding(padding: const EdgeInsets.only(bottom: MpSpace.s2), child: LayoutBuilder(builder: (context, box) {
        final caption = Text(label, style: t.bodyStrong);
        return box.maxWidth < 410 * t.textScale
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [caption, menu])
          : Row(children: [SizedBox(width: 224 * t.textScale, child: caption), Expanded(child: menu)]);
      }));
    }

    return Align(alignment: Alignment.topLeft, child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: 720 * t.textScale),
      child: ListView(
        padding: const EdgeInsets.symmetric(vertical: MpSpace.s2),
        children: [
          Wrap(spacing: MpSpace.s3, crossAxisAlignment: WrapCrossAlignment.center, children: [
            ConstrainedBox(constraints: BoxConstraints(maxWidth: 224 * t.textScale + 40),
              child: MpSwitch(value: autoOn, label: s.presetAutoOn, labelLines: 2, minHeight: MpHeight.control,
                onChanged: locked ? null : (on) => change((auto) => auto.on = on))),
            if (!_onAir) Text(s.scrDefaultsSave, style: t.caption),
          ]),
          const SizedBox(height: MpSpace.s2),
          if (setup.error.value case final error?) MpBanner(text: error),
          MpReveal(visible: autoOn, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (kind, label) in rows) field(kind, label, names: looks.map((l) => l.name).toList()),
            if (stageScreens.isNotEmpty) ...[
              Wrap(spacing: MpSpace.s2, runSpacing: MpSpace.s1, crossAxisAlignment: WrapCrossAlignment.center, children: [
                MpButton(tooltip: s.stageDefaultsTip, expanded: _showStageDefaults, label: s.edStageLayout,
                  selected: _showStageDefaults, kind: ButtonKind.quiet,
                  onPressed: autoOn ? () => setState(() => _showStageDefaults = !_showStageDefaults) : null),
                Text(s.scrStageSyncHint, style: t.caption),
              ]),
              MpReveal(visible: _showStageDefaults, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final screen in stageScreens) ...[
                  const SizedBox(height: MpSpace.s2),
                  SectionLabel(screenLabel(s, screen.name)),
                  for (final (kind, label) in rows)
                    field(kind, label, screen: screen.id, names: _drafts.appliedStages.map((l) => l.name).toList()),
                ],
              ])),
            ],
          ])),
        ],
      ),
    ));
  }

  /// One screen's draft by default. Compare opens the three views without changing the selected
  /// output or the scope of the edit.
  Widget _triptych(BuildContext context, bool locked) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final c = setup.show;
    final lib = c.lib.value;
    final (program, broadcast, stageScreen) = multiviewScreens(lib);
    final look = _drafts.appliedLooks.where((l) => l.name == widget.preset).firstOrNull;
    final stage = _drafts.appliedStages.where((l) => l.name == widget.preset).firstOrNull;
    final draft = look == null ? null : _drafts.look(look.id);
    final usage = setup.usage.value?.looks.where((u) => u.name == widget.preset).firstOrNull;
    final lyric = look != null && (look.name == 'Lirik' || usage?.autoKind == ContentKind.CONTENT_KIND_LYRICS);
    // A song sample stays relevant while editing Lirik, even when a different kind is on air.
    Slide? sample = lyric ? c.doc(usage?.typical ?? '')?.order.where((x) => x.text.isNotEmpty).firstOrNull?.slide : null;
    final a = c.air.value;
    if (sample == null && a.presentationId.isNotEmpty && a.slide != null) {
      final o = c.orderOf(c.liveItem, a.presentationId);
      if (a.slide! < o.length) sample = o[a.slide!].slide;
    }
    sample ??= () {
      for (final it in c.playlist?.items ?? const <PlaylistItem>[]) {
        if (!it.hasPresentation() || c.doc(it.presentation.presentationId) == null) continue;
        final o = c.orderOf(null, it.presentation.presentationId);
        if (o.isNotEmpty) return o.first.slide;
      }
      return null;
    }();
    ScreenLookInfo row(ScreenInfo? x) => draft?.screens.where((r) => r.screenId == x?.id).firstOrNull ?? ScreenLookInfo(screenId: x?.id, foreground: true, background: true);
    final (kind, id) = _at;
    final selected = _presetScreen ?? program?.id;
    final selectedScreen = selected == program?.id ? program : (selected == broadcast?.id ? broadcast : null);
    void selectScreen(String screenId) => setState(() {
      _at = ('look', look!.id);
      _presetScreen = screenId;
      _renaming = false;
      _navigated = true;
    });
    Widget screen(String name, String meta, Widget picture, bool on, VoidCallback? tap) => Expanded(
      child: Pressable(
        onPressed: tap,
        selected: on,
        semanticLabel: name,
        builder: (context, st) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: t.height(24),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(child: Text(name, style: t.label.copyWith(color: t.c.text1), maxLines: 1, overflow: TextOverflow.ellipsis)),
                  Flexible(child: Text(meta, style: t.caption, maxLines: 1, overflow: TextOverflow.ellipsis)),
                ],
              ),
            ),
            // Keep keyboard focus separate from the selected output and its picture.
            FocusRing(show: st.focused, radius: 0, child: Container(
              decoration: BoxDecoration(
                border: Border.all(color: on ? t.c.selectStroke : t.c.stroke, width: on ? 2 : 1),
              ),
              child: AspectRatio(aspectRatio: 16 / 9, child: ClipRect(child: picture)),
            )),
          ],
        ),
      ),
    );
    Widget audienceShot(ScreenInfo x) {
      if (draft == null) return ColoredBox(color: t.c.bgMat);
      final style = row(x);
      final backing = x.id == program?.id && style.foreground && !style.background
          ? lib.screens.where((o) => !o.stage && o.id != broadcast?.id && row(o).background && !row(o).foreground).firstOrNull
          : null;
      final keyed = x.id == broadcast?.id && _baseScreens.any((o) => o.id == x.id && o.alpha);
      Widget preview([Rect? textRect]) => CanvasFrame(
        size: audience,
        child: ColoredBox(
          color: const Color(0xFF000000),
          child: Stack(children: [if (backing != null) ...screenLayers(draft, row(backing), sample), ...screenLayers(draft, style, sample, keyed: keyed, mainTextRect: textRect)]),
        ),
      );
      final main = mainText(style.template.elements);
      final canMove = !locked && lyric && kind == 'look' && id == look.id && selected == x.id && style.foreground && main >= 0;
      if (!canMove) return preview();
      final box = style.template.elements[main].text;
      final rect = rectOf(box.rect);
      if (rect.isEmpty) return preview();
      return _MoveLyric(
        key: ValueKey(x.id),
        rect: rect,
        alignment: textAlignment(box),
        preview: preview,
        onMove: (position) => _editPresetScreen(look, x.id, (r) {
          r.template.elements[main].text.rect
            ..clear()
            ..addAll(listOf(position));
        }),
      );
    }
    void selectStage() => setState(() {
      _at = ('stage', stage!.id);
      _renaming = false;
      _navigated = true;
    });
    Widget stageShot() => stage == null
        ? ColoredBox(color: t.c.bgMat)
        : StagePicture(layout: _drafts.stage(stage.id)!, sample: sample, thumb: true, boothSecond: setup.show.boothSecond);
    final active = selectedScreen ?? program ?? broadcast;
    final position = lyric && kind == 'look' && id == look.id && selectedScreen != null
        ? _lyricPosition(context, look, row(selectedScreen), selectedScreen.id == program?.id ? s.screenAudience : s.screenBroadcast, locked)
        : null;
    final details = kind == 'look' ? MpButton(
      tooltip: s.presetDetailsTip,
      label: s.presetDetails, icon: MpIcons.gear, kind: ButtonKind.quiet, selected: _presetDetails,
      onPressed: () => setState(() => _presetDetails = !_presetDetails),
    ) : null;
    final controls = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ?position,
      if (kind == 'look') ...[
        const SizedBox(height: MpSpace.s2),
        Text(s.presetScope, style: t.caption),
        const SizedBox(height: MpSpace.s2),
      ],
      ?details,
    ]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!_comparePresetScreens)
          Wrap(spacing: MpSpace.s1, runSpacing: MpSpace.s1, children: [
            if (program != null) MpButton(
              tooltip: s.screenAudienceTip,
              label: s.screenAudience, icon: MpIcons.monitor, kind: ButtonKind.quiet,
              semanticLabel: s.screenAudience,
              selected: kind != 'stage' && active == program,
              onPressed: look == null ? null : () => selectScreen(program.id),
            ),
            if (broadcast != null) MpButton(
              tooltip: s.screenBroadcastTip,
              label: s.screenBroadcast, icon: MpIcons.monitor, kind: ButtonKind.quiet,
              semanticLabel: s.screenBroadcast,
              selected: kind != 'stage' && active == broadcast,
              onPressed: look == null ? null : () => selectScreen(broadcast.id),
            ),
            MpButton(tooltip: s.screenStageTip, label: s.screenStage, icon: MpIcons.monitor, kind: ButtonKind.quiet, selected: kind == 'stage', onPressed: stage == null ? null : selectStage),
            MpButton(icon: MpIcons.layers, tooltip: s.compareScreensTip, kind: ButtonKind.quiet, onPressed: () => setState(() => _comparePresetScreens = true)),
          ]),
        if (_comparePresetScreens)
          Align(alignment: Alignment.centerRight, child: MpButton(
            icon: MpIcons.monitor, tooltip: s.oneScreenTip, kind: ButtonKind.quiet,
            onPressed: () => setState(() => _comparePresetScreens = false),
          )),
        if (!_comparePresetScreens) ...[
          const SizedBox(height: MpSpace.s1),
          LayoutBuilder(
            builder: (context, box) {
              final beside = box.maxWidth >= 480 * t.textScale;
              final maximum = (MediaQuery.sizeOf(context).height * (_presetDetails ? 0.47 : 0.70)).clamp(220.0, 720.0);
              final canvas = ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maximum),
                child: AspectRatio(aspectRatio: 16 / 9, child: ClipRect(child: kind == 'stage' || active == null ? stageShot() : audienceShot(active))),
              );
              return beside ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Flexible(flex: 3, child: canvas),
                const SizedBox(width: MpSpace.s3),
                Expanded(flex: 2, child: controls),
              ]) : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                canvas, const SizedBox(height: MpSpace.s1), controls,
              ]);
            },
          ),
        ] else
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (program != null) ...[
              screen(s.screenAudience, '', audienceShot(program), kind == 'look' && id == look?.id && selected == program.id,
                  look == null ? null : () => selectScreen(program.id)),
              const SizedBox(width: MpSpace.s3),
            ],
            if (broadcast != null) ...[
              screen(s.screenBroadcast, '', audienceShot(broadcast), kind == 'look' && id == look?.id && selected == broadcast.id,
                  look == null ? null : () => selectScreen(broadcast.id)),
              const SizedBox(width: MpSpace.s3),
            ],
            screen(
              s.screenStage,
              stage == null ? s.stageKeepsOwn : (stageScreen == null ? '' : screenLabel(s, stageScreen.name)),
              stageShot(),
              kind == 'stage',
              stage == null ? null : selectStage,
            ),
          ],
        ),
        if (_comparePresetScreens) ...[
          const SizedBox(height: MpSpace.s1),
          controls,
        ],
      ],
    );
  }

  void _editPresetScreen(LookInfo look, String id, void Function(ScreenLookInfo) change) =>
      _drafts.editLook(look, (draft) => change(draft.screens.firstWhere((r) => r.screenId == id)));

  Widget _lyricPosition(BuildContext context, LookInfo look, ScreenLookInfo row, String screen, bool locked) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final textIndex = mainText(row.template.elements);
    final position = textIndex < 0 ? null : LyricPosition.values.where((p) => p.matches(row.template.elements[textIndex].text)).firstOrNull;
    void edit(void Function(ScreenLookInfo) change) => _editPresetScreen(look, row.screenId, change);
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: MpSpace.s2,
      runSpacing: MpSpace.s1,
      children: [
        Text('${s.edLyricPosition} · $screen', style: t.label),
        if (!row.foreground)
          Text(s.edLyricsHidden, style: t.caption)
        else if (textIndex < 0)
          MpButton(
            tooltip: s.usePresetStyleTip,
            label: s.edUsePresetStyle,
            kind: ButtonKind.quiet,
            onPressed: locked ? null : () => edit((r) {
              r.template = oneStyle(look);
              r.band = Band(kind: BandKind.BAND_KIND_SOLID, color: [0, 0, 0, 0.85]);
              r.themed = true;
            }),
          )
        else ...[
          SizedBox(
            width: 224 * t.textScale,
            child: Segmented<LyricPosition>(
              values: [for (final p in LyricPosition.values) (p, p.label(s))],
              selected: position,
              onSelect: locked ? null : (p) {
                if (position != p) edit((r) => p.apply(r.template.elements[textIndex].text));
              },
            ),
          ),
          if (position == null) Text(s.edCustomPosition, style: t.caption),
          if (!locked && !rectOf(row.template.elements[textIndex].text.rect).isEmpty) Text(s.edDragLyrics, style: t.caption),
        ],
      ],
    );
  }

  Widget _title(BuildContext context, bool locked) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final (kind, id) = _at;
    final air = setup.show.air.value;
    final look = kind == 'look' && id != null ? _drafts.appliedLook(id) : null;
    final stage = kind == 'stage' && id != null ? _drafts.appliedStage(id) : null;
    if (look != null) {
      final l = look;
      final name = _drafts.lookName(l);
      final taken = _drafts.appliedLooks.where((x) => x.id != l.id).map(_drafts.lookName).toSet();
      return Row(
        children: [
          Text(widget.preset != null ? s.displayPreset : s.edLook, style: t.caption),
          const SizedBox(width: MpSpace.s1),
          if (_creatingPreset && !locked)
            Flexible(child: SizedBox(width: 250, child: CommitField(
              value: '', name: s.presetNewName, autofocus: true,
              check: (v) => v.trim().isEmpty ? s.presetNewName : taken.contains(v.trim()) ? s.scrNameTaken(v) : null,
              onCommit: (v) => _duplicatePreset(l, v),
            )))
          else if (_renaming && !locked)
            Flexible(child: SizedBox(
              width: 280,
              child: CommitField(
                value: name,
                name: s.scrNewName,
                autofocus: true,
                check: (v) => v.isEmpty ? s.scrNewName : (taken.contains(v) ? s.scrNameTaken(v) : null),
                onCommit: (v) => setState(() {
                  _renaming = false;
                  if (v != name) _drafts.renameLook(l, v);
                }),
              ),
            ))
          else ...[
            Flexible(child: Semantics(header: true, child: Text(
              setup.core.protocolMinor >= 14 ? presetLabel(s, name) : name, style: t.title, maxLines: 2, overflow: TextOverflow.ellipsis,
            ))),
            const SizedBox(width: MpSpace.s1),
            MpButton(tooltip: s.renameDraftTip, label: s.scrRename, icon: MpIcons.pencil, kind: ButtonKind.quiet, onPressed: locked ? null : () => setState(() => _renaming = true)),
            if (setup.core.protocolMinor >= 14 && widget.preset != null)
              MpButton(icon: MpIcons.plus, tooltip: s.addPresetTip, kind: ButtonKind.quiet,
                onPressed: locked || _applying ? null : () => setState(() => _creatingPreset = true)),
          ],
          if (serviceOn(air) && air.look == l.name) ...[const SizedBox(width: MpSpace.s1), Tag(s.live, kind: TagKind.live)],
        ],
      );
    }
    if (stage != null) {
      final l = stage;
      final name = _drafts.stageName(l);
      final taken = _drafts.appliedStages.where((x) => x.id != l.id).map(_drafts.stageName).toSet();
      return Row(
        children: [
          Text(s.edStageLayout, style: t.caption),
          const SizedBox(width: MpSpace.s1),
          if (_renaming && !locked)
            Flexible(child: SizedBox(
              width: 280,
              child: CommitField(
                value: name,
                name: s.scrNewName,
                autofocus: true,
                check: (v) => v.isEmpty ? s.scrNewName : (taken.contains(v) ? s.scrStageNameTaken(v) : null),
                onCommit: (v) => setState(() {
                  _renaming = false;
                  if (v != name) _drafts.renameStage(l.name, v);
                }),
              ),
            ))
          else ...[
            Flexible(child: Semantics(header: true, child: MpTooltip(message: name, onlyWhenClipped: true,
              child: Text(name, style: t.title, maxLines: 2, overflow: TextOverflow.ellipsis)))),
            const SizedBox(width: MpSpace.s1),
            MpButton(tooltip: s.renameDraftTip, label: s.scrRename, icon: MpIcons.pencil, kind: ButtonKind.quiet, onPressed: locked ? null : () => setState(() => _renaming = true)),
          ],
          if (_liveStages.contains(l.name)) ...[const SizedBox(width: MpSpace.s1), Tag(s.live, kind: TagKind.live)],
        ],
      );
    }
    return Semantics(header: true, child: Text(s.scrOutputs, style: t.title));
  }

  Widget _body(BuildContext context, bool locked) {
    if (_waiting) {
      final s = S.of(context);
      final lost = setup.core.link.value == Link.lost;
      final failed = _modern ? setup.presetsUnavailable.value : setup.error.value != null;
      return Center(child: Semantics(liveRegion: true, child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (lost) Para(s.setCoreLost)
        else if (!failed || _retrying) Para(_modern ? s.layoutLoadingPresets : s.setLoading)
        else ...[
          Para(_modern ? s.layoutPresetsFailed : setup.error.value!),
          const SizedBox(height: MpSpace.s2),
          MpButton(tooltip: _modern ? s.loadPresetsTip : s.tryAgainTip, icon: MpIcons.reset, label: _modern ? s.layoutLoadPresets : s.editReflowRetry,
            onPressed: () async {
              setState(() => _retrying = true);
              await (_modern ? setup.loadLooks() : setup.load());
              if (mounted) setState(() => _retrying = false);
            }),
        ],
      ])));
    }
    final (kind, id) = _at;
    if (_modern && (kind == 'outputs' || kind == 'look' && (id == null || _drafts.appliedLook(id) == null))) {
      final s = S.of(context);
      return Center(child: Para(_drafts.appliedLooks.isEmpty ? s.scrNoLooks
          : kind == 'outputs' ? s.layoutLoadingPresets : s.layoutPresetIntro));
    }
    if (kind == 'look' && id != null) {
      return LookEditor(
        key: _look,
        drafts: _drafts,
        lookId: id,
        locked: locked,
        previewScreen: widget.preset == null ? null : _presetScreen,
        sourceSlides: _example?.slides, title: _example?.title, samplePlaylist: widget.samplePlaylist, startSlide: _restoredPage ?? _example?.page ?? 0,
        background: _example?.background ?? '', segment: _example?.segment, media: _example?.media, upcoming: _example?.upcoming,
        onSelectScreen: widget.preset == null ? null : (screen) => setState(() => _presetScreen = screen),
        onOpenStage: (stage) => setState(() {
          _at = ('stage', stage);
          _renaming = false;
          _navigated = true;
        }),
      );
    }
    if (kind == 'stage' && id != null) return StageEditor(drafts: _drafts, layoutId: id, locked: locked);
    if (setup.core.protocolMinor >= 14) return _outputWorkspace(context, locked || _applying);
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: EdLayout.gap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [_outputs(context, locked), const SizedBox(height: MpSpace.s5), _startLayouts(context, locked)],
      ),
    );
  }

  /// The navigation pane: Outputs; the looks with their slide counts (archived ones closed); the stage
  /// layouts with the slides they are automatic for. A dot marks waiting changes, LIVE what is on air.
  Widget _nav(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final usage = setup.usage.value;
    final air = setup.show.air.value;
    final on = serviceOn(air);
    final liveStages = _liveStages;
    final nf = NumberFormat.decimalPattern(Localizations.localeOf(context).toLanguageTag());
    String count(String look) {
      final u = usage?.looks.where((x) => x.name == look).firstOrNull;
      return u == null ? '' : nf.format(u.own + u.auto);
    }

    final kinds = {for (final k in usage?.kinds ?? const <KindCount>[]) k.kind: k.slides};
    final auto = setup.info.value?.autoLearned ?? const <KindChoice>[];
    String stageCount(String name) {
      final ks = {for (final k in auto) if (k.screenId.isNotEmpty && k.name == name) k.kind};
      return ks.isEmpty ? '·' : nf.format(ks.fold<int>(0, (n, k) => n + (kinds[k] ?? 0)));
    }

    Widget item(String kind, String id, String name, String count, {bool live = false, bool dirty = false, MpIcons? icon}) {
      final selected = _at == (kind, id == '' ? null : id) || (_at.$1 == kind && _at.$2 == id);
      void open() => setState(() {
          _at = (kind, id.isEmpty ? null : id);
          _renaming = false;
          _navigated = true;
        });
      return Pressable(
        onPressed: open,
        selected: selected,
        semanticLabel: name,
        builder: (context, st) => FocusRing(
          show: st.focused,
          child: Container(
            height: t.height(36),
            padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1),
            decoration: BoxDecoration(
              color: selected ? t.c.bgControl : (st.hovered ? t.c.bgControlHover : null),
              borderRadius: BorderRadius.circular(MpRadius.control),
            ),
            child: Row(
              children: [
                if (icon != null) ...[MpIcon(icon, color: t.c.text2), const SizedBox(width: MpSpace.s1)],
                Expanded(child: Text(name, style: selected ? t.bodyStrong : t.body, maxLines: 1, overflow: TextOverflow.ellipsis)),
                if (dirty) ...[MpTooltip(message: s.edWaits, child: MpIcon(MpIcons.dot, size: 10, color: t.c.text1)), const SizedBox(width: MpSpace.s1)],
                if (live) ...[Tag(s.live, kind: TagKind.live), const SizedBox(width: MpSpace.s1)],
                Text(count, style: t.caption.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
              ],
            ),
          ),
        ),
      );
    }

    final looks = _drafts.appliedLooks.where((l) => !l.archived).toList();
    final archived = _drafts.appliedLooks.where((l) => l.archived).toList();
    return SingleChildScrollView(
      padding: const EdgeInsets.all(MpSpace.s1),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (setup.canConfigureDevices) ...[
            item('outputs', '', s.scrOutputs, '', icon: MpIcons.monitor, dirty: _drafts.screens != null || _drafts.rate != null),
            const SizedBox(height: MpSpace.s2),
          ],
          SectionLabel(s.scrLooks, icon: MpIcons.layers),
          for (final l in looks)
            item('look', l.id, _drafts.lookName(l), count(l.name), live: on && air.look == l.name, dirty: _drafts.lookWaits(l.id)),
          if (archived.isNotEmpty) _Archived(s.edArchived(archived.length), [
            for (final l in archived) item('look', l.id, _drafts.lookName(l), count(l.name), dirty: _drafts.lookWaits(l.id)),
          ]),
          const SizedBox(height: MpSpace.s2),
          SectionLabel(s.scrStageLayouts, icon: MpIcons.stage),
          for (final l in _drafts.appliedStages)
            item('stage', l.id, _drafts.stageName(l), stageCount(l.name), live: liveStages.contains(l.name), dirty: _drafts.stageWaits(l)),
        ],
      ),
    );
  }

  /// Each stage screen's layout when the core starts (an output's own setting).
  Widget _startLayouts(BuildContext context, bool locked) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final stages = _shownScreens.where((o) => o.stage).toList();
    final layouts = setup.show.lib.value.stageLayouts;
    if (stages.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(header: true, child: Text(s.scrStageLayouts, style: t.subtitle)),
        const SizedBox(height: MpSpace.s2),
        for (final o in stages)
          Padding(
            padding: const EdgeInsets.only(bottom: MpSpace.s1),
            child: FieldRow(
              label: screenLabel(s, o.name),
              child: Row(
                children: [
                  Text(s.scrStartLayout, style: t.body.copyWith(color: t.c.text2)),
                  const SizedBox(width: MpSpace.s2),
                  Expanded(
                    child: ChoiceMenu<String>(
                      label: '${screenLabel(s, o.name)}: ${s.scrStartLayout}',
                      values: [('', s.scrNone), for (final n in layouts) (n, n)],
                      selected: o.stageLayout,
                      onSelect: locked ? null : (v) => _drafts.editScreens((l) => l.firstWhere((x) => x.id == o.id).stageLayout = v, _baseScreens),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  // ------------------------------------------------------------------ outputs

  Widget _outputActions(BuildContext context, bool locked, {bool heading = false}) {
    final s = S.of(context);
    final screens = _shownScreens;
    return Wrap(
      spacing: MpSpace.s1, runSpacing: MpSpace.s1, crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (heading)
          Padding(padding: const EdgeInsets.only(right: MpSpace.s2),
            child: MpTooltip(message: s.scrAssign, child: _title(context, locked))),
        MpButton(tooltip: s.addOutputTip, label: s.scrAddOutput, icon: MpIcons.plus,
          onPressed: locked ? null : () {
            final number = [
              for (var n = 1; n <= screens.length + 1; n++)
                if (!screens.any((screen) => screen.name == '${s.scrScreen} $n')) n,
            ].first;
            final screen = OutputScreen(id: newId(), name: '${s.scrScreen} $number', output: 'none',
              width: 1920, height: 1080, fps: screens.firstOrNull?.fps ?? 30000 / 1001);
            _drafts.editScreens((items) => items.add(screen), _baseScreens);
            setState(() => _selectedOutput = screen.id);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && _outputList.hasClients) _outputList.jumpTo(_outputList.position.maxScrollExtent);
            });
          }),
        if (setup.info.value?.displays.isNotEmpty == true)
          MpButton(label: s.frIdentify, icon: MpIcons.monitor, kind: ButtonKind.quiet,
            tooltip: _onAir ? s.frIdentifyLive : s.frIdentifyHint,
            onPressed: _onAir || locked ? null : () async {
              if (!await setup.identify() && mounted) {
                setup.show.say(StatusNote(Note.refused, arg: setup.error.value ?? ''));
              }
            }),
      ],
    );
  }

  Widget _frameRate(BuildContext context, bool locked) {
    final s = S.of(context);
    return ChoiceMenu<String>(
      label: s.scrFrameRate, tooltip: s.scrFrameRateTip,
      values: const [('29.97', '29.97'), ('30', '30'), ('59.94', '59.94'), ('60', '60')],
      selected: _drafts.rate ?? setup.settings.frameRate,
      width: 120,
      onSelect: locked ? null : (v) => _drafts.setRate(v == setup.settings.frameRate ? null : v),
    );
  }

  Widget _outputWorkspace(BuildContext context, bool locked) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final screens = _selectableScreens;
    final selected = screens.where((screen) => screen.id == _selectedOutput).firstOrNull ?? screens.firstOrNull;
    final states = {for (final state in setup.show.outputs.value) state.screenId: state};
    String role(OutputScreen screen) => screen.stage ? s.scrIsStage : s.scrPresentationScreen;
    final displays = setup.info.value?.displays ?? const <DisplayInfo>[];
    String route(OutputScreen screen) {
      final out = screen.output;
      if (out.startsWith('ndi:')) return 'NDI';
      if (out.startsWith('omt:')) return 'OMT';
      if (out.startsWith('sdi:')) return 'SDI';
      if (out == 'none') return s.scrNoDestination;
      final index = displays.indexWhere((d) => 'display:${d.id}' == out);
      return index < 0 ? s.scrMonitorOff : s.frDisplayN(index + 1);
    }
    Widget outputRow(OutputScreen screen) => Padding(
      padding: const EdgeInsets.only(bottom: MpSpace.s0),
      child: Pressable(
        key: ValueKey(screen.id),
        selected: selected?.id == screen.id,
        semanticLabel: [...{screenLabel(s, screen.name), role(screen)}, route(screen), '${screen.width} × ${screen.height}',
          if (!_baseScreens.contains(screen)) s.scrDraft].join(', '),
        onPressed: () => setState(() => _selectedOutput = screen.id),
        builder: (context, state) => FocusRing(
          show: state.focused,
          child: AnimatedContainer(
            duration: state.pressed ? Duration.zero : t.dur(MpMotion.durPress),
            curve: MpMotion.easeOut,
            constraints: BoxConstraints(minHeight: t.height(44)),
            padding: const EdgeInsets.all(MpSpace.s1),
            decoration: BoxDecoration(
              color: state.pressed ? t.c.bgControlPress : selected?.id == screen.id ? t.c.select :
                state.hovered ? t.c.bgControlHover : t.c.bgPanel,
              borderRadius: BorderRadius.circular(MpRadius.control),
              border: Border.all(color: selected?.id == screen.id ? t.c.selectStroke : const Color(0x00000000)),
            ),
            child: Row(children: [
              MpIcon(screen.stage ? MpIcons.stage : MpIcons.monitor, color: t.c.text2),
              const SizedBox(width: MpSpace.s1),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                MpTooltip(message: screenLabel(s, screen.name), onlyWhenClipped: true, excludeFromSemantics: true,
                  child: Text(screenLabel(s, screen.name), semanticsLabel: '', style: t.bodyStrong, maxLines: 2, overflow: TextOverflow.ellipsis)),
                Text('${route(screen)} · ${screen.width} × ${screen.height}', semanticsLabel: '',
                  style: t.caption.copyWith(color: t.c.text2), maxLines: 2, overflow: TextOverflow.ellipsis),
                if (!_baseScreens.contains(screen)) Text(s.scrDraft, semanticsLabel: '', style: t.label),
              ])),
              if (_baseScreens.contains(screen) && states[screen.id] != null)
                TallyLabel(states[screen.id], compact: true),
            ]),
          ),
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_outputsOnly) ...[
          _outputActions(context, locked),
          const SizedBox(height: MpSpace.s2),
        ],
        Expanded(child: LayoutBuilder(builder: (context, box) {
          final narrow = box.maxWidth < 680 * t.textScale.clamp(1, 1.25);
          final listWidth = (box.maxWidth * .27).clamp(235.0, 320.0);
          final rate = Padding(
            padding: const EdgeInsets.only(bottom: MpSpace.s2),
            child: Row(children: [
              SizedBox(width: narrow ? box.maxWidth : listWidth.clamp(264 * t.textScale, box.maxWidth), child: Row(children: [
                Expanded(child: Text(s.scrFrameRate, style: t.label)),
                const SizedBox(width: MpSpace.s1),
                SizedBox(width: 96 * t.textScale, child: _frameRate(context, locked)),
              ])),
              if (!narrow) ...[
                const SizedBox(width: MpSpace.s3),
                Expanded(child: Text(s.scrFrameRateHint, style: t.caption.copyWith(color: t.c.text2))),
              ],
            ]),
          );
          Widget details() => selected == null ? Para(s.scrEmpty) : Container(
            decoration: BoxDecoration(color: t.c.bgRaised, borderRadius: BorderRadius.circular(MpRadius.card),
              border: Border.all(color: t.c.strokeSubtle)),
            padding: const EdgeInsets.all(MpSpace.s3),
            child: _OutputDetails(key: ValueKey((selected.id, _fieldRevision)), setup: setup, drafts: _drafts, health: widget.health,
              onEditing: _outputInput, inspectAlpha: selected.id == widget.inspectAlpha,
              screen: selected, screens: screens, base: _baseScreens, locked: locked,
              onRemoved: () => setState(() => _selectedOutput = null)));
          if (narrow) {
            return ListView(children: [
              rate,
              if (selected != null && screens.length > 1) ...[
                ChoiceMenu<String>(label: s.scrScreen, selected: selected.id,
                  values: [for (final screen in screens) (screen.id, screenLabel(s, screen.name))],
                  onSelect: (id) => setState(() => _selectedOutput = id)),
                const SizedBox(height: MpSpace.s2),
              ],
              details(),
            ]);
          }
          return Column(children: [
            rate,
            Expanded(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SizedBox(width: listWidth, child: ListView(controller: _outputList, children: screens.map(outputRow).toList())),
              const SizedBox(width: MpSpace.s3),
              Expanded(child: ListView(key: ValueKey(selected?.id), primary: false, children: [
                Align(alignment: Alignment.topLeft, child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 740), child: details())),
              ])),
            ])),
          ]);
        })),
      ],
    );
  }

  Widget _outputs(BuildContext context, bool locked) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final info = setup.info.value;
    final states = {for (final o in setup.show.outputs.value) o.screenId: o};
    final textures = widget.previews.textures.value;
    final screens = _selectableScreens;
    final rate = _drafts.rate ?? setup.settings.frameRate;
    String format(OutputScreen o) => '${o.width} × ${o.height} · $rate';
    String alpha(OutputScreen o) => !o.alpha ? s.scrAlphaNone : (o.premultipliedAlpha ? s.scrAlphaPremultiplied : s.scrAlphaStraight);
    String status(OutputScreen o) {
      if (o.output.startsWith('ndi:')) {
        final st = states[o.id];
        return st == null ? s.scrNotSent : s.scrSending(st.receiverText(s));
      }
      if (o.output.startsWith('display:')) {
        final i = info?.displays.indexWhere((d) => 'display:${d.id}' == o.output) ?? -1;
        return i < 0 ? s.scrMonitorOff : s.scrMonitorOn(i + 1);
      }
      return s.scrNotSent;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(header: true, child: Text(s.scrOutputs, style: t.subtitle)),
        const SizedBox(height: MpSpace.s2),
        // one master rate for every output (adaptive.md: the video mixer's)
        FieldRow(
          label: s.scrFrameRate,
          labelWidth: 320,
          maxWidth: 480,
          child: _frameRate(context, locked),
        ),
        Para(s.scrFrameRateHint, hint: true),
        const SizedBox(height: MpSpace.s1),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1400),
          child: Table(
            columnWidths: const {
              0: FixedColumnWidth(112),
              1: FlexColumnWidth(1.2),
              2: FlexColumnWidth(0.6),
              3: FlexColumnWidth(1.4),
              4: FlexColumnWidth(1.2),
              5: FlexColumnWidth(0.9),
              6: FlexColumnWidth(1.2),
              7: FlexColumnWidth(0.9),
            },
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            children: [
              _row(context, [
                '',
                s.scrScreen,
                s.scrKind,
                s.scrDestination,
                s.scrFormat,
                s.scrAlpha,
                s.scrStatus,
                s.scrTally,
              ].map((h) => Text(h, style: t.label)).toList(), header: true),
              for (final o in screens)
                _row(
                  context,
                  [
                    SizedBox(width: 96, child: Monitor(text: '', hint: screenLabel(s, o.name), aspect: o.width > 0 && o.height > 0 ? o.width / o.height : 16 / 9, texture: textures[o.id])),
                    Text(screenLabel(s, o.name), style: t.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text(o.output.startsWith('ndi:') ? 'NDI' : (o.output.startsWith('display:') ? s.scrDisplay : s.scrNotSent)),
                    Text(_destination(s, o), maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text(o.output == 'none' ? '' : format(o), style: t.body.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
                    Text(o.output.startsWith('ndi:') ? alpha(o) : ''),
                    Row(
                      children: [
                        if (o.output.startsWith('ndi:') && states[o.id]?.receivers == 0) ...[
                          MpIcon(MpIcons.warn, color: t.c.warn),
                          const SizedBox(width: MpSpace.s0),
                        ],
                        Flexible(child: Text(status(o), maxLines: 1, overflow: TextOverflow.ellipsis)),
                      ],
                    ),
                    !o.output.startsWith('ndi:')
                        ? const SizedBox.shrink() // displays report no tally
                        : (states[o.id]?.program ?? false) || (states[o.id]?.preview ?? false)
                        ? TallyLabel(states[o.id])
                        : Text(s.scrTallyNone, style: t.body.copyWith(color: t.c.text3)),
                  ],
                  selected: _selectedOutput == o.id,
                  onPressed: () => setState(() => _selectedOutput = _selectedOutput == o.id ? null : o.id),
                ),
            ],
          ),
        ),
        if (screens.where((o) => o.id == _selectedOutput).firstOrNull case final o?) ...[
          const SizedBox(height: MpSpace.s2),
          _outputEditor(context, o, locked),
        ],
        const SizedBox(height: MpSpace.s2),
        Wrap(
          spacing: MpSpace.s1,
          runSpacing: MpSpace.s1,
          children: [
            if (info?.ndiAvailable ?? false)
              MpButton(
                tooltip: s.addNdiTip,
                label: s.frAddNdi,
                icon: MpIcons.plus,
                onPressed: locked ? null : () => _add(OutputScreen(name: 'NDI', output: 'ndi:NDI', width: 1920, height: 1080)),
              ),
            if (info?.displays.any((d) => d.id.isNotEmpty) ?? false)
              MpButton(
                tooltip: s.addDisplayTip,
                label: s.scrAddDisplay,
                icon: MpIcons.plus,
                onPressed: locked
                    ? null
                    : () {
                        final available = info!.displays.where((d) => d.id.isNotEmpty);
                        final d = available.firstWhere((d) => !d.primary, orElse: () => available.first);
                        _add(OutputScreen(name: s.scrDisplay, output: 'display:${d.id}', width: d.width, height: d.height));
                      },
              ),
          ],
        ),
        const SizedBox(height: MpSpace.s1),
        Para(s.scrChangeNote, hint: true),
        if ((info?.ndiAvailable ?? false) || screens.any((s) => s.output.startsWith('ndi:')))
          const NdiNotice(),
      ],
    );
  }

  void _add(OutputScreen o) {
    var n = _shownScreens.length + 1;
    while (_shownScreens.any((x) => x.id == 'output-$n')) {
      n++;
    }
    final fps = _shownScreens.firstOrNull?.fps ?? 30000 / 1001;
    o
      ..id = 'output-$n'
      ..name = '${o.name} $n'
      ..fps = fps;
    if (o.output.startsWith('ndi:')) o.output = 'ndi:${o.name}';
    _drafts.editScreens((l) => l.add(o), _baseScreens);
    setState(() => _selectedOutput = o.id);
  }

  /// An NDI output whose name (and so its NDI source) differs from the one running now.
  bool _renamed(OutputScreen o) =>
      o.output.startsWith('ndi:') && _baseScreens.any((b) => b.id == o.id && b.output.startsWith('ndi:') && b.name != o.name);

  String _destination(S s, OutputScreen o) {
    if (o.output.startsWith('ndi:')) return ndiSource(o);
    final displays = setup.info.value?.displays ?? const <DisplayInfo>[];
    final i = displays.indexWhere((d) => 'display:${d.id}' == o.output);
    if (i >= 0) return s.frDisplayN(i + 1);
    if (o.output == 'none') return s.scrNotSent;
    // a monitor that is not connected: its model code from the Windows device path (\\?\DISPLAY#SECA11A#…)
    final parts = o.output.split('#');
    return parts.length > 1 ? parts[1] : o.output.substring(o.output.indexOf(':') + 1);
  }

  Widget _outputEditor(BuildContext context, OutputScreen o, bool locked) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final displays = setup.info.value?.displays ?? const <DisplayInfo>[];
    void edit(void Function(OutputScreen) e) => _drafts.editScreens((l) => e(l.firstWhere((x) => x.id == o.id)), _baseScreens);
    final sizes = {'1920 × 1080', '1280 × 720', '3840 × 2160', '1024 × 768', '${o.width} × ${o.height}'};
    return ExcludeFocus(
      excluding: locked,
      child: IgnorePointer(
      ignoring: locked,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 1400),
        padding: const EdgeInsets.all(MpSpace.s3),
        decoration: BoxDecoration(
          color: t.c.bgRaised,
          border: Border.all(color: t.c.stroke),
          borderRadius: BorderRadius.circular(MpRadius.card),
        ),
        child: Wrap(
          spacing: MpSpace.s4,
          runSpacing: MpSpace.s2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 360,
              child: FieldRow(
                label: s.scrName,
                labelWidth: 100,
                child: CommitField(
                  value: o.name,
                  name: s.scrName,
                  check: (v) => v.isEmpty ? s.scrName : null,
                  onCommit: (v) => edit((x) => x.name = v),
                ),
              ),
            ),
            if (o.output.startsWith('display:'))
              SizedBox(
                width: 360,
                child: FieldRow(
                  label: s.scrMonitor,
                  labelWidth: 100,
                  child: ChoiceMenu<String>(
                    label: s.scrMonitor,
                    values: [for (final (i, d) in displays.indexed) if (d.id.isNotEmpty)
                      ('display:${d.id}', '${s.frDisplayN(i + 1)} · ${d.width} × ${d.height}')],
                    selected: o.output,
                    onSelect: (v) => edit((x) => x.output = v),
                  ),
                ),
              ),
            // the name is the NDI source's: receivers list "myPresenter <name>"
            if (o.output.startsWith('ndi:'))
              SizedBox(
                width: 520,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.scrNdiSource(ndiSource(o)), style: t.body),
                    if (_renamed(o)) ...[
                      const SizedBox(height: MpSpace.s0),
                      Notice(s.scrRenameNdi, icon: MpIcons.warn, color: t.c.warn),
                    ],
                  ],
                ),
              ),
            SizedBox(
              width: 300,
              child: FieldRow(
                label: s.scrSize,
                labelWidth: 100,
                child: ChoiceMenu<String>(
                  label: s.scrSize,
                  values: [for (final z in sizes) (z, z)],
                  selected: '${o.width} × ${o.height}',
                  onSelect: (v) => edit((x) {
                    final p = v.split(' × ').map(int.parse).toList();
                    x
                      ..width = p[0]
                      ..height = p[1];
                  }),
                ),
              ),
            ),
            if (o.output.startsWith('ndi:'))
              SizedBox(
                width: 300,
                child: FieldRow(
                  label: s.scrAlpha,
                  labelWidth: 100,
                  child: ChoiceMenu<int>(
                    label: s.scrAlpha,
                    values: [(0, s.scrAlphaNone), (1, s.scrAlphaStraight), (2, s.scrAlphaPremultiplied)],
                    selected: !o.alpha ? 0 : (o.premultipliedAlpha ? 2 : 1),
                    onSelect: (v) => edit((x) => x
                      ..alpha = v > 0
                      ..premultipliedAlpha = v == 2),
                  ),
                ),
              ),
            SizedBox(width: 220, child: MpSwitch(value: o.stage, label: s.scrIsStage, onChanged: (v) => edit((x) => x.stage = v))),
            MpButton(
              tooltip: s.removeOutputTip,
              label: s.scrRemove, destructive: true,
              icon: MpIcons.x,
              onPressed: () {
                _drafts.editScreens((l) => l.removeWhere((x) => x.id == o.id), _baseScreens);
                setState(() => _selectedOutput = null);
              },
            ),
          ],
        ),
      ),
      ),
    );
  }

  TableRow _row(BuildContext context, List<Widget> cells, {bool header = false, bool selected = false, VoidCallback? onPressed}) {
    final t = MpTheme.of(context);
    Widget cell(Widget c) => Padding(
      padding: const EdgeInsets.only(right: MpSpace.s2),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: header ? t.height(MpHeight.control) : t.height(44)),
        child: Align(alignment: Alignment.centerLeft, child: c),
      ),
    );
    return TableRow(
      decoration: BoxDecoration(
        color: selected ? t.c.select : null,
        border: Border(bottom: BorderSide(color: t.c.strokeSubtle)),
      ),
      children: [
        for (final (i, c) in cells.indexed)
          if (onPressed == null)
            cell(c)
          else if (i == 0)
            // one focus stop per row, on its first cell; the other cells take the click
            Pressable(
              onPressed: onPressed,
              selected: selected,
              builder: (context, st) => FocusRing(show: st.focused, child: cell(c)),
            )
          else
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onPressed, child: cell(c)),
            ),
      ],
    );
  }
}

/// A look the Screens workspace opens on next (the slide canvas's "Open the look").
final openLookInScreens = ValueNotifier<String?>(null);

/// The NDI source receivers see for an output (the core names them so: core sender_name).
String ndiSource(OutputScreen o) => 'myPresenter ${o.name}';

String fpsName(double f) {
  if ((f - 30000 / 1001).abs() < 0.01) return '29.97';
  if ((f - 60000 / 1001).abs() < 0.01) return '59.94';
  return f.toStringAsFixed(f == f.roundToDouble() ? 0 : 2);
}


/// The selected destination, its hardware settings and any current receiver status.
/// A monitor or SDI output can feed a video switcher such as an ATEM Mini, which keys the lyrics over the camera.
bool _keyed(OutputScreen o) => (o.output.startsWith('display:') || _sdi(o)) && !o.stage;

bool _sdi(OutputScreen o) => o.output.startsWith('sdi:');

/// The lyrics on one connector of an SDI card and their key on the other.
bool _keyAndFill(OutputScreen o) => _sdi(o) && o.alpha && o.key == KeyColor.KEY_COLOR_OFF;

String _keyName(S s, KeyColor k) => switch (k) {
  KeyColor.KEY_COLOR_BLACK => s.scrKeyBlack,
  KeyColor.KEY_COLOR_GREEN => s.scrKeyGreen,
  _ => s.scrKeyOff,
};

class _OutputDetails extends StatefulWidget {
  const _OutputDetails({
    super.key, required this.setup, required this.drafts, required this.screen,
    required this.screens, required this.base, required this.locked, required this.onRemoved, required this.onEditing,
    required this.inspectAlpha, this.health,
  });
  final ValueListenable<HealthReport?>? health;
  final SetupController setup;
  final Drafts drafts;
  final OutputScreen screen;
  final List<OutputScreen> screens, base;
  final bool locked, inspectAlpha;
  final VoidCallback onRemoved;
  final void Function(String field, bool changed, bool valid) onEditing;

  @override
  State<_OutputDetails> createState() => _OutputDetailsState();
}

class _OutputDetailsState extends State<_OutputDetails> {
  late bool _advanced = widget.inspectAlpha;
  final _disclosure = FocusNode(debugLabel: 'Advanced output settings');
  int _resolutionRevision = 0;

  @override
  void dispose() {
    _disclosure.dispose();
    super.dispose();
  }

  void _toggleAdvanced() {
    if (_advanced) _clearDimensions();
    setState(() => _advanced = !_advanced);
    _disclosure.requestFocus();
  }

  void _clearDimensions() {
    widget.onEditing('width', false, true);
    widget.onEditing('height', false, true);
    _resolutionRevision++;
  }

  void _edit(void Function(OutputScreen) change) => widget.drafts.editScreens(
    (screens) => change(screens.firstWhere((screen) => screen.id == widget.screen.id)), widget.base,
  );

  /// What the card sends now, or why it sends nothing. A draft has no signal yet.
  Widget _signal(BuildContext context, OutputScreen o, SdiCard? card, {required bool confirmed}) => ValueListenableBuilder<HealthReport?>(
    valueListenable: widget.health ?? ValueNotifier(null),
    builder: (context, report, _) {
      final s = S.of(context);
      final t = MpTheme.of(context);
      final link = confirmed ? report?.booth.displays.where((link) => link.screenId == o.id).firstOrNull : null;
      if (link != null && link.signal.isNotEmpty) {
        return Text(s.scrSdiSignal(link.signal), style: t.caption.copyWith(color: t.c.text2));
      }
      final problem = switch (link?.sdiProblem) {
        SdiProblem.SDI_PROBLEM_IN_USE => s.scrSdiBusy,
        SdiProblem.SDI_PROBLEM_FORMAT => s.scrSdiFormat,
        SdiProblem.SDI_PROBLEM_NO_KEY => s.scrSdiNoKey,
        SdiProblem.SDI_PROBLEM_NOT_CONNECTED => s.scrSdiMissing,
        _ => card == null ? s.scrSdiMissing : null,
      };
      return problem == null ? const SizedBox.shrink() : Notice(problem, icon: MpIcons.warn, color: t.c.warn);
    },
  );

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final o = widget.screen;
    final displays = widget.setup.info.value?.displays ?? const [];
    final locked = widget.locked;
    final ndi = o.output.startsWith('ndi:');
    // Older configurations can retain alpha when a sender is disconnected.
    // A key colour for a video switcher needs no choice of alpha.
    bool leftover(OutputScreen v) => v.alpha && v.key == KeyColor.KEY_COLOR_OFF && !_sdi(v);
    final showAlpha = ndi || o.key == KeyColor.KEY_COLOR_OFF && (leftover(o) || widget.base.any((v) => v.id == o.id && leftover(v)));
    final alpha = !o.alpha ? s.scrAlphaNone : o.premultipliedAlpha ? s.scrAlphaPremultiplied : s.scrAlphaStraight;
    final state = widget.setup.show.outputs.value.where((state) => state.screenId == o.id).firstOrNull;
    final original = widget.base.where((screen) => screen.id == o.id).firstOrNull;
    final display = displays.where((d) => 'display:${d.id}' == o.output).firstOrNull;
    final sdi = _sdi(o);
    final cards = widget.setup.info.value?.sdiCards ?? const <SdiCard>[];
    final card = cards.where((c) => 'sdi:${c.id}' == o.output).firstOrNull;
    final sizes = {
      if (display != null && display.width >= 16 && display.height >= 16) (display.width, display.height),
      (1920, 1080), (1280, 720), (3840, 2160), if (!sdi) (1024, 768), (o.width, o.height),
    };
    final omt = o.output.startsWith('omt:');
    final destinations = [
      ('none', s.scrNoDestination),
      if (ndi || (widget.setup.info.value?.ndiAvailable ?? false)) ('ndi', 'NDI'),
      if (omt || o.width <= 3840 && o.height <= 2160) ('omt', 'OMT'),
      for (final (i, d) in displays.indexed) if (d.id.isNotEmpty)
        ('display:${d.id}', [s.frDisplayN(i+1), if (d.name.isNotEmpty) d.name, '${d.width} × ${d.height}', if (d.primary) s.frMain].join(' · ')),
      if (o.output.startsWith('display:') && !displays.any((d) => 'display:${d.id}' == o.output))
        (o.output, s.scrMonitorOff),
      for (final c in cards) ('sdi:${c.id}', 'SDI · ${c.name}'),
      if (sdi && card == null) (o.output, s.scrSdiOff),
    ];
    // An SDI output is there for a video switcher, so the choice stands beside its destination.
    final switcher = [
      FieldRow(label: s.scrKey, child: ChoiceMenu<(bool, KeyColor)>(
        label: s.scrKey, selected: (_keyAndFill(o), o.key),
        values: [
          for (final k in KeyColor.values) ((false, k), _keyName(s, k)),
          if (_keyAndFill(o) || (card?.keyAndFill ?? false)) ((true, KeyColor.KEY_COLOR_OFF), s.scrKeyFill),
        ],
        onSelect: locked ? null : (v) => _edit((x) => x
          ..key = v.$2
          ..alpha = v.$1 || v.$2 != KeyColor.KEY_COLOR_OFF),
      )),
      if (_keyAndFill(o)) ...[const SizedBox(height: MpSpace.s0), Para(s.scrKeyFillHint, hint: true)]
      else if (o.key != KeyColor.KEY_COLOR_OFF) ...[const SizedBox(height: MpSpace.s0), Para(s.scrKeyHint, hint: true)],
    ];
    String? dimension(String value, int max) {
      final n = int.tryParse(value);
      return n == null || n < 16 || n > max ? s.scrDimensionRange(max) : null;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldRow(label: s.scrName, child: locked ? Text(o.name, style: t.body) : CommitField(
          value: o.name, name: s.scrName,
          onEditing: (changed, valid) => widget.onEditing('name', changed, valid),
          check: (v) => v.isEmpty ? s.scrNameRequired :
            v != o.name && (widget.drafts.screens ?? widget.base).any((x) => x.id != o.id && x.name.toLowerCase() == v.toLowerCase()) ? s.scrDuplicate : null,
          onCommit: (v) => _edit((x) {
            if (ndi || omt) x.output = '${ndi ? 'ndi' : 'omt'}:$v';
            x.name = v;
          }),
        )),
        const SizedBox(height: MpSpace.s1),
        FieldRow(label: s.scrDestination, child: ChoiceMenu<String>(
          label: s.scrDestination, selected: ndi ? 'ndi' : omt ? 'omt' : o.output,
          values: destinations,
          onSelect: locked ? null : (v) => _edit((x) {
            x.output = v == 'ndi' || v == 'omt' ? '$v:${x.name}' : v;
            if (v == 'omt' || v.startsWith('display:') || v.startsWith('sdi:')) {
              x..alpha = false..premultipliedAlpha = false;
            }
            // a card sends the sizes of video only
            if (v.startsWith('sdi:') && !const {(1920, 1080), (1280, 720), (3840, 2160)}.contains((x.width, x.height))) {
              x..width = 1920..height = 1080;
            }
          }),
        )),
        const SizedBox(height: MpSpace.s1),
        if (o.output == 'none') Notice(s.scrLocalOnly, icon: MpIcons.eye)
        else if (ndi || omt) ...[
          Wrap(spacing: MpSpace.s2, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(ndi ? s.scrNdiSource(ndiSource(o)) : 'OMT · ${ndiSource(o)}', style: t.caption.copyWith(color: t.c.text2)),
            if (original == o && state != null) TallyLabel(state),
          ]),
          if (ndi && original != null && original.output.startsWith('ndi:') && original.name != o.name)
            Notice(s.scrRenameNdi, color: t.c.warn, icon: MpIcons.warn),
          if (omt) Notice(s.scrOmtLimit),
        ] else if (sdi)
          _signal(context, o, card, confirmed: original == o)
        else if (display?.primary == true)
          Notice(s.scrPrimaryWarning, icon: MpIcons.warn, color: t.c.warn)
        else if (display == null)
          Notice(s.scrReconnect, icon: MpIcons.warn, color: t.c.warn),
        Container(height: 1, color: t.c.stroke, margin: const EdgeInsets.symmetric(vertical: MpSpace.s2)),
        FieldRow(label: s.scrRole, child: ChoiceMenu<bool>(
          label: s.scrRole, selected: o.stage,
          values: [(false, s.scrPresentationScreen), (true, s.scrIsStage)],
          onSelect: locked ? null : (stage) => _edit((x) => x.stage = stage),
        )),
        const SizedBox(height: MpSpace.s1),
        FieldRow(label: s.scrSize, child: ChoiceMenu<(int, int)>(
          label: s.scrSize, selected: (o.width, o.height),
          values: [for (final (w, h) in sizes) ((w, h), '$w × $h')],
          onSelect: locked ? null : (size) {
            _clearDimensions();
            _edit((x) => x..width = size.$1..height = size.$2);
          },
        )),
        if (o.stage && (o.stageLayout.isNotEmpty || widget.setup.show.lib.value.stageLayouts.isNotEmpty)) ...[
          const SizedBox(height: MpSpace.s1),
          FieldRow(label: s.scrStartLayout, child: ChoiceMenu<String>(
            label: s.scrStartLayout, selected: o.stageLayout,
            values: [('', s.scrNone), for (final name in widget.setup.show.lib.value.stageLayouts) (name, presetLabel(s, name))],
            onSelect: locked ? null : (layout) => _edit((x) => x.stageLayout = layout),
          )),
        ],
        if (sdi && _keyed(o)) ...[const SizedBox(height: MpSpace.s1), ...switcher],
        if (!locked || showAlpha)
          Container(height: 1, color: t.c.stroke, margin: const EdgeInsets.only(top: MpSpace.s2, bottom: MpSpace.s0)),
        if (!locked || showAlpha) CallbackShortcuts(bindings: {
          if (_advanced) const SingleActivator(LogicalKeyboardKey.escape, includeRepeats: false): _toggleAdvanced,
        }, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          MpTooltip(message: showAlpha ? s.advancedAlphaTip : s.advancedOutputTip, child: MpDisclosureRow(
            label: s.scrAdvancedOutput, open: _advanced, focusNode: _disclosure, onPressed: _toggleAdvanced,
            summary: _advanced ? null : showAlpha ? '${s.scrAlpha} $alpha' : !sdi && _keyed(o) && o.key != KeyColor.KEY_COLOR_OFF ? _keyName(s, o.key) : null,
          )),
          MpReveal(visible: _advanced, keepInView: true, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SizedBox(height: MpSpace.s1),
            if (showAlpha) ...[
              FieldRow(label: s.scrAlpha, child: ChoiceMenu<int>(
                label: s.scrAlpha, selected: !o.alpha ? 0 : o.premultipliedAlpha ? 2 : 1,
                values: [(0, s.scrAlphaNone), (1, s.scrAlphaStraight), (2, s.scrAlphaPremultiplied)],
                onSelect: locked ? null : (v) => _edit((x) => x..alpha = v > 0..premultipliedAlpha = v == 2),
              )),
            ],
            if (!sdi && _keyed(o)) ...[
              if (showAlpha) const SizedBox(height: MpSpace.s1),
              ...switcher,
            ],
            if (!locked && !sdi) ...[
              const SizedBox(height: MpSpace.s1),
              LayoutBuilder(builder: (context, box) {
                final inline = box.maxWidth >= 560 * t.textScale;
                final heightLabel = inline ? 100 * t.textScale : 180.0;
                final fieldSpace = (box.maxWidth - MpSpace.s3 - 180 - heightLabel) / 2;
                return Wrap(spacing: MpSpace.s3, runSpacing: MpSpace.s1, children: [
                  FieldRow(label: s.scrPixelWidth, minControlWidth: 96, maxWidth: inline ? fieldSpace + 180 : box.maxWidth,
                    child: CommitField(key: ValueKey(_resolutionRevision), value: '${o.width}', name: s.scrPixelWidth,
                      onEditing: (changed, valid) => widget.onEditing('width', changed, valid),
                      check: (v) => dimension(v, omt ? 3840 : 7680) ?? (int.parse(v) % 4 == 0 ? null : s.scrWidthStep),
                      onCommit: (v) => _edit((x) => x.width = int.parse(v)))),
                  FieldRow(label: s.scrPixelHeight, minControlWidth: 96, maxWidth: inline ? fieldSpace + heightLabel : box.maxWidth, labelWidth: heightLabel,
                    child: CommitField(key: ValueKey(_resolutionRevision), value: '${o.height}', name: s.scrPixelHeight,
                      onEditing: (changed, valid) => widget.onEditing('height', changed, valid),
                      check: (v) => dimension(v, omt ? 2160 : 4320), onCommit: (v) => _edit((x) => x.height = int.parse(v)))),
                ]);
              }),
            ],
            if (widget.screens.length > 1 && !locked) ...[
              Container(height: 1, color: t.c.stroke, margin: const EdgeInsets.symmetric(vertical: MpSpace.s2)),
              Align(alignment: Alignment.centerLeft, child: MpButton(tooltip: s.removeOutputBtnTip, label: s.scrRemoveOutput,
                icon: MpIcons.trash, kind: ButtonKind.ghost, destructive: true, onPressed: () {
                  widget.drafts.editScreens((screens) => screens.removeWhere((screen) => screen.id == o.id), widget.base);
                  widget.onRemoved();
                })),
            ],
            const SizedBox(height: MpSpace.s0),
          ])),
        ])),
      ],
    );
  }
}

class _MoveLyric extends StatefulWidget {
  const _MoveLyric({super.key, required this.rect, required this.alignment, required this.preview, required this.onMove});
  final Rect rect;
  final Alignment alignment;
  final Widget Function(Rect) preview;
  final ValueChanged<Rect> onMove;

  @override
  State<_MoveLyric> createState() => _MoveLyricState();
}

class _MoveLyricState extends State<_MoveLyric> {
  final _focus = FocusNode(debugLabel: 'lyric position');
  int? _pointer;
  Offset? _start;
  Rect? _drag;

  @override
  void didUpdateWidget(_MoveLyric oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.rect != widget.rect) {
      _pointer = null;
      _start = null;
      _drag = null;
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  Rect _shift(Offset by) {
    final r = widget.rect;
    // Keep the text's anchor reachable, while allowing a large box to extend past the frame.
    final anchor = widget.alignment.inscribe(Size.zero, r).topLeft - r.topLeft;
    double shift(double origin, double delta, double inset, double extent) =>
        (origin + delta).roundToDouble().clamp(1.0 - inset, extent - 1.0 - inset).toDouble();
    return Rect.fromLTWH(
      shift(r.left, by.dx, anchor.dx, audience.width),
      shift(r.top, by.dy, anchor.dy, audience.height),
      r.width,
      r.height,
    );
  }

  void _finish({bool commit = false}) {
    final position = _drag;
    setState(() {
      _pointer = null;
      _start = null;
      _drag = null;
    });
    if (commit && position != null && position != widget.rect) widget.onMove(position);
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.escape && _start != null) {
      _finish();
      return KeyEventResult.handled;
    }
    final keys = HardwareKeyboard.instance;
    if (keys.isControlPressed || keys.isAltPressed || keys.isMetaPressed) return KeyEventResult.ignored;
    final direction = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowLeft => const Offset(-1, 0),
      LogicalKeyboardKey.arrowRight => const Offset(1, 0),
      LogicalKeyboardKey.arrowUp => const Offset(0, -1),
      LogicalKeyboardKey.arrowDown => const Offset(0, 1),
      _ => null,
    };
    if (direction == null) return KeyEventResult.ignored;
    final position = _shift(direction * (keys.isShiftPressed ? 10 : 1));
    if (position != widget.rect) widget.onMove(position);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final r = _drag ?? widget.rect;
    return LayoutBuilder(builder: (context, constraints) {
      final scale = constraints.maxWidth / audience.width;
      return Stack(children: [
        Positioned.fill(child: widget.preview(r)),
        Positioned.fromRect(
          rect: Rect.fromLTWH(r.left * scale, r.top * scale, r.width * scale, r.height * scale),
          child: Focus(
            focusNode: _focus,
            onKeyEvent: _key,
            onFocusChange: (_) => setState(() {}),
            child: Semantics(
              label: s.edDragLyrics,
              child: MouseRegion(
                cursor: _drag == null ? SystemMouseCursors.grab : SystemMouseCursors.grabbing,
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (event) {
                    if (event.buttons != kPrimaryButton || _pointer != null) return;
                    _focus.requestFocus();
                    _pointer = event.pointer;
                    _start = event.position;
                  },
                  onPointerMove: (event) {
                    if (event.pointer != _pointer) return;
                    final delta = event.position - _start!;
                    if (_drag != null || delta.distance >= 2) setState(() => _drag = _shift(delta / scale));
                  },
                  onPointerUp: (event) {
                    if (event.pointer == _pointer) _finish(commit: true);
                  },
                  onPointerCancel: (event) {
                    if (event.pointer == _pointer) _finish();
                  },
                  child: DecoratedBox(decoration: BoxDecoration(border: Border.all(color: _focus.hasFocus ? t.c.selectStroke : t.c.strokeStrong))),
                ),
              ),
            ),
          ),
        ),
      ]);
    });
  }
}

class _Archived extends StatefulWidget {
  const _Archived(this.title, this.children);
  final String title;
  final List<Widget> children;

  @override
  State<_Archived> createState() => _ArchivedState();
}

class _ArchivedState extends State<_Archived> {
  var _open = false;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      MpButton(tooltip: S.of(context).archivedTip(widget.title), label: widget.title, expanded: _open, kind: ButtonKind.ghost, expand: true, onPressed: () => setState(() => _open = !_open)),
      MpReveal(visible: _open, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: widget.children)),
    ],
  );
}
