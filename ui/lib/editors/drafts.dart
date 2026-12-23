import 'package:flutter/foundation.dart';

import '../api/pb/api.pb.dart';
import '../backgrounds/catalog.dart' show churchBackground;
import '../settings/setup.dart';
import '../platform/recovery.dart';
import 'draw.dart';

/// What the Screens editors hold before Apply (docs/ui/editors.md, Draft, preview, Apply, Undo): edited
/// looks and stage layouts by id, renames, the outputs and the frame rate. One history holds edits and
/// Applies: Undo after an Apply puts the looks and stage layouts on the screens back as they were, and
/// the changes wait for Apply again (the prototype's history).
class Drafts extends ChangeNotifier {
  Drafts(this.setup, {this.cardLook, this.cardStage, this.cardSample, this.presetEditor = false});
  final bool presetEditor;
  final SetupController setup;
  final LookInfo? cardLook;
  final StageLayoutInfo? cardStage;
  final Slide? cardSample;
  List<VerseBreaks> verseBreaks = const [];
  void Function(String screen, int page)? rememberPage;

  /// Only a single layout, never the booth's device settings or undo history.
  DraftData recoveryData(LookInfo base) {
    final original = _original ?? DisplayPreset(
      look: base,
      stage: appliedStages.where((v) => v.name == base.name).firstOrNull ?? cardStage,
    );
    return {
      if (hasChanges || verseBreaks.isNotEmpty) 'original': original,
      if (looks[base.id] != null) 'look': looks[base.id],
      if (stages[original.stage.id] != null) 'stage': stages[original.stage.id],
      if (lookRenames[base.id] != null) 'rename': lookRenames[base.id],
      if (stageRenames[original.stage.name] != null) 'stageName': stageRenames[original.stage.name],
      if (cardLook != null) 'breaks': verseBreaks,
    };
  }

  /// Restore into the local editor, never directly into an output.
  bool recover(LookInfo base, DraftData data) {
    final before = readDraftMessage(data['original'], DisplayPreset.fromBuffer);
    final look = readDraftMessage(data['look'], LookInfo.fromBuffer);
    final stage = readDraftMessage(data['stage'], StageLayoutInfo.fromBuffer);
    final layout = appliedStages.where((v) => v.name == base.name).firstOrNull ?? cardStage;
    final breaks = data['breaks'];
    if (before == null) return data['original'] == null;
    if (before.look != base || (before.hasStage() ? before.stage : null) != layout ||
        look != null && look.id != base.id || stage != null && stage.id != layout?.id) {
      return false;
    }
    final pages = breaks is List ? breaks.map((v) => readDraftMessage(v, VerseBreaks.fromBuffer)).toList() : null;
    if (pages != null && pages.any((p) => p == null)) return false;
    remember();
    if (presetEditor) _original = before;
    if (look != null) looks[base.id] = look;
    if (stage != null) stages[stage.id] = stage;
    if (pages != null) verseBreaks = pages.cast<VerseBreaks>();
    if (data['rename'] case String name) lookRenames[base.id] = name;
    if (data['stageName'] case String name) stageRenames[before.stage.name] = name;
    return true;
  }

  void paginate(List<VerseBreaks> value) {
    remember();
    verseBreaks = value;
    notifyListeners();
  }

  final looks = <String, LookInfo>{}; // look id -> edited copy
  final stages = <String, StageLayoutInfo>{}; // stage layout id -> edited copy
  final lookRenames = <String, String>{}; // look id -> new name
  final stageRenames = <String, String>{}; // stage layout name -> new name
  List<OutputScreen>? screens;
  String? rate;

  final _undo = <_Snap>[], _redo = <_Snap>[];
  String? _merge;
  DateTime _mergedAt = DateTime(0);

  List<LookInfo> get appliedLooks => switch (cardLook) {
    final look? => [look],
    null => setup.looks.value?.looks ?? const [],
  };
  List<StageLayoutInfo> get appliedStages => cardLook == null ? setup.looks.value?.stageLayouts ?? const [] : [?cardStage];
  LookInfo? appliedLook(String id) => appliedLooks.where((l) => l.id == id).firstOrNull;
  StageLayoutInfo? appliedStage(String id) => appliedStages.where((l) => l.id == id).firstOrNull;
  LookInfo? look(String id) => looks[id] ?? appliedLook(id);
  StageLayoutInfo? stage(String id) => stages[id] ?? appliedStage(id);
  String lookName(LookInfo l) => lookRenames[l.id] ?? l.name;
  String stageName(StageLayoutInfo l) => stageRenames[l.name] ?? l.name;

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  // A preset history belongs to one preset. Keep the exact before-image across
  // refresh events, so a second editor cannot replace somebody else's changes.
  DisplayPreset? _original;
  bool get restoringSaved => _undo.lastOrNull?.restore == true;

