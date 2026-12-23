import 'dart:async';

import 'package:fixnum/fixnum.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide Element;

import '../api/client.dart' show CoreError;
import '../api/pb/api.pb.dart' hide Action, Align;
import '../design/dialog.dart' show confirm;
import '../design/icons.dart';
import '../design/layout.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../editors/fields.dart' show SlidePager;
import '../editors/look_editor.dart' show ownLayout, slideOutput, presetLabel, outputCue;
import '../editors/output_preview.dart' show CardLayoutLink, OutputPreview;
import '../editors/slide_canvas.dart';
import '../l10n/strings.dart';
import '../plan/plan.dart' show FindingKind, PlanController;
import '../show/keys.dart';
import '../settings/fields.dart' show ChoiceMenu, CommitField;
import '../settings/setup.dart';
import '../show/air_pane.dart' show Monitor, programScreen, liveOutputName;
import '../show/media_preview.dart' show LibraryPosters;
import '../show/output_status.dart' show screenLabel;
import '../show/playlist_pane.dart' show Watch, MpActionMenu, ObjectAction;
import '../show/slide_selection.dart';
import '../show/previews.dart';
import '../show/slide_tile.dart';
import '../state/show.dart' show Doc;
import '../state/slides.dart';
import 'edit_controller.dart';
import 'lyrics.dart';
import 'paste.dart' show lyricReferenceMessage;
import 'lyric_tools.dart';
import 'lyric_languages.dart' show LyricLanguagesPane;
import 'song_order.dart';

/// Columns of the Edit workspace per layout class (prototype: 280 | 680 | the rest; standard narrows the
/// sides; compact hides the groups).
(double, double?, double?) editColumns(LayoutClass lc) => switch (lc.width) {
  WidthClass.compact => (0, null, 420),
  WidthClass.standard => (276, null, 440),
  _ => (304, 688, null),
};

/// Edited cards, explicit slide cues, and stage assignments can each supersede
/// the default for a song. Offer only the editor which controls this preview.
Widget? lyricLayoutAction(BuildContext context, S s, SetupController setup, ScreenInfo on, Presentation p,
    SlideRef ref, PresentationItem? item, {required bool private, required void Function(String, int, String?) openLayout}) {
  final output = slideOutput(setup, p, item ?? PresentationItem(), ref.slide, on.id);
  final name = on.stage ? output.stage?.name : output.look?.name;
  final catalog = setup.looks.value!;
  final preset = ownLayout(item) ? null :
      catalog.looks.where((l) => !l.archived && l.name.isNotEmpty && l.name == name).firstOrNull?.name;
  if (!private && preset == null) return null;
  final compact = MpTheme.of(context).textScale > 1.15 || MediaQuery.sizeOf(context).width < 1180;
  if (private && preset == null) {
    return MpButton(label: compact ? s.outputLayout : s.layoutEditCard, icon: MpIcons.pencil,
      kind: ButtonKind.quiet, tooltip: compact ? s.outputLayoutTip : s.layoutEditCardTip, onPressed: () => openLayout(on.id, ref.index, null));
  }
  return MpActionMenu(label: s.layoutEditCard, icon: MpIcons.pencil, alignRight: true,
    trigger: (focus, toggle) => MpButton(label: compact ? s.outputLayout : s.layoutEditCard,
      trailingIcon: MpIcons.chevron, focusNode: focus, tooltip: compact ? s.outputLayoutMenuTip : s.inspectorAppearanceTip,
      kind: ButtonKind.quiet, onPressed: toggle),
    items: (close) => [
      if (private) MpButton(tooltip: s.layoutOpenTip, label: s.layoutOpen, icon: MpIcons.pencil, kind: ButtonKind.ghost, expand: true,
        onPressed: () { close(); openLayout(on.id, ref.index, null); }),
      if (preset != null) ...[
        MpButton(label: s.layoutEditPreset(presetLabel(s, preset)), icon: MpIcons.layers, kind: ButtonKind.ghost,
          wrapLabel: true, maxLabelLines: 2, expand: true, tooltip: s.layoutEditPresetTip(presetLabel(s, preset)),
          onPressed: () { close(); openLayout(on.id, ref.index, preset); }),
        Padding(padding: const EdgeInsets.fromLTRB(MpSpace.s2, 0, MpSpace.s2, MpSpace.s1),
          child: Text(s.inspectorPresetScope, style: MpTheme.of(context).caption)),
      ],
    ]);
}

/// The order, the words and the slides. A card and the library can have different orders.
class EditScreen extends StatefulWidget {
  const EditScreen({
    super.key, required this.edit, required this.previews, required this.editorFocus, required this.onOpen,
    required this.onNewSong, this.onLanguages, this.card, this.setup, this.plan, this.onOpenLayout, this.visible = true,
  });
  final PlanController? plan;
  final SongCard? card;
  final VoidCallback onNewSong;
  final VoidCallback? onLanguages;
  final bool visible;
  final EditController edit;
  final Previews previews;
  final FocusNode editorFocus;
  final ValueChanged<String> onOpen;

  /// The looks and outputs the slide canvas shows a designed slide with; null: no slide canvas.
  final SetupController? setup;
  final void Function(String screen, int page, String? preset)? onOpenLayout;

  @override
  State<EditScreen> createState() => _EditScreenState();
}

class _EditScreenState extends State<EditScreen> {
  ValueNotifier<String?> get _screen => e.previewScreen;
  late final Listenable _previewInputs = Listenable.merge([
    widget.edit.selected,
    widget.edit.orderSection,
    widget.edit.sections,
    widget.edit.model,
    widget.edit.id,
    widget.edit.opening,
    widget.edit.show.lib,
    widget.edit.show.docsVersion,
    ?widget.setup?.looks,
    widget.edit.show.playlistId,
    widget.edit.show.air,
    _screen,
  ]);

  EditController get e => widget.edit;

  @override
  void initState() {
    super.initState();
    _previewInputs.addListener(_queuePreview);
    _queuePreview();
  }

  @override
  void dispose() {
    _previewInputs.removeListener(_queuePreview);
    widget.previews.only.value = null; // the Show monitors come back
    super.dispose();
  }

