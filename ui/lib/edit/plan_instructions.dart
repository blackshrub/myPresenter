part of 'storyboard.dart';

// These fields belong to the rundown card. A manuscript is not a set of
// slides, and choosing the sung language never rewrites a shared song.
Future<bool> _saveInstruction(_PlanMaterials materials, S s, Item before, {String? reading, String? language}) async {
  final view = materials.view;
  final doc = view.activePlan;
  final current = doc?.segments.expand((g) => g.items).where((i) => i.id == before.id).firstOrNull;
  if (view._disposed ||
      !materials.canPlace ||
      !view.canChange ||
      doc?.id != materials.document.id ||
      current != before ||
      !view.show.boothConnected ||
      view.materials.reserved(doc!, before)) {
    if (!view._disposed) {
      view.show.say(StatusNote(Note.refused, arg: reading != null ? s.planReadingChanged : s.layoutStale));
    }
    return false;
  }
  return editSegments(view, s, reading != null ? s.picScriptSaved : s.sungSaved, (segments) {
    final card = segments.expand((g) => g.items).firstWhere((i) => i.id == before.id);
    if (reading != null) {
      card.libraryCategory = 'Liturgi';
      card.liturgyText = reading;
    } else {
      card.libraryCategory = 'Song';
      card.sungLanguage = language!;
    }
  });
}

// Who speaks and about what. Live tools start the name banner from these.
Future<bool> _saveSpeaker(EditView view, S s, String itemId, {String? speaker, String? topic}) =>
    editSegments(view, s, s.speakerSaved, (segments) {
      for (final card in segments.expand((g) => g.items).where((i) => i.id == itemId)) {
        if (speaker != null) card.speaker = speaker;
        if (topic != null) card.topic = topic;
      }
    });

class _PlanReading extends StatefulWidget {
  const _PlanReading({super.key, required this.materials, required this.editable});
  final _PlanMaterials materials;
  final bool editable;

  @override
  State<_PlanReading> createState() => _PlanReadingState();
}

class _PlanReadingState extends State<_PlanReading> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  Item? _before;
  bool _saving = false;

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _edit() {
    final card = widget.materials.card;
    _text.text = card.liturgyText;
    setState(() => _before = card.deepCopy());
    _focus.requestFocus();
  }

  void _cancel() {
    if (!_saving) setState(() => _before = null);
  }

  Future<void> _apply(S s) async {
    final before = _before;
    if (_saving || before == null) return;
    setState(() => _saving = true);
    final saved = await _saveInstruction(widget.materials, s, before, reading: _text.text.trim());
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (saved) _before = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final m = widget.materials;
    final reading = m.card.liturgyText;
    if (_before != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(s.picScript, style: t.label),
          const SizedBox(height: MpSpace.s1),
          SizedBox(
            height: t.height(154),
            child: LyricsEditor(
              controller: _text,
              focus: _focus,
              name: s.picScript,
              hint: s.picScriptHint,
              onEscape: _cancel,
              readOnly: _saving,
            ),
          ),
          const SizedBox(height: MpSpace.s1),
          ListenableBuilder(
            listenable: _text,
            builder: (context, _) {
              final value = _text.text.trim();
              final problem = _saving
                  ? null
                  : _before != m.card || !widget.editable
                  ? s.planReadingChanged
                  : value.runes.length > 20000
                  ? s.picScriptLimit
                  : null;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (problem != null)
                    Semantics(
                      liveRegion: true,
                      child: Text(problem, style: t.caption.copyWith(color: t.c.warn)),
                    ),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: MpSpace.s1,
                    children: [
                      MpButton(tooltip: s.cancelTip, label: s.editCancel, kind: ButtonKind.quiet, onPressed: _saving ? null : _cancel),
                      MpButton(
                        tooltip: s.readingApplyTip,
                        label: s.setApply,
                        kind: ButtonKind.primary,
                        busy: _saving,
                        onPressed: _saving || problem != null || value == reading.trim() ? null : () => _apply(s),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ],
      );
    }
    if (reading.isEmpty) {
      return MpButton(tooltip: s.readingManuscriptTip, label: s.picScript, icon: MpIcons.plus, kind: ButtonKind.quiet, onPressed: _edit);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _CardSection(
          key: ValueKey((m.target.itemId, reading)),
          title: s.planReading,
          icon: MpIcons.doc,
          children: [
            Text(reading, style: t.body.copyWith(color: t.c.text1)),
            Wrap(
              spacing: MpSpace.s1,
              children: [
                if (widget.editable)
                  MpButton(tooltip: s.readingEditTip, label: s.picScript, icon: MpIcons.pencil, kind: ButtonKind.quiet, onPressed: _edit),
                MpButton(
                  tooltip: s.readingCopyTip,
                  label: s.copyContentText,
                  icon: MpIcons.doc,
                  kind: ButtonKind.quiet,
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: reading));
                    if (mounted) m.view.show.say(StatusNote(Note.editor, arg: s.slidesCopied));
                  },
                ),
              ],
            ),
          ],
        ),
        if (m.card.hasPlaceholder() && widget.editable)
          MpButton(
            tooltip: s.readingPrepareTip,
            label: s.planPrepareReading,
            icon: MpIcons.pencil,
            kind: ButtonKind.primary,
            onPressed: () =>
                m.view.prepareReading((planId: m.target.planId, itemId: m.card.id, name: m.card.placeholder), reading),
          ),
      ],
    );
  }
}
