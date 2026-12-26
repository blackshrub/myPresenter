import 'dart:async';
import 'dart:convert';

import 'package:fixnum/fixnum.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide Element;

import '../api/client.dart' show CoreError;
import '../api/pb/api.pb.dart' hide Align;
import '../design/dialog.dart' show confirm;
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../editors/draw.dart' show LyricSample;
import '../editors/look_editor.dart' show outputCue;
import '../editors/output_preview.dart' show OutputPreview;
import '../l10n/strings.dart';
import '../editors/fields.dart' show SlidePager;
import '../settings/fields.dart' show ChoiceMenu;
import '../settings/setup.dart';
import '../show/air_pane.dart' show liveOutputName, multiviewScreens;
import '../show/keys.dart';
import '../show/playlist_pane.dart' show Watch;
import '../state/show.dart' show Doc;
import '../state/slides.dart';
import 'edit_screen.dart' show LyricsEditor, PaneHead, lyricLayoutAction;
import 'lyrics.dart' show lyricBox, newId, textBox, textSlides;
import 'paste.dart' show closeTextDraft, draftClose;
import 'song_order.dart' show SongCard;

/// The languages a song can have, as contracts/myplan/languages.json lists them for every client.
const songLanguages = [
  'id', 'en', 'zh', 'af', 'bbc', 'ceb', 'cs', 'da', 'de', 'es', 'fi', 'fil', 'fr', 'hi', 'hu', 'it', 'ja', 'jv',
  'ko', 'la', 'ms', 'nia', 'nl', 'no', 'pl', 'pt', 'ro', 'ru', 'su', 'sv', 'sw', 'ta', 'th', 'uk', 'vi', 'yo',
  'zu',
];

/// The first three come first, the rest by name. A booth before protocol 91 knows only those three.
List<(String, String)> songLanguageChoices(S s, int protocol, {String? current}) {
  final known = protocol >= 91 ? songLanguages : songLanguages.take(3);
  final rest = [for (final code in known.skip(3)) (code, s.songLanguage(code))]..sort((a, b) => a.$2.compareTo(b.$2));
  return [
    for (final code in known.take(3)) (code, s.songLanguage(code)),
    ...rest,
    if (current != null && current.isNotEmpty && !known.contains(current)) (current, s.songLanguage(current)),
  ];
}

bool hasLyricLanguages(Presentation p) => p.groups.expand((g) => g.slides).any((s) => s.hasLyricLanguages());

// Scripts that one language uses, and everyday words that separate the languages of Europe. myPlan has the same
// (lyric-lines.ts); contracts/myplan/languages.json holds the examples that both must read alike.
final _scripts = [
  ('ja', RegExp(r'[\u3040-\u30ff]')),
  ('ko', RegExp(r'[\uac00-\ud7af]')),
  ('th', RegExp(r'[\u0e00-\u0e7f]')),
  ('hi', RegExp(r'[\u0900-\u097f]')),
  ('ta', RegExp(r'[\u0b80-\u0bff]')),
  ('uk', RegExp('[іїєґІЇЄҐ]')),
  ('ru', RegExp(r'[\u0400-\u04ff]')),
  ('vi', RegExp(r'[ơưđƠƯĐ\u1ea0-\u1ef9]')),
];
final _europe = [
  ('es', 'el los las y eres mi tu yo con dios señor es en por para corazón del te'),
  ('pt', 'o os as e és meu tu eu com deus senhor é em por para coração do te não'),
  ('fr', 'le les la et es mon tu je avec dieu seigneur est en pour cœur du te dans pas'),
  ('de', 'der die das und bist mein du ich mit gott herr ist in für herz dich nicht dem'),
  ('nl', 'de het een en bent mijn u ik met god heer is in voor hart van niet zijn'),
  ('it', 'il gli la e sei mio tu io con dio signore è in per cuore del ti non nel'),
].map((l) => (l.$1, l.$2.split(' ').toSet())).toList();

/// A suggestion only. Unknown or mixed passages keep the operator's choice.
String? detectLyricLanguage(String text) {
  for (final (code, letters) in _scripts) {
    if (letters.allMatches(text).length >= 2) return code;
  }
  final han = RegExp(r'[\u3400-\u9fff]').allMatches(text).length;
  final words = RegExp('[a-z]+').allMatches(text.toLowerCase()).map((m) => m.group(0)!).toSet();
  if (han >= 2) return words.length < 3 ? 'zh' : null;
  const english = {
    'i',
    'you',
    'in',
    'the',
    'we',
    'your',
    'god',
    'love',
    'through',
    'and',
    'of',
    'praise',
    'my',
    'is',
    'our',
    'lord',
    'light',
    'with',
    'every',
    'for',
    'all',
    'holy',
    'me',
    'are',
    'to',
    'grace',
    'will',
    'jesus',
  };
  const indonesia = {
    'aku',
    'kau',
    'di',
    'kita',
    'kami',
    'tuhan',
    'yesus',
    'yang',
    'ku',
    'dan',
    'kasih',
    'nama',
    'dari',
    'bagi',
    'segala',
    'hati',
    'engkau',
    'dalam',
    'selalu',
    'baris',
    'doa',
    'puji',
    'bapa',
    'kuasa',
    'setiap',
    'ini',
    'satu',
  };
  final accented = RegExp(r'\p{L}+', unicode: true).allMatches(text.toLowerCase()).map((m) => m.group(0)!).toSet();
  final others = [for (final (code, list) in _europe) (code, accented.intersection(list).length)]..sort((a, b) => b.$2 - a.$2);
  final en = words.intersection(english).length;
  final id = words.where((w) => indonesia.contains(w) || w.length > 3 && RegExp(r'(ku|mu|nya)$').hasMatch(w)).length;
  if (others[0].$2 >= 3 && others[0].$2 > others[1].$2 && others[0].$2 > en * 2 && others[0].$2 > id * 2) return others[0].$1;
  return en >= 2 && en > id * 2
      ? 'en'
      : id >= 2 && id > en * 2
      ? 'id'
      : null;
}