  void _capture(LookInfo? look) {
    if (!presetEditor || look == null || _original != null && hasChanges) return;
    final layout = appliedStages.where((x) => x.name == look.name).firstOrNull;
    _original = DisplayPreset(look: look.deepCopy(), stage: layout?.deepCopy());
  }

  EditDisplayPreset? get presetChange {
    final before = _original;
    if (before == null || looks.isEmpty && stages.isEmpty) return null;
    final stage = stages[before.stage.id];
    return EditDisplayPreset(
      preset: DisplayPreset(look: looks[before.look.id] ?? before.look, stage: stage),
      expected: setup.core.protocolMinor < 25 ? null : DisplayPreset(look: before.look, stage: stage == null ? null : before.stage),
    );
  }

  void resetHistory() {
    _undo.clear();
    _redo.clear();
    _merge = null;
    _original = null;
  }

  _Snap _snap({bool library = false}) => _Snap(
    original: _original,
    verseBreaks: verseBreaks,
    looks: {for (final e in looks.entries) e.key: e.value.deepCopy()},
    stages: {for (final e in stages.entries) e.key: e.value.deepCopy()},
    lookRenames: Map.of(lookRenames),
    stageRenames: Map.of(stageRenames),
    screens: screens == null ? null : [for (final o in screens!) o.deepCopy()],
    rate: rate,
    appliedLooks: library ? [for (final l in appliedLooks) l.deepCopy()] : const [],
    appliedStages: library ? [for (final l in appliedStages) l.deepCopy()] : const [],
  );

  /// Keeps the state before a change; changes with the same [merge] key within a second (a run of
  /// nudges, typing in a field) are one step.
  void remember({String? merge, bool apply = false}) {
    final now = DateTime.now();
    if (merge != null && merge == _merge && now.difference(_mergedAt) < const Duration(seconds: 1) && _undo.isNotEmpty) {
      _mergedAt = now;
      return;
    }
    _undo.add(_snap(library: apply)..apply = apply);
    if (_undo.length > 100) _undo.removeAt(0);
    _redo.clear();
    _merge = merge;
    _mergedAt = now;
  }

  void editLook(LookInfo base, void Function(LookInfo) edit, {String? merge}) {
    remember(merge: merge);
    _capture(base);
    final next = (looks[base.id] ?? base).deepCopy();
    edit(next);
    next == base ? looks.remove(base.id) : looks[base.id] = next;
    notifyListeners();
  }

  /// Versions are keyed by stable IDs. Renaming a preset never brings back
  /// its old name, and the stage and audience change as one undo step.
  bool restoreVersion(LookInfo base, DisplayPreset saved) {
    if (!presetEditor || appliedLook(base.id) != base || saved.look.id != base.id) return false;
    final stage = appliedStages.where((x) => x.name == base.name).firstOrNull;
    if (saved.hasStage() != (stage != null) || stage != null && saved.stage.id != stage.id) return false;
    final recovered = saved.look.deepCopy()..name = base.name..archived = base.archived;
    final monitor = stage == null ? null : (saved.stage.deepCopy()..name = stage.name);
    if (recovered == look(base.id) && (stage == null || monitor == this.stage(stage.id))) return true;
    remember();
    _capture(base);
    if (recovered == base) { looks.remove(base.id); } else { looks[base.id] = recovered; }
    if (stage != null && monitor != null) {
      if (monitor == stage) { stages.remove(stage.id); } else { stages[stage.id] = monitor; }
    }
    notifyListeners();
    return true;
  }

  void editStage(StageLayoutInfo base, void Function(StageLayoutInfo) edit, {String? merge}) {
    remember(merge: merge);
    if (presetEditor) _capture(appliedLooks.where((x) => x.name == base.name).firstOrNull);
    final next = (stages[base.id] ?? base).deepCopy();
    edit(next);
    next == base ? stages.remove(base.id) : stages[base.id] = next;
    notifyListeners();
  }

  void renameLook(LookInfo base, String to) {
    remember();
    to == base.name ? lookRenames.remove(base.id) : lookRenames[base.id] = to;
    notifyListeners();
  }

