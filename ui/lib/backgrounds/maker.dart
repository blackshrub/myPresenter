import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../api/client.dart';
import '../api/pb/api.pb.dart' hide Image, Align;
import '../design/dialog.dart';
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../editors/draw.dart' show colorOfHex, hexOf;
import '../editors/look_editor.dart' show OutputColourWell;
import '../l10n/strings.dart';
import '../settings/fields.dart';
import '../settings/setup.dart';
import '../platform/recovery.dart' show DraftData;
import '../platform/window_frame.dart' show WindowDragArea, macDesktop, windowControlsWidth;
import '../show/chrome.dart' show GridRow;
import '../show/keys.dart' show EditorKeys;
import '../show/media_preview.dart';
import '../show/playlist_pane.dart' show MpActionMenu;
import '../state/show.dart' show Note, StatusNote;
import 'browser.dart';
import 'catalog.dart';
import 'preview.dart';
import 'recipe.dart';
import 'search.dart';

part 'maker_panel.dart';

/// Opens the background maker over the whole window. [path] names the background to start from: one of
/// the church is changed itself, unless a [copy] is wanted, and a ready one gives a new background. Empty: the first
/// ready one. Done when it closes.
Future<void> openMaker(BuildContext context, SetupController setup, {String path = '', required void Function(String path, bool use) onSaved,
    bool canUse = false, bool copy = false, List<RenderOutput>? lyrics, DraftData? draft}) {
  final overlay = Overlay.of(context), origin = FocusManager.instance.primaryFocus;
  late final OverlayEntry entry;
  final closed = Completer<void>();
  // The strip with the running service stays in view and in reach. F12 and the Live tab leave the work open.
  final window = WorkspaceWindow(covers: true);
  void close() {
    if (closed.isCompleted) return;
    closed.complete();
    entry.remove();
    entry.dispose();
    window.close();
    WorkspaceWindow.giveKeys(origin);
  }
  entry = OverlayEntry(builder: (context) => window.wrap(EditorKeys(child: LiveKeys.over(Semantics(scopesRoute: true, namesRoute: true,
    explicitChildNodes: true, label: S.of(context).bgMaker, child: MpArrive(panel: true,
      child: FutureBuilder(future: BackgroundCatalog.load(), builder: (context, state) => state.data == null ? const SizedBox.expand()
          : BackgroundMaker(setup: setup, catalog: state.data!.knownTo(setup.core.protocolMinor), path: path, onSaved: onSaved, canUse: canUse, copy: copy, lyrics: lyrics, draft: draft, onClose: close))))))));
  overlay.insert(entry);
  return closed.future;
}

enum _Part { work, layer, filter, colour, whole }
/// One step back: the recipe, which background it was, and the part that was chosen.
typedef _Step = ({String recipe, String id, String name, _Part on, int at});
enum _Shelf { ready, layer, filter, vary }

class BackgroundMaker extends StatefulWidget {
  const BackgroundMaker({super.key, required this.setup, required this.catalog, this.path = '', required this.onSaved, required this.onClose,
    this.canUse = false, this.copy = false, this.lyrics, this.draft});
  /// What was not saved when the app closed.
  final DraftData? draft;
  /// The lyric of the card it is made for: a verse, the chorus and the bridge.
  final List<RenderOutput>? lyrics;
  final SetupController setup;
  final BackgroundCatalog catalog;
  final String path;
  final void Function(String path, bool use) onSaved;
  final VoidCallback onClose;
  final bool canUse, copy;

  @override
  State<BackgroundMaker> createState() => _BackgroundMakerState();
}

class _BackgroundMakerState extends State<BackgroundMaker> {
  late final c = widget.catalog;
  late final tools = Recipes(c);
  final _name = TextEditingController(), _nameField = FocusNode(), _keys = FocusNode(debugLabel: 'background maker');
  final _scope = FocusScopeNode(traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop);
  final _find = TextEditingController(), _findField = FocusNode();
  final _chainScroll = ScrollController(), _tiles = ScrollController(), _panelScroll = ScrollController();
  final _motionKey = GlobalKey();
  late final posters = LibraryPosters(widget.setup.core);

  /// The recipe being made, and what it was at the last step back.
  late Json r;
  /// One of the church, or empty for a new one.
  String id = '';
  late String _from;
  late String _last, _saved;
  final _past = <_Step>[], _future = <_Step>[];
  /// What was chosen before the change that is made now.
  (_Part, int) _spot = (_Part.layer, 0);
  ({String id, String name})? _before;
  /// The name that the maker proposed. It follows the object and the mood until someone types another.
  String _suggested = '';
  /// The saved background that is being changed is on a screen now.
  bool _onAir = false, _hard = false;
  /// Saved since it was opened.
  bool _kept = false;

  _Part on = _Part.layer;
  int at = 0;
  _Shelf shelf = _Shelf.ready;
  /// The ready backgrounds. Who opened one to change it has a start, so they begin closed and the preview is larger.
  late bool startOpen = widget.path.isEmpty;
  bool get _shut => shelf == _Shelf.ready && !startOpen;
  /// The layer or filter that gets another kind. Null: the shelf adds one.
  int? swap;
  String group = '';
  int part = 0;
  /// Of a picture of the church year: the season it started in, and its symbol while a style without one is tried.
  late String _season;
  String _symbol = '';
  bool words = true, playing = true, full = false, allMoods = false, _busy = false, _motion = true;
  /// What the pointer rests on in the shelf, on the stage but not chosen yet.
  ({Json recipe, String name})? peek;
  Timer? _peekTimer, _wheel;
  int _scene = 0;
  double _apart = .4;
  List<Json> _variations = [];
  (int, Offset)? _drag;

  S get s => S.of(context);
  MpTheme get t => MpTheme.of(context);
  List<BackgroundChoice> get church => churchBackgrounds(widget.setup);
  Json? get chosen => switch (on) { _Part.layer => r.layers.elementAtOrNull(at), _Part.filter => r.filters.elementAtOrNull(at), _ => null };

