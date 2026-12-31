part of 'look_editor.dart';

/// The card inspector and the shared preset editor use the same screen,
/// hit targets and render path. Editing the card keeps its own draft history.
class _OutputEditor extends StatefulWidget {
  const _OutputEditor({super.key, required this.editor, required this.base, required this.shown,
    required this.samples, required this.usage, required this.after, required this.compare,
    required this.pick, required this.onPick});
  final LookEditor editor;
  final LookInfo base, shown;
  final List<(String, Slide)> samples;
  final LookUsage? usage;
  final bool after;
  final VoidCallback compare;
  final String pick;
  final ValueChanged<String> onPick;

  @override
  State<_OutputEditor> createState() => _OutputEditorState();
}

ScreenLookInfo _rowForEdit(LookInfo look, String id) {
  final saved = look.screens.where((s) => s.screenId == id).firstOrNull;
  if (saved != null) return saved;
  final row = ScreenLookInfo(screenId: id, foreground: true, background: true);
  look.screens.add(row);
  return row;
}

enum _MotionLevel { preset, card, slide, repeat }
typedef _MotionScope = (_MotionLevel, String);

typedef _FontSample = ({String family, bool bold, bool italic, bool? translation, String? screen, int layer});

class _OutputEditorState extends State<_OutputEditor> {
  Drafts get d => widget.editor.drafts;
  SetupController get setup => d.setup;
  bool get card => d.cardLook != null;
  bool get locked => widget.editor.locked || !widget.after;
  late int _page = widget.editor.startSlide;
  bool _pagePicked = false;
  late String? _screen = widget.editor.previewScreen;
  final _canvas = GlobalKey<EditCanvasState>();
  final _fontSample = ValueNotifier<_FontSample?>(null);
  OutputPicture? _lastDraft;
  Timer? _fontDelay;
  int _selected = -1;
  final _selections = <String,int>{};
  bool _safe = false, _ratio = true, _imageRatio = true;
  MediaPoster? _poster;
  _PresetSample? _chosen;
  bool get _original => _chosen == null && widget.pick == 'typical';
  /// The background of the card or the example itself, until a choice in the draft takes it away.
  String get _ownFile => _chosen?.background.isNotEmpty == true ? _chosen!.background :
      _original && (d.ownFile || !widget.after) ? widget.editor.background : '';
  MediaItem? get _media => _original ? widget.editor.media : _chosen?.media;
  bool get _scripturePreset => widget.base.name == 'Ayat' || widget.usage?.autoKind == ContentKind.CONTENT_KIND_SCRIPTURE ||
      widget.base.screens.any((r) => r.template.elements.any((e) =>
          e.hasText() && (e.text.name == 'Scripture verse' || e.text.name == 'Scripture reference')));

  PresetExample? exampleFor(String name) {
    final source = _original ? widget.editor.sourceSlides : _chosen?.slides;
    final slides = source ?? [
      for (final (index, entry) in widget.samples.indexed) SlideRef(index, entry.$2, Group()),
    ];
    if (slides.isEmpty) return null;
    return (
      name: name, screen: _screen ?? '', page: _page, slides: slides, media: _media,
      title: _chosen?.title ?? (_original ? widget.editor.title : null) ?? widget.samples.firstOrNull?.$1 ?? '',
      background: _original ? widget.editor.background : _chosen?.background ?? '',
      segment: _original ? widget.editor.segment : _chosen?.segment,
      upcoming: _original ? widget.editor.upcoming : _chosen?.upcoming,
    );
  }

  bool get _posterPreset => _enhanced && (const ['Pengumuman','Full'].contains(widget.base.name)
      || widget.usage?.autoKind == ContentKind.CONTENT_KIND_FULL_PICTURE);
  bool get _deckPreset => const ['Khotbah','Slide'].contains(widget.base.name)
      || widget.usage?.autoKind == ContentKind.CONTENT_KIND_PRESENTATION;
  List<MediaAsset>? _assets;
  bool _shelfFailed = false;
  int _shelfTicket = 0;
  _AssetUse? _browse;
  FocusNode? _addButton;
  final _galleryBack = FocusNode(debugLabel: 'Close gallery');
  bool get _enhanced => setup.core.protocolMinor >= 24;
  bool _breaks = false;
  double _beforeBreaksTop = 0;
  final _activePortion = GlobalKey();
  (String, int, int, String)? _visiblePortion;
  bool _exampleTimer = false;
  bool _fitting = false;
  StatusNote? _fitNote;
  void _fitMessage(StatusNote message) {
    _fitNote = message;
    setup.show.say(message);
  }
  Future<List<PresetVersion>>? _history;
  void _openHistory() {
    if (card || setup.core.protocolMinor < 44 || d.hasChanges) return;
    setState(() {
      _overview = false;
      // A disconnected booth can fail before the next frame attaches FutureBuilder.
      // It still receives the original failure and displays Retry.
      _history = setup.core.request(Request(getDisplayPresets: GetDisplayPresets(historyFor: widget.base.id)))
          .then((reply) => reply.displayPresets.versions.where((v) => v.hasPreset()).toList())
          ..ignore();
    });
    if (widget.after) widget.compare();
  }

  void _useVersion(DisplayPreset preset) {
    if (widget.editor.locked || setup.show.remoteReadOnly || d.hasChanges) return;
    final s = S.of(context);
    if (!d.restoreVersion(widget.base, preset)) {
      setup.show.say(StatusNote(Note.refused, arg: s.layoutIncompatible));
      return;
    }
    widget.compare();
    setup.show.say(StatusNote(Note.editor, arg: s.layoutRestored));
  }
  TextBox? _copiedStyle;

  EdgeInsets _margins(ScreenDesign design) {
    final m = design.safeMargins;
    if (m.length != 4 || m.any((v) => !v.isFinite || v < 0 || v > .45)) return defaultMargins;
    return EdgeInsets.fromLTRB(m[0], m[1], m[2], m[3]);
  }

  EdgeInsets _forScreen(String? id) {
    final row = widget.shown.screens.where((r) => r.screenId == id).firstOrNull;
    return row == null ? defaultMargins : _margins(row.design);
  }
  bool? _multi;
  bool _translation = false;
  int _examplePairs = 2;

  bool _song(Slide slide) => setup.core.protocolMinor >= 41 &&
      (widget.base.name == 'Lirik' || widget.usage?.autoKind == ContentKind.CONTENT_KIND_LYRICS ||
          slide.hasLyricLanguages() || widget.shown.screens.any((r) => r.design.hasLyricMain() || r.design.hasLyricTranslation())) &&
      !_scripturePreset && slide.elements.any((e) => e.hasText() && e.text.name != _fixedText);

  // The example is only a render request. It is never copied into the song or preset.
  Slide _lyricPreview(Slide original, bool multi, S s) {
    if (multi == original.hasLyricLanguages()) return original;
    final sample = original.deepCopy();
    final text = sample.elements.where((e) => e.hasText() && e.text.name != _fixedText).toList();
    if (text.isEmpty) return original;
    if (!multi) {
      final pair = sample.lyricLanguages;
      final sung = pair.translations.where((t) => t.language == pair.primary).firstOrNull;
      if (sung != null) text.first.text.text = sung.text;
      return sample..clearLyricLanguages();
    }
    for (final e in text.skip(1)) { e.text.clearText(); }
    text.first.text.text = _examplePairs == 1 ? 'We sing with one voice' : 'We sing with one voice\nOur hearts are full of praise';
    return sample..label = s.lyricMultiExample..lyricLanguages = LyricLanguages(
      source: 'en', primary: 'en', pairsPerSlide: _examplePairs, translations: [
        LyricTranslation(language: 'id', text: _examplePairs == 1 ? 'Kami bernyanyi sehati' : 'Kami bernyanyi sehati\nHati kami penuh pujian'),
      ]);
  }
  String? _panel;
  final _panelButtons = <String, FocusNode>{};
  String? _mask;
  (int, Rect)? _drag;
  Slide? _example;
  int _retry = 0;
  final _scroll = ScrollController();
  final _overviewButton = FocusNode(debugLabel: 'All screens');
  bool _overview = false;
  final _viewer = OverlayPortalController();
  final _viewerScope = FocusScopeNode(traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop);
  final _enlargeButton = FocusNode(debugLabel: 'Enlarge output preview');
  bool get _clean => _viewer.isShowing;

  void _openPreview() {
    _tryFont(null);
    setState(_viewer.show);
  }

