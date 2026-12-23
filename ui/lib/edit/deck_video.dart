part of 'storyboard.dart';

// The first cue of each page in the card, in playing order. Animations can
// produce several selectable cues for one PowerPoint or Canva page.
List<int> _pageStarts(List<SlideRef> order) {
  final starts = <int>[];
  int? previous;
  for (final (i, ref) in order.indexed) {
    final page = ref.deckPosition?.page;
    if (page == null || page != previous) starts.add(i);
    previous = page;
  }
  return starts;
}

bool _canInsertVideo(ShowController show, Item card, List<SlideRef> order) =>
    show.core.protocolMinor >= 58 && card.level != ItemLevel.ITEM_LEVEL_TEMPLATE &&
    card.presentation.slideRange.verses.isEmpty && order.any((ref) => ref.enabled);

// A video remains a media card, including its normal playback controls.
// Its adjacent presentation is the entry point to the shared sequence.
Item? _deckBesideVideo(Item? card, Segment? section) {
  if (section == null || card == null || card.sequenceId.isEmpty || !card.hasMedia() ||
      !media_path.isVideo(card.media.path) || card.level == ItemLevel.ITEM_LEVEL_TEMPLATE) {
    return null;
  }
  final at = section.items.indexWhere((i) => i.id == card.id);
  if (at < 0) return null;
  for (final direction in [-1, 1]) {
    for (var n = at + direction; n >= 0 && n < section.items.length; n += direction) {
      final item = section.items[n];
      if (item.sequenceId != card.sequenceId || item.level == ItemLevel.ITEM_LEVEL_TEMPLATE) break;
      if (item.hasPresentation()) return item;
      if (!item.hasMedia() || !media_path.isVideo(item.media.path)) break;
    }
  }
  return null;
}

void _insertVideo(BuildContext context, EditView view, Rundown plan, Item card, Doc doc) {
  final key = GlobalKey<_VideoPlacementState>();
  openReview(context, S.of(context).deckVideo, (close) => MpArrive(panel: true, child: _VideoPlacement(
    key: key, view: view, plan: plan, card: card, doc: doc, close: close,
  )), width: 1016, canClose: () => key.currentState?._saving != true);
}

class _VideoPlacement extends StatefulWidget {
  const _VideoPlacement({super.key, required this.view, required this.plan, required this.card,
    required this.doc, required this.close});
  final EditView view;
  final Rundown plan;
  final Item card;
  final Doc doc;
  final VoidCallback close;

  @override
  State<_VideoPlacement> createState() => _VideoPlacementState();
}

// An animation build travels with its page. The booth still plays ordinary
// presentation ranges and media cards, all bound to their library sources.
typedef _Piece = ({List<SlideRef> refs, Item? clip});

class _VideoPlacementState extends State<_VideoPlacement> {
  ShowController get show => widget.view.show;
  late final _posters = LibraryPosters(show.core);
  final _search = TextEditingController();
  final _focus = FocusNode();
  final _close = FocusNode();
  final _scroll = ScrollController();
  late Rundown _plan;
  late List<Item> _cards;
  late String _root;
  late List<_Piece> _pieces;
  List<MediaAsset>? _videos;
  MediaAsset? _chosen;
  int? _selected, _gap;
  bool _saving = false, _importing = false, _advance = true, _undoable = false;
  String _error = '';

  void _read(Rundown plan, String id) {
    _plan = plan;
    final group = plan.segments.firstWhere((g) => g.items.any((item) => item.id == id));
    final at = group.items.indexWhere((item) => item.id == id);
    final seq = group.items[at].sequenceId;
    bool belongs(Item i) => seq.isNotEmpty && i.sequenceId == seq && i.level != ItemLevel.ITEM_LEVEL_TEMPLATE &&
        (i.hasPresentation() && i.presentation.presentationId == widget.doc.presentation.id ||
        i.hasMedia() && media_path.isVideo(i.media.path));
    int start = at, end = at + 1;
    while (start > 0 && belongs(group.items[start - 1])) { start--; }
    while (end < group.items.length && belongs(group.items[end])) { end++; }
    _cards = group.items.sublist(start, end);
    _root = _cards.firstWhere((i) => i.hasPresentation()).id;
    _pieces = [];
    for (final card in _cards) {
      if (card.hasMedia()) {
        _pieces.add((refs: const <SlideRef>[], clip: card));
        continue;
      }
      final order = widget.doc.orderForItem(card.presentation);
      final starts = _pageStarts(order)..add(order.length);
      for (var n = 1; n < starts.length; n++) {
        _pieces.add((refs: order.sublist(starts[n - 1], starts[n]), clip: null));
      }
    }
  }

