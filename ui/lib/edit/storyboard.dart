import 'dart:async';
import 'dart:convert' show utf8;
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb, listEquals, mapEquals, setEquals;
import 'package:flutter/gestures.dart' show HitTestResult, PointerDeviceKind, kDoubleTapTouchSlop, kDoubleTapTimeout, kPrimaryButton;
import 'package:flutter/semantics.dart' show FocusSemanticEvent;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../api/client.dart' show CoreError, DeckRequests, Link;
import '../api/saved.dart' show sameSavedValue;
import '../show/output_status.dart' show liveOutputName, screenLabel;
import 'lyric_languages.dart' show lyricLanguageName;
import '../platform/recovery.dart';
import '../api/pb/api.pb.dart' hide Align, Image;
import '../api/pb/api.pb.dart' as media_pb show Image, Element;
import '../design/dialog.dart' show confirm, openReview;
import '../backgrounds/browser.dart' show canMakeBackgrounds, BackgroundBrowser, BackgroundPlace, BackgroundSongs;
import '../design/icons.dart';
import '../design/layout.dart' show LayoutClass, minWindow;
import '../design/theme.dart';
import '../design/widgets.dart';
import '../editors/canvas.dart' show CanvasFrame, CanvasItem, EditCanvas, EditCanvasState, CanvasChange;
import '../editors/draw.dart' show BackgroundStandIn, listOf, rectOf, modelColor;
import '../editors/fields.dart' show NumberField, SlidePager;
import '../editors/look_editor.dart' show songPreviewPage, songLyrics, songBackgroundMenu, setSongBackground, songBackgroundState, OutputColourWell, OutputBoxFields, LookEditor, LookEditorState, PresetExample, OutputCue, outputCue, audience, cardPreset, ownLayout, slideOutput, mediaSlide, mediaStyle, presetLabel, screenLayers;
import '../editors/drafts.dart';
import '../editors/output_picture.dart' show DraftPicture;
import '../editors/output_preview.dart';
import '../editors/stage_editor.dart';
import '../l10n/strings.dart';
import '../show/canva_transfer.dart';
import '../show/keys.dart';
import '../show/deck_remote.dart' show SpeakerRemote, SpeakerRemoteState;
import '../show/graphic.dart';
import '../show/laptop.dart' show LaptopConnect;
import '../platform/web_attachment.dart';
import '../platform/windows.dart' show pickMedia, pickMediaFiles, pickDeckFile, pickSlidePictures, pickVideo;
import '../plan/check.dart';
import '../plan/materials.dart';
import '../plan/file_sync.dart';
import '../plan/import.dart';
import '../settings/fields.dart' show ChoiceMenu, CommitField;
import '../settings/import.dart' show openSongImport;
import '../plan/plan.dart' hide isVideo;
import '../plan/plan.dart' as media_path show isVideo;
import '../settings/setup.dart';
import '../show/air_pane.dart' show EditLiveCue, multiviewScreens, programScreen;
import '../show/media_preview.dart';
import '../show/segment_status.dart';
import '../show/stage_timer.dart' show parseStageDuration;
import '../show/playlist_pane.dart';
import '../show/previews.dart';
import '../show/slide_tile.dart';
import '../state/rundown.dart';
import '../state/show.dart';
import '../state/slides.dart';
import 'edit_screen.dart' show EditBar, LyricsEditor, PaneHead, SlideGrid;
import 'lyrics.dart' show newId;
import 'paste.dart' show LiturgyPane;
import 'song_order.dart';
import 'media_playback.dart';
import 'rundown_details.dart';
import 'segment_media.dart';
import 'story_picture.dart';

part 'card_actions.dart';
part 'deck_browser.dart';
part 'deck_order.dart';
part 'deck_video.dart';
part 'deck_review.dart';
part 'deck_layout.dart';
part 'library_actions.dart';
part 'delete_document.dart';
part 'plan_instructions.dart';
part 'deck_transfer.dart';
part 'inline_names.dart';
part 'segment_timer.dart';

/// What Edit shows: a rundown or a template as a storyboard, a display preset, the outputs, the lyric
/// editor of one song, or the whole Screens page (Ctrl+4). The last two have their own navigation and
/// take the full width; the Edit tab brings the storyboard back.
enum EditKind { rundown, template, library, preset, outputs, lyrics, screens }

enum AddTextKind { song, setlist, text, liturgy }

typedef PasteLocation = ({String planId, String segmentId, String name, AddTextKind kind});
typedef CardStyleDraft = ({
  ItemLocation item, PresentationItem original, Doc? doc, LookInfo look, StageLayoutInfo? stage,
  Slide? sample, String? screen, String background, SegmentMedia? segment, MediaItem? media, OutputCue? upcoming, int start,
});
typedef ItemLocation = ({String planId, String itemId, String name});

// Once a slot has content, use the same slide count or media type as Live.
// Only empty slots need the type that the planner requested.
String? _cardInfo(S s, Item? card, PlaylistItem item, ShowController show) {
  if (item.hasPresentation() || item.hasMedia() || item.hasLaptop()) return itemMeta(s, item, show);
  if (item.hasStageNote()) return s.stageNote;
  return switch (card?.libraryCategory) {
    'Song' => s.librarySongs,
    'Liturgi' => s.libraryLiturgy,
    'Ayat' => s.libraryReadings,
    'PPT' => s.libraryDecks,
    'Media' => s.libraryMedia,
    'Teks rundown' => s.rundownText,
    _ => null,
  };
}

// A named segment created without a template has no placement metadata. Its
// name suggests a library tab, never a restriction on what can be added.
Receives _receives(Segment segment) {
  if (segment.receives != Receives.RECEIVES_NOTHING) return segment.receives;
  final name = segment.name.toLowerCase();
  if (RegExp(r'\b(pengumuman|warta|announcements?|pre[ -]?service|post[ -]?service)\b').hasMatch(name)) {
    return Receives.RECEIVES_ANNOUNCEMENTS;
  }
  if (RegExp(r'\b(khotbah|kotbah|firman|sermon|preaching)\b').hasMatch(name)) return Receives.RECEIVES_DECKS;
  return segment.receives;
}

/// What is open in Edit, the selected card and its inspector page.
class EditView {
  bool _deleting = false;
  EditView(this.show, {this.pickMediaFile = kIsWeb ? null : pickMedia, this.pickWebFile = kIsWeb ? pickWebDeck : null,
      this.openBible, this.liveDestinationValid}) {
    materials = PlanMaterials(show, plan.playlistId, plan.selectedItem);
    plan.materials = materials;
  }

  late final PlanMaterials materials;
  final bool Function()? liveDestinationValid;
  final _page = ValueNotifier<_InspectorPage>(_InspectorPage.card);
  final _renaming = _NameEdits();
  _CardControls? _controls;
  final _presetMenu = MenuController();
  final _handoff = GlobalKey();
  final _handoffCards = <int, GlobalKey>{};
  final _archiveOpen = ValueNotifier(false);
  String? _lastDestination;
  final _addButton = FocusNode(debugLabel: 'Add content');
  final _detailBack = FocusNode(debugLabel: 'Back to card');
  final _orderButton = FocusNode(debugLabel: 'Song order');
  final _optionsButton = FocusNode(debugLabel: 'Card settings');

  void _openDetail(_InspectorPage detail) {
    _page.value = detail;
    if (detail == _InspectorPage.song) return; // The library focuses its search field.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_disposed && _page.value == detail && _detailBack.context != null) _detailBack.requestFocus();
    });
  }

  void _backToCard() {
    if (mediaTarget.value != null) {
      closeMediaPicker();
      return;
    }
    final next = library.value ? _addButton : _page.value == _InspectorPage.order ? _orderButton : _optionsButton;
    if (library.value) {
      target.value = null;
      library.value = false;
    } else {
      _resetInspector();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_disposed && next.context != null) next.requestFocus();
    });
  }

  void _resetInspector() {
    _page.value = _InspectorPage.card;
  }

  void review(String itemId) {
    final doc = activePlan;
    if (doc == null) return;
    final index = flat(doc).ids.indexOf(itemId);
    if (index < 0) return;
    endCardSelection();
    _resetInspector();
    target.value = null;
    mediaTarget.value = null;
    library.value = false;
    selectAndReveal(index);
  }

  // Limit the scroll to the new selection. Never follow telemetry while the
  // operator is browsing. A transfer can finish in a different workspace.
  void selectAndReveal(int index) {
    plan.selectItem(index);
    revealCard(index, resetInspector: true);
  }

  // Returning from an editor can restore an older scroll offset. Keep the
  // selected row visible without resetting its preview, repeat or finding.
  void revealCard(int index, {bool resetInspector = false}) {
    final document = plan.id;
    final key = _handoffCards.putIfAbsent(index, GlobalKey.new);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_disposed || plan.id != document || plan.selectedItem.value != index) return;
      final row = key.currentContext;
      if (row != null) {
        final position = Scrollable.of(row).position;
        if (!position.isScrollingNotifier.value) {
          final object = row.findRenderObject()!;
          position.ensureVisible(object, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
          position.ensureVisible(object, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart);
        }
      }
      if (!resetInspector) return;
      final context = _handoff.currentContext;
      // Keep the selected card's title above the handoff, even when the operator
      // was already reading a lower part of this card.
      if (context != null) Scrollable.of(context).position.jumpTo(0);
    });
  }

  final ShowController show;
  final FutureOr<String?> Function(String title)? pickMediaFile;
  /// The browser's file picker on the Web, where a file goes through the gateway to the booth.
  final Future<DeckFile?> Function({bool media})? pickWebFile;
  final ValueChanged<PasteLocation>? openBible;
  String? inspectAlpha;

  /// Adds, removes and moves through the rundown or template open here (its edits apply at once).
  late final plan = PlanController(show, onSelectionChanged: _resetInspector);
  final kind = ValueNotifier<EditKind>(EditKind.rundown);

  /// The rundown or template open; null: the one shown in Live.
  final open = ValueNotifier<String?>(null);
  final preset = ValueNotifier<String?>(null);
  EditKind presetOrigin = EditKind.rundown;
  PresetExample? presetExample;
  ({ItemLocation at, String screen, int page, bool fromLive})? _lastScreen;

  final previewVersion = ValueNotifier(0);

  void rememberPreview(ItemLocation at, String screen, int page, {bool fromLive = false}) {
    _lastScreen = (at: at, screen: screen, page: page, fromLive: fromLive);
    previewVersion.value++;
    // A readiness link chooses the initial frame. Once the operator moves,
    // keep their choice on return without dismissing the finding itself.
    final target = plan.focusFinding.value;
    if (target != null && (target.slide != null || target.screen.isNotEmpty) &&
        at.planId == plan.id && target.item == plan.selectedItem.value) {
      plan.focusSlide.value = null;
      plan.focusFinding.value = null;
    }
  }

  ({String screen, int page})? previewFor(ItemLocation? at) {
    final last = _lastScreen;
    if (last == null || at == null || last.at.planId != at.planId || last.at.itemId != at.itemId ||
        !show.lib.value.screens.any((s) => s.id == last.screen)) {
      return null;
    }
    return (screen: last.screen, page: last.page);
  }

  // Seed the inspector once on entry. Do not follow further Live takes
  // while someone is editing, or replace an explicit page or check result.
  void startAtLiveSlide() {
    if (_lastScreen?.fromLive == true) _lastScreen = null;
    final index = show.onAirItem;
    if (kind.value != EditKind.rundown || index == null || index != plan.selectedItem.value ||
        plan.id != show.onAirRundown?.id || library.value || selectingCards ||
        plan.focusFinding.value != null || plan.focusSlide.value != null) {
      return;
    }
    final at = locationFor(index, '');
    if (at == null || previewFor(at) != null) return;
    final page = show.gridLiveSlide;
    final screen = multiviewScreens(show.lib.value).$1;
    if (page != null && screen != null) rememberPreview(at, screen.id, page, fromLive: true);
  }

  // The global preset editor is entered from the rail. Carry over the selected
  // example without making a control inside the card modify other cards.
  PresetExample? _selectedExample(SetupController setup, {String? presetName}) {
    final index = plan.selectedItem.value;
    final items = plan.playlist?.items;
    if (index == null || items == null || library.value || selectingCards ||
        kind.value != EditKind.rundown && kind.value != EditKind.template) {
      return null;
    }
    final item = items.elementAtOrNull(index);
    if (item == null || (!item.hasPresentation() && !item.hasMedia())) return null;
    final name = presetName ?? outputCue(setup, item)?.look?.name;
    if (name == null || name.isEmpty) return null;
    final title = itemLabel(item, show.lib.value.presentations);
    final at = locationFor(index, title);
    final segment = activePlan?.segments.where((g) => g.items.any((i) => i.id == at?.itemId)).firstOrNull;
    final screen = previewFor(at);
    final media = item.hasMedia() && item.media.standalone ? item.media : null;
    final slides = media != null ? [mediaSlide(media)] : show.doc(item.presentation.presentationId)?.orderForItem(item.presentation);
    if (slides == null || slides.isEmpty) return null;
    return (
      name: name, title: title, screen: screen?.screen ?? multiviewScreens(show.lib.value).$1?.id ?? '',
      page: (screen?.page ?? 0).clamp(0, slides.length - 1), slides: slides,
      background: item.presentation.backgroundPath, segment: segment?.media, media: media?.deepCopy(),
      upcoming: outputCue(setup, show.followingCard(items, index, segment?.media)),
    );
  }

  List<String> get _presetNames => [
    for (final name in show.lib.value.looks)
      if (show.core.protocolMinor < 14 || !legacyBroadcastPreset(name) || preset.value == name) name,
  ];

  void browsePresets(SetupController setup) {
    final names = _presetNames;
    final example = _selectedExample(setup);
    if (example != null && names.contains(example.name)) {
      openPreset(example.name, example: example);
    } else {
      openPreset(names.contains(preset.value) ? preset.value : names.firstOrNull ?? '');
    }
  }

  void openPreset(String? name, {PresetExample? example}) {
    if (kind.value != EditKind.preset) presetOrigin = kind.value;
    presetExample = example;
    preset.value = name;
    show_(EditKind.preset);
  }

  void closePreset() {
    presetExample = null;
    kind.value = presetOrigin;
  }

  LookInfo _cardLook(String id, PresentationItem source, Doc? doc, LookInfo? look) {
    final draft = look?.deepCopy()
        ?? LookInfo(screens: [for (final out in show.lib.value.contentScreens.where((o) => !o.stage))
          ScreenLookInfo(screenId: out.id, foreground: true, background: true)]);
    draft..id = id..clearName()..archived = false;
    // Changing a song's layout must not freeze the current shared animation into this card.
    if (draft.lyricDefault && !source.hasDisplayOverride() && const {'Song', 'SING'}.contains(doc?.presentation.library)) {
      draft..clearEntrance()..clearEntranceDurationMs()..clearRevealDirection()..clearAfterMotion()..clearMotionAmount();
      for (final row in draft.screens) {
        if (row.design.hasMotion()) row.design.clearMotion();
      }
    }
    // The directions of the automatic song preset reach every song anyway. Another preset keeps its own.
    if (draft.lyricDefault) draft.directions.clear();
    draft.clearLyricDefault();
    return draft;
  }

  /// A song card with this background on one screen. Only the background becomes the card's own: the
  /// rest keeps following its preset, or stays the layout the card has.
  DisplayPreset _cardBackground(String id, PresentationItem card, Doc doc, LookInfo? look, String screen, String value) {
    if (show.core.protocolMinor < 84 || ownLayout(card)) {
      final draft = _cardLook('card:$id', card, doc, look);
      setSongBackground(draft, screen, value);
      return DisplayPreset(look: draft, stage: card.displayOverride.hasStage() ? card.displayOverride.stage : null);
    }
    final own = card.hasDisplayOverride() ? card.displayOverride.deepCopy() : DisplayPreset(look: LookInfo(id: 'card:$id'), own: CardOwn());
    setSongBackground(own.look, screen, value);
    own.own.backgrounds.remove(screen);
    if (value.isNotEmpty) own.own.backgrounds.add(screen);
    if (value.isEmpty) own.look.screens.removeWhere((row) => row.screenId == screen && !row.design.hasMotion());
    return own;
  }

  void openCardLayout(S s, ItemLocation at, PresentationItem source, {
    required Doc? doc, required LookInfo? look, required StageLayoutInfo? stage,
    required Slide? sample, required String screen, required int page,
    required SegmentMedia? segment, required OutputCue? upcoming, MediaItem? media,
  }) {
    final id = 'card:${at.itemId}';
    final draft = _cardLook(id, source, doc, look)..name = s.cardCustomize;
    cardStyle.value = (
      item: at, original: source.deepCopy(), doc: doc, look: draft,
      stage: stage?.deepCopy()?..id = '$id:stage'..name = s.screenStage,
      sample: sample, screen: screen, start: page, background: source.backgroundPath,
      segment: segment, upcoming: upcoming, media: media?.deepCopy(),
    );
  }

  void openMediaLayout(SetupController setup, S s, int index, String screen) {
    if (!canChange || show.core.protocolMinor < 24) return;
    final items = plan.playlist?.items;
    final row = items?.elementAtOrNull(index);
    if (items == null || row == null || !row.hasMedia() || !row.media.standalone || row.hasPresentation()) return;
    final at = locationFor(index, itemLabel(row, show.lib.value.presentations));
    if (at == null) return;
    final segment = activePlan?.segments.where((g) => g.items.any((i) => i.id == at.itemId)).firstOrNull;
    if (segment == null || show.lib.value.rundown(at.planId) != null &&
        segment.items.any((i) => i.id == at.itemId && i.level == ItemLevel.ITEM_LEVEL_TEMPLATE)) {
      return;
    }
    final source = mediaStyle(row.media);
    final sample = mediaSlide(row.media).slide;
    final output = slideOutput(setup, Presentation.getDefault(), source, sample, screen);
    openCardLayout(s, at, source, doc: null, look: output.look, stage: output.stage,
        sample: sample, screen: screen, page: 0, segment: segment.media,
        upcoming: outputCue(setup, show.followingCard(items, index, segment.media)), media: row.media);
  }

  void openPresentationLayout(SetupController setup, S s, Presentation song, SongCard? card,
      String screen, int page, String? preset, {Doc? preview}) {
    final lib = show.lib.value;
    final current = card?.current;
    final source = current?.item;
    if (card != null && (source == null || source.presentationId != song.id || (preset != null && ownLayout(source)))) return;
    // A translation in progress is an example for the layout editor. Only the
    // layout can be committed there, against the original document revision.
    if (preview != null && (preview.presentation.id != song.id || preview.revision != show.doc(song.id)?.revision)) {
      show.say(StatusNote(Note.refused, arg: s.layoutStale));
      return;
    }
    final doc = preview ?? show.doc(song.id);
    final slides = source == null ? slidesInOrder(song) : doc?.orderForItem(source);
    if (slides == null || page < 0 || page >= slides.length) {
      show.say(StatusNote(Note.refused, arg: s.layoutStale));
      return;
    }
    final template = lib.template(card?.planId);
    final plan = template == null ? lib.rundown(card?.planId) : templateRundown(template);
    final segment = plan?.segments.where((g) => g.items.any((i) => i.id == card?.itemId)).firstOrNull?.media;
    final items = lib.playlist(card?.planId)?.items;
    final upcoming = items == null || current == null ? null
        : outputCue(setup, show.followingCard(items, current.index, segment));
    if (preset != null) {
      openPreset(preset, example: (
        name: preset, title: song.name, screen: screen, page: page, slides: slides,
        background: source?.backgroundPath ?? '', segment: segment, media: null, upcoming: upcoming,
      ));
      return;
    }
    if (card == null || card.itemId == null || current == null || current.locked || source == null || doc == null) return;
    final slide = slides[page].slide;
    final output = slideOutput(setup, song, source, slide, screen);
    final row = items?.elementAtOrNull(current.index);
    final name = row == null ? song.name : itemLabel(row, lib.presentations);
    openCardLayout(s, (planId: card.planId, itemId: card.itemId!, name: name), source,
        doc: doc, look: output.look, stage: output.stage, sample: slide, screen: screen, page: page, segment: segment, upcoming: upcoming);
  }

  /// The right rail: the clicked card (false) or the library (true).
  final library = ValueNotifier<bool>(false);
  final _reopenLibrary = ValueNotifier(0);
  ({String plan, String segment, String category})? _lastAdded;
  /// A search the operator left before adding. Opening the same segment again continues it.
  ({String plan, String segment, String category, String query, String? picked})? _unfinished;
  /// The library opens again where it was left, also after a look at Live.
  String? _libraryShelf;
  final backgroundPlace = BackgroundPlace();
  DeckTransfer? _deckTransfer;
  DeckTransfer get deckTransfer => _deckTransfer ??= DeckTransfer(this);

  /// Keep the destination when a second operator inserts or reorders cards.
  final target = ValueNotifier<String?>(null);
  final paste = ValueNotifier<PasteLocation?>(null);
  // Returning from a draft must not apply the segment's initial category again.
  ({bool media, bool backgrounds, String query})? _pickerBeforeDraft;
  final selectedCards = ValueNotifier<Set<String>>(const {});
  final choosingCards = ValueNotifier<bool>(false);
  bool get selectingCards => choosingCards.value;

  Set<String> get editableCards {
    final plan = activePlan;
    if (plan == null || plan.archived || show.remoteReadOnly) return const {};
    final template = kind.value == EditKind.template;
    return {
      for (final segment in plan.segments)
        for (final item in segment.items)
          if (item.id.isNotEmpty && (template || item.level != ItemLevel.ITEM_LEVEL_TEMPLATE) && !materials.reserved(plan, item)) item.id,
    };
  }

  void selectAllCards([Set<String>? scope]) {
    final ids = scope == null ? editableCards : editableCards.intersection(scope);
    if (ids.isEmpty) return;
    library.value = false;
    choosingCards.value = true;
    selectedCards.value = ids;
  }
  final cardStyle = ValueNotifier<CardStyleDraft?>(null);
  /// Choosing a background for a presentation, or replacing one standalone media cue.
  final mediaTarget = ValueNotifier<({ItemLocation at, MediaItem? replace, PresentationItem? background,
      (CheckRun, Finding)? repair, Future<void> Function(String)? songFile})?>(null);
  final mediaReturnFocus = FocusNode(debugLabel: 'file picker return');
  final repairing = ValueNotifier<Finding?>(null);
  bool _disposed = false;
  String pasteText = '';
  ({ItemLocation at, String text})? manuscript;

  void prepareReading(ItemLocation at, String text, {bool restore = false}) {
    if (!canChange || plan.id != at.planId || show.core.protocolMinor < 42) return;
    final group = activePlan?.segments.where((g) => g.items.any((i) =>
        i.id == at.itemId && i.hasPlaceholder() && i.placeholder == at.name && i.liturgyText == text)).firstOrNull;
    if (group == null || text.trim().isEmpty) return;
    if (!restore) show.recovery?.set('compose', null);
    manuscript = (at: at, text: text);
    paste.value = (planId: at.planId, segmentId: group.id, name: group.name, kind: AddTextKind.liturgy);
  }

  void checkReading(S s) {
    final source = manuscript;
    if (source == null) return;
    final current = activePlan;
    final card = current?.segments.expand((g) => g.items).where((i) => i.id == source.at.itemId).firstOrNull;
    if (!canChange || current?.id != source.at.planId || card == null || !card.hasPlaceholder() ||
        card.placeholder != source.at.name || card.liturgyText != source.text || card.libraryCategory != 'Liturgi' ||
        show.lib.value.rundown(source.at.planId) != null && card.level == ItemLevel.ITEM_LEVEL_TEMPLATE) {
      throw CoreError(ErrorCode.ERROR_CODE_STALE_REVISION, s.planReadingChanged);
    }
  }

  Future<void> fillReading(Presentation doc, S s) async {
    checkReading(s);
    final source = manuscript!;
    await _editItem(source.at, s, (item) {
      if (item.placeholder != doc.name) item.planningTitle = item.placeholder;
      item.presentation = PresentationItem(presentationId: doc.id, name: doc.name);
    });
    if (!_disposed) show.say(StatusNote(Note.planAdded, arg: doc.name));
  }
  /// Pictures or a list of names. Without a choice the pictures stand there when the window has the room.
  final filmstrip = ValueNotifier<bool?>(null);

  String? get openId => open.value ?? show.playlistId.value;

  Rundown? get activePlan => plan.document;

  Segment? get targetSegment => activePlan?.segments.where((g) => g.id == target.value).firstOrNull;

  bool get canChange => !show.remoteReadOnly && plan.playlist != null &&
      show.lib.value.rundown(plan.id)?.archived != true;

  void show_(EditKind k, {String? id, bool opened = true}) {
    inspectAlpha = k == EditKind.outputs ? id : null;
    _renaming.value = null;
    endCardSelection();
    _resetInspector();
    if (k == EditKind.library && kind.value == k) _reopenLibrary.value++;
    kind.value = k;
    if (k == EditKind.rundown || k == EditKind.template) {
      if (opened && id != null) show.rememberOpened(id);
      open.value = id ?? openId;
      if (k == EditKind.rundown && open.value != null && show.lib.value.rundown(open.value)?.archived != false) {
        _archiveOpen.value = true;
      }
      plan.choosePlaylist(openId ?? '');
      plan.selectItem(null);
      library.value = false;
      target.value = null;
      mediaTarget.value = null;
    }
  }

  /// A service with one empty segment has a single unambiguous destination.
  void openSavedRundown(String id) {
    show_(EditKind.rundown, id: id);
    final r = activePlan;
    if (r != null && r.segments.length == 1 && r.segments.first.items.isEmpty) {
      addTo(r.segments.first.id);
    }
  }

  void endCardSelection() {
    choosingCards.value = false;
    selectedCards.value = const {};
  }

  bool _addingDeck = false;

  void addTo(String? segmentId, {bool deck = false}) {
    if (!canChange) return;
    endCardSelection();
    if (library.value && target.value == segmentId && mediaTarget.value == null && !deck) {
      _reopenLibrary.value++;
      return;
    }
    _addingDeck = deck;
    target.value = segmentId;
    mediaTarget.value = null;
    library.value = true;
  }

  /// Add content and the plus on a segment share a stable destination even
  /// if another operator moves the selected card during the search.
  String? get selectedSegmentId {
    final r = activePlan;
    final selected = plan.selectedItem.value;
    if (r == null) return null;
    if (selected == null) return r.segments.singleOrNull?.id;
    final id = flat(r).ids.elementAtOrNull(selected);
    return r.segments.where((g) => g.id == id || g.items.any((item) => item.id == id)).firstOrNull?.id;
  }

  bool get _showDestinations {
    if (show.core.protocolMinor < 23 || !canChange || activePlan == null) return false;
    final index = plan.selectedItem.value;
    return index == null || plan.playlist?.items.elementAtOrNull(index)?.hasHeader() != false;
  }

  ItemLocation? locationFor(int index, String name) {
    final planId = plan.id;
    if (planId == null || index < 0) return null;
    final r = activePlan;
    final itemId = r == null ? null : flat(r).ids.elementAtOrNull(index);
    return itemId == null ? null : (planId: planId, itemId: itemId, name: name);
  }

  /// A placement can involve an asynchronous slide lookup. Never put an old
  /// copy of the plan on top of a newer one, even if the item ID still exists.
  /// Only a confirmed, matching edit can resolve a lost acknowledgement.
  /// True for a direct receipt. A verified library read proves storage only,
  /// never that a concurrent Live action also reached the intended run.
  Future<bool> _storeEdit(Rundown? rundown, Template? template, S s,
      bool Function(List<Segment>) matches, {LiveCountdownTarget? applyCountdown}) async {
    final id = rundown?.id ?? template!.id;
    final base = rundown?.revision ?? template!.revision;
    final latest = show.lib.value;
    if (show.remoteReadOnly || (rundown == null ? latest.template(id)?.revision : latest.rundown(id)?.revision) != base) {
      throw CoreError(ErrorCode.ERROR_CODE_STALE_REVISION, s.rdStale);
    }
    try {
      if (rundown != null) {
        await show.editRundown(rundown, applyCountdown: applyCountdown);
      } else {
        await show.editTemplate(template!);
      }
      return true;
    } on CoreError catch (e) {
      if (e.code != ErrorCode.ERROR_CODE_CORE_UNAVAILABLE) rethrow;
      final stored = await show.editConfirmed(e, (lib) {
        final rd = rundown == null ? null : lib.rundown(id);
        final tp = rundown == null ? lib.template(id) : null;
        final revision = rd?.revision ?? tp?.revision;
        return revision != null && revision > base && rd?.archived != true && matches(rd?.segments ?? tp!.segments);
      });
      if (!stored) throw CoreError(e.code, s.editSaveUnconfirmed);
      return false;
    }
  }

  Future<void> _editItem(ItemLocation at, S s, void Function(Item) change,
      {Set<String> also = const {}, void Function(Item)? changeAlso}) async {
    final lib = show.lib.value;
    final r = lib.rundown(at.planId)?.deepCopy();
    final t = lib.template(at.planId)?.deepCopy();
    final item = (r?.segments ?? t?.segments)?.expand((g) => g.items).where((i) => i.id == at.itemId).firstOrNull;
    if (item == null) {
      throw CoreError(ErrorCode.ERROR_CODE_NOT_FOUND, s.libraryBackgroundItemMissing);
    }
    change(item);
    final edited = [item, for (final i in (r?.segments ?? t!.segments).expand((g) => g.items)) if (also.contains(i.id)) i];
    edited.skip(1).forEach(changeAlso ?? change);
    await _storeEdit(r, t, s, (groups) => edited.every((item) => groups.any((g) =>
        g.items.any((i) => i.id == item.id && sameSavedValue(item, i)))));
  }

  /// Keep the PIC's card, position, duration, placement and notes. Never
  /// overwrite a choice received while the operator searched the library.
  Future<void> _fillSong(ItemLocation at, LibraryHit song, S s) async {
    if (!canChange || plan.id != at.planId || show.lib.value.rundown(at.planId) == null ||
        !const {'Song', 'SING'}.contains(song.library)) {
      throw CoreError(ErrorCode.ERROR_CODE_STALE_REVISION, s.orderStale);
    }
    await _editItem(at, s, (card) {
      if (card.level == ItemLevel.ITEM_LEVEL_TEMPLATE || !card.hasPlaceholder() ||
          card.placeholder != at.name || !const {'Song', 'SING'}.contains(card.libraryCategory)) {
        throw CoreError(ErrorCode.ERROR_CODE_STALE_REVISION, s.orderStale);
      }
      final title = card.placeholder.trim();
      if (card.planningTitle.isEmpty && title.isNotEmpty && title != song.name) card.planningTitle = title;
      card.presentation = PresentationItem(presentationId: song.id, name: song.name);
    });
    if (_disposed) return;
    final index = plan.selectedItem.value;
    if (index != null && activePlan?.id == at.planId && flat(activePlan!).ids.elementAtOrNull(index) == at.itemId) {
      _resetInspector();
      plan.focusFinding.value = null;
      _addButton.requestFocus();
    }
    show.say(StatusNote(Note.planAdded, arg: song.name));
  }

  void openMediaPicker(ItemLocation at, PlaylistItem item, {(CheckRun, Finding)? repair, Future<void> Function(String)? songFile}) {
    if (!canChange || at.planId != plan.id) return;
    mediaTarget.value = (
      at: at, replace: item.hasMedia() ? item.media.deepCopy() : null,
      background: item.hasPresentation() ? item.presentation.deepCopy() : null, repair: repair, songFile: songFile,
    );
    library.value = true;
  }

  /// Both the inspector and Readiness finish in the same booth library.
  Future<void> applyPickedMedia(ItemLocation at, MediaAsset asset, S s) async {
    final target = mediaTarget.value;
    if (!canChange || target == null || target.at != at || plan.id != at.planId || asset.missing) {
      throw CoreError(ErrorCode.ERROR_CODE_STALE_REVISION, s.clipChanged);
    }
    var also = const <String>{};
    if (target.repair case (final run, final finding)) {
      // A file scan can finish again while the operator watches a preview.
      // Require the same problem on the same saved revision, not the same
      // report object. Never replace a file that has since been recovered.
      final current = plan.currentCheck;
      final problem = current?.findings?.where((f) =>
          f.item == finding.item && f.text == finding.text && f.kind == finding.kind &&
          f.segmentId.isEmpty && f.slide == null).firstOrNull;
      if (current == null || current.session != run.session || current.revision != run.revision ||
          problem == null || mediaRepairTarget(current, problem) != at) {
        closeMediaPicker();
        throw CoreError(ErrorCode.ERROR_CODE_STALE_REVISION, s.planCheckOld);
      }
      also = {for (final (_, other) in _sameFile(current, problem)) other.itemId};
    }
    final recheck = plan.currentCheck != null || target.repair != null;
    if (target.replace case final original?) {
      await replaceMedia(at, original, asset, s, also: also);
    } else if (target.songFile case final save?) {
      await save(asset.path);
      if (mediaTarget.value == target) closeMediaPicker();
    } else {
      await setBackground(at, asset.path, s, original: target.background, also: also,
          changeAlso: (item) => _swapFile(item, asset));
      if (!_disposed) show.say(StatusNote(Note.editor, arg: s.planFileRepaired(at.name)));
    }
    if (!_disposed && recheck && plan.id == at.planId) {
      // A thumbnail isn't proof that the file still exists. Get a fresh
      // result for the saved revision without rendering during a service.
      unawaited(plan.checkFiles());
    }
  }

  void closeMediaPicker() {
    if (_disposed || mediaTarget.value == null) return;
    mediaTarget.value = null;
    library.value = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_disposed && mediaReturnFocus.context != null) mediaReturnFocus.requestFocus();
    });
  }

  Future<void> setBackground(ItemLocation at, String? path, S s, {PresentationItem? original,
      Set<String> also = const {}, void Function(Item)? changeAlso}) async {
    await _editItem(at, s, (item) {
      if (!item.hasPresentation()) throw CoreError(ErrorCode.ERROR_CODE_NOT_FOUND, s.libraryBackgroundItemMissing);
      final rundown = show.lib.value.rundown(at.planId);
      if (rundown?.archived == true || rundown != null && item.level == ItemLevel.ITEM_LEVEL_TEMPLATE ||
          original != null && (item.presentation.presentationId != original.presentationId ||
              item.presentation.backgroundPath != original.backgroundPath)) {
        throw CoreError(ErrorCode.ERROR_CODE_STALE_REVISION, s.clipChanged);
      }
      if (path == null) {
        item.presentation.clearBackgroundPath();
      } else {
        item.presentation.backgroundPath = path;
      }
    }, also: also, changeAlso: changeAlso);
    if (mediaTarget.value?.at == at) closeMediaPicker();
  }

  Future<void> _changeMedia(ItemLocation at, MediaItem original, S s, void Function(MediaItem) change,
      {Set<String> also = const {}, void Function(Item)? changeAlso}) =>
      _editItem(at, s, (item) {
        final rundown = show.lib.value.rundown(at.planId);
        if (!item.hasMedia() || !item.media.standalone || item.media != original ||
            rundown?.archived == true || rundown != null && item.level == ItemLevel.ITEM_LEVEL_TEMPLATE) {
          throw CoreError(ErrorCode.ERROR_CODE_STALE_REVISION, s.clipChanged);
        }
        change(item.media);
      }, also: also, changeAlso: changeAlso);

  final _segmentPortal = OverlayPortalController();
  late Segment _segmentOriginal;
  late SegmentPart _segmentPart;
  late String _segmentPlanId;
  String? _segmentSample, _segmentRepair;
  FocusNode? _segmentOrigin;

  /// Opens on [part], or on what the segment already uses. An empty segment starts with its music.
  void openSegmentMedia(Segment segment, {String? repair, SegmentPart? part}) {
    final id = plan.id;
    if (id == null || _segmentPortal.isShowing) return;
    _segmentPlanId = id;
    _segmentOriginal = segment.deepCopy();
    final media = segment.media;
    _segmentPart = part ?? (media.musicTracks.isNotEmpty ? SegmentPart.music : media.hasCountdown() ? SegmentPart.timer
        : media.hasLogo() ? SegmentPart.logo : media.backgroundPath.isNotEmpty ? SegmentPart.background
        // Pictures in a segment usually need their timing first.
        : media.advance || segment.items.any((item) => item.hasMedia()) ? SegmentPart.sequence : SegmentPart.music);
    final index = plan.selectedItem.value;
    _segmentSample = index == null ? null : locationFor(index, '')?.itemId;
    _segmentRepair = repair;
    _segmentOrigin = FocusManager.instance.primaryFocus;
    _segmentPortal.show();
  }

  void _closeSegmentMedia() {
    _segmentPortal.hide();
    final origin = _segmentOrigin;
    if (origin?.context != null) origin!.requestFocus();
    _segmentOrigin = null;
  }

  Future<void> saveSegmentMedia(String planId, Segment original, SegmentMedia? value, S s, SegmentState? countdown,
      Set<String> followTiming, {String? confirmation}) async {
    final lib = show.lib.value;
    final r = lib.rundown(planId)?.deepCopy();
    final t = lib.template(planId)?.deepCopy();
    final current = (r?.segments ?? t?.segments)?.where((seg) => seg.id == original.id).firstOrNull;
    if (current == null || r?.archived == true || current.hasMedia() != original.hasMedia() ||
        current.media != original.media || show.remoteReadOnly) {
      throw CoreError(ErrorCode.ERROR_CODE_STALE_REVISION, s.segChanged);
    }
    // Apply the operator's exceptions and the segment rule in one revision.
    // A change to a chosen card while the dialog is open requires a new review.
    for (final id in followTiming) {
      final card = current.items.where((v) => v.id == id).firstOrNull;
      final before = original.items.where((v) => v.id == id).firstOrNull;
      if (card == null || card != before || r != null && card.level == ItemLevel.ITEM_LEVEL_TEMPLATE ||
          value?.advance != true) {
        throw CoreError(ErrorCode.ERROR_CODE_STALE_REVISION, s.segCheckTiming);
      }
      if (card.hasPresentation()) {
        card.presentation.clearTiming();
      } else if (card.hasMedia() && card.media.standalone) {
        card.media.ensurePlayback().onEnd = MediaEnd.MEDIA_END_INHERIT;
      }
    }
    if (value == null) {
      current.clearMedia();
    } else {
      current.media = value;
      if (r != null && value.countdown.followServiceStart && value.countdown.hasTargetMinute()) {
        r.startMinute = value.countdown.targetMinute;
      }
    }
    final atomic = show.core.protocolMinor >= 30;
    final receipt = await _storeEdit(r, t, s, (groups) {
      final saved = groups.where((g) => g.id == original.id).firstOrNull;
      if (saved == null || saved.hasMedia() != current.hasMedia() || !sameSavedValue(current.media, saved.media)) return false;
      if (r != null && current.media.countdown.followServiceStart && current.media.countdown.hasTargetMinute()) {
        final doc = show.lib.value.rundown(planId);
        if (doc == null || !doc.hasStartMinute() || doc.startMinute != r.startMinute) return false;
      }
      return current.items.where((i) => followTiming.contains(i.id)).every((i) =>
          saved.items.any((v) => v.id == i.id && sameSavedValue(i, v)));
    }, applyCountdown: !atomic || countdown == null || r == null ? null :
        LiveCountdownTarget(segmentId: countdown.segmentId, started: countdown.started));
    if (countdown != null && r != null) {
      if (!receipt) {
        if (!_disposed) show.say(StatusNote(Note.editor, arg: s.segSavedCheckLive));
        return;
      }
      // Booths on 1.28 and 1.29 can apply only the complete set of layers.
      // Never promote a different edit or apply to a new run after a slow save.
      if (!atomic) {
        final now = show.liveSegment.value;
        final saved = show.lib.value.rundown(planId);
        if (saved == null || saved.revision != r.revision + 1 || now == null ||
            now.rundownId != planId || now.segmentId != original.id || now.started != countdown.started ||
            otherSegmentLayersChanged(current.media, now.media) ||
            !await show.controlSegment(countdown, SegmentControl_Action.APPLY_MEDIA, revision: saved.revision)) {
          if (!_disposed) show.say(StatusNote(Note.editor, arg: s.segSavedCheckLive));
          return;
        }
      }
    }
    if (!_disposed) show.say(StatusNote(Note.editor, arg: confirmation ?? s.segSaved));
  }

  Future<void> setPlayback(ItemLocation at, MediaItem original, MediaPlayback? value, S s) async {
    await _changeMedia(at, original, s, (media) {
      if (value == null) {
        media.clearPlayback();
      } else {
        media.playback = value;
      }
    });
    if (!_disposed) show.say(StatusNote(Note.editor, arg: s.clipSaved));
  }

  void _swapFile(Item item, MediaAsset asset) =>
      item.hasMedia() ? _swapMedia(item.media, asset) : item.presentation.backgroundPath = asset.path;

  void _swapMedia(MediaItem media, MediaAsset asset) {
    final video = media_path.isVideo(media.path);
    if (video != media_path.isVideo(asset.path)) {
      media.clearPlayback();
    } else if (video && media.hasPlayback()) {
      // The old time range is specific to that file. Keep volume (including
      // mute), the end action and music policy on this card.
      media.playback..clearStartMs()..clearEndMs();
    }
    final file = media.path.split(RegExp(r'[/\\]')).last;
    if (media.name.isEmpty || media.name == file || media.name == file.replaceFirst(RegExp(r'\.[^.]+$'), '')) {
      media.name = asset.name;
    }
    media.path = asset.path;
  }

  Future<void> replaceMedia(ItemLocation at, MediaItem original, MediaAsset asset, S s, {Set<String> also = const {}}) async {
    await _changeMedia(at, original, s, (media) => _swapMedia(media, asset),
        also: also, changeAlso: (item) => _swapFile(item, asset));
    if (_disposed) return;
    if (mediaTarget.value?.at == at && mediaTarget.value?.replace == original) closeMediaPicker();
    show.say(StatusNote(Note.editor, arg: s.clipReplaced));
  }

  Future<void> placePlanAttachment(ItemLocation at, PlanAttachment file, Response prepared, bool fill, S s) async {
    final lib = show.lib.value;
    final rundown = lib.rundown(at.planId)?.deepCopy();
    final template = lib.template(at.planId)?.deepCopy();
    final segments = rundown?.segments ?? template?.segments ?? const <Segment>[];
    final segment = segments.where((g) => g.items.any((item) => item.id == at.itemId)).firstOrNull;
    final index = segment?.items.indexWhere((item) => item.id == at.itemId) ?? -1;
    final original = index < 0 ? null : segment!.items[index];
    if (segment == null || original == null || original.level == ItemLevel.ITEM_LEVEL_TEMPLATE || rundown?.archived == true ||
        fill && (!original.hasPlaceholder() || materials.busyAt(at.planId, at.itemId))) {
      throw CoreError(ErrorCode.ERROR_CODE_STALE_REVISION, s.planAttachmentCardChanged);
    }
    final insertion = PlanMaterials.placedId(file);
    if (!fill && segments.any((group) => group.items.any((item) => item.id == insertion))) return;
    var insertInto = segment;
    var insertAt = index + 1;
    final atReference = original.hasPlacement() && (!original.placement.hasSlideIndex() || show.core.protocolMinor >= 19);
    if (atReference) {
      final placement = original.placement;
      final group = segments.where((g) => g.items.any((item) => item.id == placement.anchorItemId)).firstOrNull;
      if (group == null || fill) throw CoreError(ErrorCode.ERROR_CODE_STALE_REVISION, s.planPlacementMissing);
      final anchor = group.items.indexWhere((item) => item.id == placement.anchorItemId);
      final before = placement.position == PlanPosition.PLAN_POSITION_BEFORE;
      insertAt = placement.hasSlideIndex()
          ? await _splitAtReference(group, anchor, placement, file, before, s)
          : before ? anchor : anchor + 1;
      if (insertAt > 0 && insertAt < group.items.length &&
          group.items[insertAt - 1].level == ItemLevel.ITEM_LEVEL_TEMPLATE &&
          group.items[insertAt].level == ItemLevel.ITEM_LEVEL_TEMPLATE) {
        throw CoreError(ErrorCode.ERROR_CODE_REJECTED, s.planAttachmentLockedPosition);
      }
      insertInto = group;
    }
    final title = file.name.replaceFirst(RegExp(r'\.[^.]+$'), '');
    final useSource = original.hasPlaceholder() && (fill || atReference);
    final card = useSource ? original : Item(id: insertion, operatorNote: original.operatorNote);
    if (useSource && card.libraryCategory.isNotEmpty && card.planningTitle.isEmpty) {
      card.planningTitle = original.placeholder;
    }
    if (prepared.hasDeckImported() && prepared.deckImported.presentationId.isNotEmpty) {
      if (atReference && original.hasPresentation() && original.presentation.presentationId == prepared.deckImported.presentationId) return;
      card.presentation = PresentationItem(name: title, presentationId: prepared.deckImported.presentationId);
      if (show.core.protocolMinor >= 20) card.libraryCategory = 'PPT';
    } else if (prepared.hasDone() && prepared.done.id.isNotEmpty) {
      if (atReference && original.hasMedia() && original.media.path == prepared.done.id) return;
      card.media = MediaItem(name: title, path: prepared.done.id, standalone: true);
      if (show.core.protocolMinor >= 20) card.libraryCategory = 'Media';
    } else {
      throw CoreError(ErrorCode.ERROR_CODE_REJECTED, s.planAttachmentCardChanged);
    }
    if (!fill) {
      if (useSource) {
        // Splitting an earlier card may have moved this placeholder one slot.
        final from = segment.items.indexWhere((item) => item.id == original.id);
        segment.items.removeAt(from);
        if (identical(segment, insertInto) && from < insertAt) insertAt--;
      }
      if (show.core.protocolMinor >= 58 && card.hasMedia() && media_path.isVideo(card.media.path) &&
          insertAt > 0 && insertAt < insertInto.items.length) {
        final previous = insertInto.items[insertAt - 1];
        final next = insertInto.items[insertAt];
        if (previous.sequenceId.isNotEmpty && previous.sequenceId == next.sequenceId) {
          card.sequenceId = previous.sequenceId;
        }
      }
      insertInto.items.insert(insertAt, card);
    }
    await _storeEdit(rundown, template, s, (groups) {
      final saved = groups.where((g) => g.id == insertInto.id).firstOrNull;
      final candidate = saved?.items.where((i) => i.id == card.id).firstOrNull;
      return candidate != null && (card.hasMedia() ? candidate.media.path == card.media.path :
          candidate.presentation.presentationId == card.presentation.presentationId);
    });
  }

  Future<int> _splitAtReference(Segment group, int index, PlanPlacement placement, PlanAttachment file, bool before, S s) async {
    final card = group.items[index];
    if (!card.hasPresentation() || show.core.protocolMinor < 19) {
      throw CoreError(ErrorCode.ERROR_CODE_REJECTED, s.planAttachmentSlideUnavailable);
    }
    final source = card.presentation;
    final air = show.air.value;
    if ((air.slide != null || air.item != null) && air.presentationId == source.presentationId) {
      throw CoreError(ErrorCode.ERROR_CODE_REJECTED, s.planAttachmentSlideOnAir);
    }
    final doc = await show.loadDoc(source.presentationId);
    if (doc == null) throw CoreError(ErrorCode.ERROR_CODE_NOT_FOUND, s.planAttachmentSlideUnavailable);
    final order = doc.orderForItem(source);
    // Placement uses page numbers. Never put a clip between builds of one page.
    final starts = _pageStarts(order);
    final start = starts.elementAtOrNull(placement.slideIndex);
    final end = starts.elementAtOrNull(placement.slideIndex + 1) ?? order.length;
    if (start == null || !order.getRange(start, end).any((ref) => ref.enabled)) {
      throw CoreError(ErrorCode.ERROR_CODE_NOT_FOUND, s.planAttachmentSlideUnavailable);
    }
    final split = before ? start : end;
    final now = show.air.value;
    if ((now.slide != null || now.item != null) && now.presentationId == source.presentationId) {
      throw CoreError(ErrorCode.ERROR_CODE_REJECTED, s.planAttachmentSlideOnAir);
    }
    if (!order.take(split).any((slide) => slide.enabled)) return index;
    if (!order.skip(split).any((slide) => slide.enabled)) return index + 1;
    if (card.level == ItemLevel.ITEM_LEVEL_TEMPLATE) {
      throw CoreError(ErrorCode.ERROR_CODE_REJECTED, s.planAttachmentLockedPosition);
    }
    final continueId = 'myplan-continue-${file.id}-${file.version}';
    _splitCard(group, index, doc, order, split, continueId, s);
    if (before) {
      placement
        ..anchorItemId = continueId
        ..slideIndex = 0;
    }
    return index + 1;
  }

  void _splitCard(Segment group, int index, Doc doc, List<SlideRef> order, int split, String continueId, S s) {
    final card = group.items[index];
    final source = card.presentation;
    final left = order[split - 1].slide.id;
    final right = order[split].slide.id;
    final all = doc.orderFor(source.hasArrangement() ? source.arrangement : null, source.groupOrder);
    if (left.isEmpty || right.isEmpty || left == right || all.where((slide) => slide.slide.id == left || slide.slide.id == right).length != 2) {
      throw CoreError(ErrorCode.ERROR_CODE_REJECTED, s.planAttachmentSlideUnavailable);
    }
    final range = source.slideRange;
    final remaining = source.deepCopy()
      ..slideRange = SlideRange(firstSlideId: right, lastSlideId: range.hasLastSlideId() ? range.lastSlideId : null,
          slideOrder: range.slideOrder);
    card.presentation.slideRange = SlideRange(firstSlideId: range.hasFirstSlideId() ? range.firstSlideId : null,
        lastSlideId: left, slideOrder: range.slideOrder);
    final continuation = Item(id: continueId, presentation: remaining, libraryCategory: card.libraryCategory);
    if (show.core.protocolMinor >= 58 && card.libraryCategory == 'PPT') {
      if (card.sequenceId.isEmpty) card.sequenceId = newId();
      continuation.sequenceId = card.sequenceId;
    }
    if (card.hasDurationSeconds()) {
      final total = card.durationSeconds;
      card.durationSeconds = total * split ~/ order.length;
      continuation.durationSeconds = total - card.durationSeconds;
    }
    group.items.insert(index + 1, continuation);
  }

  /// A check can repair a missing file on one saved card. Slide assets have a library-wide scope.
  ItemLocation? mediaRepairTarget(CheckRun run, Finding finding, {PlanController? source}) {
    final plan = source ?? this.plan;
    final link = show.core.link.value;
    if (show.remoteReadOnly || finding.segmentId.isNotEmpty ||
        (finding.kind != FindingKind.media && finding.kind != FindingKind.mediaDecode) || finding.slide != null ||
        link == Link.lost || link == Link.connecting ||
        !identical(plan.check.value, run) || plan.id != run.playlistId ||
        plan.checkIsStale(run) || plan.liveItem == finding.item) {
      return null;
    }
    final item = plan.playlist?.items.elementAtOrNull(finding.item);
    if (item == null || _mediaPath(item) != finding.text) return null;
    if (pickMediaFile == null && item.hasMedia() && !item.media.standalone) return null;
    final doc = plan.document;
    if (doc == null || doc.archived) return null;
    final id = flat(doc).ids.elementAtOrNull(finding.item);
    if (id == null || id.isEmpty || doc.segments.expand((g) => g.items)
        .any((i) => i.id == id && i.level == ItemLevel.ITEM_LEVEL_TEMPLATE)) {
      return null;
    }
    return (planId: doc.id, itemId: id, name: itemLabel(item, show.lib.value.presentations));
  }

  /// The other cards that miss the same file. One replacement repairs them all, except the card on air.
  List<(Finding, ItemLocation)> _sameFile(CheckRun run, Finding finding) => [
    for (final f in run.findings!)
      if (f.item != finding.item && f.kind == finding.kind && f.text == finding.text)
        if (mediaRepairTarget(run, f) case final at?) (f, at),
  ];

  void _relink(PresentationItem? song, MediaItem media, String path) {
    if (song != null) {
      song.backgroundPath = path;
      return;
    }
    // Keep a relinked video's trim points for review. A still has no timeline.
    if (media_path.isVideo(media.path) != media_path.isVideo(path)) media.clearPlayback();
    media.path = path;
  }

  Future<bool> repairCheckedMedia(CheckRun run, Finding finding, String path, S s) async {
    final at = mediaRepairTarget(run, finding);
    if (at == null) throw CoreError(ErrorCode.ERROR_CODE_REJECTED, s.planCheckOld);
    final copy = await show.importMedia(path);
    if (mediaRepairTarget(run, finding) != at) {
      throw CoreError(ErrorCode.ERROR_CODE_REJECTED, s.planCheckOld);
    }
    final expected = plan.playlist!.items.toList();
    final others = _sameFile(run, finding);
    final repaired = {finding, for (final (f, _) in others) f};
    for (final f in repaired) {
      final card = expected[f.item] = expected[f.item].deepCopy();
      _relink(card.hasPresentation() ? card.presentation : null, card.media, copy);
    }
    final background = expected[finding.item].hasPresentation();
    void relink(Item item) => _relink(item.hasPresentation() ? item.presentation : null, item.media, copy);
    await _editItem(at, s, relink, also: {for (final (_, other) in others) other.itemId});
    final verified = plan.confirmMediaRepair(run, repaired, expected, background: background);
    return ((background || show.core.protocolMinor >= 21) && !run.filesOnly) || !verified;
  }

  Future<void> chooseReplacement(CheckRun run, Finding finding, S s, {ValueChanged<Finding>? onJump}) async {
    final at = mediaRepairTarget(run, finding);
    if (at == null || repairing.value != null) return;
    final pick = pickMediaFile;
    if (pick == null) {
      if (onJump == null) return;
      final item = plan.playlist!.items[finding.item];
      endCardSelection();
      plan.jump(finding);
      onJump(finding);
      openMediaPicker(at, item, repair: (run, finding));
      return;
    }
    final path = await pick(s.planFindFile);
    if (_disposed || plan.id != at.planId || repairing.value != null) return;
    if (path == null) return;
    repairing.value = finding;
    try {
      final needsCheck = await repairCheckedMedia(run, finding, path, s);
      if (!_disposed && plan.id == at.planId) {
        show.say(StatusNote(Note.editor, arg: s.planFileRepaired(at.name)));
        if (needsCheck && !serviceOn(show.air.value)) {
          unawaited(run.filesOnly ? plan.checkFiles() : plan.runCheck(keepResult: true, background: plan.supportsAutomaticVisual));
        }
      }
    } on CoreError catch (e) {
      if (!_disposed) show.say(StatusNote(Note.refused, arg: e.message));
    } finally {
      if (!_disposed) repairing.value = null;
    }
  }

  String? _mediaPath(PlaylistItem item) {
    if (item.hasMedia()) return item.media.path;
    if (item.hasPresentation() && item.presentation.hasBackgroundPath()) return item.presentation.backgroundPath;
    return null;
  }

  /// Paste keeps the segment id from the point where the form was opened. A move or rename during
  /// preparation cannot change the destination, and a retry can finish after a successful save.
  Future<void> insertPasted(PasteLocation at, Presentation p, List<String> groupOrder, String itemId, S s) async {
    await _appendItems(at.planId, at.segmentId, [
      Item(id: itemId, presentation: PresentationItem(name: p.name, presentationId: p.id, groupOrder: groupOrder,
        displayPresetId: at.kind == AddTextKind.text ? '' : null)),
    ], s);
    if (_disposed) return;
    _pickerBeforeDraft = null;
    if (plan.id != at.planId) return;
    library.value = false;
    review(itemId);
  }

  PresentationItem? displaySource(Item item) {
    if (item.hasPresentation()) return item.presentation;
    if (show.core.protocolMinor >= 24 && item.hasMedia() && item.media.standalone) return mediaStyle(item.media);
    return null;
  }

  /// [ownFile] false takes the file of the card away in the same step, so a background chosen after it shows.
  Future<void> setDisplayPreset(Set<String> ids, String? preset, S s, {Rundown? expected, DisplayPreset? layout, String? done, bool ownFile = true}) async {
    final current = activePlan;
    if (expected != null && (current?.id != expected.id || current?.revision != expected.revision)) {
      show.say(const StatusNote(Note.planChanged));
      return;
    }
    if (!canChange || current == null || ids.isEmpty) return;
    final editable = editableCards;
    final targets = current.segments.expand((g) => g.items).where((item) =>
        ids.contains(item.id) && editable.contains(item.id) && displaySource(item) != null).toList();
    if (targets.length != ids.length) {
      show.say(const StatusNote(Note.planChanged));
      return;
    }
    final message = done ?? (ids.length > 1 ? s.cardBatchSaved(ids.length) : s.cardPresetSaved);
    final saved = await editSegments(this, s, message, (segments) {
      for (final item in segments.expand((segment) => segment.items).where((item) => ids.contains(item.id))) {
        if (!ownFile && item.hasPresentation()) item.presentation.clearBackgroundPath();
        if (layout != null) {
          final copy = layout.deepCopy();
          if (copy.look.id != 'card:${item.id}') {
            copy.look.slideMotions.clear();
            copy.look.directions.removeWhere((v) => v.slideId.isNotEmpty);
          }
          copy.look.id = 'card:${item.id}';
          if (copy.hasStage()) copy.stage..id = '${copy.look.id}:stage'..name = 'card-stage:${copy.look.id}';
          // The core keeps only what differs from this preset, so the card follows it.
          final from = show.core.protocolMinor >= 84 ? preset : null;
          if (item.hasMedia()) {
            item.media.displayOverride = copy;
            if (from == null) { item.media.clearDisplayPresetId(); } else { item.media.displayPresetId = from; }
          } else {
            item.presentation.displayOverride = copy;
            if (from == null) { item.presentation.clearDisplayPresetId(); } else { item.presentation.displayPresetId = from; }
          }
        } else if (item.hasMedia()) {
          if (!item.media.displayOverride.hasOwn()) item.media.clearDisplayOverride();
          if (preset == null) { item.media.clearDisplayPresetId(); } else { item.media.displayPresetId = preset; }
        } else {
          // The background a card chose stays when it takes another preset.
          if (!item.presentation.displayOverride.hasOwn()) item.presentation.clearDisplayOverride();
          if (preset == null) { item.presentation.clearDisplayPresetId(); } else { item.presentation.displayPresetId = preset; }
        }
      }
    }, staleMessage: s.planChanged);
    // Keep the durable Undo receipt free of instructions for a past take.
    if (saved && !_disposed && plan.id == current.id) {
      _hintLiveDisplay(s, current.id, ids, undo: plan.lastEdit);
    }
  }

  /// The songs of the open rundown, for the library of backgrounds. Null: none can take one now.
  BackgroundSongs? songsForBackground(S s, SetupController setup) {
    final current = activePlan, room = programScreen(show.lib.value);
    if (!canChange || current == null || room == null || room.alpha || show.core.protocolMinor < 81) return null;
    final names = show.lib.value.presentations, editable = editableCards, live = show.liveSegment.value;
    final cards = {
      for (final segment in current.segments) for (final item in segment.items)
        if (item.hasPresentation() && editable.contains(item.id) && const {'Song', 'SING'}.contains(
            names[item.presentation.presentationId]?.library)) item.id: (item, segment.name)};
    if (cards.isEmpty) return null;
    return (
      cards: [for (final (i, MapEntry(key: id, value: (item, segment))) in cards.entries.indexed) (id: id,
        name: '${i + 1}. ${item.presentation.name.isNotEmpty ? item.presentation.name : names[item.presentation.presentationId]!.name}',
        detail: _songPlace(s, item.presentation, [if (live?.rundownId == current.id && live?.itemId == id) s.live, segment]),
        path: item.presentation.displayOverride.look.directions.where((d) => d.screenId == room.id && d.slideId.isEmpty).firstOrNull?.scene ?? '')],
      use: (id, path) => unawaited(_useBackground(s, setup, current, room, id, cards[id]!.$1.presentation, path)));
  }

  /// Tells two cards of the same song apart: the segment, the name of its order and what it shows.
  String _songPlace(S s, PresentationItem card, List<String> at) {
    final doc = show.cachedDoc(card.presentationId);
    final order = arrangementTitle(doc?.presentation.arrangements.where((a) => a.id == card.arrangement).firstOrNull);
    return [...at, ?order, s.slides(doc?.orderForItem(card).length ?? show.lib.value.presentations[card.presentationId]!.slides)].join(' · ');
  }

  Future<void> _useBackground(S s, SetupController setup, Rundown at, ScreenInfo room, String id, PresentationItem card, String path) async {
    final doc = await show.loadDoc(card.presentationId), slide = doc?.orderForItem(card).firstOrNull?.slide;
    if (_disposed) return;
    if (doc == null || slide == null) { show.say(const StatusNote(Note.planChanged)); return; }
    final style = slideOutput(setup, doc.presentation, card, slide, room.id);
    await setDisplayPreset({id}, card.hasDisplayPresetId() ? card.displayPresetId : null, s, expected: at, done: s.bgSongChanged(doc.presentation.name),
      layout: _cardBackground(id, card, doc, style.look, room.id, path));
  }

  bool _hintLiveDisplay(S s, String? planId, Set<String> items, {StatusNote? undo}) {
    final active = show.liveSegment.value;
    if (active == null || active.rundownId != planId || !items.contains(active.itemId)) return false;
    final hint = show.core.protocolMinor < 50 ? s.cardPresetOnReturn :
        show.air.value.playingMedia == null ? s.cardDisplayNext : s.mediaDisplayNext;
    show.say(StatusNote(Note.editor, arg: hint, undo: undo?.undo ?? false, onUndo: undo?.onUndo), untilTake: true);
    return true;
  }

  void _displaySaved(S s, ItemLocation item) {
    if (!_disposed && !_hintLiveDisplay(s, item.planId, {item.itemId})) {
      show.say(StatusNote(Note.editor, arg: s.cardPresetSaved));
    }
  }

  Future<void> setCardStyle(CardStyleDraft draft, DisplayPreset? style, List<VerseBreaks> breaks, S s) async {
    if (draft.media case final media?) {
      if (style == null) return;
      await _changeMedia(draft.item, media, s, (m) {
        if (show.core.protocolMinor < 84) m.clearDisplayPresetId();
        m.displayOverride = style;
      });
      _displaySaved(s, draft.item);
      return;
    }
    await _editItem(draft.item, s, (item) {
      final plan = show.lib.value.rundown(draft.item.planId);
      if (!item.hasPresentation() || item.presentation != draft.original || plan?.archived == true ||
          plan != null && item.level == ItemLevel.ITEM_LEVEL_TEMPLATE ||
          show.doc(item.presentation.presentationId)?.revision != draft.doc?.revision) {
        throw CoreError(ErrorCode.ERROR_CODE_STALE_REVISION, s.layoutStale);
      }
      if (style != null) {
        if (show.core.protocolMinor < 84) item.presentation.clearDisplayPresetId();
        item.presentation.displayOverride = style;
      }
      if (!listEquals(breaks, draft.original.slideRange.verses)) {
        if (breaks.isEmpty) {
          item.presentation.clearSlideRange();
        } else {
          item.presentation.slideRange = SlideRange(verses: breaks);
        }
      }
    });
    _displaySaved(s, draft.item);
  }

  Future<void> insertSetlist(PasteLocation at, List<Item> items, S s) async {
    await _appendItems(at.planId, at.segmentId, items, s);
    if (_disposed || items.isEmpty) return;
    _pickerBeforeDraft = null;
    if (plan.id != at.planId) return;
    library.value = false;
    review(items.first.id);
    final name = activePlan?.segments.where((g) => g.id == at.segmentId).firstOrNull?.name ?? at.name;
    show.say(StatusNote(Note.editor, arg: s.setlistAdded(items.length, name)));
  }

  // Resolve both IDs at confirmation. A reorder must never redirect an
  // insertion and a retry must not duplicate a card moved to another segment.
  Future<void> _appendItems(String planId, String segmentId, List<Item> items, S s) async {
    final lib = show.lib.value;
    final rundown = lib.rundown(planId)?.deepCopy();
    final template = lib.template(planId)?.deepCopy();
    final segments = rundown?.segments ?? template?.segments ?? const <Segment>[];
    final segment = segments.where((g) => g.id == segmentId).firstOrNull;
    if (segment == null || rundown?.archived == true) throw CoreError(ErrorCode.ERROR_CODE_NOT_FOUND, s.editPasteMissingSegment);
    final existing = segments.expand((g) => g.items).map((i) => i.id).toSet();
    final pending = items.where((i) => !existing.contains(i.id)).toList();
    if (pending.isNotEmpty) {
      segment.items.addAll(pending);
      await _storeEdit(rundown, template, s, (groups) {
        final placed = groups.where((g) => g.id == segmentId).firstOrNull?.items;
        return placed != null && pending.every((i) => i.id.isNotEmpty && placed.any((v) => v.id == i.id));
      });
    }
  }

  void dispose() {
    _disposed = true;
    _deckTransfer?.dispose();
    materials.dispose();
    plan.dispose();
    _controls = null;
    _page.dispose();
    _renaming.dispose();
    _archiveOpen.dispose();
    _addButton.dispose();
    _detailBack.dispose();
    _orderButton.dispose();
    _optionsButton.dispose();
    kind.dispose();
    open.dispose();
    preset.dispose();
    library.dispose();
    _reopenLibrary.dispose();
    target.dispose();
    paste.dispose();
    selectedCards.dispose();
    choosingCards.dispose();
    cardStyle.dispose();
    mediaTarget.dispose();
    mediaReturnFocus.dispose();
    repairing.dispose();
    previewVersion.dispose();
    filmstrip.dispose();
  }
}

