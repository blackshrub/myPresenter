import 'dart:async';
import 'dart:math' as math;

import 'package:fixnum/fixnum.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide Element;

import '../api/client.dart' show CoreError;
import '../api/pb/api.pb.dart' hide Action;
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../settings/fields.dart' show ChoiceMenu;
import '../show/keys.dart';
import '../show/playlist_pane.dart' show MpActionMenu, ObjectMenu, ObjectAction, Watch;
import '../show/slide_tile.dart' show OnAirTag;
import '../state/show.dart';
import '../state/slides.dart';
import 'edit_controller.dart';
import 'lyric_languages.dart' show songLanguages;
import 'lyrics.dart';

bool _sameOrder(PresentationItem a, PresentationItem b) =>
    a.arrangement == b.arrangement && listEquals(a.groupOrder, b.groupOrder);

void _patchOrder(PresentationItem to, PresentationItem order) {
  to.clearArrangement();
  if (order.hasArrangement()) to.arrangement = order.arrangement;
  to.groupOrder
    ..clear()
    ..addAll(order.groupOrder);
}

/// The same song may appear several times. A card keeps its own order and follows its ID
/// if a PIC inserts or moves another card while the editor is open.
class SongCard {
  const SongCard._(this.show, this.planId, this.itemId, this.index, this.songId);

  final ShowController show;
  final String planId, songId;
  final String? itemId;
  final int index;

  static SongCard? at(ShowController show, String? planId, int? index) {
    if (planId == null || index == null || index < 0) return null;
    final lib = show.lib.value;
    final item = lib.playlist(planId)?.items.elementAtOrNull(index);
    if (item == null || !item.hasPresentation()) return null;
    final template = lib.template(planId);
    final r = template == null ? lib.rundown(planId) : templateRundown(template);
    final id = r == null ? null : flat(r).ids.elementAtOrNull(index);
    return SongCard._(show, planId, id, index, item.presentation.presentationId);
  }

  ({PresentationItem? item, bool locked, bool template, bool active, int index}) get current {
    final lib = show.lib.value;
    final template = lib.template(planId);
    final r = template == null ? lib.rundown(planId) : templateRundown(template);
    final i = r == null ? (itemId == null ? index : -1) : flat(r).ids.indexOf(itemId ?? '');
    final row = i < 0 ? null : lib.playlist(planId)?.items.elementAtOrNull(i);
    final item = row?.presentation.presentationId == songId ? row?.presentation : null;
    final locked = show.remoteReadOnly || r?.archived == true || template == null && r != null &&
        r.segments.expand((s) => s.items).any((x) => x.id == itemId && x.level == ItemLevel.ITEM_LEVEL_TEMPLATE);
    final air = show.air.value;
    return (item: item, locked: locked, template: template != null, index: i, active: air.playlist == planId && air.item == i);
  }

  String? get sungLanguage {
    final lib = show.lib.value;
    final segments = lib.rundown(planId)?.segments ?? lib.template(planId)?.segments;
    final card = segments?.expand((g) => g.items).where((i) =>
        i.id == itemId && i.hasPresentation() && i.presentation.presentationId == songId).firstOrNull;
    return songLanguages.contains(card?.sungLanguage) ? card?.sungLanguage : null;
  }

  SegmentMedia? get segmentMedia {
    final lib = show.lib.value;
    final segments = lib.rundown(planId)?.segments ?? lib.template(planId)?.segments;
    final segment = segments?.where((s) => s.items.any((i) => i.id == itemId)).firstOrNull;
    return segment?.hasMedia() == true ? segment!.media : null;
  }

  Future<void> save(PresentationItem before, PresentationItem next) async {
    final state = current;
    final item = state.item;
    if (item == null || state.locked || !_sameOrder(before, item) || item.slideRange != before.slideRange) {
      throw CoreError(ErrorCode.ERROR_CODE_STALE_REVISION, 'The card changed.');
    }
    final lib = show.lib.value;
    final r = lib.rundown(planId)?.deepCopy();
    final t = lib.template(planId)?.deepCopy();
    if (r != null || t != null) {
      final target = (r?.segments ?? t!.segments).expand((s) => s.items).firstWhere((x) => x.id == itemId);
      _patchOrder(target.presentation, next);
      if (r != null) {
        await show.saveSongOrder(r, itemId!, target.presentation);
      } else {
        await show.editTemplate(t!);
      }
    } else {
      // Legacy playlists have no stable item IDs. Reject a shifted index in the edit queue.
      final playlist = lib.playlist(planId)!;
      final replacement = playlist.items[index].deepCopy();
      _patchOrder(replacement.presentation, next);
      await show.editPlaylist(planId, [PlaylistOp(set: ItemInsert(index: index, item: replacement))],
        stillCurrent: () => show.lib.value.playlist(planId) == playlist && !show.remoteReadOnly);
    }
  }
}

