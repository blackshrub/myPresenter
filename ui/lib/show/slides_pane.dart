import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/widgets.dart';

import '../api/client.dart' show Link;
import '../api/pb/api.pb.dart' show Group, LaptopState, MediaEnd, MediaPoster, PlaylistItem, PresentationItem, SegmentControl_Action, Slide;
import '../api/pb/api.pb.dart' as pb show Element, Image;
import '../backgrounds/camera.dart' show CameraPicture;
import '../backgrounds/catalog.dart' show churchBackground;
import '../design/icons.dart';
import '../state/slides.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../edit/lyrics.dart' show textBox;
import '../edit/rundown_details.dart';
import '../edit/song_order.dart';
import '../platform/browser_picture_stub.dart' if (dart.library.js_interop) '../platform/browser_picture.dart';
import '../l10n/strings.dart';
import '../plan/materials.dart';
import '../plan/file_sync.dart';
import '../settings/setup.dart';
import '../state/show.dart';
import 'air_pane.dart' show multiviewScreens;
import 'canva_transfer.dart';
import 'keys.dart';
import 'laptop.dart';
import 'media_preview.dart';
import 'previews.dart';
import 'playlist_pane.dart';
import 'segment_status.dart';
import 'slide_fit.dart';
import 'slide_background.dart';
import 'slide_tile.dart';
import 'slide_selection.dart';
import 'resume_session.dart';

/// The first tile size fits every slide in the centre with the largest words. The others are S, M and L: minimum
/// tile widths in epx at 100 % text (adaptive.md, slide grid).
const tileFit = 0;
const tileMinWidths = [200.0, 250.0, 330.0];
const _lyricWidths = [176.0, 212.0, 300.0];

// Keep the occurrence and page visible even with a long imported section name.
String _returnPart(SlideRef ref) {
  final name = ref.group.name.trim().replaceAll(RegExp(r'\s+'), ' ');
  final label = name.characters.length <= 18 ? name : '${name.characters.take(16).toString().trimRight()}…';
  return ref.occurrence == 1 || label.isEmpty ? label : '$label · ${ref.occurrence}';
}

Widget _returnButton(S s, ShowController show, Target target, String title) {
  final prepare = show.clickCues && show.cue.value != target;
  final ref = show.orderOf(target.item, target.presentationId).elementAtOrNull(target.index);
  final action = prepare ? s.paletteCue : s.cueReturnStep;
  final library = show.lib.value.presentations[target.presentationId]?.library;
  final String label;
  String? full;
  if (ref == null) {
    label = '$action ${show.isPresentationDeck(target.presentationId) ? s.kindDeck : s.kindItem}';
  } else if (library == 'Song' || library == 'SING') {
    String song(String part) => '$action ${part.isEmpty ? s.kindSong : part} · ${s.slideNumber(target.index + 1)}';
    label = song(_returnPart(ref));
    if (label != song(ref.partName)) full = song(ref.partName);
  } else {
    final position = ref.deckPosition;
    final page = position?.page ?? target.index + 1;
    final step = position?.step;
    label = [
      prepare ? s.cueInterruptedPage(page) : s.resumeInterruptedPage(page),
      if (step != null) '${s.deckStepName} $step',
    ].join(' · ');
  }
  return MpButton(
    icon: MpIcons.undo, large: true, wrapLabel: true, kind: ButtonKind.quiet,
    label: label, semanticLabel: full, tooltip: full == null ? title : '$title\n$full',
    onPressed: () => show.resumePage(target),
  );
}

/// Only de-emphasize context. The overlay neither catches taps nor dims
/// the live/next cards, output monitors or transport controls.
class LiveShade extends StatelessWidget {
  const LiveShade({super.key, required this.active, required this.child, this.card = false});
  final bool active, card;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        color: active && !t.highContrast ? const Color(0x47000000) : null,
        borderRadius: card ? BorderRadius.circular(MpRadius.card) : null,
      ),
      child: child,
    );
  }
}

/// The centre in Live: the item shown (on air, or the one picked in the rundown) as a grid of slide
/// cards under one header, a line when it is not the live item, and NEXT on the card Space sends,
/// also when that is the first slide of the next item. The live and next frames move on the next
/// frame with no transition.
/// What the panel beside the slides changes on the card.
enum CardPanel { background, appearance, order, lyrics, verses }

class SlidesPane extends StatefulWidget {
  const SlidesPane({super.key, required this.show, required this.tileSize, this.onMenu, this.drawer, this.toolOpen = false,
    this.preparedId, this.onEditRundown, this.materials, this.onReview, this.liveOrder, this.slideSelection, this.onEditSong, this.onAppearance,
    this.onBoothAccess, this.previews, this.setup, this.side, this.sideWidth = 0, this.panel, this.onPanel, this.room});
  final SetupController? setup;

  /// A panel beside the slides, such as the backgrounds of the card. The slides give up the room and stay in use.
  final Widget? side;
  final double sideWidth;

  /// The width of the centre with the panel. It decides which buttons in the heading have a label.
  final double? room;

  /// The open panel, and what opens or closes one. A narrow window shows it in place of the rundown.
  final CardPanel? panel;
  final ValueChanged<CardPanel>? onPanel;
  final ShowController show;
  final ValueNotifier<int> tileSize;
  final ValueChanged<bool>? onMenu;
  final Widget? drawer;
  final bool toolOpen;
  final String? preparedId;
  final ValueChanged<String>? onEditRundown;
  final ValueNotifier<SongCard?>? liveOrder;
  final GlobalKey<SlideSelectionState>? slideSelection;
  final void Function(SongCard card, SlideRef line, bool insert)? onEditSong;
  final void Function(String planId, String itemId)? onAppearance;
  final PlanMaterials? materials;
  final void Function(String documentId, String itemId)? onReview;
  /// Opens Settings > Booth access, where a laptop card gets its code.
  final VoidCallback? onBoothAccess;
  /// Live's previews: a laptop card shows the connected laptop in them before air.
  final Previews? previews;

  @override
  State<SlidesPane> createState() => _SlidesPaneState();
}

