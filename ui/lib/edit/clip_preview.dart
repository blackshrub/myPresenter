part of 'media_playback.dart';

/// Inspect the source before adding it to a card. The overlay belongs to the
/// selected asset so a library change also closes its transport.
class LibraryPreviewButton extends StatefulWidget {
  const LibraryPreviewButton({super.key, required this.core, required this.asset, required this.poster,
    required this.compact});
  final Core core;
  final MediaAsset asset;
  final MediaPoster poster;
  final bool compact;

  @override
  State<LibraryPreviewButton> createState() => LibraryPreviewButtonState();
}

class LibraryPreviewButtonState extends State<LibraryPreviewButton> {
  final _portal = OverlayPortalController();
  final _button = FocusNode();

  @override
  void dispose() {
    _button.dispose();
    super.dispose();
  }

  void open() => _portal.show();

  void _close() {
    _portal.hide();
    _button.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final motion = widget.asset.video && mediaDuration(widget.poster) != null && _mayPreview(widget.core);
    final label = motion ? s.libraryMotionPreview : s.liveEnlarge;
    return OverlayPortal(
      controller: _portal,
      overlayChildBuilder: (_) => _LibraryReview(
        key: ValueKey(widget.asset.path), core: widget.core, asset: widget.asset, poster: widget.poster, close: _close),
      child: MpButton(
        focusNode: _button, icon: motion ? MpIcons.play : MpIcons.enlarge,
        label: widget.compact ? null : label, tooltip: motion ? s.clipMotionTip : s.clipEnlargeTip,
        semanticLabel: label, kind: ButtonKind.quiet, onPressed: open,
      ),
    );
  }
}

bool _mayPreview(Core core) => (!kIsWeb || core.protocolMinor >= 34) && !(core is CoreClient && core.readOnly);

class _LibraryReview extends StatefulWidget {
  const _LibraryReview({super.key, required this.core, required this.asset, required this.poster, required this.close});
  final Core core;
  final MediaAsset asset;
  final MediaPoster poster;
  final VoidCallback close;

  @override
  State<_LibraryReview> createState() => _LibraryReviewState();
}

class _LibraryReviewState extends State<_LibraryReview> {
  final _scope = FocusScopeNode(traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop);
  final _timeline = FocusNode();
  late final _review = _ClipPreview(widget.core, widget.asset.path);
  late final _length = widget.asset.video ? mediaDuration(widget.poster) : null;

  @override
  void initState() {
    super.initState();
    if (_length case final length?) unawaited(_review.play(0, length));
  }

  @override
  void dispose() {
    _timeline.dispose();
    _scope.dispose();
    _review.dispose();
    super.dispose();
  }

  void _toggle() {
    _timeline.requestFocus();
    if (_review.playing) return _review.pause();
    final end = _length!;
    unawaited(_review.play(_review.position < end ? _review.position : 0, end));
  }

  void _seek(int ms) {
    _timeline.requestFocus();
    _review.seek(ms, scrub: true, end: ms == _length);
  }

  Widget _picture(String title, bool alpha, MpTheme t, S s) {
    final frame = _review.image;
    return ClipRRect(
      borderRadius: BorderRadius.circular(MpRadius.control),
      child: ColoredBox(color: t.c.bgMat, child: Stack(fit: StackFit.expand, children: [
        if (alpha) const Checker(),
        if (frame != null)
          _review.picture(frame)
        else
          MediaPreview(core: widget.core, path: widget.asset.path, label: title, fill: false,
            at: _review.still, composite: alpha, debounce: true,
            initial: _review.still == 0 && !alpha ? widget.poster : null),
        if (_review.buffering)
          Center(child: ColoredBox(color: t.c.bgPanel, child: Padding(
            padding: const EdgeInsets.all(MpSpace.s1), child: Text(s.libraryLoading, style: t.label)))),
      ])),
    );
  }

  Widget _controls(int length, MpTheme t, S s) {
    final total = _time(length, s);
    // Reserve the full clock width, including milliseconds. The same pixel
    // must always seek to the same moment, even at a whole second.
    final clock = t.caption.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    return Row(children: [
      MpButton(icon: _review.playing ? MpIcons.pause : MpIcons.play, large: true,
        tooltip: _review.playing ? s.pause : _review.atEnd ? s.clipReplay : s.play,
        onPressed: _review.connected ? _toggle : null),
      Expanded(child: _RangeTrack(start: 0, end: length, duration: length, position: _review.position,
        focus: _timeline, onPlay: _toggle, onSeek: _seek)),
      const SizedBox(width: MpSpace.s1),
      Stack(alignment: Alignment.centerRight, children: [
        Opacity(opacity: 0, child: Text('${clipTime(length)}.000 / $total', style: clock)),
        Text('${_time(_review.position, s)} / $total', style: clock),
      ]),
    ]);
  }

