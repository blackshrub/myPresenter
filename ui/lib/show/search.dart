import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../api/client.dart';
import '../api/pb/api.pb.dart' hide Align;
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../editors/output_preview.dart';
import '../l10n/strings.dart';
import '../plan/plan.dart' show fold, libraryExcerpt, matchIn;
import '../plan/plan_screen.dart' show markedText;
import '../settings/fields.dart' show ChoiceMenu;
import '../settings/setup.dart';
import '../state/show.dart';
import '../state/slides.dart' show SlideRef, slidesInOrder;
import '../state/verse_pages.dart';
import 'air_pane.dart' show multiviewScreens;
import 'keys.dart';
import 'playlist_pane.dart';
import 'slide_tile.dart' show OnAirTag;

/// Something the app can already do, as the palette offers it: its label and the key that does the
/// same (from Keys, so the two never differ).
@immutable
class PaletteAction {
  const PaletteAction(this.label, this.run, {this.keys, this.destination, this.keywords = '', this.shortcut = false,
    this.searchOnly = false, this.affectsOutput = false, this.destructiveEffect});
  final bool searchOnly, affectsOutput;
  final String? destructiveEffect;
  /// A destination opens a workspace or panel without changing the live output.
  final MpIcons? destination;
  final String keywords;
  final bool shortcut;
  final String label;
  final String? keys;
  final VoidCallback run;
}

/// What an entry is: its icon, its kind word, and what Enter does with it.
enum EntryKind { passage, item, action, song, reading, deck, verse }

/// One row of the palette.
@immutable
class PaletteEntry {
  const PaletteEntry(this.kind, this.rank, this.title, {this.detail = '', this.mark = '', this.keys, this.item, this.id = '', this.action, this.card});
  final EntryKind kind;

  /// A confirmed copy in this rundown ranks before a new Bible insertion.
  static const savedPassageRank = -1;

  /// As LibraryHit.rank: 0 the title is the query, 1 starts with it, 2 holds it, 3 a lyric line does,
  /// 4 every word is somewhere (a verse found by its words too). Lower comes first.
  final int rank;
  final String title;

  /// The matching lyric line, the verse text, or the slide count.
  final String detail;

  /// The query to mark in [detail] (empty: nothing marked).
  final String mark;
  final String? keys;

  /// A playlist item's index.
  final int? item;

  /// One occurrence, including when another card uses the same presentation.
  final (String, String)? card;

  /// A presentation id, or the reference of a Bible passage.
  final String id;
  final PaletteAction? action;
}

/// [title] against [query] as the core ranks titles (LibraryHit.rank): 0, 1, 2 or 4; null: no match.
int? titleRank(String title, String query) {
  final (a, b) = (_titleRank(title, query, false), _titleRank(title, query, true));
  return a == null || (b != null && b < a) ? b : a;
}

int? _titleRank(String title, String query, bool e) {
  final q = fold(query).$1, t = fold(title, e: e).$1;
  if (q.isEmpty) return null;
  final qt = q.replaceAll(' ', ''), tt = t.replaceAll(' ', '');
  if (t == q || tt == qt) return 0;
  if (t.startsWith(q) || tt.startsWith(qt)) return 1;
  if (matchIn(title, query) != null) return 2;
  final words = q.split(' ');
  bool starts(String w) => t.startsWith(w) || t.contains(' $w');
  return words.length > 1 && words.every(starts) ? 4 : null;
}

bool _startsWord(String title, String query) {
  final at = matchIn(title, query)?.$1;
  return at == null || at == 0 || !RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(title[at - 1]);
}

/// The palette's rows for [query], best first: rank, then playlist items before actions before the
/// library, then the order each source gave. Library presentations in the playlist come as its items.
List<PaletteEntry> rankEntries({
  required String query,
  required List<PlaylistItem> items,
  required bool Function(int) playable,
  required Map<String, PresentationSummary> library,
  required List<PaletteAction> actions,
  String? Function(String id)? deckFile,
  List<LibraryHit> hits = const [],
  PaletteEntry? passage,
  int? existingPassage,
  FlatRundown? rundown,
  List<PaletteEntry> verses = const [],
  int libraryShown = 12,
}) {
  final out = <PaletteEntry>[];
  final inPlaylist = <String>{};
  final byId = {for (final h in hits) h.id: h};
  var segment = '';
  var position = 0;
  for (final (i, it) in items.indexed) {
    if (it.hasHeader()) {
      segment = it.header.trim();
      position = 0;
      continue;
    }
    // Count the cards in Edit, including a note or a card awaiting a file.
    // Loading a document must never renumber the other search results.
    position++;
    if (!playable(i)) continue;
    final id = it.hasPresentation() ? it.presentation.presentationId : '';
    if (id.isNotEmpty) inPlaylist.add(id);
    final name = itemLabel(it, library);
    final source = itemSourceLabel(it, library);
    final h = byId[id], own = query.isEmpty ? null : titleRank(name, query);
    final original = source == name || query.isEmpty ? null : titleRank(source, query);
    // A deck loses its extension when imported. Use the file name when
    // available without loading any more slides or revealing folder paths.
    var file = '';
    if (query.isNotEmpty && own == null && original == null) {
      final path = it.hasMedia() ? it.media.path : deckFile?.call(id);
      if (path != null && path.isNotEmpty) file = path.split(RegExp(r'[/\\]')).last;
    }
    final fromFile = file.isEmpty || file == source || file == name ? null : titleRank(file, query);
    final rank = [?own, ?original, ?fromFile, if (h != null) h.rank].fold<int?>(null, (a, b) => a == null || b < a ? b : a);
    final saved = i == existingPassage && passage != null;
    if (query.isNotEmpty && rank == null && !saved) continue;
    final bySource = own == null && (original != null || fromFile != null);
    final lyric = !bySource && h != null && !h.title && (own == null || h.rank < own);
    final line = bySource ? (fromFile == null ? source : file) : h == null ? '' : libraryExcerpt(h, name);
    out.add(
      PaletteEntry(
        EntryKind.item,
        saved ? PaletteEntry.savedPassageRank : rank ?? 0,
        name,
        // A song can occur twice, even in the same segment.
        detail: [if (segment.isNotEmpty) '$segment · $position', if (line.isNotEmpty) line].join(' · '),
        mark: lyric ? query : '',
        item: i,
        id: id,
        card: rundown == null ? null : (rundown.rundown.id, rundown.ids[i]),
      ),
    );
  }
  // The initial list is for browsing. A command that changes the screens
  // needs an explicit search, even when a rundown is already on air.
  final found = <(PaletteAction, int)>[];
  for (final a in actions) {
    if (query.isEmpty && (a.shortcut || a.searchOnly || a.destination == null)) continue;
    var direct = query.isEmpty || a.keys?.toLowerCase() == query.toLowerCase() ? 0 : titleRank(a.label, query);
    // "undo" is in "Rundown". Letters inside a word come after an alias.
    final inside = direct == 2 && !_startsWord(a.label, query);
    if (inside) direct = null;
    final match = direct == null && query.length >= 3 && a.keywords.isNotEmpty
        ? titleRank(a.keywords, query) : null;
    // An alias should never displace a title or a matching lyric.
    final rank = direct ?? (match != null ? 5 : inside ? 6 : null);
    if (rank != null) found.add((a, rank));
  }
  // What opens a place comes before what changes the screens, unless the query is that action's own name or key.
  final places = found.fold(0, (last, f) => f.$1.destination != null && f.$2 > last ? f.$2 : last);
  for (final (a, rank) in found) {
    out.add(PaletteEntry(EntryKind.action, a.affectsOutput && rank > 0 && rank < places ? places : rank, a.label,
      keys: a.keys, action: a, detail: a.destructiveEffect ?? ''));
  }
  if (passage != null) out.add(passage);
  var shown = 0;
  for (final h in hits) {
    if (inPlaylist.contains(h.id) || shown++ >= libraryShown) continue;
    final kind = switch (library[h.id]?.library ?? h.library) {
      'Song' || 'SING' => EntryKind.song,
      'Ayat' => EntryKind.reading,
      _ => EntryKind.deck,
    };
    out.add(PaletteEntry(kind, h.rank, h.name, detail: libraryExcerpt(h, h.name), mark: h.title ? '' : query, id: h.id));
  }
  out.addAll(verses);
  int order(PaletteEntry e) => switch (e.kind) {
    EntryKind.passage => 0,
    EntryKind.item => 1,
    EntryKind.action => e.action!.affectsOutput ? 3 : 2,
    EntryKind.verse => 5,
    _ => 4,
  };
  mergeSort(out, compare: (a, b) => a.rank != b.rank ? a.rank - b.rank : order(a) - order(b));
  return out;
}