/// Changes the segments of the rundown or template open in Edit as a whole (rename, add, remove,
/// reorder); applies at once, and the note's Undo puts the segments back. A rundown's segment from the
/// template keeps its items: the core refuses what only the template may change.
Future<bool> editSegments(EditView v, S s, String note, void Function(List<Segment>) f, {String? staleMessage}) =>
    _editDocument(v, s, note, change: f, staleMessage: staleMessage);

Future<bool> _editDocument(EditView v, S s, String note, {
  void Function(List<Segment>)? change,
  String? name,
  String? staleMessage,
  bool Function()? nameConfirmed,
  String? addedSegment,
  bool keep = false,
}) async {
  final c = v.show;
  final original = v.activePlan;
  if (!v.canChange || original == null) return false;
  final id = original.id;
  final template = c.lib.value.template(id);
  bool canUndo() {
    final lib = c.lib.value;
    final revision = template == null ? lib.rundown(id)?.revision : lib.template(id)?.revision;
    return revision == original.revision + 1;
  }
  Future<void> save({required bool undo}) async {
    if (template == null) {
      final next = original.deepCopy();
      if (!undo) {
        if (keep) next.clearDeleteRequestedBy();
        if (name != null) next.name = name;
        change?.call(next.segments);
      }
      await c.editRundown(next);
    } else {
      final next = template.deepCopy();
      if (!undo) {
        if (name != null) next.name = name;
        change?.call(next.segments);
      }
      await c.editTemplate(next);
    }
  }
  try {
    try {
      await save(undo: false);
    } on CoreError catch (e) {
      if (addedSegment == null || !await c.editConfirmed(e, (lib) {
        final segments = lib.rundown(id)?.segments ?? lib.template(id)?.segments;
        return segments?.any((g) => g.id == addedSegment) == true;
      })) {
        rethrow;
      }
    }
    if (nameConfirmed != null && !nameConfirmed()) return false;
    var undoing = false;
    final receipt = StatusNote(Note.editor, arg: note, undo: true, onUndo: () async {
      if (undoing || !c.liveControlsAvailable) return;
      if (!canUndo() || v._disposed || v.plan.id != id) {
        c.say(StatusNote(Note.refused, arg: staleMessage ?? s.segmentUndoChanged));
        return;
      }
      undoing = true;
      try {
        await save(undo: true);
        if (!v._disposed && v.plan.id == id) c.say(StatusNote(Note.editor, arg: s.edEditUndone));
      } on CoreError catch (e) {
        c.say(StatusNote(Note.refused, arg: e.code == ErrorCode.ERROR_CODE_CORE_UNAVAILABLE ? s.editSaveUnconfirmed : e.message));
      } finally {
        undoing = false;
      }
    });
    v.plan.rememberEdit(id, original.revision + 1, receipt);
    return true;
  } on CoreError catch (e) {
    // A lost reply does not say whether the booth saved the name.
    if (nameConfirmed != null && e.code == ErrorCode.ERROR_CODE_CORE_UNAVAILABLE) return false;
    if (nameConfirmed != null && e.code == ErrorCode.ERROR_CODE_SAVE_FAILED) rethrow;
    c.say(StatusNote(Note.refused, arg: e.code == ErrorCode.ERROR_CODE_CORE_UNAVAILABLE ? s.editSaveUnconfirmed : e.message));
    return false;
  }
}

void _moveToSegment(EditView view, S s, Set<String> ids, Segment target) => editSegments(view, s, s.cardMoved(target.name), (groups) {
  final to = groups.where((g) => g.id == target.id).firstOrNull;
  if (to == null) return;
  final moving = [for (final g in groups) for (final item in g.items) if (ids.contains(item.id)) item];
  for (final g in groups) {
    g.items.removeWhere((item) => ids.contains(item.id));
  }
  to.items.addAll(moving);
});

/// The card menu's Move to segment: the other segments, one press each.
void _chooseSegment(BuildContext context, EditView view, String cardId, String name) {
  final s = S.of(context);
  final others = [for (final g in view.activePlan?.segments ?? const <Segment>[]) if (!g.items.any((i) => i.id == cardId)) g];
  final title = s.cardMoveNamed(name);
  openReview(context, title, (close) => MpArrive(panel: true, child: SingleChildScrollView(child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        Expanded(child: Semantics(header: true, child: Text(title, style: MpTheme.of(context).subtitle))),
        MpButton(icon: MpIcons.x, tooltip: s.cancelTip, kind: ButtonKind.ghost, onPressed: close),
      ]),
      const SizedBox(height: MpSpace.s2),
      for (final (i, segment) in others.indexed)
        MpButton(label: segment.name.isEmpty ? s.segmentUntitled : segment.name, tooltip: s.cardMoveToTip(segment.name),
          kind: ButtonKind.ghost, expand: true, large: true, wrapLabel: true, autofocus: i == 0,
          onPressed: () { close(); _moveToSegment(view, s, {cardId}, segment); }),
    ],
  ))), width: 360 * MpTheme.of(context).textScale);
}

/// "Sunday" from a rundown's date, in the operator's language.
String _weekday(S s, String date) {
  final d = DateTime.tryParse(date);
  return d == null ? '' : [s.dayMon, s.dayTue, s.dayWed, s.dayThu, s.dayFri, s.daySat, s.daySun][d.weekday - 1];
}

String _schedule(Rundown r) => rundownSchedule(r).replaceAll('–', '\u2060–\u2060');

int _bySchedule(Rundown a, Rundown b) {
  final order = a.date.compareTo(b.date);
  return order != 0 ? order : a.startMinute.compareTo(b.startMinute);
}

/// Edit's left rail: New rundown, the rundowns in use, templates, the screens' display presets and
/// outputs, and the archive of imported ProPresenter playlists.
class EditRail extends StatelessWidget {
  const EditRail({super.key, required this.view, required this.setup});
  final EditView view;
  final SetupController setup;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final c = view.show;
    final compactDate = MediaQuery.sizeOf(context).width / t.textScale < minWindow.width;
    return ListenableBuilder(
      listenable: Listenable.merge([c.lib, c.playlistId, c.air, c.temp, c.core.link, view.kind, view.open, view.preset, view._archiveOpen, setup.looks]),
      builder: (context, _) {
        final lib = c.lib.value;
        final kind = view.kind.value;
        final open = view.openId;
        final liveId = c.onAirRundown?.id;
        final current = lib.rundowns.where((r) => !r.archived).toList()..sort(_bySchedule);
        final archive = [...lib.rundowns.where((r) => r.archived), ...lib.allPlaylists.where((p) => lib.rundown(p.id) == null)];
        Widget section(String label, [Widget? trailing]) => Container(
          key: ValueKey(label),
          margin: const EdgeInsets.fromLTRB(MpSpace.s3, MpSpace.s1, MpSpace.s3, 0),
          padding: const EdgeInsets.only(top: MpSpace.s0),
          constraints: BoxConstraints(minHeight: t.height(MpHeight.controlLg)),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: t.c.strokeSubtle))),
          child: Row(children: [
            Expanded(child: Semantics(header: true, child: Text(label, style: t.label.copyWith(color: t.c.text3)))),
            ?trailing,
          ]),
        );
        Widget row(String name, {String? meta, int metaLines = 2, String? count, required bool on, required VoidCallback tap,
            MpIcons icon = MpIcons.list, double indent = 0, bool live = false, Object? document}) {
          final actions = [
            ObjectAction(s.openDetails, icon, tap),
            if (document != null && !c.remoteReadOnly) _deleteAction(context, view, document),
          ];
          final managed = document != null && !c.remoteReadOnly;
          final entry = RailEntry(
            name: name, meta: meta ?? count ?? '', metaLines: metaLines, selected: on, onTap: tap, icon: icon, indent: indent,
            live: live, end: managed ? t.height(MpHeight.control) : 0,
          );
          return managed ? _documentMenu(s, name, actions, entry) : entry;
        }
        final presets = view._presetNames;
        final modern = c.core.protocolMinor >= 23;
        final expanded = !modern || view._archiveOpen.value;
        final create = Padding(
          key: const ValueKey('new-rundown'),
          padding: const EdgeInsets.fromLTRB(MpSpace.s1, MpSpace.s0, MpSpace.s1, MpSpace.s0),
          child: RundownDetailsButton(show: c, suggestedDate: nextSunday(), onSaved: view.openSavedRundown),
        );
        final library = row(s.inspectorLibrary, icon: MpIcons.layers,
          on: kind == EditKind.library, tap: () => view.show_(EditKind.library));
        final tools = [
          if (modern) ...[
            row(s.displayPresets, icon: MpIcons.image, on: kind == EditKind.preset, tap: () => view.browsePresets(setup)),
            if (setup.canConfigureDevices)
              row(s.outputs, icon: MpIcons.monitor, on: kind == EditKind.outputs, tap: () => view.show_(EditKind.outputs)),
          ],
        ];
        final fixed = MediaQuery.sizeOf(context).height > 180 + t.height(MpHeight.controlLg) * 6;
        final shortcuts = DecoratedBox(
          decoration: BoxDecoration(border: Border(top: BorderSide(color: t.c.strokeRegion))),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: MpSpace.s0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: tools),
          ),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (fixed) ...[
              const SizedBox(height: MpSpace.s1),
              library,
            ],
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: MpSpace.s4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!fixed) library,
                    if (current.length > 1) section(s.rundowns)
                    else Padding(padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3, vertical: MpSpace.s1),
                      child: Container(height: 1, color: t.c.strokeSubtle)),
                    create,
                    for (final r in current)
                      row(
                        r.name,
                        metaLines: (r.hasStartMinute() ? 3 : 2) + (r.deleteRequestedBy.isEmpty ? 0 : 1),
                        meta: [if (r.deleteRequestedBy.isNotEmpty) s.deleteRequested, [if (!compactDate || !r.hasStartMinute()) _weekday(s, r.date), _schedule(r).replaceFirst(' · ', '\n')]
                              .where((x) => x.isNotEmpty).join(', '),
                          if (lib.template(r.templateId) case final template? when template.name != r.name) s.fromTemplateNamed(template.name)]
                            .where((x) => x.isNotEmpty)
                            .join(' · '),
                        on: kind == EditKind.rundown && open == r.id,
                        live: liveId == r.id, document: r,
                        tap: () => view.show_(EditKind.rundown, id: r.id),
                      ),
                    section(
                      s.templates,
                      RundownDetailsButton(show: c, template: true, onSaved: (id) => view.show_(EditKind.template, id: id)),
                    ),
                    for (final tp in lib.templates)
                      row(
                        tp.name,
                        icon: MpIcons.grid,
                        meta: s.templateMeta(tp.segments.length, tp.segments.fold(0, (n, g) => n + g.items.length)),
                        on: kind == EditKind.template && open == tp.id, document: tp,
                        tap: () => view.show_(EditKind.template, id: tp.id),
                      ),
                    if (!modern) ...[
                    section(s.screens),
                    row(
                      s.displayPresets,
                      meta: c.core.protocolMinor < 14 ? presets.join(', ') : null,
                      icon: MpIcons.image,
                      on: kind == EditKind.preset && view.preset.value == null,
                      tap: () {
                        view.preset.value = presets.firstOrNull;
                        view.show_(EditKind.preset);
                      },
                    ),
                    if (kind == EditKind.preset)
                      for (final p in presets)
                        row(c.core.protocolMinor >= 14 ? presetLabel(s, p) : p,
                          on: view.preset.value == p, indent: MpSpace.s1,
                          tap: () => view.preset.value = p),
                    if (setup.canConfigureDevices)
                      row(s.outputs, icon: MpIcons.monitor, on: kind == EditKind.outputs, tap: () => view.show_(EditKind.outputs)),
                    ],
                    if (archive.isNotEmpty)
                      if (modern)
                        Padding(
                          padding: const EdgeInsets.all(MpSpace.s1),
                          child: MpDisclosureRow(label: s.archive, open: expanded,
                            onPressed: () => view._archiveOpen.value = !expanded),
                        )
                      else
                        section(s.archive),
                    if (archive.isNotEmpty)
                      MpReveal(visible: expanded, keepInView: true, child: Builder(builder: (_) =>
                        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          for (final a in archive)
                            if (a is Rundown)
                              row(a.name, count: s.planItems(a.segments.fold(0, (n, g) => n + g.items.length)), on: kind == EditKind.rundown && open == a.id, tap: () => view.show_(EditKind.rundown, id: a.id))
                            else if (a is PlaylistNode)
                              row(a.name, count: s.planItems(a.items.where(playableItem).length), on: kind == EditKind.rundown && open == a.id, tap: () => view.show_(EditKind.rundown, id: a.id)),
                        ]),
                      )),
                    if (!fixed && modern) shortcuts,
                  ],
                ),
              ),
            ),
            if (fixed && modern) shortcuts,
          ],
        );
      },
    );
  }
}