  Widget _panel(BuildContext context, String title) {
    final t = MpTheme.of(context), s = S.of(context);
    final alpha = !widget.asset.video && RegExp(r'\.(png|webp|gif)$', caseSensitive: false).hasMatch(title);
    final details = fileDetails(widget.poster);
    final length = _length;
    final playable = length != null && _review.mayPlay;
    final info = [if (playable) s.clipPreviewSilent, if (details.isNotEmpty) details].join('  ·  ');
    return Container(
      constraints: const BoxConstraints(maxWidth: 934, maxHeight: 692),
      decoration: BoxDecoration(color: t.c.bgPanel, borderRadius: BorderRadius.circular(MpRadius.overlay),
        border: Border.all(color: t.c.strokeStrong), boxShadow: MpShadow.dialog),
      padding: const EdgeInsets.all(MpSpace.s2),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: t.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
            if (info.isNotEmpty) Text(info, style: t.caption.copyWith(color: t.c.text2),
              maxLines: 2, overflow: TextOverflow.ellipsis),
          ])),
          const SizedBox(width: MpSpace.s1),
          MpButton(icon: MpIcons.x, tooltip: s.closeTip, large: true, autofocus: !playable,
            kind: ButtonKind.ghost, onPressed: widget.close),
        ]),
        const SizedBox(height: MpSpace.s1),
        Expanded(child: _picture(title, alpha, t, s)),
        if (playable) ...[
          const SizedBox(height: MpSpace.s1),
          _controls(length, t, s),
          if (_review.failed) Semantics(liveRegion: true,
            child: Text(s.clipPreviewRetry, style: t.caption.copyWith(color: t.c.warn))),
        ],
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.asset.path.split(RegExp(r'[/\\]')).last;
    final title = name.isEmpty ? widget.asset.name : name;
    final panel = SafeArea(child: Padding(padding: const EdgeInsets.all(MpSpace.s3), child: Center(
      child: MpArrive(panel: true, child: ListenableBuilder(listenable: _review, builder: (context, _) => _panel(context, title))),
    )));
    return EditorWindow(child: CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): widget.close},
      child: FocusScope(node: _scope, autofocus: true,
        child: Semantics(scopesRoute: true, namesRoute: true, explicitChildNodes: true, label: title,
          child: Stack(fit: StackFit.expand, children: [
            GestureDetector(excludeFromSemantics: true, onTap: widget.close,
              child: const ColoredBox(color: Color(0x99000000))),
            panel,
          ]),
        ),
      ),
    ));
  }
}

/// Private, silent transport for the trim sheet and media library. No Live command, audio
/// output, video file URL or timer in the rundown participates in a preview.
class _ClipPreview extends ChangeNotifier with WidgetsBindingObserver {
  _ClipPreview(this.core, this.path) {
    WidgetsBinding.instance.addObserver(this);
    core.link.addListener(_connection);
  }

  final Core core;
  final String path;
  int _generation = 0;
  Timer? _timer;
  List<MemoryImage> _frames = const [];
  int _frame = 0;

  int position = 0;
  bool atEnd = false;
  bool playing = false;
  bool buffering = false;
  bool failed = false;
  bool fromHere = false;
  bool paused = false;
  bool finished = false;

  bool get mayPlay => _mayPreview(core);
  bool get connected => core.link.value == Link.ok || core.link.value == Link.slow;
  MemoryImage? get image => _frames.elementAtOrNull(_frame);
  // Reuse the monitor's browser canvas. A moving preview must not create
  // and evict a Skwasm texture for every JPEG on the raster worker.
  final _jpeg = ValueNotifier(Uint8List(0));

  Widget picture(MemoryImage frame, {bool fill = false}) {
    final still = Image(image: kIsWeb && playing ? _frames.first : frame,
      fit: fill ? BoxFit.cover : BoxFit.contain, gaplessPlayback: true, excludeFromSemantics: true);
    if (!kIsWeb) return still;
    // The browser detaches the canvas before Flutter paints the workspace
    // underneath. Keep a still behind it during handoff. While playing this
    // only changes once per second, and on pause it matches the exact frame.
    return Stack(fit: StackFit.expand, children: [still, BrowserPicture(jpeg: _jpeg)]);
  }

  void _publishFrame() {
    if (kIsWeb && image != null) _jpeg.value = image!.bytes;
    notifyListeners();
  }

