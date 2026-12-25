import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../api/client.dart';
import '../api/pb/api.pb.dart' hide Align, Image;
import '../design/dialog.dart';
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../settings/cameras.dart' show hasCameras;
import '../settings/fields.dart';
import '../settings/setup.dart';
import '../state/show.dart' show Note, StatusNote;
import 'catalog.dart';
import 'maker.dart';
import 'preview.dart';
import 'search.dart';

/// A choice that is not a picture of the library: automatic, black, a colour or a file.
typedef BackgroundRule = ({String value, String label, String tip, MpIcons icon});

/// The booth draws the preview and keeps the church's own backgrounds.
bool canMakeBackgrounds(SetupController setup) => setup.core.protocolMinor >= 84;
bool drawsArt(SetupController setup) => setup.core.protocolMinor >= 85;
/// Layers, filters and the look of the whole over a picture of the church year.
bool drawsOverArt(SetupController setup) => setup.core.protocolMinor >= 86;

List<BackgroundChoice> churchBackgrounds(SetupController setup) => setup.looks.value?.backgrounds ?? const [];

List<String> backgroundWords(S s) => [s.bgWordsVerse, s.bgWordsChorus, s.bgWordsBridge];

/// The card that gets the background: its song, the card as the congregation sees it now, what a click does,
/// and its own lyric for a verse, the chorus and the bridge, as its screen writes it.
typedef BackgroundCard = ({String song, WidgetBuilder now, WidgetBuilder hint, List<RenderOutput>? lyrics});

/// Every place that shows a background opens the same library. A click takes the background and closes it.
void openBackgrounds(BuildContext context, SetupController setup, {required String selected,
    required ValueChanged<String> onSelect, List<BackgroundRule> rules = const [], String? title, BackgroundCard? card}) {
  final s = S.of(context);
  final making = ValueNotifier(false);
  openReview(context, title ?? s.bgLibrary, (close) => MpArrive(panel: true, child: Builder(builder: (context) => SizedBox(
    height: 860, // or what the window leaves above the strip
    child: BackgroundBrowser(setup: setup, selected: selected, rules: rules, title: title ?? s.bgLibrary, card: card, onClose: close, onSelect: (value) {
      close();
      onSelect(value);
    }, onMaking: (on) => making.value = on),
  ))), width: 1520, hidden: making);
}

/// A row that names the background in use and opens the library.
class BackgroundField extends StatelessWidget {
  const BackgroundField({super.key, required this.setup, required this.label, required this.summary, required this.selected,
    required this.onSelect, this.rules = const [], this.tooltip, this.notice, this.alert = false, this.icon, this.flush = true, this.card});
  final SetupController setup;
  final String label, summary, selected;
  final ValueChanged<String>? onSelect;
  final List<BackgroundRule> rules;
  final String? tooltip, notice;
  /// The notice needs attention: the background is gone.
  final bool alert;
  final MpIcons? icon;
  final bool flush;
  final BackgroundCard? card;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    MpTooltip(message: tooltip ?? S.of(context).bgOpenTip, child: MpDisclosureRow(label: label, summary: summary, icon: icon, flush: flush,
      onPressed: onSelect == null ? null : () => openBackgrounds(context, setup, selected: selected, rules: rules, title: label, card: card, onSelect: onSelect!))),
    if (notice != null) Padding(padding: EdgeInsets.symmetric(horizontal: flush ? 0 : MpSpace.s1), child: Row(
      crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (alert) ...[MpIcon(MpIcons.warn, color: MpTheme.of(context).c.warn), const SizedBox(width: MpSpace.s1)],
        Expanded(child: Text(notice!, style: MpTheme.of(context).caption.copyWith(color: alert ? MpTheme.of(context).c.text1 : null))),
      ])),
  ]);
}

/// Ctrl+Z in the library brings a background back as it was: after a delete, and after a change was saved.
Future<void> Function() undoBackground(S s, SetupController setup, String id, String name, String recipe) {
  final show = setup.show;
  late final Future<void> Function() back;
  back = () async {
    show.libraryUndo.remove(back);
    try {
      await setup.core.request(Request(editBackground: EditBackground(id: id, name: name, recipe: recipe)));
      show.say(StatusNote(Note.editor, arg: s.bgRestored(name)));
    } on CoreError catch (e) {
      show.say(StatusNote(Note.refused, arg: e.message));
    }
  };
  show.libraryUndo.add(back);
  return back;
}

/// Takes the background out of the library. Undo puts it back with the same name and place, also after the message is gone.
/// False: it is on a screen now and stays. [songs] of the open rundown use it, so it asks first.
Future<bool> deleteBackground(S s, SetupController setup, BackgroundChoice b, {OverlayState? overlay, List<String> songs = const []}) async {
  if (songs.isNotEmpty && overlay != null && !await confirm(overlay, title: s.bgDeleteUsedTitle(b.name), body: s.bgDeleteUsedBody(songs.toSet().join(', ')),
      keep: s.editCancel, act: s.bgDelete, destructive: true)) { return true; }
  final id = backgroundId(b.path), show = setup.show;
  try {
    await setup.core.request(Request(editBackground: EditBackground(id: id, delete: true)));
  } on CoreError catch (e) {
    if (e.message == 'DELETE_ON_AIR') return false;
    show.say(StatusNote(Note.refused, arg: e.message));
    return true;
  }
  final back = undoBackground(s, setup, id, b.name, b.recipe);
  show.say(StatusNote(Note.editor, arg: s.bgDeleted(b.name), undo: true, onUndo: back));
  return true;
}

