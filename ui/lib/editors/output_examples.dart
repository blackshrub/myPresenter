part of 'look_editor.dart';

typedef _PresetSample = ({String key, String title, List<SlideRef> slides, MediaItem? media,
  String background, SegmentMedia? segment, OutputCue? upcoming});
typedef _SampleTarget = ({String key, String title, String detail, String id, PlaylistItem? card, SegmentMedia? segment, int index});

/// A stage monitor can show the first playable slide of the following card.
/// Keep the source media and look separate from the card being edited.
typedef OutputCue = ({Slide slide, String title, String section, MediaPlayback? playback, LookInfo? look});

PresentationItem mediaStyle(MediaItem media) => PresentationItem(
  displayPresetId: media.hasDisplayPresetId() ? media.displayPresetId : null,
  displayOverride: media.hasDisplayOverride() ? media.displayOverride : null,
);

OutputCue? outputCue(SetupController setup, PlaylistItem? it) {
  if (it == null) return null;
  final media = it.hasMedia() && it.media.standalone ? it.media : null;
  final card = media == null ? it.presentation : mediaStyle(media);
  final doc = media == null ? setup.show.doc(card.presentationId) : null;
  final ref = media == null ? doc?.orderForItem(card).where((r) => r.enabled).firstOrNull : mediaSlide(media);
  if (ref == null) return null;
  final kind = doc == null ? ContentKind.CONTENT_KIND_FULL_PICTURE : slideKind(doc.presentation, ref.slide);
  final named = ref.slide.actions.where((a) => a.hasAudienceLook()).lastOrNull?.audienceLook;
  final look = cardPreset(setup, kind, card, named, plainByDefault: doc?.presentation.library.toLowerCase() == 'liturgi').look;
  return (slide:ref.slide, title:itemLabel(it, setup.show.lib.value.presentations), section:ref.group.name, playback:media?.playback, look:look);
}

/// Prefer the current service, including the arrangement and the verse breaks
/// on each card. The rest of the library is available by name without opening
/// every presentation or touching the playlist.
class _SamplePicker extends StatefulWidget {
  const _SamplePicker({required this.setup, required this.sample, required this.original, this.exampleLabel,
    required this.usage, required this.pick, required this.onPick, required this.onMedia, required this.playlist});
  final SetupController setup;
  final _PresetSample? sample;
  final String original, pick;
  final String? exampleLabel;
  final String? playlist;
  final LookUsage? usage;
  final void Function(String, _PresetSample?) onPick;
  final VoidCallback onMedia;

  @override
  State<_SamplePicker> createState() => _SamplePickerState();
}

class _SamplePickerState extends State<_SamplePicker> {
  int _token = 0;
  Lib? _lib;
  String? _playlist;
  final _options = <String,_SampleTarget>{};

  void _collect() {
    final show = widget.setup.show;
    final lib = show.lib.value;
    final id = widget.playlist ?? show.playlistId.value;
    if (identical(_lib,lib) && _playlist == id) return;
    _lib = lib;
    _playlist = id;
    _options.clear();
    final seen = <String>{};
    final items = lib.playlist(id)?.items ?? const <PlaylistItem>[];
    final segments = lib.rundown(id)?.segments ?? lib.template(id)?.segments ?? const <Segment>[];
    int at = -1, position = 0;
    String section = '';
    for (final (i,it) in items.indexed) {
      if (it.hasHeader()) { at++; position = 0; section = it.header; continue; }
      if (!(it.hasPresentation() && it.presentation.presentationId.isNotEmpty || it.hasMedia() && it.media.standalone)) continue;
      position++;
      final title = itemLabel(it,lib.presentations);
      final segment = at >= 0 && at < segments.length && segments[at].hasMedia() ? segments[at].media : null;
      final key = 'card-$i';
      if (it.hasPresentation()) seen.add(it.presentation.presentationId);
      final detail = section.isEmpty ? '' : '$section · $position';
      _options[key] = (key:key, title:title, detail:detail, id:it.presentation.presentationId, card:it, segment:segment, index:i);
    }
    for (final entry in lib.presentations.values) {
      if (entry.name.isEmpty || seen.contains(entry.id) || entry.slides == 0) continue;
      final key = 'doc-${entry.id}';
      _options[key] = (key:key, title:entry.name, detail:entry.library, id:entry.id, card:null, segment:null, index:-1);
    }
  }

  Future<void> _pick(String key) async {
    final token = ++_token;
    if (key == 'picture') { widget.onMedia(); return; }
    final target = _options[key];
    if (target == null) { widget.onPick(key, null); return; }
    final item = target.card;
    final media = item != null && item.hasMedia() ? item.media : null;
    final show = widget.setup.show;
    final List<SlideRef> slides;
    if (media != null) {
      slides = [mediaSlide(media)];
    } else {
      final doc = await show.loadDoc(target.id);
      if (!mounted || token != _token) return;
      slides = doc == null ? [] : item != null ? doc.orderForItem(item.presentation) : doc.order;
    }
    if (slides.isEmpty) {
      show.say(StatusNote(Note.refused, arg:S.of(context).edNoSlides));
      return;
    }
    final items = _lib?.playlist(_playlist)?.items ?? const <PlaylistItem>[];
    PlaylistItem? following() => show.followingCard(items, target.index, target.segment);
    var next = following();
    while (next != null && next.hasPresentation() && show.cachedDoc(next.presentation.presentationId) == null) {
      final loaded = await show.loadDoc(next.presentation.presentationId);
      if (!mounted || token != _token) return;
      if (loaded == null || show.canPlayCard(next)) break;
      next = following(); // The newly loaded card may have no enabled slides.
    }
    widget.onPick('typical', (key:key,title:target.title, slides:slides, media:media, upcoming:outputCue(widget.setup, next),
        segment:target.segment,background:item?.presentation.backgroundPath ?? ''));
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    _collect();
    final choice = widget.sample;
    final labels = <(String,String)>[
      ('typical',widget.original.isEmpty ? s.edSample : widget.original),
      ('picture',s.outputMediaExample),
      if (widget.usage?.hasLongest() == true) ('longest',s.edLongest),
      if (widget.usage?.hasMostLines() == true) ('most',s.edMost),
      if (choice != null && !_options.containsKey(choice.key)) (choice.key,choice.title),
      for (final option in _options.values)
        (option.key, option.detail.isEmpty || option.card == null ? option.title : '${option.title} · ${option.detail}'),
    ];
    return ChoiceMenu<String>(label: s.outputSampleCard, selectedLabel: widget.exampleLabel,
      selected: widget.exampleLabel == null ? choice?.key ?? widget.pick : null,
      values:labels, details:(k) => _options[k]?.detail ?? s.outputExampleOnly,
      searchHint:s.outputSampleFromLibrary, onSelect: _pick);
  }
}