class _SlidesPaneState extends State<SlidesPane> {
  final _scroll = ScrollController();
  ({String id, int? item, int? live, int? next, int cols, double row, double view, int reveal})? _lastLiveKey;
  final _offscreen = ValueNotifier<AxisDirection?>(null);
  // Keep decoded poster bytes during a loop. A new library or connection
  // invalidates them, including a file that was replaced at the same path.
  final _posters = <(String, int), MediaPoster>{};
  // The gateway may deliver RundownChanged a frame before the save reply.
  // Keep the creation sheet mounted until it can open the confirmed rundown.
  bool _creatingFirst = false;
  Lib? _library;
  LibraryPosters? _deckPosters;
  late SlideBackgrounds _backgrounds;
  bool _loadingLooks = false;
  bool _connected = false;
  // The grid that is shown, and the one it comes from while a panel opens beside it.
  TileGrid? _grid, _before;
  int _moves = 0;
  (int?, String, bool)? _gridOf;
  ({String of, TileWords words})? _words;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_trackLive);
  }

  void _trackLive() {
    final grid = _lastLiveKey;
    final live = grid?.live;
    if (grid == null || live == null || !_scroll.hasClients) {
      _offscreen.value = null;
      return;
    }
    final top = MpSpace.s3 + (live ~/ grid.cols) * grid.row - _scroll.offset;
    final bottom = top + grid.row - MpSpace.s3;
    _offscreen.value = bottom <= 0 ? AxisDirection.up : top >= grid.view ? AxisDirection.down : null;
  }

  @override
  void didUpdateWidget(SlidesPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onEditRundown == null) _creatingFirst = false;
  }

  @override
  void dispose() {
    _scroll.dispose();
    _offscreen.dispose();
    _deckPosters?.dispose();
    super.dispose();
  }

  /// The lines of the slides, measured once for each text.
  TileWords _measure(MpTheme t, List<SlideRef> order, {required bool reading}) {
    final texts = [for (final ref in order) tileText(ref, ref.partName)];
    final of = '$reading\u0000${texts.join('\u0000')}';
    if (_words case final known? when known.of == of) return known.words;
    const size = 100.0;
    final painter = TextPainter(textDirection: TextDirection.ltr, maxLines: 1);
    final widths = <String, double>{};
    final style = t.words(size);
    final words = TileWords([
      for (final text in texts) [
        for (final line in text.split('\n')) widths.putIfAbsent(line, () {
          painter
            ..text = TextSpan(text: line, style: style)
            ..layout();
          return painter.width / size;
        }),
      ],
    ], lineHeight: style.height!, reading: reading);
    painter.dispose();
    _words = (of: of, words: words);
    return words;
  }

  /// Keep LIVE and NEXT together if both fit, including when a tool changes
  /// the grid height. Leave manual scrolling alone between cue changes.
  void _follow(String id, int? item, int? live, int? next, TileGrid grid, double view) {
    final cols = grid.cols, row = grid.row;
    final key = (id: id, item: item, live: live, next: next, cols: cols, row: row, view: view,
        reveal: widget.show.revealLive.value);
    if (key == _lastLiveKey) return;
    final changed = _lastLiveKey?.id != id || _lastLiveKey?.item != item;
    final previous = _lastLiveKey?.live;
    final followRow = !changed && id.startsWith('canva-') && previous != null && live != null &&
        (live - previous).abs() == 1 && !MpTheme.of(context).reducedMotion;
    _lastLiveKey = key;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients || key != _lastLiveKey) return;
      const margin = 6.0;
      final index = live ?? next ?? 0;
      final start = MpSpace.s3 + (index ~/ cols) * row - margin;
      final end = start + row - MpSpace.s3 + 2 * margin;
      var top = start, bottom = end;
      if (next != null) {
        final delta = (next ~/ cols - index ~/ cols) * row;
        if (end - start + delta.abs() <= view) {
          if (delta < 0) top += delta;
          if (delta > 0) bottom += delta;
        } else if (delta > 0) {
          bottom = start + view;
        }
      }
      final at = changed ? 0.0 : _scroll.offset;
      final offset = at > top || bottom - top > view ? top : at + view < bottom ? bottom - view : at;
      final target = grid.fits ? 0.0 : offset.clamp(0.0, _scroll.position.maxScrollExtent);
      if (target != _scroll.offset) {
        if (followRow && (target - _scroll.offset).abs() <= row + margin) {
          _scroll.animateTo(target, duration: MpMotion.durMenu, curve: MpMotion.easeOut);
        } else {
          _scroll.jumpTo(target);
        }
      }
      _trackLive();
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final c = widget.show;
    return ColoredBox(
      color: t.c.bgPanel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ResumeSession(show: c, onReview: widget.onReview),
          Expanded(
            child: Watch([?widget.previews?.nextBeside, c.lib, c.laptopLink, c.songOrderVersion, c.playlistId, c.viewed, c.revealLive, c.air, c.cue, c.skipped, c.pending, c.sentShowing, c.docsVersion, c.temp, c.advance, c.liveSegment, c.standby, c.core.link, widget.tileSize, ?widget.materials, ?widget.setup?.looks], (
              context,
            ) {
              final reconnected = !_connected && c.boothConnected;
              _connected = c.boothConnected;
              if (reconnected || !identical(_library, c.lib.value)) {
                _library = c.lib.value;
                _posters.clear();
                _deckPosters?.dispose();
                _deckPosters = LibraryPosters(c.core);
                _backgrounds = SlideBackgrounds(_deckPosters!);
                final setup = widget.setup;
                if (setup != null && setup.looks.value == null && c.boothConnected && c.core.protocolMinor >= 14) {
                  _loadingLooks = true;
                  setup.ensureLooks(reconnect: reconnected).whenComplete(() {
                    _loadingLooks = false;
                    if (mounted && setup.looks.value == null) setState(() {});
                  });
                }
              }
              final liveItem = c.liveItem;
              final item = c.viewingTemp ? null : (c.viewed.value ?? liveItem);
              final pl = c.playlist;
              final it = item != null && pl != null && item < pl.items.length ? pl.items[item] : null;
              if (it != null && it.hasPlaceholder() && pl != null && widget.materials != null) {
                final plan = c.lib.value.rundown(pl.id);
                final id = plan == null ? null : flat(plan).ids.elementAtOrNull(item!);
                final card = plan?.segments.expand((g) => g.items).where((i) => i.id == id).firstOrNull;
                if (plan != null && card != null) {
                  final file = widget.materials!.transfer(plan, card);
                  if (file != null) return FilePreview(inbox: widget.materials!, file: file);
                }
              }
              if (it != null && c.receivingCanva(it.presentation.presentationId)) {
                return CanvaTransfer(show: c, id: it.presentation.presentationId, title: itemLabel(it, c.lib.value.presentations));
              }
              final id = it == null ? c.viewedId : (c.presentationOf(item) ?? '');
              final doc = c.doc(id);
              final a = c.air.value;
              if (_creatingFirst || it == null && id.isEmpty && a.presentationId.isEmpty &&
                  (widget.onEditRundown != null || c.remoteReadOnly) && !c.viewingTemp && c.core.protocolMinor >= 22) {
                final lib = c.lib.value;
                final prepared = lib.rundown(widget.preparedId);
                final r = _creatingFirst ? null : lib.rundown(pl?.id) ?? (prepared?.archived == false ? prepared : null)
                    ?? lib.rundowns.where((v) => !v.archived).lastOrNull;
                final hasCards = r != null && (lib.playlist(r.id)?.items.any(c.canPlayCard) ?? false);
                final monitoring = c.remoteReadOnly;
                final title = r == null ? (monitoring ? s.noRundown : s.rdFresh) : rundownTitle(r);
                final pendingCards = r == null || hasCards || widget.onReview == null ? null : widget.materials?.outstanding(r);
                final slot = pendingCards?.firstOrNull ?? r?.segments.expand((g) => g.items).where((i) => i.hasPlaceholder()).firstOrNull;
                final hint = monitoring ? s.webControlRequestHint : r == null ? s.rdEmptyHint : hasCards ? s.rdOpenSafe
                    : pendingCards?.isNotEmpty == true ? s.planReview(pendingCards!.length)
                    : slot != null ? s.rdNeedsContent : s.rdNoCards;
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(child: Center(child: SingleChildScrollView(
                    padding: const EdgeInsets.all(MpSpace.s4),
                    child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460), child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        MpIcon(r == null ? MpIcons.layers : MpIcons.monitor, size: 32, color: t.c.text2),
                        const SizedBox(height: MpSpace.s3),
                        Text(title, style: t.subtitle, textAlign: TextAlign.center),
                        const SizedBox(height: MpSpace.s1),
                        Text(hint, style: t.body.copyWith(color: t.c.text2), textAlign: TextAlign.center),
                        if (!monitoring) ...[
                          const SizedBox(height: MpSpace.s3),
                          if (r == null)
                            RundownDetailsButton(show: c, suggestedDate: nextSunday(), onSaved: widget.onEditRundown,
                              prominent: true, onVisibilityChanged: (open) => setState(() => _creatingFirst = open))
                          else if (!hasCards && slot != null && widget.onReview != null)
                            MpButton(label: s.rdOpenCard, tooltip: s.rdOpenCardTip, kind: ButtonKind.primary, large: true,
                              onPressed: () => widget.onReview!(r.id, slot.id))
                          else
                            MpButton(
                              label: hasCards ? s.rdOpenLive : s.rdInEdit, kind: ButtonKind.primary, large: true,
                              tooltip: hasCards ? s.rdOpenLiveTip : s.rdInEditTip,
                              onPressed: hasCards ? () => c.selectPlaylist(r.id) : () => widget.onEditRundown!(r.id),
                            ),
                        ],
                      ],
                    )),
                  ))),
                  ?widget.drawer,
                ]);
              }
              // what is on air, when the grid shows something else
              final liveName = c.tempLive ? itemLabel(tempItem(c)) : (liveItem == null ? null : itemLabel(pl!.items[liveItem], c.lib.value.presentations));
              final notLive = c.boothConnected && liveName != null && !c.viewingLive && (c.onAirItem != null || c.tempLive && a.slide != null);
              final next = c.boothConnected ? c.nextShown : null;
              final destination = item == null ? null : c.itemTarget(item);
              final clickOnly = destination != null && !c.canPrepare(destination);
              final prepare = notLive && item != null && destination != null && c.canPrepare(destination) && next?.item != item;
              final pending = c.boothConnected ? c.pending.value : null;
              // a picture or video item is one card of its own
              final media = it != null && it.hasMedia();
              final laptop = it != null && it.hasLaptop();
              final onThis = liveItem == item && (media || laptop || a.presentationId == id);
              final playing = onThis && media && it.media.standalone ? a.playingMedia : null;
              final displayed = playing == null || it == null ? it : playingItemOf(it, playing);
              // Live reports the latched clip, not its editable display preset.
              final clipEdited = playing != null && (playing.path != it?.media.path ||
                  playing.hasPlayback() != it?.media.hasPlayback() || playing.playback != it?.media.playback);
              final mediaHere = media && c.core.protocolMinor >= 21;
              // The tile takes the saved card. The separate transport button
              // replays the clip on air. A replacement must name the new file.
              final segment = c.liveSegment.value;
              final freshTake = c.core.protocolMinor >= 50;
              final currentCard = c.boothConnected && mediaHere && it.media.standalone && c.onAirItem == item && destination != null &&
                  destination.commands.single.hasGoItemId() && (segment == null ||
                    segment.rundownId == c.playlistId.value && segment.itemId == destination.commands.single.goItemId &&
                    segment.segmentId == c.segmentOf(item)?.id);
              final replacement = clipEdited && playing.path != it?.media.path;
              final savedMedia = currentCard && clipEdited && (replacement ? freshTake : !a.mediaFailed);
              final order = media
                  ? [SlideRef(0, Slide(enabled: true, elements: [pb.Element(image: pb.Image(path: displayed!.media.path))]), Group(name: itemLabel(displayed)))]
                  : c.gridOrder(it == null ? null : item, id);
              final currentSlide = onThis && c.boothConnected ? c.gridLiveSlide : null;
              final background = doc == null || media || laptop || _loadingLooks ? null :
                  _backgrounds.cards(c, widget.setup, item, doc, order, current: currentSlide);
              final revisedPage = currentSlide != null && a.revisedSlide != null;
              final reading = order.firstOrNull?.reading != null;
              final badges = badgesFor(order, stageOnly: s.stageOnly);
              final lyric = !media && (doc?.presentation.library == 'Song' || doc?.presentation.library == 'SING');
              final liveOrder = widget.liveOrder;
              final card = liveOrder != null && lyric && c.boothConnected &&
                      c.liveControlsAvailable && it?.hasPresentation() == true && !doc!.presentation.hasDeck()
                  ? SongCard.at(c, c.playlistId.value, item) : null;
              final canArrange = card != null && !card.current.locked && !card.current.template;
              final location = item == null ? null : SongCard.at(c, c.playlistId.value, item);
              final editable = location != null && location.itemId != null && !location.current.locked &&
                  !location.current.template && c.liveControlsAvailable && c.boothConnected;
              bool canEditLine(SlideRef line) => lyric && editable && widget.onEditSong != null &&
                  line.slide.id.isNotEmpty && textBox(line.slide) >= 0 && !doc!.presentation.hasDeck();
              // One safe target in the heading. Never put an edit hotspot on top
              // of a slide that the operator expects to take immediately.
              final line = currentSlide == null ? null : order.elementAtOrNull(currentSlide);
              final quickLine = line != null && canEditLine(line) && liveOrder != null ? line : null;
              final resume = onThis && c.boothConnected && c.liveControlsAvailable ? c.interruptedPage : null;
              final backToDeck = resume == null ? null :
                  _returnButton(s, c, resume, itemLabel(pl!.items[resume.item!], c.lib.value.presentations));
              final backLabel = '${s.backToLive} · $liveName';
              final browseBack = !notLive ? null : MpButton(
                label: backLabel, icon: MpIcons.arrowLeft, large: true, kind: ButtonKind.ghost,
                semanticLabel: backLabel, tooltip: '${s.viewing(liveName)} · ${s.backToLive} (${keyName(Keys.liveItem)})',
                onPressed: c.showLiveItem,
              );
              final browseAction = !notLive ? null : c.isSkipped(item) ? Text(s.runOmitted, style: t.label)
                  : !prepare ? null : MpButton(
                key: ValueKey(destination),
                label: lyric ? s.livePrepareSlide(destination.index + 1) : s.livePrepareNext,
                tooltip: lyric ? s.livePrepareSlideTip(destination.index + 1) : s.livePrepareNextTip,
                large: true, wrapLabel: true,
                onPressed: () {
                  if (c.itemTarget(item) == destination && c.canPrepare(destination)) c.cueItem(item);
                },
              );
              final room = (widget.room ?? MediaQuery.sizeOf(context).width) / t.textScale - (notLive ? 300 : 0);
              Widget title({Widget? back, bool inline = false}) => RegionHeader(
                displayed == null ? (doc?.presentation.name ?? '') : itemLabel(displayed, c.lib.value.presentations),
                icon: itemIcon(displayed ?? PlaylistItem(presentation: PresentationItem(presentationId: id)), c.lib.value),
                meta: [
                  if (notLive) s.edPreview,
                  if (c.viewingTemp) s.notInPlaylist,
                  if (displayed != null) itemMeta(s, displayed, c, showKind: false, cardId: location?.itemId, slides: doc == null ? null : deckPageCount(order)) else if (doc != null) s.slides(deckPageCount(order)),
                ].join(' · '),
                optionalMeta: !inline && (resume != null || canArrange || lyric && liveOrder == null),
                trailing: [
                  _MissingCamera(core: c.core, setup: widget.setup),
                  ?back,
                  if (inline) ...[
                    ConstrainedBox(constraints: BoxConstraints(maxWidth: 354 * t.textScale), child: browseBack),
                    ?browseAction,
                  ],
                  if (quickLine != null && back == null && backToDeck == null)
                    MpButton(
                      key: ValueKey(('live-line', location!.itemId, quickLine.slide.id)),
                      selected: widget.panel == CardPanel.lyrics,
                      label: room >= 700 && MediaQuery.sizeOf(context).width >= 1280 * t.textScale ? s.editLyricsAction : null,
                      icon: MpIcons.pencil, kind: ButtonKind.ghost, large: true,
                      tooltip: '${s.editLyricsAction} · ${s.slideNumber(quickLine.index + 1)}',
                      semanticLabel: '${s.editLyricsAction} · ${s.slideNumber(quickLine.index + 1)}',
                      onPressed: () {
                        final current = location.current;
                        if (!c.boothConnected || !c.liveControlsAvailable || current.locked || current.template ||
                            current.index != c.onAirItem || c.air.value.presentationId != id ||
                            c.gridLiveSlide != quickLine.index ||
                            c.gridOrder(item, id).elementAtOrNull(quickLine.index)?.slide.id != quickLine.slide.id) {
                          return;
                        }
                        widget.onEditSong!(location, quickLine, false);
                      },
                    ),
                  if (doc != null && room >= 380 && editable && widget.onPanel != null && !it!.presentation.hasSlideRange()) ...[
                    // The panel is about this card, so its buttons stand with the name of the card.
                    if (c.isPresentationDeck(id))
                      _panelButton(CardPanel.verses, MpIcons.book, s.versesTitle, s.versesTip, room >= 640),
                    if (!doc.presentation.hasDeck())
                      _panelButton(CardPanel.background, MpIcons.image, s.background, s.liveBackgroundTip, room >= 880),
                    _panelButton(CardPanel.appearance, MpIcons.layers, s.inspectorAppearance, s.liveCardAppearanceTip, room >= 1000),
                  ],
                  if (canArrange) ValueListenableBuilder<SongCard?>(
                    valueListenable: liveOrder!,
                    builder: (context, open, _) {
                      final compact = room < 640 || MediaQuery.sizeOf(context).width < 980 * t.textScale;
                      return MpButton(
                        icon: MpIcons.list, large: true, kind: ButtonKind.ghost,
                        label: compact ? null : s.orderForService, tooltip: s.orderForServiceTip, semanticLabel: s.orderForService,
                        selected: open != null,
                        onPressed: () {
                          if (!c.liveControlsAvailable || !c.boothConnected || card.current.locked) return;
                          if (widget.onPanel case final panel?) return panel(CardPanel.order);
                          liveOrder.value = open == null ? card : null;
                        },
                      );
                    },
                  ),
                  if (!mediaHere && !reading && !laptop) MpActionMenu(
                    label: s.tileSize, icon: MpIcons.grid, alignRight: true, onVisibilityChanged: widget.onMenu,
                    trigger: (focus, toggle) => MpButton(icon: MpIcons.grid, kind: ButtonKind.ghost,
                      semanticLabel: s.tileSize, tooltip: s.tileSizeTip, focusNode: focus, onPressed: toggle),
                    items: (close) => [
                      for (final (index, (label, tip)) in [(s.tileFit, s.tileFitTip), (s.tileSmall, s.tileSmallTip), (s.tileMedium, s.tileMediumTip), (s.tileLarge, s.tileLargeTip)].indexed)
                        MpButton(label: label, tooltip: tip, kind: ButtonKind.ghost, expand: true,
                          selected: widget.tileSize.value == index, autofocus: widget.tileSize.value == index,
                          trailingIcon: widget.tileSize.value == index ? MpIcons.check : null,
                          onPressed: () {
                            close();
                            widget.tileSize.value = index;
                          }),
                    ],
                  ),
                ],
              );
              // Keep the lyrics under the pointer when a preview becomes Live.
              Widget heading(bool inline) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (backToDeck == null)
                    ValueListenableBuilder<AxisDirection?>(valueListenable: _offscreen, builder: (context, direction, _) {
                      if (direction == null || currentSlide == null || notLive) return title(inline: inline);
                      return title(back: MpButton(
                        icon: direction == AxisDirection.up ? MpIcons.arrowUp : MpIcons.arrowDown,
                        label: MediaQuery.sizeOf(context).width >= 1200 * t.textScale ? s.backToLive : null,
                        semanticLabel: s.backToLive, large: true, kind: ButtonKind.quiet,
                        tooltip: '${s.backToLive} · ${s.slideNumber(line?.deckPosition?.page ?? currentSlide + 1)} (${keyName(Keys.liveItem)})',
                        onPressed: c.showLiveItem,
                      ));
                    })
                  else
                    LayoutBuilder(builder: (context, box) {
                      if (box.maxWidth >= 575 * t.textScale) return title(back: backToDeck);
                      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        title(),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(MpSpace.s3, 0, MpSpace.s3, MpSpace.s1),
                          child: backToDeck,
                        ),
                      ]);
                    }),
                  if (c.liveControlsAvailable && (c.clickCues || lyric && notLive && clickOnly))
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3),
                      child: Text(!c.clickCues ? s.liveSongClick : clickOnly ? s.deckClickTwice : s.liveClickToCue,
                        style: t.caption, maxLines: 2, overflow: TextOverflow.ellipsis),
                    ),
                  if (c.boothConnected && item == liveItem && id.isNotEmpty && id == c.revisedDeck)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(MpSpace.s3, 0, MpSpace.s3, MpSpace.s1),
                      child: Semantics(liveRegion: true, child: Text(
                        !c.needsDeckPage && next?.presentationId == id && next?.item == item
                            ? s.deckTakeRevision : s.deckChooseRevision,
                        style: t.caption.copyWith(color: t.c.warn),
                      )),
                    ),
                  // A song shows it beside its parts, so nothing moves while a background is chosen.
                  if (revisedPage && !lyric)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(MpSpace.s3, 0, MpSpace.s3, MpSpace.s1),
                      child: _revised(context, item, id, currentSlide),
                    ),
                  if (savedMedia)
                    _savedMedia(context, it, destination)
                  else if (playing != null && (a.mediaFailed || clipEdited))
                    Padding(
                      padding: const EdgeInsets.fromLTRB(MpSpace.s3, 0, MpSpace.s3, MpSpace.s1),
                      child: Semantics(liveRegion: true, child: Text(
                        a.mediaFailed ? s.clipLiveError : isVideo(it!) ? s.clipLiveSaved : s.pictureLiveSaved,
                        style: t.caption.copyWith(color: a.mediaFailed ? t.c.err : t.c.warn),
                      )),
                    ),
                  // Canva entrances carry video clocks. A transient player
                  // row would shift every card when a clock starts or ends.
                  if (!laptop && (!media || mediaHere && it.media.standalone) && onThis && a.slide != null && !id.startsWith('canva-'))
                    _VideoLine(show: c, order: order, edited: clipEdited),
                  if (lyric) _SongParts(show: c, item: item, id: id, order: order, live: currentSlide,
                    notice: revisedPage ? _revised(context, item, id, currentSlide) : null, onMenu: widget.onMenu, onOrder: canArrange ? () => liveOrder!.value = card : null),
                  if (notLive && !inline)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3),
                      child: LayoutBuilder(builder: (context, box) => Row(children: [
                        Expanded(child: Align(alignment: Alignment.centerLeft, child: browseBack)),
                        if (browseAction != null) ...[
                          const SizedBox(width: MpSpace.s1),
                          ConstrainedBox(constraints: BoxConstraints(maxWidth: box.maxWidth * .46), child: browseAction),
                        ],
                      ])),
                    ),
                ],
              );
              final grid = laptop ? _laptopBody(context, it, destination,
                  pending?.item == item && c.sentShowing.value ? Tally.sent
                  : c.boothConnected && c.onAirItem == item ? Tally.live
                  : next?.item == item ? Tally.next : Tally.none) : SlideSelection(
                key: widget.slideSelection, scope: (c.playlistId.value, item, id, widget.toolOpen),
                slides: media ? const [] : order,
                builder: (selection) => LayoutBuilder(
                builder: (context, box) {
                  const gapY = MpSpace.s3, pad = MpSpace.s3;
                  // Space crosses into the next item: its first slide joins the grid as the NEXT card.
                  final across = next != null && next.item != item && !notLive && onThis && (a.slide != null || c.onAirItem != null) &&
                      (next.presentationId.isNotEmpty || c.core.protocolMinor >= 21 && next.item != null) ? next : null;
                  final follows = item != null && item + 1 < (c.playlist?.items.length ?? 0);
                  final caption = t.height(28) + 2;
                  final size = widget.tileSize.value;
                  final pictures = order.any((ref) => ref.pageImage != null || ref.text.isEmpty && ref.slide.elements.isNotEmpty);
                  final words = size != tileFit || reading || media || pictures && !lyric ? null : _measure(t, order, reading: !lyric);
                  final tiles = size != tileFit || reading || media ? _fixed(t, box, order, lyric: lyric, media: mediaHere, reading: reading, across: across != null)
                      : follows && widget.previews?.nextBeside.value != true
                          // It has its place from the start, so the other slides do not move when it comes.
                          ? fitWithNext(order.length, box.maxWidth - 2 * pad, box.maxHeight - 2 * pad, caption: caption, gap: gapY,
                              scale: t.textScale, words: words)
                          : fitTiles(order.length, box.maxWidth - 2 * pad, box.maxHeight - 2 * pad, caption: caption, gap: gapY,
                              scale: t.textScale, words: words);
                  final joins = across != null && (!tiles.fits || tiles.hasPlace(order.length, box.maxHeight - 2 * pad));
                  final body = tiles.body;
                  final of = (item, id, widget.side != null);
                  if (_grid != tiles) {
                    if (_gridOf != null && _gridOf != of && (_gridOf!.$1, _gridOf!.$2) == (item, id) && !t.reducedMotion) {
                      _before = _grid;
                      _moves++;
                    } else if (_gridOf == null || (_gridOf!.$1, _gridOf!.$2) != (item, id)) {
                      _before = null;
                    }
                    _grid = tiles;
                  }
                  _gridOf = of;
                  final nextIndex = across != null ? joins ? order.length : null :
                      next?.item == item && next?.presentationId == id ? next?.index : null;
                  // Telemetry can arrive before the document on a reconnect.
                  // An empty grid cannot scroll to the live slide yet.
                  if (order.isEmpty) {
                    _lastLiveKey = null;
                  } else {
                    _follow(id, item, currentSlide, nextIndex, tiles, box.maxHeight);
                  }
                  return ColoredBox(color: t.c.bgBase, child: TweenAnimationBuilder<double>(
                    tween: Tween(end: _moves.toDouble()), duration: t.dur(MpMotion.durDialog), curve: MpMotion.easeOut,
                    builder: (context, at, _) {
                    final from = _before, moved = from == null ? 1.0 : (at - _moves + 1).clamp(0.0, 1.0);
                    final words = from == null ? tiles.words : lerpDouble(from.words, tiles.words, moved)!;
                    return GridView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.all(pad),
                    gridDelegate: TileGridDelegate(tiles, from: from, t: moved),
                    itemCount: order.length + (joins ? 1 : 0),
                    itemBuilder: (context, i) {
                      if (i == order.length) {
                        final incoming = _acrossCard(context, across!, body, words);
                        return selection.active ? IgnorePointer(child: Opacity(opacity: .5, child: incoming)) : incoming;
                      }
                      final sl = order[i];
                      if (media) {
                        final live = c.boothConnected && c.onAirItem == item;
                        if (mediaHere) {
                          final retake = freshTake && currentCard && (!clipEdited || savedMedia);
                          final target = playing != null && live && !retake
                              ? Target(a.presentationId, 0, [goSlide(a.presentationId, 0)], item: item)
                              : destination;
                          final tile = retake && clipEdited ? it : displayed!;
                          final tally = pending?.item == item && c.sentShowing.value ? Tally.sent
                              : retake && clipEdited ? Tally.none
                              : live ? Tally.live : next?.item == item ? Tally.next : Tally.none;
                          return _mediaMenu(context, tile, destination, _mediaTile(context,
                            tile, target!, tally, body, edited: clipEdited && !retake,
                            saved: retake && clipEdited ? replacement ? s.clipNewFileLive : s.clipPlaySaved : null));
                        }
                        return _mediaMenu(context, displayed!, destination, SlideTile(
                          slide: sl,
                          count: 1,
                          tally: live ? Tally.live : (next?.item == item ? Tally.next : Tally.none),
                          pictureHeight: body,
                          icon: isVideo(displayed) ? MpIcons.film : MpIcons.image,
                          onPressed: c.liveControlsAvailable ? () => c.clickTarget(c.itemTarget(item!)!) : null,
                        ));
                      }
                      final Tally tally;
                      if (pending != null && c.sentShowing.value && pending.isSlide(id, i, item: item)) {
                        tally = Tally.sent;
                      } else if (currentSlide == i) {
                        tally = revisedPage ? Tally.revised : Tally.live;
                      } else if (c.boothConnected && onThis && a.slide == null && c.lastSlide == i) {
                        tally = Tally.cleared;
                      } else if (next != null && next.isSlide(id, i, item: item)) {
                        tally = Tally.next;
                      } else {
                        tally = Tally.none;
                      }
                      final target = c.slideTarget(item, id, i);
                      return selection.tile(i, LiveShade(active: widget.toolOpen && tally == Tally.none, card: true, child: SlideTile(
                        // Discard a held press if the card, page or click effect changes.
                        key: ValueKey((c.playlistId.value, target, sl.slide.id, selection.active, c.clickCues && c.cue.value != target)),
                        slide: sl,
                        count: order.length,
                        posters: _deckPosters,
                        background: background?.call(i),
                        tally: tally,
                        returns: c.hostsVerse && c.interruptedPage?.index == i,
                        badges: badges[i],
                        pictureHeight: from == null ? body : lerpDouble(from.body, body, moved),
                        words: tiles.words > MpFont.fsTile || words > MpFont.fsTile ? words : null,
                        onPressed: c.liveControlsAvailable ? () => selection.press(i, () => c.clickSlide(item, id, i)) : null,
                      )), actions: [
                        if (sl.enabled) ?cueAction(s, c, target),
                        if (canArrange) ObjectAction(s.orderForService, MpIcons.list, () => liveOrder!.value = card, tip: s.orderForServiceTip),
                        if (canEditLine(sl)) ...[
                          ObjectAction(s.editLyricsAction, MpIcons.pencil, () => widget.onEditSong!(location!, sl, false), tip: s.editLyricsAtSlideTip),
                          if (!sl.slide.hasLyricLanguages() && !it!.presentation.hasSlideRange())
                            ObjectAction(s.liveInsertAfter, MpIcons.plus, () => widget.onEditSong!(location!, sl, true), tip: s.insertSlideAfterTip),
                        ],
                        if (editable && widget.onAppearance != null)
                          ObjectAction(s.inspectorAppearance, MpIcons.image,
                            () => widget.onAppearance!(location.planId, location.itemId!), tip: s.liveCardAppearanceTip),
                      ]);
                    },
                  );
                  }));
                },
              ));
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: LayoutBuilder(builder: (context, area) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: LayoutBuilder(builder: (context, space) {
                        if (space.maxHeight < t.height(160)) return grid;
                        final inline = notLive && lyric && space.maxWidth >= 1040 * t.textScale && backToDeck == null;
                        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          ConstrainedBox(
                            constraints: BoxConstraints(maxHeight: space.maxHeight - t.height(76)),
                            child: LiveShade(active: widget.toolOpen, child: SingleChildScrollView(child: heading(inline))),
                          ),
                          Expanded(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            Expanded(child: grid),
                            if (widget.side != null) Container(width: widget.sideWidth, decoration: BoxDecoration(color: t.c.bgPanel,
                              border: Border(left: BorderSide(color: t.c.strokeRegion), top: BorderSide(color: t.c.strokeRegion))), child: widget.side),
                          ])),
                        ]);
                      })),
                      if (widget.drawer != null)
                        ConstrainedBox(constraints: BoxConstraints(maxHeight: area.maxHeight), child: widget.drawer),
                    ],
                  ))),
                  LiveNextCue(show: c, notesOnly: true),
                ],
              );
            }),
          ),
        ],
      ),
    );
  }

  /// The screens show the slide as it was. One press shows it as it is saved now.
  Widget _revised(BuildContext context, int? item, String id, int slide) {
    final c = widget.show, t = MpTheme.of(context), s = S.of(context);
    return Row(spacing: MpSpace.s2, children: [
      Expanded(child: Semantics(liveRegion: true, child: Text(s.slideTakeRevision(slide + 1), textAlign: TextAlign.end,
        maxLines: 2, overflow: TextOverflow.ellipsis, style: t.caption.copyWith(color: t.c.warn)))),
      if (c.liveControlsAvailable) MpButton(label: s.liveLyricsApply, tooltip: s.liveApplySavedTip, icon: MpIcons.monitor,
        onPressed: () => c.send(c.slideTarget(item, id, slide), explicit: true)),
    ]);
  }

  Widget _panelButton(CardPanel panel, MpIcons icon, String label, String tip, bool named) => MpButton(
    key: ValueKey(panel), icon: icon, kind: ButtonKind.ghost, large: true, selected: widget.panel == panel,
    label: named ? label : null,
    semanticLabel: label, tooltip: tip, onPressed: () => widget.onPanel!(panel),
  );

  /// The sizes S, M and L, and the cards that are not a row of slides: media and the pages of a reading.
  TileGrid _fixed(MpTheme t, BoxConstraints box, List<SlideRef> order, {required bool lyric, required bool media, required bool reading, required bool across}) {
    const gap = MpSpace.s3, pad = MpSpace.s3;
    final size = widget.tileSize.value == tileFit ? 1 : widget.tileSize.value - 1;
    final rows = lyric ? order.where((ref) => ref.slide.hasLyricLanguages()).fold<int>(0, (n, ref) {
      final lines = ref.text.split('\n').length;
      return lines > n ? lines : n;
    }) : 0;
    final widths = lyric && rows == 0 ? _lyricWidths : tileMinWidths;
    final min = (media ? 276.0 : widths[size] + (rows > 0 ? 42 : 0)) * t.textScale;
    final cols = reading ? 1 : ((box.maxWidth - 2 * pad + gap) / (min + gap)).floor().clamp(1, media ? 2 : 12);
    final w = (box.maxWidth - 2 * pad - (cols - 1) * gap) / cols;
    final caption = t.height(28) + 2;
    // Fit both media cards above the service strip. Letterbox the
    // pictures, preserving the caption and full-size hit targets.
    final half = (box.maxHeight - 2 * pad - gap) / 2 - caption;
    final lyricHeight = t.height(80.0 + 12 * size) + 24 * (t.textScale - 1);
    final body = reading ? t.twoLines(72) : rows > 0 ?
        (rows.clamp(2, 8) * t.tile.fontSize! * t.tile.height! + 36 + 10 * size) * t.textScale :
        lyric ? (cols == 1 ? half.clamp(t.twoLines(52), lyricHeight) : lyricHeight)
        : media && across && cols == 1 && half >= 72 ? half.clamp(0.0, w * 9 / 16) : w * 9 / 16;
    return TileGrid(cols: cols, width: w, body: body, caption: caption, gap: gap, fits: false);
  }

  Widget _savedMedia(BuildContext context, PlaylistItem card, Target target) {
    final c = widget.show;
    final s = S.of(context);
    final t = MpTheme.of(context);
    final index = target.item!;
    final plan = c.playlist!;
    final segment = c.segmentOf(index)?.media;
    final last = segment != null && c.followingCard(plan.items, index, segment, withinSegment: true, live: true) == null;
    final p = card.media.playback;
    final playing = c.air.value.playingMedia!;
    final replacement = playing.path != card.media.path;
    String time(int ms) => clipTime(ms, precise: true, separator: s.localeName == 'id' ? ',' : '.');
    final summary = [
      if (replacement) s.clipReplacement(mediaFileName(card.media.path)),
      if (isVideo(card)) s.clipSavedRange(time(p.startMs), p.hasEndMs() ? time(p.endMs) : s.clipToEnd)
      else s.segMediaSaved,
      mediaTiming(s, card.media, segment, lastInSegment: last),
      if (p.hasVolumePercent() || playing.playback.hasVolumePercent())
        p.hasVolumePercent() && p.volumePercent == 0 ? s.clipMuted : s.segVolumeLabel(p.hasVolumePercent() ? p.volumePercent : 100),
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(MpSpace.s3, 0, MpSpace.s3, MpSpace.s1),
      child: LayoutBuilder(builder: (context, box) {
        final stack = box.maxWidth < 388 * t.textScale;
        final info = MpTooltip(message: summary, onlyWhenClipped: true, child: Semantics(
          liveRegion: true, child: Text(summary, style: t.label, maxLines: 3, overflow: TextOverflow.ellipsis),
        ));
        final take = MpButton(
          label: replacement ? s.clipNewFileLive : s.clipPlaySaved, large: true, wrapLabel: true,
          tooltip: replacement ? s.clipNewFileLiveTip : s.clipPlaySavedTip,
          onPressed: !c.liveControlsAvailable || c.pending.value != null ? null : () {
            if (c.onAirItem != index || c.air.value.playingMedia != playing || !identical(plan, c.playlist) ||
                !c.liveControlsAvailable || c.pending.value != null) {
              return;
            }
            c.send(target, explicit: true);
          },
        );
        if (stack) {
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            info, const SizedBox(height: MpSpace.s1), take,
          ]);
        }
        return Row(children: [Expanded(child: info), const SizedBox(width: MpSpace.s2), take]);
      }),
    );
  }

  Widget _mediaMenu(BuildContext context, PlaylistItem item, Target? target, Widget child) {
    final s = S.of(context), c = widget.show;
    final planId = c.playlistId.value;
    final command = target?.commands.firstOrNull;
    return ObjectMenu(actions: [
      if (target?.item != null) ?cueAction(s, c, target, wholeCard: true),
      if (widget.onAppearance != null && planId != null && command != null && command.hasGoItemId() &&
          item.media.standalone && c.core.protocolMinor >= 24 && c.liveControlsAvailable)
        ObjectAction(s.inspectorAppearance, MpIcons.image, () => widget.onAppearance!(planId, command.goItemId), tip: s.liveCardAppearanceTip),
      if (widget.onReview != null && planId != null && command != null && command.hasGoItemId())
        ObjectAction(s.inspectorItem, MpIcons.pencil, () => widget.onReview!(planId, command.goItemId), tip: s.inspectorItemTip),
    ], child: child);
  }

  Widget _mediaTile(BuildContext context, PlaylistItem item, Target target, Tally tally, double? height,
      {bool edited = false, String? saved}) {
    final s = S.of(context);
    final c = widget.show;
    final media = item.media;
    final name = itemLabel(item);
    final library = c.lib.value;
    final posterKey = (media.path, media.playback.startMs);
    final video = isVideo(item);
    final aspect = screenAspect(multiviewScreens(c.lib.value).$1);
    final live = tally == Tally.live ? c.liveSegment.value : null;
    final rules = live?.media ?? c.segmentOf(target.item)?.media;
    final last = live == null && rules != null && target.item != null &&
        c.followingCard(c.playlist!.items, target.item!, rules, withinSegment: true, live: true) == null;
    final follows = !media.hasPlayback() || media.playback.onEnd == MediaEnd.MEDIA_END_INHERIT;
    final atEnd = live != null && (video || live.media.advance) && !live.advancing && !(live.media.advance && live.media.repeat) && live.nextItemId.isEmpty &&
        (follows ? live.media.advance : media.playback.onEnd == MediaEnd.MEDIA_END_NEXT);
    final meta = !media.standalone ? '' : [
      if (live?.paused == true) live!.hasSecondsLeft() ? s.segSecondsLeft(live.secondsLeft) : s.segAdvancePaused
      else if (atEnd) c.naturalNext == null ? s.endOfPlaylist : s.segLast
      else if (c.core.protocolMinor >= 22)
        mediaTiming(s, media, rules, lastInSegment: last)
      else if (video) endLabel(s, media.playback.onEnd),
      if (video && media.playback.hasVolumePercent() && media.playback.volumePercent == 0) s.clipMuted,
    ].join(' · ');
    final title = itemMeta(s, item, c);
    return MpCard(
      title: title, subtitle: saved ?? (tally == Tally.live && meta.isNotEmpty ? meta : name),
      tally: tally, pictureHeight: height,
      semanticLabel: [
        if (tally == Tally.live) Standby.of(context) ?? s.live,
        if (tally == Tally.next) s.next,
        title, name, ?saved, if (meta.isNotEmpty) meta, if (tally == Tally.live && media.standalone && video) edited ? s.clipReplayLive : s.videoAgain,
      ].join(', '),
      onPressed: c.liveControlsAvailable && (saved == null || c.pending.value == null)
          ? () => c.clickTarget(target) : null,
      picture: Center(child: AspectRatio(aspectRatio: aspect, child: MediaPreview(
        core: c.core, path: media.path, at: media.playback.startMs, fill: media.playback.fill,
        initial: _posters[posterKey],
        onLoaded: (poster) {
          if (poster == null || !identical(_library, library)) return;
          _posters[posterKey] = poster;
          if (_posters.length > 12) _posters.remove(_posters.keys.first);
        },
        retry: false, label: name,
      ))),
    );
  }

  /// A laptop card: the tile that takes it, beside how the speaker connects.
  Widget _laptopBody(BuildContext context, PlaylistItem it, Target? target, Tally tally) {
    final t = MpTheme.of(context);
    return ColoredBox(color: t.c.bgBase, child: LayoutBuilder(builder: (context, box) {
      final tile = ConstrainedBox(constraints: BoxConstraints(maxWidth: 420 * t.textScale),
        child: _laptopTile(context, it, target, tally, null, status: false));
      final connect = LaptopConnect(show: widget.show, onBoothAccess: widget.onBoothAccess);
      return SingleChildScrollView(
        padding: const EdgeInsets.all(MpSpace.s3),
        child: box.maxWidth >= 600 * t.textScale
            ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Flexible(child: tile),
                const SizedBox(width: MpSpace.s4),
                SizedBox(width: 280 * t.textScale, child: connect),
              ])
            : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                tile, const SizedBox(height: MpSpace.s3), connect,
              ]),
      );
    }));
  }

  // Beside the laptop panel the tile leaves the status to it; as the next card it carries the status itself.
  Widget _laptopTile(BuildContext context, PlaylistItem it, Target? target, Tally tally, double? height,
      {bool status = true}) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final c = widget.show;
    final name = itemLabel(it, c.lib.value.presentations);
    final p = widget.previews;
    return Watch([c.laptop, ?p?.textures, ?p?.pictures], (context) {
      final value = c.laptop.value;
      final (state, details) = laptopState(s, value);
      final line = status ? details : null;
      // The picture the card takes (Previews.laptopPreview). A dropped laptop keeps its last one.
      final texture = p?.textures.value[Previews.laptopPreview];
      final jpeg = p?.pictures.value[Previews.laptopPreview];
      return MpCard(
        // Beside the laptop panel the state is already there: the card shows its name only.
        title: status ? state : name, subtitle: status ? name : '', tally: tally, pictureHeight: height,
        semanticLabel: [if (tally == Tally.live) Standby.of(context) ?? s.live, if (tally == Tally.next) s.next, name, state, ?line].join(', '),
        onPressed: c.liveControlsAvailable && target != null ? () => c.clickTarget(target) : null,
        picture: Stack(fit: StackFit.expand, children: [
          if (texture != null || jpeg != null)
            Center(child: AspectRatio(
                aspectRatio: p!.aspect(Previews.laptopPreview, fallback: screenAspect(multiviewScreens(c.lib.value).$1)),
                child: texture != null
                    ? Texture(textureId: texture, filterQuality: FilterQuality.medium)
                    : BrowserPicture(jpeg: jpeg!, label: name)))
          else
            Padding(
              padding: const EdgeInsets.all(MpSpace.s2),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                MpIcon(MpIcons.laptop, size: 32, color: t.c.text2),
                if (line != null) ...[
                  const SizedBox(height: MpSpace.s1),
                  Text(line, style: t.caption, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis),
                ],
              ]),
            ),
          Positioned(right: MpSpace.s0, bottom: MpSpace.s0,
            child: LaptopLinkMark(state: value?.state ?? LaptopState.LAPTOP_STATE_WAITING)),
        ]),
      );
    });
  }

  /// The next card keeps the usual number column. Its title replaces the group.
  Widget _acrossCard(BuildContext context, Target next, double? pictureHeight, double words) {
    final c = widget.show;
    final item = next.item == null ? null : c.playlist?.items.elementAtOrNull(next.item!);
    if (next.item != null && item == null) return const SizedBox.shrink();
    if (item != null && item.hasMedia()) return _mediaTile(context, item, next, Tally.next, pictureHeight);
    if (item != null && item.hasLaptop()) return _laptopTile(context, item, next, Tally.next, pictureHeight);
    final order = c.orderOf(next.item, next.presentationId);
    final sl = next.index < order.length ? order[next.index] : null;
    if (sl == null) return const SizedBox.shrink();
    final library = c.lib.value.presentations;
    final doc = c.doc(next.presentationId);
    final name = item == null ? library[next.presentationId]?.name ?? '' : itemLabel(item, library);
    return SlideTile(
      slide: sl,
      count: order.length,
      posters: _deckPosters,
      background: doc == null || _loadingLooks ? null : _backgrounds.cards(c, widget.setup, next.item, doc, order)(next.index),
      tally: Tally.next,
      nextTitle: name.isEmpty ? null : name,
      pictureHeight: pictureHeight,
      words: words > MpFont.fsTile ? words : null,
      onPressed: c.liveControlsAvailable ? () => c.clickTarget(next) : null,
    );
  }
}