/// The first slide of a presentation as cards and the inspector draw it, and its background file.
({Slide? slide, String background}) firstOf(ShowController c, PlaylistItem it) {
  if (!it.hasPresentation()) return (slide: null, background: it.hasMedia() ? it.media.name : '');
  final item = it.presentation;
  final doc = c.doc(item.presentationId);
  final order = doc?.orderForItem(item) ?? const <SlideRef>[];
  final first = const {'Song', 'SING'}.contains(doc?.presentation.library)
      ? order.elementAtOrNull(songPreviewPage(order))
      : order.where((x) => x.enabled).firstOrNull ?? order.firstOrNull;
  var bg = '';
  for (final sl in order) {
    final m = sl.slide.actions.where((a) => a.hasMedia() && !a.media.foreground).firstOrNull;
    if (m != null) {
      bg = m.media.path.split(RegExp(r'[\\/]')).last;
      break;
    }
  }
  return (slide: first?.slide, background: bg);
}

/// An item card's picture: the first slide's words over its background (a stand-in picture with the
/// file's name), or the picture or video file of a media item.
class ItemPicture extends StatelessWidget {
  const ItemPicture({super.key, required this.show, required this.item, this.category,
    this.hasIssue = false, this.hasNote = false});
  final String? category;
  final bool hasIssue, hasNote;
  final ShowController show;
  final PlaylistItem item;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    if (item.hasPresentation() && show.receivingCanva(item.presentation.presentationId)) {
      return CanvaTransfer(show: show, id: item.presentation.presentationId);
    }
    final f = firstOf(show, item);
    final words = f.slide == null ? '' : SlideRef(0, f.slide!, Group()).text;
    // The Readiness button and myPlan mark occupy the lower corners.
    final left = hasIssue ? MpHeight.control + MpSpace.s1 : MpSpace.s0;
    final right = hasNote ? MpSpace.s4 + MpSpace.s1 : MpSpace.s0;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (f.background.isNotEmpty && item.hasPresentation()) const BackgroundStandIn(),
        if (item.hasMedia()) Center(child: MpIcon(isVideo(item) ? MpIcons.film : MpIcons.image, color: t.c.text3)),
        if (!item.hasMedia() && words.isEmpty && f.background.isEmpty)
          Center(child: MpIcon(itemIcon(item, show.lib.value, category: category), size: 26, color: t.c.text3)),
        if (words.isNotEmpty)
          Padding(
            // Reserve the corner actions even before hover. Keep the first
            // line below them and the last one above any file caption.
            padding: EdgeInsets.fromLTRB(left + MpSpace.s0, MpSpace.s0 + MpHeight.control,
              right + MpSpace.s0, f.background.isEmpty ? MpSpace.s3 : 22),
            child: Center(
              child: MpTooltip(message: words, onlyWhenClipped: true, child: Text(
                words.split('\n').take(2).join('\n'),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: t.caption.copyWith(color: const Color(0xFFFFFFFF), fontWeight: MpFont.wStrong),
              )),
            ),
          ),
        if (f.background.isNotEmpty)
          Positioned(
            left: left,
            right: right,
            bottom: MpSpace.s0,
            child: Container(
              height: 16 * t.textScale,
              padding: const EdgeInsets.symmetric(horizontal: MpSpace.s0),
              decoration: BoxDecoration(color: const Color(0xBF000000), borderRadius: BorderRadius.circular(3)),
              child: Row(
                children: [
                  MpIcon(item.hasMedia() && !isVideo(item) ? MpIcons.image : MpIcons.film, size: 12, color: t.c.text2),
                  const SizedBox(width: MpSpace.s0),
                  Expanded(child: MpTooltip(message: f.background, onlyWhenClipped: true,
                    child: Text(f.background, style: t.caption.copyWith(height: 1), maxLines: 1, overflow: TextOverflow.ellipsis))),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// The centre of Edit: a rundown or a template as rows of segments with their item cards, the same
/// cards as in Live. A click opens a card in the inspector; Delete removes it (Ctrl+Z brings it back),
/// Alt+Left and Alt+Right move it. Items from the template are locked in a rundown. Every edit applies
/// at once, and nothing goes on air by itself.
class Storyboard extends StatefulWidget {
  const Storyboard({super.key, required this.view, required this.reveal, this.onIssue, this.setup, this.onLive});
  final VoidCallback? onLive;
  final SetupController? setup;
  final EditView view;
  final ValueChanged<int>? onIssue;
  final ValueNotifier<int?> reveal;

  @override
  State<Storyboard> createState() => _StoryboardState();
}

class _Remove extends Intent {
  const _Remove();
}

class _Move extends Intent {
  const _Move(this.step);
  final int step;
}

class _UndoRemove extends Intent {
  const _UndoRemove();
}

class _EndCardSelection extends Intent {
  const _EndCardSelection();
}

class _SelectAllCards extends Intent {
  const _SelectAllCards();
}

class _StoryboardState extends State<Storyboard> {
  final _segKeys = <int, GlobalKey>{};
  final _focus = FocusNode(debugLabel: 'storyboard');
  int _opening = 0;
  late final ScrollController _cards = ScrollController(initialScrollOffset: _startAt())..addListener(() {
    if (_cards.hasClients && _cards.positions.length == 1) {
      v.show.recovery?.set('scroll', {'plan': plan.id, 'offset': _cards.offset});
    }
  });

  double _startAt() {
    final scroll = v.show.recovery?.read('scroll');
    return scroll?['plan'] == plan.id ? draftOffset(scroll?['offset']) : 0;
  }

  EditView get v => widget.view;
  PlanController get plan => v.plan;
  late final _pictures = StoryPictures(v.show.core);

  @override
  void initState() {
    super.initState();
    widget.reveal.addListener(_reveal);
  }

  @override
  void dispose() {
    widget.reveal.removeListener(_reveal);
    _pictures.dispose();
    _cards.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _reveal() {
    final k = widget.reveal.value;
    if (k == null) return;
    final ctx = _segKeys[k]?.currentContext;
    if (ctx != null) Scrollable.ensureVisible(ctx, duration: Duration.zero);
  }

  /// A template-level item in a rundown: changed only in the template.
  bool _locked(int i) {
    final lib = v.show.lib.value;
    final r = lib.rundown(plan.id);
    if (r == null) return false;
    final id = flat(r).ids[i];
    return r.segments.expand((g) => g.items).any((it) => it.id == id && it.level == ItemLevel.ITEM_LEVEL_TEMPLATE);
  }

  void _remove() {
    if (!v.canChange || v.selectingCards) return;
    final i = plan.selectedItem.value;
    if (i == null || plan.playlist?.items.elementAtOrNull(i)?.hasHeader() != false || _locked(i)) return;
    _removeCard(i);
  }

  void _removeCard(int i) {
    if (!v.canChange) return;
    _focus.requestFocus();
    plan.remove(i);
  }

  Future<void> _moveCard(int from, int to) async {
    final id = plan.id;
    final doc = v.activePlan;
    final card = doc == null ? null : flat(doc).ids.elementAtOrNull(from);
    try {
      await plan.move(from, to);
      if (!mounted || plan.id != id) return;
      final current = v.activePlan;
      final index = card == null ? to : current == null ? -1 : flat(current).ids.indexOf(card);
      if (index >= 0 && plan.selectedItem.value != index) plan.selectItem(index);
    } on CoreError {
      // PlanController has reported the refusal. Keep the original selection.
    }
  }

  /// A card dragged from [from] and dropped before the entry at [before] (a card, or the end of a
  /// segment). Template items in a rundown stay where they are.
  void _drop(int from, int before) {
    if (!v.canChange || from == before || _locked(from)) return;
    final to = from < before ? before - 1 : before;
    if (to == from) return;
    _moveCard(from, to);
  }

  bool _canMove(int i, int step, List<PlaylistItem> items, bool Function(int) locked) {
    final to = i + step;
    return to >= 0 && to < items.length && !(to == 0 && items[0].hasHeader()) &&
        (items[to].hasHeader() || !locked(to));
  }

  /// One place left or right; past a segment's header the card ends the segment before or starts the
  /// one after.
  void _move(int step) {
    if (!v.canChange || v.selectingCards) return;
    final i = plan.selectedItem.value;
    final items = plan.playlist?.items ?? const <PlaylistItem>[];
    if (i == null || items.elementAtOrNull(i)?.hasHeader() != false || _locked(i)) return;
    if (_canMove(i, step, items, _locked)) _moveCard(i, i + step);
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final c = v.show;
    return ListenableBuilder(
      listenable: Listenable.merge([
        c.lib, c.air, c.docsVersion, plan.selectedItem, v.kind, v.open,
        v.filmstrip, plan.playlistId, c.playlistId, plan.check, c.displayVersion, c.core.link,
        v.selectedCards, v.choosingCards, plan.focusFinding, v.target, v.library, v._page, v.mediaTarget, v.materials, v._renaming,
        c.canvaChecks, c.laptopLink, ?widget.setup?.presetsUnavailable,
      ]),
      builder: (context, _) {
        final lib = c.lib.value;
        final id = plan.id;
        final pl = plan.playlist;
        final r = lib.rundown(id);
        final tpl = lib.template(id);
        final canEditSegments = v.canChange && !v.selectingCards && (tpl != null || r != null);
        final items = pl?.items ?? const <PlaylistItem>[];
        final findings = plan.cardIssues;
        final issues = cardIssueLabels(s, plan, findings);
        final segs = segmentsOf(items, untitled: s.segmentUntitled);
        final segmentById = {for (final g in [...?r?.segments, ...?tpl?.segments]) g.id: g};
        final finding = plan.focusFinding.value;
        final repair = segmentById[finding?.segmentId];
        if (repair != null && c.core.protocolMinor >= 22 && !c.remoteReadOnly &&
            r?.archived != true && !v._segmentPortal.isShowing) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || plan.focusFinding.value != finding || plan.id != id) return;
            plan.focusFinding.value = null;
            v.openSegmentMedia(repair, repair: finding!.text);
          });
        }
        // An insertion targets a segment. Keep the previous card for Escape,
        // without highlighting it or routing Delete and Move to an invisible selection.
        final inserting = v.library.value && v.mediaTarget.value == null && canEditSegments;
        final selected = inserting ? null : plan.selectedItem.value;
        final layout = LayoutClass.current(context);
        final fullInspector = layout.wideOrMore && !layout.short && !v.library.value &&
            v._page.value == _InspectorPage.card && v._renaming.value == null;
        final live = c.boothConnected ? c.onAirItemFor(id) : null;
        final scheduled = r != null && !r.archived && c.core.protocolMinor >= 22;
        final title = tpl?.name ?? (scheduled ? r.name : pl?.name ?? s.noRundown);
        final documentName = canEditSegments && c.boothConnected && id != null && (tpl != null || scheduled)
            ? _NameDraft(_NamePlace.document, id, id, title) : null;
        final namingDocument = documentName?.at(v._renaming.value) == true;
        final canOpen = c.core.protocolMinor >= 22 && widget.onLive != null && r != null && !r.archived &&
            c.playlistId.value != r.id && !serviceOn(c.air.value) && c.liveControlsAvailable &&
            items.any((it) => it.hasMedia() || it.hasPresentation() && lib.presentations.containsKey(it.presentation.presentationId));
        final meta = tpl != null ? s.templateHead : pl == null ? null
            : r == null || r.archived ? s.archiveHead : scheduled ? _schedule(r) : s.rundownHead;
        final receives = {for (final g in segmentById.values) g.id: _receives(g)};
        final ids = r != null ? flat(r).ids : (tpl != null ? flat(templateRundown(tpl)).ids : const <String>[]);
        final planned = {
          for (final segment in r?.segments ?? tpl?.segments ?? const <Segment>[])
            for (final card in segment.items) card.id: card,
        };
        Item? plannedAt(int index) => planned[ids.elementAtOrNull(index)];
        bool lockedAt(int index) => r != null && plannedAt(index)?.level == ItemLevel.ITEM_LEVEL_TEMPLATE;
        final compact = !(v.filmstrip.value ?? MediaQuery.sizeOf(context).width >= 1200 * t.textScale);
        bool namingRow(int index) => compact && !v.selectingCards && v._renaming.value?.place == _NamePlace.row &&
            v._renaming.value?.document == id && v._renaming.value?.id == ids.elementAtOrNull(index);
        String? cardInfo(int i) => _cardInfo(s, plannedAt(i), items[i], c);
        final doc = v.activePlan;
        PlanTransfer? transferAt(int i) {
          final card = plannedAt(i);
          return doc == null || card == null ? null : v.materials.transfer(doc, card);
        }
        bool? reviewAt(int i) {
          final item = plannedAt(i);
          return doc == null || item == null ? null : v.materials.pending(doc, item);
        }
        String titleAt(int index) => itemLabel(items[index], lib.presentations);
        final editable = v.editableCards;
        final selectable = {
          for (final (i, item) in items.indexed)
            if (i < ids.length && !item.hasHeader() && editable.contains(ids[i])) i,
        };
        // One shared background can mark every card. Open its single finding
        // even when this is the last affected card in the segment.
        VoidCallback? openIssue(int i) => !v.selectingCards && issues.containsKey(i) && widget.onIssue != null
            ? () => widget.onIssue!(findings[i]!.item)
            : null;
        String issueHint(int i) {
          final f = findings[i]!;
          final title = titleAt(i);
          return [title, if (f.slide != null) s.planSlide(f.slide! + 1), findingText(s, f, itemName: title)].join(' · ');
        }
        void select(int i, {bool single = false}) {
          _opening++;
          final keyboard = HardwareKeyboard.instance;
          if (!single && c.core.protocolMinor >= 14 && ids.isNotEmpty && (v.selectingCards ||
              keyboard.isControlPressed || keyboard.isMetaPressed || keyboard.isShiftPressed)) {
            if (!selectable.contains(i)) return;
            final next = v.selectedCards.value.intersection(editable);
            if (!v.selectingCards && selected != i && selectable.contains(selected)) {
              next.add(ids[selected!]);
            }
            if (keyboard.isShiftPressed && selected != null && selected != i && selectable.contains(selected)) {
              final start = selected < i ? selected : i, end = selected > i ? selected : i;
              for (var k = start; k <= end; k++) {
                if (selectable.contains(k)) next.add(ids[k]);
              }
            } else if (!next.remove(ids[i])) {
              next.add(ids[i]);
            }
            v.choosingCards.value = true;
            v.selectedCards.value = next;
          }
          v._resetInspector();
          plan.selectItem(i);
          v.library.value = false;
          v.target.value = null;
          v.mediaTarget.value = null;
          _focus.requestFocus();
        }
        String kindAt(int i) {
          final it = items[i];
          if (it.hasMedia()) return it.media.standalone ? 'media' : 'background';
          final category = lib.presentations[it.presentation.presentationId]?.library ?? plannedAt(i)?.libraryCategory;
          return category == 'SING' ? 'Song' : category ?? it.whichKind().name;
        }
        final kindCounts = <String, int>{};
        for (final i in selectable) {
          kindCounts.update(kindAt(i), (n) => n + 1, ifAbsent: () => 1);
        }
        void selectKind(int i) {
          if (!selectable.contains(i) || id != plan.id || pl?.revision != plan.playlist?.revision) return;
          final kind = kindAt(i);
          plan.selectItem(i);
          v.selectAllCards({for (final j in selectable) if (kindAt(j) == kind) ids[j]});
          _focus.requestFocus();
        }
        VoidCallback? renameCard(int i) {
          final card = plannedAt(i);
          if (card == null || !_canTitleCard(v, card)) return null;
          return () {
            if (!mounted || plan.id != id || plan.playlist?.revision != pl?.revision || !_canTitleCard(v, card)) return;
            v.review(card.id);
            v._renaming.open(_NameDraft.card(v, card, row: compact));
          };
        }
        bool hasTitleDraft(int i) => v._renaming.hasCardDraft(id, ids.elementAtOrNull(i));
        String renameAction(int i) => hasTitleDraft(i) ? s.draftOpenCopy : s.rdRenameCard;
        String? draftHint(int i) => selected != i && hasTitleDraft(i) && renameCard(i) != null ? s.rdNameDraft : null;
        Widget cardMenu(int i, Segment? segment,
            Widget Function(FocusNode? focus, VoidCallback? press, VoidCallback? rename, Widget? tools) build) {
          final press = v.selectingCards && !selectable.contains(i) ? null : () => select(i);
          if (namingRow(i)) return build(null, press, renameCard(i), null);
          final row = items[i];
          final card = plannedAt(i);
          final canSelect = c.core.protocolMinor >= 14 && selectable.contains(i);
          final current = !v.selectingCards;
          final locked = lockedAt(i);
          final name = titleAt(i).isEmpty ? s.stageNote : titleAt(i);
          final enabled = current && !locked && v.canChange && c.boothConnected;
          final source = row.presentation.presentationId;
          final target = (id, card?.id, i, source, row.media.path);
          bool valid() => mounted && plan.id == id && plan.playlist?.revision == pl?.revision &&
              v.selectingCards == !current && c.boothConnected && v.canChange;

          Future<void> run(_CardTask task) async {
            if (!enabled || !valid()) return;
            if (plan.selectedItem.value != i || v.library.value || v._page.value != _InspectorPage.card) {
              select(i, single: true);
            }
            final ticket = ++_opening;
            if (source.isNotEmpty && c.cachedDoc(source) == null) await c.loadDoc(source);
            if (!mounted) return;
            await WidgetsBinding.instance.endOfFrame;
            if (!valid() || _opening != ticket || v.library.value || v._page.value != _InspectorPage.card ||
                plan.selectedItem.value != i || v.cardStyle.value != null || MpActionMenu.anyOpen) {
              return;
            }
            final controls = v._controls;
            if (controls == null || controls.target != target) return;
            final open = controls.actions[task] ?? (task == _CardTask.review ? controls.actions[_CardTask.content] : null);
            if (open != null && !c.receivingCanva(source)) {
              open();
            } else {
              c.say(StatusNote(Note.refused, arg: s.editOpenFailed));
            }
          }

          final options = enabled && (!row.hasPlaceholder() || r != null)
              ? _editActions(s, c, widget.setup, row, card, segment, run) : const <(_CardTask, ObjectAction)>[];
          final primary = switch (options.firstOrNull) {
            (_CardTask.content || _CardTask.layout || _CardTask.playback || _CardTask.review || _CardTask.findSong, final action) => action,
            _ => null,
          };
          final rename = current ? renameCard(i) : null;
          // Only omit actions already beside this card. Keep the direct
          // editor on hover and double-click, and the full menu elsewhere.
          final inPanel = fullInspector && current && selected == i && canSelect;
          final deck = options.any((entry) => entry.$1 == _CardTask.review);
          bool besideCard(_CardTask task) => inPanel && switch (task) {
            _CardTask.content => !deck,
            _CardTask.layout || _CardTask.order || _CardTask.appearance || _CardTask.findSong => true,
            _ => false,
          };
          final actions = [
            for (final (task, action) in options)
              if (!besideCard(task)) action,
            if (openIssue(i) case final open?) ObjectAction(s.planCheck, MpIcons.err, open),
            if (current && !inPanel) ObjectAction(s.inspectorItem, MpIcons.list, () => select(i, single: true)),
            if (current && locked && r != null && card != null && v.canChange)
              ObjectAction(s.editInTemplate, MpIcons.lock, () {
                if (!valid()) return;
                v.show_(EditKind.template, id: r.templateId);
                v.review(card.id);
              }),
            if (canSelect) ObjectAction(v.selectedCards.value.contains(ids[i]) ? s.deselectCard : s.selectCard, MpIcons.checkedBox, () {
              if (!valid()) return;
              if (!v.selectingCards) v.choosingCards.value = true;
              select(i);
            }, startsGroup: true),
            if (canSelect && (!current || kindCounts[kindAt(i)]! > 1)) ObjectAction(s.selectSameKind, MpIcons.grid, () {
              if (valid()) selectKind(i);
            }, keys: keyName(Keys.selectAll)),
            if (!current) ObjectAction(s.cardEndSelection, MpIcons.x, v.endCardSelection, keys: 'Esc'),
            if (enabled && _canMove(i, -1, items, lockedAt))
              ObjectAction(compact ? s.cardUp : s.cardEarlier, compact ? MpIcons.arrowUp : MpIcons.arrowLeft, () {
                if (valid()) _moveCard(i, i - 1);
              }, keys: keyName(compact ? Keys.moveEarlier : Keys.moveLeft)),
            if (enabled && _canMove(i, 1, items, lockedAt))
              ObjectAction(compact ? s.cardDown : s.cardLater, compact ? MpIcons.arrowDown : MpIcons.arrowRight, () {
                if (valid()) _moveCard(i, i + 1);
              }, keys: keyName(compact ? Keys.moveLater : Keys.moveRight)),
            if (current && canSelect && (v.activePlan?.segments.length ?? 0) > 1)
              ObjectAction(s.cardMove, MpIcons.list, () {
                if (!valid()) return;
                select(i, single: true);
                _chooseSegment(context, v, ids[i], name);
              }),
            if (rename != null) ObjectAction(renameAction(i), MpIcons.pencil, rename, startsGroup: true),
            if (enabled && !(row.hasPlaceholder() && transferAt(i)?.selected == true))
              ObjectAction(s.removeNamed(name), MpIcons.trash, () {
                if (valid()) _removeCard(i);
              }, keys: 'Del', startsGroup: rename == null),
          ];
          if (actions.isEmpty) return build(null, press, rename, null);
          return ObjectMenu.withTrigger(
            key: ValueKey((target, pl?.revision, current, enabled)),
            actions: actions,
            onOpen: () {
              _opening++;
              if (source.isNotEmpty && !c.receivingCanva(source)) c.doc(source);
            },
            trigger: (focus, toggle) {
              final more = s.segmentActions(name);
              final tools = !current ? null : Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.end, children: [
                if (primary != null) ...[
                  _CornerMark(icon: primary.icon, tip: s.cardShortcut(primary.label), label: '${primary.label} · $name',
                    onPressed: primary.run, compact: compact),
                  const SizedBox(width: 2),
                ],
                _CornerMark(icon: MpIcons.more, tip: more, label: more, onPressed: toggle, compact: compact),
                if (!compact && locked) const SizedBox(width: 26),
              ]);
              if (primary == null) return build(focus, press, rename, tools);
              return _CardClicks(select: press, open: primary.run, rename: rename,
                builder: (tap, title) => build(focus, tap, title, tools));
            },
          );
        }
        ValueChanged<SegmentPart?>? mediaAt(SegmentView group) =>
            !canEditSegments || c.core.protocolMinor < 22 || group.header == null ? null : (part) {
              final segment = segmentById[ids[group.header!]];
              if (segment != null) v.openSegmentMedia(segment, part: part);
            };
        String? timingAt(SegmentView group, int index) {
          if (c.core.protocolMinor < 22) return null;
          final section = group.header == null ? null : segmentById[ids.elementAtOrNull(group.header!)];
          final item = items[index];
          final rules = section?.media;
          if (item.hasMedia() && item.media.standalone) {
            if (rules?.advance != true && !media_path.isVideo(item.media.path)) return null;
            final last = rules != null && c.followingCard(items, index, rules, withinSegment: true) == null;
            if (last && !media_path.isVideo(item.media.path)) return s.segWait;
            // The header already states the default. Keep exceptions beside their cards.
            if (!media_path.isVideo(item.media.path) && (!item.media.hasPlayback() ||
                item.media.playback.onEnd == MediaEnd.MEDIA_END_INHERIT)) {
              return null;
            }
            return mediaTiming(s, item.media, rules, lastInSegment: last);
          }
          if (!item.hasPresentation() || rules?.advance != true) return null;
          if (!item.presentation.hasTiming()) return null;
          return slideTiming(s, item.presentation.timing);
        }
        return OverlayPortal(
          controller: v._segmentPortal,
          overlayChildBuilder: (_) => SegmentEditor(
            show: c, setup: widget.setup, planId: v._segmentPlanId, original: v._segmentOriginal,
            initialPart: v._segmentPart, repair: v._segmentRepair, sampleId: v._segmentSample, close: v._closeSegmentMedia,
            save: (value, countdown, followTiming) =>
                v.saveSegmentMedia(v._segmentPlanId, v._segmentOriginal, value, s, countdown, followTiming),
          ),
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RegionHeader(
              title,
              icon: tpl != null ? MpIcons.grid : MpIcons.list,
              // The name keeps its size when it cannot be edited, as while choosing cards.
              titleWidget: documentName != null ? _InlineName(key: ValueKey(id), view: v, target: documentName)
                  : Semantics(header: true, child: MpTooltip(message: title, onlyWhenClipped: true,
                      child: Text(title, style: t.title, maxLines: 1, overflow: TextOverflow.ellipsis))),
              meta: v.selectingCards || namingDocument ? null : meta,
              optionalMeta: tpl == null && r != null && !r.archived,
              trailing: namingDocument ? const [] : [
                if (canOpen && !v.selectingCards)
                  MpButton(
                    label: t.textScale <= 1.3 ? s.rdOpenLive : null, icon: MpIcons.monitor, tooltip: s.openInLiveTip,
                    kind: ButtonKind.quiet,
                    onPressed: () {
                      if (serviceOn(c.air.value)) return;
                      c.selectPlaylist(r.id);
                      widget.onLive!();
                    },
                  ),
                if (canEditSegments)
                  RundownDetailsButton(
                    key: ValueKey(id), show: c, id: id, template: tpl != null,
                  ),
                if ((v.selectingCards || selectable.isNotEmpty) && c.core.protocolMinor >= 14)
                  MpButton(icon: v.selectingCards ? MpIcons.check : MpIcons.checkedBox,
                    label: v.selectingCards
                        ? t.textScale < 1.65 ? s.segmentDone : null
                        : !canOpen && MediaQuery.sizeOf(context).width >= 1500 * t.textScale ? s.cardSelect : null,
                    tooltip: v.selectingCards ? s.cardEndSelection : s.cardSelect, selected: v.selectingCards, kind: ButtonKind.ghost,
                    onPressed: () {
                      if (v.selectingCards) {
                        v.endCardSelection();
                      } else {
                        v.choosingCards.value = true;
                        _focus.requestFocus();
                      }
                      v.library.value = false;
                      v.mediaTarget.value = null;
                    }),
                if (pl != null) MpButton(
                  icon: compact ? MpIcons.image : MpIcons.list,
                  label: !canOpen && !v.selectingCards && MediaQuery.sizeOf(context).width >= 1500 * t.textScale
                      ? compact ? s.rundownShowPictures : s.rundownShowList : null,
                  tooltip: compact ? s.rundownShowPictures : s.rundownShowList,
                  kind: ButtonKind.ghost,
                  onPressed: () => v.filmstrip.value = compact,
                ),
              ],
            ),
            // A PIC can only ask. The rundown stays until the operator settles it here.
            if (r != null && r.deleteRequestedBy.isNotEmpty && !v.selectingCards)
              EditBar(
                key: const ValueKey('delete-request'),
                lead: MpIcon(MpIcons.trash, color: t.c.warn),
                text: s.deleteRequestedBy(r.deleteRequestedBy),
                actions: [
                  if (v.canChange) ...[
                    MpButton(tooltip: s.keepRundownTip, label: s.deleteRequestKeep, onPressed: () => _editDocument(v, s, s.deleteRequestKept(r.name), keep: true)),
                    MpButton(tooltip: s.deleteRundownTip, label: s.deleteRundown, icon: MpIcons.trash, onPressed: _deleteAction(context, v, r).run),
                  ],
                ],
              ),
            if (doc != null && !v.selectingCards)
              ReviewMaterials(materials: v.materials, document: doc, open: v.review),
            Expanded(
              child: Shortcuts(
                shortcuts: {
                  if (!inserting) ...{
                    const SingleActivator(LogicalKeyboardKey.delete, includeRepeats: false): const _Remove(),
                    Keys.moveLeft: const _Move(-1),
                    Keys.moveRight: const _Move(1),
                    Keys.moveEarlier: const _Move(-1),
                    Keys.moveLater: const _Move(1),
                  },
                  Keys.undo: const _UndoRemove(),
                  if (v.selectingCards) const SingleActivator(LogicalKeyboardKey.escape): const _EndCardSelection(),
                  if (c.core.protocolMinor >= 14 && selectable.isNotEmpty) Keys.selectAll: const _SelectAllCards(),
                  if (c.core.protocolMinor >= 14 && selectable.isNotEmpty) const SingleActivator(LogicalKeyboardKey.keyA, meta: true): const _SelectAllCards(),
                },
                child: Actions(
                  actions: {
                    _Remove: CallbackAction<_Remove>(onInvoke: (_) => _remove()),
                    _Move: CallbackAction<_Move>(onInvoke: (i) => _move(i.step)),
                    // the storyboard's own Undo: a removed card comes back (the show's Undo is for clears)
                    _UndoRemove: CallbackAction<_UndoRemove>(onInvoke: (_) => plan.undoEdit()),
                    _EndCardSelection: CallbackAction<_EndCardSelection>(onInvoke: (_) => v.endCardSelection()),
                    _SelectAllCards: CallbackAction<_SelectAllCards>(onInvoke: (_) {
                      if (selected != null && selectable.contains(selected)) {
                        selectKind(selected);
                      } else {
                        v.selectAllCards();
                      }
                      return null;
                    }),
                  },
                  child: Focus(
                    focusNode: _focus,
                    // Arrows belong to the selected row only. Keep field editing,
                    // menus, multi-selection and the Live keys independent.
                    onKeyEvent: (focus, event) {
                      if (!focus.hasPrimaryFocus || event is KeyUpEvent || v.selectingCards ||
                          inserting || selected == null || MpActionMenu.anyOpen) {
                        return KeyEventResult.ignored;
                      }
                      final keys = HardwareKeyboard.instance;
                      if (keys.isControlPressed || keys.isAltPressed || keys.isMetaPressed || keys.isShiftPressed) {
                        return KeyEventResult.ignored;
                      }
                      final step = switch (event.logicalKey) {
                        LogicalKeyboardKey.arrowLeft when !compact => -1,
                        LogicalKeyboardKey.arrowRight when !compact => 1,
                        LogicalKeyboardKey.arrowUp when compact => -1,
                        LogicalKeyboardKey.arrowDown when compact => 1,
                        _ => 0,
                      };
                      if (step == 0) return KeyEventResult.ignored;
                      for (var i = selected + step; i >= 0 && i < items.length; i += step) {
                        if (items[i].hasHeader()) continue;
                        select(i);
                        v.revealCard(i, resetInspector: true);
                        break;
                      }
                      return KeyEventResult.handled;
                    },
                    child: LayoutBuilder(builder: (context, area) {
                      final times = r == null ? const <String, ({int? start, int? length})>{} : {
                        for (final (i, time) in plannedSegments(c, r).indexed) r.segments[i].id: time};
                      final heading = t.height(_SegmentRow.pictureHeading);
                      final fit = compact ? null : fitStory([for (final g in segs) g.items.length],
                        area.maxWidth - 2 * MpSpace.s2,
                        area.maxHeight - MpSpace.s0 - MpSpace.s3 - (canEditSegments ? t.height(MpHeight.controlLg) + MpSpace.s2 : 0),
                        heading: heading, caption: t.height(_SegmentRow.pictureCaption), scale: t.textScale);
                      return SingleChildScrollView(
                      key: PageStorageKey(('rundown', id)),
                      controller: _cards,
                      padding: const EdgeInsets.fromLTRB(MpSpace.s2, MpSpace.s0, MpSpace.s2, MpSpace.s3),
                      child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                          _StoryFlow(wrap: !compact, children: [
                          for (final (k, g) in segs.indexed)
                            Padding(
                              key: _segKeys.putIfAbsent(k, GlobalKey.new),
                              padding: EdgeInsets.zero,
                              child: _SegmentRow(
                                compact: compact, card: fit?.card, block: fit?.blocks[k],
                                time: g.header == null ? null : _plannedTime(s, times[ids.elementAtOrNull(g.header!)]),
                                show: c, template: tpl != null,
                                segment: g.header == null ? null : segmentById[ids.elementAtOrNull(g.header!)],
                                current: r != null && r.id == c.playlistId.value && g.items.contains(c.place),
                                title: canEditSegments && c.boothConnected && g.header != null && doc != null &&
                                        segmentById.containsKey(ids.elementAtOrNull(g.header!))
                                    ? _InlineName(view: v, target: _NameDraft(_NamePlace.segment, doc.id, ids[g.header!], g.name)) : null,
                                menu: canEditSegments && g.header != null
                                    ? _SegmentTools(
                                        key: ValueKey((id, ids.elementAtOrNull(g.header!))),
                                        view: v,
                                        onMedia: mediaAt(g),
                                        segmentId: ids.elementAtOrNull(g.header!) ?? '',
                                        index: segs.indexOf(g),
                                        count: segs.length,
                                        name: g.name,
                                        itemCount: g.items.where((i) => playableItem(items[i])).length,
                                        canRemove: !g.items.any(_locked),
                                      )
                                    : null,
                                onAdd: canEditSegments && g.header != null
                                    ? () => v.addTo(ids[g.header!]) : null,
                                addLabel: canEditSegments && g.header != null && !g.items.any((i) => playableItem(items[i]))
                                    ? switch (receives[ids[g.header!]]) {
                                        Receives.RECEIVES_DECKS => s.dropDecks,
                                        Receives.RECEIVES_ANNOUNCEMENTS => s.dropAnnouncements,
                                        _ => c.core.protocolMinor >= 14 ? s.libraryAddContent : s.dropSongs,
                                      } : null,
                                onTimer: canEditSegments && c.core.protocolMinor >= 56 && g.header != null
                                    ? (segment) => _openStageTimer(context, v, segment) : null,
                                onMedia: mediaAt(g),
                                adding: inserting && g.header != null && v.target.value == ids.elementAtOrNull(g.header!) && v.target.value != null,
                                name: g.name,
                                meta: s.planItems(g.items.where((i) => playableItem(items[i])).length),
                                selected: selected != null && g.items.contains(selected),
                                // dropped on the row: the card ends this segment
                                onDrop: (from) => _drop(from, g.items.isEmpty ? (g.header ?? -1) + 1 : g.items.last + 1),
                                cards: [
                                  for (final i in g.items)
                                    _Movable(
                                      key: v._handoffCards[i],
                                      index: i,
                                      locked: !v.canChange || lockedAt(i) || v.selectingCards || namingRow(i),
                                      compact: compact,
                                      title: titleAt(i).isEmpty ? s.stageNote : titleAt(i),
                                      stillCurrent: () => mounted && v.canChange && !v.selectingCards && id == plan.id &&
                                          pl?.revision == plan.playlist?.revision,
                                      onDrop: (from, after) => _drop(from, after ? i + 1 : i),
                                      child: cardMenu(i, g.header == null ? null : segmentById[ids.elementAtOrNull(g.header!)],
                                        (focus, tap, rename, tools) => compact ? _CompactItem(
                                        item: items[i],
                                        rename: rename, view: v, naming: namingRow(i),
                                        planned: plannedAt(i), pending: reviewAt(i),
                                        timing: timingAt(g, i),
                                        show: c,
                                        live: live == i,
                                        selected: v.selectingCards ? v.selectedCards.value.contains(ids.elementAtOrNull(i)) : selected == i,
                                        selecting: v.selectingCards && selectable.contains(i),
                                        locked: lockedAt(i),
                                        issue: issues[i],
                                        issueHint: issues.containsKey(i) ? issueHint(i) : null,
                                        onIssue: openIssue(i),
                                        onPressed: tap,
                                        focusNode: focus, tools: tools,
                                      ) : SizedBox(
                                      width: 152 * t.textScale.clamp(1.0, 1.25),
                                      child: MpCard(
                                        twoLines: true, subtitleLines: 1,
                                        selected: v.selectingCards ? v.selectedCards.value.contains(ids.elementAtOrNull(i)) : selected == i,
                                        selecting: v.selectingCards,
                                        tally: live == i ? Tally.live : Tally.none,
                                        title: titleAt(i).isEmpty ? s.stageNote : titleAt(i),
                                        subtitle: (items[i].hasPlaceholder() ? transferAt(i)?.name : null) ?? (issues[i] == null ? null : {issues[i]!, ?cardInfo(i)}.join(' · ')) ??
                                            timingAt(g, i) ?? draftHint(i) ?? cardInfo(i) ?? '',
                                        semanticLabel: [titleAt(i), if (reviewAt(i) != null) s.inspectorFromPlan, ?cardInfo(i), ?timingAt(g, i), ?issues[i], ?draftHint(i), if (live == i) s.onAir, if (lockedAt(i)) s.fromTemplate].join(', '),
                                        picture: items[i].hasStageNote()
                                            ? Center(child: MpIcon(MpIcons.chat, color: t.c.text3))
                                            : Stack(
                                                fit: StackFit.expand,
                                                children: [
                                                  if (items[i].hasPlaceholder() && transferAt(i) != null)
                                                    FilePreview(inbox: v.materials, file: transferAt(i)!, pictureOnly: true)
                                                  else
                                                    StoryPicture(
                                                      key: ValueKey(items[i].presentation.presentationId),
                                                      show: c, setup: widget.setup, pictures: _pictures, item: items[i],
                                                      segment: g.header == null ? null : segmentById[ids.elementAtOrNull(g.header!)],
                                                      fallback: ItemPicture(show: c, item: items[i], category: plannedAt(i)?.libraryCategory,
                                                        hasIssue: openIssue(i) != null, hasNote: reviewAt(i) != null)),
                                                  if (reviewAt(i) case final pending?) Positioned(
                                                    bottom: MpSpace.s0, right: MpSpace.s0,
                                                    child: PlanMark(pending: pending, overPicture: true),
                                                  ),
                                                  if (openIssue(i) case final open?) Positioned(
                                                    bottom: MpSpace.s0, left: MpSpace.s0,
                                                    child: _IssueButton(label: issueHint(i), onPressed: open, overPicture: true),
                                                  ),
                                                ],
                                              ),
                                        corner: lockedAt(i)
                                            ? _CornerMark(icon: MpIcons.lock, tip: s.fromTemplateTip)
                                            : v.selectingCards && selectable.contains(i)
                                                ? _CardCheck(selected: v.selectedCards.value.contains(ids[i])) : null,
                                        hoverAction: tools, focusNode: focus,
                                        onPressed: tap,
                                      )),
                                    ),
                                    ),
                                ],
                              ),
                            ),
                          ]),
                          if (segs.isEmpty && pl == null)
                            Padding(padding: const EdgeInsets.symmetric(vertical: MpSpace.s4), child: Text(
                              s.rdStartNew, style: t.body.copyWith(color: t.c.text2),
                            )),
                          if (canEditSegments)
                            _AddSegment(key: ValueKey(id), view: v),
                            ],
                      ),
                    );}),
                  ),
                ),
              ),
            ),
          ],
          ),
        );
      },
    );
  }
}