  // Only replace this contiguous occurrence. Keep the first card's identity,
  // operator notes, selected range and total allotted presentation time.
  List<Item> _compose(List<_Piece> pieces, S s) {
    final parts = _cards.where((i) => i.hasPresentation()).toList();
    final source = parts.first.presentation;
    final all = widget.doc.orderFor(source.hasArrangement() ? source.arrangement : null, source.groupOrder);
    final natural = all.map((r) => r.slide.id).toList();
    final ids = pieces.expand((p) => p.refs).map((r) => r.slide.id).toList();
    if (ids.isEmpty || ids.contains('') || ids.toSet().length != ids.length ||
        natural.toSet().length != all.length || parts.any((p) => widget.doc.orderForItem(p.presentation).isEmpty)) {
      throw CoreError(ErrorCode.ERROR_CODE_REJECTED, s.planAttachmentSlideUnavailable);
    }
    final first = natural.indexOf(ids.first);
    final custom = first < 0 || !listEquals(natural.skip(first).take(ids.length).toList(), ids);
    final sequence = pieces.any((p) => p.clip != null)
        ? parts.first.sequenceId.isEmpty ? newId() : parts.first.sequenceId : '';
    final timed = parts.any((p) => p.hasDurationSeconds());
    final total = parts.fold<int>(0, (sum, p) => sum + p.durationSeconds);
    final cards = <Item>[];
    int part = 0, count = 0;
    for (int i = 0; i < pieces.length;) {
      final clip = pieces[i].clip;
      if (clip != null) {
        cards.add(clip.deepCopy()..sequenceId = sequence);
        i++;
        continue;
      }
      final from = count;
      var playable = false;
      while (i < pieces.length && pieces[i].clip == null) {
        final refs = pieces[i++].refs;
        playable |= refs.any((ref) => ref.enabled);
        count += refs.length;
      }
      if (!playable) throw CoreError(ErrorCode.ERROR_CODE_REJECTED, s.planAttachmentSlideUnavailable);
      final item = part < parts.length ? parts[part].deepCopy() :
          Item(id: newId(), libraryCategory: 'PPT', presentation: source.deepCopy());
      part++;
      if (sequence.isEmpty) {
        item.clearSequenceId();
      } else {
        item.sequenceId = sequence;
      }
      final start = from > 0 || !custom && first > 0;
      final stop = count < ids.length || (custom ? ids.length < natural.length : first + count < natural.length);
      if (custom || start || stop) {
        item.presentation.slideRange = SlideRange(
          firstSlideId: start ? ids[from] : null,
          lastSlideId: stop ? ids[count - 1] : null,
          slideOrder: custom ? ids : null,
        );
      } else {
        item.presentation.clearSlideRange();
      }
      if (timed) item.durationSeconds = total * count ~/ ids.length - total * from ~/ ids.length;
      cards.add(item);
    }
    return cards;
  }