/// The songs of the open rundown that a background of the library can go to, and what puts it there.
typedef BackgroundSongs = ({List<({String id, String name, String detail, String path})> cards, void Function(String card, String path) use});

/// Where the library was left. Its page goes away when the operator looks at Live.
class BackgroundPlace {
  String group = '', shown = '';
  /// Opens the maker with an empty background.
  VoidCallback? make;
}

class BackgroundBrowser extends StatefulWidget {
  const BackgroundBrowser({super.key, required this.setup, this.selected = '', this.onSelect, this.rules = const [], this.title, this.onClose,
    this.find, this.onFind, this.songs, this.place, this.onMaking, this.card});
  final SetupController setup;
  final String selected;
  /// Null in the library of the editor: there a click only shows the background.
  final ValueChanged<String>? onSelect;
  final List<BackgroundRule> rules;
  final String? title;
  final VoidCallback? onClose;
  /// The search field of the page around it. Null: the browser has its own.
  final String? find;
  final ValueChanged<String>? onFind;
  final BackgroundSongs? songs;
  final BackgroundPlace? place;
  /// The maker opens or closes.
  final ValueChanged<bool>? onMaking;
  final BackgroundCard? card;

  @override
  State<BackgroundBrowser> createState() => _BackgroundBrowserState();
}

class _BackgroundBrowserState extends State<BackgroundBrowser> {
  final _find = TextEditingController(), _field = FocusNode(), _scroll = ScrollController(), _rail = ScrollController();
  /// Null: the group of the background in use, once the catalogue is read.
  late String? _pickedGroup = widget.place?.group;
  // The church's own lead the list of all, so those need no group.
  String get _group => _pickedGroup ?? (widget.onSelect == null ? '' : _catalog?.ready[backgroundId(widget.selected)]?['group'] as String? ?? '');
  bool get _picker => widget.onSelect != null;
  /// The one that is chosen, and the one that the pointer rests on.
  late String _shown = widget.place?.shown ?? widget.selected;
  String _peek = '';
  /// The rule that the pointer rests on.
  BackgroundRule? _rule;
  /// This one could not be deleted: it is on a screen.
  String _live = '';
  /// The one in the preview is on a screen now.
  String _onAir = '';
  int _part = 0;
  /// The maker covers this page: its preview rests.
  bool _still = false, _making = false;
  Timer? _hover;
  BackgroundCatalog? _catalog = BackgroundCatalog.now;