/// One sequence editor for a card, its shortcut in the inspector, and a library song.
class SongOrder extends StatelessWidget {
  const SongOrder({super.key, required this.song, this.card, this.editor, this.onClose, this.onMenu, this.inline = false});
  final Presentation song;
  final SongCard? card;
  final EditController? editor;
  final VoidCallback? onClose;
  final ValueChanged<bool>? onMenu;
  final bool inline;

  @override
  Widget build(BuildContext context) {
    final show = card?.show ?? editor!.show;
    final s = S.of(context);
    final t = MpTheme.of(context);
    final edit = editor;
    return Watch([show.lib, show.air, show.temp, show.core.link, if (edit != null) ...[edit.model, edit.selected, edit.sections, edit.orderSection]], (_) {
      final p = edit?.doc ?? song;
      final link = card;
      final state = link?.current;
      final item = state?.item;
      if (link != null && (item == null || link.songId != p.id)) {
        return Padding(padding: const EdgeInsets.all(MpSpace.s3), child: Text(s.orderStale, style: t.body));
      }
      final air = show.air.value;
      final onAir = air.presentationId == p.id && air.slide != null;
      final active = onAir && state?.active == true && !show.tempLive;
      final liveSlide = active ? show.doc(p.id)?.orderFor(air.arrangement, air.groupOrder, air.slideRange)
          .elementAtOrNull(air.savedSlide!)?.slide.id : null;
      final confirmed = active && item != null && item.arrangement == (air.arrangement ?? '') &&
          listEquals(item.groupOrder, air.groupOrder);
      int? liveRow;
      if (confirmed && air.slideRange == null) {
        var at = air.savedSlide!;
        for (final (i, group) in groupsInOrder(p, air.arrangement, air.groupOrder).indexed) {
          if (at < group.slides.length) { liveRow = i; break; }
          at -= group.slides.length;
        }
      }
      final locked = state?.locked == true || show.remoteReadOnly;
      final groups = edit == null ? const <Group>[] : shownGroups(p);
      final starts = <String, int>{}, snippets = <String, String>{};
      String? selected;
      var slide = 0;
      for (final (i, g) in groups.indexed) {
        final parts = edit!.sections.value.elementAtOrNull(i)?.slides;
        if (parts == null || parts.isEmpty) continue;
        starts[g.id] = slide;
        snippets[g.id] = parts.first.text.split('\n').first;
        if (edit.selected.value >= slide && edit.selected.value < slide + parts.length) selected = g.id;
        slide += parts.length;
      }

      return SongOrderList(
        key: ValueKey((p.id, link?.planId, link?.itemId, link?.index)),
        song: p,
        item: item,
        inline: inline,
        onClose: onClose,
        onMenu: onMenu,
        liveSlide: liveSlide,
        liveRow: liveRow,
        selectedGroup: selected,
        section: edit?.orderSection.value,
        snippets: snippets,
        onJump: edit == null ? null : (id, occurrence) {
          final at = starts[id];
          if (at != null) edit.select(at, occurrence: occurrence);
        },
        scope: link == null ? s.editArrangement : state!.template ? s.orderTemplate : s.orderCard,
        notice: locked ? s.fromTemplateTip : link == null && onAir ? s.orderLibraryLive :
            active && !confirmed ? s.orderLivePending : null,
        save: locked || link == null && onAir ? null : (next) async {
          if (edit != null) {
            await edit.edits.flush();
            if (edit.edits.busy.value || edit.id.value != p.id || edit.doc == null ||
                !listEquals(edit.doc!.groups.map((g) => g.id).toList(), p.groups.map((g) => g.id).toList())) {
              throw CoreError(ErrorCode.ERROR_CODE_STALE_REVISION, 'The song changed.');
            }
          }
          if (link != null) {
            await link.save(item!, next);
          } else if (next.groupOrder.isNotEmpty) {
            edit!.arrange(next.groupOrder);
            await edit.edits.flush();
          } else {
            await edit!.selectArrangement(next.hasArrangement() ? next.arrangement : null);
          }
        },
      );
    });
  }
}