/// What the open Bible has for [q]: a passage, or the verses with these words, or why there is nothing.
Future<(Scripture?, List<ScriptureHit>, String?)> bibleSearch(ShowController c, String q, S s) async {
  try {
    if (c.bibles.value.isEmpty) await c.loadBibles();
    // A digit means a reference ("yoh 3:16"); words otherwise. A digit that is not a reference
    // ("1000 tahun") falls back to the word search.
    if (RegExp(r'[0-9０-９]').hasMatch(q)) {
      try {
        return (await c.lookupScripture(q), const <ScriptureHit>[], null);
      } on CoreError catch (e) {
        if (e.code != ErrorCode.ERROR_CODE_BAD_REQUEST || !RegExp(r'[^\d\s:;,.\-]').hasMatch(q)) rethrow;
      }
    }
    if (q.length < (_bibleOf(c)?.language == 'zh' ? 2 : 3)) return (null, const <ScriptureHit>[], null);
    return (null, await c.searchScripture(q), null);
  } on CoreError catch (e) {
    return (null, const <ScriptureHit>[], bibleProblem(c, e, q, s));
  }
}

BibleInfo? _bibleOf(ShowController c) => c.bibles.value.where((b) => b.abbreviation == c.bible.value).firstOrNull;

String bibleProblem(ShowController c, CoreError e, String q, S s) => switch (e.code) {
  ErrorCode.ERROR_CODE_NOT_FOUND when (_bibleOf(c)?.books ?? 66) < 66 => s.notInBible(c.bible.value, q),
  ErrorCode.ERROR_CODE_NOT_FOUND => s.noSuchVerse(c.bible.value, q),
  ErrorCode.ERROR_CODE_BAD_REQUEST => s.noSuchVerse(c.bible.value, q),
  ErrorCode.ERROR_CODE_REJECTED when c.bibles.value.isEmpty => s.biblesUnavailable,
  ErrorCode.ERROR_CODE_STALE_REVISION => s.planChanged,
  ErrorCode.ERROR_CODE_CORE_UNAVAILABLE => s.notSent,
  _ => s.refused(e.message),
};

/// Ctrl+K, the command palette (docs/ui/ia.md; prototype .palette): one field for playlist items, any
/// song or reading in the library by title or lyric line, Bible passages, and actions. Enter runs the
/// highlighted entry; nothing reaches the screens by itself (a song or passage is cued, Space shows
/// it). Esc closes and gives the keys back to the show.
class SearchPalette extends StatefulWidget {
  const SearchPalette({super.key, required this.show, required this.onClose, this.actions, this.onShow, this.scriptureTarget,
      this.setup, this.segment, this.addToSegment, this.onDismiss, this.onReview, this.animate = true});
  final bool animate;
  final void Function(String planId, String itemId)? onReview;
  final SetupController? setup;
  final SegmentMedia? segment;
  final ShowController show;
  final VoidCallback onClose;
  final VoidCallback? onDismiss;

  /// The actions on offer now (their labels follow the looks, timers and language).
  final List<PaletteAction> Function(S s)? actions;

  /// Brings Show to the front: a cued song or passage is seen there.
  final VoidCallback? onShow;
  final String? scriptureTarget;
  final Future<void> Function(String reference, String label, int parts, ScriptureFormat format, String? screen, int page)? addToSegment;

  @override
  State<SearchPalette> createState() => _SearchPaletteState();
}

typedef _SavedReading = ({String plan, int item, PresentationItem card, Doc doc});

class _SearchPaletteState extends State<SearchPalette> {
  final _text = TextEditingController();
  final _focus = FocusNode(debugLabel: 'search');
  bool _openingOnWeb = kIsWeb;
  final _scroll = ScrollController();
  Timer? _debounce;
  var _asked = 0; // only the newest answer is drawn
  var _submission = 0;
  Future<void> _asking = Future.value();
  var _query = '';
  List<LibraryHit> _hits = const [];
  bool _libraryFailed = false;
  List<PaletteEntry> _displayed = const [];
  Scripture? _passage;
  _SavedReading? _saved;
  List<ScriptureHit> _verses = const [];
  String? _problem;
  var _pick = 0;
  var _busy = false;
  var _bibleOnly = false;
  var _previewing = false;
  int _verseParts = 0;
  ScriptureFormat _format = plainScripture;
  Presentation? _scripturePreview;
  String? _output;
  int _page = 0;
  int _renderId = 0;
  String _typed = '';
  bool _searching = false;
  bool _loadingBibles = false;
  bool get _outputs => widget.setup != null && c.core.protocolMinor >= 23 && c.lib.value.screens.isNotEmpty;
  bool get _visualBible => _bibleOnly && _outputs;
  bool get _picture => _outputs && _scripturePreview != null;

  void _close() {
    if (_busy) return;
    _asked++; // Dismiss a pending Enter together with its search.
    (widget.onDismiss ?? widget.onClose)();
  }

  void _resetPreview() {
    _renderId++;
    _scripturePreview = null;
    _previewing = false;
    _verseParts = 0;
    _page = 0;
  }

