import 'dart:async';
import 'dart:convert';

import 'package:fixnum/fixnum.dart';
import 'package:flutter/widgets.dart' hide Element;

import '../api/client.dart';
import '../api/pb/api.pb.dart';
import '../state/live_edit.dart';
import '../state/show.dart';
import '../state/slides.dart' show SlideRef;
import 'lyrics.dart';

enum Mark { suggestion, corrected, header }

/// The lyric field: plain text with the spelling marks drawn under their words.
class LyricsField extends TextEditingController {
  var _marks = <(int, int, Mark)>[];
  VoidCallback? reveal, scrolled;
  double scrollOffset = 0;
  TextRange? activeSlide;
  TextStyle suggestionStyle = const TextStyle(), correctedStyle = const TextStyle(), headerStyle = const TextStyle();

  TextStyle activeHeaderStyle = const TextStyle();

  Iterable<(int, int, Mark)> headers(List<Section> sections) sync* {
    for (final section in sections) {
      if (section.name == null) continue;
      final end = text.indexOf('\n', section.at);
      yield (section.at, end < 0 ? text.length : end, Mark.header);
    }
  }

  void mark(List<(int, int, Mark)> marks) {
    _marks = marks;
    if (marks.length > 1) _marks.sort((a, b) => a.$1.compareTo(b.$1));
    notifyListeners();
  }

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    if (_marks.isEmpty || (withComposing && value.isComposingRangeValid)) {
      return super.buildTextSpan(context: context, style: style, withComposing: withComposing);
    }
    final active = _marks.lastIndexWhere((m) => m.$3 == Mark.header && m.$1 <= selection.extentOffset);
    final spans = <TextSpan>[];
    var at = 0;
    for (final (start, end, kind) in _marks) {
      if (start < at || end > text.length) continue;
      if (start > at) spans.add(TextSpan(text: text.substring(at, start)));
      spans.add(
        TextSpan(
          text: text.substring(start, end),
          style: switch (kind) {
            Mark.suggestion => suggestionStyle,
            Mark.corrected => correctedStyle,
            Mark.header => active >= 0 && _marks[active].$1 == start ? activeHeaderStyle : headerStyle,
          },
        ),
      );
      at = end;
    }
    if (at < text.length) spans.add(TextSpan(text: text.substring(at)));
    return TextSpan(style: style, children: spans);
  }
}

final _boundary = RegExp(r'[\s.,;:!?…)\]"”’-]');

/// The Edit workspace's state: the presentation open in the editor, its lyric text, the spelling net's
/// corrections and suggestions, and the send path. The field previews changes
/// immediately. Only an explicit approval can change live lyrics.
class EditController {
  EditController(this.show) {
    edits = LiveEdits(show.core, onFailed: _failed, protect: _protect,
      guardAutoSave: (pid) => pid == id.value && _lyricMode);
    edits.busy.addListener(_settled);
    show.air.addListener(_airChanged);
    show.core.link.addListener(edits.protectLive);
    field.addListener(_changed);
    show.onPresentationChanged = _event;
    show.onLibrarySync = _resync;
  }

  final ShowController show;
  late final LiveEdits edits;
  final field = LyricsField();
  final id = ValueNotifier<String?>(null);
  final opening = ValueNotifier<({String id, bool failed})?>(null);
  int _openSequence = 0;
  int reloadVersion = 0;

  ValueNotifier<bool> get liveDraft => edits.liveDraft;

  // Keep the source identity separate from the draft. The editor has one
  // chorus even when the booth plays it twice or uses a card-specific order.
  Doc? _stored;
  bool _lyricMode = false;
  String? get liveSlideId {
    final current = doc;
    if (current == null || current.id != show.air.value.presentationId) return null;
    return _liveSlide(_stored ?? show.doc(current.id) ?? Doc(current, Int64.ZERO))?.id;
  }

  Slide? _liveSlide(Doc? version) {
    final air = show.air.value;
    final at = air.savedSlide;
    if (at == null || version == null || air.presentationId != version.presentation.id) return null;
    return version.orderFor(air.arrangement, air.groupOrder, air.slideRange).elementAtOrNull(at)?.slide;
  }

  bool _protect(String pid, String? slide, Presentation? next) {
    if (pid != id.value || !_lyricMode) return false;
    final air = show.air.value;
    if (air.presentationId != pid || air.slide == null) return false;
    if (!show.boothConnected || show.remoteReadOnly) return true;
    final source = _liveSlide(_stored);
    if (source == null) return true;
    if (next == null) return slide == source.id;
    // When an earlier slide splits, the booth follows the source ID. Its
    // index can change without changing the words already on the screens.
    final order = Doc(next, Int64.ZERO).orderFor(air.arrangement, air.groupOrder, air.slideRange);
    return !order.any((r) => r.slide.id == source.id && r.slide == source);
  }

