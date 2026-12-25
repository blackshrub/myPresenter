import 'dart:async';

import 'package:fixnum/fixnum.dart';
import 'package:flutter/foundation.dart';

import '../api/client.dart';
import '../api/saved.dart' show sameSavedValue;
import '../api/pb/api.pb.dart';
import '../platform/recovery.dart';
import 'slides.dart';
import 'verse_pages.dart';

part 'service_timing.dart';
part 'recovery.dart';

/// Timing changes wait for a take. The operator can apply other layers now.
bool segmentLayersChanged(SegmentMedia saved, SegmentMedia live) =>
    saved.hasCountdown() != live.hasCountdown() || saved.countdown != live.countdown ||
    otherSegmentLayersChanged(saved, live);

bool otherSegmentLayersChanged(SegmentMedia saved, SegmentMedia live) =>
    saved.hasLogo() != live.hasLogo() || saved.logo != live.logo ||
    saved.backgroundPath != live.backgroundPath || !listEquals(saved.musicTracks, live.musicTracks) ||
    saved.musicTracks.isNotEmpty && (saved.playMusicOnce != live.playMusicOnce ||
      saved.musicShuffle != live.musicShuffle ||
      (saved.hasMusicCrossfadeMs() ? saved.musicCrossfadeMs : 3000) != (live.hasMusicCrossfadeMs() ? live.musicCrossfadeMs : 3000) ||
      (saved.hasMusicVolumePercent() ? saved.musicVolumePercent : 100) !=
      (live.hasMusicVolumePercent() ? live.musicVolumePercent : 100));

/// What the controller needs from the core; [CoreClient] in the app, a fake in tests.
abstract interface class Core {
  int get protocolMinor;
  String get session;
  ValueListenable<Link> get link;
  ValueListenable<Duration?> get roundTrip;
  Future<Response> live(LiveCommand c);
  Future<Response> request(Request r, {Duration timeout});
}

/// The library as the Snapshot and later events describe it.
@immutable
class Lib {
  const Lib({
    this.presentations = const {},
    this.playlists = const [],
    this.rundowns = const [],
    this.templates = const [],
    this.audio = const [],
    this.screens = const [],
    this.looks = const [],
    this.timers = const [],
    this.stageLayouts = const [],
  });
  final Map<String, PresentationSummary> presentations;
  final List<PlaylistNode> playlists;

  /// Rundowns (archived ones included) and templates (docs/philosophy.md). Live shows a rundown
  /// as a flat list like a playlist: a header item per segment, then its items ([flat]).
  final List<Rundown> rundowns;
  final List<Template> templates;
  final List<PlaylistNode> audio;
  final List<ScreenInfo> screens;

  /// Keep imported BG Only devices in telemetry, out of content destinations.
  List<ScreenInfo> get contentScreens => screens.where((s) => s.name != 'BG Only').toList();

  final List<String> looks, timers, stageLayouts;

  /// Every playlist with items, folders flattened, in library order.
  List<PlaylistNode> get allPlaylists {
    final out = <PlaylistNode>[];
    void walk(Iterable<PlaylistNode> ns) {
      for (final n in ns) {
        if (n.children.isEmpty) out.add(n);
        walk(n.children);
      }
    }

    walk(playlists);
    // the rundowns in use first (by date), then the archive, then playlists of a library before the cutover
    final current = rundowns.where((r) => !r.archived).toList()..sort((a, b) => a.date.compareTo(b.date));
    return [for (final r in [...current, ...rundowns.where((r) => r.archived)]) flat(r).node, ...out];
  }

  /// What to open when nothing is on at the booth and no rundown was open before:
  /// today's rundown or the next one, then the latest past one.
  PlaylistNode? nearest(String today) {
    bool past(Rundown r) => r.date.compareTo(today) < 0;
    final dated = rundowns.where((r) => !r.archived && flat(r).node.items.isNotEmpty).toList()
      ..sort((a, b) => past(a) != past(b) ? (past(a) ? 1 : -1) : past(a) ? b.date.compareTo(a.date) : a.date.compareTo(b.date));
    return dated.isEmpty ? allPlaylists.where((p) => p.items.isNotEmpty).firstOrNull : flat(dated.first).node;
  }

  PlaylistNode? playlist(String? id) {
    if (id == null) return null;
    final r = rundown(id);
    if (r != null) return flat(r).node;
    final t = template(id);
    if (t != null) return flat(templateRundown(t)).node;
    return allPlaylists.where((p) => p.id == id).firstOrNull;
  }

  Rundown? rundown(String? id) => id == null ? null : rundowns.where((r) => r.id == id).firstOrNull;
  Template? template(String? id) => id == null ? null : templates.where((t) => t.id == id).firstOrNull;

  /// Disambiguate the same song, two cards with the same title, and a local
  /// title that differs from the source. Count every row, as in search.
  Map<int, CardPlace> cardPlaces(List<PlaylistItem> items) {
    final titles = <String>{}, repeated = <String>{};
    final songs = <String>{}, reprises = <String>{};
    for (final item in items) {
      if (item.hasHeader()) continue;
      final name = itemLabel(item, presentations);
      if (!titles.add(name)) repeated.add(name);
      if (item.hasPresentation()) {
        final id = item.presentation.presentationId;
        if (!songs.add(id)) reprises.add(id);
      }
    }
    final places = <int, CardPlace>{};
    var segment = '';
    var position = 0;
    for (final (index, item) in items.indexed) {
      if (item.hasHeader()) {
        segment = item.header.trim();
        position = 0;
        continue;
      }
      position++;
      final name = itemLabel(item, presentations);
      final alias = name == itemSourceLabel(item, presentations) ? null : name;
      if (alias != null || repeated.contains(name) || item.hasPresentation() && reprises.contains(item.presentation.presentationId)) {
        places[index] = (alias: alias, segment: segment, position: position);
      }
    }
    return places;
  }

  /// Follow the card ID when a planner moves it while the editor is open.
  CardPlace? cardContext(String planId, String itemId) {
    final tpl = template(planId);
    final plan = tpl == null ? rundown(planId) : templateRundown(tpl);
    if (plan == null) return null;
    final f = flat(plan);
    final index = f.ids.indexOf(itemId);
    return index < 0 ? null : cardPlaces(f.node.items)[index];
  }
}

typedef ScriptureFormat = ({bool numbers, bool translation});
const plainScripture = (numbers: false, translation: false);

typedef CardPlace = ({String? alias, String segment, int position});

/// A rundown as Live reads it: one list with a header item per segment, and beside it each entry's id
/// (the segment's id on a header, the item's id on an item).
typedef FlatRundown = ({PlaylistNode node, List<String> ids, Rundown rundown});
var _flat = Expando<FlatRundown>();

const _monthsEn = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _monthsId = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
var _months = _monthsEn;

/// [MpApp] passes the operator's language. [flat] keeps names with a date in them, so it starts again.
void setDateLanguage(String language) {
  final months = language == 'id' ? _monthsId : _monthsEn;
  if (identical(months, _months)) return;
  _months = months;
  _flat = Expando();
}

/// Day first in both languages, as the church writes it.
String operatorDate(DateTime d) => '${operatorDay(d)} ${d.year}';
String operatorDay(DateTime d) => '${d.day} ${_months[d.month - 1]}';

String rundownDate(Rundown r) {
  final d = DateTime.tryParse(r.date);
  return d == null ? '' : operatorDate(d);
}

/// Keep repeated services on the same date distinguishable in both pickers.
String rundownSchedule(Rundown r) {
  String hour(int minute) => '${(minute ~/ 60).toString().padLeft(2, '0')}:${(minute % 60).toString().padLeft(2, '0')}';
  final date = rundownDate(r);
  if (!r.hasStartMinute()) return date;
  var time = hour(r.startMinute);
  if (r.hasTargetEndMinute()) {
    time += '–${hour(r.targetEndMinute)}';
    if (r.targetEndMinute <= r.startMinute) time += ' (+1)';
  }
  return [if (date.isNotEmpty) date, time].join(' · ');
}

String rundownTitle(Rundown r) {
  final date = rundownSchedule(r);
  return date.isEmpty ? r.name : '${r.name} · $date';
}

// A title from the planner or operator is local to one use. Keep it beside the
// read-only projection so a rename never changes an edit or an undo payload.
final _serviceTitles = Expando<String>();

/// Use the same order as myPlan: local title, current library name, saved name.
String itemLabel(PlaylistItem it, [Map<String, PresentationSummary>? library]) =>
    _serviceTitles[it] ?? itemSourceLabel(it, library);

/// The linked file or presentation keeps its name when a card gets a title.
String itemSourceLabel(PlaylistItem it, [Map<String, PresentationSummary>? library]) {
  if (it.hasPresentation()) {
    final name = library?[it.presentation.presentationId]?.name;
    if (name != null && name.trim().isNotEmpty) return name;
  }
  return switch (it.whichKind()) {
    PlaylistItem_Kind.presentation => it.presentation.name,
    PlaylistItem_Kind.media => it.media.name,
    PlaylistItem_Kind.header => it.header,
    PlaylistItem_Kind.placeholder => it.placeholder,
    PlaylistItem_Kind.cue => it.cue,
    PlaylistItem_Kind.stageNote => it.stageNote,
    PlaylistItem_Kind.laptop => it.laptop,
    PlaylistItem_Kind.notSet => '',
  };
}

PlaylistItem playlistItemOf(Item it) {
  final item = (switch (it.whichKind()) {
    Item_Kind.presentation => PlaylistItem(presentation: it.presentation),
    Item_Kind.media => PlaylistItem(media: it.media),
    Item_Kind.cue => PlaylistItem(cue: it.cue),
    Item_Kind.stageNote => PlaylistItem(stageNote: it.stageNote),
    Item_Kind.laptop => PlaylistItem(laptop: it.laptop),
    Item_Kind.placeholder || Item_Kind.notSet => PlaylistItem(placeholder: it.placeholder),
  })..operatorNote = it.operatorNote;
  final title = it.planningTitle.trim();
  if (title.isNotEmpty) _serviceTitles[item] = title;
  return item;
}

/// Show the clip the audience is watching. Only carry over its card title
/// while the card still points at the same file.
PlaylistItem playingItemOf(PlaylistItem saved, MediaItem playing) {
  final current = PlaylistItem(media: playing);
  if (saved.media.path == playing.path) _serviceTitles[current] = _serviceTitles[saved];
  return current;
}

FlatRundown flat(Rundown r) => _flat[r] ??= () {
  final items = <PlaylistItem>[], ids = <String>[];
  for (final g in r.segments) {
    items.add(PlaylistItem(header: g.name));
    ids.add(g.id);
    for (final it in g.items) {
      items.add(playlistItemOf(it));
      ids.add(it.id);
    }
  }
  return (node: PlaylistNode(id: r.id, name: rundownTitle(r), revision: r.revision, items: items), ids: ids, rundown: r);
}();

/// A template as a rundown reads: the same shape, every item from the template, so the storyboard and
/// its edits treat both alike.
Rundown templateRundown(Template tpl) => _tplRundown[tpl] ??= Rundown(
  id: tpl.id,
  name: tpl.name,
  revision: tpl.revision,
  segments: [
    for (final g in tpl.segments)
      Segment(
        id: g.id,
        name: g.name,
        receives: g.receives,
        media: g.hasMedia() ? g.media.deepCopy() : null,
        items: [for (final it in g.items) it.deepCopy()..level = ItemLevel.ITEM_LEVEL_TEMPLATE],
      ),
  ],
);
final _tplRundown = Expando<Rundown>();

/// The template a rundown-shaped edit of it stands for.
Template templateOf(Rundown r) => Template(
  id: r.id,
  name: r.name,
  segments: [
    for (final g in r.segments)
      Segment(id: g.id, name: g.name, receives: g.receives, media: g.hasMedia() ? g.media.deepCopy() : null, items: [for (final it in g.items) it.deepCopy()..clearLevel()]),
  ],
);

/// The rundown [flat] after [ops] on its list, as an EditRundown replaces it: headers start segments
/// (kept by id, with what they receive), items keep their id and level, new ones have none.
Rundown rundownAfter(FlatRundown f, List<PlaylistOp> ops, {Item? restore}) {
  final items = [...f.node.items];
  final ids = [...f.ids];
  for (final op in ops) {
    switch (op.whichOp()) {
      case PlaylistOp_Op.insert:
        final at = op.insert.index.clamp(0, items.length);
        items.insert(at, op.insert.item);
        ids.insert(at, restore?.id ?? '');
      case PlaylistOp_Op.remove:
        if (op.remove < items.length) {
          items.removeAt(op.remove);
          ids.removeAt(op.remove);
        }
      case PlaylistOp_Op.move:
        if (op.move.from < items.length) {
          final it = items.removeAt(op.move.from), id = ids.removeAt(op.move.from);
          final to = op.move.to.clamp(0, items.length);
          items.insert(to, it);
          ids.insert(to, id);
        }
      case PlaylistOp_Op.set:
        if (op.set.index < items.length) items[op.set.index] = op.set.item;
      case PlaylistOp_Op.rename || PlaylistOp_Op.notSet:
        break;
    }
  }
  final segs = {for (final g in f.rundown.segments) g.id: g};
  final olds = {for (final g in f.rundown.segments) for (final it in g.items) it.id: it};
  if (restore != null) olds[restore.id] = restore;
  final out = f.rundown.deepCopy()..segments.clear();
  for (final o in ops.where((o) => o.hasRename())) {
    out.name = o.rename;
  }
  Segment? seg;
  for (final (i, it) in items.indexed) {
    if (it.hasHeader()) {
      final old = segs[ids[i]];
      seg = (old?.deepCopy() ?? Segment(id: ids[i]))
        ..name = it.header
        ..items.clear();
      out.segments.add(seg);
      continue;
    }
    if (seg == null) out.segments.add(seg = Segment());
    final old = olds[ids[i]];
    final item = old?.deepCopy() ?? Item(id: ids[i], operatorNote: it.operatorNote);
    switch (it.whichKind()) {
      case PlaylistItem_Kind.presentation:
        item.presentation = it.presentation;
      case PlaylistItem_Kind.media:
        item.media = it.media;
      case PlaylistItem_Kind.cue:
        item.cue = it.cue;
      case PlaylistItem_Kind.stageNote:
        item.stageNote = it.stageNote;
      case PlaylistItem_Kind.laptop:
        item.laptop = it.laptop;
      case _:
        item.placeholder = it.placeholder;
    }
    seg.items.add(item);
  }
  return out;
}

/// A remote may only step from the confirmed page of this particular airing.
/// The booth computes both neighbours after applying the card's slide range.
typedef DeckPage = ({
  String token, String presentation, int index, int count, int? previous, int? next,
  RundownTarget? expected,
  int page, int pages, bool phoneConnected, bool phoneWaiting,
});

/// What is on air, from telemetry. Changes only when the operator (or a slide action) changes something,
/// never per frame, so widgets that depend on it rebuild a few times a minute.
@immutable
class Air {
  const Air({
    this.sessionLive = false,
    this.presentationId = '',
    this.slide,
    this.slides = 0,
    this.playlist,
    this.item,
    this.look,
    this.background,
    this.props = const [],
    this.graphic,
    this.message,
    this.audio,
    this.stage = const {},
    this.arrangement,
    this.groupOrder = const [],
    this.slideRange,
    this.playingMedia,
    this.preview,
    this.mediaFailed = false,
    this.stageAfterClear = false,
    this.deckBoundary = false,
    this.deckCopyId = '',
    this.revisedSlide,
    this.onAirRevision,
    this.stageTimer = false,
    this.segmentOverlay = false,
    this.segmentBackground = false,
    this.segmentMusic = false,
    this.lookAuto = false,
    this.lookPicked = false,
    this.kind = ContentKind.CONTENT_KIND_UNSPECIFIED,
    this.stageAuto = const {},
    this.stagePicked = const {},
  });

  factory Air.from(Telemetry t) => Air(
    sessionLive: t.segment.hasRunStarted() && !t.segment.runEnded,
    presentationId: t.presentationId,
    slide: t.hasSlide() ? t.slide : null,
    slides: t.slides,
    playlist: t.hasPlaylist() ? t.playlist : null,
    item: t.hasPlaylistItem() ? t.playlistItem : null,
    look: t.hasLook() ? t.look : null,
    background: t.hasBackground() ? t.background : null,
    props: List.unmodifiable(t.props),
    graphic: t.hasGraphic() ? t.graphic : null,
    message: t.hasStageMessage() ? t.stageMessage : null,
    audio: t.hasAudio() ? t.audio : null,
    stage: Map.unmodifiable({for (final s in t.stageLayouts) s.screenId: s.layout}),
    arrangement: t.hasArrangement() ? t.arrangement : null,
    groupOrder: List.unmodifiable(t.groupOrder),
    slideRange: t.hasSlideRange() ? t.slideRange : null,
    preview: t.hasCuePreview() ? t.cuePreview : null,
    playingMedia: t.hasPlayingMedia() ? t.playingMedia : null,
    mediaFailed: t.mediaFailed,
    stageAfterClear: t.stageAfterClear,
    deckBoundary: t.deckBoundary,
    deckCopyId: t.deckCopyId,
    revisedSlide: t.hasRevisedSlide() ? t.revisedSlide : null,
    onAirRevision: t.hasOnAirRevision() ? t.onAirRevision : null,
    stageTimer: t.hasStageTimer(),
    segmentOverlay: t.segment.countdownVisible || t.segment.logoVisible,
    segmentBackground: t.segment.backgroundVisible,
    segmentMusic: t.segment.musicActive,
    lookAuto: t.lookAuto,
    lookPicked: t.lookPicked,
    kind: t.kind,
    stageAuto: Set.unmodifiable({for (final s in t.stageLayouts) if (s.auto) s.screenId}),
    stagePicked: Set.unmodifiable({for (final s in t.stageLayouts) if (s.picked) s.screenId}),
  );

