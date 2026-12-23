part of 'storyboard.dart';

/// One active name field. Its owner is a document and a stable id, not a list index.
/// A media file, a song and a slide deck can each be used under several titles.
enum _NamePlace { document, segment, row, inspector }

/// Only one field is active. Keep an interrupted edit with its item when the
/// operator has to work on another card. Nothing is written to browser storage.
class _NameEdits extends ValueNotifier<_NameDraft?> {
  _NameEdits() : super(null);

  final _held = <(String, String, _NamePlace), _NameDraft>{};

  bool hasCardDraft(String? document, String? id) =>
      document != null && id != null && _held[(document, id, _NamePlace.row)]?.saving == false;

  bool hasDraft(_NameDraft target) {
    final held = _held[target.key];
    return held != null && held != value && !held.saving;
  }

  void open(_NameDraft target) {
    final draft = _held[target.key] ?? target;
    if (draft == value) {
      if (draft.place != target.place) {
        draft.place = target.place;
        notifyListeners();
      }
      return;
    }
    draft.place = target.place;
    value = draft;
  }

  void remember(_NameDraft draft) {
    if (draft.changed || draft.saving) {
      _held[draft.key] = draft;
    } else if (_held[draft.key] == draft) {
      _held.remove(draft.key);
    }
  }

  void finish(_NameDraft draft) {
    if (_held[draft.key] == draft) _held.remove(draft.key);
    if (value == draft) {
      value = null;
    } else {
      notifyListeners();
    }
  }

  void interrupted() => notifyListeners();
}

class _NameDraft {
  _NameDraft(this.place, this.document, this.id, this.value, {this.source, this.identity, this.alias});

  factory _NameDraft.card(EditView view, Item card, {required bool row}) {
    final item = playlistItemOf(card);
    final library = view.show.lib.value.presentations;
    return _NameDraft(
      row ? _NamePlace.row : _NamePlace.inspector,
      view.plan.id!,
      card.id,
      itemLabel(item, library),
      source: card.hasPlaceholder() || card.hasLaptop() ? null : itemSourceLabel(item, library),
      identity: (card.whichKind(), card.presentation.presentationId, card.media.path),
      alias: card.planningTitle,
    );
  }

  _NamePlace place;
  final String document, id, value;
  final String? source, alias;
  final Object? identity;
  TextEditingValue? pending;
  bool saving = false;
  bool writeFailed = false;
  String? submitted;
  bool get card => place == _NamePlace.row || place == _NamePlace.inspector;
  bool get changed => pending != null && pending!.text != value;
  (String, String, _NamePlace) get key => (document, id, card ? _NamePlace.row : place);

  bool at(_NameDraft? other) => other != null && place == other.place && id == other.id && document == other.document;
  bool sameSource(_NameDraft other) => source == other.source && identity == other.identity;
  bool agreesWith(_NameDraft other) => sameSource(other) && value == other.value && alias == other.alias;

  bool stored(ShowController show, String text) {
    final lib = show.lib.value;
    final template = lib.template(document);
    final doc = lib.rundown(document) ?? (template == null ? null : templateRundown(template));
    if (doc == null) return false;
    if (place == _NamePlace.document) return doc.name == text;
    if (place == _NamePlace.segment) return doc.segments.any((g) => g.id == id && g.name == text);
    final item = doc.segments.expand((g) => g.items).where((i) => i.id == id).firstOrNull;
    if (item == null || identity != (item.whichKind(), item.presentation.presentationId, item.media.path)) return false;
    if (item.hasPlaceholder()) return item.placeholder == text;
    if (item.hasLaptop()) return item.laptop == text;
    return item.planningTitle == (text == source ? '' : text) &&
        itemLabel(playlistItemOf(item), lib.presentations) == text;
  }

