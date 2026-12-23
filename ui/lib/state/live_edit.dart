import 'dart:async';

import 'package:fixnum/fixnum.dart';
import 'package:flutter/foundation.dart';

import '../api/client.dart';
import '../api/pb/api.pb.dart';
import 'show.dart';

/// A deliberate choice for the exact words that were reviewed.
enum LiveLyricApproval { showNow, nextTake }

/// Debounce ordinary edits. A lyric that has reached Live stays in the field
/// until the operator explicitly applies it, even if the show moves on.
class LiveEdits {
  LiveEdits(this.core, {this.pause = const Duration(seconds: 1), this.onFailed, this.protect, this.guardAutoSave});
  final bool Function(String id)? guardAutoSave;
  final bool Function(String id, String? slide, Presentation? replacement)? protect;
  final Core core;
  final Duration pause;

  /// The editor shows this; text the core did not take stays waiting and goes with the next flush.
  final void Function(CoreError error)? onFailed;

  final _revision = <String, Int64>{};
  final _waiting = <(String, String, int), String>{};
  final _names = <String, String>{};
  Timer? _timer;
  Future<void> _sending = Future.value();
  final _queued = <(String, List<PresentationOp>)>[];
  bool _disposed = false;
  int _generation = 0;
  int get generation => _generation;

  static final _boundary = RegExp(r'[\s.,;:!?…)\]"”’-]$');

  // A null slide holds a structural replacement and every later text edit
  // based on that shape. Other slides remain independent while typing.
  final _live = <(String, String?)>{};
  final liveDraft = ValueNotifier(false);
  final applying = ValueNotifier(false);
  bool applyingForNextTake = false;
  final _approved = <List<PresentationOp>>{};
  final _approvedMeaning = <String, LiveLyricApproval>{};
  bool liveRejected = false;

  bool heldLive(String id, String? slide) => _live.contains((id, null)) || _live.contains((id, slide));

  void _guard(String id, String? slide, [Presentation? replacement]) {
    if (checking(id) && conflict.value == null) conflict.value = _checking;
    if (heldLive(id, slide)) return;
    if ((replacement != null && _live.any((k) => k.$1 == id)) || protect?.call(id, slide, replacement) == true) {
      _live.add((id, slide));
    }
  }

  /// Recheck the debounce buffer and unsent batches when the booth changes
  /// slides. Going to the next slide must never release a previous draft.
  void protectLive() {
    if (_disposed || protect == null) return;
    for (final (id, slide, _) in _waiting.keys) {
      _guard(id, slide);
    }
    for (final MapEntry(key: id, value: p) in _replace.entries) {
      _guard(id, null, p);
    }
    for (final batch in _queued.reversed.toList()) {
      final (id, ops) = batch;
      if (_approved.contains(ops)) continue;
      for (final op in ops) {
        if (op.hasSetSlideText()) _guard(id, op.setSlideText.slideId);
        if (op.hasReplace()) _guard(id, null, op.replace);
      }
      // Keep unrelated changes in the send queue. Moving an entire mixed
      // batch back to the debounce buffer would strand those without a timer.
      bool hold(PresentationOp op) => op.hasSetSlideText() && heldLive(id, op.setSlideText.slideId) ||
          op.hasReplace() && heldLive(id, null);
      if (ops.any(hold)) {
        _restoreValues(id, ops.where(hold).toList());
        ops.removeWhere(hold);
        if (ops.isEmpty) _queued.remove(batch);
      }
    }
    _publishDraft();
  }

  void _publishDraft() {
    if (_live.isEmpty) liveRejected = false;
    liveDraft.value = _live.isNotEmpty;
  }

  /// Approval applies only to the immutable batch collected at this click.
  /// A failed send restores its values and keeps the same review gate.
  Future<bool> applyLive(String id, {LiveLyricApproval? approval}) async {
    if (applying.value || !_live.any((k) => k.$1 == id) || _blocked(id)) return false;
    applyingForNextTake = approval == LiveLyricApproval.nextTake;
    applying.value = true;
    try {
      // An unrelated pending word must keep its own safety check.
      flush();
      await _flush(approve: id, approval: approval);
      if (_disposed) return false;
      _live.removeWhere((k) => k.$1 == id && !_replace.containsKey(id) &&
          !_waiting.keys.any((box) => box.$1 == id && (k.$2 == null || box.$2 == k.$2)));
      _publishDraft();
      return !liveDraft.value && !_blocked(id);
    } finally {
      applyingForNextTake = false;
      if (!_disposed) applying.value = false;
    }
  }