/// Beside the song title: the slides show the automatic background because this camera sends nothing.
class _MissingCamera extends StatelessWidget {
  const _MissingCamera({required this.core, required this.setup});
  final Core core;
  final SetupController? setup;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(valueListenable: CameraPicture.missing, builder: (context, missing, _) {
    final path = missing.where((camera) => camera.$1 == core).firstOrNull?.$2, open = setup?.openSettings;
    if (path == null || open == null) return const SizedBox.shrink();
    final s = S.of(context);
    return MpButton(label: s.healthCamera(churchBackground(path, setup?.looks.value?.backgrounds ?? const [])?.name ?? s.setCameras),
      icon: MpIcons.warn, iconColor: MpTheme.of(context).c.warn, kind: ButtonKind.ghost, large: true,
      tooltip: s.camMissingTip, onPressed: () => open('cameras'));
  });
}

class _SongParts extends StatelessWidget {
  const _SongParts({required this.show, required this.item, required this.id, required this.order, required this.live, this.onMenu, this.onOrder, this.notice});
  final VoidCallback? onOrder;

  /// Stands in the place of the hint.
  final Widget? notice;
  final ShowController show;
  final ValueChanged<bool>? onMenu;
  final int? item, live;
  final String id;
  final List<SlideRef> order;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final parts = songParts(order, live, jumpFrom: show.pendingSection(item, id));
    final explain = notice != null || !show.clickCues &&
        parts.any((part) => part.slide != null && show.canPrepare(show.slideTarget(item, id, part.slide!)));
    final help = notice ?? Text(s.liveSongPointer, style: t.caption, textAlign: TextAlign.end);
    if (parts.length < 2) {
      return !explain ? const SizedBox.shrink() : Padding(
        padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3), child: help,
      );
    }
    String hint(SongPart part) {
      final slide = part.slide;
      if (slide == null) return s.orderUnavailableSection;
      if (!show.liveControlsAvailable) return '';
      final target = show.slideTarget(item, id, slide);
      return [
        if (show.clickCues && show.cue.value != target)
          show.canPrepare(target) ? s.liveClickToCue : s.deckClickTwice
        else s.liveSectionFromSlide(slide + 1),
        if (part.key != null && !show.needsClick(target)) s.livePartKey(part.key!),
      ].join('\n');
    }
    VoidCallback? jump(int? index, [VoidCallback? close]) {
      if (index == null || !show.liveControlsAvailable) return null;
      return () {
        close?.call();
        if (show.liveControlsAvailable) show.clickSlide(item, id, index);
      };
    }

    List<ObjectAction> actions(int? index) {
      final s = S.of(context);
      final target = index == null ? null : show.slideTarget(item, id, index);
      return [
        ?cueAction(s, show, target),
        if (onOrder != null) ObjectAction(s.orderForService, MpIcons.list, onOrder!, tip: s.orderForServiceTip),
      ];
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3, vertical: MpSpace.s1),
      child: LayoutBuilder(builder: (context, box) {
        // Keep the section targets in place when LIVE moves. Tighten spacing
        // first, then put only whole sections beyond the edge in the menu.
        final target = t.height(MpHeight.controlLg);
        final painter = TextPainter(
          textDirection: Directionality.of(context), textScaler: MediaQuery.textScalerOf(context), maxLines: 1,
        );
        var normal = -MpSpace.s1;
        var tight = -MpSpace.s0;
        var visible = 0;
        for (final part in parts) {
          painter
            ..text = TextSpan(text: part.first.partName, style: t.body)
            ..layout();
          final content = painter.width.ceilToDouble() + (part.first.color == null ? 0 : MpPartMark.width + MpSpace.s0) + 2;
          normal += MpSpace.s1 + (content + 2 * MpSpace.s1).clamp(target, double.infinity);
          tight += MpSpace.s0 + (content + 2 * MpSpace.s0).clamp(target, double.infinity);
          if (tight > box.maxWidth) break;
          if (tight + MpSpace.s0 + target <= box.maxWidth) visible++;
        }
        // Explain the two clicks before a jump, without moving any song parts.
        if (explain) {
          painter
            ..text = TextSpan(text: s.liveSongPointer, style: t.caption)
            ..layout();
        }
        final fitsHint = explain && normal + MpSpace.s3 + math.max(painter.width, notice == null ? 0 : 300 * t.textScale) <= box.maxWidth;
        painter.dispose();
        final compact = normal > box.maxWidth;
        if (tight <= box.maxWidth) visible = parts.length;
        final hidden = parts.skip(visible).toList();
        final sections = Row(spacing: compact ? MpSpace.s0 : MpSpace.s1, children: [
          for (final part in parts.take(visible))
            ObjectMenu(actions: actions(part.slide), child: Semantics(selected: part.active, child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: target, minHeight: target),
              child: MpTooltip(message: hint(part), child: MpChip(
                key: ValueKey((item, id, part.slide, show.clickCues && part.slide != null &&
                    show.cue.value?.isSlide(id, part.slide, item: item) != true)),
                compact: compact, label: part.first.partName,
                tint: part.first.color,
                leading: part.first.color == null ? null : MpPartMark(part.first.color!),
                outline: part.active ? t.c.live : null,
                onPressed: jump(part.slide),
              )),
            ))),
          if (fitsHint)
            Expanded(child: help),
          if (hidden.isNotEmpty)
            MpActionMenu(
              key: ValueKey((item, id)), label: S.of(context).moreSongParts, icon: MpIcons.more,
              large: true, alignRight: true, onVisibilityChanged: onMenu,
              items: (close) => [
                for (final (i, part) in hidden.indexed)
                  MpButton(
                    label: part.first.partName, tooltip: hint(part), kind: ButtonKind.ghost, large: true, expand: true, wrapLabel: true,
                    autofocus: i == 0, selected: part.active, trailingIcon: part.active ? MpIcons.check : null,
                    onPressed: jump(part.slide, close),
                  ),
              ],
            ),
        ]);
        if (!explain || fitsHint) return sections;
        return Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          sections, const SizedBox(height: MpSpace.s0), help,
        ]);
      }),
    );
  }
}

