import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../api/client.dart' show Link;
import '../api/pb/api.pb.dart' hide Align;
import '../design/icons.dart';
import '../design/layout.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../edit/rundown_details.dart';
import '../l10n/strings.dart';
import '../plan/check.dart' show cardIssueLabels;
import '../plan/materials.dart';
import '../plan/plan.dart' show PlanController;
import '../plan/plan.dart' as media_path show isVideo;
import '../state/rundown.dart';
import '../state/show.dart';
import '../state/slides.dart' show arrangementTitle, deckPageCount;
import 'keys.dart' show Keys;
import 'laptop.dart' show laptopShort;
import 'segment_status.dart';
import 'service_map.dart';
import 'slides_pane.dart' show segmentHasTools;
import 'slide_tile.dart' show OnAirTag, Standby;

part 'object_menu.dart';
part 'service_timing.dart';

MpIcons itemIcon(PlaylistItem it, Lib lib, {String? category}) {
  if (it.hasMedia()) return isVideo(it) ? MpIcons.film : MpIcons.image;
  if (it.hasLaptop()) return MpIcons.laptop;
  if (it.hasHeader()) return MpIcons.header;
  final library = lib.presentations[it.presentation.presentationId]?.library ?? category;
  return switch (library) {
    'Song' || 'SING' => MpIcons.song,
    'Ayat' => MpIcons.book,
    'Liturgi' => MpIcons.list,
    'Teks rundown' => MpIcons.text,
    'PPT' => MpIcons.layers,
    'Media' => MpIcons.image,
    _ => MpIcons.doc,
  };
}

/// Rebuilds [builder] when any of [listenables] changes.
class Watch extends StatelessWidget {
  const Watch(this.listenables, this.builder, {super.key});
  final List<Listenable> listenables;
  final WidgetBuilder builder;
  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: Listenable.merge(listenables), builder: (context, _) => builder(context));
}

/// Where the temporary item ("Not in rundown") is listed: after the core's place in the rundown,
/// where it plays.
int tempRowAt(ShowController c) => ((c.place ?? -1) + 1).clamp(0, c.playlist?.items.length ?? 0);

/// The temporary item as a rundown row would hold it.
PlaylistItem tempItem(ShowController c) =>
    PlaylistItem(presentation: PresentationItem(name: c.lib.value.presentations[c.temp.value]?.name ?? '', presentationId: c.temp.value));

/// A media item that is a video (by its file's extension).
bool isVideo(PlaylistItem it) => media_path.isVideo(it.media.path);

/// What a rundown row says under the name: "Lyrics · 8 slides · 9Ags", "Video", "Not in the library".
String itemMeta(S s, PlaylistItem it, ShowController show, {int? slides, String? cardId, bool showKind = true}) {
  if (it.hasMedia()) {
    if (!it.media.standalone) return s.background;
    return isVideo(it) ? s.kindVideo : s.kindPicture;
  }
  if (it.hasLaptop()) return laptopShort(s, show.laptopLink.value);
  if (!it.hasPresentation()) return '';
  final item = show.pendingSongOrder(show.playlistId.value, cardId, it.presentation.presentationId) ?? it.presentation;
  final sum = show.lib.value.presentations[item.presentationId];
  if (sum == null) return show.receivingCanva(item.presentationId) ? s.canvaSyncing : s.notInLibrary;
  final kind = switch (sum.library) {
    'Song' || 'SING' => s.kindLyrics,
    'Ayat' => s.kindScripture,
    _ => null,
  };
  final doc = show.cachedDoc(item.presentationId);
  if (sum.library == 'PPT' && item.hasSlideRange()) {
    if (doc == null) return s.libraryDecks;
    final pages = doc.orderForItem(item).where((ref) => ref.enabled);
    if (item.slideRange.slideOrder.isNotEmpty) return s.slides(deckPageCount(pages.toList()));
    if (pages.isNotEmpty) {
      final from = pages.first.pageNumber, to = pages.last.pageNumber;
      return from == to ? s.planSlide(from) : s.deckExcerpt(from, to);
    }
  }
  if (doc != null && doc.presentation.liturgyScreenId.isNotEmpty) {
    final order = doc.orderForItem(item);
    return s.readingSummary(order.where((r) => r.reading?.part == 1).length, order.length);
  }
  // Keep the rail short. The inspector shows the full sequence.
  final name = item.groupOrder.isEmpty && item.hasArrangement()
      ? arrangementTitle(doc?.presentation.arrangements.where((a) => a.id == item.arrangement).firstOrNull)
      : null;
  return [
    if (showKind && kind != null) kind,
    s.slides(slides ?? (doc == null ? sum.slides : deckPageCount(doc.orderForItem(item)))),
    ?name,
  ].join(' · ');
}

/// The left rail in Live: the rundown grouped by segment, in playing order. Done segments fold away;
/// the item on air carries LIVE, the item Space goes to next carries NEXT, finished items a check.
/// Click or Up/Down shows an item's slides without sending anything; Enter or a double click cues its
/// first slide (browsing is not cueing).
class RundownRail extends StatefulWidget {
  const RundownRail({super.key, required this.show, required this.reveal, this.onPicking, this.materials, this.checks, this.onReview, this.onOrder,
    this.addActions, this.onAppearance});
  final List<ObjectAction> Function(String plan, String segment)? addActions;
  final void Function(String plan, String item)? onAppearance;
  final ValueChanged<int>? onOrder;
  final PlanMaterials? materials;