  void _airChanged() {
    edits.liveRejected = false;
    edits.protectLive();
  }

  bool get liveDraftOnAir {
    if (edits.liveRejected) return true;
    final air = show.air.value;
    if (air.presentationId != id.value || air.slide == null) return false;
    final source = _liveSlide(_stored);
    return source == null || edits.heldLive(air.presentationId, source.id);
  }

  bool get canSaveForNextTake {
    final current = doc;
    final source = liveSlideId;
    if (current == null || !isSongLibrary(current.library) || source == null || source.isEmpty ||
        show.core.protocolMinor < 51) {
      return false;
    }
    final air = show.air.value;
    return Doc(current, Int64.ZERO).orderFor(air.arrangement, air.groupOrder, air.slideRange)
        .any((s) => s.slide.id == source && s.slide.enabled);
  }

  /// The last correction that the operator sent to the screens, and the slide that was on air then.
  (Int64, int?)? _shown;

  /// True when the booth shows that correction, false until it does. Null without one.
  bool? get correctionOnAir {
    final air = show.air.value;
    if (_shown == null || liveDraft.value || air.presentationId != id.value || _shown != (edits.savedRevision(id.value!), air.slide)) return null;
    return air.revisedSlide == null && air.onAirRevision != null && air.onAirRevision! >= _shown!.$1;
  }

  Future<bool> applyLiveDraft({bool forNextTake = false}) async {
    final pid = id.value;
    if (pid == null || !liveDraft.value || edits.applying.value || show.remoteReadOnly ||
        !show.boothConnected || edits.conflict.value != null || edits.confirming.value != null) {
      return false;
    }
    if (forNextTake && !canSaveForNextTake) return false;
    _retry?.cancel();
    failure.value = null;
    final showNow = !forNextTake && liveDraftOnAir;
    final result = await edits.applyLive(pid, approval: forNextTake ? LiveLyricApproval.nextTake :
        showNow ? LiveLyricApproval.showNow : null);
    final revision = edits.savedRevision(pid);
    if (result && id.value == pid) _shown = showNow && revision != null ? (revision, show.air.value.slide) : null;
    return result && id.value == pid && failure.value == null;
  }

  Future<bool> cancelLiveDraft() async {
    final pid = id.value;
    final saved = _stored;
    if (pid == null || saved == null || !liveDraft.value || edits.applying.value ||
        edits.conflict.value != null || edits.confirming.value != null) {
      return false;
    }
    final cursor = field.selection.baseOffset;
    if (edits.heldLive(pid, null)) {
      final p = saved.presentation.deepCopy();
      _load(p, cursor: cursor);
    } else {
      for (final key in _known.keys) {
        if (!edits.heldLive(pid, key.$1)) continue;
        final part = _partOf(key.$1);
        if (part != null) _setPart(part, shown(_known[key]!), key);
      }
      _mark();
    }
    edits.discardLive(pid);
    if (!edits.busy.value) {
      _retry?.cancel();
      failure.value = null;
    }
    return true;
  }

  int _syncSequence = 0;
  void _resync(bool restarted) {
    final sequence = ++_syncSequence;
    final current = id.value;
    if (current == null || doc == null) return;
    final revision = show.lib.value.presentations[current]?.revision;
    if (revision == null || !restarted && revision == edits.savedRevision(current) && !edits.checking(current)) return;
    _retry?.cancel();
    edits.verifyBase(current, revision);
    if (edits.conflict.value != null) return;

    // Reuse the Live grid's request. A clean editor can follow the booth.
    // Preserve any words typed while the new copy is still in transit.
    final opening = _openSequence;
    unawaited(show.loadDoc(current).then((fresh) {
      if (sequence != _syncSequence || opening != _openSequence || current != id.value ||
          !edits.checking(current) || edits.busy.value || edits.conflict.value != null || fresh == null) {
        return;
      }
      edits.opened(current, fresh.revision);
      failure.value = null;
      reloadVersion++;
      _load(fresh.presentation.deepCopy(), cursor: field.selection.baseOffset);
      _loadSuggestions();
    }));
  }

