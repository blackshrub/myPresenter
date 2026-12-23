import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../api/client.dart' show CoreClient, CoreError;
import '../api/pb/api.pb.dart' hide Align;
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../settings/setup.dart';
import '../state/show.dart';
import 'paste.dart';
import 'storyboard.dart';

enum LiveAddKind { song, text, content, media }

/// A private editor for a single destination. Moving Live or opening a
/// different card in Edit must never redirect a pending addition.
class LiveAddPane extends StatefulWidget {
  const LiveAddPane({super.key, required this.setup, required this.planId, required this.segmentId,
    required this.kind, required this.onClose, this.afterItemId});

  final SetupController setup;
  final String planId, segmentId;
  final String? afterItemId;
  final LiveAddKind kind;
  final VoidCallback onClose;

  @override
  State<LiveAddPane> createState() => LiveAddPaneState();
}

class LiveAddPaneState extends State<LiveAddPane> {
  final _song = GlobalKey<PastePaneState>();
  final _text = GlobalKey<RundownTextPaneState>();
  late final _setup = widget.setup;
  late final _show = _setup.show;
  late final String? _session;
  late final _view = EditView(_show, liveDestinationValid: () => _enabled);
  late final _planId = widget.planId;
  late final _segmentId = widget.segmentId;
  late String? _after = widget.afterItemId;
  late final _kind = widget.kind;
  bool _inserting = false, _closed = false;

  @override
  void initState() {
    super.initState();
    _session = _currentSession;
    _view.show_(EditKind.rundown, id: _planId);
    _view.target.value = _segmentId;
    _view.library.value = true;
    _view.library.addListener(_added);
    if (_kind == LiveAddKind.text) {
      _view.paste.value = (planId: _planId, segmentId: _segmentId, name: _segment?.name ?? '', kind: AddTextKind.text);
    }
  }

  Segment? get _segment => _show.lib.value.rundown(_planId)?.segments.where((s) => s.id == _segmentId).firstOrNull;
  Item? get _anchor => _after == null ? null : _segment?.items.where((i) => i.id == _after).firstOrNull;
  String? get _currentSession => switch (_show.core) { CoreClient client => client.session, _ => null };
  bool get _online => _show.ready.value && _show.boothConnected;
  bool get _enabled => mounted && !_closed && _online && _show.playlistId.value == _planId &&
      _view.plan.id == _planId && _view.canChange && _segment != null && (_after == null || _anchor != null) &&
      _session == _currentSession && identical(widget.setup.show, _show);

  String get _draftKey => 'liveAdd/${Uri.encodeComponent(_planId)}/${Uri.encodeComponent(_segmentId)}/${_view.paste.value?.kind.name}';

  void _added() {
    if (!_view.library.value && _view.paste.value == null) _finish();
  }

  void _finish() {
    if (!mounted || _closed) return;
    _closed = true;
    if (_view.paste.value != null) _show.recovery?.set(_draftKey, null);
    widget.onClose();
  }

  /// The parent also uses this for Escape, mode changes, and the close icon.
  void requestClose() {
    if (!mounted || _closed || _inserting) return;
    if (_view.deckTransfer.busy || _view.plan.importing.value?.running == true) {
      _show.say(StatusNote(Note.editor, arg: S.of(context).liveAddWaiting));
      return;
    }
    if (_song.currentState case final pane?) {
      unawaited(pane.requestClose());
    } else if (_text.currentState case final pane?) {
      unawaited(pane.requestClose());
    } else {
      _finish();
    }
  }

  Future<void> _insert(PlaylistItem selected) async {
    if (_inserting || !_enabled) {
      throw CoreError(ErrorCode.ERROR_CODE_STALE_REVISION, mounted ? S.of(context).liveAddMissing : '');
    }
    // Follow the original card across reorders, even if Live has moved on.
    final ids = flat(_show.lib.value.rundown(_planId)!).ids;
    final after = _after;
    final at = after == null ? ids.indexOf(_segmentId) + _segment!.items.length + 1 : ids.indexOf(after) + 1;
    _inserting = true;
    try {
      await _view.plan.insert(selected, at: at, stillCurrent: () => _enabled);
      // The next song follows this one.
      final added = _view.plan.selectedItem.value;
      if (after != null && added != null) _after = flat(_show.lib.value.rundown(_planId)!).ids.elementAtOrNull(added) ?? after;
    } finally {
      _inserting = false;
    }
  }

  Future<void> _attach(PasteLocation at, Presentation p, List<String> order, String id, S s) async {
    if (!_enabled || at.planId != _planId || at.segmentId != _segmentId) {
      throw CoreError(ErrorCode.ERROR_CODE_STALE_REVISION, s.liveAddMissing);
    }
    await _view.insertPasted(at, p, order, id, s);
    if (mounted && at.kind == AddTextKind.text) _show.say(StatusNote(Note.planAdded, arg: p.name));
  }

  @override
  void dispose() {
    _view.library.removeListener(_added);
    _view.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = MpTheme.of(context);
    final s = S.of(context);
    return ColoredBox(color: theme.c.bgPanel, child: CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): requestClose},
      child: ListenableBuilder(
        listenable: Listenable.merge([_show.ready, _show.core.link, _show.lib, _show.playlistId, _view.paste]),
        builder: (context, _) {
          final at = _view.paste.value;
          final target = _segment;
          final media = target?.hasMedia() == true ? target!.media : null;
          final enabled = _enabled;
          final anchor = _anchor;
          final content = at == null
              ? liveContentPicker(_view, songsOnly: _kind == LiveAddKind.song, mediaOnly: _kind == LiveAddKind.media,
                  after: anchor == null ? null : itemLabel(playlistItemOf(anchor), _show.lib.value.presentations),
                  close: requestClose, insert: _insert)
              : at.kind == AddTextKind.text
                  ? RundownTextPane(
                      key: _text, setup: _setup, media: media, segment: target?.name ?? at.name,
                      liveDraftKey: _draftKey, canSave: () => _enabled, onClose: _finish,
                      add: (p, id) => _attach(at, p, const [], id, s),
                    )
                  : PastePane(
                      key: _song, setup: _setup, media: media, segment: target?.name ?? at.name,
                      liveDraftKey: _draftKey, canSave: () => _enabled,
                      add: (p, order, id) => _attach(at, p, order, id, s),
                      onSaved: (_) => _finish(), onClose: _finish,
                    );
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (!enabled) Padding(
              padding: const EdgeInsets.all(MpSpace.s2),
              child: Row(children: [
                Expanded(child: Semantics(liveRegion: true, child: Text(
                  !_online ? s.lostBanner : _show.remoteReadOnly ? s.webControlUnavailable :
                    _session != _currentSession ? s.rdStale :
                    target != null && _after != null && anchor == null ? s.liveMediaMoved : s.liveAddMissing,
                  style: theme.body.copyWith(color: theme.c.warn)))),
                if (at == null)
                  MpButton(icon: MpIcons.x, tooltip: s.closeTip, kind: ButtonKind.ghost, large: true, onPressed: requestClose),
              ]),
            ),
            // A disconnected operator can keep typing or copy the draft.
            // Hide the picker so it never offers a different destination.
            Expanded(child: Offstage(offstage: !enabled && at == null,
              child: ExcludeFocus(excluding: !enabled && at == null, child: content))),
          ]);
        },
      ),
    ));
  }
}
