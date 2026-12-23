import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import '../api/pb/api.pb.dart' hide Action, Align;
import '../design/icons.dart';
import '../design/layout.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../show/keys.dart';
import '../show/playlist_pane.dart' show MpMenu, Watch, itemIcon;
import '../show/slide_tile.dart';
import '../state/slides.dart';
import 'check.dart';
import 'import.dart';
import 'plan.dart';

/// Plan (Ctrl+2): preparing the service, usually during the week. Libraries on the left, the search
/// with its results and a preview strip in the centre, the service playlist on the right with its
/// sections, stage notes, arrangements and the pre-service check (docs/ui/ia.md, Plan; the prototype's
/// planShell). Nothing here changes the screens.
class PlanScreen extends StatefulWidget {
  const PlanScreen({super.key, required this.plan});
  final PlanController plan;

  @override
  State<PlanScreen> createState() => _PlanScreenState();
}

/// Keys of the whole workspace, of the search field (results) and of the playlist list: one intent
/// each, so a key handled lower down never lands in another level's action.
class _Do extends Intent {
  const _Do(this.what);
  final String what;
}

class _Pick extends Intent {
  const _Pick(this.what);
  final String what;
}

class _Row extends Intent {
  const _Row(this.what);
  final String what;
}

class _PlanScreenState extends State<PlanScreen> {
  late final _query = TextEditingController(text: widget.plan.query.value);

  PlanController get p => widget.plan;