  Future<bool> reloadConflict() async {
    final conflict = edits.conflict.value;
    if (conflict == null || conflict.id != id.value) return false;
    final sequence = _openSequence;
    final generation = edits.generation;
    try {
      final r = await show.core.request(Request(getPresentation: GetPresentation(id: conflict.id)));
      if (sequence != _openSequence || generation != edits.generation || edits.conflict.value != conflict ||
          !r.hasPresentation() || r.presentation.presentation.id != conflict.id ||
          r.presentation.revision < conflict.revision) {
        return false;
      }
      _retry?.cancel();
      failure.value = null;
      canvasSlide = null;
      orderSection.value = null;
      suggestions.value = const [];
      reloadVersion++;
      _load(r.presentation.presentation);
      edits.useLatest(conflict.id, r.presentation.revision);
      _loadSuggestions();
      return true;
    } on CoreError {
      return false;
    }
  }

  /// The structure the field maps to: groups, slides, arrangements, verified. Its words are stale; the
  /// field holds them.
  final model = ValueNotifier<Presentation?>(null);

  /// The field parsed: what the tiles show, live as the operator types.
  final sections = ValueNotifier<List<Section>>(const []);

  /// The slide under the cursor, counted over the field's slides.
  final selected = ValueNotifier<int>(0);

  /// Which occurrence the operator chose, even when a chorus repeats without a verse in between.
  final orderSection = ValueNotifier<int?>(null);
  /// Keep the same monitor when returning from its layout editor.
  final previewScreen = ValueNotifier<String?>(null);
  String? canvasSlide;
  final suggestions = ValueNotifier<List<Correction>>(const []);

  // Keep the other decisions in this review after one word is accepted (including Alt+Enter).
  void Function(Correction word, String before, String expected)? onWordDecision;
  bool _deciding = false;
  bool get explicitLyricReview => show.core.protocolMinor >= 14 && isSongLibrary(doc?.library);

  /// Corrections the core just made here, marked quietly in the field until the next ones.
  final recent = ValueNotifier<List<Correction>>(const []);

  /// Why the last edit did not reach the core, while it waits to go again.
  final failure = ValueNotifier<CoreError?>(null);
  final retrying = ValueNotifier(false);
  String? get draftTitle => _stored != null && doc?.name != _stored!.presentation.name ? doc?.name : null;

  var _text = '';

  /// The last change to the field was the core's correction: Ctrl+Z undoes it in the core (as the
  /// status line's Undo does), not only in the field, or the next send would make it again.
  var _justCorrected = false;
  bool get justCorrected => _justCorrected && recent.value.isNotEmpty;
  final _sent = <(String, int), String>{}; // what each box last went out as
  final _known = <(String, int), String>{}; // what the core last said each box holds
  Timer? _suggest, _retry;
  bool _waitingForSave = false;

  Presentation? get doc => model.value;
  bool get pictures => doc != null && !doc!.groups.any((g) => textSlides(g).isNotEmpty);

  /// Slides that are pictures, or text placed over pictures: the slide canvas edits them, not the
  /// lyric text (docs/ui/editors.md, Slide canvas).
  bool get designed =>
      doc != null && (const {'Teks rundown', 'Liturgi'}.contains(doc!.library) || pictures ||
          show.core.protocolMinor >= 23 && doc!.library == 'Ayat' && !doc!.hasBibleReference() ||
          doc!.groups.any((g) => g.slides.any((s) => s.elements.any((e) => e.hasImage() || e.hasVideo()))));

  /// The slide canvas changed [slideId]'s elements: the model shows it at once, the core gets it per
  /// decision E5 ([finished]: a drop, a field, a finished word).
  void setElements(String slideId, List<Element> elements, {required bool finished}) {
    final p = doc?.deepCopy();
    final pid = id.value;
    if (p == null || pid == null) return;
    for (final s in p.groups.expand((g) => g.slides).where((s) => s.id == slideId)) {
      s.elements
        ..clear()
        ..addAll(elements.map((e) => e.deepCopy()));
    }
    model.value = p;
    edits.elements(pid, slideId, elements, finished: finished);
  }

  /// Opens [presentationId] (fetched fresh, with its revision). Edits to the one before go first.
  Future<void> open(String presentationId) async {
    final sequence = ++_openSequence;
    if (id.value == presentationId || liveDraft.value || edits.confirming.value != null || edits.conflict.value != null) {
      opening.value = null;
      return;
    }
    // Hide the previous field before the first await. It still belongs to the previous card.
    opening.value = (id: presentationId, failed: false);
    await edits.flush();
    if (sequence != _openSequence) return;
    if (edits.busy.value || edits.confirming.value != null) {
      opening.value = null; // keep a held change in view until it is resolved
      return;
    }
    try {
      final r = await show.core.request(Request(getPresentation: GetPresentation(id: presentationId)));
      if (sequence != _openSequence) return;
      if (liveDraft.value || edits.busy.value) {
        opening.value = null;
        return;
      }
      if (!r.hasPresentation() || r.presentation.presentation.id != presentationId) {
        opening.value = (id: presentationId, failed: true);
        return;
      }
      edits.opened(presentationId, r.presentation.revision);
      canvasSlide = null;
      id.value = presentationId;
      orderSection.value = null;
      suggestions.value = const [];
      _load(r.presentation.presentation);
      _loadSuggestions();
      opening.value = null;
    } on CoreError {
      if (sequence == _openSequence) opening.value = (id: presentationId, failed: true);
    }
  }

