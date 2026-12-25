import 'package:flutter/widgets.dart';

import '../api/pb/api.pb.dart' show BackgroundChoice, ContentKind, LookInfo, MediaAsset, MediaPoster, PresentationItem,
    RenderOutput, Request, Slide, SongCue, SongPage, SongPlanRequest;
import '../backgrounds/camera.dart';
import '../backgrounds/catalog.dart';
import '../backgrounds/preview.dart' show BackgroundStill;
import '../editors/draw.dart' show modelColor;
import '../editors/look_editor.dart' show cardPreset, songBackgroundChoice, songPresetName;
import '../settings/setup.dart';
import '../state/show.dart';
import '../state/slides.dart';
import 'air_pane.dart' show programScreen;
import 'media_preview.dart';

enum SlideBackdrop { none, solid, artwork, media }

typedef SlideBackground = Widget Function(Widget Function(SlideBackdrop) content, bool hasWords);
typedef _Compose = Widget Function(Widget? picture);

/// The grid shows the audience's artwork behind readable, reflowed words.
/// Never run a player or render an output frame for each tile. Files share
/// the deck poster queue. A song needs only cue metadata for its arrangement.
class SlideBackgrounds {
  SlideBackgrounds(this.posters);
  final LibraryPosters posters;

  /// The grid, the next slide beside it and the pictures in Edit ask for the same songs. One answer serves them all.
  static final _shared = Expando<Map<(Doc, String, int), Future<List<SongCue>>>>();
  Map<(Doc, String, int), Future<List<SongCue>>> get _plans => _shared[posters.core] ??= {};

  /// The backgrounds the church made, by their saved recipe.
  List<BackgroundChoice> church = const [];