  @override
  void initState() {
    super.initState();
    if (_catalog == null) unawaited(BackgroundCatalog.load().then((c) { if (mounted) setState(() => _catalog = c); }));
    unawaited(widget.setup.ensureLooks()); // the church's own
    widget.place?.make = () { if (mounted) _make(''); };
    // In its own window a name can be typed at once.
    if (widget.onClose != null) WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _field.requestFocus(); });
  }

  @override
  void didUpdateWidget(BackgroundBrowser old) {
    super.didUpdateWidget(old);
    if (_picker && old.selected != widget.selected) {
      _shown = widget.selected;
      _rule = null;
    }
  }

  @override
  void dispose() {
    _hover?.cancel();
    _find.dispose();
    _field.dispose();
    _scroll.dispose();
    _rail.dispose();
    super.dispose();
  }

  /// A group shows all that it has: the search ends.
  void _pick(String group) {
    if (widget.find?.isNotEmpty == true) widget.onFind?.call('');
    setState(() {
      _pickedGroup = group;
      widget.place?.group = group;
      _peek = '';
      _find.clear();
      if (_scroll.hasClients) _scroll.jumpTo(0);
    });
  }

  void _choose(String path) => setState(() { _shown = path; widget.place?.shown = path; _peek = ''; });

  void _look(String path) {
    _hover?.cancel();
    _hover = Timer(const Duration(milliseconds: 130), () { if (mounted && (path != _peek || _rule != null)) setState(() { _peek = path; _rule = null; }); });
  }

  void _lookRule(BackgroundRule? rule) {
    _hover?.cancel();
    if (rule == null) return; // what it showed stays, as with the pictures
    _hover = Timer(const Duration(milliseconds: 130), () { if (mounted) setState(() { _rule = rule; _peek = ''; }); });
  }

  void _make(String path, {bool copy = false}) {
    _hover?.cancel();
    setState(() { _making = true; _peek = ''; });
    widget.onMaking?.call(true);
    unawaited(openMaker(context, widget.setup, path: path, copy: copy, lyrics: widget.card?.lyrics, onSaved: (saved, use) {
      if (use && _picker) { widget.onSelect!(saved); } else if (mounted) { _pick('@church'); _choose(saved); }
    }, canUse: _picker).then((_) {
      if (!mounted) return;
      widget.onMaking?.call(false);
      setState(() => _making = false);
    }));
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(valueListenable: widget.setup.looks, builder: (context, _, _) {
    final s = S.of(context), t = MpTheme.of(context), c = _catalog?.knownTo(widget.setup.core.protocolMinor);
    if (c == null) return const SizedBox.shrink();
    final church = churchBackgrounds(widget.setup), can = canMakeBackgrounds(widget.setup);
    // A booth from before 1.84 knows only the backgrounds that it lists itself.
    final all = [for (final g in backgroundGroups(s, c, church, art: drawsArt(widget.setup))) if (can || g.key.startsWith('@')) g];
    final find = widget.find ?? _find.text;
    // The last one of the church can be gone, and its group with it.
    final only = all.any((g) => g.key == _group) ? _group : '';
    final groups = find.trim().isNotEmpty ? searchBackgrounds(c, all, find) : [for (final g in all) if (only.isEmpty || g.key == only) g];
    bool has(List<BackgroundGroup> groups, String path) => groups.any((g) => g.items.any((i) => i.path == path));
    // A picker first shows what is in use now: one of these, or a rule without a picture of its own.
    final rule = _rule ?? (_picker ? widget.rules.where((r) => r.value == widget.selected).firstOrNull : null);
    final shown = _rule != null ? '' : _picker && has(groups, _peek) ? _peek : has(_picker ? all : groups, _shown) ? _shown
        : rule != null ? '' : groups.firstOrNull?.items.first.path ?? '';
    return TickerMode(enabled: !_making, child: LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth >= 760 * t.textScale, side = box.maxWidth >= 980 * t.textScale;
      if (_picker && box.maxWidth < 560 * t.textScale) return _panel(s, t, c, church, all, groups, only, shown, rule, can);
      final make = MpButton(label: s.bgMake, icon: MpIcons.plus, tooltip: s.bgMakeTip, onPressed: () => _make(''));
      // The page of the library has its own title, search and button to make one.
      final inPage = widget.find != null && widget.title == null;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (!inPage) ...[Row(children: [
          if (widget.title != null) ...[
            // Not Flexible: that would keep its unused share, and the buttons would miss the right edge.
            ConstrainedBox(constraints: BoxConstraints(maxWidth: box.maxWidth * .36), child: MpTooltip(message: widget.card?.song ?? widget.title!, onlyWhenClipped: true, excludeFromSemantics: true, child: Semantics(header: true,
              child: Text(widget.card == null ? widget.title! : s.bgFor(widget.card!.song), style: t.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis)))),
            const SizedBox(width: MpSpace.s4),
          ],
          if (widget.find == null) Expanded(child: Align(alignment: Alignment.centerLeft, child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: MpTextField(controller: _find, focusNode: _field, name: s.bgFindName, hint: s.bgFind, onChanged: (_) => setState(() {}),
              onEscape: () => _find.text.isEmpty && widget.onClose != null ? widget.onClose!() : setState(_find.clear)),
          ))) else const Spacer(),
          const SizedBox(width: MpSpace.s2),
          if (can) make,
          if (widget.onClose != null) ...[
            const SizedBox(width: MpSpace.s1),
            MpButton(icon: MpIcons.x, kind: ButtonKind.ghost, semanticLabel: s.bgClose, tooltip: s.bgCloseTip, onPressed: widget.onClose),
          ],
        ]),
        const SizedBox(height: MpSpace.s3)],
        if (!wide) Padding(padding: const EdgeInsets.only(bottom: MpSpace.s2), child: Row(children: [
          for (final r in widget.rules) Padding(padding: const EdgeInsets.only(right: MpSpace.s1), child: MpButton(label: r.label, icon: r.icon,
            tooltip: r.tip, kind: ButtonKind.quiet, selected: r.value == widget.selected, onPressed: () => widget.onSelect?.call(r.value))),
          Expanded(child: ChoiceMenu<String>(label: s.bgCategory, selected: _group,
            values: [('', s.bgAll), for (final g in all) (g.key, g.name)], onSelect: _pick)),
        ])),
        Expanded(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (wide) ...[
            SizedBox(width: 216 * t.textScale, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: _groups(s, t, all, only, side)),
            ])),
            const SizedBox(width: MpSpace.s3),
          ],
          Expanded(child: groups.isEmpty ? !can ? Center(child: Text(s.songUpdateCore, style: t.body)) : NothingFound(text: s.bgNone, onClear: () {
                widget.onFind?.call('');
                setState(_find.clear);
              })
              : _tiles(s, t, groups, can, _picker ? widget.selected : shown)),
          if (side && (shown.isNotEmpty || rule != null)) ...[
            const SizedBox(width: MpSpace.s4),
            SizedBox(width: (box.maxWidth * .3).clamp(320.0, 460.0), child: shown.isEmpty ? _ruleNow(s, t, rule!)
              : _details(s, t, c, church, shown, can)),
          ],
        ])),
      ]);
    }));
  });

  /// The library beside the slides of a song: what it gives the song on top, the choices under it.
  Widget _panel(S s, MpTheme t, BackgroundCatalog c, List<BackgroundChoice> church, List<BackgroundGroup> all, List<BackgroundGroup> groups,
      String only, String shown, BackgroundRule? rule, bool can) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    ClipRRect(borderRadius: BorderRadius.circular(MpRadius.card), child: AspectRatio(aspectRatio: 16 / 9, child: shown.isEmpty
        ? rule?.value == 'off' ? const ColoredBox(color: Color(0xff000000))
            : widget.card == null ? ColoredBox(color: t.c.bgMat) : IgnorePointer(child: ExcludeFocus(child: widget.card!.now(context)))
        : _picture(s, t, church, shown, can))),
    const SizedBox(height: MpSpace.s1),
    // Two lines for the longest hint: nothing under it moves while the pointer goes over the pictures.
    MpTooltip(message: shown.isEmpty ? rule?.tip ?? '' : '', child: Row(children: [
      Expanded(child: Text(shown.isEmpty ? rule?.label ?? '' : backgroundName(s, shown, church) ?? '', style: t.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis)),
      if (shown.isEmpty ? rule?.value == widget.selected : shown == widget.selected) Text(s.bgInUse, style: t.caption),
    ])),
    const SizedBox(height: MpSpace.s0),
    if (widget.card != null) widget.card!.hint(context),
    const SizedBox(height: MpSpace.s2),
    Wrap(spacing: MpSpace.s1, runSpacing: MpSpace.s1, children: [
      for (final r in widget.rules) RestRegion(onRest: () => _lookRule(r), onLeave: () => _lookRule(null), child: MpButton(label: r.label, icon: r.icon,
        tooltip: r.tip, kind: ButtonKind.quiet, selected: r.value == widget.selected, onPressed: () => widget.onSelect?.call(r.value))),
      if (can) MpButton(label: s.bgMake, icon: MpIcons.plus, tooltip: s.bgMakeTip, kind: ButtonKind.quiet, onPressed: () => _make('')),
    ]),
    const SizedBox(height: MpSpace.s2),
    Row(children: [
      Expanded(flex: 3, child: MpTextField(controller: _find, focusNode: _field, name: s.bgFindName, hint: s.bgFind, onChanged: (_) => setState(() {}),
        onEscape: () => _find.text.isEmpty ? _field.unfocus() : setState(_find.clear))),
      const SizedBox(width: MpSpace.s1),
      Expanded(flex: 2, child: ChoiceMenu<String>(label: s.bgCategory, selected: only,
        values: [('', s.bgAll), for (final g in all) (g.key, g.name)], onSelect: _pick)),
    ]),
    const SizedBox(height: MpSpace.s2),
    Expanded(child: groups.isEmpty ? !can ? Center(child: Text(s.songUpdateCore, style: t.body)) : NothingFound(text: s.bgNone, onClear: () => setState(_find.clear))
        : _tiles(s, t, groups, can, widget.selected)),
  ]);

  /// The background moves as on the screens, with the words of the song on it.
  Widget _picture(S s, MpTheme t, List<BackgroundChoice> church, String seen, bool can) => !can ? backgroundPicture(widget.setup, seen)
      : BackgroundMotion(core: widget.setup.core, path: seen, scene: seen, words: backgroundWords(s)[_part], card: widget.card?.lyrics?.elementAtOrNull(_part),
          part: _part, width: 640, paused: (_still || t.reducedMotion) && !isCamera(seen), still: backgroundPicture(widget.setup, seen),
          onAir: (on) => setState(() { _onAir = on ? seen : ''; if (!on) _live = ''; }));

  Widget _groups(S s, MpTheme t, List<BackgroundGroup> all, String only, bool side) {
    Widget row(String label, bool selected, VoidCallback onPressed, {String? when, MpIcons? icon, String? tip, bool inUse = false}) {
      // What is in use has a check. The highlight shows only the group on view.
      final lit = selected && !inUse;
      // The window lies one step lighter than a page, and so does the row under the pointer.
      final over = _picker ? t.c.bgControlPress : t.c.bgControlHover;
      final row = Pressable(semanticLabel: when == null ? label : '$label, $when', selected: selected, onPressed: onPressed, builder: (context, state) =>
        FocusRing(show: state.focused, child: AnimatedContainer(
          duration: state.pressed ? Duration.zero : t.dur(MpMotion.durPress), curve: MpMotion.easeOut,
          constraints: BoxConstraints(minHeight: t.height(MpHeight.control)),
          padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1, vertical: MpSpace.s0),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(MpRadius.control),
            color: lit ? t.c.select : state.pressed ? t.c.bgControlPress : state.hovered ? over : over.withValues(alpha: 0)),
          child: ExcludeSemantics(child: Row(children: [
            if (icon != null) ...[MpIcon(icon, color: selected ? t.c.text1 : t.c.text2), const SizedBox(width: MpSpace.s1)],
            Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: t.body.copyWith(color: selected || state.hovered ? t.c.text1 : t.c.text2))),
            if (when != null) Padding(padding: const EdgeInsets.only(left: MpSpace.s1), child: Text(when, style: t.caption)),
            if (selected && inUse) Padding(padding: const EdgeInsets.only(left: MpSpace.s1), child: MpIcon(MpIcons.check, color: t.c.text1)),
          ])),
        )));
      return tip == null ? row : MpTooltip(message: tip, excludeFromSemantics: true, child: row);
    }
    final finding = (widget.find ?? _find.text).trim().isNotEmpty, seasons = _catalog!.seasons;
    Widget heading(String text) => Padding(padding: const EdgeInsets.fromLTRB(MpSpace.s1, MpSpace.s3, MpSpace.s1, MpSpace.s0),
      child: Semantics(header: true, child: Text(text, style: t.label)));
    Widget group(BackgroundGroup g) => row(g.name, !finding && only == g.key, () => _pick(g.key), when: g.when);
    return MoreEdge(child: ListView(controller: _rail, padding: const EdgeInsets.only(right: MpSpace.s1, bottom: MpSpace.s2), children: [
      // Resting on a rule shows beside the list what it does.
      for (final r in widget.rules) RestRegion(onRest: () => _lookRule(r), onLeave: () => _lookRule(null), child:
        row(r.label, r.value == widget.selected, () => widget.onSelect?.call(r.value), icon: r.icon, tip: side ? null : r.tip, inUse: true)),
      if (all.isNotEmpty) ...[
        if (widget.rules.isNotEmpty) heading(s.bgLibrary),
        row(s.bgAll, !finding && only.isEmpty, () => _pick('')),
        for (final g in all) if (g.key.startsWith('@')) group(g),
        heading(s.bgChurchYear),
        for (final g in all) if (seasons.containsKey(g.key)) group(g),
        heading(s.bgThemes),
        for (final g in all) if (!seasons.containsKey(g.key) && !g.key.startsWith('@')) group(g),
      ],
    ]));
  }

  Widget _tiles(S s, MpTheme t, List<BackgroundGroup> groups, bool can, String chosen) => LayoutBuilder(builder: (context, box) {
    final columns = math.max((box.maxWidth / (188 * t.textScale)).floor(), box.maxWidth >= 480 * t.textScale ? 3 : 2).clamp(2, 8);
    final width = (box.maxWidth - 2 * MpSpace.s0 - (columns - 1) * MpSpace.s2) / columns;
    return CustomScrollView(controller: _scroll, slivers: [
      for (final g in groups) if (backgroundSets(s, _catalog!, g.items) case final sets) ...[
        SliverToBoxAdapter(child: Padding(padding: EdgeInsets.fromLTRB(MpSpace.s0, g == groups.first ? 0 : MpSpace.s4, MpSpace.s0, MpSpace.s1),
          child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Semantics(header: true, child: Text(g.name, style: t.bodyStrong)),
            if (g.when != null) ...[const SizedBox(width: MpSpace.s1), Text(g.when!, style: t.caption)],
            if (g.key == '@camera' && widget.setup.openSettings != null && hasCameras(widget.setup)) ...[const Spacer(),
              MpButton(label: s.camManage, icon: MpIcons.gear, kind: ButtonKind.quiet, tooltip: s.camManageTip, onPressed: () {
                widget.onClose?.call();
                widget.setup.openSettings!('cameras');
              })],
          ]))),
        SliverPadding(padding: const EdgeInsets.symmetric(horizontal: MpSpace.s0), sliver: SliverGrid.builder(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: columns, mainAxisExtent: BackgroundSetTile.heightOf(t, width, sets),
            mainAxisSpacing: MpSpace.s2, crossAxisSpacing: MpSpace.s2),
          itemCount: sets.length,
          itemBuilder: (context, i) {
            final own = g.key == '@church';
            return BackgroundSetTile(key: ValueKey(sets[i].items.first.path), set: sets[i], versions: BackgroundSetTile.versionsIn(sets),
              picture: (path) => backgroundPicture(widget.setup, path), chosen: chosen, onLook: _look,
              // The preview of a picker stays, so the parts of the song can be tried on it.
              onLeave: _picker ? () => _hover?.cancel() : () => _look(''),
              onPressed: (path) {
                _hover?.cancel();
                if (_picker) { widget.onSelect!(path); } else { _choose(path); }
              },
              edit: !can || widget.onSelect == null || g.key == '@camera' ? null : (label: own ? s.bgEdit : s.bgMakeFrom, tip: own ? s.bgEditTip : s.bgMakeFromTip,
                onPressed: _make));
          },
        )),
      ],
      const SliverToBoxAdapter(child: SizedBox(height: MpSpace.s4)),
    ]);
  });

  /// Says which songs change: only this one.
  Widget _pickHint(S s, MpTheme t) => widget.card?.hint(context) ?? Text(s.bgPickHint, style: t.body);

  Widget _ruleNow(S s, MpTheme t, BackgroundRule rule) => SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    // Automatic has no picture of its own: this is what it gives this card now.
    if (rule.value == 'off' || rule.value.isEmpty && rule.value == widget.selected && widget.card != null) ...[
      ClipRRect(borderRadius: BorderRadius.circular(MpRadius.card), child: AspectRatio(aspectRatio: 16 / 9,
        child: rule.value == 'off' ? const ColoredBox(color: Color(0xff000000)) : IgnorePointer(child: ExcludeFocus(child: widget.card!.now(context))))),
      const SizedBox(height: MpSpace.s3),
    ],
    Text(rule.label, style: t.subtitle),
    if (rule.value == widget.selected) Text(s.bgInUse, style: t.caption),
    const SizedBox(height: MpSpace.s2),
    // The tooltip of a narrow window names the choice first. Here the title does.
    Text(rule.tip.substring(rule.tip.indexOf('. ') + 2), style: t.body),
  ]));

  Widget _details(S s, MpTheme t, BackgroundCatalog c, List<BackgroundChoice> church, String path, bool can) {
    // In the library the pointer changes only the picture. The name and the buttons stay with the one that was clicked.
    final peek = _picker ? '' : _peek, seen = peek.isEmpty ? path : peek;
    final own = churchBackground(path, church), ready = c.ready[backgroundId(path)];
    final used = _picker ? const <String>[] : {for (final card in widget.songs?.cards ?? const []) if (card.path == path) card.name as String}.toList();
    final group = isCamera(path) ? s.setCameras : ready == null ? s.bgChurch : named(c.seasons[ready['group']] ?? c.groups[ready['group']]!, s);
    return SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ClipRRect(borderRadius: BorderRadius.circular(MpRadius.card), child: AspectRatio(aspectRatio: 16 / 9,
        child: !can ? backgroundPicture(widget.setup, seen) : Stack(fit: StackFit.expand, children: [
          _picture(s, t, church, seen, can),
          Positioned(top: MpSpace.s1, left: MpSpace.s1, right: MpSpace.s1, child: PeekLabel(peek.isEmpty || peek == path ? null : backgroundLabel(s, peek, church))),
        ]))),
      if (can) ...[
        const SizedBox(height: MpSpace.s1),
        Row(children: [
          Expanded(child: Segmented<int>(values: [(0, s.bgVerse), (1, s.bgChorus), (2, s.bgBridge)], selected: _part, label: (_) => s.bgPartTip,
            onSelect: (v) => setState(() => _part = v))),
          const SizedBox(width: MpSpace.s1),
          if (!isCamera(path)) MpButton(icon: _still || t.reducedMotion ? MpIcons.play : MpIcons.pause, kind: ButtonKind.ghost, semanticLabel: _still ? s.bgPlay : s.bgPause,
            tooltip: _still ? s.bgPlayTip : s.bgPauseTip, onPressed: t.reducedMotion ? null : () => setState(() => _still = !_still)),
        ]),
      ],
      const SizedBox(height: MpSpace.s3),
      Semantics(liveRegion: true, child: Text(backgroundName(s, path, church) ?? church.firstWhere((b) => b.path == path).name, style: t.subtitle)),
      Row(children: [
        Flexible(child: Text([group, if (path == widget.selected && _picker) s.bgInUse].join(' · '), style: t.caption)),
        if (path == _onAir) Padding(padding: const EdgeInsets.only(left: MpSpace.s1), child: Tag(s.live, kind: TagKind.live)),
      ]),
      const SizedBox(height: MpSpace.s2),
      if (_picker) _pickHint(s, t)
      else if (widget.songs case final songs?) ChoiceMenu<String>(label: s.bgUseInSong, placeholder: s.bgUseInSong, icon: MpIcons.song, kind: ButtonKind.primary,
        values: [for (final card in songs.cards) (card.id, card.name)], selected: null,
        rowDetail: (id) { final card = songs.cards.firstWhere((v) => v.id == id); return card.path == path ? '${card.detail} · ${s.bgUsedHere}' : card.detail; },
        tooltip: s.bgUseInSongTip, searchHint: s.bgFindSong, onSelect: (card) => songs.use(card, path))
      else Text(s.bgLibraryHint, style: t.body),
      if (can && !_picker && !isCamera(path)) ...[
        const SizedBox(height: MpSpace.s1),
        Wrap(spacing: MpSpace.s1, runSpacing: MpSpace.s1, children: [
          MpButton(label: own != null ? s.bgEdit : s.bgMakeFrom, icon: MpIcons.pencil, tooltip: own != null ? s.bgEditTip : s.bgMakeFromTip,
            onPressed: () => _make(path)),
          if (own != null) MpButton(label: s.bgMakeFrom, icon: MpIcons.copy, kind: ButtonKind.ghost, tooltip: s.bgMakeFromTip, onPressed: () => _make(path, copy: true)),
          if (own != null) MpButton(label: s.bgDelete, icon: MpIcons.trash, kind: ButtonKind.ghost, tooltip: s.bgDeleteTip,
            // What is on a screen cannot go, so that needs no question.
            onPressed: () => unawaited(deleteBackground(s, widget.setup, own, overlay: Overlay.of(context), songs: _onAir == path ? const [] : used)
              .then((ok) { if (mounted) setState(() => _live = ok ? '' : path); }))),
        ]),
        MpReveal(visible: _live == path, child: Padding(padding: const EdgeInsets.only(top: MpSpace.s2), child: Semantics(liveRegion: true, child: Row(
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            MpIcon(MpIcons.warn, color: t.c.warn), const SizedBox(width: MpSpace.s1), Expanded(child: Text(s.bgDeleteLive, style: t.body))])))),
        // Last, so nothing moves under the pointer when a song gets the background.
        MpReveal(visible: used.isNotEmpty, child: Padding(padding: const EdgeInsets.only(top: MpSpace.s2), child: Row(
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            MpIcon(MpIcons.check, color: t.c.text1), const SizedBox(width: MpSpace.s1), Expanded(child: Text(s.bgUsedIn(used.join(', ')), style: t.body))]))),
      ],
    ]));
  }
}

