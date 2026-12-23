import 'dart:async';

import 'package:flutter/services.dart' show Clipboard, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';

import '../api/client.dart' show CoreError;
import '../api/pb/api.pb.dart' hide Align;
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../state/show.dart' show Core;
import 'edit_screen.dart' show LyricsEditor, PaneHead;
import 'lyrics.dart' show newId;
import 'paste.dart' show closeTextDraft, draftClose;

class SetlistPane extends StatefulWidget {
  const SetlistPane({
    super.key,
    required this.core,
    required this.segment,
    required this.initialText,
    required this.onText,
    required this.onAdd,
    required this.onClose,
    this.onCreate,
  });

  final Core core;
  final String segment, initialText;
  final ValueChanged<String> onText;
  final Future<void> Function(List<Item>) onAdd;
  final VoidCallback onClose;
  /// Opens a new song with the missing title and any lyrics pasted under it.
  final void Function(String title, String lyrics)? onCreate;

  @override
  State<SetlistPane> createState() => _SetlistPaneState();
}

class _Match {
  _Match(this.input, this.hits, this.picked);

  String itemId = newId();
  final _SongInput input;
  final List<LibraryHit> hits;
  LibraryHit? picked;
  bool chosenByUser = false;

  void keepChoice(_Match previous) {
    if (previous.chosenByUser) {
      // A different library version must never silently replace a manual pick.
      picked = hits.where((v) => v.id == previous.picked?.id).firstOrNull;
      chosenByUser = true;
    }
    if (picked?.id == previous.picked?.id) itemId = previous.itemId;
  }
}

class _SongInput {
  _SongInput(this.title, this.start, this.lyrics);

  final String title;
  final int start;
  final List<String> lyrics;
  String get key => [title, ...lyrics].join('\n');
}

typedef _GroupText = ({String words, List<String> lines});

class _SetlistPaneState extends State<SetlistPane> {
  static final _listPrefix = RegExp(r'^(?:[-–*•]|\d+[.)]) +');
  static final _apostrophes = RegExp(r"['’‘`]");
  static final _wordBreak = RegExp(r'[^\p{L}\p{N}]+', unicode: true);
  late final _text = TextEditingController(text: widget.initialText);
  final _focus = FocusNode(debugLabel: 'song titles to paste');
  List<_Match> _rows = [];
  List<_SongInput> _pending = const [];
  Timer? _debounce;
  var _attempt = 0;
  bool get _looking => _pending.isNotEmpty;
  var _lookupFailed = false;
  var _saving = false;
  String? _askedText, _choosing, _error;