class LiveNextCue extends StatelessWidget {
  const LiveNextCue({super.key, required this.show, this.notesOnly = false, this.inEdit = false, this.typing = false,
    this.showShortcut = true, this.practice, this.onHidePractice});
  /// Offered beside Start until the operator has finished or hidden the practice.
  final VoidCallback? practice, onHidePractice;
  final bool typing, showShortcut;
  final bool inEdit;
  final bool notesOnly;
  final ShowController show;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    if (!show.boothConnected) {
      if (inEdit || notesOnly) return const SizedBox.shrink();
      return Align(alignment: Alignment.centerLeft, child: Text(
        s.cueReconnect, style: t.bodyStrong, maxLines: 2, overflow: TextOverflow.ellipsis,
      ));
    }
    final armed = show.cue.value;
    void cancelCue() {
      if (show.cue.value == armed) show.cue.value = null;
    }
    final crossing = show.afterBoundary;
    final next = crossing ?? show.next;
    final items = show.playlist?.items;
    final item = next?.item;
    final name = item != null && items != null && item < items.length
        ? itemLabel(items[item], show.lib.value.presentations)
        : show.lib.value.presentations[next?.presentationId]?.name ?? '';
    final nextNote = item == null ? '' : items?.elementAtOrNull(item)?.operatorNote ?? '';
    final air = show.air.value;
    final activeNote = air.item == null ? '' : show.lib.value.playlist(air.playlist)?.items.elementAtOrNull(air.item!)?.operatorNote ?? '';
    final operatorNote = nextNote.isNotEmpty ? nextNote : activeNote;
    final cue = next == null || next.presentationId.isEmpty ? null : show.gridOrder(item, next.presentationId).elementAtOrNull(next.index);
    final adv = show.advance.value;
    final segment = show.liveSegment.value;
    final natural = adv == null ? null : show.naturalNext;
    final wrapping = segment?.repeatingCard == true && air.item != null && natural?.item != air.item;
    final automatic = wrapping && show.playable(air.item!) ? show.itemTarget(air.item!)
        : adv == null ? null : show.automaticNext;
    final manual = adv != null && (show.cue.value != null || automatic?.item != natural?.item) && next != automatic;
    // A loop of one picture changes nothing on the screens.
    final stays = automatic?.item == air.item && automatic?.index == air.slide;
    final following = manual && !stays && automatic?.item != null ? items?.elementAtOrNull(automatic!.item!) : null;
    if (notesOnly) {
      final warn = following != null && (air.playingMedia != null || segment != null);
      if (operatorNote.isEmpty && !warn) return const SizedBox.shrink();
      return ColoredBox(color: t.c.bgRaised, child: Padding(
        padding: const EdgeInsets.symmetric(vertical: MpSpace.s1, horizontal: MpSpace.s3),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (warn)
            Text(adv?.afterVideo == true || air.playingMedia != null && isVideo(PlaylistItem(media: air.playingMedia))
                ? s.clipAutomaticTarget(itemLabel(following, show.lib.value.presentations)) : s.segTimedTarget(itemLabel(following, show.lib.value.presentations)),
              style: t.caption.copyWith(color: t.c.warn),
              maxLines: 2, overflow: TextOverflow.ellipsis),
          if (operatorNote.isNotEmpty)
            MpTooltip(message: operatorNote, child: Text(
              '${nextNote.isNotEmpty ? s.operatorNote : s.operatorNoteCurrent} · $operatorNote',
              style: t.caption, maxLines: 2, overflow: TextOverflow.ellipsis,
            )),
        ]),
      ));
    }
    if (next == null && items?.isNotEmpty != true && air.presentationId.isEmpty) return const SizedBox.shrink();
    final nextSegment = show.segmentOf(item);
    final group = cue?.partName ?? '';
    final generatedGroup = group == 'Slides' && show.doc(next?.presentationId ?? '')?.presentation.hasDeck() == true;
    final part = cue?.reading;
    final deck = cue?.deckPosition;
    final page = deck?.page ?? (next?.index ?? 0) + 1;
    final step = deck?.step;
    final pageLabel = [s.slideNumber(page), if (step != null) '${s.deckStepName} $step'].join(' · ');
    final compactPage = step == null ? '#$page' : '$page.$step';
    final details = [
      if (!generatedGroup && group != name && !name.startsWith('$group (')) group,
      if (part != null) s.readingPosition(part.page, part.part, cue!.group.slides.length)
      else if (cue != null && next != null) pageLabel,
      if (crossing == null && !manual && adv?.afterVideo == true) s.nextAfterVideo,
      if (crossing == null && !manual && adv?.seconds != null) s.nextIn('${adv!.seconds}s'),
    ].where((label) => label.isNotEmpty).join(' · ');
    final reported = air.preview;
    final plan = show.lib.value.rundown(air.playlist);
    final changed = reported != null && plan != null && plan.id == show.playlistId.value &&
        (plan.revision != reported.revision || reported.hasSlide() && next == null);
    final stop = show.pending.value != null ? s.liveSending : changed ? s.planCheckOld : s.endOfPlaylist;
    final description = next == null ? stop : [
      if (nextSegment != null && nextSegment.id != show.segmentOf(show.liveItem)?.id) nextSegment.name,
      name,
      if (item != null && items?.elementAtOrNull(item)?.hasMedia() == true) itemMeta(s, items![item], show),
      details,
    ].where((label) => label.isNotEmpty).join(' · ');
    // A repeated title can completely obscure the target slide in a narrow
    // window. Keep it when browsing, jumping to another card or in the tooltip.
    if (crossing != null && !inEdit) {
      final opened = item == null || show.viewed.value == item;
      // The action opens the card. Keep the first slide's group and number in
      // the tooltip so they cannot crowd the destination out of a small window.
      final destination = opened || nextSegment == null || name.isEmpty
          ? description : [nextSegment.name, name].where((part) => part.isNotEmpty).join(' · ');
      return Padding(
        padding: const EdgeInsets.only(right: MpSpace.s1),
        child: Row(children: [
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(opened ? (show.clickCues ? s.deckClickTwice : s.deckClickSlide) : s.deckClickOnly,
                style: t.caption, maxLines: 2, overflow: TextOverflow.ellipsis),
              MpTooltip(message: description, onlyWhenClipped: destination == description, child:
                Text(destination, style: t.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis)),
            ],
          )),
          if (show.cue.value != null)
            MpButton(key: ValueKey(armed), icon: MpIcons.x, large: true, kind: ButtonKind.quiet, tooltip: s.cancelCueTip,
              semanticLabel: s.liveCancelCue, onPressed: cancelCue),
          if (!opened) ...[
            const SizedBox(width: MpSpace.s1),
            MpButton(label: s.rdOpenCard, tooltip: s.rdOpenCardViewTip, large: true, onPressed: () {
              if (show.afterBoundary == crossing) show.viewed.value = item;
            }),
          ],
        ]),
      );
    }
    final starting = !inEdit && !air.serviceActive && (air.presentationId.isEmpty && show.liveItem == null ||
        show.liveSegment.value?.runEnded == true || show.run.value > 1 && show.place == null && show.done.value.isEmpty);
    final restoring = show.nextRestores;
    final sameCard = cue != null && next?.presentationId == air.presentationId && item == show.liveItem && (inEdit || show.viewingLive);
    final live = inEdit ? show.onAirRundown : null;
    final rundown = live != null && item != null && live.id != show.playlistId.value ? plan : live;
    final scope = rundown == null ? s.liveNextCue : rundownTitle(rundown);
    final currentPage = sameCard && part != null && air.slide != null
        ? show.orderOf(show.liveItem, air.presentationId).elementAtOrNull(air.slide!)?.reading?.page : null;
    final prepared = show.cue.value != null && show.cue.value == next;
    final preview = next == null || changed || prepared || inEdit || show.pending.value != null || adv != null
        ? null : reported;
    final clip = preview?.video == true && item != null ? items?.elementAtOrNull(item)?.media : null;
    final consequence = restoring ? [
      Standby.of(context) ?? s.cleared,
      if (reported?.restartsMusic == true) s.cueMusicAgain
      else if (segment?.musicActive == true && segment?.musicPaused != true) s.cueRestoreMusic,
    ].join(' · ') : preview == null ? null : preview.returning ? s.cueReturnStep : preview.video ? [
      s.cuePlayVideo, if (preview.hasSeconds()) serviceDuration(preview.seconds), if (preview.muted) s.clipMuted,
    ].join(' · ') : null;
    final heading = consequence ?? (prepared ? s.livePrepared : currentPage != null && !inEdit
        ? currentPage == part!.page ? s.readingKeep(currentPage) : s.readingChange
        : !inEdit || rundown == null ? s.liveNextCue : '${s.editNextOnAir} · $scope');
    final local = prepared && air.active;
    final fullHeading = local ? s.livePreparedLocal : heading;
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth >= 425 * t.textScale;
      // Reserve the title and slide number before spending space on the arrow.
      final compact = box.maxWidth < 244 * t.textScale;
      final gap = compact ? MpSpace.s0 : MpSpace.s1;
      return Padding(
        padding: EdgeInsets.only(right: gap),
        child: Row(children: [
          Expanded(child: LayoutBuilder(builder: (context, space) {
            final room = space.maxWidth / t.textScale;
            var target = description;
            var showingLine = false;
            var caption = consequence == null && !inEdit && room < 76 ? s.next : heading;
            if (preview?.returning == true && cue != null) {
              final position = group.characters.length > 18 ? '$pageLabel · ${_returnPart(cue)}' : details;
              target = [position, cue.text.split('\n').first.trim()].where((s) => s.isNotEmpty).join(' · ');
              showingLine = true;
            } else if (cue != null && next != null) {
              final measure = TextPainter(
                textDirection: Directionality.of(context), textScaler: MediaQuery.textScalerOf(context), maxLines: 1,
              );
              bool fits(String label, {bool small = false}) {
                measure
                  ..text = TextSpan(text: label, style: small ? t.label : t.bodyStrong)
                  ..layout(maxWidth: space.maxWidth);
                return !measure.didExceedMaxLines;
              }
              // Within the visible song, recognise the next line by its words.
              // Never displace a timer, a page change or another card's name.
              final doc = sameCard && !inEdit && part == null && adv == null && air.slide != null
                  ? show.cachedDoc(next.presentationId)?.presentation : null;
              final lyric = doc != null && (doc.library == 'Song' || doc.library == 'SING') && !doc.hasDeck();
              // The short heading before the words give way.
              if (local && fits(fullHeading, small: true)) caption = fullHeading;
              if (inEdit && !prepared && !fits(caption, small: true)) {
                final scoped = '${s.next} · $scope';
                caption = fits(scoped, small: true) ? scoped : s.editNextOnAir;
              }
              final position = [if (local) fullHeading, heading, if (heading == s.liveNextCue) s.next]
                  .map((start) => '$start · $details')
                  .where((line) => fits(line, small: true)).firstOrNull;
              final words = lyric && position != null ? cue.text.split('\n').first.trim() : '';
              if (words.isNotEmpty) {
                showingLine = true;
                caption = position!;
                target = words;
              } else if (inEdit && sameCard && name.isNotEmpty && part == null && adv == null) {
                // The editor can show a different document. Keep the Live
                // card identifiable even when only two short lines fit.
                if (!fits(description)) {
                  target = fits('$name · $pageLabel') ? '$name · $pageLabel' : '$compactPage · $name';
                }
              } else if (sameCard && (part != null || room < (inEdit ? 230 : 188) || !fits(description))) {
                target = fits(details) ? details : part != null ? '${part.page}.${part.part}' : pageLabel;
                if (part == null && !fits(target)) target = compactPage;
              } else if (!sameCard && name.isNotEmpty && !fits(description)) {
                // On the first cue or across cards both the name and the
                // position matter. Keep the position out of the clipped title.
                final position = part == null ? pageLabel : '${part.page}.${part.part}';
                final short = part == null ? compactPage : position;
                if (fits('$name · $position')) {
                  target = '$name · $position';
                } else if (!inEdit) {
                  caption = fits('$caption · $position', small: true) ? '$caption · $position'
                      : fits('${s.next} · $short', small: true) ? '${s.next} · $short' : short;
                  target = name;
                } else {
                  target = '$short · $name';
                }
              }
              measure.dispose();
            }
            final brief = target != description;
            if (!inEdit && room < 56 && sameCard && part == null) {
              return MpTooltip(message: '$fullHeading · $description', excludeFromSemantics: true, child:
                previewText(target, (line) => Text(line, semanticsLabel: '$fullHeading. $description',
                  style: t.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis)));
            }
            Widget label(String line, String full) => MpTooltip(message: full, onlyWhenClipped: line == full, child: Text(
              line, semanticsLabel: line == full ? null : full,
              style: t.label.copyWith(color: next == null || !show.liveControlsAvailable ? t.c.text3 : restoring
                  ? Standby.of(context) == null ? t.c.text2 : t.c.warn : prepared || !inEdit ? t.c.next : t.c.text3),
              maxLines: 1, overflow: TextOverflow.ellipsis));
            return Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
              if (clip != null && clip.path.isNotEmpty && preview != null && !preview.muted)
                _VideoCueLabel(key: ValueKey((show.core, clip.path, clip.playback.startMs, preview.position)),
                  show: show, path: clip.path, start: clip.playback.startMs, builder: (poster) {
                    if (poster == null) return label(caption, heading);
                    final duration = mediaDuration(poster);
                    final end = clip.playback.hasEndMs() ? clip.playback.endMs : duration;
                    final text = [
                      s.cuePlayVideo,
                      if (end != null && end > clip.playback.startMs)
                        serviceDuration(((end - clip.playback.startMs) / 1000).ceil())
                      else if (preview.hasSeconds()) serviceDuration(preview.seconds),
                      poster.hasAudioTrack ? s.audio : s.clipNoAudio,
                    ].join(' · ');
                    return label(text, text);
                  })
              else label(caption, fullHeading),
              MpTooltip(message: description, onlyWhenClipped: !brief, child:
                previewText(target, (line) => Text(line, semanticsLabel: showingLine ? '$description. $target' : brief ? description : null,
                  style: t.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis))),
            ]);
          })),
          SizedBox(width: wide ? MpSpace.s3 : gap),
          // Beside Start, and only until the service starts.
          if (practice != null && starting && show.cue.value == null && box.maxWidth >= 640 * t.textScale) ...[
            MpButton(label: s.practiceOffer, icon: MpIcons.play, large: true, kind: ButtonKind.quiet, tooltip: s.helpPracticeTip, onPressed: practice),
            MpButton(icon: MpIcons.x, large: true, kind: ButtonKind.ghost, tooltip: s.practiceHideTip, semanticLabel: s.practiceHide, onPressed: onHidePractice),
            const SizedBox(width: MpSpace.s2),
          ],
          if (show.cue.value != null) ...[
            MpButton(key: ValueKey(armed), icon: MpIcons.x, label: box.maxWidth >= 640 * t.textScale ? s.liveCancelCue : null,
              large: true, kind: ButtonKind.quiet, tooltip: s.cancelCueTip,
              semanticLabel: s.liveCancelCue, onPressed: cancelCue),
            SizedBox(width: gap),
          ],
          ConstrainedBox(constraints: BoxConstraints(maxWidth: box.maxWidth - 2 * gap), child: MpButton(
            key: ValueKey((show.playlistId.value, next)), wrapLabel: compact,
            label: restoring ? s.cueRestoreStep : inEdit && wide ? s.liveAdvanceInEdit : starting ? s.liveStartCue : s.liveAdvanceCue,
            icon: compact ? null : MpIcons.arrowRight,
            keys: !wide || !showShortcut ? null : inEdit || typing ? keyName(Keys.advance) : s.spaceKey,
            keyCap: true,
            tooltip: restoring ? s.liveRestoreTip : showShortcut && (inEdit || typing) ? '${s.liveEditNextTip(keyName(Keys.advance))} · ${rundown == null ? '' : '$scope · '}$description'
                : starting ? s.liveStartTip : s.liveAdvanceTip,
            large: true,
            strong: true,
            kind: inEdit ? ButtonKind.quiet : ButtonKind.primary,
            onPressed: next == null || !show.liveControlsAvailable ? null : () {
              // A cue change between pointer-down and release must never send a different card.
              if ((!inEdit || show.air.value.active) && show.next == next && show.liveControlsAvailable) show.goNext();
            },
          )),
        ]),
      );
    });
  }
}