  void cancelOpen() {
    _openSequence++;
    opening.value = null;
  }

  void close() {
    cancelOpen();
    edits.flush();
    if (liveDraft.value) return;
    id.value = null;
    model.value = null;
    _load(null);
  }

  void savedDocument(Presentation doc, Int64 revision) {
    if (id.value != doc.id || (edits.savedRevision(doc.id) ?? Int64.ZERO) > revision) return;
    edits.opened(doc.id, revision);
    _load(doc);
  }

  void _load(Presentation? p, {int? cursor}) {
    model.value = p;
    _lyricMode = isSongLibrary(p?.library) && !designed;
    _stored = _lyricMode ? Doc(p!.deepCopy(), Int64.ZERO) : null;
    if (cursor == null) field.scrollOffset = 0;
    _sent.clear();
    _known.clear();
    for (final s in [...?p?.groups.expand(textSlides)]) {
      _sent[(s.id, textBox(s))] = _known[(s.id, textBox(s))] = shown(s.elements[textBox(s)].text.text);
    }
    _text = p == null ? '' : lyricsOf(p);
    sections.value = parseLyrics(_text);
    recent.value = const [];
    field.value = TextEditingValue(
      text: _text,
      selection: TextSelection.collapsed(offset: (cursor ?? 0).clamp(0, _text.length)),
    );
    _mark();
  }

  /// Each slide of the field with its slide and text box, when the field has the model's shape.
  List<(Part, Slide, int)>? _parts() {
    final p = doc;
    if (p == null || !sameShape(p, sections.value)) return null;
    final gs = shownGroups(p);
    return [
      for (final (i, sec) in sections.value.indexed)
        for (final (k, part) in sec.slides.indexed) (part, textSlides(gs[i])[k], textBox(textSlides(gs[i])[k])),
    ];
  }

  Part? _partOf(String slideId) => _parts()?.where((x) => x.$2.id == slideId).firstOrNull?.$1;

  void _changed() {
    final v = field.value;
    final cur = v.selection.baseOffset;
    final p = doc, pid = id.value;
    final edited = p != null && pid != null && v.text != _text;
    if (edited) {
      _text = v.text;
      sections.value = parseLyrics(v.text);
    }
    // A heading belongs to its first slide. Follow the moving end of a selection,
    // including when the operator selects backwards across two sections.
    final caret = v.selection.extentOffset;
    var at = 0, index = 0;
    Part? active;
    for (final section in sections.value) {
      if (section.at > caret && active != null) break;
      for (final (i, part) in section.slides.indexed) {
        if (i > 0 && part.start > caret) break;
        active = part;
        index = at + i;
      }
      at += section.slides.length;
    }
    field.activeSlide = active == null ? null : TextRange(start: active.start, end: active.end);
    selected.value = index;
    if (!edited) return;
    if (explicitLyricReview) suggestions.value = const [];
    _justCorrected = false;
    final secs = sections.value;
    // the word at the cursor decides when it goes: at once when finished, else after the pause
    final finished = cur <= 0 || cur > v.text.length || _boundary.hasMatch(v.text[cur - 1]);
    if (sameShape(p, secs)) {
      for (final (part, slide, box) in _parts()!) {
        if (_sent[(slide.id, box)] == part.text) continue;
        _sent[(slide.id, box)] = part.text;
        if (_known[(slide.id, box)] == part.text && edits.retractLive(pid, slide.id, box)) continue;
        edits.typed(pid, slide.id, box, part.text, finished: finished);
      }
    } else {
      final next = rebuild(p, secs);
      model.value = next;
      for (final s in next.groups.expand(textSlides)) {
        _sent[(s.id, textBox(s))] = s.elements[textBox(s)].text.text;
      }
      edits.replace(next, finished: finished);
    }
    _mark();
  }

