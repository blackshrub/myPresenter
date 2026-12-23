part of 'storyboard.dart';

enum _CardTask { content, findSong, layout, appearance, order, options, review, graphic, arrange, video, remote, sync, playback, replace, timing }

typedef _CardTarget = (String?, String?, int, String, String);

/// The inspector owns the editors, including drafts already open on this card.
/// Never share a playback or timing editor between two uses of the same file.
class _CardControls {
  _CardControls(this.target);
  final _CardTarget target;
  final playback = GlobalKey<MediaCardState>();
  final timing = GlobalKey<SlideTimingState>();
  final remote = GlobalKey<SpeakerRemoteState>();
  final sync = GlobalKey<_CanvaUpdateState>();
  Map<_CardTask, VoidCallback> actions = const {};
}

/// Read only the library summary and cached document while drawing the board.
/// A long rundown must not download every presentation to build its menus.
List<(_CardTask, ObjectAction)> _editActions(S s, ShowController show, SetupController? setup,
    PlaylistItem item, Item? card, Segment? section, void Function(_CardTask) run) {
  final protocol = show.core.protocolMinor;
  final media = item.hasMedia() && item.media.standalone && protocol >= 21;
  final visual = media && protocol >= 24 && !item.hasPresentation();
  final id = item.presentation.presentationId;
  final summary = show.lib.value.presentations[id];
  if (item.hasPresentation() && (summary == null || show.receivingCanva(id))) return const [];
  final doc = show.cachedDoc(id);
  final kind = doc?.presentation.library ?? summary?.library ?? card?.libraryCategory;
  final song = kind == 'Song' || kind == 'SING';
  final modern = card != null && protocol >= 23 && (visual || item.hasPresentation());
  final presets = modern && setup?.presetsUnavailable.value == false;
  final layout = presets && show.lib.value.screens.isNotEmpty &&
      (visual || (doc?.order.length ?? summary?.slides ?? 0) > 0);
  final scripture = modern && (doc?.presentation.hasBibleReference() ?? kind == 'Ayat');
  final reading = protocol >= 41 && (doc != null ? LiturgyPane.canOpen(doc.presentation) : kind == 'Liturgi');
  final speaker = doc != null && doc.order.isNotEmpty && _speakerPresentation(doc);
  final review = speaker && doc.presentation.hasDeck() && card != null && protocol >= 49;
  final pendingDeck = doc == null && kind == 'PPT' && card != null && protocol >= 49;
  final video = media && media_path.isVideo(item.media.path);
  final sequence = video && protocol >= 58 ? _deckBesideVideo(card, section) : null;
  final auto = section?.media.advance == true;
  final playback = media && card != null && (!visual || video || auto || section?.media.musicTracks.isNotEmpty == true);
  (_CardTask, ObjectAction) action(_CardTask task, String label, MpIcons icon) =>
      (task, ObjectAction(label, icon, () => run(task)));
  if (item.hasPlaceholder()) {
    return [if (song && card != null) action(_CardTask.findSong, s.readyMissingSong, MpIcons.song)];
  }
  return [
    if (review) action(_CardTask.review, _layoutAvailable(show, doc) ? s.pptxEditor : s.deckReview, MpIcons.doc),
    if (pendingDeck) action(_CardTask.review, s.deckReview, MpIcons.doc),
    if (playback && (video || !layout))
      action(_CardTask.playback, playbackTitle(s, protocol, video, auto), video ? MpIcons.film : MpIcons.timer),
    if (item.hasPresentation() && !scripture)
      action(_CardTask.content, song ? s.editLyricsAction : reading ? s.readingEdit : s.editSlidesAction,
        song || reading ? MpIcons.text : MpIcons.grid),
    if (layout) action(_CardTask.layout, scripture ? s.editVerseLayout : s.layoutEditCard, MpIcons.layers),
    if (song && item.hasPresentation()) action(_CardTask.order, s.orderForService, MpIcons.list),
    if (playback && !video && layout)
      action(_CardTask.playback, playbackTitle(s, protocol, false, auto), auto ? MpIcons.timer : MpIcons.song),
    if (sequence != null || speaker && card != null && _canInsertVideo(show, card, doc.orderForItem(item.presentation)))
      action(_CardTask.video, s.deckVideo, MpIcons.grid)
    else if (speaker && _canArrange(doc)) action(_CardTask.arrange, s.slideOrder, MpIcons.grip),
    if (speaker && protocol >= 53) action(_CardTask.remote, s.canvaAddress, MpIcons.phone),
    if (review && protocol >= 53 && doc.presentation.deck.pictures == DeckPictures.DECK_PICTURES_CANVA &&
        show.canvaChecks.value[id]?.busy != true)
      action(_CardTask.sync, s.canvaSyncNow, MpIcons.reset),
    if (review && setup != null && graphicScreens(show, setup).isNotEmpty)
      action(_CardTask.graphic, s.graphicPrepare, MpIcons.header),
    if (presets) action(_CardTask.appearance, s.displayPreset, MpIcons.layers),
    if (card != null && item.hasPresentation() && auto && protocol >= 22)
      action(_CardTask.timing, s.inspectorTiming, MpIcons.timer),
    if (media && card != null) action(_CardTask.replace, s.clipReplace, MpIcons.doc),
    if (!modern && !media && item.hasPresentation()) action(_CardTask.options, s.inspectorOptions, MpIcons.gear),
  ];
}

/// Share the double-click window across the card and its title. The first click
/// selects immediately. Only a second, separate click on a selected title
/// needs to wait before it turns into a rename field.
class _CardClicks extends StatefulWidget {
  const _CardClicks({required this.select, required this.open, required this.rename, required this.builder});
  final VoidCallback? select, open, rename;
  final Widget Function(VoidCallback? press, VoidCallback? rename) builder;

  @override
  State<_CardClicks> createState() => _CardClicksState();
}

class _CardClicksState extends State<_CardClicks> {
  Timer? _timer;
  Offset? _first, _down;

  void _cancel() {
    _timer?.cancel();
    _first = _down = null;
  }

  @override
  void dispose() {
    _cancel();
    super.dispose();
  }

  void _tap({bool title = false}) {
    final point = _down;
    final keyboard = HardwareKeyboard.instance;
    final multi = keyboard.isShiftPressed || keyboard.isControlPressed || keyboard.isMetaPressed;
    final twice = point != null && _timer?.isActive == true && (point - _first!).distance <= kDoubleTapTouchSlop;
    _cancel();
    if (multi || point == null || widget.open == null) {
      (title && !multi ? widget.rename : widget.select)?.call();
    } else if (twice) {
      widget.open!();
    } else {
      _first = point;
      if (!title) widget.select?.call();
      _timer = Timer(kDoubleTapTimeout, () {
        _first = null;
        if (title && mounted) widget.rename?.call();
      });
    }
  }

  @override
  Widget build(BuildContext context) => TapRegion(
    onTapOutside: (_) => _cancel(),
    child: Listener(
      onPointerDown: (event) {
        if (event.kind == PointerDeviceKind.mouse && event.buttons == kPrimaryButton) {
          _down = event.position;
        } else {
          _cancel();
        }
      },
      onPointerCancel: (_) => _cancel(),
      onPointerUp: (_) {
        // A drag or a nested control (such as the menu) consumed this click.
        scheduleMicrotask(() { if (_down != null) _cancel(); });
      },
      child: widget.builder(widget.select == null ? null : _tap,
          widget.rename == null ? null : () => _tap(title: true)),
    ),
  );
}
