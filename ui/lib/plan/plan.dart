import 'dart:async';

import 'package:fixnum/fixnum.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show FocusNode;

import '../api/client.dart';
import '../api/id.dart';
import '../api/pb/api.pb.dart';
import '../settings/setup.dart' show serviceOn;
import '../state/show.dart';
import '../state/slides.dart';
import 'materials.dart';

export '../state/show.dart' show itemLabel;

/// One thing to fix before the service, from the core's check or the spelling suggestions.
enum FindingKind { wrap, textFloor, safeArea, ledMask, contrast, media, mediaDecode, mediaRange, mediaReview, countdownStart, font, mayDiffer, spelling, pronoun, scripture, notInLibrary, empty, stageScreen, planPlacementMissing, waitingForFile, unplacedFile, missingSong, laptopNoCode, unchecked, musicDownloading, musicFailed, camera }

@immutable
class Finding {
  const Finding(
    this.kind,
    this.item, {
    this.slide,
    this.slideId = '',
    this.segmentId = '',
    this.text = '',
    this.after = '',
    this.screen = '',
    this.value = 0,
    this.limit = 0,
    this.at = 0,
    this.video = false,
    this.slides = const [],
  });
  final FindingKind kind;
  final int item;

  /// Index in the item's playing order; null for the whole item.
  final int? slide;
  final String slideId, segmentId;

  /// The line, file, font, prop or word it is about ([after]: what the spelling rule writes).
  final String text, after, screen;
  final double value, limit, at;

  /// The contrast was measured over a background video ([at] says where).
  final bool video;
  int get backgroundMs => at.isFinite ? (at * 1000).clamp(0, 0xffffffff).round() : 0;

  /// An imported deck's missing font: the slide numbers in the deck that use it.
  final List<int> slides;

  /// A failure (the slide plays without something) rather than a warning.
  bool get fails => kind == FindingKind.media || kind == FindingKind.mediaDecode || kind == FindingKind.mediaRange ||
      kind == FindingKind.notInLibrary || kind == FindingKind.empty || kind == FindingKind.countdownStart ||
      kind == FindingKind.waitingForFile || kind == FindingKind.unplacedFile || kind == FindingKind.missingSong ||
      kind == FindingKind.laptopNoCode;

  /// The file check decides these on its own. The others need the slides drawn on every screen.
  bool get fromFiles => switch (kind) {
    FindingKind.media || FindingKind.countdownStart || FindingKind.mayDiffer || FindingKind.notInLibrary ||
    FindingKind.empty || FindingKind.unchecked || FindingKind.musicDownloading || FindingKind.musicFailed ||
    FindingKind.planPlacementMissing => true,
    _ => false,
  };

  /// One missing file is one thing to repair, however many cards use it.
  Object get thing => kind == FindingKind.media && segmentId.isEmpty ? text : (item, segmentId);

  Finding _at(int row) => Finding(kind, row, slide: slide, slideId: slideId, segmentId: segmentId, text: text, after: after,
    screen: screen, value: value, limit: limit, at: at, video: video, slides: slides);

  static const _kinds = {
    CheckKind.CHECK_KIND_LOWER_THIRD_WRAP: FindingKind.wrap,
    CheckKind.CHECK_KIND_TEXT_FLOOR: FindingKind.textFloor,
    CheckKind.CHECK_KIND_OUTSIDE_SAFE_AREA: FindingKind.safeArea,
    CheckKind.CHECK_KIND_UNDER_LED_MASK: FindingKind.ledMask,
    CheckKind.CHECK_KIND_LOW_CONTRAST: FindingKind.contrast,
    CheckKind.CHECK_KIND_MEDIA_MISSING: FindingKind.media,
    CheckKind.CHECK_KIND_MEDIA_DECODE: FindingKind.mediaDecode,
    CheckKind.CHECK_KIND_MEDIA_RANGE: FindingKind.mediaRange,
    CheckKind.CHECK_KIND_COUNTDOWN_START: FindingKind.countdownStart,
    CheckKind.CHECK_KIND_FONT_MISSING: FindingKind.font,
    CheckKind.CHECK_KIND_DECK_MAY_DIFFER: FindingKind.mayDiffer,
    CheckKind.CHECK_KIND_STAGE_SCREEN_MISSING: FindingKind.stageScreen,
    CheckKind.CHECK_KIND_LYRICS_UNCHECKED: FindingKind.unchecked,
    CheckKind.CHECK_KIND_MUSIC_DOWNLOADING: FindingKind.musicDownloading,
    CheckKind.CHECK_KIND_MUSIC_FAILED: FindingKind.musicFailed,
    CheckKind.CHECK_KIND_CAMERA_SILENT: FindingKind.camera,
  };

  static Finding? fromCore(CheckFinding f, {int? item}) {
    final kind = _kinds[f.kind];
    if (kind == null) return null; // a kind this build does not know yet
    return Finding(
      kind,
      item ?? f.item,
      slide: f.slideId.isEmpty ? null : f.slide,
      slideId: f.slideId,
      segmentId: f.segmentId,
      text: f.text,
      screen: f.screen,
      value: f.value,
      limit: f.limit,
      at: f.at,
      video: kind == FindingKind.contrast && isVideo(f.text),
      slides: f.slides.toList(),
    );
  }
}

bool isVideo(String path) => RegExp(r'\.(mp4|mov|m4v|avi|wmv|mkv|webm|mpg|mpeg)$', caseSensitive: false).hasMatch(path);

/// A section name or stage note being typed in the playlist: a new one at the insert point, or item [index].
@immutable
class Editing {
  const Editing._(this.index, this.note);
  static const none = Editing._(null, false);
  static const newSection = Editing._(-1, false);
  static const newNote = Editing._(-1, true);
  factory Editing.at(int i) => Editing._(i, false);

  /// -1 for a new item.
  final int? index;
  final bool note;
  bool get adding => index == -1;

  @override
  bool operator ==(Object other) => other is Editing && other.index == index && other.note == note;
  @override
  int get hashCode => Object.hash(index, note);
}

/// The import panel's state: open and empty, importing, imported, or failed.
@immutable
class ImportRun {
  const ImportRun({this.canva = false, this.drive = false, this.path = '', this.library = '', this.running = false,
    this.progress, this.result, this.error, this.started, this.updated});
  final DateTime? started, updated;
  final DeckProgress? progress;
  final String path, library;
  final bool running, canva, drive;
  final DeckImported? result;
  final String? error;
}