/// Never infer segment controls from the card being browsed. The core owns
/// the current timer, music and playback state, including remote changes.
/// Whether the media tools of the segment on air stand in the place of the strip.
bool segmentHasTools(ShowController show) {
  final state = show.liveSegment.value, link = show.core.link.value;
  if (show.core.protocolMinor < 22 || state == null || link == Link.lost || link == Link.connecting ||
      show.air.value.slide == null && !show.air.value.segmentOnAir) {
    return false;
  }
  final media = state.media;
  if (media.hasCountdown() || media.hasLogo() || media.musicTracks.isNotEmpty || media.backgroundPath.isNotEmpty ||
      state.advancing || state.paused || media.advance || state.repeatingCard) {
    return true;
  }
  final plan = show.lib.value.rundown(state.rundownId);
  final saved = plan?.segments.where((g) => g.id == state.segmentId).firstOrNull;
  return plan != null && !plan.archived && saved != null && show.air.value.playlist == plan.id &&
      saved.items.any((item) => item.id == state.itemId) &&
      (segmentLayersChanged(saved.media, media) || segmentTimingChanged(saved.media, media));
}

class SegmentBar extends StatelessWidget {
  const SegmentBar({super.key, required this.show, required this.fallback, this.onMenu});
  final ShowController show;
  final Widget fallback;
  final ValueChanged<bool>? onMenu;