  /// The check whose result Readiness shows. Its marks are on the cards, as in Edit.
  final PlanController? checks;
  final ValueChanged<String>? onReview;
  final ShowController show;
  final ValueChanged<bool>? onPicking;

  /// Opens a segment and scrolls it into view.
  final ValueNotifier<int?> reveal;

  @override
  State<RundownRail> createState() => _RundownRailState();
}

// A card inserted above a segment changes every following header index.
// Only legacy playlists need the position as a fallback.
typedef _SegmentId = (String?, Object);

class _RundownRailState extends State<RundownRail> {
  final _nodes = <int, FocusNode>{};
  final _tempNode = FocusNode(debugLabel: 'not in rundown');
  final _segKeys = <_SegmentId, GlobalKey>{};

  final _open = <_SegmentId, bool>{};

  _SegmentId _segmentId(int k, SegmentView group, Rundown? rundown) {
    final id = rundown?.segments.elementAtOrNull(k)?.id;
    return (widget.show.playlistId.value, id != null && id.isNotEmpty ? id : group.header ?? -1);
  }

  FocusNode _node(int i) => _nodes.putIfAbsent(i, () => FocusNode(debugLabel: 'rundown item $i'));
  GlobalKey _segKey(_SegmentId k) => _segKeys.putIfAbsent(k, GlobalKey.new);

  @override
  void initState() {
    super.initState();
    widget.reveal.addListener(_revealSegment);
  }

  @override
  void dispose() {
    widget.reveal.removeListener(_revealSegment);
    for (final n in _nodes.values) {
      n.dispose();
    }
    _tempNode.dispose();
    super.dispose();
  }

  (String?, int, Size, double, Locale, int)? _followed;
  late int _lastReveal = widget.show.revealLive.value;