/// A check of one playlist: running (no findings yet), done, or failed.
@immutable
class CheckRun {
  const CheckRun(this.playlistId, this.revision, {required this.session, this.filesOnly = false, this.displayVersion = 0,
    this.presentations = const {}, this.document, this.findings, this.slides = 0, this.ms = 0, this.error, this.kept = false});
  final String playlistId;
  final Int64 revision;
  final String session;
  final bool filesOnly;
  final int displayVersion;
  final Map<String, Int64?> presentations;
  final Rundown? document;

  /// The rundown changed after this check. These findings are on cards that did not change.
  final bool kept;
  final List<Finding>? findings;
  final int slides, ms;
  final CoreError? error;
  bool get running => findings == null && error == null;
}

typedef Readiness = ({int clear, int review, int blocked, int total, int score});

// Card positions are relative to a segment. Another operator can move the
// segment, insert cards or replace a neighbouring card before Undo is used.
typedef _CardSlot = ({String segment, int offset, String? previous, String? next});
typedef _Removal = ({String document, int index, PlaylistItem item, Item? saved, _CardSlot? slot});

/// Plan's state: the library search, the playlist being prepared and its edits, and the pre-service
/// check. Edits go to the core and come back as events; nothing here is optimistic.
class PlanController {
  PlanController(this.show, {this.onSelectionChanged}) {
    show.lib.addListener(_followSelection);
    show.lib.addListener(_keepFindings);
    show.displayVersion.addListener(_keepFindings);
    show.playlistId.addListener(_followSelection);
    show.musicDownloads.addListener(_musicDownloaded);
    show.librarySession.addListener(_clearUndo);
  }
  final ShowController show;
  final VoidCallback? onSelectionChanged;
  var _disposed = false;

  void dispose() {
    _disposed = true;
    _liveChecks?.dispose();
    show.lib.removeListener(_followSelection);
    show.lib.removeListener(_keepFindings);
    show.displayVersion.removeListener(_keepFindings);
    show.playlistId.removeListener(_followSelection);
    show.musicDownloads.removeListener(_musicDownloaded);
    show.librarySession.removeListener(_clearUndo);
    searchFocus.dispose();
  }
  Core get core => show.core;
  PlanMaterials? materials;

  /// The library the results come from; null for all of them.
  final library = ValueNotifier<String?>(null);
  final query = ValueNotifier<String>('');
  final hits = ValueNotifier<LibraryHits?>(null);
  final resultQuery = ValueNotifier<(String, String?)?>(null);
  final selectedHit = ValueNotifier<int>(0);
  var _searches = 0;
  bool get resultsCurrent => resultQuery.value == (query.value, library.value) && hits.value != null;
  bool get searchFailed => resultQuery.value == (query.value, library.value) && hits.value == null;

  /// The playlist being prepared: Show's until another is chosen here. Choosing one never changes
  /// what Show plays.
  final _playlistId = ValueNotifier<String?>(null);
  ValueListenable<String?> get playlistId => _playlistId;
  String? get id => _playlistId.value ?? show.playlistId.value;
  PlaylistNode? get playlist => show.lib.value.playlist(id);

  final selectedItem = ValueNotifier<int?>(null);

  /// The preview strip shows the selected playlist item (true) or the selected result.
  final previewsItem = ValueNotifier<bool>(false);

  /// A slide the check jumped to, in the preview strip.
  final focusSlide = ValueNotifier<int?>(null);
  final focusFinding = ValueNotifier<Finding?>(null);

  final check = ValueNotifier<CheckRun?>(null);
  final visualChecking = ValueNotifier<bool>(false);

  // Opening Readiness from a monitor must not change the document, card or
  // draft in Edit. Only keep a second check while the two rundowns differ.
  // PlanMaterials already reads attachments for both in a single poll.
  PlanController? _liveChecks;
  PlanController get _live => _liveChecks ??= PlanController(show)..materials = materials;
  PlanController get liveChecks => id == show.playlistId.value ? this : _live;

  /// The import panel: null when closed.
  final importing = ValueNotifier<ImportRun?>(null);
  final backgroundCanva = ValueNotifier<ImportRun?>(null);
  String _canvaUrl = '';
  String get retryCanvaUrl => importing.value?.canva == true && importing.value?.error != null ? _canvaUrl : '';
  final editing = ValueNotifier<Editing>(Editing.none);
  final searchFocus = FocusNode(debugLabel: 'library search');

  /// Items removed here, newest last: Ctrl+Z puts them back.
  final _removed = <_Removal>[];
  bool _removing = false;
  bool get canUndo => _removed.isNotEmpty && _removed.last.document == id;

  // The footer message is transient. The latest document change is still
  // reversible while the booth holds exactly the revision we just wrote.
  ({String document, Int64 revision, StatusNote note})? _lastEdit;
  StatusNote? get lastEdit {
    final saved = _lastEdit;
    if (saved == null || saved.document != id) return null;
    final lib = show.lib.value;
    final rd = lib.rundown(id);
    if (rd?.archived == true || (rd?.revision ?? lib.template(id)?.revision) != saved.revision) return null;
    return saved.note;
  }

  void rememberEdit(String document, Int64 revision, StatusNote note) {
    if (_disposed || id != document) return;
    _lastEdit = (document: document, revision: revision, note: note);
    if (lastEdit == null) {
      _lastEdit = null;
      return;
    }
    show.say(note);
  }

  void _forgetEdit() {
    final saved = _lastEdit;
    _lastEdit = null;
    if (saved != null && show.note.value == saved.note) show.note.value = null;
  }

  /// Search results for the playlist (shown with the result list).
  static const limit = 2000;

  // ------------------------------------------------------------------ library search

  // Browsing the deck shelf needs no query or round trip. The booth already
  // sent a complete, revisioned index, including decks beyond the search cap.
  LibraryHits? _presentations() {
    final entries = [
      for (final p in show.lib.value.presentations.values)
        if (p.library == 'PPT') (p.name.toLowerCase(), p),
    ];
    if (entries.isEmpty) return null; // Systems without an index can still answer a search.
    entries.sort((a, b) {
      final order = a.$1.compareTo(b.$1);
      return order == 0 ? a.$2.id.compareTo(b.$2.id) : order;
    });
    return LibraryHits(total: entries.length, hits: [
      for (final (_, p) in entries)
        LibraryHit(id: p.id, name: p.name, library: p.library, slides: p.slides, rank: 1),
    ]);
  }