  @override
  Widget build(BuildContext context) => Watch([show.air, show.core.link, show.lib, show.liveSegment, show.pending], (context) {
      final state = show.liveSegment.value;
      final link = show.core.link.value;
      if (show.core.protocolMinor < 22 || state == null || link == Link.lost || link == Link.connecting ||
          show.air.value.slide == null && !show.air.value.segmentOnAir) {
        return fallback;
      }
      final s = S.of(context);
      final t = MpTheme.of(context);
      final media = state.media;
      final enabled = show.liveControlsAvailable;
      final timer = state.countdown;
      final left = timer.remaining.ceil();
      final byClock = media.countdown.hasTargetMinute();
      final missingClock = media.hasCountdown() && media.countdown.followServiceStart && !byClock;
      final withTimer = media.hasCountdown() && !missingClock;
      final withTools = withTimer || media.hasLogo() || media.musicTracks.isNotEmpty || media.backgroundPath.isNotEmpty;
      final queue = media.musicTracks.length > 1;
      final canPause = state.advancing || state.paused;
      final plan = show.lib.value.rundown(state.rundownId);
      final saved = plan?.segments.where((g) => g.id == state.segmentId).firstOrNull;
      final latest = saved?.media;
      final card = saved?.items.where((item) => item.id == state.itemId).firstOrNull;
      final pending = plan != null && !plan.archived && saved != null && latest != null &&
          show.air.value.playlist == plan.id && card != null &&
          (segmentLayersChanged(latest, media) || segmentTimingChanged(latest, media));
      final controls = withTools || missingClock || canPause || media.advance || state.repeatingCard;
      if (!controls && !pending) return fallback;
      final features = segmentFeatures(s, show, media, live: state);
      final name = saved?.name.isNotEmpty == true ? saved!.name : s.segMedia;
      final clock = state.countdownVisible ? features.where((f) => f.part == SegmentPart.timer).firstOrNull : null;
      final others = features.where((f) => f != clock);
      Widget feature(SegmentFeature item, {bool compact = false}) {
        final time = item == clock;
        final label = time ? '${item.warning ? s.segTimerStopped : s.segTimer} · ${item.label}' : item.label;
        final caption = compact && item.part == SegmentPart.music && state.musicActive && state.musicPaused && !item.warning
            ? s.segMusicPausedShort : item.label;
        final color = item.warning ? t.c.warn : time ? t.c.text1 : t.c.text2;
        return MpTooltip(
          message: label, excludeFromSemantics: true,
          preview: SegmentPeek(show: show, saved: latest ?? media, live: state, feature: item),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            MpIcon(!item.warning ? item.part.icon : time || item.part == SegmentPart.sequence ? MpIcons.pause : MpIcons.warn,
              color: color, size: time ? 16 : 14),
            const SizedBox(width: MpSpace.s0),
            Flexible(child: Text(caption, semanticsLabel: item.part == SegmentPart.music && state.musicActive
                ? [label, ?segmentTrackName(state)].join(' · ') : label,
              style: (time ? t.subtitle : t.caption).copyWith(color: color, fontFeatures: const [FontFeature.tabularFigures()]))),
          ]),
        );
      }
      void send(SegmentControl_Action action) => show.controlSegment(state, action);
      final pause = state.paused ? s.segResumeAdvance : s.segPauseAdvance;
      final room = MediaQuery.sizeOf(context).width / t.textScale;
      final tools = Padding(
        padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3, vertical: MpSpace.s1),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: MpTooltipBoundary(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Flexible(child: MpTooltip(message: name, onlyWhenClipped: true,
                child: Text(name, style: t.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis))),
              if (clock != null) ...[const SizedBox(width: MpSpace.s2), feature(clock)],
            ]),
            if (others.isNotEmpty) LayoutBuilder(builder: (context, box) {
              // Keep the controls and the slide targets steady when music
              // pauses for a clip. The tooltip retains the full reason.
              final compact = others.length > 1 && box.maxWidth < 362 * t.textScale;
              return Wrap(spacing: MpSpace.s2, runSpacing: MpSpace.s0,
                children: [for (final item in others) feature(item, compact: compact)]);
            })
            else if (clock == null) Text(media.hasCountdown()
                ? state.hasCountdown() ? s.segTimerDone : s.segHiddenTimer
                : s.segLive, style: t.caption),
          ]))),
          const SizedBox(width: MpSpace.s1),
          if (canPause) SizedBox(width: room >= 1260 ? 228 * t.textScale : null, child: MpButton(
            icon: state.paused ? MpIcons.play : MpIcons.pause, large: true,
            label: room >= 1260 ? pause : null,
            kind: ButtonKind.quiet, tooltip: pause, semanticLabel: pause,
            onPressed: !enabled ? null : () => send(state.paused ? SegmentControl_Action.RESUME_ADVANCE : SegmentControl_Action.PAUSE_ADVANCE),
          )),
          if (withTools) ...[
            const SizedBox(width: MpSpace.s1),
            MpActionMenu(
              icon: MpIcons.layers, label: s.segControl, alignRight: true, large: true,
              trigger: room < 1210 ? null : (focus, toggle) => MpButton(
                focusNode: focus, label: s.segControl, tooltip: s.segControlTip, trailingIcon: MpIcons.chevron, large: true,
                kind: ButtonKind.quiet, onPressed: toggle,
              ),
              onVisibilityChanged: onMenu,
              items: (close) {
                Widget action(String label, String tip, SegmentControl_Action value, MpIcons icon, {bool first = false}) => MpButton(
                  label: label, tooltip: tip, icon: icon, kind: ButtonKind.ghost, expand: true, large: true, autofocus: first,
                  onPressed: !enabled ? null : () { close(); send(value); },
                );
                return [
                  if (withTimer) ...[
                    if (left > 0 && !byClock)
                      action(timer.running ? s.segPauseTimer : s.segResumeTimer, timer.running ? s.segPauseTimerTip : s.segResumeTimerTip,
                        timer.running ? SegmentControl_Action.PAUSE_TIMER : SegmentControl_Action.RESUME_TIMER,
                        timer.running ? MpIcons.pause : MpIcons.play, first: true),
                    action(byClock ? s.segClockRecheck : s.segRestartTimer, byClock ? s.segClockRecheckTip : s.segRestartTimerTip, SegmentControl_Action.RESTART_TIMER, MpIcons.reset,
                      first: left == 0 || byClock),
                    if (show.core.protocolMinor >= 47 && state.countdownHidden)
                      action(s.segShowTimer, s.segShowTimerTip, SegmentControl_Action.SHOW_TIMER, MpIcons.eye)
                    else if (state.countdownVisible || left > 0)
                      action(show.core.protocolMinor >= 47 ? s.segHideTimer : s.segEndTimer,
                        show.core.protocolMinor >= 47 ? s.segHideTimerTip : s.segEndTimerTip,
                        SegmentControl_Action.HIDE_TIMER, MpIcons.eyeOff),
                  ],
                  if (segmentTrackName(state) case final track? when state.musicActive && queue)
                    Padding(padding: const EdgeInsets.symmetric(horizontal: MpSpace.s2, vertical: MpSpace.s1),
                      child: MpTooltip(message: track, onlyWhenClipped: true, excludeFromSemantics: true,
                        child: Text('${s.segTrackLabel(state.trackIndex + 1, media.musicTracks.length)} · $track',
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: t.caption.copyWith(color: t.c.text2)))),
                  if (media.musicTracks.isNotEmpty)
                    action(state.musicActive ? s.segStopMusic : s.segPlayMusic, state.musicActive ? s.segStopMusicTip : s.segPlayMusicTip,
                      state.musicActive ? SegmentControl_Action.STOP_MUSIC : SegmentControl_Action.PLAY_MUSIC,
                      MpIcons.song, first: !withTimer),
                  if (state.musicActive && queue) ...[
                    action(s.segPreviousTrack, s.segPreviousTrackTip, SegmentControl_Action.PREVIOUS_TRACK, MpIcons.arrowLeft),
                    action(s.nextTrack, s.segNextTrackTip, SegmentControl_Action.NEXT_TRACK, MpIcons.arrowRight),
                  ],
                  if (media.hasLogo())
                    action(state.logoVisible ? s.segHideLogo : s.segShowLogo, state.logoVisible ? s.segHideLogoTip : s.segShowLogoTip,
                      state.logoVisible ? SegmentControl_Action.HIDE_LOGO : SegmentControl_Action.SHOW_LOGO,
                      MpIcons.image, first: !withTimer && media.musicTracks.isEmpty),
                  if (media.backgroundPath.isNotEmpty)
                    action(state.backgroundVisible ? s.segHideBackground : s.segShowBackground,
                      state.backgroundVisible ? s.segHideBackgroundTip : s.segShowBackgroundTip,
                      state.backgroundVisible ? SegmentControl_Action.HIDE_BACKGROUND : SegmentControl_Action.SHOW_BACKGROUND,
                      MpIcons.layers, first: !withTimer && media.musicTracks.isEmpty && !media.hasLogo()),
                ];
              },
            ),
          ],
        ]),
      );
      Widget panel(Widget child) => DecoratedBox(
        decoration: BoxDecoration(color: t.c.bgPanel, border: Border(bottom: BorderSide(color: t.c.strokeRegion))),
        child: child,
      );
      if (!pending) return panel(tools);

      final layers = segmentLayersChanged(latest, media);
      final timing = segmentTimingChanged(latest, media);
      final timerOnly = layers && !otherSegmentLayersChanged(latest, media);
      // Only an explicit take can start a new interval on a live card.
      // Never silently replace a file, restart a changed clip or bypass a
      // pending layer change. Edited media has its own review and take action.
      final index = show.onAirItem;
      final playing = show.air.value.playingMedia;
      final sameSource = card.hasMedia() ? playing != null && playing.path == card.media.path &&
          playing.hasPlayback() == card.media.hasPlayback() && playing.playback == card.media.playback
          : card.hasPresentation() && card.presentation.presentationId == show.air.value.presentationId;
      final fresh = show.core.protocolMinor >= 50;
      final page = fresh && card.hasPresentation() ? show.gridLiveSlide : null;
      final target = !layers && sameSource && !show.air.value.mediaFailed && index != null &&
          show.playlistId.value == plan.id
          ? page != null ? show.slideTarget(index, show.air.value.presentationId, page) : show.itemTarget(index)
          : null;
      final retake = target != null && target.commands.length == 1 &&
          (page != null ? target.commands.single.goSlide.itemId : target.commands.single.goItemId) == state.itemId;
      final canApply = layers && show.core.protocolMinor >= 28;
      final action = !layers ? (page != null ? s.segReplaySlide : s.segRestartCard)
          : !timerOnly ? s.segApplyNow : !latest.hasCountdown() ? s.segTimerRemove
          : media.hasCountdown() ? s.segTimerUpdate : s.segTimerStart;
      final summary = [
        if (layers) ...[
          if (saved.name.isNotEmpty) saved.name,
          if (latest.hasCountdown() && latest.countdown != media.countdown) segmentTimerLabel(s, latest.countdown)
          else s.segMedia,
          if (!canApply) s.segNextCard,
        ],
        if (timing && retake) ...[
          s.segMediaSaved,
          segmentTiming(s, latest, slides: true),
          if (latest.advance && latest.repeat) s.segRepeating,
        ] else if (timing) fresh ? s.segTimingOnSlide : s.segTimingNext,
      ].join(' · ');
      final ready = Padding(
        padding: const EdgeInsets.fromLTRB(MpSpace.s3, 0, MpSpace.s3, MpSpace.s1),
        child: Row(children: [
          MpIcon(timerOnly || !layers ? MpIcons.timer : MpIcons.layers, color: t.c.text2),
          const SizedBox(width: MpSpace.s1),
          Expanded(child: MpTooltip(message: summary, child: Semantics(
            liveRegion: true, label: '${s.segPending}. $summary', excludeSemantics: true,
            child: Text(summary, maxLines: canApply ? 2 : 3, overflow: TextOverflow.ellipsis, style: t.label),
          ))),
          if (canApply || retake) ...[
            const SizedBox(width: MpSpace.s2),
            ConstrainedBox(constraints: const BoxConstraints(maxWidth: 226), child: MpButton(
              wrapLabel: true, icon: timerOnly && !media.hasCountdown() ? MpIcons.play : null, label: action,
              destructive: layers && timerOnly && !latest.hasCountdown(),
              large: true, kind: ButtonKind.primary,
              tooltip: retake ? (page != null ? s.segReplaySlideHint : s.segRestartCardHint) : null,
              onPressed: !enabled || show.pending.value != null ? null : () {
                if (retake) {
                  final now = show.liveSegment.value;
                  if (show.onAirItem != index || now?.itemId != state.itemId || now?.started != state.started ||
                      page != null && show.gridLiveSlide != page ||
                      !identical(plan, show.lib.value.rundown(state.rundownId)) || show.pending.value != null ||
                      !show.liveControlsAvailable) {
                    return;
                  }
                  show.send(target, explicit: true);
                } else {
                  show.controlSegment(state, SegmentControl_Action.APPLY_MEDIA, revision: plan.revision);
                }
              },
            )),
          ],
        ]),
      );
      return panel(controls ? Column(mainAxisSize: MainAxisSize.min, children: [tools, ready])
          : Padding(padding: const EdgeInsets.only(top: MpSpace.s1), child: ready));
  });
}


