import 'dart:async';
import 'dart:convert';

import 'package:fixnum/fixnum.dart';
import 'package:flutter/widgets.dart' hide Element;
import 'package:flutter/services.dart';

import '../api/client.dart' show CoreError;
import '../api/pb/api.pb.dart' hide Align;
import '../api/pb/api.pb.dart' as pb show Shadow;
import '../settings/fields.dart' show ChoiceMenu;
import '../design/dialog.dart';
import '../design/icons.dart';
import '../design/layout.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../show/keys.dart';
import '../platform/lyrics_paste.dart';
import '../platform/recovery.dart';
import '../show/output_status.dart' show isBroadcastOutput, screenLabel;
import '../show/playlist_pane.dart' show Watch;
import '../settings/setup.dart';
import '../editors/look_editor.dart' show OutputCue, songMotionSuggestion;
import '../editors/output_preview.dart' show OutputPreview;
import '../show/air_pane.dart' show Monitor, programScreen, liveOutputName;
import '../state/show.dart';
import '../state/slides.dart';
import 'edit_controller.dart' show LyricsField, saveNew;
import 'edit_screen.dart';
import 'lyrics.dart' show isSongLibrary, lyricsOf, newId, parseLyrics, plainLyrics, rebuild, setSongOrder, shownGroups, textBox, textSlides;
import 'lyric_tools.dart';
import 'song_order.dart';

export 'lyric_tools.dart' show LyricScope, LyricScopeMenu;

part 'liturgy.dart';

/// These are fresh, client-assigned presentation IDs. A lost reply after
/// creation must not make the next step create another library entry.
Future<Int64> _storeNew(ShowController show, Presentation draft) async {
  try {
    return (await show.core.request(saveNew(draft))).done.revision;
  } on CoreError catch (e) {
    bool created(Lib lib) {
      final summary = lib.presentations[draft.id];
      return summary != null && summary.revision == Int64.ONE &&
          summary.name == draft.name && summary.library == draft.library;
    }
    if (await show.editConfirmed(e, created)) return Int64.ONE;
    rethrow;
  }
}

String _saveProblem(S s, CoreError e) => switch (e.code) {
  ErrorCode.ERROR_CODE_CORE_UNAVAILABLE => s.editSaveUnconfirmed,
  ErrorCode.ERROR_CODE_STALE_REVISION => e.message == s.planReadingChanged ? s.planReadingChanged : s.rdStale,
  _ => e.message,
};

/// Keep the save state with the draft, even when a cue occupies the footer.
Widget draftClose(BuildContext context, {required bool saving, required bool changed,
    required bool saved, required VoidCallback close}) {
  final s = S.of(context);
  final status = saving ? s.editSaving : changed ? s.scrDraft : saved ? s.editSaved : null;
  return Row(mainAxisSize: MainAxisSize.min, children: [
    if (status != null) ...[
      Semantics(liveRegion: true, child: Text(status, style: MpTheme.of(context).caption)),
      const SizedBox(width: MpSpace.s2),
    ],
    MpButton(icon: MpIcons.x, tooltip: changed ? s.editCancel : s.close, onPressed: saving ? null : close),
  ]);
}

Future<void> closeTextDraft(BuildContext context, bool changed, VoidCallback close) async {
  if (changed) {
    final s = S.of(context);
    final discard = await confirm(Overlay.of(context), title: s.editDiscardTitle,
      body: s.editDiscardText, keep: s.editKeepEditing, act: s.setDiscard, destructive: true);
    if (!discard || !context.mounted) return;
  }
  close();
}

/// Use the same authored elements for the unsaved preview and the saved card.
Slide _textSlide(String id, String text, {String? role}) => Slide(
  id: id, label: role, size: [1920, 1080], enabled: true, elements: [
    Element(text: TextBox(text: text, rect: [140, 110, 1640, 860], font: 'Noto Sans', size: 64,
      color: [1, 1, 1, 1], bold: true, scale: TextScale.TEXT_SCALE_SHRINK_TO_FIT)),
  ],
);

/// The same output preview for a new song, a reading or a plain text card.
/// The first draft is private and does not need a saved presentation ID.
Widget _preview(SetupController setup, SegmentMedia? segment, Presentation p, List<SlideRef> order, int page,
    {ScreenInfo? output, PresentationItem? item, OutputCue? upcoming, void Function(String, int)? select}) {
  final screen = output ?? programScreen(setup.show.lib.value);
  if (screen == null || setup.core.protocolMinor < 23 || setup.looks.value == null) {
    final ref = order.elementAtOrNull(page);
    return Monitor(text: (screen == null ? ref : ref?.forScreen(screen))?.text ?? '', lines: 10);
  }
  final card = item ?? PresentationItem(displayPresetId: p.library == 'Teks rundown' ? '' : null);
  return OutputPreview(setup: setup, title: p.name, order: order, start: page, imageOnly: select == null,
    expanded: select != null, screen: screen.id, content: (p, card),
    look: null, stage: null, background: card.backgroundPath, segment: segment, upcoming: upcoming,
    open: null, onSelect: select ?? (_, _) {});
}

typedef DraftPreviewSaved = void Function(String itemId, String screen, int page);

class RundownTextPane extends StatefulWidget {
  const RundownTextPane({super.key, required this.setup, this.media, required this.segment, required this.add,
    required this.onClose, this.liveDraftKey, this.canSave, this.onPreviewSaved, this.upcoming});
  final DraftPreviewSaved? onPreviewSaved;
  final OutputCue? upcoming;
  final String? liveDraftKey;
  final bool Function()? canSave;
  final SetupController setup;
  final SegmentMedia? media;
  final String segment;
  final Future<void> Function(Presentation presentation, String itemId) add;
  final VoidCallback onClose;

  @override
  State<RundownTextPane> createState() => RundownTextPaneState();
}

class RundownTextPaneState extends State<RundownTextPane> {
  final _controller = TextEditingController();
  final _focus = FocusNode(debugLabel: 'rundown text');
  final _itemId = newId();
  Presentation? _draft;
  String? _draftText, _stored, _problem, _previewScreen;
  bool _busy = false;

  String _title(String body) => String.fromCharCodes(body.split('\n').first.trim().runes.take(90));