/// Keep the actions in the popover, with only the sequence itself scrolling.
class CompactSongOrder extends StatelessWidget {
  const CompactSongOrder({super.key, required this.builder});
  final Widget Function(VoidCallback close) builder;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final maxHeight = MediaQuery.sizeOf(context).height - 204 - 70 * (t.textScale - 1);
    return MpActionMenu(
      label: s.orderForService, icon: MpIcons.list,
      trigger: (node, toggle) => MpButton(
        tooltip: s.orderOpenTip,
        icon: MpIcons.list, label: s.orderForService, focusNode: node, onPressed: toggle,
      ),
      items: (close) => [
        SizedBox(width: 348, height: maxHeight.clamp(280.0, 468.0), child: builder(close)),
      ],
    );
  }
}

/// Mutating one occurrence never edits or duplicates the section's lyrics.
class SongOrderList extends StatefulWidget {
  const SongOrderList({
    super.key, required this.song, required this.scope, required this.save, this.item, this.selectedGroup,
    this.onJump, this.section, this.snippets = const {}, this.onClose, this.notice, this.inline = false,
    this.liveSlide, this.liveRow, this.onMenu,
  });

  final Presentation song;
  final PresentationItem? item;
  final String scope;
  final String? notice;
  final String? liveSlide;
  final int? liveRow;
  final ValueChanged<bool>? onMenu;
  final String? selectedGroup;
  final Map<String, String> snippets;
  final int? section;
  final void Function(String, int)? onJump;
  final Future<void> Function(PresentationItem)? save;
  final VoidCallback? onClose;
  final bool inline;

  @override
  State<SongOrderList> createState() => _SongOrderListState();
}

class _SongOrderListState extends State<SongOrderList> {
  final _scroll = ScrollController();
  int? _at;
  String? _error;
  PresentationItem? _pending;
  bool _showSaving = false;
  PresentationItem? _undo, _after;
  ({int from, List<String> order})? _dragged;
  final _rows = GlobalKey<ReorderableListState>();

  PresentationItem get _stored => widget.item ?? PresentationItem(
    arrangement: widget.song.hasSelectedArrangement() ? widget.song.selectedArrangement : null,
  );

  List<String> _sequence(PresentationItem item) => [
    for (final g in groupsInOrder(widget.song, item.hasArrangement() ? item.arrangement : null, item.groupOrder)) g.id,
  ];