  void renameStage(String from, String to) {
    remember();
    to == from ? stageRenames.remove(from) : stageRenames[from] = to;
    notifyListeners();
  }

  void editScreens(void Function(List<OutputScreen>) edit, List<OutputScreen> base) {
    remember();
    final next = [for (final o in screens ?? base) o.deepCopy()];
    edit(next);
    screens = listEquals(next, base) ? null : next;
    notifyListeners();
  }

  void setRate(String? r) {
    remember();
    rate = r;
    notifyListeners();
  }

  void discard() {
    if (presetEditor) {
      resetHistory();
    } else {
      remember();
    }
    looks.clear();
    stages.clear();
    lookRenames.clear();
    stageRenames.clear();
    screens = null;
    rate = null;
    notifyListeners();
  }

  bool savingOutputs = false;
  String? selectedOutput;

  Future<bool> writeOutputs({required String? ifLive}) {
    final outputs = screens, fps = rate;
    return setup.save((next) {
      if (outputs != null) {
        next.screens..clear()..addAll(outputs);
      }
      if (fps != null) next.frameRate = fps;
    }, ifLive: ifLive);
  }

  // Undo after routing a screen must never switch a live destination by itself.
  // Restore the previous settings in the editor for a separate Apply.
  Future<bool> saveOutputs(List<OutputScreen> previous, {required String? ifLive}) async {
    if (savingOutputs || !hasChanges) return false;
    final oldRate = setup.settings.frameRate;
    savingOutputs = true;
    notifyListeners();
    try {
      if (!await writeOutputs(ifLive: ifLive)) return false;
      resetHistory();
      screens = screens == null ? null : previous;
      rate = rate == null ? null : oldRate;
      remember();
      _undo.last.restore = true;
      screens = null;
      rate = null;
      return true;
    } finally {
      savingOutputs = false;
      if (hasListeners) notifyListeners();
    }
  }

  /// After Apply: nothing waits.
  void applied() {
    if (presetEditor) {
      final before = _original;
      resetHistory();
      // Restoring a saved layout prepares a draft. No undo shortcut or
      // delayed status action may change a live screen without a new Save.
      if (before != null) {
        final current = appliedLook(before.look.id);
        final layout = appliedStage(before.stage.id);
        if (current != null && current.name == before.look.name) {
          final restore = _Snap(
            original: DisplayPreset(look: current.deepCopy(), stage: layout?.deepCopy()),
            looks: {if (looks.isNotEmpty && current != before.look) current.id: before.look},
            stages: {if (stages.isNotEmpty && layout != null && layout != before.stage) layout.id: before.stage},
            lookRenames: {}, stageRenames: {}, screens: null, rate: null, verseBreaks: const [],
            appliedLooks: const [], appliedStages: const [],
          )..restore = true;
          if (restore.looks.isNotEmpty || restore.stages.isNotEmpty) _undo.add(restore);
        }
      }
    }
    looks.clear();
    stages.clear();
    lookRenames.clear();
    stageRenames.clear();
    screens = null;
    rate = null;
    notifyListeners();
  }

  /// Undo: the editors' drafts as before the last step; when that step was an Apply, the screens get
  /// the looks and stage layouts back as they were. Returns whether an Apply was undone.
  Future<bool?> undo() => _step(_undo, _redo);
  Future<bool?> redo() => _step(_redo, _undo);

  Future<bool?> _step(List<_Snap> from, List<_Snap> to) async {
    if (from.isEmpty) return null;
    final target = from.removeLast();
    to.add(_snap(library: target.apply)..apply = target.apply);
    _original = target.original;
    _merge = null;
    looks
      ..clear()
      ..addAll(target.looks);
    stages
      ..clear()
      ..addAll(target.stages);
    lookRenames
      ..clear()
      ..addAll(target.lookRenames);
    stageRenames
      ..clear()
      ..addAll(target.stageRenames);
    screens = target.screens;
    verseBreaks = target.verseBreaks;
    rate = target.rate;
    var sent = false;
    if (target.apply) {
      for (final was in target.appliedLooks) {
        final now = appliedLook(was.id);
        if (now == null || now == was) continue;
        if (now.name != was.name) await setup.core.request(Request(renameLook: RenameLook(from: now.name, to: was.name)));
        if (was != (now.deepCopy()..name = was.name)) await setup.core.request(Request(editLook: EditLook(look: was)));
        sent = true;
      }
      for (final was in target.appliedStages) {
        final now = appliedStage(was.id);
        if (now == null || now == was) continue;
        if (now.name != was.name) {
          await setup.core.request(Request(renameStageLayout: RenameStageLayout(from: now.name, to: was.name)));
        }
        if (was != (now.deepCopy()..name = was.name)) await setup.core.request(Request(editStageLayout: EditStageLayout(layout: was)));
        sent = true;
      }
    }
    if (sent) await setup.loadLooks();
    notifyListeners();
    return target.apply || sent;
  }