  @override
  void initState() {
    super.initState();
    final recovery = widget.setup.show.recovery;
    final key = widget.liveDraftKey ?? 'compose';
    final old = readDraftField(recovery?.read(key)?['text']);
    if (old != null) _controller.value = old;
    _controller.addListener(() => recovery?.set(key, {'text': draftField(_controller)}));
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _focus.requestFocus(); });
  }

  bool _closing = false;
  Future<void> requestClose() async {
    if (_busy || _closing) return;
    _closing = true;
    try {
      await closeTextDraft(context, _controller.text.trim().isNotEmpty, widget.onClose);
    } finally {
      _closing = false;
    }
  }

  Future<void> _add() async {
    final body = _controller.text.trim();
    if (_busy || body.isEmpty || widget.canSave?.call() == false) return;
    setState(() { _busy = true; _problem = null; });
    try {
      final show = widget.setup.show;
      if (_draftText != body) {
        _draftText = body;
        _draft = Presentation(
          id: newId(), name: _title(body),
          library: 'Teks rundown',
          groups: [Group(id: newId(), slides: [
            _textSlide(newId(), body),
          ])],
        );
      }
      final draft = _draft!;
      if (_stored != draft.id && !show.lib.value.presentations.containsKey(draft.id)) {
        await _storeNew(show, draft);
        _stored = draft.id;
      }
      if (!mounted || widget.canSave?.call() == false) return;
      await widget.add(draft, _itemId);
      if (!mounted) return;
      if (_previewScreen case final id?) widget.onPreviewSaved?.call(_itemId, id, 0);
      widget.onClose();
    } on CoreError catch (e) {
      if (mounted) setState(() => _problem = _saveProblem(S.of(context), e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final narrow = widget.liveDraftKey != null;
    final blocked = widget.canSave?.call() == false;
    return ColoredBox(color: t.c.bgPanel, child: CallbackShortcuts(
      bindings: {
        Keys.apply: _add,
        const SingleActivator(LogicalKeyboardKey.escape): requestClose,
      },
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PaneHead(s.rundownText, meta: widget.segment,
          trailing: narrow ? MpButton(icon: MpIcons.x, tooltip: s.pasteCancelTip, large: true,
            kind: ButtonKind.ghost, onPressed: _busy ? null : requestClose) :
            ValueListenableBuilder<TextEditingValue>(valueListenable: _controller, builder: (_, value, _) =>
              draftClose(context, saving: _busy, changed: value.text.trim().isNotEmpty, saved: false, close: requestClose))),
        Expanded(child: Padding(padding: const EdgeInsets.all(MpSpace.s2), child: Watch(
          [_controller, widget.setup.looks, widget.setup.show.lib], (_) {
            final body = _controller.text.trim();
            Widget preview() {
              if (body.isEmpty) return const SizedBox.shrink();
              final p = Presentation(library: 'Teks rundown', name: _title(body),
                groups: [Group(slides: [_textSlide(_itemId, body)])]);
              final lib = widget.setup.show.lib.value;
              final screen = lib.screens.where((sc) => sc.id == _previewScreen).firstOrNull ?? programScreen(lib);
              if (!narrow && screen != null && widget.setup.core.protocolMinor >= 23 && widget.setup.looks.value != null) {
                return _preview(widget.setup, widget.media, p, slidesInOrder(p), 0, output: screen,
                  upcoming: widget.upcoming, select: (id, _) => _previewScreen = id);
              }
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(widget.setup.core.protocolMinor < 23 || widget.setup.looks.value == null || screen == null
                    ? s.liveTextOnly : screenLabel(s, screen.name), style: t.label),
                const SizedBox(height: MpSpace.s1),
                Flexible(child: _preview(widget.setup, widget.media, p, slidesInOrder(p), 0)),
              ]);
            }
            return Flex(
              direction: narrow ? Axis.vertical : Axis.horizontal,
              crossAxisAlignment: narrow ? CrossAxisAlignment.stretch : CrossAxisAlignment.start,
              children: [
                Expanded(child: LyricsEditor(controller: _controller, focus: _focus, name: s.rundownText,
                  hint: s.rundownTextHint, readOnly: _busy, onEscape: requestClose)),
                if (!narrow || body.isNotEmpty) ...[
                  const SizedBox(width: MpSpace.s2, height: MpSpace.s2),
                  Expanded(child: preview()),
                ],
              ],
            );
          },
        ))),
        if (!blocked && _problem != null)
          Padding(padding: const EdgeInsets.all(MpSpace.s2), child: Semantics(liveRegion: true, child: Text(_problem!, style: t.caption))),
        Padding(padding: const EdgeInsets.all(MpSpace.s2), child: Align(
          alignment: Alignment.centerRight,
          child: ValueListenableBuilder<TextEditingValue>(valueListenable: _controller, builder: (_, value, _) => MpButton(
            tooltip: s.pasteAddTip(widget.segment),
            label: s.editAddToSegment(widget.segment), icon: MpIcons.plus, large: true, kind: ButtonKind.primary, busy: _busy,
            wrapLabel: narrow, maxLabelLines: 2, expand: narrow, strong: narrow,
            onPressed: _busy || blocked || value.text.trim().isEmpty ? null : _add,
          )),
        )),
      ]),
    ));
  }
}

/// Uses the current lyrics and output styles to prepare a draft before saving or adding it.
class PastePane extends StatefulWidget {
  const PastePane({super.key, required this.setup, this.media, required this.onClose, required this.onSaved, this.segment,
    this.add, this.initialText = '', this.initialName = '', this.onText, this.backInTitle = false, this.liveDraftKey,
    this.canSave, this.upcoming, this.onPreviewSaved});
  final OutputCue? upcoming;
  final DraftPreviewSaved? onPreviewSaved;
  final String? liveDraftKey;
  final bool Function()? canSave;
  final bool backInTitle;
  final SetupController setup;
  final SegmentMedia? media;
  ShowController get show => setup.show;
  final VoidCallback onClose;
  final ValueChanged<String> onSaved;
  final String? segment;
  final Future<void> Function(Presentation, List<String>, String)? add;
  final String initialText, initialName;
  final ValueChanged<String>? onText;

  @override
  State<PastePane> createState() => PastePaneState();
}

class PastePaneState extends State<PastePane> {
  bool _closing = false;
  bool _showPages = false;
  String get _draftKey => widget.liveDraftKey ?? 'compose';

  Future<void> requestClose() async {
    if (_saving.value || _closing) return;
    _closing = true;
    try {
      if (_name.text.trim().isNotEmpty && _name.text != widget.initialName || _text.text.trim().isNotEmpty) {
        final s = S.of(context);
        final resume = _nameFocus.hasFocus ? _nameFocus : _textFocus;
        final discard = await confirm(Overlay.of(context), title: s.editDiscardTitle,
          body: s.editDiscardBody, keep: s.editKeepEditing, act: s.setDiscard, destructive: true);
        if (!mounted || _saving.value) return;
        if (!discard) {
          if (resume.context != null) resume.requestFocus();
          return;
        }
      }
      widget.onClose();
    } finally {
      _closing = false;
    }
  }