  @override
  void initState() {
    super.initState();
    final own = churchBackground(widget.path, church);
    final ready = c.ready[backgroundId(widget.path)] ?? firstReady(c, art: drawsArt(widget.setup));
    _from = own == null ? ready['id'] as String : '';
    _season = own == null ? ready['group'] as String : '';
    r = complete(own == null ? ready['recipe'] as Json : jsonDecode(own.recipe) as Json);
    id = own == null || widget.copy ? '' : backgroundId(own.path);
    _begin();
    _spot = (on, at);
    _name.text = widget.copy ? '' : own?.name ?? '';
    _name.addListener(_renamed);
    widget.setup.looks.addListener(_listed);
    _last = _saved = jsonEncode(r);
    if (widget.draft case {'recipe': final String recipe, 'name': final String name}) {
      _savedName = own?.name;
      _past.add((recipe: _last, id: id, name: own?.name ?? name, on: on, at: at));
      r = jsonDecode(recipe) as Json;
      _last = recipe;
      _begin();
      _spot = (on, at);
      _name.text = name;
      startOpen = false;
    }
  }

  /// The part someone wants to change first.
  void _begin() {
    on = r.art == null ? _Part.layer : _Part.work;
    at = r.art == null ? tools.mainOf(r) : 0;
  }