  // ------------------------------------------------------------------ what waits, in words

  /// A visual change (including style, shape, opacity or ordering) always
  /// enables Save, even when there is no individual sentence for it.
  bool get hasChanges => looks.isNotEmpty || stages.isNotEmpty || lookRenames.isNotEmpty ||
      stageRenames.isNotEmpty || screens != null || rate != null;

  int get pending =>
      (screens == null ? 0 : 1) +
      (rate == null ? 0 : 1) +
      [for (final l in appliedLooks) ...lookChanges(l.id, (k, [a = '', b = '']) => k)].length +
      [for (final l in appliedStages) ...stageChanges(l.id, (k, [a = '', b = '']) => k)].length;

  bool lookWaits(String id) => looks.containsKey(id) || lookRenames.containsKey(id);
  bool stageWaits(StageLayoutInfo l) => stages.containsKey(l.id) || stageRenames.containsKey(l.name);

  /// The waiting changes of a look as lines ("Broadcast: Size 45 → 40"); [say] gives the words
  /// (a key and up to two values).
  List<String> lookChanges(String id, String Function(String key, [String a, String b]) say) {
    final a = appliedLook(id), d = looks[id];
    final out = <String>[];
    if (a == null) return out;
    if (lookRenames[id] case final to?) out.add(say('rename', a.name, to));
    if (d == null) return out;
    final names = {for (final o in setup.info.value?.screensInUse ?? const <OutputScreen>[]) o.id: o.name};
    for (final r in d.screens) {
      final o = a.screens.where((x) => x.screenId == r.screenId).firstOrNull ?? ScreenLookInfo(screenId: r.screenId, foreground: true, background: true);
      final sn = say('screen', names[r.screenId] ?? r.screenId);
      for (final (k, get) in layerFields) {
        if (get(o) != get(r)) out.add('$sn: ${say(k)} ${get(r) ? '✓' : say('off').toLowerCase()}');
      }
      if (o.design.hasMotion() != r.design.hasMotion() || o.design.motion != r.design.motion) {
        out.add('$sn · ${r.design.hasMotion() ? say('entrance', r.design.motion.entrance.value.toString()) : say('motionShared')}');
      }
      if (o.hasTemplate() != r.hasTemplate()) out.add('$sn: ${say(r.hasTemplate() ? 'oneStyle' : 'asDesigned')}');
      if (o.hasTemplate() && r.hasTemplate()) {
        for (final (j, e) in r.template.elements.indexed) {
          if (j >= o.template.elements.length) break;
          final p = o.template.elements[j];
          if (e.hasText() && p.hasText()) {
            final (x, y) = (p.text, e.text);
            if (x.size != y.size) out.add('$sn: ${say('size')} ${x.size.round()} → ${y.size.round()}');
            if (x.font != y.font) out.add('$sn: ${say('font')} ${fontLabel(y.font)}');
            if (x.allCaps != y.allCaps) out.add('$sn: ${say('caps')} ${y.allCaps ? '✓' : say('off').toLowerCase()}');
            if (!listEquals(x.color, y.color)) out.add('$sn: ${say('colour')} ${hexOf(y.color)}');
            if ((x.hasStroke() ? x.stroke.width : 0) != (y.hasStroke() ? y.stroke.width : 0)) {
              out.add('$sn: ${say('outline')} ${(x.hasStroke() ? x.stroke.width : 0).round()} → ${(y.hasStroke() ? y.stroke.width : 0).round()}');
            }
            if (!listEquals(x.rect.map((v) => v.round()).toList(), y.rect.map((v) => v.round()).toList())) {
              out.add('$sn: ${say('position')} ${y.rect.map((v) => v.round()).join(', ')}');
            } else if (x.valign != y.valign) {
              out.add('$sn: ${say('position')} ${say('vertical${y.valign.value}')}');
            }
          }
          if (e.hasImage() && p.hasImage() && e.image.path != p.image.path) {
            out.add('$sn: ${say('bandPicture')} ${e.image.path.isEmpty ? say('none') : e.image.path.split(RegExp(r'[\\/]')).last}');
          }
        }
      }
      if (o.band != r.band) out.add('$sn: ${say('band')} ${say('band${r.band.kind.value}')}');
    }
    if (a.textBackdrop != d.textBackdrop) out.add(say('behind', d.textBackdrop.value.toString()));
    if (a.entrance != d.entrance) out.add(say('entrance', d.entrance.value.toString()));
    if (a.posterDissolve != d.posterDissolve) out.add(say('posterDissolve', d.posterDissolve ? '1' : '0'));
    if (!listEquals(a.directions, d.directions) || !listEquals(a.slideMotions, d.slideMotions)) out.add(say('songProfile'));
    if (a.lyricDefault != d.lyricDefault) out.add(say('lyricDefault', d.lyricDefault ? '1' : '0'));
    if (d.entrance != Entrance.ENTRANCE_NONE && d.entrance != Entrance.ENTRANCE_OFF) {
      if (a.entranceDurationMs != d.entranceDurationMs) out.add(say('entranceTime', d.entranceDurationMs.toString()));
      if (d.entrance == Entrance.ENTRANCE_CAROUSEL &&
          (a.hasAroundOpacity() != d.hasAroundOpacity() || a.aroundOpacity != d.aroundOpacity)) {
        out.add(say('entranceAround', d.hasAroundOpacity() ? '${d.aroundOpacity}' : ''));
      }
      if (a.revealDirection != d.revealDirection && d.entrance.value >= Entrance.ENTRANCE_LINES.value) {
        out.add(say('entranceOrder', d.revealDirection.value.toString()));
      }
      if (a.afterMotion != d.afterMotion || a.motionAmount != d.motionAmount && d.afterMotion != AfterMotion.AFTER_MOTION_NONE) {
        out.add(say('entranceAfter', d.afterMotion.value.toString(), d.motionAmount.value.toString()));
      }
    }
    if (a.background != d.background) {
      out.add(say('lookBg', d.background, churchBackground(d.background, setup.looks.value?.backgrounds ?? const [])?.name ?? ''));
    }
    return out;
  }