  /// The same with the live item at [item] (a playlist edit moved it).
  Air withItem(int? item) => withPlace(playlist, item);

  /// The same in [playlist] (a rundown's id) at [item].
  Air withPlace(String? playlist, int? item) => Air(
    sessionLive: sessionLive,
    presentationId: presentationId,
    slide: slide,
    slides: slides,
    playlist: playlist,
    item: item,
    look: look,
    background: background,
    props: props,
    graphic: graphic,
    message: message,
    audio: audio,
    stage: stage,
    arrangement: arrangement,
    groupOrder: groupOrder,
    slideRange: slideRange,
    preview: preview,
    playingMedia: playingMedia,
    mediaFailed: mediaFailed,
    stageAfterClear: stageAfterClear,
    deckBoundary: deckBoundary,
    deckCopyId: deckCopyId,
    revisedSlide: revisedSlide,
    onAirRevision: onAirRevision,
    stageTimer: stageTimer,
    segmentOverlay: segmentOverlay,
    segmentBackground: segmentBackground,
    segmentMusic: segmentMusic,
    lookAuto: lookAuto,
    lookPicked: lookPicked,
    kind: kind,
    stageAuto: stageAuto,
    stagePicked: stagePicked,
  );

  final String presentationId;
  final int? slide;
  final int slides;
  final String? playlist;
  final int? item;
  final String? look, background, message, audio;
  final List<String> props;
  final LiveGraphic? graphic;
  final Map<String, String> stage;

  /// The arrangement the live item plays in (absent: its presentation's selected one).
  final String? arrangement;
  final List<String> groupOrder;
  final SlideRange? slideRange;
  final MediaItem? playingMedia;
  final CuePreview? preview;
  final bool mediaFailed;

  // F2 clears only the slide. Keep the actual layer flags, never the timer
  // ticks or configured assets, in Air so safety controls rebuild on changes.
  final bool stageAfterClear, stageTimer, segmentOverlay, segmentBackground, segmentMusic;
  final bool deckBoundary;
  final String deckCopyId;
  final int? revisedSlide;
  final Int64? onAirRevision;

  /// Index in the saved order for editing or a new take. [slide] belongs
  /// to the frame on air and can precede a newly inserted page.
  int? get savedSlide => slide == null ? null : revisedSlide ?? slide;
  bool get segmentOnAir => segmentOverlay || segmentBackground || segmentMusic;

  /// The look follows what the slides show ([kind]); the operator picked it (it holds until the next
  /// item or Auto). The same per stage screen id.
  final bool lookAuto, lookPicked;
  final ContentKind kind;
  final Set<String> stageAuto, stagePicked;

  // Clearing outputs does not release the rundown or its speaker sessions.
  final bool sessionLive;
  bool get serviceActive => sessionLive || active;

  bool get active => (slide != null && presentationId.isNotEmpty) || background != null || props.isNotEmpty || graphic != null ||
      message != null || audio != null || segmentOnAir || stageAfterClear || stageTimer;

  bool has(Layer l) => switch (l) {
    Layer.LAYER_SLIDE => slide != null && presentationId.isNotEmpty,
    Layer.LAYER_BACKGROUND => background != null || segmentBackground,
    Layer.LAYER_PROPS => props.isNotEmpty || graphic != null,
    Layer.LAYER_MESSAGES => message != null,
    Layer.LAYER_AUDIO => audio != null || segmentMusic,
    // Before the first cue, the core can already show a clock on stage.
    // F1 clears that standby frame without treating it as an active service.
    _ => active || slide != null,
  };

  @override
  bool operator ==(Object other) =>
      other is Air &&
      other.sessionLive == sessionLive &&
      other.presentationId == presentationId &&
      other.slide == slide &&
      other.slides == slides &&
      other.playlist == playlist &&
      other.item == item &&
      other.look == look &&
      other.background == background &&
      other.message == message &&
      other.audio == audio &&
      other.arrangement == arrangement &&
      listEquals(other.groupOrder, groupOrder) &&
      other.slideRange == slideRange &&
      other.preview == preview && other.playingMedia == playingMedia &&
      other.mediaFailed == mediaFailed &&
      other.stageAfterClear == stageAfterClear &&
      other.deckBoundary == deckBoundary &&
      other.deckCopyId == deckCopyId &&
      other.revisedSlide == revisedSlide &&
      other.onAirRevision == onAirRevision &&
      other.stageTimer == stageTimer &&
      other.segmentOverlay == segmentOverlay &&
      other.segmentBackground == segmentBackground &&
      other.segmentMusic == segmentMusic &&
      other.lookAuto == lookAuto &&
      other.lookPicked == lookPicked &&
      other.kind == kind &&
      setEquals(other.stageAuto, stageAuto) &&
      setEquals(other.stagePicked, stagePicked) &&
      listEquals(other.props, props) &&
      other.graphic == graphic &&
      mapEquals(other.stage, stage);

  @override
  int get hashCode => Object.hash(presentationId, slide, item, look, background, message, audio);
}

/// When the slide on air goes on by itself (its completion): whole seconds left, or after its video.
@immutable
class Advance {
  const Advance({this.seconds, this.afterVideo = false});
  final int? seconds;
  final bool afterVideo;

  @override
  bool operator ==(Object other) => other is Advance && other.seconds == seconds && other.afterVideo == afterVideo;
  @override
  int get hashCode => Object.hash(seconds, afterVideo);
}

/// A timer as the readout shows it: whole seconds, so a running timer rebuilds its row once a second
/// although telemetry arrives every frame.
@immutable
class TimerView {
  const TimerView(this.name, this.seconds, this.running);
  final String name;

  /// Seconds left, rounded up; negative when over.
  final int seconds;
  final bool running;

  @override
  bool operator ==(Object other) => other is TimerView && other.name == name && other.seconds == seconds && other.running == running;
  @override
  int get hashCode => Object.hash(name, seconds, running);
}

/// What sounds now, for the audio area: changes once a second while a track plays (whole seconds).
@immutable
class AudioView {
  const AudioView({
    this.track,
    this.elapsed = 0,
    this.duration = 0,
    this.videos = const [],
    this.device = '',
    this.deviceOk = true,
    this.status = '',
    this.unheard = false,
  });
  final String? track;
  final int elapsed, duration;
  final List<String> videos;

  /// The configured output device ("default" or a name; empty: none) and whether it plays.
  final String device;
  final bool deviceOk;
  final String status;

  /// Something sounds, but the booth has no output device and no screen carries the sound.
  final bool unheard;

  bool get sounding => track != null || videos.isNotEmpty;
  bool get deviceMissing => device.isNotEmpty && !deviceOk;
  /// The speaker's laptop has no file name to show.
  bool get laptop => videos.isNotEmpty && videos.first.endsWith('laptop:');

  @override
  bool operator ==(Object other) =>
      other is AudioView &&
      other.track == track &&
      other.elapsed == elapsed &&
      other.duration == duration &&
      listEquals(other.videos, videos) &&
      other.device == device &&
      other.deviceOk == deviceOk &&
      other.status == status &&
      other.unheard == unheard;
  @override
  int get hashCode => Object.hash(track, elapsed, duration, device, deviceOk, status, unheard);
}

/// A slide the UI can send: what it puts on air and the commands that do it.
@immutable
class Target {
  const Target(this.presentationId, this.index, this.commands, {this.item});
  final String presentationId;
  final int index;

  /// The playlist item it belongs to, when it comes from the playlist.
  final int? item;
  final List<LiveCommand> commands;

  RundownTarget? get expected => commands.isNotEmpty && commands.first.hasExpected() ? commands.first.expected : null;
  Target withItem(int i, {RundownTarget? refreshed}) => Target(presentationId, index, [
    for (final cmd in commands)
      if (cmd.hasGoItem()) goItem(i)
      else if (cmd.hasGoSlide() && cmd.goSlide.hasItem()) (cmd.deepCopy()..goSlide.item = i)
      else if (refreshed != null && cmd.hasExpected()) (cmd.deepCopy()..expected = refreshed)
      else cmd,
  ], item: i);
  bool isSlide(String id, int? i, {required int? item}) => this.item == item &&
      (presentationId.isEmpty && item != null || presentationId == id && index == i);

  @override
  bool operator ==(Object other) => other is Target && other.presentationId == presentationId && other.index == index &&
      other.item == item && other.expected == expected;
  @override
  int get hashCode => Object.hash(presentationId, index, item, expected);
}

/// A presentation document with its slides in playing order.
class Doc {
  Doc(this.presentation, this.revision) : order = slidesInOrder(presentation);
  final Presentation presentation;
  final Int64 revision;
  final List<SlideRef> order;
  final _orders = <String, List<SlideRef>>{};

  /// The slides in a playlist item's arrangement (null: the selected one), as the core plays them.
  List<SlideRef> orderFor(String? arrangement, [List<String> groups = const [], SlideRange? range]) {
    var slides = groups.isNotEmpty ? slidesInOrder(presentation, arrangement, groups)
        : arrangement == null ? order : _orders.putIfAbsent(arrangement, () => slidesInOrder(presentation, arrangement));
    if (range == null) return slides;
    if (range.verses.isNotEmpty) return VersePages.paginate(slides, range.verses);
    // Like the booth's source_page, number a single group of pictures
    // before applying the card's order and inclusive range. Built pages
    // already carry the physical page number in their slide labels.
    final pages = (presentation.hasDeck() || presentation.library == 'PPT') &&
        presentation.groups.length == 1 && presentation.arrangements.isEmpty &&
        groups.isEmpty && slides.firstOrNull?.deckPosition == null ? slides.length : null;
    if (range.slideOrder.isNotEmpty) {
      final byId = {for (final ref in slides) ref.slide.id: ref};
      slides = [
        for (final id in range.slideOrder) ?byId.remove(id),
        ...byId.values,
      ];
    }
    final first = range.hasFirstSlideId() ? slides.indexWhere((s) => s.slide.id == range.firstSlideId) : 0;
    final end = range.hasLastSlideId() ? slides.lastIndexWhere((s) => s.slide.id == range.lastSlideId) + 1 : slides.length;
    if (first < 0 || first >= end) return const [];
    return [for (var i = first; i < end; i++) slides[i].atIndex(i - first, sourcePages: pages)];
  }

  List<SlideRef> orderForItem(PresentationItem item) => orderFor(
    item.hasArrangement() ? item.arrangement : null,
    item.groupOrder,
    item.hasSlideRange() ? item.slideRange : null,
  );
}

/// Where item [i] of a playlist is after [ops] (null: it was removed), as the core keeps its live item.
int? itemAfter(int? i, Iterable<PlaylistOp> ops) {
  for (final op in ops) {
    if (i == null) return null;
    switch (op.whichOp()) {
      case PlaylistOp_Op.insert:
        if (op.insert.index <= i) i++;
      case PlaylistOp_Op.remove:
        if (op.remove == i) return null;
        if (op.remove < i) i--;
      case PlaylistOp_Op.move:
        final (from, to) = (op.move.from, op.move.to);
        if (from == i) {
          i = to;
        } else if (from < i && to >= i) {
          i--;
        } else if (from > i && to <= i) {
          i++;
        }
      default:
        break;
    }
  }
  return i;
}

enum Note {
  slideCleared,
  mediaCleared,
  propsCleared,
  audioStopped,
  messageHidden,
  allCleared,
  lookChanged,
  lookAuto,
  timerReset,
  nothingToUndo,
  notSent,
  updateChanged,
  editUnconfirmed,
  refused,
  waiting,
  scriptureAdded,
  corrected,
  songSaved,
  planAdded,
  planRemoved,
  planLiveItem,
  planChanged,
  fileSyncReserved,
  graphicChanged,
  planRestoreGone,
  planAlreadyRestored,
  planRestored,
  helpDone,
  slideRemote,

  /// An editor's own sentence (arg), with Undo through onUndo.
  editor,
}

/// One line in the status bar's message area: past tense, with Undo where it applies.
@immutable
class StatusNote {
  const StatusNote(
    this.note, {
    this.arg = '',
    this.undo = false,
    this.count = 0,
    this.presentationId = '',
    this.revision = 0,
    this.corrections = const [],
    this.onUndo,
  });
  final Note note;
  final String arg;
  final bool undo;

  /// For [Note.corrected]: how many, in which presentation (at which revision), and the correction ids
  /// that Undo gives back.
  final int count;
  /// Also identifies the prepared passage for [Note.scriptureAdded].
  final String presentationId;
  final int revision;
  final List<Int64> corrections;

  /// What Undo does for this note instead of the core's undo (Plan puts a removed item back).
  final Future<void> Function()? onUndo;
  bool get error => note == Note.notSent || note == Note.updateChanged || note == Note.editUnconfirmed || note == Note.refused || note == Note.planLiveItem ||
      note == Note.planChanged || note == Note.graphicChanged || note == Note.planRestoreGone;
}

LiveCommand goSlide(String id, int index) => LiveCommand(goSlide: GoSlide(presentationId: id, index: index));
LiveCommand goItem(int index) => LiveCommand(goItem: index);

/// A local view of a card while its saved sequence travels to the booth.
class _SongSequence {
  _SongSequence(this.plan, this.card, this.item, this.baseRevision);
  final String plan, card;
  final PresentationItem item;
  final Int64 baseRevision;
  final accepted = Completer<bool>();

  bool matches(Air air) => air.presentationId == item.presentationId &&
      (air.arrangement ?? '') == item.arrangement && listEquals(air.groupOrder, item.groupOrder);
}

/// The core is the only writer of what is on air. Telemetry drives the monitors.
class ShowController {
  ShowController(this.core, {this.recovery, this.onUpdateAccepted}) {
    // The "press Space" instruction belongs to the prepared verse. It
    // expires when it is sent, replaced or removed, even from a second UI.
    cue.addListener(() {
      final current = note.value;
      if (current?.note == Note.scriptureAdded && current?.presentationId != cue.value?.presentationId) {
        _dismissNote();
      }
    });
  }
  final Core core;
  final EditRecovery? recovery;
  final Future<void> Function()? onUpdateAccepted;

  /// In a remote workspace, cached cues stay visible while the controls wait for a connection.
  bool get remoteReadOnly => core is CoreClient && (core as CoreClient).readOnly;

  bool get boothConnected => core.link.value == Link.ok || core.link.value == Link.slow;

  /// A lost reply may follow a committed edit. Reconnection replays the
  /// library before the first telemetry marks the booth connected again.
  /// Read the result by stable ID. Never replay a command, especially Live.
  Future<bool> editConfirmed(CoreError error, bool Function(Lib) stored) async =>
      await boothReconnected(error) && stored(lib.value);

  Future<bool> boothReconnected(CoreError error) async {
    if (error.code != ErrorCode.ERROR_CODE_CORE_UNAVAILABLE) return false;
    if (!boothConnected) {
      final ready = Completer<void>();
      void check() {
        if (boothConnected && !ready.isCompleted) ready.complete();
      }
      core.link.addListener(check);
      try {
        await ready.future.timeout(const Duration(seconds: 3), onTimeout: () {});
      } finally {
        core.link.removeListener(check);
      }
    }
    return boothConnected;
  }

  // A library summary identifies a revision, not its author or contents.
  // Another operator can save at exactly the revision we were expecting.
  Future<Presentation?> confirmedPresentation(Presentation draft, Int64 revision, {CoreError? lost}) async {
    bool arrived(Lib current) => current.presentations[draft.id]?.revision == revision;
    if (lost != null && !await editConfirmed(lost, arrived)) return null;
    if (!boothConnected || !arrived(lib.value)) return null;
    final reply = await core.request(Request(getPresentation: GetPresentation(id: draft.id)));
    if (!reply.hasPresentation() || reply.presentation.revision != revision ||
        !arrived(lib.value) || !sameSavedValue(draft, reply.presentation.presentation)) {
      return null;
    }
    return reply.presentation.presentation;
  }

  bool get liveControlsAvailable => !remoteReadOnly && (!kIsWeb || boothConnected);

  final lib = ValueNotifier<Lib>(const Lib());
  final displayVersion = ValueNotifier<int>(0);
  // A batch import can commit many files in one go. Only open media pickers
  // need a fresh listing, and the event itself contains no file paths.
  final mediaVersion = ValueNotifier<int>(0);
  Timer? _mediaRefresh;

  /// True from the core's first Snapshot on; never false again (a reconnect does not count as a start).
  final ready = ValueNotifier<bool>(false);
  // A snapshot describes the library. Only telemetry tells us which service is active.
  bool _awaitingPosition = false;
  ({String id, Future<bool> result})? _selecting;
  final air = ValueNotifier<Air>(const Air());
  final songOrderVersion = ValueNotifier(0);
  _SongSequence? _sequence;
  ({Air frame, int slide})? _movedLyric;
  bool receivingCanva(String id) =>
      id.length == 39 && id.startsWith('canva-p') && !lib.value.presentations.containsKey(id);

