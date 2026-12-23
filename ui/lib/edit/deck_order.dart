part of 'storyboard.dart';

bool _speakerPresentation(Doc doc) => doc.presentation.library == 'PPT';

// Reordering needs whole, independent pages. A remote also works on
// authored slides containing text, multiple objects or several groups.
bool _canArrange(Doc doc) => _speakerPresentation(doc) && doc.presentation.groups.length == 1 &&
    deckPageCount(doc.order) > 1 && doc.order.every((p) => p.pageImage != null &&
        (doc.presentation.hasDeck() || !p.enabled || p.slide.actions.isEmpty && !p.slide.hasCompletion()));

void _arrangeSlides(BuildContext context, ShowController show, Doc? doc, {PlanController? plan, bool ranged = false}) {
  final key = GlobalKey<_DeckOrderState>();
  final s = S.of(context);
  openReview(context, doc == null ? s.imageSlides : s.slideOrder, (close) =>
      _DeckOrder(key: key, show: show, doc: doc, plan: plan, close: close, ranged: ranged),
      width: 660, canClose: () => key.currentState?._busy != true);
}

class _DeckOrder extends StatefulWidget {
  const _DeckOrder({super.key, required this.show, required this.doc, required this.plan, required this.close, required this.ranged});
  final ShowController show;
  final Doc? doc;
  final PlanController? plan;
  final VoidCallback close;
  final bool ranged;
  @override
  State<_DeckOrder> createState() => _DeckOrderState();
}

typedef _Page = ({String path, String caption, List<int> steps});

class _DeckOrderState extends State<_DeckOrder> {
  late final LibraryPosters _posters = LibraryPosters(widget.show.core);
  final _name = TextEditingController();
  final _focus = FocusNode();
  final _pages = <_Page>[];
  final _original = <_Page>[];
  final _cache = <String, MediaPoster>{};
  bool _busy = false;
  bool get _creating => widget.doc == null;
  String _error = '';
  int _progress = 0;
  int? _selected;
  late var _revision = widget.doc?.revision;
  final _undo = <(int, int)>[];
  bool _saved = false;
  bool _stale = false;
  bool get _pptx => widget.doc != null && widget.doc!.order.isNotEmpty && isPowerPointPage(widget.doc!.order.first.slide);
  bool get _grouped => _pptx || widget.doc?.presentation.deck.pictures == DeckPictures.DECK_PICTURES_CANVA;

