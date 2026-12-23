import 'dart:async';

import 'package:fixnum/fixnum.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../api/client.dart';
import '../api/pb/api.pb.dart' hide Align;
import '../design/dialog.dart' show confirm;
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../show/keys.dart';
import '../show/slide_tile.dart' show OnAirTag;
import '../state/show.dart';
import 'edit_screen.dart' show LyricsEditor;
import 'song_order.dart' show SongCard;
import 'lyrics.dart' show isSongLibrary, newId, textBox;

/// A slide in the song, not a position in Sunday's playing order. Every
/// occurrence of a repeated chorus points to the same slide.
typedef _Line = ({int group, int slide, int box});

_Line? _find(Presentation song, String id) {
  if (id.isEmpty || !isSongLibrary(song.library) || song.hasDeck()) return null;
  _Line? found;
  for (final (g, group) in song.groups.indexed) {
    for (final (i, slide) in group.slides.indexed) {
      if (slide.id != id) continue;
      final box = textBox(slide);
      if (box < 0 || found != null) return null;
      found = (group: g, slide: i, box: box);
    }
  }
  return found;
}

/// Reuse the lyric style and the look, never the previous cue's media,
/// timer, notes or automatic advance.
Slide _inserted(Slide anchor, int box, String id, String words) {
  final element = anchor.elements[box].deepCopy()..text.text = words;
  return Slide(
    id: id, enabled: true, size: anchor.size, background: anchor.background,
    elements: [element],
    actions: [for (final a in anchor.actions) if (a.hasAudienceLook() || a.hasStageLayout() || a.hasStageOnly()) a.deepCopy()],
    transition: anchor.hasTransition() ? anchor.transition.deepCopy() : null,
  );
}

class LiveLyricsPane extends StatefulWidget {
  const LiveLyricsPane({super.key, required this.show, required this.songId, required this.slideId,
    required this.insertAfter, required this.onClose, this.card, this.occurrence = 1});

  final SongCard? card;
  final int occurrence;

  final ShowController show;
  final String songId, slideId;
  final bool insertAfter;
  final VoidCallback onClose;

  @override
  LiveLyricsPaneState createState() => LiveLyricsPaneState();
}

class LiveLyricsPaneState extends State<LiveLyricsPane> {
  final _field = TextEditingController();
  final _focus = FocusNode(debugLabel: 'Live lyrics');
  late final _show = widget.show;
  late final _song = widget.songId;
  late String _id = widget.slideId;
  late bool _insert = widget.insertAfter;
  late final _inputs = Listenable.merge([_show.air, _show.docsVersion, _show.lib, _show.core.link]);
  Timer? _pause;
  Doc? _doc;
  _Line? _at;
  String? _session;
  String _saved = '', _last = '';
  bool _loading = true, _writing = false, _conflict = false, _failed = false;
  bool _held = false, _confirmed = false, _reading = false, _afterWrite = false;
  bool _storageFailure = false;
  bool _dialog = false, _composing = false;
  bool _writingForNextTake = false;
  List<MeaningChange>? _meaning;

  bool get _dirty => _field.text != _saved;
  bool get _blank => _field.text.trim().isEmpty;
  bool get _editable => _show.boothConnected && !_show.remoteReadOnly;
  String? get _currentSession => switch (_show.core) {
    CoreClient client => client.session,
    _ => null,
  };

  /// The booth shows the saved words, not the previous ones.
  bool get _onAir {
    final air = _show.air.value;
    return _live && air.revisedSlide == null && air.onAirRevision != null && air.onAirRevision! >= _doc!.revision;
  }

  bool get _live {
    final air = _show.air.value;
    final index = air.savedSlide;
    if (_insert || air.presentationId != _song || index == null || _doc == null) return false;
    final order = _doc!.orderFor(air.arrangement, air.groupOrder, air.slideRange);
    // A telemetry frame for a newer order can arrive before the document.
    return index >= order.length || order[index].slide.id == _id;
  }

  bool get _stale {
    final base = _doc;
    if (base == null) return false;
    final summary = _show.lib.value.presentations[_song];
    final cached = _show.cachedDoc(_song);
    return _session != _currentSession || summary == null || summary.revision > base.revision ||
        cached != null && cached.revision > base.revision;
  }

  @override
  void initState() {
    super.initState();
    _field.addListener(_typed);
    _inputs.addListener(_observe);
    _load();
  }