  @override
  void didUpdateWidget(EditScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible != oldWidget.visible) _queuePreview();
  }

  bool _previewQueued = false;

  // Opening a document sets its ID, model, sections and selection in sequence. The first
  // slide only has a valid index after the sections match the new document.
  void _queuePreview() {
    if (_previewQueued) return;
    _previewQueued = true;
    scheduleMicrotask(() {
      _previewQueued = false;
      if (mounted) _preview();
    });
  }

  ScreenInfo? get _target {
    final lib = e.show.lib.value;
    return lib.screens.where((x) => x.id == _screen.value).firstOrNull ?? programScreen(lib);
  }

  /// The core draws the slide under the cursor offscreen, on the chosen screen, as Space would show it.
  void _preview() {
    if (!widget.visible) {
      widget.previews.only.value = null;
      return;
    }
    // New booths render the editor draft, including a word that has not
    // reached Live yet. Do not also subscribe to a saved, potentially older cue.
    if (widget.setup?.looks.value != null && e.show.core.protocolMinor >= 23) {
      widget.previews.only.value = const [];
      return;
    }
    final id = e.id.value, screen = _target;
    final slide = e.selectedSlideId;
    final target = widget.card;
    final current = target?.current;
    final useCard = target != null && target.planId == e.show.playlistId.value && current?.item != null;
    final index = useCard ? current!.index : null;
    final playing = id == null ? const <SlideRef>[] : e.show.orderOf(index, id);
    // The live order stays latched. Preview the same slide even after it moves in the new order.
    final i = lyricSlideIndex(playing, slide, e.orderSection.value);
    widget.previews.only.value = [
      if (id != null && i >= 0 && screen != null && e.opening.value == null)
        (
          'edit',
          PreviewRequest(
            screenId: screen.id,
            next: [
              LiveCommand(
                goSlide: GoSlide(presentationId: id, index: i, item: index,
                  itemId: useCard ? target.itemId : null),
              ),
            ],
            width: 576,
            height: 324,
            maxFps: 15,
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final lc = LayoutClass.current(context);
    final (left, centre, right) = editColumns(lc);
    final editor = ListenableBuilder(
      listenable: Listenable.merge([e.id, e.opening]),
      builder: (context, _) {
        if (e.opening.value case final pending?) {
          final s = S.of(context);
          return Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(pending.failed ? s.editOpenFailed : s.editOpening, style: t.body, textAlign: TextAlign.center),
              if (pending.failed) ...[
                const SizedBox(height: MpSpace.s3),
                MpButton(tooltip: s.tryAgainTip, label: s.editReflowRetry, onPressed: () => widget.onOpen(pending.id)),
              ],
            ]),
          );
        }
        Widget divider() => Container(width: 1, color: t.c.stroke);
        final setup = widget.setup;
        if (setup != null && e.show.core.protocolMinor >= 23 && e.doc?.hasBibleReference() == true) {
          return Watch([e.model, setup.looks, setup.info, e.show.lib], (context) {
            final doc = e.doc;
            if (doc == null) return const SizedBox.shrink();
            final item = widget.card?.current.item;
            final order = item == null ? slidesInOrder(doc) : Doc(doc, Int64.ZERO).orderForItem(item);
            return Padding(padding: const EdgeInsets.all(MpSpace.s3), child: Column(children: [
              PaneHead(doc.name, meta: doc.name == doc.bibleReference ? null : doc.bibleReference),
              Expanded(child: OutputPreview(key: ValueKey(doc.id), setup: setup, order: order, start: 0,
                screen: _target?.id, look: null, stage: null, expanded: true, title: doc.name,
                content: (doc, item ?? PresentationItem()), background: item?.backgroundPath ?? '',
                segment: widget.card?.segmentMedia, open: null, onSelect: (id, _) => _screen.value = id)),
            ]));
          });
        }
        if (setup != null && e.designed) {
          return SlideCanvasPane(edit: e, setup: setup, item: widget.card?.current.item, segment: widget.card?.segmentMedia, onOpenLayout: widget.onOpenLayout,
            allowPrivate: widget.card?.itemId != null && widget.card?.current.locked == false);
        }
        final song = _isSong(e.doc);
        return ColoredBox(
          color: t.c.bgPanel,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (left > 0 && song) ...[
                SizedBox(
                  width: left,
                  child: SongOrder(song: e.doc!, card: widget.card, editor: e),
                ),
                divider(),
              ],
              _sized(song ? centre : null, _Centre(
                edit: e, focus: widget.editorFocus, onNewSong: widget.onNewSong, onLanguages: widget.onLanguages,
                card: widget.card, compact: song && left == 0,
              )),
              divider(),
              _sized(song ? right : right ?? 580, _SlidesPane(edit: e, focus: widget.editorFocus, card: widget.card, plan: widget.plan, previews: widget.previews,
                setup: setup, openLayout: widget.onOpenLayout, screen: _screen, target: () => _target)),
            ],
          ),
        );
      },
    );
    return ValueListenableBuilder(
      valueListenable: e.edits.conflict,
      child: editor,
      builder: (context, conflict, child) => Column(children: [
        if (conflict != null)
          _ConflictBar(key: ValueKey(conflict), edit: e)
        else
          Watch([e.failure, e.retrying, e.edits.confirming, e.liveDraft, e.show.core.link], (context) {
            final error = e.failure.value;
            if (error == null || e.edits.confirming.value != null) return const SizedBox.shrink();
            final s = S.of(context);
            final connected = e.show.boothConnected;
            final held = e.liveDraft.value;
            final canRetry = connected && !e.show.remoteReadOnly && !held && (e.edits.hasBufferedChanges || e.retrying.value);
            return EditBar(
              lead: MpIcon(MpIcons.err, color: t.c.err),
              text: !connected ? (held ? s.quickLyricsOffline : s.editNotSaved) :
                  e.show.remoteReadOnly ? s.webControlRequestHint :
                  error.code == ErrorCode.ERROR_CODE_SAVE_FAILED ? s.editSaveFailed :
                  error.code == ErrorCode.ERROR_CODE_CORE_UNAVAILABLE ? s.outputUnconfirmed :
                  s.editRefused(error.message),
              actions: [
                // A held draft can only go through the existing Live approval buttons.
                if (canRetry) MpButton(tooltip: s.retrySaveTip, label: s.rdRetryName, icon: MpIcons.reset, busy: e.retrying.value, onPressed: e.retrySave),
              ],
            );
          }),
        Expanded(child: KeyedSubtree(key: ValueKey(e.reloadVersion), child: child!)),
      ]),
    );
  }
}

class _ConflictBar extends StatefulWidget {
  const _ConflictBar({super.key, required this.edit});
  final EditController edit;

  @override
  State<_ConflictBar> createState() => _ConflictBarState();
}

class _ConflictBarState extends State<_ConflictBar> {
  bool _loading = false, _failed = false;

  Future<void> _resolve(bool mine) async {
    final edit = widget.edit;
    final conflict = edit.edits.conflict.value;
    if (conflict == null || _loading) return;
    final s = S.of(context);
    final accepted = await confirm(Overlay.of(context),
      title: mine ? s.editReplaceBooth : s.editDiscardDraft,
      body: mine ? s.editReplaceEffect : s.editDiscardEffect,
      keep: s.editCancel,
      act: mine ? s.editReplaceAction : s.outputLoadLatest, destructive: true,
    );
    if (!mounted || !accepted || edit.edits.conflict.value != conflict || !edit.show.boothConnected ||
        (mine && edit.show.remoteReadOnly)) {
      return;
    }
    if (mine) {
      await edit.edits.overwrite(conflict.id);
    } else {
      setState(() => _loading = true);
      final loaded = await edit.reloadConflict();
      if (mounted) setState(() { _failed = !loaded; _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final show = widget.edit.show;
    return Watch([show.air, show.core.link], (context) {
      final air = show.air.value;
      final connected = show.boothConnected;
      final canResolve = connected && !_loading;
      return EditBar(
        lead: connected && air.presentationId == widget.edit.id.value && air.slide != null
            ? const OnAirTag()
            : MpIcon(MpIcons.warn, color: MpTheme.of(context).c.warn),
        text: !connected ? s.lostBanner : _failed ? s.editReloadFailed : s.editConflict,
        actions: [
          MpButton(tooltip: s.useBoothVersionTip, label: s.editUseBooth, busy: _loading, onPressed: canResolve ? () => _resolve(false) : null),
          MpButton(tooltip: s.useMyVersionTip, label: s.editUseMine, onPressed: canResolve && !show.remoteReadOnly ? () => _resolve(true) : null),
        ],
      );
    });
  }
}

bool _isSong(Presentation? p) => isSongLibrary(p?.library);

Widget _sized(double? width, Widget child) =>
    width == null ? Expanded(child: child) : SizedBox(width: width, child: child);

/// A pane title with a quiet note after it.
class PaneHead extends StatelessWidget {
  const PaneHead(this.title, {super.key, this.meta, this.trailing, this.action});
  final String title;
  final String? meta;
  final Widget? trailing, action;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(MpSpace.s3, MpSpace.s2, MpSpace.s3, MpSpace.s1),
      child: Row(
        children: [
          Expanded(child: action ?? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Semantics(header: true, child: Text(title, style: t.bodyStrong)),
            if (meta?.isNotEmpty == true)
              MpTooltip(message: meta!, child: Text(meta!, style: t.caption, maxLines: 2, overflow: TextOverflow.ellipsis)),
          ])),
          if (trailing != null) const SizedBox(width: MpSpace.s1),
          ?trailing,
        ],
      ),
    );
  }
}