  @override
  void initState() {
    super.initState();
    _read(widget.plan, widget.card.id);
    if (widget.card.hasMedia()) {
      final index = _pieces.indexWhere((p) => p.clip?.id == widget.card.id);
      if (index >= 0) _selected = index;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _close.requestFocus();
    });
    _revealSelected();
    _load();
  }

  @override
  void dispose() {
    _edge?.stopAutoScroll();
    _scroll.dispose();
    _posters.dispose();
    _search.dispose();
    _focus.dispose();
    _close.dispose();
    super.dispose();
  }

  Future<void> _load({String? pick}) async {
    try {
      final response = await show.core.request(Request(listMedia: ListMedia()));
      if (!mounted) return;
      final videos = response.mediaShelf.assets.where((a) => a.video && !a.missing &&
          (a.foreground || !a.background) && media_path.isVideo(a.path)).toList();
      if (pick != null && !videos.any((a) => a.path == pick)) throw const FormatException();
      setState(() {
        _chosen = videos.where((a) => a.path == pick).firstOrNull;
        if (_chosen != null) {
          videos.remove(_chosen);
          videos.insert(0, _chosen!);
        }
        _videos = videos;
        _error = '';
      });
    } catch (_) {
      if (mounted) setState(() => _error = S.of(context).librarySearchFailed);
    }
  }

  Future<void> _import({bool drive = false, bool canva = false}) async {
    final s = S.of(context);
    final remote = drive || canva ? await pickRemoteMedia(context, show.core, 'video', canva: canva) : null;
    if (!mounted || (drive || canva) && remote == null) return;
    setState(() { _importing = true; _error = ''; });
    try {
      final path = remote ?? await pickVideo(s.deckVideoImport);
      if (!mounted || path == null) return;
      final copied = remote != null ? path : await show.importMedia(path);
      if (!mounted) return;
      _search.clear();
      await _load(pick: copied);
    } catch (_) {
      if (mounted) setState(() => _error = s.deckVideoFailed);
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  String _blocked(S s) {
    final current = widget.view.activePlan;
    final source = widget.doc.presentation.id;
    if (!widget.view.canChange || current?.id != _plan.id || current?.revision != _plan.revision ||
        show.lib.value.presentations[source]?.revision != widget.doc.revision) {
      return s.slideOrderStale;
    }
    final air = show.air.value;
    final live = widget.view.plan.liveItem;
    if ((air.slide != null || air.item != null) && air.presentationId == source ||
        live != null && _cards.any((i) => i.id == flat(_plan).ids.elementAtOrNull(live))) {
      return s.deckVideoLive;
    }
    return '';
  }

  Future<void> _save(List<_Piece> pieces, int? selected, {bool undo = false}) async {
    final s = S.of(context);
    if (_saving || _importing || _blocked(s).isNotEmpty) return;
    final view = widget.view;
    final revision = _plan.revision;
    setState(() { _saving = true; _error = ''; _gap = null; });
    bool saved;
    if (undo) {
      await view.plan.lastEdit?.onUndo?.call();
      saved = view.activePlan?.revision == revision + 1;
    } else {
      saved = await editSegments(view, s, s.editSaved, (groups) {
        final group = groups.firstWhere((g) => g.items.any((i) => i.id == _root));
        final first = group.items.indexWhere((i) => i.id == _cards.first.id);
        group.items.replaceRange(first, first + _cards.length, _compose(pieces, s));
      });
    }
    if (!mounted) return;
    final next = view.activePlan;
    setState(() {
      _saving = false;
      if (!saved || next == null || next.id != _plan.id || next.revision != revision + 1) {
        _error = show.note.value?.arg ?? s.editSaveUnconfirmed;
        return;
      }
      _read(next, _root);
      _chosen = null;
      _selected = selected;
      _undoable = !undo;
    });
    if (_error.isEmpty) {
      if (_cards.every((item) => item.id != widget.card.id)) {
        final at = flat(_plan).ids.indexOf(_root);
        if (at >= 0) view.plan.selectItem(at);
      }
      _revealSelected();
    }
  }

  void _revealSelected() {
    if (_selected == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final index = _selected;
      if (!mounted || index == null || !_scroll.hasClients) return;
      final scroll = _scroll.position;
      final top = (index ~/ _columns) * _rowHeight;
      final bottom = top + _rowHeight;
      final offset = top < scroll.pixels ? top :
          bottom > scroll.pixels + scroll.viewportDimension ? bottom - scroll.viewportDimension : scroll.pixels;
      if (offset != scroll.pixels) _scroll.jumpTo(offset.clamp(0, scroll.maxScrollExtent));
    });
  }

  void _drop(Object data, int slot) {
    final pieces = _pieces.toList();
    if (data is MediaAsset) {
      final item = Item(id: newId(), libraryCategory: 'Media', media: MediaItem(
        name: data.name, path: data.path, standalone: true,
        playback: MediaPlayback(onEnd: _advance ? MediaEnd.MEDIA_END_NEXT : MediaEnd.MEDIA_END_HOLD),
      ));
      pieces.insert(slot, (refs: const <SlideRef>[], clip: item));
    } else if (data is int) {
      if (data < slot) slot--;
      if (data == slot) {
        setState(() => _gap = null);
        return;
      }
      pieces.insert(slot, pieces.removeAt(data));
    } else {
      return;
    }
    _save(pieces, slot);
  }

  Widget _picture(MpTheme t, double width, {MediaAsset? video, SlideRef? ref, int? number}) {
    final path = video?.path ?? ref?.pageImage;
    final fallback = Center(child: video != null ? MpIcon(MpIcons.film, color: t.c.text2)
        : Padding(padding: const EdgeInsets.all(4), child: Text(ref!.text, maxLines: 2,
            overflow: TextOverflow.ellipsis, style: t.caption)));
    return ExcludeSemantics(child: SizedBox(width: width, height: width * 9 / 16,
      child: ClipRRect(borderRadius: BorderRadius.circular(MpRadius.control), child: ColoredBox(
        color: t.c.bgBase, child: Stack(fit: StackFit.expand, children: [
          if (path == null) fallback else WithLibraryPoster(cache: _posters, media: video ?? MediaAsset(path: path),
            builder: (_, poster) => poster == null ? fallback : posterImage(poster, fit: BoxFit.contain, fallback: fallback)),
          if (number != null) Positioned(bottom: 0, left: 0, child: ColoredBox(color: const Color(0xd9000000),
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 5),
              child: Text('$number', style: t.caption.copyWith(color: const Color(0xffffffff)))))),
        ]),
      )),
    ));
  }

  Widget _row(MpTheme t, PressState state, bool highlighted, List<Widget> children) =>
      FocusRing(show: state.focused, child: AnimatedContainer(
        duration: state.pressed ? Duration.zero : t.dur(MpMotion.durPress),
        padding: const EdgeInsets.all(MpSpace.s1),
        margin: const EdgeInsets.symmetric(vertical: 2),
        decoration: BoxDecoration(
          color: highlighted ? t.c.select : state.hovered ? t.rowHover : t.c.bgPanel,
          borderRadius: BorderRadius.circular(MpRadius.control),
          border: Border.all(color: highlighted ? t.c.selectStroke : t.c.stroke),
        ),
        child: Row(children: children),
      ));

  Widget _source(MpTheme t, MediaAsset video, bool enabled) {
    final selected = _chosen?.path == video.path;
    return Draggable<MediaAsset>(
      data: video, maxSimultaneousDrags: enabled ? 1 : 0,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: FractionalTranslation(translation: const Offset(-.5, -1.2), child: Container(
        constraints: const BoxConstraints(maxWidth: 242), padding: const EdgeInsets.all(MpSpace.s2),
        decoration: BoxDecoration(color: t.c.bgRaised, borderRadius: BorderRadius.circular(MpRadius.control),
          boxShadow: MpShadow.flyout, border: Border.all(color: t.c.selectStroke)),
        child: Text(video.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodyStrong),
      )),
      child: Pressable(semanticLabel: video.name, selected: selected,
        onPressed: enabled ? () => setState(() { _chosen = selected ? null : video; _selected = null; }) : null,
        builder: (_, state) => _row(t, state, selected, [
          MpIcon(selected ? MpIcons.check : MpIcons.grip, color: t.c.text2, size: 16),
          const SizedBox(width: MpSpace.s1),
          _picture(t, 76, video: video),
          const SizedBox(width: MpSpace.s2),
          Expanded(child: Text(video.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.bodyStrong)),
        ])),
    );
  }

  EdgeDraggingAutoScroller? _edge;
  void _clearGap() {
    _edge?.stopAutoScroll();
    if (_gap != null && mounted) setState(() => _gap = null);
  }

  Widget _tile(BuildContext context, MpTheme t, S s, int i, bool enabled, int columns) {
    final piece = _pieces[i];
    final clip = piece.clip?.media;
    final ref = piece.refs.where((r) => r.enabled).lastOrNull ?? piece.refs.lastOrNull;
    final selected = _selected == i;
    final number = ref?.pageNumber;
    final label = clip?.name ?? (_chosen == null ? s.planSlide(number!) : s.deckVideoAfter(number!));
    final key = clip == null ? piece.refs.first.slide.id : piece.clip!.id;
    final poster = _picture(t, 146, video: clip == null ? null :
        MediaAsset(name: clip.name, path: clip.path, video: true), ref: ref, number: number);
    return Stack(fit: StackFit.expand, children: [
      Padding(padding: const EdgeInsets.all(5), child: Draggable<int>(
        key: ValueKey('piece-$key'), data: i, maxSimultaneousDrags: enabled ? 1 : 0,
        dragAnchorStrategy: pointerDragAnchorStrategy,
        feedback: FractionalTranslation(translation: const Offset(-.5, -1.12), child: poster),
        childWhenDragging: Opacity(opacity: .32, child: poster),
        child: Pressable(semanticLabel: label, selected: selected,
          onPressed: !enabled ? null : () {
            if (_chosen != null) {
              _drop(_chosen!, i + 1);
            } else {
              setState(() => _selected = selected ? null : i);
            }
          },
          builder: (_, state) => FocusRing(show: state.focused, child: AnimatedContainer(
            duration: state.pressed ? Duration.zero : t.dur(MpMotion.durPress),
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: selected ? t.c.select : t.c.bgBase,
              borderRadius: BorderRadius.circular(MpRadius.control + 3),
              border: Border.all(width: 2, color: selected || state.hovered ? t.c.selectStroke : t.c.stroke),
            ),
            child: Stack(fit: StackFit.expand, children: [
              if (ref != null && !ref.enabled) Opacity(opacity: .4, child: poster) else poster,
              if (clip != null) const Positioned(left: 5, top: 5, child: DecoratedBox(
                decoration: BoxDecoration(shape: BoxShape.circle, color: Color(0xde000000)),
                child: Padding(padding: EdgeInsets.all(4), child: MpIcon(MpIcons.play, size: 17, color: Color(0xffffffff))),
              )),
              if (clip != null) Align(alignment: Alignment.bottomCenter, child: ColoredBox(
                color: const Color(0xde000000), child: Padding(padding: const EdgeInsets.all(4), child: Row(children: [
                  Expanded(child: Text(clip.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: t.caption.copyWith(color: const Color(0xffffffff)))),
                ])),
              )),
            ]),
          )),
        ),
      )),
      if (_gap == i || _gap == i + 1 && (i == _pieces.length - 1 || (i + 1) % columns == 0))
        Positioned(left: _gap == i ? 0 : null, right: _gap == i ? null : 0, width: 4, top: 3, bottom: 3,
          child: DecoratedBox(decoration: BoxDecoration(color: t.c.selectStroke, borderRadius: BorderRadius.circular(2)))),
    ]);
  }

  int _columns = 1;
  double _rowHeight = 0;

  Widget _grid(MpTheme t, S s, bool enabled) => LayoutBuilder(builder: (context, box) {
    final columns = (box.maxWidth / 147).floor().clamp(2, 5);
    final width = box.maxWidth / columns;
    final height = (width - 18) * 9 / 16 + 18;
    _columns = columns;
    _rowHeight = height;
    int slot(Offset point) {
      final local = (context.findRenderObject()! as RenderBox).globalToLocal(point);
      final row = ((local.dy + _scroll.offset) / height).floor();
      return (row * columns + (local.dx / width).round()).clamp(0, _pieces.length);
    }
    void mark(Offset position) {
      if (!mounted || !context.mounted || !_scroll.hasClients) return;
      final target = slot(position);
      if (_gap != target) setState(() => _gap = target);
    }
    return DragTarget<Object>(
      onWillAcceptWithDetails: (d) => enabled && (d.data is int || d.data is MediaAsset),
      onMove: (d) {
        mark(d.offset);
        _edge ??= EdgeDraggingAutoScroller(Scrollable.of(_scroll.position.context.notificationContext!),
            velocityScalar: 12, onScrollViewScrolled: () { if (_gap != null) mark(_dragPosition); });
        _dragPosition = d.offset;
        _edge!.startAutoScrollIfNecessary(Rect.fromCenter(center: d.offset, width: 1, height: 56));
      },
      onLeave: (_) => _clearGap(),
      onAcceptWithDetails: (d) {
        _edge?.stopAutoScroll();
        _drop(d.data, slot(d.offset));
      },
      builder: (context, _, _) => GridView.builder(
        controller: _scroll, itemCount: _pieces.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: columns, mainAxisExtent: height),
        itemBuilder: (context, i) => _tile(context, t, s, i, enabled, columns),
      ),
    );
  });

  Offset _dragPosition = Offset.zero;

  void _advanceChanged(bool next) {
    final i = _selected;
    if (i == null || _pieces[i].clip == null) {
      setState(() => _advance = next);
      return;
    }
    final clip = _pieces[i].clip!.deepCopy();
    clip.media.ensurePlayback().onEnd = next ? MediaEnd.MEDIA_END_NEXT : MediaEnd.MEDIA_END_HOLD;
    _save(_pieces.toList()..[i] = (refs: const <SlideRef>[], clip: clip), i);
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    return Watch([show.lib, show.air, show.core.link, widget.view.plan.playlistId], (context) {
      final blocked = _saving ? '' : _blocked(s);
      final enabled = blocked.isEmpty && !_saving && !_importing;
      final query = _search.text.trim().toLowerCase();
      final videos = _videos?.where((a) => a.name.toLowerCase().contains(query)).toList();
      final firstVideo = show.core.protocolMinor >= 60 && _videos?.isEmpty == true && query.isEmpty;
      final index = _selected;
      final selected = index == null ? null : _pieces[index].clip;
      final undo = enabled && _undoable && widget.view.plan.lastEdit != null ? () => _save(_pieces, null, undo: true) : null;
      return CallbackShortcuts(bindings: {
        if (!_focus.hasFocus) Keys.undo: () => undo?.call(),
      }, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(s.deckVideo, style: t.subtitle)),
          if (_saving || _undoable) Semantics(liveRegion: true, child: Text(_saving ? s.editSaving : s.editSaved, style: t.caption)),
          const SizedBox(width: MpSpace.s2),
          MpButton(icon: MpIcons.undo, tooltip: s.undoTip, kind: ButtonKind.quiet, onPressed: undo),
          const SizedBox(width: MpSpace.s1),
          MpButton(icon: MpIcons.x, tooltip: s.closeTip, focusNode: _close, kind: ButtonKind.quiet,
            onPressed: _saving ? null : widget.close),
        ]),
        Text(_chosen != null ? s.deckVideoTarget : s.deckVideoHint, style: t.body),
        const SizedBox(height: MpSpace.s3),
        Expanded(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(flex: 3, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(s.libraryMediaStandalone, style: t.bodyStrong),
            const SizedBox(height: MpSpace.s2),
            if (_videos != null && _videos!.length > 4) ...[
              MpTextField(controller: _search, focusNode: _focus, name: s.deckVideoSearch, hint: s.deckVideoSearch,
                onChanged: (_) => setState(() => _chosen = null)),
              const SizedBox(height: MpSpace.s1),
            ],
            Expanded(child: firstVideo ? Center(child: SingleChildScrollView(child: Column(
              mainAxisSize: MainAxisSize.min, children: [
                Text(s.deckVideoEmpty, style: t.body, textAlign: TextAlign.center),
                const SizedBox(height: MpSpace.s3),
                _sourceChoices(t, [
                  if (!kIsWeb) MpButton(tooltip: s.deckVideoImportTip, label: s.deckVideoImport, icon: MpIcons.plus,
                    large: true, expand: true, wrapLabel: true, kind: ButtonKind.primary,
                    busy: _importing, onPressed: enabled ? _import : null),
                  MpButton(leading: const DeckFormatMark('Canva'), label: s.canvaImport,
                    tooltip: s.deckVideoCanvaTip, large: true, expand: true, wrapLabel: true, kind: ButtonKind.quiet,
                    onPressed: enabled ? () => _import(canva: true) : null),
                  MpButton(leading: const DeckFormatMark('Google Drive'), label: s.driveImport,
                    tooltip: s.deckVideoDriveTip, large: true, expand: true, wrapLabel: true, kind: ButtonKind.quiet,
                    onPressed: enabled ? () => _import(drive: true) : null),
                ]),
              ],
            ))) : videos == null || videos.isEmpty
              ? Center(child: Text(_videos == null ? _error.isEmpty ? s.libraryLoading : s.librarySearchFailed
                : query.isEmpty ? s.deckVideoEmpty : s.rdNoMatches, style: t.body, textAlign: TextAlign.center))
              : ListView.builder(key: ValueKey(query), itemCount: videos.length, itemBuilder: (_, i) => _source(t, videos[i], enabled))),
            if (_videos == null && _error.isNotEmpty)
              MpButton(tooltip: s.deckVideoReloadTip, label: s.clipRetry, onPressed: _load),
            if (!firstVideo && (!kIsWeb || show.core.protocolMinor >= 60)) ...[
              const SizedBox(height: MpSpace.s1),
              Row(children: [
                if (!kIsWeb) Expanded(child: MpButton(tooltip: s.deckVideoImportTip, label: s.deckVideoImport, icon: MpIcons.plus,
                  wrapLabel: true, busy: _importing, onPressed: enabled ? _import : null)),
                if (show.core.protocolMinor >= 60) ...[
                  if (!kIsWeb) const SizedBox(width: MpSpace.s1),
                  MpButton(label: kIsWeb ? 'Canva' : null, leading: const DeckFormatMark('Canva'), tooltip: s.deckVideoCanvaMediaTip,
                    wrapLabel: true, onPressed: enabled ? () => _import(canva: true) : null),
                  const SizedBox(width: MpSpace.s1),
                  MpButton(label: kIsWeb ? 'Drive' : null, leading: const DeckFormatMark('Google Drive'),
                    tooltip: s.deckVideoDriveTip, wrapLabel: true, onPressed: enabled ? () => _import(drive: true) : null),
                ],
              ]),
            ],
          ])),
          const SizedBox(width: MpSpace.s3),
          Expanded(flex: 7, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Text(widget.card.presentation.name.isEmpty ? widget.doc.presentation.name : widget.card.presentation.name,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodyStrong)),
              const SizedBox(width: MpSpace.s1),
              Text(s.slides(_pieces.where((p) => p.clip == null).length), style: t.caption),
            ]),
            const SizedBox(height: MpSpace.s1),
            Expanded(child: _grid(t, s, enabled)),
          ])),
        ])),
        const SizedBox(height: MpSpace.s2),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Expanded(child: Align(alignment: Alignment.centerLeft, child: SizedBox(width: 305 * t.textScale,
            child: MpSwitch(value: selected == null ? _advance :
                selected.media.playback.onEnd == MediaEnd.MEDIA_END_NEXT,
              minHeight: 36, label: s.deckVideoNext, labelLines: 2, onChanged: enabled ? _advanceChanged : null)))),
          if (index != null) ...[
            const SizedBox(width: MpSpace.s3),
            Expanded(child: Text(selected?.media.name ?? s.planSlide(_pieces[index].refs.first.pageNumber),
                style: t.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.end)),
            const SizedBox(width: MpSpace.s2),
            if (selected != null) ...[
              MpButton(icon: MpIcons.trash, kind: ButtonKind.quiet,
                tooltip: s.deckVideoRemoveTip(selected.media.name),
                onPressed: enabled ? () => _save(_pieces.toList()..removeAt(index), null) : null),
              const SizedBox(width: MpSpace.s3),
            ],
            MpButton(icon: MpIcons.arrowLeft, tooltip: s.deckVideoEarlierTip, kind: ButtonKind.quiet,
              onPressed: enabled && index > 0 ? () => _drop(index, index - 1) : null),
            const SizedBox(width: MpSpace.s1),
            MpButton(icon: MpIcons.arrowRight, tooltip: s.deckVideoLaterTip, kind: ButtonKind.quiet,
              onPressed: enabled && index < _pieces.length - 1 ? () => _drop(index, index + 2) : null),
          ],
        ]),
        if (blocked.isNotEmpty || _error.isNotEmpty && _videos != null)
          Semantics(liveRegion: true, child: Text(blocked.isNotEmpty ? blocked : _error,
            style: t.bodyStrong.copyWith(color: t.c.warn))),
      ]));
    });
  }
}