  void _closePreview() {
    setState(_viewer.hide);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _enlargeButton.context != null) _enlargeButton.requestFocus();
    });
  }

  // Keep the draft, its inspectors and the compositor subscription alive.
  // Only the picture and page controls move into this read-only view.
  Widget _largePreview(BuildContext context, Widget body, String screen, String title,
      int index, int count, List<SlideRef>? order) {
    final s = S.of(context), t = MpTheme.of(context);
    final previous = index > 0 ? () => _go(index - 1) : null;
    final next = index + 1 < count ? () => _go(index + 1) : null;
    final heading = '${s.outputShowProgram} · $screen';
    return EditorWindow(child: CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape, includeRepeats: false): _closePreview,
        const SingleActivator(LogicalKeyboardKey.arrowLeft): ?previous,
        const SingleActivator(LogicalKeyboardKey.arrowRight): ?next,
      },
      child: FocusScope(autofocus: true, node: _viewerScope,
        child: Semantics(scopesRoute: true, namesRoute: true, explicitChildNodes: true, label: heading,
          child: ColoredBox(color: t.c.bgBase, child: SafeArea(child: LayoutBuilder(builder: (context, bounds) {
            final width = bounds.maxWidth / t.textScale;
            final compact = width < 640;
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3, vertical: MpSpace.s2),
                child: Row(children: [
                  MpButton(icon: MpIcons.arrowLeft, label: compact ? null : s.outputBackToEditor,
                    tooltip: s.backToEditorTip, kind: ButtonKind.quiet,
                    autofocus: true, onPressed: _closePreview),
                  const SizedBox(width: MpSpace.s3),
                  Expanded(child: MpTooltip(message: heading, onlyWhenClipped: true,
                    child: Text(heading, style: t.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis))),
                  if (width >= 810 && title.isNotEmpty) ...[
                    const SizedBox(width: MpSpace.s2),
                    ConstrainedBox(constraints: BoxConstraints(maxWidth: bounds.maxWidth * .3),
                      child: Text(title, textAlign: TextAlign.end, style: t.caption,
                      maxLines: 1, overflow: TextOverflow.ellipsis)),
                  ],
                  if (count > 1) ...[
                    const SizedBox(width: MpSpace.s2),
                    SlidePager(order: order, count: count, index: index, compact: compact, select: _go),
                  ],
                ])),
              Expanded(child: body),
            ]);
          }))),
        )),
    ));
  }

  void _closeOverview([String? screen]) {
    setState(() => _overview = false);
    if (screen != null && screen != _screen) _select(screen);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _overviewButton.context != null) _overviewButton.requestFocus();
    });
  }

  @override
  void initState() {
    super.initState();
    final screens = setup.show.lib.value.contentScreens;
    if (_screen?.isNotEmpty != true) _screen = programScreen(setup.show.lib.value)?.id ?? screens.firstOrNull?.id;
    if (card && setup.usage.value == null) unawaited(setup.loadUsage());
    if (_enhanced) {
      setup.show.mediaVersion.addListener(_loadShelf);
      unawaited(_loadShelf());
    }
    if (!card) {
      unawaited(_initialSample());
      _loadTypical();
    }
    _selected = _initialLayer(_screen);
    if (_media case final media?) unawaited(_loadArt(media));
  }

  @override
  void dispose() {
    _fontDelay?.cancel();
    _fontSample.dispose();
    setup.show.mediaVersion.removeListener(_loadShelf);
    for (final button in _panelButtons.values) { button.dispose(); }
    _galleryBack.dispose();
    _overviewButton.dispose();
    _enlargeButton.dispose();
    _viewerScope.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(_OutputEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.after && !oldWidget.after) {
      _history = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_overview) _canvas.currentState?.focusCanvas();
      });
    }
    if (!card && oldWidget.usage?.typical != widget.usage?.typical) _loadTypical();
  }

  void _loadTypical() {
    final id = widget.usage?.typical;
    if (id != null && id.isNotEmpty && widget.editor.sourceSlides == null) {
      unawaited(setup.show.loadDoc(id));
    }
  }

  void _pickSample(String pick, _PresetSample? choice) {
    setState(() {
      _chosen = choice;
      _multi = null;
      _poster = null;
      _page = choice == null && pick == 'typical' ? widget.editor.startSlide : 0;
      _selections.clear();
    });
    widget.onPick(pick);
    final media = choice?.media ?? (choice == null && pick == 'typical' ? widget.editor.media : null);
    if (media != null) unawaited(_loadArt(media));
    _inspect(media != null && setup.show.lib.value.screens.any((s) => s.id == _screen && !s.stage) ? 0 : -1);
  }

  Future<void> _initialSample() async {
    final show = setup.show;
    final verse = _scripturePreset;
    try {
      if (verse && widget.samples.isEmpty && widget.editor.sourceSlides == null) {
        await show.loadBibles();
        if (!mounted || show.bible.value.isEmpty) return;
        final p = await show.previewScripture('Yohanes 3:16', parts: 1);
        if (mounted) setState(() => _example = p.groups.firstOrNull?.slides.firstOrNull);
      }
    } on Object {
      // A booth can run without an installed Bible. Library samples still work.
    }
  }

  // Text is the primary task on a verse or song card. Match real layer
  // indices, including a template with a reference above the verse.
  int _initialLayer(String? id) {
    final screen = setup.show.lib.value.screens.where((s) => s.id == id).firstOrNull;
    if (screen == null || screen.stage) return -1;
    if (_media != null) return 0;
    if (!card) return -1;
    final row = widget.shown.screens.where((s) => s.screenId == id).firstOrNull;
    if (row?.foreground == false) return -1;
    final sample = widget.editor.sourceSlides?.elementAtOrNull(_page)?.forScreen(screen).slide;
    final source = row?.hasTemplate() == true ? row!.template : sample;
    if (source == null) return -1;
    final verse = widget.editor.allowBreaks || sample != null && VersePages.supported(sample);
    if (!verse && !widget.editor.inspectText && !_song(sample ?? source)) return -1;
    final layers = row?.design.layers;
    for (final (i, element) in source.elements.where((e) => !e.hasVideo()).indexed) {
      if (!element.hasText() || layers?.hidden.contains(i) == true || layers?.locked.contains(i) == true) continue;
      if (!widget.editor.inspectText && (element.text.name == _fixedText || element.text.name == 'Scripture reference')) continue;
      return i;
    }
    return -1;
  }

  void _select(String id) {
    if (_screen == id) { _inspect(-1); return; }
    // Follow the selected lyric role when comparing two presentation screens.
    int? slot(String? screen) => widget.shown.screens.where((r) => r.screenId == screen && r.foreground)
        .firstOrNull?.template.elements.indexWhere((e) => e.hasText() && e.text.name != _fixedText);
    final follow = _multi != null && _selected >= 0 && _selected == slot(_screen) ? slot(id) : null;
    setState(() {
      if (_screen != null) _selections[_screen!] = _selected;
      _screen = id;
      _motionScope = null;
      _beforeBreaksTop = 0;
      _exampleTimer = false;
      _browse = null;
      _selected = follow != null && follow >= 0 ? follow : _selections[id] ?? _initialLayer(id);
      _drag = null;
      _panel = null;
      _mask = null;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    widget.editor.onSelectScreen?.call(id);
    d.rememberPage?.call(id, _page);
  }

  void _change(String id, void Function(ScreenLookInfo row) body, {String? merge}) {
    if (locked) return;
    d.editLook(widget.base, (look) => body(_rowForEdit(look, id)), merge: merge);
  }

  void _makeTemplate(ScreenLookInfo row, String id, Slide source) {
    if (!row.hasTemplate()) {
      final template = Slide(id: '${widget.base.id}:$id', size: source.size, enabled: true);
      for (final e in source.elements) {
        if (e.hasVideo()) continue;
        final layer = e.deepCopy();
        // A new style is a set of boxes. Never copy a specific verse into it.
        if (layer.hasText()) layer.text.clearText();
        template.elements.add(layer);
      }
      row..template = template..themed = true;
    }
  }

  // Index 0 is the picture itself. It belongs to the card, stays at the
  // back and is never serialized as part of a preset's overlay.
  final _pictureAnchor = Element();
  bool _isArtwork(Slide source) => identical(source.elements.firstOrNull, _pictureAnchor);

  Slide _artworkSource(ScreenInfo screen, ScreenDesign design) {
    final art = design.pictureOverlay;
    final size = _pixelSize(screen);
    return Slide(id: art.id.isEmpty ? '${widget.base.id}:${screen.id}:art' : art.id,
      enabled: true, size: art.size.length == 2 ? art.size : [size.width,size.height],
      elements: [_pictureAnchor,...art.elements]);
  }

  void _edit(String id, Slide source, void Function(List<Element>) edit, {String? merge, int? moved, int? to, void Function(LayerSettings)? flags}) {
    _change(id, (row) {
      if (_isArtwork(source)) {
        final design = row.ensureDesign();
        if (moved != null && design.hasPictureLayers()) _moveFlags(design.pictureLayers,moved,to);
        if (flags != null && design.hasPictureLayers()) flags(design.pictureLayers);
        final layers = [_pictureAnchor, ...design.pictureOverlay.elements];
        edit(layers);
        if (layers.length == 1) {
          design.clearPictureOverlay();
        } else {
          design.pictureOverlay = Slide(id:source.id, enabled:true, size:source.size, elements:layers.skip(1));
        }
        return;
      }
      _makeTemplate(row, id, source);
      if (moved != null && row.design.hasLayers()) _moveFlags(row.design.layers, moved, to);
      if (flags != null && row.design.hasLayers()) flags(row.design.layers);
      edit(row.template.elements);
    }, merge: merge);
  }

  void _position(String id, Slide source, int index, Rect rect, {String? merge}) {
    if (!rect.isFinite || rect.isEmpty) return;
    _edit(id, source, (els) {
      final before = _layerRect(els[index]);
      _coordinates(els[index])..clear()..addAll(listOf(rect));
      _moveGroup(els, index, before, rect);
    }, merge: merge);
  }

  // Keep handles local and instantaneous. Only the large canvas requests
  // drafts while dragging. The thumbnail rail and undo stack change on drop.
  void _tryFont(_FontSample? font) {
    _fontDelay?.cancel();
    if (!mounted) return;
    if (font == null) {
      if (_fontSample.value != null) scheduleMicrotask(() { if (mounted) _fontSample.value = null; });
      return;
    }
    // Scrolling across a long list must not ask the booth to render every
    // family under the pointer. Only the large canvas previews the choice.
    _fontDelay = Timer(const Duration(milliseconds: 95), () {
      if (mounted && !locked && _screen == font.screen && _selected == font.layer) _fontSample.value = font;
    });
  }

  RenderOutput _fontPicture(RenderOutput request, Slide source, bool stage, bool picture, _FontSample font) {
    if (font.layer != _selected || font.screen != request.screenId || locked) return request;
    final copy = request.deepCopy();
    final id = copy.screenId;
    Element? layer;
    if (stage) {
      layer = _stageFor(copy.preset.stage, id).elements.elementAtOrNull(font.layer)?.element;
    } else {
      final row = _rowForEdit(copy.preset.look, id);
      if (!picture) _makeTemplate(row, id, source);
      if (font.translation case final translation?) {
        final style = lyricStyleFor(row.design, translation).deepCopy()
          ..font = font.family..italic = font.italic..bold = font.bold;
        if (translation) {
          row.ensureDesign().lyricTranslation = style;
        } else {
          row.ensureDesign().lyricMain = style;
        }
        return copy;
      }
      layer = picture ? row.design.pictureOverlay.elements.elementAtOrNull(font.layer - 1)
          : row.template.elements.elementAtOrNull(font.layer);
    }
    if (layer == null || !layer.hasText()) return request;
    layer.text..font = font.family..italic = font.italic..bold = font.bold;
    return copy;
  }

  RenderOutput? _dragPicture(RenderOutput request, ScreenInfo screen, Slide source, bool stage, bool picture) {
    final drag = _drag;
    if (drag == null) return request;
    final (i, rect) = drag;
    if (rect.isEmpty || !rect.isFinite) return null;
    final id = request.screenId;
    if (stage) {
      final copy = request.deepCopy();
      final layer = _stageFor(copy.preset.stage, id).elements.elementAtOrNull(i);
      if (layer == null) return null;
      _stageRect(layer, rect);
      return copy;
    }
    final copy = request.deepCopy();
    final row = _rowForEdit(copy.preset.look, id);
    if (picture && i == 0) {
      _writePictureRect(row.ensureDesign(), _pixelSize(screen), rect);
      return copy;
    }
    if (!picture) _makeTemplate(row, id, source);
    final els = picture ? row.design.pictureOverlay.elements : row.template.elements;
    final at = picture ? i - 1 : i;
    final layer = els.elementAtOrNull(at);
    if (layer == null) return null;
    final before = _layerRect(layer);
    _coordinates(layer)..clear()..addAll(listOf(rect));
    _moveGroup(els, at, before, rect);
    return copy;
  }

  List<Slide> _fallbackSlides(S s) {
    final first = _fallback(s);
    first.notes = s.outputExampleNotes;
    if (first.elements.length > 1 || first.elements.isEmpty || _deckPreset) return [first];
    return [first, first.deepCopy()..id = 'sample2'..elements.first.text.text = s.outputDefaultLine];
  }

  Slide _fallback(S s) {
    if (_example != null) return _example!.deepCopy();
    if (_posterPreset || _deckPreset && _artwork) return Slide(id:'empty-poster',label:s.outputMediaExample,enabled:true,size:[1920,1080]);
    final verse = _scripturePreset;
    return Slide(id: 'sample', label: s.layoutExample, size: [1920, 1080], enabled: true, elements: [
      Element(text: TextBox(name: verse ? 'Scripture verse' : '', text: verse ? s.presetVerse : _deckPreset ? s.outputExampleTitle : s.layoutExampleSong,
        font: 'Noto Sans', size: 72, color: [1, 1, 1, 1], rect: [180, 150, 1560, 660])),
      if (verse) Element(text: TextBox(name: 'Scripture reference', text: s.presetReference,
        font: 'Noto Sans', size: 48, color: [1, 1, 1, 1], rect: [180, 830, 1560, 110])),
    ]);
  }

  void _showPortion() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final part = _activePortion.currentContext;
      if (!mounted || part == null || !_scroll.hasClients) return;
      final box = part.findRenderObject();
      final pane = Scrollable.maybeOf(part)?.context.findRenderObject();
      if (box is! RenderBox || pane is! RenderBox || !box.hasSize || !pane.hasSize) return;
      final y = box.localToGlobal(Offset.zero, ancestor: pane).dy;
      if (y >= 0 && y + box.size.height <= pane.size.height) return;
      _scroll.position.ensureVisible(box, alignment: box.size.height > pane.size.height ? 0 : .5,
        duration: MpTheme.of(context).dur(MpMotion.durMenu), curve: MpMotion.easeOut);
    });
  }

  void _go(int i) {
    final different = _breaks && _verse(i)?.verse.id != _verse(_page)?.verse.id;
    setState(() {
      _page = i;
      _pagePicked = true;
      _motionScope = null;
      _drag = null;
      if (different) {
        _selected = -1;
        _panel = null;
        _beforeBreaksTop = 0;
      }
    });
    if (_screen != null) d.rememberPage?.call(_screen!, i);
  }

  ({VersePages verse, List<int> cuts, int at})? _verse(int index) {
    final source = widget.editor.sourceSlides;
    if (!widget.editor.allowBreaks || source == null) return null;
    var at = 0;
    for (var i = 0; i < source.length;) {
      final verse = VersePages.at(source, i);
      if (verse == null) {
        at++;
        i++;
        continue;
      }
      final rule = d.verseBreaks.where((x) => x.firstSlideId == verse.id).firstOrNull;
      final cuts = rule?.afterCharacters ?? verse.original;
      if (index >= at && index <= at + cuts.length) return (verse: verse, cuts: cuts, at: at);
      i += verse.sources.length;
      at += cuts.length + 1;
    }
    return null;
  }

  DisplayPreset _draftPreset() {
    final stage = d.appliedStages.where((x) => x.name == widget.base.name).firstOrNull ?? d.cardStage;
    return DisplayPreset(look: d.look(widget.base.id) ?? widget.base, stage: stage == null ? null : d.stage(stage.id));
  }

  Future<void> _fitVerse(VersePages verse, List<int> cuts, int at) async {
    if (_fitting || locked || widget.editor.breaksLocked) return;
    final preset = _draftPreset().deepCopy();
    final source = verse.pages(const []).single;
    final page = _page;
    final s = S.of(context);
    setState(() => _fitting = true);
    try {
      final result = await setup.core.request(Request(fitText: FitText(verse: source, preset: preset)),
          timeout: const Duration(seconds: 20));
      if (!mounted || locked || widget.editor.breaksLocked || page != _page) return;
      final current = _verse(_page);
      if (current == null || current.at != at || !listEquals(cuts, current.cuts) ||
          current.verse.pages(const []).single != source || _draftPreset() != preset) {
        return;
      }
      final count = result.textFit.verseParts;
      final screens = result.textFit.constrainedScreens.where((e) => e.isNotEmpty).join(', ');
      if (!result.hasTextFit() || count < 1 || count > 12) {
        _fitMessage(StatusNote(Note.refused, arg: screens.isEmpty ? s.layoutFitFailed : s.layoutFitManual(screens)));
        return;
      }
      final next = verse.split(count);
      if (!listEquals(cuts, next)) _paginate(verse, next, at);
      if (next.isNotEmpty && !_breaks) _showBreaks(true);
      _fitMessage(StatusNote(Note.editor, arg: count == 1 ? s.layoutFitOne : s.layoutFitChange(count)));
    } on CoreError {
      if (mounted) _fitMessage(StatusNote(Note.refused, arg: s.layoutFitFailed));
    } finally {
      if (mounted) setState(() => _fitting = false);
    }
  }

  void _paginate(VersePages verse, List<int> cuts, int at, {int page = 0}) {
    if (locked || widget.editor.breaksLocked) return;
    if (_fitNote != null && identical(setup.show.note.value, _fitNote)) setup.show.note.value = null;
    setState(() {
      _page = at + page;
      _drag = null;
    });
    if (_breaks && cuts.isEmpty) _showBreaks(false);
    if (_screen != null) d.rememberPage?.call(_screen!, _page);
    d.paginate([
      ...d.verseBreaks.where((e) => e.firstSlideId != verse.id),
      if (!listEquals(cuts, verse.original)) verse.rule(cuts),
    ]);
  }

  // Page boundaries change the words, not the layer being styled. The
  // inspector temporarily covers that layer's controls while editing breaks.
  void _showBreaks(bool open) {
    _canvas.currentState?.focusCanvas();
    if (open) _beforeBreaksTop = _scroll.hasClients ? _scroll.offset : 0;
    setState(() {
      _breaks = open;
      _browse = null;
      _exampleTimer = false;
      _drag = null;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    if (!open && _beforeBreaksTop > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _breaks || !_scroll.hasClients) return;
        _scroll.jumpTo(_beforeBreaksTop.clamp(0, _scroll.position.maxScrollExtent));
      });
    }
  }

  bool get _layers => setup.core.protocolMinor >= 25;
  bool get _artwork => setup.core.protocolMinor >= 26;
  String get _stageId => _screen ?? setup.show.lib.value.screens.where((s) => s.stage).first.id;

  void _stageEdit(StageLayoutInfo base, void Function(StageLayoutInfo) edit, {String? merge, String? target}) {
    if (locked) return;
    final id = target ?? _stageId;
    final separate = _layers && setup.show.lib.value.screens.where((s) => s.stage).length > 1;
    d.editStage(base, (layout) {
      final current = _stageFor(layout, id);
      edit(current);
      _putStage(layout, current, id, separate);
    }, merge: merge == null ? null : '$id:$merge');
  }

  void _inspect(int index, {bool focus = false}) {
    // Removing the inspector's back button must not transfer focus to the
    // last text layer and immediately reopen its inspector.
    if (index < 0) _canvas.currentState?.focusCanvas();
    setState(() {
      _selected = index;
      _browse = null;
      _panel = null;
      _breaks = false;
      _beforeBreaksTop = 0;
      _exampleTimer = false;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    if (index < 0 && _assets == null && _enhanced) unawaited(_loadShelf());
    if (focus && index >= 0) _canvas.currentState?.focusItem(index);
  }

  void _cancelDrag() => setState(() => _drag = null);

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final screens = setup.show.lib.value.contentScreens;
    final stage = d.cardStage ?? d.appliedStages.where((l) => l.name == widget.base.name).firstOrNull;
    final targets = [for (final x in screens) if (!x.stage || stage != null) x];
    final screen = targets.where((x) => x.id == _screen).firstOrNull ??
        programScreen(setup.show.lib.value) ?? targets.firstOrNull;
    if (screen == null) return Center(child: Text(s.edNoSlides, style: t.body));
    final id = screen.id;
    final look = widget.shown;
    final row = look.screens.where((x) => x.screenId == id).firstOrNull ??
        ScreenLookInfo(screenId: id, foreground: true, background: true);
    final allStages = stage == null ? null : widget.after ? d.stage(stage.id) : stage;
    final monitor = allStages != null && screen.stage ? _stageFor(allStages, id) : null;
    final onStage = monitor != null && stage != null;
    final sources = _original ? widget.editor.sourceSlides : _chosen?.slides;
    final order = sources == null ? null : VersePages.paginate(sources, d.verseBreaks);
    final slides = order?.map((x) => x.forScreen(screen).slide).toList() ?? widget.samples.map((p) => p.$2).toList();
    if (slides.isEmpty || (!card && widget.base.name == _songPreset && _chosen == null &&
        !slides.any((sl) => sl.elements.any((e) => e.hasText() && e.text.text.trim().isNotEmpty)))) {
      slides..clear()..addAll(_fallbackSlides(s));
    }
    var index = _page.clamp(0, slides.length - 1);
    if (!card && widget.base.name == _songPreset && _page == 0 && !_pagePicked &&
        !slides[0].elements.any((e) => e.hasText() && e.text.text.trim().isNotEmpty)) {
      final firstText = slides.indexWhere((sl) => sl.elements.any((e) => e.hasText() && e.text.text.trim().isNotEmpty));
      if (firstText > 0) {
        index = firstText;
        _page = firstText;
        _pagePicked = true;
      }
    }
    // Undoing a split can remove the page we are looking at. Keep navigation,
    // automatic fitting, draft recovery and the selected row on the same page.
    if (index != _page && order != null && order.isNotEmpty) {
      _page = index;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _screen == id && _page == index) d.rememberPage?.call(id, index);
      });
    }
    final actual = slides[index];
    final song = _song(actual);
    final multi = _multi ?? actual.hasLyricLanguages();
    final example = song && multi && !actual.hasLyricLanguages();
    final sample = song ? _lyricPreview(actual, multi, s) : actual;
    final current = identical(sample, actual) ? order?.elementAtOrNull(index) : null;
    final following = order?.skip(index + 1).where((r) => r.enabled).firstOrNull;
    final sampleTitle = sample.label.isNotEmpty ? sample.label.replaceFirst(RegExp(r'\s*·\s*\d+/\d+$'), '') : widget.samples.elementAtOrNull(index)?.$1 ?? '';
    final verse = _verse(index);
    final editingBreaks = _breaks && verse != null && verse.cuts.isNotEmpty;
    final portion = editingBreaks ? (verse.verse.id, index, verse.cuts.length, id) : null;
    if (_visiblePortion != portion) {
      _visiblePortion = portion;
      if (portion != null) _showPortion();
    }
    final picture = sample.id == 'empty-poster' || _enhanced && !sample.elements.any((e) => e.hasText() && e.text.text.isNotEmpty) &&
        sample.elements.any((e) => e.hasImage() || e.hasVideo());
    final template = picture && _artwork ? _artworkSource(screen,row.design)
        : row.hasTemplate() && !picture ? row.template : sample;
    final source = template.elements.any((e) => e.hasVideo())
        ? (template.deepCopy()..elements.removeWhere((e) => e.hasVideo())) : template;
    final elements = row.foreground && (!picture || _artwork) ? source.elements : const <Element>[];
    final presentation = _deckPreset || sample.hasSourceText() && picture && _media == null;
    final canUseSpeaker = setup.core.protocolMinor >= 56 && (presentation || monitor?.speakerMonitor == true);
    final speaker = onStage && canUseSpeaker && monitor.speakerMonitor;
    final flags = onStage ? monitor.layers : picture && _artwork ? row.design.pictureLayers : row.design.layers;
    final objects = <_DesignObject>[
      if (onStage) ...[
        if (!speaker) for (final (i, e) in monitor.elements.indexed)
          (text: _stageName(s,e), detail: e.link.hasNone() ? _layerDetail(e.element, fixed: true) : null, icon: stageElementIcon(e), form: _shapeForm(e.element), hidden: flags.hidden.contains(i), locked: flags.locked.contains(i)),
      ] else ...[
        if (picture && (row.foreground || !_artwork))
          (text: s.outputPicture, detail: null, icon: sample.elements.any((e) => e.hasVideo()) ? MpIcons.film : MpIcons.image, form: null,
            hidden: !row.foreground || _artwork && flags.hidden.contains(0), locked: flags.locked.contains(0)),
        for (final (i, e) in elements.indexed.where((pair) => !picture || pair.$1 > 0))
          (text: _name(s,e), detail: _layerDetail(e, fixed: picture), icon: e.hasText() ? MpIcons.text : e.hasImage() ? MpIcons.image : MpIcons.box, form: _shapeForm(e),
            hidden: flags.hidden.contains(i), locked: flags.locked.contains(i)),
      ],
    ];
    final sel = _selected >= 0 && _selected < objects.length && !editingBreaks ? _selected : -1;
    final selected = sel < 0 ? null : objects[sel];
    // the box or fade behind the main text belongs to the screen's look, listed after the text
    final textIndex = !onStage && !picture && row.foreground ? mainText(elements) : -1;
    final hasBand = textIndex >= 0 && row.band.kind != BandKind.BAND_KIND_NONE;
    final bandSelected = hasBand && _selected == _textBackground && !editingBreaks;
    final _DesignObject bandItem = (text: s.textBackground, detail: null, icon: MpIcons.layers, form: null, hidden: false, locked: false);
    final next = slides.skip(index + 1).where((slide) => order == null || slide.enabled).firstOrNull;
    final upcoming = _original ? widget.editor.upcoming : _chosen?.upcoming;
    final cue = next == null ? upcoming : null;
    final nextLook = cue?.look;
    final samePreset = nextLook != null && nextLook.id.isNotEmpty && nextLook.id == look.id;
    // An example song must not hide the background that the operator just gave the preset.
    final bare = !card && _songMotion && !_sameBackground(widget.base, look, id);
    final around = _original ? widget.editor.segment : _chosen?.segment;
    final segment = bare && around?.backgroundPath.isNotEmpty == true ? (around!.deepCopy()..clearBackgroundPath()) : around;
    final canTryTimer = onStage && sel >= 0 && monitor.elements[sel].link.hasCountdown() &&
        selected?.hidden == false && segment?.hasCountdown() != true;
    // This example belongs only to the selected element on the editor canvas.
    // Never put an invented time in a multiview, a saved preset or a card.
    final tryingTimer = canTryTimer && _exampleTimer && widget.after && !_clean && !_overview;
    final cardFile = bare ? '' : _ownFile;
    final shown = bare ? (sample.deepCopy()..actions.removeWhere((a) => a.hasMedia() && !a.media.foreground)) : sample;
    final request = RenderOutput(
      screenId: id, slide: withCardBackground(shown, cardFile), next: next ?? cue?.slide, nextPlayback: cue?.playback,
      speakerPosition: setup.core.protocolMinor < 56 || !presentation || sample.id == 'empty-poster' ? null :
          speakerPosition(order, index, s, deck: true) ?? SpeakerPosition(page: index+1, pages: slides.length,
            step: 1, steps: 1, indonesian: s.localeName == 'id'),
      nextPreset: cue == null ? null : DisplayPreset(look:samePreset ? look : nextLook),
      title: _chosen?.title ?? (_original ? widget.editor.title : null) ?? widget.samples.elementAtOrNull(index)?.$1 ?? s.outputExampleTitle,
      section: order?.elementAtOrNull(index)?.group.name ?? (_scripturePreset ? s.presetVerse : index == 0 ? s.outputDefaultSong : s.outputDefaultChorus),
      nextTitle: upcoming?.title,
      nextSection: cue?.section ?? following?.group.name ?? (next == null ? '' : _scripturePreset ? s.presetVerse : s.outputDefaultChorus),
      preset: DisplayPreset(look: look, stage: allStages),
      backgroundPath: cardFile.isNotEmpty ? cardFile :
          segment?.backgroundPath.isNotEmpty == true ? null : shown.actions.where((a) => a.hasMedia() && !a.media.foreground).lastOrNull?.media.path,
      backgroundSample: _original && index == widget.editor.startSlide && id == widget.editor.previewScreen
          ? widget.editor.backgroundSample : null,
      segment: segment,
      playback: _media?.playback, width: 1280,
    );
    final canvas = tryingTimer ? (request.deepCopy()..ensureSegment().countdown = defaultSegmentCountdown()) : request;
    final masks = setup.usage.value?.masks ?? const <MaskInfo>[];
    final mask = masks.where((m) => m.name == _mask && m.half.length == 4).firstOrNull;
    final info = mask == null ? null : (name: mask.name, half: Rect.fromLTRB(mask.half[0], mask.half[1], mask.half[2], mask.half[3]));
    final modified = d.looks.containsKey(widget.base.id) || stage != null && d.stages.containsKey(stage.id);
    void changeFlag(int i, {bool lock = false}) {
      if (locked) return;
      if (!lock && picture && !_artwork && !onStage) {
        _change(id, (r) => r.foreground = !r.foreground);
        return;
      }
      void toggle(LayerSettings settings) {
        final list = lock ? settings.locked : settings.hidden;
        if (!list.remove(i)) list.add(i);
      }
      if (onStage) {
        _stageEdit(stage, (l) => toggle(l.ensureLayers()));
      } else if (_layers) {
        _change(id, (r) {
          if (!r.hasTemplate() && !picture) _makeTemplate(r, id, source);
          toggle(picture && _artwork ? r.ensureDesign().ensurePictureLayers() : r.ensureDesign().ensureLayers());
        });
      }
    }
    final add = speaker || !onStage && (picture && (!_artwork || sample.id == 'empty-poster') || !row.foreground) ? null :
        _addMenu(context, id, source, onStage ? stage : null, band: textIndex >= 0 && !hasBand);
    final showMotion = _songMotion && !picture && !editingBreaks && !bandSelected && !speaker &&
        (onStage ? monitor.elements.indexed.any((entry) {
          final link = entry.$2.link;
          return !flags.hidden.contains(entry.$1) && link.hasSlideText() && !link.slideText.next && !link.slideText.notes &&
              (sel < 0 || sel == entry.$1);
        }) : elements.indexed.any((entry) => !flags.hidden.contains(entry.$1) && entry.$2.hasText() &&
            entry.$2.text.name != _fixedText && (sel < 0 || sel == entry.$1)));
    final slideId = order?.elementAtOrNull(index)?.slide.id ?? '';
    // Keep the resolved background in the preview while editing another layer.
    final backgroundOnly = !onStage && (!row.foreground ||
        setup.core.protocolMinor >= 81 && !showMotion && selected == null && !editingBreaks && !bandSelected);
    final motion = _songMotion && !picture && !speaker
        ? _motionSection(context, screen, sample, slideId, request, order, slides,
            hasStageLayout: stage != null, backgroundOnly: backgroundOnly, textOnly: selected != null) : null;
    final controls = <Widget>[
      if (selected == null && (showMotion || backgroundOnly) && motion != null) ...[motion, _line(context)],
      if (editingBreaks)
        _verseCount(context, verse.verse, verse.cuts, verse.at, slides.length)
      else if (bandSelected)
        ..._bandFields(context, id, row, source)
      else if (selected == null) ...[
        if (onStage) ..._monitorSettings(context, screen, stage, monitor, canUseSpeaker)
        else ..._screenDetails(context, screen, row, sample, picture, masks),
      ] else ...[
        if (selected.hidden) ...[
          Text(s.outputLayerHidden(screenLabel(s, screen.name)), style: t.caption.copyWith(color: t.c.warn)),
          const SizedBox(height: MpSpace.s1),
          MpButton(tooltip: s.showElementTip(selected.text), label: s.outputShow(selected.text), icon: MpIcons.eye, onPressed: locked ? null : () {
            changeFlag(sel);
            _inspect(sel, focus: true);
          }),
        ] else ...[
          if (selected.locked)
            MpButton(tooltip: s.unlockTip, label: s.outputUnlock, icon: MpIcons.lock, onPressed: locked ? null : () => changeFlag(sel, lock: true)),
          if (onStage)
            ..._stageDetails(context, screen, stage, monitor, sel, tryTimer: canTryTimer)
          else if (picture && sel == 0)
            ..._artDetails(context, screen, row, sample)
          else
            ..._details(context, screen, row, source, sel, picture, song ? multi : null, sample),
          // The words come first here, then how they appear.
          if (showMotion && motion != null) ...[_line(context), motion],
        ],
      ],
    ];
    return CallbackShortcuts(bindings: {
      if (_browse != null && !_overview && widget.after)
        const SingleActivator(LogicalKeyboardKey.escape): _closeAssets
      else if (editingBreaks && !_overview && widget.after && !locked)
        const SingleActivator(LogicalKeyboardKey.escape): () => _showBreaks(false),
    }, child: LayoutBuilder(builder: (context, c) {
      final panelWidth = (334 + 85 * (t.textScale - 1)).clamp(310.0, math.max(310.0,c.maxWidth * .46)).toDouble();
      // In a short browser window a panel below the picture can leave only
      // 70 pixels of slide height. Use the available width for the tools.
      final stacked = c.maxWidth - panelWidth - MpSpace.s3 < 380 || (c.maxWidth < 790 && c.maxHeight > t.height(620));
      final railWidth = (c.maxWidth < 1120 ? 196.0 : 212.0) + 76 * (t.textScale - 1);
      final rail = !stacked && c.maxWidth >= railWidth + panelWidth + 510 && c.maxHeight >= t.height(354);
      final mainWidth = stacked ? c.maxWidth : c.maxWidth - panelWidth - MpSpace.s3 - (rail ? railWidth + MpSpace.s3 : 0);
      final compact = mainWidth < 600 * t.textScale;
      final short = c.maxHeight < t.height(285);
      final showOverviewLabel = mainWidth >= 410 * t.textScale;
      final timerPreview = previewsCountdown(request, screen, row);
      final showPreviewLabel = mainWidth >= (rail ? 686 : 585) * t.textScale;
      if (!widget.after && !_overview) {
        return _CompareLayouts(
          setup: setup, screens: targets, current: screen, original: request,
          draft: _draftPreset(), history: _history, onSelect: _select, onBack: widget.compare,
          onRestore: widget.editor.locked || setup.show.remoteReadOnly || d.hasChanges ? null : _useVersion,
          retry: _openHistory,
          pages: _pageControls(context, sampleTitle, slides.length, index, null, false, order, example),
        );
      }
      final compare = MpButton(icon: MpIcons.compare,
        label: _overview && !short && c.maxWidth > 850 * t.textScale ? (widget.after ? s.layoutShowSaved : s.layoutReturnDraft) : null,
        tooltip: !_overview ? s.layoutCompareScreens : widget.after ? s.layoutShowSaved : s.layoutReturnDraft,
        selected: !widget.after, kind: ButtonKind.quiet, onPressed: widget.compare);
      if (_overview && targets.length > 1) {
        final modeSwitch = Segmented<bool>(
          values: [(false, screenLabel(s, screen.name)), (true, s.outputOverview)],
          selected: true,
          onSelect: (all) { if (!all) _closeOverview(); },
        );
        final pages = _pageControls(context, sampleTitle, slides.length, index, null, short || c.maxWidth < 660 * t.textScale, order, example);
        return CallbackShortcuts(bindings: {const SingleActivator(LogicalKeyboardKey.escape): _closeOverview},
          child: FocusScope(autofocus: true, child: Focus(autofocus: true, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (!short) ...[
              Row(children: [
                ConstrainedBox(constraints: BoxConstraints(maxWidth: 320 * t.textScale), child: modeSwitch),
                const SizedBox(width: MpSpace.s3),
                Expanded(child: Text(widget.after ? s.outputOverviewHint : s.layoutSavedView,
                  style: t.caption.copyWith(color: t.c.text2), maxLines: 1, overflow: TextOverflow.ellipsis)),
                if (modified || !widget.after) ...[const SizedBox(width: MpSpace.s2), compare],
              ]),
              const SizedBox(height: MpSpace.s2),
            ],
            Expanded(child: OutputOverview(setup: setup, screens: targets, request: request,
              current: current, following: following, choose: _closeOverview)),
            const SizedBox(height: MpSpace.s2),
            if (short) Row(children: [
              ConstrainedBox(constraints: BoxConstraints(maxWidth: 240 * t.textScale), child: modeSwitch),
              const SizedBox(width: MpSpace.s1),
              if (modified || !widget.after) compare,
              Expanded(child: pages),
            ]) else pages,
          ]))));
      }
      final toolbar = Row(children: [
        if (rail || targets.length == 1) Expanded(child: Row(children: [
          MpIcon(MpIcons.monitor, color: t.c.text2),
          const SizedBox(width: MpSpace.s1),
          Flexible(child: MpTooltip(message: screenLabel(s, screen.name), onlyWhenClipped: true,
            child: Text(screenLabel(s, screen.name), style: t.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis))),
          if (!compact && screen.width > 0 && screen.height > 0) ...[
            const SizedBox(width: MpSpace.s2),
            Text('${screen.width} × ${screen.height}', style: t.caption.copyWith(color: t.c.text3)),
          ],
        ])) else Expanded(child: ChoiceMenu<String>(label: s.outputDestinations, selected: id,
            values: [for (final x in targets) (x.id, _targetLabel(s, x))],
            onSelect: _select)),
        if (targets.length > 1) ...[
          const SizedBox(width: MpSpace.s1),
          MpButton(icon: MpIcons.grid, label: showOverviewLabel ? s.outputOverview : null,
            focusNode: _overviewButton, tooltip: showOverviewLabel ? s.overviewTip : s.compareScreensTip, kind: ButtonKind.quiet,
            onPressed: () => setState(() => _overview = true)),
        ],
        if (modified || !widget.after) ...[const SizedBox(width: MpSpace.s1), compare],
        const SizedBox(width: MpSpace.s1),
        if (!speaker) ...[
          MpButton(icon: MpIcons.safe, tooltip: _safe ? s.outputHideSafe : s.outputSafe, selected: _safe,
            kind: ButtonKind.ghost, onPressed: () => setState(() => _safe = !_safe)),
          const SizedBox(width: MpSpace.s1),
        ],
        MpButton(focusNode: _enlargeButton, icon: MpIcons.enlarge,
          label: showPreviewLabel ? s.liveEnlarge : null, tooltip: s.enlargeTip,
          kind: ButtonKind.quiet, onPressed: _openPreview),
      ]);
      final main = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        toolbar,
        SizedBox(height: short ? MpSpace.s0 : MpSpace.s2),
        Expanded(child: ValueListenableBuilder(valueListenable: _fontSample, builder: (_, font, _) => DraftPicture(
          key: ValueKey(_retry), core: setup.core, request: font == null ?
              _dragPicture(canvas, screen, source, onStage, picture) : _fontPicture(canvas, source, onStage, picture, font),
          dragging: _drag != null,
          waiting: DraftWaiting(child: Center(child: FractionallySizedBox(widthFactor: .45, heightFactor: .055,
            child: FittedBox(child: Text(s.outputLoading, style: t.caption.copyWith(color: t.c.text3)))))),
          builder: (context, frame, fresh, failed) {
            // Keep a warning only while DraftPicture still shows the matching frame.
            if (fresh != null || frame is! RawImage) _lastDraft = fresh;
            final result = _lastDraft;
            final problem = failed ? s.layoutFailed : result?.mediaMissing == true ? s.layoutMissing
                : result?.textTooLarge == true ? s.layoutTextLarge : result != null && result.missingFonts.isNotEmpty
                  ? s.layoutFontMissing(result.missingFonts.first)
                  : result != null && result.outsideSafePx > 0 ? s.edSafeWarn(result.outsideSafePx) : null;
            final measured = result?.hasBackgroundAtMs() == true && request.hasBackgroundSample() &&
                result!.backgroundAtMs == request.backgroundSample.atMs;
            final status = _fitting ? s.layoutFitting : problem ?? (!widget.after ? s.layoutSavedView :
                !row.foreground && !onStage ? s.layoutHidden(screenLabel(s, screen.name)) :
                tryingTimer ? s.outputClockExample : measured ? [
                  s.readyVideoFrame(clipTime(result.backgroundAtMs, precise: true, separator: s.localeName == 'id' ? ',' : '.')),
                  if (timerPreview) s.segStartView,
                ].join(' · ') :
                timerPreview ? (compact ? s.segStartView : s.segStartHint) : null);
            final pictureView = onStage ? _stagePicture(context, screen, stage, monitor, canvas, sel, frame)
                : picture ? _artCanvas(context, screen, row, sample, source, flags, frame, sel)
                : _picture(context, screen, row, sample, source, elements, sel, frame, info);
            final body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: Container(decoration: BoxDecoration(color: t.c.bgBase,
                borderRadius: BorderRadius.circular(MpRadius.card)), padding: EdgeInsets.all(short ? MpSpace.s0 : MpSpace.s2),
                child: Center(child: !_clean ? pictureView : Semantics(image: true, excludeSemantics: true,
                  label: [screenLabel(s, screen.name), slidePosition(s, order, index, slides.length, compact: false), order?.elementAtOrNull(index)?.text ?? sampleTitle]
                      .where((label) => label.isNotEmpty).join(' · '),
                  child: ExcludeFocus(child: IgnorePointer(child: pictureView)))))),
              // Reserve the height of the retry button even when the status is clear.
              const SizedBox(height: MpSpace.s1),
              SizedBox(height: t.twoLines(MpHeight.control), child: Row(children: [
                if (problem != null) ...[MpIcon(MpIcons.warn, color: t.c.warn), const SizedBox(width: MpSpace.s1)]
                else if (timerPreview && widget.after && (onStage || row.foreground))
                  ...[MpIcon(MpIcons.timer, color: t.c.text2), const SizedBox(width: MpSpace.s1)],
                Expanded(child: Semantics(liveRegion: true, child: status == null ? null : MpTooltip(
                  message: status, onlyWhenClipped: true, excludeFromSemantics: true,
                  child: Text(status, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: t.caption.copyWith(color: problem != null ? t.c.warn : t.c.text2))))),
                if (failed) MpButton(icon: MpIcons.reset, tooltip: s.layoutRefreshTip, onPressed: () => setState(() => _retry++)),
              ])),
            ]);
            return OverlayPortal(controller: _viewer,
              overlayChildBuilder: (context) => _largePreview(context, body, screenLabel(s, screen.name), sampleTitle, index, slides.length, order),
              child: _clean ? const SizedBox.expand() : body);
          },
        ))),
        SizedBox(height: short ? MpSpace.s0 : MpSpace.s2),
        _pageControls(context, sampleTitle, slides.length, index, verse, compact, order, example),
      ]);
      final browse = _browse;
      final editObject = (selected != null || bandSelected) && !editingBreaks && browse == null;
      final menu = editObject && selected != null && !selected.hidden && !locked ? _objectMenu(context, selected, sel, id, source, onStage ? stage : null,
          picture && !onStage && sel == 0, objects.length, () => changeFlag(sel, lock: true), () => changeFlag(sel)) : null;
      final caption = browse != null ? browse.label(s) : editingBreaks ? s.layoutDivider : bandSelected ? s.textBackground :
          selected?.text ?? (onStage ? s.outputStageLayout : s.outputLayout);
      // Escape in the inspector returns to its parent. From the screen picker,
      // Escape still returns to the card, even with a layer preselected.
      final inspector = CallbackShortcuts(bindings: {
        if (editObject) const SingleActivator(LogicalKeyboardKey.escape, includeRepeats: false): () => _inspect(-1),
      }, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.fromLTRB(MpSpace.s2,MpSpace.s2,MpSpace.s2,MpSpace.s1), child: Row(children: [
            if (browse != null) ...[
              MpButton(icon: MpIcons.left, tooltip: s.cancelTip, kind: ButtonKind.ghost,
                focusNode: _galleryBack, onPressed: _closeAssets),
              const SizedBox(width: MpSpace.s1),
            ] else if (editObject || editingBreaks) ...[
              MpButton(icon: MpIcons.left, kind: ButtonKind.ghost,
                tooltip: editingBreaks && _selected >= 0 && _selected < objects.length
                    ? s.outputBackTo(objects[_selected].text) : s.outputBackLayout,
                onPressed: editingBreaks ? () => _showBreaks(false) : () => _inspect(-1)),
              const SizedBox(width: MpSpace.s1),
            ],
            if (rail || objects.isEmpty || editingBreaks || browse != null) Expanded(child: Semantics(header: true, child: Padding(
              padding: EdgeInsets.symmetric(horizontal: editObject || editingBreaks || browse != null ? 0 : MpSpace.s0, vertical: MpSpace.s0),
              child: Text(caption, style: t.subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
            ))) else Expanded(child: ChoiceMenu<int>(label: s.outputLayers, selected: bandSelected ? _textBackground : sel, values: [
                (-1, onStage ? s.outputStageLayout : s.outputBackLayout),
                for (var i = objects.length - 1; i >= 0; i--) ...[
                  (i, objects[i].detail ?? objects[i].text),
                  if (hasBand && i == textIndex) (_textBackground, s.textBackground),
                ],
              ], onSelect: (i) => _inspect(i))),
            if (!rail && !editingBreaks && add != null && browse == null) ...[
              const SizedBox(width: MpSpace.s1),
              _addMenu(context, id, source, onStage ? stage : null, iconOnly: true, band: textIndex >= 0 && !hasBand),
            ],
            ?menu,
          ])),
          Container(height: 1, color: t.c.stroke),
          if (browse == _AssetUse.design)
            Expanded(child: _DesignGallery(pick: locked ? null : (d, words) => _addDesign(id, source, d, words)))
          else if (browse != null)
            Expanded(child: MediaAssetPicker(
              key: ValueKey((id,browse)), core: setup.core, assets: _assets, loadFailed: _shelfFailed,
              selected: browse == _AssetUse.background ? row.design.backgroundPath
                  : browse != _AssetUse.replace || sel < 0 ? '' : onStage ? monitor.elements[sel].element.image.path : source.elements[sel].image.path,
              withVideo: browse.withVideo, cancel: _closeAssets, reload: _loadShelf,
              importFile: (path) => setup.show.importMedia(path, background: browse != _AssetUse.example),
              choose: locked && browse != _AssetUse.example ? null : (path) => _chooseArt(id, source, onStage ? stage : null, path, browse, sel),
            ))
          else Expanded(child: SingleChildScrollView(controller: _scroll,
            padding: const EdgeInsets.fromLTRB(MpSpace.s3, MpSpace.s2, MpSpace.s3, MpSpace.s6),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: controls))),
        ]));
      final side = DecoratedBox(decoration: BoxDecoration(
        color: t.c.bgRaised, borderRadius: BorderRadius.circular(MpRadius.card), border: Border.all(color: t.c.strokeSubtle)),
        child: MpPaneChange(depth: browse != null ? 2 : editObject || editingBreaks ? 1 : 0, child: inspector));
      if (stacked) {
        return Column(children: [
          Expanded(flex: 3, child: main), const SizedBox(height: MpSpace.s2), Expanded(flex: 2, child: side),
        ]);
      }
      return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (rail) ...[
          SizedBox(width: railWidth, child: _OutputRail(
            screens: targets, screen: id, setup: setup, request: request, current: current, following: following,
            choose: _select, objects: objects, selected: sel,
            select: (i) => _inspect(i, focus: !objects[i].hidden), change: !locked,
            band: hasBand ? (after: textIndex, item: bandItem, selected: bandSelected, select: () => _inspect(_textBackground)) : null,
            menu: (i, child) {
              if (locked || editingBreaks || browse != null) return child;
              return _objectMenu(context, objects[i], i, id, source, onStage ? stage : null,
                picture && !onStage && i == 0, objects.length, () => changeFlag(i, lock: true), () => changeFlag(i),
                target: child);
            },
            fixedBack: picture && !onStage,
            reorder: (from, to) {
              if (locked || from == to || objects[from].locked) return;
              if (from != _selected) _inspect(from);
              if (onStage) {
                _stageMove(stage, from, to - from);
              } else {
                _move(id, source, from, to - from);
              }
            },
            show: _layers || picture && !onStage ? (i) => changeFlag(i) : null, add: add,
          )),
          const SizedBox(width: MpSpace.s3),
        ],
        Expanded(child: main),
        const SizedBox(width: MpSpace.s3),
        SizedBox(width: panelWidth, child: side),
      ]);
    }));
  }

  Widget _pageControls(BuildContext context, String title, int count, int index,
      ({VersePages verse, List<int> cuts, int at})? verse, bool compact, List<SlideRef>? order, bool example) {
    final s = S.of(context), t = MpTheme.of(context);
    String pageName(int i) {
      final cue = order?.elementAtOrNull(i);
      final r = cue?.reading;
      if (r == null) return slidePosition(s, order, i, count, compact: compact);
      return compact || count > 5 ? '${r.page}.${r.part}' : s.readingPosition(r.page, r.part, cue!.group.slides.length);
    }
    final u = widget.usage;
    // Slide position and the split controls are fixed destinations. Give the
    // variable-length reference the remaining space, not a share of every label.
    if (verse != null) {
      final parts = verse.cuts.length + 1;
      final limit = math.max(parts, math.min(12, verse.verse.boundaries.length + 1));
      final live = widget.editor.breaksLocked;
      return LayoutBuilder(builder: (context, bounds) {
        final width = bounds.maxWidth / t.textScale;
        final short = width < 555;
        final hideTitle = count > 1 && width < (count > 5 ? 678 : 615);
        final position = short ? '${index+1} / $count' : s.edSlideN(index+1, count);
        return Row(children: [
          if (count > 1) ...[
            SlidePager(order: order, count: count, index: index, label: position, compact: short, select: _go),
            const SizedBox(width: MpSpace.s1),
          ],
          if (live) ...[
            MpIcon(MpIcons.lock, color: t.c.text2),
            const SizedBox(width: MpSpace.s1),
            Expanded(child: Semantics(liveRegion: true, child: Text(s.layoutCurrent, style: t.caption.copyWith(color: t.c.text2)))),
          ] else ...[
            if (!hideTitle)
              Expanded(child: MpTooltip(message: title, onlyWhenClipped: true,
                child: Text(title, style: t.caption, maxLines: 1, overflow: TextOverflow.ellipsis)))
            else const Spacer(),
            if (count == 1 || width >= (parts > 1 ? 735 : 568)) ...[
              ConstrainedBox(constraints: BoxConstraints(maxWidth: 155 * t.textScale),
                child: Text(s.layoutDivide, style: t.label, maxLines: 1, overflow: TextOverflow.ellipsis)),
              const SizedBox(width: MpSpace.s1),
            ],
            SizedBox(width: 108*t.textScale, child: ChoiceMenu<int>(
              label: s.layoutDivide, selected: parts, searchable: false, values: [
                if (setup.core.protocolMinor >= 44) (0, s.layoutFitScreens),
                for (var i = 1; i <= limit; i++) (i, s.slides(i)),
              ], onSelect: locked || _fitting ? null : (n) {
                if (n == 0) {
                  unawaited(_fitVerse(verse.verse, verse.cuts, verse.at));
                } else if (parts != n) {
                  _paginate(verse.verse, verse.verse.split(n), verse.at);
                }
              })),
            if (parts > 1) ...[
              const SizedBox(width: MpSpace.s1),
              ConstrainedBox(constraints: BoxConstraints(maxWidth: 162 * t.textScale),
                child: MpButton(label: width >= 480 ? s.layoutDivider : null, tooltip: s.slideBreaksTip,
                  icon: MpIcons.pencil, selected: _breaks, onPressed: locked ? null : () => _showBreaks(!_breaks))),
            ],
          ],
        ]);
      });
    }
    // The name of the section, as on the card. An imported slide can have a label such as "1 2".
    final section = order?.elementAtOrNull(index)?.sectionLabel ?? '';
    final part = section.isEmpty ? title : section;
    return Row(children: [
      if (example) ...[
        Flexible(flex: 4, child: ConstrainedBox(constraints: BoxConstraints(maxWidth: 236 * t.textScale),
          child: LayoutBuilder(builder: (_, bounds) {
            final choices = [(1, s.lyricExamplePairs(1)), (2, s.lyricExamplePairs(2))];
            void choose(int n) => setState(() => _examplePairs = n);
            return bounds.maxWidth < 192 * t.textScale
                ? ChoiceMenu<int>(label: s.lyricMultiExample, values: choices, selected: _examplePairs, onSelect: choose)
                : Segmented<int>(values: choices, selected: _examplePairs, onSelect: choose);
          }))),
        const SizedBox(width: MpSpace.s2),
      ] else if (count > 1) ...[
        SlidePager(order: order, count: count, index: index, label: pageName(index), compact: compact, select: _go),
        const SizedBox(width: MpSpace.s1),
      ],
      if (card) ...[
        Expanded(child: MpTooltip(message: part, onlyWhenClipped: true,
          child: Text(part, style: t.caption, maxLines: 1, overflow: TextOverflow.ellipsis))),
        const SizedBox(width: MpSpace.s2),
      ],
      if (!card) ...[
        if (!compact && !example) ...[
          const Spacer(),
          Text(s.edSample,style:t.label.copyWith(color:t.c.text2)),
          const SizedBox(width:MpSpace.s1),
        ],
        Expanded(flex:3, child: _SamplePicker(
          setup:setup, sample:_chosen, usage:u, pick:widget.pick, playlist:widget.editor.samplePlaylist,
          exampleLabel: example ? s.lyricMultiExample : null,
          original:widget.editor.title ?? setup.show.doc(u?.typical ?? '')?.presentation.name ?? s.layoutExample,
          onMedia:() {
            if (_overview) _closeOverview();
            _openAssets(_AssetUse.example);
          }, onPick:_pickSample,
        )),
      ],
    ]);
  }

  void _stageLink(StageElementInfo x, StageLink link, S s) {
    x.link = link;
    if (link.hasSlideImage() || link.hasOutputScreen()) {
      x.clearElement();
      return;
    }
    if (!x.element.hasText()) {
      x.element = Element(text: TextBox(rect: x.rect, size: 64, bold: true, color: [1,1,1,1],
          font: 'Noto Sans', align: pb.Align.ALIGN_CENTER, valign: VAlign.V_ALIGN_MIDDLE));
    }
    if (link.hasNone() && x.element.text.text.isEmpty) x.element.text.text = s.edNewText;
  }

  Map<String,List<StageLink>> _stageSources(S s) {
    final lib = setup.show.lib.value;
    return {
      s.outputStageContent: [
        StageLink(slideText: SlideTextLink()), StageLink(slideText: SlideTextLink(next: true)),
        StageLink(slideImage: false), StageLink(slideImage: true),
        if (_layers) ...[StageLink(title: Empty()), StageLink(section: false), StageLink(section: true)],
        if (setup.core.protocolMinor >= 49) StageLink(nextTitle: Empty()),
      ],
      s.outputStageCues: [
        StageLink(slideText: SlideTextLink(notes: true)), StageLink(slideText: SlideTextLink(next: true, notes: true)),
        StageLink(message: Empty()), StageLink(none: Empty()),
      ],
      s.outputStageTimeList: [
        StageLink(clock: Empty()), if (_layers) ...[StageLink(countdown: Empty()), StageLink(videoRemaining: Empty())],
        for (final n in lib.timers) StageLink(timer: n),
      ],
      s.outputStageScreens: [
        for (final o in stageSources(setup)) StageLink(outputScreen: o.id),
      ],
    };
  }

  void _addStage(StageLayoutInfo base, StageLink link, S s) {
    final w = base.size.elementAtOrNull(0) ?? 1920;
    final h = base.size.elementAtOrNull(1) ?? 1080;
    final timer = link.hasTimer() || link.hasClock() || link.hasVideoRemaining() || link.hasCountdown();
    final picture = link.hasSlideImage() || link.hasOutputScreen();
    final bounds = Size(w,h);
    final size = timer ? Size(w*.24,h*.14) : picture ? Size(w*.46,h*.46) : Size(w*.64,h*.18);
    final box = StageElementInfo(rect:listOf(_vacant(bounds, size, _stageRects(base), corner: timer, timer: timer)));
    _stageLink(box, link, s);
    _stageEdit(base, (x) {
      x.elements.add(box);
      _inspect(x.elements.length-1);
    });
  }

  Widget _addMenu(BuildContext context, String id, Slide source, StageLayoutInfo? stage, {bool iconOnly = false, bool band = false}) {
    final s = S.of(context), t = MpTheme.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final pair = stage != null && width >= 556 * t.textScale;
    final panelWidth = pair ? 536.0 * t.textScale : 360.0;
    return MpActionMenu(label: s.outputAddLayer, icon: MpIcons.plus, maxWidth: panelWidth,
      trigger: (focus, toggle) {
        _addButton = focus;
        return MpButton(focusNode: focus, icon: MpIcons.plus, label: iconOnly ? null : s.outputAddLayer,
          tooltip: s.addElementTip, expand: !iconOnly, kind: iconOnly ? ButtonKind.ghost : ButtonKind.quiet,
          onPressed: locked ? null : toggle);
      },
      items: (close) {
        Widget action(String label, MpIcons icon, VoidCallback select) => MpButton(
          tooltip: s.addItemTip(label),
          label: label, icon: icon, expand: true, kind: ButtonKind.ghost, wrapLabel: true, onPressed: () { close(); select(); });
        Widget heading(String name) => Padding(padding: const EdgeInsets.fromLTRB(MpSpace.s2,MpSpace.s1,MpSpace.s1,MpSpace.s0),
          child: Semantics(header: true, child: Text(name, style: t.label.copyWith(color: t.c.text3))));
        if (stage == null) {
          return [
            if (!_isArtwork(source)) action(s.addSlideText, MpIcons.text, () => _add(id, source, 'text', s)),
            action(s.addFixedText, MpIcons.pencil, () => _add(id, source, 'fixed', s)),
            MpButton(tooltip: s.designsOpenTip, label: s.designsTitle, icon: MpIcons.sparkle, expand: true, kind: ButtonKind.ghost,
              wrapLabel: true, onPressed: () { close(); _openAssets(_AssetUse.design); }),
            if (band) action(s.textBackground, MpIcons.layers, () => _addBand(id, source)),
            action(s.edPicture, MpIcons.image, () => _openAssets(_AssetUse.add)),
            heading(s.shapeForm),
            _shapeGallery(context, close, id, source),
          ];
        }
        final groups = _stageSources(s);
        List<Widget> links(String key) => [
          if (groups[key]!.isNotEmpty) heading(key),
          for (final link in groups[key]!)
            action(link.hasNone() ? s.presetFixedText : _stageName(s,StageElementInfo(link:link)),
              stageElementIcon(StageElementInfo(link: link)), () => _addStage(stage, link, s)),
        ];
        final left = [
          ...links(s.outputStageContent),
          heading(s.outputAssetGroup),
          action(s.edPicture, MpIcons.image, () => _openAssets(_AssetUse.add)),
          action(s.shapeRectangle, MpIcons.box, () => _stageArt(stage)),
        ];
        final right = [...links(s.outputStageCues), ...links(s.outputStageTimeList), ...links(s.outputStageScreens)];
        if (!pair) return [...left, ...right];
        return [
          SizedBox(width: panelWidth-12, child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: left)),
            const SizedBox(width: MpSpace.s2),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: right)),
          ])),
        ];
      });
  }

  Widget _objectMenu(BuildContext context, _DesignObject selected, int sel, String id, Slide source,
      StageLayoutInfo? stage, bool isArt, int count, VoidCallback lock, VoidCallback hide, {Widget? target}) {
    final s = S.of(context);
    return MpActionMenu(icon: MpIcons.more, label: target == null ? s.outputLayerSettings(selected.text) : s.openDetails,
      target: target, alignRight: target == null,
      items: (close) {
        Widget action(String text, MpIcons icon, VoidCallback? run, {required String tip}) => MpButton(
          tooltip: tip,
          label: text, icon: icon, expand: true, kind: ButtonKind.ghost,
          onPressed: run == null ? null : () {
            close();
            if (locked) return;
            if (target != null && _selected != sel) _inspect(sel);
            run();
          },
        );
        // Store appearance only. A song line, its role, its frame and its
        // Stage link belong to the destination.
        final element = stage == null ? source.elements.elementAtOrNull(sel)
            : _stageFor(d.stage(stage.id)!, id).elements.elementAtOrNull(sel)?.element;
        void paste(Element into) {
          final style = _copiedStyle!.deepCopy()
            ..name = into.text.name
            ..text = into.text.text
            ..rect.addAll(into.text.rect);
          into.text = style;
        }
        void duplicate() {
          if (stage != null) {
            _stageEdit(stage, (x) {
              final e = x.elements[sel].deepCopy();
              final r = rectOf(e.rect).shift(const Offset(24,24));
              e.rect..clear()..addAll(listOf(r));
              if (e.hasElement()) _coordinates(e.element)..clear()..addAll(e.rect);
              final at = e.element.hasShape() ? sel + 1 : x.elements.length;
              if (at < x.elements.length && x.hasLayers()) _moveFlags(x.layers, x.elements.length, at);
              x.elements.insert(at, e);
              _inspect(at);
            });
          } else {
            _edit(id, source, (els) {
              final copy = els[sel].deepCopy();
              final r = _layerRect(copy).shift(const Offset(24,24));
              _coordinates(copy)..clear()..addAll(listOf(r));
              final at = copy.hasShape() ? sel + 1 : els.length;
              els.insert(at, copy);
              _inspect(at);
            }, moved: source.elements[sel].hasShape() ? source.elements.length : null, to: sel + 1);
          }
        }
        void move(int step) => stage == null ? _move(id,source,sel,step) : _stageMove(stage,sel,step);
        return [
          if (target != null) action(tip: s.elementDetailsTip, s.openDetails, MpIcons.layers, () => _inspect(sel, focus: !selected.hidden)),
          if (_layers) ...[
            action(tip: selected.locked ? s.unlockTip : s.lockTip, selected.locked ? s.outputUnlock : s.outputLock, selected.locked ? MpIcons.unlock : MpIcons.lock, lock),
            action(tip: selected.hidden ? s.showElementTip(selected.text) : s.hideElementTip(selected.text), selected.hidden ? s.outputShow(selected.text) : s.outputHide(selected.text),
                selected.hidden ? MpIcons.eye : MpIcons.eyeOff, hide),
          ],
          if (!isArt) ...[
            if (element != null && element.hasText()) ...[
              action(tip: s.copyTextStyleTip, s.layoutCopyTextStyle, MpIcons.doc, () {
                _copiedStyle = element.text.deepCopy()..clearName()..clearText()..rect.clear();
                setup.show.say(StatusNote(Note.editor, arg: s.layoutStyleStored));
              }),
              if (_copiedStyle != null)
                action(tip: s.pasteTextStyleTip, s.layoutPasteTextStyle, MpIcons.text, selected.locked ? null : () {
                  if (stage == null) {
                    _edit(id, source, (els) => paste(els[sel]));
                  } else {
                    _stageEdit(stage, (x) => paste(x.elements[sel].element));
                  }
                }),
            ],
            if (stage != null || !source.elements[sel].hasText() || source.elements[sel].text.name == _fixedText)
              action(tip: s.duplicateElementTip, s.outputCopyLayer, MpIcons.plus, duplicate),
            if (count > (stage == null && _isArtwork(source) ? 2 : 1)) ...[
              action(tip: s.layerForwardTip, s.presetMoveFront, MpIcons.forward, selected.locked || sel >= count-1 ? null : () => move(1)),
              action(tip: s.layerBackTip, s.presetMoveBack, MpIcons.backward, selected.locked || sel <= (stage == null && _isArtwork(source) ? 1 : 0) ? null : () => move(-1)),
            ],
            if (stage != null || _canRemove(source.elements,sel))
              action(tip: s.deleteElementTip, s.outputDeleteLayer, MpIcons.trash, selected.locked ? null : () =>
                  stage == null ? _remove(id,source,sel) : _stageRemove(stage,sel)),
            if (stage == null && element != null && _groupOf(element).isNotEmpty && _canRemoveGroup(source.elements, _groupOf(element)))
              action(tip: s.designDeleteTip, s.designDelete, MpIcons.trash, selected.locked ? null : () =>
                  _removeGroup(id, source, _groupOf(element))),
          ],
        ];
      });
  }

  List<Widget> _monitorSettings(BuildContext context, ScreenInfo screen, StageLayoutInfo base, StageLayoutInfo stage, bool canUseSpeaker) {
    final t = MpTheme.of(context), s = S.of(context);
    final targets = setup.show.lib.value.screens;
    final monitors = targets.where((v) => v.stage && v.id != screen.id);
    final main = programScreen(setup.show.lib.value);
    final saved = _stageFor(base, screen.id);
    final confidence = setup.core.protocolMinor >= 49;
    final size = stage.size.length == 2 ? Size(stage.size.first, stage.size.last) : audience;
    final choices = <_StagePattern, List<StageElementInfo>>{};
    _StagePattern? selected;
    for (final kind in _StagePattern.values) {
      if (kind == _StagePattern.host && !confidence) continue;
      if (!_layers && (kind == _StagePattern.song || kind == _StagePattern.timer)) continue;
      if (main == null && (kind == _StagePattern.pictures || kind == _StagePattern.mirror)) continue;
      final parts = kind.elements(size, main?.id ?? '', confidence: confidence);
      if (!_layers) parts.removeWhere((e) => e.link.hasTitle() || e.link.hasVideoRemaining());
      choices[kind] = parts;
      if (listEquals(parts, stage.elements) && stage.layers.hidden.isEmpty) selected = kind;
    }
    // Keep a less common saved layout visible when the operator returns.
    final preferred = _deckPreset || _posterPreset
        ? [_StagePattern.pictures, _StagePattern.mirror, _StagePattern.host, _StagePattern.timer]
        : _scripturePreset
            ? [_StagePattern.pair, _StagePattern.notes, _StagePattern.pictures, _StagePattern.host]
            : [_StagePattern.song, _StagePattern.notes, _StagePattern.host, _StagePattern.pair];
    final primary = confidence ? preferred.where(choices.containsKey).toList() : choices.keys.toList();
    if (selected != null && !primary.contains(selected)) {
      if (primary.length >= 4) primary.removeLast();
      primary.add(selected);
    }
    Widget gallery(Iterable<_StagePattern> kinds) => _StageGallery(
      size: size, choices: {for (final kind in kinds) kind: choices[kind]!},
      selected: selected, confidence: confidence, onSelect: locked ? null : (parts) {
        _stageEdit(base, (edit) {
          edit.elements..clear()..addAll(parts);
          edit.clearLayers();
        });
        _inspect(-1);
      });
    return [
      if (canUseSpeaker) ...[
        MpSwitch(label: s.speakerMonitor, labelLines: 2, minHeight: 40, value: stage.speakerMonitor,
          onChanged: locked ? null : (value) {
            _stageEdit(base, (x) => x.speakerMonitor = value);
            _inspect(-1);
          }),
        Text(stage.speakerMonitor ? s.speakerMonitorOn : s.speakerMonitorOff, style: t.caption.copyWith(color: t.c.text2)),
        const SizedBox(height: MpSpace.s2),
      ],
      MpReveal(visible: !stage.speakerMonitor, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        OutputColourWell(header: (well) => _field(context, s.outputBackground, well),
          color: stage.background.isEmpty ? const [0,0,0,1] : stage.background,
          onChanged: locked ? null : (v) => _stageEdit(base, (x) => x.background..clear()..addAll(v)),
        ),
        _line(context),
        Text(stage.elements.isEmpty ? s.outputStageEmpty : s.outputLayoutReplace, style: t.caption),
        const SizedBox(height: MpSpace.s2),
        gallery(primary),
        if (choices.length > primary.length) ...[
          const SizedBox(height: MpSpace.s1),
          _section(context, s.otherStageLayouts, [gallery(choices.keys.where((kind) => !primary.contains(kind)))]),
        ],
      ])),
      if (_layers && monitors.isNotEmpty) ...[
        const SizedBox(height: MpSpace.s1),
        _section(context, s.layoutCopyOther, [
          for (final o in monitors) ...[
            const SizedBox(height: MpSpace.s1),
            MpButton(tooltip: s.copyStageToTip(screenLabel(s, o.name)), label: s.layoutCopy(screenLabel(s, o.name)), icon: MpIcons.monitor, onPressed: locked ? null : () {
              _stageEdit(base, (x) {
                x.speakerMonitor = stage.speakerMonitor;
                if (stage.speakerMonitor) return;
                x.elements..clear()..addAll(stage.elements.map((e) => e.deepCopy()));
                x.background..clear()..addAll(stage.background);
                if (stage.hasLayers()) { x.layers = stage.layers.deepCopy(); } else { x.clearLayers(); }
              }, target: o.id);
              _select(o.id);
            }),
          ],
        ]),
        Text(s.outputStageOn(screenLabel(s, screen.name)), style: t.caption),
      ],
      if (saved != stage) ...[
        _line(context),
        MpButton(tooltip: s.restoreSavedTip, label: s.outputResetScreen, icon: MpIcons.reset, destructive: true, kind: ButtonKind.quiet,
          onPressed: locked ? null : () {
            d.editStage(base, (x) {
              if (base.screens.any((v) => v.screenId == screen.id) || x.screens.any((v) => v.screenId == screen.id)) {
                x.screens.removeWhere((v) => v.screenId == screen.id);
                x.screens.addAll(base.screens.where((v) => v.screenId == screen.id).map((v) => v.deepCopy()));
              } else { _putStage(x, saved.deepCopy(), screen.id, false); }
            });
            _inspect(-1);
          }),
      ],
    ];
  }

  /// Screen changes and changes to the selected layer share one draft.
  void _design(String id, void Function(ScreenDesign) f, {String? merge}) =>
    _change(id, (r) => f(r.ensureDesign()), merge: merge);

  Future<void> _loadShelf() async {
    final ticket = ++_shelfTicket;
    try {
      final list = await setup.core.request(Request(listMedia: ListMedia()));
      if (mounted && ticket == _shelfTicket) {
        setState(() {
          _assets = list.mediaShelf.assets.where((a) => !a.missing).toList();
          _shelfFailed = false;
        });
      }
    } on CoreError {
      if (mounted && ticket == _shelfTicket) setState(() => _shelfFailed = true);
    }
  }

  Future<void> _loadArt(MediaItem item) async {
    final poster = await loadPoster(setup.core, item.path, at: item.playback.startMs);
    if (mounted && item == _media) setState(() => _poster = poster);
  }

  Size _pixelSize(ScreenInfo screen) => screen.width > 0 && screen.height > 0
      ? Size(screen.width.toDouble(), screen.height.toDouble()) : audience;

  Size? _layoutUnits(ScreenInfo screen, List<double> dimensions) {
    final size = dimensions.length == 2 && dimensions.every((v) => v > 0)
        ? Size(dimensions.first, dimensions.last) : audience;
    return size == _pixelSize(screen) ? null : size;
  }

  /// The card's native proportions are independent of the selected screen.
  Rect _fitMedia(Size size, Slide sample, bool fill) {
    final image = _media != null && (_poster?.width ?? 0) > 0 && (_poster?.height ?? 0) > 0
        ? Size(_poster!.width.toDouble(), _poster!.height.toDouble())
        : sample.size.length == 2 && sample.size.every((v) => v > 0) ? Size(sample.size[0], sample.size[1]) : audience;
    final scale = (fill ? math.max : math.min)(size.width / image.width, size.height / image.height);
    return Alignment.center.inscribe(image * scale, Offset.zero & size);
  }

  Rect _artRect(ScreenLookInfo row, Size size, Slide sample) {
    if (row.design.hasPictureFill()) return _fitMedia(size,sample,row.design.pictureFill);
    final frame = row.design.pictureRect;
    if (frame.length == 4) return Rect.fromLTWH(frame[0] * size.width, frame[1] * size.height, frame[2] * size.width, frame[3] * size.height);
    if (_media case final media?) return _fitMedia(size, sample, media.playback.fill);
    if (sample.hasSourceText()) return _fitMedia(size, sample, false);
    return Offset.zero & size;
  }

  void _placeArt(String id, Size size, Rect value, {bool merge = false}) {
    if (locked || value.isEmpty || !value.isFinite) return;
    _design(id, (d) => _writePictureRect(d, size, value), merge: merge ? 'picture:$id' : null);
  }

  void _writePictureRect(ScreenDesign d, Size size, Rect value) {
    final width = value.width.clamp(1.0, size.width * 128), height = value.height.clamp(1.0, size.height * 128);
    final x = value.left.clamp(1 - width, size.width - 1), y = value.top.clamp(1 - height, size.height - 1);
    d.clearPictureFill();
    d.pictureRect..clear()..addAll([x / size.width,y / size.height,width / size.width,height / size.height]);
  }

  Widget _artCanvas(BuildContext context, ScreenInfo screen, ScreenLookInfo row, Slide sample,
      Slide artwork, LayerSettings flags, Widget? frame, int sel) {
    final s = S.of(context);
    final size = _pixelSize(screen);
    final rect = _artRect(row, size, sample);
    final image = sample.elements.where((e) => e.hasImage()).firstOrNull?.image;
    final path = _media?.path ?? image?.path ?? '';
    final sx = _artwork ? size.width / artwork.size.first : 1.0;
    final sy = _artwork ? size.height / artwork.size.last : 1.0;
    Rect toScreen(Rect r) => Rect.fromLTWH(r.left*sx,r.top*sy,r.width*sx,r.height*sy);
    final empty = sample.id == 'empty-poster';
    Widget source = empty && !_clean ? _EmptySlot(MpIcons.image,s.outputMediaExample,size.height) : const SizedBox.shrink();
    if (frame == null && row.foreground) {
      if (_poster?.jpeg.isNotEmpty == true) {
        source = Image.memory(Uint8List.fromList(_poster!.jpeg), fit: BoxFit.fill, gaplessPlayback: true);
      } else if (path.isNotEmpty && !media_path.isVideo(path)) {
        source = DrawPicture(path);
      }
    }
    Widget content(Element e) {
      if (frame != null) return const SizedBox.shrink();
      if (e.hasShape()) return DrawShape(e.shape);
      if (e.hasImage()) return DrawPicture(e.image.path,opacity:e.image.opacity);
      return DrawText(e.text,text:e.text.text);
    }
    return EditCanvas(
      key: _clean ? null : _canvas, size: size, margins: _margins(row.design), label: s.edCanvasLabel(screen.width, screen.height),
      editable: !locked && !_clean && !empty, safe: _safe && !_clean, safeLabel: false,
      selected: row.foreground && sel >= 0 ? sel : null,
      onSelect: empty ? (_) => _openAssets(_AssetUse.example) : _inspect,
      onDeselect: () => _inspect(-1), onCancelDrag: _cancelDrag,
      clean: _clean, alignToSafe: sel > 0, lockAspect: sel <= 0 ? _ratio : _imageRatio && artwork.elements.elementAtOrNull(sel)?.hasImage() == true,
      under: [
        Positioned.fill(child: ColoredBox(color: modelColor(row.design.backgroundColor, const Color(0xff000000)))),
        if (screen.alpha && row.design.backgroundColor.isEmpty) const Positioned.fill(child: Checker()),
        if (frame != null) Positioned.fill(child: frame),
      ],
      items: [
        if (row.foreground) CanvasItem(rect: rect, label: s.layoutPictureTitle(screenLabel(s, screen.name)), child: source,
          hidden: _artwork && flags.hidden.contains(0), locked: flags.locked.contains(0)),
        if (_artwork && row.foreground)
          for (final (i,e) in artwork.elements.indexed.skip(1))
            CanvasItem(rect:toScreen(_layerRect(e)),layoutRect: _layerRect(e),turn:shapeTurn(e),label:_name(s,e),child:content(e),
              hidden:flags.hidden.contains(i),locked:flags.locked.contains(i)),
      ],
      onRect: (i, r, how) {
        final value = i == 0 ? r : Rect.fromLTWH(r.left/sx,r.top/sy,r.width/sx,r.height/sy);
        if (how == CanvasChange.drag) {
          setState(() => _drag = (i,value));
        } else {
          _drag = null;
          if (i == 0) {
            _placeArt(screen.id, size, r, merge: how == CanvasChange.key);
          } else {
            _position(screen.id,artwork,i,value,merge: how == CanvasChange.key ? 'art:${screen.id}:$i' : null);
          }
        }
      },
      onReorder: sel > 0 ? (delta) => _move(screen.id,artwork,sel,delta) : null,
      onDelete: sel > 0 ? () => _remove(screen.id,artwork,sel) : null,
    );
  }

  List<Widget> _artDetails(BuildContext context, ScreenInfo screen, ScreenLookInfo row, Slide sample) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final size = _pixelSize(screen);
    final rect = _artRect(row, size, sample);
    final width = _poster?.width ?? 0, height = _poster?.height ?? 0;
    final movable = !locked && !(_artwork ? row.design.pictureLayers : row.design.layers).locked.contains(0);
    final ready = _media == null || width > 0 && height > 0;
    final full = _fitMedia(size, sample, false), cover = _fitMedia(size, sample, true);
    bool near(Rect r) => (r.topLeft - rect.topLeft).distance < 1 && (r.bottomRight - rect.bottomRight).distance < 1;
    return [
      if (sample.id == 'empty-poster')
        MpButton(tooltip: s.previewExampleTip, label:s.outputMediaExample,icon:MpIcons.image,wrapLabel:true,onPressed:()=>_openAssets(_AssetUse.example))
      else Text(_media?.name ?? sample.label, style: t.bodyStrong, maxLines: 2, overflow: TextOverflow.ellipsis),
      if (ready && _media != null) Text('$width × $height', style: t.caption),
      const SizedBox(height: MpSpace.s2),
      _field(context, s.layoutMediaOn, Wrap(spacing: MpSpace.s1, runSpacing: MpSpace.s1, children: [
        for (final (label, r, fill) in [(s.layoutFitWhole,full,false), (s.layoutFillFrame,cover,true)])
          MpButton(tooltip: fill ? s.pictureFillTip : s.pictureFitTip, label: label, selected: row.design.hasPictureFill() ? row.design.pictureFill == fill
              : ready && near(r) && (full != cover || fill == (_media?.playback.fill ?? false)),
            onPressed: !movable || !ready ? null : () {
              if (!_artwork) { _placeArt(screen.id, size, r); return; }
              _design(screen.id, (d) { d.pictureRect.clear(); d.pictureFill = fill; });
            }),
      ]), wide: true),
      const SizedBox(height: MpSpace.s1),
      MpSwitch(value: _ratio, label: s.layoutKeepRatio, onChanged: !movable ? null : (v) => setState(() => _ratio = v)),
      _line(context),
      _field(context, s.layoutPosition, OutputBoxFields(canvas: _canvas, rect: rect, keepRatio: _ratio,
          onChanged: !movable ? null : (r) => _placeArt(screen.id, size, r)), wide: true),
      if (row.design.pictureRect.isNotEmpty || row.design.hasPictureFill()) ...[
        const SizedBox(height: MpSpace.s2),
        MpButton(tooltip: s.resetFrameTip, icon: MpIcons.reset, label: s.layoutResetFrame, wrapLabel: true, kind: ButtonKind.quiet,
            onPressed: !movable ? null : () => _design(screen.id, (d) { d.pictureRect.clear(); d.clearPictureFill(); })),
      ],
    ];
  }

  void _copyScreen(ScreenLookInfo source, ScreenInfo target, S s) {
    if (locked) return;
    d.editLook(widget.base, (look) {
      final at = look.screens.indexWhere((r) => r.screenId == target.id);
      final row = source.deepCopy()..screenId = target.id;
      // An explicit empty design resets any previously saved image placement.
      row.ensureDesign();
      if (at < 0) { look.screens.add(row); } else { look.screens[at] = row; }
    });
    _select(target.id);
    setup.show.say(StatusNote(Note.editor, arg: s.layoutCopied(screenLabel(s, target.name))));
  }

  void _restoreScreen(String id) {
    d.editLook(widget.base, (look) {
      final index = look.screens.indexWhere((r) => r.screenId == id);
      final base = widget.base.screens.where((r) => r.screenId == id).firstOrNull;
      if (base != null) {
        if (index < 0) { look.screens.add(base.deepCopy()); } else { look.screens[index] = base.deepCopy(); }
      } else if (index >= 0) { look.screens.removeAt(index); }
    });
    setState(() { _selected = -1; _panel = null; });
  }

  String get _songPreset => songPresetName(setup);

  bool get _songMotion => setup.core.protocolMinor >= 80 && (widget.editor.lyricCard || !card &&
      (widget.base.name == _songPreset || widget.usage?.autoKind == ContentKind.CONTENT_KIND_LYRICS));

  // Selecting the destination never writes a default into the card. A choice
  // becomes an override only when the operator actually changes the animation.
  _MotionScope? _motionScope;
  (String, SongPlanRequest)? _planRequest;
  List<SongCue> _cues = const [];

  // Ask the booth once for the whole arrangement. Navigating, resizing or
  // changing a phrase does not start another render or send a Live command.
  void _plan(String title, List<SongPage> pages, int profile) {
    final plan = SongPlanRequest(pages: pages, profile: profile);
    final key = (title, plan);
    if (_planRequest == key) return;
    _planRequest = key;
    _cues = const [];
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || key != _planRequest) return;
      try {
        final result = await setup.core.request(Request(renderOutput: RenderOutput(
            title: title, slide: Slide(), plan: plan)));
        if (!mounted || key != _planRequest) return;
        setState(() => _cues = result.outputPicture.cues);
      } on Exception {
        // The ordinary preset and fixed effects remain usable while offline.
        if (key == _planRequest) _planRequest = null;
      }
    });
  }

  /// The background of the whole song on one screen. It takes the card's own file away in the same step.
  void _setBackground(String id, String value) =>
      d.editLook(widget.base, ownFile: false, (l) => setSongBackground(l, id, value, over: _covered(l)));

  /// The segment, a slide or the preset brings a background that covers the library's.
  bool _covered(LookInfo look) => coversScene(look, card ? widget.editor.segment : null,
      card ? widget.editor.sourceSlides?.map((v) => v.slide) ?? const [] : const []);

  Widget? _motionSection(BuildContext context, ScreenInfo screen, Slide sample, String slideId,
      RenderOutput request, List<SlideRef>? order, List<Slide> slides, {required bool hasStageLayout, required bool backgroundOnly, required bool textOnly}) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final look = widget.shown;
    final outputs = setup.show.lib.value.contentScreens;
    final dynamicSong = setup.core.protocolMinor >= 81;
    final standard = card ? setup.looks.value?.looks.where((l) => l.name == _songPreset).firstOrNull : look;
    final preset = card && standard?.lyricDefault != true ? null : standard;
    final repeated = order != null && order.where((v) => v.slide.id == slideId).length > 1;
    final occurrence = repeated ? order.take(_page + 1).where((v) => v.slide.id == slideId).length : 0;
    final canSlide = card && _original && slideId.isNotEmpty;
    final level = card ? _MotionLevel.card : _MotionLevel.preset;
    final canRepeat = dynamicSong && canSlide && occurrence > 0;
    final overrides = _SongOptions(look, standard, slideId, occurrence);
    String name(_MotionLevel l) => switch (l) {
      _MotionLevel.preset => s.motionSongPreset,
      _MotionLevel.card => s.motionThisCard,
      _MotionLevel.slide => s.motionSlide(_page + 1),
      _MotionLevel.repeat => s.motionSlide(_page + 1),
    };
    String title(_MotionScope scope) {
      final id = scope.$2;
      final suffix = id.isEmpty ? s.motionSharedScreens : liveOutputName(s, outputs.firstWhere((v) => v.id == id));
      return '${name(scope.$1)} · $suffix';
    }
    TextMotion? read(_MotionScope scope) {
      final (at, id) = scope;
      if (at == _MotionLevel.repeat) {
        final d = overrides.entry(scope);
        return d != null && d.hasMotion() ? d.motion : null;
      }
      if (at == _MotionLevel.slide) {
        return look.slideMotions.where((m) => m.slideId == slideId && m.screenId == id).firstOrNull?.motion;
      }
      final source = at == _MotionLevel.preset ? preset : look;
      if (source == null) return null;
      if (id.isEmpty) return source.entrance == Entrance.ENTRANCE_NONE ? null : screenMotion(source);
      return source.screens.where((r) => r.screenId == id && r.design.hasMotion()).firstOrNull?.design.motion;
    }
    // Same order as Show::animation_for. Stage never inherits shared motion.
    Iterable<_MotionScope> chain(String id, bool stage) sync* {
      for (final key in [if (id.isNotEmpty) id, if (!stage) '']) {
        if (canRepeat) yield (_MotionLevel.repeat, key);
        if (canSlide) yield (_MotionLevel.slide, key);
        if (card) yield (_MotionLevel.card, key);
        yield (_MotionLevel.preset, key);
      }
    }
    _MotionScope? active(ScreenInfo out) => chain(out.id, out.stage).where((key) => read(key) != null).firstOrNull;
    final current = active(screen);
    final scopes = <_MotionScope>[
      for (final at in [level, if (canSlide) _MotionLevel.slide]) ...[
        if (!dynamicSong && !screen.stage && !backgroundOnly) (at, ''),
        (at, screen.id),
        if (!dynamicSong && !backgroundOnly && !hasStageLayout) for (final out in outputs.where((o) => o.stage)) (at, out.id),
      ],
    ];
    final adjusted = chain(screen.id, screen.stage).where((v) => overrides.entry(v) != null ||
        dynamicSong && !backgroundOnly && read(v) != null).firstOrNull;
    final initial = adjusted != null && scopes.contains(adjusted) ? adjusted :
        current != null && scopes.contains(current) ? current :
        (level, dynamicSong || backgroundOnly || screen.stage || current?.$2.isNotEmpty == true ? screen.id : '');
    final scope = scopes.contains(_motionScope) ? _motionScope! : initial;
    final (at, id) = scope;
    final target = id.isEmpty ? screen : outputs.firstWhere((out) => out.id == id);
    final stage = target.stage;
    // Resolve the scope being edited. A slide can override the card, never the reverse.
    final levels = chain(id, stage).skipWhile((v) => v != scope);
    _MotionScope? fixedSource(Iterable<_MotionScope> levels) {
      for (final key in levels) {
        if (read(key) != null) return key; // Older saves can have both at the same level.
        final mood = overrides.entry(key)?.profile ?? 0;
        if (dynamicSong && !stage && mood > 0 && mood <= 10) break;
      }
      return null;
    }
    final parent = fixedSource(levels.skip(1));
    final values = levels.map(overrides.entry).whereType<SongDirection>().toList();
    final profile = values.where((v) => v.profile != 0).firstOrNull?.profile ?? 0;
    final enabled = dynamicSong && !stage && profile != 11;
    bool broadcastFeed(ScreenInfo out) => out.name.toLowerCase().contains('broadcast') || out.id.toLowerCase() == 'broadcast';
    final broadcast = target.alpha || broadcastFeed(target);
    // Mirror Show::direct_song. An explicit mood can animate an audience
    // screen without changing the transparency of its NDI feed.
    final roomMood = target.alpha && !broadcastFeed(target) && profile > 0 && profile <= 10 &&
        const {'screen', 'led'}.contains(target.name.trim().toLowerCase());
    if (dynamicSong) {
      final pages = order ?? [for (final (i, sl) in slides.indexed) SlideRef(i, sl, Group(name: i == 0 ? s.outputDefaultSong : s.outputDefaultChorus))];
      if (pages.isNotEmpty) {
        final page = _page.clamp(0, pages.length - 1);
        request.plan = songStill(setup.show.lib.value, pages, page, card ? standard : null);
        if (slideBefore(setup, pages, page)?.forScreen(screen).slide case final before?) request.previous = before;
        if (enabled) _plan(request.title, request.plan.pages, profile);
      }
    }
    final cue = enabled ? _cues.elementAtOrNull(_page) : null;
    final auto = broadcast && !roomMood ? cue?.broadcast : cue?.motion;
    final source = fixedSource(levels);
    final inherited = source == null || parent == null ? auto : read(parent);
    final local = read(scope);
    final shared = id.isEmpty && (at == _MotionLevel.preset || at == _MotionLevel.card);
    final follows = enabled || !shared || card;
    final sampleLook = shared ? look : local == null ? LookInfo() : motionSample(local);
    final targets = outputs.where((out) {
      if (out.stage || look.screens.any((row) => row.screenId == out.id && !row.foreground)) return false;
      return chain(out.id, false).takeWhile((v) => v != scope).every((v) => read(v) == null);
    }).map((out) => screenLabel(s, out.name)).toList();
    final actualSource = backgroundOnly
        ? chain(target.id, false).where((v) => overrides.entry(v)?.scene.isNotEmpty == true).firstOrNull
        : source ?? (enabled ? chain(target.id, stage).where((v) => (overrides.entry(v)?.profile ?? 0) > 0).firstOrNull : null);
    final activeSource = actualSource == null ? (stage ? s.motionImmediate : enabled ? s.songAuto : s.pptxTransition) :
        actualSource.$2.isEmpty ? title(actualSource) : name(actualSource.$1);
    final value = local ?? inherited;
    // The scope control already names the card or slide. Identify the effect
    // that the operator will see when they open this section.
    final effect = value?.entrance;
    final effectLabel = effect != null && effect != Entrance.ENTRANCE_NONE
        ? entranceName(s, effect) : stage ? s.motionImmediate : enabled ? s.songAuto : s.pptxTransition;
    final editable = overrides.entry(scope);
    final effects = enabled && (source == null || read(source)?.entrance != Entrance.ENTRANCE_OFF);
    final sceneChoice = values.where((v) => v.scene.isNotEmpty).firstOrNull;
    final scene = sceneChoice?.scene;
    final row = look.screens.where((r) => r.screenId == target.id).firstOrNull;
    final songScreen = dynamicSong && !stage && !broadcast;
    final file = [row?.design.backgroundPath, request.backgroundPath, request.segment.backgroundPath,
      request.slide.actions.where((a) => a.hasMedia() && !a.media.foreground).lastOrNull?.media.path, look.background]
        .whereType<String>().where((path) => path.isNotEmpty).firstOrNull;
    final solid = row?.design.backgroundColor.isNotEmpty == true;
    final fixed = row?.background == false || solid || file != null;
    final church = setup.looks.value?.backgrounds ?? const <BackgroundChoice>[];
    final backgroundNow = row?.background == false ? s.layoutUseBlack : solid ? s.layoutUseSolid :
        file != null ? backgroundLabel(s, file, church) : scene == 'off' ? s.edOff :
        scene?.isNotEmpty == true ? backgroundLabel(s, scene!, church) : s.songAuto;
    final oneSlide = at == _MotionLevel.slide;
    if (backgroundOnly && !songScreen) return null;
    // A library background of the whole song gives way to the choice of one slide. A file, a fill and black do not.
    final givesWay = file != null && inLibrary(file) && !solid && row?.background != false && !_covered(look);
    // What the slide in the preview has of its own, while the choice covers the whole song.
    final ofSlide = card && !oneSlide ? chain(id, stage).takeWhile((v) => v != scope).toList() : const <_MotionScope>[];
    bool moves(_MotionScope v) => read(v) != null || switch (overrides.entry(v)) {
      final own? => own.profile != 0 || own.hasAccent() || own.hasContinuity() || own.phrase.isNotEmpty,
      null => false,
    };
    void correct(void Function(SongDirection) edit) {
      _motionScope = scope;
      d.editLook(widget.base, (l) => overrides.change(l, scope, edit));
    }
    void change(void Function(LookInfo) edit, {bool? adaptive, int? mood}) {
      // Restoring inheritance must leave the operator editing the same scope.
      _motionScope = scope;
      d.editLook(widget.base, (l) {
        if (shared) {
          edit(l);
        } else {
          final next = local == null ? LookInfo() : motionSample(local);
          edit(next);
          final clear = next.entrance == Entrance.ENTRANCE_NONE;
          // The chosen mood and a fixed entrance are a single undoable edit.
          // Preserve background, phrase and timing choices on other scopes.
          if (dynamicSong && !stage && (mood != null || local?.entrance != next.entrance)) {
            overrides.change(l, scope, (d) => d.profile = mood ?? 0);
          }
          final motion = screenMotion(next, adaptive: adaptive ?? local?.adaptive ?? false);
          if (at == _MotionLevel.slide) {
            l.slideMotions.removeWhere((v) => v.slideId == slideId && v.screenId == id);
            if (!clear) l.slideMotions.add(SlideMotion(slideId: slideId, screenId: id, motion: motion));
          } else {
            if (!clear || local != null) {
              final design = _rowForEdit(l, id).ensureDesign();
              if (clear) { design.clearMotion(); } else { design.motion = motion; }
            }
          }
        }
        if (l.entrance == Entrance.ENTRANCE_NONE && !l.screens.any((r) => r.design.hasMotion())) l.clearLyricDefault();
      });
    }

    final label = songScreen ? s.songAnimation : s.scrEntrance;
    final statusLine = s.motionActive(screenLabel(s, target.name), activeSource);
    final extraNote = [
      if (id.isEmpty) targets.isEmpty ? s.motionExcluded : s.motionTargets(targets.join(', ')),
      if (stage) s.motionStageOnly,
      if (at == _MotionLevel.slide && repeated) s.motionRepeat,
    ].join(' · ');
    String tip(_MotionScope v) => switch (v.$1) {
      _MotionLevel.slide || _MotionLevel.repeat => s.songSlideTip(title(v)),
      _MotionLevel.preset => s.songCardTip(title(v)),
      _MotionLevel.card => s.songCardTip(title(v)),
    };
    // The label names what the choice covers. The text and its layout always belong to the whole card.
    final scopeLabel = backgroundOnly ? s.songScopeBackground : textOnly || !songScreen ? s.songScopeMotion : s.songScope;
    final scopeField = ChoiceMenu<_MotionScope>(label: dynamicSong ? scopeLabel : s.motionScope, selected: scope,
      iconFor: (v) => v.$1 == _MotionLevel.slide ? MpIcons.monitor : MpIcons.layers,
      details: tip, values: [for (final v in scopes) (v, title(v))],
      onSelect: (v) => setState(() => _motionScope = v));
    final around = order == null ? null : (
      slideBefore(setup, order, _page)?.text.split('\n').last ?? '',
      order.skip(_page + 1).where((v) => v.enabled).firstOrNull?.text.split('\n').first ?? '',
    );
    EntranceField entrance([ChoiceMenu<int>? moods]) => EntranceField(
      dynamicSong: dynamicSong, songMoods: moods,
      carousel: setup.core.protocolMinor >= 83 && !stage, alone: broadcastFeed(target), around: around,
      key: ValueKey(scope), look: sampleLook, grouped: true, moods: true, stage: stage,
      sample: SlideRef(0, sample, Group()).text,
      lyricCard: follows, inherited: inherited == null ? null : motionSample(inherited),
      fromMood: moods != null && source == null,
      fixedParent: parent == null ? null : motionSample(read(parent)!),
      follow: switch (parent?.$1) {
        _MotionLevel.slide || _MotionLevel.repeat => s.motionFollowSlide,
        _MotionLevel.card => s.motionFollowCard,
        _MotionLevel.preset => s.motionFollowPreset,
        null => stage ? s.motionImmediate : enabled ? s.songRestore : card ? s.scrEntranceInherit : s.motionShared,
      },
      adaptive: value?.adaptive == true,
      onAdaptive: locked || id.isEmpty || local == null ? null : (v) => change((_) {}, adaptive: v),
      onChanged: locked ? null : change,
    );
    final animation = _section(context, label, [
      if (dynamicSong && ofSlide.any(moves)) Text(s.songSlideMotion(_page + 1), style: t.caption),
      if (textOnly && dynamicSong && scopes.length > 1) ...[
        Text(scopeLabel, style: t.label),
        const SizedBox(height: MpSpace.s0),
        scopeField,
        const SizedBox(height: MpSpace.s1),
      ],
      if (!dynamicSong) ...[
        Text(s.motionScope, style: t.label),
        const SizedBox(height: MpSpace.s0),
        scopeField,
        const SizedBox(height: MpSpace.s1),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: MpSpace.s2, vertical: MpSpace.s0),
          decoration: BoxDecoration(
            color: t.c.bgRaised,
            borderRadius: BorderRadius.circular(MpRadius.control),
          ),
          child: Text(
            extraNote.isEmpty ? statusLine : '$statusLine · $extraNote',
            style: t.caption.copyWith(color: t.c.text2),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(height: MpSpace.s2),
      ],
      if (dynamicSong && !stage)
        _SongControls(
          key: ValueKey((scope, slideId, occurrence)), scopeLabel: scopeLabel,
          current: editable, values: values, profile: profile, cue: cue, sample: SlideRef(0, sample, Group()).text,
          // The vertical scroll moves as one column, without effects on single words.
          effects: effects && effect != Entrance.ENTRANCE_CAROUSEL, manual: !backgroundOnly && source != null, broadcast: broadcast,
          text: oneSlide
              ? SlideRef(0, sample, Group()).text.replaceAll('\u2060', '') : null,
          onChange: locked ? null : correct,
          onMood: (mood) => change((l) => l.clearEntrance(), mood: mood),
          entrance: entrance,
        )
      else
        entrance(),
      if (!card && widget.base.name == _songPreset && (look.entrance != Entrance.ENTRANCE_NONE ||
          look.screens.any((r) => r.design.hasMotion())))
        MpSwitch(label: s.scrEntranceDefault, labelLines: 2, minHeight: 32, value: look.lyricDefault,
          onChanged: locked ? null : (v) => d.editLook(widget.base, (l) => l.lyricDefault = v)),
    ], tooltip: dynamicSong ? s.songAnimationTip : null,
        // The same words as the choice inside.
        summary: dynamicSong && oneSlide && !moves(scope) ? s.motionFollowCard : dynamicSong && !stage && source == null
            ? profile == 0 && (cue?.profile ?? 0) > 0 ? '${s.songAuto} · ${_profiles(s)[cue!.profile]}' : _profiles(s)[profile] : effectLabel);
    if (!dynamicSong) return animation;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // Text settings always change the whole card. Beside them, the scope is part of the animation.
      if (scopes.length > 1 && !textOnly) ...[
        Text(scopeLabel, style: t.label),
        const SizedBox(height: MpSpace.s0),
        scopeField,
        if (oneSlide && repeated) Text(s.motionRepeat, style: t.caption),
        const SizedBox(height: MpSpace.s1),
      ],
      if (textOnly) ...[] else if (songScreen) ...[
        if (oneSlide && fixed && !givesWay)
          Text(s.songFixed(backgroundNow), style: t.caption)
        else
          songBackgroundMenu(s, setup, look: look, screen: id, slide: oneSlide ? slideId : '',
            label: oneSlide && editable?.scene.isNotEmpty != true ? s.motionFollowCard : backgroundNow,
            file: card ? _ownFile : '',
            notice: oneSlide ? null : file != null && row?.design.backgroundPath.isNotEmpty != true && !solid && row?.background != false
                ? s.songFilePriority(backgroundNow)
                : !fixed && ofSlide.any((v) => overrides.entry(v)?.scene.isNotEmpty == true) ? s.songSlideBackground(_page + 1) : null,
            color: !oneSlide, onFile: oneSlide ? null : () => _openAssets(_AssetUse.background),
            onSelect: locked ? null : (value) {
              _motionScope = scope;
              if (oneSlide) {
                d.editLook(widget.base, ownFile: !givesWay, (l) {
                  if (givesWay) setSongBackground(l, id, file);
                  setSongBackground(l, id, value, slide: slideId);
                });
              } else {
                _setBackground(id, value);
              }
            }),
        if (!oneSlide && solid && row?.background == true)
          OutputColourWell(color: row!.design.backgroundColor,
            onChanged: locked ? null : (v) => _design(id, (d) => d.backgroundColor..clear()..addAll(v))),
      ] else if (!stage && target.alpha)
        Text(broadcastFeed(target) ? s.songProtected : s.songAlpha(liveOutputName(s, target)), style: t.caption),
      if (!backgroundOnly) animation,
    ]);
  }

  List<Widget> _screenDetails(BuildContext context, ScreenInfo screen, ScreenLookInfo row, Slide sample, bool picture, List<MaskInfo> masks) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final id = screen.id;
    final base = widget.base.screens.where((r) => r.screenId == id).firstOrNull;
    final other = setup.show.lib.value.contentScreens.where((x) => !x.stage && x.id != id).toList();
    final textElements = (row.hasTemplate() ? row.template : sample).elements.where((e) => !e.hasVideo()).toList();
    final textBox = textElements.indexWhere((e) => e.hasText() && e.text.name != _fixedText &&
        e.text.name != 'Scripture reference');
    final grouped = setup.core.protocolMinor >= 48;
    // A deck's generic title is just a placeholder. Its typography does
    // not control the artwork inside a Canva, PDF or PowerPoint page.
    final hasText = !picture && row.foreground && !(_deckPreset && sample.id == 'sample') &&
        (row.hasTemplate() ? row.template : sample).elements.where((e) => !e.hasVideo()).indexed.any(
            (entry) => entry.$2.hasText() && entry.$2.text.name != _fixedText &&
                !row.design.layers.hidden.contains(entry.$1));
    final automatic = _songPreset;
    final shared = widget.shown;
    // Name the outputs this control changes. A stage, background-only
    // screen or one with a private animation must not be promised here.
    final targets = setup.show.lib.value.contentScreens.where((output) {
      if (output.stage) return false;
      if (output.id == id) return true;
      final target = shared.screens.where((r) => r.screenId == output.id).firstOrNull;
      return target == null || target.foreground && !target.design.hasMotion();
    }).map((output) => screenLabel(s, output.name)).toList();
    final split = setup.core.protocolMinor >= 49 && (row.design.hasMotion() || other.isNotEmpty);
    final longList = targets.length > 2 || targets.length == 2 && targets.join().length > 23;
    final common = longList ? s.motionCount(targets.length)
        : targets.length == 2 ? s.motionPair(targets.first, targets.last) : s.motionShared;
    final inherited = setup.looks.value?.looks.where((l) => l.name == automatic && l.lyricDefault).firstOrNull;
    final follows = widget.editor.lyricCard && shared.entrance == Entrance.ENTRANCE_NONE && inherited != null;
    final fromPreset = follows ? inherited.screens.where((v) => v.screenId == id && v.design.hasMotion())
        .firstOrNull?.design.motion : null;
    final general = fromPreset != null ? motionSample(fromPreset) : follows ? inherited : shared;
    final own = split && row.design.hasMotion();
    final localDefault = split && !card && widget.base.name == automatic && (own || shared.entrance == Entrance.ENTRANCE_NONE) &&
        shared.screens.any((v) => v.design.hasMotion() && v.design.motion.entrance != Entrance.ENTRANCE_NONE &&
            v.design.motion.entrance != Entrance.ENTRANCE_OFF);
    final local = row.design.motion;
    final textAnimation = EntranceField(
      key: ValueKey((id, own)), grouped: grouped, look: own ? motionSample(local) : shared,
      sample: SlideRef(0, sample, Group()).text,
      lyricPreset: !own && !card && widget.base.name == automatic,
      lyricCard: !own && widget.editor.lyricCard,
      inherited: follows ? general : inherited,
      compare: own ? general : null, adaptive: own ? local.adaptive : fromPreset?.adaptive == true,
      onAdaptive: locked || !own ? null : (v) => _change(id, (r) => r.ensureDesign().ensureMotion().adaptive = v),
      onChanged: locked ? null : (edit) {
        if (own) {
          final next = motionSample(local);
          edit(next);
          _change(id, (r) => r.ensureDesign().motion = screenMotion(next, adaptive: local.adaptive));
        } else {
          d.editLook(widget.base, edit);
        }
      },
    );
    final bg = row.design;
    final made = inLibrary(bg.backgroundPath);
    final selected = !row.background ? '@off' : bg.backgroundColor.isNotEmpty ? '@color' : made || bg.backgroundPath.isEmpty ? bg.backgroundPath : '@asset';
    String? backgroundOf(String path) => path.isEmpty ? null : _assets?.where((a) => a.path == path).firstOrNull?.name ??
        backgroundLabel(s, path, setup.looks.value?.backgrounds ?? const []);
    final contrast = !_enhanced || !hasText ? null : ChoiceMenu<TextBackdrop>(
      label: s.outputContrast, disclosure: true, flush: true, searchable: false, values: [(TextBackdrop.TEXT_BACKDROP_SLIDE, s.scrBackdropSlide), (TextBackdrop.TEXT_BACKDROP_SOFTEN, s.scrBackdropSoften)],
      selected: bg.hasTextBackdrop() ? bg.textBackdrop : widget.shown.textBackdrop,
      onSelect: locked ? null : (v) => _design(id, (d) => d.textBackdrop = v),
    );
    return [
      // The background comes first for every kind of content, as in the song's motion settings.
      if (!_songMotion || setup.core.protocolMinor < 81 || picture) ...[
        if (_enhanced) ...[
          BackgroundField(
            setup: setup, label: s.outputBackground, selected: selected,
            summary: switch (selected) {
              '' => s.layoutUseContent, '@off' => screen.alpha ? s.layoutUseClear : s.layoutUseBlack, '@color' => s.layoutUseSolid,
              _ => backgroundOf(bg.backgroundPath)!,
            },
            rules: [
              (value: '', label: s.layoutUseContent, icon: MpIcons.sparkle, tip: s.bgContentTip),
              (value: '@off', label: screen.alpha ? s.layoutUseClear : s.layoutUseBlack, icon: MpIcons.eyeOff, tip: s.bgOffTip),
              (value: '@color', label: s.layoutUseSolid, icon: MpIcons.dot, tip: s.bgSolidTip),
              (value: '@asset', label: s.outputChooseBackdrop, icon: MpIcons.doc, tip: s.songFileTip),
            ],
            onSelect: locked ? null : (v) {
              if (v == '@asset') { _openAssets(_AssetUse.background); return; }
              if (v == selected) return;
              _change(id, (r) {
                final design = r.ensureDesign();
                r.background = v != '@off';
                design..clearBackgroundPath()..backgroundColor.clear();
                if (v == '@color') { design.backgroundColor.addAll([0.08,.15,.25,1]); }
                else if (r.background && v.isNotEmpty) { design.backgroundPath = v; }
              });
            },
          ),
          MpReveal(visible: selected == '@color', child: OutputColourWell(color: bg.backgroundColor,
            onChanged: locked || selected != '@color' ? null : (v) => _design(id, (d) => d.backgroundColor..clear()..addAll(v)))),
        ] else
          MpSwitch(label: layerName(s,'background'), value: row.background, onChanged: locked ? null : (v) => _change(id,(r) => r.background = v)),
        if (grouped) _section(context, s.sharedBackdrop, [
          Text(s.outputCommonSettings, style: t.caption),
          defaultBackgroundField(s, setup, shared.background, locked ? null : (v) => d.editLook(widget.base, (x) => x.background = v)),
        ], summary: backgroundOf(shared.background)),
        _line(context),
      ],
      // As high as the rows under it.
      MpSwitch(label: s.layoutShowContent, value: row.foreground, minHeight: t.height(MpHeight.controlLg),
          onChanged: locked ? null : (v) => _change(id, (r) => r.foreground = v)),
      if (_posterPreset && !card && setup.core.protocolMinor >= 60 && row.foreground && !bg.pictureLayers.hidden.contains(0)) ...[
        _field(context, s.posterTransition, LayoutBuilder(builder: (context, box) {
          final values = [(false, s.posterCut), (true, s.posterFade)];
          void select(bool v) => d.editLook(widget.base, (l) => l.posterDissolve = v);
          if (box.maxWidth < 225 * MpTheme.of(context).textScale) {
            return ChoiceMenu<bool>(label: s.posterTransition, values: values, selected: shared.posterDissolve,
              onSelect: locked ? null : select);
          }
          return Segmented<bool>(values: values, selected: shared.posterDissolve, onSelect: locked ? null : select);
        }), wide: true),
        const SizedBox(height: MpSpace.s2),
      ],
      if (picture && row.foreground && !bg.pictureLayers.hidden.contains(0)) ...[
        if (sample.id == 'empty-poster')
          MpButton(tooltip: s.previewExampleTip, label: s.outputMediaExample, icon: MpIcons.image, wrapLabel: true, kind: ButtonKind.quiet,
            onPressed: () => _openAssets(_AssetUse.example))
        else if (_artwork)
          MpTooltip(message: s.pictureSizeTip, child: MpDisclosureRow(label: s.layoutMediaOn, flush: true,
            onPressed: () => _inspect(0, focus: true))),
        const SizedBox(height: MpSpace.s2),
      ],
      if (hasText && textBox >= 0 && !row.design.layers.hidden.contains(textBox)) ...[
        MpTooltip(message: s.textSettingsTip(_name(s, textElements[textBox])), child: MpDisclosureRow(
          label: _name(s, textElements[textBox]), flush: true,
          summary: '${fontLabel(textElements[textBox].text.font)} · ${textElements[textBox].text.size.round()}',
          onPressed: () => _inspect(textBox, focus: true))),
      ],
      ?contrast,
      if (hasText) const SizedBox(height: MpSpace.s1),
      if (hasText) ...[
        _quickLayouts(context, id, row.hasTemplate() ? row.template : sample, row.design.layers),
        const SizedBox(height: MpSpace.s2),
      ],
      _line(context),
      if (grouped && hasText && !_songMotion)
        _section(context, s.scrEntrance, [
          if (split) ...[
            Text(s.motionScope, style: t.label),
            const SizedBox(height: MpSpace.s0),
            ChoiceMenu<bool>(label: s.motionScope, selected: own,
              values: [(false, common), (true, s.motionOwn(screenLabel(s, screen.name)))],
              details: longList ? (only) => only ? '' : targets.join(', ') : null,
              onSelect: locked ? null : (value) {
                if (value == own) return;
                _change(id, (r) {
                  if (value) {
                    r.ensureDesign().motion = screenMotion(general, adaptive: fromPreset?.adaptive == true);
                  } else {
                    r.ensureDesign().clearMotion();
                  }
                });
              }),
            const SizedBox(height: MpSpace.s1),
            textAnimation,
            if (localDefault)
              MpSwitch(label: s.scrEntranceDefault, labelLines: 2, minHeight: 32, value: shared.lyricDefault,
                onChanged: locked ? null : (v) => d.editLook(widget.base, (l) => l.lyricDefault = v)),
          ] else textAnimation,
        ], summary: entranceName(s, own ? row.design.motion.entrance : general.entrance)),
      if (row.foreground && setup.core.protocolMinor >= 44)
        _readingSettings(context, id, bg, text: hasText),
      _section(context, s.layoutVisible, [
        if (_artwork) ...[
          Text(s.outputSegmentExplain,style:t.caption),
          const SizedBox(height:MpSpace.s1),
          MpSwitch(label: s.outputUseSegmentLogo, labelLines: 2, minHeight: 36, value: !bg.hideSegmentLogo,
            onChanged: locked ? null : (v) => _design(id, (x) => x.hideSegmentLogo = !v)),
          MpSwitch(label: s.outputUseSegmentCountdown, labelLines: 2, minHeight: 36, value: !bg.hideSegmentCountdown,
            onChanged: locked ? null : (v) => _design(id, (x) => x.hideSegmentCountdown = !v)),
        ],
        MpSwitch(label: s.outputShowProps, labelLines: 2, minHeight: 36, value: row.props, onChanged: locked ? null : (v) => _change(id, (r) => r.props = v)),
        if (!picture && masks.isNotEmpty) ...[
          const SizedBox(height: MpSpace.s1),
          _field(context, s.previewMask, ChoiceMenu<String>(
            label: s.previewMask, values: [('', s.scrNone), for (final m in masks) (m.name, m.name)],
            selected: _mask ?? '', onSelect: (v) => setState(() => _mask = v)), wide: true),
        ],
      ], summary: !picture && _mask?.isNotEmpty == true ? _mask : null),
      if (!grouped)
        _section(context, s.outputCommonSettings, [
          if (hasText) _field(context, s.scrEntrance, textAnimation, wide: true),
          defaultBackgroundField(s, setup, shared.background, locked ? null : (v) => d.editLook(widget.base, (x) => x.background = v)),
        ], summary: backgroundOf(shared.background)),
      if (other.isNotEmpty) ...[
        _section(context, s.layoutCopyOther, [
          Text(s.layoutCopyExplain, style: t.caption),
          for (final output in other) ...[
            const SizedBox(height: MpSpace.s1),
            MpButton(tooltip: s.copyStyleToTip(screenLabel(s, output.name)), icon: MpIcons.monitor, label: s.layoutCopy(screenLabel(s, output.name)), wrapLabel: true, kind: ButtonKind.quiet,
              onPressed: locked ? null : () => _copyScreen(row, output, s)),
          ],
        ]),
      ],
      if (base != null && base != row) ...[
        _line(context),
        MpButton(tooltip: s.restoreScreenTip(screenLabel(s, screen.name)), label: s.layoutResetOne(screenLabel(s, screen.name)), icon: MpIcons.reset, destructive: true, wrapLabel: true, kind: ButtonKind.quiet,
            onPressed: locked ? null : () => _restoreScreen(id)),
      ],
    ];
  }


  Widget _readingSettings(BuildContext context, String id, ScreenDesign design, {required bool text}) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final margin = _margins(design);
    final values = [margin.left, margin.top, margin.right, margin.bottom];
    final minimum = design.minimumTextPercent;
    final names = [s.edLeft, s.edTop, s.edRight, s.edBottom];
    Widget input(int i) => Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(names[i], style: t.caption),
      const SizedBox(height: MpSpace.s0),
      NumberField(key: ValueKey((id, i)), name: '${s.edSafe} · ${names[i]}', value: values[i] * 100,
        min: 0, max: 45, unit: '%', width: 64,
        onCommit: locked ? null : (v) {
          final changed = [...values]..[i] = v.round() / 100;
          if (listEquals(values, changed)) return;
          setState(() { _safe = true; });
          _design(id, (x) => x.safeMargins..clear()..addAll(changed), merge: 'margin:$id:$i');
        }),
    ]));
    return _section(context, s.edSafe, [
      Text(text ? s.layoutMarginsHint : s.layoutPictureMarginsHint, style: t.caption.copyWith(color: t.c.text2)),
      const SizedBox(height: MpSpace.s2),
      Row(children: [input(0), input(2)]),
      const SizedBox(height: MpSpace.s1),
      Row(children: [input(1), input(3)]),
      if (design.safeMargins.isNotEmpty)
        MpButton(tooltip: s.marginsResetTip, icon: MpIcons.reset, label: s.layoutDefaultMargins, kind: ButtonKind.ghost,
            onPressed: locked ? null : () => _design(id, (x) => x.safeMargins.clear())),
      if (text) ...[
        const SizedBox(height: MpSpace.s1),
        MpSwitch(label: s.layoutMinType, value: minimum > 0, onChanged: locked ? null : (v) =>
          _design(id, (x) => x.minimumTextPercent = v ? 85 : 0)),
      ],
      if (text && minimum > 0) ...[
        const SizedBox(height: MpSpace.s1),
        Row(children: [
          Expanded(child: Text(s.layoutMinPercent, style: t.label)),
          NumberField(name: s.layoutMinPercent, value: minimum.toDouble(),
            min: 1, max: 100, unit: '%', onCommit: locked ? null : (v) =>
                _design(id, (x) => x.minimumTextPercent = v.round(), merge: 'minimum:$id')),
        ]),
        const SizedBox(height: MpSpace.s1),
        Text(s.layoutMinHint(minimum), style: t.caption.copyWith(color: t.c.text2)),
      ],
    ]);
  }

  Widget _quickLayouts(BuildContext context, String id, Slide source, LayerSettings flags) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final size = source.size.length == 2 ? Size(source.size.first, source.size.last) : audience;
    final text = [for (final (i,e) in source.elements.indexed) if (e.hasText() && e.text.name != _fixedText) i];
    if (text.isEmpty || text.length > 2 || size.isEmpty || text.any(flags.locked.contains) || text.any(flags.hidden.contains)) return const SizedBox.shrink();
    final verse = text.length == 2 && text.any((i) => source.elements[i].text.name == 'Scripture reference');
    if (!verse && text.length == 2) return const SizedBox.shrink();
    final area = safeFrame(size, _forScreen(id));
    Rect at(int slot, int i) {
      final ref = source.elements[i].text.name == 'Scripture reference';
      final y = switch (slot) { 0 => .06, 1 => .14, _ => .56 };
      final height = slot == 1 ? .72 : .38;
      final h = verse ? (slot == 1 ? .12 : .09) : 0.0;
      // Keep the familiar 5% placement and scale it within asymmetric margins.
      return Rect.fromLTWH(area.left + area.width * .03 / .9, area.top + ((ref ? y + height - h : y) - .05) * area.height / .9,
          area.width * .84 / .9, (ref ? h : height - h) * area.height / .9);
    }
    return _field(context, s.layoutArrange, Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final (i,label) in [s.layoutBoxHigh,s.layoutBoxFull,s.layoutBoxLow].indexed) ...[
        if (i > 0) const SizedBox(width: MpSpace.s1),
        Expanded(child: Builder(builder: (context) {
          final selected = text.every((j) {
            final r = rectOf(source.elements[j].text.rect), desired = at(i,j);
            return source.elements[j].text.valign == VAlign.V_ALIGN_MIDDLE &&
                (r.topLeft - desired.topLeft).distance < .5 && (r.bottomRight - desired.bottomRight).distance < .5;
          });
          return _LayoutChoice(label: label, selected: selected, height: t.height(45),
            onSelect: locked || selected ? null : () => _edit(id, source, (els) {
              for (final j in text) {
                final b = els[j].text;
                b.rect..clear()..addAll(listOf(at(i,j)));
                b.valign = VAlign.V_ALIGN_MIDDLE;
              }
            }),
            content: Align(alignment: [Alignment.topCenter, Alignment.center, Alignment.bottomCenter][i],
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                for (final width in [.72, .58, if (i == 1) .65, .42])
                  FractionallySizedBox(widthFactor: width, child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 1), height: 2,
                    color: selected ? t.c.text1 : locked ? t.c.text4 : t.c.text2,
                  )),
              ])),
          );
        })),
      ],
    ]), wide: true);
  }


  Widget _picture(BuildContext context, ScreenInfo screen, ScreenLookInfo row, Slide sample, Slide source,
      List<Element> elements, int sel, Widget? frame, MaskLine? mask) {
    final s = S.of(context);
    final size = source.size.length == 2 && source.size.every((x) => x > 0)
        ? Size(source.size[0], source.size[1]) : audience;
    final ratio = screen.height > 0 && screen.width > 0 ? screen.width / screen.height : size.aspectRatio;
    final scale = ratio / size.aspectRatio;
    final surface = Size(size.width * scale, size.height);
    Rect screenRect(Rect r) => Rect.fromLTWH(r.left * scale, r.top, r.width * scale, r.height);
    Rect coordinates(Rect r) => Rect.fromLTWH(r.left / scale, r.top, r.width / scale, r.height);
    final texts = [for (final e in sample.elements) if (e.hasText() && e.text.text.trim().isNotEmpty) e.text];
    final contents = _templateWords(elements, texts);
    Widget layer(Element e, int i) {
      if (!_clean && e.hasText() && (row.hasTemplate() ? contents[i] : e.text.text).trim().isEmpty) {
        return _EmptySlot(MpIcons.text, _name(s,e), surface.height);
      }
      if (frame != null) return const SizedBox.shrink();
      if (e.hasImage()) return DrawPicture(e.image.path, opacity: e.image.hasOpacity() ? e.image.opacity : 1);
      if (e.hasShape()) return DrawShape(e.shape);
      final box = e.text.deepCopy();
      if (_drag?.$1 == i) box.rect..clear()..addAll(listOf(_drag!.$2));
      if (sample.hasLyricLanguages() && e.text.name != _fixedText && (row.hasTemplate() ? contents[i] : e.text.text).isNotEmpty) {
        return LyricSample(ref: SlideRef(0, sample, Group()), design: row.design, frame: box, band: i == mainText(elements) ? row.band : null);
      }
      return DrawText(box, text: row.hasTemplate() ? contents[i] : e.text.text, band: i == mainText(elements) ? row.band : null);
    }
    return EditCanvas(
      key: _clean ? null : _canvas, size: surface, margins: _margins(row.design), label: s.edCanvasLabel(screen.width, screen.height), editable: !locked && !_clean,
      lockAspect: _imageRatio && sel >= 0 && elements[sel].hasImage(),
      selected: sel < 0 ? null : sel, safe: _safe && !_clean, clean: _clean, safeLabel: false, mask: _clean ? null : mask,
      under: [
        Positioned.fill(child: ColoredBox(color: modelColor(row.design.backgroundColor, const Color(0xff000000)))),
        if (screen.alpha && row.design.backgroundColor.isEmpty) const Positioned.fill(child: Checker()),
        if (frame != null) Positioned.fill(child: frame),
        if (frame == null && elements.isEmpty && row.foreground)
          for (final e in sample.elements.where((x) => x.hasImage())) positioned(e),
      ],
      items: [
        for (final (i, e) in elements.indexed)
          CanvasItem(rect: screenRect(_layerRect(e)), layoutRect: _layerRect(e), turn: shapeTurn(e), label: _name(s, e), child: layer(e, i),
            hidden: row.design.layers.hidden.contains(i), locked: row.design.layers.locked.contains(i)),
      ],
      onSelect: _inspect, onDeselect: () => _inspect(-1), onCancelDrag: _cancelDrag,
      onRect: (i, rect, change) {
        final value = coordinates(rect);
        if (change == CanvasChange.drag) {
          setState(() => _drag = (i, value));
        } else {
          _drag = null;
          _position(screen.id, source, i, value, merge: change == CanvasChange.key ? '${screen.id}:$i' : null);
        }
      },
      onReorder: (step) => _move(screen.id, source, sel, step),
      onDelete: sel < 0 || !_canRemove(elements, sel) ? null : () => _remove(screen.id, source, sel),
    );
  }

  String _stageName(S s, StageElementInfo e) => stageElementName(s, e,
      screen: (id) => setup.show.lib.value.screens.where((x) => x.id == id).firstOrNull?.name);

  void _stageRect(StageElementInfo e, Rect r) {
    e.rect..clear()..addAll(listOf(r));
    if (e.hasElement()) _coordinates(e.element)..clear()..addAll(e.rect);
  }

  void _stagePosition(StageLayoutInfo base, int i, Rect r, {bool merge = false}) {
    if (locked || !r.isFinite || r.isEmpty) return;
    _stageEdit(base, (x) => _stageRect(x.elements[i], r), merge: merge ? 'stage-$i' : null);
  }

  void _stageMove(StageLayoutInfo base, int i, int delta) {
    final elements = _stageFor(d.stage(base.id)!, _stageId).elements;
    if (locked || i < 0 || i + delta < 0 || i + delta >= elements.length) return;
    _stageEdit(base, (x) {
      x.elements.insert(i + delta, x.elements.removeAt(i));
      if (x.hasLayers()) _moveFlags(x.layers, i, i + delta);
    });
    setState(() => _selected = i + delta);
    _canvas.currentState?.focusItem(_selected);
  }

  void _stageRemove(StageLayoutInfo base, int i) {
    if (locked || i < 0) return;
    _stageEdit(base, (x) {
      x.elements.removeAt(i);
      if (x.hasLayers()) _moveFlags(x.layers, i, null);
    });
    _inspect(-1);
  }

  Widget _stagePicture(BuildContext context, ScreenInfo screen, StageLayoutInfo base,
      StageLayoutInfo stage, RenderOutput request, int sel, Widget? frame) {
    final s = S.of(context);
    final size = stage.size.length == 2 && stage.size.every((v) => v > 0) ?
        Size(stage.size.first, stage.size.last) : audience;
    final sx = screen.width > 0 ? screen.width / size.width : 1.0;
    final sy = screen.height > 0 ? screen.height / size.height : 1.0;
    final surface = Size(size.width * sx, size.height * sy);
    if (stage.speakerMonitor) {
      final empty = request.slide.id == 'empty-poster';
      return Center(child: AspectRatio(aspectRatio: surface.aspectRatio,
        child: !empty && frame != null ? frame : ColoredBox(color: const Color(0xff000000), child: Center(
          child: empty && !_clean
              ? MpButton(tooltip: s.previewExampleTip, label: s.outputMediaExample, icon: MpIcons.image, wrapLabel: true,
                  onPressed: () => _openAssets(_AssetUse.example))
              : Text(s.speakerMonitor, style: MpTheme.of(context).bodyStrong)))));
    }
    final samples = StageSamples(current: request.slide, next: request.hasNext() ? request.next : null,
        title: request.title, nextTitle: request.nextTitle, section: request.section, nextSection: request.nextSection,
        boothSecond: setup.show.boothSecond,
        timers: {for (final x in setup.show.timers.value) x.name: x.seconds});
    Rect toScreen(Rect r) => Rect.fromLTWH(r.left * sx, r.top * sy, r.width * sx, r.height * sy);
    bool empty(StageElementInfo e) {
      final l = e.link;
      final slide = l.slideText.next ? samples.next : samples.current;
      return switch (l.whichKind()) {
        StageLink_Kind.slideText => (l.slideText.notes ? slide?.notes ?? '' : samples.text(slide)).trim().isEmpty,
        StageLink_Kind.slideImage => l.slideImage && samples.next == null,
        StageLink_Kind.title => request.title.trim().isEmpty,
        StageLink_Kind.nextTitle => request.nextTitle.trim().isEmpty,
        StageLink_Kind.section => (l.section ? request.nextSection : request.section).trim().isEmpty,
        StageLink_Kind.countdown => !request.segment.hasCountdown(),
        StageLink_Kind.videoRemaining => !request.slide.elements.any((e) => e.hasVideo()),
        StageLink_Kind.message => true,
        _ => false,
      };
    }
    return EditCanvas(
      key: _clean ? null : _canvas, size: surface, label: s.edCanvasLabel(screen.width, screen.height),
      lockAspect: _imageRatio && sel >= 0 && stage.elements[sel].element.hasImage(),
      editable: !locked && !_clean, safe: _safe && !_clean, clean: _clean, alignToSafe: false, safeLabel: false, selected: sel < 0 ? null : sel,
      under: [
        Positioned.fill(child: ColoredBox(color: modelColor(stage.background, const Color(0xff000000)))),
        if (frame != null) Positioned.fill(child: frame),
      ],
      items: [
        for (final (i, e) in stage.elements.indexed)
          CanvasItem(
            rect: toScreen(rectOf(e.rect)), layoutRect: rectOf(e.rect), label: _stageName(s, e),
            locked: stage.layers.locked.contains(i), hidden: stage.layers.hidden.contains(i),
            child: !_clean && empty(e) ? _EmptySlot(stageElementIcon(e), _stageName(s,e), surface.height)
                : frame != null ? const SizedBox.shrink() :
                stageElementView(e, math.min(sx, sy), samples,
                    rect: toScreen(_drag?.$1 == i ? _drag!.$2 : rectOf(e.rect))),
          ),
      ],
      onSelect: _inspect, onDeselect: () => _inspect(-1), onCancelDrag: _cancelDrag,
      onRect: (i, r, how) {
        final value = Rect.fromLTWH(r.left / sx, r.top / sy, r.width / sx, r.height / sy);
        if (how == CanvasChange.drag) {
          setState(() => _drag = (i, value));
        } else {
          _drag = null;
          _stagePosition(base, i, value, merge: how == CanvasChange.key);
        }
      },
      onReorder: (step) => _stageMove(base, sel, step),
      onDelete: sel < 0 ? null : () => _stageRemove(base, sel),
    );
  }

  List<Widget> _stageDetails(BuildContext context, ScreenInfo screen, StageLayoutInfo base, StageLayoutInfo stage, int sel, {required bool tryTimer}) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final e = stage.elements[sel];
    final choices = _stageSources(s).values.expand((v) => v).toList();
    int linkIndex = choices.indexWhere((x) => x == e.link);
    String label(StageLink link) => link.hasNone() ? s.presetFixedText : _stageName(s, StageElementInfo(link: link));
    void el(void Function(StageElementInfo) f) => _stageEdit(base, (x) => f(x.elements[sel]));
    void style(void Function(TextBox) f) => el((x) => f(x.element.text));
    final movable = !locked && !stage.layers.locked.contains(sel);
    final overlap = _textOverlap(stage, sel);
    return [
      if (!e.element.hasShape() && !e.element.hasImage())
        _field(context, s.outputDynamic, ChoiceMenu<int>(
          label: s.outputDynamic, selected: linkIndex < 0 ? null : linkIndex,
          selectedLabel: linkIndex < 0 ? label(e.link) : null,
          values: [for (final (i, l) in choices.indexed) (i, label(l))],
          onSelect: locked ? null : (i) => el((x) => _stageLink(x, choices[i], s)),
        ), wide: true),
      if (stageSourceWarning(s, setup, screen.id, e.link) case final warning?) WarnLine(warning),
      if (overlap != null)
        Padding(padding: const EdgeInsets.only(top: MpSpace.s1), child: Semantics(liveRegion: true,
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            MpIcon(MpIcons.warn, color: t.c.warn, size: 16),
            const SizedBox(width: MpSpace.s1),
            Expanded(child: Text(s.outputOverlap(_stageName(s, overlap)), style: t.caption.copyWith(color: t.c.warn))),
          ])))
      else if (e.link.hasMessage() || e.link.hasTimer() || e.link.slideText.notes || e.link.hasVideoRemaining())
        Padding(padding: const EdgeInsets.only(top: MpSpace.s1), child: Text(s.outputStageUnavailable, style: t.caption)),
      if (tryTimer) ...[
        MpSwitch(label: s.outputTryClock, value: _exampleTimer, onChanged: (v) => setState(() => _exampleTimer = v)),
        Text(s.outputEnableClock, style: t.caption),
      ],
      if (e.element.hasText() && !e.link.hasOutputScreen() && !e.link.hasSlideImage())
        ..._textFields(context, e.element.text, style, rectOf(e.rect), (r) => _stagePosition(base, sel, r),
            layoutSize: _layoutUnits(screen, stage.size),
            type: !e.link.hasNone() ? null : (value) => _stageEdit(base, (x) => x.elements[sel].element.text.text = value,
              merge: 'stage-text:${base.id}:$_screen:$sel'), movable: movable)
      else ...[
        if (e.element.hasShape())
          OutputColourWell(header: (well) => _field(context, s.outputShapeFill, well), color: e.element.shape.color, opacity: true, onChanged: locked ? null : (v) =>
              el((x) => x.element.shape.color..clear()..addAll(v))),
        if (e.element.hasImage()) ...[
          Text(s.outputStagePictureHelp, style: t.caption),
          ..._pictureProperties(context, e.element.image, (v) => el((x) => x.element.image.opacity = v)),
        ],
        _field(context, s.layoutPosition, OutputBoxFields(canvas: _canvas, rect: rectOf(e.rect), layoutSize: _layoutUnits(screen, stage.size),
              keepRatio: e.element.hasImage() && _imageRatio,
              onChanged: movable ? (r) => _stagePosition(base, sel, r) : null), wide: true),
      ],
    ];
  }

  String _name(S s, Element e) {
    if (e.hasShape()) return shapeName(s, e.shape.style.form);
    if (e.hasImage()) return s.edPicture;
    return switch (e.text.name) {
      'Scripture verse' => s.presetVerse,
      'Scripture reference' => s.presetReference,
      _fixedText => s.presetFixedText,
      '' => s.presetSlideText,
      final name => name,
    };
  }

  void _move(String id, Slide source, int index, int delta) {
    final first = _isArtwork(source) ? 1 : 0;
    if (locked || index < first || index + delta < first || index + delta >= source.elements.length) return;
    _edit(id, source, (els) {
      els.insert(index + delta, els.removeAt(index));
      _selected = index + delta;
    }, moved: index, to: index + delta);
    _canvas.currentState?.focusItem(_selected);
  }

  bool _canRemove(List<Element> elements, int i) {
    bool dynamicText(Element e) => e.hasText() && e.text.name != _fixedText;
    return !dynamicText(elements[i]) || elements.where(dynamicText).length > 1;
  }

  void _remove(String id, Slide source, int index) {
    _edit(id, source, (els) {
      els.removeAt(index);
      _selected = -1;
    }, moved: index);
  }

  Widget _line(BuildContext context) => Container(height: 1, color: MpTheme.of(context).c.stroke,
    margin: const EdgeInsets.symmetric(vertical: MpSpace.s2));

  Widget _field(BuildContext context, String label, Widget child, {bool wide = false}) {
    final t = MpTheme.of(context);
    return Padding(padding: const EdgeInsets.symmetric(vertical: MpSpace.s0), child:
      wide || t.textScale > 1.28 ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(label, style: t.label),
        const SizedBox(height: MpSpace.s0), child,
      ]) : Row(children: [
        SizedBox(width: 85, child: Text(label, style: t.label)),
        const SizedBox(width: MpSpace.s1),
        Expanded(child: child),
      ]));
  }

  Widget _section(BuildContext context, String label, List<Widget> children, {String? summary, String? tooltip}) {
    final t = MpTheme.of(context);
    final open = _panel == label;
    final button = _panelButtons.putIfAbsent(label, () => FocusNode(debugLabel: label));
    final trigger = MpDisclosureRow(label: label, flush: true, focusNode: button, summary: open ? null : summary, open: open, onPressed: () => setState(() {
      _panel = open ? null : label;
      if (!open && label == S.of(context).edSafe) { _safe = true; }
    }));
    return CallbackShortcuts(bindings: {
      if (open) const SingleActivator(LogicalKeyboardKey.escape): () {
        setState(() => _panel = null);
        if (_songMotion && _scroll.hasClients && (label == S.of(context).scrEntrance || label == S.of(context).songAnimation)) _scroll.jumpTo(0);
        button.requestFocus();
      },
    }, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (tooltip == null) trigger else MpTooltip(message: tooltip, child: trigger),
      MpReveal(visible: open, keepInView: true, child: Container(
        margin: const EdgeInsets.only(top: MpSpace.s1, bottom: MpSpace.s2),
        padding: const EdgeInsets.all(MpSpace.s2),
        decoration: BoxDecoration(
          color: t.c.bgPanel,
          borderRadius: BorderRadius.circular(MpRadius.control),
          border: Border.all(color: t.c.strokeSubtle),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      )),
    ]));
  }

  Widget _verseCount(BuildContext context, VersePages verse, List<int> cuts, int at, int count) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    if (widget.editor.breaksLocked) return Text(s.layoutCurrent, style: t.caption.copyWith(color: t.c.warn));
    Widget portion(int i) {
      final page = at + i;
      final chosen = _page == page;
      final text = verse.portion(i == 0 ? 0 : cuts[i - 1], cuts.elementAtOrNull(i));
      return Pressable(semanticLabel: '${s.edSlideN(page + 1, count)}, $text', selected: chosen,
        onPressed: () => _go(page), builder: (context, st) => FocusRing(show: st.focused,
          child: AnimatedContainer(
            duration: st.pressed ? Duration.zero : t.dur(MpMotion.durPress), curve: MpMotion.easeOut,
            key: chosen ? _activePortion : null,
            padding: const EdgeInsets.all(MpSpace.s2),
            decoration: BoxDecoration(
              color: st.pressed ? t.c.bgControlPress : chosen ? t.c.select : st.hovered ? t.rowHover : t.c.bgPanel,
              borderRadius: BorderRadius.circular(MpRadius.control),
              border: Border.all(color: chosen ? t.c.selectStroke : t.c.strokeSubtle),
            ),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              ExcludeSemantics(child: Container(
                alignment: Alignment.center, constraints: BoxConstraints(minWidth: t.height(22)),
                height: t.height(22), padding: const EdgeInsets.symmetric(horizontal: MpSpace.s0),
                decoration: BoxDecoration(color: chosen ? t.c.text1 : t.c.bgControl,
                  borderRadius: BorderRadius.circular(MpRadius.control)),
                child: Text('${page + 1}', style: t.label.copyWith(color: chosen ? t.c.bgBase : t.c.text2)),
              )),
              const SizedBox(width: MpSpace.s2),
              Expanded(child: Text(text, style: t.body)),
            ]),
          )));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      MpTooltip(message: s.layoutReference, child: Row(children: [
        MpIcon(MpIcons.book, size: 16, color: t.c.text3),
        const SizedBox(width: MpSpace.s1),
        Expanded(child: Text(verse.reference, style: t.label)),
      ])),
      const SizedBox(height: MpSpace.s1),
      Text(s.layoutBreakHint, style: t.caption.copyWith(color: t.c.text2)),
      const SizedBox(height: MpSpace.s2),
      for (var i = 0; i <= cuts.length; i++) ...[
        portion(i),
        if (i < cuts.length) _boundary(s, verse, cuts, i, at),
      ],
    ]);
  }

  Widget _boundary(S s, VersePages verse, List<int> cuts, int i, int at) {
    final previous = i == 0 ? 0 : cuts[i - 1];
    final next = cuts.elementAtOrNull(i + 1) ?? verse.text.runes.length;
    final choices = verse.boundaries.where((b) => b > previous && b < next).toList();
    final less = choices.where((b) => b < cuts[i]).lastOrNull;
    final more = choices.where((b) => b > cuts[i]).firstOrNull;
    void change(int target, int page) {
      if (target != cuts[i]) _paginate(verse, List<int>.of(cuts)..[i] = target, at, page: page);
    }
    // Show the words after each possible boundary. A repeated word needs
    // its context, and scripts without spaces must keep their punctuation.
    String phrase(int position) {
      final end = choices.elementAtOrNull(position + 5);
      return verse.portion(choices[position], end ?? next) + (end == null ? '' : '…');
    }
    Widget move(int? target, bool up) {
      final label = up ? s.layoutMoreHere : s.layoutLessHere;
      final word = target == null ? null : up ? verse.portion(cuts[i], target) : verse.portion(target, cuts[i]);
      final page = up ? i : i + 1;
      final hint = word == null ? label : s.layoutMoveText(word, at + page + 1);
      return MpButton(icon: up ? MpIcons.arrowUp : MpIcons.arrowDown,
        kind: ButtonKind.quiet, tooltip: hint, semanticLabel: hint,
        onPressed: target == null || locked ? null : () => change(target, page));
    }
    final label = s.layoutFirstWords(at + i + 2);
    final first = verse.portion(cuts[i], more ?? next);
    return Padding(padding: const EdgeInsets.symmetric(vertical: MpSpace.s1),
      child: Row(children: [
        move(more, true),
        const SizedBox(width: MpSpace.s1),
        Expanded(child: ChoiceMenu<int>(
          label: label, selected: cuts[i], selectedLabel: '$label · $first',
          searchHint: s.layoutSearchWord,
          values: [for (final (j, start) in choices.indexed) (start, phrase(j))],
          onSelect: locked || choices.length < 2 ? null : (target) => change(target, i + 1),
        )),
        const SizedBox(width: MpSpace.s1),
        move(less, false),
      ]));
  }

  List<Widget> _textFields(BuildContext context, TextBox b, void Function(void Function(TextBox)) set,
      Rect rect, ValueChanged<Rect> position, {ValueChanged<String>? type, bool movable = true,
      required Size? layoutSize, String shown = '',
      LyricStyle? role, bool scaledLyrics = false, void Function(void Function(TextBox))? setRole}) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final items = <Widget>[];
    final font = role == null ? b : TextBox(font: role.font, size: role.size, color: role.color,
        bold: role.bold, italic: role.italic, allCaps: role.allCaps);
    final changeFont = setRole ?? set;
    final face = fontFamily(font.font);
    final bold = font.bold || face.bold;
    final italic = font.italic || face.italic;
    TextBox normalize(TextBox x) {
      if (face.bold || face.italic) x.font = face.family;
      return x..bold = bold..italic = italic;
    }
    final usage = setup.usage.value?.fonts ?? const <FontInfo>[];
    // Common fonts until the booth lists its own.
    final fonts = usage.isNotEmpty ? usage
        : [for (final f in ['Arial', 'Georgia', 'Noto Sans', 'Segoe UI', 'Verdana']) FontInfo(name: f, installed: true)];
    final align = [
        (pb.Align.ALIGN_LEFT, MpIcons.alignLeft, s.edAlL), (pb.Align.ALIGN_CENTER, MpIcons.alignCentre, s.edAlC),
        (pb.Align.ALIGN_RIGHT, MpIcons.alignRight, s.edAlR),
      ];
      final vertical = [
        (VAlign.V_ALIGN_TOP, MpIcons.alignTop, s.edAlT), (VAlign.V_ALIGN_MIDDLE, MpIcons.alignMiddle, s.edAlM),
        (VAlign.V_ALIGN_BOTTOM, MpIcons.alignBottom, s.edAlB),
      ];
      if (type != null) {
        items.add(_field(context, s.presetFixedText, EditorTextArea(
          key: ValueKey((_screen, _selected)), text: b.text, name: s.presetFixedText,
          height: t.height(82), onChanged: locked ? null : type,
        ), wide: true));
      }
      items.addAll([
        const SizedBox(height: MpSpace.s1),
        _field(context, s.edFont, FontPicker(
          core: setup.core, fonts: fonts, sample: shown.trim().isEmpty ? b.text : shown, bold: bold, italic: italic, caps: font.allCaps,
          selected: font.font.isEmpty ? 'Noto Sans' : font.font,
          previewLabel: s.layoutPreviewFont,
          onPreview: locked ? null : (v) => _tryFont(v == null || v == font.font ? null : (
            family: v, bold: bold, italic: italic, translation: role == null ? null : _translation,
            screen: _screen, layer: _selected,
          )),
          onSelect: locked ? null : (v) => changeFont((x) => x
            ..font = v..italic = italic..bold = bold),
        )),
        _field(context, s.edSize, Wrap(spacing: MpSpace.s0, runSpacing: MpSpace.s0, crossAxisAlignment: WrapCrossAlignment.center, children: [
          NumberField(key: ValueKey((_screen, _multi, _translation)), name: s.edSize, value: font.size > 0 ? font.size : 50, min: 6, max: 800, width: math.max(68, 56 * t.textScale),
            onCommit: locked ? null : (n) => changeFont((x) => x.size = n)),
          MpButton(label: 'B', strong: true, tooltip: s.boldTip, semanticLabel: s.layoutWeight, selected: bold,
            onPressed: locked ? null : () => changeFont((x) => normalize(x)..bold = !bold)),
          MpButton(label: 'I', italic: true, tooltip: s.italicTip, semanticLabel: s.layoutItalic, selected: italic,
            onPressed: locked ? null : () => changeFont((x) => normalize(x)..italic = !italic)),
          MpButton(label: 'AA', tooltip: s.capsTip, semanticLabel: s.edCaps, selected: font.allCaps,
            onPressed: locked ? null : () => changeFont((x) => x.allCaps = !font.allCaps)),
        ])),
        if (scaledLyrics) Padding(padding: const EdgeInsets.only(bottom: MpSpace.s1),
          child: Text(s.lyricFitBox, style: t.caption.copyWith(color: t.c.text2))),
        _field(context, s.edAlign, Wrap(spacing: MpSpace.s0, runSpacing: MpSpace.s0, children: [
          for (final (alignment, icon, label) in align)
            MpButton(icon: icon, tooltip: label, selected: b.align == alignment,
              onPressed: locked ? null : () => set((x) => x.align = alignment)),
        ])),
        OutputColourWell(header: (well) => _field(context, s.edColour, well), color: font.color, opacity: true, onChanged: locked ? null :
            (color) => changeFont((x) => x.color..clear()..addAll(color))),
        _line(context),
        _section(context, s.layoutPosition, [
          OutputBoxFields(canvas: _canvas, rect: rect, layoutSize: layoutSize, alignment: textAlignment(b),
            onChanged: locked || !movable ? null : position),
          _field(context, s.edValign, Wrap(spacing: MpSpace.s0, children: [
            for (final (alignment, icon, label) in vertical)
              MpButton(icon: icon, tooltip: label, selected: b.valign == alignment,
                onPressed: locked ? null : () => set((x) => x.valign = alignment)),
          ])),
          if (role == null) _field(context, s.edFit, ChoiceMenu<TextScale>(
            label: s.edFit, selected: b.scale, values: [
              (TextScale.TEXT_SCALE_SHRINK_TO_FIT, s.edFitShrink),
              (TextScale.TEXT_SCALE_GROW_AND_SHRINK, s.edFitGrow),
              (TextScale.TEXT_SCALE_FIXED, s.edFitFixed),
            ], onSelect: locked ? null : (v) => set((x) => x.scale = v),
          )),
        ], summary: '${rect.width.round()} × ${rect.height.round()}'),
        _section(context, s.layoutEffects, [
          _field(context, s.edOutline, NumberField(
            name: s.edOutline, value: b.stroke.width, min: 0, max: 50, unit: 'px',
            onCommit: locked ? null : (v) => set((x) {
              if (v == 0) { x.clearStroke(); } else {
                x.stroke = Stroke(width: v, color: b.stroke.color.isEmpty ? [0,0,0,1] : b.stroke.color);
              }
            }),
          )),
          MpReveal(visible: b.stroke.width > 0, child: OutputColourWell(color: b.stroke.color,
            onChanged: locked || b.stroke.width <= 0 ? null : (v) => set((x) => x.stroke.color..clear()..addAll(v)))),
          MpSwitch(label: s.outputShadow, value: b.hasShadow(), onChanged: locked ? null : (v) => set((x) {
            if (v) {
              x.shadow = pb.Shadow(color: const [0,0,0,.8], offset: const [3,4], blur: 7);
            } else {
              x.clearShadow();
            }
          })),
          MpReveal(visible: b.hasShadow(), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            OutputColourWell(color: b.shadow.color, opacity: true,
              onChanged: locked || !b.hasShadow() ? null : (v) => set((x) => x.shadow.color..clear()..addAll(v))),
            _field(context, s.outputShadowBlur, NumberField(name: s.outputShadowBlur, value: b.shadow.blur,
              min: 0, max: 100, unit: 'px', onCommit: locked || !b.hasShadow() ? null : (v) => set((x) => x.shadow.blur = v))),
            for (final (i,name) in [s.outputShadowX,s.outputShadowY].indexed)
              _field(context, name, NumberField(name: name, value: b.shadow.offset.elementAtOrNull(i) ?? 0,
                min: -300, max: 300, unit: 'px', onCommit: locked || !b.hasShadow() ? null : (v) => set((x) {
                  while (x.shadow.offset.length < 2) { x.shadow.offset.add(0); }
                  x.shadow.offset[i] = v;
                }))),
          ])),
        ]),
      ]);
    return items;
  }

  List<Widget> _details(BuildContext context, ScreenInfo screen, ScreenLookInfo row, Slide source, int sel, bool picture, bool? multi, Slide sample) {
    final s = S.of(context);
    final id = screen.id;
    final els = source.elements;
    final e = sel >= 0 ? els[sel] : null;
    final b = e != null && e.hasText() ? e.text : null;
    final flags = picture && _artwork ? row.design.pictureLayers : row.design.layers;
    void edit(void Function(Element) change) => _edit(id, source, (els) => change(els[sel]));
    void set(void Function(TextBox) change) => edit((e) => change(e.text));
    void setLook(void Function(LookInfo) change) => d.editLook(widget.base, change);
    final l = widget.shown;
    final items = <Widget>[
      if (e != null) ..._designParts(context, source, sel),
      if (b != null && b.name == _fixedText && b.group.isNotEmpty) _textFieldChoice(context, b, set),
      if (e != null && e.hasShape()) ..._hugFields(context, e.shape, (change) => edit((x) => change(x.shape))),
    ];
    if (b != null) {
      final lyric = multi != null && !picture && b.name != _fixedText;
      if (lyric) {
        items.add(_field(context, s.lyricFormat, Segmented<bool>(
          values: [(false, s.lyricSingle), (true, s.lyricMulti)], selected: multi,
          onSelect: (v) => setState(() { _multi = v; _panel = null; }))));
      }
      final editingRole = lyric && multi;
      final translation = _translation;
      if (editingRole) {
        items.add(_field(context, s.edText, Segmented<bool>(
          values: [(false, s.lyricLead), (true, s.lyricTranslate)], selected: _translation,
          onSelect: (v) => setState(() { _multi = true; _translation = v; }))));
        if (setup.core.protocolMinor >= 77) {
          items.add(_field(context, s.lyricTranslationPlace, Segmented<bool>(
            values: [(true, s.lyricAbove), (false, s.lyricBelow)], selected: row.design.translationAbove,
            onSelect: locked ? null : (v) => _change(id, (r) {
              _makeTemplate(r, id, source);
              r.ensureDesign().translationAbove = v;
            }))));
        }
      }
      final rect = _layerRect(e!);
      final versions = sample.lyricLanguages.translations;
      final scaled = editingRole && versions.isNotEmpty && rect.height > 0 &&
          lyricBlockHeight(lyricStyleFor(row.design, false), lyricStyleFor(row.design, true),
              versions.length, versions.first.text.trim().split('\n').length) > rect.height;
      final main = mainText(sample.elements);
      items.addAll(_textFields(context, b, set, rect, (r) => _position(id, source, sel, r),
          shown: main < 0 ? '' : sample.elements[main].text.text,
          role: editingRole ? lyricStyleFor(row.design, translation) : null, scaledLyrics: scaled,
          setRole: !editingRole ? null : (apply) => _change(id, (r) {
            // A number field can commit on the same pointer event as the next
            // control. Patch the current draft, never the last painted value.
            _makeTemplate(r, id, source);
            final latest = lyricStyleFor(r.design, translation);
            final value = TextBox(font: latest.font, size: latest.size, color: latest.color,
                bold: latest.bold, italic: latest.italic, allCaps: latest.allCaps);
            apply(value);
            final style = LyricStyle(font: value.font, size: value.size, color: value.color,
                bold: value.bold, italic: value.italic, allCaps: value.allCaps);
            if (translation) {
              r.ensureDesign().lyricTranslation = style;
            } else {
              r.ensureDesign().lyricMain = style;
            }
          }),
          layoutSize: _layoutUnits(screen, source.size),
          type: !picture && b.name != _fixedText ? null : (value) => _edit(id, source, (x) => x[sel].text.text = value,
            merge: 'text:$id:$sel'), movable: !flags.locked.contains(sel)));
      if (b.name == _fixedText && b.group.isEmpty) items.add(_textFieldChoice(context, b, set));
    } else if (e != null) {
      items.addAll([
        const SizedBox(height: MpSpace.s2),
        if (e.hasImage())
          ..._pictureProperties(context, e.image, (v) => edit((x) => x.image.opacity = v))
        else if (e.hasShape())
          ..._shapeFields(context, e.shape, (change) => edit((x) => change(x.shape)), _layerRect(e),
            flags.locked.contains(sel) || e.shape.style.hasHug() ? null : (r) => _position(id, source, sel, r), _layoutUnits(screen, source.size)),
        if (!e.hasShape())
          _field(context, s.layoutPosition, OutputBoxFields(canvas: _canvas, rect: _layerRect(e), layoutSize: _layoutUnits(screen, source.size),
            keepRatio: e.hasImage() && _imageRatio,
            onChanged: locked || flags.locked.contains(sel) ? null : (r) => _position(id, source, sel, r)), wide: true),
      ]);
    }
    final sourceName = b?.name ?? '';
    if (b != null && !picture) {
      items.add(_section(context, s.presetTextSource, [
        if (multi != true && els.where((item) => item.hasText()).length > 1)
          MpButton(tooltip: s.fontForAllTip, label: s.layoutFontForAll, wrapLabel: true, kind: ButtonKind.quiet,
            onPressed: locked ? null : () => _edit(id, source, (layers) {
              for (final layer in layers.where((x) => x.hasText())) { layer.text.font = b.font; }
            })),
        ChoiceMenu<String>(
          label: s.presetTextSource, values: [('', s.presetSlideText), ('Scripture verse', s.presetVerse),
            ('Scripture reference', s.presetReference), (_fixedText, s.presetFixedText)],
          selected: {'Scripture verse', 'Scripture reference', _fixedText}.contains(sourceName) ? sourceName : '',
          onSelect: locked ? null : (v) => set((x) {
            x.name = v;
            if (v == _fixedText && x.text.isEmpty) x.text = s.edNewText;
          }),
        ),
        if (row.hasTemplate())
          MpButton(tooltip: s.originalBoxesTip, label: s.layoutReset, wrapLabel: true, kind: ButtonKind.quiet, onPressed: locked ? null : () {
            _change(id, (r) { r..clearTemplate()..clearBand()..themed = false; if (r.hasDesign()) r.design..clearLayers()..clearLyricMain()..clearLyricTranslation(); });
            setState(() { _selected = -1; _panel = null; });
          }),
      ]));
      if (row.foreground && sel == mainText(els)) {
        final none = row.band.kind == BandKind.BAND_KIND_NONE;
        items.addAll([
          const SizedBox(height: MpSpace.s1),
          MpButton(label: none ? s.textBackgroundAdd : s.textBackgroundEdit,
            tooltip: none ? s.textBackgroundAddTip : s.textBackgroundEditTip,
            icon: MpIcons.layers, kind: ButtonKind.quiet, wrapLabel: true, expand: true,
            onPressed: none ? locked ? null : () => _addBand(id, source) : () => _inspect(_textBackground)),
        ]);
      }
    }
    if (!_enhanced) {
      items.addAll([
      _section(context, s.layoutLayers, [
        for (final (k, get) in layerFields)
          Padding(padding: const EdgeInsets.only(bottom: MpSpace.s1), child: MpSwitch(
            label: layerName(s, k), value: get(row), onChanged: locked ? null : (v) => _change(id, (x) => setLayer(x,k,v)))),
      ]),
      _section(context, card ? s.layoutAppearance : s.layoutOptions, [
        _field(context, s.outputContrast, ChoiceMenu<TextBackdrop>(
          label: s.outputContrast, values: [(TextBackdrop.TEXT_BACKDROP_SLIDE, s.scrBackdropSlide), (TextBackdrop.TEXT_BACKDROP_SOFTEN, s.scrBackdropSoften)],
          selected: l.textBackdrop, onSelect: locked ? null : (v) => setLook((x) => x.textBackdrop = v),
        ), wide: true),
        _field(context, s.scrEntrance, EntranceField(
          grouped: false, look: l, sample: '',
          onChanged: locked ? null : setLook,
        ), wide: true),
        defaultBackgroundField(s, setup, l.background, locked ? null : (v) => setLook((x) => x.background = v)),
      ]),
    ]);
    }
    return items;
  }

  List<Widget> _pictureProperties(BuildContext context, pb.Image image, ValueChanged<double> opacity) {
    final t = MpTheme.of(context), s = S.of(context);
    return [
      const SizedBox(height: MpSpace.s2),
      Row(children: [
        SizedBox(width: 70, height: 50, child: Stack(fit:StackFit.expand, children: [
          const Checker(),
          MediaPreview(core: setup.core, path: image.path, label: s.edPicture, fill: false, composite: true),
        ])),
        const SizedBox(width: MpSpace.s2),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(image.path.split(RegExp(r'[\\/]')).last, style: t.body, maxLines: 2, overflow: TextOverflow.ellipsis),
          const SizedBox(height: MpSpace.s0),
          MpButton(tooltip: s.replaceTip, label: s.edReplace, kind: ButtonKind.quiet, onPressed: locked ? null : () => _openAssets(_AssetUse.replace)),
        ])),
      ]),
      _field(context, s.edOpacity, NumberField(
        name: s.edOpacity, value: 100 * (image.hasOpacity() ? image.opacity : 1.0), min: 0, max: 100, unit: '%',
        onCommit: locked ? null : (v) => opacity(v/100))),
      MpSwitch(label: s.layoutKeepRatio, value: _imageRatio, onChanged: locked ? null : (value) => setState(() => _imageRatio = value)),
    ];
  }

  void _openAssets(_AssetUse use) {
    if (locked && use != _AssetUse.example) return;
    if (_assets == null && use != _AssetUse.design) unawaited(_loadShelf());
    setState(() { _browse = use; _breaks = false; });
    if (use == _AssetUse.design) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _browse == use && _galleryBack.context != null) _galleryBack.requestFocus();
      });
    }
  }

  void _closeAssets() {
    final fromAdd = _browse == _AssetUse.design || _browse == _AssetUse.add;
    setState(() => _browse = null);
    // A compact window recreates the Add button when the gallery closes.
    if (fromAdd) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _browse == null && _addButton?.context != null) _addButton!.requestFocus();
      });
    }
  }

  Iterable<Rect> _stageRects(StageLayoutInfo base) sync* {
    final layout = _stageFor(d.stage(base.id)!,_stageId);
    for (final (i,e) in layout.elements.indexed) {
      if (!layout.layers.hidden.contains(i)) yield rectOf(e.rect);
    }
  }

  Iterable<Rect> _rects(String id, Slide source) sync* {
    final design = widget.shown.screens.where((x) => x.screenId == id).firstOrNull?.design;
    final flags = _isArtwork(source) ? design?.pictureLayers : design?.layers;
    for (final (i,e) in source.elements.indexed) {
      if (!identical(e,_pictureAnchor) && flags?.hidden.contains(i) != true) yield _layerRect(e);
    }
  }

  /// Start new labels below the main copy and logos in an unoccupied corner.
  /// Compare overlap on the actual screen, including the current stage layout.
  Rect _vacant(Size surface, Size preferred, Iterable<Rect> objects, {bool corner = false, bool timer = false, String? id}) {
    final safe = safeFrame(surface, _forScreen(id));
    final size = preferred * math.min(1.0, math.min(safe.width / preferred.width, safe.height / preferred.height));
    final occupied = objects.where((r) => r.isFinite && !r.isEmpty).toList();
    Rect? best;
    double score = double.infinity;
    for (final place in [
      if (!corner) Alignment.bottomCenter, Alignment.topRight, Alignment.topLeft,
      Alignment.bottomRight, Alignment.bottomLeft, Alignment.topCenter, Alignment.centerRight,
      Alignment.centerLeft, Alignment.center, if (corner) Alignment.bottomCenter,
    ]) {
      final rect = place.inscribe(size, safe);
      double covered = 0;
      for (final other in occupied) {
        final shared = other.intersect(rect);
        if (!shared.isEmpty) covered += shared.width*shared.height / math.min(size.width*size.height,other.width*other.height);
      }
      if (covered == 0) return rect;
      if (covered < score) { best = rect; score = covered; }
    }
    // The nine standard anchors can all intersect content while room remains
    // between two lines, in particular between the main text and stage notes.
    return _freeStrip(safe, size, occupied, timer: timer) ?? best ?? Alignment.center.inscribe(size,safe);
  }

  Rect _newArt(Size surface, MediaPoster? poster, Iterable<Rect> objects, {String? id}) {
    final ratio = poster == null || poster.height <= 0 || poster.width <= 0 ? 16/9 : poster.width/poster.height;
    final w = math.min(surface.width*.21, surface.height*.19 * ratio);
    return _vacant(surface,Size(w,w/ratio),objects,corner:true,id:id);
  }

  void _stageArt(StageLayoutInfo stage, {String? path, MediaPoster? poster}) {
    final size = stage.size.length == 2 ? Size(stage.size[0],stage.size[1]) : audience;
    final r = path == null ? _vacant(size,Size(size.width*.64,size.height*.16),_stageRects(stage)) :
        _newArt(size,poster,_stageRects(stage));
    final rect = listOf(r);
    final layer = path == null ? Element(shape: Shape(rect: rect, color: [0.1,0.2,0.4,.9]))
        : Element(image: pb.Image(rect: rect, path: path, opacity: 1));
    _stageEdit(stage, (x) {
      final firstText = layer.hasShape() ? x.elements.indexWhere((e) => e.element.hasText() || e.link.hasSlideText()) : -1;
      final at = firstText < 0 ? x.elements.length : firstText;
      if (firstText >= 0 && x.hasLayers()) _moveFlags(x.layers, x.elements.length, at);
      x.elements.insert(at, StageElementInfo(rect: rect, element:layer, link: StageLink(none: Empty())));
      _inspect(at);
    });
  }

  Future<void> _chooseArt(String id, Slide source, StageLayoutInfo? stage, String path, _AssetUse use, int sel) async {
    if (use == _AssetUse.background) {
      if (_songMotion && setup.core.protocolMinor >= 81) {
        _setBackground(id, path);
      } else {
        _change(id,(r) {
          r.background = true;
          r.ensureDesign()..backgroundColor.clear()..backgroundPath = path;
        });
      }
      _closeAssets();
      return;
    }
    final poster = await loadPoster(setup.core, path);
    if (!mounted || _browse != use || _screen != id || locked && use != _AssetUse.example) return;
    if (use == _AssetUse.example) {
      final asset = _assets?.where((a) => a.path == path).firstOrNull;
      final media = MediaItem(path:path,name:asset?.name ?? path.split(RegExp(r'[\\/]')).last);
      _pickSample('typical',(key:'file', title:media.name, slides:[mediaSlide(media)],
        media:media, background:'', segment:null, upcoming:null));
      setState(() => _poster = poster);
      return;
    }
    if (stage != null) {
      if (use == _AssetUse.replace) {
        _stageEdit(stage, (x) {
          if (sel >= 0 && sel < x.elements.length && x.elements[sel].element.hasImage()) x.elements[sel].element.image.path = path;
        });
        _closeAssets();
      } else {
        _stageArt(stage,path:path,poster:poster);
      }
    } else if (use == _AssetUse.replace) {
      _edit(id,source,(x) {
        if (sel >= 0 && sel < x.length && x[sel].hasImage()) x[sel].image.path = path;
      });
      _closeAssets();
    } else {
      final size = source.size.length == 2 ? Size(source.size[0],source.size[1]) : audience;
      final rect = listOf(_newArt(size,poster,_rects(id,source),id:id));
      _insert(id,source,Element(image: pb.Image(rect: rect,path: path,opacity: 1)));
    }
  }

  void _add(String id, Slide source, String kind, S s) {
    final size = source.size.length == 2 ? Size(source.size[0],source.size[1]) : audience;
    final target = _selected < 0 ? null : source.elements.elementAtOrNull(_selected);
    final rect = listOf(kind == 'shape' && target != null && target.hasText()
        ? _layerRect(target) : _vacant(size,Size(size.width*.64,size.height*.16),_rects(id,source),id:id));
    final layer = kind == 'shape' ? Element(shape: Shape(rect: rect, color: [0.1,0.2,0.4,.9]))
        : Element(text: TextBox(name: kind == 'fixed' ? _fixedText : '', font: 'Noto Sans', size: (size.height*.055).roundToDouble(),
          align:pb.Align.ALIGN_CENTER, valign:VAlign.V_ALIGN_MIDDLE,
          rect: rect, color: [1,1,1,1], text: kind == 'fixed' ? s.edNewText : ''));
    _insert(id,source,layer);
  }

  void _insert(String id, Slide source, Element layer) {
    // A colour block behind text must not obscure the verse, its reference
    // or a lyric. Preserve the order and state of every existing layer.
    final firstText = layer.hasShape() ? source.elements.indexWhere((e) => e.hasText()) : -1;
    final at = firstText < 0 ? source.elements.length : firstText;
    _edit(id, source, (els) {
      els.insert(at, layer);
      _inspect(at);
    }, moved: firstText < 0 ? null : source.elements.length, to: at);
  }
}