  /// Puts [text] in place of [part] in the field without sending it again, keeping the cursor where
  /// the operator had it (after the changed words when it was in them).
  void _setPart(Part part, String text, (String, int) key) {
    final old = part.text;
    var pre = 0;
    while (pre < old.length && pre < text.length && old[pre] == text[pre]) {
      pre++;
    }
    var suf = 0;
    while (suf < old.length - pre &&
        suf < text.length - pre &&
        old[old.length - 1 - suf] == text[text.length - 1 - suf]) {
      suf++;
    }
    final from = part.start + pre, to = part.end - suf, delta = text.length - old.length;
    int move(int o) => o <= from ? o : (o >= to ? o + delta : part.start + text.length - suf);
    final sel = field.selection;
    _text = field.text.replaceRange(part.start, part.end, text);
    _sent[key] = text;
    sections.value = parseLyrics(_text);
    field.value = TextEditingValue(
      text: _text,
      selection: sel.isValid
          ? TextSelection(baseOffset: move(sel.baseOffset), extentOffset: move(sel.extentOffset))
          : sel,
    );
  }

  /// An edit the core applied to the open presentation: corrections reach the field (else the next
  /// send brings the old spelling back), a change made elsewhere (Undo, a suggestion) replaces words
  /// the operator has not touched since.
  void _event(PresentationChanged c) {
    if (c.id != id.value || doc == null || edits.conflict.value?.id == c.id || edits.checking(c.id)) return;
    if (edits.hasBufferedTitle(c.id) && c.revision > (edits.savedRevision(c.id) ?? Int64.ZERO) &&
        c.ops.any((op) => op.hasReplace() || op.hasSetName())) {
      edits.verifyBase(c.id, c.revision);
      return;
    }
    if (liveDraft.value && !edits.applying.value && c.revision > (edits.savedRevision(c.id) ?? Int64.ZERO) &&
        c.ops.any((op) =>
        op.hasReplace() || op.hasSetSlideText() && edits.heldLive(c.id, op.setSlideText.slideId))) {
      edits.verifyBase(c.id, c.revision);
      return;
    }
    if (!edits.busy.value && c.revision > (edits.savedRevision(c.id) ?? Int64.ZERO) && c.ops.isNotEmpty) {
      edits.opened(c.id, c.revision);
    }
    // The core protects the word being typed only at the end of a box; the cursor may be anywhere. An
    // automatic change that touches the cursor (the space just typed at the end of a line, a word cut
    // short by the pause) stays out of the field, and the next send carries the field's text.
    final o = field.selection;
    bool atCursor(Correction x) =>
        x.auto &&
        o.isCollapsed &&
        switch (_where(x, x.before)) {
          (final a, final b) => a <= o.baseOffset && o.baseOffset <= b,
          null => false,
        };
    final kept = [
      for (final x in c.corrections)
        if (!atCursor(x)) x,
    ];
    edits.corrected(PresentationChanged(id: c.id, corrections: kept));
    for (final op in c.ops) {
      switch (op.whichOp()) {
        case PresentationOp_Op.setSlideText:
          _textOp(op.setSlideText, kept);
        case PresentationOp_Op.replace:
          _replaced(op.replace, kept);
        case PresentationOp_Op.setSlideElements:
          // as stored (spelling corrected), unless the canvas has newer changes waiting to go
          final x = op.setSlideElements;
          if (doc != null && !edits.waitingFor(c.id, x.slideId)) {
            final p = doc!.deepCopy();
            for (final s in p.groups.expand((g) => g.slides).where((s) => s.id == x.slideId)) {
              s.elements
                ..clear()
                ..addAll(x.elements);
            }
            model.value = p;
          }
        case PresentationOp_Op.setVerified:
          model.value = doc!.deepCopy()..verified = op.setVerified;
        case PresentationOp_Op.setName:
          _stored?.presentation.name = op.setName;
          model.value = doc!.deepCopy()..name = op.setName;
        case PresentationOp_Op.selectArrangement:
          final p = doc!.deepCopy();
          op.selectArrangement.isEmpty ? p.clearSelectedArrangement() : p.selectedArrangement = op.selectArrangement;
          model.value = p;
        case PresentationOp_Op.renameLyricSection:
          final p = doc!.deepCopy();
          final rename = op.renameLyricSection;
          final group = p.groups.where((g) => g.id == rename.groupId).firstOrNull;
          if (group != null) {
            group.name = rename.after;
            if (edits.busy.value && _parts() != null) {
              for (final (part, slide, element) in _parts()!) {
                p.groups.expand((g) => g.slides).firstWhere((s) => s.id == slide.id).elements[element].text.text = part.text;
              }
            }
            _load(p, cursor: field.selection.baseOffset);
          }
        default:
          break;
      }
    }
    final made = kept.where((x) => x.decidedBy != 'operator' && x.before.trim() != x.after.trim()).toList();
    if (made.isNotEmpty) {
      recent.value = made;
      _justCorrected = true;
    }
    _mark();
    _loadSuggestions();
  }

