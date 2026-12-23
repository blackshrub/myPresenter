part of 'storyboard.dart';

/// Only unique text can anchor an automatic page match. The operator can
/// compare and remap the rest, including image-only and duplicate pages.
class DeckComparison {
  DeckComparison(Doc before, Doc after, {bool corrected = false})
      : samePages = corrected && before.order.length == after.order.length {
    // The booth rebuilt the source PowerPoint. Text can change completely,
    // or become identical on two pages, without moving either page.
    if (samePages) {
      for (var i = 0; i < before.order.length; i++) {
        pairs[i] = i;
      }
      return;
    }
    Map<String, int?> unique(Doc doc) {
      final index = <String, int?>{};
      for (final ref in doc.order) {
        final key = ref.text.trim().replaceAll(RegExp(r'\s+'), ' ');
        if (key.isEmpty) {
          uncertain = true;
        } else if (index.containsKey(key)) {
          uncertain = true;
          index[key] = null;
        } else {
          index[key] = ref.index;
        }
      }
      return index;
    }

    final left = unique(before);
    final right = unique(after);
    for (final entry in left.entries) {
      final a = entry.value, b = right[entry.key];
      if (a != null && b != null) {
        pairs[a] = b;
        if (a != b) moved++;
      }
    }
    removed = before.order.length - pairs.length;
    added = after.order.length - pairs.length;
  }

  final bool samePages;
  final pairs = <int, int>{};
  int removed = 0, added = 0, moved = 0;
  bool uncertain = false;
}

class _DeckReview extends StatefulWidget {
  const _DeckReview({
    super.key,
    required this.view,
    required this.original,
    required this.card,
    required this.group,
    required this.plan,
    required this.pageId,
    required this.close,
  });
  final EditView view;
  final Doc original;
  final Item card;
  final Segment group;
  final Rundown plan;
  final String? pageId;
  final VoidCallback close;

  @override
  State<_DeckReview> createState() => _DeckReviewState();
}

class _DeckReviewState extends State<_DeckReview> {
  ShowController get c => widget.view.show;
  late final _posters = LibraryPosters(c.core);
  final _text = TextEditingController();
  final _focus = FocusNode();
  final _fonts = <String, String>{};
  final _positions = <int, _PagePositions>{};
  final _previews = <int, DeckPagePreview>{};
  late bool _layout = _layoutAvailable(c, _source);
  bool get _showLayout => _layout && _revision == null;
  bool get _sharedNavigation => _revision == null && _layoutAvailable(c, _source);
  Iterable<int> get _moved => _positions.keys.where((i) => _positions[i]!.modified);
  // A correction belongs to its original paragraph, never the current picker.
  final _corrections = <(int, int), String>{};
  final _selected = <int, int>{};
  // Live addresses each click. Object and paragraph edits address the
  // physical PowerPoint page and must retain every step on the card.
  Doc _physical(Doc doc) {
    if (!doc.order.any((ref) => isPowerPointStep(ref.slide))) return doc;
    final source = doc.presentation.deepCopy();
    for (final group in source.groups) {
      final pages = <Slide>[];
      for (final slide in group.slides) {
        if (isPowerPointStep(slide) && pages.isNotEmpty) {
          // Use the final artwork with the source page's editable text.
          pages.last.elements.first.image.path = slide.elements.first.image.path;
        } else {
          pages.add(slide);
        }
      }
      group.slides..clear()..addAll(pages);
    }
    return Doc(source, doc.revision);
  }

  late final _source = _physical(widget.original);
  late int _page = _startPage();
  int _newPage = 0;
  int? _first, _last, _paragraph;
  late var _planRevision = widget.plan.revision;
  late Doc _onCard = _source;
  late ImportDeck _confirmed;
  // A restarted booth can assign revision 1 to a different source.
  late final String _session;
  bool get _sessionChanged => _session != c.core.session;
  Timer? _delay;
  bool _saving = false, _closing = false, _discarded = false, _hasSaved = false;
  bool _planPending = false, _planConflict = false;
  bool get _native => _layoutAvailable(c, _source);
  bool get _pending => _edits() != _confirmed;
  Doc? _revision;
  String? _error;
  bool _busy = false, _confirming = false;
  DeckProgress? _preparing;

  void _progress(DeckProgress progress) {
    if (mounted) setState(() => _preparing = progress);
  }