  @override
  void didUpdateWidget(SongOrderList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.liveSlide != oldWidget.liveSlide && _error == S.of(context).orderKeepLive) _error = null;
    if (widget.selectedGroup != oldWidget.selectedGroup) _at = null;
    if (_pending == null && _dragged == null && widget.selectedGroup != null &&
        (oldWidget.section != widget.section || oldWidget.selectedGroup != widget.selectedGroup)) {
      final order = _sequence(_stored);
      final hint = widget.section;
      final at = hint != null && hint >= 0 && order.elementAtOrNull(hint) == widget.selectedGroup
          ? hint : order.indexOf(widget.selectedGroup!);
      if (at >= 0) _reveal(at, _rowHeight(MpTheme.of(context)));
    }
    if (_dragged != null && (widget.save == null || !listEquals(_dragged!.order, _sequence(_stored)))) {
      _dragged = null;
      WidgetsBinding.instance.addPostFrameCallback((_) => _rows.currentState?.cancelReorder());
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _save(PresentationItem next, {int? at, bool undo = false}) async {
    final save = widget.save;
    if (_pending != null || save == null) return;
    final before = _stored;
    final song = widget.song;
    final s = S.of(context);
    if (before.hasSlideRange() || widget.liveSlide != null) {
      final proposed = before.deepCopy();
      _patchOrder(proposed, next);
      final slides = Doc(song, Int64.ZERO).orderForItem(proposed);
      if (slides.isEmpty) {
        setState(() => _error = s.orderUnavailable);
        return;
      }
      if (widget.liveSlide != null && !slides.any((s) => s.slide.id == widget.liveSlide)) {
        setState(() => _error = s.orderKeepLive);
        return;
      }
    }
    final previous = _at;
    setState(() {
      _pending = next;
      _at = at;
      _error = null;
    });
    // A fast acknowledgement must not flash a different heading over the list.
    final indicator = Timer(MpMotion.durMove, () {
      if (mounted && _pending == next) setState(() => _showSaving = true);
    });
    try {
      await save(next);
      if (!mounted) return;
      _undo = undo ? null : widget.item == null && before.hasArrangement() && next.groupOrder.isNotEmpty
          ? PresentationItem(groupOrder: _sequence(before)) : before;
      _after = next;
      if (at != null) {
        final id = _sequence(next).elementAtOrNull(at);
        if (id != null) widget.onJump?.call(id, at);
        _at = at;
      }
    } on CoreError catch (e) {
      _at = previous;
      _error = e.code == ErrorCode.ERROR_CODE_STALE_REVISION ? s.orderStale : s.orderFailed;
    } finally {
      indicator.cancel();
      if (mounted) {
        setState(() {
          _pending = null;
          _showSaving = false;
        });
      }
    }
  }

  double _rowHeight(MpTheme t) => MpSpace.s2 + (MpFont.lhBody + 2 * MpFont.lhCaption) * t.textScale;

  void _reveal(int i, double height) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final view = _scroll.position;
      final y = i * height;
      final offset = y < view.pixels ? y : math.max(view.pixels, y + height - view.viewportDimension);
      if (offset == view.pixels) return;
      final to = offset.clamp(0.0, view.maxScrollExtent);
      if (MpTheme.of(context).reducedMotion) {
        _scroll.jumpTo(to);
      } else {
        _scroll.animateTo(to, duration: MpMotion.durMenu, curve: MpMotion.easeOut);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final p = widget.song;
    final record = _pending ?? _stored;
    final byId = {for (final (i, g) in p.groups.indexed) g.id: (group: g, index: i)};
    final names = {for (final g in p.groups) g.id: sectionTitle(s, p, g)};
    final order = _sequence(record);
    final library = widget.item == null;
    final available = p.arrangements.where((a) => a.groups.any(byId.containsKey)).toList();
    final named = available.where((a) => a.id == record.arrangement).firstOrNull;
    final custom = record.groupOrder.isNotEmpty;
    final missing = custom ? record.groupOrder.any((id) => !byId.containsKey(id))
        : named?.groups.any((id) => !byId.containsKey(id)) ?? false;
    final once = byId.keys.toList();
    final choice = custom
        ? listEquals(order, once) ? 'once' : null
        : named != null ? 'named:${named.id}' : library ? 'once' : 'library';
    String sequence(Iterable<String> ids) => ids.map((id) => names[id]).nonNulls.join(' → ');
    // A newly typed song often offers just the same sections in the same
    // order. Keep the rows editable without offering three identical choices.
    final canChoose = available.length > 1 ||
        available.any((a) => arrangementTitle(a) != null || (!library || named == null) && !listEquals(a.groups, once));
    final summary = sequence(order);
    final choices = <String, ({String title, String parts})>{
      if (canChoose) ...{
        if (!library) 'library': (title: s.orderUseLibrary, parts: sequence(groupsInOrder(p).map((g) => g.id))),
        'once': (title: s.editEveryGroup, parts: sequence(once)),
        for (final a in available)
          if (library || named == a || a.id != p.selectedArrangement || arrangementTitle(a) != null)
            'named:${a.id}': (title: arrangementTitle(a) ?? '', parts: sequence(a.groups)),
      },
    };
    final title = choices[choice]?.title ?? '';
    final busy = _pending != null;
    final editable = widget.save != null;
    final enabled = editable && !busy;
    final h = _rowHeight(t);
    final canUndo = editable && _undo != null && _after != null && (
        busy || _sameOrder(_after!, _stored) || library && _after!.groupOrder.isNotEmpty && listEquals(_after!.groupOrder, order));
    final linked = widget.section;
    final selected = !busy && linked != null && linked >= 0 && order.elementAtOrNull(linked) == widget.selectedGroup
        ? linked : _at != null && _at! < order.length ? _at! : order.indexOf(widget.selectedGroup ?? '');
    final occurrences = <String, int>{};
    final passes = [
      for (final id in order) occurrences.update(id, (v) => v + 1, ifAbsent: () => 1),
    ];

    String snippet(String id) {
      final g = byId[id]!.group;
      final first = g.slides.where((x) => x.enabled).firstOrNull;
      if (first == null) return s.orderUnavailableSection;
      final firstLine = widget.snippets[id] ?? SlideRef(0, first, g).text.split('\n').first;
      return firstLine.trim().isEmpty ? s.slides(g.slides.length) : firstLine;
    }

    void change(List<String> next, int index) {
      if (!enabled || next.isEmpty || listEquals(next, order)) return;
      unawaited(_save(PresentationItem(groupOrder: next), at: index));
      _reveal(index, h);
    }

    void move(int from, int to) {
      if (!enabled || from == to || from < 0 || from >= order.length || to < 0 || to >= order.length) return;
      final next = [...order];
      next.insert(to, next.removeAt(from));
      change(next, to);
    }

    void append(String id) => change([...order, id], order.length);
    void repeat(int i, [int times = 1]) =>
        change([...order]..insertAll(i + 1, List.filled(times, order[i])), i + 1);
    final current = widget.liveRow;
    void insertNext(String id) {
      if (current == null || current != widget.liveRow || !listEquals(order, _sequence(_stored))) {
        setState(() => _error = s.orderStale);
        return;
      }
      change([...order]..insert(current + 1, id), current + 1);
    }
    void remove(int i) {
      if (order.length > 1) change([...order]..removeAt(i), math.min(i, order.length - 2));
    }

    void choose(String v) {
      if (v == choice) return;
      final next = PresentationItem();
      if (v == 'once' && !library) next.groupOrder.addAll(byId.keys);
      if (v.startsWith('named:')) next.arrangement = v.substring('named:'.length);
      _save(next);
    }

    final buttons = <Widget>[
      if (canUndo)
        MpButton(icon: MpIcons.reset, tooltip: s.orderUndoTip, kind: ButtonKind.ghost, onPressed: () => _save(_undo!, undo: true))
      else if (widget.inline && editable)
        // The inline header has only one line. Reserve the height of Undo
        // so the rows stay under the pointer after the first edit.
        SizedBox(height: t.height(MpHeight.control)),
      if (widget.onClose != null)
        MpButton(icon: MpIcons.x, tooltip: s.closeTip, kind: ButtonKind.ghost, autofocus: true, onPressed: widget.onClose),
    ];
    final subtitle = _showSaving ? s.orderSave : widget.scope;
    final rowPadding = widget.inline ? 0.0 : MpSpace.s2;
    final notice = _error ?? (missing ? s.orderPartsMissing : widget.notice);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(rowPadding, widget.inline ? 0 : MpSpace.s3, rowPadding, MpSpace.s1),
          child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (!widget.inline) Semantics(header: true, child: Text(s.orderForService, style: t.bodyStrong)),
              Semantics(liveRegion: _showSaving, child: Text(subtitle, style: t.caption.copyWith(color: t.c.text3))),
            ])),
            ...buttons,
          ]),
        ),
        if (choices.isNotEmpty && byId.isNotEmpty)
          Padding(
            padding: EdgeInsets.fromLTRB(rowPadding, 0, rowPadding, MpSpace.s2),
            child: ChoiceMenu<String>(
              label: s.orderForService,
              onVisibilityChanged: widget.onMenu,
              selectedLabel: title.isEmpty ? s.orderPick : title,
              tooltip: s.orderPickTip(summary),
              selected: choice,
              values: [for (final e in choices.entries)
                (e.key, [if (e.value.title.isNotEmpty) e.value.title, e.value.parts].join(' · '))],
              rowHeading: (v) => choices[v]!.title.isEmpty ? choices[v]!.parts : choices[v]!.title,
              details: (v) => choices[v]!.title.isEmpty ? '' : choices[v]!.parts,
              onSelect: editable && !_showSaving ? choose : null,
            ),
          ),
        if (notice != null)
          Padding(
            padding: EdgeInsets.fromLTRB(rowPadding, 0, rowPadding, MpSpace.s2),
            child: Semantics(liveRegion: true, child: Text(notice,
              style: t.caption.copyWith(color: _error != null || missing ? t.c.warn : t.c.text2))),
          ),
        if (byId.isEmpty)
          Padding(padding: const EdgeInsets.all(MpSpace.s3), child: Text(s.orderNoSection, style: t.caption)),
        if (order.isNotEmpty)
          Flexible(
            child: SizedBox(
              height: order.length * h,
              // Paint the moving row and its destination together. A root overlay
              // can disappear one compositor frame before the Web list repaints.
              child: Overlay.wrap(child: DragBoundary(child: ReorderableList(
                key: _rows,
                // Clamp quick throws beyond the first or last row. For longer
                // songs the pointer must be able to cross the edge to scroll.
                dragBoundaryProvider: (context) => !_scroll.hasClients || _scroll.position.maxScrollExtent > 0
                    ? null : DragBoundary.forRectOf(context),
                controller: _scroll,
                primary: false,
                itemExtent: h,
                itemCount: order.length,
                padding: EdgeInsets.symmetric(horizontal: rowPadding),
                onReorderStart: (from) => _dragged = (from: from, order: order),
                // Flutter omits onReorderItem when a drop returns to its slot.
                // Clear the drag guard so a later selection can scroll into view.
                onReorderEnd: (gap) {
                  final from = _dragged?.from;
                  if (from != null && (gap == from || gap == from + 1)) _dragged = null;
                },
                onReorderItem: (from, to) {
                  final drag = _dragged;
                  _dragged = null;
                  if (drag?.from == from && listEquals(drag?.order, order)) move(from, to);
                },
                // The row stays full size under the pointer. Only its shadow
                // and edge change as it lifts and settles in the new slot.
                proxyDecorator: (child, _, lift) => t.reducedMotion ? child : AnimatedBuilder(
                  animation: lift,
                  child: child,
                  builder: (_, row) => DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(MpRadius.control),
                      border: Border.all(color: t.c.selectStroke.withValues(alpha: lift.value)),
                      boxShadow: BoxShadow.lerpList(null, MpShadow.flyout, lift.value),
                    ),
                    child: row,
                  ),
                ),
                itemBuilder: (context, i) {
                  final id = order[i];
                  final pass = passes[i];
                  return _OrderRow(
                    key: ValueKey((id, pass)), title: pass == 1 ? names[id]! : '${names[id]} · $pass',
                    subtitle: snippet(id), group: byId[id]!.group,
                    live: widget.liveRow == i && (!busy || _sameOrder(record, _stored)), onMenu: widget.onMenu,
                    index: i, selected: selected == i, canDrag: editable && order.length > 1, saving: busy,
                    jump: () {
                      setState(() => _at = i);
                      widget.onJump?.call(id, i);
                    },
                    repeat: editable ? () => repeat(i) : null,
                    repeatTwice: editable ? () => repeat(i, 2) : null,
                    afterLive: editable && current != null && current >= 0 && current < order.length && current != i
                        ? () => insertNext(id) : null,
                    remove: enabled && order.length > 1 ? () => remove(i) : null,
                    earlier: enabled && i > 0 ? () => move(i, i - 1) : null,
                    later: enabled && i < order.length - 1 ? () => move(i, i + 1) : null,
                  );
                },
              ))),
            ),
          ),
        if (byId.isNotEmpty && widget.save != null)
          Padding(
            padding: EdgeInsets.fromLTRB(rowPadding, MpSpace.s1, rowPadding, MpSpace.s2),
            child: MpActionMenu(
              label: s.orderAdd,
              onVisibilityChanged: widget.onMenu,
              icon: MpIcons.plus,
              trigger: (focus, toggle) => MpButton(
                tooltip: s.orderAddMenuTip,
                icon: MpIcons.plus, label: s.orderAdd, focusNode: focus, expand: true,
                kind: ButtonKind.quiet, onPressed: _showSaving ? null : toggle,
              ),
              items: (close) {
                final choosePosition = current != null && current >= 0 && current < order.length - 1;
                var next = choosePosition;
                return [
                  if (choosePosition) StatefulBuilder(builder: (context, update) => Padding(
                    padding: const EdgeInsets.only(bottom: MpSpace.s1),
                    child: Segmented<bool>(values: [(true, s.orderAfterLive), (false, s.orderAtEnd)],
                      selected: next, onSelect: (v) => update(() => next = v)),
                  )),
                  for (final g in p.groups)
                    _SectionChoice(
                      title: names[g.id]!, line: snippet(g.id), group: g,
                      select: () {
                        close();
                        if (next) {
                          insertNext(g.id);
                        } else {
                          append(g.id);
                        }
                      },
                    ),
                ];
              },
            ),
          ),
        // Keep the drop target still when the first manual change makes
        // restoring the library order useful.
        if (editable && !canChoose && byId.isNotEmpty && (library ? named != null && !listEquals(order, once) : custom))
          Padding(
            padding: EdgeInsets.symmetric(horizontal: rowPadding),
            child: MpButton(
              label: library ? s.editEveryGroup : s.orderUseLibrary, icon: MpIcons.reset,
              tooltip: library ? s.orderOnceTip : s.orderUseLibraryTip,
              kind: ButtonKind.ghost, expand: true,
              onPressed: enabled ? () => choose(library ? 'once' : 'library') : null,
            ),
          ),
      ],
    );
  }
}

