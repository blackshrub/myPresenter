part of 'look_editor.dart';

enum _AssetUse {
  add, replace, background, example, design;

  bool get withVideo => this == background || this == example;
  String label(S s) => switch(this) {
    add => s.outputChooseImage,
    replace => s.outputSelectToReplace,
    background => s.layoutScreenBackdrop,
    example => s.edSample,
    design => s.designsTitle,
  };
}

/// Inline replacement for the properties pane. A booth and a browser select
/// the same library assets. Only the local operator can bring in a new file.
class MediaAssetPicker extends StatefulWidget {
  const MediaAssetPicker({super.key, required this.core, required this.assets, required this.withVideo, required this.loadFailed,
    required this.choose, required this.cancel, required this.selected, required this.reload, required this.importFile});
  final Core core;
  final bool withVideo, loadFailed;
  final Future<String> Function(String) importFile;
  final String selected;
  final List<MediaAsset>? assets;
  final Future<void> Function(String)? choose;
  final VoidCallback cancel, reload;

  @override
  State<MediaAssetPicker> createState() => _MediaAssetPickerState();
}

class _MediaAssetPickerState extends State<MediaAssetPicker> {
  final _text = TextEditingController();
  final _search = FocusNode();
  String? _busy, _error;

  @override
  void initState() {
    super.initState();
    _text.addListener(_changed);
    _search.requestFocus();
  }

  void _changed() => setState(() {});

  void _escape() {
    if (_text.text.isEmpty) return widget.cancel();
    _text.clear();
    _search.requestFocus();
  }

