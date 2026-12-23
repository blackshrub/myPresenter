part of 'storyboard.dart';

Receives? _libraryDestination(String category) => switch (category) {
  'PPT' => Receives.RECEIVES_DECKS,
  'Media' || 'media' => Receives.RECEIVES_ANNOUNCEMENTS,
  _ => null,
};

bool _usesSource(Item item, String source, {required bool media}) => media
    ? item.hasMedia() && item.media.path == source
    : item.hasPresentation() && item.presentation.presentationId == source;

// Only the destination chosen here may receive the card. Opening the
// Library, browsing a title and changing categories never cue a slide.
extension _LibraryPlacement on _LibraryTabState {
  // Resolve a source by its stable identity. Two cards with different
  // planning titles can share lyrics or pages, even in different services.
  /// The segment that receives the card and already has this source.
  String? _alreadyHere(String source, {bool media = false, PasteLocation? destination}) {
    if (source.isEmpty || widget.songTarget != null) return null;
    final segment = widget.view.activePlan?.segments.where((g) => g.id == destination?.segmentId).firstOrNull;
    return segment != null && segment.items.any((item) => _usesSource(item, source, media: media))
        ? S.of(context).libraryAlreadyHere(segment.name) : null;
  }

  Widget? _locations(String source, {bool media = false, PasteLocation? destination}) {
    if (source.isEmpty || widget.songTarget != null) return null;
    final view = widget.view;
    final lib = view.show.lib.value;
    final s = S.of(context);
    final t = MpTheme.of(context);
    bool matches(Item item) => _usesSource(item, source, media: media);
    if (widget.onEdit == null) {
      final here = _alreadyHere(source, media: media, destination: destination);
      return here == null ? null : Text(here, style: t.caption, maxLines: 1, overflow: TextOverflow.ellipsis);
    }
    final uses = <Rundown, List<(Segment, int, Item)>>{};
    for (final service in lib.rundowns) {
      if (service.archived) continue;
      for (final group in service.segments) {
        for (final (index, card) in group.items.indexed) {
          if (matches(card)) (uses[service] ??= []).add((group, index, card));
        }
      }
    }
    if (uses.isEmpty) return null;
    final count = uses.values.fold(0, (n, cards) => n + cards.length);
    final label = s.libraryLocations(count);
    final current = view.plan.id;
    final services = uses.keys.toList()..sort((a, b) {
      if ((a.id == current) != (b.id == current)) return a.id == current ? -1 : 1;
      return _bySchedule(a, b);
    });
    return Align(alignment: Alignment.centerLeft, child: MpActionMenu(
      key: ValueKey(('uses', source)), label: label, icon: MpIcons.list,
      trigger: (node, toggle) => MpButton(
        tooltip: s.libraryUsesTip(label),
        label: label, trailingIcon: MpIcons.chevron, focusNode: node, kind: ButtonKind.ghost,
        onPressed: _adding ? null : toggle,
      ),
      items: (close) => [
        for (final service in services) ...[
          Padding(padding: const EdgeInsets.all(MpSpace.s1), child: Semantics(header: true,
            child: Text(rundownTitle(service), style: t.bodyStrong))),
          for (final (group, index, card) in uses[service]!)
            Builder(builder: (context) {
              final title = itemLabel(playlistItemOf(card), lib.presentations);
              final position = '${group.name} · ${index + 1}';
              return MpButton(
                tooltip: s.libraryOpenUseTip(title, position),
                label: '$position  ·  $title', kind: ButtonKind.ghost, icon: MpIcons.right,
                semanticLabel: '${s.libraryOpenUse(title, position)}, ${rundownTitle(service)}',
                expand: true, wrapLabel: true, large: true,
                autofocus: service == services.first && card == uses[service]!.first.$3,
                onPressed: () {
                  close();
                  final latest = view.show.lib.value.rundown(service.id);
                  if (latest == null || latest.archived || !latest.segments.any((seg) =>
                      seg.items.any((it) => it.id == card.id && matches(it)))) {
                    view.show.say(StatusNote(Note.refused, arg: s.libraryUseChanged));
                    return;
                  }
                  view.show_(EditKind.rundown, id: service.id);
                  view.review(card.id);
                },
              );
            }),
        ],
      ],
    ));
  }

  String _editLabel(S s, LibraryHit hit) {
    if (hit.library == 'Song' || hit.library == 'SING') return s.editLyricsAction;
    final show = widget.view.show;
    if (hit.library == 'Liturgi' && show.core.protocolMinor >= 41) {
      final doc = show.cachedDoc(hit.id);
      if (doc != null && LiturgyPane.canOpen(doc.presentation)) return s.readingEdit;
    }
    return s.editSlidesAction;
  }

  // A search hit has a cue count. Only the document distinguishes broadcast
  // parts from audience pages. Never load the entire library to build a row.
  String? _countLabel(S s, LibraryHit hit) {
    if (hit.library != 'Liturgi') return s.slides(hit.slides);
    final doc = widget.view.show.cachedDoc(hit.id);
    if (doc == null) return null;
    final order = doc.order;
    if (doc.presentation.liturgyScreenId.isEmpty) return s.slides(order.length);
    return s.readingSummary(order.where((r) => r.reading?.part == 1).length, order.length);
  }

