part of 'show_screen.dart';

/// A bookmark is applied only when the operator enters Edit. It can never
/// select a Live rundown, send a cue, or take over a second browser.
extension _ResumeEdit on _ShowScreenState {
  void _storageChanged() {
    if (mounted && c.recovery?.available.value == false) {
      c.say(StatusNote(Note.editor, arg: S.of(context).draftStorageUnavailable));
    }
  }

  void _rememberPlace() {
    if (!_openedEdit || _restoring || _mode.value != Mode.edit) return;
    final plan = _ev.activePlan;
    final index = _ev.plan.selectedItem.value;
    final id = plan == null || index == null ? null : flat(plan).ids.elementAtOrNull(index);
    final location = id == null ? null : (planId: plan!.id, itemId: id, name: '');
    final preview = _ev.previewFor(location);
    final paste = _ev.paste.value;
    final layout = _ev.cardStyle.value;
    c.recovery?.set('place', {
      'plan': plan?.id,
      'item': layout?.item.itemId ?? id,
      'kind': _ev.kind.value.name,
      'filmstrip': _ev.filmstrip.value,
      if (preview != null) ...{'screen': preview.screen, 'page': preview.page},
      if (_ev.library.value) 'add': _ev.target.value,
      if (_ev.manuscript case final reading?) ...{
        'readingCard': reading.at.itemId, 'readingSource': reading.text, 'readingTitle': reading.at.name,
      },
      if (paste != null) ...{'compose': paste.kind.name, 'segment': paste.segmentId, 'destination': paste.planId},
      if (_ev.kind.value == EditKind.preset) 'preset': _ev.preset.value,
      if (_ev.kind.value == EditKind.lyrics) ...{'song': _edit.id.value, 'preview': _edit.previewScreen.value},
      if (layout != null) ...{'layout': true, 'screen': layout.screen, 'page': layout.start},
    });
  }

  void _rememberWords() {
    final id = _edit.id.value;
    if (_restoring || id == null || _edit.opening.value != null || !_edit.explicitLyricReview) return;
    final pending = _edit.liveDraft.value || _edit.edits.busy.value || _edit.edits.confirming.value != null || _edit.failure.value != null;
    c.recovery?.set('words', {
      'id': id,
      'start': _edit.field.selection.baseOffset,
      'end': _edit.field.selection.extentOffset,
      'scroll': _edit.field.scrollOffset,
      if (pending) 'text': _edit.field.text,
      if (pending && _edit.draftTitle != null) 'title': _edit.draftTitle,
    });
  }

  bool _restorePlace() {
    final saved = c.recovery?.read('place');
    if (saved == null) return false;
    final target = saved['plan'];
    final id = target is String && c.lib.value.playlist(target) != null ? target : null;
    final kind = EditKind.values.where((k) => k.name == saved['kind']).firstOrNull;
    if (kind == null || target != null && id == null) return false;
    _restoring = true;
    _mode.value = Mode.edit;
    _tool.value = null;
    _root.requestFocus();
    _ev.show_(c.lib.value.template(id) != null ? EditKind.template : EditKind.rundown, id: id);
    _ev.filmstrip.value = switch (saved['filmstrip']) { final bool chosen => chosen, _ => null };
    final plan = _ev.activePlan;
    final item = saved['item'];
    final i = plan == null || item is! String ? -1 : flat(plan).ids.indexOf(item);
    if (i >= 0) {
      _ev.plan.selectItem(i);
      if (saved['screen'] is String && saved['page'] is int && saved['page'] >= 0) {
        _ev.rememberPreview((planId: plan!.id, itemId: item as String, name: ''), saved['screen'], saved['page']);
      }
    }
    unawaited(_restoreContent(saved, kind));
    return true;
  }

