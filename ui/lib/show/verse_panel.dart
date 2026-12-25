import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../api/client.dart' show CoreError;
import '../api/pb/api.pb.dart';
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../settings/fields.dart' show ChoiceMenu;
import '../state/bible_refs.dart';
import '../state/show.dart';
import 'playlist_pane.dart' show ObjectAction, ObjectMenu, Watch;
import 'search.dart' show bibleSearch, bibleProblem;
import 'slide_tile.dart' show OnAirTag;

/// Bible verses beside the slides of a presentation. The slides stay in the centre while a verse is on air,
/// and the next press after the verse goes back to them. The verses that the file itself names stand ready.
class VersePanel extends StatefulWidget {
  const VersePanel({super.key, required this.show, required this.card, required this.presentation, required this.field, required this.onClose});
  final ShowController show;

  /// The card of the presentation in the rundown, and the presentation itself.
  final String card, presentation;
  final FocusNode field;
  final VoidCallback onClose;

  @override
  State<VersePanel> createState() => _VersePanelState();
}

typedef _Verse = ({String label, String reference, String text, int? row});

class _VersePanelState extends State<VersePanel> {
  ShowController get c => widget.show;
  final _text = TextEditingController();
  Timer? _wait;
  int _asked = 0;
  bool _busy = false;

  /// The verse that the booth prepares at this moment.
  String? _taking;
  String _query = '';
  String? _problem;
  List<_Verse> _hits = const [];

  /// The passages of the file in the chosen translation. Null while the Bible looks them up.
  List<_Verse>? _named;
  (Object?, String)? _read;

  @override
  void initState() {
    super.initState();
    if (c.bibles.value.isEmpty) unawaited(c.loadBibles());
    _text.addListener(_typed);
  }

  @override
  void dispose() {
    _wait?.cancel();
    _text.dispose();
    super.dispose();
  }

  void _typed() {
    if (_text.text.trim() == _query && _wait == null) return;
    _wait?.cancel();
    _wait = Timer(const Duration(milliseconds: 100), _find);
  }

  String _words(Scripture p) => [for (final v in p.verses) v.text].join(' ');

  Future<void> _find() async {
    _wait?.cancel();
    _wait = null;
    final q = _text.text.trim(), n = ++_asked, s = S.of(context);
    final (passage, verses, problem) = q.isEmpty ? (null, const <ScriptureHit>[], null) : await bibleSearch(c, q, s);
    if (!mounted || n != _asked) return;
    setState(() {
      _query = q;
      _problem = problem;
      _hits = [
        if (passage != null) (label: passage.label, reference: passage.label, text: _words(passage), row: null),
        for (final v in verses) (label: v.label, reference: v.reference, text: v.text, row: null),
      ];
    });
  }

  /// Reads the file again only when the file or the translation changes.
  void _readFile() {
    final doc = c.doc(widget.presentation);
    final now = (doc?.revision, c.bible.value);
    if (doc == null || now == _read) return;
    _read = now;
    final names = bibleReferences([
      for (final g in doc.presentation.groups) for (final slide in g.slides)
        [...slide.sourceText.paragraphs, for (final e in slide.elements) if (e.hasText()) e.text.text, slide.notes].join('\n'),
    ]).take(24);
    unawaited(() async {
      final found = await Future.wait(names.map((name) async {
        try {
          final p = await c.lookupScripture(name);
          return p.verses.isEmpty ? null : (label: p.label, reference: p.label, text: _words(p), row: null);
        } on CoreError {
          return null; // not in this Bible, or not a passage
        }
      }));
      if (!mounted || _read != now) return;
      final seen = <String>{};
      setState(() => _named = [for (final v in found) if (v != null && seen.add(v.label)) v]);
    }());
  }