  final canvaChecks = ValueNotifier<Map<String, CanvaSync>>(const {});
  /// YouTube songs the booth still downloads for upcoming rundowns.
  final musicDownloads = ValueNotifier<int>(0);
  final deckPage = ValueNotifier<DeckPage?>(null);
  final liveSegment = ValueNotifier<SegmentState?>(null);
  /// The speaker's laptop input (core::laptop): its code, page and connection.
  final laptop = ValueNotifier<LaptopStatus?>(null);
  /// Its code and state alone, for Readiness and rundown rows: they change far less often than [laptop].
  final laptopLink = ValueNotifier<(String, LaptopState)>(('', LaptopState.LAPTOP_STATE_WAITING));
  final liveSeconds = ValueNotifier<int?>(null);
  final serviceClock = ValueNotifier<({int second, int elapsed})?>(null);

  /// How long each visit of a segment took in this run. The booth sends only the segment on air.
  final _segmentTime = <(String, double), int>{};
  (String, double)? _timedRun;

  /// The seconds a segment was on air in this run. Null: this window did not see it.
  int? segmentSpent(String? id) {
    final visits = _segmentTime.entries.where((e) => e.key.$1 == id);
    return visits.isEmpty ? null : visits.fold<int>(0, (all, e) => all + e.value);
  }

  /// When each card of this service went on air last, and its new length.
  final _cardTime = <(String, String), (double, int?)>{};

  void _keepSegmentTime(Telemetry t) {
    final at = t.segment;
    if (!t.hasSegment() || !at.hasRunStarted() || at.runEnded || at.started <= 0 || t.time < at.started) return;
    final run = (at.rundownId, at.runStarted);
    if (_timedRun != run) {
      _timedRun = run;
      _segmentTime.clear();
      _cardTime.clear();
    }
    _segmentTime[(at.segmentId, at.started)] = (t.time - at.started).floor();
    if (at.itemId.isNotEmpty) _cardTime[(at.segmentId, at.itemId)] = (at.itemStarted, at.hasEstimatedSeconds() ? at.estimatedSeconds : null);
  }
  final boothClock = ValueNotifier<int?>(null);
  int boothWallMs = 0;
  int? _boothOffsetMinutes;

  int? get boothSecond => boothConnected ? boothClock.value : null;

  /// Only for the time of day, never the date. A booth and its browser can
  /// be on different days. Old cores do not send the booth clock.
  DateTime boothTimeOfDay(int epochMs) {
    final offset = _boothOffsetMinutes;
    if (offset == null) return DateTime.fromMillisecondsSinceEpoch(epochMs);
    return DateTime.fromMillisecondsSinceEpoch(epochMs + offset * 60000, isUtc: true);
  }
  final skipped = ValueNotifier<Set<String>>(const {});
  final timers = ValueNotifier<List<TimerView>>(const []);
  final stageTimer = ValueNotifier<StageTimerState?>(null);
  bool get supportsStageTimer => core.protocolMinor >= 32;

  /// The slide on air goes on by itself (null: it does not). Changes once a second.
  final advance = ValueNotifier<Advance?>(null);
  final outputs = ValueNotifier<List<OutputState>>(const []);
  final hiddenOutputs = ValueNotifier<Set<String>>(const {});
  /// Screens other than Stage show the standby picture (F7).
  final standby = ValueNotifier<bool>(false);
  /// Standby shows the logo from Settings, not black. Telemetry carries it, so the Web knows it too.
  final standbyLogo = ValueNotifier<bool>(false);

  /// F3 took the background off the card on air. One more press puts it back.
  final backgroundOff = ValueNotifier<bool>(false);
  final changingOutputs = ValueNotifier<Set<String>>(const {});
  final audio = ValueNotifier<AudioView>(const AudioView());

  /// Output peaks in dBFS (left, right), about 10 times a second: the highest peak of each window, so
  /// short peaks between updates still show.
  final meter = ValueNotifier<(double, double)>((-120, -120));

  /// A sample reached full scale; stays set until the operator clicks it away.
  final clip = ValueNotifier<bool>(false);
  final _meterClock = Stopwatch();
  var _peakL = -120.0, _peakR = -120.0;

  /// Bumped whenever a presentation document arrives or changes.
  final docsVersion = ValueNotifier<int>(0);
  final _docs = <String, Doc>{};
  // Pin only the document used by the booth. The library cache can move
  // ahead of Live when lyrics are approved for the next take.
  Doc? _onAirDoc;
  final _fetching = <String, Future<void>>{};
  final _refresh = <String>{};
  int _opening = 0;
  String? editingRundown;
  static const _maxRecent = 64;

  // Keep on-air and selected documents available even when the operator
  // browses hundreds of other songs or decks during the same session.
  void _cache(String id, Doc document) {
    final a = air.value;
    if (a.presentationId == id && a.onAirRevision == document.revision) _onAirDoc = document;
    _docs.remove(id);
    _docs[id] = document;
    if (_docs.length <= _maxRecent) return;
    final keep = <String?>{
      id, air.value.presentationId, viewedId, temp.value, cue.value?.presentationId, pending.value?.presentationId,
      for (final plan in [playlist, lib.value.playlist(editingRundown)])
        if (plan != null) for (final item in plan.items)
          if (item.hasPresentation()) item.presentation.presentationId,
    };
    final excess = _docs.length - _maxRecent;
    final unused = _docs.keys.where((key) => !keep.contains(key)).take(excess).toList();
    for (final key in unused) {
      _docs.remove(key);
    }
  }

  /// The playlist the operator works from (the core's selected playlist once chosen).
  final playlistId = ValueNotifier<String?>(null);

  /// The item whose slides the grid shows. Browsing never cues.
  final viewed = ValueNotifier<int?>(null);

  /// An explicit return also reveals the current slide inside a long document.
  /// Ordinary telemetry must leave a manually scrolled view alone.
  final revealLive = ValueNotifier(0);

  /// What the operator made next without sending it (Enter, Ctrl+Down, or a click in "click cues").
  final cue = ValueNotifier<Target?>(null);

  /// The last target sent and not yet shown on air.
  final pending = ValueNotifier<Target?>(null);

  /// True once [pending] has waited 150 ms: the tile then shows the grey "sent" frame.
  final sentShowing = ValueNotifier<bool>(false);
  final note = ValueNotifier<StatusNote?>(null);
  StatusNote? _takeHint;
  bool get showingTakeHint => _takeHint != null && identical(_takeHint, note.value);

  /// A downloaded version "Restart to update" starts; empty: none.
  final updateReady = ValueNotifier<String>('');
  final updateChecking = ValueNotifier<bool?>(null);
  final updatePercent = ValueNotifier<int?>(null);
  final installingUpdate = ValueNotifier<String?>(null);
  bool _applyingUpdate = false;

  /// Done marks: the items of the shown rundown that went live in this run, and the run itself
  /// ("Service 2 today"). shortcut: kept here from the live position while the core reports no
  /// RundownProgress for playlists; read Telemetry.progress once rundowns are wired.
  final done = ValueNotifier<Set<int>>(const {});

  /// Elapsed time and duration in milliseconds from the booth, including trim.
  /// A short clip can finish between whole seconds.
  final video = ValueNotifier<(int, int)?>(null);
  final run = ValueNotifier<int>(1);
  final resumeOffer = ValueNotifier<Rundown?>(null);
  final graphicDraft = ValueNotifier<LiveGraphic?>(null);
  final graphicBusy = ValueNotifier(false);

  Future<bool> takeGraphic(LiveGraphic draft) async {
    if (graphicBusy.value || !boothConnected || !liveControlsAvailable || core.protocolMinor < 49 ||
        draft.top && core.protocolMinor < 50 ||
        !lib.value.screens.any((s) => s.id == draft.screenId && !s.stage) ||
        hiddenOutputs.value.contains(draft.screenId)) { return false; }
    final copy = draft.deepCopy()..clearTakeId();
    final before = graphicDraft.value, session = librarySession.value;
    graphicBusy.value = true;
    try {
      final accepted = await _send([LiveCommand(prop: Prop(on: true, graphic: copy))]);
      if (!accepted || librarySession.value != session) return false;
      if (identical(graphicDraft.value, before)) graphicDraft.value = copy;
      return true;
    } finally {
      graphicBusy.value = false;
    }
  }

  Future<bool> hideGraphic(LiveGraphic active) async {
    if (graphicBusy.value || !boothConnected || !liveControlsAvailable || core.protocolMinor < 50 ||
        active.takeId.isEmpty || air.value.graphic != active) {
      return false;
    }
    graphicBusy.value = true;
    try {
      return await _send([LiveCommand(prop: Prop(on: false, graphic: active.deepCopy()))]);
    } finally {
      graphicBusy.value = false;
    }
  }

  /// Operator setting: a click on a slide cues it instead of sending it (owner default: off).
  bool clickCues = false;

  /// The Edit workspace's editor follows the presentation it has open (corrections, Undo).
  void Function(PresentationChanged)? onPresentationChanged;
  void Function(bool restarted)? onLibrarySync;
  final librarySession = ValueNotifier<String?>(null);

  void _checkSession(String? session) {
    if (librarySession.value != session) {
      throw CoreError(ErrorCode.ERROR_CODE_STALE_REVISION, 'The booth changed.');
    }
  }

  /// System health (ui/lib/health) takes the core's reports.
  void Function(HealthReport)? onHealth;

  Timer? _noteTimer, _sentTimer;
  var _answered = false;
  Int64? _takeFrame, _frameDuringTake;
  int _sendSequence = 0;
  Int64? _sentPosition;
  int? _lastSlide;

  /// The slide that was on air before the slide layer was cleared (Next shows it again).
  int? get lastSlide => air.value.revisedSlide ?? _lastSlide;

  /// Read a card's slide count and arrangement without fetching the whole rundown.
  Doc? cachedDoc(String id) => _docs[id];

  /// A client that joined after an edit might have only the new words.
  /// In that case the picture is authoritative and we have no text fallback.
  SlideRef? get onAirSlide {
    final a = air.value, index = a.slide;
    if (index == null) return null;
    final document = _onAirDoc ?? doc(a.presentationId);
    if (document == null || document.presentation.id != a.presentationId ||
        a.onAirRevision != null && document.revision != a.onAirRevision ||
        a.onAirRevision == null && a.revisedSlide != null) {
      return null;
    }
    return document.orderFor(a.arrangement, a.groupOrder, a.slideRange).elementAtOrNull(index);
  }

  Doc? doc(String id) {
    // Standalone media is a synthetic slide owned by the cue, with no library document to fetch.
    if (id.startsWith('media-item:')) return null;
    if (id.isEmpty) return null;
    final d = _docs[id];
    if (d == null) {
      _fetch(id);
    } else if (_docs.length >= _maxRecent) {
      _docs.remove(id);
      _docs[id] = d;
    }
    return d;
  }

  Future<Doc?> loadDoc(String id) async {
    if (id.isEmpty) return null;
    final loaded = doc(id);
    if (loaded != null) return loaded;
    await _fetch(id);
    return _docs[id];
  }

  Future<void> _fetch(String id) => _fetching[id] ??= _load(id).whenComplete(() {
    _fetching.remove(id);
  });

  // Events and replies share a connection. A change can arrive while the
  // first copy is loading, before there is an entry in the document cache.
  Future<void> _load(String id) async {
    do {
      _refresh.remove(id);
      try {
        final r = await core.request(Request(getPresentation: GetPresentation(id: id)));
        if (!_refresh.contains(id) && r.hasPresentation() && r.presentation.presentation.id == id) {
          _cache(id, Doc(r.presentation.presentation, r.presentation.revision));
          docsVersion.value++;
        }
      } on CoreError {
        // Browsing a missing item must not interrupt the service.
      }
    } while (_refresh.remove(id) && lib.value.presentations.containsKey(id));
  }

  void _invalidate(String id, Int64 revision) {
    if (_fetching.containsKey(id)) _refresh.add(id);
    final old = _docs[id];
    if (old == null || old.revision == revision) return;
    _docs.remove(id);
    _fetch(id);
  }

  PlaylistNode? get playlist => lib.value.playlist(playlistId.value);

  String? presentationOf(int? item) {
    final items = playlist?.items;
    if (item == null || items == null || item >= items.length) return null;
    final it = items[item];
    return it.hasPresentation() && it.presentation.hasPresentationId() ? it.presentation.presentationId : null;
  }

  /// Where the core is in the playlist on screen: the live item, or the item that was live before a
  /// presentation from outside the playlist went on air (Next after it goes on from there).
  int? get place => air.value.playlist == playlistId.value ? air.value.item : null;

  // Selecting a service restores its cursor. The previous service can still
  // own the output, even when both use the same item and presentation IDs.
  String? get _livePlaylist {
    final id = liveSegment.value?.rundownId;
    return id != null && id.isNotEmpty ? id : air.value.playlist;
  }

  bool get _holdingOtherService => _livePlaylist != air.value.playlist;

  int? livePositionFor(String? id) {
    if (id == null || id != _livePlaylist) return null;
    if (id == air.value.playlist) return air.value.item;
    final plan = lib.value.rundown(id);
    final card = liveSegment.value?.itemId;
    if (plan == null || card == null || card.isEmpty) return null;
    final index = flat(plan).ids.indexOf(card);
    return index < 0 ? null : index;
  }

  // The core keeps the removed card's ordinal, excluding segment headers.
  // Never give its replacement the LIVE tally while the old picture remains.
  ({String id, int? ordinal})? _removedCard;

  /// Where to start looking for upcoming cards and Stage notes. A client
  /// joining after a removal cannot reconstruct the slot from the old ID.
  int? get _positionAfterLive {
    final current = place;
    if (current != null) return current + 1;
    final removed = _removedCard;
    if (removed == null) return 0;
    if (removed.ordinal == null) return null;
    final items = playlist?.items ?? const <PlaylistItem>[];
    for (int i = 0, ordinal = 0; i < items.length; i++) {
      if (!items[i].hasHeader() && ordinal++ == removed.ordinal) return i;
    }
    return items.length;
  }

  /// The card still owns the picture on air, but the operator is looking
  /// at a revised file. Only the booth knows whether the pages correspond.
  String? get revisedDeck {
    final a = air.value, i = place;
    if (i == null || _holdingOtherService || a.presentationId.isEmpty || tempLive) return null;
    final id = presentationOf(i);
    if (id == null || id.isEmpty || id == a.presentationId) return null;
    if (id == a.deckCopyId) return id;
    final segment = liveSegment.value;
    if (segment == null || segment.rundownId != playlistId.value ||
        _flatShown?.ids.elementAtOrNull(i) != segment.itemId ||
        !isPresentationDeck(a.presentationId) || !isPresentationDeck(id)) {
      return null;
    }
    return id;
  }

  bool get needsDeckPage {
    final revised = revisedDeck;
    return revised != null && revised != air.value.deckCopyId;
  }

  /// The live item: [place] while its own presentation (or media) is the one on air.
  int? get liveItem {
    final i = livePositionFor(playlistId.value), items = playlist?.items;
    if (i == null || items == null || i >= items.length) return null;
    final a = air.value.presentationId;
    // The saved position survives a restart. The live cue does not.
    if (a.isEmpty && core.protocolMinor >= 22 && liveSegment.value == null &&
        air.value.playingMedia == null && lib.value.rundown(playlistId.value) != null) {
      return null;
    }
    return items[i].hasMedia() || items[i].hasLaptop() || a.isEmpty || presentationOf(i) == a || revisedDeck != null ? i : null;
  }

  /// A clear retains [liveItem] for Space and for edit protection. A tally
  /// only marks the card whose content is still present on the output.
  int? get onAirItem => onAirItemFor(playlistId.value);

  int? onAirItemFor(String? id) {
    final i = id == playlistId.value ? liveItem : livePositionFor(id);
    if (i == null || tempLive) return null;
    final it = lib.value.playlist(id)?.items.elementAtOrNull(i);
    if (it == null) return null;
    if (it.hasMedia() && !it.media.standalone) return air.value.background == null ? null : i;
    return air.value.slide == null ? null : i;
  }

  /// Editing a different rundown never transfers the Live transport to it.
  /// A saved position, a detached library slide or a lost link has no tally.
  Rundown? get onAirRundown {
    final a = air.value;
    if (!boothConnected || !a.active || tempLive) return null;
    final id = _livePlaylist;
    if (onAirItemFor(id) == null && !a.segmentOnAir) return null;
    return lib.value.rundown(id);
  }

  /// A library presentation opened from Ctrl+K that is not in the playlist: Show lists it as "Not in
  /// playlist" after the live item, and the grid shows it while [viewed] is null. The core plays it
  /// with GoSlide and keeps its [place], so Next after its last slide goes on with the playlist.
  final temp = ValueNotifier<String?>(null);

  bool get viewingTemp => temp.value != null && viewed.value == null;
  bool get tempLive => temp.value != null && air.value.presentationId == temp.value;

  /// The grid shows what is on air.
  bool get viewingLive => viewed.value == null ? (temp.value == null || tempLive) : viewed.value == liveItem || hostsVerse;

  /// The panel with verses is open beside a presentation.
  bool versesBeside = false;

  /// The presentation in the centre while a verse from beside it is on air: the verse goes back to it.
  bool get hostsVerse => versesBeside && viewed.value != null && viewed.value != liveItem && _readingReturn?.item == viewed.value;

  /// The row of a card in the open rundown.
  int? rowOf(String card) {
    final row = _flatShown?.ids.indexOf(card) ?? -1;
    return row < 0 ? null : row;
  }

  /// The Bible readings in the segment of [row].
  List<int> readingsNear(int row) {
    final segment = segmentOf(row)?.id;
    return [for (final (i, item) in (playlist?.items ?? const <PlaylistItem>[]).indexed)
      if (item.hasPresentation() && lib.value.presentations[item.presentation.presentationId]?.library == 'Ayat' &&
          segmentOf(i)?.id == segment) i];
  }