/// A search without a result, and the way out of it.
class NothingFound extends StatelessWidget {
  const NothingFound({super.key, required this.text, required this.onClear});
  final String text;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context), t = MpTheme.of(context);
    return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
      Semantics(liveRegion: true, child: Text(text, style: t.body, textAlign: TextAlign.center)),
      const SizedBox(height: MpSpace.s2),
      MpButton(label: s.bgFindClear, tooltip: s.bgFindClearTip, onPressed: onClear),
    ]));
  }
}

/// Reports a picture that the pointer moves to and rests on. A list that moves under a still pointer changes nothing,
/// and a picture that is gone was left.
class RestRegion extends StatefulWidget {
  const RestRegion({super.key, required this.child, this.onEnter, this.onRest, this.onLeave});
  final Widget child;
  final VoidCallback? onEnter, onLeave;
  /// Called for each larger movement: the receiver waits until these end.
  final VoidCallback? onRest;

  @override
  State<RestRegion> createState() => _RestRegionState();
}

class _RestRegionState extends State<RestRegion> {
  bool _in = false;

  void _leave() {
    if (!_in) return;
    _in = false;
    widget.onLeave?.call();
  }

  @override
  void dispose() {
    _leave();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MouseRegion(onEnter: (_) => widget.onEnter?.call(), onExit: (_) => _leave(), onHover: (e) {
    if (_in && e.delta.distance <= 2) return;
    _in = true;
    widget.onRest?.call();
  }, child: widget.child);
}

/// Says that a picture shows what the pointer rests on, not what is chosen.
class PeekLabel extends StatelessWidget {
  const PeekLabel(this.name, {super.key});
  final String? name;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return Align(alignment: Alignment.topLeft, child: IgnorePointer(child: AnimatedOpacity(opacity: name == null ? 0 : 1,
      duration: t.dur(MpMotion.durMenu), child: Container(
        padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1, vertical: MpSpace.s0),
        decoration: BoxDecoration(color: t.c.bgPanel.withValues(alpha: .86), borderRadius: BorderRadius.circular(MpRadius.control)),
        child: Text(name == null ? '' : S.of(context).bgPeek(name!), style: t.caption.copyWith(color: t.c.text1),
          maxLines: 1, overflow: TextOverflow.ellipsis)))));
  }
}