  // Follow a change of card or window size, never an individual slide or
  // timer tick. Leave the list alone while the operator browses elsewhere.
  void _followLive(BuildContext context, ShowController c, int? live) {
    if (live == null || !c.viewingLive) {
      _followed = null;
      return;
    }
    final target = (c.playlistId.value, live, MediaQuery.sizeOf(context), MpTheme.of(context).textScale,
        Localizations.localeOf(context), c.revealLive.value);
    if (_followed == target) return;
    _followed = target;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _followed != target || !c.viewingLive || c.onAirItem != live) return;
      final row = _nodes[live]?.context;
      if (row == null) return; // The operator folded this segment.
      final position = Scrollable.of(row).position;
      if (position.isScrollingNotifier.value) return;
      final object = row.findRenderObject()!;
      position.ensureVisible(object, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
      position.ensureVisible(object, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart);
    });
  }

  void _revealSegment() {
    final k = widget.reveal.value;
    if (k == null) return;
    widget.reveal.value = null;
    final segs = segmentStates(widget.show, S.of(context).segmentUntitled);
    if (k < 0 || k >= segs.length) return;
    final c = widget.show;
    final id = _segmentId(k, segs[k].$1, c.lib.value.rundown(c.playlistId.value));
    setState(() => _open[id] = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _segKeys[id]?.currentContext;
      if (ctx != null) Scrollable.ensureVisible(ctx, alignment: 0, duration: Duration.zero);
    });
  }

  bool _isOpen(_SegmentId id, SegState st, int k, int? current, bool roomy) =>
      _open[id] ?? (st != SegState.done && st != SegState.skipped && (roomy || current == null || k <= current + 1));

  /// Up and Down over the items and the temporary row. Positions: item i is 2i+1, the temporary row
  /// sits at 2 * tempRowAt, so it falls between the items it is listed between. A closed segment opens
  /// when the step lands in it.
  void _step(int? from, int dir) {
    final c = widget.show;
    final items = c.playlist?.items ?? const <PlaylistItem>[];
    final temp = c.temp.value == null ? null : 2 * tempRowAt(c);
    bool ok(int p) => p == temp || (p.isOdd && playableItem(items[p ~/ 2]));
    if (from == null && temp == null) return;
    var p = from == null ? temp! : 2 * from + 1;
    do {
      p += dir;
    } while (p >= 0 && p <= 2 * items.length && !ok(p));
    if (p < 0 || p > 2 * items.length) return;
    if (p == temp) {
      c.viewed.value = null;
      _tempNode.requestFocus();
      return;
    }
    final i = p ~/ 2;
    final groups = segmentsOf(items, untitled: '');
    final k = groups.indexWhere((g) => g.items.contains(i));
    if (k >= 0) {
      final id = _segmentId(k, groups[k], c.lib.value.rundown(c.playlistId.value));
      if (_open[id] != true) setState(() => _open[id] = true);
    }
    c.viewed.value = i;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || c.viewed.value != i) return;
      final node = _node(i);
      final context = node.context;
      if (context == null) return;
      node.requestFocus();
      Scrollable.ensureVisible(context, alignmentPolicy: dir > 0
          ? ScrollPositionAlignmentPolicy.keepVisibleAtEnd : ScrollPositionAlignmentPolicy.keepVisibleAtStart);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final c = widget.show;
    final lc = LayoutClass.current(context);
    return Watch([c.lib, c.laptopLink, c.songOrderVersion, c.playlistId, c.viewed, c.revealLive, c.air, c.cue, c.skipped, c.pending, c.sentShowing, c.docsVersion, c.temp, c.done, c.core.link, ?widget.materials, ?widget.checks?.check], (context) {
      final lib = c.lib.value;
      final items = c.playlist?.items ?? const <PlaylistItem>[];
      final rundown = lib.rundown(c.playlistId.value);
      final t = MpTheme.of(context);
      final segs = segmentStates(c, s.segmentUntitled);
      final current = segs.indexWhere((x) => x.$2 == SegState.current);
      final tempAt = c.temp.value == null ? null : tempRowAt(c);
      final live = c.onAirItem;
      if (_lastReveal != c.revealLive.value) {
        _lastReveal = c.revealLive.value;
        if (live != null && current >= 0) _open[_segmentId(current, segs[current].$1, rundown)] = true;
      }
      _followLive(context, c, live);
      final next = c.boothConnected ? c.nextShown : null;
      final viewed = c.viewed.value;
      final reached = c.reachedNoteItems;
      final done = c.done.value;
      final visit = c.liveControlsAvailable && c.pending.value == null ? ServiceTiming.from(c) : null;
      ObjectAction? omission(int k, Segment? g, [Item? card, int? i]) {
        if (visit == null || g == null || g.items.isEmpty) return null;
        final cards = card == null ? g.items : [card];
        final restore = cards.every((it) => c.skipped.value.contains(it.id));
        if (!restore && (card == null ? k <= visit.segmentIndex : i! <= (c.place ?? -1))) return null;
        final ids = _markIds(c, cards, restore);
        final video = card != null && card.hasMedia() && media_path.isVideo(card.media.path);
        final label = restore ? (card == null ? s.runRestore : s.runRestoreCard)
            : card == null ? s.runOmit : video ? s.runOmitVideo : s.runOmitCard;
        final tip = restore ? (card == null ? s.runRestoreTip : s.runRestoreCardTip)
            : card == null ? s.runOmitTip : video ? s.runOmitVideoTip : s.runOmitCardTip;
        return ObjectAction(label, restore ? MpIcons.reset : MpIcons.arrowRight, () => _omit(c, visit, ids, restore), tip: tip);
      }

      // Tab and Esc can put focus on a different row from the card being
      // previewed. Handle keys inside its menu anchor, on the same target as a double click.
      Widget navigable(int? item, RailEntry row) => CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.arrowUp): () => _step(item, -1),
          const SingleActivator(LogicalKeyboardKey.arrowDown): () => _step(item, 1),
          const SingleActivator(LogicalKeyboardKey.enter, includeRepeats: false): row.onDoubleTap!,
          const SingleActivator(LogicalKeyboardKey.numpadEnter, includeRepeats: false): row.onDoubleTap!,
        },
        child: row,
      );

      Widget tempRow() {
        final it = tempItem(c);
        final doc = c.cachedDoc(it.presentation.presentationId);
        final count = doc == null ? lib.presentations[c.temp.value]?.slides ?? 0 : deckPageCount(doc.order);
        return navigable(null, RailEntry(
          focusNode: _tempNode,
          icon: itemIcon(it, lib),
          name: itemLabel(it, lib.presentations),
          meta: '${s.notInPlaylist} · ${s.slides(count)}',
          live: c.boothConnected && c.tempLive && c.air.value.slide != null,
          next: (!c.tempLive || c.air.value.slide == null) && next != null && next.item == null && next.presentationId == c.temp.value,
          selected: c.viewingTemp,
          done: false,
          missing: false,
          outside: true,
          onTap: () => c.viewed.value = null,
          onDoubleTap: c.cueTemp,
        ));
      }

      List<ObjectAction> addTo(Segment? segment) {
        if (segment == null || rundown == null || rundown.archived || !c.liveControlsAvailable) return const [];
        return widget.addActions?.call(rundown.id, segment.id) ?? const [];
      }
      final selectedSegment = c.segmentOf(viewed ?? live) ??
          (rundown?.segments.length == 1 ? rundown!.segments.first : null);
      final add = addTo(selectedSegment);
      final checks = widget.checks;
      final issues = checks == null ? const <int, String>{} : cardIssueLabels(s, checks, checks.cardIssues);
      final rows = <Widget>[];
      for (final (k, (g, st)) in segs.indexed) {
        final segmentId = _segmentId(k, g, rundown);
        final hasRows = g.items.isNotEmpty || k == segs.length - 1 && tempAt == items.length;
        final open = hasRows && _isOpen(segmentId, st, k, current < 0 ? null : current, lc.wideOrMore && !lc.short);
        final count = g.items.where((i) => playableItem(items[i])).length;
        final segment = rundown?.segments.elementAtOrNull(k);
        void toggle() => setState(() => _open[segmentId] = !open);
        final actions = [
          ...addTo(segment),
          ?omission(k, segment),
          if (hasRows)
            ObjectAction(open ? s.collapseSegment : s.expandSegment, MpIcons.list, toggle,
                tip: open ? s.collapseSegmentTip : s.expandSegmentTip),
        ];
        Widget heading(FocusNode? focus, VoidCallback press) => _SegmentRow(
          key: _segKey(segmentId), focusNode: focus,
          show: c, segment: segment, name: g.name, state: st,
          live: (live != null && g.items.contains(live) || st == SegState.current && c.air.value.segmentOnAir) &&
              c.core.link.value == Link.ok,
          open: hasRows ? open : null, count: count, onPressed: press,
          issue: open ? null : [for (final i in g.items) ?issues[i]].firstOrNull,
        );
        if (k > 0) rows.add(const SizedBox(height: MpSpace.s0));
        // Enter on a heading must not prepare the last card browsed in the rail.
        rows.add(Shortcuts(
          shortcuts: const {
            SingleActivator(LogicalKeyboardKey.enter, includeRepeats: false): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.numpadEnter, includeRepeats: false): ActivateIntent(),
          },
          child: hasRows || actions.isEmpty
              ? ObjectMenu(actions: actions, child: heading(null, toggle))
              : ObjectMenu.withTrigger(actions: actions, trigger: heading),
        ));
        if (!open) continue;
        final cards = <Widget>[];
        for (final (j, i) in g.items.indexed) {
          if (i == tempAt) cards.add(tempRow());
          final it = items[i];
          if (it.hasStageNote()) {
            cards.add(_NoteRow(text: it.stageNote, reached: reached.contains(i)));
            continue;
          }
          final planItem = rundown?.segments.elementAtOrNull(k)?.items.elementAtOrNull(j);
          final id = it.hasPresentation() ? it.presentation.presentationId : null;
          final missing = id != null && lib.presentations[id] == null;
          cards.add(ObjectMenu(
            key: ValueKey((i, planItem?.id, id)),
            // Without Preview, Enter must not cue or skip a card until the operator picks an action.
            autofocusFirst: viewed != i,
            leadingActions: () => [
              if (viewed != i || widget.onReview == null) ObjectAction(s.edPreview, MpIcons.eye, () => c.viewed.value = i, tip: s.previewCardTip),
              ?cueAction(s, c, c.itemTarget(i), wholeCard: true),
            ],
            actions: [
              if (widget.onAppearance != null && planItem != null && planItem.level != ItemLevel.ITEM_LEVEL_TEMPLATE &&
                  rundown != null && !rundown.archived && (it.hasPresentation() ||
                      c.core.protocolMinor >= 24 && it.hasMedia() && it.media.standalone))
                ObjectAction(s.inspectorAppearance, MpIcons.image, () => widget.onAppearance!(rundown.id, planItem.id), tip: s.liveCardAppearanceTip),
              if (planItem != null && widget.onReview != null)
                ObjectAction(s.inspectorItem, MpIcons.pencil, () => widget.onReview!(planItem.id), tip: s.inspectorItemTip),
              if (widget.onOrder != null && id != null && {'Song', 'SING'}.contains(lib.presentations[id]?.library) &&
                  planItem?.level != ItemLevel.ITEM_LEVEL_TEMPLATE && rundown?.archived != true)
                ObjectAction(s.orderForService, MpIcons.list, () => widget.onOrder!(i), tip: s.orderForServiceTip),
              if (planItem != null) ?omission(k, rundown?.segments.elementAtOrNull(k), planItem, i),
            ],
            child: navigable(i, RailEntry(
              focusNode: _node(i),
              icon: itemIcon(it, lib, category: planItem?.libraryCategory),
              name: itemLabel(it, lib.presentations),
              meta: c.isSkipped(i) ? s.runOmitted :
                  (planItem == null ? null : widget.materials?.transfer(rundown!, planItem)?.name) ??
                      itemMeta(s, it, c, cardId: planItem?.id),
              pending: planItem == null ? null : widget.materials?.pending(rundown!, planItem),
              live: c.boothConnected && live == i,
              next: next != null && next.item == i && next.item != live,
              cleared: c.air.value.slide == null && c.nextRestores,
              selected: viewed == i,
              done: done.contains(i) && live != i && next?.item != i,
              missing: missing,
              issue: issues[i],
              onTap: () => c.viewed.value = i,
              onDoubleTap: () => c.cueItem(i),
            )),
          ));
        }
        if (k == segs.length - 1 && tempAt == items.length) cards.add(tempRow());
        if (cards.isNotEmpty) {
          rows.add(Container(
            margin: EdgeInsets.only(left: t.textScale > 1.3 || MediaQuery.sizeOf(context).width < minWindow.width
                ? MpSpace.s1 : MpSpace.s4, top: MpSpace.sMinus1, bottom: MpSpace.s0),
            decoration: BoxDecoration(border: Border(left: BorderSide(color: t.c.strokeRegion))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: cards),
          ));
        }
      }
      if (segs.isEmpty && tempAt != null) rows.add(tempRow());

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            constraints: BoxConstraints(minHeight: t.twoLines(52)),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.c.strokeRegion))),
            padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1, vertical: MpSpace.s1),
            alignment: Alignment.center,
            child: Row(children: [
              Expanded(child: RundownPicker(show: c, onVisibilityChanged: widget.onPicking)),
              if (add.isNotEmpty && selectedSegment != null) ...[
                const SizedBox(width: MpSpace.s1),
                MpActionMenu(
                  label: s.liveAddTo(selectedSegment.name), icon: MpIcons.plus, large: true,
                  onVisibilityChanged: widget.onPicking,
                  items: (close) => [
                    Padding(padding: const EdgeInsets.all(MpSpace.s2), child:
                      Text(s.liveAddTo(selectedSegment.name), style: t.label, maxLines: 2, overflow: TextOverflow.ellipsis)),
                    for (final action in add)
                      MpButton(icon: action.icon, label: action.label, tooltip: action.tip, autofocus: action == add.first,
                        kind: ButtonKind.ghost, large: true, expand: true, wrapLabel: true,
                        onPressed: () { close(); action.run(); }),
                  ],
                ),
              ],
            ]),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: MpSpace.s1),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows),
            ),
          ),
          // The clock appears on the first take. Keep the rundown under the pointer.
          if (rundown != null && c.core.protocolMinor >= 45)
            ServiceClock(c, rundown.id, widget.onPicking),
          if (rundown != null && widget.materials != null && widget.onReview != null)
            ReviewMaterials(materials: widget.materials!, document: rundown, open: widget.onReview!, compact: true),
        ],
      );
    });
  }
}