  /// The presentation the grid shows.
  String get viewedId => presentationOf(viewed.value) ?? (viewingTemp ? temp.value! : air.value.presentationId);

  /// The temporary item's first slide, as Space sends it: nothing reaches the screens before that.
  Target? get tempTarget {
    final id = temp.value;
    if (id == null) return null;
    final first = orderOf(null, id).where((s) => s.enabled).firstOrNull?.index ?? 0;
    return Target(id, first, [goSlide(id, first)]);
  }

  /// Ctrl+K on a library presentation: an item of the playlist on screen is cued as that item; any other
  /// opens as the temporary item with its first slide cued. Either way nothing goes on air until Space.
  Future<void> openPresentation(String id) async {
    final sequence = ++_opening;
    final items = playlist?.items ?? const <PlaylistItem>[];
    final i = Iterable.generate(items.length).where((i) => presentationOf(i) == id && playable(i)).firstOrNull;
    if (i != null) return cueItem(i);
    final plan = playlistId.value, prepared = cue.value;
    final result = await loadDoc(id);
    if (_opening != sequence || plan != playlistId.value || prepared != cue.value || result == null) return;
    temp.value = id;
    viewed.value = null;
    cue.value = tempTarget;
  }

  void cueTemp() {
    if (temp.value == null) return;
    viewed.value = null;
    cue.value = tempTarget;
  }

  void _dropTemp() {
    final id = temp.value;
    temp.value = null;
    if (cue.value?.presentationId == id && cue.value?.item == null) cue.value = null;
    if (viewed.value == null) viewed.value = liveItem;
  }

  /// The arrangement item [i] of the playlist on screen plays in (null: its presentation's selected one).
  String? arrangementOf(int? i) {
    final items = playlist?.items;
    if (i == null || items == null || i >= items.length || !items[i].hasPresentation()) return null;
    final p = items[i].presentation;
    return p.hasArrangement() ? p.arrangement : null;
  }

  /// Presentation [id]'s slides in the order they play in item [item] (the live item when null and
  /// [id] is on air); empty until the document has arrived.
  List<SlideRef> orderOf(int? item, String id) {
    final d = doc(id);
    if (d == null) return const [];
    final a = air.value;
    if ((item == null || item == liveItem) && id == a.presentationId) return d.orderFor(a.arrangement, a.groupOrder, a.slideRange);
    final playlistItems = playlist?.items;
    final card = item != null && item >= 0 ? playlistItems?.elementAtOrNull(item) : null;
    return card != null && card.hasPresentation() ? d.orderForItem(card.presentation) : d.order;
  }

  /// Show the operator's new sequence immediately. The monitors still follow
  /// telemetry. A slide index from the new sequence is valid only after Save.
  Future<void> saveSongOrder(Rundown plan, String card, PresentationItem order) async {
    if (plan.id != playlistId.value) {
      await editRundown(plan);
      return;
    }
    final change = _SongSequence(plan.id, card, order, plan.revision);
    _sequence = change;
    songOrderVersion.value++;
    var ok = false;
    try {
      await editRundown(plan);
      ok = true;
    } finally {
      change.accepted.complete(ok);
      if (identical(_sequence, change) &&
          (!ok || !_showingChange(liveItem, air.value.presentationId) || change.matches(air.value))) {
        _endOrderChange();
      }
    }
  }

  void _endOrderChange() {
    if (_sequence == null) return;
    _sequence = null;
    songOrderVersion.value++;
  }

  bool _showingChange(int? index, String song) {
    return index != null && index >= 0 && _sequence != null &&
        pendingSongOrder(playlistId.value, _flatShown?.ids.elementAtOrNull(index), song) != null;
  }

  /// Read-only preview for this card. Other uses of the same song keep their own order.
  PresentationItem? pendingSongOrder(String? plan, String? card, String song) {
    final change = _sequence;
    return change != null && change.plan == plan && change.card == card && change.item.presentationId == song
        ? change.item : null;
  }

  // The operator selects a saved page. Monitors and the displayed text
  // continue to use the order confirmed for the frame on air.
  List<SlideRef> gridOrder(int? item, String song) {
    if (_showingChange(item, song)) return doc(song)?.orderForItem(_sequence!.item) ?? const [];
    final a = air.value;
    if (a.revisedSlide != null && item != null && item == liveItem && a.presentationId == song) {
      final card = playlist?.items.elementAtOrNull(item);
      if (card != null && card.hasPresentation() && card.presentation.presentationId == song) {
        return doc(song)?.orderForItem(card.presentation) ?? const [];
      }
    }
    return orderOf(item, song);
  }

  /// Preserve the ordinal of a repeated lyric, even after a long verse moves before it.
  int? get gridLiveSlide {
    final a = air.value, moved = _movedLyric;
    if (a.slide != null && a.revisedSlide != null) return a.revisedSlide;
    final index = moved != null && identical(moved.frame, a) ? moved.slide : a.slide;
    if (index == null || !_showingChange(liveItem, a.presentationId)) return index;
    return _occurrence(orderOf(liveItem, a.presentationId), index, gridOrder(liveItem, a.presentationId));
  }

  static int? _occurrence(List<SlideRef> old, int index, List<SlideRef> updated) {
    final id = old.elementAtOrNull(index)?.slide.id;
    if (id == null) return null;
    final n = old.take(index).where((ref) => ref.slide.id == id).length;
    return updated.where((ref) => ref.slide.id == id).take(n + 1).lastOrNull?.index;
  }

  // A structural lyric event contains the entire saved song. Use it directly:
  // dropping the old cache entry first would empty the grid for a round trip.
  bool _acceptSong(PresentationChanged change) {
    if (change.ops.length != 1 || !change.ops.first.hasReplace()) return false;
    final song = change.ops.first.replace, id = change.id;
    if (song.id != id || !const {'Song', 'SING'}.contains(song.library)) return false;
    final previous = _docs[id];
    if (previous == null || previous.revision >= change.revision) return false;
    final nextDoc = Doc(song, change.revision);
    final a = air.value;
    final active = identical(_movedLyric?.frame, a) ? _movedLyric?.slide : a.savedSlide;
    if (a.presentationId == id && active != null) {
      final before = previous.orderFor(a.arrangement, a.groupOrder, a.slideRange);
      final after = nextDoc.orderFor(a.arrangement, a.groupOrder, a.slideRange);
      if (before.length != after.length && a.slides != after.length) {
        final moved = _occurrence(before, active, after);
        if (moved != null) _movedLyric = (frame: a, slide: moved);
      }
    }
    final prepared = cue.value;
    if (prepared != null && prepared.presentationId == id) {
      final card = prepared.item == null ? null : playlist?.items.elementAtOrNull(prepared.item!)?.presentation;
      List<SlideRef> order(Doc doc) => card == null ? doc.order : doc.orderForItem(card);
      final after = order(nextDoc);
      final at = _occurrence(order(previous), prepared.index, after);
      cue.value = at == null || !after[at].enabled ? null : slideTarget(prepared.item, id, at);
    }
    if (_fetching.containsKey(id)) _refresh.add(id);
    _cache(id, nextDoc);
    docsVersion.value++;
    return true;
  }

  // ------------------------------------------------------------------ from the core

  void onSnapshot(Snapshot s) {
    _endOrderChange();
    _movedLyric = null;
    _resetReading();
    // Revision numbers are local to the core process. A new process can
    // report revision 1 for a document that changed while we were away.
    final session = core is CoreClient ? (core as CoreClient).session : null;
    final restarted = librarySession.value != null && session != librarySession.value;
    librarySession.value = session;
    if (restarted) {
      resumeOffer.value = null;
      graphicDraft.value = null;
      cue.value = null;
      skipped.value = const {};
      // Undo belongs to the process that confirmed the action. Screen IDs
      // and document revisions can be reused by a different booth session.
      _dismissNote();
      outputs.value = const [];
      hiddenOutputs.value = const {};
      standby.value = false;
      standbyLogo.value = false;
      backgroundOff.value = false;
      changingOutputs.value = const {};
      updateReady.value = '';
      updateChecking.value = null;
      updatePercent.value = null;
      audio.value = const AudioView();
      _meterClock.stop();
      _peakL = _peakR = -120;
      meter.value = (-120, -120);
      clip.value = false;
      // The new library can arrive before the first output report. The
      // previous process cannot confirm a Live badge or a page to resume.
      _docs.clear();
      _onAirDoc = null;
      _lastSlide = null;
      _removedCard = null;
      air.value = const Air();
      advance.value = null;
      video.value = null;
      timers.value = const [];
      done.value = const {};
      run.value = 1;
    }
    final before = _flatShown;
    _selecting = null;
    final previous = before == null ? playlist : null;
    _opening++;
    _settled();
    _refresh.addAll(_fetching.keys);
    deckPage.value = null;
    canvaChecks.value = const {};
    liveSegment.value = null;
    laptop.value = null;
    laptopLink.value = ('', LaptopState.LAPTOP_STATE_WAITING);
    liveSeconds.value = null;
    _boothOffsetMinutes = null;
    boothClock.value = null;
    serviceClock.value = null;
    skipped.value = const {};
    stageTimer.value = null;
    _mediaRefresh?.cancel();
    mediaVersion.value++;
    displayVersion.value++;
    lib.value = Lib(
      presentations: {for (final p in s.presentations) p.id: p},
      playlists: s.playlists,
      rundowns: s.rundowns,
      templates: s.templates,
      audio: s.audioPlaylists,
      screens: s.screens,
      looks: s.looks,
      timers: s.timers,
      stageLayouts: s.stageLayouts,
    );
    // A new web connection must learn the document's image paths again
    // before the first thumbnail request, even when the revision is unchanged.
    final web = core is CoreClient && (core as CoreClient).webPreviews;
    _docs.removeWhere((id, d) => lib.value.presentations[id]?.revision != d.revision ||
        web && (d.presentation.hasDeck() || d.presentation.library.toLowerCase() == 'ppt' ||
            d.order.any((slide) => slide.pageImage != null)));
    if (temp.value != null && !lib.value.presentations.containsKey(temp.value)) _dropTemp();
    docsVersion.value++;
    final wasReady = ready.value;
    ready.value = true;
    final keep = lib.value.playlist(playlistId.value);
    _awaitingPosition = restarted || !wasReady || keep == null;
    if (keep == null) {
      final last = recovery?.lastRundown;
      final opened = lib.value.rundown(last)?.archived == true ? null : lib.value.playlist(last);
      _show(lib.value.playlist(air.value.playlist)?.id ?? opened?.id ??
          lib.value.nearest(DateTime.now().toIso8601String().substring(0, 10))?.id);
    } else {
      if (before != null) {
        _remapRundown(before, _flatShown);
      } else if (previous != null && !listEquals(previous.items, keep.items)) {
        // Old playlists have no stable card IDs for an unseen sequence of edits.
        cue.value = null;
        viewed.value = _firstPlayable(-1, 1);
      }
      _prefetch();
    }
    _checkRecoveryDocument();
    if (wasReady) onLibrarySync?.call(restarted);
  }

  void onEvent(Event e) {
    switch (e.whichKind()) {
      case Event_Kind.presentationChanged:
        final c = e.presentationChanged;
        final l = lib.value;
        if (c.hasSummary()) lib.value = _withSummary(l, c.summary);
        _noteCorrections(c);
        onPresentationChanged?.call(c);
        if (!_acceptSong(c)) _invalidate(c.id, c.revision);
      case Event_Kind.presentationRemoved:
        final l = lib.value;
        final id = e.presentationRemoved.id;
        if (_fetching.containsKey(id)) _refresh.add(id);
        if (_docs.remove(id) != null) docsVersion.value++;
        if (cue.value?.presentationId == id) cue.value = null;
        if (pending.value?.presentationId == id) _settled();
        if (temp.value == id) _dropTemp();
        lib.value = _copy(l, presentations: Map.of(l.presentations)..remove(e.presentationRemoved.id));
      case Event_Kind.playlistChanged:
        _applyPlaylist(e.playlistChanged);
      case Event_Kind.lookRenamed:
        displayVersion.value++;
        final r = e.lookRenamed;
        final l = lib.value;
        lib.value = _copy(l, looks: [for (final x in l.looks) x == r.from ? r.to : x]);
        for (final p in r.presentations) {
          _invalidate(p.id, p.revision);
        }
      case Event_Kind.health:
        onHealth?.call(e.health);
      case Event_Kind.stageLayoutRenamed:
        displayVersion.value++;
        final r = e.stageLayoutRenamed;
        final l = lib.value;
        lib.value = _copy(l, stageLayouts: [for (final x in l.stageLayouts) x == r.from ? r.to : x]);
        for (final p in r.presentations) {
          _invalidate(p.id, p.revision);
        }
      case Event_Kind.rundownChanged:
        _applyRundown(e.rundownChanged);
      case Event_Kind.templateChanged:
        final c = e.templateChanged;
        final l = lib.value;
        lib.value = _copy(l, templates: [
          for (final t in l.templates) if (t.id != c.id) t,
          if (c.hasTemplate()) c.template,
        ]);
      case Event_Kind.displayConfigurationChanged:
        displayVersion.value++;
      case Event_Kind.mediaShelfChanged:
        _mediaRefresh?.cancel();
        _mediaRefresh = Timer(const Duration(milliseconds: 200), () => mediaVersion.value++);
      case Event_Kind.live:
        // Repeating the same slide may leave every telemetry field
        // unchanged. Only the booth's confirmed take retires this hint.
        if (e.live.hasSlideChanged() && showingTakeHint) _dismissNote();
      case Event_Kind.notSet:
        break; // the live state comes with telemetry
    }
  }

  Lib _copy(
    Lib l, {
    Map<String, PresentationSummary>? presentations,
    List<PlaylistNode>? playlists,
    List<Rundown>? rundowns,
    List<Template>? templates,
    List<String>? looks,
    List<String>? stageLayouts,
  }) => Lib(
    presentations: presentations ?? l.presentations,
    playlists: playlists ?? l.playlists,
    rundowns: rundowns ?? l.rundowns,
    templates: templates ?? l.templates,
    audio: l.audio,
    screens: l.screens,
    looks: looks ?? l.looks,
    timers: l.timers,
    stageLayouts: stageLayouts ?? l.stageLayouts,
  );

  Lib _withSummary(Lib l, PresentationSummary s) => _copy(l, presentations: {...l.presentations, s.id: s});

  /// A rundown replaced (an edit here or elsewhere, a template change) or deleted. Indexes into the
  /// shown list follow their item by id, so the live, viewed, cued and sent items stay what they were.
  void _applyRundown(RundownChanged c) {
    final l = lib.value;
    final shown = playlistId.value == c.id ? l.rundown(c.id) : null;
    final before = shown == null ? null : flat(shown);
    lib.value = _copy(l, rundowns: [
      for (final r in l.rundowns) if (r.id != c.id) r,
      if (c.hasRundown()) c.rundown,
    ]);
    _checkRecoveryDocument();
    if (before == null) return;
    _remapRundown(before, _flatShown);
    if (!c.hasRundown()) {
      // Do not send a Live selection command for a document removed in Edit.
      _show(lib.value.playlist(air.value.playlist)?.id ?? lib.value.rundowns.where((r) => !r.archived).firstOrNull?.id);
    }
    _prefetch();
  }

  void _remapRundown(FlatRundown before, FlatRundown? after) {
    final positions = {for (final (i, id) in (after?.ids ?? const <String>[]).indexed) id: i};
    int? map(int? i) => i == null ? null : positions[before.ids.elementAtOrNull(i)];
    if (air.value.playlist == before.rundown.id) {
      final index = air.value.item;
      final moved = map(index) ?? positions[_removedCard?.id];
      if (moved != null || after == null) {
        _removedCard = null;
      } else if (index != null && index < before.ids.length) {
        _removedCard = (id: before.ids[index], ordinal: before.node.items.take(index).where((it) => !it.hasHeader()).length);
      }
      air.value = air.value.withItem(moved);
    }
    done.value = {for (final i in done.value) ?map(i)};
    if (!viewingTemp) {
      viewed.value = map(viewed.value) ?? liveItem ?? (air.value.active ? null : _firstPlayable(-1, 1));
    }
    _remapTargets(before.node.items, map);
  }

  // A removed cue is not a temporary library slide. A reused card ID can
  // also point to a new file or a different song arrangement after sync.
  void _remapTargets(List<PlaylistItem> before, int? Function(int?) map) {
    Target? moved(Target? t) {
      final index = t?.item;
      if (index == null) return t;
      final i = map(index);
      if (i == null || !playable(i)) return null;
      final was = before.elementAtOrNull(index);
      final now = playlist!.items[i];
      if (was == null || was.whichKind() != now.whichKind()) return null;
      if (now.hasMedia() && was.media.path != now.media.path) return null;
      if (now.hasPresentation()) {
        final a = was.presentation, b = now.presentation;
        if (a.presentationId != b.presentationId || a.arrangement != b.arrangement ||
            !listEquals(a.groupOrder, b.groupOrder) || a.slideRange != b.slideRange) {
          return null;
        }
      }
      final expected = t!.expected;
      // Reordering a card or saving its layout leaves the prepared page
      // valid. Never promote a command already waiting for a reply.
      final plan = _flatShown?.rundown;
      return t.withItem(i, refreshed: identical(t, cue.value) && expected != null && plan?.id == expected.rundownId
          ? (expected.deepCopy()..revision = plan!.revision) : null);
    }

    cue.value = moved(cue.value);
    final sent = moved(pending.value);
    if (pending.value != null && sent == null) {
      _settled();
    } else {
      pending.value = sent;
    }
  }