  Future<void> search() async {
    final n = ++_searches;
    if (searchFailed) resultQuery.value = null;
    final (text, shelf) = (query.value, library.value);
    try {
      final indexHits = shelf == 'PPT' && text.trim().isEmpty ? _presentations() : null;
      final matches = indexHits ?? (await core.request(
        Request(
          searchLibrary: SearchLibrary(query: text, library: shelf ?? '', limit: limit),
        ),
      )).libraryHits;
      if (n != _searches) return; // a newer search is on its way
      final previous = resultsCurrent ? hit?.id : null;
      resultQuery.value = (text, shelf);
      hits.value = matches;
      final index = previous == null ? -1 : matches.hits.indexWhere((h) => h.id == previous);
      selectedHit.value = index < 0 ? 0 : index;
    } on CoreError {
      if (n == _searches) {
        hits.value = null;
        resultQuery.value = (text, shelf);
      }
    }
  }

  void setQuery(String q) {
    if (q == query.value) return;
    query.value = q;
    search();
  }

  void setLibrary(String? l) {
    library.value = l;
    search();
  }

  LibraryHit? get hit {
    final h = hits.value?.hits ?? const [];
    final i = selectedHit.value;
    return i < h.length ? h[i] : null;
  }

  void selectHit(int i) {
    final n = hits.value?.hits.length ?? 0;
    if (n == 0) return;
    selectedHit.value = i.clamp(0, n - 1);
    previewsItem.value = false;
    focusSlide.value = null;
    focusFinding.value = null;
  }

  // ------------------------------------------------------------------ the playlist

  void choosePlaylist(String id) {
    final changed = this.id != id;
    if (changed) {
      _clearUndo();
      if (this.id == show.playlistId.value) {
        final run = currentCheck;
        if (run != null && !run.running) {
          _live.check.value = run;
        } else {
          _liveChecks?.check.value = null;
        }
      }
    }
    _playlistId.value = id;
    selectItem(null);
    if (changed) {
      final saved = id == show.playlistId.value ? _liveChecks?.currentCheck : null;
      check.value = saved != null && !saved.running ? saved : null;
    }
  }

  void _clearUndo() {
    _forgetEdit();
    if (show.note.value?.onUndo == undo) show.note.value = null;
    _removed.clear();
  }

  Rundown? get document {
    final lib = show.lib.value;
    final template = lib.template(id);
    return lib.rundown(id) ?? (template == null ? null : templateRundown(template));
  }

  (String, String)? _selection;

  // The inspector belongs to a card. A revision can change its row without
  // changing the selection, or remove it while another card takes its row.
  void _followSelection() {
    if (_lastEdit != null && lastEdit == null) _forgetEdit();
    if (_removed.isNotEmpty && !canUndo) _clearUndo();
    final selected = _selection;
    if (selected == null) return;
    final doc = document;
    final index = doc == null || doc.id != selected.$1 ? -1 : flat(doc).ids.indexOf(selected.$2);
    if (index < 0) {
      selectItem(null);
    } else {
      selectedItem.value = index;
    }
  }

  void selectItem(int? i) {
    if (_disposed) return;
    final doc = document;
    final card = i == null || i < 0 || doc == null ? null : flat(doc).ids.elementAtOrNull(i);
    final selected = card == null || card.isEmpty ? null : (doc!.id, card);
    if (selected != _selection || selectedItem.value != i) onSelectionChanged?.call();
    _selection = selected;
    selectedItem.value = i;
    previewsItem.value = i != null;
    focusSlide.value = null;
    focusFinding.value = null;
  }

  /// The item on air, when it belongs to this playlist.
  int? get liveItem => show.livePositionFor(id);

  Future<void> _edit(List<PlaylistOp> ops, {Item? restore, bool Function()? stillCurrent}) async {
    final pl = playlist;
    if (pl == null || _disposed) return;
    final structured = document != null;
    try {
      await show.editPlaylist(pl.id, ops, restore: restore, stillCurrent: () =>
        !_disposed && !show.remoteReadOnly && stillCurrent?.call() != false && id == pl.id && playlist?.revision == pl.revision &&
        show.lib.value.rundown(pl.id)?.archived != true);
    } on CoreError catch (e) {
      if (structured && restore != null && restore.id.isNotEmpty && ops.length == 1 && ops.single.hasInsert()) {
        final inserted = await show.editConfirmed(e, (lib) {
          final groups = lib.rundown(pl.id)?.segments ?? lib.template(pl.id)?.segments;
          return groups?.any((g) => g.items.any((i) => i.id == restore.id)) == true;
        });
        if (inserted) return;
      }
      show.say(switch (e.code) {
        ErrorCode.ERROR_CODE_CORE_UNAVAILABLE => const StatusNote(Note.editUnconfirmed),
        ErrorCode.ERROR_CODE_STALE_REVISION => const StatusNote(Note.planChanged),
        _ => StatusNote(Note.refused, arg: e.message),
      });
      rethrow;
    }
    // Legacy playlists do not have persistent card IDs.
    if (!structured && id == pl.id) selectedItem.value = itemAfter(selectedItem.value, ops);
  }

  /// Where something added goes: after the selected item, else at the end.
  int get insertAt =>
      ((selectedItem.value ?? (playlist?.items.length ?? 0) - 1) + 1).clamp(0, playlist?.items.length ?? 0);

  Future<void> insert(PlaylistItem item, {int? at, Item? restore, bool Function()? stillCurrent}) async {
    final destination = id;
    final index = at ?? insertAt;
    // A confirmed card can move while the save is in flight. Keep its ID
    // through the request, the acknowledgement and the inspector selection.
    restore ??= document == null || item.hasHeader() ? null : Item(id: newId(), operatorNote: item.operatorNote);
    await _edit([
      PlaylistOp(
        insert: ItemInsert(index: index, item: item),
      ),
    ], restore: restore, stillCurrent: stillCurrent);
    if (id != destination) return;
    final doc = document;
    final restored = restore == null || doc == null ? index : flat(doc).ids.indexOf(restore.id);
    selectItem(restored < 0 ? null : restored);
  }

  /// Adds the result after the selected playlist item.
  Future<void> add(LibraryHit h) async {
    await insert(
      PlaylistItem(
        presentation: PresentationItem(name: h.name, presentationId: h.id),
      ),
    );
    show.say(StatusNote(Note.planAdded, arg: h.name));
  }