  /// Kept like the drafts of the other editors, so that work survives a closed app or a reloaded page.
  void _remember() => widget.setup.show.recovery?.set('background', dirty && _past.isNotEmpty
      ? {'path': '$recipePath${id.isEmpty ? _from : id}', 'name': _name.text, 'recipe': _last} : null);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_name.text.isEmpty) {
      _name.text = _suggested = _unique(churchBackground(widget.path, church)?.name ?? named(c.ready[_from] ?? firstReady(c, art: drawsArt(widget.setup)), s));
    }
    if (MpTheme.of(context).reducedMotion) playing = false;
    _savedName ??= _name.text;
  }

  String? _savedName;
  void _listed() { if (mounted) setState(() {}); }
  void _renamed() { if (_savedName != null) { _remember(); setState(() {}); } }

  bool get dirty => jsonEncode(r) != _saved || id.isNotEmpty && _name.text.trim() != _savedName;

  @override
  void dispose() {
    widget.setup.looks.removeListener(_listed);
    _peekTimer?.cancel();
    _wheel?.cancel();
    for (final x in [_name, _find, _stay]) { x.dispose(); }
    for (final x in [_nameField, _findField, _keys, _scope]) { x.dispose(); }
    for (final x in [_chainScroll, _tiles, _panelScroll]) { x.dispose(); }
    posters.dispose();
    super.dispose();
  }

  String _unique(String name) {
    final base = name.replaceFirst(RegExp(r' \d+$'), ''), taken = {
      for (final b in church) if (backgroundId(b.path) != id) b.name,
      if (id.isEmpty) for (final b in c.ready.values) named(b, s),
    };
    var out = name;
    for (var n = 2; taken.contains(out); n++) { out = '$base $n'; }
    return out;
  }

  // Changes. A slider moves the recipe at once and becomes one step back when it is let go.
  void touch(VoidCallback f) => setState(f);
  void commit() {
    final now = jsonEncode(r);
    if (now == _last) return;
    setState(() {
      _past.add((recipe: _last, id: _before?.id ?? id, name: _before?.name ?? _name.text, on: _spot.$1, at: _spot.$2));
      _spot = (on, at);
      _before = null;
      if (_past.length > 200) _past.removeAt(0);
      _future.clear();
      _last = now;
    });
    _remember();
  }
  void change(VoidCallback f, {bool fade = true}) {
    setState(() { f(); if (fade) _scene++; });
    commit();
  }
  /// A change of order or number. The layer the maker opens first stays the same one.
  void arrange(VoidCallback f) => change(() {
    final main = r.layers.elementAtOrNull(r['main'] as int);
    f();
    r['main'] = math.max(0, r.layers.indexWhere((l) => identical(l, main)));
  });
  String _memoOf = '';
  final _memo = <String, String>{};
  /// Recipes for the small pictures, made once for each finished change.
  String memo(String key, String Function() make) {
    final of = '$on$at$_last';
    if (of != _memoOf) { _memo.clear(); _memoOf = of; }
    return _memo[key] ??= make();
  }
  void _travel(List<_Step> from, List<_Step> to) {
    if (from.isEmpty) return;
    setState(() {
      to.add((recipe: _last, id: id, name: _name.text, on: on, at: at));
      final step = from.removeLast();
      if (step.id != id || id.isEmpty && _name.text == _suggested) _name.text = _suggested = step.name;
      if (step.id != id) { id = step.id; _onAir = false; }
      _last = step.recipe;
      r = jsonDecode(_last) as Json;
      _scene++;
      on = step.on;
      at = step.at;
      _settle();
      _spot = (on, at);
    });
    _remember();
  }
  void _settle() {
    final count = on == _Part.layer ? r.layers.length : on == _Part.filter ? r.filters.length : 1;
    if (at >= count) at = math.max(0, count - 1);
    if (count == 0 || on == _Part.work && r.art == null) on = r.art == null ? _Part.colour : _Part.work;
  }

  /// Call before the change is kept. A name that someone typed stays.
  void rename(String name, {bool always = false}) {
    if (!always && (id.isNotEmpty || _name.text != _suggested)) return;
    _before ??= (id: id, name: _name.text);
    id = '';
    _name.text = _suggested = _unique(name);
  }

  /// Changes the picture of the church year. A new one is called after what it shows now.
  void draw(void Function(Json art) f) => take(() {
    final art = r.art!, was = tools.artName(s, art);
    if (art['symbol'] != '' && !c.picks(art['style'])) _symbol = art['symbol'] as String;
    f(art);
    final name = tools.artName(s, art);
    if (name != was) rename(name);
  });

  void look(Json Function() make, String name) {
    _peekTimer?.cancel();
    if (peek?.name == name) return;
    _peekTimer = Timer(const Duration(milliseconds: 130), () {
      if (!mounted) return;
      // What is chosen already is in the picture: nothing to try.
      final trial = make();
      if (jsonEncode(trial) == jsonEncode(r)) return peek == null ? null : setState(() { peek = null; _scene++; });
      setState(() { peek = (recipe: trial, name: name); _scene++; });
    });
  }
  void unlook() {
    _peekTimer?.cancel();
    if (peek == null) return;
    _peekTimer = Timer(const Duration(milliseconds: 200), () { if (mounted) setState(() { peek = null; _scene++; }); });
  }
  void take(VoidCallback f) {
    _peekTimer?.cancel();
    if (_typing) _keys.requestFocus(); // Ctrl+Z now means the picture, not the words in the field
    change(() { peek = null; f(); });
  }

  void choose(_Part part, [int i = 0]) => setState(() {
    if (part != on || i != at) { if (_panelScroll.hasClients) _panelScroll.jumpTo(0); }
    on = part;
    at = i;
    _spot = (on, at);
    if (shelf == _Shelf.layer || shelf == _Shelf.filter) _open(_Shelf.ready);
  });

  void _open(_Shelf next, {int? replace, String kind = ''}) {
    shelf = next;
    swap = replace;
    group = kind;
    _find.clear();
    if (_tiles.hasClients) _tiles.jumpTo(0);
  }

  bool get _typing => _nameField.hasFocus || _findField.hasFocus;

  bool _key(KeyEvent event) {
    if (event is KeyUpEvent) return false;
    final keys = HardwareKeyboard.instance, key = event.logicalKey;
    if (keys.isControlPressed || keys.isMetaPressed) {
      if (key == LogicalKeyboardKey.keyS) { unawaited(_save(false)); return true; }
      if (_typing) return false;
      if (key == LogicalKeyboardKey.keyZ) { keys.isShiftPressed ? _travel(_future, _past) : _travel(_past, _future); return true; }
      if (key == LogicalKeyboardKey.keyY) { _travel(_future, _past); return true; }
      return false;
    }
    if (key == LogicalKeyboardKey.escape) {
      if (_typing) { _keys.requestFocus(); }
      else if (full) { setState(() => full = false); }
      else if (shelf != _Shelf.ready) { setState(() { peek = null; _open(_Shelf.ready); }); }
      else { unawaited(_close()); }
      return true;
    }
    if (_typing) return false;
    final parts = [LogicalKeyboardKey.digit1, LogicalKeyboardKey.digit2, LogicalKeyboardKey.digit3].indexOf(key);
    if (parts >= 0) { setState(() => part = parts); return true; }
    return false;
  }

  bool _leaving = false;
  final _stay = ValueNotifier(0);
  Future<void> _close() async {
    if (_leaving) { _stay.value++; return; } // Escape again takes the question back
    if (dirty && _past.isNotEmpty) {
      var save = false;
      _leaving = true;
      final drop = await confirm(Overlay.of(context), title: s.bgLeaveTitle, body: _onAir ? s.bgLeaveBodyLive : s.bgLeaveBody, keep: s.bgLeaveKeep, act: s.bgLeaveAct,
        destructive: true, cancelOnChange: _stay, other: s.bgLeaveSave, otherTip: s.bgLeaveSaveTip, onOther: () => save = true);
      _leaving = false;
      if (!mounted || !drop && !save) return;
      if (save) {
        await _save(false);
        if (!mounted || dirty) return; // the message says why it was not saved
      }
    }
    widget.setup.show.recovery?.set('background', null);
    widget.onClose();
  }

  Future<void> _save(bool use) async {
    if (_busy) return;
    commit();
    final name = _unique(_name.text.trim().isEmpty ? s.bgUntitled : _name.text.trim()), recipe = jsonEncode(r);
    final before = id.isEmpty ? null : (name: _savedName!, recipe: _saved);
    setState(() => _busy = true);
    try {
      final done = await widget.setup.core.request(Request(editBackground: EditBackground(id: id, name: name, recipe: recipe)));
      if (!mounted) return;
      setState(() {
        id = done.done.id;
        _saved = recipe;
        _savedName = name;
        _kept = true;
        if (_name.text != name) _name.text = name;
      });
      _remember();
      if (before != null && (before.name != name || before.recipe != recipe)) {
        undoBackground(s, widget.setup, id, before.name, before.recipe);
      }
      // The maker says it beside the name. The note is for the page below once it closes.
      if (use) widget.setup.show.say(StatusNote(Note.editor, arg: s.bgSaved(name)));
      widget.onSaved('$recipePath$id', use);
      if (use) widget.onClose();
    } on CoreError catch (e) {
      widget.setup.show.say(StatusNote(Note.refused, arg: e.message));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _add(String kind) {
    if (shelf == _Shelf.filter) {
      final f = tools.filter(kind);
      if (swap case final i?) { (r['filters'] as List)[i] = f..['on'] = r.filters[i]['on']; at = i; }
      else { (r['filters'] as List).add(f); at = r.filters.length - 1; }
      on = _Part.filter;
    } else {
      if (swap case final i?) {
        final l = tools.layer(kind), old = r.layers[i];
        (r['layers'] as List)[i] = {...old, 'kind': kind, 'look': l['look'], 'blend': l['blend'], 'style': '', 'moves': <String, Object?>{}};
        at = i;
      } else {
        final l = tools.layer(kind, {'seed': tools.random.nextDouble()}), first = r.layers.elementAtOrNull(tools.mainOf(r));
        // A pattern that covers everything would hide the picture of the church year.
        if (r.art != null && !c.isPicture(kind) && l['blend'] == 0) l['blend'] = 2;
        // Another object stands in the light of the first one, behind what falls in front of both. So the mood stays.
        if (first != null && c.isObject(kind) && c.isObject(first.kind)) l['look'] = [...first['look'] as List];
        at = c.isPicture(kind) ? r.layers.lastIndexWhere((v) => c.isPicture(v.kind) && v['scenery'] != true) + 1 : 0;
        if (at == 0) at = r.layers.length;
        (r['layers'] as List).insert(at, l);
      }
      on = _Part.layer;
    }
  }

  void _start(String name, String path, Json recipe) {
    // Another background is a new one. The saved one keeps its name and picture.
    if (id.isNotEmpty || _name.text == _suggested) rename(name, always: true);
    r = complete(recipe);
    _season = c.ready[backgroundId(path)]?['group'] as String? ?? '';
    _symbol = '';
    _begin();
  }

  void _breed() => _variations = [for (var i = 0; i < 18; i++) tools.vary(r, _apart)];

  @override
  Widget build(BuildContext context) => Padding(padding: EdgeInsets.only(bottom: full ? 0 : GridRow.heightOf(t, MpHeight.strip, 2)),
    child: ColoredBox(color: t.c.bgBase, child: Focus(canRequestFocus: false, skipTraversal: true,
    onKeyEvent: (_, e) => _key(e) ? KeyEventResult.handled : KeyEventResult.ignored, child: FocusScope(node: _scope, autofocus: true,
    child: Focus(focusNode: _keys, autofocus: true, skipTraversal: true, child: DefaultTextStyle(style: t.body, child: LayoutBuilder(builder: (context, box) {
      if (full) return _stage(box.biggest);
      // The names of the styles fit in the panel, and one whole row of tiles fits in the strip.
      final panel = (box.maxWidth * .24).clamp(380.0, 392.0), strip = (box.maxHeight * .27).clamp(t.height(236), 300.0);
      return Column(children: [
        _bar(),
        Expanded(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: Padding(padding: const EdgeInsets.fromLTRB(MpSpace.s3, MpSpace.s3, MpSpace.s3, MpSpace.s2),
              child: LayoutBuilder(builder: (context, box) => _stage(box.biggest)))),
            _chain(),
            AnimatedContainer(duration: t.dur(MpMotion.durMenu), curve: MpMotion.easeOut, height: _shut ? t.height(56) : strip, child: _shut ? _shelfClosed() : _shelfView()),
          ])),
          Container(width: panel, decoration: BoxDecoration(color: t.c.bgPanel, border: Border(left: BorderSide(color: t.c.strokeSubtle))),
            child: _Panel(this)),
        ])),
      ]);
    })))))));

  Widget _icon(MpIcons icon, String label, String tip, VoidCallback? onPressed, {bool selected = false}) => MpButton(icon: icon,
    kind: ButtonKind.ghost, semanticLabel: label, tooltip: tip, selected: selected, onPressed: onPressed);

  Widget _bar() {
    // The church hears at once what a change to the background on screen does.
    final changes = _onAir && dirty, state = changes ? s.bgStateLive : _onAir ? _kept ? s.bgStateLiveSaved : s.bgStateOnAir
        : id.isEmpty ? s.bgStateNew : dirty ? s.bgStateChanged : s.bgStateSaved;
    final kept = id.isNotEmpty && !dirty;
    return GridRow(height: MpHeight.titlebar + (windowControlsWidth > 0 ? 4 : 0), children: [
      // Live and Edit stay where they are on every page.
      if (LiveKeys.tabs case final tabs?) tabs(context),
      Expanded(child: WindowDragArea(child: Padding(padding: EdgeInsets.only(left: macDesktop ? 0 : MpSpace.s2, right: MpSpace.s3), child: Row(children: [
      MpButton(label: s.bgBack, icon: MpIcons.arrowLeft, kind: ButtonKind.quiet, tooltip: s.bgLeaveTip, onPressed: () => unawaited(_close())),
      const SizedBox(width: MpSpace.s3),
      ConstrainedBox(constraints: const BoxConstraints(maxWidth: 280), child: MpTextField(controller: _name, focusNode: _nameField, name: s.bgName,
        onEditingComplete: () => _keys.requestFocus())),
      const SizedBox(width: MpSpace.s2),
      Expanded(child: Semantics(container: true, liveRegion: true, child: Row(children: [
        if (_onAir) ...[changes ? MpIcon(MpIcons.warn, color: t.c.warn) : MpIcon(MpIcons.broadcast, color: t.c.text1), const SizedBox(width: MpSpace.s0)],
        Flexible(child: MpTooltip(message: state, onlyWhenClipped: true, excludeFromSemantics: true, child: Text(state,
          style: _onAir ? t.caption.copyWith(color: t.c.text1) : t.caption, maxLines: 2, overflow: TextOverflow.ellipsis))),
      ]))),
      _icon(MpIcons.undo, s.bgUndo, s.bgUndoTip, _past.isEmpty ? null : () => _travel(_past, _future)),
      _icon(MpIcons.redo, s.bgRedo, s.bgRedoTip, _future.isEmpty ? null : () => _travel(_future, _past)),
      const SizedBox(width: MpSpace.s1),
      MpButton(label: s.bgVary, icon: MpIcons.shuffle, tooltip: s.bgVaryTip, selected: shelf == _Shelf.vary, onPressed: () => setState(() {
        if (shelf == _Shelf.vary) { _open(_Shelf.ready); } else { _breed(); _open(_Shelf.vary); }
      })),
      const SizedBox(width: MpSpace.s1),
      if (widget.canUse) ...[
        MpButton(label: s.bgSave, tooltip: s.bgSaveTip, onPressed: _busy || kept ? null : () => unawaited(_save(false))),
        const SizedBox(width: MpSpace.s1),
        MpButton(label: s.bgSaveUse, icon: MpIcons.check, kind: ButtonKind.primary, busy: _busy, tooltip: s.bgSaveUseTip, onPressed: _busy ? null : () => unawaited(_save(true))),
      ] else MpButton(label: s.bgSave, icon: MpIcons.check, kind: ButtonKind.primary, busy: _busy, tooltip: s.bgSaveTip, onPressed: _busy || kept ? null : () => unawaited(_save(false))),
      ])))),
    ]);
  }

  Widget _stage(Size room) {
    final width = math.min(room.width, room.height * 16 / 9), height = width * 9 / 16;
    final l = on == _Part.layer && !full ? chosen : null, shown = peek?.recipe ?? r;
    Widget glass(Widget child) => DecoratedBox(decoration: BoxDecoration(color: t.c.bgPanel.withValues(alpha: .86),
      borderRadius: BorderRadius.circular(MpRadius.card), border: Border.all(color: t.c.strokeSubtle)),
      child: Padding(padding: const EdgeInsets.all(3), child: child));
    return Center(child: SizedBox(width: width, height: height, child: ClipRRect(
      borderRadius: BorderRadius.circular(full ? 0 : MpRadius.card),
      child: Stack(fit: StackFit.expand, children: [
        ColoredBox(color: t.c.bgMat),
        MouseRegion(cursor: l == null ? MouseCursor.defer : SystemMouseCursors.move, child: Listener(
          onPointerSignal: l == null ? null : (e) {
            if (e is! PointerScrollEvent) return;
            touch(() => l['scale'] = (l.number('scale') * math.exp(-e.scrollDelta.dy * .0012)).clamp(.2, 4.0));
            _wheel?.cancel();
            _wheel = Timer(const Duration(milliseconds: 250), () { if (mounted) commit(); });
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: l == null ? null : (e) => _drag = (at, Offset(l.number('x'), l.number('y')) - e.localPosition / height),
            onPanUpdate: l == null ? null : (e) {
              final from = _drag;
              if (from == null || from.$1 != at) return;
              final to = from.$2 + e.localPosition / height;
              touch(() { l['x'] = to.dx.clamp(-1.0, 1.0); l['y'] = to.dy.clamp(-.7, .7); });
            },
            onPanEnd: (_) { _drag = null; commit(); },
            child: BackgroundMotion(key: _motionKey, core: widget.setup.core, recipe: jsonEncode(shown), path: id.isEmpty ? '' : '$recipePath$id',
              onAir: (v) => setState(() => _onAir = v && id.isNotEmpty), onHard: (v) => setState(() => _hard = v), scene: _scene, part: part, paused: !playing,
              words: words ? backgroundWords(s)[part] : '', card: words ? widget.lyrics?.elementAtOrNull(part) : null, width: full ? 1920 : (width * MediaQuery.devicePixelRatioOf(context)).round().clamp(480, 1280),
              still: _past.isEmpty && peek == null ? backgroundPicture(widget.setup, _from.isEmpty ? widget.path : '$recipePath$_from') : null,
              onAvailable: (v) => setState(() => _motion = v)),
          ),
        )),
        if (!_motion) ColoredBox(color: t.c.bgMat, child: Center(child: Padding(padding: const EdgeInsets.all(MpSpace.s4),
          child: Text(s.bgNoPreview, style: t.body, textAlign: TextAlign.center)))),
        Positioned(top: MpSpace.s2, left: MpSpace.s2, right: MpSpace.s2, child: PeekLabel(peek?.name)),
        if (_hard && words && peek == null) Positioned(top: MpSpace.s2, right: MpSpace.s2, child: Semantics(container: true, liveRegion: true, child: glass(Row(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(width: MpSpace.s1), MpIcon(MpIcons.warn, color: t.c.warn), const SizedBox(width: MpSpace.s1),
          Text(s.bgHard, style: t.body), const SizedBox(width: MpSpace.s2),
          MpButton(label: s.bgClear, tooltip: s.bgClearTip, onPressed: () => take(() => tools.clearer(r))),
        ])))),
        Positioned(left: MpSpace.s2, bottom: MpSpace.s2, child: SizedBox(width: 264 * t.textScale, child: Segmented<int>(selected: part,
          values: [(0, s.bgVerse), (1, s.bgChorus), (2, s.bgBridge)], label: (_) => s.bgPartTip, onSelect: (v) => setState(() => part = v)))),
        Positioned(right: MpSpace.s2, bottom: MpSpace.s2, child: glass(Row(mainAxisSize: MainAxisSize.min, children: [
          _icon(MpIcons.text, s.bgWords, s.bgWordsTip, () => setState(() => words = !words), selected: words),
          _icon(playing ? MpIcons.pause : MpIcons.play, playing ? s.bgPause : s.bgPlay, playing ? s.bgPauseTip : s.bgPlayTip,
            () => setState(() => playing = !playing)),
          _icon(full ? MpIcons.x : MpIcons.enlarge, full ? s.bgFullOff : s.bgFull, full ? s.bgFullOffTip : s.bgFullTip, () => setState(() => full = !full)),
        ]))),
      ]),
    )));
  }

  /// A part by itself in the colours of this background: a layer without the others, a filter over the whole picture.
  String alone(Json part, {required bool layer}) {
    final now = jsonDecode(_last) as Json;
    return jsonEncode(layer
        ? {...now..remove('art'), if (r.art != null) 'colors': tools.colors(r), 'layers': [{...part, 'on': true, 'opacity': 1, 'area': 0, 'part': 0, if ((part['blend'] as int) > 2) 'blend': 0}], 'filters': <Json>[], 'main': 0}
        : {...now, 'filters': [{...part, 'on': true}]});
  }

  /// The picture of the church year without what lies over it.
  String get bare => jsonEncode(complete({for (final e in (jsonDecode(_last) as Json).entries)
    if (const ['art', 'hue', 'speed', 'protect'].contains(e.key)) e.key: e.value}));

  Widget kindPicture(String kind, {bool filter = false}) => kind == 'gambar'
      ? ColoredBox(color: t.c.bgRaised, child: Center(child: MpIcon(MpIcons.image, color: t.c.text2, size: 24)))
      : appPicture('assets/backgrounds/${filter ? 'filter' : 'pattern'}/$kind.webp');
  Widget stylePicture(String style) => appPicture('assets/backgrounds/style/$style.webp');

  /// Until the booth has drawn a small picture: the ready background closest to it, or the layer by itself.
  Widget waiting([String path = '']) {
    if (readyPicture(path) case final ready?) return appPicture(ready);
    final main = r.layers.elementAtOrNull(tools.mainOf(r)), art = r.art;
    return main == null && art == null ? ColoredBox(color: t.c.bgRaised)
        : Opacity(opacity: .35, child: art == null ? kindPicture(main!.kind) : stylePicture(art['style'] as String));
  }

  String nameOf(Json part, {required bool filter}) => filter ? named(c.filters[part.kind]!, s)
      : (part['file'] as String).isNotEmpty ? (part['file'] as String).split(RegExp(r'[\\/]')).last : named(c.kind(part.kind), s);

  /// A part of the background in the row under the preview: its picture and its name.
  Widget _node(Widget picture, String name, bool current, VoidCallback onPressed, {bool off = false, String? tag, String? tip, double width = 112, int lines = 1}) {
    final tile = Pressable(semanticLabel: tag == null ? name : '$name, $tag', selected: current, onPressed: onPressed,
      builder: (context, state) => SizedBox(width: width, child: Column(mainAxisSize: MainAxisSize.min, children: [
        FocusRing(show: state.focused, child: AnimatedContainer(duration: t.dur(MpMotion.durPress), height: width * 9 / 16, width: width, clipBehavior: Clip.antiAlias,
          foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(MpRadius.control), border: Border.all(width: current ? 2 : 1,
            color: current ? t.c.text1 : state.hovered ? t.c.strokeStrong : t.c.stroke)),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(MpRadius.control), color: t.c.bgRaised),
          child: Stack(fit: StackFit.expand, children: [
            Opacity(opacity: off ? .3 : 1, child: picture),
            if (off) Center(child: MpIcon(MpIcons.eyeOff, color: t.c.text1)),
            if (tag != null) Positioned(left: 4, top: 4, child: DecoratedBox(decoration: BoxDecoration(color: t.c.bgPanel,
              borderRadius: BorderRadius.circular(4)), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(tag, style: t.caption.copyWith(color: t.c.text1))))),
          ]))),
        const SizedBox(height: 3),
        Text(name, maxLines: lines, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, semanticsLabel: '',
          style: t.caption.copyWith(color: current || lines > 1 && state.hovered ? t.c.text1 : t.c.text2)),
      ])));
    return tip == null ? tile : MpTooltip(message: tip, excludeFromSemantics: true, child: tile);
  }

  Widget _row(String name, Widget child) => Container(padding: const EdgeInsets.fromLTRB(MpSpace.s2, MpSpace.s1, MpSpace.s2, MpSpace.s1),
    decoration: BoxDecoration(borderRadius: BorderRadius.circular(MpRadius.card), color: t.c.bgPanel),
    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Semantics(container: true, header: true, child: Text(name, style: t.label)), const SizedBox(height: MpSpace.s1), child]));

  Widget _chain() {
    Widget parts(List<Json> list, _Part kind) {
      final filter = kind == _Part.filter;
      return Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final (i, p) in list.indexed) DragTarget<(_Part, int)>(
          onWillAcceptWithDetails: (d) => d.data.$1 == kind && d.data.$2 != i,
          onAcceptWithDetails: (d) => arrange(() {
            final all = r[filter ? 'filters' : 'layers'] as List;
            all.insert(i, all.removeAt(d.data.$2));
            on = kind;
            at = i;
          }),
          builder: (context, coming, _) {
            final tile = _node(BackgroundStill(core: widget.setup.core, recipe: alone(p, layer: !filter), fallback: kindPicture(p.kind, filter: filter), blank: true),
              nameOf(p, filter: filter), on == kind && at == i, () => choose(kind, i), off: p['on'] == false,
              tag: filter ? null : [null, s.bgVerse, s.bgChorus, s.bgBridge][p['part'] as int], tip: s.bgNodeTip(nameOf(p, filter: filter)));
            return Padding(padding: const EdgeInsets.only(right: MpSpace.s1), child: AnimatedSlide(
              offset: Offset(coming.isEmpty ? 0 : coming.first!.$2 < i ? -.1 : .1, 0), duration: t.dur(MpMotion.durPress),
              child: Draggable<(_Part, int)>(data: (kind, i), axis: Axis.horizontal, dragAnchorStrategy: childDragAnchorStrategy,
                feedback: Opacity(opacity: .85, child: SizedBox(width: 112, height: 63, child: ClipRRect(borderRadius: BorderRadius.circular(MpRadius.control),
                  child: kindPicture(p.kind, filter: filter)))),
                childWhenDragging: Opacity(opacity: .35, child: tile), child: tile)));
          },
        ),
        () {
          final most = filter ? maxFilters : maxLayers, open = swap == null && shelf == (filter ? _Shelf.filter : _Shelf.layer);
          final label = filter ? s.bgAddFilter : s.bgAddLayer, enabled = list.length < most;
          return MpTooltip(message: enabled ? filter ? s.bgAddFilterTip : s.bgAddLayerTip : s.bgMostTip(most), excludeFromSemantics: true, child: Pressable(
            semanticLabel: label, selected: open, onPressed: !enabled ? null : () => setState(() => _open(open ? _Shelf.ready : filter ? _Shelf.filter : _Shelf.layer)),
            builder: (context, state) => FocusRing(show: state.focused, child: CustomPaint(
              foregroundPainter: _Dashes(open || state.hovered ? t.c.text1 : t.c.strokeStrong), child: Container(width: 63, height: 63, alignment: Alignment.center,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(MpRadius.control), color: open ? t.c.select : state.hovered ? t.c.bgControlHover : null),
                child: MpIcon(MpIcons.plus, color: state.enabled ? t.c.text1 : t.c.text4))))));
        }(),
      ]);
    }
    final art = r.art, over = art == null || drawsOverArt(widget.setup), ownColours = (art ?? r)['colors'] != null || r.number('hue') != 0;
    final palette = art == null ? c.palettes[r['palette']] : c.artPalettes[art['palette']];
    final next = Padding(padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1), child: Center(child: MpIcon(MpIcons.right, color: t.c.text4)));
    return LayoutBuilder(builder: (context, box) => _Wheel(controller: _chainScroll, child: SingleChildScrollView(controller: _chainScroll,
      scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(MpSpace.s3, 0, MpSpace.s3, MpSpace.s2), child: ConstrainedBox(
      constraints: BoxConstraints(minWidth: math.max(0, box.maxWidth - 2 * MpSpace.s3)), child: IntrinsicHeight(child: Row(
        mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _row(s.bgLayers, Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (art != null) Padding(padding: const EdgeInsets.only(right: MpSpace.s1), child: _node(BackgroundStill(core: widget.setup.core, recipe: bare,
            fallback: stylePicture(art['style'] as String)), named(c.artStyles[art['style']]!, s), on == _Part.work, () => choose(_Part.work), tip: s.bgWorkTip(tools.artName(s, art)))),
          if (over) parts(r.layers, _Part.layer),
        ])), next,
        if (over) ...[_row(s.bgFilters, parts(r.filters, _Part.filter)), next],
        _row(s.bgColours, _node(_Ramp(tools.colors(r)), ownColours ? s.bgOwnColours : named(palette!, s), on == _Part.colour,
          () => choose(_Part.colour), tip: s.bgColoursTip)), if (over) next,
        if (over) _row(s.bgWhole, _node(Center(child: MpIcon(MpIcons.sun, size: 22, color: t.c.text1)), s.bgWholeName, on == _Part.whole,
          () => choose(_Part.whole), tip: s.bgWholeTip)),
      ]))))));
  }

  Widget _shelfClosed() => DecoratedBox(decoration: BoxDecoration(color: t.c.bgPanel, border: Border(top: BorderSide(color: t.c.strokeSubtle))),
    child: Center(child: MpButton(label: s.bgStartOther, icon: MpIcons.image, kind: ButtonKind.quiet, tooltip: s.bgStartOtherTip,
      onPressed: () => setState(() => startOpen = true))));

  Widget _shelfView() {
    final find = _find.text.trim().toLowerCase(), findWords = find.split(RegExp(r'\s+'));
    bool found(String text) => find.isEmpty || findWords.every(text.toLowerCase().contains);
    final head = <Widget>[], groups = <({String name, String? when, List<BackgroundSet> sets, List<Widget> tiles})>[];
    var kinds = <(String, String)>[];
    Widget tile(String key, String name, Widget picture, Json Function() make, VoidCallback f, {bool selected = false}) => BackgroundTile(
      key: ValueKey(key), name: name, picture: picture, selected: selected, onLook: () => look(make, name), onLeave: unlook, onPressed: () => take(f));
    if (shelf == _Shelf.vary) {
      head.addAll([
        Text(s.bgVary, style: t.bodyStrong), const SizedBox(width: MpSpace.s3),
        SizedBox(width: 340 * t.textScale, child: _Slide(name: s.bgApart, value: _apart, min: .05, tip: s.bgApartTip, onChanged: (v) => setState(() => _apart = v),
          onDone: () => setState(_breed))),
        const SizedBox(width: MpSpace.s2),
        MpButton(label: s.bgAgain, icon: MpIcons.shuffle, tooltip: s.bgAgainTip, onPressed: () => setState(_breed)),
      ]);
      groups.add((name: '', when: null, sets: const [], tiles: [for (final (i, v) in _variations.indexed)
        tile('vary$i', s.bgVariation(i + 1), BackgroundStill(core: widget.setup.core, recipe: jsonEncode(v), fallback: waiting()),
          () => v, () { r = complete(v); _begin(); }, selected: jsonEncode(complete(v)) == _last)]));
    } else if (shelf == _Shelf.ready) {
      final all = backgroundGroups(s, c, church, art: drawsArt(widget.setup));
      head.add(Semantics(container: true, header: true, child: Text(s.bgStartFrom, style: t.bodyStrong)));
      kinds = [('', s.bgAll), for (final g in all) (g.key, g.name)];
      // The time of the year leads, then the church's own, then the rest.
      final season = all.where((g) => g.key != '@church').take(1);
      Json recipeOf(String path) => switch (churchBackground(path, church)) {
        final own? => jsonDecode(own.recipe) as Json, _ => c.ready[backgroundId(path)]!['recipe'] as Json };
      for (final g in find.isEmpty ? [...season, ...all.where((g) => !season.contains(g))] : searchBackgrounds(c, all, find)) {
        if (find.isEmpty && group.isNotEmpty && g.key != group) continue;
        final sets = backgroundSets(s, c, g.items);
        String nameOf(String path) => g.items.firstWhere((i) => i.path == path).name;
        groups.add((name: g.name, when: g.when, sets: sets, tiles: [for (final set in sets) BackgroundSetTile(key: ValueKey(set.items.first.path),
          set: set, versions: BackgroundSetTile.versionsIn(sets), picture: (path) => backgroundPicture(widget.setup, path),
          onLook: (path) => look(() => complete(recipeOf(path)), nameOf(path)), onLeave: unlook,
          onPressed: (path) => take(() {
            _start(nameOf(path), path, recipeOf(path));
            startOpen = false; // a start is one decision: the room goes to the picture that is made now
          }))]));
      }
    } else {
      final filter = shelf == _Shelf.filter, now = swap == null ? null : (filter ? r.filters : r.layers).elementAtOrNull(swap!)?.kind;
      head.add(Text(filter ? swap == null ? s.bgAddFilter : s.bgSwapFilter : swap == null ? s.bgAddLayer : s.bgSwapLayer, style: t.bodyStrong));
      final order = churchYear(c.seasons.keys, DateTime.now());
      // Three objects or pictures fit in one background.
      final room = filter || tools.pictures(r) - (now != null && c.isPicture(now) ? 1 : 0) < maxPictures;
      final choices = filter ? c.filters.values : [
        for (final e in order) ...inWeeks([...c.objects.values.where((o) => o['season'] == e.key)], (o) => named(o, s)),
        ...c.objects.values.where((o) => o['season'] == 'tema'), ...c.patterns.values];
      final names = {
        if (filter) for (final g in c.json['filterGroups'] as List) (g as Json)['key'] as String: named(g, s)
        else ...{'@objects': s.bgObjects, for (final g in c.groups.values) if (c.patterns.values.any((p) => p['group'] == g['key'])) g['key'] as String: named(g, s)},
      };
      kinds = [('', s.bgAllShort), for (final e in names.entries) (e.key, e.value)];
      for (final e in names.entries) {
        if (find.isEmpty && group.isNotEmpty && e.key != group) continue;
        final tiles = [
          for (final k in choices) if ((filter || !c.isObject(k['key']) ? k['group'] : '@objects') == e.key && (room || !c.isPicture(k['key'])))
            if (found('${named(k, s)} ${e.value} ${k['season'] == null ? '' : named(c.seasons[k['season']] ?? c.groups['tema']!, s)}')) () {
              final key = k['key'] as String;
              return tile(key, named(k, s), kindPicture(key, filter: filter), () {
                // The same steps as the click, on a copy.
                final (keep, was, index) = (r, on, at);
                final made = copyOf(r);
                r = made;
                _add(key);
                r = keep;
                on = was;
                at = index;
                return made;
              }, () {
                if (!filter && r.art == null && (swap == null ? r.layers.isEmpty : swap == tools.mainOf(r))) rename(named(k, s));
                _add(key);
                if (swap == null && (filter ? r.filters.length >= maxFilters : r.layers.length >= maxLayers)) _open(_Shelf.ready);
              }, selected: now == key);
            }(),
        ];
        if (tiles.isNotEmpty) groups.add((name: e.value, when: null, sets: const [], tiles: tiles));
      }
      if (!room) head.addAll([const SizedBox(width: MpSpace.s2), Flexible(child: Text(s.bgThreePictures, style: t.caption, maxLines: 2))]);
    }
    return DecoratedBox(decoration: BoxDecoration(color: t.c.bgPanel, border: Border(top: BorderSide(color: t.c.strokeSubtle))), child: Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(MpSpace.s3, MpSpace.s1, MpSpace.s2, MpSpace.s1), child: Row(children: [
        ...head,
        if (kinds.isNotEmpty) ...[
          const SizedBox(width: MpSpace.s2),
          SizedBox(width: 240 * t.textScale, child: ChoiceMenu<String>(label: s.bgCategory, tooltip: s.bgCategoryTip, values: kinds,
            selected: find.isEmpty ? group : '', onSelect: (key) => setState(() {
              group = key;
              _find.clear();
              if (_tiles.hasClients) _tiles.jumpTo(0);
            }))),
        ],
        const Spacer(),
        if (shelf != _Shelf.vary) ...[
          const SizedBox(width: MpSpace.s2),
          SizedBox(width: 240 * t.textScale, child: MpTextField(controller: _find, focusNode: _findField, name: s.bgFindShort, hint: s.bgFindShort,
            onChanged: (_) => setState(() {}))),
        ],
        if (shelf == _Shelf.ready) ...[
          const SizedBox(width: MpSpace.s1),
          MpButton(leading: MpDisclosureIcon(open: true, color: t.c.text2, vertical: true), kind: ButtonKind.ghost, semanticLabel: s.bgStartShut,
            tooltip: s.bgStartShutTip, onPressed: () { unlook(); setState(() => startOpen = false); }),
        ] else ...[
          const SizedBox(width: MpSpace.s1),
          _icon(MpIcons.x, s.bgShelfClose, s.bgShelfCloseTip, () { unlook(); setState(() => _open(_Shelf.ready)); }),
        ],
      ])),
      Expanded(child: groups.isEmpty ? NothingFound(text: s.bgNone, onClear: () => setState(_find.clear)) : LayoutBuilder(builder: (context, box) {
        final columns = (box.maxWidth / (160 * t.textScale)).floor().clamp(3, 16);
        final width = (box.maxWidth - 2 * MpSpace.s3 - (columns - 1) * MpSpace.s1) / columns;
        return MoreEdge(child: CustomScrollView(controller: _tiles, slivers: [for (final g in groups) ...[
          if (g.name.isNotEmpty) SliverToBoxAdapter(child: Padding(padding: EdgeInsets.fromLTRB(MpSpace.s3, g == groups.first ? 0 : MpSpace.s2, MpSpace.s3, MpSpace.s0),
            child: Row(children: [Text(g.name, style: t.label), if (g.when != null) ...[const SizedBox(width: MpSpace.s1), Text(g.when!, style: t.caption)]]))),
          SliverPadding(padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3, vertical: 2), sliver: SliverGrid.builder(itemCount: g.tiles.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: columns, mainAxisExtent: BackgroundSetTile.heightOf(t, width, g.sets),
              mainAxisSpacing: MpSpace.s1, crossAxisSpacing: MpSpace.s1), itemBuilder: (_, i) => g.tiles[i])),
        ], const SliverToBoxAdapter(child: SizedBox(height: MpSpace.s2))]));
      })),
    ]));
  }
}

