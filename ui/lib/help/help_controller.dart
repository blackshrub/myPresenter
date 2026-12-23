import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:fixnum/fixnum.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding, WidgetsBindingObserver;

import '../api/client.dart';
import '../api/pb/api.pb.dart';
import '../l10n/strings.dart';
import '../platform/profile.dart';
import '../state/show.dart';

/// The Help panel's parts, in the order the tabs show them.
enum HelpTab { emergency, ask, guide, keys }

/// Where a proposal stands. Only the operator's click moves it past [pending]; a removal asks a
/// second time ([confirming]); a newer proposal in the same conversation [replaced] it.
enum Phase { pending, confirming, running, done, failed, cancelled, replaced }

/// A proposal as its card shows it: the actions are exactly the ones the core checked and sent.
class Proposal {
  Proposal(this.p);
  final HelpProposal p;
  var phase = Phase.pending;

  /// A confirmation was open elsewhere when Run was clicked: nothing ran.
  var blocked = false;

  /// One line per action after it ran: what was done, or why not.
  final results = <({bool confirmed, String text})>[];
  bool get destructive => p.actions.any((a) => a.destructive);
  bool get open => phase == Phase.pending || phase == Phase.confirming;
}

/// One question and its answer, streamed.
class Turn {
  Turn(this.id, this.question);
  final int id;
  final String question;
  var answer = '';
  var writing = true, rewriting = false, coreLost = false;
  var problem = HelpProblem.HELP_PROBLEM_NONE;
  Proposal? proposal;
  HelpUsage? usage;
}

/// One emergency: the symptom, what the core's checks found, the fix on offer and what happened.
class EmergencyCheck {
  EmergencyCheck(this.symptom, this.label);
  final HelpSymptom symptom;
  final String label;
  var checking = true, coreLost = false;
  List<HelpCause> causes = const [];
  var at = 0;
  Proposal? fix;
  String? result;
  var fixed = false;

  /// The model, when no check explained the symptom.
  Turn? asked;

  /// Time taken by this check, independent of earlier commands.
  Duration? took;
  HelpCause? get cause => at < causes.length ? causes[at] : null;
}

/// Where the log of proposals, approvals and results goes (one JSON object per line).
/// shortcut: a file of its own beside the core's settings folder; fold into the core's log when it has one.
String helpLogPath = () {
  final env = Platform.environment;
  if (Platform.isMacOS) return '$boothFolder/help-log.jsonl';
  if (Platform.isWindows) return '${env['LOCALAPPDATA'] ?? '.'}\\myPresenter\\help-log.jsonl';
  return '${env['XDG_STATE_HOME'] ?? '${env['HOME'] ?? '.'}/.local/state'}/mypresenter/help-log.jsonl';
}();

/// The Help panel's state: the conversation, proposals and their approval, the emergency checks.
/// It never changes the show by itself: [run] is called only from the Run button.
class HelpController extends ChangeNotifier with WidgetsBindingObserver {
  HelpController(this.show, {
    required this.confirmation,
    required this.workspace,
    this.onSettingsSaved,
    Stream<HelpAnswer>? answers,
  }) {
    final source = answers ?? (show.core is HelpSource ? (show.core as HelpSource).helpAnswers : const Stream<HelpAnswer>.empty());
    _sub = source.listen(_onAnswer);
    show.core.link.addListener(_linkChanged);
    show.librarySession.addListener(_sessionChanged);
    if (!kIsWeb) WidgetsBinding.instance.addObserver(this);
  }

  final ShowController show;

  /// Not null while another part of the app waits for the operator's choice (a held change in Edit).
  final ValueListenable<Object?> confirmation;
  bool get confirmationOpen => confirmation.value != null;
  final String Function() workspace;
  final ValueChanged<SetupInfo>? onSettingsSaved;
  late final StreamSubscription<HelpAnswer> _sub;