/// Edits and their review stay together. The other column is for the slide preview.
class _Centre extends StatelessWidget {
  const _Centre({required this.edit, required this.focus, required this.onNewSong, this.onLanguages, required this.compact, this.card});
  final bool compact;
  final SongCard? card;
  final EditController edit;
  final FocusNode focus;
  final VoidCallback onNewSong;
  final VoidCallback? onLanguages;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final c = edit.show;
    return Watch([edit.model, c.air, c.core.link, edit.failure, edit.edits.confirming, edit.edits.conflict,
        edit.liveDraft, edit.edits.applying], (context) {
      final p = edit.doc;
      if (p == null) {
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  s.editNothing(keyName(Keys.edit)),
                  style: t.body.copyWith(color: t.c.text2),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: MpSpace.s3),
                MpButton(tooltip: s.createSongTip, label: s.editNewSong, icon: MpIcons.plus, onPressed: onNewSong),
              ],
            ),
          ),
        );
      }
      final song = _isSong(p);
      final held = edit.edits.confirming.value;
      final onAir = c.air.value.presentationId == p.id && c.air.value.slide != null;
      final pending = edit.liveDraft.value;
      final revised = onAir && !pending && c.air.value.revisedSlide != null;
      final correction = edit.correctionOnAir;
      final applying = edit.edits.applying.value;
      final changesLive = pending && edit.liveDraftOnAir;
      final canDefer = changesLive && edit.canSaveForNextTake;
      final canApprove = c.boothConnected && !c.remoteReadOnly && !applying;
      final name = _Title(edit: edit, key: ValueKey(p.id));
      final title = song && !edit.pictures
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              name,
              Padding(padding: const EdgeInsets.only(left: MpSpace.s0), child: Row(children: [
                Flexible(flex: 2, child: MpTooltip(message: s.lyricSourceHint, child: Text(card == null ? s.lyricsLibraryScope : s.lyricsSharedScope,
                    style: t.caption, overflow: TextOverflow.ellipsis))),
                if (!pending && correction == null && edit.failure.value == null && edit.edits.conflict.value == null)
                  Text('  ·  ', style: t.caption),
                Flexible(child: _SaveState(edit: edit)),
              ])),
            ])
          : Row(children: [
              MpIcon(p.library == 'Ayat' ? MpIcons.book : MpIcons.text, color: t.c.text2),
              const SizedBox(width: MpSpace.s1),
              Expanded(child: name),
              const SizedBox(width: MpSpace.s1),
              ConstrainedBox(constraints: BoxConstraints(maxWidth: 144 * t.textScale), child: _SaveState(edit: edit)),
            ]);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3, vertical: MpSpace.s2),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.c.strokeSubtle))),
            child: song && !edit.pictures
                ? _SavedLyricFit(
                    key: ValueKey(p.id), edit: edit, presentationId: p.id, title: title, card: card,
                    onLanguages: onLanguages != null && LyricLanguagesPane.canOpen(p) ? onLanguages : null,
                    order: !compact ? null : CompactSongOrder(builder: (close) =>
                      SongOrder(song: p, card: card, editor: edit, onClose: close)),
                  )
                : title,
          ),
          if ((onAir || pending) && edit.edits.conflict.value == null && held == null)
            EditBar(
              lead: !c.boothConnected ? MpIcon(MpIcons.warn, color: t.c.warn) :
                  canDefer ? const MpIcon(MpIcons.pencil) :
                  revised ? Tag(s.slideNewPage, kind: TagKind.warn) :
                  (pending ? changesLive : onAir) ? const OnAirTag() : const MpIcon(MpIcons.song),
              text: !c.boothConnected ? s.webLastData : c.remoteReadOnly ? s.webControlRequestHint :
                  canDefer ? s.liveLyricsDraft :
                  pending ? (changesLive ? s.liveLyricsPending : s.liveLyricsOffAir) :
                  revised ? s.cardDisplayNext :
                  correction != null ? (correction ? s.liveLyricsOnAir : s.editSaved) :
                  song ? s.liveLyricsProtected : s.editOnAir,
              reserveActions: song,
              actions: pending ? [
                MpButton(tooltip: changesLive ? s.liveLyricsApplyTip : s.liveLyricsSaveTip, 
                  label: changesLive ? s.liveLyricsApply : s.liveLyricsSave,
                  icon: changesLive ? MpIcons.broadcast : MpIcons.check,
                  kind: ButtonKind.primary,
                  busy: applying && !edit.edits.applyingForNextTake, strong: true,
                  onPressed: !canApprove ? null : () {
                    if (changesLive == edit.liveDraftOnAir) edit.applyLiveDraft();
                  },
                ),
                if (canDefer)
                  MpButton(label: s.liveLyricsDefer, tooltip: s.liveLyricsDeferHint,
                    kind: ButtonKind.quiet, busy: applying && edit.edits.applyingForNextTake,
                    onPressed: canApprove ? () => edit.applyLiveDraft(forNextTake: true) : null),
                MpButton(tooltip: s.cancelDraftTip, label: s.editCancel, kind: ButtonKind.quiet, onPressed: applying ? null : edit.cancelLiveDraft),
              ] : const [],
            ),
          if (held != null && held.id == p.id)
            EditBar(
              lead: MpIcon(MpIcons.warn, color: t.c.warn),
              text: s.editMeaning(held.changes.map((m) => s.editChange(m.before, m.after)).join(', ')),
              actions: [
                MpButton(tooltip: s.keepChangeTip, label: s.editKeepChange, onPressed: edit.keepChange),
                MpButton(tooltip: s.putBackTip, label: s.editPutBack, strong: true, onPressed: () => edit.putBack(held.changes)),
              ],
            ),
          Expanded(
            child: edit.pictures && !pending
                ? Padding(
                    padding: const EdgeInsets.all(MpSpace.s4),
                    child: Text(s.editPictures, style: t.body.copyWith(color: t.c.text2)),
                  )
                : LyricsEditor(
                    controller: edit.field,
                    readOnly: applying,
                    focus: focus,
                    name: song ? s.editLyrics : s.editSlides,
                    onAcceptOrNext: edit.acceptOrNext,
                    undoCorrection: (when: () => edit.justCorrected, run: edit.undoCorrections),
                  ),
          ),
          if (song && !edit.pictures)
            Watch([edit.suggestions, edit.recent], (_) =>
              (edit.explicitLyricReview && edit.suggestions.value.isNotEmpty) ||
                  (edit.suggestions.value.isEmpty && edit.recent.value.isEmpty)
                  ? const SizedBox.shrink() : _SpellingLine(edit: edit)),
        ],
      );
    });
  }
}

/// A bar over the lyrics for a state that lasts (on air; a change waiting for the operator's choice).
/// A message above the open document, with the actions that settle it.
class EditBar extends StatelessWidget {
  const EditBar({super.key, required this.lead, required this.text, this.actions = const [], this.reserveActions = false});
  final bool reserveActions;
  final Widget lead;
  final String text;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(MpSpace.s3, reserveActions ? MpSpace.s0 : MpSpace.s2, MpSpace.s3, 0),
      child: Semantics(
        liveRegion: true,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: MpSpace.s2, vertical: MpSpace.s1),
          decoration: BoxDecoration(
            color: reserveActions && actions.isEmpty ? null : t.c.bgRaised,
            border: Border.all(color: reserveActions && actions.isEmpty ? const Color(0x00000000) : t.c.stroke),
            borderRadius: BorderRadius.circular(MpRadius.control),
          ),
          child: LayoutBuilder(builder: (_, bounds) {
            final message = Row(children: [
              lead,
              const SizedBox(width: MpSpace.s2),
              Expanded(child: Text(text, style: reserveActions && actions.isEmpty ? t.caption : t.body)),
            ]);
            if (actions.isEmpty) {
              // Keep the caret under the pointer when the first key reveals Apply.
              return reserveActions ? ConstrainedBox(
                constraints: BoxConstraints(minHeight: t.height(MpHeight.control)), child: message,
              ) : message;
            }
            final controls = Wrap(alignment: WrapAlignment.end, spacing: MpSpace.s1, runSpacing: MpSpace.s1,
              children: actions);
            if (bounds.maxWidth < 520 * t.textScale) {
              return Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                message, const SizedBox(height: MpSpace.s1), controls,
              ]);
            }
            return Row(children: [Expanded(child: message), const SizedBox(width: MpSpace.s1), controls]);
          }),
        ),
      ),
    );
  }
}

/// The presentation's name, edited in place; sent when the field is left or Enter is pressed.
class _Title extends StatefulWidget {
  const _Title({super.key, required this.edit});
  final EditController edit;

  @override
  State<_Title> createState() => _TitleState();
}