  /// The shown rundown, when it is one (else a playlist of a library before the cutover).
  FlatRundown? get _flatShown {
    final r = lib.value.rundown(playlistId.value);
    return r == null ? null : flat(r);
  }

  Segment? segmentOf(int? index) {
    final shown = _flatShown;
    if (shown == null || index == null) return null;
    final id = shown.ids.elementAtOrNull(index);
    return shown.rundown.segments.where((g) => g.items.any((i) => i.id == id)).firstOrNull;
  }

  RundownTarget? _expected(Rundown plan, [String? presentation]) {
    if (core.protocolMinor < 50) return null;
    final summary = lib.value.presentations[presentation];
    return RundownTarget(
      rundownId: plan.id, revision: plan.revision, run: run.value,
      presentationId: summary?.id, presentationRevision: summary?.revision,
    );
  }

  /// Item [i] by id in a rundown, by index in a playlist.
  LiveCommand _goItem(int i) {
    final f = _flatShown;
    return f == null || i >= f.ids.length ? goItem(i) :
        LiveCommand(goItemId: f.ids[i], expected: _expected(f.rundown, presentationOf(i)));
  }

  /// A slide of item [item]: in a rundown the slide names its item, so one command takes both.
  LiveCommand _goSlide(String id, int index, int? item) {
    final f = _flatShown;
    if (item == null) return goSlide(id, index);
    if (f == null) {
      return item == liveItem ? goSlide(id, index)
          : LiveCommand(goSlide: GoSlide(presentationId: id, index: index, item: item));
    }
    if (item < 0 || item >= f.ids.length) return goSlide(id, index);
    return LiveCommand(goSlide: GoSlide(presentationId: id, index: index, itemId: f.ids[item]),
        expected: _expected(f.rundown, id));
  }

  void _applyPlaylist(PlaylistChanged c) {
    final l = lib.value;
    final node = l.playlist(c.id);
    if (node == null) return;
    final copy = node.deepCopy()..revision = c.revision;
    for (final op in c.ops) {
      switch (op.whichOp()) {
        case PlaylistOp_Op.rename:
          copy.name = op.rename;
        case PlaylistOp_Op.insert:
          copy.items.insert(op.insert.index.clamp(0, copy.items.length), op.insert.item);
        case PlaylistOp_Op.remove:
          if (op.remove < copy.items.length) copy.items.removeAt(op.remove);
        case PlaylistOp_Op.move:
          if (op.move.from < copy.items.length) {
            final it = copy.items.removeAt(op.move.from);
            copy.items.insert(op.move.to.clamp(0, copy.items.length), it);
          }
        case PlaylistOp_Op.set:
          if (op.set.index < copy.items.length) copy.items[op.set.index] = op.set.item;
        case PlaylistOp_Op.notSet:
          break;
      }
    }
    // The core keeps its live item through the edit (cue::playlist_edited); so do the indexes here.
    if (air.value.playlist == c.id) air.value = air.value.withItem(itemAfter(air.value.item, c.ops));
    if (playlistId.value == c.id) {
      done.value = {for (final i in done.value) ?itemAfter(i, c.ops)};
      if (!viewingTemp) viewed.value = itemAfter(viewed.value, c.ops) ?? liveItem;
    }
    List<PlaylistNode> swap(List<PlaylistNode> ns) => [
      for (final n in ns)
        n.id == c.id ? copy : (n.children.isEmpty ? n : (n.deepCopy()..children.clear()..children.addAll(swap(n.children)))),
    ];
    lib.value = _copy(l, playlists: swap(l.playlists));
    if (playlistId.value == c.id) _remapTargets(node.items, (i) => itemAfter(i, c.ops));
    _prefetch();
  }

  void onTelemetry(Telemetry t) {
    final before = air.value;
    boothWallMs = t.wallClockMs.toInt();
    if (t.hasBoothSecond() && t.wallClockMs > 0 && boothClock.value != t.boothSecond) {
      // The clock and epoch are sampled separately, sometimes across a
      // second boundary. A time zone offset has whole-minute precision.
      final utc = t.wallClockMs.toInt() ~/ 1000 % 86400;
      _boothOffsetMinutes = ((t.boothSecond - utc) / 60).round();
    }
    boothClock.value = t.hasBoothSecond() ? t.boothSecond : null;
    liveSegment.value = t.hasSegment() ? t.segment : null;
    final connecting = laptopLink.value.$2 != LaptopState.LAPTOP_STATE_CONNECTED;
    laptop.value = t.hasLaptop() ? t.laptop : null;
    laptopLink.value = (t.laptop.code, t.laptop.state);
    // The code on Stage has done its job once the laptop connects (LaptopConnect shows it there).
    final host = Uri.tryParse(t.laptop.url)?.host ?? '';
    if (connecting && t.laptop.state == LaptopState.LAPTOP_STATE_CONNECTED && liveControlsAvailable && host.isNotEmpty &&
        t.laptop.code.isNotEmpty && t.stageMessage.contains(t.laptop.code) && t.stageMessage.contains(host)) {
      unawaited(stageMessage(null));
    }
    liveSeconds.value = t.segment.hasRunStarted() && !t.segment.runEnded
        ? (t.time - t.segment.runStarted).floor().clamp(0, 1 << 30) : null;
    serviceClock.value = t.hasBoothSecond() && t.hasSegment() && t.segment.itemId.isNotEmpty &&
        t.progress.itemId == t.segment.itemId && t.rundown == t.segment.rundownId
        ? (second: t.boothSecond, elapsed: (t.time - t.segment.itemStarted).floor().clamp(0, 1 << 30))
        : null;
    _keepSegmentTime(t);
    var now = Air.from(t);
    final r = t.hasRundown() ? lib.value.rundown(t.rundown) : null;
    final reported = r?.id ?? now.playlist;
    final attach = _awaitingPosition;
    _syncRecovery(t, attach: attach, active: now.active);
    _awaitingPosition = false;
    // A second client joining a service must not select the first rundown over it.
    // Follow a change confirmed by the booth unless our own selection is in flight.
    final changedPlan = reported != null && reported != playlistId.value &&
        (attach || reported != before.playlist || playlistId.value == null) &&
        lib.value.playlist(reported) != null && (_selecting == null || _selecting?.id == reported);
    if (changedPlan) {
      _show(reported);
      rememberOpened(reported);
    } else if (attach && reported == null && playlistId.value != null && !remoteReadOnly && !kIsWeb) {
      unawaited(_selectPlaylist(playlistId.value!, opened: false));
    }
    final restarted = r != null && r.id == playlistId.value && t.progress.run > 1 &&
        (attach || changedPlan || t.progress.run != run.value) && t.progress.itemId.isEmpty && t.progress.done.isEmpty;
    if (r != null) {
      // a rundown's live position and done marks are the core's (RundownProgress), by item id
      final ids = flat(r).ids;
      final at = t.progress.itemId.isEmpty ? -1 : ids.indexOf(t.progress.itemId);
      now = now.withPlace(r.id, at < 0 ? null : at);
      if (r.id == playlistId.value) {
        if (at >= 0 || t.progress.itemId.isEmpty) {
          _removedCard = null;
        } else if (_removedCard?.id != t.progress.itemId) {
          _removedCard = (id: t.progress.itemId, ordinal: null);
        }
        final marks = {for (final d in t.progress.done) if (ids.contains(d)) ids.indexOf(d)};
        if (!setEquals(marks, done.value)) done.value = marks;
        final omitted = t.progress.skipped.toSet();
        if (!setEquals(omitted, skipped.value)) {
          skipped.value = omitted;
          if (isSkipped(cue.value?.item)) cue.value = null;
        }
        if (t.progress.run > 0) run.value = t.progress.run;
      }
    }
    if (now != before) {
      final receipt = note.value;
      if (receipt?.note == Note.slideCleared && !before.has(Layer.LAYER_SLIDE) && now.has(Layer.LAYER_SLIDE) ||
          receipt?.note == Note.allCleared && !before.active && now.active ||
          receipt?.note == Note.lookChanged && (!now.lookPicked || now.look != receipt?.arg) ||
          receipt?.note == Note.lookAuto && (now.lookPicked || now.stagePicked.isNotEmpty)) {
        _dismissNote();
      }
      if (before.slide != null) _lastSlide = before.slide;
      if (t.segment.runEnded) _lastSlide = null;
      if (now.item != before.item || now.presentationId != before.presentationId) {
        _readingChanged(before, now);
      }
      _movedLyric = null;
      if (now.onAirRevision != before.onAirRevision || now.presentationId != before.presentationId) {
        final doc = _docs[now.presentationId];
        _onAirDoc = now.onAirRevision != null && doc?.revision == now.onAirRevision ? doc : null;
      }
      air.value = now;
      // A return prepared during a reading belongs to this visit only.
      final prepared = cue.value;
      if (prepared?.expected?.hasFromPosition() == true && prepared != interruptedPage) {
        cue.value = null;
      }
      if (_sequence case final change? when change.accepted.isCompleted &&
          (change.matches(now) || !_showingChange(liveItem, now.presentationId))) {
        _endOrderChange();
      }
      // The temporary item has had its turn once another presentation is on air after it.
      if (temp.value != null && before.presentationId == temp.value && now.presentationId != temp.value) _dropTemp();
      // The grid follows the live item unless the operator is looking at another one.
      if (now.item != before.item && now.playlist == playlistId.value) {
        if (changedPlan || (attach && viewed.value == _firstPlayable(-1, 1) && cue.value == null) ||
            (viewed.value == null && !viewingTemp) || viewed.value == before.item) {
          // Start again can be acknowledged before the empty progress frame.
          // That frame must not detach the opening card from its rundown.
          final opening = now.item == null && t.progress.run > 1 && t.progress.itemId.isEmpty &&
              t.progress.done.isEmpty && cue.value?.item == viewed.value;
          // A verse from beside a presentation leaves its slides in the centre.
          final host = versesBeside ? _readingReturn?.item : null;
          if (!opening) viewed.value = host != null && host == (viewed.value ?? before.item) ? host : now.item;
        }
      }
      if (now.playlist != null && playlistId.value == null) _show(now.playlist);
      final li = liveItem;
      if (r == null && li != null && !done.value.contains(li)) done.value = {...done.value, li};
      if (cue.value?.isSlide(now.presentationId, now.slide, item: li) ?? false) cue.value = null;
      doc(now.presentationId);
    }
    // Replies and telemetry can arrive in either order. A delayed frame
    // for the first of two takes is still real, but cannot confirm the second.
    final sent = pending.value;
    if (sent != null) {
      _frameDuringTake = t.frame;
      final at = _takeFrame;
      if (at != null) {
        if (t.frame >= at) _settled();
      } else if (_answered || core.protocolMinor < 55) {
        // Earlier booths cannot stamp a reply. A same-slide replay then
        // needs both the acknowledgement and a matching frame.
        final matched = sent.isSlide(now.presentationId, now.slide, item: liveItem);
        final changed = now != before;
        if (_answered ? matched || changed : matched && changed) _settled();
      }
    }
    musicDownloads.value = t.musicDownloads;
    if (t.hasCanvaSync()) {
      final sync = t.canvaSync;
      final previous = canvaChecks.value[sync.presentationId];
      if (previous != sync) {
        // Only one deck worker runs. A slow client may miss the frame
        // between checks. Never leave the previous card stuck on "checking".
        canvaChecks.value = {
          for (final entry in canvaChecks.value.entries)
            if (!entry.value.busy) entry.key: entry.value,
          sync.presentationId: sync,
        };
      }
    }
    final nav = t.deckNavigation;
    // Bind a remote press to the telemetry that drew its page. The user can
    // view a different rundown or return to this same page before dispatch.
    final preview = t.cuePreview;
    deckPage.value = core.protocolMinor >= 35 && t.hasSlide() && t.slide < t.slides &&
            (core.protocolMinor < 63 || t.hasCuePreview()) &&
            nav.token.isNotEmpty && (nav.hasNext() || nav.hasPrevious() || core.protocolMinor >= 53)
        ? (token: nav.token, presentation: t.presentationId, index: t.slide, count: t.slides,
            expected: core.protocolMinor >= 50 && !preview.revision.isZero
                ? RundownTarget(fromPosition: preview.position, rundownId: t.rundown,
                    revision: preview.revision, run: t.hasProgress() ? t.progress.run : 1)
                : core.protocolMinor >= 63 ? RundownTarget(fromPosition: preview.position) : null,
            page: nav.pages > 0 ? nav.page : t.slide + 1, pages: nav.pages > 0 ? nav.pages : t.slides,
            phoneConnected: nav.phoneConnected, phoneWaiting: nav.phoneWaiting,
            previous: nav.hasPrevious() ? nav.previous : null, next: nav.hasNext() ? nav.next : null)
        : null;
    if (restarted) _prepareOpening();
    final tv = [for (final x in t.timers) TimerView(x.name, x.remaining >= 0 ? x.remaining.ceil() : x.remaining.floor(), x.running)];
    if (!listEquals(tv, timers.value)) timers.value = tv;
    // Match the integer second drawn on Stage. Never run a second clock in the browser.
    final state = stageTimer.value;
    final next = t.hasStageTimer() ? t.stageTimer : null;
    if (state?.runId != next?.runId || state?.running != next?.running ||
        state?.remaining.ceil() != next?.remaining.ceil()) {
      stageTimer.value = next;
    }
    final adv = t.hasAdvanceAt()
        ? Advance(seconds: (t.advanceAt - t.time).ceil().clamp(0, 1 << 30))
        : (t.advanceAfterVideo ? const Advance(afterVideo: true) : null);
    if (adv != advance.value) advance.value = adv;
    (int, int)? v;
    if (t.hasVideoStart() && t.hasVideoEnd() && t.videoEnd > t.videoStart &&
        t.videoEnd.isFinite && t.videoStart.isFinite && t.time.isFinite) {
      // JavaScript shifts use 32 bits. A shifted upper bound became zero
      // there, so every video update disconnected the browser from the booth.
      final duration = ((t.videoEnd - t.videoStart) * 1000).clamp(1, 0x40000000000).round();
      final step = duration < 30000 ? 100 : 1000;
      final elapsed = ((t.time - t.videoStart) * 1000).clamp(0, duration).round();
      v = (elapsed == duration ? duration : elapsed ~/ step * step, duration);
    }
    if (v != video.value) video.value = v;
    if (!_sameOutputs(t.outputs, outputs.value)) outputs.value = List.unmodifiable(t.outputs);
    final hidden = t.hiddenOutputs.toSet();
    if (!setEquals(hidden, hiddenOutputs.value)) hiddenOutputs.value = Set.unmodifiable(hidden);
    standby.value = t.standby;
    standbyLogo.value = t.standbyLogo;
    backgroundOff.value = t.backgroundHidden && t.hasSlide();
    updatePercent.value = t.hasUpdateDownloadPercent() ? t.updateDownloadPercent.clamp(0, 100) : null;
    updateReady.value = t.updateReady;
    updateChecking.value = t.hasUpdateChecking() ? t.updateChecking : null;
    _audio(t);
  }

  /// "Restart to update": the core saves, backs up the library and hands over to the updater, which
  /// starts the new version, this window included. The status bar asks first while something is on air.
  Future<void> restartToUpdate(Future<bool> Function() confirmRestart) async {
    if (_applyingUpdate) return;
    _applyingUpdate = true;
    final target = updateReady.value;
    final session = core.session;
    bool current() => boothConnected && core.session == session && target.isNotEmpty && updateReady.value == target;
    try {
      // Another operator can take a slide while the draft store drains.
      await recovery?.finish();
      // Before 1.70 the booth checks the physical outputs only.
      bool needsPosition() => core.protocolMinor >= 70 ? air.value.serviceActive : air.value.active;
      final live = needsPosition();
      final inSession = air.value.sessionLive;
      final position = live ? air.value.preview?.position : null;
      final guarded = core.protocolMinor >= 65;
      if (!current() || guarded && live && position == null) {
        say(const StatusNote(Note.updateChanged));
        return;
      }
      if (!await confirmRestart()) return;
      if (!current() || inSession != air.value.sessionLive || live != needsPosition() ||
          live && air.value.preview?.position != position) {
        say(const StatusNote(Note.updateChanged));
        return;
      }
      await core.request(Request(applyUpdate: guarded
          ? ApplyUpdate(version: target, confirmedPosition: position)
          : ApplyUpdate()));
      installingUpdate.value = target;
      await onUpdateAccepted?.call();
    } on CoreError catch (e) {
      say(switch (e.code) {
        ErrorCode.ERROR_CODE_CORE_UNAVAILABLE => const StatusNote(Note.notSent),
        ErrorCode.ERROR_CODE_STALE_REVISION => const StatusNote(Note.updateChanged),
        _ => StatusNote(Note.refused, arg: e.message),
      });
    } finally {
      installingUpdate.value = null;
      _applyingUpdate = false;
    }
  }

  void _audio(Telemetry t) {
    final s = t.audioState;
    final av = AudioView(
      track: t.hasAudio() ? t.audio : null,
      elapsed: s.trackElapsed.floor(),
      duration: s.trackDuration.round(),
      videos: List.unmodifiable(s.videoSounds),
      device: s.device,
      deviceOk: s.deviceOk,
      status: s.deviceStatus,
      unheard: s.unheard,
    );
    if (av != audio.value) audio.value = av;
    if (s.clip) clip.value = true;
    if (t.hasAudioState()) {
      _peakL = s.peakLeft > _peakL ? s.peakLeft : _peakL;
      _peakR = s.peakRight > _peakR ? s.peakRight : _peakR;
    }
    // Telemetry comes every frame while sound plays; the meter is data at about 10 updates a second.
    if (!_meterClock.isRunning || _meterClock.elapsedMilliseconds >= 100 || !av.sounding) {
      _meterClock
        ..reset()
        ..start();
      final m = av.sounding ? (_peakL, _peakR) : (-120.0, -120.0);
      if (m != meter.value) meter.value = m;
      _peakL = _peakR = -120;
    }
  }