  String? problem(EditView v, S s, String text) {
    if (text.isEmpty) return s.rdMissingTitle;
    if (text.runes.length > 160 && !(card && text == source)) return s.rdTitleLimit;
    if (place == _NamePlace.document &&
        v.kind.value == EditKind.template &&
        v.show.lib.value.templates.any(
          (tpl) => tpl.id != document && tpl.name.trim().toLowerCase() == text.toLowerCase(),
        )) {
      return s.rdSameTemplate;
    }
    return null;
  }

  Future<bool> save(EditView v, S s, String text) async {
    final doc = v.activePlan;
    final show = v.show;
    bool confirmed() => stored(show, text);
    bool refuse(String message) {
      show.say(StatusNote(Note.refused, arg: message));
      return false;
    }

    if (!v.canChange || !show.boothConnected) return refuse(s.clipNoSave);
    if (doc == null || doc.id != document) return refuse(s.rdTitleConflict);
    if (place == _NamePlace.document) {
      if (doc.name != value) return refuse(s.rdTitleConflict);
      return _editDocument(
        v,
        s,
        s.rdSaved(text),
        name: text,
        staleMessage: s.rdTitleConflict,
        nameConfirmed: confirmed,
      );
    }
    if (place == _NamePlace.segment) {
      final segment = doc.segments.where((g) => g.id == id).firstOrNull;
      if (segment?.name != value) return refuse(s.rdTitleConflict);
      return _editDocument(
        v,
        s,
        s.segmentRenamed,
        change: (groups) => groups.singleWhere((g) => g.id == id).name = text,
        staleMessage: s.rdTitleConflict,
        nameConfirmed: confirmed,
      );
    }
    final item = doc.segments.expand((g) => g.items).where((i) => i.id == id).firstOrNull;
    if (item == null || !_canTitleCard(v, item)) return refuse(s.rdTitleConflict);
    final latest = _NameDraft.card(v, item, row: place == _NamePlace.row);
    if (!agreesWith(latest)) return refuse(s.rdTitleConflict);
    return _editDocument(
      v,
      s,
      s.rdTitleSaved,
      change: (groups) {
        final target = groups.expand((g) => g.items).singleWhere((i) => i.id == id);
        // A waiting card has no source yet. myPlan also edits the placeholder
        // itself, and carries its title forward when the operator attaches a file.
        if (target.hasPlaceholder()) {
          target
            ..placeholder = text
            ..clearPlanningTitle();
        } else if (target.hasLaptop()) {
          // A laptop card has no source: its name is its title, in myPlan too.
          target
            ..laptop = text
            ..clearPlanningTitle();
        } else if (text == source) {
          target.clearPlanningTitle();
        } else {
          target.planningTitle = text;
        }
      },
      staleMessage: s.rdTitleConflict,
      nameConfirmed: confirmed,
    );
  }
}

bool _canTitleCard(EditView v, Item card) {
  final doc = v.activePlan;
  return v.canChange &&
      v.show.boothConnected &&
      !v.selectingCards &&
      card.id.isNotEmpty &&
      (v.kind.value == EditKind.template || card.level != ItemLevel.ITEM_LEVEL_TEMPLATE) &&
      doc != null &&
      !v.materials.uploading(doc, card) &&
      (card.hasPlaceholder() || v.show.core.protocolMinor >= 20);
}

/// The selected card, its context menu and the title in the inspector all
/// lead to this single field. A pencil distinguishes it from editing lyrics.
class _InlineName extends StatefulWidget {
  const _InlineName({super.key, required this.view, required this.target, this.onSelect, this.onRename});
  final EditView view;
  final _NameDraft target;
  final VoidCallback? onSelect, onRename;

  @override
  State<_InlineName> createState() => _InlineNameState();
}

class _InlineNameState extends State<_InlineName> {
  final _trigger = FocusNode();