  final open = ValueNotifier<bool>(false);
  final tab = ValueNotifier<HelpTab>(kIsWeb ? HelpTab.guide : HelpTab.ask);
  /// What the guide shows when search opened it for one topic.
  final guideSearch = ValueNotifier<String>('');
  final turns = <Turn>[];
  EmergencyCheck? emergency;

  /// The UI language, for the assistant's default and the log.
  var language = 'en';
  var _next = 1;
  final _asked = <int, Turn>{};
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    if (!kIsWeb) WidgetsBinding.instance.removeObserver(this);
    show.librarySession.removeListener(_sessionChanged);
    show.core.link.removeListener(_linkChanged);
    emergency = null;
    _asked.clear();
    _sub.cancel();
    open.dispose();
    tab.dispose();
    guideSearch.dispose();
    super.dispose();
  }

  void openAt(HelpTab t, {String topic = ''}) {
    guideSearch.value = topic;
    tab.value = t;
    open.value = true;
  }

  void newConversation() {
    for (final t in turns) {
      _asked.remove(t.id);
      if (t.proposal?.open ?? false) t.proposal!.phase = Phase.replaced;
    }
    turns.clear();
    notifyListeners();
  }

  // ------------------------------------------------------------------ asking

  // Proposals, document revisions and conversation history belong to the
  // core that supplied them. Reconnecting to the same process keeps them.
  void _sessionChanged() {
    final e = emergency;
    if (e?.fix?.open ?? false) e!.fix!.phase = Phase.replaced;
    if (e?.asked?.proposal?.open ?? false) e!.asked!.proposal!.phase = Phase.replaced;
    emergency = null;
    _asked.clear();
    newConversation();
  }

  void _linkChanged() {
    // AskHelp acknowledges receipt before the answer streams. A new
    // connection cannot finish answers that belonged to the old socket.
    if (show.boothConnected || _asked.isEmpty) return;
    for (final t in _asked.values) {
      t
        ..writing = false
        ..coreLost = true;
    }
    _asked.clear();
    notifyListeners();
  }

  /// Sends a question with the conversation so far; the answer streams into the returned turn.
  Future<Turn> ask(String question, {String statusLine = '', HelpSymptom? symptom}) async {
    final t = Turn(_next++, question);
    _asked[t.id] = t;
    final history = <HelpTurn>[];
    if (symptom == null) {
      for (final x in turns) {
        history
          ..add(HelpTurn(text: x.question))
          ..add(HelpTurn(assistant: true, text: '${x.answer}${_outcome(x.proposal)}'));
      }
      turns.add(t);
    } else {
      emergency?.asked = t;
    }
    notifyListeners();
    try {
      await show.core.request(
        Request(
          askHelp: AskHelp(
            askId: Int64(t.id),
            question: question,
            history: history,
            language: language,
            workspace: workspace(),
            statusLine: statusLine,
            symptom: symptom == null ? '' : question,
          ),
        ),
      );
    } on CoreError {
      if (_asked.remove(t.id) == null) return t;
      t
        ..writing = false
        ..coreLost = true;
      notifyListeners();
    }
    return t;
  }

  String _outcome(Proposal? p) => switch (p?.phase) {
    null => '',
    Phase.done => '\n[The operator ran the proposal.]',
    Phase.failed => '\n[The operator approved the proposal. Some actions were not confirmed.]',
    Phase.cancelled => '\n[The operator cancelled the proposal.]',
    _ => '\n[The operator did not run the proposal.]',
  };

  void _onAnswer(HelpAnswer a) {
    final t = _asked[a.askId.toInt()];
    if (t == null) return;
    if (a.restart) {
      t
        ..answer = ''
        ..rewriting = true;
    }
    t.answer += a.text;
    if (a.done) {
      _asked.remove(t.id);
      t
        ..writing = false
        ..rewriting = false
        ..problem = a.problem
        ..usage = a.hasUsage() ? a.usage : null;
      if (a.problem == HelpProblem.HELP_PROBLEM_NONE && a.hasProposal() && a.proposal.actions.isNotEmpty) {
        final proposal = Proposal(a.proposal);
        // Questions run concurrently. Use question order within this
        // conversation, even if a slower answer finishes last.
        if (turns.contains(t)) {
          for (final x in turns) {
            if (x.id < t.id && (x.proposal?.open ?? false)) x.proposal!.phase = Phase.replaced;
            if (x.id > t.id && x.proposal != null) proposal.phase = Phase.replaced;
          }
        }
        t.proposal = proposal;
        if (proposal.open) _log('proposed', proposal, {'question': t.question});
      }
    }
    notifyListeners();
  }

  // ------------------------------------------------------------------ proposals

  /// The operator clicked Run (or pressed Enter on it). Runs exactly the actions of [p], once, through
  /// the same requests the app's own buttons send.
  Future<void> run(Proposal p, S s) async {
    if (_disposed || !p.open) return;
    final session = show.librarySession.value;
    if (confirmationOpen) {
      p.blocked = true;
      _log('blocked', p, const {});
      notifyListeners();
      return;
    }
    p.blocked = false;
    if (p.destructive && p.phase == Phase.pending) {
      p.phase = Phase.confirming;
      notifyListeners();
      return;
    }
    p.phase = Phase.running;
    _log('approved', p, const {});
    notifyListeners();
    for (final a in p.p.actions) {
      if (_disposed || session != show.librarySession.value) return;
      final line = describe(s, a);
      final why = await _exec(a, s);
      p.results.add((confirmed: why == null, text: why ?? s.helpRan(line)));
      _log(why == null ? 'done' : 'failed', p, {'action': line, 'why': ?why});
      if (_disposed || session != show.librarySession.value) {
        p.phase = Phase.failed;
        return;
      }
      notifyListeners();
    }
    p.phase = p.results.every((r) => r.confirmed) ? Phase.done : Phase.failed;
    notifyListeners();
  }

  void cancel(Proposal p) {
    if (!p.open) return;
    p.phase = Phase.cancelled;
    _log('cancelled', p, const {});
    notifyListeners();
  }

  // A proposal describes one exact revision. It cannot safely undo a later
  // edit from another operator, even if the card titles still look the same.
  Future<void> _undoProposal(bool Function() current, Future<void> Function() restore) async {
    if (!current()) {
      show.say(const StatusNote(Note.planChanged));
      return;
    }
    try {
      await restore();
    } on CoreError catch (e) {
      show.say(switch (e.code) {
        ErrorCode.ERROR_CODE_STALE_REVISION => const StatusNote(Note.planChanged),
        ErrorCode.ERROR_CODE_CORE_UNAVAILABLE => const StatusNote(Note.notSent),
        _ => StatusNote(Note.refused, arg: e.message),
      });
    }
  }

  Future<String?> _changeSetting(HelpAction a, S s) async {
    if (_disposed || show.remoteReadOnly) return s.notSent;
    // SetSettings writes a complete configuration. Use the latest
    // one, including any earlier actions in this approval, and change
    // only the field whose old and new values the operator saw.
    final session = show.librarySession.value;
    final r = await show.core.request(Request(getSetup: GetSetup()));
    if (_disposed || session != show.librarySession.value || show.remoteReadOnly) return s.notSent;
    if (!r.setup.settings.hasAudio() || !a.settings.hasAudio()) return s.notSent;
    final settings = r.setup.settings.deepCopy();
    if (settings.hasApi()) settings.api.clearToken();
    final audio = settings.audio;
    final proposed = a.settings.audio;
    switch (a.name) {
      case 'audio_gain_db':
        // The core prints the shortest decimal for a protobuf float.
        final before = double.tryParse(a.target);
        if (before == null || Float32List.fromList([before]).first != audio.gainDb) return s.helpSettingChanged;
        audio.gainDb = proposed.gainDb;
      case 'audio_delay_ms':
        if (double.tryParse(a.target) != audio.delayMs) return s.helpSettingChanged;
        audio.delayMs = proposed.delayMs;
      case 'audio_output':
        if (a.target != audio.output) return s.helpSettingChanged;
        audio.output = proposed.output;
      case 'audio_ndi':
        if (a.target != audio.ndi.toString()) return s.helpSettingChanged;
        audio.ndi = proposed.ndi;
      default:
        return s.notSent;
    }
    final saved = await show.core.request(Request(setSettings: SetSettings(settings: settings)));
    if (_disposed || session != show.librarySession.value || !saved.hasSetup()) return s.notSent;
    onSettingsSaved?.call(saved.setup);
    return null;
  }

  /// One action through the app's normal path; null when it went, else why not.
  Future<String?> _exec(HelpAction a, S s) async {
    if (show.remoteReadOnly) return s.notSent;
    final previousNote = show.note.value;
    String liveFailure() {
      final note = show.note.value;
      if (note != null && note != previousNote) {
        if (note.note == Note.refused) return s.refused(note.arg);
        if (note.note == Note.planChanged) return s.planChanged;
      }
      return s.notSent;
    }
    try {
      switch (a.kind) {
        case HelpActionKind.HELP_ACTION_KIND_SET_LOOK || HelpActionKind.HELP_ACTION_KIND_SET_DISPLAY_PRESET:
          return await show.setLook(a.name) ? null : liveFailure();
        case HelpActionKind.HELP_ACTION_KIND_RESET_TIMER:
          return await show.timer(a.name, TimerOp.TIMER_OP_RESET) ? null : liveFailure();
        case HelpActionKind.HELP_ACTION_KIND_AUTO_LOOK || HelpActionKind.HELP_ACTION_KIND_AUTO_DISPLAY_PRESET:
          return await show.autoLook() ? null : liveFailure();
        case HelpActionKind.HELP_ACTION_KIND_AUTO_STAGE_LAYOUT:
          if (!await show.autoStageLayout(a.liveCommand.autoStageLayout)) return liveFailure();
        case HelpActionKind.HELP_ACTION_KIND_ADD_SCRIPTURE:
          await show.addScripture(a.scripture, a.name);
          return null;
        case HelpActionKind.HELP_ACTION_KIND_START_TIMER:
          if (!await show.timer(a.name, TimerOp.TIMER_OP_START)) return liveFailure();
        case HelpActionKind.HELP_ACTION_KIND_STAGE_MESSAGE:
          if (!await show.stageMessage(a.text)) return liveFailure();
        case HelpActionKind.HELP_ACTION_KIND_SET_STAGE_LAYOUT:
          final c = a.liveCommand.setStageLayout;
          if (!await show.setStageLayout(c.screenId, c.name)) return liveFailure();
        case HelpActionKind.HELP_ACTION_KIND_PREVIOUS:
          final target = show.previous;
          if (show.pending.value != null || target == null || target.item != show.liveItem ||
              target.index + 1 != a.position) {
            return s.helpFixChanged;
          }
          if (!await show.send(target)) return liveFailure();
        case HelpActionKind.HELP_ACTION_KIND_SHOW_SLIDE || HelpActionKind.HELP_ACTION_KIND_UNDO:
          await show.core.live(a.liveCommand);
        case HelpActionKind.HELP_ACTION_KIND_ADD_ITEM ||
            HelpActionKind.HELP_ACTION_KIND_MOVE_ITEM ||
            HelpActionKind.HELP_ACTION_KIND_REMOVE_ITEM when a.hasEditRundown():
          // a rundown changes as a whole; Undo puts the rundown back as it was (the item on air stays)
          final e = a.editRundown;
          final before = show.lib.value.rundown(e.id);
          if (before == null || before.archived || before.revision != e.baseRevision ||
              e.replace.id != e.id || show.remoteReadOnly) {
            return s.helpNotDone(s.helpReplaced);
          }
          await show.editRundown(e.replace);
          show.say(StatusNote(Note.helpDone, arg: describe(s, a), undo: true, onUndo: () => _undoProposal(
            () => !show.remoteReadOnly && show.lib.value.rundown(e.id)?.revision == before.revision + 1,
            () => show.editRundown(before),
          )));
          return null;
        case HelpActionKind.HELP_ACTION_KIND_ADD_ITEM ||
            HelpActionKind.HELP_ACTION_KIND_MOVE_ITEM ||
            HelpActionKind.HELP_ACTION_KIND_REMOVE_ITEM:
          final e = a.editPlaylist;
          final pl = show.lib.value.playlist(e.id);
          // the positions were checked against this revision: a changed playlist needs a new proposal
          if (pl == null || pl.revision != e.baseRevision || show.remoteReadOnly) return s.helpReplaced;
          if (a.kind == HelpActionKind.HELP_ACTION_KIND_REMOVE_ITEM &&
              (e.ops.isEmpty || !e.ops.first.hasRemove() || e.ops.first.remove >= pl.items.length)) {
            return s.helpNotDone(s.helpReplaced);
          }
          final removed = a.kind == HelpActionKind.HELP_ACTION_KIND_REMOVE_ITEM ? pl.items[e.ops.first.remove] : null;
          bool current(Int64 revision) => !show.remoteReadOnly && show.lib.value.playlist(e.id)?.revision == revision;
          await show.editPlaylist(e.id, e.ops, stillCurrent: () => current(e.baseRevision));
          if (removed != null) {
            final at = e.ops.first.remove;
            bool canUndo() => current(e.baseRevision + 1);
            show.say(
              StatusNote(
                Note.helpDone,
                arg: describe(s, a),
                undo: true,
                onUndo: () => _undoProposal(canUndo, () => show.editPlaylist(
                  e.id, [PlaylistOp(insert: ItemInsert(index: at, item: removed))], stillCurrent: canUndo,
                )),
              ),
            );
            return null;
          }
        case HelpActionKind.HELP_ACTION_KIND_ACCEPT_SPELLING ||
            HelpActionKind.HELP_ACTION_KIND_REJECT_SPELLING ||
            HelpActionKind.HELP_ACTION_KIND_SET_TEXT:
          await show.core.request(Request(editPresentation: a.editPresentation));
        case HelpActionKind.HELP_ACTION_KIND_SET_SETTING:
          final failure = await show.writeSettings(() => _changeSetting(a, s));
          if (failure != null) return failure;
        default:
          return s.helpNotDone(s.helpReplaced);
      }
      show.say(StatusNote(Note.helpDone, arg: describe(s, a)));
      return null;
    } on CoreError catch (e) {
      return e.code == ErrorCode.ERROR_CODE_CORE_UNAVAILABLE ? s.notSent : s.helpNotDone(e.message);
    } on StateError catch (e) {
      return s.helpNotDone(e.message);
    }
  }

  // Capture each decision immediately, but never wait for a disk flush on the emergency screen.
  Future<void> _writing = Future<void>.value();

  void _log(String event, Proposal p, Map<String, Object?> more) {
    if (kIsWeb) return;
    final file = File(helpLogPath);
    final line = jsonEncode({
      'at': DateTime.now().toIso8601String(),
      'event': event,
      'proposal': p.p.id,
      'actions': [for (final a in p.p.actions) a.toProto3Json()],
      ...more,
    });
    _writing = _writing.then((_) async {
      try {
        await file.parent.create(recursive: true);
        await file.writeAsString('$line\n', mode: FileMode.append, flush: true);
      } on FileSystemException {
        // A failed write must not block the action or later log entries.
      }
    });
  }

  @override
  Future<AppExitResponse> didRequestAppExit() async {
    await _writing;
    return AppExitResponse.exit;
  }

  // ------------------------------------------------------------------ emergency

  Future<List<HelpCause>> _causes(HelpSymptom symptom) async {
    final r = await show.core.request(Request(diagnose: Diagnose(symptom: symptom)), timeout: const Duration(seconds: 2));
    return r.diagnosis.causes;
  }

  /// Runs the core's checks for [symptom]; asks the model only when no check explains it.
  Future<void> diagnose(HelpSymptom symptom, String label, {String statusLine = ''}) async {
    final sw = Stopwatch()..start();
    final e = EmergencyCheck(symptom, label);
    emergency = e;
    notifyListeners();
    if (show.core.link.value == Link.lost) {
      e
        ..coreLost = true
        ..checking = false
        ..took = sw.elapsed;
      notifyListeners();
      return;
    }
    try {
      // A cached round-trip time cannot tell us whether the core still
      // responds. The read-only diagnosis itself checks the live link.
      e.causes = await _causes(symptom);
    } on CoreError {
      e.coreLost = true;
    }
    if (emergency != e) return;
    e
      ..checking = false
      ..took = sw.elapsed;
    if (e.causes.isNotEmpty) {
      _offer(e);
    } else if (!e.coreLost && symptom != HelpSymptom.HELP_SYMPTOM_FROZEN) {
      return askAboutEmergency(statusLine: statusLine);
    }
    notifyListeners();
  }

  /// Asks the model about the current emergency (no check explained it, or the operator wants more).
  Future<void> askAboutEmergency({String statusLine = ''}) async {
    final e = emergency;
    if (e == null || e.asked != null) return;
    await ask(e.label, statusLine: statusLine, symptom: e.symptom);
  }

  /// The fix of the first cause that has one (a cause a person must fix stays listed above it).
  void _offer(EmergencyCheck e) {
    final i = e.causes.indexWhere((c) => c.hasFix() && c.fix.actions.isNotEmpty);
    e.at = i < 0 ? 0 : i;
    final f = e.causes[e.at];
    e.fix = f.hasFix() && f.fix.actions.isNotEmpty ? Proposal(f.fix) : null;
    if (e.fix != null) _log('proposed', e.fix!, {'symptom': e.symptom.name});
    notifyListeners();
  }

  /// Runs the emergency fix, then checks that the symptom is gone (or offers the next cause).
  Future<void> runFix(S s) async {
    final e = emergency;
    final p = e?.fix;
    if (e == null || e.checking || p == null || !p.open) return;
    final fixed = e.cause!;
    // Other operators and automatic takes can change the show while Run
    // has focus. A fresh diagnosis has a new proposal ID but must still
    // describe the same cause and exactly the actions the operator saw.
    e
      ..checking = true
      ..fixed = false
      ..result = null;
    notifyListeners();
    List<HelpCause> current;
    try {
      current = await _causes(e.symptom);
    } on CoreError {
      if (emergency != e) return;
      e
        ..checking = false
        ..coreLost = true
        ..fix = null;
      notifyListeners();
      return;
    }
    if (emergency != e) return;
    e.checking = false;
    if (!p.open) {
      notifyListeners();
      return;
    }
    if (!current.any((c) => c.kind == fixed.kind && c.name == fixed.name && c.number == fixed.number &&
        c.detail == fixed.detail && listEquals(c.fix.actions, p.p.actions))) {
      p.phase = Phase.replaced;
      e
        ..fix = null
        ..causes = current
        ..result = s.helpFixChanged;
      notifyListeners();
      return;
    }
    await run(p, s);
    if (emergency != e || p.phase != Phase.done) return;
    await Future<void>.delayed(const Duration(milliseconds: 400)); // telemetry of the change
    if (emergency != e) return;
    List<HelpCause> now;
    try {
      now = await _causes(e.symptom);
    } on CoreError {
      if (emergency != e) return;
      e.result = s.helpStill;
      notifyListeners();
      return;
    }
    if (emergency != e) return;
    final still = now.any((c) => c.kind == fixed.kind ||
        fixed.kind == HelpCauseKind.HELP_CAUSE_KIND_SLIDE_CLEARED && c.kind == HelpCauseKind.HELP_CAUSE_KIND_NOTHING_ON_AIR);
    if (e.symptom == HelpSymptom.HELP_SYMPTOM_WRONG_SLIDE) {
      final target = p.p.actions.first;
      final shown = now.where((c) => c.kind == HelpCauseKind.HELP_CAUSE_KIND_ON_AIR &&
          c.name == target.name && c.number == target.position).firstOrNull;
      e
        ..fixed = shown != null
        ..result = shown == null ? s.helpStill : s.helpFixed(causeText(s, shown));
      now = [];
    } else if (still) {
      e.result = s.helpStill;
    } else if (e.symptom == HelpSymptom.HELP_SYMPTOM_SOUND) {
      final db = await _peak(const Duration(seconds: 2));
      if (emergency != e) return;
      e
        ..fixed = db != null
        ..result = db == null ? s.helpNoSoundYet : s.helpFixed(s.helpOkSound(db.round()));
    } else {
      e
        ..fixed = true
        ..result = s.helpFixed(_ok(s, fixed));
    }
    e.causes = now;
    e.fix = null;
    if (now.isNotEmpty && !still) _offer(e);
    notifyListeners();
  }

  /// The loudest level the meter shows within [within], or null when it stays below −50 dBFS.
  Future<double?> _peak(Duration within) async {
    final until = DateTime.now().add(within);
    while (DateTime.now().isBefore(until)) {
      final (l, r) = show.meter.value;
      final top = l > r ? l : r;
      if (top > -50) return top;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    return null;
  }

  String _ok(S s, HelpCause c) => switch (c.kind) {
    HelpCauseKind.HELP_CAUSE_KIND_SLIDE_CLEARED || HelpCauseKind.HELP_CAUSE_KIND_ON_AIR => s.helpOkSlide,
    HelpCauseKind.HELP_CAUSE_KIND_LOOK_HIDES => s.helpOkLook,
    HelpCauseKind.HELP_CAUSE_KIND_STAGE_EMPTY ||
    HelpCauseKind.HELP_CAUSE_KIND_LAYOUT_CLEARED => s.helpOkStage(c.fix.actions.firstOrNull?.name ?? ''),
    _ => s.helpOkGeneric,
  };

  void endEmergency() {
    _asked.remove(emergency?.asked?.id);
    final p = emergency?.fix;
    if (p != null) cancel(p);
    emergency = null;
    notifyListeners();
  }
}