  bool get _range => widget.card.presentation.hasSlideRange();
  bool get _modified => _fonts.isNotEmpty || _corrections.isNotEmpty || _moved.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _session = c.core.session;
    _confirmed = _edits();
  }

  bool canClose() {
    if (_busy || _confirming) return false;
    if (_discarded || !_saving && !_pending) return true;
    if (!_saving && (_invalidText != null || _error != null)) {
      unawaited(_discard());
    } else {
      _closing = true;
      _delay?.cancel();
      unawaited(_flush());
    }
    return false;
  }

  Future<void> _discard() async {
    _confirming = true;
    final s = S.of(context);
    final discard = await confirm(Overlay.of(context), title: s.editDiscardDraft,
      body: s.deckDiscardCorrections, keep: s.editKeepEditing, act: s.segDiscard, destructive: true);
    _confirming = false;
    if (!mounted || !discard) return;
    _discarded = true;
    widget.close();
  }

  // A drag is one change at pointer-up. Group keyboard nudges and typing.
  // Serialize writes, keeping the editor interactive while a save is in flight.
  void _schedule({bool typing = false}) {
    _error = null;
    _delay?.cancel();
    if (_invalidText != null || !_pending) return;
    _delay = Timer(Duration(milliseconds: typing ? 950 : 450), _flush);
  }

  Future<void> _flush() async {
    if (_saving || !mounted || _invalidText != null || !_pending) return;
    _delay?.cancel();
    final s = S.of(context);
    final request = _edits();
    final restore = !_modified;
    setState(() { _saving = true; _error = null; });
    try {
      if (!_current) {
        _error = _sessionChanged ? s.pptxSessionChanged : s.planAttachmentCardChanged;
        return;
      }
      Doc? next = _source;
      if (_native || !restore) {
        final wire = request.deepCopy();
        if (_native) {
          wire.sourceRevision = _onCard.revision;
          if (c.core.protocolMinor >= 63) wire.editSession = _session;
        }
        final response = await c.core.requestDeck(Request(importDeck: wire), (_) {});
        if (!mounted) return;
        if (_sessionChanged) {
          _error = s.editSaveUnconfirmed;
          return;
        }
        final saved = response.deckImported;
        if (_native && (saved.presentationId != _source.presentation.id || saved.revision <= _onCard.revision)) {
          _error = s.editSaveUnconfirmed;
          return;
        }
        next = await c.loadDoc(saved.presentationId);
        if (!mounted) return;
        if (_native && next?.revision != saved.revision) {
          // The acknowledgement can beat the library update on the connection.
          final result = await c.core.request(Request(getPresentation: GetPresentation(id: saved.presentationId)));
          if (!mounted) return;
          if (result.hasPresentation() && result.presentation.presentation.id == saved.presentationId) {
            next = Doc(result.presentation.presentation, result.presentation.revision);
          }
        }
        if (next != null && _native) next = _physical(next);
        _planPending = saved.planPending;
        _planConflict = saved.planConflict;
        if (_sessionChanged || next == null || !next.presentation.hasDeck() || next.order.length != _source.order.length ||
            next.revision != response.deckImported.revision) {
          _error = s.editSaveUnconfirmed;
          return;
        }
      }
      if (_native) {
        _onCard = next;
      } else if (!await _placeOnCard(next, corrected: true) || !mounted) {
        return;
      }
      _confirmed = request;
      _hasSaved = true;
    } on CoreError catch (e) {
      _error = switch (e.message) {
        'PPTX_CHANGED' => s.pptxChanged,
        'PPTX_WRITE' => s.pptxWrite,
        'PPTX_UNSUPPORTED' => s.pptxUnsupported,
        _ => e.code == ErrorCode.ERROR_CODE_REJECTED && request.paragraphs.isNotEmpty
            ? s.deckAmbiguous : s.editSaveUnconfirmed,
      };
    } catch (_) {
      _error = s.editSaveUnconfirmed;
    } finally {
      if (mounted) {
        final changed = request != _edits();
        setState(() {
          _saving = false;
          if (changed && _pending) _error = null;
          if (_error != null || _invalidText != null) _closing = false;
        });
        if (_pending && _error == null && (_closing || !(_delay?.isActive ?? false))) {
          unawaited(_flush());
        } else if (_closing && !_pending) {
          widget.close();
        }
      }
    }
  }

  String _original(int page, int paragraph) => _source.order[page].slide.sourceText.paragraphs[paragraph];

  void _selectText(int? paragraph) {
    _paragraph = paragraph;
    if (paragraph == null) {
      _selected.remove(_page);
      _text.clear();
      return;
    }
    _selected[_page] = paragraph;
    final text = _corrections[(_page, paragraph)] ?? _original(_page, paragraph);
    _text.value = TextEditingValue(text: text, selection: TextSelection(baseOffset: 0, extentOffset: text.length));
  }

  void _editText(String value) {
    final index = _paragraph;
    if (_busy || index == null) return;
    setState(() {
      _previews.clear();
      if (value.trim() == _original(_page, index).trim()) {
        _corrections.remove((_page, index));
      } else {
        _corrections[(_page, index)] = value;
      }
      _schedule(typing: true);
    });
  }

  (int, int)? get _invalidText {
    for (final p in _positions.entries) {
      for (final insert in p.value.inserts.values) {
        if (insert.hasRectangleRgb()) continue;
        final v = insert.text;
        if (v.trim().isEmpty || utf8.encode(v).length > 4096 || RegExp(r'[\x00-\x1f\x7f-\x9f]').hasMatch(v)) {
          return (p.key, -1);
        }
      }
    }
    for (final e in _corrections.entries) {
      final v = e.value.trim();
      if (v.isEmpty || utf8.encode(v).length > 4096 || RegExp(r'[\x00-\x1f\x7f-\x9f]').hasMatch(v)) return e.key;
    }
    return null;
  }

  int _startPage() {
    final original = widget.original.order.where((s) => s.slide.id == widget.pageId).firstOrNull;
    final id = original != null && isPowerPointStep(original.slide)
        ? original.slide.id.replaceFirst(RegExp(r'-b\d+$'), '') : widget.pageId;
    final at = _source.order.indexWhere((s) => s.slide.id == id);
    final problems = _risks(_source);
    return at > 0 || problems.isEmpty ? at.clamp(0, _source.order.length - 1) : problems.first;
  }

  List<int> _risks(Doc doc) {
    final deck = doc.presentation.deck;
    return {
      ...deck.reviewPages,
      ...deck.overflowPages,
      for (final f in deck.missingFonts) ...f.slides,
    }.where((p) => p > 0 && p <= doc.order.length).map((p) => p - 1).toList()..sort();
  }

  @override
  void dispose() {
    _delay?.cancel();
    _focus.dispose();
    _text.dispose();
    _posters.dispose();
    super.dispose();
  }

  bool get _current {
    final plan = widget.view.activePlan;
    return !widget.view._disposed && !_sessionChanged &&
        plan?.id == widget.plan.id &&
        plan?.revision == _planRevision &&
        plan!.segments.expand((g) => g.items).any((item) =>
            item.id == widget.card.id && item.presentation.presentationId == _onCard.presentation.id) &&
        c.lib.value.presentations[_onCard.presentation.id]?.revision == _onCard.revision &&
        widget.view.canChange &&
        c.liveControlsAvailable &&
        (_native || c.lib.value.presentations[_source.presentation.id]?.revision == _source.revision);
  }

  void _choosePage(int index) {
    setState(() {
      _page = index;
      _selectText(_selected[index]);
    });
  }

  void _chooseRevisionPage(int index) => setState(() => _newPage = index);

  void _mapRange(Doc next, {required bool corrected}) {
    final match = DeckComparison(_source, next, corrected: corrected);
    final range = widget.card.presentation.slideRange;
    int? mapped(String id) {
      final index = _source.order.indexWhere((s) => s.slide.id == id);
      return match.pairs[index];
    }

    _newPage = match.pairs[_page] ?? _page.clamp(0, next.order.length - 1);
    _first = range.hasFirstSlideId() ? mapped(range.firstSlideId) : 0;
    _last = range.hasLastSlideId() ? mapped(range.lastSlideId) : next.order.length - 1;
  }

  Future<void> _load(Future<String?> Function() getId) async {
    if (_busy) return;
    final s = S.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final id = await getId();
      if (id == null || !mounted) return;
      final next = await c.loadDoc(id);
      if (!mounted) return;
      if (!_current) {
        _error = s.planAttachmentCardChanged;
        return;
      }
      if (next == null || !next.presentation.hasDeck() || next.order.isEmpty) {
        _error = s.deckNotImported;
        return;
      }
      _mapRange(next, corrected: false);
      if (_range && !_validRange(next)) {
        _revision = next;
      } else {
        await _replaceFile(next);
      }
    } on CoreError catch (e) {
      _error = pdfImportProblem(s, e.message) ?? e.message;
    } catch (_) {
      _error = s.deckNotImported;
    } finally {
      if (mounted) setState(() { _busy = false; _preparing = null; });
    }
  }

  Future<void> _pick() => _load(() async {
    final s = S.of(context);
    if (!kIsWeb) {
      final file = await pickDeckFile(s.deckNewCopy);
      if (!mounted || file == null) return null;
      return (await c.core.requestDeck(
        Request(importDeck: ImportDeck(path: file, library: 'PPT')), _progress,
      )).deckImported.presentationId;
    }
    final transfer = widget.view.deckTransfer;
    final file = await pickWebDeck();
    if (!mounted || file == null) return null;
    if (!_current || !transfer.available || transfer.busy) {
      _error = s.deckUnavailable;
      return null;
    }
    String? id;
    await transfer.upload(
      (planId: widget.plan.id, segmentId: widget.group.id, name: widget.group.name, kind: AddTextKind.song),
      file,
      s,
      review: widget.card,
      onPreview: (r) => id = r.presentationId,
      onProgress: _progress,
    );
    _error = transfer.error;
    return id;
  });

  ImportDeck _edits({bool preview = false}) => ImportDeck(
      library: 'PPT',
      sourceId: _source.presentation.id,
      sourceRevision: _native ? (preview ? _onCard.revision : _source.revision) : null,
      editBase: _native ? _source.revision : null,
      editCard: _native && !preview ? PlanAttachmentCard(documentId: widget.plan.id, itemId: widget.card.id) : null,
      styles: [
        for (final page in _moved)
          for (final style in _positions[page]!.styles.values)
            if (!_positions[page]!.deleted.contains(style.element)) style.deepCopy()..page = page + 1,
      ],
      pageEdits: [
        // The layout applies output settings locally. A style refresh must still
        // return the original background so other edits cannot clear the override.
        if (!preview) for (final page in _moved)
          if (_positions[page]!.settings case final edit?) edit.deepCopy()..page = page + 1,
      ],
      inserts: [
        if (!preview) for (final page in _moved)
          for (final id in _positions[page]!.inserts.keys) _positions[page]!.box(id, page + 1),
      ],
      removals: [
        if (!preview) for (final page in _moved)
          for (final id in _positions[page]!.deleted) DeckRemoval(page: page + 1, element: id),
      ],
      moves: [
        if (!preview) for (final page in _moved)
          for (final entry in _positions[page]!.changes.entries)
            if (!_positions[page]!.inserts.containsKey(entry.key))
              DeckMove(page: page + 1, element: entry.key, rect: listOf(entry.value)),
      ],
      fonts: [for (final entry in _fonts.entries) FontChange(family: entry.key, replacement: entry.value)],
      paragraphs: [
        for (final MapEntry(key: (page, index), :value) in _corrections.entries)
          ParagraphChange(
            page: page + 1,
            paragraph: index,
            original: _original(page, index),
            replacement: value.trim(),
          ),
      ],
    );

  Future<DeckPagePreview> _loadObjects(int index) async {
    final cached = _previews[index];
    if (_sessionChanged) throw const FormatException();
    if (cached != null) return cached;
    // Skip pages that the operator passed through while paging rapidly.
    await Future<void>.delayed(MpTheme.of(context).dur(MpMotion.durPress));
    if (!mounted || _page != index || !_showLayout || _sessionChanged) throw const FormatException();
    final edits = _edits(preview: true);
    final response = await c.core.request(Request(getDeckPage: GetDeckPage(page: index + 1, changes: edits)),
      timeout: const Duration(seconds: 40));
    if (_sessionChanged || !response.hasDeckPage() || response.deckPage.size.length != 2) throw const FormatException();
    if (mounted && edits == _edits(preview: true)) {
      if (_previews.length >= 3) _previews.remove(_previews.keys.first);
      _previews[index] = response.deckPage;
    }
    return response.deckPage;
  }

  bool _validRange(Doc next) {
    final a = _first, b = _last;
    return a != null && b != null && a >= 0 && a <= b && b < next.order.length &&
        next.order.getRange(a, b + 1).any((p) => p.enabled);
  }

  Future<void> _replaceFile(Doc next) async {
    if (_range && !_validRange(next)) return;
    setState(() { _busy = true; _error = null; });
    final saved = await _placeOnCard(next, corrected: false);
    if (!mounted) return;
    setState(() => _busy = false);
    if (saved) widget.close();
  }

  Future<bool> _placeOnCard(Doc next, {required bool corrected}) async {
    final s = S.of(context);
    if (!_current || c.lib.value.presentations[next.presentation.id]?.revision != next.revision) {
      _error = s.planAttachmentCardChanged;
      return false;
    }
    if (corrected) _mapRange(next, corrected: true);
    if (_range && !_validRange(next)) {
      _error = s.deckReviewRange;
      return false;
    }
    final saved = await editSegments(widget.view, s, s.deckReviewSaved, (segments) {
      final card = segments.expand((g) => g.items).firstWhere((item) => item.id == widget.card.id);
      final target = card.presentation;
      if (next.presentation.id == _source.presentation.id) {
        card.presentation = widget.card.presentation.deepCopy();
        return;
      }
      target.presentationId = next.presentation.id;
      if (target.name == _source.presentation.name) target.name = next.presentation.name;
      target.clearArrangement();
      target.groupOrder.clear();
      if (_range) {
        target.slideRange = SlideRange(
          firstSlideId: next.order[_first!].slide.id,
          lastSlideId: next.order[_last!].slide.id,
        );
      }
    });
    if (!mounted) return false;
    final plan = widget.view.activePlan;
    if (!saved || plan == null || plan.id != widget.plan.id || plan.revision != _planRevision + 1 ||
        !plan.segments.expand((g) => g.items).any((item) =>
            item.id == widget.card.id && item.presentation.presentationId == next.presentation.id)) {
      _error = s.editSaveUnconfirmed;
      return false;
    }
    _onCard = next;
    _planRevision = plan.revision;
    return true;
  }

  Widget _picker(String label, Doc doc, int? page, void Function(int v) choose) => ChoiceMenu<int>(
    label: label,
    placeholder: label,
    selected: page,
    onSelect: _busy ? null : choose,
    values: [
      for (final p in doc.order)
        (
          p.index,
          '${p.index + 1}  ·  ${p.text.trim().isEmpty ? p.slide.label : p.text.replaceAll(RegExp(r"\s+"), " ")}',
        ),
    ],
    selectedLabel: page == null ? null : _sharedNavigation
        ? '${S.of(context).planSlide(page + 1)} / ${doc.order.length}'
        : '$label  ${page + 1} / ${doc.order.length}',
  );

  Widget _poster(Doc doc, int page, Widget fallback, {Widget? loading}) {
    final slide = doc.order[page];
    final path = slide.pageImage;
    return path == null
                ? fallback
                : WithLibraryPoster(
                    key: ValueKey(path),
                    cache: _posters,
                    media: MediaAsset(path: path),
                    loading: loading ?? fallback,
                    builder: (_, poster) => poster == null
                        ? fallback
                        : Semantics(
                            image: true,
                            label: slide.text,
                            child: posterImage(poster, fit: BoxFit.contain, fallback: fallback),
                          ),
                  );
  }

  Widget _picture(Doc doc, int page, String label, ValueChanged<int> choose) {
    final t = MpTheme.of(context), s = S.of(context);
    final slide = doc.order[page];
    final height = MediaQuery.sizeOf(context).height;
    final compactComparison = _revision != null && height < 650;
    final fallback = Center(
      child: Text(
        slide.text.isEmpty ? s.libraryPosterUnavailable : slide.text,
        style: t.body,
        maxLines: 5,
        overflow: TextOverflow.ellipsis,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(_sharedNavigation ? label : doc.presentation.deck.file,
          maxLines: 1, overflow: TextOverflow.ellipsis, style: _sharedNavigation ? t.bodyStrong : t.label),
        const SizedBox(height: MpSpace.s1),
        SizedBox(
          height: (height * (compactComparison ? .28 : .32)).clamp(140, 310),
          child: ColoredBox(
            color: t.c.bgMat,
            child: _poster(doc, page, fallback, loading: Center(child: Text(s.outputLoading, style: t.body))),
          ),
        ),
        if (!_sharedNavigation) ...[
          const SizedBox(height: MpSpace.s1),
          if (doc.order.length > 1)
            _navigation(s, doc, page, label, choose)
          else
            Text(label, style: t.bodyStrong),
        ],
      ],
    );
  }

  Widget _navigation(S s, Doc doc, int page, String label, ValueChanged<int> choose) => Row(
          children: [
            MpButton(
              icon: MpIcons.arrowLeft,
              tooltip: s.deckPageTip('${page == 0 ? 1 : page}'),
              onPressed: page == 0 || _busy ? null : () => choose(page - 1),
            ),
            const SizedBox(width: MpSpace.s1),
            Expanded(child: _picker(label, doc, page, choose)),
            const SizedBox(width: MpSpace.s1),
            MpButton(
              icon: MpIcons.arrowRight,
              tooltip: s.deckPageTip('${(page + 2).clamp(1, doc.order.length)}'),
              onPressed: page + 1 == doc.order.length || _busy ? null : () => choose(page + 1),
            ),
          ],
        );

  Widget _issues(Doc doc, int page, ValueChanged<int> choose) {
    final t = MpTheme.of(context), s = S.of(context);
    final deck = doc.presentation.deck;
    final risks = _risks(doc);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (deck.pictures == DeckPictures.DECK_PICTURES_RENDERER)
          Text(s.deckUnverified, style: t.body),
        if (risks.isNotEmpty) ...[
          const SizedBox(height: MpSpace.s1),
          ChoiceMenu<int>(
            label: s.deckRisks,
            placeholder: '${s.deckRisks} · ${risks.length}',
            selected: risks.contains(page) ? page : null,
            onSelect: _busy ? null : choose,
            values: [for (final i in risks) (i, s.deckIssuePage('${i + 1}'))],
          ),
        ],
        if (deck.reviewPages.contains(page + 1)) Text(s.deckComplex, style: t.body.copyWith(color: t.c.warn)),
        if (deck.overflowPages.contains(page + 1)) Text(s.deckWrap, style: t.body.copyWith(color: t.c.warn)),
        if (!deck.editableSource || _revision != null)
          for (final font in deck.missingFonts)
            if (font.slides.contains(page + 1))
              Text(s.planFindDeckFont(font.family, slideNumbers(font.slides)), style: t.body.copyWith(color: t.c.warn)),
      ],
    );
  }

  Widget _review() {
    final t = MpTheme.of(context), s = S.of(context);
    final deck = _source.presentation.deck;
    final texts = _source.order[_page].slide.sourceText.paragraphs;
    final left = [
      _picture(_onCard, _page, s.deckBefore, _choosePage),
      const SizedBox(height: MpSpace.s2),
      _issues(_source, _page, _choosePage),
      if (deck.pictures == DeckPictures.DECK_PICTURES_RENDERER && !deck.editableSource)
        Text(s.deckSourceAgain, style: t.body),
    ];
    final right = [
      if (texts.isNotEmpty) ...[
        Text(s.deckCorrectPage('${_page + 1}'), style: t.bodyStrong),
        const SizedBox(height: MpSpace.s1),
        ChoiceMenu<int>(
          key: const ValueKey('deckParagraph'),
          label: s.deckFixParagraph,
          selected: _paragraph ?? -1,
          values: [(-1, s.deckFixText), for (final (i, text) in texts.indexed) (i, text)],
          onSelect: _busy
              ? null
              : (i) => setState(() {
                  _selectText(i < 0 ? null : i);
                  if (i >= 0) _focus.requestFocus();
                }),
        ),
        MpResize(child: _paragraph == null ? const SizedBox.shrink() : Padding(
          padding: const EdgeInsets.only(top: MpSpace.s1),
          child: Row(children: [
            Expanded(child: MpTextField(
              key: const ValueKey('deckCorrectionText'), controller: _text, focusNode: _focus,
              name: s.deckFixText, readOnly: _busy, wrapLines: 3, onChanged: _editText,
              selectAllOnFocus: true,
              onEscape: widget.close,
            )),
            const SizedBox(width: MpSpace.s1),
            MpButton(icon: MpIcons.undo, kind: ButtonKind.ghost, tooltip: s.deckRestoreParagraphTip,
              onPressed: _busy || !_corrections.containsKey((_page, _paragraph!)) ? null : () => setState(() {
                _previews.clear();
                _corrections.remove((_page, _paragraph!));
                _selectText(_paragraph);
                _schedule();
                _focus.requestFocus();
              })),
          ]))),
      ],
      if (deck.missingFonts.isNotEmpty) ...[
        if (texts.isNotEmpty) const SizedBox(height: MpSpace.s4),
        Text(s.deckFixNote, style: t.label),
        for (final font in deck.missingFonts) ...[
          const SizedBox(height: MpSpace.s1),
          Row(
            children: [
              Expanded(child: Text('${font.family} · ${slideNumbers(font.slides)}', style: t.body)),
              Expanded(
                child: font.substitutes.isEmpty
                    ? Text(s.deckNoFontChoice, style: t.caption)
                    : ChoiceMenu<String>(
                        label: font.family,
                        selected: _fonts[font.family] ?? '',
                        values: [('', s.replace), for (final name in font.substitutes) (name, name)],
                        onSelect: _busy
                            ? null
                            : (v) => setState(() {
                                _previews.clear();
                                if (v.isEmpty) {
                                  _fonts.remove(font.family);
                                } else {
                                  _fonts[font.family] = v;
                                }
                                if (font.slides.isNotEmpty && !font.slides.contains(_page + 1)) {
                                  _page = (font.slides.first - 1).clamp(0, _source.order.length - 1);
                                  _selectText(_selected[_page]);
                                }
                                _schedule();
                              }),
                      ),
              ),
            ],
          ),
        ],
      ],
    ];
    Widget scroll(List<Widget> children) => SingleChildScrollView(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
    if (!deck.editableSource || right.isEmpty) return scroll(left);
    return LayoutBuilder(builder: (_, box) {
      if (box.maxWidth < 790 * t.textScale) {
        return scroll([...left, const SizedBox(height: MpSpace.s3), ...right]);
      }
      // Keep the page and page controls visible while editing long paragraphs.
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(flex: 6, child: scroll(left)),
        const SizedBox(width: MpSpace.s4),
        Expanded(flex: 5, child: scroll(right)),
      ]);
    });
  }

  Widget _rangePicker(Doc doc) {
    final s = S.of(context);
    void choose(int i, {required bool first}) {
      setState(() {
        if (first) {
          _first = i;
        } else {
          _last = i;
        }
        _newPage = i;
      });
      if (_validRange(doc)) unawaited(_replaceFile(doc));
    }
    return SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _picture(doc, _newPage, s.deckLabelNew, _chooseRevisionPage),
      const SizedBox(height: MpSpace.s2),
      Row(children: [
        Expanded(child: _picker(s.deckRangeStart, doc, _first, (i) => choose(i, first: true))),
        const SizedBox(width: MpSpace.s2),
        Expanded(child: _picker(s.deckRangeEnd, doc, _last, (i) => choose(i, first: false))),
      ]),
      const SizedBox(height: MpSpace.s2),
      _issues(doc, _newPage, _chooseRevisionPage),
    ]));
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context), s = S.of(context);
    final doc = _revision;
    final others = c.lib.value.presentations.values
        .where((p) => p.library == 'PPT' && p.id != _source.presentation.id)
        .toList();
    final invalid = doc == null ? _invalidText : null;
    final problem = _sessionChanged && _pending ? s.pptxSessionChanged : _error ?? (invalid == null ? null : invalid.$2 < 0 ? s.pptxEnterBox(invalid.$1 + 1) : s.deckInvalidParagraph('${invalid.$1 + 1}'));
    const gap = SizedBox(height: MpSpace.s2);
    final height = (MediaQuery.sizeOf(context).height * .76).clamp(540.0, 640.0);
    final editable = doc == null && _layoutAvailable(c, _source);
    Widget header = editable
        ? Row(children: [
            const DeckFormatMark('PowerPoint'),
            const SizedBox(width: MpSpace.s1),
            Expanded(child: MpTooltip(message: _source.presentation.deck.file,
              child: Text(_source.presentation.deck.file, style: t.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis))),
          ])
        : Text(doc == null ? s.deckReview : s.deckReviewRange, style: t.subtitle);
    Widget? picker;
    if (doc == null && !_showLayout) {
      if (_corrections.isNotEmpty) {
        picker = ChoiceMenu<(int, int)>(
                  key: const ValueKey('deckPendingText'),
                  label: s.deckCorrections('${_corrections.length}'),
                  placeholder: s.deckCorrections('${_corrections.length}'),
                  selected: null,
                  values: [
                    for (final e in _corrections.entries)
                      (e.key, '${s.deckPageLabel('${e.key.$1 + 1}')} · ${e.value.trim().isEmpty ? _original(e.key.$1, e.key.$2) : e.value}'),
                  ],
                  onSelect: _busy ? null : (at) {
                    setState(() {
                      _page = at.$1;
                      _selectText(at.$2);
                    });
                    _focus.requestFocus();
                  },
                );
      } else if (!_modified && others.isNotEmpty) {
        picker = ChoiceMenu<String>(
                    label: s.deckReference,
                    placeholder: s.deckReference,
                    selected: null,
                    values: [for (final p in others) (p.id, '${p.name} · ${p.slides}')],
                    onSelect: _busy || _saving || _pending ? null : (id) => _load(() async => id),
                  );
      }
    }
    if (picker != null) {
      header = editable ? picker : Row(children: [
        Expanded(child: header), const SizedBox(width: MpSpace.s1), Expanded(child: picker),
      ]);
    }
    final action = doc != null
        ? MpButton(tooltip: s.deckBackCurrentTip, label: s.deckResetReview, icon: MpIcons.arrowLeft, onPressed: _busy ? null : () => setState(() {
            _revision = null;
            _error = null;
          }))
        : MpButton(tooltip: s.deckReplaceFileTip, label: s.deckNewCopy, icon: MpIcons.upload, onPressed: _busy || _saving || _pending ? null : _pick);
    return SizedBox(height: height, child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          Expanded(child: header),
          if (editable) ...[
            const SizedBox(width: MpSpace.s2),
            SizedBox(width: (312 * t.textScale).clamp(240.0, MediaQuery.sizeOf(context).width * .44),
              child: Segmented<bool>(values: [(true, s.pptxLayout), (false, s.pptxText)], selected: _layout,
                onSelect: _busy ? null : (v) => setState(() {
                  _layout = v;
                }))),
            const SizedBox(width: MpSpace.s2),
            Expanded(child: Align(alignment: Alignment.centerRight, heightFactor: 1, child: action)),
          ] else ...[
            const SizedBox(width: MpSpace.s1),
            action,
          ],
        ]),
        gap,
        Expanded(child: MpPaneChange(depth: doc != null ? 2 : _showLayout ? 0 : 1,
          child: _showLayout ? _DeckLayout(
            key: ValueKey((_page, _positions[_page] ??= _PagePositions())),
            draft: _positions[_page]!, busy: _busy, cached: _previews[_page],
            advanced: c.core.protocolMinor >= 61,
            overflow: _onCard.presentation.deck.overflowPages.contains(_page + 1),
            editText: (index) {
              setState(() {
                _layout = false;
                _selectText(index);
              });
              _focus.requestFocus();
            },
            load: () {
              _previews.remove(_page);
              return _loadObjects(_page);
            },
            changed: ({typing = false}) => setState(() => _schedule(typing: typing)),
            poster: _poster(_source, _page, const SizedBox.shrink()),
          ) : doc == null ? _review() : _rangePicker(doc))),
        if (_sharedNavigation && _source.order.length > 1) ...[
          gap,
          _navigation(s, _source, _page, s.layoutChooseSlide, _choosePage),
        ],
        gap,
        Row(
          children: [
            Expanded(child: MpResize(alignment: Alignment.centerLeft,
              child: Align(alignment: Alignment.centerLeft, heightFactor: 1,
                child: _preparing != null ? DeckImportProgress(_preparing!)
                  : Semantics(liveRegion: true, child: Text(
                    problem ?? (_busy ? s.deckPreparing : _saving || _pending ? s.editSaving
                        : _planConflict ? s.pptxConflict : _planPending ? s.pptxPending
                        : _hasSaved ? (editable ? s.pptxSaved : s.pptxLegacy)
                        : editable ? s.pptxDraft : s.deckReviewLive),
                    style: t.caption.copyWith(color: problem == null && !_planConflict ? t.c.text2 : t.c.warn)))))),
            if (_error != null && _pending && invalid == null && !_saving && !_sessionChanged) ...[
              const SizedBox(width: MpSpace.s1),
              MpButton(tooltip: s.tryAgainTip, icon: MpIcons.reset, label: s.editReflowRetry, onPressed: _flush),
            ],
            const SizedBox(width: MpSpace.s2),
            MpButton(tooltip: s.deckReviewCloseTip, label: s.close, autofocus: true, onPressed: _busy || _closing ? null : widget.close),
          ],
        ),
      ],
    ));
  }
}