  @override
  void initState() {
    super.initState();
    final doc = widget.doc;
    if (doc != null) {
      final slides = doc.presentation.groups.single.slides;
      for (var i = 0; i < slides.length; i++) {
        final slide = slides[i];
        if (_grouped && slide.label.contains('.') && _pages.isNotEmpty) {
          _pages.last.steps.add(i);
        } else {
          _pages.add((path: slide.elements.first.image.path, caption: slide.label, steps: [i]));
        }
      }
      _original.addAll(_pages);
    } else if (widget.show.core.protocolMinor < 60) {
      WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _pick(); });
    }
  }

  @override
  void dispose() {
    _posters.dispose();
    _name.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _move(int from, int to, {bool undo = false}) {
    if (_busy || _stale || to < 0 || to >= _pages.length || from == to) return;
    final c = widget.show;
    if (!_creating && c.air.value.presentationId == widget.doc!.presentation.id && c.air.value.slide != null) {
      setState(() => _error = S.of(context).slideOrderLive);
      return;
    }
    setState(() {
      _pages.insert(to, _pages.removeAt(from));
      _selected = to;
    });
    if (!_creating) unawaited(_save(move: (from, to), undo: undo));
  }

  void _undoMove() {
    if (_undo.isEmpty) return;
    final (from, to) = _undo.last;
    _move(to, from, undo: true);
  }

  Future<void> _pick() async {
    if (_busy) return;
    final s = S.of(context);
    if (kIsWeb) {
      final assets = (await widget.show.core.request(Request(listMedia: ListMedia()))).mediaShelf.assets
          .where((a) => RegExp(r'\.(png|jpe?g)$',caseSensitive: false).hasMatch(a.path)).toList();
      if (!mounted) return;
      final selected = <String>{};
      openReview(context, s.imagePick, (close) => StatefulBuilder(builder: (context, update) {
        final t = MpTheme.of(context);
        return Column(children: [
          Text(s.imagePick, style: t.subtitle),
          if (assets.isEmpty) Text(s.imageSlidesHint, style: t.body),
          Expanded(child: ListView.builder(itemCount: assets.length, itemBuilder: (context, i) {
            final asset = assets[i];
            return MpButton(tooltip: s.imageRowTip(asset.name), label: asset.name, icon: selected.contains(asset.path) ? MpIcons.check : MpIcons.image,
              selected: selected.contains(asset.path), kind: ButtonKind.quiet, expand: true, wrapLabel: true,
              onPressed: () => update(() { if (!selected.add(asset.path)) selected.remove(asset.path); }));
          })),
          Wrap(children: [
            MpButton(tooltip: s.cancelTip, label: s.editCancel, onPressed: close),
            MpButton(tooltip: s.imagePickTip, label: s.imagePick, kind: ButtonKind.primary, onPressed: selected.isEmpty ? null : () {
              close();
              _append(selected.toList());
            }),
          ]),
        ]);
      }));
    } else {
      final paths = await pickSlidePictures(s.imagePick);
      if (!mounted || paths.isEmpty) return;
      String natural(String name) => name.toLowerCase().replaceAllMapped(RegExp(r'\d+'), (m) => m[0]!.padLeft(18, '0'));
      paths.sort((a,b) => natural(a).compareTo(natural(b)));
      await _append(paths);
    }
  }

  Future<void> _driveImage() async {
    final path = await pickRemoteMedia(context, widget.show.core, 'image');
    if (mounted && path != null) await _append([path], managed: true);
  }

  Future<void> _append(List<String> paths, {bool managed = false}) async {
    final s = S.of(context);
    setState(() { _busy = true; _error = ''; _progress = 0; });
    final rows = <_Page>[];
    try {
      for (final original in paths) {
        if (!mounted) return;
        final path = kIsWeb || managed ? original : await widget.show.importMedia(original);
        final image = (await widget.show.core.request(Request(mediaPoster: MediaPosterRequest(path: path)))).mediaPoster;
        if (image.width == 0 || image.height == 0 || image.jpeg.isEmpty) throw const FormatException();
        _cache[path] = image;
        final name = original.split(RegExp(r'[/\\]')).last;
        rows.add((path: path, caption: name, steps: [_pages.length + rows.length]));
        if (mounted) setState(() => _progress = rows.length);
      }
      if (!mounted) return;
      _pages.addAll(rows);
      if (_name.text.trim().isEmpty) _name.text = rows.first.caption.replaceFirst(RegExp(r'\.[^.]+$'), '');
    } catch (_) {
      _error = s.imageFailed;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Presentation _newDeck() {
    final id = 'images-${newId()}';
    return Presentation(id: id, name: _name.text.trim(), library: 'PPT', groups: [
      Group(id: newId(), name: 'Slides', slides: [
        for (final page in _pages) _picture(page, _cache[page.path]!),
      ]),
    ]);
  }

  Slide _picture(_Page page, MediaPoster poster) {
    final w = poster.width.toDouble(), h = poster.height.toDouble();
    return Slide(id: newId(), enabled: true, label: page.caption, size: [w,h], elements: [
      media_pb.Element(image: media_pb.Image(name: page.caption, rect: [0,0,w,h], path: page.path, opacity: 1)),
    ]);
  }

  Presentation _reordered(Doc doc) {
    final result = doc.presentation.deepCopy();
    final slides = result.groups.single.slides;
    final old = slides.toList();
    final indices = _pptx
        ? [for (final page in _pages) _original.indexOf(page)]
        : [for (final page in _pages) ...page.steps];
    slides.clear();
    for (final (index,page) in _pages.indexed) {
      for (final (build,step) in page.steps.indexed) {
        final slide = old[step];
        if (_grouped) slide.label = build == 0 ? '${index+1}' : '${index+1}.$build';
        if (!_grouped && slide.label == '${step+1}') slide.label = '${index+1}';
        slides.add(slide);
      }
    }
    void remap(List<int> pages) {
      final changed = pages.map((n) => indices.indexOf(n-1)+1).where((n) => n > 0).toList()..sort();
      pages..clear()..addAll(changed);
    }
    if (result.hasDeck()) {
      remap(result.deck.reviewPages);
      remap(result.deck.overflowPages);
      for (final font in result.deck.missingFonts) { remap(font.slides); }
    }
    return result;
  }

  Future<void> _save({(int, int)? move, bool undo = false}) async {
    if (_busy || _pages.isEmpty) return;
    final s = S.of(context);
    final c = widget.show;
    final doc = widget.doc;
    final draft = doc == null ? _newDeck() : _reordered(doc);
    setState(() { _busy = true; _saved = false; _error = ''; });
    try {
      final result = await c.core.request(Request(editPresentation: EditPresentation(
        id: draft.id, baseRevision: _revision, protectLiveLyrics: !_creating,
        ops: [PresentationOp(replace: draft)],
      )));
      if (!mounted) return;
      if (!result.hasDone() || (_revision != null && result.done.revision <= _revision!)) {
        throw const FormatException();
      }
      if (move == null) {
        _busy = false;
        c.say(StatusNote(Note.editor, arg: s.imageDeckSaved));
        unawaited(widget.plan!.search());
        widget.close();
        return;
      }
      setState(() {
        _revision = result.done.revision;
        if (undo) {
          _undo.removeLast();
        } else {
          _undo.add(move);
        }
        _saved = true;
        _busy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (move != null) {
          _pages.insert(move.$1, _pages.removeAt(move.$2));
          _selected = move.$1;
        }
        _stale = e is CoreError && e.code == ErrorCode.ERROR_CODE_STALE_REVISION;
        _error = _stale ? s.slideOrderStale : s.orderFailed;
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context), s = S.of(context);
    final ready = _pages.isNotEmpty && _name.text.trim().isNotEmpty;
    final sources = _creating && widget.show.core.protocolMinor >= 60;
    return CallbackShortcuts(bindings: {
      if (!_creating) Keys.undo: _undoMove,
    }, child: Focus(autofocus: !_creating, skipTraversal: true,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        DeckFormatMark(_creating || !widget.doc!.presentation.hasDeck() ? '' : deckFormat(widget.doc!.presentation.deck)),
        const SizedBox(width: MpSpace.s1),
        Expanded(child: Text(_creating ? s.imageSlides : s.slideOrder, style: t.subtitle)),
        if (_pages.isNotEmpty) Text(s.slides(_pages.length), style: t.caption),
      ]),
      const SizedBox(height: MpSpace.s1),
      if (_creating) ...[
        if (sources) const SizedBox(height: MpSpace.s1),
        MpTextField(controller: _name, focusNode: _focus, name: s.imageDeckName, hint: s.imageDeckName,
            readOnly: _busy, onChanged: (_) => setState(() {})),
        const SizedBox(height: MpSpace.s1),
      ] else Text(widget.doc!.presentation.name, style: t.bodyStrong, maxLines: 2, overflow: TextOverflow.ellipsis),
      Text(_creating ? s.imageSlidesHint : s.slideOrderHint, style: t.caption),
      if (widget.ranged) Text(s.slideOrderRange, style: t.body.copyWith(color: t.c.warn)),
      if (sources) ...[
        const SizedBox(height: MpSpace.s3),
        LayoutBuilder(builder: (context, box) {
          final width = box.maxWidth < 340 * t.textScale ? box.maxWidth : (box.maxWidth - MpSpace.s1) / 2;
          return Wrap(spacing: MpSpace.s1, runSpacing: MpSpace.s1, children: [
            SizedBox(width: width, child: MpButton(tooltip: s.imagePickTip, icon: MpIcons.plus, label: _busy ? '$_progress' : s.imagePick,
              large: true, wrapLabel: true, expand: true, onPressed: _busy ? null : _pick)),
            SizedBox(width: width, child: MpButton(label: 'Google Drive', leading: const DeckFormatMark('Google Drive'),
              tooltip: s.imageDriveTip, large: true, wrapLabel: true, expand: true, onPressed: _busy ? null : _driveImage)),
          ]);
        }),
        const SizedBox(height: MpSpace.s1),
      ],
      const SizedBox(height: MpSpace.s1),
      if (_pages.isNotEmpty) Flexible(child: SizedBox(height: _pages.length * 86.0,
          child: Overlay.wrap(child: DragBoundary(child: ReorderableList(
        itemCount: _pages.length, onReorderItem: _move,
        itemBuilder: (context, i) {
          final row = _pages[i];
          final fallback = Center(child: MpIcon(MpIcons.image, color: t.c.text3));
          final text = _creating ? row.caption : s.slideInitialPosition('${_original.indexOf(row)+1}');
          final thumbnail = SizedBox(width: 108, height: 61, child: ClipRRect(
            borderRadius: BorderRadius.circular(MpRadius.control),
            child: ColoredBox(color: t.c.bgBase, child: _creating
                ? posterImage(_cache[row.path]!, fit: BoxFit.contain, fallback: fallback)
                : WithLibraryPoster(cache: _posters, media: MediaAsset(path: row.path),
                    builder: (_, poster) => poster == null ? fallback : posterImage(poster, fit: BoxFit.contain, fallback: fallback))),
          ));
          return Container(key: ObjectKey(row.steps), margin: const EdgeInsets.symmetric(vertical: 3),
            padding: const EdgeInsets.all(MpSpace.s1),
            decoration: BoxDecoration(color: _selected == i ? t.c.select : t.c.bgPanel,
              borderRadius: BorderRadius.circular(MpRadius.control),
              border: Border.all(color: _selected == i ? t.c.selectStroke : t.c.stroke)),
            child: Row(children: [
              ReorderableDragStartListener(index: i, enabled: !_busy && !_stale, child: MouseRegion(cursor: SystemMouseCursors.grab,
                child: Row(children: [
                  MpIcon(MpIcons.grip, color: t.c.text3),
                  SizedBox(width: 38, child: Text('${i+1}', style: t.bodyStrong, textAlign: TextAlign.center)),
                  thumbnail,
                ]),
              )),
              const SizedBox(width: MpSpace.s1),
              Expanded(child: Text(text, style: t.body, maxLines: 2, overflow: TextOverflow.ellipsis)),
              MpButton(icon: MpIcons.arrowUp, tooltip: _creating ? s.slideEarlierNewTip(text) : s.slideEarlierSavedTip(text), kind: ButtonKind.quiet,
                onPressed: _busy || _stale || i == 0 ? null : () => _move(i, i-1)),
              const SizedBox(width: MpSpace.s0),
              MpButton(icon: MpIcons.arrowDown, tooltip: _creating ? s.slideLaterNewTip(text) : s.slideLaterSavedTip(text), kind: ButtonKind.quiet,
                onPressed: _busy || _stale || i == _pages.length-1 ? null : () => _move(i, i+1)),
              if (_creating) MpButton(icon: MpIcons.x, tooltip: s.imageRemoveTip(text), destructive: true, kind: ButtonKind.quiet,
                onPressed: _busy ? null : () => setState(() => _pages.removeAt(i))),
            ]));
        },
      ))))),
      if (_error.isNotEmpty) Semantics(liveRegion: true, child: Text(_error, style: t.body.copyWith(color: t.c.warn))),
      const SizedBox(height: MpSpace.s1),
      Wrap(alignment: WrapAlignment.end, spacing: MpSpace.s1, runSpacing: MpSpace.s1,
          crossAxisAlignment: WrapCrossAlignment.center, children: [
        if (_creating) ...[
          if (!sources) MpButton(tooltip: s.imagePickTip, icon: MpIcons.plus, label: _busy ? '$_progress' : s.imagePick,
            kind: ButtonKind.quiet, onPressed: _busy ? null : _pick),
          MpButton(tooltip: s.imageDeckCancelTip, label: s.editCancel, large: sources, kind: ButtonKind.quiet, onPressed: _busy ? null : widget.close),
          MpButton(tooltip: s.imageDeckSaveTip, label: s.imageDeckSave, large: sources, wrapLabel: true, kind: ButtonKind.primary,
            busy: _busy, onPressed: _busy || !ready ? null : () => _save()),
        ] else ...[
          if (_error.isEmpty && (_busy || _saved)) Semantics(liveRegion: true,
            child: Text(_busy ? s.editSaving : s.editSaved, style: t.caption)),
          MpButton(tooltip: s.undoTip, label: s.undo, icon: MpIcons.undo, kind: ButtonKind.quiet,
            onPressed: _busy || _stale || _undo.isEmpty ? null : _undoMove),
          MpButton(tooltip: s.closeTip, label: s.close, onPressed: _busy ? null : widget.close),
        ],
      ]),
    ])));
  }
}