class _TitleState extends State<_Title> {
  bool _editing = false;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final name = widget.edit.doc?.name ?? '';
    final song = _isSong(widget.edit.doc);
    final label = song ? s.lyricSourceName : s.editName;
    if (_editing) {
      return CommitField(
        name: label, value: name, autofocus: true,
        check: (value) => value.isEmpty ? label : null,
        onCancel: () => setState(() => _editing = false),
        onCommit: (value) {
          setState(() => _editing = false);
          widget.edit.rename(value);
        },
      );
    }
    return Pressable(
      semanticLabel: '$label, $name', onPressed: () => setState(() => _editing = true),
      builder: (context, st) => FocusRing(
        show: st.focused,
        child: Container(
          alignment: Alignment.centerLeft,
          constraints: BoxConstraints(minHeight: t.height(MpHeight.control)),
          padding: const EdgeInsets.symmetric(horizontal: MpSpace.s0),
          decoration: BoxDecoration(
            color: st.hovered ? t.c.bgControlHover : null,
            borderRadius: BorderRadius.circular(MpRadius.control),
          ),
          child: MpTooltip(
            message: song ? '$label · $name\n${s.lyricSourceHint}' : name, onlyWhenClipped: !song,
            excludeFromSemantics: true,
            child: Row(children: [
              Flexible(child: Text(name, semanticsLabel: '', style: t.subtitle, maxLines: 2, overflow: TextOverflow.ellipsis)),
              if (song) ...[
                const SizedBox(width: MpSpace.s1),
                MpIcon(MpIcons.pencil, color: st.hovered || st.focused ? t.c.text1 : t.c.text3, size: 14),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

class _SaveState extends StatelessWidget {
  const _SaveState({required this.edit});
  final EditController edit;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    return Watch([edit.edits.busy, edit.failure, edit.edits.confirming, edit.edits.conflict, edit.liveDraft, edit.show.air], (context) {
      if (edit.edits.conflict.value != null || edit.failure.value != null) return const SizedBox.shrink();
      // The bar above the words says where the correction is.
      if (edit.liveDraft.value || edit.correctionOnAir != null) {
        return Visibility(visible: false, maintainSize: true, maintainAnimation: true, maintainState: true,
          child: Text(s.editSaved, style: t.caption));
      }
      if (edit.edits.confirming.value != null) return Text(s.editHeld, style: t.caption.copyWith(color: t.c.text1));
      return Text(edit.edits.busy.value ? s.editSaving : s.editSaved, style: t.caption);
    });
  }
}

/// The lyric text: 16/26 epx, as the prototype. Esc gives the keys back; Alt+Enter accepts the
/// spelling suggestion under the cursor or goes to the next one. Desktop mouse selection (click, drag,
/// double click for a word, Shift+click) comes from the selection gesture builder.
class LyricsEditor extends StatefulWidget {
  const LyricsEditor({
    super.key,
    required this.controller,
    required this.focus,
    required this.name,
    this.onAcceptOrNext,
    this.hint,
    this.undoCorrection,
    this.onWholePaste,
    this.onEscape,
    this.readOnly = false,
  });
  final bool readOnly;
  final TextEditingController controller;
  final FocusNode focus;
  final String name;
  final String? hint;
  final VoidCallback? onAcceptOrNext;
  final VoidCallback? onWholePaste;
  final VoidCallback? onEscape;

  /// Ctrl+Z goes to the core while [when] holds (right after the core corrected a word), else to the
  /// field's own undo.
  final ({bool Function() when, VoidCallback run})? undoCorrection;

  @override
  State<LyricsEditor> createState() => _LyricsEditorState();
}

class _LyricsEditorState extends State<LyricsEditor> implements TextSelectionGestureDetectorBuilderDelegate {
  @override
  final editableTextKey = GlobalKey<EditableTextState>();
  late final ScrollController _scroll = ScrollController(initialScrollOffset: switch (widget.controller) {
    LyricsField field => field.scrollOffset, _ => 0,
  })..addListener(() {
    if (widget.controller case final LyricsField field) {
      field.scrollOffset = _scroll.offset;
      field.scrolled?.call();
    }
  });
  @override
  bool get forcePressEnabled => false;
  @override
  bool get selectionEnabled => true;
  late final _gestures = TextSelectionGestureDetectorBuilder(delegate: this);

  @override
  void initState() {
    super.initState();
    widget.focus.addListener(_rebuild);
    widget.controller.addListener(_rebuild);
    if (widget.controller case final LyricsField field) field.reveal = _reveal;
  }

  @override
  void dispose() {
    widget.focus.removeListener(_rebuild);
    widget.controller.removeListener(_rebuild);
    // A width change can mount the replacement editor before this one disposes.
    if (widget.controller case final LyricsField field when field.reveal == _reveal) field.reveal = null;
    _scroll.dispose();
    super.dispose();
  }

  void _rebuild() => setState(() {});

  Future<void> _reveal() async {
    // Focus can start a separate scroll to just the caret. Follow it so the whole
    // selected slide stays in view, including its last line in a short window.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || !_scroll.hasClients) return;
    final box = editableTextKey.currentState?.renderEditable;
    final selection = widget.controller.selection;
    if (box == null || !selection.isValid || !box.hasSize) return;
    final caret = box.getLocalRectForCaret(selection.extent);
    final view = _scroll.position;
    final top = (view.pixels + caret.top - 2 * caret.height).clamp(0.0, view.maxScrollExtent);
    if (MpTheme.of(context).reducedMotion) {
      _scroll.jumpTo(top);
    } else {
      _scroll.animateTo(top, duration: MpMotion.durMenu, curve: MpMotion.easeOut);
    }
  }

  Future<void> _paste(PasteTextIntent intent) async {
    final before = widget.controller.value;
    final whole = before.text.trim().isEmpty ||
        (before.selection.start == 0 && before.selection.end == before.text.length);
    try {
      await editableTextKey.currentState?.pasteText(intent.cause);
    } catch (error, stack) {
      FlutterError.reportError(FlutterErrorDetails(
        exception: error, stack: stack, context: ErrorDescription('while pasting lyrics'),
      ));
      return;
    }
    if (mounted && whole && widget.controller.text != before.text) widget.onWholePaste?.call();
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    fieldNames[widget.focus] = widget.name;
    ensureEditorFont(widget.controller.text);
    final c = widget.controller;
    if (c is LyricsField) {
      c.suggestionStyle = TextStyle(
        decoration: TextDecoration.underline,
        decorationStyle: TextDecorationStyle.wavy,
        decorationColor: t.c.warn,
        decorationThickness: 2.5,
      );
      c.correctedStyle = TextStyle(
        decoration: TextDecoration.underline,
        decorationStyle: TextDecorationStyle.dotted,
        decorationColor: t.c.text3,
        decorationThickness: 2,
      );
      c.headerStyle = TextStyle(color: t.c.text2, fontWeight: MpFont.wStrong);
      c.activeHeaderStyle = c.headerStyle.copyWith(color: t.c.accent);
    }
    final style = t.body.copyWith(fontSize: 16, height: 26 / 16);
    final undo = widget.undoCorrection;
    return Shortcuts(
      shortcuts: {
        if (undo != null) Keys.undo: const _CoreUndoIntent(),
      },
      child: Actions(
        actions: {
          if (undo != null) _CoreUndoIntent: _CoreUndo(undo.when, undo.run),
          if (widget.onWholePaste != null && !widget.readOnly)
            PasteTextIntent: CallbackAction<PasteTextIntent>(onInvoke: (intent) {
              unawaited(_paste(intent));
              return null;
            }),
        },
        child: _keys(context, style, c),
      ),
    );
  }

  Widget _keys(BuildContext context, TextStyle style, TextEditingController c) {
    final t = MpTheme.of(context);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): widget.onEscape ?? widget.focus.unfocus,
        if (widget.onAcceptOrNext != null)
          Keys.acceptSuggestion: widget.onAcceptOrNext!,
      },
      child: Semantics(
        enabled: !widget.readOnly,
        label: widget.name,
        onTap: widget.readOnly ? null : widget.focus.requestFocus,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: widget.readOnly ? null : widget.focus.requestFocus,
          child: Container(
            margin: const EdgeInsets.all(MpSpace.s2),
            padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3, vertical: MpSpace.s2),
            decoration: BoxDecoration(
              color: widget.focus.hasFocus ? t.c.bgRaised : null,
              border: Border.all(color: widget.focus.hasFocus ? t.c.selectStroke : t.c.stroke),
              borderRadius: BorderRadius.circular(MpRadius.control),
            ),
            child: Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.none, // The active slide marker extends into the field padding.
              children: [
                if (c.text.isEmpty && widget.hint != null)
                  IgnorePointer(
                    child: Text(widget.hint!, style: style.copyWith(color: t.c.text3)),
                  ),
                if (c case LyricsField(activeSlide: final range?))
                  Positioned.fill(left: -MpSpace.s2, right: -MpSpace.s2, child: IgnorePointer(
                    child: CustomPaint(painter: _SlideMarker(
                      editableTextKey, range, _scroll, t.c.accent, t.c.accentTint,
                    )),
                  )),
                _gestures.buildGestureDetector(
                  behavior: HitTestBehavior.opaque,
                  child: EditableText(
                    key: editableTextKey,
                    autofillHints: null,
                    scrollController: _scroll,
                    controller: c,
                    readOnly: widget.readOnly,
                    focusNode: widget.focus,
                    style: style,
                    cursorColor: t.c.text1,
                    backgroundCursorColor: t.c.text4,
                    selectionColor: t.c.accentTint,
                    maxLines: null,
                    expands: true,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    rendererIgnoresPointer: true,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Track the actual caret geometry, including soft wraps, without inserting
/// characters into the source or shifting the selection when scrolling.
class _SlideMarker extends CustomPainter {
  _SlideMarker(this.editor, this.range, ScrollController scroll, this.accent, this.tint)
      : super(repaint: scroll);
  final GlobalKey<EditableTextState> editor;
  final TextRange range;
  final Color accent, tint;

  @override
  void paint(Canvas canvas, Size size) {
    final editable = editor.currentState?.renderEditable;
    if (editable == null || !editable.hasSize || range.end > editable.plainText.length) return;
    final first = editable.getLocalRectForCaret(TextPosition(offset: range.start));
    final last = editable.getLocalRectForCaret(TextPosition(offset: range.end, affinity: TextAffinity.upstream));
    if (last.bottom < 0 || first.top > size.height) return;
    final rect = Rect.fromLTRB(0, first.top - 3, size.width, last.bottom + 3);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(MpRadius.control)),
      Paint()..color = tint.withValues(alpha: .09));
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTRB(0, first.top, 3, last.bottom), const Radius.circular(2)),
      Paint()..color = accent);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SlideMarker old) => old.range != range || old.editor != editor ||
      old.accent != accent || old.tint != tint;
}

class _CoreUndoIntent extends Intent {
  const _CoreUndoIntent();
}

class _CoreUndo extends Action<_CoreUndoIntent> {
  _CoreUndo(this.when, this.run);
  final bool Function() when;
  final VoidCallback run;

  @override
  bool isEnabled(_CoreUndoIntent intent) => when();

  @override
  Object? invoke(_CoreUndoIntent intent) {
    run();
    return null;
  }
}

/// One line under the lyrics: the suggestion or the correction under the cursor with its buttons, else
/// how many suggestions are underlined. Empty when there is nothing (dark cockpit).
class _SpellingLine extends StatelessWidget {
  const _SpellingLine({required this.edit});
  final EditController edit;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    return Container(
      constraints: BoxConstraints(minHeight: t.height(MpHeight.row) + MpSpace.s1),
      padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3, vertical: MpSpace.s0),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: t.c.strokeSubtle)),
      ),
      child: Watch([edit.field, edit.suggestions, edit.recent], (context) {
        final here = edit.atCursor;
        final List<Widget> row;
        if (here != null && here.$2) {
          final word = here.$1;
          final checkOnly = word.before == word.after;
          row = [
            MpIcon(MpIcons.warn, color: t.c.warn),
            const SizedBox(width: MpSpace.s1),
            Expanded(
              child: Text(
                checkOnly ? s.planFindSpellingUnsure(word.before) : s.editSuggestion(word.before, word.after),
                style: t.body,
                maxLines: 2,
              ),
            ),
            if (!checkOnly) ...[
              MpButton(icon: MpIcons.check, tooltip: s.acceptSuggestionTip, keys: keyName(Keys.acceptSuggestion), onPressed: () => edit.accept(word)),
              const SizedBox(width: MpSpace.s1),
            ],
            MpButton(icon: MpIcons.x, tooltip: s.keepTypedTip, onPressed: () => edit.keepTyped(word)),
          ];
        } else if (here != null) {
          row = [
            Expanded(
              child: Text(
                s.editCorrected(here.$1.before, here.$1.after),
                style: t.body,
                maxLines: 2,
              ),
            ),
            MpButton(icon: MpIcons.reset, tooltip: s.undoSpellingTip, onPressed: () => edit.undoCorrection(here.$1)),
          ];
        } else if (edit.suggestions.value.isNotEmpty) {
          row = [
            Expanded(
              child: Text(
                s.editSuggestions(edit.suggestions.value.length, keyName(Keys.acceptSuggestion)),
                style: t.caption,
                maxLines: 2,
              ),
            ),
            MpButton(icon: MpIcons.arrowDown, tooltip: s.editSuggestions(edit.suggestions.value.length, keyName(Keys.acceptSuggestion)), onPressed: edit.jumpToSuggestion),
          ];
        } else {
          row = const [];
        }
        return Row(children: row);
      }),
    );
  }
}

/// Drafts and saved songs use the same preview. The number is the position
/// in this arrangement, independent of what is currently live.
class LyricPreviewHead extends StatelessWidget {
  const LyricPreviewHead({super.key, required this.screens, required this.screen, required this.select,
    required this.order, required this.page, required this.onPage, this.layout, this.draft = false});
  final List<ScreenInfo> screens;
  final ScreenInfo screen;
  final ValueChanged<String> select;
  final List<SlideRef> order;
  final int page;
  final ValueChanged<int> onPage;
  final Widget? layout;

  /// The picture shows words that are not on the screens yet.
  final bool draft;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    String name(ScreenInfo screen) => liveOutputName(s, screen);
    final reading = order.elementAtOrNull(page)?.reading;
    return PaneHead(s.editPreviewAs, trailing: layout, action: LayoutBuilder(builder: (context, box) {
      return Row(children: [
        Flexible(child: screens.length < 2
          ? Text(name(screen), style: t.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis)
          : ConstrainedBox(constraints: BoxConstraints(maxWidth: 240 * t.textScale), child: ChoiceMenu<String>(
              label: s.editPreviewAs, icon: MpIcons.monitor, values: [for (final x in screens) (x.id, name(x))],
              selected: screen.id, onSelect: select))),
        if (draft) ...[const SizedBox(width: MpSpace.s2), Tag(s.liveDraftPreview, kind: TagKind.warn)],
        if (page >= 0 && order.length > 1 && box.maxWidth >= (draft ? 420 : 280) * t.textScale) ...[
          const SizedBox(width: MpSpace.s2),
          SlidePager(order: order, count: order.length, index: page, compact: reading == null, select: onPage,
            label: reading == null ? null : s.readingPosition(reading.page, reading.part, order[page].group.slides.length)),
        ],
      ]);
    }));
  }
}

/// The slides the text makes, live as typed, and the slide under the cursor on the chosen screen: the
/// core's own drawing where the app has textures, else its words on the mat.
class _SlidesPane extends StatelessWidget {
  const _SlidesPane({required this.edit, required this.focus, required this.card, required this.plan, required this.previews, required this.screen,
    required this.target, required this.setup, required this.openLayout});
  final FocusNode focus;
  final PlanController? plan;
  final SetupController? setup;
  final void Function(String screen, int page, String? preset)? openLayout;
  final SongCard? card;
  final EditController edit;
  final Previews previews;
  final ValueNotifier<String?> screen;
  final ScreenInfo? Function() target;