  /// "Walk-in: Piano 01" for a track path, from the audio playlists; the saved title of a segment's
  /// YouTube track; the file name otherwise.
  String trackName(String path) {
    if (liveSegment.value?.media.musicTitles[path] case final title?) return title;
    for (final p in lib.value.audio) {
      for (final it in p.items) {
        if (it.hasMedia() && it.media.path == path) return '${p.name}: ${it.media.name}';
      }
    }
    return path.split(RegExp(r'[\\/]')).last;
  }

  /// Stage notes and suggestions follow one pass of the current playback
  /// order. A repeating segment does not announce the following segment.
  Iterable<int> get stagePositions sync* {
    final start = _positionAfterLive;
    if (start == null) return;
    final live = liveSegment.value;
    final index = place;
    final current = live != null && index != null && live.rundownId == playlistId.value &&
        _flatShown?.ids.elementAtOrNull(index) == live.itemId && segmentOf(index)?.id == live.segmentId;
    yield* _followingPositions(playlist?.items ?? const [], start - 1, current ? live.media : null);
  }

  /// Notes stop at the next playable card. Only the operator can send them.
  List<int> get reachedNoteItems {
    final items = playlist?.items ?? const <PlaylistItem>[];
    final notes = <int>[];
    for (final i in stagePositions) {
      if (isSkipped(i)) continue;
      if (playable(i)) break;
      if (items[i].hasStageNote()) notes.add(i);
    }
    return notes;
  }

  List<String> get reachedNotes => [for (final i in reachedNoteItems) playlist!.items[i].stageNote];

  static bool _sameOutputs(List<OutputState> a, List<OutputState> b) =>
      a.length == b.length &&
      Iterable.generate(a.length).every(
        (i) => a[i].screenId == b[i].screenId && a[i].receivers == b[i].receivers && a[i].program == b[i].program &&
            a[i].preview == b[i].preview && a[i].recentAudioGap == b[i].recentAudioGap &&
            a[i].videoOverrunPermille == b[i].videoOverrunPermille,
      );

  // ------------------------------------------------------------------ playlist

  void _show(String? id) {
    if (playlistId.value == id) return;
    _resetReading();
    _removedCard = null;
    _opening++;
    _settled();
    playlistId.value = id;
    done.value = const {}; // another rundown: its own marks
    final savedRun = lib.value.rundown(id)?.progress.run ?? 0;
    run.value = savedRun > 0 ? savedRun : 1;
    skipped.value = lib.value.rundown(id)?.progress.skipped.toSet() ?? const {};
    viewed.value = liveItem ?? _firstPlayable(-1, 1);
    cue.value = null;
    _prefetch();
  }

  LiveCommand _selectPlan(String id) =>
      lib.value.rundown(id) != null ? LiveCommand(selectRundown: id) : LiveCommand(selectPlaylist: id);

  /// Makes [id] the playlist the operator works from, on the core too (Next past an item's last slide
  /// then goes on in this playlist). Never changes the screens.
  Future<void> selectPlaylist(String id) async {
    await _selectPlaylist(id);
  }

  /// The next start opens this rundown again. A choice the app made by itself is
  /// not remembered, or last week's service would come back.
  void rememberOpened(String id) {
    if (lib.value.template(id) == null) recovery?.lastRundown = id;
  }

  Future<bool> _selectPlaylist(String id, {bool opened = true}) async {
    final previous = air.value.playlist ?? playlistId.value;
    _awaitingPosition = false;
    _show(id);
    if (opened) rememberOpened(id);
    if (remoteReadOnly) return false;
    final selection = (id: id, result: _send([_selectPlan(id)]));
    _selecting = selection;
    final accepted = await selection.result;
    if (_selecting != selection) return false;
    _selecting = null;
    if (!accepted && playlistId.value == id && previous != id && lib.value.playlist(previous) != null) {
      _show(previous);
    }
    return accepted;
  }

  void _prefetch() {
    for (final it in playlist?.items ?? const <PlaylistItem>[]) {
      if (it.hasPresentation() && it.presentation.hasPresentationId()) doc(it.presentation.presentationId);
    }
  }

  /// A presentation may have slides in the library and no enabled slides
  /// in this card's arrangement or range. Use the same rule in Edit and Live.
  bool canPlayCard(PlaylistItem it) {
    if (it.hasMedia() || it.hasLaptop()) return true;
    if (!it.hasPresentation()) return false;
    final card = it.presentation;
    final summary = lib.value.presentations[card.presentationId];
    if (summary == null) return false;
    final doc = cachedDoc(card.presentationId);
    return doc?.orderForItem(card).any((s) => s.enabled) ?? summary.slides > 0;
  }

  /// Stage can look ahead across a segment boundary. Automatic playback stops
  /// there unless this segment repeats. Both skip notes and empty cards.
  PlaylistItem? followingCard(List<PlaylistItem> items, int index, SegmentMedia? segment, {bool withinSegment = false, bool live = false}) {
    if (index < 0 || index >= items.length) return null;
    // Repeated songs can have identical content. A skip belongs to a card ID.
    bool playable(int i) {
      if (live && isSkipped(i)) return false;
      final it = items[i];
      return it.hasMedia() && it.media.standalone || it.hasLaptop() || it.hasPresentation() && canPlayCard(it);
    }
    for (final i in _followingPositions(items, index, segment, withinSegment: withinSegment)) {
      if (playable(i)) return items[i];
    }
    return null;
  }

  Iterable<int> _followingPositions(List<PlaylistItem> items, int index, SegmentMedia? segment,
      {bool withinSegment = false}) sync* {
    final wrap = segment != null && segment.advance && segment.repeat;
    for (var i = index + 1; i < items.length; i++) {
      if ((withinSegment || wrap) && items[i].hasHeader()) break;
      yield i;
    }
    if (!wrap) return;
    var first = index;
    while (first > 0 && !items[first - 1].hasHeader()) { first--; }
    for (var i = first; i <= index; i++) {
      yield i;
    }
  }

  bool playable(int i) {
    final items = playlist?.items ?? const [];
    return i >= 0 && i < items.length && canPlayCard(items[i]);
  }

  int? _firstPlayable(int from, int step) {
    final n = playlist?.items.length ?? 0;
    for (var i = from + step; i >= 0 && i < n; i += step) {
      if (playable(i) && !isSkipped(i)) return i;
    }
    return null;
  }

  int? _neighbor(int? item, int step) {
    final current = item ?? place;
    if (current != null) return _firstPlayable(current, step);
    if (_removedCard == null) return _firstPlayable(step > 0 ? -1 : playlist?.items.length ?? 0, step);
    final slot = _positionAfterLive;
    if (slot == null) return null;
    return _firstPlayable(step > 0 ? slot - 1 : slot, step);
  }

  /// The first enabled slide of item [i], as GoItem selects it on the core.
  Target? itemTarget(int i) {
    if (!playable(i)) return null;
    final it = playlist!.items[i];
    if (it.hasMedia() || it.hasLaptop()) return Target('', 0, [_goItem(i)], item: i);
    final id = it.presentation.presentationId;
    final first = orderOf(i, id).where((s) => s.enabled).firstOrNull?.index ?? 0;
    return Target(id, first, [first > 0 ? _goSlide(id, first, i) : _goItem(i)], item: i);
  }

  /// Take the selected page in one command. A slow connection must never
  /// expose the opening slide or run its actions before the requested page.
  Target slideTarget(int? item, String id, int index) {
    final inItem = item ?? (id == temp.value ? null : liveItem);
    final open = _flatShown == null && item != null && item != liveItem && index == 0;
    return Target(id, index, [open ? goItem(item) : _goSlide(id, index, inItem)], item: inItem);
  }

  // ------------------------------------------------------------------ next and previous

  /// Where the operator is: the target still on its way, else what is on air.
  ({String id, int? slide, int? item}) get _here {
    final p = pending.value;
    if (p != null) return (id: p.presentationId, slide: p.index, item: p.item);
    final a = air.value;
    return (id: revisedDeck ?? a.presentationId, slide: gridLiveSlide, item: liveItem);
  }

  /// Everything that can change [next].
  late final nextInputs = <Listenable>[lib, songOrderVersion, playlistId, viewed, air, cue, skipped, pending, sentShowing,
    docsVersion, temp, advance, liveSegment, run, done, standby, core.link];

  /// What Space sends: the cue, else the next enabled slide, else the first slide of the next item that
  /// can go live. Null at the end of the playlist. The NEXT tag is drawn from this, so the tag and the
  /// key always agree.
  Target? get next {
    final prepared = cue.value;
    return prepared != null && !isSkipped(prepared.item) && !needsClick(prepared) ? prepared : naturalNext;
  }

  bool isPresentationDeck(String id) =>
      lib.value.presentations[id]?.library == 'PPT';

  /// A deliberate click can leave a sermon. Ordinary transport cannot.
  /// In a rundown, a clip inserted between two page ranges stays playable.
  bool needsClick(Target target) {
    final a = air.value;
    final h = _here;
    // A second key can arrive before the first live frame of an imported deck.
    final incoming = pending.value != null && isPresentationDeck(h.id);
    final legacy = core.protocolMinor < 35 && a.presentationId.isNotEmpty && isPresentationDeck(a.presentationId);
    // A spontaneous reading is still part of the sermon. Space on its
    // last page must not start the next segment, even on a fast second tap.
    final reading = _interrupted?.reading;
    final inReading = reading != null && h.item != null && _flatShown?.ids.elementAtOrNull(h.item!) == reading;
    if (!a.deckBoundary && !legacy && !incoming && !inReading) return false;
    // Older cores keep the last PDF visible after Start again. Once the new
    // run has no live card, its prepared opening is safe to take with Space.
    if (legacy && !a.deckBoundary && pending.value == null && a.item == null &&
        a.playlist == playlistId.value && run.value > 1 && done.value.isEmpty &&
        target == cue.value && target.item != null && target.item == _firstPlayable(-1, 1)) {
      return false;
    }
    if (target.item == h.item && target.presentationId == h.id) return false;
    final source = segmentOf(h.item);
    return source == null || source.id != segmentOf(target.item)?.id;
  }

  /// For browsing the following card without giving it a green NEXT tag.
  Target? get afterBoundary {
    if (next != null) return null;
    final target = cue.value ?? _following;
    return target != null && needsClick(target) ? target : null;
  }

  /// The core follows the rundown on completion. A local cue overrides Space only.
  Target? get naturalNext => _uncover ?? _withoutClick(_following);

  Target? _withoutClick(Target? target) => target != null && !needsClick(target) ? target : null;

  /// The logo or the black screen covers the slide on air (F7). Next shows that slide again and does not
  /// advance. The command has no destination, so a repeat of it is safe.
  Target? get _uncover {
    final h = _here, sent = pending.value;
    return standby.value && h.slide != null && (sent == null || sent.commands.first.hasStandby())
        ? Target(h.id, h.slide!, [LiveCommand(standby: false)], item: h.item) : null;
  }

  /// Next shows the slide again that a clear or the standby picture took off the screens.
  bool get nextRestores {
    final target = next, a = air.value;
    if (target == null || cue.value != null || liveSegment.value?.runEnded == true) return false;
    return target.commands.first.hasStandby() || pending.value == null && a.slide == null &&
        (a.preview?.restore ?? a.presentationId.isNotEmpty && target.isSlide(a.presentationId, lastSlide ?? 0, item: liveItem));
  }

  /// What comes when nobody presses Space: a loop goes back to its first card, while Space goes on.
  Target? get automaticNext {
    final segment = liveSegment.value;
    final index = segment?.rundownId == playlistId.value ? _flatShown?.ids.indexOf(segment!.nextItemId) ?? -1 : -1;
    return playable(index) && !isSkipped(index) ? itemTarget(index) : _withoutClick(_following);
  }

  Target? get _following {
    if (pending.value == null && needsDeckPage) return null;
    final h = _here;
    final preview = pending.value == null ? air.value.preview : null;
    final plan = _flatShown;
    final held = h.item == null && _holdingOtherService;
    if (preview != null && plan != null && air.value.playlist == plan.rundown.id && (h.item != null || held) &&
        !needsDeckPage && _sequence == null) {
      if (plan.rundown.revision != preview.revision) return null;
      if (!preview.hasSlide()) {
        // Keep the destination for an explicit boundary click, never infer
        // another step when the engine has stopped.
        final j = _neighbor(h.item, 1);
        final crossing = j == null ? null : itemTarget(j);
        return crossing != null && needsClick(crossing) ? crossing : null;
      }
      // Steps within the held song keep the selected service's saved cursor.
      // Only a move to a new card can give the selected service the Next tag.
      final cursor = place;
      final sameCursor = held && (preview.itemId.isEmpty || cursor != null && plan.ids.elementAtOrNull(cursor) == preview.itemId);
      final item = sameCursor ? null : plan.ids.indexOf(preview.itemId);
      if (item != null && (item < 0 || isSkipped(item))) return null;
      final card = item == null ? null : playlist?.items.elementAtOrNull(item);
      final media = card != null && (card.hasMedia() || card.hasLaptop());
      final id = media ? '' : preview.presentationId;
      final expected = _expected(plan.rundown, id);
      if (!media && expected != null && expected.presentationId.isNotEmpty &&
          expected.presentationRevision != preview.presentationRevision) {
        return null;
      }
      return Target(id, preview.slide, [LiveCommand(next: Empty(), expected: expected)], item: item);
    }
    if (h.id.isEmpty && h.slide == null) {
      if (_removedCard != null && h.item == null) {
        final next = _neighbor(null, 1);
        return next == null ? null : itemTarget(next);
      }
      final v = viewed.value;
      if (v != null && playable(v) && !isSkipped(v)) return itemTarget(v);
      final first = _firstPlayable(v ?? -1, 1);
      return first == null ? null : itemTarget(first);
    }
    if (h.slide == null) {
      // A cleared slide: Next shows it again (cue::Command::Next).
      return Target(h.id, lastSlide ?? 0, [LiveCommand(next: Empty())], item: h.item);
    }
    if (doc(h.id) != null) {
      for (final s in gridOrder(h.item, h.id).skip(h.slide! + 1)) {
        if (!s.enabled) continue;
        final command = held ? LiveCommand(next: Empty()) : _goSlide(h.id, s.index, h.item);
        return Target(h.id, s.index, [command], item: h.item);
      }
    } else if (h.id.isNotEmpty && !h.id.startsWith('media-item:')) {
      // The outgoing card's page count cannot predict where another press
      // will land in a pending card. Wait for its document or its first frame.
      if (pending.value != null && (air.value.presentationId != h.id || h.item != liveItem)) return null;
      if (h.slide! + 1 < air.value.slides) {
        return Target(h.id, h.slide! + 1, [LiveCommand(next: Empty())], item: h.item);
      }
    }
    if (_readingInFlight) return _stepFromReading(LiveCommand(next: Empty()));
    final segment = liveSegment.value;
    if (segment != null && segment.rundownId == playlistId.value && segment.nextItemId.isNotEmpty &&
        h.item != null && _flatShown?.ids.elementAtOrNull(h.item!) == segment.itemId) {
      final index = _flatShown?.ids.indexOf(segment.nextItemId) ?? -1;
      // Back to the start of a loop only when nothing follows it.
      if (playable(index) && !isSkipped(index) && (index > h.item! || _neighbor(h.item, 1) == null)) return itemTarget(index);
    }
    final j = _neighbor(h.item, 1);
    return j == null ? null : itemTarget(j);
  }

  // Only a reading inserted from Live can interrupt a deck. An ordinary
  // scheduled reading keeps normal rundown navigation. Capture the actual
  // page on the confirmed switch, not when the operator opens Search.
  String? _insertedReading;
  ({String card, String deck, String page, String reading})? _interrupted;

  void _resetReading() {
    _insertedReading = null;
    _interrupted = null;
  }

  void _readingChanged(Air before, Air now) {
    if (_insertedReading == null && _interrupted == null) return;
    final reading = _insertedReading;
    final last = _interrupted;
    _resetReading();
    final plan = _flatShown;
    final from = before.item, to = now.item, slide = before.slide;
    if (reading == null || plan == null || from == null || to == null || slide == null ||
        before.playlist != plan.rundown.id || now.playlist != before.playlist ||
        plan.ids.elementAtOrNull(to) != reading || now.slide == null ||
        segmentOf(from)?.id != segmentOf(to)?.id) {
      return;
    }
    final card = plan.ids.elementAtOrNull(from);
    if (card == null) return;
    if (last != null && card == last.reading) {
      _interrupted = (card: last.card, deck: last.deck, page: last.page, reading: reading);
      return;
    }
    final id = before.presentationId;
    if (presentationOf(from) != id || !isPresentationDeck(id)) {
      return;
    }
    final page = orderOf(from, id).elementAtOrNull(slide)?.slide.id;
    if (page != null && page.isNotEmpty) _interrupted = (card: card, deck: id, page: page, reading: reading);
  }