class _SectionChoice extends StatelessWidget {
  const _SectionChoice({required this.title, required this.line, required this.group, required this.select});
  final String title, line;
  final Group group;
  final VoidCallback select;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final letter = jumpLetter(title);
    return Pressable(
      semanticLabel: s.editAddTo(title),
      onPressed: select,
      builder: (_, st) => FocusRing(show: st.focused, child: AnimatedContainer(
        duration: st.pressed ? Duration.zero : t.dur(MpMotion.durPress),
        curve: MpMotion.easeOut,
        width: 308,
        padding: const EdgeInsets.symmetric(vertical: MpSpace.s1, horizontal: MpSpace.s2),
        decoration: BoxDecoration(
          color: st.pressed ? t.c.bgControlPress : st.hovered ? t.c.bgControlHover : null,
          borderRadius: BorderRadius.circular(MpRadius.control),
        ),
        child: Row(children: [
          _PartMark(group: group),
          const SizedBox(width: MpSpace.s2),
          Expanded(child: _PartText(title: title, line: line)),
          if (letter != null) MpTooltip(message: s.orderKey(letter), child: KeyCap(letter)),
        ]),
      )),
    );
  }
}

class _PartText extends StatelessWidget {
  const _PartText({required this.title, required this.line, this.live = false});
  final String title, line;
  final bool live;
  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        Flexible(child: MpTooltip(
          message: title, onlyWhenClipped: true,
          child: Text(title, style: t.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
        )),
        if (live) ...[
          const SizedBox(width: MpSpace.s1),
          ExcludeSemantics(child: const OnAirTag()),
        ],
      ]),
      MpTooltip(
        message: line, onlyWhenClipped: true,
        child: Text(line, style: t.caption.copyWith(color: t.c.text3), maxLines: 2, overflow: TextOverflow.ellipsis),
      ),
    ]);
  }
}