  @override
  void initState() {
    super.initState();
    _text.addListener(_changed);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focus.requestFocus();
      if (widget.initialText.isNotEmpty) _changed();
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _changed() {
    final text = _text.text;
    if (text == _askedText) return;
    _askedText = text;
    widget.onText(text);
    _debounce?.cancel();
    final attempt = ++_attempt;
    final songs = _songs(text);
    setState(() {
      _lookupFailed = false;
      _pending = songs;
      if (songs.isEmpty) _rows = [];
      _error = null;
      _choosing = null;
    });
    if (songs.isNotEmpty) _debounce = Timer(const Duration(milliseconds: 250), () => _lookup(songs, attempt));
  }

  static List<_SongInput> _songs(String text) {
    final songs = <_SongInput>[];
    var marked = false;
    for (final match in RegExp(r'[^\r\n]+').allMatches(text)) {
      final raw = match[0]!;
      final line = raw.trim();
      if (line.isEmpty) continue;
      if (songs.isEmpty) marked = _listPrefix.hasMatch(line);
      if (marked && songs.isNotEmpty && !_listPrefix.hasMatch(line)) {
        songs.last.lyrics.add(line);
      } else {
        final body = line.replaceFirst(_listPrefix, '');
        final fields = body.split('\t');
        final start = match.start + raw.indexOf(line) + line.length - body.length;
        songs.add(_SongInput(fields.first.trim(), start, fields.skip(1).map((v) => v.trim()).toList()));
      }
    }
    return songs;
  }

  void _fixTitle(_SongInput input) {
    _focus.requestFocus();
    _text.selection = TextSelection(baseOffset: input.start, extentOffset: input.start + input.title.length);
  }

  // Keep a choice when a different title changes or moves. If the number
  // of identical entries changes we cannot infer which occurrence survived.
  void _keepChoices(List<_Match> next) {
    Map<String, List<_Match>> groups(List<_Match> rows) {
      final grouped = <String, List<_Match>>{};
      for (final row in rows) {
        (grouped[row.input.key] ??= []).add(row);
      }
      return grouped;
    }

    final before = groups(_rows);
    for (final entry in groups(next).entries) {
      final previous = before[entry.key];
      if (previous == null || previous.length != entry.value.length) continue;
      for (final (i, row) in entry.value.indexed) {
        row.keepChoice(previous[i]);
      }
    }
  }

  static String _words(String text) =>
      text.toLowerCase().replaceAll(_apostrophes, '').replaceAll(_wordBreak, ' ').trim();

  Future<void> _lookup(List<_SongInput> songs, int attempt) async {
    try {
      final results = <String, List<LibraryHit>>{};
      final documents = <String, List<_GroupText>>{};
      final rows = <_Match>[];
      for (final song in songs) {
        if (attempt != _attempt || !mounted) return;
        final title = song.title;
        final hits = results[title] ??= (await widget.core.request(
          Request(searchLibrary: SearchLibrary(query: title, library: 'Song', limit: 12)),
        )).libraryHits.hits;
        final excerpts = <String, String>{};
        for (final line in song.lyrics) {
          final phrase = _words(line);
          if (phrase.length >= 12 && phrase.contains(' ')) excerpts.putIfAbsent(phrase, () => line);
        }
        if (excerpts.isEmpty) {
          final exact = hits.where((hit) => hit.title && hit.rank == 0).toList();
          rows.add(_Match(song, hits, exact.length == 1 ? exact.single : null));
          continue;
        }

        final evidence = <({LibraryHit hit, int score, int index})>[];
        for (final (index, hit) in hits.indexed) {
          if (attempt != _attempt || !mounted) return;
          final groups = documents[hit.id] ??= await _songWords(hit.id);
          var score = 0;
          String? matchLine;
          for (final sample in excerpts.entries) {
            final phrase = ' ${sample.key} ';
            final group = groups.where((group) => group.words.contains(phrase)).firstOrNull;
            if (group == null) continue;
            score += 1;
            matchLine ??= group.lines.where((line) => ' ${_words(line)} '.contains(phrase)).firstOrNull ?? sample.value;
          }
          final candidate = hit.deepCopy();
          if (matchLine != null) candidate.line = matchLine;
          evidence.add((hit: candidate, score: score, index: index));
        }
        evidence.sort((a, b) => a.score == b.score ? a.index.compareTo(b.index) : b.score.compareTo(a.score));
        final first = evidence.firstOrNull;
        final rest = evidence.skip(1).firstOrNull;
        final picked = first != null && first.score > (rest?.score ?? 0) ? first.hit : null;
        rows.add(_Match(song, evidence.map((candidate) => candidate.hit).toList(), picked));
      }
      if (attempt == _attempt && mounted) {
        _keepChoices(rows);
        setState(() => _rows = rows);
      }
    } on CoreError catch (e) {
      if (attempt == _attempt && mounted) {
        setState(() {
          _lookupFailed = true;
          _error = e.code == ErrorCode.ERROR_CODE_CORE_UNAVAILABLE ? S.of(context).setlistOffline : e.message;
        });
      }
    } finally {
      if (attempt == _attempt && mounted) setState(() => _pending = const []);
    }
  }

  Future<List<_GroupText>> _songWords(String id) async {
    final reply = await widget.core.request(Request(getPresentation: GetPresentation(id: id)));
    return reply.presentation.presentation.groups.map((group) {
      final lines = group.slides
          .expand((slide) => slide.elements)
          .where((element) => element.hasText())
          .expand((element) => element.text.text.split('\n'))
          .toList();
      return (words: ' ${_words(lines.join(' '))} ', lines: lines);
    }).toList();
  }

  // A title the library does not have cannot be resolved here, so it does not hold back the others.
  // A song with several versions still waits for the operator's choice.
  bool get _canAdd => !_saving && !_looking && !_lookupFailed && _rows.any((r) => r.picked != null) &&
      _rows.every((r) => r.picked != null || r.hits.isEmpty);

  Future<void> _add() async {
    if (!_canAdd) return;
    final ready = _rows.where((r) => r.picked != null).toList();
    final missing = _rows.where((r) => r.picked == null).toList();
    final items = [
      for (final row in ready)
        Item(
          id: row.itemId,
          presentation: PresentationItem(name: row.picked!.name, presentationId: row.picked!.id),
        ),
    ];
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onAdd(items);
      if (!mounted) return;
      if (missing.isEmpty) {
        widget.onClose();
        return;
      }
      // Keep only the titles that were not found, to correct them or close the list.
      final listed = missing.any((r) => r.input.lyrics.isNotEmpty);
      _text.text = [
        for (final row in missing) ...[listed ? '- ${row.input.title}' : row.input.title, ...row.input.lyrics],
      ].join('\n');
    } on CoreError catch (e) {
      if (mounted) {
        setState(() => _error = e.code == ErrorCode.ERROR_CODE_CORE_UNAVAILABLE ? S.of(context).setlistUnconfirmed : e.message);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _close() {
    if (_saving) return;
    if (_choosing != null) {
      setState(() => _choosing = null);
      _focus.requestFocus();
      return;
    }
    closeTextDraft(context, _text.text.trim().isNotEmpty, widget.onClose);
  }

  Widget _version(LibraryHit hit, _Match row, MpTheme t, S s) {
    final selected = hit.id == row.picked?.id;
    final detail = [if (hit.line.isNotEmpty) hit.line, s.slides(hit.slides)].join(' · ');
    return Pressable(
      semanticLabel: '${hit.name}, $detail',
      selected: selected,
      onPressed: _saving ? null : () => setState(() {
        row.picked = hit;
        row.chosenByUser = true;
        _choosing = null;
      }),
      builder: (context, state) => FocusRing(
        show: state.focused,
        child: Container(
          padding: const EdgeInsets.all(MpSpace.s2),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(MpRadius.control),
            color: selected ? t.c.select : state.hovered ? t.c.bgControl : t.c.bgRaised,
          ),
          child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(hit.name, style: t.bodyStrong),
              Text(detail, style: t.caption),
            ])),
            if (selected) MpIcon(MpIcons.check, color: t.c.text1),
          ]),
        ),
      ),
    );
  }

  Widget _row(int index, MpTheme t, S s) {
    final row = _rows[index];
    // Do not blank an entire long list when an operator corrects one
    // spelling. Never present an old match as the result for a new title.
    if (_looking && _pending[index].key != row.input.key) {
      return Padding(
        padding: const EdgeInsets.only(bottom: MpSpace.s3),
        child: Row(children: [
          SizedBox(width: 28 * t.textScale, child: Text('${index + 1}', style: t.caption)),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_pending[index].title, style: t.bodyStrong),
            Text(s.setlistMatching, style: t.caption),
          ])),
        ]),
      );
    }
    final chosen = row.picked;
    final expanded = _choosing == row.itemId;
    final title = chosen?.name ?? row.input.title;
    final missing = row.hits.isEmpty;
    return Padding(
      padding: const EdgeInsets.only(bottom: MpSpace.s3),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 28 * t.textScale, child: Text('${index + 1}', style: t.caption)),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: t.bodyStrong),
                  if (chosen != null && chosen.line.isNotEmpty) Text(chosen.line, style: t.caption),
                  if (missing) Text(s.setlistMissing, style: t.caption.copyWith(color: t.c.warn)),
                ]),
              ),
              const SizedBox(width: MpSpace.s2),
              if (chosen != null) MpIcon(MpIcons.check, color: t.c.ok),
              if (missing) ...[
                MpButton(tooltip: s.fixTitleTip, label: s.setlistFixTitle, semanticLabel: '${s.setlistFixTitle} · $title',
                  kind: ButtonKind.quiet, onPressed: _saving || _looking ? null : () => _fixTitle(row.input)),
                if (widget.onCreate case final create?) ...[
                  const SizedBox(width: MpSpace.s1),
                  MpButton(tooltip: s.createSongFromTitleTip, label: s.editNewSong, semanticLabel: '${s.editNewSong} · $title', icon: MpIcons.plus,
                    kind: ButtonKind.quiet,
                    onPressed: _saving || _looking ? null : () => create(row.input.title, row.input.lyrics.join('\n'))),
                ],
              ]
              else if (chosen == null || row.hits.length > 1)
                MpButton(
                  label: chosen == null ? s.setlistChoose : null,
                  tooltip: s.chooseVersionTip,
                  semanticLabel: '${s.setlistChoose} · $title',
                  expanded: expanded,
                  kind: chosen == null ? ButtonKind.quiet : ButtonKind.ghost,
                  selected: expanded,
                  onPressed: _saving || _looking ? null : () => setState(() => _choosing = expanded ? null : row.itemId),
                ),
            ]),
            if (expanded)
              for (final hit in row.hits)
                Padding(padding: const EdgeInsets.only(top: MpSpace.s0), child: _version(hit, row, t, s)),
          ]),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final visible = !_looking && !_lookupFailed && _rows.isNotEmpty;
    final matched = visible ? _rows.where((r) => r.picked != null).length : 0;
    final found = visible ? _rows.where((r) => r.hits.isNotEmpty).length : 0;
    final ready = visible && _canAdd;
    final status = _error ?? (_looking ? s.setlistMatching : visible ? s.setlistProgress(matched, _rows.length) : '');
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): _close},
      child: ColoredBox(
        color: t.c.bgPanel,
        child: Column(children: [
          Expanded(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              PaneHead(s.setlistPaste, meta: widget.segment),
              Expanded(child: LyricsEditor(
                controller: _text, focus: _focus, name: s.setlistTitles, hint: s.setlistHint,
                readOnly: _saving, onEscape: _close,
              )),
            ])),
            Container(width: 1, color: t.c.stroke),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              PaneHead(s.setlistMatches, trailing: draftClose(
                context, saving: _saving, changed: _text.text.trim().isNotEmpty, saved: false,
                close: () => closeTextDraft(context, _text.text.trim().isNotEmpty, widget.onClose),
              )),
              if (visible || _looking && _pending.length == _rows.length)
                Expanded(child: ListView.builder(
                  padding: const EdgeInsets.all(MpSpace.s3),
                  itemCount: _rows.length,
                  itemBuilder: (_, i) => _row(i, t, s),
                ))
              else if (!_looking && !_lookupFailed)
                Padding(
                  padding: const EdgeInsets.all(MpSpace.s4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.setlistEmpty, style: t.body.copyWith(color: t.c.text2)),
                      const SizedBox(height: MpSpace.s3),
                      MpButton(
                        icon: MpIcons.doc,
                        label: s.setlistPaste,
                        tooltip: '${s.setlistPaste}. ${s.setlistEmpty}',
                        kind: ButtonKind.quiet,
                        onPressed: _saving ? null : () async {
                          final clip = await Clipboard.getData(Clipboard.kTextPlain);
                          final pasted = clip?.text?.trim();
                          if (pasted != null && pasted.isNotEmpty && mounted) {
                            _text.text = pasted;
                            _text.selection = TextSelection.collapsed(offset: pasted.length);
                          }
                        },
                      ),
                    ],
                  ),
                ),
            ])),
          ])),
          Padding(
            padding: const EdgeInsets.all(MpSpace.s3),
            child: Row(children: [
              Expanded(child: Semantics(liveRegion: true, child: Text(status,
                  style: _error == null ? t.body : t.body.copyWith(color: t.c.warn)))),
              const SizedBox(width: MpSpace.s2),
              if (_lookupFailed)
                MpButton(tooltip: s.tryAgainTip, label: s.editReflowRetry, onPressed: () {
                  _askedText = null;
                  _changed();
                })
              else
                Expanded(child: Align(alignment: Alignment.centerRight, child: MpButton(tooltip: found > 0 ? s.setlistAddTip(found, widget.segment) : s.addToSegmentWaitTip(widget.segment), 
                  label: found > 0 ? s.setlistAdd(found, widget.segment) : s.editAddToSegment(widget.segment),
                  icon: MpIcons.plus, large: true, kind: ButtonKind.primary, strong: true, busy: _saving,
                  onPressed: ready ? _add : null,
                ))),
            ]),
          ),
        ]),
      ),
    );
  }
}