  /// Undo back to the saved text does not need a second approval.
  bool retractLive(String id, String slide, int element) {
    if (applying.value || _blocked(id) || heldLive(id, null) || !_live.contains((id, slide))) return false;
    if (_waiting.remove((id, slide, element)) == null) return false;
    if (!_waiting.keys.any((k) => k.$1 == id && k.$2 == slide)) _live.remove((id, slide));
    _publishDraft();
    _idle();
    return true;
  }

  void discardLive(String id) {
    if (applying.value || _blocked(id)) return;
    _waiting.removeWhere((k, _) => k.$1 == id && heldLive(id, k.$2));
    if (heldLive(id, null)) _replace.remove(id);
    _live.removeWhere((k) => k.$1 == id);
    _publishDraft();
    _idle();
  }

  /// The revision the editor's copy of [presentationId] is at (from GetPresentation).
  void opened(String presentationId, Int64 revision) {
    _revision[presentationId] = revision;
    _checking = null;
  }
  Int64? savedRevision(String presentationId) => _revision[presentationId];

  /// The text box [element] of [slideId] now reads [text]. [finished]: the word at the cursor is done
  /// (an editor that knows the cursor says so; without it the end of [text] decides).
  void typed(String presentationId, String slideId, int element, String text, {bool? finished}) {
    _generation++;
    _waiting[(presentationId, slideId, element)] = text;
    busy.value = true;
    _when(finished ?? (text.isEmpty || _boundary.hasMatch(text)));
  }

  void _when(bool now) {
    protectLive();
    _timer?.cancel();
    if (now) {
      flush();
    } else {
      _timer = Timer(pause, flush);
    }
  }

  /// A structural edit (slides or groups added, removed or moved): the whole presentation goes as one
  /// replace, with the same timing as typing. Text waiting for it is in [p] already.
  void replace(Presentation p, {required bool finished}) {
    _generation++;
    _waiting.removeWhere((k, _) => k.$1 == p.id);
    _elements.removeWhere((k, _) => k.$1 == p.id);
    _replace[p.id] = p;
    busy.value = true;
    _when(finished);
  }

  /// The slide canvas changed [slideId]'s elements (a box moved, a style, text typed in a box). Decision
  /// E5: a drag goes when it is dropped, a nudge 1 s after the last one, typing per finished word; the
  /// caller says which with [finished].
  void elements(String presentationId, String slideId, List<Element> elements, {required bool finished}) {
    _generation++;
    _elements[(presentationId, slideId)] = [for (final e in elements) e.deepCopy()];
    busy.value = true;
    _when(finished);
  }

  final _elements = <(String, String), List<Element>>{};

  /// Whether changes to [slideId] wait to go out (the canvas keeps its own copy of them meanwhile).
  bool waitingFor(String presentationId, String slideId) =>
      _elements.containsKey((presentationId, slideId)) ||
      _queued.any((batch) => batch.$1 == presentationId &&
          batch.$2.any((op) => op.hasSetSlideElements() && op.setSlideElements.slideId == slideId));

  /// A name is editable text too. Keep only the latest value if a write fails.
  /// A pending structural edit also contains a copy of the previous title.
  Future<void> rename(String id, String name) {
    _generation++;
    _names[id] = name;
    final pending = _replace[id];
    if (pending != null) _replace[id] = pending.deepCopy()..name = name;
    busy.value = true;
    return flush();
  }

  /// Ops that go at once, after what is waiting (verified, arrangement, a suggestion).
  Future<void> send(String presentationId, List<PresentationOp> ops) {
    if (_blocked(presentationId)) return _finished();
    busy.value = true;
    flush();
    _enqueue(presentationId, List.of(ops));
    return _finished();
  }

  /// True while edits wait or are on their way: the editor says "Saving".
  final busy = ValueNotifier<bool>(false);

  bool get hasBufferedChanges => _waiting.isNotEmpty || _replace.isNotEmpty || _elements.isNotEmpty || _names.isNotEmpty;
  bool hasBufferedTitle(String id) => _names.containsKey(id);

  /// An edit to a verified song that changes a pronoun or a capital for God, held until the operator
  /// keeps it ([keep]) or puts the words back ([drop]); nothing else of that presentation is sent
  /// meanwhile.
  final confirming = ValueNotifier<({String id, List<MeaningChange> changes})?>(null);
  final _held = <String, List<PresentationOp>>{};
  final _replace = <String, Presentation>{};

  /// Structural edits and whole text boxes must never overwrite another operator's work on retry.
  final conflict = ValueNotifier<({String id, Int64 revision})?>(null);
  bool _blocked(String id) => _held.containsKey(id) || conflict.value?.id == id;