  List<String> stageChanges(String id, String Function(String key, [String a, String b]) say) {
    final a = appliedStage(id), d = stages[id];
    final out = <String>[];
    if (a == null) return out;
    if (stageRenames[a.name] case final to?) out.add(say('rename', a.name, to));
    if (d == null) return out;
    if (a.elements.length != d.elements.length) out.add(say('elements', '${a.elements.length}', '${d.elements.length}'));
    for (final (i, e) in d.elements.indexed) {
      if (i >= a.elements.length) break;
      final p = a.elements[i];
      if (p == e) continue;
      final size = e.hasElement() && e.element.hasText() && p.hasElement() && p.element.hasText() && p.element.text.size != e.element.text.size
          ? ' · ${say('size')} ${e.element.text.size.round()}'
          : '';
      out.add('${say('element', '$i')}: ${e.rect.map((v) => v.round()).join(', ')}$size');
    }
    if (out.isEmpty && a != d) out.add(say('elements', '${a.elements.length}', '${d.elements.length}'));
    return out;
  }
}

/// The layer switches of a screen under a look: the model's ScreenLook fields, in the prototype's order.
final layerFields = <(String, bool Function(ScreenLookInfo))>[
  ('slides', (x) => x.foreground),
  ('background', (x) => x.background),
  ('props', (x) => x.props),
  ('messages', (x) => x.messages),
  ('announcements', (x) => x.announcements),
  ('liveVideo', (x) => x.liveVideo),
];

void setLayer(ScreenLookInfo x, String k, bool v) => switch (k) {
  'slides' => x.foreground = v,
  'background' => x.background = v,
  'props' => x.props = v,
  'messages' => x.messages = v,
  'announcements' => x.announcements = v,
  _ => x.liveVideo = v,
};

class _Snap {
  _Snap({
    required this.original,
    required this.verseBreaks,
    required this.looks,
    required this.stages,
    required this.lookRenames,
    required this.stageRenames,
    required this.screens,
    required this.rate,
    required this.appliedLooks,
    required this.appliedStages,
  });
  final Map<String, LookInfo> looks;
  final List<VerseBreaks> verseBreaks;
  final Map<String, StageLayoutInfo> stages;
  final Map<String, String> lookRenames, stageRenames;
  final List<OutputScreen>? screens;
  final String? rate;
  final List<LookInfo> appliedLooks;
  final List<StageLayoutInfo> appliedStages;
  final DisplayPreset? original;
  var apply = false, restore = false;
}
