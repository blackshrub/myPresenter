part of 'storyboard.dart';

// The sidebar and the full Library use the same selection and the same page
// images. Only a deliberate Add can change a rundown. Browsing never takes Live.
extension _BrowseDecks on _LibraryTabState {
  double get _deckHeight => 76 + 56 * (MpTheme.of(context).textScale - 1);

  // Web can park focus above the whole app as the selected cover leaves
  // the semantics tree. Recover only an abandoned scope, never another
  // field, a popup, another route, or an inactive browser tab.
  void _deckFocusChanged(bool focused) {
    if (!kIsWeb || focused || _openDeck == null) return;
    final lost = FocusManager.instance.primaryFocus;
    if (lost is! FocusScopeNode || !_deckScope.ancestors.contains(lost)) return;
    scheduleMicrotask(() {
      if (mounted && _openDeck != null && !_deckScope.hasFocus &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
          FocusManager.instance.primaryFocus == lost && _deckScope.ancestors.contains(lost)) {
        _deckScope.requestScopeFocus();
      }
    });
  }

  void _revealDeck(int index) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_deckScroll.hasClients) return;
      final p = _deckScroll.position;
      final top = index * _deckHeight;
      final bottom = top + _deckHeight;
      final target = top < p.pixels ? top : bottom > p.pixels + p.viewportDimension
          ? bottom - p.viewportDimension : p.pixels;
      if (target != p.pixels) _deckScroll.jumpTo(target.clamp(p.minScrollExtent, p.maxScrollExtent));
    });
  }

  Widget _deckBrowser(BuildContext context, BoxConstraints box, List<LibraryHit> hits,
      int current, bool split, Widget action, Widget? usage, ValueChanged<LibraryHit>? edit) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final plan = widget.view.plan;
    final deck = hits[current];
    final width = split ? (box.maxWidth * .42).clamp(0.0, 480 * t.textScale) : box.maxWidth;
    final cover = (width * .32).clamp(56.0, 114.0);
    final list = ListView.builder(
      key: PageStorageKey(('PPT', edit != null, plan.query.value)),
      controller: _deckScroll,
      scrollCacheExtent: const ScrollCacheExtent.pixels(0),
      itemCount: hits.length,
      itemExtent: _deckHeight,
      itemBuilder: (context, i) {
        final h = hits[i];
        final active = i == current && (split || _picked != null);
        final name = h.name;
        return ObjectMenu(actions: [
          ObjectAction(s.librarySeeSlides, MpIcons.grid, () => _selectDeck(i, h.id, inspect: !split)),
          if (edit != null) ObjectAction(s.editSlidesAction, MpIcons.pencil, () => edit(h)),
        ], child: Pressable(
          key: ValueKey(h.id),
          selected: active,
          semanticLabel: '${s.librarySeeSlides}, $name, ${s.slides(h.slides)}',
          onPressed: () => _selectDeck(i, h.id, inspect: !split),
          onDoubleTap: edit == null ? null : () => edit(h),
          builder: (context, st) => FocusRing(show: st.focused,
            child: AnimatedContainer(
              duration: st.pressed || active ? Duration.zero : t.dur(MpMotion.durPress),
              curve: MpMotion.easeOut,
              margin: const EdgeInsets.symmetric(vertical: MpSpace.sMinus1),
              padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1),
              decoration: BoxDecoration(
                color: st.pressed ? t.c.bgControlPress : active ? t.c.select : st.hovered ? t.c.bgRaised : null,
                border: Border.all(color: active ? t.c.selectStroke : const Color(0x00000000)),
                borderRadius: BorderRadius.circular(MpRadius.control),
              ),
              child: _DeckCover(
                key: ValueKey((h.id, _presentations[h.id]?.revision)),
                show: plan.show, id: h.id, posters: _posters,
                builder: (image, doc) {
                  final source = doc?.presentation.deck;
                  final format = deckFormat(source);
                  final missing = source?.missingFonts;
                  final meta = [
                    if (format.isNotEmpty) format,
                    s.slides(h.slides),
                    if (h.line.trim().isNotEmpty && h.line.trim() != name) h.line,
                  ].join(' · ');
                  return Row(children: [
                    if (width >= 184) ...[
                      SizedBox(width: cover, height: cover * 9 / 16, child: image),
                      const SizedBox(width: MpSpace.s1),
                    ],
                    if (format.isNotEmpty) ...[
                      DeckFormatMark(format), const SizedBox(width: MpSpace.s1),
                    ],
                    Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      MpTooltip(message: name, onlyWhenClipped: true,
                        child: Text(name, style: active ? t.bodyStrong : t.body, maxLines: 2, overflow: TextOverflow.ellipsis)),
                      MpTooltip(message: meta, onlyWhenClipped: true,
                        child: Text(meta, style: t.caption, maxLines: 1, overflow: TextOverflow.ellipsis)),
                    ])),
                    if (missing != null && missing.isNotEmpty)
                      MpTooltip(message: s.outputFontSubstitution(missing.map((font) => font.family).join(', ')),
                        child: MpIcon(MpIcons.warn, color: t.c.warn)),
                    if (!split || active) ...[
                      const SizedBox(width: MpSpace.s0),
                      MpIcon(split ? MpIcons.check : MpIcons.right, color: active ? t.c.text1 : t.c.text3),
                    ],
                  ]);
                },
              ),
            ),
          ),
        ));
      },
    );
    // Keep the grid, its scroll offset and the open slide together when a
    // resize moves this column between the list and the split workspace.
    final detail = Column(key: _deckDetail, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // Add content shows the name and the way back in its own header.
      if (split || edit != null) Padding(padding: EdgeInsets.fromLTRB(split ? MpSpace.s3 : 0, 0, 0, MpSpace.s0),
        child: Row(children: [
          if (!split) ...[
            MpButton(icon: MpIcons.left, kind: ButtonKind.ghost, tooltip: s.deckBackListTip,
              focusNode: _deckBack, onPressed: _backToDecks),
            const SizedBox(width: MpSpace.s0),
          ],
          Expanded(child: MpTooltip(message: deck.name, onlyWhenClipped: true,
            child: Text(deck.name, style: split ? t.subtitle : t.bodyStrong, maxLines: 2, overflow: TextOverflow.ellipsis))),
          const SizedBox(width: MpSpace.s1),
          if (split) action else Text(s.slides(deck.slides), style: t.caption),
        ]),
      ),
      if (split && usage != null) Padding(padding: const EdgeInsets.only(left: MpSpace.s2, bottom: MpSpace.s1), child: usage),
      Expanded(child: _DeckPages(
        key: ValueKey((deck.id, _presentations[deck.id]?.revision)),
        show: plan.show, id: deck.id, name: deck.name, posters: _posters, editable: edit != null, flush: !split,
        onInspect: split && _openDeck != deck.id ? () => _selectDeck(current, deck.id, inspect: true) : null,
      )),
    ]);
    if (split) {
      return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(width: width, child: list),
        const SizedBox(width: MpSpace.s2),
        Container(width: 1, color: t.c.strokeRegion),
        Expanded(child: detail),
      ]);
    }
    final inspecting = _openDeck == deck.id;
    return CallbackShortcuts(
      bindings: {if (inspecting) const SingleActivator(LogicalKeyboardKey.escape): _backToDecks},
      child: FocusScope(node: _deckScope, onFocusChange: _deckFocusChanged,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(child: MpPaneChange(depth: inspecting ? 1 : 0, child: inspecting ? detail : list)),
        if (inspecting || _picked == deck.id) ...[
          ?usage,
          const SizedBox(height: MpSpace.s1),
          action,
        ],
      ])),
    );
  }
}