  // An edit typed during a reconnect must not race the fresh document,
  // even when its revision number happens to match the old one.
  ({String id, Int64 revision})? _checking;
  bool checking(String id) => _checking?.id == id;
  void verifyBase(String id, Int64 revision) {
    _checking = (id: id, revision: revision);
    _approvedMeaning.remove(id);
    if (busy.value || _blocked(id)) {
      _timer?.cancel();
      _restore(id, _held.remove(id) ?? const []);
      if (confirming.value?.id == id) confirming.value = null;
      conflict.value = _checking;
    }
  }

  Future<void> overwrite(String id) {
    final version = conflict.value;
    if (version == null || version.id != id) return _finished();
    opened(id, version.revision);
    conflict.value = null;
    return flush();
  }

  /// Only called after the fresh document arrived and the draft still matches the one reviewed.
  void useLatest(String id, Int64 revision) {
    if (conflict.value?.id != id) return;
    _waiting.removeWhere((key, _) => key.$1 == id);
    _elements.removeWhere((key, _) => key.$1 == id);
    _replace.remove(id);
    _names.remove(id);
    _live.removeWhere((k) => k.$1 == id);
    _publishDraft();
    opened(id, revision);
    conflict.value = null;
    _idle();
  }

  /// The operator keeps the held edit: it goes again, confirmed.
  Future<void> keep(String presentationId) {
    final ops = _held.remove(presentationId);
    confirming.value = null;
    if (ops != null) {
      final approval = _approvedMeaning.remove(presentationId);
      _enqueue(presentationId, ops, confirm: true, approved: approval != null, approval: approval);
    }
    return flush();
  }

  /// The held edit is dropped; the editor puts the words back and sends that.
  void drop(String presentationId) {
    _held.remove(presentationId);
    _approvedMeaning.remove(presentationId);
    confirming.value = null;
    _idle();
  }

  void _idle() {
    if (!_disposed && conflict.value == null && _queued.isEmpty && _held.isEmpty && !hasBufferedChanges) {
      busy.value = false;
    }
  }

  Future<void> _finished() {
    final last = _sending;
    return last.whenComplete(() {
      // A word may have finished while the previous one was on the wire.
      if (identical(last, _sending)) _idle();
    });
  }

  void _enqueue(String id, List<PresentationOp> ops, {bool confirm = false, bool approved = false, LiveLyricApproval? approval}) {
    final guarded = approval == LiveLyricApproval.nextTake ||
        approval == null && guardAutoSave?.call(id) == true;
    if (approved) _approved.add(ops);
    final batch = (id, ops);
    _queued.add(batch);
    _sending = _sending.then((_) async {
      // An earlier error or meaning prompt can return this batch to the field.
      protectLive();
      _approved.remove(ops);
      if (_queued.remove(batch)) await _edit(id, ops, confirm: confirm, guarded: guarded, approval: approval);
    });
  }

  // Preserve the newest value for each box. A later replacement already
  // contains the edits to the slides that existed before the replacement.
  void _restore(String id, List<PresentationOp> failed) {
    final later = _queued.where((b) => b.$1 == id).expand((b) => b.$2).toList();
    _queued.removeWhere((b) => b.$1 == id);
    _restoreValues(id, [...failed, ...later]);
    protectLive();
  }

  void _restoreValues(String id, List<PresentationOp> ops) {
    final rename = ops.reversed.where((op) => op.hasSetName()).firstOrNull;
    if (rename != null) _names.putIfAbsent(id, () => rename.setName);
    if (_replace.containsKey(id)) return;
    for (final op in ops.reversed) {
      if (op.hasReplace()) {
        _replace[id] = op.replace;
        break;
      } else if (op.hasSetSlideElements()) {
        final change = op.setSlideElements;
        _elements.putIfAbsent((id, change.slideId), () => change.elements);
      } else if (op.hasSetSlideText()) {
        final change = op.setSlideText;
        _waiting.putIfAbsent((id, change.slideId, change.element), () => change.text);
      }
    }
  }

  /// Sends what is waiting, one EditPresentation per presentation, in order.
  Future<void> flush() => _flush();