  // While the last verse is on its way, another key must follow the
  // booth's return, never the next card in the local list.
  bool get _readingInFlight {
    final sent = pending.value;
    return sent != null && (sent.expected?.temporaryReading == true ||
        sent.item == liveItem && air.value.preview?.hasReturnSlide() == true);
  }

  Target? _stepFromReading(LiveCommand command) {
    if (pending.value?.item != liveItem) return null;
    final back = _readingReturn;
    if (back == null) return null;
    if (back.expected != null) command.expected = back.expected!;
    return Target(back.presentationId, back.index, [command], item: back.item);
  }

  Target? get interruptedPage => pending.value == null ? _readingReturn : null;

  Target? get _readingReturn {
    if (air.value.slide == null) return null;
    final plan = _flatShown;
    final reading = liveItem;
    if (plan == null || reading == null) return null;
    final p = air.value.preview;
    if (p != null || core.protocolMinor >= 62) {
      if (p == null || !p.hasReturnSlide() || plan.rundown.id != air.value.playlist ||
          plan.rundown.revision != p.revision) {
        return null;
      }
      final index = plan.ids.indexOf(p.returnItemId);
      final id = index < 0 ? null : presentationOf(index);
      if (id == null || isSkipped(index) || segmentOf(index)?.id != segmentOf(reading)?.id) return null;
      final target = slideTarget(index, id, p.returnSlide);
      target.expected?.fromPosition = p.position;
      return target;
    }
    // Older booths do not report return points.
    final saved = _interrupted;
    if (saved == null || plan.ids.elementAtOrNull(reading) != saved.reading) return null;
    final item = plan.ids.indexOf(saved.card);
    if (item < 0 || presentationOf(item) != saved.deck || segmentOf(item)?.id != segmentOf(reading)?.id) return null;
    final page = orderOf(item, saved.deck).where((s) => s.enabled && s.slide.id == saved.page).firstOrNull;
    return page == null ? null : slideTarget(item, saved.deck, page.index);
  }

  void resumePage(Target expected) {
    final current = interruptedPage;
    if (current == expected) unawaited(clickTarget(expected));
  }

  Target? get previous {
    if (pending.value == null && needsDeckPage) return null;
    final h = _here;
    final at = h.slide ?? lastSlide;
    if (h.id.isEmpty || at == null) return null;
    if (pending.value != null && (air.value.presentationId != h.id || h.item != liveItem) &&
        !h.id.startsWith('media-item:') && doc(h.id) == null) {
      return null;
    }
    for (final s in gridOrder(h.item, h.id).take(at).toList().reversed) {
      if (!s.enabled) continue;
      final held = h.item == null && _holdingOtherService;
      final command = held ? LiveCommand(previous: Empty()) : _goSlide(h.id, s.index, h.item);
      return Target(h.id, s.index, [command], item: h.item);
    }
    if (_readingInFlight) return _stepFromReading(LiveCommand(previous: Empty()));
    final interrupted = interruptedPage;
    if (interrupted != null) return interrupted;
    final j = _neighbor(h.item, -1);
    if (j == null) return null;
    final id = presentationOf(j) ?? '';
    final order = orderOf(j, id);
    final last = order.where((s) => s.enabled).lastOrNull?.index ?? 0;
    final target = Target(id, last, [LiveCommand(previous: Empty())], item: j);
    return needsClick(target) ? null : target;
  }

  /// The grid, rundown and strip must name the same target for the next
  /// press, even before the booth acknowledges the last one. Only the grey
  /// sending indicator waits 150 ms. Live still follows telemetry.
  Target? get nextShown => next;

  Future<void> goNext() async {
    final t = next;
    if (t != null) await send(t);
  }

  // Do not consume a prepared cue, change the viewed item or select a rundown.
  // The command never contains a client-chosen destination.
  Future<bool> stepDeck(DeckPage from, {required bool previous}) async {
    if (!liveControlsAvailable || core.protocolMinor < 35 || _awaitingPosition ||
        _selecting != null || pending.value != null || deckPage.value != from ||
        (previous ? from.previous : from.next) == null) {
      return false;
    }
    return _send([LiveCommand(expected: from.expected, deckStep: DeckStep(
      token: from.token, fromSlide: from.index, previous: previous,
    ))]);
  }

  Future<void> goPrevious() async {
    final t = previous;
    if (t != null) await send(t);
  }

  /// A click on a tile: live by default, cue in "click cues" mode (a second click sends it).
  Future<void> clickSlide(int? item, String id, int index) => clickTarget(slideTarget(item, id, index));

  Future<void> clickTarget(Target t) async {
    if (clickCues && cue.value != t) {
      cue.value = t;
      return;
    }
    await send(t, explicit: true);
  }

  /// A skipped card can still be inspected. Only an explicit click can take it live.
  bool canPrepare(Target target) => liveControlsAvailable && !isSkipped(target.item) && !needsClick(target);

  void cueItem(int i) {
    final target = itemTarget(i);
    if (target == null) return;
    if (canPrepare(target)) cue.value = target;
    viewed.value = i;
  }

  /// Ctrl+Down / Ctrl+Up: cue the next or previous item after the cued or live one.
  void cueStep(int step) {
    final from = cue.value?.item ?? place ?? viewed.value;
    final j = from == null && _removedCard != null ? _neighbor(null, step) : _firstPlayable(from ?? -1, step);
    if (j != null) cueItem(j);
  }

  /// Go to slide [number] (1-based) of the item on screen.
  Future<void> goToNumber(int number) async {
    final id = viewedId;
    final order = gridOrder(viewed.value, id);
    if (number < 1) return;
    // The number on the tile identifies a page. Space and the arrows
    // continue to move by a single build, including within a page range.
    final slide = order.firstOrNull?.deckPosition == null
        ? order.elementAtOrNull(number - 1)
        : order.where((ref) => ref.enabled && ref.deckPosition?.page == number).firstOrNull;
    if (slide != null) await send(slideTarget(viewed.value, id, slide.index));
  }

  /// A quick second letter starts at the last request in this card.
  /// The active section still follows the booth's confirmed slide.
  int? pendingSection(int? item, String id) {
    final sent = pending.value;
    return sent != null && sent.item == item && sent.presentationId == id ? sent.index : null;
  }

  Future<void> jump(String letter) async {
    final id = viewedId;
    final order = gridOrder(viewed.value, id);
    if (order.isEmpty) return;
    final current = viewingLive && air.value.presentationId == id ? gridLiveSlide : null;
    final i = groupJump(order, pendingSection(viewed.value, id) ?? current, letter);
    if (i != null) await send(slideTarget(viewed.value, id, i));
  }

  void showLiveItem() {
    final i = liveItem;
    if (!tempLive && i == null) return;
    viewed.value = tempLive ? null : i;
    revealLive.value++;
  }

  // ------------------------------------------------------------------ sending

  /// True only when the core acknowledged this take. Telemetry still owns the tally.
  Future<bool> send(Target t, {bool explicit = false}) async {
    if (!liveControlsAvailable || !explicit && needsClick(t)) return false;
    final change = _sequence;
    if (change != null && !change.accepted.isCompleted &&
        (_showingChange(t.item, t.presentationId) || _showingChange(liveItem, air.value.presentationId))) {
      final seq = _sendSequence;
      final wasNext = t == next;
      final accepted = await change.accepted.future.timeout(const Duration(milliseconds: 650), onTimeout: () => false);
      if (!accepted || seq != _sendSequence || !liveControlsAvailable || !boothConnected ||
          change.plan != playlistId.value || change != _sequence && !change.matches(air.value) && t.item == liveItem) {
        return false;
      }
      // This take was chosen from the already reordered grid. Accept only
      // the receipt of that one edit. Never rebase it onto a later edit.
      final guard = t.expected;
      if (guard != null) {
        final plan = _flatShown, item = t.item;
        final ordered = plan?.ids.indexOf(change.card) ?? -1;
        if (plan == null || item == null || ordered < 0 || guard.run != run.value ||
            guard.rundownId != plan.rundown.id || plan.rundown.revision != change.baseRevision + Int64.ONE ||
            plan.node.items[ordered].presentation != change.item ||
            (guard.revision != change.baseRevision && guard.revision != plan.rundown.revision)) {
          say(const StatusNote(Note.planChanged));
          return false;
        }
        t = t.withItem(item, refreshed: guard.deepCopy()..revision = plan.rundown.revision);
      }
      if (!explicit && (needsClick(t) || wasNext && t != next)) return false;
    }
    final preview = air.value.preview;
    final plan = _flatShown;
    if (preview != null && plan != null && plan.rundown.id == air.value.playlist &&
        t.commands.length == 1 && !t.commands.single.hasStandby() && core.protocolMinor >= 62 && (t.item != null ||
            _holdingOtherService && (t.commands.single.hasNext() || t.commands.single.hasPrevious()))) {
      final reading = _insertedReading != null && t.item != null && _insertedReading == plan.ids.elementAtOrNull(t.item!);
      final command = t.commands.single.deepCopy();
      final guard = t.expected?.deepCopy() ?? _expected(plan.rundown);
      if (guard != null && (reading || !explicit) && (!command.hasGoSlide() || command.goSlide.itemId.isNotEmpty)) {
        final last = pending.value == null ? null : _sentPosition;
        // Two intentional presses can be in flight. Each requires the
        // preceding position to have been committed by the booth.
        final from = last != null && last >= preview.position ? last + Int64.ONE : preview.position;
        guard.fromPosition = from;
        guard.temporaryReading = reading;
        command.expected = guard;
        t = Target(t.presentationId, t.index, [command], item: t.item);
        _sentPosition = from;
      } else {
        _sentPosition = preview.position;
      }
    }
    _opening++;
    final sequence = ++_sendSequence;
    _answered = false;
    _takeFrame = null;
    _frameDuringTake = null;
    pending.value = t;
    // Entering a prepared card on another page supersedes its opening cue.
    // An explicitly prepared cue for a different card stays in place.
    final prepared = cue.value;
    if (prepared != null && prepared.item == t.item && prepared.presentationId == t.presentationId) cue.value = null;
    _sentTimer?.cancel();
    sentShowing.value = false;
    _sentTimer = Timer(const Duration(milliseconds: 150), () => sentShowing.value = pending.value != null);
    final ok = await _send(t.commands, needsPlan: t.item != null || t.expected != null, sequence: sequence);
    if (sequence != _sendSequence) return ok;
    if (!ok) {
      // The request failed. Leave the explicitly prepared cue available
      // for retry, unless the operator has already chosen something else.
      if (prepared?.item == t.item && prepared?.presentationId == t.presentationId && prepared?.index == t.index && cue.value == null && note.value?.note != Note.planChanged) cue.value = pending.value;
      _settled();
    } else {
      // The new frame may have reached this client before Done.
      _answered = true;
      if (_takeFrame != null && _frameDuringTake != null && _frameDuringTake! >= _takeFrame!) {
        _settled();
        return true;
      }
      Timer(const Duration(seconds: 1), () {
        if (sequence == _sendSequence) _settled();
      });
    }
    return ok;
  }

  void _settled() {
    _sendSequence++;
    _sentPosition = null;
    pending.value = null;
    sentShowing.value = false;
    _sentTimer?.cancel();
  }

  /// Sends commands in order; false (and a status line) when one is not sent or refused. Every live
  /// command passes here: the seam for practice mode (owner: after the first services), which will
  /// drive the operator's monitors without touching the outputs.
  Future<bool> _send(List<LiveCommand> cmds, {bool needsPlan = false, int? sequence}) async {
    if (!liveControlsAvailable) return false;
    final session = librarySession.value;
    try {
      // A browser can show the first rundown before the booth has selected
      // one. Opening the page or monitoring must never switch the service.
      final id = playlistId.value;
      final selecting = _selecting;
      if (needsPlan && (id == null || _awaitingPosition && core is CoreClient ||
          cmds.any((c) => c.hasExpected() && (c.expected.rundownId != id || c.expected.run != run.value)))) {
        say(const StatusNote(Note.planChanged));
        return false;
      }
      if (needsPlan && id != null) {
        if (selecting != null) {
          // Never send an item index to the previous service while the booth
          // is still deciding whether the new rundown can be selected.
          if (selecting.id != id || !await selecting.result) return false;
        } else if (air.value.playlist == null && !_awaitingPosition) {
          await core.live(_selectPlan(id));
          if ((air.value.playlist ?? id) != id) return false;
        }
        if (!liveControlsAvailable || playlistId.value != id || sequence != null && sequence != _sendSequence) return false;
      }
      final current = sequence == null ? cmds : pending.value?.commands;
      if (current == null || session != librarySession.value) return false;
      for (final command in current) {
        if (sequence != null && sequence != _sendSequence) return false;
        final response = await core.live(command);
        // A late reply must not create an Undo receipt or continue a
        // sequence on a different booth, even if the rundown ID matches.
        if (session != librarySession.value) return false;
        if (sequence != null && sequence == _sendSequence && response.done.hasLiveFrame()) {
          _takeFrame = response.done.liveFrame;
        }
      }
      return true;
    } on CoreError catch (e) {
      if (session != librarySession.value) return false;
      say(switch (e.code) {
        ErrorCode.ERROR_CODE_CORE_UNAVAILABLE => const StatusNote(Note.notSent),
        ErrorCode.ERROR_CODE_STALE_REVISION when cmds.any((c) => c.hasExpected()) =>
          const StatusNote(Note.planChanged),
        ErrorCode.ERROR_CODE_STALE_REVISION when cmds.any((c) => c.hasProp() && c.prop.hasGraphic()) =>
          const StatusNote(Note.graphicChanged),
        _ => StatusNote(Note.refused, arg: e.message),
      });
      return false;
    }
  }

  void _dismissNote() {
    _noteTimer?.cancel();
    _takeHint = null;
    note.value = null;
  }

  void say(StatusNote n, {bool untilTake = false}) {
    _takeHint = untilTake ? n : null;
    note.value = n;
    _noteTimer?.cancel();
    _noteTimer = Timer(const Duration(seconds: 8), () {
      if (note.value == n) _dismissNote();
    });
  }

  // ------------------------------------------------------------------ scripture

  /// The Bibles the core holds (empty while they load) and the translation in use; the last one
  /// chosen stays chosen.
  final bibles = ValueNotifier<List<BibleInfo>>(const []);
  final bible = ValueNotifier<String>('TB');

  Future<void> loadBibles() async {
    if (bibles.value.isNotEmpty) return;
    try {
      final r = await core.request(Request(listBibles: ListBibles()));
      haveBibles(r.bibles.bibles);
    } on CoreError {
      // not connected or still loading: the search asks again when it opens
    }
  }

  void haveBibles(List<BibleInfo> list) {
    bibles.value = list;
    if (list.isNotEmpty && !list.any((b) => b.abbreviation == bible.value)) bible.value = list.first.abbreviation;
  }

  Future<Scripture> lookupScripture(String reference) async => (await core.request(
    Request(
      lookupScripture: LookupScripture(bible: bible.value, reference: reference),
    ),
  )).scripture;

  Future<List<ScriptureHit>> searchScripture(String words) async => (await core.request(
    Request(
      searchScripture: SearchScripture(bible: bible.value, query: words, limit: 50),
    ),
  )).scriptureHits.hits;

  Future<Presentation> previewScripture(String reference, {int parts = 0, ScriptureFormat format = plainScripture}) async => (await core.request(
    Request(makeScripture: MakeScripture(bible: bible.value, reference: reference, fitOutputs: true, preview: true, slideParts: parts,
      verseNumbers: format.numbers, translationInReference: format.translation)),
  )).presentation.presentation;

  // The search preview and the insert must agree even if the operator moves
  // to a different card while the passage is open.
  int get scriptureInsertIndex {
    final size = playlist?.items.length ?? 0;
    return ((place ?? viewed.value ?? size - 1) + 1).clamp(0, size);
  }

  /// Makes the passage a presentation in the Ayat library, puts it in the playlist right after the
  /// live item (so the item numbers the core is playing from do not move) and makes its first slide
  /// next: Space shows it. Throws [CoreError] when the core refuses, [StateError] with no playlist.
  Future<void> addScripture(String reference, String label, {int parts = 0, ScriptureFormat format = plainScripture, bool beside = false}) async {
    final id = playlist?.id;
    if (id == null) throw StateError('no playlist');
    final session = librarySession.value;
    final version = bible.value;
    final p = await prepareScripture(reference, parts: parts, format: format);
    _checkSession(session);
    final pl = playlist;
    if (pl == null || pl.id != id) throw StateError('rundown changed');
    final at = scriptureInsertIndex;
    final name = '$label ($version)';
    // Use the same serialized edit path as the storyboard. A native rundown
    // needs EditRundown and its segment IDs, even when opened from Live.
    await editPlaylist(id, [PlaylistOp(insert: ItemInsert(
      index: at, item: PlaylistItem(presentation: PresentationItem(name: name, presentationId: p.id)),
    ))], stillCurrent: () => playlist?.id == id && playlist?.revision == pl.revision);
    _checkSession(session);
    if (playlist?.id != id) return;
    final items = playlist!.items;
    final index = items.elementAtOrNull(at)?.presentation.presentationId == p.id
        ? at : items.indexWhere((item) => item.hasPresentation() && item.presentation.presentationId == p.id);
    if (index < 0) return;
    _insertedReading = _flatShown?.ids.elementAtOrNull(index);
    if (!beside) viewed.value = index;
    cue.value = itemTarget(index);
    if (cue.value != null) say(StatusNote(Note.scriptureAdded, arg: name, presentationId: p.id));
  }