/// A segment's row in the rundown: open or closed, a check when done, its item count.
class _SegmentRow extends StatelessWidget {
  const _SegmentRow({super.key, required this.name, required this.state, required this.open, required this.live, required this.count, required this.onPressed, required this.show, this.segment, this.focusNode, this.issue});
  final FocusNode? focusNode;
  final ShowController show;
  final Segment? segment;

  /// What Readiness found on a card in this folded segment.
  final String? issue;
  final String name;
  final int count;
  final SegState state;
  final bool? open;
  final bool live;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final fg = switch (state) {
      SegState.done || SegState.skipped => t.c.text3,
      SegState.current => t.c.text1,
      SegState.ahead => open == null ? t.c.text3 : t.c.text2,
    };
    // The fixed header owns the on-air status. Here show what is planned
    // for upcoming segments, even when their cards are folded away.
    final group = segment;
    final tight = MediaQuery.sizeOf(context).width < minWindow.width && t.textScale > 1.05;
    final gap = tight ? MpSpace.s0 : MpSpace.s1;
    final features = group == null || live || state == SegState.skipped ? const <SegmentFeature>[] : segmentFeatures(s, show, group.media);
    final details = features.map((f) => f.label).join(' · ');
    final label = [open == null ? s.segmentActions(name) : name, s.planItems(count), if (details.isNotEmpty) details, if (count == 0 && details.isNotEmpty) s.segNeedsCard,
      if (state == SegState.done) s.segmentDone,
      if (state == SegState.skipped) s.runOmitted,
      ?issue,
      if (live) s.segmentOnAir].join(', ');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1),
      child: Semantics(
        expanded: open,
        header: true,
        child: MpTooltip(
          message: open == null ? s.emptySegmentTip(name) : features.isEmpty || state == SegState.done && open == false ? label : '',
          child: Pressable(
            focusNode: focusNode,
            onPressed: onPressed,
            semanticLabel: label,
            builder: (context, st) => FocusRing(
              show: st.focused,
              child: Container(
                constraints: BoxConstraints(minHeight: t.height(MpHeight.controlLg)),
                padding: EdgeInsets.symmetric(horizontal: gap, vertical: MpSpace.s0),
                decoration: BoxDecoration(
                  color: st.pressed ? t.c.bgControlPress : st.hovered ? t.c.bgControlHover : null,
                  borderRadius: BorderRadius.circular(MpRadius.button),
                ),
                child: ExcludeSemantics(child: Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                  Row(children: [
                    if (open == null) MpIcon(MpIcons.more, color: fg)
                    else MpDisclosureIcon(open: open!, color: fg),
                    SizedBox(width: gap),
                    Expanded(child: MpTooltip(message: name, onlyWhenClipped: true, child:
                      Text(name, style: t.bodyStrong.copyWith(color: fg), maxLines: tight && !name.contains(' ') ? 1 : 2,
                        overflow: TextOverflow.ellipsis))),
                    SizedBox(width: gap),
                    if (issue != null) ...[MpIcon(MpIcons.err, color: t.c.err), SizedBox(width: gap)],
                    if (live && open != true)
                      const OnAirTag()
                    else if (state == SegState.done)
                      MpIcon(MpIcons.check, color: fg)
                    else if (state == SegState.skipped)
                      Text(s.runOmitted, style: t.caption)
                    else if (count > 0)
                      Container(
                        constraints: BoxConstraints(minWidth: t.height(20)),
                        padding: const EdgeInsets.symmetric(horizontal: MpSpace.s0, vertical: MpSpace.sMinus1),
                        child: Text('$count', textAlign: TextAlign.center, style: t.caption.copyWith(color: t.c.text3,
                          fontFeatures: const [FontFeature.tabularFigures()])),
                      ),
                  ]),
                  if (features.isNotEmpty && (state != SegState.done || open == true))
                    Padding(padding: EdgeInsets.only(top: MpSpace.s0, left: 16 + gap),
                      child: Align(alignment: Alignment.centerLeft, child: MpTooltipBoundary(child: Wrap(
                        spacing: MpSpace.s1, runSpacing: MpSpace.s0,
                        children: [
                          for (final feature in features)
                            MpTooltip(
                              message: feature.label, preview: SegmentPeek(show: show, saved: group!.media, feature: feature),
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                MpIcon(feature.part.icon, size: 14, color: feature.warning ? t.c.warn : t.c.text2),
                                const SizedBox(width: MpSpace.s0),
                                Flexible(child: Text(feature.label, style: t.caption.copyWith(color: feature.warning ? t.c.warn : t.c.text2))),
                              ]),
                            ),
                          if (count == 0) Text(s.segNeedsCard, style: t.caption.copyWith(color: t.c.warn)),
                        ],
                      )))),
                ])),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NoteRow extends StatelessWidget {
  const _NoteRow({required this.text, required this.reached});
  final String text;
  final bool reached;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    return Semantics(
      label: '${s.stageNote}: $text',
      child: MpTooltip(message: text, child: Container(
        margin: const EdgeInsets.fromLTRB(MpSpace.s2, 2, MpSpace.s3, 2),
        padding: const EdgeInsets.fromLTRB(MpSpace.s1, MpSpace.s0, MpSpace.s1, MpSpace.s0),
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: reached ? t.c.strokeStrong : t.c.stroke, width: 2)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            MpIcon(MpIcons.chat, color: reached ? t.c.text1 : t.c.text3),
            const SizedBox(width: MpSpace.s1),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(text, maxLines: 2, overflow: TextOverflow.ellipsis, style: reached ? t.bodyStrong : t.body.copyWith(color: t.c.text2)),
                  Text(s.stageNote, style: t.caption),
                ],
              ),
            ),
          ],
        ),
      )),
    );
  }
}