  void _textOp(SlideText st, List<Correction> all) {
    final stored = _stored?.presentation.groups.expand((g) => g.slides).where((s) => s.id == st.slideId).firstOrNull;
    final element = stored?.elements.elementAtOrNull(st.element);
    if (element != null && element.hasText()) element.text.text = st.text;
    final key = (st.slideId, st.element);
    final mine = all.where((x) => x.slideId == st.slideId && x.element == st.element).toList();
    final part = _partOf(st.slideId);
    // spaces at line ends do not count: the field may hold one the core took off (at the cursor)
    String words(String t) => shown(t).split('\n').map((l) => l.trimRight()).join('\n');
    if (part != null &&
        mine.isEmpty &&
        words(part.text) == words(_known[key] ?? '') &&
        words(part.text) != words(st.text)) {
      _setPart(part, shown(st.text), key); // changed elsewhere: the Undo of a correction, another computer
      recent.value = const [];
      _justCorrected = false;
    }
    // one at a time, so the cursor moves only with the words in front of it
    for (final c in mine) {
      final part = _partOf(st.slideId);
      final next = part == null ? null : applyCorrections(part.text, [c]);
      if (next != null && next != part!.text) _setPart(part, next, key);
    }
    _known[key] = st.text;
  }

  static String _shape(Presentation p) =>
      [for (final g in p.groups) '${g.id}:${g.slides.map((s) => s.id).join(',')}'].join('|');

  void _replaced(Presentation stored, List<Correction> all) {
    if (_lyricMode && edits.busy.value) _stored = Doc(stored.deepCopy(), Int64.ZERO);
    if (!edits.busy.value) {
      _load(stored, cursor: field.selection.baseOffset);
    } else if (_shape(stored) == _shape(doc!)) {
      model.value = stored; // our own structural edit, as stored
      for (final c in all) {
        final part = _partOf(c.slideId);
        if (part != null) _setPart(part, applyCorrections(part.text, [c]), (c.slideId, c.element));
      }
      for (final s in stored.groups.expand(textSlides)) {
        _known[(s.id, textBox(s))] = s.elements[textBox(s)].text.text;
      }
    }
  }

  void _settled() {
    if (!_waitingForSave || edits.busy.value || failure.value == null) return;
    _retry?.cancel();
    failure.value = null;
  }

  Future<void> retrySave() async {
    if (failure.value == null || retrying.value || edits.conflict.value != null || edits.confirming.value != null ||
        liveDraft.value || show.remoteReadOnly || !show.boothConnected) {
      return;
    }
    _retry?.cancel();
    retrying.value = true;
    try {
      await edits.flush();
    } finally {
      retrying.value = false;
    }
  }

  void _failed(CoreError e) {
    _waitingForSave = edits.hasBufferedChanges;
    failure.value = e;
    _retry?.cancel();
    // Commands such as accepting a suggestion have no editable draft to retry.
    // A flush sends only independent edits and preserves the Live approval gate.
    _retry = Timer(const Duration(seconds: 2), () {
      if (_waitingForSave) {
        edits.flush();
      } else {
        failure.value = null;
      }
    });
  }

  void _loadSuggestions() {
    _suggest?.cancel();
    if (explicitLyricReview || doc?.hasBibleReference() == true) return;
    _suggest = Timer(const Duration(milliseconds: 300), () async {
      final pid = id.value;
      if (pid == null) return;
      try {
        final r = await show.core.request(Request(getSuggestions: GetSuggestions(presentationId: pid)));
        if (id.value == pid) suggestions.value = r.suggestions.items;
      } on CoreError {
        suggestions.value = const []; // no spelling rules loaded, or not connected
      }
      _mark();
    });
  }

  void showLyricSuggestions(List<Correction> items) {
    suggestions.value = items;
    _mark();
    if (items.isNotEmpty) jumpToSuggestion();
  }

  Future<void> renameLyricSection(LyricSectionRename rename) => _op(PresentationOp(renameLyricSection: rename));

  /// Where [c]'s words are in the field: [before] for a suggestion, [after] for a correction made.
  (int, int)? _where(Correction c, String words) {
    final part = _partOf(c.slideId);
    if (part == null || words.isEmpty) return null;
    int? best;
    for (var i = part.text.indexOf(words); i >= 0; i = part.text.indexOf(words, i + 1)) {
      if (best == null || (i - c.at).abs() < (best - c.at).abs()) best = i;
    }
    return best == null ? null : (part.start + best, part.start + best + words.length);
  }