  // A chorus can occur twice under different looks. Only reuse measurements
  // for this exact card, occurrence and output. Never estimate from text length.
  Set<(int?, String)> _wraps(Presentation song, int? item, ScreenInfo? on) {
    if (item == null || on == null || on.stage || edit.edits.busy.value || edit.failure.value != null) return const {};
    final run = plan?.currentCheck;
    if (run == null || run.error != null || run.filesOnly || run.playlistId != card?.planId ||
        run.presentations[song.id] == null || run.presentations[song.id] != edit.edits.savedRevision(song.id)) {
      return const {};
    }
    return {
      for (final f in run.findings ?? const [])
        if (f.kind == FindingKind.wrap && f.item == item && f.screen == on.name) (f.slide, f.slideId),
    };
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final lc = LayoutClass.current(context);
    return Watch([edit.sections, edit.selected, edit.model, edit.show.lib, edit.show.songOrderVersion, edit.orderSection, screen,
      ?setup?.looks, ?setup?.info, ?plan?.check, ?plan?.playlistId, edit.show.playlistId, edit.show.displayVersion,
      edit.show.core.link, edit.edits.busy, edit.failure, edit.liveDraft], (context) {
      final p = edit.doc;
      if (p == null) return const SizedBox.shrink();
      final lib = edit.show.lib.value;
      final screens = lib.contentScreens;
      final on = target();
      final current = card?.current;
      final preview = edit.show.pendingSongOrder(card?.planId, card?.itemId, p.id);
      final timeline = _slideBindings(edit, p, preview ?? current?.item);
      final tiles = [for (final entry in timeline) entry.tile];
      final chosen = timeline.indexWhere((it) => it.source == edit.selected.value && it.occurrence == edit.orderSection.value);
      final selected = chosen >= 0 ? chosen : timeline.indexWhere((it) => it.source == edit.selected.value);
      final selText = selected < 0 ? '' : tiles[selected].text;
      final layout = setup == null || on == null || selected < 0 || openLayout == null || edit.show.remoteReadOnly ||
          edit.show.core.protocolMinor < 23 || setup!.looks.value == null || (card != null && current?.item == null)
          ? null : lyricLayoutAction(context, s, setup!, on, p, timeline[selected].ref, current?.item,
              private: card?.itemId != null && current?.locked == false, openLayout: openLayout!);
      final booth = setup?.looks.value != null && edit.show.core.protocolMinor >= 23 && on != null;
      final segment = card?.segmentMedia;
      final items = lib.playlist(card?.planId)?.items;
      final cue = !booth || !on.stage || current == null || items == null ? null :
          outputCue(setup!, edit.show.followingCard(items, current.index, segment));
      void select(int index) {
        final part = timeline[index];
        edit.select(part.source, occurrence: part.occurrence);
        focus.requestFocus();
      }
      final wraps = _wraps(p, current?.item == null ? null : current?.index, on);
      bool wrapped(SlideRef tile) => wraps.contains((timeline[tile.index].ref.index, tile.slide.id));
      final affected = wraps.isEmpty ? const <int>[] : [for (final tile in tiles) if (wrapped(tile)) tile.index];
      final here = affected.contains(selected);
      final jump = affected.where((i) => i > selected).firstOrNull ?? affected.firstOrNull;
      final warning = jump == null ? null : Row(children: [
        MpIcon(MpIcons.warn, color: t.c.warn),
        const SizedBox(width: MpSpace.s1),
        Expanded(child: Text(here ? s.editLowerThird : s.editReviewWrap,
          style: t.caption.copyWith(color: t.c.text1), maxLines: 2, overflow: TextOverflow.ellipsis)),
        if (jump != selected) ...[
          const SizedBox(width: MpSpace.s1),
          MpButton(tooltip: s.jumpSlideTip(jump + 1), label: s.slideNumber(jump + 1), trailingIcon: MpIcons.right, kind: ButtonKind.quiet,
            semanticLabel: '${s.editReviewWrap} · ${s.edSlideN(jump + 1, tiles.length)}', onPressed: () => select(jump)),
        ],
      ]);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (booth) LyricPreviewHead(
            screens: screens, screen: on, select: (v) => screen.value = v, page: selected,
            order: tiles, onPage: select, layout: layout, draft: edit.liveDraft.value,
          ) else PaneHead(
            s.editSlides,
            trailing: screens.length < 2
                ? null
                : screens.length > 2 || t.textScale > 1.2 || screens.any((x) => liveOutputName(s, x).length > 11)
                ? SizedBox(width: 194, child: ChoiceMenu<String>(
                    label: s.editPreviewAs, values: [for (final x in screens) (x.id, liveOutputName(s, x))],
                    selected: on?.id, onSelect: (v) => screen.value = v,
                  ))
                : SizedBox(
                    width: 90.0 * screens.length,
                    child: Semantics(
                      label: s.editPreviewAs,
                      child: Segmented<String>(
                        values: [for (final x in screens) (x.id, liveOutputName(s, x))],
                        selected: on?.id,
                        onSelect: (v) => screen.value = v,
                      ),
                    ),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(MpSpace.s3, 0, MpSpace.s3, MpSpace.s1),
            child: Center(
              child: ConstrainedBox(
                // A warning goes under the picture. The picture keeps its width, except in a low window.
                constraints: BoxConstraints(maxWidth: lc.short ? 400 : 576, maxHeight: lc.short ? 225 : 324 + t.height(28)),
                child: booth && selected >= 0 ? OutputPreview(
                  key: ValueKey(p.id), setup: setup!, title: p.name, imageOnly: true,
                  order: [for (final entry in timeline) entry.ref], start: selected,
                  screen: on.id, content: (p, current?.item ?? PresentationItem()), look: null, stage: null,
                  background: current?.item?.backgroundPath ?? '', segment: segment, upcoming: cue,
                  open: layout != null && card?.itemId != null && current?.locked == false
                      ? (id, page) => openLayout!(id, timeline[page].ref.index, null) : null,
                  onSelect: (_, page) => select(page),
                ) : selected < 0 && edit.field.activeSlide != null && _isSong(p)
                    ? AspectRatio(aspectRatio: 16 / 9, child: Center(child: Semantics(liveRegion: true,
                        child: Text(s.lyricNotInOrder, style: t.body, textAlign: TextAlign.center))))
                    : CardLayoutLink(
                  screen: on?.name ?? '',
                  onOpen: layout != null && card?.itemId != null && current?.locked == false && on != null
                      ? () => openLayout!(on.id, timeline[selected].ref.index, null) : null,
                  child: Watch([previews.textures, previews.pictures], (_) => Monitor(
                    text: selText, fallbackLabel: s.liveTextOnly, aspect: previews.aspect('edit', fallback: on?.stage == true ? 4 / 3 : 16 / 9),
                    lines: 6, texture: selected < 0 ? null : previews.textures.value['edit'],
                    picture: selected < 0 ? null : previews.pictures.value['edit'],
                  )),
                ),
              ),
            ),
          ),
          if (warning != null)
            Padding(padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3, vertical: MpSpace.s1), child: warning),
          Expanded(
            child: SlideGrid(
              tiles: tiles, compact: booth,
              columns: lc.wideOrMore ? 3 : 2,
              selected: selected < 0 ? null : selected,
              onPressed: select,
              warn: wraps.isEmpty ? null : wrapped,
            ),
          ),
        ],
      );
    });
  }
}