  Future<void> _restoreContent(DraftData saved, EditKind kind) async {
    final strings = S.of(context);
    try {
      // Returning directly to a card skips the regular Edit entry point.
      // Start the same preset request for the inspector and the layout editor.
      final presets = c.core.protocolMinor >= 14 ? widget.setup.ensureLooks() : null;
      final plan = _ev.activePlan;
      if (kind == EditKind.library) _ev.show_(EditKind.library);
      final paste = AddTextKind.values.where((k) => k.name == saved['compose']).firstOrNull;
      if (paste != null) {
        final library = saved['destination'] == '';
        final segment = plan?.segments.where((v) => v.id == saved['segment']).firstOrNull;
        if (!library && (!_ev.canChange || segment == null || plan?.id != saved['destination'])) return;
        if (saved['readingCard'] case final String card) {
          if (!library && paste == AddTextKind.liturgy && saved['readingSource'] is String && saved['readingTitle'] is String) {
            _ev.prepareReading((planId: plan!.id, itemId: card, name: saved['readingTitle']), saved['readingSource'], restore: true);
          }
          return;
        }
        if (!library) _ev.addTo(segment!.id);
        final text = c.recovery?.read('compose')?['setlist'];
        _ev.pasteText = text is String ? text : '';
        _ev.paste.value = (
          planId: library ? '' : plan!.id,
          segmentId: segment?.id ?? '',
          name: segment?.name ?? '',
          kind: paste,
        );
      } else if (kind == EditKind.preset && saved['preset'] is String) {
        await presets;
        if (!mounted ||
            !_canEdit ||
            _mode.value != Mode.edit ||
            widget.setup.looks.value?.looks.any((v) => v.name == saved['preset']) != true) {
          return;
        }
        _ev.openPreset(saved['preset']);
      } else if (saved['layout'] == true && _ev.plan.selectedItem.value != null) {
        final index = _ev.plan.selectedItem.value!;
        if (plan == null || flat(plan).ids.elementAtOrNull(index) != saved['item']) return;
        final card = SongCard.at(c, plan.id, index);
        if (card?.current.locked == true) return;
        await presets;
        if (!mounted || !_canEdit || widget.setup.looks.value == null) return;
        final doc = card == null ? null : await c.loadDoc(card.songId);
        if (!mounted || !_canEdit || _mode.value != Mode.edit || _ev.plan.id != plan.id ||
            _ev.plan.selectedItem.value != index || _ev.locationFor(index, '')?.itemId != saved['item']) {
          return;
        }
        final data = c.recovery?.read('card');
        final same = data?['id'] == saved['item'] && data?['plan'] == plan.id;
        final position = same ? data! : saved;
        final screen = position['screen'];
        final page = position['page'];
        if (screen is! String || page is! int || !c.lib.value.screens.any((x) => x.id == screen)) return;
        if (card == null) {
          _ev.openMediaLayout(widget.setup, strings, index, screen);
        } else if (doc != null) {
          _ev.openPresentationLayout(widget.setup, strings, doc.presentation, card, screen, page, null);
        }
      } else if (kind == EditKind.lyrics && saved['song'] is String) {
        final song = saved['song'] as String;
        if (!c.lib.value.presentations.containsKey(song)) return;
        _rememberEditorOrigin();
        _editPage.value = EditPage.lyrics;
        _ev.kind.value = EditKind.lyrics;
        await _openLyrics(song);
        if (!mounted || !_canEdit || _edit.id.value != song || _ev.kind.value != EditKind.lyrics) return;
        final screen = saved['preview'];
        if (screen is String && c.lib.value.screens.any((x) => x.id == screen)) _edit.previewScreen.value = screen;
        final words = c.recovery?.read('words');
        if (words != null && words['id'] == song) {
          final old = readDraftField({'text': _edit.field.text, ...words});
          final title = words['title'];
          final renamed = title is String && title.trim().isNotEmpty && title != _edit.doc?.name;
          if (old != null && old.text == _edit.field.text && !renamed) {
            _edit.field.scrollOffset = draftOffset(words['scroll']);
            _edit.field.selection = old.selection;
            _edit.field.reveal?.call();
          } else if (old != null && _mode.value == Mode.edit && _edit.explicitLyricReview) {
            // Never replace newer words or a live slide from an interrupted edit.
            final recover = await confirm(
              Overlay.of(context),
              title: renamed ? strings.draftSongTitle : strings.draftRecoverTitle,
              body: renamed ? strings.draftSongBody(title) : strings.draftRecoverBody,
              keep: strings.draftKeepSaved,
              act: strings.draftOpenCopy,
            );
            if (!mounted || !_canEdit || _edit.id.value != song) return;
            if (recover) {
              c.recovery?.set('compose', {
                'text': words,
                'name': {'text': renamed ? title : _edit.doc?.name ?? ''},
              });
              _ev.paste.value = (planId: '', segmentId: '', name: '', kind: AddTextKind.song);
            }
          }
        }
      } else if (saved['add'] is String &&
          plan != null &&
          _ev.canChange &&
          plan.segments.any((v) => v.id == saved['add'])) {
        _ev.addTo(saved['add']);
      }
      if (mounted && (_ev.paste.value != null || _ev.cardStyle.value != null || _ev.kind.value == EditKind.preset)) {
        c.say(StatusNote(Note.editor, arg: strings.draftRestored));
      }
    } catch (_) {
      if (mounted) c.say(StatusNote(Note.editor, arg: strings.draftUnavailable));
    } finally {
      if (mounted) {
        _restoring = false;
        _rememberPlace();
        _restoreBackground();
      }
    }
  }

  void _restoreBackground() {
    final draft = c.recovery?.read('background');
    if (draft == null || !_canEdit || _mode.value != Mode.edit || !canMakeBackgrounds(widget.setup)) return;
    unawaited(openMaker(context, widget.setup, path: '${draft['path']}', draft: draft, onSaved: (_, _) {}));
    c.say(StatusNote(Note.editor, arg: S.of(context).draftRestored));
  }
}