  @override
  void dispose() {
    _search.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _pick(String path, {bool import = false}) async {
    if (_busy != null || widget.choose == null) return;
    setState(() { _busy = path; _error = null; });
    try {
      final data = import ? await widget.importFile(path) : path;
      if (!mounted) return;
      if (import) widget.reload();
      await widget.choose?.call(data);
    } on CoreError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context), t = MpTheme.of(context), c = t.c;
    final query = _text.text.trim().toLowerCase();
    final hint = widget.withVideo ? s.layoutArtSearch : s.outputFindImage;
    final shelf = <String,MediaAsset>{
      for (final asset in widget.assets ?? const <MediaAsset>[])
        if (widget.withVideo || !asset.video) asset.path: asset,
    }.values;
    final details = mediaDisambiguation(shelf);
    List<MediaAsset> matches(String phrase) => shelf.where((a) => matchesMedia(a, phrase, details[a.path])).toList();
    final data = matches(query);
    final inactive = _busy != null || widget.choose == null;
    return CallbackShortcuts(bindings: {const SingleActivator(LogicalKeyboardKey.escape): _escape},
      child: Padding(padding: const EdgeInsets.all(MpSpace.s2),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: MpTextField(name: hint, hint: hint, controller: _text, focusNode: _search,
              onEscape: _escape, onSubmitted: (value) {
                // An IME can commit a term and submit it before the next frame.
                final choices = matches(value.trim().toLowerCase());
                if (!inactive && choices.length == 1 && !choices.single.missing) {
                  _pick(choices.single.path);
                } else {
                  _search.requestFocus();
                }
              })),
            if (_text.text.isNotEmpty) ...[
              const SizedBox(width: MpSpace.s1),
              MpTextField.clearButton(_text, _search, tooltip: s.clearSearchTip),
            ],
            if (!widget.loadFailed || data.isNotEmpty) ...[
              const SizedBox(width: MpSpace.s1),
              MpButton(icon: MpIcons.reset, tooltip: s.reloadMediaTip, kind: ButtonKind.ghost,
                onPressed: inactive ? null : widget.reload),
            ],
          ]),
          const SizedBox(height: MpSpace.s2),
          if (_error ?? (widget.loadFailed && data.isNotEmpty ? s.mediaLoadFailed : null) case final note?)
            Semantics(liveRegion: true, child: Text(note, style: t.caption.copyWith(color: c.warn))),
          if (data.isEmpty)
            Expanded(child: Center(child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
              Semantics(liveRegion: true, child: Text(widget.loadFailed ? s.mediaLoadFailed : widget.assets == null ? s.libraryLoading
                  : query.isEmpty && kIsWeb ? s.libraryMediaAtBooth
                  : widget.withVideo ? s.libraryNoMedia : query.isEmpty ? s.outputEmptyImage : s.outputNoImageMatch,
                  style: t.body, textAlign: TextAlign.center)),
              if (widget.loadFailed) ...[
                const SizedBox(height: MpSpace.s2),
                MpButton(tooltip: s.reloadMediaTip, label: s.reloadMedia, icon: MpIcons.reset, wrapLabel: true,
                  onPressed: inactive ? null : widget.reload),
              ],
            ]))))
          else Expanded(child: LayoutBuilder(builder: (context, bounds) {
            final cols = (bounds.maxWidth / (122 * t.textScale)).floor().clamp(1, 4);
            final extent = (bounds.maxWidth-MpSpace.s1*(cols-1))/cols;
            final h = math.min(130.0,extent*.56);
            return GridView.builder(
              primary: false, key: ValueKey(query), itemCount: data.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: cols,
                mainAxisSpacing: MpSpace.s1, crossAxisSpacing: MpSpace.s1, mainAxisExtent: h+24+36*t.textScale),
              itemBuilder: (context, i) {
                final a = data[i];
                final selected = widget.selected == a.path;
                final name = a.missing ? s.segMissingFile(a.name) : a.name;
                final detail = details[a.path] ?? a.collection;
                final label = [name, if (detail.isNotEmpty) detail].join(' · ');
                return MpTooltip(message: label, excludeFromSemantics: true, child: Pressable(
                  onPressed: inactive || a.missing ? null : () => _pick(a.path), semanticLabel: label, selected: selected,
                  builder: (context, st) => ExcludeSemantics(child: FocusRing(show: st.focused, child: Container(
                    padding: const EdgeInsets.all(MpSpace.s0),
                    decoration: BoxDecoration(
                      color: selected ? c.select : st.hovered ? c.bgControlHover : c.bgControl,
                      borderRadius: BorderRadius.circular(MpRadius.card),
                      border: Border.all(color: selected ? c.selectStroke : c.strokeSubtle)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      SizedBox(height: h, child: ClipRRect(borderRadius: BorderRadius.circular(MpRadius.control),
                        child: ColoredBox(color: c.bgBase, child: Stack(fit: StackFit.expand, children: [
                          if (a.missing)
                            Center(child: MpIcon(MpIcons.warn, color: c.warn))
                          else ...[
                            if (!a.video) const Checker(),
                            MediaPreview(key: ValueKey(a.path), core: widget.core, path: a.path,
                              label: a.name, fill: false, composite: !a.video, debounce: true),
                          ],
                          if (a.video || selected || _busy == a.path)
                            Positioned(right: MpSpace.s0, top: MpSpace.s0, child: DecoratedBox(
                              decoration: BoxDecoration(color: c.bgRaised, borderRadius: BorderRadius.circular(MpRadius.control)),
                              child: Padding(padding: const EdgeInsets.all(MpSpace.s0),
                                child: MpIcon(selected ? MpIcons.check : _busy == a.path ? MpIcons.clock : MpIcons.film, color: c.text1)))),
                        ])))),
                      const SizedBox(height: MpSpace.s1),
                      Text(name, style: a.missing ? t.body.copyWith(color: c.warn) : selected ? t.bodyStrong : t.body,
                        maxLines: detail.isEmpty ? 2 : 1, overflow: TextOverflow.ellipsis),
                      if (detail.isNotEmpty) Text(detail, style: t.caption, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ]),
                  ))),
                ));
              },
            );
          })),
          if (!kIsWeb) ...[
            const SizedBox(height: MpSpace.s1),
            MpButton(tooltip: s.browseFileTip, label: s.outputBrowseFile, icon: MpIcons.plus, kind: ButtonKind.quiet, wrapLabel: true,
              onPressed: inactive ? null : () async {
                final path = await (widget.withVideo ? pickMedia(s.outputBrowseFile) : pickPicture(s.outputChooseImage));
                if (mounted && path != null) _pick(path,import: true);
              }),
          ],
        ]),
      ));
  }
}