  /// Removes item [i], unless it is on air; Ctrl+Z or Undo puts it back where it was.
  Future<void> remove(int i) async {
    final pl = playlist;
    if (_removing || _disposed || pl == null || i < 0 || i >= pl.items.length) return;
    // a rundown's item on air may go (owner): it stays on air until the operator moves on; a playlist of
    // a library before the cutover keeps the old rule
    if (i == liveItem && show.lib.value.rundown(id) == null) {
      show.say(const StatusNote(Note.planLiveItem));
      return;
    }
    final it = pl.items[i];
    final source = document;
    Item? saved;
    _CardSlot? slot;
    if (source != null) {
      if (it.hasHeader() || source.archived) return;
      final itemId = flat(source).ids[i];
      if (it.hasPlaceholder() && materials?.busyAt(source.id, itemId) == true) {
        show.say(const StatusNote(Note.fileSyncReserved));
        return;
      }
      for (final segment in source.segments) {
        final offset = segment.items.indexWhere((card) => card.id == itemId);
        if (offset < 0) continue;
        saved = segment.items[offset];
        slot = (
          segment: segment.id,
          offset: offset,
          previous: offset == 0 ? null : segment.items[offset - 1].id,
          next: segment.items.elementAtOrNull(offset + 1)?.id,
        );
        break;
      }
      if (saved == null || (show.lib.value.rundown(id) != null && saved.level == ItemLevel.ITEM_LEVEL_TEMPLATE)) return;
    }
    _removing = true;
    try {
      await _edit([PlaylistOp(remove: i)]);
    } on CoreError {
      return; // _edit has already reported the refusal.
    } finally {
      _removing = false;
    }
    if (id != pl.id || _disposed) return;
    _removed.add((document: pl.id, index: i, item: it, saved: saved, slot: slot));
    if (selectedItem.value == null) {
      final remaining = playlist?.items ?? const <PlaylistItem>[];
      final next = remaining.indexWhere((item) => !item.hasHeader(), i.clamp(0, remaining.length));
      final previous = remaining.lastIndexWhere((item) => !item.hasHeader());
      selectItem(next >= 0 ? next : previous >= 0 ? previous : null);
    }
    show.say(StatusNote(Note.planRemoved, arg: itemLabel(it, show.lib.value.presentations), undo: true, onUndo: undo));
  }

  // Ctrl+Z in Edit must never fall through to undoing a clear on a live screen.
  // It takes back what is in view: a change of the rundown there, a delete of the library in the library.
  Future<void> undoEdit({bool restoreCard = true, bool library = false}) async {
    final note = show.note.value;
    if (note?.onUndo != null || (note?.corrections.isNotEmpty ?? false)) {
      await show.undo();
    } else if (restoreCard && lastEdit?.onUndo != null) {
      await lastEdit!.onUndo!();
    } else if (restoreCard && canUndo) {
      await undo();
    } else if (library && show.libraryUndo.isNotEmpty) {
      await show.libraryUndo.last();
    } else {
      show.say(const StatusNote(Note.nothingToUndo));
    }
  }

  Future<void> undo() async {
    if (!canUndo || _disposed) return;
    final session = show.librarySession.value;
    final entry = _removed.removeLast();
    if (show.note.value?.onUndo == undo) show.note.value = null; // its Undo is done
    var at = entry.index.clamp(0, playlist?.items.length ?? 0);
    final slot = entry.slot;
    String? name;
    if (slot != null) {
      final doc = document;
      final segment = doc?.segments.where((g) => g.id == slot.segment).firstOrNull;
      if (doc == null || segment == null) {
        show.say(const StatusNote(Note.planRestoreGone));
        return;
      }
      final rows = flat(doc).ids;
      final existing = rows.indexOf(entry.saved!.id);
      if (existing >= 0) {
        selectItem(existing);
        show.say(const StatusNote(Note.planAlreadyRestored));
        return;
      }
      final next = segment.items.indexWhere((item) => item.id == slot.next);
      final previous = segment.items.indexWhere((item) => item.id == slot.previous);
      final offset = next >= 0 ? next : previous >= 0 ? previous + 1 : slot.offset.clamp(0, segment.items.length);
      at = rows.indexOf(slot.segment) + 1 + offset;
      name = segment.name;
    }
    try {
      await insert(entry.item, at: at, restore: entry.saved);
      if (name != null && name.isNotEmpty && id == entry.document) show.say(StatusNote(Note.planRestored, arg: name));
    } on CoreError {
      if (session == show.librarySession.value && id == entry.document) _removed.add(entry);
    }
  }

  Future<void> move(int from, int to) async {
    final n = playlist?.items.length ?? 0;
    if (from == to || from < 0 || to < 0 || from >= n || to >= n) return;
    await _edit([
      PlaylistOp(
        move: ItemMove(from: from, to: to),
      ),
    ]);
  }

  /// Replaces item [i]: a section's new name, a stage note's new text, an item's arrangement.
  Future<void> replace(int i, PlaylistItem item) => _edit([
    PlaylistOp(
      set: ItemInsert(index: i, item: item),
    ),
  ]);

  /// [arrangement] null: the presentation's own (its selected arrangement).
  Future<void> setArrangement(int i, String? arrangement) {
    final p = playlist!.items[i].presentation.deepCopy();
    arrangement == null ? p.clearArrangement() : p.arrangement = arrangement;
    return replace(i, PlaylistItem(presentation: p));
  }

  /// Turns a slide on or off for Next. The slide belongs to the presentation, so every playlist that
  /// uses it changes.
  Future<void> setEnabled(String presentationId, String slideId, bool on, {Int64? revision}) async {
    final d = show.doc(presentationId);
    if (d == null) return;
    try {
      await core.request(
        Request(
          editPresentation: EditPresentation(
            id: presentationId,
            baseRevision: revision ?? d.revision,
            ops: [
              PresentationOp(
                setSlideEnabled: SlideEnabled(slideId: slideId, enabled: on),
              ),
            ],
          ),
        ),
      );
    } on CoreError catch (e) {
      if (e.code == ErrorCode.ERROR_CODE_STALE_REVISION && revision == null && e.currentRevision != null) {
        return setEnabled(presentationId, slideId, on, revision: e.currentRevision);
      }
      show.say(
        e.code == ErrorCode.ERROR_CODE_CORE_UNAVAILABLE
            ? const StatusNote(Note.notSent)
            : StatusNote(Note.refused, arg: e.message),
      );
    }
  }

  /// The slides of playlist item [i] in its arrangement; empty for other kinds or before the document arrived.
  List<SlideRef> orderOf(int i) {
    final it = playlist?.items[i];
    if (it == null || !it.hasPresentation()) return const [];
    final d = show.doc(it.presentation.presentationId);
    return d?.orderForItem(it.presentation) ?? const [];
  }

  // ------------------------------------------------------------------ importing a deck

