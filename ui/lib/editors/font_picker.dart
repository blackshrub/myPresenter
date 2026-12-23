import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../api/client.dart' show CoreError;
import '../api/pb/api.pb.dart' hide Image;
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../platform/windows.dart' show browserInputPending;
import '../settings/fields.dart' show ChoiceMenu;
import '../state/show.dart' show Core;
import 'draw.dart' show fontFamily, fontLabel;

final _styleWords = RegExp(r'( (Bold|Italic|Oblique))+$');
final _postScript = RegExp(r'( ?PS)?( ?MT)?$');

/// The family a row stands for, as the operator reads it: "Cambria-Bold" and "Arial Bold" are rows of
/// Cambria and Arial, and B and I give the style.
String _family(String font) => fontFamily(font).family.replaceFirst(_styleWords, '');

/// One key per family: "ArialMT" and "Arial", or "TimesNewRomanPSMT" and "Times New Roman", are one row.
String _key(String font) => _family(font).replaceFirst(_postScript, '');

/// The font choice of every editor. One tab has the fonts myPresenter brings to each booth, grouped by
/// use, with the library's fonts on top; the other has the fonts of the booth computer. The booth draws
/// a sample of the text in each visible row: the Web has none of the booth's fonts.
class FontPicker extends StatefulWidget {
  const FontPicker({super.key, required this.core, required this.fonts, required this.selected,
    this.onSelect, this.onPreview, this.previewLabel, this.sample = '', this.bold = false, this.italic = false, this.caps = false});
  final Core core;
  final List<FontInfo> fonts;
  final String selected;
  final ValueChanged<String>? onSelect;
  /// A temporary choice. Only a click or Enter commits [onSelect].
  final ValueChanged<String?>? onPreview;
  final String Function(String name)? previewLabel;
  /// The text of the selected box. The samples show its first line, or a sample sentence.
  final String sample;
  final bool bold, italic;
  /// The box shows its text in capitals, so the samples do too.
  final bool caps;

  /// [selected] as the list names it: "GillSansMT" and "Gill Sans MT" are one font.
  String get _listed {
    if (selected.isEmpty || fonts.any((f) => f.name == selected)) return selected;
    final label = fontLabel(selected);
    return fonts.where((f) => fontLabel(f.name) == label).firstOrNull?.name ?? selected;
  }

  @override
  State<FontPicker> createState() => _FontPickerState();
}

class _FontPickerState extends State<FontPicker> {
  final _menu = MenuController();
  final _trigger = FocusNode();

  void _close() {
    _menu.close();
    _trigger.requestFocus();
  }

  @override
  void dispose() {
    if (_menu.isOpen) widget.onPreview?.call(null);
    _trigger.dispose();
    super.dispose();
  }