/// One line of a proposal card, in STE: what the action does and what changes ("Ganti look ke Ayat.
/// Layar berubah sekarang.").
String describe(S s, HelpAction a) {
  String q(String x) => '“$x”';
  return switch (a.kind) {
    HelpActionKind.HELP_ACTION_KIND_SET_LOOK || HelpActionKind.HELP_ACTION_KIND_SET_DISPLAY_PRESET => s.helpActSetLook(q(a.name)),
    HelpActionKind.HELP_ACTION_KIND_SET_STAGE_LAYOUT => s.helpActStage(q(a.target), q(a.name)),
    HelpActionKind.HELP_ACTION_KIND_ADD_SCRIPTURE => s.helpActScripture(a.name),
    HelpActionKind.HELP_ACTION_KIND_ADD_ITEM => s.helpActAdd(q(a.name), a.position),
    HelpActionKind.HELP_ACTION_KIND_MOVE_ITEM => s.helpActMove(q(a.name), a.position),
    HelpActionKind.HELP_ACTION_KIND_REMOVE_ITEM => s.helpActRemove(q(a.name)),
    HelpActionKind.HELP_ACTION_KIND_ACCEPT_SPELLING => s.helpActAccept(a.target, a.text, q(a.name)),
    HelpActionKind.HELP_ACTION_KIND_REJECT_SPELLING => s.helpActReject(a.target, q(a.name)),
    HelpActionKind.HELP_ACTION_KIND_SET_TEXT => s.helpActText(a.position, q(a.name), a.text.replaceAll('\n', ' / ')),
    HelpActionKind.HELP_ACTION_KIND_SET_SETTING => s.helpActSetting(
      switch (a.name) {
        'audio_gain_db' => s.helpSetGain,
        'audio_delay_ms' => s.helpSetDelay,
        'audio_output' => s.helpSetOutput,
        'audio_ndi' => s.helpSetNdi,
        _ => a.name,
      },
      a.target,
      a.text,
    ),
    HelpActionKind.HELP_ACTION_KIND_START_TIMER => s.helpActStartTimer(q(a.name)),
    HelpActionKind.HELP_ACTION_KIND_RESET_TIMER => s.helpActResetTimer(q(a.name)),
    HelpActionKind.HELP_ACTION_KIND_STAGE_MESSAGE => s.helpActMessage(a.text),
    HelpActionKind.HELP_ACTION_KIND_SHOW_SLIDE => s.helpActShowSlide(a.position, q(a.name)),
    HelpActionKind.HELP_ACTION_KIND_UNDO => s.helpActUndo(q(a.name)),
    HelpActionKind.HELP_ACTION_KIND_PREVIOUS => s.helpActPrevious(a.position, q(a.name)),
    HelpActionKind.HELP_ACTION_KIND_AUTO_LOOK || HelpActionKind.HELP_ACTION_KIND_AUTO_DISPLAY_PRESET => s.helpActAutoLook(q(a.name)),
    HelpActionKind.HELP_ACTION_KIND_AUTO_STAGE_LAYOUT => s.helpActAutoStage(q(a.target), q(a.name)),
    _ => a.name,
  };
}