  void openImport() => importing.value ??= const ImportRun();
  void openDrive() {
    if (core.protocolMinor >= 60 && importing.value?.running != true) {
      importing.value = const ImportRun(drive: true, library: 'PPT');
    }
  }

  void openCanva() {
    if (core.protocolMinor >= 52 && importing.value?.running != true) {
      importing.value = backgroundCanva.value ?? const ImportRun(canva: true, library: 'PPT');
      backgroundCanva.value = null;
    }
  }

  void closeImport() {
    final run = importing.value;
    if (run != null && run.canva) {
      if (run.running) {
        backgroundCanva.value = run;
      } else {
        _canvaUrl = '';
      }
    }
    importing.value = null;
  }

  /// A speaker's PDF or PPTX at [path] (on this PC, where the core runs) into [library]. The core
  /// saves it like any edit; the result says what drew the slides and which fonts are missing.
  Future<DeckImported?> importDeck(String path, String library, {bool canva = false, bool drive = false}) async {
    if (drive && (canva || core.protocolMinor < 60 || importing.value?.running == true)) return null;
    if (canva && (backgroundCanva.value?.running == true || importing.value?.running == true)) return null;
    if (canva) _canvaUrl = path;
    final start = DateTime.now();
    var run = ImportRun(path: canva || drive ? '' : path, library: library, running: true, drive: drive, canva: canva, started: start);
    importing.value = run;

    // A minimized Canva request can finish while a different file is open.
    // Only its own panel or its own button can receive the result.
    void publish(ImportRun next) {
      if (_disposed) return;
      final target = importing.value == run ? importing : backgroundCanva.value == run ? backgroundCanva : null;
      if (target == null) return;
      run = next;
      target.value = next;
    }

    try {
      final r = (await core.requestDeck(
        Request(importDeck: drive ? ImportDeck(driveUrl: path, library: library)
            : canva ? ImportDeck(canvaUrl: path, library: library) : ImportDeck(path: path, library: library)),
        (progress) => publish(ImportRun(path: run.path, library: library, running: true, drive: drive, canva: canva,
          progress: progress, started: start, updated: DateTime.now())),
      )).deckImported;
      if (canva) _canvaUrl = '';
      publish(ImportRun(path: run.path, library: library, result: r, drive: drive, canva: canva));
      return r;
    } on CoreError catch (e) {
      final error = drive && e.code == ErrorCode.ERROR_CODE_CORE_UNAVAILABLE ? 'Drive: unavailable'
          : canva && e.code == ErrorCode.ERROR_CODE_CORE_UNAVAILABLE ? 'Canva: unavailable' : e.message;
      publish(ImportRun(path: run.path, library: library, error: error, drive: drive, canva: canva));
      return null;
    }
  }

  // ------------------------------------------------------------------ the check

  int _checkAttempt = 0;

  String get _session => switch (core) {CoreClient client => client.session, _ => ''};
  bool get filesOnlyWhileLive => kIsWeb && serviceOn(show.air.value);
  bool get supportsAutomaticVisual => core.protocolMinor >= 11 && !show.remoteReadOnly;
  bool get checkFilesNeeded {
    final pl = playlist;
    if (pl == null || show.remoteReadOnly || core.protocolMinor < 10 || core.link.value != Link.ok ||
        !pl.items.any((item) => item.hasMedia() || item.hasPresentation())) {
      return false;
    }
    final run = check.value;
    return run == null || run.kept || checkIsStale(run);
  }

  Map<String, Int64?> _revisions(PlaylistNode pl) => {
    for (final item in pl.items)
      if (item.hasPresentation()) item.presentation.presentationId: show.lib.value.presentations[item.presentation.presentationId]?.revision,
  };

  /// An edit outdates the report. Until the next file check answers, keep what the report found on the
  /// cards that did not change. A missing file then never disappears from Readiness during a service.
  void _keepFindings() {
    final run = check.value, findings = run?.findings, pl = playlist;
    final before = run?.document, after = document;
    if (run == null || findings == null || pl == null || before == null || after == null || run.playlistId != id ||
        run.session != _session || !checkIsStale(run)) {
      return;
    }
    Map<String, (Segment, Item?)> rows(Rundown r) => {
      for (final g in r.segments) ...{g.id: (g, null), for (final card in g.items) card.id: (g, card)},
    };
    final was = rows(before), now = rows(after), revisions = _revisions(pl);
    final oldIds = flat(before).ids, newIds = flat(after).ids;
    final looksChanged = !run.filesOnly && run.displayVersion != show.displayVersion.value;
    final kept = <Finding>[];
    for (final f in findings) {
      final key = oldIds.elementAtOrNull(f.item);
      final (old, current) = (was[key], now[key]);
      if (old == null || current == null || old.$2 != current.$2) continue;
      final song = current.$2?.hasPresentation() == true ? current.$2!.presentation.presentationId : null;
      if (song != null && revisions[song] != run.presentations[song]) continue;
      if ((f.segmentId.isNotEmpty || !f.fromFiles) && old.$1.media != current.$1.media || looksChanged && !f.fromFiles) continue;
      kept.add(f._at(newIds.indexOf(key!)));
    }
    check.value = CheckRun(pl.id, pl.revision, session: run.session, filesOnly: true, displayVersion: show.displayVersion.value,
      presentations: revisions, document: after, findings: kept..sort(_byPlace), slides: run.slides, ms: run.ms, kept: true);
  }

  bool get checkVisualNeeded {
    final run = currentCheck;
    final findings = run?.findings;
    return supportsAutomaticVisual && !visualChecking.value && core.link.value == Link.ok &&
        run != null && findings != null && run.error == null &&
        (run.filesOnly || findings.any((f) => f.kind == FindingKind.mediaReview));
  }

  /// A song finished downloading. The report keeps its other findings and takes the song rows of a new file check.
  Future<void> _musicDownloaded() async {
    bool music(Finding f) => f.kind == FindingKind.musicDownloading || f.kind == FindingKind.musicFailed;
    final run = currentCheck;
    final pl = playlist;
    if (_disposed || run == null || pl == null || run.error != null || !(run.findings?.any(music) ?? false)) return;
    try {
      final r = (await core.request(Request(checkRundownFiles: CheckPlaylist(playlistId: pl.id)),
        timeout: const Duration(seconds: 6))).playlistCheck;
      final rows = _wireRows(pl);
      if (_disposed || !identical(check.value, run) || checkIsStale(run) || r.revision != run.revision ||
          r.findings.any((f) => f.item >= rows.length)) {
        return;
      }
      final songs = [for (final f in r.findings) if (Finding.fromCore(f, item: rows[f.item]) case final found? when music(found)) found];
      check.value = CheckRun(pl.id, pl.revision, session: run.session, filesOnly: run.filesOnly, displayVersion: run.displayVersion,
        presentations: run.presentations, document: run.document, kept: run.kept, slides: run.slides, ms: run.ms,
        findings: [...run.findings!.where((f) => !music(f)), ...songs]..sort(_byPlace));
    } on CoreError {
      // The next finished song tries again.
    }
  }