  @override
  void dispose() {
    _pause?.cancel();
    _inputs.removeListener(_observe);
    _field.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _load({bool fresh = false}) async {
    if (_reading) return;
    _reading = true;
    final session = _currentSession;
    final cached = fresh ? null : _show.cachedDoc(_song);
    Doc? doc = cached;
    if (doc == null) {
      try {
        final r = await _show.core.request(Request(getPresentation: GetPresentation(id: _song)));
        if (r.hasPresentation() && r.presentation.presentation.id == _song) {
          doc = Doc(r.presentation.presentation, r.presentation.revision);
        }
      } on CoreError {
        // Never clear a draft when the booth cannot return the latest version.
      }
    }
    if (!mounted) return;
    final at = doc == null ? null : _find(doc.presentation, _id);
    if (doc == null || at == null || doc.revision <= Int64.ZERO || session != _currentSession) {
      _reading = false;
      setState(() { _loading = false; _failed = true; });
      return;
    }
    _session = session;
    _doc = doc;
    _at = at;
    final slide = doc.presentation.groups[at.group].slides[at.slide];
    _saved = _last = _insert ? '' : slide.elements[at.box].text.text;
    _field.value = TextEditingValue(text: _saved, selection: TextSelection.collapsed(offset: _saved.length));
    _meaning = null;
    _loading = _reading = _held = _failed = _storageFailure = _confirmed = _composing = false;
    setState(() => _conflict = _stale);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _editable) _focus.requestFocus();
    });
  }

  void _observe() {
    if (!mounted || _reading || _doc == null) return;
    if (!_writing && _stale) _conflict = true;
    if (_dirty && _live) _held = true;
    if (!_editable && _dirty && !_writing) _failed = true;
    if (_held || !_editable || _conflict) _pause?.cancel();
    setState(() {});
  }

  void _typed() {
    if (_reading || _doc == null) return;
    final composing = !_field.value.composing.isCollapsed;
    if (_last == _field.text && _composing == composing) return;
    _last = _field.text;
    _composing = composing;
    _meaning = null;
    _storageFailure = false;
    _failed = !_editable && _dirty;
    _confirmed = false;
    _held = _dirty && (_held || _live);
    setState(() {});
    _schedule();
  }

  void _schedule() {
    _pause?.cancel();
    if (!_dirty || _blank || _composing || _insert || !_editable || _writing || _held || _conflict || _live) return;
    _pause = Timer(const Duration(milliseconds: 850), _save);
  }

  /// The shell routes Escape and workspace changes here. Closing never
  /// approves a change to Live, nor does it drop an in-flight edit.
  void requestClose() {
    if (!mounted || _dialog) return;
    if (_writing) {
      _afterWrite = true;
    } else if (!_dirty) {
      widget.onClose();
    } else if (!_insert && !_held && !_live && !_blank && !_composing && _editable &&
        !_conflict && !_stale && !_failed && _meaning == null) {
      _afterWrite = true;
      _save();
    } else {
      _discard(reload: false);
    }
  }

  Future<void> _discard({required bool reload}) async {
    if (_dialog || _writing || _reading) return;
    _pause?.cancel();
    if (_dirty) {
      _dialog = true;
      final s = S.of(context);
      final discard = await confirm(Overlay.of(context), title: s.editDiscardDraft,
        body: reload ? s.editDiscardEffect : s.editDiscardText, keep: s.editKeepEditing, act: s.setDiscard, destructive: true);
      _dialog = false;
      if (!mounted || !discard) return;
    }
    if (reload) {
      await _load(fresh: true);
    } else {
      widget.onClose();
    }
  }

  Future<void> _save({bool manual = false, bool applyLive = false, bool forNextTake = false}) async {
    _pause?.cancel();
    if (_writing || _reading || _dialog || !_dirty || _blank || _composing || !_editable || _conflict) return;
    if (_stale) {
      setState(() => _conflict = true);
      return;
    }
    if (_live && !applyLive && !forNextTake || !manual && (_held || _insert || _meaning != null)) {
      setState(() => _held = true);
      return;
    }
    final words = _field.text;
    final at = _at!;
    final base = _doc!;
    final updated = base.presentation.deepCopy();
    final group = updated.groups[at.group];
    final slide = group.slides[at.slide];
    final id = _insert ? newId() : _id;
    final PresentationOp op;
    if (_insert) {
      group.slides.insert(at.slide + 1, _inserted(slide, at.box, id, words));
      op = PresentationOp(replace: updated);
    } else {
      slide.elements[at.box].text.text = words;
      op = PresentationOp(setSlideText: SlideText(slideId: id, element: at.box, text: words));
    }
    setState(() { _writing = true; _writingForNextTake = forNextTake; _failed = _storageFailure = false; });
    try {
      final result = await _show.core.request(Request(editPresentation: EditPresentation(
        id: _song, baseRevision: base.revision, ops: [op], confirmMeaningChange: _meaning != null,
        protectLiveLyrics: forNextTake || !(manual && applyLive && _live),
        saveLyricsForNextTake: forNextTake ? true : null,
      )));
      if (!mounted) return;
      if (!result.hasDone() || result.done.revision <= base.revision || _session != _currentSession) {
        _conflict = true;
        return;
      }
      _doc = Doc(updated, result.done.revision);
      _id = id;
      _at = _find(updated, id)!;
      _saved = words;
      _insert = false;
      _meaning = null;
      _held = _dirty && (_held || _live);
      _confirmed = !_dirty;
    } on CoreError catch (error) {
      if (!mounted) return;
      if (error.code == ErrorCode.ERROR_CODE_STALE_REVISION || error.code == ErrorCode.ERROR_CODE_NOT_FOUND) {
        _conflict = true;
      } else if (error.code == ErrorCode.ERROR_CODE_REJECTED && error.message == 'LIVE_LYRICS_CHANGED') {
        _held = true;
      } else if (error.code == ErrorCode.ERROR_CODE_CONFIRM_MEANING_CHANGE) {
        if (words == _field.text) {
          _meaning = error.meaningChanges;
        }
      } else {
        _storageFailure = error.code == ErrorCode.ERROR_CODE_SAVE_FAILED;
        _failed = true;
      }
    } finally {
      if (mounted) {
        final close = _afterWrite;
        _afterWrite = false;
        _writing = false;
        _observe();
        if (close && !_dirty && !_failed && !_conflict) {
          widget.onClose();
        } else if (!_failed && _meaning == null && !_conflict) {
          _schedule();
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final title = _insert ? s.quickLyricsInsert : s.editLyricsAction;
    final live = _live;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): requestClose,
        Keys.apply: () => _save(manual: true, applyLive: live),
      },
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(MpSpace.s3, MpSpace.s1, MpSpace.s1, MpSpace.s1),
          child: Row(children: [
            Expanded(child: Text(title, style: t.subtitle)),
            if (live && _show.boothConnected) ...[
              _show.air.value.revisedSlide != null
                  ? Tag(s.slideNewPage, kind: TagKind.warn)
                  : const OnAirTag(),
              const SizedBox(width: MpSpace.s1),
            ],
            MpButton(tooltip: s.closeLyricsTip, icon: MpIcons.x, kind: ButtonKind.ghost, large: true, onPressed: requestClose),
          ]),
        ),
        ColoredBox(color: t.c.stroke, child: const SizedBox(height: 1)),
        Expanded(child: LayoutBuilder(builder: (context, box) {
          final height = (box.maxHeight * .4).clamp(124.0, 214.0);
          return SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: MpSpace.s0, vertical: MpSpace.s3),
            child: _doc == null ? Column(children: [
              Text(_loading ? s.quickLyricsLoading : s.quickLyricsMissing, style: t.body),
              if (!_loading) MpButton(tooltip: s.tryAgainTip, label: s.editReflowRetry, icon: MpIcons.reset,
                onPressed: () => _load(fresh: true)),
            ]) : _editor(context, height),
          );
        })),
      ]),
    );
  }

  Widget _editor(BuildContext context, double height) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final doc = _doc!;
    final at = _at!;
    final group = doc.presentation.groups[at.group];
    final source = group.slides[at.slide].elements[at.box].text.text;
    // Keep the chosen occurrence while the show advances. The source group
    // may start much later in this card, or appear several times.
    final air = _show.air.value;
    final card = widget.card?.current;
    final order = (card == null || card.active) && air.presentationId == _song
        ? doc.orderFor(air.arrangement, air.groupOrder, air.slideRange)
        : card?.item == null ? doc.order : doc.orderForItem(card!.item!);
    final uses = order.where((ref) => ref.slide.id == _id);
    final selected = uses.where((ref) => ref.occurrence == widget.occurrence).firstOrNull;
    final repeated = uses.length > 1;
    final label = selected == null ? null : s.planSlide(selected.index + 1);
    final live = _live;
    final canDefer = live && _show.core.protocolMinor >= 51;
    final message = switch (true) {
      _ when _writing => s.editSaving,
      _ when _show.remoteReadOnly => s.quickLyricsReadOnly,
      _ when !_show.boothConnected => s.quickLyricsOffline,
      _ when _conflict => _failed ? s.editReloadFailed : s.editConflict,
      _ when _failed => _storageFailure ? s.editSaveFailed : s.quickLyricsFailed,
      _ when _meaning != null => s.editMeaning(_meaning!.map((c) => s.editChange(c.before, c.after)).join(', ')),
      _ when _blank && _dirty => s.quickLyricsBlank,
      _ when !_dirty && live && air.revisedSlide != null => s.cardDisplayNext,
      _ when _confirmed => _onAir ? s.liveLyricsOnAir : s.editSaved,
      _ when live => _dirty ? s.liveLyricsPending : s.liveLyricsProtected,
      _ when _held => s.liveLyricsOffAir,
      _ when _insert => '',
      _ when _dirty => s.editHeld,
      _ => s.quickLyricsAuto,
    };
    final warning = _failed || _conflict || _meaning != null || !_editable || _blank && _dirty;
    final active = _insert || _held || _failed || _meaning != null || live && _dirty;
    final canSave = _editable && !_writing && !_blank && _dirty && !_composing;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: MpSpace.s2),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(doc.presentation.name, style: t.bodyStrong),
          const SizedBox(height: MpSpace.s0),
          Text([
            if (group.name.isNotEmpty) selected?.partName ?? group.name,
            if (label != null) _insert ? s.quickLyricsAfter(label) : label,
          ].join(' · '), style: t.label),
          if (_insert) ...[
            const SizedBox(height: MpSpace.s1),
            Text(source, style: t.caption),
          ],
        ]),
      ),
      SizedBox(height: height, child: LyricsEditor(
        controller: _field, focus: _focus, name: s.editLyrics, hint: s.editLyrics, onEscape: requestClose,
        readOnly: _show.remoteReadOnly || _reading,
      )),
      Padding(padding: const EdgeInsets.symmetric(horizontal: MpSpace.s2), child: MpArrive(
        key: ValueKey((_conflict, active, live)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (message.isNotEmpty) Semantics(liveRegion: true, child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            MpIcon(warning ? MpIcons.warn : _writing ? MpIcons.clock : _confirmed ? MpIcons.check : MpIcons.note,
              color: warning ? t.c.warn : _confirmed ? t.c.next : t.c.text2),
            const SizedBox(width: MpSpace.s1),
            Expanded(child: Text(message, style: t.body)),
          ])),
          if (_conflict && _editable) ...[
            const SizedBox(height: MpSpace.s2),
            MpButton(tooltip: s.useBoothLyricsTip, label: s.editUseBooth, icon: MpIcons.reset, large: true, onPressed: () => _discard(reload: true)),
          ] else if (active && _editable) ...[
            if (message.isNotEmpty) const SizedBox(height: MpSpace.s2),
            MpButton(tooltip: _insert ? s.insertSlideTip : live ? s.liveLyricsApplyTip : _meaning != null ? s.keepChangeTip : s.liveLyricsSaveTip, 
              label: _insert ? s.quickLyricsInsert : live ? s.liveLyricsApply :
                  _meaning != null ? s.editKeepChange : s.liveLyricsSave,
              icon: _insert ? MpIcons.plus : live ? MpIcons.broadcast : MpIcons.check,
              kind: ButtonKind.primary, large: true, strong: live,
              busy: _writing && !_writingForNextTake, keys: keyName(Keys.apply),
              onPressed: canSave ? () => _save(manual: true, applyLive: live) : null,
            ),
            if (canDefer) ...[
              const SizedBox(height: MpSpace.s1),
              MpButton(label: s.liveLyricsDefer, tooltip: s.liveLyricsDeferHint,
                kind: ButtonKind.quiet, large: true, busy: _writing && _writingForNextTake,
                onPressed: canSave ? () => _save(manual: true, forNextTake: true) : null),
            ],
          ],
          if (repeated) ...[
            const SizedBox(height: MpSpace.s2),
            Text(s.quickLyricsRepeat, style: t.caption),
          ],
        ]),
      )),
    ]);
  }
}