class RundownFindings extends StatelessWidget {
  const RundownFindings({super.key, required this.view, required this.maxHeight, this.priorityItem, this.onJump, this.source});
  final EditView view;
  final PlanController? source;
  final double maxHeight;
  final int? priorityItem;
  final ValueChanged<Finding>? onJump;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final plan = source ?? view.plan;
    return Watch([plan.check, plan.playlistId, view.show.playlistId, view.show.air, view.show.core.link, view.repairing], (context) {
      final canCheck = plan.playlist != null;
      if (!canCheck) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(MpSpace.s3, 0, MpSpace.s3, MpSpace.s3),
          child: Text(s.noRundown, style: MpTheme.of(context).body),
        );
      }
      // Only an explicit jump may switch Edit to the service in Live.
      final separate = plan != view.plan;
      final document = plan.id;
      bool openDocument() {
        if (!separate) return plan.id == document;
        if (onJump == null || document == null || plan.id != document || plan.playlist == null) return false;
        view.show_(EditKind.rundown, id: document);
        return view.plan.id == document;
      }
      return CheckPanel(
        plan: plan,
        priorityItem: priorityItem,
        maxHeight: maxHeight,
        showClose: false,
        showUnchecked: true,
        showOutputStatus: false,
        onJump: (finding) {
          if (!openDocument()) return;
          if (separate) view.plan.jump(finding);
          onJump?.call(finding);
          if (finding.kind == FindingKind.missingSong && view.canChange) {
            view._openDetail(_InspectorPage.song);
          }
        },
        canJump: onJump != null,
        canCheck: canCheck,
        replaceFromLibrary: view.pickMediaFile == null,
        repairMedia: (run, finding) {
          if ((separate || view.pickMediaFile == null) && onJump == null ||
              view.mediaRepairTarget(run, finding, source: plan) == null) {
            return null;
          }
          return () {
            if (view.mediaRepairTarget(run, finding, source: plan) == null || !openDocument()) return;
            view.chooseReplacement(run, finding, s, onJump: onJump);
          };
        },
        repairing: view.repairing.value,
      );
    });
  }
}

/// Segments and their cards share these columns, so a service reads as one table.
bool _twoColumns(MpTheme t, double width) => width >= 600 * t.textScale;
double _detailsAt(double width) => math.min(width * .42, 480);

/// "11.23 · 10 menit", or only what the plan says.
String? _plannedTime(S s, ({int? start, int? length})? time) {
  if (time == null) return null;
  final parts = [if (time.start case final start?) clockLabel(s, start),
    if (time.length case final length? when length >= 60) s.rdMinutes('${(length / 60).round()}')];
  return parts.isEmpty ? null : parts.join(' · ');
}

/// Segments under each other as a list, or side by side as blocks of pictures.
class _StoryFlow extends StatelessWidget {
  const _StoryFlow({required this.wrap, required this.children});
  final bool wrap;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => wrap
      ? Wrap(spacing: StoryGaps.segment, runSpacing: StoryGaps.row, children: children)
      : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
}

class _SegmentRow extends StatelessWidget {
  const _SegmentRow({this.card, this.block, this.time, required this.name, required this.meta, required this.selected, required this.show, required this.current, required this.segment, required this.template,
    required this.cards, required this.compact, required this.adding, this.title, this.menu, this.onDrop, this.onAdd, this.addLabel, this.onMedia, this.onTimer});

  static const pictureHeading = 56.0, pictureCaption = 48.0;

  /// The width of a card and of the whole block, when the segments stand there with pictures.
  final double? card, block;

  /// When this segment starts by the plan and how long it takes.
  final String? time;

  /// A card dropped on the row (not on a card): it goes to the end of this segment.
  final ValueChanged<int>? onDrop;
  final String name, meta;
  final ShowController show;
  final Segment? segment;
  final bool current, template, selected;
  final bool compact;
  final bool adding;
  final List<Widget> cards;

  final VoidCallback? onAdd;
  final String? addLabel;
  final ValueChanged<SegmentPart?>? onMedia;
  final ValueChanged<Segment>? onTimer;

  /// The name to edit in place, and the actions for this group.
  final Widget? title, menu;

  @override
  Widget build(BuildContext context) => DragTarget<_CardDrag>(
    onWillAcceptWithDetails: (d) => onDrop != null && d.data.stillCurrent(),
    onAcceptWithDetails: (d) {
      if (d.data.stillCurrent()) onDrop?.call(d.data.index);
    },
    builder: (context, over, _) => _row(context, over.any((drag) => drag!.stillCurrent())),
  );

  Widget _feature(BuildContext context, SegmentFeature feature, SegmentState? live, {bool iconOnly = false, bool small = false}) {
    final s = S.of(context);
    final timer = feature.part == SegmentPart.timer && live?.countdownVisible == true;
    final paused = timer && feature.warning;
    final title = timer ? '${paused ? s.segTimerStopped : s.segTimer} · ${feature.label}' : feature.label;
    final tip = '$name · $title';
    Widget content(PressState state) => _SegmentFact(state, icon: paused ? MpIcons.pause : feature.part.icon,
      label: iconOnly ? null : feature.label, small: small, warning: feature.warning, running: timer);
    return MpTooltip(
      key: ValueKey(feature.part), message: tip,
      preview: SegmentPeek(show: show, saved: segment!.media, feature: feature, live: live),
      child: onMedia == null ? content(const PressState()) : Pressable(
        semanticLabel: tip, onPressed: () => onMedia!(feature.part),
        builder: (_, state) => ExcludeSemantics(child: content(state)),
      ),
    );
  }

  Widget _row(BuildContext context, bool over) => block == null ? _list(context, over) : _pictures(context, over);

  Widget _pictures(BuildContext context, bool over) {
    final t = MpTheme.of(context), s = S.of(context);
    final width = card!;
    return SizedBox(width: block, child: DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        border: Border.all(color: over || adding ? t.c.selectStroke : const Color(0x00000000)),
        borderRadius: BorderRadius.circular(MpRadius.card)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        // The actions of a segment come before its cards in the Tab order.
        ConstrainedBox(constraints: BoxConstraints(minWidth: block!, maxWidth: block!, minHeight: t.height(pictureHeading)), child: FocusTraversalGroup(policy: WidgetOrderTraversalPolicy(),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              // A name in edit needs more height than the name itself.
              ConstrainedBox(constraints: BoxConstraints(minHeight: t.height(26)), child: Align(alignment: Alignment.centerLeft, heightFactor: 1,
                child: Semantics(header: true, container: true, explicitChildNodes: title != null,
                  child: title ?? MpTooltip(message: name, onlyWhenClipped: true,
                    child: Text(name, style: t.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis))))),
              SizedBox(height: t.height(24), child: EditSegmentStatus(show: show, segment: segment, current: current, template: template,
                builder: (features, live) => MpTooltipBoundary(child: Row(children: [
                  Flexible(child: Text(time ?? meta, style: t.caption.copyWith(color: t.c.text2,
                    fontFeatures: const [FontFeature.tabularFigures()]), maxLines: 1, overflow: TextOverflow.ellipsis)),
                  const SizedBox(width: MpSpace.s0),
                  if (onTimer != null && segment != null && segment!.media.hasStageTimerSeconds())
                    _StageTimerButton(segment: segment!, open: onTimer!, iconOnly: true),
                  // An icon is enough for a plan. A problem and a running countdown need their words.
                  for (final feature in features)
                    if (feature.warning || feature.part == SegmentPart.timer && live?.countdownVisible == true)
                      Flexible(child: _feature(context, feature, live, small: true))
                    else _feature(context, feature, live, small: true, iconOnly: true),
                ])))),
            ])),
            if (onAdd != null) MpButton(icon: MpIcons.plus, iconColor: t.c.text2, kind: ButtonKind.ghost,
              tooltip: s.addToSegmentOpenTip(name), selected: adding, semanticLabel: s.editAddToSegment(name), onPressed: onAdd),
            if (onMedia != null && block! >= 300 * t.textScale) MpButton(icon: MpIcons.segmentMedia, iconColor: t.c.text2,
              kind: ButtonKind.ghost, tooltip: s.segmentMediaTip(name), semanticLabel: '${s.segMedia}, $name', onPressed: () => onMedia!(null)),
            ?menu,
          ]))),
        if (cards.isEmpty && onAdd != null) MpButton(icon: MpIcons.plus, label: addLabel ?? s.libraryAddContent, wrapLabel: true,
          kind: ButtonKind.ghost, iconColor: t.c.text2, tooltip: s.addToSegmentOpenTip(name), selected: adding, onPressed: onAdd)
        else Wrap(spacing: StoryGaps.card, runSpacing: StoryGaps.card, children: [
          for (final card in cards) SizedBox(width: width, child: card),
        ]),
      ]),
    ));
  }

  Widget _list(BuildContext context, bool over) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    return Container(
      padding: const EdgeInsets.all(MpSpace.s0),
      decoration: BoxDecoration(
        color: over ? t.c.bgControl : adding ? t.c.accentTint : null,
        border: Border.all(color: over || adding ? t.c.selectStroke : const Color(0x00000000)),
        borderRadius: BorderRadius.circular(MpRadius.card),
      ),
      child: LayoutBuilder(builder: (context, box) {
        final line = BoxConstraints(minHeight: t.height(MpHeight.control));
        final name = ConstrainedBox(constraints: line, child: Align(alignment: Alignment.centerLeft, widthFactor: 1, heightFactor: 1,
          child: Semantics(header: true, container: true, explicitChildNodes: title != null,
            child: title ?? Text(this.name, style: t.subtitle))));
        // An empty segment says what goes there. A filled one keeps the plus sign in its column.
        final add = onAdd == null ? null : MpButton(
          icon: MpIcons.plus, label: addLabel, wrapLabel: addLabel != null, iconColor: t.c.text2,
          kind: ButtonKind.ghost,
          tooltip: s.addToSegmentOpenTip(this.name),
          selected: adding,
          semanticLabel: s.editAddToSegment(this.name),
          onPressed: onAdd,
        );
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _SegmentBand(
            media: onMedia == null ? null : MpButton(
              icon: MpIcons.segmentMedia, iconColor: t.c.text2,
              kind: ButtonKind.ghost, tooltip: s.segmentMediaTip(this.name),
              semanticLabel: '${s.segMedia}, ${this.name}',
              onPressed: () => onMedia!(null),
            ),
            add: addLabel == null ? add : null, menu: menu,
            child: EditSegmentStatus(
              show: show, segment: segment, current: current, template: template,
              builder: (features, live) {
                final hasTimer = onTimer != null && segment != null && segment!.media.hasStageTimerSeconds();
                final details = [
                  if (addLabel != null) ?add,
                  // A heading shows a saved timer only. The segment menu sets one.
                  if (hasTimer) _StageTimerButton(segment: segment!, open: onTimer!),
                  for (final feature in features) _feature(context, feature, live),
                  if (menu == null && features.isEmpty && !hasTimer) ConstrainedBox(constraints: line, child: Align(
                    alignment: Alignment.centerLeft, widthFactor: 1, heightFactor: 1,
                    child: Text(meta, style: t.caption.copyWith(color: t.c.text3)))),
                ];
                Widget wrap(List<Widget> children, {double spacing = 0}) => MpTooltipBoundary(
                  child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: spacing, children: children));
                if (!_twoColumns(t, box.maxWidth)) return wrap([name, ...details], spacing: MpSpace.s1);
                // The first icon stands over the details of the cards, not the edge of its button.
                final inset = addLabel != null ? MpSpace.s3 : hasTimer || features.isNotEmpty ? MpSpace.s1 : 0.0;
                return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(width: _detailsAt(box.maxWidth) - MpSpace.s2 - inset, child: name),
                  Expanded(child: wrap(details)),
                ]);
              },
            ),
          ),
          if (cards.isNotEmpty) const SizedBox(height: MpSpace.sMinus1),
          for (final (i, card) in cards.indexed) ...[
            if (i > 0) Container(height: 1, margin: EdgeInsets.only(left: _CompactItem.nameAt(t)), color: t.c.strokeSubtle),
            card,
          ],
        ]);
      }),
    );
  }
}

/// One saved setting in a segment heading: its music, countdown, timing or Stage timer.
class _SegmentFact extends StatelessWidget {
  const _SegmentFact(this.state, {required this.icon, required this.label, this.small = false, this.warning = false, this.running = false});
  final PressState state;
  final MpIcons icon;
  final String? label;
  final bool small, warning, running;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final color = warning ? t.c.warn : running || state.hovered ? t.c.text1 : t.c.text2;
    return FocusRing(show: state.focused, child: AnimatedContainer(
      constraints: BoxConstraints(minHeight: t.height(small ? 24 : MpHeight.control)),
      duration: state.pressed ? Duration.zero : t.dur(MpMotion.durPress),
      padding: EdgeInsets.symmetric(horizontal: label == null ? MpSpace.s0 : MpSpace.s1),
      decoration: BoxDecoration(
        color: state.pressed ? t.c.bgControlPress : state.hovered ? t.c.bgControlHover : null,
        borderRadius: BorderRadius.circular(MpRadius.button),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        MpIcon(icon, size: 14, color: color),
        if (label case final label?) ...[const SizedBox(width: MpSpace.s0),
        Flexible(child: Text(label, maxLines: small ? 1 : null, overflow: small ? TextOverflow.ellipsis : null, style: (running && !small ? t.subtitle : t.caption).copyWith(
          color: color, fontFeatures: const [FontFeature.tabularFigures()])))],
      ]),
    ));
  }
}

/// The heading row of a segment. Each action has its own column at the right, so an
/// operator finds it in the same place in every segment.
class _SegmentBand extends StatelessWidget {
  const _SegmentBand({required this.child, this.media, this.add, this.menu});
  final Widget child;
  final Widget? media, add, menu;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    Widget slot(Widget? action) => Padding(padding: const EdgeInsets.only(left: MpSpace.sMinus1),
      child: SizedBox(width: t.height(MpHeight.control), child: action));
    // Keep Tab on this segment's actions before moving into the next card.
    return FocusTraversalGroup(policy: WidgetOrderTraversalPolicy(), child: Container(
      constraints: BoxConstraints(minHeight: t.height(MpHeight.controlLg)),
      padding: const EdgeInsets.fromLTRB(MpSpace.s2, MpSpace.s0, MpSpace.s0, MpSpace.s0),
      decoration: BoxDecoration(color: t.c.bgPanel, borderRadius: BorderRadius.circular(MpRadius.button)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: child),
        if (menu != null) ...[slot(add), if (media != null) slot(media), slot(menu)],
      ]),
    ));
  }
}

class _CompactItem extends StatelessWidget {
  const _CompactItem({required this.item, required this.planned, required this.pending, this.timing, required this.show, required this.live, required this.selected,
    required this.view, required this.naming, this.rename,
    required this.locked, required this.issue, this.issueHint, this.onIssue, required this.onPressed, this.focusNode, this.tools, this.selecting = false});
  final EditView view;
  final bool naming;
  final VoidCallback? rename;
  final PlaylistItem item;
  final Item? planned;
  final bool? pending;
  final String? timing;
  final ShowController show;
  final bool live, selected, locked;
  final bool selecting;
  final String? issue, issueHint;
  final VoidCallback? onIssue;
  final VoidCallback? onPressed;
  final FocusNode? focusNode;
  final Widget? tools;

  /// Left of the name: the grip or check, then an icon as wide as the button of a missing file.
  static const _lead = 22.0;
  static double nameAt(MpTheme t) => MpSpace.s0 + _lead + t.height(MpHeight.control) + MpSpace.s0;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final title = itemLabel(item, show.lib.value.presentations);
    final name = title.isEmpty ? s.stageNote : title;
    final category = _cardInfo(s, planned, item, show);
    final hasDraft = rename != null && view._renaming.hasCardDraft(view.plan.id, planned?.id);
    final draftHint = hasDraft && !selected ? s.rdNameDraft : null;
    final doc = view.activePlan;
    final transfer = !item.hasPlaceholder() || doc == null || planned == null ? null : view.materials.transfer(doc, planned!);
    // A card with a missing file still says what it is.
    final detail = transfer?.name ?? (issue != null ? {issue!, ?category} : {?category, ?timing, ?draftHint}).join(' · ');
    if (naming && rename != null) {
      return Container(
        padding: const EdgeInsets.fromLTRB(MpSpace.s0 + _lead, MpSpace.s1, MpSpace.s2, MpSpace.s1),
        constraints: BoxConstraints(minHeight: t.height(56)),
        decoration: BoxDecoration(color: t.c.select, borderRadius: BorderRadius.circular(MpRadius.button),
          border: Border.all(color: t.c.selectStroke)),
        child: Row(children: [
          SizedBox(width: t.height(MpHeight.control), child: Center(child: MpIcon(itemIcon(item, show.lib.value, category: planned?.libraryCategory), size: 18))),
          const SizedBox(width: MpSpace.s0),
          Expanded(child: _InlineName(view: view, target: _NameDraft.card(view, planned!, row: true))),
          if (pending != null) PlanMark(pending: pending!),
          if (live) ...[const SizedBox(width: MpSpace.s1), const OnAirTag()],
        ]),
      );
    }
    final titleLine = selected && rename != null
        ? _InlineName(view: view, target: _NameDraft.card(view, planned!, row: true), onSelect: onPressed, onRename: rename)
        : ExcludeSemantics(child: ConstrainedBox(constraints: BoxConstraints(minHeight: rename != null ? t.height(24) : 0),
            child: Align(alignment: Alignment.centerLeft, heightFactor: 1,
              child: MpTooltip(message: name, onlyWhenClipped: true,
                child: Text(name, style: selected ? t.bodyStrong : t.body, maxLines: 2, overflow: TextOverflow.ellipsis)))));
    final failed = transfer == null ? issue : null;
    final meta = ExcludeSemantics(child: MpTooltip(message: detail, onlyWhenClipped: true,
      child: Text.rich(TextSpan(children: [
        if (failed != null) TextSpan(text: failed, style: TextStyle(color: t.c.warn)),
        TextSpan(text: failed == null ? detail : detail.substring(failed.length)),
      ]), style: t.caption.copyWith(color: selected ? t.c.text2 : t.c.text3),
        maxLines: 2, overflow: TextOverflow.ellipsis)));
    return LayoutBuilder(builder: (context, box) {
      // Align the type and timing across the segment. On a small window the
      // title gets the whole line, with just as much detail beneath it.
      final wide = _twoColumns(t, box.maxWidth) && transfer == null;
      return Pressable(
        onPressed: onPressed,
        focusNode: focusNode,
        selected: selected,
        revealOnHover: true,
        semanticLabel: [name, ?category, ?timing, ?issue, ?draftHint, if (pending != null) s.inspectorFromPlan, if (live) s.live, if (locked) s.fromTemplate].join(', '),
        builder: (context, state) => FocusRing(
          show: state.focused,
          child: Container(
            padding: const EdgeInsets.all(MpSpace.s0),
            constraints: BoxConstraints(minHeight: t.height(wide ? MpHeight.controlLg : 48)),
            decoration: BoxDecoration(
              color: state.pressed ? t.c.bgControlPress : selected ? t.c.select : state.hovered ? t.c.bgRaised : null,
              border: t.highContrast ? Border.all(color: t.c.stroke) : null,
              borderRadius: BorderRadius.circular(MpRadius.button),
            ),
            child: Row(children: [
              SizedBox(width: _lead, child: Center(child:
                selecting ? _CardCheck(selected: selected)
                : selected && (!state.hovered || locked || !view.canChange) ? Container(width: 3, height: 24,
                    decoration: BoxDecoration(color: t.c.text1, borderRadius: BorderRadius.circular(2)))
                : !locked && view.canChange && onPressed != null && state.revealsActions(selected)
                  ? MpIcon(MpIcons.grip, size: 14, color: t.c.text3) : null)),
              if (transfer != null)
                SizedBox(width: 84, height: 48, child: FilePreview(inbox: view.materials, file: transfer, pictureOnly: true))
              else if (onIssue case final open?)
                _IssueButton(label: issueHint!, onPressed: open)
              else
                SizedBox(
                  width: t.height(MpHeight.control), height: 24,
                  child: Center(child: MpIcon(issue == null ? itemIcon(item, show.lib.value, category: planned?.libraryCategory) : MpIcons.err,
                    size: 18, color: issue != null ? t.c.err : selected ? t.c.text1 : t.c.text3)),
                ),
              const SizedBox(width: MpSpace.s0),
              if (wide) ...[
                SizedBox(width: _detailsAt(box.maxWidth) - nameAt(t) - MpSpace.s2, child: Align(alignment: Alignment.centerLeft, child: titleLine)),
                const SizedBox(width: MpSpace.s2),
                Expanded(child: meta),
              ] else
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  titleLine, if (detail.isNotEmpty) meta,
                ])),
              if (pending != null || live || locked) const SizedBox(width: MpSpace.s1),
              if (pending != null) PlanMark(pending: pending!),
              if (live) ExcludeSemantics(child: const OnAirTag()),
              if (locked) MpTooltip(message: s.fromTemplateTip, child: const MpIcon(MpIcons.lock)),
              if (tools != null)
                SizedBox(width: 66, child: state.revealsActions(selected) ? tools : null),
            ]),
          ),
        ),
      );
    });
  }
}

class _IssueButton extends StatelessWidget {
  const _IssueButton({required this.label, required this.onPressed, this.overPicture = false});
  final String label;
  final VoidCallback onPressed;
  final bool overPicture;

  @override
  Widget build(BuildContext context) => MpButton(
    icon: MpIcons.err,
    iconColor: MpTheme.of(context).c.err,
    tooltip: '${S.of(context).planCheck}. $label',
    semanticLabel: '${S.of(context).planCheck}. $label',
    kind: overPicture ? ButtonKind.standard : ButtonKind.ghost,
    onPressed: onPressed,
  );
}

/// The entire card toggles. A second focus target inside it would require two Tab stops.
class _CardCheck extends StatelessWidget {
  const _CardCheck({required this.selected});
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return IgnorePointer(child: AnimatedContainer(
      duration: t.dur(MpMotion.durPress),
      width: 21, height: 21,
      decoration: BoxDecoration(
        color: selected ? t.c.accent : t.c.bgBase,
        border: Border.all(color: selected ? t.c.accent : t.c.selectStroke, width: 1.5),
        borderRadius: BorderRadius.circular(MpRadius.control),
      ),
      child: MpTick(checked: selected, color: t.c.onAccent, size: 18),
    ));
  }
}

class _CornerMark extends StatelessWidget {
  const _CornerMark({required this.icon, required this.tip, this.label, this.onPressed, this.compact = false});
  final bool compact;
  final MpIcons icon;
  final String tip;
  final String? label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return MpTooltip(
      message: tip,
      excludeFromSemantics: label != null,
      child: Pressable(
        onPressed: onPressed,
        semanticLabel: label ?? tip,
        button: onPressed != null,
        builder: (context, st) => FocusRing(
          show: st.focused,
          child: AnimatedContainer(
            duration: st.pressed ? Duration.zero : t.dur(MpMotion.durPress),
            width: onPressed == null ? 24 : 32,
            height: onPressed == null ? 24 : 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: st.pressed ? t.c.bgControlPress : st.hovered ? t.c.bgControlHover : compact ? const Color(0x00000000) : const Color(0xBF000000),
              borderRadius: BorderRadius.circular(MpRadius.control),
            ),
            child: MpIcon(icon, size: onPressed == null ? 14 : 17, color: t.c.text1),
          ),
        ),
      ),
    );
  }
}

/// A local layout and verse boundaries commit in one revision of the card.
class CardDisplayPane extends StatefulWidget {
  const CardDisplayPane({super.key, required this.setup, required this.style, required this.onClose, required this.save,
    this.backLabel, this.review});
  final Finding? review;
  final String? backLabel;
  final SetupController setup;
  final CardStyleDraft style;
  final VoidCallback onClose;
  final Future<void> Function(DisplayPreset?, List<VerseBreaks>) save;

  @override
  State<CardDisplayPane> createState() => CardDisplayPaneState();
}

class CardDisplayPaneState extends State<CardDisplayPane> {
  final _workspaceFocus = FocusNode(debugLabel: 'card layout');
  late final _drafts = Drafts(widget.setup, cardLook: widget.style.look, cardStage: widget.style.stage, cardSample: widget.style.sample)
    ..verseBreaks = List.of(widget.style.original.slideRange.verses);
  late bool _stage = widget.style.stage != null && widget.setup.show.lib.value.screens.any((x) => x.stage && x.id == widget.style.screen);
  bool _saving = false, _discard = false;
  final _layout = GlobalKey<LookEditorState>();
  String? _failure;

  bool get _styleChanged => _drafts.looks.isNotEmpty || _drafts.stages.isNotEmpty;
  bool get _breaksChanged => !listEquals(_drafts.verseBreaks, widget.style.original.slideRange.verses);
  bool get _dirty => _styleChanged || _breaksChanged;
  late String _screen = widget.style.screen ?? programScreen(widget.setup.show.lib.value)?.id ?? '';
  late int _page = widget.style.start;

  void _remember() {
    final style = widget.style;
    widget.setup.show.recovery?.set('card', {
      ..._drafts.recoveryData(style.look),
      'id': style.item.itemId, 'plan': style.item.planId, 'screen': _screen, 'page': _page,
      'source': style.original, 'revision': style.doc?.revision.toString(), 'media': style.media?.path,
    });
  }

  @override
  void initState() {
    super.initState();
    // A menu or Readiness returns focus to its launcher as it closes.
    // Move it into this workspace so Escape and Save work on the first key.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _workspaceFocus.context != null && !_workspaceFocus.hasFocus) _workspaceFocus.requestFocus();
    });
    final recovery = widget.setup.show.recovery;
    if (recovery == null) return;
    final data = recovery.read('card');
    final style = widget.style;
    if (data != null && data['id'] == style.item.itemId && data['plan'] == style.item.planId) {
      final source = readDraftMessage(data['source'], PresentationItem.fromBuffer);
      if (source != style.original || data['media'] != style.media?.path || data['revision'] != style.doc?.revision.toString() ||
          !_drafts.recover(style.look, data)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _failure = S.of(context).draftUnavailable);
        });
      }
    }
    _drafts.addListener(_remember);
    _drafts.rememberPage = (screen, page) {
      _screen = screen;
      _page = page;
      _remember();
    };
  }

  ({String screen, int page})? get preview {
    final example = _layout.currentState?.exampleFor(widget.style.look.name);
    return example == null ? null : (screen: example.screen, page: example.page);
  }

  void back() {
    if (_saving) return;
    if (_dirty) {
      setState(() => _discard = !_discard);
    } else {
      widget.onClose();
    }
  }

  @override
  void dispose() { _workspaceFocus.dispose(); _drafts.dispose(); super.dispose(); }

  Future<void> _apply() async {
    if (_saving || _discard) return;
    final stage = widget.style.stage;
    setState(() { _saving = true; _failure = null; });
    try {
      // Match card_display_back in the booth. Localized editor titles are not
      // preset names and must never invalidate the saved card after reconnect.
      final look = _drafts.look(widget.style.look.id)!.deepCopy()..clearName();
      final layout = stage == null ? null : _drafts.stage(stage.id)?.deepCopy();
      if (layout != null) layout.name = 'card-stage:${look.id}';
      await widget.save(_styleChanged || widget.setup.core.protocolMinor < 23
          ? DisplayPreset(look: look, stage: layout) : null, _drafts.verseBreaks);
      if (mounted) widget.onClose();
    } on CoreError catch (e) {
      if (mounted) setState(() => _failure = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }


  Widget _workspace(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final style = widget.style;
    final review = widget.review;
    final show = widget.setup.show;
    final source = style.original.deepCopy();
    final verse = style.doc?.presentation.hasBibleReference() == true &&
        !source.slideRange.hasFirstSlideId() && !source.slideRange.hasLastSlideId();
    if (verse) source.clearSlideRange();
    final slides = style.media == null ? style.doc?.orderForItem(source) : [mediaSlide(style.media!)];
    final lyric = const {'Song', 'SING'}.contains(style.doc?.presentation.library);
    final songPages = lyric ? slides?.length ?? 0 : 0;
    return Watch([_drafts, show.liveSegment, show.air, show.playlistId], (context) {
      final live = show.liveSegment.value;
      final active = live != null && live.itemId == style.item.itemId && live.rundownId == style.item.planId;
      final breaksLocked = active && show.core.protocolMinor < 51;
      final save = _saving || !_dirty || breaksLocked && _breaksChanged ? null : _apply;
      final locked = _saving || _discard;
      return CallbackShortcuts(bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): back,
        if (!locked && save != null) Keys.apply: save,
        if (!locked) ...{
          Keys.undo: _drafts.undo,
          Keys.redo: _drafts.redo,
          if (Keys.redo != Keys.redoShift) Keys.redoShift: _drafts.redo,
          const SingleActivator(LogicalKeyboardKey.backslash): () => _layout.currentState?.flipCompare(),
        },
      }, child: Focus(focusNode: _workspaceFocus, child: Padding(
        padding: const EdgeInsets.fromLTRB(MpSpace.s3, MpSpace.s2, MpSpace.s3, MpSpace.s2),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            MpButton(tooltip: s.layoutBackTip(widget.backLabel ?? s.layoutBackToRundown), label: widget.backLabel ?? s.layoutBackToRundown, icon: MpIcons.arrowLeft,
              kind: ButtonKind.quiet, onPressed: _saving ? null : back),
            const SizedBox(width: MpSpace.s3),
            Expanded(child: Semantics(header: true, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(style.item.name, style: t.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(switch ((songPages > 1, active && show.core.protocolMinor >= 50)) {
                (true, true) => s.layoutSongLive(songPages),
                (true, false) => s.layoutSongScope(songPages),
                (false, true) => style.media == null ? s.layoutCardLive : s.layoutMediaLive,
                _ => s.layoutOnly,
              },
                style: t.caption, maxLines: 2, overflow: TextOverflow.ellipsis),
            ]))),
            MpButton(icon: MpIcons.undo, tooltip: s.undoDisplayTip, keys: keyName(Keys.undo), kind: ButtonKind.ghost, onPressed: locked || !_drafts.canUndo ? null : _drafts.undo),
            MpButton(icon: MpIcons.redo, tooltip: s.layoutRedoTip, kind: ButtonKind.ghost, onPressed: locked || !_drafts.canRedo ? null : _drafts.redo),
            const SizedBox(width: MpSpace.s2),
            MpButton(tooltip: s.layoutSaveTip, label: s.layoutSave, icon: MpIcons.check, kind: ButtonKind.primary, busy: _saving, onPressed: locked ? null : save),
          ]),
          if (_discard) Padding(padding: const EdgeInsets.only(top: MpSpace.s2), child: Wrap(
            runSpacing: MpSpace.s1, spacing: MpSpace.s2, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Semantics(liveRegion: true, child: Text(s.layoutDiscard, style: t.bodyStrong)),
              MpButton(tooltip: s.layoutKeepTip, label: s.layoutKeep, autofocus: true, onPressed: () => setState(() => _discard = false)),
              MpButton(tooltip: s.layoutDiscardTip, label: s.segDiscard, destructive: true, kind: ButtonKind.quiet, onPressed: widget.onClose),
          ])),
          if (_failure case final e?)
            Semantics(liveRegion: true, child: Text(e, style: t.body.copyWith(color: t.c.warn)))
          else if (breaksLocked && _breaksChanged)
            Semantics(liveRegion: true, child: Text(s.layoutCurrent, style: t.body.copyWith(color: t.c.warn))),
          const SizedBox(height: MpSpace.s2),
          Expanded(child: LookEditor(
            key: _layout, drafts: _drafts, lookId: style.look.id, locked: locked,
            lyricCard: lyric,
            inspectText: review?.kind == FindingKind.contrast,
            backgroundSample: review != null && review.video && show.core.protocolMinor >= 39
                ? BackgroundSample(path: review.text, atMs: review.backgroundMs) : null,
            previewScreen: style.screen, title: lyric ? style.doc!.presentation.name : style.item.name,
            sourceSlides: slides, startSlide: style.start,
            background: style.background, segment: style.segment, media: style.media, upcoming: style.upcoming, allowBreaks: verse, breaksLocked: breaksLocked,
            onOpenStage: (_) {},
          )),
        ]),
      )));
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final id = widget.style.stage?.id;
    if (widget.setup.core.protocolMinor >= 23) return _workspace(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PaneHead(s.cardCustomize, meta: widget.style.item.name, trailing: Wrap(spacing: MpSpace.s1, children: [
        if (id != null) MpButton(tooltip: _stage ? s.audienceEditTip : s.stageEditTip, label: _stage ? s.screenAudience : s.screenStage,
          icon: _stage ? MpIcons.monitor : MpIcons.stage, onPressed: _saving ? null : () => setState(() => _stage = !_stage)),
        MpButton(tooltip: s.applyLayoutTip, label: s.setApply, icon: MpIcons.check, kind: ButtonKind.primary, busy: _saving, onPressed: _saving ? null : _apply),
        MpButton(icon: MpIcons.x, tooltip: s.cancelTip, kind: ButtonKind.ghost, onPressed: _saving ? null : widget.onClose),
      ])),
      if (_failure case final failure?) Padding(padding: const EdgeInsets.all(MpSpace.s2), child: Semantics(liveRegion: true, child: Text(failure))),
      Expanded(child: _stage && id != null
        ? StageEditor(drafts: _drafts, layoutId: id, locked: _saving)
        : LookEditor(drafts: _drafts, lookId: widget.style.look.id, locked: _saving,
          onOpenStage: (_) { if (id != null) setState(() => _stage = true); })),
    ]);
  }
}

class EditInspector extends StatelessWidget {
  const EditInspector({super.key, required this.view, required this.setup, required this.previews, required this.onLyrics, required this.onPreset});
  final EditView view;
  final SetupController setup;
  final Previews previews;

  /// Opens the lyric editor on a presentation.
  final ValueChanged<String> onLyrics;

  /// Opens a display preset in its editor.
  final ValueChanged<String> onPreset;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final c = view.show;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListenableBuilder(
            listenable: Listenable.merge([view._page, view.library, view.mediaTarget]),
            builder: (context, child) {
              final detail = view._page.value != _InspectorPage.card;
              final depth = view.mediaTarget.value != null ? 2 : view.library.value || detail ? 1 : 0;
              return MpPaneChange(depth: depth, child: child!);
            },
            child: Watch([view.library, view.target, view.mediaTarget, c.lib, view.plan.playlistId, view.choosingCards], (context) {
            if (!view.library.value || !view.canChange || view.selectingCards) {
              return _ItemTab(view: view, setup: setup, onLyrics: onLyrics, onPreset: onPreset);
            }
            return CallbackShortcuts(
              bindings: {const SingleActivator(LogicalKeyboardKey.escape): view._backToCard},
              child: _LibraryTab(
                key: ValueKey((view.plan.id, view.target.value, view.mediaTarget.value?.at.itemId)), view: view),
            );
            }),
          ),
        ),
        Watch([view.library, view.choosingCards, view._page, c.lib, view.plan.playlistId, view.plan.selectedItem], (context) {
          if (view.library.value || view.selectingCards || !view.canChange || view._showDestinations ||
              view._page.value != _InspectorPage.card) {
            return const SizedBox.shrink();
          }
          final destination = view.selectedSegmentId;
          final group = view.activePlan?.segments.where((g) => g.id == destination).firstOrNull;
          return Container(
            decoration: BoxDecoration(border: Border(top: BorderSide(color: t.c.strokeSubtle))),
            padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3, vertical: MpSpace.s1),
            child: MpDisclosureRow(icon: MpIcons.plus, label: s.libraryAddContent, summary: group?.name,
              focusNode: view._addButton, onPressed: () => view.addTo(destination)),
          );
        }),
        if (!LayoutClass.current(context).wideOrMore) EditLiveCue(show: c, previews: previews, inPanel: true),
      ],
    );
  }
}

/// A direct entry into the same picker used by each segment's Add button.
class _Destinations extends StatelessWidget {
  const _Destinations({required this.view, required this.focus, this.overview = false});
  final EditView view;
  final FocusNode focus;
  final bool overview;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final segments = view.activePlan!.segments;
    final destination = overview ? view.selectedSegmentId : null;
    final one = destination == null ? null : segments.where((g) => g.id == destination).firstOrNull;
    final focusId = segments.any((g) => g.id == view._lastDestination) ? view._lastDestination : segments.firstOrNull?.id;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(MpSpace.s3),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (overview && segments.any((g) => g.items.isNotEmpty)) ...[
          Text(s.inspectorEditHint, style: t.body.copyWith(color: t.c.text2)),
          const SizedBox(height: MpSpace.s4),
        ],
        if (one != null) ...[
          Text(one.name, style: t.subtitle),
          const SizedBox(height: MpSpace.s2),
          MpButton(tooltip: s.addContentTip, icon: MpIcons.plus, label: s.libraryAddContent, kind: ButtonKind.primary,
            large: true, focusNode: focus, onPressed: () => view.addTo(one.id)),
        ] else ...[
          if (overview && segments.isNotEmpty)
            Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: MpSpace.s1, children: [
              Text(s.libraryAddContent, style: t.subtitle),
              Text(s.libraryChooseSegment, style: t.caption),
            ])
          else
            Text(segments.isEmpty ? s.libraryAddSegmentFirst : s.libraryChooseSegment, style: t.body.copyWith(color: t.c.text2)),
          const SizedBox(height: MpSpace.s2),
          Container(height: 1, color: t.c.strokeSubtle),
          const SizedBox(height: MpSpace.s1),
          for (final g in segments)
            MpDisclosureRow(label: g.name, icon: MpIcons.plus, focusNode: g.id == focusId ? focus : null,
              onPressed: () {
                view._lastDestination = g.id;
                view.addTo(g.id, deck: !overview && view._addingDeck);
              }),
        ],

      ]),
    );
  }
}

class _InspectorHeader extends StatelessWidget {
  const _InspectorHeader({super.key, required this.label, required this.back, this.backTip, this.focusNode, this.destination, this.subject});
  final String? destination, subject, backTip;
  final String label;
  final VoidCallback back;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: MpSpace.s2, vertical: MpSpace.s1),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.c.strokeSubtle))),
      child: Row(children: [
        MpButton(icon: MpIcons.left, tooltip: backTip ?? S.of(context).layoutBack, kind: ButtonKind.ghost,
          focusNode: focusNode, onPressed: back),
        const SizedBox(width: MpSpace.s1),
        Expanded(child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center,
          spacing: MpSpace.s1, runSpacing: MpSpace.s0, children: [
            MpTooltip(message: label, onlyWhenClipped: true,
              child: Text(label, style: t.subtitle, maxLines: 2, overflow: TextOverflow.ellipsis)),
            if (subject case final name? when name.isNotEmpty)
              MpTooltip(message: name, onlyWhenClipped: true,
                child: Text(name, style: t.label.copyWith(color: t.c.text2), maxLines: 1, overflow: TextOverflow.ellipsis)),
            if (destination case final name? when name.isNotEmpty)
              MpTooltip(message: name, child: Text(S.of(context).inspectorDestination(name), style: t.label.copyWith(color: t.c.text2),
                maxLines: 1, overflow: TextOverflow.ellipsis)),
          ])),
        const SizedBox(width: MpSpace.s0), // Ends on the same line as the controls below.
      ]),
    );
  }
}

/// Restore the disclosure when returning from a picker or editor.
class _CardSection extends StatefulWidget {
  const _CardSection({super.key, required this.title, required this.icon, required this.children,
    this.summary, this.initiallyOpen = false});
  final String title;
  final String? summary;
  final MpIcons icon;
  final List<Widget> children;
  final bool initiallyOpen;

  @override
  State<_CardSection> createState() => _CardSectionState();
}

class _CardSectionState extends State<_CardSection> {
  late bool _open = PageStorage.maybeOf(context)?.readState(context, identifier: widget.key) as bool? ?? widget.initiallyOpen;