/// Shared navigation row. Selection means "open here". Only confirmed playback gets a tally.
class RailEntry extends StatelessWidget {
  const RailEntry({
    super.key,
    required this.icon,
    required this.name,
    required this.selected,
    required this.onTap,
    this.focusNode,
    this.meta = '',
    this.metaLines = 2,
    this.live = false,
    this.next = false,
    this.cleared = false,
    this.done = false,
    this.missing = false,
    this.issue,
    this.onDoubleTap,
    this.outside = false,
    this.pending,
    this.indent = 0,
    this.end = 0,
  });
  final FocusNode? focusNode;
  final MpIcons icon;
  final String name, meta;
  final int metaLines;

  /// What Readiness found on this card. It takes the place of [meta].
  final String? issue;
  final bool live, next, selected, done, missing;

  /// A clear took the slide of the [next] card off the screens. Next shows it again.
  final bool cleared;
  final bool outside;
  final bool? pending;
  final double indent;

  /// Room at the end of the row for a button that lies on it.
  final double end;
  final VoidCallback onTap;
  final VoidCallback? onDoubleTap;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final quiet = done || missing;
    final meta = issue ?? this.meta;
    final label = [name, if (meta.isNotEmpty) meta, if (pending != null) s.inspectorFromPlan, if (live) Standby.of(context) ?? s.live, if (next) cleared ? s.cleared : s.next, if (done) s.itemDone].join(', ');
    final marker = live ? const OnAirTag() : next ? cleared ? Tag(s.cleared) : Tag(s.next, kind: TagKind.next)
        : done ? MpIcon(MpIcons.check, color: t.c.text3) : null;
    // Give the title the full line. A tally can share the metadata line and wrap on zoom.
    final below = marker != null && (meta.isNotEmpty || t.textScale > 1.3 || name.runes.length > 12);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1, vertical: MpSpace.sMinus1),
      child: MpTooltip(
        message: label,
        child: Pressable(
          focusNode: focusNode,
          onPressed: onTap,
          onDoubleTap: onDoubleTap,
          selected: selected,
          semanticLabel: label,
          builder: (context, st) => FocusRing(
            show: st.focused,
            child: Container(
              constraints: BoxConstraints(minHeight: t.height(MpHeight.controlLg)),
              padding: EdgeInsets.fromLTRB(MpSpace.s0 + indent, MpSpace.s0, end > 0 ? end : MpSpace.s1, MpSpace.s0),
              decoration: BoxDecoration(
                color: st.pressed ? t.c.bgControlPress : selected ? t.c.select : st.hovered ? t.c.bgControl : null,
                border: outside || selected && t.highContrast ? Border.all(color: t.c.strokeStrong) : null,
                borderRadius: BorderRadius.circular(MpRadius.button),
              ),
              child: ExcludeSemantics(child: Row(children: [
                SizedBox(width: 3, height: 20, child: selected ? DecoratedBox(
                  decoration: BoxDecoration(color: t.c.text1, borderRadius: BorderRadius.circular(2)),
                ) : null),
                const SizedBox(width: MpSpace.s1),
                if (t.textScale < 1.75 || meta.isEmpty) ...[
                  MpIcon(issue == null ? icon : MpIcons.err, size: 18,
                    color: issue != null ? t.c.err : quiet ? t.c.text3 : selected ? t.c.text1 : t.c.text2),
                  const SizedBox(width: MpSpace.s1),
                ],
                Expanded(child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, maxLines: 3, overflow: TextOverflow.ellipsis,
                      style: (selected ? t.bodyStrong : t.body).copyWith(color: quiet ? t.c.text3 : selected ? t.c.text1 : t.c.text2)),
                    if (meta.isNotEmpty || below)
                      Wrap(
                        spacing: MpSpace.s1, runSpacing: MpSpace.s0,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (below) marker,
                          if (meta.isNotEmpty)
                            Text(meta, style: t.caption.copyWith(color: issue != null ? t.c.warn : selected ? t.c.text2 : t.c.text3),
                              maxLines: metaLines, overflow: TextOverflow.ellipsis),
                        ],
                      ),
                  ],
                )),
                if (pending != null) PlanMark(pending: pending!),
                if (!below && marker != null) ...[const SizedBox(width: MpSpace.s1), marker],
              ])),
            ),
          ),
        ),
      ),
    );
  }
}