  late final _text = LyricsField()..text = plainLyrics(widget.initialText);
  late final _name = TextEditingController(text: widget.initialName);
  final _textFocus = FocusNode(debugLabel: 'lyrics to paste');
  final _nameFocus = FocusNode(debugLabel: 'song name');
  final _previewScreen = ValueNotifier<String?>(null);
  final _library = ValueNotifier<String>('Song');
  final _lines = ValueNotifier<int>(0);
  final _proposal = ValueNotifier<SongProposal?>(null);
  final _preparing = ValueNotifier<bool>(false);
  final _saving = ValueNotifier<bool>(false);
  final _error = ValueNotifier<String?>(null);
  var _settings = false;
  String? _stored;
  var _asked = 0;
  bool _firstPrepared = false;
  SongCue? _suggestion;
  String? _autoName;
  LyricScope? _scope;
  bool _canceled = false;
  SongProposal? _draftFit;
  late final _itemId = switch (widget.show.recovery?.read(_draftKey)?['item']) {
    String id when id.isNotEmpty => id,
    _ => newId(),
  };
  late final Listenable _inputs = Listenable.merge([_text, _name, _library, _lines]);
  String? _last;
  VoidCallback? _stopWatchingPaste;
  String? _beforePaste;
  late final Listenable _draftChanges = Listenable.merge([_inputs, _proposal, _cursor]);

  void _remember() {
    if (_writing || !mounted) return;
    final cursor = _cursor.value;
    widget.show.recovery?.set(_draftKey, {
      'text': draftField(_text), 'name': draftField(_name), 'scroll': _text.scrollOffset,
      'library': _library.value, 'lines': _lines.value, 'item': _itemId,
      'auto': _autoName, 'source': _original, 'proposal': _proposal.value,
      if (cursor != null) 'cursor': [cursor.group, cursor.occurrence, cursor.slide],
    });
  }

  void _restore(DraftData data) {
    final input = readDraftField(data['text']);
    if (input == null) return;
    _name.value = readDraftField(data['name']) ?? _name.value;
    _text.value = input;
    _text.scrollOffset = draftOffset(data['scroll']);
    if (data['auto'] case String name) _autoName = name;
    if (data['library'] case String library when isSongLibrary(library)) _library.value = library;
    if (data['lines'] case int n) _lines.value = n.clamp(0, 4);
    final proposal = readDraftMessage(data['proposal'], SongProposal.fromBuffer);
    if (proposal != null && proposal.hasPresentation() && isSongLibrary(proposal.presentation.library) &&
        lyricsOf(proposal.presentation) == input.text) {
      if (data['source'] case String source) _original = source;
      _proposal.value = proposal;
      _preparedFor = _settingsKey;
      _firstPrepared = true;
      _formatted = input.text;
      _text.mark(_text.headers(parseLyrics(input.text)).toList());
      if (data['cursor'] case [String group, int occurrence, String slide]) {
        _cursor.value = (group: group, occurrence: occurrence, slide: slide);
      }
    }
    _last = _inputKey;
  }

  @override
  void initState() {
    super.initState();
    final recovery = widget.show.recovery;
    if (recovery != null) {
      final old = recovery.read(_draftKey);
      if (old != null) _restore(old);
      _text.scrolled = _remember;
      _draftChanges.addListener(_remember);
    }
    _inputs.addListener(_changed);
    _stopWatchingPaste = observeLyricsPaste(() {
      if (!_textFocus.hasFocus || _firstPrepared || _saving.value) return;
      final before = _text.value;
      if (before.text.trim().isNotEmpty &&
          !(before.selection.start == 0 && before.selection.end == before.text.length)) {
        return;
      }
      _beforePaste = before.text;
      // If the browser cancels the paste, the next keystroke is ordinary typing.
      Timer.run(() => _beforePaste = null);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _textFocus.requestFocus();
      if (widget.initialText.isNotEmpty) _changed();
    });
  }

  @override
  void dispose() {
    _stopWatchingPaste?.call();
    if (widget.show.recovery != null) _draftChanges.removeListener(_remember);
    _inputs.removeListener(_changed);
    for (final n in [_text, _name]) {
      n.dispose();
    }
    _textFocus.dispose();
    _nameFocus.dispose();
    _previewScreen.dispose();
    _library.dispose();
    _lines.dispose();
    _proposal.dispose();
    _cursor.dispose();
    _preparing.dispose();
    _saving.dispose();
    _error.dispose();
    super.dispose();
  }

  // Once the first review finishes, the text, song order and slides edit
  // the same draft. Do not parse a second copy when the operator fixes a word.
  bool _writing = false;
  String? _original;
  String? _formatted;
  String? _preparedFor;
  final _cursor = ValueNotifier<({String group, int occurrence, String slide})?>(null);

  String get _settingsKey => '${_library.value}\u0000${_lines.value}';
  String get _inputKey => '${_text.text}\u0000${_name.text}\u0000$_settingsKey';

  void _loadDraft(SongProposal next, {bool first = false}) {
    final p = next.presentation;
    final text = lyricsOf(p);
    final position = _text.selection.baseOffset;
    _writing = true;
    try {
      if (first) {
        _original = _text.text;
        _preparedFor = _settingsKey;
        if (_name.text.trim().isEmpty || _name.text == _autoName) {
          _autoName = p.name;
          _name.text = p.name;
        }
        _cursor.value = null;
      }
      _formatted = text;
      if (text != _text.text) {
        _text.value = TextEditingValue(text: text,
          selection: TextSelection.collapsed(offset: first ? 0 : position.clamp(0, text.length)));
        widget.onText?.call(text);
      }
      _text.mark(_text.headers(parseLyrics(text)).toList());
      _last = _inputKey;
      _proposal.value = next;
    } finally {
      _writing = false;
    }
    _remember();
    _followCaret();
    if (first) _text.reveal?.call();
  }

  void _followCaret() {
    final pr = _proposal.value;
    if (pr == null || !pr.hasPresentation() || _text.text != _formatted) return;
    final p = pr.presentation;
    final sections = parseLyrics(_text.text);
    final offset = _text.selection.baseOffset;
    final index = sections.lastIndexWhere((s) => s.at <= offset);
    if (index < 0) return;
    final group = shownGroups(p).elementAtOrNull(index);
    if (group == null) return;
    final i = sections[index].slides.lastIndexWhere((part) => part.start <= offset);
    final slide = textSlides(group).elementAtOrNull(i < 0 ? 0 : i);
    if (slide == null) return;
    final order = groupsInOrder(p, null, pr.itemGroupOrder);
    final hint = _cursor.value?.occurrence;
    final occurrence = hint != null && hint >= 0 && order.elementAtOrNull(hint)?.id == group.id
        ? hint : order.indexWhere((g) => g.id == group.id);
    _cursor.value = (group: group.id, occurrence: occurrence, slide: slide.id);
  }

