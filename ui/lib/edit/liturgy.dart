part of 'paste.dart';

/// The only editable text is the script. Each cut is an offset within one
/// audience slide, never a global slide index or a second copy of the script.
class _ReadingPage {
  _ReadingPage(this.role, this.lines, [Iterable<int>? saved]) {
    cuts.addAll(saved?.where((i) => i > 0 && i < lines.length) ?? [for (var i = 2; i < lines.length; i += 2) i]);
  }

  final String? role;
  final List<String> lines;
  // Offsets into the original text. A role on its own line is part of
  // the first phrase and an inherited role does not consume any input.
  final offsets = <int>[];
  final cuts = <int>{};
  List<int> get starts => [0, ...(cuts.toList()..sort())];
  String get text => lines.join('\n');
  int get count => cuts.length + 1;
  Iterable<String> get parts sync* {
    var first = 0;
    for (final end in [...starts.skip(1), lines.length]) {
      yield lines.sublist(first, end).join('\n');
      first = end;
    }
  }
}

final _speaker = RegExp(r'^(Pemimpin|Jemaat|Bersama|Leader|Congregation|All)\s*:', caseSensitive: false);

List<String> _readingLines(String text) {
  final lines = const LineSplitter().convert(text);
  // A role on its own line belongs with the first words of the response.
  if (lines.length > 1 && lines.first.trim().replaceFirst(_speaker, '').isEmpty) {
    lines[0] = '${lines[0]}\n${lines.removeAt(1)}';
  }
  return lines;
}

List<_ReadingPage> _parseReading(String text, List<_ReadingPage> previous) {
  final pages = <_ReadingPage>[];
  final lines = <String>[];
  String? role;
  final offsets = <int>[];
  var cursor = 0;
  void finish() {
    if (lines.isEmpty) return;
    final body = lines.join('\n');
    final units = _readingLines(body);
    final old = previous.elementAtOrNull(pages.length);
    final same = old?.text == body ? old : previous.where((p) => p.text == body).firstOrNull;
    final cuts = same?.cuts ?? (old?.lines.length == units.length && role == old?.role ? old?.cuts : null);
    if (units.length < lines.length) offsets.removeAt(1);
    pages.add(_ReadingPage(role, units, cuts)..offsets.addAll(offsets));
    offsets.clear();
    lines.clear();
  }

  for (final line in const LineSplitter().convert(text)) {
    if (line.trim().isEmpty) {
      finish();
      continue;
    }
    final match = _speaker.matchAsPrefix(line.trimLeft());
    final start = text.indexOf(line, cursor);
    cursor = start + line.length;
    if (match != null) {
      finish();
      role = match.group(1);
    }
    if (lines.isEmpty && match == null && role != null) {
      lines.add('$role:');
      offsets.add(start);
    }
    offsets.add(start);
    lines.add(line);
  }
  finish();
  return pages;
}

Slide _broadcastPart(String id, String text, String? role) {
  final slide = _textSlide(id, text, role: role);
  final box = slide.elements.single.text;
  box.rect
    ..clear()
    ..addAll([140, 760, 1640, 240]);
  box.shadow = pb.Shadow(color: [0, 0, 0, .9], offset: [0, 2], blur: 4);
  return slide;
}

class LiturgyPane extends StatefulWidget {
  const LiturgyPane({
    super.key,
    required this.setup,
    this.media,
    this.segment,
    required this.save,
    required this.onClose,
    this.draftTitle,
    this.draftText,
    this.validateTarget,
    this.initial,
    this.initialSlide,
    this.initialScreen,
    this.onPreviewSaved,
    this.upcoming,
    this.revision,
    this.item,
    this.onUpdated,
  });
  final SetupController setup;
  final SegmentMedia? media;
  final String? segment;
  final Future<void> Function(Presentation, String) save;
  final VoidCallback onClose;
  final String? draftTitle, draftText;
  final VoidCallback? validateTarget;
  final Presentation? initial;
  final String? initialSlide, initialScreen;
  final DraftPreviewSaved? onPreviewSaved;
  final OutputCue? upcoming;
  final Int64? revision;
  final PresentationItem? item;
  final void Function(Presentation, Int64)? onUpdated;

  /// Do not reinterpret an imported document, slide design or arrangement as
  /// a reading. Ordinary authored pages may opt into the split editor.
  static bool canOpen(Presentation doc) {
    if (doc.library != 'Liturgi' || doc.groups.isEmpty) return false;
    if (doc.liturgyScreenId.isNotEmpty) return true;
    if (doc.groups.length != 1 || doc.arrangements.isNotEmpty || doc.groups.single.slides.isEmpty) return false;
    final group = doc.groups.single;
    if (group.name.isNotEmpty || group.color.isNotEmpty) return false;
    for (final slide in group.slides) {
      final text = slide.elements.firstOrNull?.text.text ?? '';
      if (text.trim().isEmpty) return false;
      final expected = _textSlide(slide.id, text, role: slide.hasLabel() ? slide.label : null);
      // A proto3 server omits an explicitly selected default enum on the wire.
      if (!slide.elements.first.text.hasScale()) expected.elements.first.text.clearScale();
      if (slide != expected) return false;
    }
    return true;
  }