class _Menu extends StatefulWidget {
  const _Menu({required this.children, this.maxWidth = 360});
  final double maxWidth;
  final List<Widget> children;

  @override
  State<_Menu> createState() => _MenuState();
}

class _MenuState extends State<_Menu> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return Container(
      constraints: BoxConstraints(minWidth: 220, maxWidth: widget.maxWidth, maxHeight: widget.maxWidth > 360 ? double.infinity : 480),
      padding: const EdgeInsets.all(MpSpace.s0),
      decoration: BoxDecoration(
        color: t.c.bgRaised,
        border: Border.all(color: t.c.stroke),
        borderRadius: BorderRadius.circular(MpRadius.overlay),
        boxShadow: MpShadow.flyout,
      ),
      child: RawScrollbar(
        controller: _scroll, thumbVisibility: true, thumbColor: t.c.text3, thickness: 5,
        radius: const Radius.circular(3),
        child: SingleChildScrollView(
          controller: _scroll,
          child: IntrinsicWidth(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: widget.children)),
        ),
      ),
    );
  }
}

/// Keep the trigger and its overlay in the same tap region. The first click outside
/// dismisses the menu, even above a live cue, without operating the control behind it.
class MpMenu extends StatelessWidget {
  const MpMenu({super.key, required this.anchor, required this.controller, required this.children, this.maxWidth = 360, this.scope, this.origin = Alignment.topLeft, this.animate = true});
  final bool animate;
  final Alignment origin;
  final FocusScopeNode? scope;
  final double maxWidth;
  final RawMenuOverlayInfo anchor;
  final MenuController controller;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => TapRegion(
    groupId: anchor.tapRegionGroupId,
    behavior: HitTestBehavior.opaque,
    consumeOutsideTaps: true,
    onTapOutside: (_) => controller.close(),
    child: Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.numpadEnter, includeRepeats: false): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.arrowUp): DirectionalFocusIntent(TraversalDirection.up),
        SingleActivator(LogicalKeyboardKey.arrowDown): DirectionalFocusIntent(TraversalDirection.down),
        SingleActivator(LogicalKeyboardKey.arrowLeft): DirectionalFocusIntent(TraversalDirection.left),
        SingleActivator(LogicalKeyboardKey.arrowRight): DirectionalFocusIntent(TraversalDirection.right),
      },
      child: FocusScope(
        node: scope, autofocus: true,
        onKeyEvent: (node, event) {
          final home = event.logicalKey == LogicalKeyboardKey.home;
          if (event is! KeyDownEvent || !home && event.logicalKey != LogicalKeyboardKey.end) return KeyEventResult.ignored;
          final keyboard = HardwareKeyboard.instance;
          final focus = FocusManager.instance.primaryFocus;
          if (keyboard.isShiftPressed || keyboard.isControlPressed || keyboard.isAltPressed || keyboard.isMetaPressed ||
              focus != null && fieldNames[focus] != null) {
            return KeyEventResult.ignored;
          }
          final entries = node.traversalDescendants;
          final entry = home ? entries.firstOrNull : entries.lastOrNull;
          if (entry == null) return KeyEventResult.ignored;
          FocusTraversalPolicy.defaultTraversalRequestFocusCallback(entry, alignment: home ? 0 : 1);
          return KeyEventResult.handled;
        },
        onFocusChange: (focused) {
          if (!focused) {
            // Web can drop focus onto an empty ancestor when the accessible
            // heading gives way to the menu. Keep Esc and arrows in the popup.
            final menu = scope;
            final lost = FocusManager.instance.primaryFocus;
            if (kIsWeb && menu != null && lost is FocusScopeNode && menu.ancestors.contains(lost)) {
              scheduleMicrotask(() {
                if (context.mounted && controller.isOpen && !menu.hasFocus &&
                    WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
                    FocusManager.instance.primaryFocus == lost && menu.ancestors.contains(lost)) {
                  menu.requestFocus();
                }
              });
            }
            return;
          }
          // Autofocus alone doesn't scroll a selected option into a short popup.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!context.mounted) return;
            final focus = FocusManager.instance.primaryFocus;
            final target = focus?.context;
            if (target == null || target.findAncestorWidgetOfExactType<MpMenu>() != this) return;
            final scroll = Scrollable.maybeOf(target);
            if (scroll != null) scroll.position.ensureVisible(target.findRenderObject()!, alignment: .5);
          });
        },
        child: MpArrive(
          origin: origin, animate: animate,
          child: _Menu(maxWidth: maxWidth, children: children),
        ),
      ),
    ),
  );
}