  static int _byPlace(Finding a, Finding b) => a.item != b.item ? a.item - b.item : (a.slide ?? -1) - (b.slide ?? -1);

  // The core walks a rundown's cards, including cues and notes. flat()
  // adds a row for every segment, even an empty one. A legacy playlist
  // already includes its own header rows in the wire indices.
  List<int> _wireRows(PlaylistNode pl) {
    final rundown = show.lib.value.rundown(pl.id);
    return [for (final (i, item) in pl.items.indexed) if (rundown == null || !item.hasHeader()) i];
  }

  /// An on-demand render check and the automatic file check share the same report.
  Future<void> checkFiles() async {
    if (checkFilesNeeded) await runCheck(filesOnly: true);
  }

  /// Runs the core's check and combines it with spelling suggestions and missing library items.
  Future<void> runCheck({bool keepResult = false, bool filesOnly = false, bool background = false}) async {
    final pl = playlist;
    if (pl == null || show.remoteReadOnly || visualChecking.value) return;
    // The browser never competes with the booth for an offscreen render.
    // A file check stays available while the screens are in use.
    filesOnly = filesOnly || filesOnlyWhileLive;
    final attempt = ++_checkAttempt;
    final revisions = _revisions(pl);
    final checked = document;
    final run = CheckRun(pl.id, pl.revision, session: _session, filesOnly: filesOnly,
      displayVersion: show.displayVersion.value, presentations: revisions);
    final current = currentCheck;
    final previous = (keepResult || current?.kept == true) && current?.findings != null ? current : null;
    final displayed = previous ?? run;
    if (!filesOnly) visualChecking.value = true;
    check.value = displayed;
    try {
      final request = CheckPlaylist(playlistId: pl.id, background: background || kIsWeb);
      final response = await core.request(
        filesOnly ? Request(checkRundownFiles: request) : Request(checkPlaylist: request),
        timeout: Duration(seconds: filesOnly ? 6 : 130),
      );
      if (_checkAttempt != attempt || !identical(check.value, displayed) || checkIsStale(run)) return;
      final r = response.playlistCheck;
      if (!response.hasPlaylistCheck() || r.playlistId != pl.id || r.revision != pl.revision) {
        throw CoreError(ErrorCode.ERROR_CODE_REJECTED, 'the result does not match this rundown');
      }
      final rundown = show.lib.value.rundown(pl.id);
      final rows = _wireRows(pl);
      if (r.findings.any((f) => f.item >= rows.length)) {
        throw CoreError(ErrorCode.ERROR_CODE_REJECTED, 'the result does not match this rundown');
      }
      final out = [for (final f in r.findings) ?Finding.fromCore(f, item: rows[f.item])];
      if (rundown != null) {
        final cards = {for (final segment in rundown.segments) for (final card in segment.items) card.id: card};
        for (final (index, id) in flat(rundown).ids.indexed) {
          final card = cards[id];
          if (card == null) continue;
          if (card.hasPlacement()) {
            final place = card.placement;
            final anchor = cards[place.anchorItemId];
            final slides = place.hasSlideIndex() && anchor?.hasPresentation() == true
                ? (await show.loadDoc(anchor!.presentation.presentationId))?.orderForItem(anchor.presentation) : null;
            if (anchor == null || place.hasSlideIndex() && slides?.elementAtOrNull(place.slideIndex)?.enabled != true) {
              out.add(Finding(FindingKind.planPlacementMissing, index));
            }
          }
        }
      }
      final ids = <String>{};
      for (final (i, it) in pl.items.indexed) {
        if (!it.hasPresentation()) continue;
        final pid = it.presentation.presentationId;
        final summary = show.lib.value.presentations[pid];
        if (summary == null) {
          out.add(Finding(FindingKind.notInLibrary, i, text: itemLabel(it, show.lib.value.presentations)));
        } else if (summary.slides == 0 || it.presentation.hasSlideRange() &&
            (await show.loadDoc(pid))?.orderForItem(it.presentation).any((slide) => slide.enabled) != true) {
          out.add(Finding(FindingKind.empty, i, text: itemLabel(it, show.lib.value.presentations)));
        } else if (!filesOnly) {
          ids.add(pid);
        }
      }
      for (final pid in ids) {
        if (_checkAttempt != attempt || checkIsStale(run)) return;
        final s = (await core.request(Request(getSuggestions: GetSuggestions(presentationId: pid)))).suggestions;
        final cached = show.cachedDoc(pid);
        final Doc d;
        if (cached != null && cached.revision == revisions[pid]) {
          d = cached;
        } else {
          final got = (await core.request(Request(getPresentation: GetPresentation(id: pid)))).presentation;
          d = Doc(got.presentation, got.revision);
        }
        for (final (i, it) in pl.items.indexed) {
          if (!it.hasPresentation() || it.presentation.presentationId != pid) continue;
          final order = d.orderForItem(it.presentation);
          if (!order.any((s) => s.enabled)) {
            if (!out.any((f) => f.item == i && f.kind == FindingKind.empty)) {
              out.add(Finding(FindingKind.empty, i, text: itemLabel(it, show.lib.value.presentations)));
            }
            continue;
          }
          final seen = <String>{};
          for (final c in s.items) {
            final slide = order.where((x) => x.slide.id == c.slideId && x.enabled).firstOrNull;
            // a group played twice shows its slides twice
            if (slide == null || !seen.add('${c.slideId} ${c.rule} ${c.before}')) continue;
            final kind = c.rule.startsWith('scripture.')
                ? FindingKind.scripture
                : c.rule.startsWith('god.')
                ? FindingKind.pronoun
                : FindingKind.spelling;
            out.add(
              Finding(
                kind,
                i,
                slide: slide.index,
                text: kind == FindingKind.scripture ? c.rule.substring(10).toUpperCase() : c.before,
                after: c.after,
              ),
            );
          }
        }
      }
      // The slides are drawn again after the service. Until then their findings hold on cards that did not change.
      if (filesOnly && previous?.kept == true) {
        out.addAll([
          for (final f in previous!.findings!)
            if (!f.fromFiles && !out.any((now) => now.item == f.item && now.text == f.text && f.text.isNotEmpty)) f,
        ]);
      }
      out.sort(_byPlace);
      if (_checkAttempt == attempt && identical(check.value, displayed) && !checkIsStale(run)) {
        check.value = CheckRun(pl.id, pl.revision, session: run.session, filesOnly: filesOnly, displayVersion: run.displayVersion,
          presentations: revisions, document: checked, findings: out, slides: r.slides, ms: r.milliseconds);
      }
    } on CoreError catch (e) {
      if (_checkAttempt != attempt || !identical(check.value, displayed) || checkIsStale(run)) return;
      // A background check yields to Live and will resume when the booth is idle.
      if (background && previous != null && e.code == ErrorCode.ERROR_CODE_CHECK_DEFERRED) return;
      // Keep known broken cards marked until a successful check. A failed
      // attempt cannot confirm the previous score, even on the same revision.
      check.value = CheckRun(pl.id, pl.revision, session: run.session, filesOnly: filesOnly,
        displayVersion: run.displayVersion, presentations: revisions, document: checked, findings: previous?.findings, error: e);
    } finally {
      if (!filesOnly) visualChecking.value = false;
    }
  }