  @override
  State<LiturgyPane> createState() => LiturgyPaneState();
}

class LiturgyPaneState extends State<LiturgyPane> {
  final _title = TextEditingController();
  final _text = TextEditingController();
  final _titleFocus = FocusNode(debugLabel: 'liturgy title');
  final _textFocus = FocusNode(debugLabel: 'liturgy text');
  final _itemId = newId();
  late final _id = widget.initial?.id ?? newId();
  late var _revision = widget.revision ?? Int64.ZERO;
  var _pages = <_ReadingPage>[];
  String? _lastSaved;
  Presentation? _saved;
  ({Presentation draft, String source})? _unconfirmed;
  String? _problem;
  String _previewText = '';
  String _screen = '';
  int _page = 0, _part = 0;
  final _zoomButton = FocusNode(debugLabel: 'Reading preview');
  final _thumbnails = ScrollController();
  late String? _previewScreen = widget.initialScreen;
  bool _zoomed = false, _closing = false;
  bool _busy = false, _showParts = false;
  bool get _split => _screen.isNotEmpty;
  int get _index => _split ? _pages.take(_page).fold(_part, (n, p) => n + p.count) : _page;
  bool get _canPreview =>
      widget.setup.core.protocolMinor >= 23 &&
      widget.setup.looks.value != null &&
      widget.setup.show.lib.value.screens.isNotEmpty &&
      !_missing &&
      _pages.isNotEmpty;
  bool get _modern => widget.setup.core.protocolMinor >= 41;
  bool get _locked {
    final air = widget.setup.show.air.value;
    return widget.initial != null && air.presentationId == _id && air.slide != null;
  }

  int get _total => _pages.fold(0, (n, p) => n + p.count);
  List<List<int>> get _cuts => [for (final p in _pages) p.starts.skip(1).toList()];
  String get _source => jsonEncode([_title.text.trim(), _text.text, _screen, if (_split) _cuts]);

  List<ScreenInfo> get _targets {
    final lib = widget.setup.show.lib.value;
    final main = programScreen(lib);
    return lib.screens.where((s) => !s.stage && s.id != main?.id && s.name != 'BG Only').toList();
  }