  String _name(S s, String font) =>
      widget.fonts.any((f) => f.name == font && !f.installed) ? s.edMissingTag(fontLabel(font)) : fontLabel(font);

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    // A booth before 1.77 neither groups its fonts nor draws samples.
    if (widget.core.protocolMinor < 77) {
      return ChoiceMenu<String>(
        label: s.edFont, selected: widget.selected, searchHint: s.layoutPickFont, emptySearch: s.layoutNoFonts,
        values: [for (final f in {...widget.fonts.map((f) => f.name), if (widget.selected.isNotEmpty) widget.selected}) (f, _name(s, f))],
        onSelect: widget.onSelect, onPreview: widget.onPreview, previewLabel: widget.previewLabel,
      );
    }
    final listed = widget._listed;
    final missing = widget.fonts.any((f) => f.name == listed && !f.installed);
    return RawMenuAnchor(
      controller: _menu,
      childFocusNode: _trigger,
      onClose: () => widget.onPreview?.call(null),
      builder: (context, menu, _) => Semantics(
        expanded: menu.isOpen,
        child: CallbackShortcuts(
          bindings: {
            if (widget.onSelect != null && !menu.isOpen) ...{
              const SingleActivator(LogicalKeyboardKey.arrowDown): menu.open,
              const SingleActivator(LogicalKeyboardKey.arrowDown, alt: true): menu.open,
            },
          },
          child: MpButton(
            label: fontLabel(_family(listed)), kind: ButtonKind.standard, selected: menu.isOpen, trailingIcon: MpIcons.chevron, expand: true,
            icon: missing ? MpIcons.warn : null, iconColor: missing ? MpTheme.of(context).c.warn : null,
            focusNode: _trigger, tooltip: s.fontPickerTip, semanticLabel: '${s.edFont}: ${_name(s, listed)}',
            onPressed: widget.onSelect == null ? null : () => menu.isOpen ? _close() : menu.open(),
          ),
        ),
      ),
      overlayBuilder: (context, info) {
        final t = MpTheme.of(context);
        final above = (info.anchorRect.top - MpSpace.s0).clamp(0.0, info.overlaySize.height);
        final below = (info.overlaySize.height - info.anchorRect.bottom - MpSpace.s0).clamp(0.0, info.overlaySize.height);
        final height = math.min(440 * t.textScale, math.max(above, below));
        final opensDown = below >= height || below >= above;
        final maxWidth = (info.overlaySize.width - MpSpace.s1).clamp(0.0, info.overlaySize.width);
        final width = (460 * t.textScale).clamp(math.min(info.anchorRect.width, maxWidth), maxWidth).toDouble();
        final alignRight = info.anchorRect.left + width > maxWidth;
        final edge = alignRight ? info.overlaySize.width - info.anchorRect.right : info.anchorRect.left;
        final inset = edge.clamp(0.0, maxWidth - width);
        return Positioned(
          left: alignRight ? null : inset,
          right: alignRight ? inset : null,
          top: opensDown ? info.anchorRect.bottom + MpSpace.s0 : null,
          bottom: opensDown ? null : info.overlaySize.height - info.anchorRect.top + MpSpace.s0,
          child: CallbackShortcuts(
            bindings: {const SingleActivator(LogicalKeyboardKey.escape): _close},
            child: FocusScope(
              autofocus: true,
              child: TapRegion(
                groupId: info.tapRegionGroupId,
                behavior: HitTestBehavior.opaque,
                consumeOutsideTaps: true,
                onTapOutside: (_) => _close(),
                child: MpArrive(
                  origin: opensDown ? Alignment.topCenter : Alignment.bottomCenter,
                  child: _FontList(picker: widget, close: _close, width: width, height: height),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

typedef _Row = ({String? heading, String font});

class _FontList extends StatefulWidget {
  const _FontList({required this.picker, required this.close, required this.width, required this.height});
  final FontPicker picker;
  final VoidCallback close;
  final double width, height;

  @override
  State<_FontList> createState() => _FontListState();
}

class _FontListState extends State<_FontList> {
  static const _sampleHeight = 28.0, _sampleWidth = 320.0;
  final _text = TextEditingController();
  final _focus = FocusNode();
  late final _Scroll _list;
  late final Map<String, FontInfo> _info = {for (final f in widget.picker.fonts) f.name: f};
  late final String _selected = _p._listed;
  _Samples? _samples;
  int _tab = 0;
  int _pick = -1;

  FontPicker get _p => widget.picker;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_samples != null) return;
    // The font in use is on the first tab, among the library's fonts.
    final rows = _rows(_tab, '');
    _pick = rows.indexWhere((r) => r.heading == null && r.font == _selected);
    // Open with the font in use a third of the way down, without a jump after the first frame.
    final t = MpTheme.of(context);
    final starts = [0.0];
    for (final r in rows) { starts.add(starts.last + _extent(r, t)); }
    final want = math.min(starts[math.max(_pick, 0)] - t.height(100), starts.last - t.height(360));
    // A whole row at the top: no row half under the tabs.
    _list = _Scroll(starts.lastWhere((y) => y <= math.max(0.0, want)));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focus.requestFocus();
      _reveal(_rows(_tab, _text.text));
    });
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final line = _p.sample.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).firstOrNull;
    final text = line ?? S.of(context).fontsSample;
    _samples = _Samples(_p.core, FontSamples(
      text: _p.caps ? text.toUpperCase() : text, bold: _p.bold, italic: _p.italic,
      height: (_sampleHeight * dpr).round().clamp(8, 160), maxWidth: (_sampleWidth * dpr).round().clamp(16, 2048),
    ));
  }

  @override
  void dispose() {
    _samples?.dispose();
    _text.dispose();
    _focus.dispose();
    _list.dispose();
    super.dispose();
  }


  /// myPresenter's own families: "OpenSans-Bold" in a library is Open Sans, one of ours.
  late final _ours = {for (final f in _p.fonts) if (f.group != FontGroup.FONT_GROUP_UNSPECIFIED) _key(f.name)};
  bool _grouped(String font) => _ours.contains(_key(font));
  bool _missing(String font) => _info[font]?.installed == false;
  final _labels = <String, String>{};
  String _label(String font) => _labels[font] ?? fontLabel(_family(font));

  /// Fonts this computer has first, then by name.
  int _byName(String a, String b) => _missing(a) != _missing(b) ? (_missing(a) ? 1 : -1)
      : _label(a).toLowerCase().compareTo(_label(b).toLowerCase());

  /// How well a font matches a search: its name starts with it, a word starts with it, or it is inside.
  /// A font this computer lacks comes after the ones it has.
  int _rank(String font, List<String> words) {
    final label = _label(font).toLowerCase();
    final hit = label.startsWith(words.join(' ')) ? 0 : label.split(' ').any((w) => w.startsWith(words.first)) ? 1 : 2;
    return hit + (_missing(font) ? 3 : 0);
  }

  bool _matches(String font, List<String> words) {
    final name = '${fontLabel(font)} $font'.toLowerCase();
    return words.every(name.contains);
  }

  /// One row per family. The row keeps a name the booth knows: the font in use, else a plain one, else
  /// the first.
  List<String> _unique(Iterable<String> names) {
    int rank(String f) {
      final face = fontFamily(f);
      return f == _selected ? 0 : !face.bold && !face.italic && !_styleWords.hasMatch(face.family) ? 1 : 2;
    }
    final rows = <String, String>{}, labels = <String, String>{};
    for (final f in names) {
      final key = _key(f), have = rows[key], label = fontLabel(_family(f));
      if (have == null || rank(f) < rank(have)) rows[key] = f;
      if (labels[key] == null || label.length < labels[key]!.length) labels[key] = label;
    }
    // The row says the shortest name of the family: "Arial", not "Arial MT".
    for (final MapEntry(:key, :value) in rows.entries) { _labels[value] = labels[key]!; }
    return rows.values.toList()..sort(_byName);
  }

  /// One tab's rows: headings and fonts. A search drops the headings that have no match and shows each
  /// font once.
  List<_Row> _rows(int tab, String query) {
    final s = S.of(context);
    final words = query.trim().toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final fonts = _p.fonts;
    // The library's fonts are in one place, on top of myPresenter's fonts, with the ones this booth lacks
    // after them.
    final used = _unique([for (final f in fonts) if (f.used) f.name, if (_selected.isNotEmpty) _selected]);
    final List<(String?, List<String>)> sections = tab == 0 ? [
      (s.fontsUsed, [for (final f in used) if (!_missing(f)) f]),
      (s.fontsUsedMissing, [for (final f in used) if (_missing(f)) f]),
      for (final (group, name) in [(FontGroup.FONT_GROUP_LYRICS, s.fontsLyrics), (FontGroup.FONT_GROUP_TITLES, s.fontsTitles),
          (FontGroup.FONT_GROUP_VERSES, s.fontsVerses)])
        (name, _unique([for (final f in fonts) if (f.group == group) f.name])),
    ] : [
      (null, _unique([for (final f in fonts) if (f.installed && !_grouped(f.name)) f.name])),
    ];
    if (words.isNotEmpty) {
      final found = _unique(sections.expand((x) => x.$2).where((f) => _matches(f, words)))
        ..sort((a, b) => _rank(a, words) != _rank(b, words) ? _rank(a, words) - _rank(b, words) : _byName(a, b));
      return [for (final f in found) (heading: null, font: f)];
    }
    return [
      for (final (heading, names) in sections)
        if (names.isNotEmpty) ...[if (heading != null) (heading: heading, font: ''), for (final f in names) (heading: null, font: f)],
    ];
  }

  int _count(List<_Row> rows) => rows.where((r) => r.heading == null).length;

  void _filter(String value) {
    _list.start = 0;
    final rows = _rows(_tab, value);
    if (_count(rows) == 0 && _count(_rows(1 - _tab, value)) > 0) {
      _show(1 - _tab, value);
      return;
    }
    setState(() => _pick = value.trim().isEmpty ? rows.indexWhere((r) => r.heading == null && r.font == _selected) : 0);
    _preview(rows);
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _reveal(rows); });
  }

  void _show(int tab, [String? query]) {
    _list.start = 0;
    final rows = _rows(tab, query ?? _text.text);
    setState(() {
      _tab = tab;
      // Another tab shows the font in use, or the best match of a search: a tab alone changes no preview.
      _pick = rows.indexWhere((r) => r.heading == null && r.font == _selected);
      if (_pick < 0 && _text.text.trim().isNotEmpty) _pick = 0;
    });
    _preview(rows);
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _reveal(rows); });
    _focus.requestFocus();
  }

  void _preview(List<_Row> rows) {
    if (_p.onPreview == null) return;
    final row = _pick >= 0 && _pick < rows.length ? rows[_pick] : null;
    _p.onPreview!(row?.font == _selected ? _p.selected : row?.font);
  }

  void _move(int step, List<_Row> rows) {
    var i = _pick;
    do {
      i += step;
    } while (i >= 0 && i < rows.length && rows[i].heading != null);
    if (i < 0 || i >= rows.length) return;
    setState(() => _pick = i);
    _preview(rows);
    _reveal(rows);
  }

  double _extent(_Row r, MpTheme t) => r.heading == null ? t.height(40) : t.height(30);

  void _reveal(List<_Row> rows) {
    if (!_list.hasClients || _pick < 0 || _pick >= rows.length) return;
    final t = MpTheme.of(context);
    var top = 0.0;
    for (final r in rows.take(_pick)) {
      top += _extent(r, t);
    }
    // Keep a group's heading in view above its first font.
    final heading = _pick > 0 && rows[_pick - 1].heading != null ? _extent(rows[_pick - 1], t) : 0.0;
    final bottom = top + _extent(rows[_pick], t) - _list.position.viewportDimension;
    if (top - heading < _list.offset) {
      _list.jumpTo((top - heading).clamp(0.0, _list.position.maxScrollExtent));
    } else if (bottom > _list.offset) {
      _list.jumpTo(bottom.clamp(0.0, _list.position.maxScrollExtent));
    }
  }

  void _choose(String font) {
    widget.close();
    // The font in use again: no change, though the list names it another way.
    _p.onSelect?.call(font == _selected ? _p.selected : font);
  }

  // A fast first keystroke on the Web can reach the page before the browser input takes over
  // (ChoiceMenu does the same).
  KeyEventResult _openingKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || event.synthesized || !_focus.hasPrimaryFocus ||
        !browserInputPending || !_text.value.composing.isCollapsed) {
      return KeyEventResult.ignored;
    }
    final keys = HardwareKeyboard.instance;
    final char = event.character;
    if (keys.isControlPressed || keys.isAltPressed || keys.isMetaPressed ||
        char == null || char.runes.length != 1 || char.trim().isEmpty) {
      return KeyEventResult.ignored;
    }
    final value = _text.text + char;
    _text.value = TextEditingValue(text: value, selection: TextSelection.collapsed(offset: value.length));
    _filter(value);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final query = _text.text.trim();
    final rows = _rows(_tab, query);
    final other = query.isEmpty ? null : _count(_rows(1 - _tab, query));
    String tabName(int tab, String name) =>
        query.isEmpty ? name : s.fontsTab(name, tab == _tab ? _count(rows) : other!);
    final picked = _pick >= 0 && _pick < rows.length ? rows[_pick].font : null;
    return Container(
      width: widget.width, height: widget.height, padding: const EdgeInsets.all(MpSpace.s1),
      decoration: BoxDecoration(
        color: t.c.bgPanel, border: Border.all(color: t.c.strokeStrong),
        borderRadius: BorderRadius.circular(MpRadius.overlay), boxShadow: MpShadow.flyout,
      ),
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.tab, control: true): () => _show(1 - _tab),
          const SingleActivator(LogicalKeyboardKey.tab, control: true, shift: true): () => _show(1 - _tab),
        },
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Focus(
              canRequestFocus: false, onKeyEvent: _openingKey,
              child: CallbackShortcuts(
                bindings: {
                  const SingleActivator(LogicalKeyboardKey.arrowUp): () => _move(-1, rows),
                  const SingleActivator(LogicalKeyboardKey.arrowDown): () => _move(1, rows),
                },
                child: MpTextField(
                  controller: _text, focusNode: _focus, name: s.layoutPickFont, hint: s.layoutPickFont,
                  onChanged: _filter, onEscape: widget.close,
                  onEditingComplete: picked == null ? _text.clearComposing : null,
                  onSubmitted: picked == null ? null : (_) => _choose(picked),
                ),
              ),
            )),
            if (_text.text.isNotEmpty)
              MpTextField.clearButton(_text, _focus, tooltip: s.clearSearchTip, onClear: () => _filter('')),
          ]),
          const SizedBox(height: MpSpace.s1),
          Segmented<int>(
            values: [(0, tabName(0, s.fontsOurs)), (1, tabName(1, s.fontsSystem))],
            selected: _tab,
            label: (tab) => tab == 0 ? s.fontsOursTip : s.fontsSystemTip,
            onSelect: (tab) { if (tab != _tab) _show(tab); },
          ),
          const SizedBox(height: MpSpace.s1),
          Expanded(child: rows.isEmpty
              ? Padding(padding: const EdgeInsets.all(MpSpace.s1), child: Semantics(liveRegion: true,
                  child: Text(query.isEmpty ? s.layoutNoFonts : s.noMatch(query), style: t.caption, maxLines: 2, overflow: TextOverflow.ellipsis)))
              : RawScrollbar(
                  controller: _list, thumbVisibility: true, thumbColor: t.c.text3,
                  radius: const Radius.circular(3), thickness: 4,
                  child: ListView.builder(
                    key: ValueKey((_tab, query)), controller: _list, itemCount: rows.length,
                    padding: const EdgeInsets.only(right: MpSpace.s1), scrollCacheExtent: const ScrollCacheExtent.pixels(80),
                    itemExtentBuilder: (i, _) => i < rows.length ? _extent(rows[i], t) : null,
                    itemBuilder: (_, i) {
                      final row = rows[i];
                      if (row.heading != null) {
                        return Semantics(header: true, child: Container(
                          alignment: Alignment.bottomLeft,
                          padding: const EdgeInsets.fromLTRB(MpSpace.s1, 0, MpSpace.s1, MpSpace.s0),
                          child: Text(row.heading!, style: t.label, maxLines: 1, overflow: TextOverflow.ellipsis),
                        ));
                      }
                      final choice = _choice(t, s, row.font, current: i == _pick, searching: query.isNotEmpty);
                      if (_p.onPreview == null) return choice;
                      // A scroll puts new rows below a resting pointer: only a pointer that moves previews.
                      return MouseRegion(onHover: (_) {
                        if (_pick == i) return;
                        setState(() => _pick = i);
                        _preview(rows);
                      }, child: choice);
                    },
                  ),
                )),
          Padding(padding: const EdgeInsets.fromLTRB(MpSpace.s1, MpSpace.s1, 0, 0), child: Row(children: [
            Expanded(child: _p.previewLabel == null || picked == null ? const SizedBox.shrink() : Semantics(liveRegion: true,
              child: Text(_p.previewLabel!(_label(picked)), maxLines: 1, overflow: TextOverflow.ellipsis, style: t.caption))),
            for (final (keys, what, dim) in [('Enter', s.choose, picked == null), ('Esc', s.close, false)]) ...[
              const SizedBox(width: MpSpace.s2),
              ExcludeSemantics(child: KeyCap(keys, dim: dim)),
              const SizedBox(width: MpSpace.s0),
              ExcludeSemantics(child: Text(what, style: t.caption.copyWith(color: dim ? t.c.text4 : t.c.text2))),
            ],
          ])),
        ]),
      ),
    );
  }

  Widget _choice(MpTheme t, S s, String font, {required bool current, required bool searching}) {
    final info = _info[font];
    final missing = info != null && !info.installed;
    final chosen = font == _selected;
    final name = _label(font);
    return Pressable(
      onPressed: () => _choose(font),
      selected: chosen,
      semanticLabel: missing ? s.edMissingTag(name) : name,
      builder: (context, st) => FocusRing(
        show: st.focused,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1),
          decoration: BoxDecoration(
            color: st.pressed ? t.c.bgControlPress : current ? t.c.select
                : st.hovered && _p.onPreview == null ? t.c.bgControlHover : const Color(0x00000000),
            border: Border.all(color: current ? t.c.selectStroke : const Color(0x00000000)),
            borderRadius: BorderRadius.circular(MpRadius.button),
          ),
          child: Row(children: [
            SizedBox(width: widget.width * .42, child: Row(children: [
              Flexible(child: Text(name, semanticsLabel: '', maxLines: 1, overflow: TextOverflow.ellipsis,
                style: t.body.copyWith(color: t.c.text1))),
              if (missing) ...[const SizedBox(width: MpSpace.s0), MpIcon(MpIcons.warn, color: t.c.warn, size: 14)],
            ])),
            const SizedBox(width: MpSpace.s1),
            // Under its heading a missing font needs only the mark. A search has no headings.
            Expanded(child: missing
                ? !searching ? const SizedBox.shrink()
                  : Text(s.fontsMissing, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.caption, semanticsLabel: '')
                : ExcludeSemantics(child: _Sample(samples: _samples!, font: font, color: t.c.text1))),
            SizedBox(width: 20, child: chosen ? MpIcon(MpIcons.check, color: t.c.text1) : null),
          ]),
        ),
      ),
    );
  }
}