  Widget _documentActions(LibraryHit hit, double width, bool split, VoidCallback edit) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final label = _editLabel(s, hit);
    final add = _destination(
      contentKey: hit.id, expanded: !split,
      item: () => Item(id: newId(), presentation: PresentationItem(name: hit.name, presentationId: hit.id)),
      name: hit.name, category: widget.view.plan.library.value ?? hit.library,
    );
    final compact = add != null && width < (split ? 880 : 352) * t.textScale;
    final change = MpButton(
      icon: MpIcons.pencil, label: compact ? null : label, tooltip: compact ? label : hit.name,
      semanticLabel: '$label · ${hit.name}',
      kind: add == null ? ButtonKind.primary : ButtonKind.quiet, large: true,
      strong: add == null, expand: add == null && !split,
      onPressed: _adding || !widget.view.plan.resultsCurrent ? null : edit,
    );
    if (add == null) return change;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      change, const SizedBox(width: MpSpace.s1), if (split) add else Expanded(child: add),
    ]);
  }

  Widget? _destination({
    required String contentKey, required String category, required String name,
    required Item Function() item, required bool expanded,
  }) {
    final plan = widget.view.plan;
    return _destinationMenu(
      key: ValueKey((category, contentKey)), label: S.of(context).libraryDeckAdd, icon: MpIcons.plus,
      enabled: _media || plan.resultsCurrent, expanded: expanded, primary: true,
      source: contentKey, category: category,
      choose: (r, seg) => unawaited(_placeLibraryItem(item(), r, seg, category, name, contentKey)),
    );
  }

  Widget? _destinationMenu({
    required Key key, required String label, required MpIcons icon,
    required bool expanded, required bool primary, required bool enabled,
    required void Function(String planId, String segmentId) choose,
    required String category, String? source,
  }) {
    final view = widget.view;
    final show = view.show;
    bool available(Rundown r) => !r.archived && r.segments.isNotEmpty;
    if (show.remoteReadOnly || !show.lib.value.rundowns.any(available)) return null;
    final s = S.of(context);
    final t = MpTheme.of(context);
    return MpActionMenu(
      key: key, icon: icon, label: label, alignRight: true, large: primary,
      // Anchor each row for the life of this popup. Removing the focused
      // segment remotely must never hand Enter to a different destination.
      onVisibilityChanged: (open) => _openDestinations = open ? show.lib.value.rundowns.where(available).toList() : null,
      maxWidth: (360 * t.textScale).clamp(360.0, 520.0),
      trigger: (focus, toggle) => MpButton(
        tooltip: s.libraryAddMenuTip(label),
        icon: icon, label: label, kind: primary ? ButtonKind.primary : ButtonKind.standard,
        large: primary, strong: primary,
        focusNode: focus, busy: _adding, expand: expanded, wrapLabel: expanded,
        onPressed: !_adding && show.liveControlsAvailable && enabled ? toggle : null,
      ),
      items: (close) {
        final current = view.plan.id;
        final latest = {
          for (final r in show.lib.value.rundowns.where(available))
            for (final seg in r.segments) (r.id, seg.id): seg,
        };
        final services = (_openDestinations ?? show.lib.value.rundowns.where(available)).toList()..sort((a, b) {
          if ((a.id == current) != (b.id == current)) return a.id == current ? -1 : 1;
          return _bySchedule(a, b);
        });
        // Keep chronological order. Suggest only within the active service.
        final used = {
          if (source != null && source.isNotEmpty)
            for (final entry in latest.entries)
              if (entry.value.items.any((it) => _usesSource(it, source, media: _media))) entry.key,
        };
        final segments = services.first.id == current ? services.first.segments : const <Segment>[];
        final wants = _libraryDestination(category);
        final matches = segments.where((seg) => _receives(seg) == wants);
        final last = view._lastAdded;
        final selected = view.selectedSegmentId ??
            (last != null && last.plan == current && last.category == category ? last.segment : null);
        final match = matches.singleOrNull?.id ??
            (wants == null || matches.any((g) => g.id == selected) ? selected : null);
        final suggestion = segments.any((seg) => seg.id == match) && !used.contains((current, match)) ? match : null;
        final focus = suggestion ?? services.first.segments.first.id;
        Widget destination(Rundown r, Segment seg) {
          final id = (r.id, seg.id);
          final target = latest[id];
          final hint = target == null ? s.editPasteMissingSegment : used.contains(id) ? s.libraryUsedHere
              : r.id == current && seg.id == suggestion ? s.suggestedSegment : null;
          final name = target?.name ?? seg.name;
          return MpButton(
            tooltip: target == null ? s.editPasteMissingSegment : s.libraryAddToTip(name),
            key: ValueKey(id), label: [name, ?hint].join(' · '),
            icon: target == null ? MpIcons.warn : MpIcons.plus, kind: ButtonKind.ghost, large: true, wrapLabel: true, expand: true,
            autofocus: r.id == services.first.id && seg.id == focus,
            semanticLabel: [target == null ? name : s.editAddToSegment(name), rundownTitle(r), ?hint].join(', '),
            onPressed: () {
              close();
              final service = show.lib.value.rundown(r.id);
              if (target == null || service == null || service.archived || !service.segments.any((g) => g.id == seg.id)) {
                show.say(StatusNote(Note.refused, arg: s.editPasteMissingSegment));
                return;
              }
              choose(r.id, seg.id);
            },
          );
        }
        return [
          for (final r in services) ...[
            Container(
              padding: const EdgeInsets.all(MpSpace.s1),
              decoration: r == services.first ? null : BoxDecoration(border: Border(top: BorderSide(color: t.c.stroke))),
              child: Semantics(header: true, child: Text.rich(TextSpan(text: r.name, children: [
                if (_schedule(r).isNotEmpty) TextSpan(text: ' · ${_schedule(r)}', style: t.caption.copyWith(color: t.c.text2)),
              ]), style: t.bodyStrong)),
            ),
            for (final seg in r.segments) destination(r, seg),
          ],
        ];
      },
    );
  }
}