  SlideBackground? Function(int) cards(ShowController show, SetupController? setup, int? item,
      Doc doc, List<SlideRef> order, {int? current, ({PresentationItem card, String? segment})? planned}) {
    final p = doc.presentation;
    church = setup?.looks.value?.backgrounds ?? const [];
    final screen = programScreen(show.lib.value);
    // Edit names the card itself: its rundown does not have to be the one in Live.
    final card = planned?.card ?? (item == null ? null : show.playlist?.items.elementAtOrNull(item)?.presentation);
    final segment = planned == null ? show.segmentOf(item) : null;
    final live = planned == null ? show.liveSegment.value : null;
    var segmentPath = planned == null ? segment?.media.backgroundPath : planned.segment;
    // A new segment file takes effect at the next card boundary. An unchanged
    // file stays hidden until the operator restores it, even across that boundary.
    if (live != null && live.rundownId == show.playlistId.value && live.segmentId == segment?.id &&
        (current != null || live.media.backgroundPath == segmentPath)) {
      segmentPath = live.backgroundVisible ? live.media.backgroundPath : null;
    }
    final shared = card?.backgroundPath.isNotEmpty == true ? card!.backgroundPath : segmentPath;
    final song = p.library == 'Song' || p.library == 'SING';
    final defaults = song && setup != null
        ? setup.looks.value?.looks.where((l) => l.name == songPresetName(setup)).firstOrNull : null;
    final looks = <(ContentKind, String?), LookInfo?>{};
    final air = show.air.value;
    late final sequence = order.map((ref) => ref.slide.id).join('\u0000');
    // Actions persist across pages. Scan only as far as the grid has built,
    // and ignore skipped pages when carrying their look or media forward.
    final history = <({String? look, String? path, int occurrence, bool clear})>[];
    final occurrences = <String, int>{};
    String? named, path;
    return (int index) {
      final ref = order[index];
      final slide = ref.slide;
      if (ref.pageImage != null) return null;
      return (content, hasWords) {
        final fill = slide.background.length == 4 ? modelColor(slide.background) : null;
        Widget compose(Widget? picture, {bool embedded = false, SlideBackdrop source = SlideBackdrop.media}) {
          if (picture == null && (fill == null || fill.a == 0)) return content(SlideBackdrop.none);
          final backdrop = picture == null ? SlideBackdrop.solid : source;
          return Stack(fit: StackFit.expand, children: [
            if (picture != null) IgnorePointer(child: ExcludeSemantics(child: picture)),
            if (fill != null && fill.a > 0 && (!embedded || picture == null)) ColoredBox(color: fill),
            if (hasWords) ...[
              if (backdrop == SlideBackdrop.artwork && ref.enabled)
                const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(
                  colors: [Color(0x26000000), Color(0x77000000), Color(0x77000000), Color(0x26000000)],
                  stops: [0, .3, .7, 1],
                )))
              else
                ColoredBox(color: ref.enabled ? const Color(0x99000000) : const Color(0xcc000000)),
              content(backdrop),
            ],
          ]);
        }
        // A full-bleed picture beneath authored words is part of the slide.
        // Keep small logos and inset pictures out of the background layer.
        if (slide.size.length == 2) {
          for (final element in slide.elements.reversed) {
            if (!element.hasImage() && !element.hasVideo()) continue;
            final rect = element.hasImage() ? element.image.rect : element.video.rect;
            if (rect.length != 4 || rect[0] > 0 || rect[1] > 0 ||
                rect[0] + rect[2] < slide.size.first || rect[1] + rect[3] < slide.size.last) {
              continue;
            }
            final path = element.hasImage() ? element.image.path : element.video.path;
            if (path.isNotEmpty && (element.hasImage() ? element.image.opacity : element.video.opacity) > 0) {
              return _file(screen?.id ?? '', path, (picture) => compose(picture, embedded: true));
            }
          }
        }
        if (screen == null || fill?.a == 1) return compose(null);
        while (history.length <= index) {
          final row = order[history.length];
          var look = named, media = path, clear = false;
          for (final a in row.slide.actions) {
            if (a.hasAudienceLook()) look = a.audienceLook;
            if (a.hasMedia() && !a.media.foreground) media = a.media.path;
            if (a.clear_5 == 'background' || a.clear_5 == 'all' || a.clearGroup.toLowerCase() == 'clear all') {
              media = null;
              clear = true;
            }
          }
          if (row.enabled) {
            named = look;
            path = media;
          }
          final occurrence = occurrences.update(row.slide.id, (n) => n + 1, ifAbsent: () => 1);
          history.add((look: look, path: media, occurrence: occurrence, clear: clear));
        }
        final state = history[index];
        final shown = slideKind(p, slide);
        // A slide of a song without words keeps the preset of its lyrics, as on the screens.
        final kind = song && shown == ContentKind.CONTENT_KIND_UNSPECIFIED ? ContentKind.CONTENT_KIND_LYRICS : shown;
        final name = current != null && air.lookPicked ? air.look : state.look;
        final look = looks.putIfAbsent((kind, name), () => cardPreset(setup, kind, card ?? PresentationItem(),
            name, plainByDefault: p.library.toLowerCase() == 'liturgi').look);
        final row = look?.screens.where((r) => r.screenId == screen.id).firstOrNull;
        if (row?.background == false) return compose(null);
        final design = row?.design;
        if (design != null && design.backgroundColor.length == 4) {
          return compose(ColoredBox(color: modelColor(design.backgroundColor)), source: SlideBackdrop.solid);
        }
        String? file({String? onAir}) => [design?.backgroundPath, onAir, shared,
          state.path, if (!state.clear) look?.background].whereType<String>().where((s) => s.isNotEmpty).firstOrNull;
        // Imported files can hold their own lettering. The built-in backgrounds never do.
        _Compose on(String file) => (picture) => compose(picture, source: inLibrary(file) ? SlideBackdrop.artwork : SlideBackdrop.media);
        Widget planned() {
          if (file() case final file?) return _file(screen.id, file, on(file));
          if (!song || screen.alpha || state.clear) return compose(null);
          if (shown != ContentKind.CONTENT_KIND_LYRICS && !_wordless(slide)) return compose(null);
          final choice = songBackgroundChoice(look, defaults, screen.id, slide.id, state.occurrence);
          Widget artwork(Widget? picture) => compose(picture, source: SlideBackdrop.artwork);
          Widget automatic() {
            if (posters.core.protocolMinor < 81 || !show.boothConnected) return compose(null);
            final plans = _plans, id = (doc, sequence, choice.profile);
            final plan = plans.putIfAbsent(id, () => _plan(p.name, order, choice.profile)
              ..then((_) {}, onError: (_) { plans.remove(id); })); // a booth that did not answer can be asked again
            if (plans.length > 60) plans.remove(plans.keys.first);
            return FutureBuilder<List<SongCue>>(
              key: ValueKey(plan), future: plan,
              builder: (context, state) {
                final cues = state.data ?? const <SongCue>[];
                final cue = cues.take(index + 1).where((c) => c.energy > 0).lastOrNull ?? cues.where((c) => c.energy > 0).firstOrNull;
                return cue == null ? compose(null) : _made(cue.scene, artwork);
              },
            );
          }
          if (choice.scene case final scene?) return _made(scene.scene, artwork, camera: isCamera(scene.scene) ? automatic() : null);
          return automatic();
        }
        // The booth also names the scene that the song brings by itself. The tile already shows that one.
        final onAir = index == current ? air.background ?? '' : '';
        if (onAir.isEmpty || inLibrary(onAir) && file() == null) return planned();
        final now = file(onAir: onAir)!;
        return _file(screen.id, now, on(now), waiting: now == file() ? null : planned());
      };
    };
  }

  Future<List<SongCue>> _plan(String title, List<SlideRef> order, int profile) async {
    final plan = SongPlanRequest(profile: profile, pages: [
      for (final ref in order) SongPage(section: ref.group.name, text: ref.enabled ? ref.text.replaceAll('\u2060', '') : ''),
    ]);
    final result = await posters.core.request(Request(renderOutput: RenderOutput(title: title, slide: Slide(), plan: plan)));
    return result.outputPicture.cues;
  }

  /// [camera] is what the screens show while a camera sends nothing.
  Widget _made(String path, _Compose compose, {Widget? camera}) {
    if (readyPicture(path) case final picture?) {
      return Image.asset(picture, fit: BoxFit.cover, excludeFromSemantics: true,
        frameBuilder: (_, child, frame, _) => compose(frame == null ? null : child),
        errorBuilder: (_, _, _) => compose(null));
    }
    final own = churchBackground(path, church);
    if (own != null && isCamera(path)) return CameraPicture(key: ValueKey(path), core: posters.core, path: path, words: false, place: compose, instead: camera ?? compose(null));
    return compose(own == null ? null : BackgroundStill(core: posters.core, path: path, version: '${own.recipe.hashCode}', width: 320));
  }

  /// [waiting] stays in view until the picture of [path] is ready.
  Widget _file(String screen, String path, _Compose compose, {Widget? waiting}) {
    Widget image(MediaPoster? poster) => poster == null ? posters.unavailable(path) ? compose(null) : waiting ?? compose(null) :
        posterImage(poster, fit: BoxFit.cover, fallback: compose(null),
            frameBuilder: (_, child, frame, _) => frame == null ? waiting ?? compose(null) : compose(child));
    if (inLibrary(path)) return _made(path, compose);
    return WithLibraryPoster(cache: posters, media: MediaAsset(path: path),
      builder: (_, poster) => image(poster));
  }
}

// The same rule as `wordless` in core/src/show/song.rs: only the text is gone, so the background stays.
bool _wordless(Slide slide) => !slide.hasSourceText() && slide.background.isEmpty &&
    !slide.actions.any((a) => a.media.foreground || a.clear_5.isNotEmpty || a.hasClearGroup() || a.stageOnly) &&
    slide.elements.every((e) => e.hasText() ? e.text.text.trim().isEmpty
        : e.hasShape() && !e.shape.hasStyle() && e.shape.color.take(3).every((v) => v == 0));