  void _mark() {
    field.mark([
      ...field.headers(sections.value),
      for (final s in suggestions.value)
        if (_where(s, s.before) case (final a, final b)) (a, b, Mark.suggestion),
      for (final c in recent.value)
        if (_where(c, c.after) case (final a, final b)) (a, b, Mark.corrected),
    ]);
  }

  /// The suggestion or fresh correction under the cursor, for the spelling line.
  (Correction, bool suggestion)? get atCursor {
    final o = field.selection.baseOffset;
    for (final s in suggestions.value) {
      if (_where(s, s.before) case (final a, final b) when o >= a && o <= b) return (s, true);
    }
    for (final c in recent.value) {
      if (_where(c, c.after) case (final a, final b) when o >= a && o <= b) return (c, false);
    }
    return null;
  }

  /// Alt+Enter: accepts the suggestion under the cursor, or moves the cursor to the next one.
  void acceptOrNext() {
    final here = atCursor;
    if (here != null && here.$2 && here.$1.before != here.$1.after) {
      accept(here.$1);
      return;
    }
    jumpToSuggestion();
  }

  void jumpToSuggestion() {
    final o = field.selection.baseOffset;
    final at = [for (final s in suggestions.value) ?_where(s, s.before)]..sort((a, b) => a.$1.compareTo(b.$1));
    if (at.isEmpty) return;
    final next = at.where((r) => r.$1 > o).firstOrNull ?? at.first;
    field.selection = TextSelection.collapsed(offset: next.$1);
    field.reveal?.call();
  }

  void showWord(Correction word) {
    final range = _where(word, word.before);
    if (range == null) return;
    field.selection = TextSelection.collapsed(offset: range.$1);
    field.reveal?.call();
  }

  Future<void> accept(Correction word) => _decide(word, true);
  Future<void> keepTyped(Correction word) => _decide(word, false);

  Future<void> _decide(Correction word, bool apply) async {
    if (apply && word.before == word.after) return;
    if (_deciding || edits.confirming.value != null || edits.conflict.value != null || !suggestions.value.contains(word)) return;
    final before = field.text;
    final range = _where(word, word.before);
    if (apply && range == null) return;
    final expected = apply ? before.replaceRange(range!.$1, range.$2, word.after) : before;
    final song = id.value;
    if (apply && song != null && (edits.heldLive(song, word.slideId) || _protect(song, word.slideId, null))) {
      field.value = TextEditingValue(text: expected, selection: TextSelection.collapsed(offset: range!.$1 + word.after.length));
      return;
    }
    _deciding = true;
    try {
      await _op(apply ? PresentationOp(applySuggestion: word) : PresentationOp(rejectSuggestion: word));
      if (song != id.value || failure.value != null || edits.confirming.value != null || edits.conflict.value != null ||
          !suggestions.value.contains(word) || (apply && !explicitLyricReview)) {
        return;
      }
      final delta = apply ? utf8.encode(word.after).length - utf8.encode(word.before).length : 0;
      suggestions.value = [
        for (final c in suggestions.value)
          if (c != word) delta != 0 && c.slideId == word.slideId && c.element == word.element && c.at > word.at
            ? (c.deepCopy()..at += delta) : c,
      ];
      _mark();
      onWordDecision?.call(word, before, expected);
    } finally {
      _deciding = false;
    }
  }

  /// The field gets [c]'s words back at once, where they are, so the cursor and a space typed after
  /// them stay; the core's answer then matches the field.
  void _revert(Correction c) {
    final part = _partOf(c.slideId);
    final at = _where(c, c.after);
    if (part == null || at == null) return;
    _setPart(part, part.text.replaceRange(at.$1 - part.start, at.$2 - part.start, c.before), (c.slideId, c.element));
    _mark();
  }

  bool _undoLocally(Correction c) {
    final pid = id.value;
    if (pid == null || !(edits.heldLive(pid, c.slideId) || _protect(pid, c.slideId, null))) return false;
    final part = _partOf(c.slideId);
    if (part != null) edits.typed(pid, c.slideId, c.element, part.text, finished: true);
    return true;
  }

  /// Ctrl+Z right after a correction: the core puts back what it replaced.
  Future<void> undoCorrections() async {
    recent.value.forEach(_revert);
    final ids = [for (final c in recent.value) if (!_undoLocally(c)) c.id];
    recent.value = const [];
    _justCorrected = false;
    if (show.note.value?.note == Note.corrected) show.note.value = null;
    if (ids.isNotEmpty) await _op(PresentationOp(undoCorrections: UndoCorrections(ids: ids)));
  }