  @override
  void didUpdateWidget(_CardSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.initiallyOpen && widget.initiallyOpen) _open = true;
  }

  void _toggle() {
    setState(() => _open = !_open);
    PageStorage.maybeOf(context)?.writeState(context, _open, identifier: widget.key);
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(height: 1, color: MpTheme.of(context).c.strokeSubtle),
      MpDisclosureRow(label: widget.title, summary: _open ? null : widget.summary, icon: widget.icon,
        open: _open, onPressed: _toggle),
      MpReveal(visible: _open, keepInView: true,
        child: Padding(padding: const EdgeInsets.only(bottom: MpSpace.s2),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: widget.children))),
    ]);
  }
}

/// Only received material belongs in the booth. The core downloads and verifies
/// files in the background. Using one in the rundown is an explicit local edit.
class _PlanMaterials extends StatefulWidget {
  const _PlanMaterials({
    super.key, required this.view, required this.target, required this.document,
    required this.fill, required this.canPlace, required this.atReference, required this.card,
  });
  final EditView view;
  final ItemLocation target;
  final Rundown document;
  final Item card;
  final bool fill, canPlace, atReference;

  /// A blank language or manuscript is an optional card setting. An actual
  /// handoff, including a file still in transit, takes priority over preview.
  bool get optional => card.hasPresentation() && card.operatorNote.trim().isEmpty &&
      card.liturgyText.isEmpty && card.sungLanguage.isEmpty &&
      view.materials.files(document, card).isEmpty && view.materials.transfer(document, card) == null;

  @override
  State<_PlanMaterials> createState() => _PlanMaterialsState();
}

class _PlanMaterialsState extends State<_PlanMaterials> {
  final _placed = <(String, String)>{};
  (String, String)? _working;
  DeckProgress? _preparing;
  String? _error;

  PlanAttachmentCard get _card => PlanAttachmentCard(
    documentId: PlanMaterials.source(widget.document, widget.card), itemId: widget.target.itemId);

  Future<void> _place(PlanAttachment file) async {
    if (_working != null || !widget.canPlace || widget.view.materials.uploading(widget.document, widget.card) ||
        widget.view.materials.reserved(widget.document, widget.card)) {
      return;
    }
    final s = S.of(context);
    final view = widget.view;
    final target = widget.target;
    final fill = widget.fill;
    final key = (file.id, file.version);
    setState(() { _working = key; _error = null; });
    try {
      final response = await view.show.core.requestDeck(Request(importPlanAttachment: ImportPlanAttachment(
        card: _card, attachmentId: file.id, version: file.version,
      )), (p) {
        if (mounted) setState(() => _preparing = p);
      });
      if (view._disposed) return;
      await view.placePlanAttachment(target, file, response, fill, s);
      view.show.say(StatusNote(Note.editor, arg: s.planAttachmentPlaced));
      if (mounted) setState(() => _placed.add(key));
    } on CoreError catch (e) {
      if (unreadableDeck(e.message)) view.materials.markUnreadable(file);
      if (mounted) setState(() => _error = pdfImportProblem(s, e.message) ?? e.message);
    } finally {
      if (mounted) setState(() { _working = null; _preparing = null; });
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.view.materials,
    builder: (context, _) {
      final inbox = widget.view.materials;
      final pending = inbox.pending(widget.document, widget.card);
      final note = widget.card.operatorNote.trim();
      final reading = widget.card.liturgyText;
      final sung = widget.card.sungLanguage;
      final materials = widget;
      final editable = materials.canPlace && materials.view.show.core.protocolMinor >= 42;
      final source = widget.view.show.lib.value.presentations[widget.card.presentation.presentationId];
      final category = source?.library ?? widget.card.libraryCategory;
      final editReading = editable && (category == 'Liturgi' || category == 'Liturgy');
      final editSung = editable && (category == 'Song' || category == 'SING');
      final retry = kIsWeb && widget.canPlace && widget.fill && DeckTransfer.canRetry(widget.card)
          ? widget.document.segments.where((g) => g.items.any((i) => i.id == widget.card.id)).firstOrNull : null;
      final transfer = inbox.transfer(widget.document, widget.card);
      if (!editReading && !editSung && transfer == null && retry == null && pending == null && note.isEmpty && reading.isEmpty && sung.isEmpty) {
        return const SizedBox.shrink();
      }
      final files = inbox.files(widget.document, widget.card);
      final s = S.of(context);
      final t = MpTheme.of(context);
      final optional = widget.optional;
      final action = widget.atReference ? s.planAttachmentAtReference : widget.fill ? s.planAttachmentUse : s.planAttachmentAfter;
      return Container(
        key: widget.view._handoff,
        decoration: BoxDecoration(color: optional ? null : pending == true ? t.c.accentTint : t.c.bgRaised,
          borderRadius: BorderRadius.circular(MpRadius.card)),
        padding: optional ? EdgeInsets.zero : const EdgeInsets.all(MpSpace.s2),
        margin: EdgeInsets.only(bottom: optional ? 0 : MpSpace.s2),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (note.isNotEmpty || reading.isNotEmpty || sung.isNotEmpty || files.isNotEmpty || pending == true || transfer != null || retry != null)
            Text(widget.card.id.startsWith('upload-') && note.isEmpty && reading.isEmpty && sung.isEmpty
                ? s.deckCardFiles : s.inspectorFromPlan, style: t.label.copyWith(color: pending == true ? t.c.accent : t.c.text2)),
          if (transfer != null) Padding(padding: const EdgeInsets.symmetric(vertical: MpSpace.s2),
            child: FilePreview(inbox: inbox, file: transfer)),
          if (note.isNotEmpty) ...[
            const SizedBox(height: MpSpace.s0),
            Text(note, style: t.body.copyWith(color: t.c.text1)),
          ],
          if (editSung || sung.isNotEmpty) ...[
            if (sung.isNotEmpty) const SizedBox(height: MpSpace.s0),
            if (editSung)
              ChoiceMenu<String>(
                key: const ValueKey('sungLanguage'), label: s.planSung, selected: sung.isEmpty ? null : sung,
                tooltip: s.planSungTip, disclosure: optional,
                placeholder: optional ? s.valueNone : s.planSung,
                selectedLabel: sung.isEmpty ? null : optional ? lyricLanguageName(sung) : '${s.planSung} · ${lyricLanguageName(sung)}',
                searchable: false, icon: optional ? MpIcons.song : null,
                kind: ButtonKind.quiet,
                values: [for (final code in const ['id', 'en', 'zh']) (code, lyricLanguageName(code))],
                onSelect: (code) {
                  if (sung != code) _saveInstruction(materials, s, materials.card, language: code);
                },
              )
            else
              Text('${s.planSung} · ${lyricLanguageName(sung)}', style: t.bodyStrong),
            if (sung.isNotEmpty && widget.card.hasPresentation() && widget.view.show.doc(widget.card.presentation.presentationId)
                ?.presentation.groups.expand((g) => g.slides).any((v) => v.hasLyricLanguages() && v.lyricLanguages.primary != sung) == true)
              Text(s.planLanguageCheck, style: t.caption.copyWith(color: t.c.warn)),
          ],
          if (reading.isNotEmpty || editReading)
            _PlanReading(key: const ValueKey('manuscript'), materials: widget, editable: editReading),
          for (final file in files)
            Padding(padding: const EdgeInsets.only(top: MpSpace.s1), child: Row(children: [
              MpIcon(file.mime == 'application/pdf' || file.name.toLowerCase().endsWith('.pptx')
                  ? MpIcons.doc : file.mime == 'video/mp4' ? MpIcons.film : MpIcons.image),
              const SizedBox(width: MpSpace.s1),
              Expanded(child: MpTooltip(message: file.name, child: Text(file.name, style: t.body,
                maxLines: 2, overflow: TextOverflow.ellipsis))),
              if (inbox.unreadable(file))
                Text(s.deckUnreadable, style: t.caption.copyWith(color: t.c.warn))
              else if (_placed.contains((file.id, file.version)) ||
                  PlanMaterials.onCard(widget.card, file) ||
                  widget.document.segments.any((group) =>
                  group.items.any((item) => item.id == PlanMaterials.placedId(file))))
                MpTooltip(message: s.planAttachmentPlaced,
                  child: MpTick(checked: true, enter: _placed.contains((file.id, file.version)), color: t.c.next))
              else if (widget.canPlace) ...[
                const SizedBox(width: MpSpace.s1),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: t.height(176)),
                  child: MpButton(label: action, wrapLabel: true, tooltip: '$action · ${file.name}',
                    semanticLabel: '$action · ${file.name}', busy: _working == (file.id, file.version),
                    onPressed: _working != null || inbox.uploading(widget.document, widget.card) ||
                        widget.view.show.core.link.value != Link.ok ? null : () => _place(file)),
                ),
              ],
            ])),
          MpResize(
            child: _preparing == null ? const SizedBox.shrink() : DeckImportProgress(_preparing!)),
          if (retry != null) ...[
            const SizedBox(height: MpSpace.s1),
            _DeckUpload(
              transfer: widget.view.deckTransfer, area: widget.view._handoff,
              destination: (planId: widget.document.id, segmentId: retry.id, name: retry.name, kind: AddTextKind.song),
              retry: widget.card, hasFiles: files.isNotEmpty, placing: _working != null, primary: false,
            ),
          ],
          if (_error case final error? when retry == null || widget.view.deckTransfer.error != error)
            Semantics(liveRegion: true, child: Text(error, style: t.caption.copyWith(color: t.c.warn))),
          if (pending != null) ...[
            const SizedBox(height: MpSpace.s1),
            Align(alignment: Alignment.centerLeft, child: MpButton(
              icon: pending ? MpIcons.box : MpIcons.checkedBox,
              label: pending ? s.planMarkReviewed : s.planReviewed, kind: ButtonKind.ghost,
              tooltip: pending ? s.planReviewLocal : s.planReviewAgain,
              onPressed: () => inbox.toggle(widget.document, widget.card),
            )),
          ],
        ]),
      );
    },
  );
}

/// Reuse the same preview, preset selector and background picker as the Edit inspector.
/// This view stays on the chosen card while the transport moves on to another one.
class LiveCardAppearance extends StatelessWidget {
  const LiveCardAppearance({super.key, required this.setup, required this.onClose, required this.onDesign, this.background = false});
  final SetupController setup;
  final VoidCallback onClose;
  final ValueChanged<CardStyleDraft> onDesign;

  /// Only the background: the library of backgrounds is the panel.
  final bool background;

  @override
  Widget build(BuildContext context) {
    final c = setup.show;
    // The panel belongs to the slides beside it. It goes with them to another card.
    return Watch([c.viewed, c.temp, c.air, c.lib, c.playlistId, c.core.link], (context) {
      final plan = c.viewingTemp ? null : c.lib.value.rundown(c.playlistId.value), index = c.viewed.value ?? c.liveItem;
      final item = plan == null || index == null ? null : flat(plan).ids.elementAtOrNull(index);
      return _CardAppearance(key: ValueKey((plan?.id, item, background)), setup: setup, planId: plan?.id ?? '',
        itemId: item ?? '', background: background, onClose: onClose, onDesign: onDesign);
    });
  }
}

class _CardAppearance extends StatefulWidget {
  const _CardAppearance({super.key, required this.setup, required this.planId, required this.itemId, required this.background,
    required this.onClose, required this.onDesign});
  final SetupController setup;
  final String planId, itemId;
  final bool background;
  final VoidCallback onClose;
  final ValueChanged<CardStyleDraft> onDesign;

  @override
  State<_CardAppearance> createState() => _CardAppearanceState();
}

class _CardAppearanceState extends State<_CardAppearance> {
  late final _view = EditView(widget.setup.show);

  @override
  void initState() {
    super.initState();
    _view.show_(EditKind.rundown, id: widget.planId);
    _view.review(widget.itemId);
    _view.cardStyle.addListener(_design);
    if (widget.setup.looks.value == null) unawaited(widget.setup.loadLooks());
  }

  /// A verse or another card without lyrics takes its background from the files.
  bool _asked = false;
  void _askFile() {
    if (_asked || !widget.background) return;
    _asked = true;
    final c = _view.show, plan = c.lib.value.rundown(widget.planId);
    final index = plan == null ? -1 : flat(plan).ids.indexOf(widget.itemId);
    final item = index < 0 ? null : c.playlist?.items.elementAtOrNull(index); // someone else can remove the card meanwhile
    if (item == null || !item.hasPresentation() || {'Song', 'SING'}.contains(c.lib.value.presentations[item.presentation.presentationId]?.library)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final at = mounted ? _view.locationFor(index, itemLabel(item, c.lib.value.presentations)) : null;
      if (at != null) _view.openMediaPicker(at, item);
    });
  }

  void _design() {
    final draft = _view.cardStyle.value;
    if (draft != null && draft.item.itemId == widget.itemId && draft.item.planId == widget.planId) {
      widget.onDesign(draft);
    }
  }

  @override
  void dispose() {
    _view.cardStyle.removeListener(_design);
    _view.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context), s = S.of(context);
    final c = _view.show;
    return MpArrive(panel: true, origin: Alignment.centerLeft, child: Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(MpSpace.s3, MpSpace.s2, MpSpace.s1, MpSpace.s1), child: Row(children: [
        Expanded(child: Text(widget.background ? s.background : s.inspectorAppearance, style: t.subtitle)),
        MpButton(icon: MpIcons.x, tooltip: s.closeTip, kind: ButtonKind.quiet, large: true, onPressed: widget.onClose),
      ])),
      Expanded(child: Watch([c.lib, c.playlistId, c.core.link, _view.mediaTarget], (_) {
        final plan = c.lib.value.rundown(widget.planId);
        final item = plan?.segments.expand((segment) => segment.items).where((it) => it.id == widget.itemId).firstOrNull;
        if (item == null || c.playlistId.value != widget.planId || plan!.archived || item.level == ItemLevel.ITEM_LEVEL_TEMPLATE ||
            !c.liveControlsAvailable || !c.boothConnected) {
          return Padding(padding: const EdgeInsets.all(MpSpace.s3), child: Text(s.orderStale, style: t.body));
        }
        _askFile();
        if (_view.mediaTarget.value != null) {
          return CallbackShortcuts(
            bindings: {const SingleActivator(LogicalKeyboardKey.escape): _view._backToCard},
            child: _LibraryTab(view: _view),
          );
        }
        return _ItemTab(view: _view, setup: widget.setup, onLyrics: (_) {}, onPreset: (_) {}, liveCardId: widget.itemId, backgroundOnly: widget.background);
      })),
    ]));
  }
}

enum _InspectorPage { card, order, options, song }

class _ItemTab extends StatelessWidget {
  const _ItemTab({required this.view, required this.setup, required this.onLyrics, required this.onPreset, this.liveCardId, this.backgroundOnly = false});
  final String? liveCardId;

  /// In Live, the library of backgrounds of a song without the other settings of the card.
  final bool backgroundOnly;
  final EditView view;
  final SetupController setup;
  final ValueChanged<String> onLyrics;
  final ValueChanged<String> onPreset;

  static const _plain = '@plain';
  static const _custom = '@card';

  String _displayChoice(PresentationItem item) {
    if (ownLayout(item)) return _custom;
    if (!item.hasDisplayPresetId()) return '';
    return item.displayPresetId.isEmpty ? _plain : item.displayPresetId;
  }