class _CanvaUpdate extends StatefulWidget {
  const _CanvaUpdate({super.key, required this.show, required this.id});
  final ShowController show;
  final String id;

  @override
  State<_CanvaUpdate> createState() => _CanvaUpdateState();
}

class _CanvaUpdateState extends State<_CanvaUpdate> {
  bool _pending = false;
  String? _failure;
  CanvaSync? _failedAt;
  DeckProgress? _capture;

  Future<void> _refresh() async {
    if (_pending || !widget.show.boothConnected || widget.show.canvaChecks.value[widget.id]?.busy == true) return;
    setState(() { _pending = true; _failure = null; });
    try {
      await widget.show.core.requestDeck(
        Request(importDeck: ImportDeck(library: 'PPT', sourceId: widget.id, refreshCanva: true)),
        (progress) { if (mounted) setState(() => _capture = progress); },
      );
    } on CoreError catch (e) {
      if (!mounted) return;
      _failure = e.message;
      _failedAt = widget.show.canvaChecks.value[widget.id];
    } finally {
      if (mounted) setState(() { _pending = false; _capture = null; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final c = widget.show;
    return Watch([c.canvaChecks, c.core.link], (context) {
      final check = c.canvaChecks.value[widget.id];
      final busy = _pending || check?.busy == true;
      final error = (check == _failedAt ? _failure : null) ?? check?.error ?? '';
      final online = c.core.link.value == Link.ok || c.core.link.value == Link.slow;
      final at = c.boothTimeOfDay((check?.checkedAt.toInt() ?? 0) * 1000);
      String two(int n) => n.toString().padLeft(2, '0');
      final time = '${two(at.hour)}.${two(at.minute)}';
      final caption = busy ? s.canvaChecking : error == 'Canva: source' ? s.canvaNoLink :
          !online || error.isNotEmpty ? s.canvaRetry : check == null ? s.canvaAuto :
          check.updated ? s.canvaUpdated(time) : s.canvaChecked(time);
      final failed = !busy && (!online || error.isNotEmpty);
      if (_pending) return CanvaImportProgress(progress: _capture, reports: c.core.protocolMinor >= 56);
      final status = Semantics(liveRegion: true, child: Row(children: [
        MpIcon(failed ? MpIcons.warn : busy ? MpIcons.clock : check == null ? MpIcons.link : MpIcons.check,
          size: 16, color: failed ? t.c.warn : t.c.accent),
        const SizedBox(width: MpSpace.s1),
        Expanded(child: Text(caption, style: t.caption.copyWith(color: failed ? t.c.warn : t.c.text2))),
      ]));
      if (error == 'Canva: source') return status;
      final update = MpButton(label: s.canvaSyncNow, tooltip: s.canvaAuto, icon: MpIcons.reset, wrapLabel: true,
        kind: ButtonKind.ghost, busy: busy, onPressed: busy || !online ? null : _refresh);
      return LayoutBuilder(builder: (context, bounds) {
        if (failed || bounds.maxWidth < 330 * t.textScale) {
          return Column(crossAxisAlignment: CrossAxisAlignment.start,
            children: [status, const SizedBox(height: MpSpace.s1), update]);
        }
        return Row(children: [
          Expanded(child: status), const SizedBox(width: MpSpace.s1),
          ConstrainedBox(constraints: BoxConstraints(maxWidth: bounds.maxWidth * .56), child: update),
        ]);
      });
    });
  }
}