  @override
  void dispose() {
    _trigger.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final v = widget.view;
    final target = widget.target;
    final template = v.kind.value == EditKind.template;
    final (label, field) = switch (target.place) {
      _NamePlace.document => template ? (s.rdRenameTemplate, s.rdTemplateName) : (s.rdRenameService, s.rdName),
      _NamePlace.segment => (s.rdRenameSegment, s.segmentName),
      _ => (s.rdRenameCard, s.rdCardTitle),
    };
    // The storyboard and inspector already listen once per pane.
    final draft = v._renaming.value;
    if (draft != null && target.at(draft)) {
      final board = target.place == _NamePlace.row ? context.findAncestorStateOfType<_StoryboardState>() : null;
      return _NameField(
        key: ObjectKey(draft),
        view: v,
        draft: draft,
        current: target,
        name: field,
        restoreFocus: () {
          if (mounted && _trigger.context != null) {
            _trigger.requestFocus();
          } else if (board != null && board.mounted) {
            board._focus.requestFocus();
          }
        },
      );
    }
    final row = target.place == _NamePlace.row;
    final inspector = target.place == _NamePlace.inspector;
    final resume = v._renaming.hasDraft(target);
    final text = target.value.isEmpty ? s.rdCardTitle : target.value;
    // Let long file names wrap at underscores instead of splitting a date
    // or revision. Only the painted title gets these break opportunities.
    final display = inspector && target.source == text ? text.replaceAll('_', '_\u200B') : text;
    final tip = [
      resume ? s.draftOpenCopy : label,
      text,
      if (target.source case final String src when src.isNotEmpty && src != text) src,
    ].join('\n');
    final title = Pressable(
      focusNode: _trigger,
      cursor: SystemMouseCursors.text,
      semanticLabel: '${resume ? s.draftOpenCopy : label} · $text',
      onPressed: () {
        final keys = HardwareKeyboard.instance;
        if (widget.onSelect != null && (keys.isShiftPressed || keys.isControlPressed || keys.isMetaPressed)) {
          widget.onSelect!();
        } else if (widget.onRename case final rename?) {
          rename();
        } else {
          v._renaming.open(target);
        }
      },
      builder: (context, state) => MpTooltip(
        message: tip,
        excludeFromSemantics: true,
        child: FocusRing(
          show: state.focused,
          gap: -4,
          child: Container(
            constraints: BoxConstraints(minHeight: t.height(row ? 24 : MpHeight.control)),
            padding: const EdgeInsets.only(right: MpSpace.s0),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(MpRadius.control),
              color: state.pressed
                  ? t.c.bgControlPress
                  : state.hovered || state.focused
                  ? t.c.bgControlHover
                  : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: ExcludeSemantics(
                    child: Text(
                      display,
                      style: row ? t.bodyStrong : target.place == _NamePlace.document ? t.title : t.subtitle,
                      maxLines: target.place == _NamePlace.document ? 1 : 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                if (resume && !row) ...[
                  const SizedBox(width: MpSpace.s1),
                  ExcludeSemantics(child: Tag(s.draftOpenCopy)),
                ] else if (inspector) ...[
                  const SizedBox(width: MpSpace.s1),
                  MpIcon(MpIcons.pencil, size: 14, color: state.focused || state.hovered ? t.c.text1 : t.c.text3),
                ],
              ],
            ),
          ),
        ),
      ),
    );
    if (target.place == _NamePlace.document) {
      return Semantics(header: true, container: true, explicitChildNodes: true, child: title);
    }
    return title;
  }
}

class _NameField extends StatefulWidget {
  const _NameField({
    super.key,
    required this.view,
    required this.draft,
    required this.current,
    required this.name,
    required this.restoreFocus,
  });
  final EditView view;
  final _NameDraft draft, current;
  final String name;
  final VoidCallback restoreFocus;

  @override
  State<_NameField> createState() => _NameFieldState();
}

class _NameFieldState extends State<_NameField> {
  final _focus = FocusNode();
  late final _text = TextEditingController.fromValue(
    widget.draft.pending ??
        TextEditingValue(
          text: widget.draft.value,
          selection: TextSelection(baseOffset: 0, extentOffset: widget.draft.value.length),
        ),
  );
  bool get _saving => widget.draft.saving;
  String? _problem;