  String? _presetId(String option) => switch (option) {
    '' => null,
    _plain => '',
    _ => option,
  };

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final c = view.show;
    final plan = view.plan;
    return ListenableBuilder(
      listenable: Listenable.merge([c.lib, c.docsVersion, plan.selectedItem, plan.focusFinding, plan.check, setup.looks,
        setup.presetsUnavailable, setup.info, view.choosingCards, view.selectedCards, view._page, c.core.link, view.materials]),
      builder: (context, _) {
        final looks = setup.looks.value?.looks ?? const <LookInfo>[];
        final choices = looks.where((l) => !l.archived && l.id.isNotEmpty).toList();
        Future<bool> confirmPreset(String choice, {required String title, required String body, required String keep}) async {
          final selected = choices.where((look) => look.id == choice).firstOrNull;
          final action = switch (choice) {
            '' => s.layoutUseDefault,
            _plain => s.layoutRemovePreset,
            _ when selected != null => s.layoutReplaceWith(presetLabel(s, selected.name)),
            _ => null,
          };
          if (action == null) {
            c.say(StatusNote(Note.editor, arg: s.outputPresetConflict));
            return false;
          }
          final replace = await confirm(Overlay.of(context), title: title, body: body, keep: keep, act: action, destructive: true);
          if (!replace || !context.mounted) return false;
          if (selected != null && !(setup.looks.value?.looks.contains(selected) ?? false)) {
            c.say(StatusNote(Note.editor, arg: s.outputPresetConflict));
            return false;
          }
          return true;
        }
        final presetsFailed = setup.presetsUnavailable.value;
        Widget reloadPresets() => MpButton(tooltip: s.reloadPresetsTip, label: s.layoutLoadPresets, icon: MpIcons.reset, wrapLabel: true,
          onPressed: setup.loadLooks);
        Widget picker(String? id, String auto, ValueChanged<String>? change, {bool custom = false, bool plainByDefault = false, String? resolved,
            bool row = false, Widget Function(VoidCallback)? footer}) => ChoiceMenu<String>(
          disclosure: row, icon: row ? MpIcons.layers : null, controller: row ? view._presetMenu : null, footer: footer,
          label: c.core.protocolMinor >= 23 ? s.displayPreset : s.display,
          values: [
            ('', auto),
            for (final look in choices)
              if (!legacyBroadcastPreset(look.name) || look.id == id) (look.id, presetLabel(s, look.name)),
            if (!plainByDefault) (_plain, s.cardNoPreset),
            if (custom) (_custom, c.core.protocolMinor >= 23 ? s.layoutMyCard : s.cardCustomize),
          ],
          selected: plainByDefault && id == _plain ? '' : id,
          selectedLabel: id == '' || plainByDefault && id == _plain ? resolved : null,
          placeholder: id == _custom ? s.cardCustomize : s.cardMixedPresets,
          onSelect: change,
        );
        if (view.selectingCards) {
          final document = view.activePlan;
          final segments = document?.segments ?? const <Segment>[];
          final editable = view.editableCards;
          final ids = view.selectedCards.value.intersection(editable);
          final cards = {
            for (final item in segments.expand((g) => g.items))
              if (ids.contains(item.id)) item.id: ?view.displaySource(item),
          };
          final settings = cards.values.map(_displayChoice).toSet();
          final selected = settings.length == 1 ? settings.single : null;
          Future<void> applyBatch(String choice) async {
            if (choice == selected || choice == _custom || document == null) return;
            final custom = cards.values.where(ownLayout).length;
            if (custom > 0) {
              final replace = await confirmPreset(choice, title: s.cardBatchTitle(cards.length),
                  body: s.cardBatchReset(custom), keep: s.editCancel);
              if (!replace || !context.mounted || !view.selectingCards || !setEquals(view.selectedCards.value, ids)) return;
            }
            await view.setDisplayPreset(cards.keys.toSet(), _presetId(choice), s, expected: document);
          }
          final sources = <String, String>{};
          if (document != null && cards.length > 1 && c.core.protocolMinor >= 24) {
            final order = flat(document);
            for (final (index, id) in order.ids.indexed) {
              if (cards[id]?.hasDisplayOverride() == true) {
                final title = itemLabel(order.node.items[index], c.lib.value.presentations);
                sources[id] = title.isEmpty ? s.cardCustomize : title;
              }
            }
          }
          Future<void> copyLayout(String source) async {
            final layout = cards[source]?.displayOverride;
            final targets = cards.keys.toSet()..remove(source);
            if (document == null || layout == null || !layout.hasLook() || targets.isEmpty) return;
            final copy = await confirm(Overlay.of(context), title: s.cardBatchTitle(targets.length),
                body: s.cardCopyScope(sources[source]!), keep: s.editCancel, act: s.cardCopyUse, destructive: true);
            if (!copy || !context.mounted || !view.selectingCards || !setEquals(view.selectedCards.value, ids)) return;
            await view.setDisplayPreset(targets, cards[source]!.hasDisplayPresetId() ? cards[source]!.displayPresetId : null, s,
              expected: document, layout: layout);
          }
          final all = ids.isNotEmpty && ids.length == editable.length;
          final destinations = segments.where((g) => !g.items.map((i) => i.id).toSet().containsAll(ids)).toList();
          return CallbackShortcuts(
            bindings: {const SingleActivator(LogicalKeyboardKey.escape): view.endCardSelection},
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(MpSpace.s3),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(child: Semantics(liveRegion: true,
                    child: Text(ids.isEmpty ? s.cardSelect : s.cardSelectedCount(ids.length), style: t.subtitle))),
                  const SizedBox(width: MpSpace.s1),
                  MpButton(tooltip: all ? s.deselectAllCardsTip : s.selectAllCardsTip,
                    label: all ? s.cardSelectNone : s.cardSelectAll, icon: all ? MpIcons.box : MpIcons.checkedBox,
                    kind: ButtonKind.quiet,
                    onPressed: all ? () => view.selectedCards.value = const {} : view.selectAllCards,
                  ),
                ]),
                if (ids.isEmpty) ...[
                  const SizedBox(height: MpSpace.s1),
                  Text(s.cardSelectHint, style: t.body),
                ],
                if (cards.isNotEmpty) ...[
                  const SizedBox(height: MpSpace.s3),
                  Text(s.displayPreset, style: t.label),
                  const SizedBox(height: MpSpace.s0),
                  if (presetsFailed) reloadPresets() else picker(selected, s.layoutUseDefault, applyBatch, custom: selected == _custom),
                  if (sources.isNotEmpty) ...[
                    const SizedBox(height: MpSpace.s1),
                    if (sources.length == 1)
                      MpButton(tooltip: s.copyLayoutTip(sources.values.single), label: s.cardCopyFrom(sources.values.single), icon: MpIcons.layers,
                        wrapLabel: true, kind: ButtonKind.quiet, onPressed: () => copyLayout(sources.keys.single))
                    else
                      ChoiceMenu<String>(label: s.cardCopyChoose, selected: null, placeholder: s.cardCopyChoose,
                        values: [for (final (i, entry) in sources.entries.indexed) (entry.key, '${i+1} · ${entry.value}')],
                        onSelect: copyLayout),
                  ],
                  if (cards.length < ids.length) Text(s.cardDisplayPartial, style: t.caption),
                ] else if (ids.isNotEmpty) ...[
                  const SizedBox(height: MpSpace.s2),
                  Text(s.cardDisplayNone, style: t.caption),
                ],
                if (ids.isNotEmpty && destinations.isNotEmpty) ...[
                  const SizedBox(height: MpSpace.s3),
                  Text(s.cardMove, style: t.label),
                  const SizedBox(height: MpSpace.s0),
                  MpTooltip(message: s.cardMoveHint, child: ChoiceMenu<String>(
                    label: s.cardMove, placeholder: s.cardMoveChoose, selected: null,
                    values: [for (final g in destinations) (g.id, g.name)],
                    onSelect: (id) {
                      final target = destinations.firstWhere((g) => g.id == id);
                      _moveToSegment(view, s, ids, target);
                    },
                  )),
                ],
                if (ids.isNotEmpty) ...[
                  Container(height: 1, color: t.c.strokeSubtle, margin: const EdgeInsets.symmetric(vertical: MpSpace.s3)),
                  MpButton(
                    label: s.removeNamed(s.cardSelectedCount(ids.length)),
                    icon: MpIcons.trash,
                    destructive: true,
                    kind: ButtonKind.standard,
                    expand: true,
                    tooltip: s.removeNamed(s.cardSelectedCount(ids.length)),
                    onPressed: () {
                      final removed = s.cardSelectedCount(ids.length);
                      editSegments(view, s, s.removeNamed(removed), (groups) {
                        for (final g in groups) {
                          g.items.removeWhere((item) => ids.contains(item.id));
                        }
                      });
                      view.endCardSelection();
                    },
                  ),
                ],
              ]),
            ),
          );
        }
        final i = liveCardId == null ? plan.selectedItem.value
            : view.activePlan == null ? null : flat(view.activePlan!).ids.indexOf(liveCardId!);
        final items = plan.playlist?.items ?? const <PlaylistItem>[];
        if (i == null || i < 0 || i >= items.length || items[i].hasHeader()) {
          if (view.kind.value == EditKind.template && view.activePlan != null) {
            final tpl = view.activePlan!;
            final cardCount = tpl.segments.fold<int>(0, (n, g) => n + g.items.length);
            return SingleChildScrollView(
              padding: const EdgeInsets.all(MpSpace.s3),
              child: Container(
                padding: const EdgeInsets.all(MpSpace.s3),
                decoration: BoxDecoration(
                  color: t.c.bgPanel,
                  borderRadius: BorderRadius.circular(MpRadius.card),
                  border: Border.all(color: t.c.strokeSubtle),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    MpIcon(MpIcons.layers, color: t.c.text2),
                    const SizedBox(width: MpSpace.s1),
                    Expanded(child: Text(tpl.name, style: t.subtitle, maxLines: 2, overflow: TextOverflow.ellipsis)),
                    const SizedBox(width: MpSpace.s1),
                    Tag(s.templates, kind: TagKind.neutral),
                  ]),
                  const SizedBox(height: MpSpace.s2),
                  Text(s.templateHead, style: t.caption.copyWith(color: t.c.text2)),
                  const SizedBox(height: MpSpace.s2),
                  Text(s.templateMeta(tpl.segments.length, cardCount), style: t.label.copyWith(color: t.c.text3)),
                  const SizedBox(height: MpSpace.s2),
                  Text(s.inspectorEmpty, style: t.caption.copyWith(color: t.c.text3)),
                ]),
              ),
            );
          }
          if (view._showDestinations) {
            return _Destinations(view: view, focus: view._addButton, overview: true);
          }
          return Center(child: Padding(
            padding: const EdgeInsets.all(MpSpace.s3),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              MpIcon(MpIcons.grid, color: t.c.text3),
              const SizedBox(height: MpSpace.s2),
              Text(s.inspectorEmpty, style: t.body.copyWith(color: t.c.text2), textAlign: TextAlign.center),
            ]),
          ));
        }
        final it = items[i];
        final lib = c.lib.value;
        final id = it.hasPresentation() ? it.presentation.presentationId : '';
        if (c.receivingCanva(id)) return CanvaTransfer(show: c, id: id, title: itemLabel(it, lib.presentations));
        final doc = id.isEmpty ? null : c.doc(id);
        final visualMedia = c.core.protocolMinor >= 24 && it.hasMedia() && it.media.standalone && !it.hasPresentation();
        final order = visualMedia ? [mediaSlide(it.media)] : doc?.orderForItem(it.presentation) ?? const <SlideRef>[];
        final styleSource = visualMedia ? mediaStyle(it.media) : it.presentation;
        final f = firstOf(c, it);
        final targetFinding = plan.focusFinding.value;
        final indexed = targetFinding?.slide == null ? null : order.elementAtOrNull(targetFinding!.slide!);
        final checkedSlide = targetFinding == null || targetFinding.slideId.isEmpty || indexed?.slide.id == targetFinding.slideId
            ? indexed
            : order.where((ref) => ref.slide.id == targetFinding.slideId).firstOrNull;
        final slide = checkedSlide?.slide ?? f.slide;
        final authoredBackground = slide?.actions.where((a) => a.hasMedia() && !a.media.foreground).firstOrNull?.media.path;
        final background = it.hasMedia() ? it.media.path
            : it.hasPresentation() && it.presentation.hasBackgroundPath() ? it.presentation.backgroundPath : (authoredBackground ?? f.background);
        final itemLocation = view.locationFor(i, itemLabel(it, lib.presentations));
        final activeRundown = view.activePlan;
        final section = activeRundown?.segments.where((g) => g.items.any((item) => item.id == itemLocation?.itemId)).firstOrNull;
        final card = section?.items.where((item) => item.id == itemLocation?.itemId).firstOrNull;
        final following = !it.hasMedia() || section == null ? null : c.followingCard(items, i, section.media, withinSegment: true);
        final placement = card?.hasPlacement() == true ? card!.placement : null;
        final anchorIndex = placement == null || activeRundown == null ? -1 : flat(activeRundown).ids.indexOf(placement.anchorItemId);
        final anchor = anchorIndex < 0 ? null : items.elementAtOrNull(anchorIndex);
        final location = it.hasPresentation() ? itemLocation : null;
        final designAt = visualMedia ? itemLocation : location;
        // the preset the slides name, else the one Auto picks for this kind of content
        final kind = doc != null && slide != null ? slideKind(doc.presentation, slide) : switch (lib.presentations[id]?.library) {
          'Song' || 'SING' => ContentKind.CONTENT_KIND_LYRICS,
          'Ayat' => ContentKind.CONTENT_KIND_SCRIPTURE,
          _ => it.hasMedia() ? ContentKind.CONTENT_KIND_FULL_PICTURE : ContentKind.CONTENT_KIND_PRESENTATION,
        };
        final named = (checkedSlide == null
            ? order.expand((x) => x.slide.actions).where((a) => a.hasAudienceLook()).firstOrNull
            : checkedSlide.slide.actions.where((a) => a.hasAudienceLook()).lastOrNull)?.audienceLook;
        final plainByDefault = (doc?.presentation.library ?? lib.presentations[id]?.library)?.toLowerCase() == 'liturgi';
        final resolved = cardPreset(setup, kind, styleSource, named, plainByDefault: plainByDefault);
        final automatic = resolved.automatic;
        final assigned = resolved.assigned;
        final preset = resolved.name;
        final own = ownLayout(styleSource);
        final plain = !own && (styleSource.hasDisplayPresetId() ? styleSource.displayPresetId.isEmpty : plainByDefault);
        final look = resolved.look;
        final checkedScreen = lib.screens.where((screen) => screen.name == targetFinding?.screen).firstOrNull;
        final output = checkedScreen ?? multiviewScreens(lib).$1;
        final row = look?.screens.where((r) => r.screenId == output?.id).firstOrNull;
        final previewLabel = checkedSlide == null ? s.asAudienceShows : '${screenLabel(s, output?.name ?? 'Screen')} · ${s.planSlide(checkedSlide.index + 1)}';
        final locked = () {
          final r = lib.rundown(plan.id);
          if (r == null) return false;
          final iid = flat(r).ids[i];
          return r.segments.expand((g) => g.items).any((x) => x.id == iid && x.level == ItemLevel.ITEM_LEVEL_TEMPLATE);
        }();
        final mediaCard = it.hasMedia() && it.media.standalone && c.core.protocolMinor >= 21;
        // A placeholder and a laptop card have no slides of their own to preview or style.
        final noLook = it.hasPlaceholder() || it.hasLaptop();
        final editable = !locked && !c.remoteReadOnly && activeRundown?.archived != true;
        final modern = c.core.protocolMinor >= 23 && designAt != null;
        final upcoming = modern && lib.screens.any((screen) => screen.stage)
            ? outputCue(setup, setup.show.followingCard(items, i, section?.media)) : null;
        final last = view.previewFor(designAt);
        final firstScreen = checkedScreen?.id ?? last?.screen ?? output?.id;
        final lyrics = const {'Song', 'SING'}.contains(doc?.presentation.library);
        final firstPage = checkedSlide?.index ?? last?.page ?? (lyrics ? songPreviewPage(order) : 0);
        // Replacing a file outside the app leaves its path and render request unchanged.
        final mediaProblems = plan.currentCheck?.findings?.where((issue) =>
            (issue.item == i || (issue.segmentId.isNotEmpty && issue.segmentId == section?.id)) &&
            (issue.kind == FindingKind.media || issue.kind == FindingKind.mediaDecode)) ?? const <Finding>[];
        final brokenFile = visualMedia
            ? mediaProblems.where((issue) => issue.segmentId.isEmpty && issue.text == it.media.path).firstOrNull
            : null;
        void openLayout(String screen, int page) {
          if (designAt == null || !editable) return;
          if (visualMedia) {
            view.openMediaLayout(setup, s, i, screen);
            return;
          }
          final sample = order.elementAtOrNull(page)?.slide ?? slide;
          final style = doc == null || sample == null ? null : slideOutput(setup, doc.presentation, styleSource, sample, screen);
          view.openCardLayout(s, designAt, styleSource, doc: doc, look: style == null ? look : style.look, stage: style?.stage,
              sample: sample, screen: screen, page: page,
              segment: section?.media, upcoming: upcoming);
        }
        final song = doc != null && it.hasPresentation() && editable &&
            {'Song', 'SING'}.contains(doc.presentation.library) ? SongCard.at(c, plan.id, i) : null;
        void replaceFile() {
          if (itemLocation == null || !editable) return;
          view.openMediaPicker(itemLocation, it);
        }
        final scripture = modern && doc?.presentation.hasBibleReference() == true;
        final missingSong = editable && it.hasPlaceholder() && const {'Song', 'SING'}.contains(card?.libraryCategory) &&
            lib.rundown(plan.id) != null && itemLocation != null;
        final canRename = card != null && _canTitleCard(view, card);
        // Keep the pencil beside the name distinct from editing the slide contents.
        final contentIcon = canRename ? null : MpIcons.pencil;
        void layout() {
          if (firstScreen == null || order.isEmpty || presetsFailed || !editable) return;
          final last = view.previewFor(designAt);
          openLayout(checkedScreen?.id ?? last?.screen ?? firstScreen,
              (checkedSlide?.index ?? last?.page ?? firstPage).clamp(0, order.length - 1));
        }
        final editContent = missingSong
            ? MpButton(tooltip: s.pickSongTip, kind: ButtonKind.primary, label: s.readyMissingSong, icon: MpIcons.song, focusNode: view._optionsButton,
                onPressed: () => view._openDetail(_InspectorPage.song))
            : scripture && editable && !presetsFailed && firstScreen != null && order.isNotEmpty
            ? MpButton(kind: ButtonKind.primary, label: s.editVerseLayout, tooltip: s.verseLayoutTip, icon: contentIcon, onPressed: layout)
            : visualMedia && editable && itemLocation != null
            ? MpButton(tooltip: s.replaceFileTip, label: s.clipReplace, icon: MpIcons.doc, focusNode: view.mediaReturnFocus, onPressed: replaceFile)
            : doc != null && editable && (!modern || !doc.presentation.hasBibleReference())
            ? MpButton(tooltip: {'Song', 'SING'}.contains(doc.presentation.library) ? s.editLyricsTip : c.core.protocolMinor >= 41 && LiturgyPane.canOpen(doc.presentation) ? s.editLiturgyTip : s.editSlidesTip, 
                kind: ButtonKind.primary,
                label: {'Song', 'SING'}.contains(doc.presentation.library) ? s.editLyricsAction :
                    c.core.protocolMinor >= 41 && LiturgyPane.canOpen(doc.presentation) ? s.readingEdit : s.editSlidesAction,
                icon: contentIcon, onPressed: () => onLyrics(id),
              ) : null;
        final shared = preset != null && !own && !plain ? presetLabel(s, preset) : null;
        Widget field(String label, Widget value, [Widget? action]) => Padding(
          padding: const EdgeInsets.symmetric(vertical: MpSpace.s0),
          child: LayoutBuilder(builder: (context, bounds) {
            const width = 96.0;
            if (bounds.maxWidth < (width + 204) * t.textScale) {
              return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: t.label),
                const SizedBox(height: MpSpace.s0),
                Row(children: [Expanded(child: value), if (action != null) ...[const SizedBox(width: MpSpace.s1), action]]),
              ]);
            }
            return Row(children: [
              SizedBox(width: width * t.textScale, child: Text(label, style: t.label)),
              const SizedBox(width: MpSpace.s2),
              Expanded(child: value),
              if (action != null) ...[const SizedBox(width: MpSpace.s1), action],
            ]);
          }),
        );
        Widget detail(String title, Widget body) => CallbackShortcuts(
          bindings: {const SingleActivator(LogicalKeyboardKey.escape): view._backToCard},
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _InspectorHeader(label: title, back: view._backToCard, focusNode: view._detailBack,
              subject: view._page.value == _InspectorPage.order ? itemLabel(it, lib.presentations) : null),
            Expanded(child: Padding(padding: const EdgeInsets.all(MpSpace.s3), child: body)),
          ]),
        );
        if (missingSong && view._page.value == _InspectorPage.song) {
          final target = (planId: itemLocation.planId, itemId: itemLocation.itemId, name: it.placeholder);
          return detail(s.readyMissingSong, _LibraryTab(key: ValueKey(target), view: view, songTarget: target));
        }
        if (view._page.value == _InspectorPage.song) {
          // A remote edit can fill this item before the search finishes.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!view._disposed && view._page.value == _InspectorPage.song) view._resetInspector();
          });
        }
        if (song != null && view._page.value == _InspectorPage.order) {
          return detail(s.orderForService, SongOrder(song: doc!.presentation, card: song, inline: true));
        }
        // Legacy booths expose slide thumbnails here instead of an output preview.
        final hasOptions = !noLook && !modern && !mediaCard;
        if (hasOptions && editable && view._page.value == _InspectorPage.options) {
          return detail(s.inspectorOptions, ListView(
            padding: EdgeInsets.zero,
            children: [
              Text(itemLabel(it, lib.presentations), style: t.bodyStrong),
              const SizedBox(height: MpSpace.s2),
              field(
                s.display,
                c.core.protocolMinor >= 14 && location != null
                  ? picker(assigned == null && !plain && !own ? '' : _displayChoice(it.presentation),
                      automatic == null ? s.layoutUseDefault : s.layoutDefaultName(presetLabel(s, automatic)),
                      !editable ? null : (value) {
                        if (value != _custom) {
                          unawaited(view.setDisplayPreset({location.itemId}, _presetId(value), s));
                          return;
                        }
                        openLayout(output?.id ?? '', checkedSlide?.index ?? 0);
                      }, custom: !modern || own)
                  : Text(named ?? (automatic == null ? s.layoutUseDefault : s.layoutDefaultName(presetLabel(s, automatic))), style: t.body, maxLines: 2, overflow: TextOverflow.ellipsis),
              ),
              if (shared != null && !c.remoteReadOnly) ...[
                MpButton(tooltip: s.layoutEditPresetTip(shared), label: s.layoutEditPreset(shared), icon: MpIcons.pencil, trailingIcon: MpIcons.right,
                  kind: ButtonKind.ghost, wrapLabel: true, expand: true, onPressed: () => onPreset(preset!)),
                const SizedBox(height: MpSpace.s0),
                Text(s.inspectorPresetScope, style: t.caption),
                const SizedBox(height: MpSpace.s3),
              ],
              if (!mediaCard) ...[
                field(
                  s.background,
                  Text(
                    it.hasMedia() ? s.backgroundNoneMedia : (background.isEmpty ? s.backgroundNone : background.split(RegExp(r'[\\/]')).last),
                    style: t.body.copyWith(color: background.isEmpty ? t.c.text2 : t.c.text1),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  editable && location != null
                      ? Row(mainAxisSize: MainAxisSize.min, children: [
                          MpButton(icon: MpIcons.image, focusNode: view.mediaReturnFocus, kind: ButtonKind.quiet, tooltip: s.chooseBackgroundTip, onPressed: () {
                            view.openMediaPicker(location, it);
                          }),
                          if (it.presentation.hasBackgroundPath())
                            MpButton(icon: MpIcons.reset, kind: ButtonKind.quiet, tooltip: s.restoreBackgroundTip, onPressed: () async {
                              try {
                                await view.setBackground(location, null, s);
                              } on CoreError catch (e) {
                                c.say(StatusNote(Note.refused, arg: e.message));
                              }
                            }),
                        ])
                      : !editable || (!it.hasMedia() && f.background.isEmpty)
                      ? null
                      : MpButton(
                          label: s.replace,
                          kind: ButtonKind.quiet,
                          tooltip: it.hasMedia() ? s.replaceMediaTip : s.replaceBackgroundTip,
                          onPressed: () async {
                            final picked = await pickMedia(s.replace);
                            if (!context.mounted || picked == null) return;
                            try {
                              final copy = await c.importMedia(picked);
                              final name = picked.split(RegExp(r'[\\/]')).last;
                              if (it.hasMedia()) {
                                final replacement = it.media.deepCopy()
                                  ..name = name.contains('.') ? name.substring(0, name.lastIndexOf('.')) : name
                                  ..path = copy;
                                await plan.replace(i, PlaylistItem(media: replacement));
                              } else {
                                final from = order.expand((x) => x.slide.actions).firstWhere((a) => a.hasMedia() && !a.media.foreground).media.path;
                                await c.replaceBackground(id, from, copy);
                              }
                            } on CoreError catch (e) {
                              c.say(StatusNote(Note.refused, arg: e.message));
                            }
                          },
                        ),
                ),
              ],
              const SizedBox(height: MpSpace.s2),
              if (order.isNotEmpty)
                _CardSection(
                  key: ValueKey(('slides', plan.id, itemLocation?.itemId ?? i)),
                  title: s.slidesTitle, summary: '${order.length}', icon: MpIcons.grid,
                  initiallyOpen: checkedSlide != null,
                  children: [
                    LayoutBuilder(
                      builder: (context, box) {
                        final cols = ((box.maxWidth + MpSpace.s1) / (132 * t.textScale + MpSpace.s1)).floor().clamp(1, 4);
                        final w = (box.maxWidth - (cols - 1) * MpSpace.s1) / cols;
                        return Wrap(
                          spacing: MpSpace.s1,
                          runSpacing: MpSpace.s1,
                          children: [
                            for (final sl in order)
                              SizedBox(
                                width: w,
                                child: MpCard(
                                  picture: Center(
                                    child: Text(
                                      sl.text.split('\n').first,
                                      maxLines: 2,
                                      textAlign: TextAlign.center,
                                      overflow: TextOverflow.ellipsis,
                                      style: t.caption,
                                    ),
                                  ),
                                  bar: sl.color,
                                  title: '${sl.index + 1}',
                                  subtitle: sl.partName,
                                  selected: checkedSlide?.index == sl.index,
                                  skipped: !sl.enabled,
                                  onPressed: locked ? null : () => onLyrics(id),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
            ],
          ));
        }
        final room = lyrics && !presetsFailed ? programScreen(lib) : null;
        final page = order.elementAtOrNull(firstPage)?.text.trim().isNotEmpty == true
            ? firstPage : songPreviewPage(order);
        final songMenu = room != null && order.isNotEmpty && c.core.protocolMinor >= 81 &&
            location != null && activeRundown != null && doc != null;
        Widget backgrounds(ScreenInfo room, Doc doc, ItemLocation location, Rundown activeRundown, {bool open = false}) {
          final style = slideOutput(setup, doc.presentation, styleSource, order[page].slide, room.id);
          Future<void> save(String value) async {
            if (c.doc(id)?.revision != doc.revision || !view.canChange || plan.id != location.planId) {
              c.say(const StatusNote(Note.planChanged));
              return;
            }
            await view.setDisplayPreset({location.itemId}, styleSource.hasDisplayPresetId() ? styleSource.displayPresetId : null, s, expected: activeRundown, done: s.bgSongChanged(doc.presentation.name), ownFile: false,
              layout: view._cardBackground(location.itemId, styleSource, doc, style.look, room.id, value));
          }
          final state = songBackgroundState(s, setup, room, style.look, styleSource, section?.media, order, page);
          Widget menu() => songBackgroundMenu(s, setup, open: open, file: styleSource.backgroundPath, direct: true, screen: room.id, look: styleSource.hasDisplayOverride() ? styleSource.displayOverride.look : null,
              key: open ? ValueKey((location.itemId, room.id)) : ValueKey((location.itemId, activeRundown.revision, room.id)),
              label: state.label, notice: state.notice, alert: state.gone,
              card: (song: doc.presentation.name, lyrics: songLyrics(setup, doc.presentation, order, room, style.look), hint: (context) => Watch([c.liveSegment, c.air], (context) => Text(
                  // On screen now: say before the click when it shows.
                  c.core.protocolMinor >= 50 && c.air.value.playingMedia == null && c.liveSegment.value?.rundownId == location.planId &&
                      c.liveSegment.value?.itemId == location.itemId ? s.bgPickLive : s.bgPickCard, style: MpTheme.of(context).body)),
                now: (_) => OutputPreview(setup: setup, order: order, start: page, screen: room.id, look: style.look, stage: null,
                background: styleSource.backgroundPath, content: (doc.presentation, styleSource), segment: section?.media,
                imageOnly: true, quiet: true, showEditButton: false, open: null, onSelect: (_, _) {})),
              onFile: () => view.openMediaPicker(location, it, songFile: save), onSelect: editable ? save : null);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (open) Expanded(child: menu()) else menu(),
            if (!open && state.notice != null && styleSource.backgroundPath.isNotEmpty)
              MpButton(tooltip: s.restoreBackgroundTip, kind: ButtonKind.ghost, icon: MpIcons.reset,
                label: s.songRemoveCardFile, onPressed: !editable ? null : () async {
                  try {
                    await view.setBackground(location, null, s, original: styleSource);
                  } on CoreError catch (e) {
                    c.say(StatusNote(Note.refused, arg: e.message));
                  }
                }),
          ]);
        }
        List<Widget> appearance(BuildContext controls) {
          final selected = assigned == null && !plain && !own ? '' : _displayChoice(styleSource);
          final defaultName = plainByDefault ? s.layoutDefaultName(s.cardNoPreset)
              : automatic == null ? s.layoutUseDefault : s.layoutDefaultName(presetLabel(s, automatic));
          Future<void> apply(String choice) async {
            if (designAt == null || choice == _custom || choice == selected) return;
            if (own) {
              final replace = await confirmPreset(choice, title: s.layoutReplacePreset,
                body: s.inspectorResetLayout, keep: s.layoutKeepCard);
              if (!replace || !controls.mounted || !view.canChange || plan.id != designAt.planId) return;
            }
            await view.setDisplayPreset({designAt.itemId}, _presetId(choice), s, expected: activeRundown);
          }
          return [
            if (songMenu)
              if (room.name.toLowerCase().contains('broadcast') || room.id.toLowerCase() == 'broadcast')
                Padding(padding: const EdgeInsets.all(MpSpace.s1),
                  child: Text(room.alpha ? s.songProtected : s.songNoScene, style: t.caption))
              else if (room.alpha && !setup.canConfigureDevices)
                Padding(padding: const EdgeInsets.all(MpSpace.s1),
                  child: Text(s.songAlpha(liveOutputName(s, room)), style: t.caption))
              else if (room.alpha) ...[
                MpTooltip(message: s.songAlphaTip, child: MpDisclosureRow(
                  label: s.songOutputs, icon: MpIcons.image, summary: s.layoutUseClear,
                  onPressed: () => view.show_(EditKind.outputs, id: room.id),
                )),
                Padding(padding: const EdgeInsets.only(left: 32, bottom: MpSpace.s1),
                  child: Text(s.songAlpha(liveOutputName(s, room)), style: t.caption)),
              ] else
                backgrounds(room, doc, location, activeRundown),
            if (location != null && !songMenu) Row(children: [
              Expanded(child: MpTooltip(
                message: background.isEmpty ? s.libraryPickBackground : '${s.libraryPickBackground} · $background',
                child: MpDisclosureRow(
                  label: s.background, icon: MpIcons.image,
                  summary: background.isEmpty ? s.valueNone : background.split(RegExp(r'[\\/]')).last,
                  focusNode: view.mediaReturnFocus, onPressed: () => view.openMediaPicker(location, it),
                ))),
              if (it.presentation.hasBackgroundPath()) MpButton(icon: MpIcons.reset,
                kind: ButtonKind.ghost, tooltip: s.restoreBackgroundTip, onPressed: () async {
                  try {
                    await view.setBackground(location, null, s);
                  } on CoreError catch (e) {
                    c.say(StatusNote(Note.refused, arg: e.message));
                  }
                }),
            ]),
            picker(selected, defaultName, apply,
              resolved: defaultName, custom: own, plainByDefault: plainByDefault, row: true,
              footer: liveCardId != null || shared == null || look == null || presetsFailed ? null : (close) => MpButton(
                tooltip: s.layoutEditPresetTip(shared), label: s.layoutEditPreset(shared), icon: MpIcons.pencil,
                kind: ButtonKind.ghost, wrapLabel: true, expand: true, onPressed: () {
                  close();
                  view.openPreset(preset, example: view._selectedExample(setup, presetName: preset));
                })),
            if (lyrics && c.core.protocolMinor < 81)
              Padding(padding: const EdgeInsets.all(MpSpace.s1), child: Text(s.songUpdateCore, style: t.caption)),
          ];
        }
        // One list, one left edge: everything that belongs to this card but not to its picture.
        Widget settings(List<Widget> rows, {bool tight = false}) => Container(
          padding: EdgeInsets.symmetric(horizontal: MpSpace.s1, vertical: tight ? 0 : MpSpace.s0),
          decoration: BoxDecoration(
            color: t.c.bgPanel,
            borderRadius: BorderRadius.circular(MpRadius.card),
            border: Border.all(color: t.c.strokeSubtle),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows),
        );
        Widget preview() => // Keep the booth frame and its controls out of the repaint for
                // expanding settings below. New frames still paint normally.
                RepaintBoundary(
                  key: ValueKey((itemLocation?.itemId, id, mediaProblems.isNotEmpty)),
                  child: OutputPreview(
                    setup: setup, title: itemLabel(it, lib.presentations), order: order, start: firstPage,
                    onSelect: (screen, page) => view.rememberPreview(designAt!, screen, page),
                    screen: firstScreen, look: look, stage: null, background: styleSource.backgroundPath, media: visualMedia ? it.media : null,
                    content: (doc?.presentation ?? Presentation.getDefault(), styleSource), showEditButton: !scripture,
                    segment: section?.media, upcoming: upcoming, open: editable && !presetsFailed ? openLayout : null,
                  ),
                );
        if (liveCardId != null) {
          if (backgroundOnly && editable && modern && songMenu && !room.alpha) {
            return Padding(padding: const EdgeInsets.fromLTRB(MpSpace.s3, 0, MpSpace.s3, MpSpace.s1),
              child: backgrounds(room, doc, location, activeRundown, open: true));
          }
          return SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3, vertical: MpSpace.s1),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(itemLabel(it, lib.presentations), style: t.bodyStrong),
              const SizedBox(height: MpSpace.s2),
              if (modern) preview(),
              const SizedBox(height: MpSpace.s2),
              if (modern && editable) settings(appearance(context)),
            ]),
          );
        }
        final speaker = doc != null && doc.order.isNotEmpty && _speakerPresentation(doc) && editable;
        final talk = card != null && activeRundown != null && c.core.protocolMinor >= 75 &&
            (it.hasLaptop() || (lib.presentations[id]?.library ?? card.libraryCategory) == 'PPT') &&
            (editable || card.speaker.isNotEmpty || card.topic.isNotEmpty);
        final canReview = speaker && doc.presentation.hasDeck() && activeRundown != null &&
            section != null && card != null && c.core.protocolMinor >= 49;
        final canSync = canReview && doc.presentation.deck.pictures == DeckPictures.DECK_PICTURES_CANVA &&
            c.core.protocolMinor >= 53;
        final sequenceCard = speaker ? card : _deckBesideVideo(card, section);
        final sequenceDoc = sequenceCard == null ? null : doc ?? c.doc(sequenceCard.presentation.presentationId);
        final canInsert = editable && activeRundown != null && card != null && sequenceCard != null &&
            sequenceDoc != null && _speakerPresentation(sequenceDoc) &&
            _canInsertVideo(c, sequenceCard, sequenceDoc.orderForItem(sequenceCard.presentation));
        final canArrange = speaker && !canInsert && _canArrange(doc);
        final canShare = speaker && c.core.protocolMinor >= 53;
        final deck = canReview ? doc.presentation.deck : null;
        final directReview = canReview && (_layoutAvailable(c, doc) || deck!.reviewPages.isNotEmpty ||
            deck.overflowPages.isNotEmpty || deck.missingFonts.isNotEmpty);
        void reviewDeck() {
          if (!canReview) return;
          final title = _layoutAvailable(c, doc) ? s.pptxEditor : s.deckReview;
          final review = GlobalKey<_DeckReviewState>();
          openReview(context, title, (close) => MpArrive(panel: true, child: _DeckReview(
            key: review, view: view, original: doc, plan: activeRundown, card: card, group: section,
            pageId: checkedSlide?.slide.id ?? order.elementAtOrNull(firstPage)?.slide.id,
            close: close,
          )), width: 1024, canClose: () => review.currentState?.canClose() ?? true);
        }

        Widget reviewFile([VoidCallback? dismiss]) {
          if (!canReview) return const SizedBox.shrink();
          final title = _layoutAvailable(c, doc) ? s.pptxEditor : s.deckReview;
          return MpButton(tooltip: _layoutAvailable(c, doc) ? s.editPowerPointTip : s.reviewFileTip, key: const ValueKey('reviewDeck'),
            label: title, icon: dismiss == null ? null : MpIcons.doc, wrapLabel: true,
            kind: dismiss == null ? ButtonKind.standard : ButtonKind.ghost,
            autofocus: dismiss != null, expand: dismiss != null, onPressed: () {
              dismiss?.call();
              reviewDeck();
            });
        }
        void arrange() {
          if (canArrange) _arrangeSlides(context, c, doc, ranged: it.presentation.hasSlideRange());
        }
        void prepareGraphic() => openGraphic(context, c, setup, point: itemLabel(it, lib.presentations));
        Future<void> insertVideo() async {
          // Let the menu return focus to its trigger before opening the panel.
          await WidgetsBinding.instance.endOfFrame;
          if (context.mounted && canInsert) _insertVideo(context, view, activeRundown, card, sequenceDoc);
        }
        final deckHeader = canReview ? Row(mainAxisSize: MainAxisSize.min, children: [
          if (directReview) ...[
            Flexible(child: reviewFile()),
            const SizedBox(width: MpSpace.s1),
          ],
          MpActionMenu(
            label: s.presentationActions, icon: MpIcons.more, alignRight: true,
            items: (close) => [
              if (!directReview) reviewFile(close),
              MpButton(tooltip: s.editSlidesTip, label: s.editSlidesAction, icon: MpIcons.pencil, kind: ButtonKind.ghost,
                expand: true, wrapLabel: true, autofocus: directReview, onPressed: () { close(); onLyrics(id); }),
              if (graphicScreens(c, setup).isNotEmpty)
                MpButton(tooltip: s.prepareGraphicTip, label: s.graphicPrepare, icon: MpIcons.layers, kind: ButtonKind.ghost,
                  expand: true, wrapLabel: true, onPressed: () {
                    close();
                    prepareGraphic();
                  }),
            ],
          ),
        ]) : null;
        // The menu, double-click and inspector enter the same editor on the
        // same occurrence. Only the mounted inspector can supply these actions.
        final target = (plan.id, itemLocation?.itemId, i, id, it.media.path);
        final tools = view._controls?.target == target ? view._controls! : _CardControls(target);
        view._controls = tools;
        tools.actions = {
          if (editable && doc != null && !scripture) _CardTask.content: () => onLyrics(id),
          if (missingSong) _CardTask.findSong: () => view._openDetail(_InspectorPage.song),
          if (modern && editable && !presetsFailed && firstScreen != null && order.isNotEmpty) _CardTask.layout: layout,
          if (modern && editable && !presetsFailed && !noLook)
            _CardTask.appearance: view._presetMenu.open,
          if (song != null) _CardTask.order: () => view._openDetail(_InspectorPage.order),
          if (hasOptions && editable) _CardTask.options: () => view._openDetail(_InspectorPage.options),
          if (canReview) _CardTask.review: reviewDeck,
          if (canSync) _CardTask.sync: () => tools.sync.currentState?._refresh(),
          if (canReview && graphicScreens(c, setup).isNotEmpty) _CardTask.graphic: prepareGraphic,
          if (canArrange) _CardTask.arrange: arrange,
          if (canInsert) _CardTask.video: insertVideo,
          if (canShare) _CardTask.remote: () => tools.remote.currentState?.open(),
          if (mediaCard && editable && itemLocation != null) ...{
            _CardTask.playback: () => tools.playback.currentState?.open(),
            _CardTask.replace: replaceFile,
          },
          if (location != null && editable && c.core.protocolMinor >= 22 && section?.media.advance == true)
            _CardTask.timing: () => tools.timing.currentState?.open(),
        };
        final nameTarget = canRename ? _NameDraft.card(view, card, row: false) : null;
        final materials = itemLocation == null || activeRundown == null || card == null ? null : _PlanMaterials(
          key: ValueKey((itemLocation.planId, itemLocation.itemId)),
          view: view, target: itemLocation, document: activeRundown, card: card,
          atReference: placement != null && (!placement.hasSlideIndex() || c.core.protocolMinor >= 19),
          fill: it.hasPlaceholder() && (placement == null || placement.hasSlideIndex() && c.core.protocolMinor < 19),
          canPlace: editable && !view.materials.reserved(activeRundown, card),
        );
        final optional = materials?.optional == true;
        final short = MediaQuery.sizeOf(context).height < 640 * t.textScale;
        // In a short song inspector the pinned Add content row already
        // names the segment. Keep the whole Song order target above it.
        final segmentInFooter = short && song != null && view.canChange && section?.id == view.selectedSegmentId;
        final sectionLabel = section == null || segmentInFooter ? null :
            speaker ? '${section.name} · ${s.slides(deckPageCount(order))}' : section.name;
        return SingleChildScrollView(
          key: ValueKey((plan.id, itemLocation?.itemId ?? i)),
          padding: EdgeInsets.fromLTRB(MpSpace.s3, short ? MpSpace.s1 : MpSpace.s3, MpSpace.s3, MpSpace.s3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // A name draft only affects the heading. Do not rebuild the
              // booth preview when editing a title or leaving its field.
              ValueListenableBuilder<_NameDraft?>(
                valueListenable: view._renaming,
                builder: (context, draft, _) => LayoutBuilder(builder: (context, bounds) {
                  final title = Row(children: [
                    if (doc != null && doc.presentation.hasDeck()) ...[
                      DeckFormatMark(deckFormat(doc.presentation.deck)), const SizedBox(width: MpSpace.s1),
                    ],
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      if (sectionLabel != null) ...[
                        MpTooltip(message: sectionLabel, onlyWhenClipped: true, child: Text(sectionLabel,
                          style: t.label.copyWith(color: t.c.text3), maxLines: 1, overflow: TextOverflow.ellipsis)),
                        const SizedBox(height: MpSpace.s0),
                      ],
                      if (nameTarget != null)
                        _InlineName(view: view, target: nameTarget)
                      else MpTooltip(message: itemLabel(it, lib.presentations), onlyWhenClipped: true,
                        child: Text(itemLabel(it, lib.presentations), style: t.subtitle, maxLines: 2, overflow: TextOverflow.ellipsis)),
                    ])),
                  ]);
                  final action = deckHeader ?? editContent;
                  if (action == null || nameTarget?.at(draft) == true) return title;
                  if (directReview && bounds.maxWidth < 336 * t.textScale) {
                    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      title, const SizedBox(height: MpSpace.s1), action,
                    ]);
                  }
                  return Row(children: [
                    Expanded(child: title), const SizedBox(width: MpSpace.s1),
                    if (deckHeader != null) ConstrainedBox(constraints: BoxConstraints(maxWidth: bounds.maxWidth * .52), child: action)
                    else action,
                  ]);
                }),
              ),
              if (canSync) ...[
                const SizedBox(height: MpSpace.s1),
                _CanvaUpdate(key: tools.sync, show: c, id: doc.presentation.id),
              ],
              if (locked) ...[
                const SizedBox(height: MpSpace.s1),
                Row(
                  children: [
                    MpIcon(MpIcons.lock, color: t.c.text2),
                    const SizedBox(width: MpSpace.s1),
                    Expanded(child: Text(s.fromTemplateTip, style: t.caption)),
                    MpButton(tooltip: s.editInTemplateTip, 
                      label: s.editInTemplate,
                      kind: ButtonKind.quiet,
                      onPressed: () {
                        view.show_(EditKind.template, id: lib.rundown(plan.id)!.templateId);
                        if (card != null) view.review(card.id);
                      },
                    ),
                  ],
                ),
              ],
              SizedBox(height: short ? MpSpace.s1 : MpSpace.s2),
              if (it.hasLaptop()) ...[
                LaptopConnect(show: c),
                const SizedBox(height: MpSpace.s3),
              ],
              if (!optional) ?materials,
              if (placement != null) field(
                s.planPlacementLabel,
                Text(anchor == null ? s.planPlacementMissing : s.planPlacementReference(
                  placement.position == PlanPosition.PLAN_POSITION_BEFORE ? s.planPlacementBefore : s.planPlacementAfter,
                  itemLabel(anchor, lib.presentations),
                  placement.hasSlideIndex() ? ' · ${s.planSlide(placement.slideIndex + 1)}' : '',
                ), style: t.body),
                anchor == null ? null : MpButton(icon: MpIcons.arrowRight, tooltip: s.openReferenceTip, kind: ButtonKind.quiet,
                  onPressed: () => plan.jump(Finding(FindingKind.planPlacementMissing, anchorIndex, slide: placement.hasSlideIndex() ? placement.slideIndex : null))),
              ),
              if (brokenFile != null)
                Semantics(liveRegion: true, child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  MpIcon(MpIcons.warn, color: t.c.warn),
                  const SizedBox(width: MpSpace.s1),
                  Expanded(child: Text(findingText(s, brokenFile), style: t.body.copyWith(color: t.c.warn))),
                ]))
              else if (modern && !noLook)
                preview(),
              if (mediaCard && (!modern || media_path.isVideo(it.media.path) ||
                  section?.media.advance == true || section?.media.musicTracks.isNotEmpty == true)) ...[
                MediaCard(
                  key: tools.playback,
                  core: c.core,
                  media: it.media, previewInInspector: !modern,
                  nextCard: following == null ? null : itemLabel(following, lib.presentations),
                  segment: section?.media,
                  returnFocus: view.mediaReturnFocus,
                  fixTrim: targetFinding?.kind == FindingKind.mediaRange ? () => plan.focusFinding.value = null : null,
                  screens: [?output, ...lib.contentScreens.where((o) => !o.stage && o.id != output?.id)],
                  save: !editable || itemLocation == null ? null : (original, value) => view.setPlayback(itemLocation, original, value, s),
                  replace: !editable || itemLocation == null || visualMedia ? null : replaceFile,
                ),
              ],
              if (!noLook && !mediaCard) ...[
                if (!modern) ...[
                  SizedBox(
                    height: t.height(24),
                    child: Row(
                      children: [
                        Expanded(child: Text(previewLabel, style: t.label.copyWith(color: t.c.text1), maxLines: 1, overflow: TextOverflow.ellipsis)),
                      ],
                    ),
                  ),
                  if (it.hasMedia() && c.core.protocolMinor >= 21)
                    AspectRatio(
                      aspectRatio: 16 / 9,
                      child: MediaPreview(core: c.core, path: it.media.path, fill: false,
                        label: '${s.background} · ${itemLabel(it, lib.presentations)}'),
                    )
                  else Semantics(
                  image: true,
                  label: checkedSlide == null ? s.firstSlideOn(itemLabel(it, lib.presentations)) : '${itemLabel(it, lib.presentations)} · $previewLabel',
                  child: Container(
                    decoration: BoxDecoration(border: Border.all(color: t.c.stroke)),
                    child: AspectRatio(
                      aspectRatio: 16 / 9,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          ColoredBox(color: t.c.bgMat),
                          if (row?.background ?? background.isNotEmpty) const BackgroundStandIn(),
                          if (!kIsWeb && background.isNotEmpty && (row?.background ?? true) && !media_path.isVideo(background))
                            Image.file(File(background), fit: BoxFit.cover, cacheWidth: 640, errorBuilder: (context, error, stack) => const BackgroundStandIn()),
                          if (it.hasMedia()) Center(child: MpIcon(isVideo(it) ? MpIcons.film : MpIcons.image, color: t.c.text3)),
                          if (look != null && row != null && slide != null)
                            CanvasFrame(size: audience, child: Stack(children: screenLayers(look, row, slide)))
                          else if (slide != null)
                            Center(child: Text(SlideRef(0, slide, Group()).text, textAlign: TextAlign.center, style: t.tile)),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: MpSpace.s2),
                ],
              ],
              if (canShare || canArrange || canInsert) ...[
                const SizedBox(height: MpSpace.s2),
                LayoutBuilder(builder: (context, bounds) {
                  final actions = [
                    if (canShare)
                      SpeakerRemote(key: tools.remote, show: c, id: doc.presentation.id),
                    if (canInsert)
                      MpButton(tooltip: s.arrangeVideosTip, key: const ValueKey('arrangeSequence'), label: s.deckVideo, icon: MpIcons.grid, iconGap: MpSpace.s0,
                        wrapLabel: true, kind: ButtonKind.quiet, expand: true, large: true, onPressed: insertVideo),
                    if (canArrange)
                      MpButton(tooltip: s.arrangeSlidesTip, label: s.slideOrder, icon: MpIcons.grip, wrapLabel: true, kind: ButtonKind.quiet,
                        expand: true, large: true,
                        onPressed: arrange),
                  ];
                  if (actions.length == 1) return actions.first;
                  if (bounds.maxWidth < 330 * t.textScale) {
                    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      actions.first, const SizedBox(height: MpSpace.s1), actions.last,
                    ]);
                  }
                  return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(flex: s.localeName == 'id' ? 13 : 10, child: actions.first),
                    const SizedBox(width: MpSpace.s1),
                    Expanded(flex: canInsert ? 13 : 10, child: actions.last),
                  ]);
                }),
                const SizedBox(height: MpSpace.s2),
              ],
              // On short screens keep the file preview and its controls in
              // reach before the speaker details.
              if (talk) ...[
                for (final (label, value, hint, save) in [
                  (s.graphicPerson, card.speaker, null, (String v) => _saveSpeaker(view, s, card.id, speaker: v)),
                  (s.speakerTopic, card.topic, s.speakerTopicHint, (String v) => _saveSpeaker(view, s, card.id, topic: v)),
                ])
                  // Label above, as [field] does when narrow: a sermon title needs the whole width.
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: MpSpace.s0),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Text(label, style: t.label),
                      const SizedBox(height: MpSpace.s0),
                      editable
                          ? CommitField(key: ValueKey((label, card.id)), value: value, name: label, hint: hint,
                              check: (v) => v.runes.length > 160 ? s.rdTitleLimit : null, onCommit: save)
                          : Text(value, style: t.body),
                    ]),
                  ),
                const SizedBox(height: MpSpace.s2),
              ],
              if (modern && editable && !noLook && presetsFailed)
                reloadPresets(),
              Builder(builder: (context) {
                final rows = [
                  if (modern && editable && !noLook && !presetsFailed) ...appearance(context),
                  if (song != null)
                      MpTooltip(message: s.orderForServiceTip, child: MpDisclosureRow(
                        label: s.orderForService, icon: MpIcons.list, focusNode: view._orderButton,
                        summary: songOrderSummary(s, doc!.presentation, it.presentation),
                        onPressed: () => view._openDetail(_InspectorPage.order),
                      )),
                    if (location != null && editable && c.core.protocolMinor >= 22 && section?.media.advance == true)
                      SlideTiming(
                        key: tools.timing, item: it.presentation, segment: section?.media,
                        save: (value) async {
                          await view._editItem(location, s, (current) {
                            if (!current.hasPresentation() || current.presentation != it.presentation ||
                                c.lib.value.rundown(location.planId)?.archived == true ||
                                current.level == ItemLevel.ITEM_LEVEL_TEMPLATE && c.lib.value.rundown(location.planId) != null) {
                              throw CoreError(ErrorCode.ERROR_CODE_STALE_REVISION, s.clipChanged);
                            }
                            if (value == null) {
                              current.presentation.clearTiming();
                            } else {
                              current.presentation.timing = value;
                            }
                          });
                          c.say(StatusNote(Note.editor, arg: s.clipSaved));
                        },
                      ),
                    if (hasOptions && editable)
                      MpDisclosureRow(label: s.inspectorOptions, icon: MpIcons.gear, focusNode: view._optionsButton,
                        onPressed: () => view._openDetail(_InspectorPage.options)),
                    if (optional) ?materials,
                ];
                return rows.isEmpty ? const SizedBox.shrink() : Padding(
                  padding: EdgeInsets.only(top: short ? 0 : MpSpace.s1, bottom: short ? 0 : MpSpace.s2),
                  child: settings(rows, tight: short));
              }),
            ],
          ),
        );
      },
    );
  }
}

class LibraryPage extends StatelessWidget {
  const LibraryPage({super.key, required this.view, required this.setup, required this.onEdit});
  final EditView view;
  final SetupController setup;
  final ValueChanged<String> onEdit;

  @override
  Widget build(BuildContext context) => _LibraryTab(view: view, setup: setup, onEdit: onEdit);
}

/// Live and Edit share search, media previews and the presentation browser.
Widget liveContentPicker(EditView view, {required bool songsOnly, required bool mediaOnly, String? after, required VoidCallback close,
    required Future<void> Function(PlaylistItem) insert}) =>
    _LibraryTab(view: view, songsOnly: songsOnly, mediaOnly: mediaOnly, after: after, liveClose: close, liveInsert: insert);

Widget _sourceChoices(MpTheme t, List<Widget> options) => SizedBox(width: 288 * t.textScale, child:
  Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    for (final (i, option) in options.indexed) ...[
      if (i > 0) const SizedBox(height: MpSpace.s1),
      option,
    ],
  ]));

/// The places to get content from: the same size and order for every kind, under the search.
Widget _sourceGrid(List<Widget> options) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
  for (var i = 0; i < options.length; i += i == 0 && options.length.isOdd ? 1 : 2) ...[
    if (i > 0) const SizedBox(height: MpSpace.s1),
    if (i == 0 && options.length.isOdd) options.first else Row(children: [
      Expanded(child: options[i]), const SizedBox(width: MpSpace.s1), Expanded(child: options[i + 1]),
    ]),
  ],
]);

/// Search or import content, then confirm adding it to the named segment.
class _LibraryTab extends StatefulWidget {
  const _LibraryTab({super.key, required this.view, this.setup, this.onEdit, this.songTarget,
    this.songsOnly = false, this.mediaOnly = false, this.after, this.liveClose, this.liveInsert});
  final bool songsOnly, mediaOnly;
  final String? after;
  final VoidCallback? liveClose;
  final Future<void> Function(PlaylistItem)? liveInsert;
  final EditView view;
  /// For the backgrounds, which the library keeps apart from the files.
  final SetupController? setup;
  final ValueChanged<String>? onEdit;
  final ItemLocation? songTarget;

  @override
  State<_LibraryTab> createState() => _LibraryTabState();
}

class _LibraryTabState extends State<_LibraryTab> {
  final _text = TextEditingController();
  final _deckArea = GlobalKey();
  final _deckDetail = GlobalKey();
  final _deckScroll = ScrollController();
  final _deckBack = FocusNode(debugLabel: 'back to presentations');
  final _deckScope = FocusScopeNode(debugLabel: 'presentation pages', traversalEdgeBehavior: TraversalEdgeBehavior.parentScope);
  String? _openDeck;
  late final _focus = FocusNode(debugLabel: 'library search', onKeyEvent: _browse);
  final _activeResult = GlobalKey();
  String? _picked;
  /// The song that went in last. The panel stays open for the next one and says so here.
  String? _addedName;
  bool _adding = false;
  /// The segment that keeps an unfinished search, or none when this panel does not add to a segment.
  ({String plan, String segment})? _resume;
  List<Rundown>? _openDestinations;
  String? _mediaShelf;
  bool get _media => _mediaShelf != null;
  bool get _backgrounds => _mediaShelf == 'backdrop';
  bool _importingMedia = false;
  String? _importProgress;
  // The Web shelf takes a dropped picture or video while the build offers somewhere to send it.
  ValueChanged<DeckFile?>? _mediaDrop;
  bool _dropOver = false;
  late final VoidCallback _stopDrop;
  String _collection = '';
  Future<List<MediaAsset>>? _assets;
  late final _posters = LibraryPosters(widget.view.show.core);
  final _galleryPreview = GlobalKey<LibraryPreviewButtonState>();
  late Map<String, PresentationSummary> _presentations;
  Timer? _refreshHits;

  /// Songs and liturgy go in one after another. The first row is no choice until the operator searches or picks.
  bool get _staysOpen => widget.onEdit == null && widget.songTarget == null && !_media && widget.view.plan.library.value != 'PPT';

  bool get _chooseSegment => _flatCategories && widget.onEdit == null && widget.songTarget == null &&
      widget.view.mediaTarget.value == null && widget.view.activePlan != null &&
      widget.view.targetSegment == null;