  /// A verse from beside a presentation: on air at once, or next. A reading that already stands in the
  /// segment is used again. After it the booth goes back to the slide that was on air.
  Future<void> takeVerse(String reference, String label, {int? row, required bool live}) async {
    final here = viewed.value ?? liveItem;
    final name = '$label (${bible.value})';
    row ??= here == null ? null : readingsNear(here).where((i) =>
        lib.value.presentations[playlist!.items[i].presentation.presentationId]?.name == name).firstOrNull;
    // A reading that has been on air is passed over afterwards. A direct take brings it back, and so must this.
    final visit = ServiceTiming.from(this), card = row == null ? null : _flatShown?.ids.elementAtOrNull(row);
    if (row != null && !live && isSkipped(row)) {
      if (visit == null || card == null) {
        row = null;
      } else {
        await changeRun(visit, SegmentControl_Action.RESTORE_ITEMS, cards: [card]);
        if (_flatShown?.ids.elementAtOrNull(row) != card || isSkipped(row)) return;
      }
    }
    if (row == null) {
      await addScripture(reference, label, beside: true);
    } else {
      _insertedReading = _flatShown?.ids.elementAtOrNull(row);
      cue.value = itemTarget(row);
    }
    final target = cue.value;
    if (live && !clickCues && target != null) await send(target, explicit: true);
  }

  Future<Presentation> prepareScripture(String reference, {int parts = 0, ScriptureFormat format = plainScripture}) async {
    final session = librarySession.value;
    final made = (await core.request(
      Request(
        makeScripture: MakeScripture(bible: bible.value, reference: reference, fitOutputs: core.protocolMinor >= 14, slideParts: parts,
          verseNumbers: format.numbers, translationInReference: format.translation),
      ),
    )).presentation;
    _checkSession(session);
    final p = made.presentation;
    final d = Doc(p, made.revision);
    _cache(p.id, d);
    if (!lib.value.presentations.containsKey(p.id)) {
      lib.value = _withSummary(
        lib.value,
        PresentationSummary(
          id: p.id,
          name: p.name,
          library: p.library,
          revision: made.revision,
          slides: d.order.length,
        ),
      );
    }
    docsVersion.value++;
    return p;
  }

  Future<void> _settingsWrites = Future.value();

  /// SetSettings replaces the whole configuration. Keep each read, edit and
  /// confirmation together, even if the operator switches pages or opens Help.
  Future<T> writeSettings<T>(Future<T> Function() write) {
    final session = librarySession.value;
    final done = _settingsWrites.then((_) {
      _checkSession(session);
      return write();
    });
    _settingsWrites = done.then<void>((_) {}, onError: (Object _) {});
    return done;
  }

  Future<void> _playlistEdits = Future.value();

  /// Plan's edits to playlist [id], one at a time: each goes out against the revision the one before
  /// brought, so quick edits never collide. Throws [CoreError] when the core refuses.
  Future<void> editPlaylist(String id, List<PlaylistOp> ops, {Item? restore, bool Function()? stillCurrent}) {
    final session = librarySession.value;
    final done = _playlistEdits.then((_) async {
      _checkSession(session);
      if (stillCurrent != null && !stillCurrent()) {
        throw CoreError(ErrorCode.ERROR_CODE_STALE_REVISION, 'The playlist changed.');
      }
      final tp = lib.value.template(id);
      if (tp != null) {
        await editTemplate(templateOf(rundownAfter(flat(templateRundown(tp)), ops, restore: restore)));
        return;
      }
      final rd = lib.value.rundown(id);
      if (rd != null) {
        // a rundown changes as a whole (EditRundown); the list's edit becomes the rundown after it
        await editRundown(rundownAfter(flat(rd), ops, restore: restore));
        return;
      }
      final pl = lib.value.playlist(id);
      if (pl == null) throw StateError('no playlist $id');
      final r = await core.request(Request(editPlaylist: EditPlaylist(id: id, baseRevision: pl.revision, ops: ops)));
      await _until(session, () => (lib.value.playlist(id)?.revision ?? Int64.ZERO) >= r.done.revision, legacy: true);
    });
    _playlistEdits = done.catchError((_) {});
    return done;
  }

  /// Copies a picture or video into the library's media folder on the core's computer; the copy's path.
  Future<String> importMedia(String path, {bool background = false}) async => (await core.request(
    Request(importMedia: ImportMedia(path: path, background: background)),
    timeout: const Duration(seconds: 310),
  )).done.id;

  /// Points every slide of presentation [id] that brings background [from] at [to] instead (Replace in
  /// Edit's inspector); applies at once, and a slide on air shows the new background when it is sent.
  Future<void> replaceBackground(String id, String from, String to) async {
    final d = doc(id);
    if (d == null) return;
    final p = d.presentation.deepCopy();
    for (final g in p.groups) {
      for (final sl in g.slides) {
        for (final a in sl.actions) {
          if (a.hasMedia() && !a.media.foreground && a.media.path == from) a.media.path = to;
        }
      }
    }
    await core.request(Request(editPresentation: EditPresentation(id: id, baseRevision: d.revision, ops: [PresentationOp(replace: p)])));
  }

  /// Replaces a rundown (or creates one: [next] without an id, or [create] from a template). Applies
  /// at once. Only the explicit countdown action can affect the live segment.
  Future<String> editRundown(Rundown next, {NewRundown? create, bool delete = false, LiveCountdownTarget? applyCountdown}) async {
    final session = librarySession.value;
    final base = delete ? next.revision : lib.value.rundown(next.id)?.revision ?? Int64.ZERO;
    final e = EditRundown(id: next.id, baseRevision: base, applyCountdown: applyCountdown);
    if (create != null) {
      e.create_5 = create;
    } else if (delete) {
      e.delete = Empty();
    } else {
      e.replace = next.deepCopy()..clearProgress();
    }
    final r = await core.request(Request(editRundown: e));
    final id = r.done.id.isEmpty ? next.id : r.done.id;
    if (delete) {
      await _untilRemoved(session, () => lib.value.rundown(id) == null);
    } else {
      await _until(session, () => (lib.value.rundown(id)?.revision ?? Int64.ZERO) >= r.done.revision);
    }
    return id;
  }

  /// Replaces, creates (no id) or deletes a template; applies at once.
  Future<String> editTemplate(Template next, {bool delete = false}) async {
    final session = librarySession.value;
    final base = delete ? next.revision : lib.value.template(next.id)?.revision ?? Int64.ZERO;
    final e = EditTemplate(id: next.id, baseRevision: base);
    if (delete) {
      e.delete = Empty();
    } else {
      e.replace = next;
    }
    final r = await core.request(Request(editTemplate: e));
    final id = r.done.id.isEmpty ? next.id : r.done.id;
    if (delete) {
      await _untilRemoved(session, () => lib.value.template(id) == null);
    } else {
      await _until(session, () => (lib.value.template(id)?.revision ?? Int64.ZERO) >= r.done.revision);
    }
    return id;
  }

  Future<void> deleteSource(PresentationSummary source) async {
    final session = librarySession.value;
    await core.request(Request(editPresentation: EditPresentation(
      id: source.id, baseRevision: source.revision, ops: [PresentationOp(delete: Empty())],
    )));
    await _untilRemoved(session, () => !lib.value.presentations.containsKey(source.id));
  }

  Future<void> _untilRemoved(String? session, bool Function() removed) async {
    await _until(session, removed);
    if (!removed()) throw CoreError(ErrorCode.ERROR_CODE_CORE_UNAVAILABLE, 'Deletion not confirmed.');
  }

  /// A reply or a matching revision from a replacement booth cannot
  /// confirm an earlier edit. Legacy playlists report a late event to Search.
  Future<void> _until(String? session, bool Function() there, {bool legacy = false}) async {
    _checkSession(session);
    if (there()) return;
    final arrived = Completer<void>();
    void check() {
      if (!arrived.isCompleted && (librarySession.value != session || there())) arrived.complete();
    }

    lib.addListener(check);
    try {
      if (legacy) {
        await arrived.future.timeout(const Duration(seconds: 2));
      } else {
        await arrived.future.timeout(const Duration(seconds: 5), onTimeout: () {});
      }
      _checkSession(session);
    } finally {
      lib.removeListener(check);
    }
  }

  // ------------------------------------------------------------------ clears, looks, timers, undo

  static const _clearNote = {
    Layer.LAYER_ALL: Note.allCleared,
    Layer.LAYER_SLIDE: Note.slideCleared,
    Layer.LAYER_BACKGROUND: Note.mediaCleared,
    Layer.LAYER_PROPS: Note.propsCleared,
    Layer.LAYER_AUDIO: Note.audioStopped,
    Layer.LAYER_MESSAGES: Note.messageHidden,
  };

  /// F1 to F6. Nothing happens when the layer is already empty. The core keeps the layers before each
  /// clear, so Undo (Ctrl+Z, or the status line) brings everything back, the audio track included.
  /// "Start again from the top" (several services a day): before the first item, done marks cleared,
  /// timers back to their start, stage message cleared, the next run; nothing on air changes. The UI
  /// asks first while something is on air.
  Future<void> startOver() async {
    final id = playlistId.value;
    final previous = run.value;
    final plan = _flatShown?.rundown;
    final command = LiveCommand(startOver: Empty(), expected: plan == null ? null : _expected(plan));
    if (id == null || !await _send([command], needsPlan: true) || playlistId.value != id) return;
    done.value = const <int>{};
    skipped.value = const {};
    serviceClock.value = null;
    if (run.value == previous) run.value++;
    _prepareOpening();
  }

  /// The closing slide can still be on air, or F1 can have cleared it.
  /// Space must start this service's first playable card in either case.
  void _prepareOpening() {
    _lastSlide = null;
    _resetReading();
    _removedCard = null;
    final first = _firstPlayable(-1, 1);
    viewed.value = first;
    cue.value = first == null ? null : itemTarget(first);
  }

  Future<void> clear(Layer layer) async {
    if (layer == Layer.LAYER_BACKGROUND && backgroundOff.value) {
      if (await _send([LiveCommand(showBackground: Empty())])) _dismissNote();
      return;
    }
    if (!air.value.has(layer)) return;
    if (await _send([LiveCommand(clear_8: layer)])) say(StatusNote(_clearNote[layer]!, undo: true));
  }

  LiveCommand? _audioCommand(String path, {int step = 0}) {
    for (final p in lib.value.audio) {
      final i = p.items.indexWhere((it) => it.hasMedia() && it.media.path == path);
      if (i >= 0 && i + step < p.items.length) {
        return LiveCommand(playAudio: AudioItem(playlistId: p.id, index: i + step));
      }
    }
    return null;
  }

  Future<bool> setLook(String name) async {
    final a = air.value;
    // Even a preset with the same name can supersede a newer card design.
    if (a.revisedSlide == null && !showingTakeHint && a.look == name && a.lookPicked && (!lib.value.stageLayouts.contains(name) ||
        lib.value.screens.where((s) => s.stage).every((s) => a.stage[s.id] == name))) {
      return boothConnected;
    }
    // one display preset sets every screen: its look and, on Layar stage, the stage layout of its name
    final ok = await _send([LiveCommand(setDisplayPreset: name)]);
    if (ok) say(StatusNote(Note.lookChanged, arg: name, undo: true));
    return ok;
  }

  /// The monitor and the display picker share one command. Only telemetry
  /// can change the eye or the picture, including changes from another client.
  bool get canSetVisibility => core.protocolMinor >= 14 && !remoteReadOnly && boothConnected;

  bool get canStandby => core.protocolMinor >= 74 && liveControlsAvailable;

  /// Standby on or off. Showing a slide or media also ends it (the core decides).
  Future<void> setStandby(bool on) async {
    if (canStandby && standby.value != on) await _send([LiveCommand(standby: on)]);
  }

  Future<void> setOutputVisible(String screen, bool visible) async {
    if (!canSetVisibility || changingOutputs.value.contains(screen) ||
        hiddenOutputs.value.contains(screen) != visible || !lib.value.screens.any((out) => out.id == screen)) {
      return;
    }
    final session = librarySession.value;
    changingOutputs.value = {...changingOutputs.value, screen};
    try {
      await _send([LiveCommand(setOutputVisible: SetOutputVisible(screenId: screen, visible: visible))]);
    } finally {
      if (session == librarySession.value) changingOutputs.value = {...changingOutputs.value}..remove(screen);
    }
  }

  Future<bool> setStageLayout(String screenId, String name) =>
      _send([LiveCommand(setStageLayout: SetStageLayout(screenId: screenId, name: name))]);

  /// The look follows the slides again (their own look, else the one for what they show). Undoable.
  Future<bool> autoLook() async {
    if (!air.value.lookPicked && air.value.stagePicked.isEmpty) return boothConnected;
    final ok = await _send([LiveCommand(autoDisplayPreset: Empty())]);
    if (ok) say(const StatusNote(Note.lookAuto, undo: true));
    return ok;
  }

  /// One stage screen's layout follows the slides again.
  Future<bool> autoStageLayout(String screenId) => _send([LiveCommand(autoStageLayout: screenId)]);

  Future<bool> controlStageTimer(StageTimerCommand command) {
    final active = stageTimer.value;
    if (!supportsStageTimer || !liveControlsAvailable ||
        (command.hasStartSeconds() ? active != null : active == null || command.runId != active.runId)) {
      return Future.value(false);
    }
    return _send([LiveCommand(stageTimer: command)]);
  }

  /// Resetting the sermon timer by mistake loses the count, so a reset says so with Undo.
  Future<bool> timer(String name, TimerOp op) async {
    final ok = await _send([LiveCommand(timer: TimerCommand(name: name, op: op))]);
    if (ok && op == TimerOp.TIMER_OP_RESET) {
      say(StatusNote(Note.timerReset, arg: name, undo: true));
    }
    return ok;
  }

  Future<bool> setTimeLeft(String name, int seconds) =>
      _send([LiveCommand(timer: TimerCommand(name: name, op: TimerOp.TIMER_OP_SET, seconds: seconds.toDouble()))]);

  /// Ends the laptop's connection. Its page can connect again with the same code.
  Future<void> disconnectLaptop() => core.request(Request(disconnectLaptop: Empty()));

  Future<bool> stageMessage(String? text) =>
      _send([LiveCommand(stageMessage: text == null ? StageMessage() : StageMessage(text: text))]);

  Future<bool> controlSegment(SegmentState segment, SegmentControl_Action action, {Int64? revision}) => _send([
    LiveCommand(segmentControl: SegmentControl(
      rundownId: segment.rundownId, segmentId: segment.segmentId, started: segment.started, action: action, rundownRevision: revision,
    )),
  ]);

  Future<void> prop(String name, bool on) => _send([LiveCommand(prop: Prop(name: name, on: on))]);

  Future<void> playAudio(String playlistId, int index) =>
      _send([LiveCommand(playAudio: AudioItem(playlistId: playlistId, index: index))]);

  /// The next track of the audio playlist that holds the track on air, if there is one.
  LiveCommand? get nextTrack => air.value.audio == null ? null : _audioCommand(air.value.audio!, step: 1);

  /// The spelling net corrected text that came in (an edit, an import, the adjudicator): a quiet note
  /// with Undo, never a dialog. What the operator accepted himself needs no note.
  void _noteCorrections(PresentationChanged c) {
    // a space taken off a line end changes nothing the screens show: no note for it
    final made = c.corrections.where((x) => x.decidedBy != 'operator' && x.before.trim() != x.after.trim()).toList();
    if (made.isEmpty) return;
    say(
      StatusNote(
        Note.corrected,
        arg: lib.value.presentations[c.id]?.name ?? c.summary.name,
        undo: true,
        count: made.length,
        presentationId: c.id,
        revision: c.revision.toInt(),
        corrections: [for (final x in made) x.id],
      ),
    );
  }

  /// Puts back the text the spelling corrections of [n] replaced; the core then leaves it alone.
  Future<void> _undoCorrections(StatusNote n, {Int64? revision}) async {
    try {
      await core.request(
        Request(
          editPresentation: EditPresentation(
            id: n.presentationId,
            baseRevision: revision ?? Int64(n.revision),
            ops: [PresentationOp(undoCorrections: UndoCorrections(ids: n.corrections))],
          ),
        ),
      );
    } on CoreError catch (e) {
      // typing went on since: the undo finds its words wherever they are now
      if (e.code == ErrorCode.ERROR_CODE_STALE_REVISION && revision == null && e.currentRevision != null) {
        return _undoCorrections(n, revision: e.currentRevision);
      }
      say(
        e.code == ErrorCode.ERROR_CODE_CORE_UNAVAILABLE
            ? const StatusNote(Note.notSent)
            : StatusNote(Note.refused, arg: e.message),
      );
    }
  }

  /// A stale editor receipt must never undo a live clear. Only the Live
  /// shortcut can use the booth history without a visible, undoable receipt.
  /// Deletes in the library that Ctrl+Z in Edit can still take back, newest last.
  final libraryUndo = <Future<void> Function()>[];

  Future<void> undo({bool fromLive = false}) async {
    final n = note.value;
    if (!fromLive && n?.undo != true) return;
    _dismissNote();
    if (n?.onUndo != null) return n!.onUndo!();
    if (n != null && n.corrections.isNotEmpty) return _undoCorrections(n);
    return _undoBooth();
  }

  Future<void> _undoBooth() async {
    try {
      await core.live(LiveCommand(undo: Empty()));
    } on CoreError catch (e) {
      say(
        e.code == ErrorCode.ERROR_CODE_REJECTED
            ? const StatusNote(Note.nothingToUndo)
            : const StatusNote(Note.notSent),
      );
    }
  }
}