List<String> _units(String raw) => const LineSplitter().convert(raw).where((line) => line.trim().isNotEmpty).toList();

class _Column {
  _Column(this.code, Iterable<String> words)
    : fields = [for (final v in words) (text: TextEditingController(text: v), focus: FocusNode())];
  String code;
  String label(S s) => s.songLanguage(code);
  final List<({TextEditingController text, FocusNode focus})> fields;
  String value(int start, int end, {bool preview = false}) =>
      fields.getRange(start, end).map((f) => preview && f.text.text.trim().isEmpty ? '…' : f.text.text).join('\n');
  void dispose() {
    for (final f in fields) {
      f.text.dispose();
      f.focus.dispose();
    }
  }
}

class LyricLanguagesPane extends StatefulWidget {
  const LyricLanguagesPane({
    super.key,
    required this.setup,
    required this.initial,
    required this.onClose,
    required this.onLayout,
    this.slideId,
    this.card,
    this.screen,
    this.occurrence = 1,
  });
  final SetupController setup;
  final Doc initial;
  final String? slideId;
  final SongCard? card;
  final String? screen;
  final int occurrence;
  final void Function(Doc draft, String screen, int page, String? preset) onLayout;
  final void Function(Presentation?, Int64) onClose;

  static bool canOpen(Presentation doc) {
    if (doc.library != 'Song' && doc.library != 'SING') return false;
    final slides = doc.groups.expand(textSlides);
    return slides.isNotEmpty && slides.every((s) => s.elements.where(lyricBox).length == 1);
  }

  @override
  State<LyricLanguagesPane> createState() => LyricLanguagesPaneState();
}

typedef _Page = ({int group, int slide, int first, int end});
typedef _Placement = ({_Page? page, SlideRef ref});