  void _jump(String id, int occurrence, [String? slideId]) {
    if (_showPages) setState(() => _showPages = false);
    final proposal = _proposal.value;
    if (proposal == null || !proposal.hasPresentation() || _text.text != _formatted) return;
    final groups = shownGroups(proposal.presentation);
    final index = groups.indexWhere((g) => g.id == id);
    if (index < 0) return;
    final slides = textSlides(groups[index]);
    final part = slideId == null ? 0 : slides.indexWhere((s) => s.id == slideId);
    if (part < 0 || part >= slides.length) return;
    final word = parseLyrics(_text.text).elementAtOrNull(index)?.slides.elementAtOrNull(part);
    if (word == null) return;
    _cursor.value = (group: id, occurrence: occurrence, slide: slides[part].id);
    _text.selection = TextSelection.collapsed(offset: word.start);
    _text.reveal?.call();
  }

  bool _updateDraft(SongProposal ready) {
    final p = ready.presentation;
    if (widget.show.lib.value.presentations.containsKey(p.id) || _stored == p.id || _preparedFor != _settingsKey) {
      return false;
    }
    final next = ready.deepCopy();
    if (_text.text != _formatted) {
      final sections = parseLyrics(_text.text);
      if (sections.isEmpty || sections.first.name == null || sections.every((s) => s.slides.isEmpty)) return false;
      final changed = rebuild(p, sections);
      if (next.itemGroupOrder.isNotEmpty) {
        final existing = p.groups.map((g) => g.id).toSet();
        final ids = changed.groups.map((g) => g.id).toSet();
        next.itemGroupOrder..retainWhere(ids.contains)..addAll(ids.difference(existing));
      }
      next
        ..presentation = changed
        ..clearReview()
        ..fitIssues.clear();
      _formatted = _text.text;
      _text.mark(_text.headers(sections).toList());
    }
    final fallback = next.presentation.groups.expand(textSlides).firstOrNull;
    next.presentation.name = _name.text.trim().isNotEmpty ? _name.text.trim()
        : fallback == null ? p.name : fallback.elements[textBox(fallback)].text.text.split('\n').first;
    _proposal.value = next;
    _followCaret();
    return true;
  }

  void _restoreOriginal() {
    final raw = _original;
    if (raw == null || _saving.value || _preparing.value) return;
    _proposal.value = null;
    _formatted = null;
    _text.mark(const []);
    _text.value = TextEditingValue(text: raw, selection: const TextSelection.collapsed(offset: 0));
    setState(() => _settings = false);
    _textFocus.requestFocus();
    _text.reveal?.call();
  }

  void _changed() {
    if (_writing) return;
    final key = _inputKey;
    if (key == _last) {
      _followCaret();
      return;
    }
    _last = key;
    if (_beforePaste != null && _beforePaste != _text.text) {
      _beforePaste = null;
      final pasted = _text.text;
      scheduleMicrotask(() {
        if (mounted && !_firstPrepared && pasted == _text.text) _reanalyze();
      });
    }
    if (_formatted != null && _text.text != _formatted) _original = null;
    if (_name.text != _autoName) _autoName = null;
    widget.onText?.call(_text.text);
    _asked++;
    _error.value = null;
    _draftFit = null;
    _scope = null;
    _canceled = false;
    _preparing.value = false;
    final ready = _proposal.value;
    if (ready != null && ready.hasPresentation() && _updateDraft(ready)) return;
    if (_formatted != null) {
      _formatted = null;
      _cursor.value = null;
      _text.mark(const []);
    }
    _proposal.value = null;
    if (_text.text.trim().isEmpty) _firstPrepared = false;
  }

  // The local planner needs only the words. Run it alongside reference
  // checks without creating a draft that could be saved or sent to Live.
  Future<void> _suggestMotion(int ask) async {
    final core = widget.show.core;
    if (core.protocolMinor < 81 || !const {'Song', 'SING'}.contains(_library.value)) return;
    final plan = SongPlanRequest(pages: [
      for (final section in parseLyrics(_text.text))
        for (final slide in section.slides) SongPage(section: section.name, text: slide.text),
    ]);
    if (plan.pages.isEmpty) return;
    try {
      final result = await core.request(Request(renderOutput: RenderOutput(
        title: _name.text.trim(), slide: Slide(), plan: plan,
      )));
      if (!mounted || ask != _asked || !_preparing.value) return;
      final first = result.outputPicture.cues.where((c) => c.energy > 0 && c.hasMotion()).firstOrNull;
      if (first != null) setState(() => _suggestion = first);
    } on Exception {
      // The ordinary lyric review and its error handling remain independent.
    }
  }

  Future<void> _propose(int ask) async {
    final references = widget.show.core.protocolMinor >= 14;
    try {
      final r = await widget.show.core.request(
        Request(
          proposeSong: ProposeSong(
            text: _text.text,
            name: _name.text == _autoName ? '' : _name.text,
            library: _library.value,
            linesPerSlide: _lines.value,
            autoReflow: _lines.value == 0,
            reportSectionIssues: true,
            reuseWithItemOrder: widget.add != null,
            checkReferences: references,
            reviewOnly: _firstPrepared,
          ),
        ),
        timeout: references ? const Duration(seconds: 41) : const Duration(seconds: 5),
      );
      if (ask == _asked && mounted) {
        final song = r.songProposal;
        // Without internet the booth still prepares the song and marks it as not checked.
        if (song.review.status == LyricReferenceStatus.LYRIC_REFERENCE_STATUS_UNAVAILABLE &&
            !song.presentation.lyricsUnchecked) {
          _error.value = S.of(context).lyricReferenceUnavailable;
          return;
        }
        if (song.hasPresentation()) {
          _firstPrepared = true;
          _loadDraft(song, first: true);
        } else {
          _proposal.value = song;
        }
        _error.value = null;
      }
    } on CoreError catch (e) {
      if (ask == _asked && mounted) _error.value = lyricConnectionMessage(S.of(context), e.message) ?? e.message;
    } finally {
      if (ask == _asked && mounted) {
        _preparing.value = false;
      }
    }
  }

  void _reanalyze() {
    if (_preparing.value || _saving.value || _text.text.trim().isEmpty || widget.canSave?.call() == false) return;
    _scope = null;
    _canceled = false;
    _error.value = null;
    _suggestion = null;
    _preparing.value = true;
    final ask = ++_asked;
    if (!_firstPrepared) unawaited(_suggestMotion(ask));
    unawaited(_propose(ask));
  }