class _Sample extends StatelessWidget {
  const _Sample({required this.samples, required this.font, required this.color});
  final _Samples samples;
  final String font;
  final Color color;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: samples,
    builder: (context, _) {
      final png = samples.of(font);
      if (png == null || png.isEmpty) return const SizedBox.shrink();
      // The end of a long line fades instead of stopping at a cut letter.
      return ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (r) => LinearGradient(
          colors: const [Color(0xFFFFFFFF), Color(0x00FFFFFF)],
          stops: [math.max(0, 1 - 24 / math.max(r.width, 24)), 1],
        ).createShader(r),
        child: ClipRect(child: Image.memory(png, scale: MediaQuery.devicePixelRatioOf(context),
          color: color, colorBlendMode: BlendMode.srcIn, alignment: Alignment.centerLeft,
          fit: BoxFit.none, gaplessPlayback: true, excludeFromSemantics: true)),
      );
    },
  );
}

/// Samples come from the booth in batches, newest rows first, and stay for the session.
class _Samples extends ChangeNotifier {
  _Samples(this.core, this.ask);
  final Core core;
  final FontSamples ask;
  static final _cache = <String, Uint8List>{};
  static Core? _cacheCore;
  final _want = <String>[];
  final _failed = <String>{};
  bool _busy = false, _closed = false;