  bool checkIsStale(CheckRun run) => run.playlistId != id || run.session != _session ||
      (!run.filesOnly && run.displayVersion != show.displayVersion.value) ||
      playlist?.revision != run.revision || run.presentations.entries.any(
    (entry) => show.lib.value.presentations[entry.key]?.revision != entry.value,
  );

  /// A successful import and saved card prove its file is present. Keep unrelated results and
  /// recheck any appearance affected by a background replacement.
  bool confirmMediaRepair(CheckRun run, Set<Finding> repaired, List<PlaylistItem> expected, {required bool background}) {
    final pl = playlist;
    final previous = run.findings;
    // The edit itself already replaced the report with the findings of the other cards.
    final latest = check.value;
    if (run.error != null || previous == null || !identical(latest, run) && latest?.kept != true || pl == null || pl.id != run.playlistId ||
        !listEquals(expected, pl.items) ||
        run.presentations.entries.any((e) => show.lib.value.presentations[e.key]?.revision != e.value)) {
      return false;
    }
    final findings = [
      for (final f in previous) if (!repaired.contains(f)) f,
      if (!run.filesOnly && (background || core.protocolMinor >= 21))
        for (final f in repaired)
          Finding(FindingKind.mediaReview, f.item, text: background ? '' : expected[f.item].media.path),
    ]..sort((a, b) => a.item.compareTo(b.item));
    check.value = CheckRun(pl.id, pl.revision, session: run.session, filesOnly: run.filesOnly, displayVersion: run.displayVersion,
      presentations: run.presentations, document: document, findings: findings, slides: run.slides, ms: run.ms);
    return true;
  }

  CheckRun? get currentCheck {
    final run = check.value;
    final link = core.link.value;
    return run == null || checkIsStale(run) || link == Link.lost || link == Link.connecting ? null : run;
  }

  // A service can have spoken announcements, prayers, stage notes and cues.
  // A planning category alone (e.g. Sermon) does not promise a file. Count
  // content that is explicitly expected even before the booth receives it.
  static final _fileName = RegExp(r'\.(?:pdf|pptx?|mp4|mov|mkv|webm|png|jpe?g|webp)$', caseSensitive: false);

  ({int activities, List<Finding> waiting}) get coverage {
    final doc = show.lib.value.rundown(id);
    if (doc == null || doc.archived) return (activities: 0, waiting: const <Finding>[]);
    final waiting = <Finding>[];
    var row = 0, activities = 0;
    for (final segment in doc.segments) {
      row++; // The segment header in flat().
      for (final card in segment.items) {
        final index = row++;
        // Without a code from the gateway, the speaker has nothing to type.
        if (card.hasLaptop() && show.laptopLink.value.$1.isEmpty) waiting.add(Finding(FindingKind.laptopNoCode, index));
        if (card.hasPresentation() || card.hasMedia() || card.hasLaptop()) continue;
        if (card.hasPlaceholder()) {
          if (materials?.uploading(doc, card) == true) continue;
          if (materials?.reserved(doc, card) == true) {
            waiting.add(Finding(FindingKind.waitingForFile, index));
            continue;
          }
          final files = materials?.files(doc, card);
          if (files != null && files.isNotEmpty) {
            waiting.add(Finding(FindingKind.unplacedFile, index, text: files.first.name));
            continue;
          }
          if (card.id.startsWith('upload-') || _fileName.hasMatch(card.placeholder.trim()) ||
              card.hasPlacement() && (card.libraryCategory == 'Media' || card.libraryCategory == 'PPT')) {
            waiting.add(Finding(FindingKind.waitingForFile, index));
            continue;
          }
          if (card.libraryCategory == 'Song' || card.libraryCategory == 'SING') {
            waiting.add(Finding(FindingKind.missingSong, index));
            continue;
          }
        }
        activities++;
      }
    }
    return (activities: activities, waiting: waiting);
  }

  /// One shared file can affect the entire segment. Keep one repair action
  /// in Readiness, and mark each affected card on the storyboard and meter.
  Map<int, Finding> get cardIssues {
    final findings = currentCheck?.findings ?? const <Finding>[];
    final issues = <int, Finding>{};
    for (final f in coverage.waiting) {
      issues[f.item] = f;
    }
    final groups = <String, Finding>{};
    for (final f in findings) {
      if (f.segmentId.isNotEmpty) {
        if (groups[f.segmentId]?.fails != true) groups[f.segmentId] = f;
      } else if (issues[f.item]?.fails != true) {
        issues[f.item] = f;
      }
    }
    if (groups.isNotEmpty) {
      final rundown = show.lib.value.rundown(id);
      var row = 0;
      for (final group in rundown?.segments ?? const <Segment>[]) {
        row++;
        final issue = groups[group.id];
        for (final card in group.items) {
          if (issue != null && (card.hasMedia() || card.hasPresentation()) && issues[row]?.fails != true) {
            issues[row] = issue;
          }
          row++;
        }
      }
    }
    return issues;
  }

  int get openThings => {for (final f in [...?currentCheck?.findings, ...coverage.waiting]) f.thing}.length;