  void _cancelReview() {
    if (!_preparing.value || _saving.value) return;
    _asked++;
    _canceled = true;
    _preparing.value = false;
  }

  Widget _draftOrder(SongProposal proposal, {VoidCallback? close}) {
    final p = proposal.presentation;
    final s = S.of(context);
    final forCard = widget.add != null;
    final fixed = !forCard && (_stored == p.id || widget.show.lib.value.presentations.containsKey(p.id));
    return SongOrderList(
      key: ValueKey(p.id),
      song: p,
      item: forCard ? PresentationItem(groupOrder: proposal.itemGroupOrder) : null,
      scope: forCard ? s.lyricReviewDraft : s.editArrangement,
      onClose: close,
      selectedGroup: _cursor.value?.group,
      section: _cursor.value?.occurrence,
      onJump: _jump,
      save: _saving.value || _preparing.value || fixed ? null : (choice) async {
        if (proposal != _proposal.value || _saving.value || _preparing.value) return;
        final next = proposal.deepCopy();
        if (forCard) {
          final order = choice.hasArrangement()
              ? groupsInOrder(p, choice.arrangement).map((g) => g.id)
              : choice.groupOrder;
          next.itemGroupOrder..clear()..addAll(order);
        } else if (choice.groupOrder.isNotEmpty) {
          setSongOrder(next.presentation, choice.groupOrder);
        } else if (choice.hasArrangement()) {
          next.presentation.selectedArrangement = choice.arrangement;
        } else {
          next.presentation.clearSelectedArrangement();
        }
        _proposal.value = next;
        _followCaret();
      },
    );
  }

  Widget _compactOrder() => CompactSongOrder(builder: (close) =>
    Watch([_proposal, _saving, _preparing, _cursor], (context) {
      final p = _proposal.value;
      return p?.hasPresentation() == true ? _draftOrder(p!, close: close) : const SizedBox.shrink();
    }),
  );

  Future<void> _reviewDraft(LyricScope scope) async {
    final proposal = _proposal.value;
    if (proposal == null || !proposal.hasPresentation() || _preparing.value || widget.canSave?.call() == false) return;
    if (widget.show.lib.value.presentations.containsKey(proposal.presentation.id)) return;
    final ask = ++_asked;
    _scope = scope;
    _canceled = false;
    _preparing.value = true;
    _error.value = null;
    final core = widget.show.core;
    try {
      final text = scope.wording ? core.request(Request(checkLyrics: CheckLyrics(
        draft: proposal.presentation, skipSections: scope != LyricScope.all,
      )), timeout: const Duration(seconds: 33)) : Future<Response?>.value();
      final slides = scope.screens ? core.request(Request(fitSavedLyrics: FitSavedLyrics(draft: proposal.presentation)),
          timeout: const Duration(seconds: 33))
          : Future<Response?>.value();
      final [reviewed, fitted] = await Future.wait([text, slides]);
      if (!mounted || ask != _asked) return;
      if (reviewed?.lyricReview.status == LyricReferenceStatus.LYRIC_REFERENCE_STATUS_UNAVAILABLE) {
        _error.value = S.of(context).lyricReferenceUnavailable;
        return;
      }
      final next = proposal.deepCopy();
      if (reviewed != null) {
        final review = next.hasReview() ? next.review : LyricReview();
        next.presentation.clearLyricsUnchecked();
        review.status = reviewed.lyricReview.status;
        review.suggestions..clear()..addAll(reviewed.lyricReview.suggestions);
        if (scope == LyricScope.all) review.sectionRenames..clear()..addAll(reviewed.lyricReview.sectionRenames);
        next.review = review;
      }
      if (scope.screens) _draftFit = fitted?.songProposal;
      _proposal.value = next;
    } on CoreError catch (e) {
      if (mounted && ask == _asked) _error.value = lyricConnectionMessage(S.of(context), e.message) ?? e.message;
    } finally {
      if (mounted && ask == _asked) {
        _preparing.value = false;
      }
    }
  }

  void _decideSection(LyricSectionRename item, bool apply) {
    if (_preparing.value) return;
    final next = _proposal.value?.deepCopy();
    if (next == null) return;
    if (apply) {
      final group = next.presentation.groups.where((g) => g.id == item.groupId && g.name == item.before).firstOrNull;
      if (group == null) return;
      group.name = item.after;
    }
    next.review.sectionRenames.remove(item);
    _loadDraft(next);
  }

  void _revealChange(Object change) {
    final proposal = _proposal.value;
    if (proposal == null) return;
    final p = proposal.presentation;
    final order = groupsInOrder(p, null, proposal.itemGroupOrder);
    for (final group in p.groups) {
      final slide = switch (change) {
        Correction c => c.slideId,
        LyricSplit split => split.slideId,
        LyricSectionRename rename when rename.groupId == group.id => group.slides.firstOrNull?.id,
        _ => null,
      };
      if (slide != null && group.slides.any((s) => s.id == slide)) {
        _jump(group.id, order.indexWhere((g) => g.id == group.id), slide);
        return;
      }
    }
  }

  void _resolve(Object change, bool apply) {
    switch (change) {
      case Correction c: _decide(c, apply);
      case LyricSectionRename r: _decideSection(r, apply);
      case LyricSplit split: _decideBreak(split, apply);
    }
  }

  void _decideBreak(LyricSplit split, bool apply) {
    if (_preparing.value) return;
    final fit = _draftFit?.deepCopy();
    final next = _proposal.value?.deepCopy();
    if (fit == null || next == null) return;
    if (apply) {
      final parts = splitPreview(split, fit);
      if (parts.length <= 1) return;
      for (final group in next.presentation.groups) {
        final index = group.slides.indexWhere((slide) => slide.id == split.slideId);
        if (index < 0) continue;
        group.slides.replaceRange(index, index + 1, parts);
        if (next.hasReview()) next.review.suggestions.removeWhere((item) => item.slideId == split.slideId);
        break;
      }
    }
    fit.splits.remove(split);
    _draftFit = fit;
    _loadDraft(next);
  }

  void _decide(Correction item, bool apply) {
    if (_preparing.value) return;
    final next = _proposal.value?.deepCopy();
    if (next == null) return;
    final candidates = next.review.suggestions;
    candidates.remove(item);
    if (apply) {
      final slide = next.presentation.groups.expand((g) => g.slides).where((sl) => sl.id == item.slideId).firstOrNull;
      if (slide == null || item.element >= slide.elements.length) return;
      final box = slide.elements[item.element].text;
      final bytes = utf8.encode(box.text);
      final before = utf8.encode(item.before);
      final end = item.at + before.length;
      if (end > bytes.length || utf8.decode(bytes.sublist(item.at, end), allowMalformed: true) != item.before) return;
      final after = utf8.encode(item.after);
      box.text = utf8.decode([...bytes.take(item.at), ...after, ...bytes.skip(end)]);
      _draftFit?.splits.removeWhere((split) => split.slideId == item.slideId);
      for (final other in candidates.where((c) => c.slideId == item.slideId && c.element == item.element && c.at >= end)) {
        other.at += after.length - before.length;
      }
    }
    _loadDraft(next);
  }