class LyricLanguagesPaneState extends State<LyricLanguagesPane> {
  final _columns = <_Column>[];
  final _pages = <_Page>[];
  final _savedBreaks = <_Page>[];
  late final int _savedLimit;
  final _continuations = <(String, int), String>{};
  final _savedCues = <String, Slide>{};
  final _paste = TextEditingController();
  final _pasteFocus = FocusNode();
  final _scope = FocusScopeNode();
  late _Column _lead;
  final _scroll = ScrollController();
  double _pageSpacing = 0;
  Size? _pairSize;
  bool _revealPending = false;
  List<double> _rowTops = const [0];
  final _wraps = <TextEditingController, ({String text, double width, TextScaler scale, int count})>{};
  late String? _previewScreen = widget.screen;
  late bool _singleScreen = widget.screen != null;
  late int _occurrence = widget.occurrence;
  bool get changed => _before != _state;
  void restoreFocus() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scope.canRequestFocus) _scope.requestFocus();
    });
  }
  _Column? _provisional;
  String? _pendingCode;
  bool _manualCode = false;
  late String _before;
  late Int64 _revision = widget.initial.revision;
  ({Presentation draft, String source})? _pending;
  _Column? _pasting;
  String? _detected, _error;
  bool _saving = false;
  bool _hasTranslations = false;
  int _at = 0, _limit = 0;
  late final Presentation _original;

  // Only join cues created by this editor. A blank slide, an action or a
  // hand-authored slide remains a hard boundary even after reopening the song.
  Presentation _authored(Presentation saved) {
    final doc = saved.deepCopy();
    for (final group in doc.groups) {
      final pages = <Slide>[];
      for (final slide in group.slides) {
        final root = pages.lastOrNull;
        final pair = slide.lyricLanguages;
        if (root == null ||
            !root.hasLyricLanguages() ||
            pair.continuationOf.isEmpty ||
            pair.continuationOf != root.id ||
            slide.actions.isNotEmpty ||
            slide.hasCompletion() ||
            slide.notes.isNotEmpty ||
            slide.enabled != root.enabled ||
            pair.translations.length != root.lyricLanguages.translations.length) {
          pages.add(slide);
          continue;
        }
        final box = root.elements[textBox(root)].text;
        _continuations[(root.id, _units(box.text).length)] = slide.id;
        _savedCues[slide.id] = slide;
        box.text += '\n${slide.elements[textBox(slide)].text.text}';
        for (final (i, t) in pair.translations.indexed) {
          root.lyricLanguages.translations[i].text += '\n${t.text}';
        }
      }
      group.slides
        ..clear()
        ..addAll(pages);
    }
    return doc;
  }

  List<(String, String)> _choices(S s, [String? current]) =>
      songLanguageChoices(s, widget.setup.core.protocolMinor, current: current);
  int get _lines => _columns.first.fields.length;
  List<_Column> get _order {
    final order = [..._columns];
    order[order.indexOf(_lead)] = order.first;
    order[0] = _lead;
    return order;
  }

  int get _missing => _columns.expand((c) => c.fields).where((v) => v.text.text.trim().isEmpty).length;
  bool get _locked {
    final air = widget.setup.show.air.value;
    return air.slide != null && air.presentationId == _original.id;
  }

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
    _original = _authored(widget.initial.presentation);
    final words = <String>[];
    final translations = <String, List<String>>{};
    LyricLanguages? saved;
    for (final (g, group) in _original.groups.indexed) {
      for (final (i, slide) in group.slides.indexed) {
        final box = textBox(slide);
        if (box < 0) continue;
        final start = words.length;
        words.addAll(_units(slide.elements[box].text.text));
        _pages.add((group: g, slide: i, first: start, end: words.length));
        // A manual cut can leave two adjacent cues shorter than the limit.
        // Keep their boundaries until the operator changes the pair count.
        var first = start;
        for (var end = start + 1; end <= words.length; end++) {
          if (end == words.length || _continuations.containsKey((slide.id, end - start))) {
            _savedBreaks.add((group: g, slide: i, first: first, end: end));
            first = end;
          }
        }
        if (!slide.hasLyricLanguages()) continue;
        saved ??= slide.lyricLanguages;
        for (final t in slide.lyricLanguages.translations) {
          translations.putIfAbsent(t.language, () => []).addAll(_units(t.text));
        }
      }
    }
    // Only seed a new translation. Another service can use this same song
    // with a different language, so never relabel an existing translation.
    final source = saved?.source ?? widget.card?.sungLanguage ?? detectLyricLanguage(words.join('\n')) ?? 'id';
    _add(source, words);
    for (final entry in translations.entries) {
      _add(entry.key, entry.value);
    }
    _hasTranslations = translations.isNotEmpty;
    if (_columns.length == 1) _add(source == 'en' ? 'id' : 'en', List.filled(words.length, ''));
    _lead = _columns.where((c) => c.code == saved?.primary).firstOrNull ?? _columns.first;
    _savedLimit = saved?.pairsPerSlide ?? 0;
    _limit = _savedLimit;
    // Live and the editor can point to a continuation of an authored slide.
    if (widget.slideId case final id?) {
      final split = _continuations.entries.where((entry) => entry.value == id).firstOrNull?.key;
      final start = _pages.where((p) => _original.groups[p.group].slides[p.slide].id == (split?.$1 ?? id)).firstOrNull;
      if (start != null) {
        _at = start.first + (split?.$2 ?? 0);
      }
    }
    _paste.addListener(_guess);
    _before = _state;
    if (widget.setup.usage.value == null) unawaited(widget.setup.loadUsage());
    if (widget.setup.looks.value == null) unawaited(widget.setup.loadLooks());
  }

  void _add(String language, List<String> lines) {
    if (language == 'zh') ensureEditorFont('', mandarin: true);
    final c = _Column(language, lines);
    _columns.add(c);
    for (final (i, f) in c.fields.indexed) {
      f.focus.addListener(() {
        if (mounted && f.focus.hasFocus && _at != i) setState(() => _at = i);
      });
    }
  }

  String get _state => jsonEncode([
    _limit,
    _lead.code,
    for (final c in _columns) [c.code, for (final f in c.fields) f.text.text],
  ]);

  List<_Page> get _breaks {
    if (_limit == 0) return _pages;
    if (_limit == _savedLimit) return _savedBreaks;
    return [
      for (final p in _pages)
        for (var a = p.first; a < p.end; a += _limit)
          (group: p.group, slide: p.slide, first: a, end: (a + _limit).clamp(a, p.end)),
    ];
  }

  // Translation rows are edited once. A service arrangement can repeat them,
  // omit a verse, or include a blank slide between the sung sections.
  List<_Placement> _placements(PresentationItem? item, List<_Page> pages) {
    final ranged = item?.hasSlideRange() == true;
    final order = ranged ? widget.initial.orderForItem(item!) :
        slidesInOrder(_original, item?.hasArrangement() == true ? item!.arrangement : null, item?.groupOrder ?? const []);
    final byId = <String, List<_Page>>{};
    for (final part in pages) {
      final root = _original.groups[part.group].slides[part.slide].id;
      var id = root;
      if (ranged) {
        final base = _pages.firstWhere((p) => p.group == part.group && p.slide == part.slide);
        id = _continuations[(root, part.first - base.first)] ?? root;
      }
      (byId[id] ??= []).add(part);
    }
    return [
      for (final ref in order)
        if (byId[ref.slide.id] case final parts?)
          for (final part in parts) (page: part, ref: ref)
        else (page: null, ref: ref),
    ];
  }

  // A cancelled split can have different boundaries from the stored song.
  // Resolve the selected line against the actual cuts, including the repeat.
  ({String? screen, int page})? location(Doc doc, PresentationItem item) {
    final root = _pages.where((p) => p.first <= _at && _at < p.end).firstOrNull;
    if (root == null || doc.presentation.id != _original.id) return null;
    final id = _original.groups[root.group].slides[root.slide].id;
    final order = doc.orderForItem(item);
    final offsets = {id: 0, for (final e in _continuations.entries) if (e.key.$1 == id) e.value: e.key.$2};
    var first = -1, best = -1, line = -1;
    for (final (i, ref) in order.indexed) {
      final offset = offsets[ref.slide.id];
      if (offset == null || offset > _at - root.first || offset < line) continue;
      if (offset > line) {
        line = offset;
        first = i;
        best = -1;
      }
      if (ref.occurrence == _occurrence) best = i;
    }
    if (first < 0) return null;
    return (screen: _previewScreen, page: best >= 0 ? best : first);
  }

  /// Preserve the original slide, actions and text even when the sung language
  /// changes. Every extra cut partitions the entire row, never one column.
  Slide _cue(_Page part, {required bool preview}) {
    final original = _original.groups[part.group].slides[part.slide];
    final p = _pages.firstWhere((p) => p.group == part.group && p.slide == part.slide);
    final continuation = part.first != p.first;
    final key = (original.id, part.first - p.first);
    // Reopening a translation must not replace a continuation's own style,
    // media or label with the first slide's template.
    final saved = _savedCues[_continuations[key]];
    final s = (saved ?? original).deepCopy();
    final box = textBox(s);
    if (continuation && saved == null) {
      s.id = preview ? (_continuations[key] ?? '${original.id}:${part.first}') : _continuations.putIfAbsent(key, newId);
      s.actions.clear();
      s.clearNotes();
    }
    // Show the exact proposed pairs while pasting. Do not change the fields
    // (or their undo state) until the operator accepts the complete column.
    final proposed = preview && _pasteReady ? _pasting : null;
    String code(_Column c) => c == proposed ? _pendingCode! : c.code;
    String value(_Column c) => c == proposed
        ? _pastedLines.getRange(part.first, part.end).join('\n')
        : c.value(part.first, part.end, preview: preview);
    final source = value(_columns.first);
    if (s.elements[box].text.text.trim() != source) s.elements[box].text.text = source;
    if (_columns.length == 1) {
      s.clearLyricLanguages();
    } else {
      final prior = original.lyricLanguages;
      // A local cue action or note prevents joining these slides on open.
      // Changing just the words must still preserve the original link.
      final keepLink = prior.continuationOf.isNotEmpty && prior.pairsPerSlide == _limit;
      s.lyricLanguages = LyricLanguages(
        source: code(_columns.first),
        primary: code(_lead),
        pairsPerSlide: _limit == 0 ? null : _limit,
        continuationOf: continuation ? original.id : (keepLink ? prior.continuationOf : null),
        translations: [
          for (final c in _columns.skip(1))
            LyricTranslation(
              language: code(c),
              text: value(c),
            ),
        ],
      );
    }
    return s;
  }

  Presentation _buildDoc() {
    final doc = _original.deepCopy();
    final parts = _breaks;
    for (final p in _pages.reversed) {
      final group = doc.groups[p.group];
      final split = parts.where((x) => x.group == p.group && x.slide == p.slide);
      group.slides.replaceRange(p.slide, p.slide + 1, [for (final part in split) _cue(part, preview: false)]);
    }
    return doc;
  }

  void _cancelPaste() {
    setState(() {
      if (_provisional != null) {
        _columns.remove(_provisional);
        _provisional!.dispose();
        _provisional = null;
      }
      _pasting = null;
    });
    _revealAfterLayout();
  }

  Future<void> requestClose() async {
    if (_saving) return;
    if (_pasting != null) {
      await closeTextDraft(context, _paste.text.trim().isNotEmpty, _cancelPaste);
      return;
    }
    if (changed || _pending != null) {
      final s = S.of(context);
      final discard = await confirm(Overlay.of(context), title: s.lyricDiscardTitle,
        body: _pending == null ? s.lyricDiscardBody : s.lyricSaveUnconfirmed,
        keep: s.editKeepEditing, act: s.lyricDiscard, destructive: true);
      if (!discard || !mounted || _saving) return;
    }
    widget.onClose(null, _revision);
  }

  Future<Presentation?> _confirmed({CoreError? lost}) async {
    final pending = _pending;
    if (pending == null) return null;
    final revision = _revision + 1;
    final saved = await widget.setup.show.confirmedPresentation(pending.draft, revision, lost: lost);
    if (saved != null) {
      _revision = revision;
      _before = pending.source;
      _pending = null;
    }
    return saved;
  }

  Future<void> _save() async {
    final show = widget.setup.show;
    if (_saving || _locked || _missing != 0 || _pasting != null || show.remoteReadOnly ||
        _pending == null && _before == _state) {
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (_pending != null) {
        final saved = await _confirmed();
        if (!mounted) return;
        if (saved == null && show.lib.value.presentations[_original.id]?.revision != _revision) {
          setState(() => _error = S.of(context).editConflict);
          return;
        }
        if (_before == _state) {
          widget.onClose(saved, _revision);
          return;
        }
        if (_locked || show.remoteReadOnly) return;
      }
      final draft = _buildDoc();
      final edit = EditPresentation(
        id: draft.id,
        baseRevision: _revision,
        protectLiveLyrics: true,
        ops: [PresentationOp(replace: draft)],
      );
      _pending = (draft: draft, source: _state);
      Future<Response> send() => show.core.request(Request(editPresentation: edit));
      late Response reply;
      try {
        reply = await send();
      } on CoreError catch (e) {
        if (!mounted || e.code != ErrorCode.ERROR_CODE_CONFIRM_MEANING_CHANGE || e.meaningChanges.isEmpty) rethrow;
        final s = S.of(context);
        final accepted = await confirm(
          Overlay.of(context),
          title: _original.name,
          body: s.editMeaning(e.meaningChanges.map((m) => s.editChange(m.before, m.after)).join(', ')),
          keep: s.editCancel,
          act: s.editKeepChange, destructive: true,
        );
        if (!accepted || !mounted || _locked || show.remoteReadOnly) {
          _pending = null;
          return;
        }
        edit.confirmMeaningChange = true;
        reply = await send();
      }
      _pending = null;
      if (mounted) widget.onClose(draft, reply.done.revision);
    } on CoreError catch (e) {
      if (!mounted) return;
      final s = S.of(context);
      if (e.code == ErrorCode.ERROR_CODE_CORE_UNAVAILABLE) {
        try {
          final saved = await _confirmed(lost: e);
          if (!mounted) return;
          if (saved != null) {
            widget.onClose(saved, _revision);
            return;
          }
        } on CoreError {
          // Keep both the submitted copy and current text until a fresh read succeeds.
        }
        if (mounted) setState(() => _error = s.lyricSaveUnconfirmed);
      } else {
        _pending = null;
        setState(() => _error = e.message == 'LIVE_LYRICS_CHANGED' ? s.lyricNoSave
            : e.code == ErrorCode.ERROR_CODE_STALE_REVISION ? s.editConflict : e.message);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _lastPaste = '';
  List<String> _pastedLines = const [];
  bool get _languageConflict => !_manualCode && _detected != null && _detected != _pendingCode &&
      _columns.any((c) => c != _pasting && c.code == _detected);
  bool get _pasteReady => _pasting != null && !_languageConflict && _pastedLines.length == _lines;

  void _guess() {
    final column = _pasting;
    if (column == null || _paste.text == _lastPaste) return;
    _lastPaste = _paste.text;
    _pastedLines = _units(_paste.text).where((l) => !RegExp(r'^\s*\[.+\]\s*$').hasMatch(l)).toList();
    final guess = detectLyricLanguage(_paste.text);
    setState(() {
      _detected = guess;
      if (!_manualCode) {
        _pendingCode = guess != null && !_columns.any((c) => c != column && c.code == guess) ? guess : column.code;
      }
    });
  }

  void _pasteInto(_Column c) {
    _lastPaste = '';
    _pastedLines = const [];
    _paste.clear();
    setState(() {
      _pasting = c;
      _pendingCode = c.code;
      _manualCode = false;
      _detected = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _pasteFocus.requestFocus();
    });
  }

  Future<void> _remove(_Column column) async {
    final s = S.of(context);
    if (column.fields.any((f) => f.text.text.isNotEmpty) &&
        !await confirm(
          Overlay.of(context),
          title: s.lyricRemoveTitle(column.label(s)),
          body: s.lyricRemoveDetails,
          keep: s.editCancel,
          act: s.lyricRemove, destructive: true,
        )) {
      return;
    }
    if (!mounted) return;
    setState(() {
      if (_lead == column) _lead = _columns.first;
      _columns.remove(column);
      _wraps.clear();
      _provisional = null;
      _pasting = null;
      if (_columns.length == 1) _limit = 0;
    });
    column.dispose();
    _revealAfterLayout();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    for (final c in _columns) {
      c.dispose();
    }
    _scroll.dispose();
    _paste.dispose();
    _pasteFocus.dispose();
    _scope.dispose();
    super.dispose();
  }

  void _rename(_Column c, String code) {
    if (code == 'zh') ensureEditorFont('', mandarin: true);
    final other = _columns.where((v) => v.code == code).firstOrNull;
    if (other != null) other.code = c.code;
    c.code = code;
  }

  Widget _pastePanel(S s, MpTheme t, _Column column) {
    final lines = _pastedLines;
    final conflict = _languageConflict;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: MpSpace.s2,
          runSpacing: MpSpace.s1,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(s.lyricPasteColumn, style: t.bodyStrong),
            ChoiceMenu<String>(
              label: s.lyricCheckLanguage,
              width: 155 * t.textScale,
              values: [
                for (final choice in _choices(s))
                  if (!_columns.any((c) => c != column && c.code == choice.$1)) choice,
              ],
              selected: _pendingCode!,
              onSelect: (v) => setState(() {
                if (v == 'zh') ensureEditorFont('', mandarin: true);
                _manualCode = true;
                _pendingCode = v;
              }),
            ),
            if (_detected != null) Text(s.lyricDetected(s.songLanguage(_detected!)), style: t.caption),
          ],
        ),
        const SizedBox(height: MpSpace.s1),
        Text(s.lyricLinesHelp, style: t.caption),
        Expanded(
          child: LyricsEditor(
            controller: _paste,
            focus: _pasteFocus,
            name: s.lyricPasteColumn,
            onEscape: requestClose,
            hint: column.label(s),
          ),
        ),
        Text(
          conflict ? s.lyricWrongLanguage : s.lyricLineCount(lines.length, _lines),
          style: t.body.copyWith(color: conflict || lines.isNotEmpty && lines.length != _lines ? t.c.warn : t.c.text2),
        ),
        const SizedBox(height: MpSpace.s1),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: MpSpace.s1,
          runSpacing: MpSpace.s1,
          children: [
            MpButton(tooltip: s.lyricPasteCancelTip, label: s.editCancel, kind: ButtonKind.quiet, onPressed: _cancelPaste),
            MpButton(
              tooltip: s.lyricPasteApplyTip,
              label: s.setApply,
              kind: ButtonKind.primary,
              onPressed: !_pasteReady
                  ? null
                  : () {
                      setState(() {
                        for (final (i, f) in column.fields.indexed) {
                          f.text.text = lines[i];
                        }
                        column.code = _pendingCode!;
                        _pasting = null;
                        _provisional = null;
                      });
                      _revealAfterLayout();
                    },
            ),
          ],
        ),
      ],
    );
  }

  void _fontsChanged() {
    setState(_wraps.clear);
    _revealAfterLayout();
  }

  // A visual wrap must never add a lyric pair or move a slide break. Keep
  // only the last measurement per field, also when a long song is edited.
  int _lineCount(TextEditingController field, double width, TextScaler scale, MpTheme t) {
    final cached = _wraps[field];
    if (cached != null && cached.text == field.text && cached.width == width && cached.scale == scale) {
      return cached.count;
    }
    var count = 1;
    if (field.text.isNotEmpty) {
      final text = TextPainter(
        text: TextSpan(text: field.text, style: t.body),
        textDirection: TextDirection.ltr,
        textScaler: scale,
        maxLines: 4,
      )..layout(maxWidth: width);
      count = text.computeLineMetrics().length.clamp(1, 4);
      text.dispose();
    }
    _wraps[field] = (text: field.text, width: width, scale: scale, count: count);
    return count;
  }

  Widget _pairs(S s, MpTheme t, List<_Page> pages) {
    final order = _order;
    return LayoutBuilder(
      builder: (_, box) {
        final available = box.maxWidth - 2 * (MpSpace.s1 + 1) - 30 * t.textScale;
        final width = available / order.length - 2 * MpSpace.s0;
        final stack = width < 132 * t.textScale;
        // Allow for the field inset, border and cursor of EditableText.
        final fieldWidth = stack ? available - 2 * MpSpace.s0 : width;
        final textWidth = (fieldWidth - 2 * (MpSpace.s1 + 1) - 3).clamp(1.0, double.infinity);
        final scale = MediaQuery.textScalerOf(context);
        int lines(_Column c, int i) => _lineCount(c.fields[i].text, textWidth, scale, t);
        double height(int count) => t.height(MpHeight.control) + (count - 1) * t.height(MpFont.lhBody) + 2 * MpSpace.s0;
        // Share row boundaries between the lazy list and keyboard navigation.
        final heading = t.height(26);
        _pageSpacing = heading + 3 * MpSpace.s1 + 2; // margin, padding and 1px border
        final tops = <double>[0];
        final counts = <int>[];
        for (var i = 0; i < _lines; i++) {
          var maxLines = 1;
          var stackedHeight = 0.0;
          for (final c in order) {
            final count = lines(c, i);
            if (count > maxLines) maxLines = count;
            if (stack) stackedHeight += height(count);
          }
          counts.add(maxLines);
          tops.add(tops.last + (stack ? stackedHeight : height(maxLines)));
        }
        if (_pairSize != box.biggest || (_at + 1 < tops.length &&
            (_at + 1 >= _rowTops.length || _rowTops[_at] != tops[_at] || _rowTops[_at + 1] != tops[_at + 1]))) {
          _pairSize = box.biggest;
          _revealAfterLayout();
        }
        _rowTops = tops;
        Widget columnHead(_Column c) {
          final label = c == _lead ? s.lyricLead : s.lyricTranslate;
          return Row(
            children: [
              Expanded(
                child: ChoiceMenu<String>(
                  label: s.lyricCheckLanguage,
                  iconFor: (code) => code == '@remove' ? MpIcons.trash : null,
                  values: [
                    ..._choices(s, c.code),
                    if (c != _columns.first) ('@remove', s.lyricRemove),
                  ],
                  selected: c.code,
                  selectedLabel: width > 222 * t.textScale ? '${c.label(s)} · $label' : c.label(s),
                  kind: ButtonKind.ghost,
                  onSelect: (code) {
                    if (code == '@remove') {
                      unawaited(_remove(c));
                    } else {
                      setState(() => _rename(c, code));
                    }
                  },
                ),
              ),
              MpButton(
                label: width >= 305 * t.textScale ? s.lyricPasteColumn : null,
                icon: MpIcons.doc,
                kind: ButtonKind.ghost,
                tooltip: s.lyricPasteTip(c.label(s)),
                semanticLabel: '${s.lyricPasteColumn} · ${c.label(s)}',
                onPressed: () => _pasteInto(c),
              ),
            ],
          );
        }

        Widget field(_Column c, int i) {
          final f = c.fields[i];
          return MpTextField(
            key: ObjectKey(f.text),
            controller: f.text,
            focusNode: f.focus,
            name: s.lyricField(c.label(s), i + 1),
            wrapLines: stack ? lines(c, i) : counts[i],
            onEscape: requestClose,
            hint: c.label(s),
            onChanged: (_) => setState(() => _at = i),
            onSubmitted: (_) {
              if (i + 1 < _lines) _goTo(c, i + 1, pages);
            },
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1),
              child: Row(
                children: [
                  if (!stack) SizedBox(width: 30 * t.textScale),
                  for (final c in order)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: MpSpace.s0),
                        child: columnHead(c),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: MpSpace.s2),
            Expanded(
              child: ListView.builder(
                controller: _scroll,
                itemCount: pages.length,
                itemExtentBuilder: (index, _) => _pageSpacing + tops[pages[index].end] - tops[pages[index].first],
                itemBuilder: (_, index) {
                  final p = pages[index];
                  final active = p.first <= _at && _at < p.end;
                  final section = _original.groups[p.group].name;
                  return Container(
                    margin: const EdgeInsets.only(bottom: MpSpace.s1),
                    padding: const EdgeInsets.all(MpSpace.s1),
                    decoration: BoxDecoration(
                      color: active ? t.c.select : t.c.bgBase,
                      border: Border.all(color: active ? t.c.selectStroke : t.c.stroke),
                      borderRadius: BorderRadius.circular(MpRadius.card),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Pressable(
                          onPressed: () => setState(() => _at = p.first),
                          selected: active,
                          semanticLabel: s.edSlideN(index + 1, pages.length),
                          builder: (_, st) => FocusRing(
                            show: st.focused,
                            child: Container(
                              height: heading,
                              alignment: Alignment.centerLeft,
                              padding: const EdgeInsets.symmetric(horizontal: MpSpace.s0),
                              child: Text(
                                [s.lyricSourcePage(index + 1), if (section.isNotEmpty) section].join(' · '),
                                style: t.label, maxLines: 1, overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ),
                        for (var i = p.first; i < p.end; i++)
                          Row(
                            children: [
                              SizedBox(
                                width: 30 * t.textScale,
                                child: Text('${i + 1}', style: t.caption, textAlign: TextAlign.center),
                              ),
                              if (stack)
                                Expanded(
                                  child: Column(
                                    children: [
                                      for (final c in order)
                                        Padding(padding: const EdgeInsets.all(MpSpace.s0), child: field(c, i)),
                                    ],
                                  ),
                                )
                              else
                                for (final c in order)
                                  Expanded(
                                    child: Padding(padding: const EdgeInsets.all(MpSpace.s0), child: field(c, i)),
                                  ),
                            ],
                          ),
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

  void _revealAfterLayout() {
    if (_revealPending) return;
    _revealPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _revealPending = false;
      if (mounted && _pasting == null) _reveal(_breaks);
    });
  }

  void _reveal(List<_Page> pages) {
    if (!_scroll.hasClients) return;
    final index = pages.indexWhere((p) => _at >= p.first && _at < p.end);
    if (index < 0) return;
    final position = _scroll.position;
    // Keep the heading and all the translations in sight when the whole
    // source slide fits. A long verse still scrolls straight to the caret.
    final page = pages[index];
    final block = _pageSpacing + _rowTops[page.end] - _rowTops[page.first] - MpSpace.s1;
    final fits = block <= position.viewportDimension;
    final top = fits ? index * _pageSpacing + _rowTops[page.first]
        : (index + 1) * _pageSpacing + _rowTops[_at] - MpSpace.s1 * 2 - 1;
    final height = fits ? block : _rowTops[_at + 1] - _rowTops[_at];
    if (top >= position.pixels && top + height <= position.pixels + position.viewportDimension) return;
    final offset = top - (position.viewportDimension - height) / 2;
    _scroll.jumpTo(offset.clamp(0.0, position.maxScrollExtent));
  }

  void _goTo(_Column column, int line, List<_Page> pages) {
    final field = column.fields[line];
    setState(() => _at = line);
    _reveal(pages);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _at == line && _columns.contains(column) && _pasting == null) {
        field.focus.requestFocus();
      }
    });
  }

  void _goToGap(List<_Page> pages) {
    final order = _order;
    for (var i = 0; i < _lines; i++) {
      for (final c in order) {
        if (c.fields[i].text.text.trim().isEmpty) {
          _goTo(c, i, pages);
          return;
        }
      }
    }
  }

  Widget _preview(S s, MpTheme t, List<_Page> pages, List<_Placement> order) {
    final setup = widget.setup;
    final show = setup.show;
    final lib = show.lib.value;
    final screens = multiviewScreens(lib);
    final card = widget.card;
    final current = card?.current;
    final item = current?.item;
    final segment = card?.segmentMedia;
    final index = pages.indexWhere((p) => _at >= p.first && _at < p.end);
    if (index < 0) return const SizedBox.shrink();
    final page = pages[index];
    final first = order.indexWhere((p) => p.page == page);
    final preferred = order.indexWhere((p) => p.page == page && p.ref.occurrence == _occurrence);
    final at = preferred < 0 ? first : preferred;
    final inCard = item != null && at >= 0;
    final occurrence = at < 0 ? 1 : order[at].ref.occurrence;
    final ref = SlideRef(at, _cue(page, preview: true), _original.groups[page.group], occurrence: occurrence);
    final position = inCard ? s.edSlideN(at + 1, order.length) : s.edSlideN(index + 1, pages.length);
    final label = inCard && occurrence > 1 ? '$position · ${ref.partName}' : position;
    // Keep blank slides in the stage feed. The arrows visit editable lyrics.
    final following = at < 0 ? null : order.skip(at + 1).where((p) => p.ref.enabled).firstOrNull;
    final playlist = lib.playlist(card?.planId)?.items;
    final nextCard = !inCard || current == null || playlist == null ? null :
        outputCue(setup, show.followingCard(playlist, current.index, segment));
    final upcoming = following != null
        ? (slide: following.page == null ? following.ref.slide : _cue(following.page!, preview: true),
            title: nextCard?.title ?? '', section: following.ref.group.name, playback: null, look: null)
        : nextCard;
    // Blank slides have no text to translate. Go on to the nearest one that has.
    VoidCallback? go(int from, int step) {
      if (!inCard) {
        if (from < 0 || from >= pages.length) return null;
        return () {
          setState(() => _at = pages[from].first);
          _reveal(pages);
        };
      }
      for (var i = from; i >= 0 && i < order.length; i += step) {
        final dest = order[i];
        if (dest.page == null) continue;
        return () {
          setState(() {
            _at = dest.page!.first;
            _occurrence = dest.ref.occurrence;
          });
          _reveal(pages);
        };
      }
      return null;
    }
    final here = inCard ? at : index;

    final canLayout = at >= 0 && !_saving && _pasting == null && _pending == null && _missing == 0 &&
        setup.looks.value != null && !show.remoteReadOnly && (card == null || item != null);
    final private = canLayout && card?.itemId != null && current?.locked == false;
    void open(String id, int _, String? preset) {
      if (!canLayout || !mounted || (preset == null && !private)) return;
      _previewScreen = id;
      widget.onLayout(Doc(_buildDoc(), _revision), id, at, preset);
    }
    Widget? action(ScreenInfo screen) => !canLayout ? null : lyricLayoutAction(
      context, s, setup, screen, _original, ref, item, private: private, openLayout: open,
    );

    // One text sample while the output designs are unavailable. Repeating the
    // same sample would imply the audience and broadcast designs are identical.
    final outputs = <ScreenInfo?>[
      if (setup.looks.value == null || (screens.$1 == null && screens.$2 == null)) null else ...[?screens.$1, ?screens.$2],
    ];
    Widget picture(ScreenInfo screen, {bool single = false}) => OutputPreview(
      setup: setup, title: _original.name, order: [ref], start: 0, imageOnly: !single, expanded: single,
      screen: screen.id, content: (_original, item ?? PresentationItem()), pageLabel: label,
      look: null, stage: null, background: item?.backgroundPath ?? '',
      segment: segment, open: private ? (id, i) => open(id, i, null) : null, showEditButton: false,
      upcoming: upcoming,
      onSelect: (id, _) => setState(() {
        _previewScreen = id;
        _singleScreen = true;
      }),
    );

    return LayoutBuilder(builder: (_, box) {
      final available = outputs.whereType<ScreenInfo>().toList();
      final compact = box.maxHeight < t.twoLines(402);
      final single = available.isNotEmpty && (compact || _singleScreen || available.length == 1);
      final selected = setup.show.lib.value.screens.where((x) => x.id == _previewScreen).firstOrNull ??
          available.firstOrNull;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          SlidePager(order: inCard ? [for (final p in order) p.ref] : null, count: inCard ? order.length : pages.length,
            index: here, compact: true, move: (step) => go(here + step, step),
            select: (i) => (go(i, i < here ? -1 : 1) ?? go(i, -1))?.call()),
          const SizedBox(width: MpSpace.s1),
          Expanded(child: Text(item != null && !inCard ? s.lyricNotInOrder : occurrence > 1 ? ref.partName : '',
            style: t.caption, maxLines: 2, overflow: TextOverflow.ellipsis)),
          if (single && selected != null) ?action(selected),
          if (!compact && available.length > 1)
            MpButton(
              icon: single ? MpIcons.compare : MpIcons.enlarge,
              tooltip: single ? s.lyricTwoScreens : s.lyricEnlarge, kind: ButtonKind.ghost,
              onPressed: () => setState(() => _singleScreen = !single),
            ),
        ]),
        const SizedBox(height: MpSpace.s1),
        if (single && selected != null)
          Expanded(child: picture(selected, single: true))
        else
          for (final screen in outputs) ...[
            Row(children: [
              Expanded(child: Text(screen == null ? s.liveTextOnly : liveOutputName(s, screen),
                style: t.label, maxLines: 1, overflow: TextOverflow.ellipsis)),
              if (screen != null) ?action(screen),
            ]),
            const SizedBox(height: MpSpace.s1),
            Expanded(child: Align(alignment: Alignment.topLeft, child: AspectRatio(
              aspectRatio: 16 / 9, child: screen == null ? LyricSample(ref: ref) : picture(screen),
            ))),
            const SizedBox(height: MpSpace.s2),
          ],
      ]);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context), t = MpTheme.of(context);
    final setup = widget.setup;
    final pages = _breaks;
    final missing = _missing;
    final dirty = changed || _pasting != null && _paste.text.trim().isNotEmpty;
    final paired = _columns.length > 1;
    final canSplit = !_original.groups.expand(textSlides).any((s) => s.hasCompletion());
    Widget toolbar(PresentationItem? item) => Wrap(
      spacing: MpSpace.s2,
      runSpacing: MpSpace.s1,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (paired)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(s.lyricSung, style: t.caption),
              const SizedBox(width: MpSpace.s1),
              ChoiceMenu<_Column>(
                label: s.lyricSung,
                values: [for (final c in _columns) (c, c.label(s))],
                width: 143 * t.textScale,
                selected: _lead,
                onSelect: (c) => setState(() => _lead = c),
              ),
            ],
          ),
        if (paired && canSplit && item?.hasSlideRange() != true)
          ChoiceMenu<int>(
            label: s.lyricPaging,
            width: 254 * t.textScale,
            values: [(0, s.lyricKeepPages), (1, s.lyricOnePair), (2, s.lyricTwoPairs)],
            selected: _limit,
            onSelect: (value) {
              setState(() => _limit = value);
              _revealAfterLayout();
            },
          ),
        if (_columns.length < 3)
          MpButton(
            tooltip: s.lyricAddLanguageTip,
            label: s.lyricMoreLang,
            kind: ButtonKind.ghost,
            icon: MpIcons.plus,
            onPressed: () {
              final code = songLanguages.firstWhere((k) => _columns.every((c) => c.code != k));
              setState(() => _add(code, List.filled(_lines, '')));
              _provisional = _columns.last;
              _pasteInto(_columns.last);
            },
          ),
      ],
    );
    return Watch([setup.looks, setup.usage, setup.show.lib, setup.show.air, setup.core.link], (_) {
      final item = widget.card?.current.item;
      final order = _placements(item, pages);
      final count = item == null ? pages.length : order.length;
      final note =
          _error ??
          (_locked
              ? s.lyricNoSave
              : setup.show.remoteReadOnly
              ? s.webControlRequestHint
              : null);
      return CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): requestClose, Keys.apply: _save},
        child: FocusScope(
          node: _scope,
          autofocus: true,
          child: ColoredBox(
            color: t.c.bgPanel,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PaneHead(
                  _original.name,
                  meta: count == pages.length ? s.lyricShared(pages.length) : s.lyricCardPages(pages.length, count),
                  trailing: draftClose(context, saving: _saving, changed: dirty,
                    saved: _hasTranslations && _pending == null, close: requestClose),
                ),
                if (_pasting == null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3),
                    child: ExcludeFocus(excluding: _saving, child: AbsorbPointer(absorbing: _saving, child: toolbar(item))),
                  ),
                const SizedBox(height: MpSpace.s1),
                Expanded(
                  child: AbsorbPointer(
                    absorbing: _saving,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(flex: 3, child: ExcludeFocus(excluding: _saving,
                            child: _pasting != null ? _pastePanel(s, t, _pasting!) : _pairs(s, t, pages))),
                          const SizedBox(width: MpSpace.s3),
                          Expanded(flex: 2, child: _preview(s, t, pages, order)),
                        ],
                      ),
                    ),
                  ),
                ),
                if (_pasting == null)
                  Padding(
                    padding: const EdgeInsets.all(MpSpace.s3),
                    child: Row(
                      children: [
                        Expanded(
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              note ??
                                  (missing > 0
                                      ? s.lyricRemaining(missing)
                                      : paired
                                      ? dirty ? s.lyricStyleHelp : s.lyricPaired
                                      : s.lyricKeepPages),
                              style: t.caption.copyWith(color: note != null ? t.c.warn : t.c.text2),
                            ),
                          ),
                        ),
                        if (missing > 0 && note == null) ...[
                          const SizedBox(width: MpSpace.s2),
                          MpButton(tooltip: s.lyricFindGapTip, label: s.lyricFindGap, icon: MpIcons.search,
                            onPressed: () => _goToGap(pages)),
                        ],
                        const SizedBox(width: MpSpace.s2),
                        MpButton(
                          label: s.rdSave,
                          tooltip: s.lyricSaveTip, keys: keyName(Keys.apply),
                          icon: MpIcons.check,
                          large: true,
                          kind: ButtonKind.primary,
                          busy: _saving,
                          onPressed: _locked || missing > 0 || _saving || setup.show.remoteReadOnly ||
                              !dirty && _pending == null ? null : _save,
                        ),
                      ],
                    ),
                  )
                else
                  const SizedBox(height: MpSpace.s3),
              ],
            ),
          ),
        ),
      );
    });
  }
}