/// A background, pattern or mood to choose. Resting the pointer on it shows it in the large preview.
class BackgroundTile extends StatelessWidget {
  const BackgroundTile({super.key, required this.name, required this.picture, required this.onPressed, this.selected = false,
    this.onLook, this.onLeave, this.edit, this.title, this.fill = false, this.lines = 1});
  final String name;
  final String? title;
  final Widget picture;
  final bool selected;
  /// The picture takes the height that the name leaves.
  final bool fill;
  final int lines;
  final VoidCallback onPressed;
  final VoidCallback? onLook, onLeave;
  final ({String label, String tip, VoidCallback onPressed})? edit;

  @override
  Widget build(BuildContext context) {
    final tile = VisualChoice(name: name, title: title, lines: lines, picture: (_) => picture, selected: selected,
      ratio: fill ? null : 16 / 9, onPressed: onPressed);
    return RestRegion(onRest: onLook, onLeave: onLeave,
      child: edit == null ? tile : _WithAction(edit: edit!, onLook: onLook, child: tile),
    );
  }
}

/// An object with its versions below it. The large picture shows the version that the pointer or the focus rests on.
/// One click on any of them chooses it.
class BackgroundSetTile extends StatefulWidget {
  const BackgroundSetTile({super.key, required this.set, required this.picture, required this.onPressed, this.versions = true,
    this.chosen = '', this.onLook, this.onLeave, this.edit});
  final BackgroundSet set;
  final Widget Function(String path) picture;
  final ValueChanged<String> onPressed;
  /// The tiles beside this one have versions. Without its own, the picture takes that place.
  final bool versions;
  final String chosen;
  final ValueChanged<String>? onLook;
  final VoidCallback? onLeave;
  final ({String label, String tip, ValueChanged<String> onPressed})? edit;