/// A short list of secondary actions with one labeled icon in the work surface.
class MpActionMenu extends StatefulWidget {
  const MpActionMenu({
    super.key, required this.label, required this.icon, required this.items,
    this.alignRight = false, this.onVisibilityChanged, this.large = false, this.trigger, this.maxWidth = 360, this.target, this.contextual = false,
    this.matchTriggerWidth = false,
  });
  final String label;
  final MpIcons icon;
  final List<Widget> Function(VoidCallback close) items;
  final bool alignRight, large, matchTriggerWidth;
  final double maxWidth;
  final Widget Function(FocusNode focus, VoidCallback toggle)? trigger;
  final ValueChanged<bool>? onVisibilityChanged;
  final Widget? target;
  final bool contextual;
  static final _open = <MenuController>{};
  static bool get anyOpen => _open.isNotEmpty;

  @override
  State<MpActionMenu> createState() => _MpActionMenuState();
}

class _MpActionMenuState extends State<MpActionMenu> {
  final _menu = MenuController();
  final _trigger = FocusNode();
  final _popup = FocusScopeNode(debugLabel: 'Action menu');

  bool _animate = true;

  void _toggle([Offset? position]) {
    if (_menu.isOpen) {
      _menu.close();
      return;
    }
    _animate = HardwareKeyboard.instance.logicalKeysPressed.isEmpty;
    _menu.open(position: position);
    // Autofocus can leave the keys on a previously focused trigger. Escape
    // and Space must reach the menu even when the operator opens it again.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _menu.isOpen && _popup.context != null && !_popup.hasFocus) _popup.requestFocus();
    });
  }

  /// Under a window the menu of the strip leaves the keys there. Escape still closes the menu first.
  KeyEventResult _escape(KeyEvent event) {
    if (_popup.hasFocus || event is! KeyDownEvent || event.logicalKey != LogicalKeyboardKey.escape) return KeyEventResult.ignored;
    _close();
    return KeyEventResult.handled;
  }

  void _close() {
    _menu.close();
    if (_trigger.context != null) _trigger.requestFocus();
  }

  @override
  void dispose() {
    // RawMenuAnchor has detached the controller by the time its parent is disposed.
    if (MpActionMenu._open.remove(_menu)) {
      FocusManager.instance.removeEarlyKeyEventHandler(_escape);
      widget.onVisibilityChanged?.call(false);
    }
    _popup.dispose();
    _trigger.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RawMenuAnchor(
    useRootOverlay: true,
    controller: _menu,
    onOpen: () {
      MpActionMenu._open.add(_menu);
      FocusManager.instance.addEarlyKeyEventHandler(_escape);
      widget.onVisibilityChanged?.call(true);
    },
    onClose: () {
      MpActionMenu._open.remove(_menu);
      FocusManager.instance.removeEarlyKeyEventHandler(_escape);
      widget.onVisibilityChanged?.call(false);
    },
    overlayBuilder: (context, info) {
      final children = widget.items(_close);
      final theme = MpTheme.of(context);
      final menuHeight = widget.maxWidth > 360 ? 480.0 : theme.height(widget.large ? 40 : MpHeight.control) * children.length + 2 * MpSpace.s0 + 2;
      final rect = info.position == null ? info.anchorRect : (info.anchorRect.topLeft + info.position!) & Size.zero;
      // Keep Next and the clear controls visible behind a card or slide menu.
      final object = widget.target != null || widget.contextual;
      final stripTop = info.overlaySize.height - theme.twoLines(MpHeight.strip) - 1;
      final bottom = object && rect.bottom <= stripTop ? stripTop : info.overlaySize.height;
      final after = bottom - rect.bottom;
      final below = after >= menuHeight + 2 * MpSpace.s0 || rect.top < after;
      final available = (below ? after : rect.top) - 2 * MpSpace.s0;
      // A card can be halfway down a short screen. Use the space beside it
      // before forcing the operator to scroll to Rename and Remove.
      final sideWidth = widget.maxWidth + 2 * MpSpace.s0;
      final fitsRight = info.overlaySize.width - rect.right >= sideWidth;
      final beside = object && available < menuHeight &&
          (fitsRight || rect.left >= sideWidth);
      final lastTop = (bottom - menuHeight - MpSpace.s0).clamp(MpSpace.s0, double.infinity);
      final sideTop = rect.top.clamp(MpSpace.s0, lastTop);
      // A right edge too near the left of the window would detach a
      // narrow menu from its trigger when the maximum width is clamped.
      final alignRight = widget.alignRight && rect.right >= widget.maxWidth;
      final edge = alignRight ? info.overlaySize.width - rect.right : rect.left;
      final inset = edge.clamp(0.0, (info.overlaySize.width - widget.maxWidth).clamp(0.0, double.infinity));
      final right = beside ? !fitsRight : alignRight;
      final offset = beside ? (right ? info.overlaySize.width - rect.left : rect.right) + MpSpace.s0 : inset;
      return Positioned(
        left: right ? null : offset,
        right: right ? offset : null,
        top: beside ? sideTop : below ? rect.bottom + MpSpace.s0 : null,
        bottom: beside || below ? null : info.overlaySize.height - rect.top + MpSpace.s0,
        child: CallbackShortcuts(
          bindings: {const SingleActivator(LogicalKeyboardKey.escape): _close},
          child: Shortcuts(
            shortcuts: const {
              SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
              SingleActivator(LogicalKeyboardKey.space): DoNothingAndStopPropagationIntent(),
            },
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: widget.matchTriggerWidth ? rect.width.clamp(0.0, info.overlaySize.width - offset) : 0,
                maxHeight: (beside ? bottom - sideTop - MpSpace.s0 : available).clamp(0.0, info.overlaySize.height),
                maxWidth: info.overlaySize.width - offset,
              ),
              child: MpMenu(anchor: info, controller: _menu, scope: _popup, maxWidth: widget.maxWidth, animate: _animate,
                origin: Alignment(right ? 1 : -1, beside ? 0 : below ? -1 : 1), children: children),
            ),
          ),
        ),
      );
    },
    // RawMenuAnchor intercepts arrows for focus traversal even while closed.
    // Only the trigger uses the guarded Live action. The popup owns its keys.
    child: TooltipRest(when: () => _menu.isOpen, child: Shortcuts(
      shortcuts: Keys.liveArrows,
      child: widget.trigger != null && !widget.contextual ? widget.trigger!(_trigger, _toggle) : _ContextTarget(
        open: _toggle, object: widget.target != null || widget.contextual,
        child: widget.target ?? widget.trigger?.call(_trigger, _toggle) ?? MpButton(icon: widget.icon, tooltip: widget.label, kind: widget.large ? ButtonKind.quiet : ButtonKind.ghost, large: widget.large,
          semanticLabel: widget.label, focusNode: _trigger, onPressed: _toggle),
      ),
    )),
  );
}