  @override
  void initState() {
    super.initState();
    _text.addListener(_remember);
    _focus.requestFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Scrollable.ensureVisible(context, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
    });
  }

  void _remember() {
    final value = _text.value;
    // Unfocusing an EditableText can invalidate the selection. That is not
    // the caret position to use when the booth reconnects.
    if (!value.selection.isValid || widget.view._disposed || widget.view._renaming.value != widget.draft) return;
    final draft = widget.draft;
    draft.pending = value.copyWith(composing: TextRange.empty);
    widget.view._renaming.remember(draft);
  }

  @override
  void dispose() {
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  void _close({required bool focus}) {
    final v = widget.view;
    if (v._disposed || v._renaming.value != widget.draft) return;
    final restore = widget.restoreFocus;
    v._renaming.finish(widget.draft);
    if (focus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!v._disposed && v._renaming.value == null) restore();
      });
    }
  }

  Future<void> _save({bool leaving = false, _NameDraft? replace}) async {
    if (!mounted || _saving) return;
    final v = widget.view;
    final draft = widget.draft;
    if (v._disposed || v._renaming.value != draft) return;
    // Only an explicit action may retry. Enter must never replace another person's edit.
    if (leaving && draft.submitted != null) return;
    final base = replace ?? draft;
    if (!base.agreesWith(widget.current) || !draft.sameSource(base)) {
      if (!leaving) _focus.requestFocus();
      return;
    }
    final s = S.of(context);
    final name = _text.text.trim();
    if (name == base.value.trim()) {
      _close(focus: !leaving);
      return;
    }
    final problem = base.problem(v, s, name);
    if (problem != null) {
      setState(() => _problem = problem);
      if (!leaving) _focus.requestFocus();
      return;
    }
    draft.submitted = name;
    draft.saving = true;
    draft.writeFailed = false;
    v._renaming.remember(draft);
    setState(() => _problem = null);
    var ok = false;
    try {
      ok = await base.save(v, s, name);
    } on CoreError catch (e) {
      if (e.code != ErrorCode.ERROR_CODE_SAVE_FAILED) rethrow;
      draft.writeFailed = true;
    } finally {
      draft.saving = false;
    }
    if (v._disposed) return;
    if (ok) {
      if (mounted && v._renaming.value == draft) {
        _close(focus: !leaving);
      } else {
        v._renaming.finish(draft);
      }
    } else {
      v._renaming.interrupted();
      if (mounted && !leaving && v._renaming.value == draft) _focus.requestFocus();
    }
  }

  void _checkReply(String name, S s) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final v = widget.view;
      final draft = widget.draft;
      if (v._disposed ||
          v._renaming.value != draft ||
          draft.saving ||
          draft.writeFailed ||
          draft.submitted != name ||
          !v.show.boothConnected ||
          !draft.stored(v.show, name)) {
        return;
      }
      v.show.say(StatusNote(Note.editor, arg: s.rdNameConfirmed));
      _close(focus: _focus.hasFocus);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final draft = widget.draft;
    final source = draft.source;
    final template = widget.view.kind.value == EditKind.template;
    final current = widget.current;
    final submitted = draft.submitted;
    final confirmed =
        !_saving &&
        !draft.writeFailed &&
        submitted != null &&
        current.value == submitted &&
        draft.sameSource(current) &&
        draft.stored(widget.view.show, submitted);
    if (confirmed) _checkReply(submitted, s);
    final stale = !confirmed && !_saving && !draft.agreesWith(current);
    final retry = !stale && !confirmed && !_saving && submitted != null;
    void cancel() {
      if (!_saving) _close(focus: true);
    }

    // A narrow header can wrap differently from the card underneath it.
    // Keep Tab on Save, Cancel and the source action before leaving the edit.
    return FocusTraversalGroup(
      policy: WidgetOrderTraversalPolicy(),
      child: EditorKeys(
        child: CallbackShortcuts(
          bindings: {const SingleActivator(LogicalKeyboardKey.escape): cancel},
          child: TextFieldTapRegion(
            onTapOutside: (_) => _save(leaving: true),
            child: Focus(
              canRequestFocus: false,
              onFocusChange: (inside) {
                // Moving to a field action stays inside. F9 may temporarily exclude
                // the entire editor from focus and must not submit a draft.
                if (!inside && _focus.canRequestFocus) _save(leaving: true);
              },
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: MpTextField(
                          controller: _text,
                          focusNode: _focus,
                          name: widget.name,
                          // The initial selection belongs to the draft. Reopening
                          // the editor must keep the selection the operator made.
                          selectAllOnFocus: false,
                          readOnly: _saving,
                          onChanged: (_) {
                            if (_problem != null || draft.submitted != null || stale) {
                              setState(() {
                                _problem = null;
                                draft.submitted = null;
                              });
                            }
                          },
                          onSubmitted: (_) => _save(),
                          onEscape: cancel,
                        ),
                      ),
                      if (!stale) ...[
                        const SizedBox(width: MpSpace.s0),
                        if (!retry)
                          MpButton(
                            icon: MpIcons.check,
                            tooltip: s.renameSaveTip,
                            kind: ButtonKind.standard,
                            busy: _saving,
                            onPressed: _saving || confirmed ? null : () => _save(),
                          ),
                        MpButton(
                          icon: MpIcons.x,
                          tooltip: s.cancelTip,
                          kind: ButtonKind.ghost,
                          onPressed: _saving ? null : cancel,
                        ),
                      ],
                    ],
                  ),
                  if (stale || retry || _problem != null) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: MpSpace.s0),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          [
                            if (stale) s.rdCurrentTitle(current.value),
                            if (stale && !draft.sameSource(current)) s.rdChangedSource,
                            if (retry) draft.writeFailed ? s.editSaveFailed : s.rdNameUnconfirmed,
                            ?_problem,
                          ].join(' '),
                          style: t.caption.copyWith(color: t.c.warn),
                        ),
                      ),
                    ),
                    if (stale || retry)
                      Padding(
                        padding: const EdgeInsets.only(top: MpSpace.s1),
                        child: Wrap(
                          // Cancel a press that started before a newer name or file arrived.
                          key: ValueKey((current.value, current.identity, current.source, current.alias)),
                          spacing: MpSpace.s1,
                          runSpacing: MpSpace.s0,
                          children: [
                            if (stale) ...[
                              MpButton(tooltip: s.renameKeepTip, label: s.rdKeepSavedName, onPressed: cancel),
                              if (draft.sameSource(current) && _text.text.trim() != current.value)
                                MpButton(
                                  tooltip: s.renameReplaceTip,
                                  label: s.rdReplaceName,
                                  destructive: true,
                                  kind: ButtonKind.quiet,
                                  onPressed: () => _save(replace: current),
                                ),
                            ] else
                              MpButton(tooltip: s.renameRetryTip, label: s.rdRetryName, icon: MpIcons.reset, onPressed: () => _save()),
                          ],
                        ),
                      ),
                  ] else if (_saving || draft.card && (template || draft.place == _NamePlace.inspector))
                    Padding(
                      padding: const EdgeInsets.only(top: MpSpace.s0),
                      child: Semantics(
                        liveRegion: _saving,
                        child: Text(
                          _saving
                              ? s.rdNameSaving
                              : template
                              ? s.rdTemplateTitleHint
                              : s.rdCardTitleHint,
                          style: t.caption.copyWith(color: t.c.text2),
                        ),
                      ),
                    ),
                  if (!stale && !retry && source != null && source.isNotEmpty && source != draft.value)
                    MpButton(
                      icon: MpIcons.reset,
                      label: s.rdUseSource,
                      tooltip: s.renameSourceTip(source),
                      kind: ButtonKind.ghost,
                      onPressed: _saving
                          ? null
                          : () {
                              _text.value = TextEditingValue(
                                text: source,
                                selection: TextSelection(baseOffset: 0, extentOffset: source.length),
                              );
                              setState(() {
                                _problem = null;
                                draft.submitted = null;
                              });
                              _focus.requestFocus();
                            },
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