// Let quick scrolls pass before fetching documents. The show cache merges
// requests with the page grid and LibraryPosters decodes one cover at a time.
class _DeckCover extends StatefulWidget {
  const _DeckCover({super.key, required this.show, required this.id, required this.posters, required this.builder});
  final Widget Function(Widget image, Doc? doc) builder;
  final ShowController show;
  final String id;
  final LibraryPosters posters;

  @override
  State<_DeckCover> createState() => _DeckCoverState();
}

class _DeckCoverState extends State<_DeckCover> {
  Timer? _delay;
  Doc? _doc;

  @override
  void initState() {
    super.initState();
    _doc = widget.show.cachedDoc(widget.id);
    if (_doc == null) {
      _delay = Timer(const Duration(milliseconds: 90), () async {
        final doc = await widget.show.loadDoc(widget.id);
        if (mounted && doc != null) setState(() => _doc = doc);
      });
    }
  }

  @override
  void dispose() {
    _delay?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final page = _doc?.order.firstOrNull;
    final path = page?.pageImage;
    final text = page?.text ?? '';
    final fallback = Center(child: text.isEmpty
        ? MpIcon(MpIcons.doc, color: t.c.text3)
        : Padding(padding: const EdgeInsets.all(MpSpace.s0),
            child: Text(text, maxLines: 2, style: t.caption, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis)));
    final image = ExcludeSemantics(child: ClipRRect(
      borderRadius: BorderRadius.circular(MpRadius.control),
      child: ColoredBox(color: t.c.bgMat, child: path == null || widget.posters.core.protocolMinor < 21
          ? fallback : WithLibraryPoster(
              cache: widget.posters, media: MediaAsset(path: path), loading: fallback,
              builder: (_, image) => image == null ? fallback : posterImage(image, fit: BoxFit.contain, fallback: fallback),
            )),
    ));
    return widget.builder(image, _doc);
  }
}