  /// Puts back what one correction replaced; the core leaves that text alone in this box from then on.
  Future<void> undoCorrection(Correction c) async {
    _revert(c);
    recent.value = [...recent.value]..remove(c);
    if (!_undoLocally(c)) await _op(PresentationOp(undoCorrections: UndoCorrections(ids: [c.id])));
  }


  Future<void> rename(String name) async {
    final p = doc;
    final value = name.trim();
    if (p == null || value.isEmpty || value == p.name) return;
    model.value = p.deepCopy()..name = value;
    await edits.rename(p.id, value);
  }

  Future<void> selectArrangement(String? arrangementId) => _op(PresentationOp(selectArrangement: arrangementId ?? ''));

  /// The arrangement that plays now becomes [groupIds]; with every group playing once, a new
  /// arrangement is made and chosen. Sent with the field's words, as one structural edit.
  void arrange(List<String> groupIds) {
    final p = doc;
    if (p == null) return;
    final next = rebuild(p, parseLyrics(field.text));
    setSongOrder(next, groupIds);
    model.value = next;
    edits.replace(next, finished: true);
  }

  Future<void> _op(PresentationOp op) async {
    final pid = id.value;
    if (pid != null) await edits.send(pid, [op]);
  }

  /// The verified-song warning, answered: keep the change, or put the words back as they were.
  Future<void> keepChange() async {
    final pid = id.value;
    if (pid != null) await edits.keep(pid);
  }

  void putBack(List<MeaningChange> changes) {
    final pid = id.value, p = doc;
    if (pid == null || p == null) return;
    edits.drop(pid);
    for (final m in changes) {
      final part = _partOf(m.slideId);
      final i = part?.text.indexOf(m.after) ?? -1;
      if (part != null && i >= 0) {
        _setPart(part, part.text.replaceRange(i, i + m.after.length, m.before), (m.slideId, m.element));
      }
    }
    // as one replace: the held edit may have been structural, so its slides may not exist yet
    final next = rebuild(p, parseLyrics(field.text));
    model.value = next;
    edits.replace(next, finished: true);
    _mark();
  }

  /// Ctrl+E opens the occurrence being sung. Once the field is open, Next
  /// must not move the cursor or redirect the draft to a different verse.
  void selectLiveSlide() {
    final air = show.air.value;
    final at = air.savedSlide;
    final stored = _stored;
    if (!_lyricMode || stored == null || at == null || at < 0 || air.presentationId != id.value || liveDraft.value) {
      return;
    }
    final order = stored.orderFor(air.arrangement, air.groupOrder, air.slideRange);
    selectCardSlide(order, at);
  }

  /// A lyric has one editable source but can appear several times on a card.
  void selectCardSlide(List<SlideRef> order, int at) {
    if (!_lyricMode || at < 0 || liveDraft.value) return;
    final target = order.elementAtOrNull(at);
    if (target == null) return;
    final source = _parts()?.indexWhere((x) => x.$2.id == target.slide.id) ?? -1;
    if (source < 0) return;
    final occurrence = order.skip(1).take(at).where((r) => r.group.slides.first.id == r.slide.id).length;
    select(source, occurrence: occurrence);
    if (field.reveal == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => field.reveal?.call());
    }
  }

  /// Unique source slide for the selected lyric, regardless of how often it plays.
  String? get selectedSlideId => _parts()?.elementAtOrNull(selected.value)?.$2.id;

  void select(int index, {int? occurrence}) {
    final parts = sections.value.expand((s) => s.slides).toList();
    if (index < 0 || index >= parts.length) return;
    orderSection.value = occurrence;
    field.selection = TextSelection.collapsed(offset: parts[index].start);
    field.reveal?.call();
  }

  void dispose() {
    _openSequence++;
    show.air.removeListener(_airChanged);
    show.core.link.removeListener(edits.protectLive);
    opening.dispose();
    orderSection.dispose();
    previewScreen.dispose();
    edits.busy.removeListener(_settled);
    _suggest?.cancel();
    _retry?.cancel();
    edits.flush();
    if (show.onPresentationChanged == _event) show.onPresentationChanged = null;
    if (show.onLibrarySync == _resync) show.onLibrarySync = null;
    edits.dispose();
    field.dispose();
  }
}

/// The request that saves [p] as a new presentation: a replace at revision 0.
Request saveNew(Presentation p) => Request(
  editPresentation: EditPresentation(
    id: p.id,
    baseRevision: Int64.ZERO,
    ops: [PresentationOp(replace: p)],
  ),
);