class _PartMark extends StatelessWidget {
  const _PartMark({required this.group});
  final Group group;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    // Keep the authored colour when one exists. Give uncoloured imports a consistent section cue.
    final color = group.color.length == 4 && group.color[3] > .4
        ? Color.from(alpha: 1, red: group.color[0], green: group.color[1], blue: group.color[2])
        : switch (group.name.toLowerCase().replaceAll(RegExp('[^a-z]'), '')) {
            'verse' || 'bait' => const Color(0xff90b7de),
            'chorus' || 'reff' || 'ref' || 'refrain' => const Color(0xff74c6ae),
            'bridge' => const Color(0xffd7a87f),
            'prechorus' || 'prereff' => const Color(0xffbe9eda),
            _ => t.c.text3,
          };
    return MpPartMark(color, height: t.height(30));
  }
}

class _OrderRow extends StatefulWidget {
  const _OrderRow({super.key, required this.title, required this.subtitle, required this.group, required this.index,
    required this.live, this.onMenu,
    required this.selected, required this.canDrag, required this.saving, required this.jump, this.repeat, this.repeatTwice, this.afterLive, this.earlier, this.later, this.remove});
  final String title, subtitle;
  final Group group;
  final int index;
  final bool selected, canDrag, saving;
  final bool live;
  final ValueChanged<bool>? onMenu;
  final VoidCallback jump;
  final VoidCallback? repeat, repeatTwice, afterLive, earlier, later, remove;