class _DeckPages extends StatefulWidget {
  const _DeckPages({super.key, required this.show, required this.id, required this.name, required this.posters, required this.editable, this.flush = false, this.onInspect});
  final bool editable, flush;
  final ShowController show;
  final String id, name;
  final LibraryPosters posters;
  final VoidCallback? onInspect;

  @override
  State<_DeckPages> createState() => _DeckPagesState();
}

class _DeckPagesState extends State<_DeckPages> {
  late Future<Doc?> _document = widget.show.loadDoc(widget.id);
  final _preview = OverlayPortalController();
  final _scope = FocusScopeNode(debugLabel: 'slide preview');
  FocusNode? _returnFocus;
  int? _page;

  void _open(int page) {
    setState(() => _page = page);
    if (_preview.isShowing) return;
    widget.onInspect?.call();
    _returnFocus = FocusManager.instance.primaryFocus;
    _preview.show();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _preview.isShowing && !_scope.hasFocus) _scope.requestFocus();
    });
  }

  void _close() {
    _preview.hide();
    if (_returnFocus?.context != null) _returnFocus!.requestFocus();
    _returnFocus = null;
  }

  @override
  void dispose() {
    _scope.dispose();
    super.dispose();
  }

  Widget _pagePicture(BuildContext context, SlideRef slide) {
    final s = S.of(context), t = MpTheme.of(context);
    final path = widget.posters.core.protocolMinor >= 21 ? slide.pageImage : null;
    final fallback = Center(child: SingleChildScrollView(
      padding: const EdgeInsets.all(MpSpace.s3),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (path != null || slide.text.isEmpty)
          Text(s.libraryPosterUnavailable, style: t.body.copyWith(color: t.c.warn)),
        if (path != null) MpButton(tooltip: s.tryAgainTip, label: s.editReflowRetry, icon: MpIcons.reset, onPressed: () => widget.posters.retry(path)),
        if (slide.text.isNotEmpty) Text(slide.text, style: t.subtitle, textAlign: TextAlign.center),
      ]),
    ));
    final thumb = path == null ? fallback : WithLibraryPoster(
      cache: widget.posters, media: MediaAsset(path: path),
      loading: Center(child: Text(s.outputLoading, style: t.body)),
      builder: (_, poster) => poster == null ? fallback : Semantics(image: true, label: slide.text,
        child: posterImage(poster, fit: BoxFit.contain, fallback: fallback)),
    );
    // Use the cached page immediately. Resolve fine print only for the
    // open slide. Never replace the source with a crop or a stage layout.
    final screen = programScreen(widget.show.lib.value);
    final size = slide.slide.size;
    if (screen == null || screen.alpha || screen.height == 0 || size.length != 2 || size.last <= 0 ||
        screen.width <= 640 || (screen.width / screen.height - size.first / size.last).abs() > .01) {
      return thumb;
    }
    return DraftPicture(core: widget.posters.core, request: RenderOutput(
      screenId: screen.id, slide: slide.slide, title: widget.name, section: slide.group.name, width: 1120,
    ), builder: (_, frame, info, failed) {
      if (frame == null || failed || info?.mediaMissing == true) return thumb;
      return Center(child: AspectRatio(aspectRatio: screen.width / screen.height,
        child: Semantics(image: true, label: slide.text, child: frame)));
    });
  }

  Widget _largePage(BuildContext context, List<SlideRef> order) {
    final s = S.of(context), t = MpTheme.of(context);
    final index = _page!;
    final slide = order[index];
    final next = index < order.length - 1 ? () => _open(index + 1) : null;
    final previous = index > 0 ? () => _open(index - 1) : null;
    return EditorWindow(child: CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape, includeRepeats: false): _close,
        const SingleActivator(LogicalKeyboardKey.arrowLeft): ?previous,
        const SingleActivator(LogicalKeyboardKey.arrowRight): ?next,
      },
      child: FocusScope(node: _scope, child: Semantics(
        scopesRoute: true, namesRoute: true, explicitChildNodes: true, label: widget.name,
        child: Stack(fit: StackFit.expand, children: [
          GestureDetector(excludeFromSemantics: true, onTap: _close, child: const ColoredBox(color: Color(0xb3000000))),
          SafeArea(child: Padding(padding: const EdgeInsets.all(MpSpace.s3), child: Center(
            child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1000, maxHeight: 770),
              child: MpArrive(panel: true, origin: Alignment.center, child: Container(
                decoration: BoxDecoration(color: t.c.bgPanel, border: Border.all(color: t.c.strokeStrong),
                  borderRadius: BorderRadius.circular(MpRadius.overlay), boxShadow: MpShadow.dialog),
                clipBehavior: Clip.antiAlias,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                  Padding(padding: const EdgeInsets.all(MpSpace.s1), child: Row(children: [
                    const SizedBox(width: MpSpace.s1),
                    Expanded(child: MpTooltip(message: widget.name, onlyWhenClipped: true,
                      child: Text(widget.name, style: t.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis))),
                    SlidePager(order: order, count: order.length, index: index, select: _open),
                    const SizedBox(width: MpSpace.s2),
                    MpButton(icon: MpIcons.x, tooltip: s.deckViewerCloseTip, kind: ButtonKind.ghost, large: true, onPressed: _close),
                  ])),
                  Flexible(child: AspectRatio(aspectRatio: 16 / 9, child: ColoredBox(
                    color: t.c.bgMat, child: _pagePicture(context, slide),
                  ))),
                ]),
              )),
            ),
          ))),
        ]),
      )),
    ));
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Doc?>(
    future: _document,
    builder: (context, snapshot) {
      final s = S.of(context);
      final order = snapshot.data?.order;
      if (order != null && order.isNotEmpty) {
        final missing = snapshot.data!.presentation.deck.missingFonts;
        final pages = OverlayPortal(
          controller: _preview, overlayChildBuilder: (context) => _largePage(context, order),
          child: SlideGrid(tiles: order, columns: 3, selected: _page, posters: widget.posters, onPressed: _open, enlarge: true, flush: widget.flush),
        );
        final arrange = widget.editable && _canArrange(snapshot.data!);
        final share = widget.editable && widget.show.core.protocolMinor >= 53 && _speakerPresentation(snapshot.data!);
        if (missing.isEmpty && !arrange && !share) return pages;
        final t = MpTheme.of(context);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (arrange || share) Padding(
            padding: const EdgeInsets.only(bottom: MpSpace.s1),
            child: Wrap(alignment: WrapAlignment.end, spacing: MpSpace.s1, runSpacing: MpSpace.s1, children: [
              if (share) SpeakerRemote(show: widget.show, id: widget.id, inline: true),
              if (arrange) MpButton(
                tooltip: s.arrangeSlidesTip,
                label: s.slideOrder, icon: MpIcons.grip, kind: ButtonKind.quiet,
                onPressed: () => _arrangeSlides(context, widget.show, snapshot.data!),
              ),
            ]),
          ),
          if (missing.isNotEmpty) Padding(padding: EdgeInsets.symmetric(horizontal: widget.flush ? 0 : MpSpace.s3, vertical: MpSpace.s0),
            child: Text(s.outputFontSubstitution(missing.map((f) => f.family).join(', ')), maxLines: 2,
              overflow: TextOverflow.ellipsis, style: t.caption.copyWith(color: t.c.warn))),
          Expanded(child: pages),
        ]);
      }
      if (snapshot.connectionState == ConnectionState.waiting) {
        return Center(child: Text(s.outputLoading, style: MpTheme.of(context).body));
      }
      return Center(child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(order == null ? s.libraryPosterUnavailable : s.planCheckNoSlides, style: MpTheme.of(context).body, textAlign: TextAlign.center),
        if (snapshot.data == null) MpButton(tooltip: s.tryAgainTip, label: s.editReflowRetry, onPressed: () {
          setState(() => _document = widget.show.loadDoc(widget.id));
        }),
      ])));
    },
  );
}