  static const _small = 24.0;
  /// A tile with one line of text.
  static double lineHeight(MpTheme t, double width) => width * 9 / 16 + t.height(30);
  static bool versionsIn(List<BackgroundSet> sets) => sets.any((v) => v.items.length > 1);
  static double heightOf(MpTheme t, double width, List<BackgroundSet> sets) =>
      lineHeight(t, width) + (versionsIn(sets) ? _small + MpSpace.s1 : sets.any((v) => _long(t, v.name, width)) ? t.height(18) : 0);
  /// The church names its own, and a name differs at its end.
  static bool _long(MpTheme t, String name, double width) {
    final text = TextPainter(text: TextSpan(text: name, style: t.label), textDirection: TextDirection.ltr)..layout();
    final long = text.width > width - 2 * MpSpace.s1 - 4;
    text.dispose();
    return long;
  }

  @override
  State<BackgroundSetTile> createState() => _BackgroundSetTileState();
}

class _BackgroundSetTileState extends State<BackgroundSetTile> {
  int? _at;

  void _see(int? at) { if (at != _at) setState(() => _at = at); }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context), items = widget.set.items, mine = items.indexWhere((v) => v.path == widget.chosen);
    final at = (_at ?? math.max(mine, 0)).clamp(0, items.length - 1), item = items[at], edit = widget.edit;
    final tile = BackgroundTile(name: item.name, title: widget.set.name, picture: widget.picture(item.path), selected: at == mine,
      fill: widget.versions && items.length == 1, lines: widget.versions ? 1 : 2,
      onLook: () => widget.onLook?.call(items[(_at ?? at).clamp(0, items.length - 1)].path), onLeave: widget.onLeave, onPressed: () => widget.onPressed(item.path),
      edit: edit == null ? null : (label: edit.label, tip: edit.tip, onPressed: () => edit.onPressed(item.path)));
    if (items.length == 1) return tile;
    Widget small(int i) => Container(
      margin: const EdgeInsets.symmetric(horizontal: 1.5), clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(4), color: t.c.bgMat),
      foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(4), border: Border.all(
        width: i == at ? 2 : 1, color: i == at ? t.c.text1 : t.c.strokeSubtle)),
      child: widget.picture(items[i].path));
    return MouseRegion(onExit: (_) => _see(null), child: Stack(fit: StackFit.expand, children: [
      tile,
      Positioned(left: 6 - 1.5, right: 6 - 1.5, bottom: MpSpace.s1, height: BackgroundSetTile._small, child: LayoutBuilder(builder: (context, box) {
        final width = math.min(BackgroundSetTile._small * 16 / 9 + 3, box.maxWidth / items.length);
        return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final (i, v) in items.indexed) SizedBox(width: width, child: RestRegion(onEnter: () => _see(i), onRest: () => widget.onLook?.call(v.path), child: Focus(canRequestFocus: false, skipTraversal: true,
              onFocusChange: (on) { _see(on ? i : null); if (on) widget.onLook?.call(v.path); },
              child: Pressable(semanticLabel: v.name, selected: i == mine,
                onPressed: () => widget.onPressed(v.path), builder: (context, state) => FocusRing(show: state.focused, radius: 4, child: small(i))))))]);
      })),
    ]));
  }
}