  ShowController get c => widget.show;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // F9 suspends the palette. Keep the query and its results, but do not
    // dispatch an Enter that was waiting for them, even after Help closes.
    if (!Visibility.of(context)) _submission++;
  }

  @override
  void initState() {
    super.initState();
    _bibleOnly = widget.scriptureTarget != null;
    _text.addListener(_changed);
    c.bible.addListener(_again);
    _loadBibles();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focus.requestFocus();
      // The Web route focuses its first DOM input immediately. Expose it
      // with the editing client attached so the first keystrokes survive.
      if (_openingOnWeb) setState(() => _openingOnWeb = false);
    });
  }

  Future<void> _loadBibles() async {
    if (_loadingBibles || c.bibles.value.isNotEmpty) return;
    setState(() => _loadingBibles = true);
    await c.loadBibles();
    if (mounted) setState(() => _loadingBibles = false);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    c.bible.removeListener(_again);
    _text.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _changed() {
    final raw = _text.text.trim();
    if (raw == _typed) return; // the cursor moved
    _typed = raw;
    _debounce?.cancel();
    _asked++;
    setState(() {
      _resetPreview();
      _problem = null;
      _searching = true;
    });
    if (raw.isEmpty) {
      _again();
    } else {
      _debounce = Timer(const Duration(milliseconds: 100), _again);
    }
  }

  void _again() {
    _debounce?.cancel();
    _asking = _ask();
  }

  Future<void> _ask() async {
    final q = _text.text.trim();
    final n = ++_asked;
    setState(() {
      _resetPreview();
      _searching = true;
    });
    final s = S.of(context);
    final (hits, (passage, verses, problem)) = q.isEmpty
        ? (const <LibraryHit>[], (null, const <ScriptureHit>[], null))
        : await (_bibleOnly ? Future.value(const <LibraryHit>[]) : _library(q), _bible(q, s)).wait;
    if (n != _asked || !mounted) return;
    final saved = _bibleOnly || passage == null ? null : await _existingPassage(passage);
    if (n != _asked || !mounted) return;
    setState(() {
      _searching = false;
      _query = q;
      _libraryFailed = hits == null;
      _hits = hits ?? const [];
      _passage = passage;
      _saved = saved;
      _verses = verses;
      _problem = problem;
      _pick = 0;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    if (_visualBible && passage != null) {
      final exact = _entries(s).where((x) => x.kind == EntryKind.passage).firstOrNull;
      if (exact != null) await _previewVerse(exact, 0);
    }
  }

  /// Prefer the prepared reading, preserving its page breaks and display choices.
  /// Do not assume a matching title means the wording is still the same.
  Future<_SavedReading?> _existingPassage(Scripture passage) async {
    final plan = c.playlist;
    if (plan == null || passage.bible.isEmpty || passage.verses.isEmpty) return null;
    final name = '${passage.label} (${passage.bible})';
    final candidates = <int>[];
    for (final (i, item) in plan.items.indexed) {
      if (!item.hasPresentation() || c.isSkipped(i)) continue;
      final source = c.lib.value.presentations[item.presentation.presentationId];
      if (source?.library == 'Ayat' && source?.name == name && c.playable(i)) candidates.add(i);
    }
    final index = candidates.length == 1 ? candidates.single : c.nextShown?.item;
    if (index == null || !candidates.contains(index)) return null;
    final card = plan.items[index].presentation;
    final doc = await c.loadDoc(card.presentationId);
    if (doc == null || !doc.presentation.bibleReference.endsWith(' ${passage.bible}')) return null;
    // The library can contain the whole reading while this card plays only
    // the closing page. Compare the actual sequence, including local breaks.
    final order = doc.orderForItem(card);
    if (order.any((s) => !s.enabled)) return null;
    // Rejoin only generated page breaks. Changes to a word, punctuation or a
    // word boundary must keep this reading separate from the Bible result.
    String words(String text) => text.replaceAll('\u2060', '').replaceAll(RegExp(r'\s+'), ' ').trim();
    var at = 0;
    for (final verse in passage.verses) {
      final pages = VersePages.at(order, at);
      if (pages == null || words(pages.text) != words(verse.text)) return null;
      final suffix = ' (${passage.bible})';
      final citation = pages.reference.endsWith(suffix)
          ? pages.reference.substring(0, pages.reference.length - suffix.length) : pages.reference;
      // Single-chapter books omit the chapter. A lookup of a whole
      // chapter can also have a short label but normal citations.
      if (citation != '${verse.book} ${verse.chapter}:${verse.verse}' &&
          !(verse.chapter == 1 && !passage.label.contains(':') && citation == '${verse.book} ${verse.verse}')) {
        return null;
      }
      at += pages.sources.length;
    }
    if (at != order.length) return null;
    return (plan: plan.id, item: index, card: card, doc: doc);
  }

  /// Every match, so a playlist item is found however far down the library ranks it.
  Future<List<LibraryHit>?> _library(String q) async {
    try {
      return (await c.core.request(Request(searchLibrary: SearchLibrary(query: q, limit: 5000)))).libraryHits.hits;
    } on CoreError {
      return null;
    }
  }

  Future<(Scripture?, List<ScriptureHit>, String?)> _bible(String q, S s) => bibleSearch(c, q, s);

  String _explain(CoreError e, String q, S s) => bibleProblem(c, e, q, s);

  List<PaletteEntry> _entries(S s) {
    final p = _passage;
    final saved = _saved;
    final service = c.lib.value.rundown(c.playlistId.value);
    final existing = !_bibleOnly && saved != null && c.playlistId.value == saved.plan &&
        !c.isSkipped(saved.item) && c.playlist?.items.elementAtOrNull(saved.item)?.presentation == saved.card &&
        c.cachedDoc(saved.doc.presentation.id) == saved.doc
        ? saved.item : null;
    return rankEntries(
      query: _query,
      items: _bibleOnly ? const [] : c.playlist?.items ?? const [],
      playable: c.playable,
      library: _bibleOnly ? const {} : c.lib.value.presentations,
      deckFile: (id) => c.cachedDoc(id)?.presentation.deck.file,
      actions: _bibleOnly ? const [] : widget.actions?.call(s) ?? const [],
      hits: _hits,
      existingPassage: existing,
      rundown: service == null || service.archived ? null : flat(service),
      passage: p == null
          ? null
          : PaletteEntry(
              EntryKind.passage,
              0,
              p.label,
              detail: p.verses.map((v) => v.text).join(' '),
              id: _query,
            ),
      verses: [
        for (final h in _verses) PaletteEntry(EntryKind.verse, 4, h.label, detail: h.text, mark: _query, id: h.reference),
      ],
    );
  }

  bool _viewOnly(PaletteEntry e) {
    if (e.kind != EntryKind.item) return false;
    final target = c.itemTarget(e.item!);
    return !c.boothConnected || target == null || !c.canPrepare(target);
  }

  // Before the first cue, selecting a card defines where the service starts.
  // Only offer an independent preview when the current transport is anchored.
  bool _canPreview(PaletteEntry? e) => e != null && e.kind == EntryKind.item && !_viewOnly(e) &&
      (c.air.value.slide != null || c.air.value.presentationId.isNotEmpty || c.cue.value != null);

  bool _canEdit(PaletteEntry? e) => widget.onReview != null && e?.card != null &&
      c.boothConnected && !c.remoteReadOnly && !_bibleOnly;

  Future<void> _enter({bool preview = false, bool edit = false}) async {
    if (_busy || _previewing && _scripturePreview != null) return;
    final seen = _searching ? null : _displayed.elementAtOrNull(_pick);
    if (preview && !_canPreview(seen) || edit && !_canEdit(seen)) return;
    final viewOnly = preview || seen != null && _viewOnly(seen);
    if (_debounce?.isActive ?? false) {
      _debounce!.cancel(); // Enter right after typing runs what was typed
      _again();
    }
    final request = _asked;
    final submission = ++_submission;
    await _asking;
    if (!mounted || request != _asked || submission != _submission || _busy || _searching) return;
    final s = S.of(context);
    final all = _entries(s);
    if (_pick >= all.length) return;
    final e = all[_pick];
    // A library edit or a change of booth control can reorder the list
    // between key-down and dispatch. Never run the replacement at this index.
    if (seen != null && (seen.kind, seen.id, seen.item, seen.title, seen.detail, seen.card) !=
        (e.kind, e.id, e.item, e.title, e.detail, e.card)) {
      setState(() {});
      return;
    }
    if (seen == null && e.kind == EntryKind.action && e.action!.destination == null) return;
    if (preview && !_canPreview(e)) return;
    if (edit) {
      if (!_canEdit(e)) return;
      final (plan, card) = e.card!;
      final review = widget.onReview!;
      widget.onClose();
      review(plan, card);
      return;
    }
    if (!c.liveControlsAvailable && (e.kind == EntryKind.passage || e.kind == EntryKind.verse)) {
      setState(() => _problem = s.webControlRequestHint);
      return;
    }
    if (e.kind == EntryKind.action) {
      _asked++;
      widget.onClose();
      e.action!.run();
      return;
    }
    setState(() => _busy = true);
    try {
      switch (e.kind) {
        case EntryKind.item:
          if (viewOnly || _viewOnly(e)) {
            c.viewed.value = e.item;
          } else {
            c.cueItem(e.item!);
          }
        case EntryKind.passage || EntryKind.verse:
          if (widget.addToSegment case final add?) {
            await add(e.id, e.title, _verseParts, _format, _output ?? multiviewScreens(c.lib.value).$1?.id, _page);
          } else {
            await c.addScripture(e.id, e.title, parts: _verseParts, format: _format);
          }
        default:
          await c.openPresentation(e.id);
      }
      if (!mounted) return;
      widget.onShow?.call();
      widget.onClose();
    } on CoreError catch (err) {
      if (mounted) _retryQuery(_explain(err, e.id, s));
    } on StateError {
      if (mounted) _retryQuery(s.pickPlaylist);
    } on TimeoutException {
      if (!mounted) return;
      widget.onShow?.call();
      widget.onClose(); // added on the core; the playlist event was late
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _retryQuery(String problem) {
    setState(() => _problem = problem);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_busy) _focus.requestFocus();
    });
  }

  Widget _formatMenu(S s, PaletteEntry entry) => MpActionMenu(
    label: s.scriptureFormat, icon: MpIcons.gear,
    trigger: (focus, open) => MpButton(
      icon: MpIcons.gear, tooltip: s.scriptureFormatTip, semanticLabel: s.scriptureFormat,
      selected: _format != plainScripture, kind: ButtonKind.quiet, focusNode: focus,
      onPressed: _busy || _previewing || _searching ? null : open,
    ),
    items: (close) {
      void preview(ScriptureFormat next) {
        close();
        _previewVerse(entry, _verseParts, format: next);
      }
      return [
        MpSwitch(value: _format.numbers, label: s.verseNumbers, labelLines: 2,
          onChanged: (on) => preview((numbers: on, translation: _format.translation))),
        MpSwitch(value: _format.translation, label: s.translationInReference, labelLines: 2,
          onChanged: (on) => preview((numbers: _format.numbers, translation: on))),
      ];
    },
  );

  Future<void> _previewVerse(PaletteEntry entry, int parts, {ScriptureFormat? format}) async {
    if (_busy || _searching) return;
    final sequence = ++_renderId;
    final s = S.of(context);
    setState(() => _previewing = true);
    if (_outputs && widget.setup!.looks.value == null) unawaited(widget.setup!.loadLooks());
    try {
      final next = format ?? _format;
      final preview = await c.previewScripture(entry.id, parts: parts, format: next);
      if (!mounted || _renderId != sequence) return;
      setState(() {
        _scripturePreview = preview;
        _page = 0;
        _verseParts = parts;
        _format = next;
        _problem = null;
      });
    } on CoreError catch (e) {
      if (mounted && _renderId == sequence) setState(() => _problem = _explain(e, entry.id, s));
    } finally {
      if (mounted && sequence == _renderId) setState(() => _previewing = false);
    }
  }

  double get _panelWidth => _visualBible || _picture ? 816 : 640;

  double _height(MpTheme t, PaletteEntry e) {
    if (e.kind != EntryKind.passage) return e.detail.isEmpty ? t.height(MpHeight.controlLg) : t.twoLines(52);
    // The list, keyboard scrolling and panel all use the height of the
    // actual passage, from one to three lines.
    final panel = math.min(_panelWidth, MediaQuery.sizeOf(context).width - 2 * MpSpace.s4);
    const inset = 2 * MpSpace.s0 + 3 * MpSpace.s2 + 16; // list, padding, icon and gap
    final text = TextPainter(text: TextSpan(text: e.detail, style: t.caption),
      textDirection: Directionality.of(context), textScaler: MediaQuery.textScalerOf(context),
      maxLines: 3, ellipsis: '…')..layout(maxWidth: math.max(1, panel - inset));
    final height = t.height(40) + text.height.ceilToDouble();
    text.dispose();
    return height;
  }

  void _move(int step, {bool page = false}) {
    if (_picture) {
      final total = slidesInOrder(_scripturePreview!).length;
      if (total > 1) setState(() => _page = (_page + step).clamp(0, total - 1));
      return;
    }
    if (_scripturePreview != null || _searching || _busy) return;
    final s = S.of(context);
    final all = _entries(s);
    if (all.isEmpty) return;
    _focus.requestFocus();
    final t = MpTheme.of(context);
    var to = (_pick + step).clamp(0, all.length - 1);
    if (page && _scroll.hasClients && _pick < all.length) {
      // Keep one row in common even on a short screen with a tall passage.
      var room = _scroll.position.viewportDimension - 2 * MpSpace.s0 - _height(t, all[_pick]);
      while (to + step >= 0 && to + step < all.length) {
        room -= _height(t, all[to]);
        if (room < _height(t, all[to + step])) break;
        to += step;
      }
    }
    setState(() => _pick = to);
    final e = all[_pick];
    SemanticsService.sendAnnouncement(View.of(context), _spoken(e, s), Directionality.of(context));
    if (!_scroll.hasClients) return;
    final top = all.take(_pick).fold(0.0, (y, x) => y + _height(t, x)), h = _height(t, e) + 2 * MpSpace.s0;
    final view = _scroll.position.viewportDimension;
    if (top < _scroll.offset) _scroll.jumpTo(top);
    if (top + h > _scroll.offset + view) _scroll.jumpTo(top + h - view);
  }

  String _kind(PaletteEntry e, S s) => switch (e.kind) {
    EntryKind.item => s.kindItem,
    EntryKind.action => e.action?.destination != null ? s.paletteGo : s.kindAction,
    EntryKind.song => s.kindSong,
    EntryKind.reading => s.kindReading,
    EntryKind.deck => s.kindDeck,
    EntryKind.passage => '${s.kindBible(_passage?.bible ?? c.bible.value)} · ${s.verses(_passage?.verses.length ?? 0)}',
    EntryKind.verse => s.kindBible(c.bible.value),
  };

  String _spoken(PaletteEntry e, S s) => [e.title, _kind(e, s),
    if (e.action?.affectsOutput == true) s.paletteGoesLive,
    if (c.isSkipped(e.item)) s.runOmitted,
    if (c.boothConnected && e.kind == EntryKind.item && e.item == c.onAirItem) s.live
    else if (c.boothConnected && e.kind == EntryKind.item && e.item == c.nextShown?.item) s.next,
    if (e.detail.isNotEmpty) e.detail, ?e.keys].join(', ');

  String _enterHint(PaletteEntry? e, S s) => switch (e?.kind) {
    EntryKind.item when _viewOnly(e!) => s.paletteViewCard,
    EntryKind.item when e?.rank == PaletteEntry.savedPassageRank => s.paletteCueExisting,
    EntryKind.action => e?.action?.destination != null ? s.paletteGo : s.paletteRun,
    EntryKind.passage || EntryKind.verse => _scriptureAction(s),
    EntryKind.song || EntryKind.reading || EntryKind.deck => s.paletteOpen,
    _ => s.paletteCue,
  };

  String _scriptureAction(S s) => switch (widget.scriptureTarget) {
    final name? => s.editAddToSegment(name),
    null => s.addScripture,
  };

  String _scriptureTip(S s) => switch (widget.scriptureTarget) {
    final name? => s.editAddToSegmentTip(name),
    null => s.addScriptureTip,
  };

  @override
  Widget build(BuildContext context) => Watch([c.lib, c.playlistId, c.air, c.cue, c.skipped, c.pending, c.core.link, c.bibles], _build);

  Widget _build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    fieldNames[_focus] = s.search;
    final all = _entries(s);
    if (!_searching) _displayed = all;
    final shortcuts = !_bibleOnly && _typed.trim().isEmpty
        ? widget.actions?.call(s).where((a) => a.shortcut).toList() ?? const <PaletteAction>[]
        : const <PaletteAction>[];
    // Keep the search field anchored. Reserve the larger preview area only
    // when there is a query to inspect.
    final visual = _visualBible || _picture;
    final top = math.min(visual ? 52.0 : 72.0, MediaQuery.sizeOf(context).height * (visual ? .05 : .075));
    final screen = MediaQuery.sizeOf(context).height - top - MpSpace.s4;
    final room = screen - t.height(52) - t.height(56) - MpSpace.s2 - t.height(40) - 2;
    final limit = room.clamp(t.height(52) * 3, t.height(52) * 8);
    // A single exact reference needs one row. Keep the field anchored
    // and reserve the large canvas for an actual slide preview.
    final listHeight = _bibleOnly && _typed.isEmpty ? t.height(56)
        : _picture || _visualBible && _previewing ? math.min(526.0, screen * .74)
        : all.isEmpty ? t.height(80)
        : math.min(limit, all.take(12).fold<double>(2 * MpSpace.s0, (h, e) => h + _height(t, e)) +
            (_problem == null ? 0 : t.height(52)) + (_libraryFailed ? t.height(48) : 0));
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): _close,
        Keys.acceptSuggestion: () => _enter(preview: true),
        Keys.edit: () => _enter(edit: true),
        const SingleActivator(LogicalKeyboardKey.arrowDown): () => _move(1),
        const SingleActivator(LogicalKeyboardKey.arrowUp): () => _move(-1),
        const SingleActivator(LogicalKeyboardKey.pageDown): () => _move(1, page: true),
        const SingleActivator(LogicalKeyboardKey.pageUp): () => _move(-1, page: true),
      },
      // Its own scope: Tab moves between the field and the translations, never to the show behind.
      child: FocusScope(
        // The card inspector behind a passage preview can also have a
        // "Next slide" button. Only expose the picker while it covers it.
        child: BlockSemantics(child: ExcludeSemantics(excluding: _openingOnWeb, child: Stack(
          children: [
            Positioned.fill(
              child: Semantics(identifier: 'mp-search-backdrop', button: true, label: s.close, child: GestureDetector(
                onTap: _close,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: widget.animate && !t.reducedMotion ? 0 : 1, end: 1),
                  duration: t.dur(MpMotion.durMenu),
                  curve: MpMotion.easeOut,
                  builder: (context, v, _) => ColoredBox(color: Color.fromRGBO(0, 0, 0, 0.56 * v)),
                ),
              )),
            ),
            Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: EdgeInsets.only(top: top, left: MpSpace.s4, right: MpSpace.s4),
                child: MpArrive(
                  animate: widget.animate,
                  child: Semantics(
                    scopesRoute: true,
                    namesRoute: true,
                    explicitChildNodes: true,
                    label: s.search,
                    child: Container(
                      width: _panelWidth,
                      constraints: BoxConstraints(maxHeight: screen),
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: t.c.bgRaised,
                        border: Border.all(color: t.c.stroke),
                        borderRadius: BorderRadius.circular(MpRadius.overlay),
                        boxShadow: MpShadow.dialog,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(padding: const EdgeInsets.symmetric(horizontal: MpSpace.s2), child: Row(children: [
                            if (widget.scriptureTarget != null)
                              MpButton(
                                icon: MpIcons.arrowLeft, label: t.textScale > 1.3 ? null : s.backToEdit,
                                tooltip: s.backToEditSearchTip, kind: ButtonKind.quiet,
                                onPressed: _busy ? null : _close,
                              )
                            else MpIcon(MpIcons.search, size: 18, color: t.c.text3),
                            Expanded(child: _field(t, s)),
                            if (_text.text.isNotEmpty)
                              MpTextField.clearButton(_text, _focus, tooltip: s.clearSearchTip, semanticLabel: s.clearSearch,
                                enabled: !_busy),
                            if (visual) Flexible(child: Align(alignment: Alignment.centerRight, child: _compactTranslation(t, s))),
                            if (c.core.protocolMinor >= 14 && widget.scriptureTarget == null)
                              Padding(padding: const EdgeInsets.only(left: MpSpace.s1), child: TextFieldTapRegion(
                                child: Semantics(container: true, identifier: 'mp-search-mode', child: MpButton(
                                  icon: MpIcons.book, label: s.bibleSearch, tooltip: s.bibleSearchTip, selected: _bibleOnly, kind: ButtonKind.quiet,
                                  onPressed: _busy ? null : () {
                                    setState(() => _bibleOnly = !_bibleOnly);
                                    _again();
                                    _focus.requestFocus();
                                  },
                                )),
                              )),
                          ])),
                          if (shortcuts.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(MpSpace.s2, 0, MpSpace.s2, MpSpace.s2),
                              child: Wrap(spacing: MpSpace.s1, runSpacing: MpSpace.s1, crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(s.paletteGo, style: t.label.copyWith(color: t.c.text3)),
                                  for (final action in shortcuts)
                                    MpButton(icon: action.destination, label: action.label, tooltip: s.paletteGoTip(action.label),
                                      onPressed: _busy ? null : () {
                                        widget.onClose();
                                        action.run();
                                      }),
                                ]),
                            ),
                          if (!visual && (c.core.protocolMinor < 14 && _query.isEmpty || _bibleOnly ||
                              _problem != null || _passage != null || _verses.isNotEmpty && c.bibles.value.length != 1))
                            Padding(
                              padding: const EdgeInsets.fromLTRB(MpSpace.s3, 0, MpSpace.s1, MpSpace.s2),
                              child: Row(children: [
                                Text(s.translation, style: t.label.copyWith(color: t.c.text3)),
                                const SizedBox(width: MpSpace.s2),
                                Flexible(child: _compactTranslation(t, s)),
                              ]),
                            ),
                          Container(height: 1, color: t.c.stroke),
                          Flexible(child: SizedBox(height: listHeight, child:
                            _visualBible && _previewing && _scripturePreview == null
                              ? Center(child: Semantics(liveRegion: true, child: Text(s.biblePreviewReading,
                                  style: t.body.copyWith(color: t.c.text3))))
                              : _scripturePreview == null || _pick >= all.length
                                ? _resultList(t, s, all) : _versePreview(t, s, all[_pick]))),
                          Container(height: 1, color: t.c.stroke),
                          _footer(t, s, all),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ))),
      ),
    );
  }

  Widget _field(MpTheme t, S s) => Semantics(
    container: true,
    enabled: !_busy,
    label: s.search,
    child: Container(
      height: t.height(52),
      padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1),
      alignment: Alignment.centerLeft,
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          ListenableBuilder(
            listenable: _text,
            builder: (context, _) => _text.text.isNotEmpty
                ? const SizedBox.shrink()
                : IgnorePointer(
                    child: Text(
                      _bibleOnly ? s.bibleSearchHint : s.searchHint,
                      style: t.subtitle.copyWith(color: t.c.text3, fontWeight: MpFont.wRegular),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
          ),
          // Updating readOnly after Enter can target the Web input that
          // Flutter has already detached. Keep the submitted query visible
          // while the core confirms the insert, with no active input client.
          if (_busy)
            Text(_text.text, style: t.subtitle.copyWith(fontWeight: MpFont.wRegular),
              maxLines: 1, overflow: TextOverflow.ellipsis)
          else EditableText(
            autofillHints: null,
            controller: _text,
            focusNode: _focus,
            style: t.subtitle.copyWith(fontWeight: MpFont.wRegular),
            cursorColor: t.c.text1,
            backgroundCursorColor: t.c.text4,
            selectionColor: t.c.accentTint,
            maxLines: 1,
            onSubmitted: (_) {
              _enter();
              _focus.requestFocus(); // Enter must not take the keys away while the palette stays open
            },
          ),
        ],
      ),
    ),
  );

  Widget _missingBibles(MpTheme t, S s) => _loadingBibles
      ? Text(s.biblesLoading, style: t.caption, maxLines: 1, overflow: TextOverflow.ellipsis)
      : MpButton(icon: MpIcons.reset, label: s.biblesUnavailable, tooltip: s.biblesReloadTip, kind: ButtonKind.quiet,
          onPressed: () async {
            await _loadBibles();
            if (mounted) {
              _focus.requestFocus();
              _again();
            }
          });

  Widget _compactTranslation(MpTheme t, S s) => ListenableBuilder(
    listenable: Listenable.merge([c.bibles, c.bible]),
    builder: (context, _) {
      final bibles = c.bibles.value;
      if (bibles.isEmpty) return _missingBibles(t, s);
      String name(BibleInfo b) => [
        b.abbreviation, b.name, if (b.books > 0 && b.books < 66) s.newTestamentOnly,
      ].join(' · ');
      if (bibles.length == 1) {
        final label = name(bibles.single);
        return MpTooltip(message: label, onlyWhenClipped: true, child: Text(
          label, style: t.body, maxLines: 1, overflow: TextOverflow.ellipsis,
        ));
      }
      return Padding(padding: const EdgeInsets.only(right: MpSpace.s2), child:
        ChoiceMenu<String>(label: s.translation,
          searchHint: bibles.length > 8 ? s.layoutPickTranslation : null,
          values: [for (final b in bibles) (b.abbreviation, name(b))],
          selected: c.bible.value,
          onSelect: _busy ? null : (v) {
            final draft = _text.value;
            c.bible.value = v;
            _focus.requestFocus();
            // Reconnect the desktop input before restoring the reference's caret.
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && _focus.hasPrimaryFocus && _text.text == draft.text &&
                  draft.selection.isValid && _text.selection != draft.selection) {
                _text.selection = draft.selection;
              }
            });
          },
        ));
    },
  );

  Widget _verseOutputs(MpTheme t, S s, PaletteEntry entry) {
    final setup = widget.setup!;
    final order = slidesInOrder(_scripturePreview!);
    if (order.isEmpty) return Center(child: Text(s.bibleNoMatch, style: t.body));
    final selected = entry.kind == EntryKind.verse || !_bibleOnly;
    return Padding(padding: const EdgeInsets.fromLTRB(MpSpace.s3, MpSpace.s2, MpSpace.s3, MpSpace.s2), child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (selected) Row(children: [
          MpButton(label: s.bibleSeeResults, icon: MpIcons.left, tooltip: s.bibleSeeResultsTip, kind: ButtonKind.quiet,
            onPressed: _busy ? null : () => setState(_resetPreview)),
          const SizedBox(width: MpSpace.s1),
          Expanded(child: Text(entry.title, style: t.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis)),
        ]),
        if (_problem != null) Semantics(liveRegion: true, child: Text(_problem!, style: t.caption.copyWith(color: t.c.warn),
          maxLines: 2, overflow: TextOverflow.ellipsis)),
        Expanded(child: ListenableBuilder(
          listenable: Listenable.merge([setup.looks, setup.info, c.lib]),
          builder: (context, _) {
            return OutputPreview(
              setup: setup, title: entry.title, order: order, start: _page, expanded: true,
              screen: _output ?? multiviewScreens(c.lib.value).$1?.id,
              content: (_scripturePreview!, PresentationItem()), look: null, stage: null,
              background: '', segment: widget.segment,
              open: null, onSelect: (screen, page) {
                setState(() { _output = screen; _page = page; });
              },
            );
          },
        )),
      ],
    ));
  }

  Widget _scriptureFooter(MpTheme t, S s, PaletteEntry entry, bool can) {
    final oneVerse = entry.kind == EntryKind.verse || _passage?.verses.length == 1;
    final order = _scripturePreview == null ? const <SlideRef>[] : slidesInOrder(_scripturePreview!);
    final verse = oneVerse ? VersePages.at(order, 0) : null;
    final limit = math.min(12, (verse?.boundaries.length ?? 11) + 1);
    final available = widget.addToSegment != null || c.playlist != null;
    return Padding(padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3, vertical: MpSpace.s2),
      child: LayoutBuilder(builder: (context, constraints) {
        final compact = constraints.maxWidth < t.height(630);
        final options = ChoiceMenu<int>(
          label: s.layoutDivide, selected: _verseParts, searchable: false,
          values: [
            (0, s.editReflowAuto),
            if (c.core.protocolMinor >= 24)
              for (int i = 1; i <= limit; i++) (i, s.slides(i))
            else for (final i in [2, 3]) (i, s.slides(i)),
          ],
          onSelect: !can ? null : (v) { if (v != _verseParts) _previewVerse(entry, v); },
        );
        final action = _scriptureAction(s);
        final split = order.isNotEmpty && oneVerse;
        final showTarget = widget.addToSegment == null && available && !compact && c.liveControlsAvailable;
        final details = Row(children: [
          _formatMenu(s, entry),
          const SizedBox(width: MpSpace.s1),
          if (split) ...[
            if (!compact && t.textScale <= 1.2) ...[
              Text(s.layoutDivide, style: t.label),
              const SizedBox(width: MpSpace.s2),
            ],
            Flexible(child: ConstrainedBox(constraints: BoxConstraints(maxWidth: t.height(186)), child: options)),
          ] else if (order.isNotEmpty && _passage != null)
            Flexible(child: Text(s.verses(_passage!.verses.length), style: t.caption, maxLines: 1, overflow: TextOverflow.ellipsis))
          else if (!_visualBible || entry.kind == EntryKind.verse)
            Flexible(child: MpButton(label: s.biblePreview, icon: MpIcons.safe, tooltip: s.biblePreviewTip, busy: _previewing, kind: ButtonKind.quiet,
              onPressed: can ? () => _previewVerse(entry, 0) : null)),
        ]);
        return Row(children: [
          Expanded(flex: showTarget && !split ? 2 : 5, child: details),
          if (showTarget)
            Expanded(flex: split ? 3 : 6, child: ListenableBuilder(
              listenable: Listenable.merge([c.lib, c.air, c.viewed, c.playlistId]),
              builder: (context, _) {
                final index = c.scriptureInsertIndex;
                final before = index == 0 ? null : c.playlist?.items.elementAtOrNull(index - 1);
                final name = before == null ? '' : itemLabel(before, c.lib.value.presentations);
                if (name.isEmpty) return const SizedBox.shrink();
                final place = s.bibleAfterCard(name);
                return Align(alignment: Alignment.centerRight, child: MpTooltip(message: place, onlyWhenClipped: true,
                  child: Text(place, maxLines: 1, textAlign: TextAlign.end, overflow: TextOverflow.ellipsis, style: t.caption)));
              },
            )),
          const SizedBox(width: MpSpace.s2),
          Flexible(flex: 5, child: Align(alignment: Alignment.centerRight, child: !available || !c.liveControlsAvailable
              ? Text(!c.liveControlsAvailable ? s.webControlRequestHint : s.bibleSearchMissing, style: t.caption)
              : ListenableBuilder(listenable: _focus, builder: (_, _) =>
                  MpButton(label: action, icon: MpIcons.plus, keys: !compact && can && _focus.hasFocus ? 'Enter' : null, keyCap: true,
                    tooltip: widget.scriptureTarget == null ? null : action, wrapLabel: true, maxLabelLines: 2,
                    busy: _busy, kind: ButtonKind.primary, onPressed: can ? _enter : null)))),
        ]);
      }));
  }


  Widget _versePreview(MpTheme t, S s, PaletteEntry entry) {
    if (_picture) return _verseOutputs(t, s, entry);
    final preview = _scripturePreview!;
    final slides = preview.groups.expand((group) => group.slides).toList();
    final oneVerse = entry.kind == EntryKind.verse || _passage?.verses.length == 1;
    return Padding(padding: const EdgeInsets.all(MpSpace.s2), child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(spacing: MpSpace.s1, runSpacing: MpSpace.s0, crossAxisAlignment: WrapCrossAlignment.center, children: [
          MpButton(label: s.bibleSearchResults, icon: MpIcons.left, tooltip: s.bibleResultsTip, kind: ButtonKind.quiet,
            onPressed: () => setState(() { _scripturePreview = null; _verseParts = 0; })),
          _formatMenu(s, entry),
          Text(s.slides(slides.length), style: t.caption),
          if (oneVerse) Text(s.bibleSplitAcross, style: t.caption),
          if (oneVerse)
            for (final (parts, label) in [(0, s.editReflowAuto), (2, '2'), (3, '3')])
              MpButton(label: label, selected: _verseParts == parts, kind: ButtonKind.quiet,
                tooltip: parts == 0 ? s.bibleSplitAutoTip : s.bibleSplitPartsTip(parts),
                onPressed: _previewing || _verseParts == parts ? null : () => _previewVerse(entry, parts)),
        ]),
        if (_problem != null) Semantics(liveRegion: true, child: Text(_problem!, style: t.caption)),
        Expanded(child: ListView.separated(
          itemCount: slides.length,
          separatorBuilder: (context, _) => const SizedBox(height: MpSpace.s1),
          itemBuilder: (context, i) => Container(
            padding: const EdgeInsets.all(MpSpace.s2),
            decoration: BoxDecoration(color: t.c.bgPanel, borderRadius: BorderRadius.circular(MpRadius.card)),
            child: Text(slides[i].elements.where((e) => e.hasText()).map((e) => e.text.text).join('\n'), style: t.body),
          ),
        )),
      ],
    ));
  }

  // Keep the previous list in place while typing. Results only become targets
  // again when the response matches the current query.
  Widget _resultList(MpTheme t, S s, List<PaletteEntry> all) => AbsorbPointer(
    absorbing: _searching,
    child: ExcludeFocus(excluding: _searching, child: ExcludeSemantics(
      excluding: _searching,
      child: Opacity(opacity: _searching ? .62 : 1,
        child: _searching && all.isEmpty ? const SizedBox.expand() : _results(t, s, all)),
    )),
  );

  Widget _results(MpTheme t, S s, List<PaletteEntry> all) {
    final retry = !_libraryFailed ? null : Padding(
      padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3, vertical: MpSpace.s1),
      child: Row(children: [
        MpIcon(MpIcons.warn, color: t.c.warn),
        const SizedBox(width: MpSpace.s1),
        Expanded(child: Semantics(liveRegion: true, child: Text(s.librarySearchFailed, style: t.body))),
        const SizedBox(width: MpSpace.s1),
        MpButton(label: s.editReflowRetry, icon: MpIcons.reset, tooltip: s.tryAgainTip, onPressed: _busy ? null : () {
          _focus.requestFocus();
          _again();
        }),
      ]),
    );
    if (all.isEmpty) {
      if (retry != null) {
        return Center(child: SingleChildScrollView(child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            retry,
            if (_problem case final problem?)
              Padding(padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3),
                child: Text(problem, style: t.caption.copyWith(color: t.c.text2))),
          ],
        )));
      }
      return Padding(
        padding: const EdgeInsets.all(MpSpace.s3),
        child: Semantics(
          liveRegion: true,
          child: Text(
            _query.isEmpty ? (_bibleOnly ? s.bibleSearchExample : '') : (_problem ?? (_bibleOnly ? s.bibleNoMatch : s.noMatch(_query))),
            style: t.body.copyWith(color: t.c.text2),
          ),
        ),
      );
    }
    final more = _verses.length >= 50;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?retry,
        // why the reference found no passage ("TB2 has only Matthew to Revelation"), above what else matched
        if (_problem != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(MpSpace.s3, MpSpace.s2, MpSpace.s3, MpSpace.s1),
            child: Semantics(
              liveRegion: true,
              child: Text(_problem!, style: t.caption.copyWith(color: t.c.text2), maxLines: 2, overflow: TextOverflow.ellipsis),
            ),
          ),
        Expanded(
          child: ListView.builder(
            controller: _scroll,
            padding: const EdgeInsets.all(MpSpace.s0),
            itemCount: all.length + (more ? 1 : 0),
            itemBuilder: (context, i) => i < all.length
                ? SizedBox(height: _height(t, all[i]), child: _row(t, s, all[i], i,
                    separator: _query.isEmpty && i > 0 && all[i-1].kind != all[i].kind))
                : Padding(
                    padding: const EdgeInsets.all(MpSpace.s2),
                    child: Text(s.firstVerses(_verses.length), style: t.caption.copyWith(color: t.c.text3)),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _row(MpTheme t, S s, PaletteEntry e, int i, {required bool separator}) {
    final icon = switch (e.kind) {
      EntryKind.item => itemIcon(c.playlist!.items[e.item!], c.lib.value),
      EntryKind.action => e.action?.destination ?? (e.action?.destructiveEffect != null ? MpIcons.x : MpIcons.play),
      EntryKind.song => MpIcons.song,
      EntryKind.reading || EntryKind.passage || EntryKind.verse => MpIcons.book,
      EntryKind.deck => MpIcons.image,
    };
    final live = c.boothConnected && e.kind == EntryKind.item && e.item == c.onAirItem;
    final next = c.boothConnected && e.kind == EntryKind.item && !live && c.nextShown?.item == e.item;
    final scripture = e.kind == EntryKind.passage || e.kind == EntryKind.verse;
    final passage = e.kind == EntryKind.passage;
    final riskColor = e.action?.destructiveEffect == null ? null : t.destructiveForeground;
    final selected = !_searching && i == _pick;
    final title = MpTooltip(message: e.title, onlyWhenClipped: true,
      child: Text(e.title, style: (selected ? t.bodyStrong : t.body).copyWith(color: riskColor),
        maxLines: 1, overflow: TextOverflow.ellipsis));
    final immediate = e.action?.affectsOutput == true;
    final omitted = c.isSkipped(e.item);
    final kind = Text(immediate ? s.paletteGoesLive : omitted ? s.runOmitted : _kind(e, s),
      style: t.caption.copyWith(color: riskColor ?? (immediate ? t.c.warn : t.c.text3)), maxLines: 1, overflow: TextOverflow.ellipsis);
    void choose() {
      if (_busy || _searching) return;
      setState(() => _pick = i);
      if (_visualBible && scripture) {
        _previewVerse(e, 0);
      } else {
        _enter();
      }
    }
    return ObjectMenu(key: ValueKey((e.kind, e.id, e.item, i, e.title, e.card)), actions: [
      if (!_busy && !_searching && !_previewing && e.kind != EntryKind.action)
        ObjectAction(_visualBible && scripture ? s.edPreview : _enterHint(e, s), icon, choose),
      if (!_busy && !_searching && !_previewing && _canPreview(e))
        ObjectAction(s.paletteViewCard, MpIcons.eye, () {
          setState(() => _pick = i);
          _enter(preview: true);
        }, keys: keyName(Keys.acceptSuggestion), tip: s.paletteViewCardTip),
      if (!_busy && !_searching && !_previewing && _canEdit(e))
        ObjectAction(s.openCardInEdit, MpIcons.pencil, () {
          setState(() => _pick = i);
          _enter(edit: true);
        }, keys: keyName(Keys.edit), tip: s.openCardInEditTip(e.title)),
      if (scripture && e.detail.isNotEmpty)
        ObjectAction(s.copyContentText, MpIcons.doc, () => Clipboard.setData(ClipboardData(text: e.detail)), tip: s.copyContentTip),
    ], child: Pressable(
      selected: selected,
      semanticLabel: _spoken(e, s),
      onPressed: _busy || _searching ? null : choose,
      builder: (context, st) => FocusRing(show: st.focused, child: Container(
        padding: const EdgeInsets.only(left: MpSpace.s0, right: MpSpace.s2),
        decoration: BoxDecoration(
          color: riskColor != null && (st.pressed || selected || st.hovered)
              ? t.destructiveSurface(pressed: st.pressed, selected: selected)
              : st.pressed ? t.c.bgControlPress : selected ? t.c.select : st.hovered ? t.rowHover : null,
          border: separator ? Border(top: BorderSide(color: t.c.stroke)) : null,
          borderRadius: BorderRadius.circular(MpRadius.control),
        ),
        child: ExcludeSemantics(child: Row(
          crossAxisAlignment: passage ? CrossAxisAlignment.start : CrossAxisAlignment.center,
          children: [
            Padding(
              padding: EdgeInsets.only(top: passage ? MpSpace.s2 : 0, right: MpSpace.s1),
              child: SizedBox(width: 3, height: 20, child: selected ? DecoratedBox(
                decoration: BoxDecoration(color: riskColor ?? t.c.text1, borderRadius: BorderRadius.circular(2)),
              ) : null),
            ),
            Padding(
              padding: EdgeInsets.only(top: passage ? MpSpace.s2 : 0),
              child: MpIcon(icon, color: riskColor ?? t.c.text2),
            ),
            const SizedBox(width: MpSpace.s2),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(top: passage ? MpSpace.s1 : 0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (passage) ...[
                      Row(children: [Expanded(child: title), const SizedBox(width: MpSpace.s2), kind]),
                      const SizedBox(height: MpSpace.s0),
                    ] else title,
                    if (e.detail.isNotEmpty)
                      passage
                          ? Text(
                              e.detail,
                              style: t.caption.copyWith(color: t.c.text2),
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                            )
                          : markedText(context, e.detail, e.mark, t.caption.copyWith(color: t.c.text2)),
                  ],
                ),
              ),
            ),
            if (!passage) const SizedBox(width: MpSpace.s2),
            if (live) ...[const OnAirTag(), const SizedBox(width: MpSpace.s1)],
            if (next) ...[Tag(s.next, kind: TagKind.next), const SizedBox(width: MpSpace.s1)],
            if (e.keys != null) ...[KeyCap(e.keys!), const SizedBox(width: MpSpace.s2)],
            if ((_query.isNotEmpty || omitted) && !passage)
              kind
            else if (e.kind == EntryKind.action)
              MpIcon(MpIcons.right, size: 14, color: t.c.text3),
          ],
        )),
      )),
    ));
  }

  Widget _footer(MpTheme t, S s, List<PaletteEntry> all) {
    final can = !_searching && !_busy && !_previewing && _pick < all.length;
    final entry = _pick < all.length ? all[_pick] : null;
    final scripture = entry?.kind == EntryKind.passage || entry?.kind == EntryKind.verse;
    if (scripture && _outputs && !_searching) return _scriptureFooter(t, s, entry!, can);
    if (_searching) {
      return SizedBox(height: t.height(40), child:
        Center(child: Semantics(liveRegion: true, child: Text(s.librarySearching, style: t.caption))));
    }
    if (all.isEmpty) return const SizedBox.shrink();
    Widget pair(String keys, String what, {bool dim = false}) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        KeyCap(keys, dim: dim),
        const SizedBox(width: MpSpace.s1),
        Flexible(child: Text(what, style: t.caption.copyWith(color: dim ? t.c.text4 : t.c.text2))),
      ],
    );
    final edit = _canEdit(entry);
    final view = _canPreview(entry);
    final preview = view || scripture && c.core.protocolMinor >= 14;
    final action = view
        ? MpButton(label: s.paletteViewCard, icon: MpIcons.eye, keys: keyName(Keys.acceptSuggestion), keyCap: true, tooltip: s.paletteViewCardTip,
            kind: ButtonKind.ghost, onPressed: can ? () => _enter(preview: true) : null)
        : _scripturePreview == null
        ? MpButton(label: s.biblePreview, icon: MpIcons.safe, tooltip: s.biblePreviewTip, busy: _previewing, kind: ButtonKind.quiet,
            onPressed: can && preview ? () => _previewVerse(entry!, 0) : null)
        : MpButton(label: _scriptureAction(s), icon: MpIcons.plus, tooltip: _scriptureTip(s), kind: ButtonKind.quiet, onPressed: can ? _enter : null);
    return Container(
      constraints: BoxConstraints(minHeight: t.height(40)),
      padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3),
      child: LayoutBuilder(builder: (context, box) {
        final width = box.maxWidth / t.textScale;
        final enter = pair('Enter', _enterHint(can ? all[_pick] : null, s), dim: !can);
        if (edit) {
          return Wrap(
            alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center,
            spacing: MpSpace.s1, runSpacing: MpSpace.s0, children: [
              enter,
              if (width >= 620 && !view && all.length > 1) pair('↑ ↓', s.choose),
              Wrap(spacing: MpSpace.s1, children: [
                if (view) action,
                MpButton(key: ValueKey(entry!.card), label: s.openCardInEdit, icon: MpIcons.pencil,
                  keys: keyName(Keys.edit), keyCap: width >= 500, tooltip: s.openCardInEditTip(entry.title),
                  kind: ButtonKind.ghost, onPressed: can ? () => _enter(edit: true) : null),
              ]),
            ],
          );
        }
        if (preview && width < 400) {
          return Padding(padding: const EdgeInsets.symmetric(vertical: MpSpace.s1), child: Wrap(
            alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center,
            spacing: MpSpace.s2, children: [enter, action],
          ));
        }
        return Row(children: [
          Expanded(child: Wrap(spacing: MpSpace.s4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            enter,
            if ((!preview || all.length > 1) && width >= (preview ? 590 : 320))
              pair('↑ ↓', s.choose, dim: all.length < 2),
            if (width >= (preview ? 530 : 420)) pair('Esc', s.close),
          ])),
          if (preview) ...[const SizedBox(width: MpSpace.s2), action],
        ]);
      }),
    );
  }
}