class _SavedLyricFit extends StatefulWidget {
  const _SavedLyricFit({super.key, required this.edit, required this.presentationId, required this.title, this.order, this.card, this.onLanguages});
  final VoidCallback? onLanguages;
  final SongCard? card;
  final EditController edit;
  final String presentationId;
  final Widget title;
  final Widget? order;

  @override
  State<_SavedLyricFit> createState() => _SavedLyricFitState();
}

class _SavedLyricFitState extends State<_SavedLyricFit> {
  SongProposal? _preview;
  LyricReview? _review;
  String? _previewWords;
  String? _message;
  int _attempt = 0;
  LyricScope? _working;
  bool _applying = false;
  bool _failed = false;
  bool _canceled = false;
  String? _expectedWords;
  bool _resolved = false;
  bool _onlyReference = false;
  bool _checkingWords = false;
  bool _checkingSlides = false;

  @override
  void initState() {
    super.initState();
    widget.edit.onWordDecision = _wordChanged;
  }

  @override
  void dispose() {
    if (widget.edit.onWordDecision == _wordChanged) widget.edit.onWordDecision = null;
    super.dispose();
  }

  bool _matches(String now) => _previewWords == null || now == _previewWords || now == _expectedWords;

  void _wordChanged(Correction word, String before, String expected) {
    if (!mounted || _working != null || _review == null || !_matches(before)) return;
    setState(() {
      _previewWords = before;
      _expectedWords = expected;
      _resolved = true;
      final fit = _preview;
      if (fit != null) {
        if (before != expected) fit.splits.removeWhere((split) => split.slideId == word.slideId);
        fit.baseRevision = widget.edit.edits.savedRevision(widget.presentationId) ?? fit.baseRevision;
      }
    });
  }

  void _focus(Object change) {
    final edit = widget.edit;
    if (change is Correction) {
      edit.showWord(change);
      return;
    }
    final p = edit.doc;
    if (p == null) return;
    var index = 0;
    for (final group in p.groups) {
      for (final slide in textSlides(group)) {
        if (change is LyricSectionRename && group.id == change.groupId ||
            change is LyricSplit && slide.id == change.slideId) {
          edit.select(index);
          return;
        }
        index++;
      }
    }
  }

  Future<void> _resolve(Object change, bool apply) async {
    final edit = widget.edit;
    final id = widget.presentationId;
    final check = _attempt;
    if (_working != null || edit.edits.busy.value || !_matches(edit.field.text) || edit.show.remoteReadOnly) return;
    switch (change) {
      case Correction c:
        await (apply ? edit.accept(c) : edit.keepTyped(c));
      case LyricSectionRename r:
        final before = edit.field.text;
        if (apply) await edit.renameLyricSection(r);
        if (!mounted || check != _attempt || edit.id.value != id || edit.failure.value != null ||
            edit.edits.confirming.value != null) {
          return;
        }
        setState(() {
          _resolved = true;
          _review?.sectionRenames.remove(r);
          if (apply) {
            _previewWords = before;
            _expectedWords = edit.field.text;
            final fit = _preview;
            if (fit != null) fit.baseRevision = edit.edits.savedRevision(id) ?? fit.baseRevision;
          }
        });
      case LyricSplit split:
        final fit = _preview;
        if (fit == null) return;
        if (apply) {
          if (_onAir && !_canSaveBreaksLive) return;
          await _run(LyricScope.slideBreaks, apply: SongProposal(baseRevision: fit.baseRevision, splits: [split]));
        } else {
          setState(() {
            _resolved = true;
            fit.splits.remove(split);
          });
        }
    }
  }

  bool get _onAir => widget.edit.show.air.value.presentationId == widget.presentationId && widget.edit.show.air.value.slide != null;
  bool get _canSaveBreaksLive => widget.edit.show.core.protocolMinor >= 51;

  void _clear() {
    _preview = null;
    _review = null;
    _message = null;
    _previewWords = null;
    _expectedWords = null;
    _failed = _canceled = _resolved = false;
  }

  void _cancel() {
    setState(() {
      ++_attempt;
      _working = null;
      _canceled = true;
      _message = S.of(context).lyricReviewCanceled;
    });
  }

  void _close() {
    setState(_clear);
    widget.edit.showLyricSuggestions(const []);
  }