  Future<void> _take(_Verse v, {required bool live}) async {
    if (_busy || !c.liveControlsAvailable) return;
    setState(() { _busy = true; _taking = v.label; _problem = null; });
    final s = S.of(context);
    try {
      await c.takeVerse(v.reference, v.label, row: v.row, live: live);
      if (!mounted) return;
      _text.clear();
      widget.field.unfocus();
      setState(() { _hits = const []; _query = ''; });
    } on CoreError catch (e) {
      if (mounted) setState(() => _problem = bibleProblem(c, e, v.label, s));
    } on StateError {
      if (mounted) setState(() => _problem = s.planChanged);
    } on TimeoutException {
      // The booth has it. The rundown follows a moment later.
    } finally {
      if (mounted) setState(() { _busy = false; _taking = null; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context), s = S.of(context);
    return Watch([c.lib, c.docsVersion, c.playlistId, c.air, c.cue, c.pending, c.done, c.bible, c.bibles, c.core.link], (context) {
      _readFile();
      final deck = c.rowOf(widget.card);
      final readings = deck == null ? const <int>[] : c.readingsNear(deck);
      _Verse ofRow(int row) {
        final item = c.playlist!.items[row].presentation;
        final name = c.lib.value.presentations[item.presentationId]?.name ?? item.name;
        final words = c.gridOrder(row, item.presentationId).map((r) => r.text.replaceAll('\u2060', '')).where((v) => v.isNotEmpty).join(' ');
        return (label: name, reference: name, text: words, row: row);
      }
      String full(_Verse v) => '${v.label} (${c.bible.value})';
      final rows = [for (final r in readings) ofRow(r)];
      _Verse known(_Verse v) => (label: v.label, reference: v.reference, text: v.text,
          row: rows.where((r) => r.label == full(v)).firstOrNull?.row);
      final named = [for (final v in _named ?? const <_Verse>[]) known(v)];
      final rest = [for (final r in rows) if (!named.any((v) => v.row == r.row)) r];
      final next = c.nextShown?.item;

      Widget row(_Verse v, {bool first = false}) {
        final live = v.row != null && v.row == c.liveItem, ahead = !live && v.row != null && v.row == next;
        final shown = !live && !ahead && v.row != null && c.done.value.contains(v.row);
        final pages = live ? c.gridOrder(v.row, c.air.value.presentationId).length : 0;
        final prepare = ObjectAction(s.versePrepare, MpIcons.forward, () => _take(v, live: false), tip: s.versePrepareTip);
        return ObjectMenu(actions: [if (c.liveControlsAvailable && !live) prepare], child: MpTooltip(
          message: live ? '' : s.verseRowTip,
          child: Pressable(
            onPressed: !c.liveControlsAvailable || _busy ? null : () => _take(v, live: true),
            semanticLabel: [v.label, if (live) s.live, if (ahead) s.next, v.text].join(', '),
            builder: (_, st) => FocusRing(show: st.focused, child: Container(
              height: t.height(76),
              padding: const EdgeInsets.symmetric(horizontal: MpSpace.s2, vertical: MpSpace.s1),
              decoration: BoxDecoration(
                color: st.pressed ? t.c.bgControlPress : st.hovered || first ? t.c.bgControlHover : t.c.bgControl,
                border: live ? Border.all(color: t.c.live, width: 2) : ahead ? Border.all(color: t.c.next, width: 2) : null,
                borderRadius: BorderRadius.circular(MpRadius.button)),
              child: ExcludeSemantics(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(v.label, style: t.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis)),
                  if (live && pages > 1) Padding(padding: const EdgeInsets.only(right: MpSpace.s1),
                    child: Text('${(c.gridLiveSlide ?? 0) + 1}/$pages', style: t.caption)),
                  if (live) const OnAirTag() else if (ahead) Tag(s.next, kind: TagKind.next)
                  else if (shown) MpIcon(MpIcons.check, size: 14, color: t.c.text3),
                  if (_taking == v.label) MpActivity(color: t.c.text1) else if (first) const KeyCap('Enter'),
                ]),
                Expanded(child: Text(v.text, style: t.caption.copyWith(color: t.c.text2), maxLines: 2, overflow: TextOverflow.ellipsis)),
              ])),
            )),
          ),
        ));
      }
      Widget heading(String text) => Padding(padding: const EdgeInsets.fromLTRB(0, MpSpace.s2, 0, MpSpace.s1),
        child: Text(text, style: t.label.copyWith(color: t.c.text2)));
      Widget list(Iterable<Widget> items) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: MpSpace.s1, children: [...items]);

      final searching = _text.text.trim().isNotEmpty;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.fromLTRB(MpSpace.s3, MpSpace.s1, MpSpace.s1, MpSpace.s1), child: Row(children: [
          Expanded(child: Text(s.versesTitle, style: t.subtitle)),
          // The menu fills its place, so it needs one: the row gives it no width.
          if (c.bibles.value.isNotEmpty) SizedBox(width: t.height(104), child: ChoiceMenu<String>(label: s.translation, selected: c.bible.value,
            searchHint: c.bibles.value.length > 8 ? s.layoutPickTranslation : null,
            values: [for (final b in c.bibles.value) (b.abbreviation, b.abbreviation)],
            onSelect: (v) { c.bible.value = v; if (searching) unawaited(_find()); })),
          const SizedBox(width: MpSpace.s1),
          MpButton(icon: MpIcons.x, tooltip: s.closeTip, kind: ButtonKind.quiet, large: true, onPressed: widget.onClose),
        ])),
        Padding(padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3), child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.enter): () async {
              await _find();
              if (_hits.isNotEmpty) await _take(_hits.first, live: false);
            },
            const SingleActivator(LogicalKeyboardKey.numpadEnter): () async {
              await _find();
              if (_hits.isNotEmpty) await _take(_hits.first, live: false);
            },
          },
          child: MpTextField(controller: _text, focusNode: widget.field, name: s.verseFind, hint: s.verseFindHint,
            onChanged: (_) => setState(() {}),
            onEscape: () => _text.text.isEmpty ? widget.field.unfocus() : _text.clear()),
        )),
        if (_problem case final problem? when searching || !searching && _hits.isEmpty) Padding(
          padding: const EdgeInsets.fromLTRB(MpSpace.s3, MpSpace.s1, MpSpace.s3, 0),
          child: Semantics(liveRegion: true, child: Text(problem, style: t.caption.copyWith(color: t.c.warn)))),
        Expanded(child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(MpSpace.s3, MpSpace.s1, MpSpace.s3, MpSpace.s3),
          child: searching ? list([for (final (i, v) in _hits.indexed) row(known(v), first: i == 0)])
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (named.isNotEmpty) ...[heading(s.versesInFile), list(named.map(row))],
                if (rest.isNotEmpty) ...[heading(s.versesInRundown), list(rest.map(row))],
                if (named.isEmpty && rest.isEmpty && _named != null) Padding(padding: const EdgeInsets.only(top: MpSpace.s2),
                  child: Text(s.versesEmpty, style: t.body.copyWith(color: t.c.text2))),
              ]),
        )),
      ]);
    });
  }
}