  /// Each checked content item contributes once, at its most serious finding.
  Readiness? get readiness {
    final run = currentCheck;
    final findings = run?.findings;
    final items = playlist?.items;
    if (run == null || run.error != null || run.filesOnly || findings == null || items == null) return null;
    final content = {
      for (final (index, item) in items.indexed)
        if (item.hasMedia() || item.hasPresentation() || item.hasLaptop()) index,
      for (final f in coverage.waiting) f.item,
    };
    if (content.isEmpty) return null;
    final issues = cardIssues;
    final flagged = content.where(issues.containsKey);
    final blocked = flagged.where((i) => issues[i]!.fails);
    final clear = content.length - flagged.length;
    final review = flagged.length - blocked.length;
    return (
      total: content.length,
      clear: clear,
      review: review,
      blocked: blocked.length,
      score: (100 * clear + 50 * review) ~/ content.length,
    );
  }

  /// Shows a finding's slide: its item selected, the preview strip on that slide.
  void jump(Finding f) {
    selectItem(f.item);
    focusSlide.value = f.slide;
    focusFinding.value = f;
  }
}

// U+00C0..U+024F and U+1E00..U+1EFF with their accents taken off ('\u0000': no single letter, kept), as
// engine/src/fold.rs.
const _latin =
    'aaaaaa\u0000ceeeeiiiidnooooo\u0000ouuuuy\u0000\u0000aaaaaa\u0000ceeeeiiiidnooooo\u0000ouuuuy\u0000y'
    'aaaaaaccccccccddddeeeeeeeeeegggggggghhhhiiiiiiiiii\u0000\u0000jjkkkllllllllllnnnnnnnnnoooooo\u0000\u0000rrrrrrssssssssttttttuuuuuuuuuuuuwwyyyzzzzzzs'
    'bbbb\u0000\u0000\u0000\u0000\u0000dddd\u0000\u0000\u0000\u0000ffg\u0000\u0000\u0000ikkl\u0000\u0000nn\u0000oo\u0000\u0000pp\u0000\u0000\u0000\u0000\u0000ttttuu\u0000vyyzz\u0000\u0000\u0000\u0000\u0000\u0000\u0000\u0000\u0000\u0000\u0000\u0000\u0000\u0000\u0000\u0000\u0000\u0000\u0000\u0000\u0000\u0000aaiioouuuuuuuuuu\u0000aaaa\u0000\u0000ggggkkoooo\u0000\u0000j\u0000\u0000\u0000gg\u0000\u0000nnaa\u0000\u0000\u0000\u0000aaaaeeeeiiiioooorrrruuuusstt\u0000\u0000hh\u0000\u0000\u0000\u0000\u0000\u0000aaeeooooooooyy\u0000\u0000\u0000\u0000\u0000\u0000accltsz\u0000\u0000bu\u0000eejj\u0000\u0000rryy';
const _latinMore =
    'aabbbbbbccddddddddddeeeeeeeeeeffgghhhhhhhhhhiiiikkkkkkllllllllmmmmmmnnnnnnnnoooooooopppprrrrrrrrssssssssssttttttttuuuuuuuuuuvvvvwwwwwwwwwwxxxxyyzzzzzzhtwy\u0000\u0000\u0000\u0000\u0000\u0000aaaaaaaaaaaaaaaaaaaaaaaaeeeeeeeeeeeeeeeeiiiioooooooooooooooooooooooouuuuuuuuuuuuuuyyyyyyyy\u0000\u0000\u0000\u0000\u0000\u0000';

int _plain(int c) {
  final folded = c >= 0xC0 && c <= 0x24F ? _latin.codeUnitAt(c - 0xC0) : c >= 0x1E00 && c <= 0x1EFF ? _latinMore.codeUnitAt(c - 0x1E00)
      : c == 0x401 || c == 0x451 ? 0x435 : 0;
  return folded == 0 ? c : folded;
}

final _letter = RegExp(r'\p{L}', unicode: true);

/// [s] folded as the core's search folds it, with where each folded character came from in [s], so
/// a match can be marked in the text as typed. With [e], an apostrophe between two letters reads as a
/// dropped "e", as the core also reads an elision ("s'gala" as "segala").
(String, List<int>) fold(String s, {bool e = false}) {
  final out = StringBuffer();
  final from = <int>[];
  var space = true, letter = false;
  for (var i = 0; i < s.length; i++) {
    final c = _plain(s.codeUnitAt(i));
    if (c >= 0x300 && c <= 0x36F) continue;
    final wasLetter = letter;
    letter = _letter.hasMatch(String.fromCharCode(c));
    if (const [0x27, 0x2019, 0x2018, 0x60, 0xB4, 0x2BC].contains(c)) {
      if (e && wasLetter && i + 1 < s.length && _letter.hasMatch(s[i + 1])) {
        out.write('e');
        from.add(i);
        letter = true;
      }
      continue;
    }
    if (const [0x2D, 0x2010, 0x2011, 0x2013, 0x2014, 0x5F].contains(c) || String.fromCharCode(c).trim().isEmpty) {
      if (!space) {
        out.write(' ');
        from.add(i);
        space = true;
      }
      continue;
    }
    final low = String.fromCharCode(c).toLowerCase();
    out.write(low);
    for (var k = 0; k < low.length; k++) {
      from.add(i);
    }
    space = false;
  }
  var f = out.toString();
  if (f.endsWith(' ')) {
    f = f.substring(0, f.length - 1);
    from.removeLast();
  }
  return (f, from);
}

/// The first lyric line is also the default title for a new song.
String libraryExcerpt(LibraryHit hit, String title) {
  final line = hit.line.trim();
  return line.toLowerCase() == title.trim().toLowerCase() ? '' : line;
}

/// Where [query] matches in [text] (start, end in [text]), the way the core's search matches: as
/// typed, or with the spaces left out from the start of a word ("disiksa" in "di siksa"), with an
/// elision's apostrophe dropped or read as "e" ("segala" in "s'gala").
(int, int)? matchIn(String text, String query) => _matchIn(text, query, false) ?? _matchIn(text, query, true);

(int, int)? _matchIn(String text, String query, bool e) {
  final q = fold(query).$1;
  if (q.isEmpty) return null;
  final (f, from) = fold(text, e: e);
  final at = f.indexOf(q);
  if (at >= 0) return (from[at], from[at + q.length - 1] + 1);
  final qt = q.replaceAll(' ', '');
  final keep = [for (var i = 0; i < f.length; i++) if (f[i] != ' ') i];
  final ft = String.fromCharCodes(keep.map(f.codeUnitAt));
  for (var k = ft.indexOf(qt); k >= 0; k = ft.indexOf(qt, k + 1)) {
    if (keep[k] == 0 || f[keep[k] - 1] == ' ') return (from[keep[k]], from[keep[k + qt.length - 1]] + 1);
  }
  return null;
}