  void _backToDecks() {
    setState(() => _openDeck = null);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _openDeck == null && _focus.context != null) _focus.requestFocus();
    });
    _revealDeck(widget.view.plan.selectedHit.value);
  }

  void _selectDeck(int index, String id, {required bool inspect}) {
    widget.view.plan.selectHit(index);
    setState(() {
      _picked = id;
      _openDeck = inspect ? id : null;
    });
    if (inspect) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _openDeck != id || _deckBack.context == null) return;
        _deckBack.requestFocus();
        _deckBack.context?.findRenderObject()?.sendSemanticsEvent(const FocusSemanticEvent());
      });
    }
  }

  // Open the native chooser in the menu gesture. Cancel leaves the Library
  // untouched. Only a chosen file enters the existing per-segment upload.
  Future<void> _pickLibraryDeck(String planId, String segmentId) async {
    final view = widget.view;
    final transfer = view.deckTransfer;
    if (_adding || !transfer.available || transfer.busy) return;
    final file = await pickWebDeck();
    if (!mounted || file == null || view._disposed || view.kind.value != EditKind.library ||
        view.plan.library.value != 'PPT' || _media || transfer.busy) {
      return;
    }
    final s = S.of(context);
    final service = view.show.lib.value.rundown(planId);
    final segment = service?.segments.where((seg) => seg.id == segmentId).firstOrNull;
    if (segment == null || service!.archived || !transfer.available) {
      view.show.say(StatusNote(Note.refused, arg: transfer.available ? s.editPasteMissingSegment : s.webControlUnavailable));
      return;
    }
    view.show_(EditKind.rundown, id: planId);
    view._lastAdded = (plan: planId, segment: segmentId, category: 'PPT');
    view.addTo(segmentId);
    await transfer.upload((planId: planId, segmentId: segmentId, name: segment.name, kind: AddTextKind.song), file, s);
  }

  Future<void> _placeLibraryItem(Item item, String planId, String segmentId, String category,
      String name, String source) async {
    final view = widget.view;
    final plan = view.plan;
    final show = view.show;
    final s = S.of(context);
    final query = _text.text;
    final collection = _collection;
    final picked = _picked;
    bool same() => _media
        ? item.hasMedia() && !_backgrounds && _picked == picked && query == _text.text && collection == _collection
        : !item.hasMedia() && plan.resultsCurrent && (plan.library.value ?? category) == category &&
            (_picked ?? plan.hit?.id) == source;
    if (_adding || !show.liveControlsAvailable || !same()) return;
    if (show.lib.value.rundown(planId) == null) {
      show.say(StatusNote(Note.editor, arg: s.editPasteMissingSegment));
      return;
    }
    setState(() => _adding = true);
    try {
      if (show.core.protocolMinor >= 20) item.libraryCategory = item.hasMedia() ? 'Media' : category;
      await view._appendItems(planId, segmentId, [item], s);
      if (view._disposed) return;
      show.say(StatusNote(Note.planAdded, arg: name));
      if (!mounted || view.kind.value != EditKind.library || !same()) return;
      view.show_(EditKind.rundown, id: planId);
      // The contextual picker opens a Bible search or a text editor for
      // these two actions. It has no matching shelf to reopen.
      view._lastAdded = category == 'Ayat' || category == 'Teks rundown'
          ? null : (plan: planId, segment: segmentId, category: category);
      view.review(item.id);
    } on CoreError catch (e) {
      if (!view._disposed) {
        show.say(e.code == ErrorCode.ERROR_CODE_CORE_UNAVAILABLE
            ? const StatusNote(Note.notSent) : StatusNote(Note.editor, arg: e.message));
      }
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  KeyEventResult _browse(FocusNode _, KeyEvent event) {
    // The page gives its search the keys. With nothing typed there, Ctrl+Z is for the library.
    if (_text.text.isEmpty && widget.view.kind.value == EditKind.library && Keys.undo.accepts(event, HardwareKeyboard.instance)) {
      unawaited(widget.view.plan.undoEdit(restoreCard: false, library: true));
      return KeyEventResult.handled;
    }
    final step = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowUp => -1,
      LogicalKeyboardKey.arrowDown => 1,
      _ => 0,
    };
    final plan = widget.view.plan;
    if (step == 0 || event is KeyUpEvent || _chooseSegment || _media || !plan.resultsCurrent || plan.hit == null ||
        !_text.value.composing.isCollapsed || HardwareKeyboard.instance.isShiftPressed) {
      return KeyEventResult.ignored;
    }
    final picked = plan.hits.value!.hits.indexWhere((h) => h.id == _picked);
    // Without a search nothing is highlighted yet, so the first arrow takes the first row.
    final from = picked >= 0 ? picked : _staysOpen && plan.query.value.trim().isEmpty ? -1 : plan.selectedHit.value;
    plan.selectHit(from + step);
    setState(() { _picked = plan.hit!.id; _openDeck = null; });
    if (plan.library.value == 'PPT') {
      _revealDeck(plan.selectedHit.value);
      return KeyEventResult.handled;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final row = _activeResult.currentContext;
      if (row != null) {
        Scrollable.ensureVisible(row, alignmentPolicy: step < 0
            ? ScrollPositionAlignmentPolicy.keepVisibleAtStart : ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
      }
    });
    return KeyEventResult.handled;
  }

  @override
  void initState() {
    super.initState();
    _stopDrop = watchWebDeckDrop(
      (x, y) => _mediaDrop != null && !_importingMedia && dropInside(context, _deckArea, x, y),
      (over) { if (mounted && _dropOver != over) setState(() => _dropOver = over); },
      (file) { if (mounted && !_importingMedia) _mediaDrop?.call(file); },
    );
    final resume = widget.view._pickerBeforeDraft;
    widget.view._pickerBeforeDraft = null;
    final contextual = resume == null && widget.onEdit == null && widget.view.target.value != null;
    final target = contextual ? widget.view.targetSegment : null;
    final receives = target == null ? null : _receives(target);
    final media = widget.onEdit == null ? widget.view.mediaTarget.value : null;
    final last = widget.view._lastAdded;
    final openDeck = target != null && media == null && widget.view._addingDeck;
    if (openDeck) widget.view._addingDeck = false;
    if (widget.view.plan.id case final plan? when target != null && media == null && widget.liveClose == null) {
      _resume = (plan: plan, segment: target.id);
    }
    final left = openDeck ? null : widget.view._unfinished;
    final unfinished = left != null && (plan: left.plan, segment: left.segment) == _resume ? left : null;
    if (_resume != null || resume != null) widget.view._unfinished = null;
    final category = widget.songsOnly ? 'Song' : widget.mediaOnly ? 'media' : openDeck ? 'PPT' :
        unfinished != null ? unfinished.category : target != null && media == null && last?.plan == widget.view.plan.id && last?.segment == target.id
        ? last?.category : null;
    if (resume?.media ?? (media != null || category == 'media' || category == 'backdrop' ||
        category == null && receives == Receives.RECEIVES_ANNOUNCEMENTS)) {
      final backgrounds = resume?.backgrounds ?? (media != null ? media.replace == null : category == 'backdrop');
      _mediaShelf = backgrounds ? 'backdrop' : 'media';
    }
    if (widget.onEdit != null && resume == null) _mediaShelf = widget.view._libraryShelf;
    if (widget.songTarget case final song?) {
      _mediaShelf = null;
      _text.text = song.name;
      _text.selection = TextSelection(baseOffset: 0, extentOffset: _text.text.length);
    } else if (_media) {
      _text.text = resume?.query ?? unfinished?.query ?? '';
      _assets = _loadMedia();
    } else if (!contextual && (resume != null || widget.view.plan.library.value != 'PPT')) {
      _text.text = widget.view.plan.query.value;
    } else if (unfinished != null) {
      _text.text = unfinished.query;
    }
    if (unfinished != null) {
      _picked = unfinished.picked;
      // Typing starts a new search at once.
      _text.selection = TextSelection(baseOffset: 0, extentOffset: _text.text.length);
    }
    _text.addListener(() {
      if (_addedName != null && _text.text.isNotEmpty) setState(() => _addedName = null); // The next song is under way.
      if (_media) {
        setState(() {});
      } else if (_text.text != widget.view.plan.query.value) {
        _picked = null;
        _openDeck = null;
        widget.view.plan.setQuery(_text.text);
      }
    });
    widget.view.plan.importing.addListener(_importChanged);
    _presentations = widget.view.show.lib.value.presentations;
    widget.view.show.lib.addListener(_catalogChanged);
    widget.view.show.mediaVersion.addListener(_shelfChanged);
    widget.view._reopenLibrary.addListener(_refocus);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focus.requestFocus();
      if (_chooseSegment) return;
      if (widget.songTarget != null) {
        widget.view.plan.query.value = _text.text;
        widget.view.plan.setLibrary('Song');
      } else if (!_media && contextual) {
        widget.view.plan.query.value = _text.text;
        widget.view.plan.setLibrary(category ?? (receives == Receives.RECEIVES_DECKS ? 'PPT' : _flatCategories ? 'Song' : null));
        if (openDeck && !kIsWeb) widget.view.plan.openImport();
      } else if (!_media) {
        widget.view.plan.query.value = _text.text;
        if (_flatCategories && !['Song', 'Liturgi', 'PPT', if (widget.onEdit != null) ...['Ayat', 'Teks rundown']]
            .contains(widget.view.plan.library.value)) {
          widget.view.plan.setLibrary('Song');
        } else {
          widget.view.plan.search();
        }
      }
    });
  }

  // Reusing the same destination keeps the search and picks intact. A
  // second click can also pick up media imported from another workspace.
  void _refocus() {
    if (_importingMedia || _adding) return;
    // F12 may have restored Library already. Let the sidebar click finish before taking
    // focus back, keeping the search, selected result and preview intact.
    if (widget.onEdit != null) {
      if (_openDeck != null) return _backToDecks();
      if (_focus.context != null) MpTextField.refocus(_focus);
      return;
    }
    if (_openDeck != null) {
      _backToDecks();
    } else {
      _focus.requestFocus();
    }
    if (_chooseSegment) return;
    if (_media) {
      _refreshMedia();
    } else {
      widget.view.plan.search();
    }
  }

  void _refreshMedia() {
    final latest = _loadMedia();
    setState(() { _assets = latest; });
  }

  void _shelfChanged() {
    if (!_media || _mediaShelf == 'songArt') {
      _assets = null;
    } else if (!_importingMedia) {
      _refreshMedia();
    }
  }

  void _catalogChanged() {
    final latest = widget.view.show.lib.value.presentations;
    if (identical(latest, _presentations)) return; // rundown edits keep the same index
    _presentations = latest;
    _refreshHits?.cancel();
    if (_media || _chooseSegment) return;
    _refreshHits = Timer(const Duration(milliseconds: 200), () {
      final plan = widget.view.plan;
      if (!_media && !_chooseSegment && plan.importing.value == null) unawaited(plan.search());
    });
  }

  void _importChanged() {
    if (widget.view.plan.importing.value != null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focus.requestFocus();
      final plan = widget.view.plan;
      if (plan.library.value == 'PPT' && _picked != null && plan.resultsCurrent) {
        final index = plan.hits.value!.hits.indexWhere((hit) => hit.id == _picked);
        if (index >= 0) {
          plan.selectHit(index);
          _revealDeck(index);
        }
      }
    });
  }

  @override
  void dispose() {
    if (widget.onEdit != null) widget.view._libraryShelf = _mediaShelf;
    if (_resume case final at? when _text.text.trim().isNotEmpty) {
      widget.view._unfinished = (plan: at.plan, segment: at.segment, query: _text.text, picked: _picked,
        category: _mediaShelf ?? widget.view.plan.library.value ?? 'Song');
    }
    _stopDrop();
    widget.view.plan.importing.removeListener(_importChanged);
    _refreshHits?.cancel();
    widget.view.show.lib.removeListener(_catalogChanged);
    widget.view.show.mediaVersion.removeListener(_shelfChanged);
    widget.view._reopenLibrary.removeListener(_refocus);
    _deckScroll.dispose();
    _deckBack.dispose();
    _deckScope.dispose();
    _posters.dispose();
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Prefer the explicit target, then the selected card's segment, then the segment for this kind.
  (int, PasteLocation?, String?) _at(String library) {
    final v = widget.view;
    final items = v.plan.playlist?.items ?? const <PlaylistItem>[];
    final segs = segmentsOf(items, untitled: '');
    final r = v.activePlan;
    final ids = r == null ? const <String>[] : flat(r).ids;
    SegmentView? by(Receives k) => segs.where((g) => g.header != null && r!.segments.any((x) => x.id == ids[g.header!] && _receives(x) == k)).firstOrNull;
    final wants = _libraryDestination(library);
    final seg = v.target.value != null
        ? segs.where((g) => g.header != null && ids.elementAtOrNull(g.header!) == v.target.value).firstOrNull
        : segs.where((g) => g.items.contains(v.plan.selectedItem.value)).firstOrNull ??
            (wants != null && r != null ? by(wants) : null) ??
            (_flatCategories && r != null ? segs.lastOrNull : null);
    if (seg == null) return (items.length, null, null);
    final at = seg.items.isEmpty ? (seg.header ?? -1) + 1 : seg.items.last + 1;
    final target = seg.header != null && r != null ? (planId: r.id, segmentId: ids[seg.header!], name: seg.name, kind: AddTextKind.song) : null;
    return (at, target, seg.name);
  }

  Future<List<MediaAsset>> _loadMedia() async => (await widget.view.show.core.request(Request(listMedia: ListMedia()))).mediaShelf.assets;
  bool get _flatCategories => widget.view.show.core.protocolMinor >= 14;

  bool _inShelf(MediaAsset a) => !_flatCategories || (_backgrounds ? a.background : a.foreground || !a.background);

  void _openMedia(String shelf) => setState(() {
    if (_mediaShelf != shelf) {
      _picked = null;
      _collection = '';
    }
    _mediaShelf = shelf;
    if (shelf != 'songArt') _assets ??= _loadMedia();
  });


  Future<List<MediaAsset>> _saveCollection(List<String> paths, String name) async {
    final reply = await widget.view.show.core.request(Request(setMediaCollection: SetMediaCollection(
      paths: paths, collection: name,
    )));
    return reply.mediaShelf.assets;
  }

  Future<void> _setCollection(MediaAsset asset, String name) async {
    final assets = await _saveCollection([asset.path], name);
    if (!mounted) return;
    setState(() {
      _assets = Future.value(assets);
      if (!assets.any((a) => _inShelf(a) && a.collection == _collection)) _collection = '';
    });
  }

  Future<void> _uploadMedia(PasteLocation at, S s) async {
    final file = await pickWebDeck(media: true);
    if (file != null && mounted) await widget.view.deckTransfer.upload(at, file, s, media: true);
  }

  /// With [dropped], a file dropped on the Web shelf instead of one picked from a folder or a link.
  Future<void> _importToLibrary(S s, {bool drive = false, bool canva = false, DeckFile? dropped}) async {
    if (_importingMedia) return;
    final backgrounds = _backgrounds;
    final collection = _collection;
    final show = widget.view.show;
    final remote = drive || canva ? await pickRemoteMedia(context, show.core, 'media', background: backgrounds, canva: canva) : null;
    if (!mounted || (drive || canva) && remote == null) return;
    // The Web cannot open a folder of the booth. The file goes through the gateway, and the booth fetches it.
    final browser = remote == null ? widget.view.pickWebFile : null;
    final upload = browser == null ? null : dropped ?? await browser(media: true);
    if (!mounted || browser != null && upload == null) return;
    setState(() => _importingMedia = true);
    final problems = <String>[];
    final copies = <String>[];
    try {
      final paths = remote != null ? [remote] : upload != null ? [upload.name]
          : await pickMediaFiles(backgrounds ? s.libraryImportBackground : s.addMediaTitle);
      for (final (i, path) in paths.indexed) {
        if (mounted && upload == null) setState(() => _importProgress = '${i + 1}/${paths.length}');
        try {
          final imported = remote ?? (upload != null ? await _sendToLibrary(upload, backgrounds, s)
              : await show.importMedia(path, background: backgrounds));
          copies.add(imported);
        } on CoreError catch (e) {
          problems.add(e.message);
        }
      }
      List<MediaAsset>? collected;
      if (copies.isNotEmpty && collection.isNotEmpty && !kIsWeb && show.core.protocolMinor >= 17) {
        try {
          collected = await _saveCollection(copies, collection);
        } on CoreError {
          problems.add(s.libraryCollectionSaveError);
        }
      }
      if (mounted && copies.isNotEmpty) {
        setState(() {
          _mediaShelf = backgrounds ? 'backdrop' : 'media';
          _picked = copies.first;
          _collection = collected == null ? '' : collection;
          _assets = collected == null ? _loadMedia() : Future.value(collected);
        });
        _text.clear();
      }
      if (problems.isNotEmpty) show.say(StatusNote(Note.refused, arg: problems.first));
    } finally {
      if (mounted) setState(() { _importingMedia = false; _importProgress = null; });
    }
  }

  /// Sends [file] from the Web to the gateway, then has the booth fetch it into its library.
  Future<String> _sendToLibrary(DeckFile file, bool background, S s) async {
    void report(String text) {
      if (mounted) setState(() => _importProgress = text);
    }
    final problem = webUploadProblem(file, s, media: true);
    if (problem != null) throw CoreError(ErrorCode.ERROR_CODE_REJECTED, problem);
    report(s.deckSending(0));
    final staged = await file.stage((percent) => report(percent >= 100 ? s.deckScanning : s.deckSending(percent)));
    final upload = staged.upload;
    if (upload == null) {
      throw CoreError(ErrorCode.ERROR_CODE_REJECTED, switch (staged.status) {
        401 || 403 || 409 => s.webControlUnavailable,
        413 || 415 => s.driveMediaLimit,
        >= 400 && < 500 && != 404 && != 408 && != 429 => s.deckRejected,
        _ => s.deckUnavailable,
      });
    }
    report(s.deckArriving);
    try {
      return (await widget.view.show.core.request(Request(importMedia: ImportMedia(upload: upload, background: background)),
          timeout: const Duration(seconds: 310))).done.id;
    } on CoreError catch (e) {
      // The booth fetches it the way it fetches from Google Drive and reports problems in Drive's terms.
      throw CoreError(e.code, e.message == 'Drive: file' ? s.driveMediaLimit : s.deckUnavailable);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final plan = widget.view.plan;
    final manage = widget.onEdit != null;
    return Watch([plan.hits, plan.query, plan.library, plan.selectedHit, plan.resultQuery, plan.importing,
        if (manage) widget.view.show.core.link,
        if (!_media) widget.view.show.docsVersion,
        if (kIsWeb && (manage || _openDeck != null || _media)) widget.view.deckTransfer,
        plan.selectedItem, plan.playlistId, widget.view.target, widget.view.mediaTarget, widget.view.show.lib], (context) {
      final mediaTarget = manage ? null : widget.view.mediaTarget.value;
      final background = mediaTarget?.at;
      final replace = mediaTarget?.replace;
      final repairPath = mediaTarget?.repair?.$2.text;
      final place = background == null ? null : widget.view.show.lib.value.cardContext(background.planId, background.itemId);
      final contextLine = [
        if (place != null) '${place.segment.isEmpty ? s.segmentUntitled : place.segment} · ${place.position}',
        if (repairPath != null) mediaFileName(repairPath),
      ].join('  ·  ');
      final hits = plan.resultsCurrent ? plan.hits.value!.hits : const <LibraryHit>[];
      final results = widget.songTarget == null ? hits
          : hits.where((hit) => const {'Song', 'SING'}.contains(hit.library)).toList();
      final picked = results.where((h) => h.id == _picked).firstOrNull;
      final selected = picked ?? (_staysOpen && plan.query.value.trim().isEmpty ? null
          : results.elementAtOrNull(plan.selectedHit.value) ?? results.firstOrNull);
      final activeIndex = selected == null ? -1 : results.indexOf(selected);
      final (_, deckTarget, name) = _at(_media ? 'Media' : selected?.library ?? plan.library.value ?? 'Song');
      final (_, paste, _) = _at('Song');
      final liturgy = !_media && plan.library.value == 'Liturgi';
      final songTarget = widget.songTarget;
      final compactPicker = _flatCategories && !manage && songTarget == null;
      final category = _mediaShelf ?? plan.library.value ?? 'Song';
      final songArt = manage && widget.setup != null && plan.core.protocolMinor >= 84;
      final destination = widget.view.activePlan;
      final sendDeck = songTarget == null && kIsWeb && category == 'PPT' && !manage && deckTarget != null &&
          plan.core.protocolMinor >= 18 && widget.view.canChange;
      final inspecting = category == 'PPT' && selected != null && _openDeck == selected.id;
      // One header for every depth: the way back, what this is, and where it goes.
      Widget panel(Widget child) {
        if (manage || songTarget != null) return child;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (inspecting)
            _InspectorHeader(key: const ValueKey('deck'), label: selected.name, subject: s.slides(selected.slides),
              back: _backToDecks, backTip: s.deckBackListTip, focusNode: _deckBack)
          else if (background != null)
            _InspectorHeader(label: replace == null ? s.libraryMediaBackgrounds : s.clipReplace, subject: background.name,
              back: widget.view.closeMediaPicker)
          else if (widget.liveClose != null)
              PaneHead(widget.songsOnly ? s.liveAddSong : widget.mediaOnly ? s.livePrepareMedia : s.libraryAddContent, meta: name,
                trailing: MpButton(icon: MpIcons.x, tooltip: s.closeTip, large: true, kind: ButtonKind.ghost,
                  onPressed: _adding || _importingMedia ? null : widget.liveClose))
          else _InspectorHeader(label: widget.view._addingDeck ? s.deckUpload : s.libraryAddContent,
              destination: compactPicker && !_chooseSegment && paste != null ? name : null, back: widget.view._backToCard),
          Expanded(child: child),
        ]);
      }
      if (compactPicker && background == null && destination != null && (_chooseSegment || paste == null)) {
        return panel(_Destinations(view: widget.view, focus: _focus));
      }
      if (plan.importing.value != null && (!_flatCategories || category == 'PPT')) {
        return panel(CallbackShortcuts(
          bindings: {const SingleActivator(LogicalKeyboardKey.escape): plan.closeImport},
          child: Align(alignment: manage ? const Alignment(0, -.18) : Alignment.topCenter, child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 600 * t.textScale),
            child: Padding(
              padding: const EdgeInsets.all(MpSpace.s3),
              child: ImportPanel(plan: plan, posters: _posters, standalone: manage, maxHeight: MediaQuery.sizeOf(context).height,
                onImported: (name, library) {
                  _text.text = library == 'PPT' ? '' : name;
                  _openDeck = null;
                  _picked = plan.importing.value?.result?.presentationId;
                  if (plan.library.value != library) {
                    plan.setLibrary(library);
                  } else if (plan.resultsCurrent) {
                    plan.search();
                  }
                }),
            ),
          )),
        ));
      }
      void draft(AddTextKind kind) {
        if (widget.liveClose == null) widget.view.show.recovery?.set('compose', null);
        widget.view._pickerBeforeDraft = (media: _media, backgrounds: _backgrounds, query: _text.text);
        widget.view.paste.value = (
          planId: manage ? '' : paste!.planId, segmentId: manage ? '' : paste!.segmentId,
          name: manage ? '' : paste!.name, kind: kind,
        );
      }
      void changeCategory(String? key) {
        if (key == (_media ? category : plan.library.value)) return;
        if (manage || key == 'PPT' || category == 'PPT') {
          _openDeck = null;
          _picked = null;
          plan.selectedHit.value = 0;
          plan.query.value = '';
          _text.clear();
        }
        if (key == 'media' || key == 'backdrop' || key == 'songArt') {
          _openMedia(key!);
          if (key == 'songArt' || _focus.hasFocus) MpTextField.refocus(_focus);
        } else if (key == 'scripture' && paste != null) {
          widget.view.openBible?.call(paste);
        } else if (key == 'text' && paste != null) {
          draft(AddTextKind.text);
        } else {
          setState(() { _mediaShelf = null; _picked = null; });
          plan.setLibrary(key);
          plan.setQuery(_text.text);
          if (_focus.hasFocus) MpTextField.refocus(_focus);
        }
      }
      final addLabel = songTarget != null ? s.readyUseSong : name == null || name.isEmpty ? s.add : s.editAddToSegment(name);
      void added(String item) {
        if (!mounted || widget.view.activePlan?.id != destination?.id || widget.view.selectingCards) return;
        final segment = widget.view.selectedSegmentId;
        if (destination != null && segment != null) {
          widget.view._lastAdded = (plan: destination.id, segment: segment, category: category);
        }
        if (!_staysOpen) _resume = null;
        if (_staysOpen) {
          setState(() { _addedName = item; _picked = null; });
          plan.selectedHit.value = 0;
          _text.clear();
          _focus.requestFocus();
          return;
        }
        // insert selected the new card. Return to its inspector so a second click cannot add it again.
        widget.view.library.value = false;
        widget.view.target.value = null;
        plan.show.say(StatusNote(Note.planAdded, arg: item));
      }
      Future<void> insert(PlaylistItem item, int index) =>
          widget.liveInsert?.call(item) ?? plan.insert(item, at: index);
      Future<void> add(LibraryHit chosen) async {
        if (_adding || !plan.resultsCurrent) return;
        if (widget.onEdit case final open?) return open(chosen.id);
        if (!widget.view.canChange) return;
        if (songTarget != null) {
          setState(() => _adding = true);
          try {
            await widget.view._fillSong(songTarget, chosen, s);
          } on CoreError catch (e) {
            plan.show.say(StatusNote(Note.refused, arg: e.message));
          } finally {
            if (mounted) setState(() => _adding = false);
          }
          return;
        }
        final (insertAt, target, _) = _at(chosen.library);
        if (compactPicker && widget.view.activePlan != null && target == null) return;
        setState(() => _adding = true);
        try {
          await insert(PlaylistItem(presentation: PresentationItem(name: chosen.name, presentationId: chosen.id)), insertAt);
          added(chosen.name);
        } on CoreError {
          // PlanController reports why the rundown edit failed.
        } finally {
          if (mounted) setState(() => _adding = false);
        }
      }
      // Keep search and results together in traversal order. Otherwise replacing the list with
      // "Searching…" moves the toolbar past the sidebar and detaches the focused Web input.
      return panel(Semantics(container: true, explicitChildNodes: true, child: LayoutBuilder(builder: (context, viewport) {
        final short = viewport.maxHeight < 285 * t.textScale;
        final inset = songTarget != null ? 0.0 : short ? MpSpace.s1 : MpSpace.s3;
        final splitDeck = manage && viewport.maxWidth - 2 * inset >= 590 * t.textScale;
        final toolbar = !inspecting || splitDeck || sendDeck && widget.view.deckTransfer.busy;
        final canva = category == 'PPT' && songTarget == null && plan.core.protocolMinor >= 52 && widget.view.canChange;
        final inlineCreate = manage && _flatCategories && viewport.maxWidth - 2 * inset >= (canva ? 556 : 394) * t.textScale;
        final emptyShelf = results.isEmpty && plan.resultsCurrent && plan.query.value.trim().isEmpty && !plan.searchFailed;
        final webDeck = manage && kIsWeb && category == 'PPT' && plan.core.protocolMinor >= 18
            ? _destinationMenu(
                key: const ValueKey('libraryDeckUpload'), category: 'PPT', label: s.deckUpload, icon: MpIcons.upload,
                primary: emptyShelf, expanded: !emptyShelf && !inlineCreate,
                enabled: widget.view.deckTransfer.available && !widget.view.deckTransfer.busy,
                choose: _pickLibraryDeck,
              )
            : null;
        // Place the first action with the empty state. Once there is content,
        // leave the results in focus and put creation back beside the search.
        final first = emptyShelf && category != 'songArt' && _flatCategories && songTarget == null && !compactPicker;
        final createKind = first ? ButtonKind.primary : inlineCreate ? ButtonKind.standard : ButtonKind.quiet;
        final create = songTarget != null ? null : switch (category) {
          'Song' when manage || paste != null => MpButton(tooltip: s.createSongTip, 
            label: s.editNewSong, icon: MpIcons.plus, kind: createKind, large: widget.liveClose != null, expand: compactPicker,
            onPressed: () => draft(AddTextKind.song)),
          'songArt' when manage && canMakeBackgrounds(widget.setup!) => MpButton(tooltip: s.bgMakeTip,
            label: s.bgMake, icon: MpIcons.plus, kind: createKind, onPressed: () => widget.view.backgroundPlace.make?.call()),
          'Liturgi' when widget.liveClose == null && (manage || paste != null) => MpButton(tooltip: s.createLiturgyTip, 
            label: s.liturgyNew, icon: MpIcons.plus, kind: createKind, expand: compactPicker, onPressed: () => draft(AddTextKind.liturgy)),
          'PPT' when webDeck != null => webDeck,
          'PPT' when !kIsWeb && _flatCategories => MpButton(tooltip: s.importDeckTip, label: s.importDeck, icon: MpIcons.arrowDown,
            wrapLabel: true, expand: compactPicker || first && canva && plan.core.protocolMinor >= 60,
            large: first && canva && plan.core.protocolMinor >= 60, kind: createKind, onPressed: plan.openImport),
          _ => null,
        };
        // A church moves its songs once, so a library with songs has no button for it (owner, 24 Dec 2026).
        final fromPrograms = first && manage && category == 'Song' && widget.setup?.canImport == true && widget.view.canChange
            ? MpButton(tooltip: s.songImportTip, label: s.songImport, icon: MpIcons.arrowDown, kind: ButtonKind.quiet,
                onPressed: () => openSongImport(context, widget.setup!))
            : null;
        final pasteList = widget.liveClose == null && !manage && songTarget == null && paste != null && category == 'Song'
            ? MpButton(tooltip: s.pasteSongListTip, label: s.setlistPaste, icon: MpIcons.list, kind: ButtonKind.quiet, expand: true,
                onPressed: () => draft(AddTextKind.setlist))
            : null;
        final startHere = first && create != null;
        final deckChoices = startHere && canva && plan.core.protocolMinor >= 60;
        final files = _media && category != 'songArt';
        final mediaChoices = files && plan.core.protocolMinor >= 60 && widget.view.canChange;
        // Missing files remain visible in Library management. A picker
        // should only offer alternatives the operator can actually use.
        bool usable(MediaAsset a) => manage || (!a.missing && a.path != repairPath && a.path != replace?.path);
        // An empty shelf offers its import sources, also when adding to a segment, instead of "No media found".
        bool firstMedia(Iterable<MediaAsset> items) => mediaChoices && !_backgrounds && !compactPicker &&
            _text.text.trim().isEmpty && !items.any((a) => usable(a) && _inShelf(a));
        final fromDrive = canva && plan.core.protocolMinor >= 60 ? MpButton(
          label: startHere ? s.driveImport : compactPicker ? 'Google Drive' : null, leading: const DeckFormatMark('Google Drive'),
          wrapLabel: true, expand: deckChoices || compactPicker, kind: ButtonKind.quiet, large: deckChoices || widget.liveClose != null,
          tooltip: s.driveDeckTip, semanticLabel: s.driveImport, onPressed: widget.view.deckTransfer.busy ? null : plan.openDrive,
        ) : null;
        final fromImages = canva && manage && widget.liveClose == null ? MpButton(
          label: first ? s.imageSlides : null, icon: MpIcons.image, tooltip: s.imageSlidesTip,
          expand: deckChoices, large: deckChoices, wrapLabel: true,
          kind: ButtonKind.quiet, onPressed: () => _arrangeSlides(context, plan.show, null, plan: plan),
        ) : null;
        final fromCanva = canva ? ValueListenableBuilder<ImportRun?>(
          valueListenable: plan.backgroundCanva,
          builder: (context, run, _) {
            final p = run?.progress;
            final label = run == null ? (startHere ? s.canvaImport : 'Canva')
                : run.error != null ? s.canvaFailed : run.result != null ? s.canvaComplete
                : p != null && p.total > 0 ? 'Canva  ${p.completed}/${p.total}' : 'Canva';
            return MpButton(
              label: label, wrapLabel: true, expand: deckChoices || compactPicker,
              leading: run == null ? const DeckFormatMark('Canva') : null,
              icon: run == null ? null : run.running ? MpIcons.clock : run.error != null ? MpIcons.warn : MpIcons.check,
              large: deckChoices || widget.liveClose != null, tooltip: run == null ? s.canvaImportTip : s.canvaRunTip, kind: ButtonKind.quiet,
              onPressed: widget.view.deckTransfer.busy ? null : plan.openCanva,
            );
          },
        ) : null;
        // Not a library item: a speaker's laptop card goes straight into the segment (protocol 1.75).
        final fromLaptop = category == 'PPT' && !manage && songTarget == null && background == null &&
            plan.core.protocolMinor >= 75 && widget.view.canChange ? MpButton(
          key: const ValueKey('addLaptop'), label: s.laptopCard, icon: MpIcons.laptop,
          tooltip: s.laptopCardTip, wrapLabel: true, expand: true,
          large: deckChoices || widget.liveClose != null, kind: ButtonKind.quiet, busy: _adding,
          onPressed: _adding ? null : () async {
            final (at, target, _) = _at('PPT');
            if (compactPicker && widget.view.activePlan != null && target == null) return;
            setState(() => _adding = true);
            try {
              await insert(PlaylistItem(laptop: s.laptopCard), at);
              added(s.laptopCard);
            } on CoreError {
              // PlanController reports why the rundown edit failed.
            } finally {
              if (mounted) setState(() => _adding = false);
            }
          },
        ) : null;
        // The Web cannot open a folder of the booth. It sends the file to a new Media card in the target segment.
        final mediaUpload = kIsWeb && !manage && !_backgrounds && background == null && songTarget == null ? deckTarget : null;
        // A background goes to the library through the gateway (protocol 1.75), as Import background does at the booth.
        final webLibrary = widget.view.pickWebFile != null && _backgrounds && plan.core.protocolMinor >= 75;
        final tx = widget.view.deckTransfer;
        // A picture or video dropped anywhere on the shelf takes the same path as the shelf's upload button.
        final ValueChanged<DeckFile?>? mediaDrop = !mediaChoices || !tx.available ? null
            : mediaUpload != null ? (file) { if (!tx.busy) unawaited(tx.upload(mediaUpload, file, s, media: true)); }
            : webLibrary ? (file) => file == null ? widget.view.show.say(StatusNote(Note.refused, arg: s.driveMediaLimit))
                : unawaited(_importToLibrary(s, dropped: file)) : null;
        _mediaDrop = mediaDrop;
        List<Widget> imports({bool full = false, bool compact = false, bool named = false}) {
          final wide = full || compactPicker;
          final local = _backgrounds ? s.libraryImportBackground : s.libraryImportFile;
          final drop = mediaDrop == null ? '' : '\n${s.mediaDrop}';
          return [
            if (widget.view.pickWebFile == null) MpButton(label: compact ? _importProgress : _importProgress == null ? local : '$local · $_importProgress',
              tooltip: _backgrounds ? s.importBackgroundTip : s.importFileTip, icon: MpIcons.arrowDown, expand: wide, large: full || widget.liveClose != null,
              wrapLabel: wide, busy: _importingMedia, kind: full ? ButtonKind.primary : compactPicker ? ButtonKind.quiet : ButtonKind.standard,
              onPressed: _importingMedia ? null : () => _importToLibrary(s)),
            if (mediaUpload != null) MpButton(label: compact ? tx.progress : tx.progress ?? local,
              tooltip: tx.available ? '${s.uploadMediaCardTip}$drop' : s.webControlUnavailable, icon: MpIcons.upload, expand: wide,
              large: full || widget.liveClose != null, wrapLabel: wide, busy: tx.busy, selected: _dropOver,
              kind: full || _dropOver ? ButtonKind.primary : compactPicker ? ButtonKind.quiet : ButtonKind.standard,
              onPressed: tx.busy || !tx.available ? null : () => _uploadMedia(mediaUpload, s)),
            if (webLibrary) MpButton(label: compact ? _importProgress : _importProgress ?? local,
              tooltip: tx.available ? '${s.uploadBackgroundTip}$drop' : s.webControlUnavailable, icon: MpIcons.upload, expand: wide,
              large: full || widget.liveClose != null, wrapLabel: wide, busy: _importingMedia, selected: _dropOver,
              kind: full || _dropOver ? ButtonKind.primary : compactPicker ? ButtonKind.quiet : ButtonKind.standard,
              onPressed: _importingMedia || !tx.available ? null : () => _importToLibrary(s)),
            if (!_backgrounds) MpButton(label: full ? s.canvaImport : named ? 'Canva' : null,
              leading: const DeckFormatMark('Canva'), tooltip: s.canvaMediaTip, kind: ButtonKind.quiet,
              expand: wide, large: full || widget.liveClose != null, wrapLabel: wide,
              onPressed: _importingMedia ? null : () => _importToLibrary(s, canva: true)),
            MpButton(label: full ? s.driveImport : named ? 'Google Drive' : null,
              leading: const DeckFormatMark('Google Drive'), tooltip: s.driveMediaTip, kind: ButtonKind.quiet,
              expand: wide, large: full || widget.liveClose != null, wrapLabel: wide,
              onPressed: _importingMedia ? null : () => _importToLibrary(s, drive: true)),
          ];
        }
        final maxToolbar = (viewport.maxHeight - 2 * inset - t.twoLines(120)).clamp(0.0, viewport.maxHeight);
        final upload = sendDeck ? _DeckUpload(
          area: _deckArea, transfer: widget.view.deckTransfer, destination: deckTarget,
          primary: emptyShelf && !compactPicker, others: compactPicker ? [?fromCanva, ?fromDrive, ?fromLaptop] : const [],
        ) : null;
        final sources = !compactPicker || upload != null ? const <Widget>[]
            : _media ? mediaChoices ? imports(named: true) : const <Widget>[]
            : [?create, ?pasteList, ?fromCanva, ?fromDrive, ?fromLaptop];
        return Container(
          key: sendDeck || mediaDrop != null ? _deckArea : null,
          color: sendDeck || mediaDrop != null ? const Color(0x00000000) : null,
          padding: EdgeInsets.all(inset),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Visibility(visible: toolbar, maintainState: true, child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxToolbar),
              child: SingleChildScrollView(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (background != null && contextLine.isNotEmpty)
                    Padding(padding: const EdgeInsets.only(bottom: MpSpace.s1), child: MpTooltip(message: contextLine, onlyWhenClipped: true,
                      child: Text(contextLine, style: t.caption, maxLines: 2, overflow: TextOverflow.ellipsis))),
                  if (compactPicker && !widget.songsOnly && !widget.mediaOnly) ...[
                    ChoiceMenu<String>(
                      label: s.rdChooseKind, selected: category, onSelect: changeCategory,
                      iconFor: (type) => switch (type) {
                        'Song' => MpIcons.song, 'PPT' => MpIcons.doc, 'Liturgi' => MpIcons.list,
                        'backdrop' => MpIcons.image, 'scripture' => MpIcons.book, 'text' => MpIcons.text,
                        _ => MpIcons.film,
                      },
                      values: [
                        if (background == null) ...[
                          ('Song', s.librarySongs),
                          if (paste != null && widget.view.openBible != null) ('scripture', '${s.libraryReadings}…'), // The … says that the choice opens its own window.
                          ('Liturgi', s.libraryLiturgy),
                          if (paste != null && widget.view.show.lib.value.rundown(paste.planId) != null) ('text', '${s.rundownText}…'),
                          ('PPT', s.libraryDecks),
                        ],
                        ('media', s.libraryMediaStandalone), ('backdrop', s.libraryMediaBackgrounds),
                      ],
                    ),
                    const SizedBox(height: MpSpace.s1),
                  ],
                  LayoutBuilder(builder: (context, box) {
                    final search = MpTextField(controller: _text, focusNode: _focus, name: category == 'songArt' ? s.bgFindName : s.inspectorLibrary,
                      large: widget.liveClose != null,
                      hint: category == 'PPT' ? s.libraryDeckFilter :
                          category == 'songArt' ? s.bgFind : category == 'Song' && _flatCategories ? s.planSearchHint : s.libraryHint,
                      onEscape: _openDeck != null ? _backToDecks :
                          background != null ? widget.view.closeMediaPicker : manage ? null : widget.liveClose ?? widget.view._backToCard, onSubmitted: (_) {
                      // Enter opens a deck to check its slides, except after a search in Add content.
                      if (category == 'PPT' && selected != null && (manage || _text.text.trim().isEmpty)) {
                        _selectDeck(activeIndex, selected.id, inspect: !splitDeck);
                        return;
                      }
                      if (_media || background != null || !plan.resultsCurrent || selected == null) {
                        _focus.requestFocus();
                        return;
                      }
                      // Enter does what the primary button does with the highlighted row,
                      // as in Ctrl+K. An empty search has no intent yet, unless a row was chosen.
                      if (manage || picked != null || _text.text.trim().isNotEmpty) {
                        add(selected);
                      } else {
                        _focus.requestFocus();
                      }
                    });
                    final label = _backgrounds ? s.libraryImportBackground : s.libraryImportFile;
                    return Row(children: [
                      if (manage && box.maxWidth >= 560 * t.textScale) ...[
                        Semantics(header: true, child: Text(s.inspectorLibrary, style: t.subtitle)),
                        const SizedBox(width: MpSpace.s3),
                      ],
                      Expanded(child: Align(alignment: Alignment.centerLeft, child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: 560 * t.textScale),
                        child: Row(children: [
                          Expanded(child: search),
                          if (_text.text.isNotEmpty)
                            MpTextField.clearButton(_text, _focus, tooltip: s.clearSearchTip),
                        ]),
                      ))),
                      if (!startHere && !compactPicker && fromCanva != null) ...[
                        const SizedBox(width: MpSpace.s1), fromCanva,
                        if (fromDrive != null) ...[const SizedBox(width: MpSpace.s1), fromDrive],
                        if (fromImages != null) ...[const SizedBox(width: MpSpace.s1), fromImages],
                      ],
                      if (inlineCreate && !startHere && create != null) ...[const SizedBox(width: MpSpace.s2), create],
                      if (mediaChoices && !compactPicker)
                        FutureBuilder<List<MediaAsset>>(future: _assets, builder: (_, data) =>
                          data.hasData && firstMedia(data.data!) ? const SizedBox.shrink() : Row(mainAxisSize: MainAxisSize.min, children: [
                            for (final button in imports(compact: box.maxWidth < 420 * t.textScale, named: box.maxWidth >= 680 * t.textScale))
                              ...[const SizedBox(width: MpSpace.s1), button],
                          ])),
                      if (files && !kIsWeb && !mediaChoices) ...[
                        const SizedBox(width: MpSpace.s1),
                        MpButton(label: compactPicker && box.maxWidth < (plan.core.protocolMinor >= 60 ? 408 : 302) * t.textScale ? _importProgress
                            : _importProgress == null ? label : '$label · $_importProgress',
                          tooltip: label, icon: MpIcons.arrowDown, busy: _importingMedia, onPressed: _importingMedia ? null : () => _importToLibrary(s)),
                      ],
                    ]);
                  }),
                  const SizedBox(height: MpSpace.s1),
                  if (!compactPicker && !widget.mediaOnly && background == null && songTarget == null)
                    LayoutBuilder(builder: (context, box) {
                      // New references still open the Bible search in Add content.
                      // Saved passages and text cards can also be reused from the Library.
                      bool saved(String key) => manage && (plan.library.value == key ||
                          _presentations.values.any((p) => p.library == key));
                      final tabs = <(String?, String, MpIcons?)>[
                        if (!_flatCategories) (null, s.libraryAll, null),
                        ('Song', s.librarySongs, MpIcons.song),
                        if (_flatCategories) ('Liturgi', s.libraryLiturgy, MpIcons.chat),
                        if (!_flatCategories || saved('Ayat')) ('Ayat', s.libraryReadings, MpIcons.book),
                        if (_flatCategories && saved('Teks rundown')) ('Teks rundown', s.rundownText, MpIcons.text),
                        ('PPT', s.libraryDecks, MpIcons.doc),
                        if (!_flatCategories) ('media', s.libraryMedia, MpIcons.image)
                        else ...[
                          (songArt ? 'songArt' : 'backdrop', s.libraryMediaBackgrounds, MpIcons.image),
                          ('media', s.libraryMediaStandalone, MpIcons.film),
                        ],
                      ];
                      final extra = tabs.length > 5 ? tabs.length - 5 : 0;
                      final icons = !manage || box.maxWidth >= (740 + 108 * extra) * t.textScale;
                      if (manage && box.maxWidth < (525 + 80 * extra) * t.textScale) {
                        return ChoiceMenu<String?>(label: s.inspectorLibrary,
                          selected: songArt && _backgrounds ? 'songArt' : _media ? category : plan.library.value,
                          values: [for (final tab in tabs) (tab.$1, tab.$2)], onSelect: changeCategory);
                      }
                      return Wrap(spacing: MpSpace.s0, runSpacing: MpSpace.s1, children: [
                        for (final (key, label, icon) in tabs)
                          MpButton(tooltip: switch (key) { null => s.tabAllTip, 'Song' => s.tabSongsTip, 'Liturgi' => s.tabLiturgyTip, 'Ayat' => s.tabScriptureTip, 'Teks rundown' => s.tabTextTip, 'PPT' => s.tabPresentationsTip, 'songArt' || 'backdrop' => s.tabBackgroundsTip, _ => _flatCategories ? s.tabPostersTip : s.tabMediaTip }, label: label, icon: icons && (_flatCategories || key == 'media') ? icon : null,
                            kind: manage ? ButtonKind.ghost : ButtonKind.quiet,
                            selected: _media ? category == key || songArt && _backgrounds && key == 'songArt' ||
                                !_flatCategories && key == 'media' : plan.library.value == key,
                            onPressed: () => changeCategory(key)),
                      ]);
                    }),
                  if (songArt && (_backgrounds || category == 'songArt'))
                    Padding(padding: const EdgeInsets.only(top: MpSpace.s1), child: Wrap(spacing: MpSpace.s0, children: [
                      for (final (key, label, tip) in [
                        ('songArt', s.librarySongArt, s.tabSongArtTip), ('backdrop', s.libraryBackgroundFiles, s.tabBackgroundFilesTip),
                      ])
                        MpButton(label: label, tooltip: tip, kind: ButtonKind.quiet, selected: category == key,
                          onPressed: () => changeCategory(key)),
                    ])),
                  if (upload != null) ...[
                    if (!upload.primary) upload,
                  ] else if (songTarget != null) ...[
                    Text(s.inspectorDestination(name == null || name.isEmpty ? songTarget.name : '$name · ${songTarget.name}'),
                      style: t.label, maxLines: 2, overflow: TextOverflow.ellipsis),
                  ],
                  if (sources.isNotEmpty) _sourceGrid(sources)
                  else if (songTarget == null && !inlineCreate && !startHere && !_media && !compactPicker &&
                      (create != null || fromLaptop != null || !_flatCategories && !kIsWeb)) ...[
                    const SizedBox(height: MpSpace.s1), Wrap(
                    spacing: MpSpace.s1,
                    runSpacing: MpSpace.s1,
                    children: [
                      ?create,
                      ?pasteList,
                      ?fromLaptop,
                      if (!kIsWeb && !_flatCategories) MpButton(icon: MpIcons.plus, kind: ButtonKind.quiet, tooltip: s.addMediaTip, onPressed: () => _importToLibrary(s)),
                      if (!kIsWeb && background == null && !_flatCategories)
                        MpButton(tooltip: s.importDeckTip, label: s.importDeck, icon: MpIcons.doc, wrapLabel: true,
                          kind: category == 'PPT' && results.isEmpty && _text.text.isEmpty ? ButtonKind.primary : ButtonKind.quiet,
                          onPressed: plan.openImport),
                    ],
                  )],
                ]),
              ),
            )),
            if (toolbar) const SizedBox(height: MpSpace.s1),
            if (category == 'songArt')
              Expanded(child: BackgroundBrowser(setup: widget.setup!, find: _text.text,
                onFind: (v) => setState(() => _text.text = v), place: widget.view.backgroundPlace, songs: widget.view.songsForBackground(s, widget.setup!)))
            else if (_media)
              Expanded(child: FutureBuilder<List<MediaAsset>>(
                future: _assets,
                builder: (context, snapshot) {
                  if (snapshot.hasError) return _retry(context, () => _refreshMedia());
                  if (!snapshot.hasData) return Center(child: Text(s.libraryLoading, style: t.caption));
                  final choices = snapshot.data!.where(usable);
                  final shelf = choices.where(_inShelf).toList();
                  final otherShelf = background != null && shelf.isEmpty && choices.isNotEmpty;
                  final collections = (shelf.map((a) => a.collection).where((name) => name.isNotEmpty).toSet().toList()
                    ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase())));
                  final collection = collections.contains(_collection) ? _collection : '';
                  final query = _text.text.trim().toLowerCase();
                  final details = mediaDisambiguation(shelf);
                  final matches = shelf.where((a) => matchesMedia(a, query, details[a.path])).toList();
                  final assets = collection.isEmpty ? matches : matches.where((a) => a.collection == collection).toList();
                  final elsewhere = assets.isEmpty && matches.isNotEmpty;
                  final asset = assets.where((a) => a.path == _picked).firstOrNull ?? (manage ? assets.firstOrNull : null);
                  final (mediaAt, _, mediaSeg) = _at('Media');
                  final addMedia = widget.after != null ? s.liveMediaAddAfter(widget.after!) :
                      mediaSeg == null || mediaSeg.isEmpty ? s.add : s.editAddToSegment(mediaSeg);
                  final retry = asset == null ? null : Wrap(
                    spacing: MpSpace.s1, runSpacing: MpSpace.s0,
                    alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Semantics(liveRegion: true, child: Text(s.clipLoadError, style: t.caption)),
                      MpButton(tooltip: s.retryPreviewTip, label: s.clipRetry, icon: MpIcons.reset, large: true, onPressed: () => _posters.retry(asset.path)),
                    ],
                  );
                  final imageHeight = short ? 60.0 : t.height(compactPicker ? 84 : 108);
                  final grid = GridView.builder(
                    key: ValueKey((category, collection, query)),
                    scrollCacheExtent: const ScrollCacheExtent.pixels(0),
                    padding: const EdgeInsets.all(MpSpace.s1),
                    gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 244 * t.textScale,
                      mainAxisExtent: imageHeight + t.twoLines(48) +
                          (MpFont.lhBody + (_backgrounds ? MpFont.lhCaption : 0)) * t.textScale,
                      crossAxisSpacing: MpSpace.s2,
                      mainAxisSpacing: MpSpace.s2,
                    ),
                    itemCount: assets.length,
                    itemBuilder: (context, i) {
                      final media = assets[i];
                      void select({bool watch = false}) {
                        setState(() => _picked = media.path);
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (!mounted || _picked != media.path) return;
                          if (context.mounted) {
                            Scrollable.ensureVisible(context, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
                          }
                          final button = _galleryPreview.currentState;
                          if (watch && button != null && button.widget.asset.path == media.path) button.open();
                        });
                      }
                      return WithLibraryPoster(
                        key: ValueKey(media.path), cache: _posters, media: media,
                        builder: (context, poster) => ObjectMenu(actions: [
                          if (poster != null && plan.core.protocolMinor >= 14)
                            ObjectAction(s.edPreview, MpIcons.eye, () => select(watch: true)),
                          if (_posters.unavailable(media.path)) ObjectAction(s.clipRetry, MpIcons.reset, () => _posters.retry(media.path)),
                        ], child: MpCard(
                          picture: _libraryPicture(media, poster, t),
                          pictureHeight: imageHeight,
                          title: media.name,
                          subtitle: [
                            ?details[media.path],
                            _posters.unavailable(media.path) ? s.clipUnavailable : _mediaSummary(s, media, poster, background: _backgrounds),
                          ].join(' · '),
                          twoLines: true,
                          selected: asset?.path == media.path,
                          onPressed: select,
                        )),
                      );
                    },
                  );
                  final gallery = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (collections.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.all(MpSpace.s1),
                        child: Align(alignment: Alignment.centerLeft, child: ChoiceMenu<String>(
                          label: s.libraryCollections,
                          selected: collection,
                          width: 208 * t.textScale,
                          values: [('', s.libraryAllCollections), for (final name in collections) (name, name)],
                          onSelect: (name) => setState(() { _collection = name; _picked = null; }),
                        )),
                      ),
                    Expanded(child: firstMedia(choices) ? Center(child: SingleChildScrollView(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Semantics(liveRegion: true, child: Text(s.mediaShelfEmpty, style: t.subtitle, textAlign: TextAlign.center)),
                        const SizedBox(height: MpSpace.s3),
                        _sourceChoices(t, imports(full: true)),
                        if (mediaDrop != null) ...[
                          const SizedBox(height: MpSpace.s2),
                          Text(s.mediaDrop, style: t.caption, textAlign: TextAlign.center),
                        ],
                      ]),
                    )) : assets.isNotEmpty ? grid : Center(child: SingleChildScrollView(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Semantics(liveRegion: true, child: Text(
                          elsewhere ? s.libraryInCollection(collection) : query.isNotEmpty ? s.rdNoMatches :
                          kIsWeb && !otherShelf && !mediaChoices ? s.libraryMediaAtBooth :
                          _backgrounds && plan.core.protocolMinor >= 14 && shelf.isEmpty ? s.libraryNoBackgrounds :
                          shelf.isEmpty ? s.mediaShelfEmpty : s.libraryNoMedia,
                          style: t.bodyStrong, textAlign: TextAlign.center,
                        )),
                        if (shelf.isEmpty && query.isEmpty && mediaDrop != null) ...[
                          const SizedBox(height: MpSpace.s1),
                          Text(s.mediaDrop, style: t.caption, textAlign: TextAlign.center),
                        ],
                        if (elsewhere) ...[
                          const SizedBox(height: MpSpace.s1),
                          Text(s.libraryOtherCollection, style: t.caption),
                          const SizedBox(height: MpSpace.s2),
                          MpButton(tooltip: s.showMatchesTip, label: s.libraryShowMatches, onPressed: () {
                            setState(() { _collection = ''; _picked = null; });
                            _focus.requestFocus();
                          }),
                        ] else if (query.isNotEmpty) ...[
                          const SizedBox(height: MpSpace.s2),
                          MpTextField.clearButton(_text, _focus, tooltip: s.clearSearchTip, label: s.clearSearch),
                        ] else if (otherShelf) ...[
                          const SizedBox(height: MpSpace.s2),
                          MpButton(tooltip: _backgrounds ? s.showPostersTip : s.showBackgroundsTip, label: _backgrounds ? s.libraryMediaStandalone : s.libraryMediaBackgrounds,
                            icon: _backgrounds ? MpIcons.film : MpIcons.layers, kind: ButtonKind.quiet,
                            onPressed: () => _openMedia(_backgrounds ? 'media' : 'backdrop')),
                        ] else if (background != null) ...[
                          const SizedBox(height: MpSpace.s2),
                          MpButton(tooltip: s.reloadMediaTip, label: s.reloadMedia, icon: MpIcons.reset, kind: ButtonKind.quiet,
                            wrapLabel: true, onPressed: _refreshMedia),
                        ],
                      ]),
                    ))),
                  ]);
                  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Expanded(child: LayoutBuilder(builder: (context, box) {
                      final split = manage || box.maxWidth >= 700 * t.textScale;
                      Widget detailsFor(MediaAsset selected, MediaPoster? poster, {Widget? status}) {
                        final details = _MediaDetails(
                          asset: selected, poster: poster, picture: split, core: plan.core, previewKey: _galleryPreview,
                          maxPictureHeight: manage ? box.maxHeight * .28 : double.infinity,
                          collections: collections,
                          setCollection: manage && !kIsWeb && plan.core.protocolMinor >= 17 ? (name) => _setCollection(selected, name) : null,
                        );
                        if (!manage) return details;
                        final usage = _backgrounds ? null : _locations(selected.path, media: true);
                        final action = selected.missing ? null : status ?? (_backgrounds || plan.core.protocolMinor < 12 ? null : _destination(
                          contentKey: selected.path, category: 'media', name: selected.name, expanded: true,
                          item: () => Item(id: newId(), media: MediaItem(name: selected.name, path: selected.path, standalone: true)),
                        ));
                        // Keep placement in reach while the file details scroll on short displays.
                        final pin = box.maxHeight >= 200 * t.textScale && status == null;
                        final pane = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          if (pin) Flexible(child: SingleChildScrollView(child: details)) else details,
                          ?usage,
                          if (action != null) ...[const SizedBox(height: MpSpace.s2), action],
                        ]);
                        return pin ? pane : SingleChildScrollView(child: pane);
                      }
                      final details = asset == null ? null : WithLibraryPoster(
                        key: ValueKey(asset.path), cache: _posters, media: asset,
                        loading: detailsFor(asset, null, status: MpButton(tooltip: s.loadingPreviewTip, label: s.outputLoading, busy: true, large: true, expand: true)),
                        unavailable: detailsFor(asset, null, status: retry),
                        builder: (context, poster) => detailsFor(asset, poster),
                      );
                      if (!split) {
                        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Expanded(child: gallery),
                          if (details != null)
                            ConstrainedBox(constraints: BoxConstraints(maxHeight: box.maxHeight * 0.55),
                              child: SingleChildScrollView(child: details)),
                        ]);
                      }
                      if (details == null) return gallery;
                      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(child: gallery),
                        const SizedBox(width: MpSpace.s3),
                        SizedBox(width: (268 * t.textScale).clamp(0.0, box.maxWidth * 0.46),
                          child: manage ? details : SingleChildScrollView(child: details)),
                      ]);
                    })),
                    if (asset != null && !manage) ...[
                      if (replace != null && replace.path != asset.path && replace.hasPlayback())
                        Padding(padding: const EdgeInsets.only(top: MpSpace.s1), child: Text(
                          media_path.isVideo(replace.path) != media_path.isVideo(asset.path) ? s.clipReplaceHint
                              : media_path.isVideo(asset.path) && (replace.playback.startMs != 0 || replace.playback.hasEndMs())
                                  ? s.clipReplaceRange : s.clipReplaceKeep,
                          style: t.caption,
                        )),
                      const SizedBox(height: MpSpace.s1),
                      Semantics(container: true, child: WithLibraryPoster(
                        cache: _posters, media: asset,
                        loading: MpButton(tooltip: s.loadingPreviewTip, label: s.outputLoading, busy: true, large: true, expand: true),
                        unavailable: retry,
                        builder: (context, poster) => MpButton(
                          label: replace != null ? s.clipReplace : background != null ? s.libraryUseBackground : addMedia,
                          tooltip: background == null && mediaSeg != null ? addMedia : null,
                          icon: background == null ? MpIcons.plus : asset.video ? MpIcons.film : MpIcons.image, kind: ButtonKind.primary,
                          strong: true, large: true, expand: true, busy: _adding,
                          wrapLabel: widget.liveClose != null, maxLabelLines: 2,
                          onPressed: asset.missing || asset.path == replace?.path || _adding ? null : () async {
                            setState(() => _adding = true);
                            try {
                              if (background == null) {
                                await insert(PlaylistItem(media: MediaItem(
                                  name: asset.name, path: asset.path, standalone: plan.core.protocolMinor >= 12,
                                )), mediaAt);
                                added(asset.name);
                              } else {
                                await widget.view.applyPickedMedia(background, asset, s);
                              }
                            } on CoreError catch (e) {
                              if (background != null) plan.show.say(StatusNote(Note.refused, arg: e.message));
                            } finally {
                              if (mounted) setState(() => _adding = false);
                            }
                          },
                        ),
                      )),
                    ],
                  ]);
                },
              ))
            else if (plan.searchFailed)
              Expanded(child: _retry(context, plan.search))
            else if (upload != null && upload.primary)
              Expanded(child: Center(child: SingleChildScrollView(child: upload)))
            else if (startHere)
              Expanded(child: Center(child: SingleChildScrollView(child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: 360 * t.textScale),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  if (!short) ...[
                    MpIcon(liturgy ? MpIcons.chat : category == 'PPT' ? MpIcons.doc : MpIcons.song,
                      size: 28, color: t.c.text3),
                    const SizedBox(height: MpSpace.s2),
                  ],
                  Semantics(liveRegion: true, child: Text(
                    liturgy ? s.liturgyEmpty : category == 'PPT' ? s.rdNoDecks : s.rdNoSongs,
                    style: t.bodyStrong, textAlign: TextAlign.center)),
                  const SizedBox(height: MpSpace.s3),
                  if (deckChoices)
                    _sourceChoices(t, [create, ?fromCanva, ?fromDrive, ?fromImages, ?fromLaptop])
                  else
                    Wrap(alignment: WrapAlignment.center, spacing: MpSpace.s1, runSpacing: MpSpace.s1,
                      children: [create, ?fromPrograms, ?fromCanva, ?fromDrive, ?fromImages, ?fromLaptop, ?pasteList]),
                ]),
              ))))
            else if (results.isEmpty)
              Expanded(child: Center(child: SingleChildScrollView(child: Semantics(
                liveRegion: true,
                child: Text(!plan.resultsCurrent ? s.librarySearching
                    : plan.query.value.trim().isNotEmpty ? (liturgy ? s.liturgyNoMatch : s.rdNoMatches)
                    : liturgy ? s.liturgyEmpty : category == 'PPT' ?
                        (kIsWeb && manage && plan.core.protocolMinor >= 18 ? s.deckInSegment
                            : sendDeck ? '${s.rdNoDecks}\n${s.deckDrop}' : kIsWeb ? s.libraryDecksAtBooth : s.rdNoDecks)
                        : category == 'Song' ? s.rdNoSongs : s.rdNoMatches,
                  style: t.body, textAlign: TextAlign.center),
              ))))
            else Expanded(child: LayoutBuilder(builder: (context, box) {
              final split = manage && box.maxWidth >= 590 * t.textScale;
              final action = manage
                  ? _documentActions(selected!, box.maxWidth, split, () => add(selected))
                  : MpButton(
                      label: addLabel, tooltip: addLabel, icon: songTarget == null ? MpIcons.plus : MpIcons.check,
                      strong: true, large: true, expand: true, kind: ButtonKind.primary,
                      wrapLabel: widget.liveClose != null, maxLabelLines: 2,
                      busy: _adding, onPressed: _adding || !plan.resultsCurrent || selected == null ? null : () => add(selected),
                    );
              final usage = selected == null ? null : _locations(selected.id, destination: deckTarget);
              if (category == 'PPT') {
                return _deckBrowser(context, box, results, activeIndex, split, action, usage,
                    manage ? (hit) => add(hit) : null);
              }
              final list = ListView.builder(
                key: PageStorageKey((manage, category, plan.query.value)),
                padding: const EdgeInsets.symmetric(vertical: MpSpace.s0),
                itemCount: results.length,
                itemBuilder: (context, index) {
                  final h = results[index];
                  final active = activeIndex == index;
                  final line = libraryExcerpt(h, h.name);
                  final meta = [
                    if (active && !manage) ?_alreadyHere(h.id, destination: deckTarget),
                    if (widget.view.show.lib.value.presentations[h.id]?.lyricsUnchecked == true) s.lyricUnchecked,
                    if (line.isNotEmpty) line, ?_countLabel(s, h),
                  ].join(' · ');
                  void preview() {
                    plan.selectHit(index);
                    setState(() => _picked = h.id);
                  }
                  final source = manage && plan.resultsCurrent && !widget.view.show.remoteReadOnly
                      ? widget.view.show.lib.value.presentations[h.id] : null;
                  final actions = [
                    ObjectAction(s.edPreview, MpIcons.eye, preview),
                    if (!_adding && plan.resultsCurrent) ObjectAction(!manage ? addLabel : _editLabel(s, h),
                      manage ? MpIcons.pencil : MpIcons.plus, () => add(h)),
                    if (source != null && !_adding) _deleteAction(context, widget.view, source),
                  ];
                  final entry = Pressable(
                    key: ValueKey((index, h.id)),
                    selected: active,
                    onPressed: preview,
                    onDoubleTap: manage ? () => add(h) : null,
                    builder: (context, st) => FocusRing(
                      key: active ? _activeResult : null,
                      show: st.focused,
                      child: Container(
                        decoration: BoxDecoration(
                          color: st.pressed ? t.c.bgControlPress : active ? t.c.select : st.hovered ? t.c.bgRaised : null,
                          border: Border.all(color: active ? t.c.selectStroke : const Color(0x00000000)),
                          borderRadius: BorderRadius.circular(MpRadius.control),
                        ),
                        padding: EdgeInsets.symmetric(horizontal: MpSpace.s1, vertical: short ? MpSpace.s0 : MpSpace.s1),
                        child: Row(children: [
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            MpTooltip(message: h.name, onlyWhenClipped: true,
                              child: Text(h.name, style: t.body, maxLines: 2, overflow: TextOverflow.ellipsis)),
                            MpTooltip(message: meta, onlyWhenClipped: true,
                              child: Text(meta, style: t.caption, maxLines: short ? 1 : 2, overflow: TextOverflow.ellipsis)),
                          ])),
                          // Keep line breaks fixed when arrowing through the results.
                          SizedBox(width: 20, child: active ? const MpIcon(MpIcons.check) : null),
                          if (source != null) SizedBox(width: t.height(MpHeight.control)),
                        ]),
                      ),
                    ),
                  );
                  return source != null
                      ? _documentMenu(s, h.name, actions, entry, showMore: active && !_adding)
                      : ObjectMenu(actions: actions, child: entry);
                },
              );
              if (!split) {
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(child: list), ?(manage ? usage : null), const SizedBox(height: MpSpace.s1),
                  // Below the list, so an added song never moves the results under the pointer.
                  if (_staysOpen && _addedName != null)
                    SizedBox(height: t.height(28), child: Row(children: [
                      const SizedBox(width: MpSpace.s1),
                      MpIcon(MpIcons.check, color: t.c.ok),
                      const SizedBox(width: MpSpace.s1),
                      Expanded(child: Semantics(liveRegion: true, child: Text(s.planAdded(_addedName!), style: t.bodyStrong,
                        maxLines: 1, overflow: TextOverflow.ellipsis))),
                    ])),
                  action,
                ]);
              }
              return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SizedBox(width: (box.maxWidth * 0.42).clamp(0, 480 * t.textScale), child: list),
                const SizedBox(width: MpSpace.s2),
                Container(width: 1, color: t.c.strokeRegion),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Padding(padding: const EdgeInsets.fromLTRB(MpSpace.s3, MpSpace.s0, MpSpace.s0, MpSpace.s1),
                    child: Row(children: [
                      Expanded(child: MpTooltip(message: selected!.name, onlyWhenClipped: true,
                        child: Text(selected.name, style: t.subtitle, maxLines: 2, overflow: TextOverflow.ellipsis))),
                      const SizedBox(width: MpSpace.s2),
                      action,
                    ])),
                  if (usage != null) Padding(padding: const EdgeInsets.only(left: MpSpace.s2, bottom: MpSpace.s1), child: usage),
                  Expanded(child: FutureBuilder<Doc?>(
                    key: ValueKey(selected.id),
                    future: plan.show.loadDoc(selected.id),
                    builder: (context, snapshot) {
                      final order = snapshot.data?.order;
                      if (order == null || order.isEmpty) {
                        return Center(child: Text(snapshot.connectionState == ConnectionState.waiting
                            ? s.outputLoading : s.libraryPosterUnavailable, style: t.body));
                      }
                      return SlideGrid(tiles: order, columns: 3, posters: _posters);
                    },
                  )),
                ])),
              ]);
            })),
          ]),
        );
      })));
    });
  }

  Widget _retry(BuildContext context, VoidCallback action) {
    final s = S.of(context);
    return Center(child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
      Semantics(liveRegion: true, child: Text(s.librarySearchFailed, style: MpTheme.of(context).body, textAlign: TextAlign.center)),
      const SizedBox(height: MpSpace.s1),
      MpButton(tooltip: s.tryAgainTip, label: s.editReflowRetry, onPressed: action),
    ])));
  }


}