  Future<void> _run(LyricScope scope, {SongProposal? apply}) async {
    if (_working != null || widget.edit.show.remoteReadOnly) return;
    final s = S.of(context);
    final edit = widget.edit;
    final id = widget.presentationId;
    final before = edit.field.text;
    final token = ++_attempt;
    bool current() => mounted && token == _attempt && edit.id.value == id;
    final wording = scope.wording;
    setState(() {
      if (apply == null) _clear();
      _working = scope;
      _onlyReference = scope == LyricScope.wordingOnly;
      _checkingWords = wording;
      _checkingSlides = scope.screens;
      _applying = apply != null;
    });
    if (apply == null && edit.explicitLyricReview) edit.showLyricSuggestions(const []);
    try {
      await edit.edits.flush();
      if (!current()) return;
      if (edit.edits.busy.value || edit.edits.confirming.value != null || edit.failure.value != null ||
          edit.field.text != before || apply != null && !_matches(before)) {
        _failed = true;
        _message = edit.field.text != before ? s.lyricReviewRerun : s.editFitSavedPending;
        return;
      }
      if (apply != null) {
        if (_onAir && !_canSaveBreaksLive) {
          _message = s.editFitSavedOnAir;
          return;
        }
        final answer = await edit.show.core.request(Request(fitSavedLyrics: FitSavedLyrics(
          presentationId: id, baseRevision: apply.baseRevision, splits: apply.splits,
        )));
        if (!current()) return;
        final revision = answer.done.revision;
        edit.edits.opened(id, revision);
        final ids = apply.splits.map((split) => split.slideId).toSet();
        _preview?.splits.removeWhere((split) => ids.contains(split.slideId));
        _preview?.baseRevision = revision;
        _previewWords = edit.field.text;
        _expectedWords = null;
        _resolved = true;
        _message = s.editFitSavedApplied;
        return;
      }

      // Do not present a partial review when either request lost its connection.
      String? connectionFailure;
      SongProposal? fitted;
      LyricReview? reviewed;
      Future<void> fit() async {
        if (!scope.screens) return;
        try {
          final response = await edit.show.core.request(Request(fitSavedLyrics: FitSavedLyrics(presentationId: id)),
            timeout: const Duration(seconds: 33));
          fitted = response.songProposal.deepCopy();
        } on CoreError catch (e) {
          connectionFailure ??= lyricConnectionMessage(s, e.message);
          fitted = null;
        } finally {
          if (current()) setState(() => _checkingSlides = false);
        }
      }
      Future<void> review() async {
        if (!wording) return;
        try {
          final response = await edit.show.core.request(
            Request(checkLyrics: CheckLyrics(presentationId: id, skipSections: scope != LyricScope.all)),
            timeout: const Duration(seconds: 33),
          );
          reviewed = response.lyricReview.deepCopy();
        } on CoreError catch (e) {
          connectionFailure ??= lyricConnectionMessage(s, e.message);
          reviewed = null;
        } finally {
          if (current()) setState(() => _checkingWords = false);
        }
      }
      await Future.wait([fit(), review()]);
      if (!current()) return;
      if (connectionFailure != null || reviewed?.status == LyricReferenceStatus.LYRIC_REFERENCE_STATUS_UNAVAILABLE) {
        _message = connectionFailure ?? s.lyricReferenceUnavailable;
        _failed = true;
        return;
      }
      final mismatch = fitted != null && reviewed != null && reviewed!.baseRevision != Int64.ZERO &&
          fitted!.baseRevision != Int64.ZERO && reviewed!.baseRevision != fitted!.baseRevision;
      if (edit.field.text != before || edit.edits.busy.value || mismatch) {
        _message = s.lyricReviewRerun;
        _failed = true;
        return;
      }
      if (wording && reviewed != null && edit.show.lib.value.presentations[id]?.lyricsUnchecked == true) {
        await _checked(id, reviewed!, fitted);
        if (!current()) return;
      }
      _preview = fitted;
      _review = reviewed;
      _previewWords = before;
      if (wording) edit.showLyricSuggestions(_review?.suggestions ?? const []);
      if (scope.screens && fitted == null) {
        _message = s.editFitSavedFailed;
        _failed = true;
      }
      if (wording && reviewed == null) {
        _message = _failed ? s.lyricReviewError : s.lyricReviewFailed;
        _failed = true;
      }
    } on CoreError catch (e) {
      if (!current()) return;
      _failed = true;
      _message = switch (e.code) {
        ErrorCode.ERROR_CODE_STALE_REVISION => s.editFitSavedChanged,
        ErrorCode.ERROR_CODE_REJECTED when _onAir && !_canSaveBreaksLive && _applying => s.editFitSavedOnAir,
        _ => wording ? s.lyricReviewFailed : s.editFitSavedFailed,
      };
    } finally {
      if (current()) setState(() => _working = null);
    }
  }

  /// The song was added without internet. Its mark goes once the online check answered. The results
  /// keep their text and follow the new revision. If this fails, the next review tries again.
  Future<void> _checked(String id, LyricReview reviewed, SongProposal? fitted) async {
    final edit = widget.edit;
    try {
      final answer = await edit.show.core.request(Request(editPresentation: EditPresentation(
        id: id, baseRevision: reviewed.baseRevision, ops: [PresentationOp(lyricsChecked: Empty())],
      )));
      final revision = answer.done.revision;
      edit.edits.opened(id, revision);
      reviewed.baseRevision = revision;
      fitted?.baseRevision = revision;
    } on CoreError {
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final edit = widget.edit;
    return Watch([edit.show.air, edit.show.lib, edit.edits.busy, edit.field, edit.suggestions, edit.liveDraft], (context) {
      final busy = _working;
      final canRun = !edit.liveDraft.value && !edit.show.remoteReadOnly && edit.edits.confirming.value == null && edit.edits.conflict.value == null;
      final control = edit.explicitLyricReview
          ? RefineButton(choose: canRun ? _run : null)
          : MpButton(tooltip: s.checkSlideBreaksTip, label: s.editFitSaved, icon: MpIcons.safe, kind: ButtonKind.quiet,
              onPressed: canRun ? () => _run(LyricScope.slideBreaks) : null);
      final translation = widget.onLanguages == null ? null : MpButton(tooltip: s.addTranslationTip, 
        label: s.lyricAddTranslation, icon: MpIcons.plus, kind: ButtonKind.ghost,
        onPressed: canRun ? widget.onLanguages : null,
      );
      final tools = <Widget>[?widget.order, ?translation, control];
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (busy != null) ...[
          widget.title,
          const SizedBox(height: MpSpace.s1),
          LyricProgress(
            activity: _applying ? s.lyricReviewApplyBusy
                : busy == LyricScope.all && !_checkingSlides && _checkingWords ? s.lyricReviewWordsBusy
                : busy == LyricScope.all && !_checkingWords && _checkingSlides ? s.lyricReviewBreaksBusy
                : busy.activity(s),
            cancel: _applying ? null : _cancel,
          ),
        ] else
          LayoutBuilder(builder: (context, bounds) {
            final room = bounds.maxWidth / t.textScale;
            if (room >= 360 + (translation == null ? 0 : 172) + (widget.order == null ? 0 : 140)) {
              return Row(children: [
                Expanded(child: widget.title),
                for (final tool in tools) ...[const SizedBox(width: MpSpace.s1), tool],
              ]);
            }
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              widget.title,
              const SizedBox(height: MpSpace.s1),
              Wrap(alignment: WrapAlignment.spaceBetween, spacing: MpSpace.s1, runSpacing: MpSpace.s0,
                crossAxisAlignment: WrapCrossAlignment.center, children: tools),
            ]);
          }),
        if (busy == null && (_preview != null || _review != null || _message != null)) ...[
          const SizedBox(height: MpSpace.s2),
          _results(context),
        ],
      ]);
    });
  }

  Widget _results(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final edit = widget.edit;
    final proposal = _preview;
    final review = _review;
    final stale = !_matches(edit.field.text);
    final changes = <Object>[
      if (!stale) ...edit.suggestions.value,
      if (!stale) ...?review?.sectionRenames,
      if (!stale) ...?proposal?.splits,
    ];
    final reference = review == null ? null : lyricReferenceMessage(s, review.status);
    final missing = review?.status == LyricReferenceStatus.LYRIC_REFERENCE_STATUS_NO_MATCH;
    final pending = edit.edits.busy.value || edit.edits.confirming.value != null || edit.show.remoteReadOnly;
    final issues = !stale && proposal != null && proposal.fitIssues.isNotEmpty;
    final onAir = _onAir;
    final String note;
    if (stale) {
      note = s.lyricReviewRerun;
    } else if (_message != null) {
      note = _message!;
    } else if (_resolved) {
      note = s.lyricReviewComplete;
    } else if (issues) {
      note = s.editSlides;
    } else if (_onlyReference && !missing && reference != null) {
      note = reference;
    } else if (review == null && proposal != null) {
      note = s.editFitSavedFits;
    } else if (proposal == null && review != null) {
      note = s.lyricReviewWordingDone;
    } else {
      note = s.lyricReviewDone;
    }
    final warning = _failed || stale || issues;
    final song = edit.doc!;
    final details = <String>[
      // Count the slides in this card, including repeats and any range.
      if (proposal != null && !stale && !_resolved && !_failed && review != null && changes.isEmpty)
        '${s.lyricDraftReady(song.groups.length)} · ${s.slides(_slideBindings(edit, song, widget.card?.current.item).length)}',
      if (reference != null && reference != note && !stale) reference,
    ];
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .25),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (changes.isNotEmpty && (!_failed || !_applying))
            LyricDecisions(
              song: song, changes: changes, fit: proposal, word: edit.atCursor?.$1, live: onAir, busy: pending,
              canSaveBreaksLive: _canSaveBreaksLive,
              focus: _focus, decide: _resolve, close: _close, reference: _failed ? _message : missing ? reference : null,
            )
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: MpSpace.s2, vertical: MpSpace.s1),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(MpRadius.control), color: t.c.bgRaised),
              child: Row(children: [
                MpIcon(_canceled ? MpIcons.reset : warning ? MpIcons.warn : MpIcons.check,
                  color: warning ? t.c.warn : _canceled ? t.c.text2 : t.c.accent),
                const SizedBox(width: MpSpace.s2),
                Expanded(child: Semantics(liveRegion: true, child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(note, style: t.bodyStrong),
                    if (details.isNotEmpty)
                      Padding(padding: const EdgeInsets.only(top: MpSpace.s0),
                        child: Text(details.join(' · '), style: t.caption.copyWith(color: t.c.text3))),
                  ],
                ))),
                MpButton(icon: MpIcons.x, tooltip: s.lyricReviewCloseTip, kind: ButtonKind.ghost, onPressed: _close),
              ]),
            ),
          if (issues)
            for (final issue in proposal.fitIssues)
              Padding(
                padding: const EdgeInsets.only(top: MpSpace.s1),
                child: Text(s.editReflowIssue(
                  proposal.presentation.groups.where((g) => g.id == issue.groupId).firstOrNull?.name ?? song.name,
                  issue.screen.isEmpty ? s.editReflowSongBox : screenLabel(s, issue.screen),
                ), style: t.caption.copyWith(color: t.c.warn)),
              ),
        ]),
      ),
    );
  }
}