  @override
  void initState() {
    super.initState();
    final doc = widget.initial;
    if (doc != null) {
      _screen = doc.liturgyScreenId;
      _title.text = doc.name;
      for (final group in doc.groups) {
        if (_split) {
          final lines = <String>[], cuts = <int>[];
          for (final slide in group.slides) {
            if (lines.isNotEmpty) cuts.add(lines.length);
            lines.addAll(_readingLines(slide.elements.first.text.text));
          }
          _pages.add(_ReadingPage(group.slides.first.label.isEmpty ? null : group.slides.first.label, lines, cuts));
        } else {
          for (final slide in group.slides) {
            _pages.add(_ReadingPage(slide.label.isEmpty ? null : slide.label, _readingLines(slide.elements.first.text.text)));
          }
        }
      }
      _text.text = _pages.map((p) => p.text).join('\n\n');
      var offset = 0;
      for (final page in _pages) {
        for (final line in page.lines) {
          page.offsets.add(offset);
          offset += line.length + 1;
        }
        offset++;
      }
      final selected = widget.initialSlide;
      if (selected != null) {
        for (final (i, group) in doc.groups.indexed) {
          final part = group.slides.indexWhere((slide) => slide.id == selected);
          if (part < 0) continue;
          _page = _split ? i : part;
          _part = _split ? part : 0;
          break;
        }
      }
      _lastSaved = _source;
      _saved = doc;
    } else {
      _title.text = widget.draftTitle ?? '';
      _text.text = widget.draftText ?? '';
      final old = widget.setup.show.recovery?.read('compose');
      _title.value = readDraftField(old?['title']) ?? _title.value;
      _text.value = readDraftField(old?['text']) ?? _text.value;
      _pages = _parseReading(_text.text, []);
      if (old?['screen'] case final String target) _screen = target;
      if (old?['cuts'] case final List<dynamic> cuts) {
        for (final (i, page) in _pages.indexed) {
          if (cuts.elementAtOrNull(i) case final List<dynamic> offsets) {
            page.cuts
              ..clear()
              ..addAll(offsets.whereType<int>().where((n) => n > 0 && n < page.lines.length));
          }
        }
      }
      _title.addListener(_remember);
      if (widget.draftText != null && old == null) _lastSaved = _source;
    }
    _showParts = _split && _pages.isNotEmpty;
    _zoomed =
        _previewScreen != null &&
        _previewScreen != programScreen(widget.setup.show.lib.value)?.id &&
        (!_split || _previewScreen != _screen);
    _previewText = _text.text;
    _text.addListener(_changed);
    if (_showParts) {
      if (_page != 0 || _part != 0) _revealPage();
      return;
    }
    if (_page != 0) {
      _goToText();
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) (_text.text.isEmpty ? _titleFocus : _textFocus).requestFocus();
      });
    }
  }

  void _goToText() {
    if (_showParts) setState(() => _showParts = false);
    final page = _pages.elementAtOrNull(_page);
    final start = _split ? page?.starts.elementAtOrNull(_part) : 0;
    _text.selection = TextSelection.collapsed(offset: page?.offsets.elementAtOrNull(start ?? 0) ?? 0);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_showParts) _textFocus.requestFocus();
    });
  }

  void _remember() {
    if (widget.initial != null) return;
    widget.setup.show.recovery?.set('compose', {
      'title': draftField(_title),
      'text': draftField(_text),
      'screen': _screen,
      'cuts': _cuts,
    });
  }

  void _changed() {
    final wasEmpty = _pages.isEmpty;
    if (_previewText != _text.text) {
      _previewText = _text.text;
      final pages = _parseReading(_previewText, _pages);
      setState(() {
        _pages = pages;
        if (_pages.isEmpty) _zoomed = false;
        if (_page >= _pages.length) _page = _pages.isEmpty ? 0 : _pages.length - 1;
        if (_pages.isEmpty || _part >= _pages[_page].count) _part = 0;
      });
    }
    // Keep the first slide in view on a bulk paste. While editing, follow
    // the caret even when only its position has changed.
    final caret = _text.selection.extentOffset;
    if (!wasEmpty && !_showParts && _textFocus.hasFocus && caret >= 0 && _pages.isNotEmpty) {
      final page = _pages.lastIndexWhere((p) => p.offsets.first <= caret).clamp(0, _pages.length - 1);
      final current = _pages[page];
      final part = _split
          ? current.starts.lastIndexWhere((i) => current.offsets[i] <= caret).clamp(0, current.count - 1)
          : 0;
      if (_page != page || _part != part) _select(page, part);
    }
    _remember();
  }

  void _target(String value) {
    setState(() {
      _screen = value;
      _showParts = _split && _pages.isNotEmpty;
      if (!_split) _part = 0;
    });
    if (_showParts) _revealPage();
    _remember();
  }

  final _currentPage = GlobalKey();

  void _resize(int part, int length) {
    if (_busy) return;
    final page = _pages[_page];
    final offsets = [...page.starts, page.lines.length];
    final start = offsets[part], end = start + length;
    if (length < 1 || end > page.lines.length) return;
    setState(() {
      page.cuts.remove(offsets[part + 1]);
      page.cuts.removeWhere((n) => n > start && n <= end);
      if (end < page.lines.length) page.cuts.add(end);
      _part = part;
    });
    _remember();
  }

  void _select(int page, int part) {
    final changed = _page != page;
    setState(() {
      _page = page;
      _part = part;
    });
    if (changed) _revealPage();
  }

  void _revealPage() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_currentPage.currentContext case final ctx?) {
        // Follow the selection inside the parts list, without scrolling the
        // editor's own tabs or preview controls out of the window.
        final position = Scrollable.of(ctx).position;
        final row = ctx.findRenderObject()!;
        position.ensureVisible(row, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
        position.ensureVisible(row, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart);
      }
    });
  }

  Presentation _document({bool preview = false}) {
    String id(String key, String? old) => old ?? (preview ? '$_id:$key' : newId());
    final original = widget.initial;
    final groups = original?.groups;
    final matching = _split == (original?.liturgyScreenId.isNotEmpty ?? false);
    Group? previous(int page) => matching ? groups?.elementAtOrNull(page) : null;
    final doc = original?.deepCopy() ?? Presentation(id: _id, library: 'Liturgi');
    doc
      ..name = _title.text.trim()
      ..liturgyScreenId = _screen;
    doc.groups
      ..clear()
      ..addAll([
        if (_split)
          for (final (i, page) in _pages.indexed)
            Group(
              id: id('g$i', previous(i)?.id),
              name: page.role ?? '',
              slides: [
                for (final (j, text) in page.parts.indexed)
                  _broadcastPart(id('s$i:$j', previous(i)?.slides.elementAtOrNull(j)?.id), text, page.role),
              ],
            )
        else
          Group(
            id: id('g', previous(0)?.id),
            slides: [
              for (final (i, page) in _pages.indexed)
                _textSlide(id('s$i', previous(0)?.slides.elementAtOrNull(i)?.id), page.text, role: page.role),
            ],
          ),
      ]);
    return doc;
  }

  bool get _changedDraft =>
      (widget.initial != null || _title.text.trim().isNotEmpty || _text.text.trim().isNotEmpty) && _source != _lastSaved;
  bool get _clean => widget.initial != null && !_changedDraft && _unconfirmed == null;

  void _zoom(bool value, {String? screen}) {
    setState(() {
      _zoomed = value;
      if (screen != null) _previewScreen = screen;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _zoomButton.context != null) _zoomButton.requestFocus();
    });
  }

  void requestClose() {
    if (_zoomed && _canPreview) {
      _zoom(false);
      return;
    }
    _close();
  }

  Future<void> _close() async {
    if (_busy || _closing) return;
    _closing = true;
    try {
      await closeTextDraft(context, _changedDraft, widget.onClose);
    } finally {
      _closing = false;
    }
  }

  bool get _missing => _split && (!_modern || !_targets.any((s) => s.id == _screen));

  // A reconnect supplies summaries first. Compare the complete revision, down
  // to each broadcast part, before dismissing a draft whose reply was lost.
  Future<bool> _confirm({CoreError? lost}) async {
    final attempt = _unconfirmed;
    if (attempt == null) return false;
    final show = widget.setup.show;
    final revision = _revision + 1;
    final saved = await show.confirmedPresentation(attempt.draft, revision, lost: lost);
    if (saved == null) return false;
    _revision = revision;
    _saved = saved;
    _lastSaved = attempt.source;
    _unconfirmed = null;
    return true;
  }

  Future<void> _save() async {
    if (_busy || _clean || _locked || _missing || !widget.setup.show.liveControlsAvailable ||
        _title.text.trim().isEmpty || _pages.isEmpty) {
      return;
    }
    final source = _source;
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      if (_unconfirmed != null) {
        await _confirm();
        if (!mounted || _locked || !widget.setup.show.liveControlsAvailable) return;
      }
      widget.validateTarget?.call();
      if (_saved == null || _lastSaved != source) {
        final draft = _document();
        try {
          final result = await widget.setup.core.request(widget.initial == null && _revision == Int64.ZERO ? saveNew(draft) :
              Request(editPresentation: EditPresentation(
                id: _id, baseRevision: _revision, protectLiveLyrics: widget.initial != null,
                ops: [PresentationOp(replace: draft)],
              )));
          _revision = result.done.revision;
          _unconfirmed = null;
          _lastSaved = source;
          _saved = draft;
        } on CoreError catch (e) {
          if (e.code != ErrorCode.ERROR_CODE_CORE_UNAVAILABLE) rethrow;
          _unconfirmed = (draft: draft, source: source);
          if (!await _confirm(lost: e)) rethrow;
        }
      }
      if (!mounted || !widget.setup.show.liveControlsAvailable) return;
      if (source != _source) return;
      if (widget.initial == null) {
        widget.validateTarget?.call();
        await widget.save(_saved!, _itemId);
      } else {
        widget.onUpdated!(_saved!, _revision);
      }
      if (!mounted) return;
      final output = _previewScreen ?? programScreen(widget.setup.show.lib.value)?.id;
      if (output != null) widget.onPreviewSaved?.call(_itemId, output, _index);
      widget.onClose();
    } on CoreError catch (e) {
      if (mounted) {
        final s = S.of(context);
        setState(() => _problem = e.message == 'LIVE_LYRICS_CHANGED' ? s.readingLocked :
            _unconfirmed != null ? s.setLibraryUnconfirmed : _saveProblem(s, e));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _text.dispose();
    _titleFocus.dispose();
    _zoomButton.dispose();
    _thumbnails.dispose();
    _textFocus.dispose();
    super.dispose();
  }

  Widget _script(S s, MpTheme t) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(s.liturgyTitle, style: t.label),
      const SizedBox(height: MpSpace.s1),
      Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: MpTextField(
            controller: _title,
            focusNode: _titleFocus,
            name: s.liturgyTitle,
            readOnly: _busy,
            onEscape: requestClose,
            onSubmitted: (_) => _textFocus.requestFocus(),
          ),
        ),
      ),
      const SizedBox(height: MpSpace.s2),
      Text(s.liturgyText, style: t.label),
      const SizedBox(height: MpSpace.s1),
      Expanded(
        child: LyricsEditor(
          controller: _text,
          focus: _textFocus,
          name: s.liturgyText,
          hint: s.liturgyPaste,
          readOnly: _busy,
          onEscape: requestClose,
        ),
      ),
      const SizedBox(height: MpSpace.s1),
      Text(_split ? s.readingHint : s.liturgyBreakHint, style: t.caption),
    ],
  );

  Widget _arrow(bool forward, String label, VoidCallback? action) =>
      MpButton(icon: forward ? MpIcons.right : MpIcons.left, tooltip: label, kind: ButtonKind.ghost, onPressed: action);

  Widget _parts(S s, MpTheme t) {
    if (_pages.isEmpty) return Center(child: Text(s.readingStart, style: t.caption));
    Widget parent(int i) {
      final page = _pages[i];
      final open = _page == i;
      final offsets = [...page.starts, page.lines.length];
      Widget child(int n) {
        final start = offsets[n], end = offsets[n + 1];
        final length = end - start, limit = page.lines.length - start;
        final text = page.lines.sublist(start, end).join('\n');
        final selected = n == _part;
        return Padding(
          padding: const EdgeInsets.only(top: MpSpace.s1),
          child: Row(
            children: [
              Container(width: MpSpace.s2, height: 1, color: t.c.strokeStrong),
              Expanded(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: selected ? t.c.select : t.c.bgRaised,
                    border: Border.all(color: selected ? t.c.selectStroke : t.c.stroke),
                    borderRadius: BorderRadius.circular(MpRadius.control),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Pressable(
                          selected: selected,
                          onPressed: () => _select(i, n),
                          semanticLabel: '${s.readingPreviewPart(n + 1)} · $text',
                          builder: (_, state) => FocusRing(
                            show: state.focused,
                            child: Container(
                              decoration: BoxDecoration(
                                color: state.pressed
                                    ? t.c.bgControlPress
                                    : state.hovered
                                    ? t.c.bgControlHover
                                    : null,
                                borderRadius: BorderRadius.circular(MpRadius.control),
                              ),
                              padding: const EdgeInsets.all(MpSpace.s2),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 36 * t.textScale,
                                    child: Text('${i + 1}.${n + 1}', style: t.label),
                                  ),
                                  Expanded(child: Text(text, style: selected ? t.bodyStrong : t.body)),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (limit == 1)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: MpSpace.s2),
                          child: Text(s.readingLines(1), style: t.caption),
                        )
                      else
                        ChoiceMenu<int>(
                          key: ValueKey('reading-length-$i-$n'),
                          label: s.readingCount(i + 1, n + 1),
                          width: 80 * t.textScale + 25,
                          selected: length,
                          values: [for (var size = 1; size <= limit; size++) (size, s.readingLines(size))],
                          details: (size) => page.lines[start + size - 1],
                          onSelect: (size) => _resize(n, size),
                        ),
                      const SizedBox(width: MpSpace.s1),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      }

      return Container(
        key: open ? _currentPage : ValueKey('reading-parent-$i'),
        margin: const EdgeInsets.only(bottom: MpSpace.s2),
        padding: const EdgeInsets.all(MpSpace.s1),
        decoration: BoxDecoration(
          color: open ? t.c.bgBase : t.c.bgPanel,
          border: Border.all(color: open ? t.c.strokeStrong : t.c.stroke),
          borderRadius: BorderRadius.circular(MpRadius.card),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Pressable(
              onPressed: () => _select(i, open ? _part : 0),
              selected: open,
              semanticLabel: '${s.readingPage(i + 1)} · ${s.readingParts(page.count)}',
              builder: (_, state) => FocusRing(
                show: state.focused,
                child: Container(
                  padding: const EdgeInsets.all(MpSpace.s1),
                  color: state.hovered || state.pressed ? t.c.bgControlHover : null,
                  child: Row(
                    children: [
                      MpIcon(open ? MpIcons.chevron : MpIcons.right, color: t.c.text3),
                      const SizedBox(width: MpSpace.s1),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(s.readingPage(i + 1), style: t.bodyStrong),
                            if (!open)
                              Text(
                                page.lines.first.replaceAll('\n', ' '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: t.caption,
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: MpSpace.s1),
                      Text(s.readingParts(page.count), style: t.caption),
                    ],
                  ),
                ),
              ),
            ),
            if (open) ...[
              Container(
                margin: const EdgeInsets.only(left: MpSpace.s2),
                decoration: BoxDecoration(
                  border: Border(left: BorderSide(color: t.c.strokeStrong)),
                ),
                child: Column(children: [for (var n = 0; n < page.count; n++) child(n)]),
              ),
              const SizedBox(height: MpSpace.s1),
              Row(
                children: [
                  const SizedBox(width: MpSpace.s1),
                  if (page.lines.length > 1) MpIcon(MpIcons.lock, color: t.c.text3, size: 14),
                  const SizedBox(width: MpSpace.s1),
                  Expanded(child: Text(page.lines.length == 1 ? s.readingOneLine : s.readingEnd, style: t.caption)),
                  MpButton(tooltip: s.readingGoTextTip, label: s.readingEditLine, icon: MpIcons.pencil, kind: ButtonKind.quiet,
                    onPressed: _busy ? null : _goToText),
                ],
              ),
            ],
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(s.readingTip, style: t.caption),
        const SizedBox(height: MpSpace.s2),
        Expanded(
          child: SingleChildScrollView(
            primary: false,
            child: Column(children: [for (var i = 0; i < _pages.length; i++) parent(i)]),
          ),
        ),
      ],
    );
  }

  Widget _thumbnail(S s, Presentation doc, List<SlideRef> cues, int i, ScreenInfo? screen) {
    final t = MpTheme.of(context);
    final image = _preview(
      widget.setup,
      widget.media,
      doc,
      cues,
      i,
      output: screen,
      item: widget.item,
      upcoming: widget.upcoming,
    );
    if (!_canPreview || screen == null) return image;
    final label = '${s.lyricEnlarge} · ${liveOutputName(s, screen)} · ${s.readingPage(_split ? _page + 1 : i + 1)}';
    final selected = !_split && i == _page && _pages.length > 1;
    final page = !_split ? _pages.elementAtOrNull(i) : null;
    final role = page?.role;
    final caption = !_split && page != null
        ? Row(children: [
            Text('${i + 1}', style: t.caption.copyWith(
              color: selected ? t.c.text1 : t.c.text3,
              fontWeight: MpFont.wMedium,
              fontFeatures: const [FontFeature.tabularFigures()],
            )),
            if (role != null && role.isNotEmpty) ...[
              const SizedBox(width: MpSpace.s1),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1, vertical: 1),
                decoration: BoxDecoration(
                  color: t.c.bgRaised,
                  borderRadius: BorderRadius.circular(MpRadius.control),
                  border: Border.all(color: t.c.strokeSubtle),
                ),
                child: Text(role, style: t.caption.copyWith(color: t.c.text2), maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ],
          ])
        : null;
    return Pressable(
      semanticLabel: label,
      selected: _split ? null : selected,
      onPressed: () {
        if (!_split) _select(i, 0);
        _zoom(true, screen: screen.id);
      },
      builder: (context, state) => FocusRing(
        show: state.focused || state.hovered,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: !selected
                  ? image
                  : Container(
                      foregroundDecoration: BoxDecoration(
                        border: Border.all(color: MpTheme.of(context).c.selectStroke, width: 2),
                        borderRadius: BorderRadius.circular(MpRadius.control),
                      ),
                      child: image,
                    ),
            ),
            if (caption != null) ...[
              const SizedBox(height: MpSpace.s0),
              ExcludeSemantics(child: caption),
            ],
          ],
        ),
      ),
    );
  }

  Widget _inspect(S s, Presentation doc, List<SlideRef> cues) {
    final lib = widget.setup.show.lib.value;
    final screen = lib.screens.where((x) => x.id == _previewScreen).firstOrNull ?? programScreen(lib);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: MpButton(
                  tooltip: _split ? s.readingBothScreensTip : s.readingBackSlidesTip,
                  icon: MpIcons.left,
                  label: _split ? s.lyricTwoScreens : s.layoutBackSlides,
                  focusNode: _zoomButton,
                  kind: ButtonKind.ghost,
                  onPressed: () => _zoom(false),
                ),
              ),
            ),
            if (!_split || !_showParts)
              MpButton(tooltip: s.readingGoTextTip, icon: MpIcons.pencil, label: s.readingEditLine, kind: ButtonKind.ghost, onPressed: _goToText),
          ],
        ),
        const SizedBox(height: MpSpace.s1),
        Expanded(
          child: _preview(
            widget.setup,
            widget.media,
            doc,
            cues,
            _index,
            output: screen,
            item: widget.item,
            upcoming: widget.upcoming,
            select: (id, i) {
              _previewScreen = id;
              final part = cues[i].reading;
              if (part != null) {
                _select(part.page - 1, part.part - 1);
              } else {
                _select(i, 0);
              }
            },
          ),
        ),
      ],
    );
  }

  Widget _screens(S s, MpTheme t, Presentation doc, List<SlideRef> cues) {
    final main = programScreen(widget.setup.show.lib.value);
    final target = _targets.where((sc) => sc.id == _screen).firstOrNull;
    if (main == null || target == null || !_modern) return Center(child: Text(s.readingMissing, style: t.caption));
    if (cues.isEmpty) return const SizedBox.shrink();
    final count = _pages[_page].count;
    final at = _index;
    final same = _part + 1 < count;
    void move(int step) {
      final next = cues[at + step].reading!;
      _select(next.page - 1, next.part - 1);
    }

    return LayoutBuilder(
      builder: (_, box) {
        final beside = box.maxWidth >= t.height(390) && box.maxHeight < box.maxWidth * 9 / 16 + t.twoLines(164);
        final width = beside
            ? box.maxWidth
            : ((box.maxHeight - t.twoLines(172)) * 8 / 9).clamp(box.maxWidth.clamp(0.0, 204.0), box.maxWidth);
        Widget frame(ScreenInfo sc) => AspectRatio(aspectRatio: 16 / 9, child: _thumbnail(s, doc, cues, at, sc));
        final audience = Text(s.readingPage(_page + 1), style: t.label);
        final broadcast = Text('${liveOutputName(s, target)} · ${s.readingPart(_part + 1, count)}', style: t.label);
        final enlarge = MpButton(
          icon: MpIcons.enlarge,
          tooltip: s.lyricEnlargeTip,
          focusNode: _zoomButton,
          kind: ButtonKind.ghost,
          onPressed: () => _zoom(true),
        );
        return Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: width,
            child: SingleChildScrollView(
              primary: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: audience),
                      if (beside) ...[
                        const SizedBox(width: MpSpace.s2),
                        Expanded(
                          child: Row(
                            children: [
                              Expanded(child: broadcast),
                              if (_canPreview) enlarge,
                            ],
                          ),
                        ),
                      ] else if (_canPreview)
                        enlarge,
                    ],
                  ),
                  const SizedBox(height: MpSpace.s1),
                  if (beside)
                    Row(
                      children: [
                        Expanded(child: frame(main)),
                        const SizedBox(width: MpSpace.s2),
                        Expanded(child: frame(target)),
                      ],
                    )
                  else ...[
                    frame(main),
                    const SizedBox(height: MpSpace.s2),
                    broadcast,
                    const SizedBox(height: MpSpace.s1),
                    frame(target),
                  ],
                  const SizedBox(height: MpSpace.s1),
                  Row(
                    children: [
                      _arrow(false, s.readingPreviousPart, at == 0 ? null : () => move(-1)),
                      Expanded(
                        child: Text(
                          at + 1 == cues.length
                              ? s.readingFinish
                              : '${s.readingNext} · ${same ? s.readingKeep(_page + 1) : s.readingChange}',
                          style: t.caption,
                          textAlign: TextAlign.center,
                        ),
                      ),
                      _arrow(true, s.readingNextPart, at + 1 == cues.length ? null : () => move(1)),
                    ],
                  ),
                  const SizedBox(height: MpSpace.s1),
                  Text(s.readingSubtitle, style: t.caption, textAlign: TextAlign.center),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  ({int page, double width, int columns})? _gridAt;

  void _revealSlide(double width, int columns) {
    final at = (page: _page, width: width, columns: columns);
    if (_gridAt == at && _thumbnails.hasClients) return;
    _gridAt = at;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _gridAt != at || !_thumbnails.hasClients) return;
      final view = _thumbnails.position;
      final height = (width - MpSpace.s1 * (columns - 1)) / columns * 9 / 16;
      final top = (_page ~/ columns) * (height + MpSpace.s1);
      final bottom = top + height - view.viewportDimension;
      if (top < view.pixels || bottom > view.pixels) {
        view.jumpTo((top < view.pixels || bottom > top ? top : bottom).clamp(0.0, view.maxScrollExtent));
      }
    });
  }

  Widget _overview(S s, MpTheme t, Presentation doc, List<SlideRef> cues) {
    final lib = widget.setup.show.lib.value;
    final screen = lib.screens.where((sc) => sc.id == _previewScreen).firstOrNull ?? programScreen(lib);
    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 584),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(_pages.isEmpty ? s.edPreview : s.slides(_pages.length), style: t.label),
                if (_pages.isNotEmpty) ...[
                  const SizedBox(width: MpSpace.s2),
                  Expanded(
                    child: Text(
                      widget.setup.core.protocolMinor < 23 || widget.setup.looks.value == null || screen == null
                          ? s.liveTextOnly
                          : liveOutputName(s, screen),
                      style: t.caption,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (_canPreview)
                    MpButton(
                      tooltip: s.lyricEnlargeTip,
                      icon: MpIcons.enlarge,
                      label: s.lyricEnlarge,
                      focusNode: _zoomButton,
                      kind: ButtonKind.ghost,
                      onPressed: () => _zoom(true),
                    ),
                ],
              ],
            ),
            const SizedBox(height: MpSpace.s1),
            Expanded(
              child: LayoutBuilder(
                builder: (_, box) {
                  final columns = box.maxWidth >= 408 && t.textScale <= 1.25 && cues.length > 1 ? 2 : 1;
                  if (_canPreview) _revealSlide(box.maxWidth, columns);
                  return GridView.builder(
                    controller: _thumbnails,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      crossAxisSpacing: MpSpace.s1,
                      mainAxisSpacing: MpSpace.s1,
                      childAspectRatio: 16 / 9,
                    ),
                    itemCount: cues.length,
                    itemBuilder: (_, i) => _thumbnail(s, doc, cues, i, screen),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body(S s, MpTheme t) {
    final doc = _document(preview: true);
    final cues = slidesInOrder(doc);
    return LayoutBuilder(
      builder: (_, box) {
        final stacked = box.maxWidth < 560 + 140 * (t.textScale - 1);
        final minHeight = t.height(
          stacked
              ? 642
              : _split
              ? 278
              : 240,
        );
        final script = _script(s, t);
        final controls = _split
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Segmented<bool>(
                    values: [(false, s.liturgyText), (true, s.readingPartsTab)],
                    selected: _showParts,
                    onSelect: (value) {
                      if (!value) {
                        _goToText();
                      } else {
                        setState(() => _showParts = true);
                        _revealPage();
                      }
                    },
                  ),
                  const SizedBox(height: MpSpace.s1),
                  Expanded(child: _showParts ? _parts(s, t) : script),
                ],
              )
            : script;
        final body = Flex(
          direction: stacked ? Axis.vertical : Axis.horizontal,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(flex: 6, child: controls),
            const SizedBox(width: MpSpace.s2, height: MpSpace.s2),
            Expanded(
              flex: 5,
              child: _zoomed && _canPreview
                  ? _inspect(s, doc, cues)
                  : _split
                  ? _screens(s, t, doc, cues)
                  : _overview(s, t, doc, cues),
            ),
          ],
        );
        if (box.maxHeight >= minHeight) return body;
        return SingleChildScrollView(
          child: SizedBox(height: minHeight, child: body),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    return Watch([_title, widget.setup.looks, widget.setup.show.lib, widget.setup.show.air, widget.setup.core.link], (
      _,
    ) {
      final targets = _targets;
      final online = widget.setup.show.liveControlsAvailable;
      final suggested = targets.where((sc) => isBroadcastOutput(sc.id, sc.name)).firstOrNull ?? targets.firstOrNull;
      final note =
          !online ? s.rdOffline : _problem ??
          (_locked
              ? s.readingLocked
              : _missing
              ? s.readingNoTarget
              : _modern && targets.isEmpty
              ? s.readingUnavailable
              : null);
      return ColoredBox(
        color: t.c.bgPanel,
        child: CallbackShortcuts(
          bindings: {Keys.apply: _save, const SingleActivator(LogicalKeyboardKey.escape): requestClose},
          child: Focus(
            autofocus: _split,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PaneHead(
                  widget.draftText != null ? s.planPrepareReading : widget.initial != null ? s.readingEdit : s.liturgyNew,
                  meta: [
                    if (widget.initial != null) widget.initial!.name,
                    if (_split && _pages.isNotEmpty) s.readingSummary(_pages.length, _total)
                    else widget.segment ?? s.inspectorLibrary,
                  ].join(' · '),
                  trailing: draftClose(context, saving: _busy, changed: _changedDraft, saved: _clean, close: _close),
                ),
                Expanded(
                  child: AbsorbPointer(
                    absorbing: _busy,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3),
                      child: _body(s, t),
                    ),
                  ),
                ),
                if (note != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(MpSpace.s3, MpSpace.s2, MpSpace.s3, 0),
                    child: Semantics(liveRegion: true, child: Text(note, style: t.caption)),
                  ),
                Padding(
                  padding: const EdgeInsets.all(MpSpace.s3),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: MpSpace.s2,
                    runSpacing: MpSpace.s1,
                    children: [
                      if (_modern || _split)
                        Wrap(
                          spacing: MpSpace.s3,
                          runSpacing: MpSpace.s1,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            SizedBox(
                              width: 164 * t.textScale + 48,
                              child: MpSwitch(
                                label: s.readingSplit,
                                value: _split,
                                onChanged: _busy || (!_split && suggested == null) || !_modern
                                    ? null
                                    : (v) => _target(v ? suggested!.id : ''),
                              ),
                            ),
                            if (_split && targets.isNotEmpty && (targets.length > 1 || _missing))
                              ChoiceMenu<String>(
                                label: s.readingOutput,
                                values: [for (final sc in targets) (sc.id, liveOutputName(s, sc))],
                                placeholder: s.readingOutput,
                                selected: _screen,
                                onSelect: _busy ? null : _target,
                                width: 185,
                              ),
                          ],
                        )
                      else
                        const SizedBox.shrink(),
                      ValueListenableBuilder<TextEditingValue>(
                        valueListenable: _title,
                        builder: (_, value, _) => MpButton(
                          tooltip: widget.draftText != null ? s.readingSaveCardTip : widget.initial != null ? s.readingSaveChangesTip : widget.segment == null ? s.readingSaveLibraryTip : s.readingAddTip(widget.segment!),
                          label: widget.draftText != null ? s.planUseReading : widget.initial != null
                              ? s.rdSave
                              : widget.segment == null
                              ? s.liturgySave
                              : s.editAddToSegment(widget.segment!),
                          icon: widget.segment == null ? MpIcons.check : MpIcons.plus,
                          large: true,
                          kind: ButtonKind.primary,
                          busy: _busy,
                          onPressed: !online || _busy || _clean || _locked || _missing || value.text.trim().isEmpty || _pages.isEmpty ? null : _save,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    });
  }
}