/// The wheel moves a row of choices that is wider than its place.
class _Wheel extends StatelessWidget {
  const _Wheel({required this.controller, required this.child});
  final ScrollController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) => Listener(onPointerSignal: (e) {
    if (e is! PointerScrollEvent || e.scrollDelta.dy == 0 || !controller.hasClients) return;
    controller.jumpTo((controller.offset + e.scrollDelta.dy).clamp(0.0, controller.position.maxScrollExtent));
  }, child: MoreEdge(axis: Axis.horizontal, child: child));
}

class _Ramp extends StatelessWidget {
  const _Ramp(this.colors, [this.shares]);
  final List<String> colors;
  /// How much of the width each colour has. Null: the same.
  final List<int>? shares;

  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    for (final (i, v) in colors.indexed) Expanded(flex: shares?[i] ?? 1, child: ColoredBox(color: Color(0xff000000 | int.parse(v.substring(1), radix: 16))))]);
}

class _Dashes extends CustomPainter {
  _Dashes(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..addRRect(RRect.fromRectAndRadius((Offset.zero & size).deflate(.5), const Radius.circular(MpRadius.control)));
    final paint = Paint()..color = color..style = PaintingStyle.stroke;
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 7) { canvas.drawPath(m.extractPath(d, d + 4), paint); }
    }
  }

  @override
  bool shouldRepaint(_Dashes old) => old.color != color;
}