  @override
  State<_OrderRow> createState() => _OrderRowState();
}

class _OrderRowState extends State<_OrderRow> {
  final _focus = FocusNode();
  bool _menu = false;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final w = widget;
    final n = w.index + 1;
    final actions = s.orderActions(w.title, n);
    void jump() {
      if (w.saving) return;
      _focus.requestFocus();
      w.jump();
    }

    final commands = <(MpIcons, String, String?, VoidCallback?, String)>[
      if (w.afterLive != null) (MpIcons.plus, s.orderInsertNext, null, w.afterLive, s.orderInsertNextTip),
      (MpIcons.forward, s.orderRepeat, null, w.repeat, s.orderRepeatTip),
      if (w.repeatTwice != null) (MpIcons.forward, s.orderAddTwo, null, w.repeatTwice, s.orderAddTwoTip),
      (MpIcons.arrowUp, s.editMoveEarlier, keyName(Keys.moveEarlier), w.earlier, s.orderEarlierTip),
      (MpIcons.arrowDown, s.editMoveLater, keyName(Keys.moveLater), w.later, s.orderLaterTip),
      (MpIcons.trash, s.editTakeOut, 'Del', w.remove, s.orderTakeOutTip),
    ];
    return ObjectMenu(actions: [
      if (!w.saving) for (final (icon, label, keys, action, _) in commands)
        if (action != null) ObjectAction(label, icon, () {
          _focus.requestFocus();
          action();
        }, keys: keys),
    ], child: CallbackShortcuts(
      bindings: {
        Keys.moveEarlier: () => w.earlier?.call(),
        Keys.moveLater: () => w.later?.call(),
        Keys.moveLeft: () => w.earlier?.call(),
        Keys.moveRight: () => w.later?.call(),
        const SingleActivator(LogicalKeyboardKey.delete): () => w.remove?.call(),
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: MpSpace.s0 / 2),
        child: Pressable(
          focusNode: _focus, revealOnHover: true, selected: w.selected, onPressed: jump,
          semanticLabel: '${w.live ? "${s.live} " : ""}$n. ${w.title}. ${w.subtitle}',
          builder: (ctx, st) {
            final reveal = w.repeat != null && (st.hovered || st.focused || w.selected || _menu);
            final radius = BorderRadius.circular(MpRadius.control);
            // The Live border and tag change together. Only ease the fill.
            final row = Container(
              decoration: BoxDecoration(borderRadius: radius,
                border: Border.all(color: w.live ? t.c.live : w.selected ? t.c.selectStroke : t.c.strokeSubtle)),
              padding: const EdgeInsets.only(right: MpSpace.s1),
              child: LayoutBuilder(builder: (context, box) => Row(children: [
                if (w.canDrag)
                  ReorderableDragStartListener(
                    index: w.index,
                    enabled: !w.saving,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.grab,
                      child: MpTooltip(message: s.orderDrag,
                        child: SizedBox(width: 26, height: double.infinity, child: Center(
                          child: MpIcon(MpIcons.grip, size: 20, color: t.c.text3),
                        )),
                      ),
                    ),
                  )
                else const SizedBox(width: MpSpace.s2),
                ConstrainedBox(
                  constraints: BoxConstraints(minWidth: t.height(22)),
                  child: AnimatedContainer(
                    duration: t.dur(MpMotion.durPress), curve: MpMotion.easeOut,
                    padding: const EdgeInsets.symmetric(horizontal: MpSpace.s0),
                    height: t.height(22), alignment: Alignment.center,
                    decoration: BoxDecoration(color: w.selected ? t.c.text1 : null,
                      borderRadius: BorderRadius.circular(MpRadius.control)),
                    child: Text('$n', textAlign: TextAlign.center, maxLines: 1,
                      style: t.label.copyWith(color: w.selected ? t.c.bgBase : t.c.text3,
                        fontFeatures: const [FontFeature.tabularFigures()])),
                  ),
                ),
                const SizedBox(width: MpSpace.s1),
                if (box.maxWidth >= 186 * t.textScale) ...[
                  _PartMark(group: w.group),
                  const SizedBox(width: MpSpace.s1),
                ],
                Expanded(child: _PartText(title: w.title, line: w.subtitle, live: w.live)),
                // On narrow rails Repeat stays in the menu. Hover never moves the lyrics.
                if (w.repeat != null && t.textScale < 1.4 && box.maxWidth >= 235 * t.textScale)
                  if (!_menu && (st.hovered || st.focused))
                    MpArrive(origin: Alignment.center, child: MpButton(
                      icon: MpIcons.forward, tooltip: s.orderRepeatTip, kind: ButtonKind.ghost, onPressed: w.repeat))
                  else
                    SizedBox(width: t.height(MpHeight.control)),
                if (reveal)
                  MpActionMenu(
                    icon: MpIcons.chevron, label: actions,
                    trigger: (focus, toggle) => MpButton(icon: MpIcons.chevron, semanticLabel: actions,
                      tooltip: _menu ? null : actions, kind: ButtonKind.ghost, focusNode: focus, onPressed: () { if (!w.saving) toggle(); }),
                    onVisibilityChanged: (open) {
                      w.onMenu?.call(open);
                      if (mounted && _menu != open) setState(() => _menu = open);
                    },
                    items: (close) => [
                      for (final (icon, label, keys, action, tip) in commands)
                        MpButton(
                          tooltip: tip, label: label, icon: icon, keys: keys, keyCap: true, kind: ButtonKind.ghost, expand: true,
                          onPressed: action == null ? null : () {
                            close();
                            _focus.requestFocus();
                            action();
                          },
                        ),
                    ],
                  )
                else if (w.repeat != null)
                  SizedBox(width: t.height(MpHeight.control)),
              ])),
            );
            return FocusRing(show: st.focused, child: AnimatedContainer(
              duration: st.pressed ? Duration.zero : t.dur(MpMotion.durPress),
              curve: MpMotion.easeOut,
              decoration: BoxDecoration(
                color: st.pressed ? t.c.bgControlPress : w.selected ? t.c.select :
                    st.hovered ? t.c.bgControlHover : t.c.bgRaised,
                borderRadius: radius,
              ),
              child: row,
            ));
          },
        ),
      ),
    ));
  }
}