  String _key(String font) => '${ask.text}|${ask.bold}|${ask.italic}|${ask.height}|${ask.maxWidth}|$font';

  Uint8List? of(String font) {
    if (!identical(_cacheCore, core)) {
      _cache.clear();
      _cacheCore = core;
    }
    final hit = _cache[_key(font)];
    if (hit != null || _failed.contains(font) || _want.contains(font)) return hit;
    _want.add(font);
    if (!_busy) {
      _busy = true;
      scheduleMicrotask(_next);
    }
    return null;
  }

  Future<void> _next() async {
    while (_want.isNotEmpty && !_closed) {
      final batch = _want.reversed.take(16).toList();
      try {
        final r = await core.request(Request(fontSamples: ask.deepCopy()..fonts.addAll(batch)));
        for (final p in r.fontSamples.samples) {
          _cache[_key(p.font)] = Uint8List.fromList(p.png);
        }
      } on CoreError {
        // The rows keep their names. The next opening asks again.
      }
      _failed.addAll(batch.where((f) => !_cache.containsKey(_key(f))));
      _want.removeWhere(batch.contains);
      if (!_closed) notifyListeners();
    }
    _busy = false;
  }

  @override
  void dispose() {
    _closed = true;
    super.dispose();
  }
}

/// The list opens at the font in use. Each tab and each search is a new list that starts at the top.
class _Scroll extends ScrollController {
  _Scroll(this.start) : super(keepScrollOffset: false);
  double start;
  @override
  double get initialScrollOffset => start;
}