  // The out point is exclusive. A still must never show the first cut frame.
  int get still => atEnd && position > 0 ? position - 1 : position;

  void _connection() {
    if (playing && (!connected || !mayPlay)) {
      pause();
    } else {
      notifyListeners();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && playing) pause();
  }

  void _release({bool hold = false}) {
    final keep = hold ? image : null;
    for (final frame in _frames) {
      if (frame == keep) continue;
      if (!kIsWeb || frame == _frames.first || frame == image) unawaited(frame.evict());
    }
    _frames = [?keep];
    _frame = 0;
  }

  void _cancel({bool hold = false}) {
    _generation++;
    _timer?.cancel();
    _timer = null;
    _done?.complete();
    _done = null;
    _release(hold: hold);
    playing = buffering = false;
  }

  void seek(int ms, {bool end = false, bool scrub = false}) {
    _cancel(hold: true);
    position = ms;
    atEnd = end;
    fromHere = scrub;
    paused = finished = failed = false;
    // Keep the same canvas after playback. Replacing it with MediaPreview
    // blanks the monitor until the booth returns the new still.
    if (image != null) {
      buffering = true;
      final token = _generation;
      _timer = Timer(const Duration(milliseconds: 160), () {
        _timer = null;
        unawaited(_stillAt(token, still));
      });
    }
    notifyListeners();
  }

  void pause() {
    if (!playing) return;
    final pending = buffering && image != null;
    _cancel(hold: true);
    paused = true;
    if (pending) {
      buffering = true;
      unawaited(_stillAt(_generation, still));
    }
    notifyListeners();
  }

  /// Keep at most the displayed second and one bounded response ahead.
  /// A slow decoder leaves the cursor on the last shown scene. A seek,
  /// close or range edit invalidates both requests, including late replies.
  Future<void> play(int start, int end) async {
    if (!mayPlay || !connected || start >= end) return;
    _cancel(hold: true);
    final token = _generation;
    position = start;
    playing = buffering = true;
    paused = finished = atEnd = failed = false;
    notifyListeners();
    Future<MediaPoster?> load(int ms) =>
        loadPoster(core, path, at: ms, end: math.min(ms + 1000, end), motion: true);
    var next = load(start);
    for (int first = start; first < end; first += 1000) {
      final result = await next;
      if (_generation != token) return;
      final frames = result?.motionFrames;
      if (frames == null || frames.isEmpty) {
        _cancel(hold: true);
        failed = true;
        notifyListeners();
        return;
      }
      _release();
      final until = math.min(first + 1000, end);
      var ready = until == end;
      if (!ready) next = load(until).then((value) { ready = true; return value; });
      _frames = [
        for (final data in frames) MemoryImage(data is Uint8List ? data : Uint8List.fromList(data)),
      ];
      position = first;
      buffering = false;
      _publishFrame();
      await _show(first, until);
      if (_generation != token) return;
      if (!ready) {
        buffering = true;
        notifyListeners();
      }
    }
    // Keep the last decoded frame visible while the exact out-frame loads.
    // Never replace it with a black rectangle when a slow booth is busy.
    _cancel(hold: true);
    position = end;
    finished = atEnd = true;
    fromHere = false;
    final last = _generation;
    notifyListeners();
    await _stillAt(last, still);
  }

  Future<void> _stillAt(int token, int ms) async {
    final data = (await loadPoster(core, path, at: ms))?.jpeg;
    if (_generation != token) return;
    buffering = false;
    if (data == null || data.isEmpty) {
      failed = true;
      notifyListeners();
      return;
    }
    _release();
    _frames = [MemoryImage(data is Uint8List ? data : Uint8List.fromList(data))];
    _publishFrame();
  }

  Completer<void>? _done;

  Future<void> _show(int first, int until) {
    final done = _done = Completer<void>();
    final span = until - first;
    // Timer.tick includes skipped ticks. Do not stretch the clip by a full
    // image interval each time the UI misses a frame.
    _timer = Timer.periodic(const Duration(milliseconds: 20), (timer) {
      final elapsed = timer.tick * 20;
      if (elapsed >= span) {
        timer.cancel();
        _timer = null;
        _done = null;
        done.complete();
        return;
      }
      final frame = elapsed * _frames.length ~/ span;
      if (frame == _frame) return;
      _frame = frame;
      position = first + span * frame ~/ _frames.length;
      _publishFrame();
    });
    return done.future;
  }

  @override
  void dispose() {
    core.link.removeListener(_connection);
    WidgetsBinding.instance.removeObserver(this);
    _cancel();
    _jpeg.dispose();
    super.dispose();
  }
}