/// Fades the edge behind which a list goes on.
class MoreEdge extends StatefulWidget {
  const MoreEdge({super.key, required this.child, this.axis = Axis.vertical});
  final Widget child;
  final Axis axis;

  @override
  State<MoreEdge> createState() => _MoreEdgeState();
}

class _MoreEdgeState extends State<MoreEdge> {
  bool _before = false, _after = false;

  bool _measure(ScrollMetrics m) {
    if (m.axis != widget.axis) return false;
    final before = m.extentBefore > 1, after = m.extentAfter > 1;
    if (before != _before || after != _after) setState(() { _before = before; _after = after; });
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final upright = widget.axis == Axis.vertical;
    Color edge(bool more) => Color.fromRGBO(255, 255, 255, more ? 0 : 1);
    return NotificationListener<ScrollMetricsNotification>(onNotification: (n) => _measure(n.metrics),
      child: NotificationListener<ScrollUpdateNotification>(onNotification: (n) => _measure(n.metrics), child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (box) {
          final far = (28 / (upright ? box.height : box.width)).clamp(0.0, .5);
          return LinearGradient(begin: upright ? Alignment.topCenter : Alignment.centerLeft, end: upright ? Alignment.bottomCenter : Alignment.centerRight,
            colors: [edge(_before), edge(false), edge(false), edge(_after)], stops: [0, far, 1 - far, 1]).createShader(box);
        },
        child: widget.child)));
  }
}