/// The stage monitor must preview the next slide after this occurrence, even
/// when the exact same chorus appears twice in a row.
int lyricSlideIndex(List<SlideRef> playing, String? id, int? selectedOccurrence) {
  if (id == null) return -1;
  var occurrence = -1, first = -1;
  for (final (i, ref) in playing.indexed) {
    if (occurrence == -1 || ref.group.slides.first.id == ref.slide.id) occurrence++;
    if (ref.slide.id != id) continue;
    if (selectedOccurrence == null || selectedOccurrence == occurrence) return i;
    if (first < 0) first = i;
  }
  return first;
}

/// Repeats share one editable lyric. Tiles follow this card's order and lead back
/// to the unique text source, even when two equally named verses are different.
List<({int source, int occurrence, SlideRef tile, SlideRef ref})> _slideBindings(
  EditController edit, Presentation song, PresentationItem? item,
) {
  final parts = edit.sections.value.expand((s) => s.slides).toList();
  final sources = {for (final (i, slide) in song.groups.expand(textSlides).indexed) slide.id: i};
  final refs = item == null ? slidesInOrder(song) : Doc(song, Int64.ZERO).orderForItem(item);
  final result = <({int source, int occurrence, SlideRef tile, SlideRef ref})>[];
  var occurrence = -1;
  for (final ref in refs) {
    if (occurrence == -1 || ref.group.slides.first.id == ref.slide.id) occurrence++;
    final index = sources[ref.slide.id];
    if (index == null || index >= parts.length) continue;
    final slide = Slide(
      id: ref.slide.id, enabled: ref.slide.enabled,
      elements: [Element(text: TextBox(text: parts[index].text))],
    );
    final box = textBox(ref.slide);
    final draft = box >= 0 && shown(ref.slide.elements[box].text.text) != parts[index].text
        ? (ref.slide.deepCopy()..elements[box].text.text = parts[index].text) : ref.slide;
    // Selection uses the row in the order. Labels count passes through this group.
    result.add((source: index, occurrence: occurrence,
        tile: SlideRef(result.length, slide, ref.group, occurrence: ref.occurrence),
        ref: SlideRef(ref.index, draft, ref.group, occurrence: ref.occurrence)));
  }
  return result;
}

/// Slide tiles in a grid; the selected one has the accent ring the prototype gives it.
class SlideGrid extends StatefulWidget {
  const SlideGrid({super.key, required this.tiles, required this.columns, this.selected, this.onPressed, this.warn,
    this.pictureHeight, this.posters, this.compact = false, this.enlarge = false, this.flush = false});
  /// [flush]: the panel around the grid already has its margin.
  final bool compact, enlarge, flush;
  final LibraryPosters? posters;
  final List<SlideRef> tiles;
  final int columns;
  final double? pictureHeight;
  final int? selected;
  final ValueChanged<int>? onPressed;
  final bool Function(SlideRef)? warn;

  @override
  State<SlideGrid> createState() => _SlideGridState();
}

class _SlideGridState extends State<SlideGrid> {
  final _scroll = ScrollController(keepScrollOffset: false);
  (int?, int, double, double)? _lastSelection;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  // Follow the lyric cursor without snapping a manually scrolled grid back on every keystroke.
  void _follow(int columns, double height, double available) {
    final selection = (widget.selected, columns, height, available);
    if (selection == _lastSelection) return;
    _lastSelection = selection;
    final i = widget.selected;
    if (i == null || i < 0 || i >= widget.tiles.length) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients || _lastSelection != selection) return;
      final p = _scroll.position;
      final top = (i ~/ columns) * (height + (widget.compact ? 0 : MpSpace.s3));
      final bottom = top + height + 2 * MpSpace.s1;
      final offset = top < p.pixels || bottom - top > p.viewportDimension
          ? top : bottom > p.pixels + p.viewportDimension ? bottom - p.viewportDimension : p.pixels;
      if (offset != p.pixels) _scroll.jumpTo(offset.clamp(p.minScrollExtent, p.maxScrollExtent));
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final tiles = widget.tiles, selected = widget.selected, pictureHeight = widget.pictureHeight;
    final onPressed = widget.onPressed, warn = widget.warn;
    return SlideSelection(slides: tiles, builder: (selection) => LayoutBuilder(
      builder: (context, box) {
        const gap = MpSpace.s2;
        final pad = widget.flush ? 0.0 : MpSpace.s3;
        if (widget.compact) {
          // Preserve real line breaks where a flattened cue would hide the next line.
          final twoLines = box.maxWidth < 610 * t.textScale;
          final height = t.height(twoLines ? 44 : 40);
          if (!selection.active) _follow(1, height, box.maxHeight);
          return ListView.builder(
            controller: _scroll, itemExtent: height, itemCount: tiles.length,
            padding: EdgeInsets.symmetric(horizontal: pad, vertical: MpSpace.s1),
            itemBuilder: (_, i) {
              final tile = tiles[i];
              final text = twoLines ? tile.text : tile.text.replaceAll(RegExp(r'\s+'), ' ');
              final ink = tile.enabled ? t.c.text1 : t.c.text3;
              final warning = warn?.call(tile) == true ? S.of(context).editLowerThird : null;
              final picked = selection.active ? selection.contains(i) : selected == i;
              return selection.tile(i, Pressable(key: ValueKey('edit-slide-$i'), selected: picked,
                semanticLabel: [
                  S.of(context).edSlideN(i + 1, tiles.length), tile.partName, text,
                  if (!tile.enabled) S.of(context).slideSkipped, ?warning,
                ].where((part) => part.isNotEmpty).join(', '),
                onPressed: () => selection.press(i, onPressed == null ? null : () => onPressed(i)),
                builder: (context, state) => FocusRing(show: state.focused, child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: MpSpace.s2),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(MpRadius.control),
                    color: state.pressed ? t.c.bgControlPress : picked ? t.c.select : state.hovered ? t.c.bgControl : null),
                  child: ExcludeSemantics(child: Row(children: [
                    SizedBox(width: t.height(30), child: Text('${i + 1}', style: t.caption)),
                    if (tile.color case final color?) MpPartMark(color)
                    else const SizedBox(width: MpPartMark.width),
                    const SizedBox(width: MpSpace.s1),
                    SizedBox(width: t.height(80), child: MpTooltip(message: tile.partName, onlyWhenClipped: true,
                      child: Text(tile.partName, style: t.caption.copyWith(color: ink),
                        maxLines: 1, overflow: TextOverflow.ellipsis))),
                    const SizedBox(width: MpSpace.s1),
                    Expanded(child: MpTooltip(message: tile.text, onlyWhenClipped: true, child: Text(text,
                      style: (picked ? t.bodyStrong : t.body).copyWith(color: ink, height: twoLines ? 1.25 : null),
                      maxLines: twoLines ? 2 : 1, overflow: TextOverflow.ellipsis))),
                    if (warning != null) MpTooltip(message: warning, child: MpIcon(MpIcons.warn, color: t.c.warn)),
                    if (!tile.enabled) MpIcon(MpIcons.eyeOff, color: t.c.text3),
                    if (selection.active) const SizedBox(width: 24),
                  ])),
                ))), actions: [if (onPressed != null) ObjectAction(S.of(context).edPreview, MpIcons.eye, () => onPressed(i))]);
            },
          );
        }
        final columns = ((box.maxWidth - 2 * pad + gap) / (166 * t.textScale + gap)).floor().clamp(1, widget.columns);
        final w = (box.maxWidth - 2 * pad - (columns - 1) * gap) / columns;
        final height = (pictureHeight ?? w * 9 / 16) + 3 + t.height(30) + 2;
        if (!selection.active) _follow(columns, height, box.maxHeight);
        return GridView.builder(
          controller: _scroll,
          padding: EdgeInsets.fromLTRB(pad, MpSpace.s1, pad, MpSpace.s3),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisExtent: height,
            crossAxisSpacing: gap,
            mainAxisSpacing: MpSpace.s3,
          ),
          itemCount: tiles.length,
          itemBuilder: (context, i) => selection.tile(i, CustomPaint(
            foregroundPainter: i == selected ? _Ring(t.c.selectStroke, widget.flush ? -1 : 3) : null,
            child: SlideTile(
              slide: tiles[i],
              posters: widget.posters,
              enlarge: widget.enlarge,
              count: tiles.length,
              pictureHeight: pictureHeight,
              badges: [if (warn?.call(tiles[i]) ?? false) (icon: MpIcons.warn, text: S.of(context).editLowerThird)],
              onPressed: () => selection.press(i, onPressed == null ? null : () => onPressed(i)),
            ),
          ), actions: [if (onPressed != null) ObjectAction(S.of(context).edPreview, MpIcons.eye, () => onPressed(i))]),
        );
      },
    ));
  }
}

class _Ring extends CustomPainter {
  _Ring(this.color, this.reach);
  final Color color;
  final double reach;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawRRect(
    RRect.fromRectAndRadius((Offset.zero & size).inflate(reach), Radius.circular(MpRadius.card + reach)),
    Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2,
  );

  @override
  bool shouldRepaint(_Ring old) => old.color != color;
}