String _mediaSummary(S s, MediaAsset media, MediaPoster? poster, {bool? background}) {
  if (media.missing) return s.libraryMissingFile;
  final kind = (background ?? media.background) ? (media.video ? s.libraryMediaMotion : s.libraryMediaStill)
    : (media.video ? s.libraryVideo : s.libraryPicture);
  if (poster?.hasDuration() != true || !poster!.duration.isFinite) return kind;
  final seconds = poster.duration.round();
  return '$kind · ${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
}

Widget _libraryPicture(MediaAsset media, MediaPoster? poster, MpTheme theme) {
  final icon = Center(child: MpIcon(media.missing ? MpIcons.warn : media.video ? MpIcons.film : MpIcons.image,
    size: 24, color: media.missing ? theme.c.warn : theme.c.text3));
  if (poster != null) return posterImage(poster, fit: BoxFit.contain, fallback: icon);
  return kIsWeb || media.video || media.missing ? icon : Image.file(
    File(media.path), fit: BoxFit.contain, cacheWidth: 384, errorBuilder: (context, error, stack) => icon,
  );
}

class _MediaDetails extends StatelessWidget {
  const _MediaDetails({required this.asset, required this.poster, required this.picture, required this.core,
    required this.previewKey, required this.collections, required this.maxPictureHeight, this.setCollection});
  final GlobalKey<LibraryPreviewButtonState> previewKey;
  final MediaAsset asset;
  final MediaPoster? poster;
  final bool picture;
  final double maxPictureHeight;
  final Core core;
  final List<String> collections;
  final Future<void> Function(String)? setCollection;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final available = !asset.missing && poster != null && core.protocolMinor >= 14;
    Widget preview({bool compact = false}) => LibraryPreviewButton(
      key: previewKey, core: core, asset: asset, poster: poster!, compact: compact);
    final filename = asset.path.split(RegExp(r'[/\\]')).last;
    if (!picture) {
      final w = poster?.width ?? 0;
      final h = poster?.height ?? 0;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: MpSpace.s0),
        child: LayoutBuilder(builder: (context, box) => Row(children: [
          MpIcon(asset.missing ? MpIcons.warn : asset.video ? MpIcons.film : MpIcons.image,
              color: asset.missing ? t.c.warn : t.c.text2),
          const SizedBox(width: MpSpace.s1),
          Expanded(child: MpTooltip(message: asset.path, child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(filename.isEmpty ? asset.name : filename, style: t.label, maxLines: 1, overflow: TextOverflow.ellipsis),
              if (w > 0 && h > 0) Text('$w × $h', style: t.caption.copyWith(color: t.c.text2),
                maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
          ))),
          if (available) ...[const SizedBox(width: MpSpace.s1), preview(compact: box.maxWidth < 270 * t.textScale)],
        ])),
      );
    }
    // On short displays share a row with the file details so the pinned
    // placement actions do not cover half the collection picker.
    final tight = maxPictureHeight < 116 * t.textScale;
    final summary = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(asset.name, style: t.subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
      Text(_mediaSummary(s, asset, poster), style: t.caption),
      if (filename.isNotEmpty) MpTooltip(message: asset.path, child: Text(filename, style: t.caption, maxLines: 2, overflow: TextOverflow.ellipsis)),
    ]);
    return Container(
      decoration: BoxDecoration(color: t.c.bgRaised, borderRadius: BorderRadius.circular(MpRadius.card), border: Border.all(color: t.c.stroke)),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ConstrainedBox(constraints: BoxConstraints(maxHeight: maxPictureHeight),
          child: AspectRatio(aspectRatio: 16 / 9, child: ColoredBox(
            color: t.c.bgMat,
            child: _libraryPicture(asset, poster, t),
          ))),
        Padding(
          padding: const EdgeInsets.all(MpSpace.s2),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (tight)
              Row(children: [
                Expanded(child: summary),
                if (available) ...[const SizedBox(width: MpSpace.s1), preview(compact: true)],
              ])
            else ...[
              summary,
              if (available) ...[const SizedBox(height: MpSpace.s1), preview()],
            ],
            if (setCollection case final save?) ...[
              const SizedBox(height: MpSpace.s2),
              _MediaCollectionChoice(asset.collection, collections, save),
            ] else if (asset.collection.isNotEmpty) Text(asset.collection, style: t.caption),
          ]),
        ),
      ]),
    );
  }
}

class _MediaCollectionChoice extends StatefulWidget {
  const _MediaCollectionChoice(this.collection, this.collections, this.save);
  final String collection;
  final List<String> collections;
  final Future<void> Function(String) save;

  @override
  State<_MediaCollectionChoice> createState() => _MediaCollectionChoiceState();
}

class _MediaCollectionChoiceState extends State<_MediaCollectionChoice> {
  final _draft = TextEditingController();
  final _focus = FocusNode(debugLabel: 'media collection name');
  bool _editing = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _draft.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _cancel() {
    _focus.unfocus(disposition: UnfocusDisposition.previouslyFocusedChild);
    setState(() { _editing = false; _error = null; });
  }

  Future<void> _save(String name) async {
    if (_saving) return;
    if (_editing && (name.trim().isEmpty || name.trim().runes.length > 80)) {
      setState(() => _error = S.of(context).libraryCollectionNameError);
      return;
    }
    setState(() { _saving = true; _error = null; });
    try {
      await widget.save(name.trim());
      if (mounted) _cancel();
    } on CoreError {
      if (mounted) setState(() => _error = S.of(context).libraryCollectionSaveError);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(s.libraryCollection, style: t.caption),
      const SizedBox(height: MpSpace.s0),
      ChoiceMenu<String?>(
        label: s.libraryCollection,
        selected: widget.collection,
        values: [('', s.libraryNoCollection), for (final name in widget.collections) (name, name), (null, s.libraryNewCollection)],
        onSelect: _saving ? null : (name) {
          if (name == null) {
            _draft.clear();
            setState(() { _editing = true; _error = null; });
            _focus.requestFocus();
          } else if (name != widget.collection) {
            _save(name);
          } else if (_editing) {
            _cancel();
          }
        },
      ),
      if (_editing) ...[
        const SizedBox(height: MpSpace.s1),
        CallbackShortcuts(
          bindings: {const SingleActivator(LogicalKeyboardKey.escape): _cancel},
          child: Row(children: [
            Expanded(child: MpTextField(controller: _draft, focusNode: _focus, name: s.libraryCollectionName,
              hint: s.libraryCollectionName, onSubmitted: _save)),
            const SizedBox(width: MpSpace.s0),
            MpButton(icon: MpIcons.check, tooltip: s.saveCollectionTip, busy: _saving,
              onPressed: _saving ? null : () => _save(_draft.text)),
            MpButton(icon: MpIcons.x, tooltip: s.cancelTip, kind: ButtonKind.quiet, onPressed: _saving ? null : _cancel),
          ]),
        ),
      ],
      if (_error != null) Semantics(liveRegion: true, child: Text(_error!, style: t.caption.copyWith(color: t.c.warn))),
    ]);
  }
}

class _AddSegment extends StatefulWidget {
  const _AddSegment({super.key, required this.view});
  final EditView view;

  @override
  State<_AddSegment> createState() => _AddSegmentState();
}

class _AddSegmentState extends State<_AddSegment> {
  final _name = TextEditingController();
  final _button = FocusNode(), _field = FocusNode();
  String? _addingId;
  bool _editing = false, _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _field.dispose();
    _button.dispose();
    super.dispose();
  }

  void _edit(bool open) {
    if (_saving) return;
    setState(() => _editing = open);
    _addingId = null;
    _name.clear();
    (open ? _field : _button).requestFocus();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty || _saving) {
      if (!_saving) _field.requestFocus();
      return;
    }
    final v = widget.view;
    final s = S.of(context);
    final previous = v.activePlan;
    if (previous == null) return;
    final selected = v.plan.selectedItem.value;
    final picker = (v.library.value, v.target.value);
    setState(() => _saving = true);
    final id = _addingId ??= newId();
    final saved = previous.segments.any((g) => g.id == id) ||
        await _editDocument(v, s, s.segmentAdded, addedSegment: id,
            change: (groups) => groups.add(Segment(id: id, name: name)));
    if (!mounted) return;
    setState(() { _saving = false; _editing = !saved; });
    if (!saved) {
      _field.requestFocus();
      return;
    }
    // Follow the confirmed segment ID. A different selection made during the
    // save takes precedence over opening the new segment's content picker.
    final current = v.activePlan;
    if (current == null || current.id != previous.id ||
        v.plan.selectedItem.value != selected || picker != (v.library.value, v.target.value) || v.mediaTarget.value != null) {
      return;
    }
    if (current.segments.any((g) => g.id == id)) v.addTo(id);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    if (!_editing) {
      // In line with the bands above: their padding plus the drop border.
      return Padding(padding: const EdgeInsets.all(MpSpace.s0 + 1), child: Align(alignment: Alignment.centerLeft, child: MpButton(tooltip: s.addSegmentTip,
        label: s.addSegment, icon: MpIcons.plus, iconColor: MpTheme.of(context).c.text2, kind: ButtonKind.ghost,
        focusNode: _button, onPressed: () => _edit(true),
      )));
    }
    return EditorKeys(child: CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): () => _edit(false)},
      child: Row(children: [
        Expanded(child: MpTextField(controller: _name, focusNode: _field, readOnly: _saving,
          name: s.segmentName, hint: s.segmentName, onSubmitted: (_) => _save(),
          onChanged: (_) => setState(() {}), onEscape: () => _edit(false))),
        const SizedBox(width: MpSpace.s1),
        MpButton(tooltip: s.addSegmentNowTip, label: s.add, kind: ButtonKind.primary, busy: _saving,
          onPressed: _saving || _name.text.trim().isEmpty ? null : _save),
        MpButton(icon: MpIcons.x, tooltip: s.cancelTip, kind: ButtonKind.ghost,
          onPressed: _saving ? null : () => _edit(false)),
      ]),
    ));
  }
}

class _SegmentTools extends StatelessWidget {
  const _SegmentTools({super.key, required this.view, required this.segmentId, required this.index, required this.count, required this.itemCount, required this.name, required this.canRemove, this.onMedia});
  final EditView view;
  final ValueChanged<SegmentPart?>? onMedia;
  final int index, count, itemCount;
  final String name, segmentId;
  final bool canRemove;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final plan = view.activePlan;
    final segment = plan?.segments.where((v) => v.id == segmentId).firstOrNull;
    if (plan == null || segment == null || !view.show.boothConnected) return const SizedBox.shrink();
    final draft = _NameDraft(_NamePlace.segment, plan.id, segmentId, name);
    void edit(String note, void Function(List<Segment>) change) {
      final current = view.activePlan;
      if (current?.id != plan.id || current?.revision != plan.revision) {
        view.show.say(StatusNote(Note.refused, arg: s.segmentUndoChanged));
        return;
      }
      editSegments(view, s, note, change);
    }
    return MpActionMenu(
      label: s.segmentActions(name),
      contextual: true, alignRight: true,
      icon: MpIcons.more,
      trigger: (focus, toggle) => MpButton(
        focusNode: focus, icon: MpIcons.more, iconColor: MpTheme.of(context).c.text2, kind: ButtonKind.ghost,
        tooltip: s.segmentMenuTip(name),
        semanticLabel: s.segmentActions(name), onPressed: toggle,
      ),
      items: (close) => [
        MpButton(tooltip: s.renameSegmentTip, label: s.segmentRename, icon: MpIcons.pencil, wrapLabel: true, kind: ButtonKind.ghost, expand: true, autofocus: true, onPressed: () {
          close();
          view._renaming.open(draft);
        }),
        if (onMedia case final open?)
          MpButton(tooltip: s.segmentMediaTip(name), label: s.segMedia, icon: MpIcons.segmentMedia, wrapLabel: true, kind: ButtonKind.ghost, expand: true,
            onPressed: () {
              close();
              open(null);
            }),
        if (view.show.core.protocolMinor >= 56)
          MpButton(tooltip: s.stageTimerMenuTip, label: s.setStageTimer, icon: MpIcons.clock, wrapLabel: true, kind: ButtonKind.ghost, expand: true,
            onPressed: () {
              close();
              _openStageTimer(context, view, segment);
            }),
        MpButton(tooltip: s.segmentUpTip, label: s.segmentUp, icon: MpIcons.arrowUp, wrapLabel: true, kind: ButtonKind.ghost, expand: true, onPressed: index == 0 ? null : () {
          close();
          edit(s.segmentMoved(name), (gs) => gs.insert(index - 1, gs.removeAt(index)));
        }),
        MpButton(tooltip: s.segmentDownTip, label: s.segmentDown, icon: MpIcons.arrowDown, wrapLabel: true, kind: ButtonKind.ghost, expand: true, onPressed: index >= count - 1 ? null : () {
          close();
          edit(s.segmentMoved(name), (gs) => gs.insert(index + 1, gs.removeAt(index)));
        }),
        MpButton(label: s.segmentRemove, icon: MpIcons.trash, wrapLabel: true, kind: ButtonKind.ghost, expand: true,
          tooltip: canRemove ? s.segmentRemoveTip : s.segmentKeepTip, onPressed: !canRemove ? null : () {
            close();
            edit(s.segmentRemoved(name), (gs) => gs.removeAt(index));
          }),
      ],
    );
  }
}

/// A drag belongs to one revision. During a remote edit, the source index can
/// start pointing at a different card before the pointer is released.
class _CardDrag {
  _CardDrag(this.index, this.stillCurrent);
  final int index;
  final bool Function() stillCurrent;
}

/// The insertion line and the drop both use the pointer, independent of
/// where the operator picked up the card or how wide the target is.
class _Movable extends StatefulWidget {
  const _Movable({super.key, required this.index, required this.locked, required this.onDrop, required this.child,
    required this.stillCurrent, required this.compact, required this.title});
  final int index;
  final String title;
  final bool locked, compact;
  final bool Function() stillCurrent;
  final void Function(int from, bool after) onDrop;
  final Widget child;

  @override
  State<_Movable> createState() => _MovableState();
}

class _MovableState extends State<_Movable> {
  bool _after = false;

  // Keep the original preview mounted. A second full card obscures the slot,
  // duplicates the media preview and can extend outside the window.
  Widget _feedback(MpTheme t, String title) => FractionalTranslation(
    translation: const Offset(-0.5, -1),
    child: Container(
      margin: const EdgeInsets.only(bottom: MpSpace.s5),
      constraints: const BoxConstraints(maxWidth: 240),
      padding: const EdgeInsets.symmetric(horizontal: MpSpace.s2, vertical: MpSpace.s1),
      decoration: BoxDecoration(
        color: t.c.bgRaised,
        borderRadius: BorderRadius.circular(MpRadius.control),
        border: Border.all(color: t.c.selectStroke),
        boxShadow: MpShadow.flyout,
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        const MpIcon(MpIcons.grip, size: 14),
        const SizedBox(width: MpSpace.s1),
        Flexible(child: Text(title, style: t.bodyStrong, maxLines: 2, overflow: TextOverflow.ellipsis)),
      ]),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final w = widget;
    final data = _CardDrag(w.index, w.stillCurrent);
    return DragTarget<_CardDrag>(
      // The original card must consume a canceled drop. Otherwise the segment
      // underneath accepts it and moves this card to the end.
      onMove: (d) {
        if (w.locked || d.data.index == w.index) return;
        final box = context.findRenderObject()! as RenderBox;
        final point = box.globalToLocal(d.offset);
        final after = w.compact ? point.dy > box.size.height / 2 : point.dx > box.size.width / 2;
        if (after != _after) setState(() => _after = after);
      },
      onAcceptWithDetails: (d) {
        if (!w.locked && d.data.index != w.index && d.data.stillCurrent()) w.onDrop(d.data.index, _after);
      },
      builder: (context, over, _) {
        if (w.locked) return w.child;
        final place = w.index + (_after ? 1 : 0);
        final mark = over.any((d) => d!.index != place && d.index + 1 != place && d.stillCurrent());
        return Stack(fit: StackFit.passthrough, children: [
          Draggable<_CardDrag>(
            data: data, maxSimultaneousDrags: 1,
            dragAnchorStrategy: pointerDragAnchorStrategy,
            feedback: Builder(builder: (_) => _feedback(t, w.title)),
            // Both states keep the same tree so the preview is not remounted.
            childWhenDragging: IgnorePointer(child: Opacity(opacity: .45, child: w.child)),
            child: IgnorePointer(ignoring: over.isNotEmpty, child: Opacity(opacity: 1, child: w.child)),
          ),
          if (mark) Positioned(
            top: w.compact && _after ? null : 0, bottom: w.compact && !_after ? null : 0,
            left: !w.compact && _after ? null : 0, right: !w.compact && !_after ? null : 0,
            height: w.compact ? 3 : null, width: w.compact ? null : 3,
            child: IgnorePointer(child: ColoredBox(color: t.c.text1)),
          ),
        ]);
      },
    );
  }
}