/// Only inspect an upcoming clip once per visit. Never delay a take for metadata.
class _VideoCueLabel extends StatefulWidget {
  const _VideoCueLabel({super.key, required this.show, required this.path, required this.start, required this.builder});
  final ShowController show;
  final String path;
  final int start;
  final Widget Function(MediaPoster?) builder;
  @override
  State<_VideoCueLabel> createState() => _VideoCueLabelState();
}

class _VideoCueLabelState extends State<_VideoCueLabel> {
  late final _poster = loadPoster(widget.show.core, widget.path, at: widget.start);
  @override
  Widget build(BuildContext context) => FutureBuilder<MediaPoster?>(
    future: _poster, builder: (_, snapshot) => widget.builder(snapshot.data),
  );
}

/// The video on air that plays once (the opening countdown, an announcement video): its name, where it
/// is and how long it runs, and Start again. shortcut: no pause, the renderer cannot hold a video yet.
class _VideoLine extends StatelessWidget {
  const _VideoLine({required this.show, required this.order, required this.edited});
  final ShowController show;
  final List<SlideRef> order;
  final bool edited;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final c = show;
    return ValueListenableBuilder<(int, int)?>(
      valueListenable: c.video,
      builder: (context, v, _) {
        final a = c.air.value;
        if (v == null || a.slide == null) return const SizedBox.shrink();
        final (at, length) = v;
        final separator = s.localeName == 'id' ? ',' : '.';
        final total = clipTime(length, precise: true, separator: separator);
        final short = length < 10000;
        final position = length > 0 && at >= length ? s.segmentDone : clipTime(at, precise: short, separator: separator) +
            (short && at % 1000 == 0 ? '${separator}0' : '');
        final sl = a.slide! < order.length ? order[a.slide!] : null;
        final media = a.playingMedia;
        final ending = media == null || length <= 0 || length - at > 5000 ? null :
            c.advance.value != null ? s.nextAfterVideo :
            media.playback.onEnd == MediaEnd.MEDIA_END_LOOP ? s.clipLoop : s.clipHold;
        return Padding(
          padding: const EdgeInsets.fromLTRB(MpSpace.s3, 0, MpSpace.s3, MpSpace.s1),
          child: Row(
            children: [
              MpButton(
                icon: MpIcons.reset,
                tooltip: edited ? s.clipReplayLive : s.videoAgain, large: true,
                onPressed: c.liveControlsAvailable ? () => c.send(a.playingMedia == null
                    ? c.slideTarget(c.liveItem, a.presentationId, a.slide!)
                    : Target(a.presentationId, 0, [goSlide(a.presentationId, 0)], item: c.liveItem)) : null,
              ),
              const SizedBox(width: MpSpace.s2),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (a.playingMedia == null) Row(
                      children: [
                        Flexible(child: Text(sl?.partName ?? '', style: t.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis)),
                        const SizedBox(width: MpSpace.s1),
                        Text(s.videoOf(a.slide! + 1, order.length), style: t.caption),
                      ],
                    ),
                    Row(
                      children: [
                        Text(position, style: t.caption.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
                        const SizedBox(width: MpSpace.s2),
                        Expanded(
                          child: Container(
                            height: 4,
                            decoration: BoxDecoration(color: t.c.stroke, borderRadius: BorderRadius.circular(2)),
                            child: FractionallySizedBox(
                              alignment: Alignment.centerLeft,
                              widthFactor: length <= 0 ? 0 : (at / length).clamp(0.0, 1.0),
                              child: Container(decoration: BoxDecoration(color: t.c.text1, borderRadius: BorderRadius.circular(2))),
                            ),
                          ),
                        ),
                        const SizedBox(width: MpSpace.s2),
                        if (ending != null) ...[
                          Flexible(child: Text(ending, style: t.caption, maxLines: 1, overflow: TextOverflow.ellipsis)),
                          const SizedBox(width: MpSpace.s1),
                        ],
                        Text(total, style: t.caption.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