/// The sentence for one cause the checks found, in the UI language.
String causeText(S s, HelpCause c) {
  String q(String x) => '“$x”';
  return switch (c.kind) {
    HelpCauseKind.HELP_CAUSE_KIND_SLIDE_CLEARED => s.helpCauseCleared(q(c.name), c.number),
    HelpCauseKind.HELP_CAUSE_KIND_NOTHING_ON_AIR => s.helpCauseNothing,
    HelpCauseKind.HELP_CAUSE_KIND_LOOK_HIDES => s.helpCauseLook(q(c.name), c.detail),
    HelpCauseKind.HELP_CAUSE_KIND_NO_RECEIVER => s.helpCauseReceiver(c.name),
    HelpCauseKind.HELP_CAUSE_KIND_NO_DEVICE => s.helpCauseNoDevice,
    HelpCauseKind.HELP_CAUSE_KIND_DEVICE_MISSING => s.helpCauseDevice(c.name),
    HelpCauseKind.HELP_CAUSE_KIND_GAIN_LOW => s.helpCauseGain(c.number),
    HelpCauseKind.HELP_CAUSE_KIND_AUDIO_CLEARED => s.helpCauseAudioCleared(q(c.name)),
    HelpCauseKind.HELP_CAUSE_KIND_NOTHING_SOUNDING => s.helpCauseNothingSounding,
    HelpCauseKind.HELP_CAUSE_KIND_ON_AIR => s.helpCauseOnAir(q(c.name), c.number, c.detail),
    HelpCauseKind.HELP_CAUSE_KIND_STAGE_EMPTY => s.helpCauseStageEmpty(c.detail, q(c.name)),
    HelpCauseKind.HELP_CAUSE_KIND_NO_STAGE => s.helpCauseNoStage,
    HelpCauseKind.HELP_CAUSE_KIND_LAYOUT_CLEARED => s.helpCauseLayoutCleared(c.detail),
    _ => c.name,
  };
}

/// What the status line shows now, as the assistant reads it.
String statusLineOf(ShowController show, String Function(StatusNote) text) => show.note.value == null ? '' : text(show.note.value!);