  // The slide ID alone does not distinguish a repeated chorus.
  ({List<int> parts, int index}) _position(List<SlideRef> tiles) {
    final cursor = _cursor.value;
    var occurrence = -1;
    final parts = [
      for (final tile in tiles)
        if (tile.group.slides.first.id == tile.slide.id) ++occurrence else occurrence,
    ];
    final index = tiles.indexWhere((tile) => tile.slide.id == cursor?.slide && parts[tile.index] == cursor?.occurrence);
    return (parts: parts, index: index);
  }

  Future<void> _save() async {
    final proposal = _proposal.value;
    if (proposal == null || !proposal.hasPresentation() || _saving.value || _preparing.value ||
        widget.canSave?.call() == false) {
      return;
    }
    final p = proposal.presentation;
    _saving.value = true;
    _error.value = null;
    final show = widget.show;
    final add = widget.add;
    final saved = widget.onSaved;
    try {
      if (_stored != p.id && !show.lib.value.presentations.containsKey(p.id)) {
        await _storeNew(show, p);
        _stored = p.id;
      }
      if (add != null) {
        await add(p, proposal.itemGroupOrder, _itemId);
        if (mounted && widget.onPreviewSaved != null) {
          final screen = _previewScreen.value ?? programScreen(show.lib.value)?.id;
          final index = _position(slidesInOrder(p, null, proposal.itemGroupOrder)).index;
          if (screen != null) widget.onPreviewSaved!(_itemId, screen, index < 0 ? 0 : index);
        }
      }
      if (!mounted && add == null) return;
      show.say(StatusNote(add == null ? Note.songSaved : Note.planAdded, arg: p.name));
      saved(p.id);
    } on CoreError catch (e) {
      if (mounted) _error.value = _saveProblem(S.of(context), e);
    } finally {
      if (mounted) _saving.value = false;
    }
  }

  void _advance() {
    if (_saving.value || _preparing.value) return;
    if (_proposal.value?.hasPresentation() == true) {
      unawaited(_save());
    } else {
      _reanalyze();
    }
  }

  void _useRepeat(SongSectionIssue issue, SongSectionChoice option) {
    final lines = _text.text.split('\n');
    if (issue.line < 1 || issue.line > lines.length) return;
    lines[issue.line - 1] = issue.times > 1 ? '${option.reference} ${issue.times}x' : option.reference;
    _text.text = lines.join('\n');
    _reanalyze();
  }