/// The second action of a tile shows with the pointer or the focus on it.
class _WithAction extends StatefulWidget {
  const _WithAction({required this.edit, required this.child, this.onLook});
  final ({String label, String tip, VoidCallback onPressed}) edit;
  final Widget child;
  final VoidCallback? onLook;

  @override
  State<_WithAction> createState() => _WithActionState();
}

class _WithActionState extends State<_WithAction> {
  bool _over = false, _focus = false;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context), on = _over || _focus;
    return MouseRegion(onEnter: (_) => setState(() => _over = true), onExit: (_) => setState(() => _over = false),
      child: Focus(canRequestFocus: false, skipTraversal: true, onFocusChange: (v) {
        setState(() => _focus = v);
        if (v) widget.onLook?.call();
      }, child: Stack(fit: StackFit.expand, children: [
        widget.child,
        Positioned(top: 6, left: 6, child: AnimatedOpacity(opacity: on ? 1 : 0, duration: t.dur(MpMotion.durPress), child: ExcludeSemantics(
          excluding: !on, child: DecoratedBox(
            decoration: BoxDecoration(color: t.c.bgPanel, borderRadius: BorderRadius.circular(MpRadius.control)),
            child: MpButton(icon: MpIcons.pencil, kind: ButtonKind.ghost, semanticLabel: widget.edit.label,
              tooltip: widget.edit.tip, onPressed: widget.edit.onPressed))))),
      ])));
  }
}