  @override
  void initState() {
    super.initState();
    _query.addListener(() => p.setQuery(_query.text));
    if (p.hits.value == null) p.search();
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _do(String what) {
    switch (what) {
      case 'search':
        p.searchFocus.requestFocus();
        _query.selection = TextSelection(baseOffset: 0, extentOffset: _query.text.length);
      case 'section':
        p.editing.value = Editing.newSection;
      case 'undo':
        p.undoEdit();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final lc = LayoutClass.current(context);
    final divider = Container(width: 1, color: t.c.stroke);
    return Shortcuts(
      shortcuts: const {
        Keys.find: _Do('search'),
        Keys.section: _Do('section'),
        Keys.undo: _Do('undo'),
      },
      child: Actions(
        actions: {_Do: CallbackAction<_Do>(onInvoke: (i) => _do(i.what))},
        child: ColoredBox(
          color: t.c.bgBase,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!lc.compact) ...[
                SizedBox(
                  width: lc.wideOrMore ? 248 : 220,
                  child: _Libraries(plan: p),
                ),
                divider,
              ],
              Expanded(
                child: _Results(plan: p, query: _query),
              ),
              divider,
              SizedBox(
                width: lc.compact ? 380 : (lc.wideOrMore ? 500 : 420),
                child: _Playlist(plan: p),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A pane's heading: 14 px semibold with an optional caption beside it (the prototype's .pane-head).
class _Head extends StatelessWidget {
  const _Head(this.title, {this.meta});
  final String title;
  final String? meta;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return Container(
      constraints: BoxConstraints(minHeight: t.height(44)),
      padding: const EdgeInsets.fromLTRB(MpSpace.s3, MpSpace.s2, MpSpace.s3, MpSpace.s1),
      child: Row(
        children: [
          Flexible(
            child: Semantics(
              header: true,
              child: Text(title, style: t.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ),
          if (meta != null) ...[
            const SizedBox(width: MpSpace.s1),
            Text(meta!, style: t.caption, maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ],
      ),
    );
  }
}

String _count(BuildContext context, int n) =>
    NumberFormat.decimalPattern(Localizations.localeOf(context).toString()).format(n);

// ---------------------------------------------------------------- libraries and playlists

class _Libraries extends StatelessWidget {
  const _Libraries({required this.plan});
  final PlanController plan;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    return ColoredBox(
      color: t.c.bgPanel,
      child: Watch([plan.show.lib, plan.library, plan.playlistId, plan.show.playlistId], (context) {
        final lib = plan.show.lib.value;
        final counts = <String, int>{};
        for (final p in lib.presentations.values) {
          counts[p.library] = (counts[p.library] ?? 0) + 1;
        }
        final libraries = counts.keys.toList()..sort((a, b) => counts[b]!.compareTo(counts[a]!));
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Head(s.planLibraries),
            for (final l in [null, ...libraries])
              _ListButton(
                label: l ?? s.planAll,
                count: _count(context, l == null ? lib.presentations.length : counts[l]!),
                on: plan.library.value == l,
                onPressed: () => plan.setLibrary(l),
              ),
            // a speaker's PDF or PowerPoint file into a library (docs/import/pptx.md)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1),
              child: MpButton(
                tooltip: s.planImportTip,
                label: s.planImport,
                icon: MpIcons.plus,
                kind: ButtonKind.ghost,
                expand: true,
                onPressed: plan.openImport,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(MpSpace.s3, MpSpace.s3, MpSpace.s3, MpSpace.s0),
              child: Text(s.planPlaylists, style: t.label),
            ),
            Expanded(
              child: ListView(
                children: [
                  for (final p in lib.allPlaylists)
                    _ListButton(
                      label: p.name,
                      count: _count(context, p.items.where((i) => !i.hasHeader() && !i.hasStageNote()).length),
                      on: plan.id == p.id,
                      onPressed: () => plan.choosePlaylist(p.id),
                    ),
                ],
              ),
            ),
          ],
        );
      }),
    );
  }
}

class _ListButton extends StatelessWidget {
  const _ListButton({required this.label, required this.count, required this.on, required this.onPressed});
  final String label, count;
  final bool on;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1),
      child: Pressable(
        onPressed: onPressed,
        selected: on,
        semanticLabel: '$label, $count',
        builder: (context, st) => FocusRing(
          show: st.focused,
          child: AnimatedContainer(
            duration: t.dur(MpMotion.durPress),
            height: t.height(MpHeight.row),
            padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1),
            decoration: BoxDecoration(
              color: on ? t.c.select : (st.pressed ? t.c.bgControl : (st.hovered ? t.c.bgRaised : null)),
              borderRadius: BorderRadius.circular(MpRadius.control),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(label, style: on ? t.bodyStrong : t.body, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
                Text(count, style: t.caption.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- search and results

class _Results extends StatefulWidget {
  const _Results({required this.plan, required this.query});
  final PlanController plan;
  final TextEditingController query;

  @override
  State<_Results> createState() => _ResultsState();
}

class _ResultsState extends State<_Results> {
  final _scroll = ScrollController();
  final _menu = MenuController();

  PlanController get p => widget.plan;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _step(int d, double row) {
    p.selectHit(p.selectedHit.value + d);
    if (!_scroll.hasClients) return;
    final top = p.selectedHit.value * row, view = _scroll.position.viewportDimension;
    if (top < _scroll.offset) _scroll.jumpTo(top);
    if (top + row > _scroll.offset + view) _scroll.jumpTo(top + row - view);
  }

  void _add() {
    final h = p.hit;
    if (h != null) p.add(h);
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final lc = LayoutClass.current(context);
    final row = t.height(MpHeight.row);
    return ColoredBox(
      color: t.c.bgPanel,
      child: LayoutBuilder(
        builder: (context, box) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(MpSpace.s3, MpSpace.s2, MpSpace.s3, MpSpace.s2),
              child: Row(
                children: [
                  if (lc.compact) ...[
                    // compact windows hide the library list; the menu keeps the choice (adaptive.md)
                    RawMenuAnchor(
                      controller: _menu,
                      overlayBuilder: (context, info) => Positioned(
                        left: info.anchorRect.left,
                        top: info.anchorRect.bottom + 4,
                        child: Watch([p.show.lib], (context) {
                          final libs = {for (final x in p.show.lib.value.presentations.values) x.library}.toList()
                            ..sort();
                          return MpMenu(
                            anchor: info, controller: _menu,
                            children: [
                              for (final l in [null, ...libs])
                                MpButton(
                                  tooltip: l == null ? s.planAllTip : s.planLibraryTip(l),
                                  label: l ?? s.planAll,
                                  kind: ButtonKind.ghost,
                                  expand: true,
                                  selected: p.library.value == l,
                                  onPressed: () {
                                    _menu.close();
                                    p.setLibrary(l);
                                  },
                                ),
                              MpButton(
                                tooltip: s.planImportTip,
                                label: s.planImport,
                                icon: MpIcons.plus,
                                kind: ButtonKind.ghost,
                                expand: true,
                                onPressed: () {
                                  _menu.close();
                                  p.openImport();
                                },
                              ),
                            ],
                          );
                        }),
                      ),
                      child: ValueListenableBuilder(
                        valueListenable: p.library,
                        builder: (context, l, _) => MpButton(
                          tooltip: s.planLibraryMenuTip(l ?? s.planAll),
                          label: l ?? s.planAll,
                          icon: MpIcons.chevron,
                          semanticLabel: '${s.planLibraries}: ${l ?? s.planAll}',
                          onPressed: () => _menu.isOpen ? _menu.close() : _menu.open(),
                        ),
                      ),
                    ),
                    const SizedBox(width: MpSpace.s1),
                  ],
                  Expanded(
                    child: Shortcuts(
                      shortcuts: const {
                        SingleActivator(LogicalKeyboardKey.arrowDown): _Pick('down'),
                        SingleActivator(LogicalKeyboardKey.arrowUp): _Pick('up'),
                        Keys.apply: _Pick('add'),
                        Keys.applyNumpad: _Pick('add'),
                      },
                      child: Actions(
                        actions: {
                          _Pick: CallbackAction<_Pick>(
                            onInvoke: (i) => switch (i.what) {
                              'down' => _step(1, row),
                              'up' => _step(-1, row),
                              _ => _add(),
                            },
                          ),
                        },
                        child: MpTextField(
                          controller: widget.query,
                          focusNode: p.searchFocus,
                          name: s.planSearchField,
                          hint: s.planSearchHint,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: MpSpace.s1),
                  KeyCap(keyName(Keys.find)),
                ],
              ),
            ),
            // after an import the search shows the new deck, its slides in the preview strip
            ImportPanel(
              plan: p,
              maxHeight: box.maxHeight * 0.28,
              onImported: (name, library) {
                p.setLibrary(library);
                widget.query.text = name;
              },
            ),
            Expanded(
              child: Watch([p.hits, p.selectedHit, p.query], (context) {
                final hits = p.hits.value;
                final list = hits?.hits ?? const <LibraryHit>[];
                final q = p.query.value;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      height: t.height(28),
                      padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3),
                      decoration: BoxDecoration(
                        border: Border(bottom: BorderSide(color: t.c.strokeSubtle)),
                      ),
                      child: DefaultTextStyle(
                        style: t.caption,
                        child: _Columns(
                          name: Text(s.planName),
                          library: Text(s.planLibrary),
                          line: Text(q.trim().isEmpty ? s.planFirstLine : s.planMatchingLine),
                          slides: Text(s.planSlides),
                        ),
                      ),
                    ),
                    Expanded(
                      child: hits != null && list.isEmpty && q.trim().isNotEmpty
                          ? Padding(
                              padding: const EdgeInsets.all(MpSpace.s4),
                              child: Text(s.planNoMatch(q.trim()), style: t.body.copyWith(color: t.c.text2)),
                            )
                          : ListView.builder(
                              controller: _scroll,
                              itemExtent: row,
                              itemCount: list.length + (hits != null && hits.total > list.length ? 1 : 0),
                              itemBuilder: (context, i) => i == list.length
                                  ? Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3, vertical: MpSpace.s1),
                                      child: Text(s.planFirstOf(list.length, hits!.total), style: t.caption),
                                    )
                                  : _HitRow(
                                      hit: list[i],
                                      query: q,
                                      selected: i == p.selectedHit.value,
                                      onPressed: () => p.selectHit(i),
                                      onAdd: () {
                                        p.selectHit(i);
                                        p.add(list[i]);
                                      },
                                    ),
                            ),
                    ),
                  ],
                );
              }),
            ),
            // compact: while the import panel is open the results keep the room; the strip comes back on close
            Watch(
              [p.importing],
              (context) => lc.compact && p.importing.value != null
                  ? const SizedBox.shrink()
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(height: 1, color: t.c.strokeSubtle),
                        SizedBox(
                          height: _Preview.height(t),
                          child: _Preview(plan: p),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The results' columns: name, library, line, slides and room for Add (the prototype's .rrow grid).
class _Columns extends StatelessWidget {
  const _Columns({required this.name, required this.library, required this.line, required this.slides, this.add});
  final Widget name, library, line, slides;
  final Widget? add;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(flex: 12, child: name),
      const SizedBox(width: MpSpace.s2),
      SizedBox(width: 80, child: library),
      const SizedBox(width: MpSpace.s2),
      Expanded(flex: 14, child: line),
      const SizedBox(width: MpSpace.s2),
      SizedBox(
        width: 48,
        child: Align(alignment: Alignment.centerRight, child: slides),
      ),
      const SizedBox(width: MpSpace.s2),
      SizedBox(width: 84, child: add),
    ],
  );
}

/// [text] with the part [query] matches marked, as the core matched it.
Widget markedText(BuildContext context, String text, String query, TextStyle style) {
  final t = MpTheme.of(context);
  final m = matchIn(text, query);
  final span = m == null
      ? TextSpan(text: text)
      : TextSpan(
          children: [
            TextSpan(text: text.substring(0, m.$1)),
            TextSpan(
              text: text.substring(m.$1, m.$2),
              style: TextStyle(backgroundColor: t.c.warn.withValues(alpha: 0.28)),
            ),
            TextSpan(text: text.substring(m.$2)),
          ],
        );
  return Text.rich(span, style: style, maxLines: 1, overflow: TextOverflow.ellipsis);
}

/// One result. Not a tab stop: the search field moves the selection with Up and Down (a combobox), and
/// Ctrl+Enter adds; the Add button shows on the selected row and on hover.
class _HitRow extends StatefulWidget {
  const _HitRow({
    required this.hit,
    required this.query,
    required this.selected,
    required this.onPressed,
    required this.onAdd,
  });
  final LibraryHit hit;
  final String query;
  final bool selected;
  final VoidCallback onPressed, onAdd;

  @override
  State<_HitRow> createState() => _HitRowState();
}

class _HitRowState extends State<_HitRow> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final h = widget.hit;
    return Semantics(
      selected: widget.selected,
      label: '${h.name}, ${h.library}, ${s.slides(h.slides)}',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onPressed,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3),
            color: widget.selected ? t.c.select : (_hover ? t.c.bgRaised : null),
            child: _Columns(
              name: markedText(context, h.name, h.title ? widget.query : '', t.body),
              library: Text(
                h.library,
                style: t.body.copyWith(color: t.c.text2),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              line: markedText(context, h.line, h.title ? '' : widget.query, t.body.copyWith(color: t.c.text2)),
              slides: Text(
                '${h.slides}',
                style: t.body.copyWith(color: t.c.text2, fontFeatures: const [FontFeature.tabularFigures()]),
              ),
              add: widget.selected || _hover
                  ? ExcludeFocus(
                      child: MpButton(
                        label: s.planAdd,
                        icon: MpIcons.plus,
                        tooltip: s.planAddHitTip, keys: keyName(Keys.apply),
                        onPressed: widget.onAdd,
                      ),
                    )
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- preview strip

/// The slides of the selected result, or of the selected playlist item in its arrangement with a
/// switch per slide for Next; a slide the check found something on has a triangle.
class _Preview extends StatefulWidget {
  const _Preview({required this.plan});
  final PlanController plan;

  /// Its heading, one row of tiles with their switch, and the padding under them.
  static double height(MpTheme t) =>
      t.height(44) + _PreviewState._tile * 9 / 16 + 5 + t.height(30) + MpSpace.s0 + t.height(24) + MpSpace.s3;

  @override
  State<_Preview> createState() => _PreviewState();
}

class _PreviewState extends State<_Preview> {
  final _scroll = ScrollController();
  final _nodes = <int, FocusNode>{};
  static const _tile = 200.0;

  PlanController get p => widget.plan;

  @override
  void initState() {
    super.initState();
    p.focusSlide.addListener(_reveal);
  }

  @override
  void dispose() {
    p.focusSlide.removeListener(_reveal);
    _scroll.dispose();
    for (final n in _nodes.values) {
      n.dispose();
    }
    super.dispose();
  }

  /// After a jump from the check: the slide scrolled into view and focused.
  void _reveal() {
    final i = p.focusSlide.value;
    if (i == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_scroll.hasClients) {
        _scroll.jumpTo((i * (_tile + MpSpace.s2) - MpSpace.s3).clamp(0, _scroll.position.maxScrollExtent));
      }
      WidgetsBinding.instance.addPostFrameCallback((_) => _nodes[i]?.requestFocus());
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final show = p.show;
    return Watch(
      [p.previewsItem, p.selectedItem, p.selectedHit, p.hits, show.docsVersion, show.lib, p.playlistId, p.check],
      (context) {
        final itemIndex = p.previewsItem.value ? p.selectedItem.value : null;
        final pl = p.playlist;
        final it = itemIndex != null && pl != null && itemIndex < pl.items.length ? pl.items[itemIndex] : null;
        final hit = it == null ? p.hit : null;
        final id = it != null && it.hasPresentation() ? it.presentation.presentationId : (hit?.id ?? '');
        final doc = show.doc(id);
        if (id.isEmpty || (it != null && !it.hasPresentation())) {
          return Center(
            child: Text(s.planPick, style: t.body.copyWith(color: t.c.text2)),
          );
        }
        final order = it != null ? p.orderOf(itemIndex!) : (doc?.order ?? const <SlideRef>[]);
        final flagged = {
          for (final f in p.check.value?.findings ?? const <Finding>[])
            if (f.item == itemIndex && f.slide != null) f.slide!,
        };
        final arrangement = it == null || doc == null ? null : _arrangementName(s, doc.presentation, it.presentation);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Head(
              it != null ? itemLabel(it, show.lib.value.presentations) : hit!.name,
              meta: [
                show.lib.value.presentations[id]?.library ?? hit?.library ?? '',
                s.slides(order.length),
                ?arrangement,
              ].where((x) => x.isNotEmpty).join(' · '),
            ),
            Expanded(
              child: ListView.separated(
                controller: _scroll,
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(MpSpace.s3, 0, MpSpace.s3, MpSpace.s3),
                itemCount: order.length,
                separatorBuilder: (_, _) => const SizedBox(width: MpSpace.s2),
                itemBuilder: (context, i) {
                  final sl = order[i];
                  return SizedBox(
                    width: _tile,
                    child: Column(
                      children: [
                        Stack(
                          children: [
                            SlideTile(
                              slide: sl,
                              count: order.length,
                              focusNode: _nodes.putIfAbsent(i, () => FocusNode(debugLabel: 'preview slide $i')),
                              onPressed: () {},
                            ),
                            if (flagged.contains(i))
                              Positioned(
                                right: MpSpace.s1,
                                top: MpSpace.s1,
                                child: MpIcon(MpIcons.warn, color: t.c.warn),
                              ),
                          ],
                        ),
                        if (it != null) ...[
                          const SizedBox(height: MpSpace.s0),
                          MpTooltip(
                            message: s.planPlaysTip,
                            child: MpSwitch(
                              label: s.planPlays,
                              value: sl.enabled,
                              onChanged: (on) => p.setEnabled(id, sl.slide.id, on),
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

/// The arrangement an item plays in, named as the menu names it (the core's fallback when it names
/// one that no longer exists).
String? _arrangementName(S s, Presentation doc, PresentationItem it, {bool short = false}) {
  if (doc.arrangements.isEmpty) return null;
  final own = doc.arrangements.where((a) => a.id == it.arrangement).firstOrNull;
  if (it.groupOrder.isNotEmpty) return songOrderSummary(s, doc, it);
  if (it.hasArrangement() && own != null) return arrangementTitle(own) ?? songOrderSummary(s, doc, it);
  final selected = doc.arrangements.where((a) => a.id == doc.selectedArrangement).firstOrNull;
  if (selected == null) return s.planEveryGroup;
  final name = arrangementTitle(selected) ?? songOrderSummary(s, doc, it);
  return short ? name : s.planArrangementDefault(name);
}

// ---------------------------------------------------------------- the service playlist

class _Playlist extends StatefulWidget {
  const _Playlist({required this.plan});
  final PlanController plan;

  @override
  State<_Playlist> createState() => _PlaylistState();
}

class _PlaylistState extends State<_Playlist> {
  final _nodes = <int, FocusNode>{};

  PlanController get p => widget.plan;

  FocusNode _node(int i) => _nodes.putIfAbsent(i, () => FocusNode(debugLabel: 'plan item $i'));

  @override
  void dispose() {
    for (final n in _nodes.values) {
      n.dispose();
    }
    super.dispose();
  }

  void _select(int i) {
    final n = p.playlist?.items.length ?? 0;
    if (n == 0) return;
    final j = i.clamp(0, n - 1);
    p.selectItem(j);
    _node(j).requestFocus();
  }

  Future<void> _move(int d) async {
    final i = p.selectedItem.value;
    if (i == null) return;
    await p.move(i, i + d);
    final j = p.selectedItem.value;
    if (j != null) _node(j).requestFocus();
  }

  Future<void> _remove() async {
    final i = p.selectedItem.value;
    if (i == null) return;
    await p.remove(i);
    final j = p.selectedItem.value;
    if (j != null) _node(j).requestFocus();
  }

  void _edit() {
    final i = p.selectedItem.value;
    final it = i == null ? null : p.playlist?.items[i];
    if (it != null && (it.hasHeader() || it.hasStageNote())) p.editing.value = Editing.at(i!);
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final show = p.show;
    final lc = LayoutClass.current(context);
    return ColoredBox(
      color: t.c.bgPanel,
      child: LayoutBuilder(
        builder: (context, box) => Watch(
          [show.lib, p.playlistId, show.playlistId, p.selectedItem, show.air, show.docsVersion, p.editing],
          (context) {
            final height = box.maxHeight;
            final pl = p.playlist;
            final items = pl?.items ?? const <PlaylistItem>[];
            final live = p.liveItem;
            final editing = p.editing.value;
            final playable = items.where((i) => !i.hasHeader() && !i.hasStageNote()).length;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Head(pl?.name ?? s.noPlaylist, meta: pl == null ? null : s.planItems(playable)),
                Padding(
                  padding: const EdgeInsets.fromLTRB(MpSpace.s3, 0, MpSpace.s3, MpSpace.s2),
                  child: Wrap(
                    spacing: MpSpace.s1,
                    runSpacing: MpSpace.s1,
                    children: [
                      MpButton(
                        label: s.planAddSection,
                        icon: MpIcons.plus,
                        tooltip: s.planAddSectionTip, keys: keyName(Keys.section),
                        onPressed: pl == null ? null : () => p.editing.value = Editing.newSection,
                      ),
                      MpButton(
                        tooltip: s.planAddNoteTip,
                        label: s.planAddNote,
                        icon: MpIcons.chat,
                        onPressed: pl == null ? null : () => p.editing.value = Editing.newNote,
                      ),
                      MpButton(
                        tooltip: s.planCheckTip,
                        label: s.planCheck,
                        icon: MpIcons.check,
                        strong: true,
                        onPressed: pl == null || (p.check.value?.running ?? false) ? null : p.runCheck,
                      ),
                    ],
                  ),
                ),
                CheckPanel(plan: p, maxHeight: height * 0.4),
                Expanded(
                  child: items.isEmpty && !editing.adding
                      ? Padding(
                          padding: const EdgeInsets.all(MpSpace.s4),
                          child: Text(s.planEmpty(keyName(Keys.apply)), style: t.body.copyWith(color: t.c.text2)),
                        )
                      : Shortcuts(
                          shortcuts: const {
                            SingleActivator(LogicalKeyboardKey.arrowUp): _Row('up'),
                            SingleActivator(LogicalKeyboardKey.arrowDown): _Row('down'),
                            SingleActivator(LogicalKeyboardKey.arrowUp, alt: true): _Row('move up'),
                            SingleActivator(LogicalKeyboardKey.arrowDown, alt: true): _Row('move down'),
                            SingleActivator(LogicalKeyboardKey.delete, includeRepeats: false): _Row('remove'),
                            SingleActivator(LogicalKeyboardKey.backspace): _Row('remove'),
                            SingleActivator(LogicalKeyboardKey.enter): _Row('edit'),
                          },
                          child: Actions(
                            actions: {
                              _Row: _ListAction((i) {
                                final at = p.selectedItem.value ?? -1;
                                switch (i.what) {
                                  case 'up':
                                    _select(at - 1);
                                  case 'down':
                                    _select(at + 1);
                                  case 'move up':
                                    _move(-1);
                                  case 'move down':
                                    _move(1);
                                  case 'remove':
                                    _remove();
                                  case 'edit':
                                    _edit();
                                }
                              }),
                            },
                            child: ReorderableList(
                              padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1),
                              itemCount: items.length + (editing.adding ? 1 : 0),
                              onReorderItem: p.move,
                              proxyDecorator: (child, _, _) => DecoratedBox(
                                decoration: BoxDecoration(
                                  color: t.c.bgRaised,
                                  borderRadius: BorderRadius.circular(MpRadius.control),
                                  boxShadow: MpShadow.flyout,
                                ),
                                child: child,
                              ),
                              itemBuilder: (context, i) {
                                final at = editing.adding ? p.insertAt : -1;
                                if (i == at) {
                                  return KeyedSubtree(
                                    key: const ValueKey('new'),
                                    child: _EditRow(plan: p, index: null),
                                  );
                                }
                                final k = editing.adding && i > at ? i - 1 : i;
                                if (editing.index == k) {
                                  return KeyedSubtree(
                                    key: ValueKey('edit $k'),
                                    child: _EditRow(plan: p, index: k),
                                  );
                                }
                                return _ItemRow(
                                  key: ValueKey('item $k'),
                                  index: k,
                                  plan: p,
                                  focusNode: _node(k),
                                  live: live == k,
                                  selected: p.selectedItem.value == k,
                                  tabStop: p.selectedItem.value == k || (p.selectedItem.value == null && k == 0),
                                  onSelect: () => _select(k),
                                );
                              },
                            ),
                          ),
                        ),
                ),
                // a hint, the first thing to go when the window is short
                if (!lc.short)
                  Container(
                    padding: const EdgeInsets.fromLTRB(MpSpace.s3, MpSpace.s1, MpSpace.s3, MpSpace.s2),
                    decoration: BoxDecoration(
                      border: Border(top: BorderSide(color: t.c.strokeSubtle)),
                    ),
                    child: Text(s.planHelp('${keyName(Keys.moveEarlier)}/↓', keyName(Keys.undo), keyName(Keys.apply)), style: t.caption),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// List keys act only on a row, never in a text field (renaming a section).
class _ListAction extends Action<_Row> {
  _ListAction(this.run);
  final void Function(_Row) run;

  @override
  bool isEnabled(_Row intent) =>
      FocusManager.instance.primaryFocus?.context?.findAncestorStateOfType<EditableTextState>() == null;

  @override
  Object? invoke(_Row intent) {
    run(intent);
    return null;
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({
    super.key,
    required this.index,
    required this.plan,
    required this.focusNode,
    required this.live,
    required this.selected,
    required this.tabStop,
    required this.onSelect,
  });
  final int index;
  final PlanController plan;
  final FocusNode focusNode;
  final bool live, selected;

  /// Roving focus: one row of the list is a tab stop, the selected one (else the first).
  final bool tabStop;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final it = plan.playlist!.items[index];
    final lib = plan.show.lib.value;
    final section = it.hasHeader(), note = it.hasStageNote();
    final pid = it.hasPresentation() ? it.presentation.presentationId : '';
    final summary = lib.presentations[pid];
    final missing = it.hasPresentation() && summary == null;
    final doc = it.hasPresentation() && !missing ? plan.show.doc(pid) : null;
    final name = itemLabel(it, lib.presentations);
    final meta = section
        ? null
        : note
        ? s.stageNote
        : it.hasMedia()
        ? s.mediaItem
        : missing
        ? s.notInLibrary
        : [
            summary!.library,
            s.slides(plan.orderOf(index).isEmpty ? summary.slides : plan.orderOf(index).length),
          ].join(' · ');
    focusNode.skipTraversal = !tabStop;
    return Pressable(
      focusNode: focusNode,
      onPressed: onSelect,
      onDoubleTap: section || note ? () => plan.editing.value = Editing.at(index) : null,
      selected: selected,
      semanticLabel: [name, ?meta, if (live) s.live].join(', '),
      builder: (context, st) => FocusRing(
        show: st.focused,
        child: AnimatedContainer(
          duration: t.dur(MpMotion.durPress),
          constraints: BoxConstraints(minHeight: t.height(MpHeight.row) + (meta == null ? 0 : 6)),
          margin: EdgeInsets.only(top: section && index > 0 ? MpSpace.s2 : 0),
          padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1, vertical: MpSpace.s0),
          decoration: BoxDecoration(
            color: selected ? t.c.select : (st.pressed ? t.c.bgControl : (st.hovered ? t.c.bgRaised : null)),
            borderRadius: BorderRadius.circular(MpRadius.control),
          ),
          child: Row(
            children: [
              ReorderableDragStartListener(
                index: index,
                child: MpTooltip(
                  message: s.planDrag,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.grab,
                    child: SizedBox(width: 18, height: 24, child: MpIcon(MpIcons.grip, color: t.c.text3)),
                  ),
                ),
              ),
              const SizedBox(width: MpSpace.s1),
              MpIcon(note ? MpIcons.chat : itemIcon(it, lib), color: missing ? t.c.text4 : t.c.text2),
              const SizedBox(width: MpSpace.s2),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      name,
                      maxLines: note ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                      style: section
                          ? t.label
                          : (live ? t.bodyStrong : t.body).copyWith(
                              color: missing ? t.c.text4 : (note ? t.c.text2 : t.c.text1),
                            ),
                    ),
                    if (meta != null) Text(meta, style: t.caption, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              if (doc != null && doc.presentation.arrangements.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(left: MpSpace.s1),
                  child: _ArrangementChip(plan: plan, index: index, doc: doc.presentation, item: it.presentation),
                ),
              if (live) ...[const SizedBox(width: MpSpace.s1), const OnAirTag()],
              const SizedBox(width: MpSpace.s0),
              ExcludeFocus(
                child: MpButton(
                  icon: MpIcons.trash,
                  kind: ButtonKind.ghost,
                  tooltip: live ? s.planLiveItem : s.planRemove(name.isEmpty ? s.stageNote : name),
                  onPressed: () => plan.remove(index),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Which arrangement the item plays in; a menu of the song's arrangements.
class _ArrangementChip extends StatefulWidget {
  const _ArrangementChip({required this.plan, required this.index, required this.doc, required this.item});
  final PlanController plan;
  final int index;
  final Presentation doc;
  final PresentationItem item;

  @override
  State<_ArrangementChip> createState() => _ArrangementChipState();
}

class _ArrangementChipState extends State<_ArrangementChip> {
  final _menu = MenuController();

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final doc = widget.doc;
    final current = _arrangementName(s, doc, widget.item, short: true) ?? '';
    final selected = doc.arrangements.where((a) => a.id == doc.selectedArrangement).firstOrNull;
    String label(Arrangement a) =>
        arrangementTitle(a) ?? songOrderSummary(s, doc, PresentationItem(arrangement: a.id));
    final explicit = widget.item.hasArrangement() && doc.arrangements.any((a) => a.id == widget.item.arrangement);
    void pick(String? id) {
      _menu.close();
      widget.plan.setArrangement(widget.index, id);
    }

    return RawMenuAnchor(
      controller: _menu,
      overlayBuilder: (context, info) => Positioned(
        right: MediaQuery.sizeOf(context).width - info.anchorRect.right,
        top: info.anchorRect.bottom + 4,
        child: MpMenu(
          anchor: info, controller: _menu, origin: Alignment.topRight,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(MpSpace.s1, MpSpace.s0, MpSpace.s1, MpSpace.s0),
              child: Text(s.planArrangement, style: t.label),
            ),
            MpButton(
              tooltip: selected == null ? s.planEveryGroupTip : s.planArrangementDefaultTip(label(selected)),
              label: selected == null ? s.planEveryGroup : s.planArrangementDefault(label(selected)),
              kind: ButtonKind.ghost,
              expand: true,
              selected: !explicit,
              onPressed: () => pick(null),
            ),
            for (final a in doc.arrangements.where((a) => a.id != doc.selectedArrangement))
              MpButton(
                tooltip: s.planArrangementTip(label(a)),
                label: label(a),
                kind: ButtonKind.ghost,
                expand: true,
                selected: explicit && widget.item.arrangement == a.id,
                onPressed: () => pick(a.id),
              ),
          ],
        ),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 150),
        child: Semantics(
          label: s.planArrangement,
          child: MpChip(
            label: current,
            trailing: MpIcon(MpIcons.chevron, size: 12, color: t.c.text2),
            onPressed: () => _menu.isOpen ? _menu.close() : _menu.open(),
          ),
        ),
      ),
    );
  }
}

/// A section's name or a stage note's text being typed: Enter keeps it, Esc leaves it as it was.
class _EditRow extends StatefulWidget {
  const _EditRow({required this.plan, required this.index});
  final PlanController plan;

  /// The item edited; null for a new one at the insert point.
  final int? index;

  @override
  State<_EditRow> createState() => _EditRowState();
}

class _EditRowState extends State<_EditRow> {
  late final PlaylistItem? _item = widget.index == null ? null : widget.plan.playlist!.items[widget.index!];
  late final _note = _item?.hasStageNote() ?? widget.plan.editing.value == Editing.newNote;
  late final _text = TextEditingController(text: _item == null ? '' : itemLabel(_item));
  final _focus = FocusNode(debugLabel: 'plan edit');
  var _done = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _finish(keep: false);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focus.requestFocus();
      _text.selection = TextSelection(baseOffset: 0, extentOffset: _text.text.length);
    });
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _finish({required bool keep}) async {
    if (_done) return;
    _done = true;
    final p = widget.plan;
    final text = _text.text.trim();
    p.editing.value = Editing.none;
    if (!keep || text.isEmpty || (_item != null && text == itemLabel(_item))) return;
    final item = _note ? PlaylistItem(stageNote: text) : PlaylistItem(header: text);
    if (widget.index == null) {
      await p.insert(item);
    } else {
      await p.replace(widget.index!, item);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1, vertical: MpSpace.s0),
      child: Row(
        children: [
          const SizedBox(width: 18 + MpSpace.s1),
          MpIcon(_note ? MpIcons.chat : MpIcons.header, color: t.c.text2),
          const SizedBox(width: MpSpace.s2),
          Expanded(
            child: MpTextField(
              controller: _text,
              focusNode: _focus,
              name: _note ? s.planNoteField : s.planSectionField,
              hint: _note ? s.planNoteHint : s.planNewSection,
              onSubmitted: (_) => _finish(keep: true),
            ),
          ),
        ],
      ),
    );
  }
}