  void _selectLine(int number) {
    final lines = _text.text.split('\n');
    if (number < 1 || number > lines.length) return;
    final start = lines.take(number - 1).fold(0, (offset, line) => offset + line.length + 1);
    _textFocus.requestFocus();
    _text.selection = TextSelection(baseOffset: start, extentOffset: start + lines[number - 1].trimRight().length);
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    String libraryName(String id) => id == 'Song' ? s.librarySongs : id;
    final libraries = {
      'Song',
      _library.value,
      ...widget.show.lib.value.presentations.values.map((p) => p.library).where(isSongLibrary),
    }.toList();
    Widget divider() => Container(width: 1, color: t.c.stroke);
    final narrow = widget.liveDraftKey != null;
    final blocked = widget.canSave?.call() == false;
    final compact = narrow || LayoutClass.current(context).width == WidthClass.compact;
    final source = Watch([_text, _library, _lines, _proposal, _saving, _error, _preparing], (context) {
      final pr = _proposal.value;
      final corrections = pr?.corrections ?? const <Correction>[];
      final ready = pr != null && pr.hasPresentation();
      final alreadySaved = ready && widget.show.lib.value.presentations.containsKey(pr.presentation.id);
      final issue = pr != null && pr.hasSectionIssue() ? pr.sectionIssue : null;
      final status = !ready ? null
          : pr.presentation.lyricsUnchecked ? s.lyricUncheckedSave
          : pr.hasReview() ? lyricReferenceMessage(s, pr.review.status) : null;
      final changes = <Object>[
        if (ready) ...pr.review.suggestions,
        if (ready) ...pr.review.sectionRenames,
        ...?_draftFit?.splits,
      ];
      final details = ready ? [
        s.lyricDraftReady(pr.presentation.groups.length),
        s.slides(slidesInOrder(pr.presentation, null, pr.itemGroupOrder).length),
      ].join(' · ') : null;
      final action = widget.segment != null ? s.editAddToSegment(widget.segment!)
          : alreadySaved ? s.editLyricsAction : s.editSave(libraryName(_library.value));
      final title = MpTextField(
        controller: _name, focusNode: _nameFocus, name: narrow ? s.liveAddTitle : s.editName,
        hint: narrow ? s.liveAddTitle : s.editNameHint, large: narrow,
        onEscape: narrow ? null : requestClose,
        onSubmitted: (_) => _textFocus.requestFocus(),
      );
      final controls = <Widget>[
          PaneHead(s.editNewSong, meta: widget.segment,
            trailing: !narrow ? null : Row(mainAxisSize: MainAxisSize.min, children: [
              if (ready)
                MpButton(icon: MpIcons.eye, tooltip: s.pastePagesTip, kind: ButtonKind.ghost, large: true,
                  onPressed: () => setState(() => _showPages = true)),
              MpButton(icon: MpIcons.x, tooltip: s.pasteCancelTip, large: true, kind: ButtonKind.ghost,
                onPressed: _saving.value ? null : requestClose),
            ])),
          Padding(
            padding: const EdgeInsets.fromLTRB(MpSpace.s3, 0, MpSpace.s3, MpSpace.s1),
            child: CallbackShortcuts(
              bindings: {const SingleActivator(LogicalKeyboardKey.tab): _textFocus.requestFocus},
              child: narrow ? MpTooltip(message: s.editNameHint, child: title) : title,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(MpSpace.s3, MpSpace.s1, MpSpace.s3, MpSpace.s1),
            child: _preparing.value || _saving.value
              ? LyricProgress(
                  activity: _saving.value ? s.lyricReviewSaveBusy : _scope?.activity(s) ?? s.editReflowPreparing,
                  detail: !ready && !_saving.value && _suggestion != null ? songMotionSuggestion(s, _suggestion!) : null,
                  cancel: _saving.value ? null : _cancelReview,
                )
              : Wrap(
                  spacing: MpSpace.s2, runSpacing: MpSpace.s1,
                  alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      if (!ready)
                        Flexible(child: MpButton(label: s.lyricCheck, tooltip: s.refineTip, icon: MpIcons.sparkle,
                          kind: ButtonKind.primary, strong: true, large: narrow,
                          onPressed: blocked || _text.text.trim().isEmpty ? null : _reanalyze))
                      else if (!blocked && widget.show.core.protocolMinor >= 14 && !alreadySaved)
                        Flexible(child: RefineButton(choose: _reviewDraft)),
                      const SizedBox(width: MpSpace.s1),
                      MpButton(icon: MpIcons.gear, tooltip: s.pasteSettingsTip, large: narrow,
                        kind: ButtonKind.quiet, selected: _settings, onPressed: () => setState(() => _settings = !_settings)),
                    ]),
                    if (compact && ready) _compactOrder(),
                    if (_canceled)
                      Semantics(liveRegion: true, child: Text(s.lyricReviewCanceled, style: t.caption))
                    else if (!ready && issue == null && _text.text.trim().isNotEmpty && _error.value == null)
                      Text(s.lyricDraftGuide, style: t.caption.copyWith(color: t.c.text3))
                    else if (ready && _error.value == null)
                      Semantics(liveRegion: true, child: Column(
                        mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(mainAxisSize: MainAxisSize.min, children: [
                            MpIcon(changes.isEmpty ? MpIcons.check : MpIcons.sparkle, size: 15, color: t.c.accent),
                            const SizedBox(width: MpSpace.s1),
                            Flexible(child: Text(alreadySaved ? s.lyricDraftExisting :
                              changes.isNotEmpty ? s.lyricReviewActions(changes.length) : details!, style: t.label)),
                          ]),
                          if (status != null)
                            Padding(padding: const EdgeInsets.only(top: 2),
                              child: Text(status, style: t.caption.copyWith(color: t.c.text3))),
                        ],
                      )),
                  ],
                ),
          ),
          MpReveal(visible: _settings && !_preparing.value && !_saving.value, child: Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(MpSpace.s3, MpSpace.s1, MpSpace.s3, MpSpace.s1),
            padding: const EdgeInsets.all(MpSpace.s2),
            decoration: BoxDecoration(color: t.c.bgRaised, borderRadius: BorderRadius.circular(MpRadius.card)),
            child: Wrap(spacing: MpSpace.s3, runSpacing: MpSpace.s2, crossAxisAlignment: WrapCrossAlignment.center, children: [
              if (widget.segment == null && libraries.length > 1)
                SizedBox(width: t.height(150), child: ChoiceMenu<String>(
                  label: s.planLibrary, selected: _library.value,
                  values: [for (final l in libraries) (l, libraryName(l))],
                  onSelect: (id) => _library.value = id,
                )),
              Wrap(spacing: MpSpace.s2, runSpacing: MpSpace.s1, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text(s.editLinesPerSlide, style: t.label),
                Wrap(spacing: MpSpace.s1, runSpacing: MpSpace.s1, children: [
                  for (final (n, label) in [(0, s.editReflowAuto), (1, '1'), (2, '2'), (3, '3'), (4, '4')])
                    MpButton(tooltip: s.pasteLinesTip(n == 0 ? label : '${s.editLinesPerSlide} $n'), label: label, kind: ButtonKind.quiet, selected: _lines.value == n,
                      semanticLabel: n == 0 ? label : '${s.editLinesPerSlide} $n', onPressed: () => _lines.value = n),
                ]),
              ]),
              if (ready && _original != null && _original != _text.text)
                MpButton(tooltip: s.pasteRestoreTip, label: s.lyricDraftOriginal, icon: MpIcons.reset, destructive: true, kind: ButtonKind.ghost, onPressed: _restoreOriginal),
            ]),
          )),
          if (ready && changes.isNotEmpty && !_preparing.value && _error.value == null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3, vertical: MpSpace.s0),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .24),
                child: SingleChildScrollView(child: LyricDecisions(
                  song: pr.presentation, changes: changes, fit: _draftFit, busy: _saving.value, focus: _revealChange, decide: _resolve,
                  close: () {
                    final next = pr.deepCopy();
                    next.review.suggestions.clear();
                    next.review.sectionRenames.clear();
                    _draftFit = null;
                    _proposal.value = next;
                  },
                )),
              ),
            ),
      ];
      final notes = <Widget>[
          if (issue != null)
            Padding(
              padding: const EdgeInsets.all(MpSpace.s2),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  MpIcon(MpIcons.warn, color: t.c.warn),
                  const SizedBox(width: MpSpace.s1),
                  Expanded(child: Text(
                    issue.tooManyRepeats ? s.editSectionTooManyRepeats(issue.line)
                      : issue.choices.isNotEmpty ? s.editSectionChoose(issue.heading)
                      : issue.ambiguous ? s.editSectionAmbiguous(issue.line, issue.heading)
                      : s.editSectionMissing(issue.line, issue.heading),
                    style: t.body,
                  )),
                ]),
                const SizedBox(height: MpSpace.s1),
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.20),
                  child: ListView(shrinkWrap: true, children: [
                    for (final option in issue.choices) Padding(
                      padding: const EdgeInsets.only(bottom: MpSpace.s0),
                      child: MpTooltip(message: option.firstLine, child: Pressable(
                        onPressed: () => _useRepeat(issue, option),
                        semanticLabel: '${option.reference}. ${option.firstLine}',
                        builder: (context, state) => FocusRing(show: state.focused, child: Container(
                          padding: const EdgeInsets.all(MpSpace.s1),
                          decoration: BoxDecoration(
                            color: state.pressed ? t.c.bgControlPress : state.hovered ? t.c.bgControlHover : t.c.bgRaised,
                            border: Border.all(color: t.c.stroke), borderRadius: BorderRadius.circular(MpRadius.control),
                          ),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(option.reference, style: t.bodyStrong),
                            Text(option.firstLine, style: t.caption, maxLines: 2, overflow: TextOverflow.ellipsis),
                          ]),
                        )),
                      )),
                    ),
                    if (issue.choices.isEmpty) Align(alignment: Alignment.centerLeft, child: MpButton(
                      tooltip: s.pasteGoLineTip(issue.line),
                      label: s.editGoToLyricLine(issue.line), onPressed: () => _selectLine(issue.line),
                    )),
                  ]),
                ),
              ]),
            ),
          if (_settings && corrections.isNotEmpty)
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.16),
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3),
                children: [
                  SectionLabel(s.editCorrections(corrections.length)),
                  for (final c in corrections)
                    Padding(
                      padding: const EdgeInsets.only(bottom: MpSpace.s0),
                      child: Text(s.editChange(c.before, c.after), style: t.caption.copyWith(color: t.c.text1)),
                    ),
                ],
              ),
            ),
          if (!blocked && _error.value != null)
            Padding(
              padding: const EdgeInsets.all(MpSpace.s2),
              child: Row(children: [
                MpIcon(MpIcons.err, color: t.c.err),
                const SizedBox(width: MpSpace.s1),
                Expanded(child: Semantics(liveRegion: true, child: Text(_error.value!, style: t.body))),
              ]),
            ),
      ];
      return LayoutBuilder(builder: (context, bounds) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (narrow)
            ConstrainedBox(constraints: BoxConstraints(maxHeight: bounds.maxHeight * .60),
              child: SingleChildScrollView(child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch, children: [...controls, ...notes])))
          else ...controls,
          Expanded(child: CallbackShortcuts(
            bindings: {Keys.apply: _advance},
            child: LyricsEditor(controller: _text, focus: _textFocus, name: s.editLyrics, hint: s.editPasteHint,
              onEscape: narrow ? null : requestClose,
              readOnly: _saving.value, onWholePaste: () { if (!_firstPrepared) _reanalyze(); }),
          )),
          if (!narrow) ...notes,
          if (ready || !narrow && !widget.backInTitle)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3, vertical: MpSpace.s2),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: t.c.strokeSubtle))),
              child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                if (!narrow && !widget.backInTitle) ...[
                  MpButton(icon: MpIcons.x, tooltip: s.pasteCancelTip, large: true, onPressed: _saving.value ? null : requestClose),
                  const SizedBox(width: MpSpace.s1),
                ],
                if (ready)
                  Flexible(
                    child: MpButton(
                      tooltip: widget.segment != null ? s.pasteAddSongTip(widget.segment!) : alreadySaved ? s.pasteOpenSongTip : s.pasteSaveSongTip(libraryName(_library.value)),
                      label: action, icon: widget.segment == null ? MpIcons.check : MpIcons.plus,
                      large: true, strong: true, wrapLabel: true,
                      maxLabelLines: narrow ? 2 : null, expand: narrow,
                      busy: _saving.value, kind: ButtonKind.primary,
                      onPressed: blocked || _saving.value || _preparing.value ? null : _advance,
                    ),
                  ),
              ]),
            ),
        ],
      ));
    });

    final slides = Watch([_proposal, _preparing, _cursor, _previewScreen, widget.setup.looks, widget.show.lib], (context) {
      final proposal = _proposal.value;
      if (proposal == null || !proposal.hasPresentation()) return const SizedBox.shrink();
      final p = proposal.presentation;
      final fit = _draftFit;
      final tiles = slidesInOrder(p, null, proposal.itemGroupOrder);
      final (parts: parts, index: selected) = _position(tiles);
      final byId = {for (final g in p.groups) g.id: g.name};
      final lib = widget.show.lib.value;
      final screen = lib.screens.where((x) => x.id == _previewScreen.value).firstOrNull ?? programScreen(lib);
      final page = selected < 0 ? 0 : selected;
      final booth = widget.setup.core.protocolMinor >= 23 && screen != null && widget.setup.looks.value != null && tiles.isNotEmpty;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (booth)
            LyricPreviewHead(screens: lib.contentScreens, screen: screen, select: (id) => _previewScreen.value = id,
              order: tiles, page: page,
              onPage: (index) => _jump(tiles[index].group.id, parts[index], tiles[index].slide.id))
          else PaneHead(s.editSlides, meta: p.name),
          if (booth) Padding(padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3),
            child: ConstrainedBox(constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .28),
              child: _preview(widget.setup, widget.media, p, tiles, page, output: screen, upcoming: widget.upcoming))),
          if (proposal.fitIssues.isNotEmpty)
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.16),
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(MpSpace.s3, MpSpace.s1, MpSpace.s3, MpSpace.s1),
                children: [
                  for (final issue in proposal.fitIssues)
                    Text(s.editReflowIssue(byId[issue.groupId] ?? p.name, issue.screen.isEmpty ? s.editReflowSongBox : screenLabel(s, issue.screen)), style: t.caption.copyWith(color: t.c.warn)),
                ],
              ),
            ),
          Expanded(
            child: LayoutBuilder(builder: (context, box) => SlideGrid(
              tiles: tiles, compact: booth, selected: booth ? page : selected < 0 ? null : selected,
              onPressed: (index) => _jump(tiles[index].group.id, parts[index], tiles[index].slide.id),
              columns: (box.maxWidth / (235 * t.textScale)).floor().clamp(1, 3),
              pictureHeight: t.height(100),
            )),
          ),
          if (fit != null && fit.splits.isEmpty && fit.fitIssues.isEmpty)
            Padding(padding: const EdgeInsets.all(MpSpace.s2), child: Text(s.editFitSavedFits, style: t.caption)),
        ],
      );
    });

    return ColoredBox(
      color: t.c.bgPanel,
      child: Watch([_proposal], (context) {
        final ready = _proposal.value?.hasPresentation() == true;
        if (narrow) {
          if (!_showPages || !ready) return source;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(padding: const EdgeInsets.all(MpSpace.s1), child: MpButton(
              tooltip: s.pasteLyricsTip,
              icon: MpIcons.left, label: s.editLyrics, kind: ButtonKind.quiet, onPressed: () => setState(() => _showPages = false))),
            Expanded(child: slides),
          ]);
        }
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (ready && !compact) ...[
              SizedBox(
                width: editColumns(LayoutClass.current(context)).$1,
                child: Watch([_saving, _preparing, _cursor], (_) => _draftOrder(_proposal.value!)),
              ),
              divider(),
            ],
            Flexible(
              key: const ValueKey('song-source'),
              fit: ready ? FlexFit.tight : FlexFit.loose,
              child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 808), child: source),
            ),
            if (ready) ...[
              divider(),
              Expanded(child: slides),
            ],
          ],
        );
      }),
    );
  }
}

String? lyricReferenceMessage(S s, LyricReferenceStatus status) => switch (status) {
  LyricReferenceStatus.LYRIC_REFERENCE_STATUS_MATCHED => s.lyricReferenceMatched,
  LyricReferenceStatus.LYRIC_REFERENCE_STATUS_NO_MATCH => s.lyricReferenceNoMatch,
  LyricReferenceStatus.LYRIC_REFERENCE_STATUS_UNAVAILABLE => s.lyricReferenceUnavailable,
  _ => null,
};