  Future<void> _flush({String? approve, LiveLyricApproval? approval}) {
    _timer?.cancel();
    protectLive();
    final byPresentation = <String, List<PresentationOp>>{
      for (final MapEntry(:key, value: p) in _replace.entries)
        if (!_blocked(key) && (approve == key || !heldLive(key, null))) key: [PresentationOp(replace: p)],
    };
    _replace.removeWhere((id, _) => byPresentation.containsKey(id));
    for (final MapEntry(key: (id, slide, element), value: text) in Map.of(_waiting).entries) {
      if (_blocked(id) || approve != id && heldLive(id, slide)) continue;
      _waiting.remove((id, slide, element));
      (byPresentation[id] ??= []).add(
        PresentationOp(setSlideText: SlideText(slideId: slide, element: element, text: text)),
      );
    }
    for (final MapEntry(key: (id, slide), value: els) in Map.of(_elements).entries) {
      if (_blocked(id)) continue;
      _elements.remove((id, slide));
      (byPresentation[id] ??= []).add(PresentationOp(setSlideElements: SlideElements(slideId: slide, elements: els)));
    }
    for (final MapEntry(key: id, value: name) in Map.of(_names).entries) {
      if (_blocked(id)) continue;
      _names.remove(id);
      (byPresentation[id] ??= []).add(PresentationOp(setName: name));
    }
    for (final MapEntry(key: id, value: ops) in byPresentation.entries) {
      _enqueue(id, ops, approved: approve == id, approval: approve == id ? approval : null);
    }
    return _finished();
  }

  /// Retry independent metadata once. Ask before replacing a newer version of the content.
  Future<void> _edit(String id, List<PresentationOp> ops, {
    bool retried = false, bool confirm = false, required bool guarded, LiveLyricApproval? approval,
  }) async {
    if (checking(id)) {
      if (_disposed) return;
      _restore(id, ops);
      conflict.value = _checking;
      return;
    }
    try {
      final r = await core.request(
        Request(
          editPresentation: EditPresentation(
            id: id,
            baseRevision: _revision[id] ?? Int64.ZERO,
            ops: ops,
            confirmMeaningChange: confirm,
            protectLiveLyrics: guarded ? true : null,
            saveLyricsForNextTake: approval == LiveLyricApproval.nextTake ? true : null,
          ),
        ),
      );
      _revision[id] = r.done.revision;
    } on CoreError catch (e) {
      if (_disposed) return;
      if (guarded && e.code == ErrorCode.ERROR_CODE_REJECTED && e.message == 'LIVE_LYRICS_CHANGED' &&
          ops.any((op) => op.hasReplace() || op.hasSetSlideText())) {
        liveRejected = true;
        // The booth advanced between our last telemetry and the write.
        for (final op in ops) {
          if (op.hasReplace()) _live.add((id, null));
          if (op.hasSetSlideText()) _live.add((id, op.setSlideText.slideId));
        }
        _restore(id, ops);
        return;
      }
      if (e.code == ErrorCode.ERROR_CODE_STALE_REVISION && e.currentRevision != null &&
          ops.any((op) => op.hasReplace() || op.hasSetSlideElements() || op.hasSetName() ||
              (op.hasSetSlideText() && e.currentRevision != _revision[id]))) {
        _restore(id, ops);
        conflict.value = (id: id, revision: e.currentRevision!);
        return;
      }
      if (e.code == ErrorCode.ERROR_CODE_STALE_REVISION && !retried && e.currentRevision != null
          && !ops.any((op) => op.hasApplySuggestion() || op.hasRenameLyricSection())) {
        _revision[id] = e.currentRevision!;
        return _edit(id, ops, retried: true, confirm: confirm, guarded: guarded, approval: approval);
      }
      if (e.code == ErrorCode.ERROR_CODE_CONFIRM_MEANING_CHANGE) {
        _restore(id, const []);
        if (approval != null) _approvedMeaning[id] = approval;
        _held[id] = ops;
        confirming.value = (id: id, changes: e.meaningChanges);
        return;
      }
      _restore(id, ops);
      onFailed?.call(e);
    }
  }

  /// The core corrected text this editor sent (PresentationChanged.corrections): text still waiting to
  /// go out gets the same corrections, so the next send does not bring the old spelling back. The
  /// editor's field does the same with [applyCorrections].
  void corrected(PresentationChanged c) {
    for (final key in _waiting.keys.where((k) => k.$1 == c.id).toList()) {
      final mine = c.corrections.where((x) => x.slideId == key.$2 && x.element == key.$3);
      if (mine.isNotEmpty) _waiting[key] = applyCorrections(_waiting[key]!, mine);
    }
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    busy.dispose();
    confirming.dispose();
    conflict.dispose();
    liveDraft.dispose();
    applying.dispose();
  }
}

/// [text] with [corrections] applied where their `before` still stands, the occurrence nearest to
/// where the core put `after` (typing may have gone on meanwhile).
String applyCorrections(String text, Iterable<Correction> corrections) {
  var out = text;
  for (final c in corrections) {
    if (c.before.isEmpty) continue;
    int? best;
    for (var i = out.indexOf(c.before); i >= 0; i = out.indexOf(c.before, i + 1)) {
      if (best == null || (i - c.at).abs() < (best - c.at).abs()) best = i;
    }
    if (best != null) out = out.replaceRange(best, best + c.before.length, c.after);
  }
  return out;
}
