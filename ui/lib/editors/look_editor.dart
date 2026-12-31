import 'dart:async';
import 'dart:convert' show jsonDecode, jsonEncode;
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui show Shadow, ImageFilter;

import 'package:intl/intl.dart' show DateFormat;

import 'package:flutter/foundation.dart' show kIsWeb, listEquals;
import 'package:flutter/widgets.dart' hide Element;
import 'package:flutter/services.dart' show LogicalKeyboardKey, rootBundle;

import '../api/pb/api.pb.dart' hide Align, Gradient, Image;
import '../api/pb/api.pb.dart' as pb show Align, Gradient, Image, Shadow, Action;
import '../api/client.dart' show CoreError;
import '../backgrounds/browser.dart';
import '../backgrounds/catalog.dart';
import '../design/icons.dart';
import '../design/layout.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../settings/fields.dart';
import '../platform/windows.dart' show pickPicture, pickMedia;
import '../settings/setup.dart';
import '../show/air_pane.dart' show programScreen, liveOutputName;
import '../show/keys.dart' show EditorWindow;
import '../show/output_status.dart' show isBroadcastOutput, screenLabel;
import '../show/playlist_pane.dart' show Watch, MpActionMenu;
import '../show/media_preview.dart' show clipTime, defaultSegmentCountdown, loadPoster, matchesMedia, mediaDisambiguation, MediaPreview;
import '../plan/plan.dart' as media_path show isVideo;
import '../state/show.dart' show Core, Lib, Note, StatusNote, itemLabel;
import '../state/slides.dart';
import '../state/verse_pages.dart';
import 'canvas.dart';
import 'draft_words.dart';
import 'drafts.dart';
import 'entrance.dart';
import 'draw.dart';
import 'fields.dart';
import 'font_picker.dart';
import 'layout.dart';
import 'output_picture.dart';
import 'shape_paint.dart';
import 'stage_draw.dart';

part 'output_editor.dart';
part 'song_direction.dart';
part 'output_compare.dart';
part 'output_fields.dart';
part 'output_assets.dart';
part 'output_examples.dart';
part 'output_rail.dart';
part 'output_overview.dart';
part 'output_layouts.dart';
part 'output_shapes.dart';
part 'output_designs.dart';

/// What the operator was viewing when they entered a shared preset from a card.
typedef PresetExample = ({String name, String title, String screen, int page, List<SlideRef> slides,
  String background, SegmentMedia? segment, MediaItem? media, OutputCue? upcoming});

/// Authored cards and standalone media go through the same output renderer.
/// The real clip range and aspect ratio are applied separately from the source.
SlideRef mediaSlide(MediaItem media) {
  const rect = [0.0, 0.0, 1920.0, 1080.0];
  return SlideRef(0, Slide(id: 'picture:${media.path}', label: media.name, size: [1920,1080],
    enabled: true, elements: [
      if (media_path.isVideo(media.path))
        Element(video: Video(rect: rect, path: media.path, opacity: 1, looping: media.playback.onEnd == MediaEnd.MEDIA_END_LOOP))
      else
        Element(image: pb.Image(rect: rect, path: media.path, opacity: 1)),
    ]), Group());
}

const audience = Size(1920, 1080);
const _fixedText = '@fixed-text';

List<double> _coordinates(Element e) => e.hasText() ? e.text.rect : e.hasImage() ? e.image.rect : e.hasVideo() ? e.video.rect : e.shape.rect;
Rect _layerRect(Element layer) => rectOf(_coordinates(layer));

List<String> _templateWords(List<Element> layers, List<TextBox> words) {
  final remaining = [...words];
  final scripted = words.any((t) => t.name == 'Scripture verse') && words.any((t) => t.name == 'Scripture reference');
  final slots = [for (final (i, el) in layers.indexed) if (el.hasText() && el.text.name != _fixedText) i];
  int? reference;
  if (scripted && slots.length > 1) {
    reference = slots.where((i) => RegExp('ref|rujuk', caseSensitive: false).hasMatch(layers[i].text.name)).firstOrNull
      ?? slots.reduce((a, b) => layers[a].text.size < layers[b].text.size ? a : b);
  }
  return [
    for (final (i, layer) in layers.indexed)
      if (!layer.hasText()) '' else if (layer.text.name == _fixedText) layer.text.text
      else if (scripted && slots.length == 1) words.map((t) => t.text).join('\n')
      else if (scripted)
        words.where((t) => t.name == (i == reference ? 'Scripture reference' : 'Scripture verse')).firstOrNull?.text ?? ''
      else if (remaining.isEmpty) ''
      else remaining.removeAt(remaining.indexWhere((t) => t.name.isNotEmpty && t.name == layer.text.name).clamp(0, remaining.length - 1)).text,
  ];
}

/// The one style a screen gets from a look (decision E1), as the cutover sets it.
Slide oneStyle(LookInfo l, {String font = 'GillSansMT-Bold', double size = 60}) => Slide(
  id: '${l.id}-one-style',
  label: 'One style',
  enabled: true,
  size: [1920, 1080],
  elements: [
    Element(
      text: TextBox(rect: [188, 207, 1544, 810], font: font, size: size, color: [1, 1, 1, 1], allCaps: true, align: pb.Align.ALIGN_CENTER, valign: VAlign.V_ALIGN_MIDDLE),
    ),
  ],
);

/// A theme that moves the text to the lower part of the picture (the Broadcast lower third), as the
/// core's main_screen tells them apart.
bool lowerThird(ScreenLookInfo r) =>
    r.hasTemplate() && r.template.elements.any((e) => e.hasText() && e.text.rect.length == 4 && e.text.rect[1] > 540);

enum LyricPosition {
  top(VAlign.V_ALIGN_TOP),
  middle(VAlign.V_ALIGN_MIDDLE),
  bottom(VAlign.V_ALIGN_BOTTOM);

  const LyricPosition(this.alignment);
  final VAlign alignment;

  String label(S s) => switch (this) {
    top => s.edTop,
    middle => s.edPCentre,
    bottom => s.edBottom,
  };

  Rect rect(TextBox box) {
    final old = rectOf(box.rect);
    final margin = audience.height * 0.05;
    final height = old.height.clamp(0.0, audience.height - 2 * margin).toDouble();
    final y = switch (this) {
      top => margin,
      middle => (audience.height - height) / 2,
      bottom => audience.height - margin - height,
    };
    return Rect.fromLTWH(old.left, y, old.width, height);
  }

  bool matches(TextBox box) {
    if (box.valign != alignment || box.rect.length != 4) return false;
    final position = rect(box);
    return (position.top - box.rect[1]).abs() < 0.5 && (position.height - box.rect[3]).abs() < 0.5;
  }

  void apply(TextBox box) {
    final position = rect(box);
    box.valign = alignment;
    box.rect
      ..clear()
      ..addAll(listOf(position));
  }
}

String? broadcastOutputId(List<OutputScreen> screens) => screens.where((o) => !o.stage && isBroadcastOutput(o.id, o.name)).firstOrNull?.id;

// A Stage draft carries two visual slides. Send the real deck position
// separately so the second preview never changes the total to two.
SpeakerPosition? speakerPosition(List<SlideRef>? order, int index, S s, {required bool deck}) {
  if (!deck || order == null || order.isEmpty) return null;
  final ref = order.elementAtOrNull(index);
  if (ref == null) return null;
  final pos = ref.deckPosition;
  final same = pos?.step == null ? null : order.where((r) => r.enabled && r.deckPosition?.page == pos?.page);
  return SpeakerPosition(
    page: pos?.page ?? index + 1,
    pages: pos == null ? order.length : ref.lastDeckPage ?? deckPageCount(order),
    step: same == null ? 1 : 1 + same.where((r) => r.index < ref.index).length,
    steps: same?.length ?? 1, indonesian: s.localeName == 'id',
  );
}

/// Drafts start at the configured duration. Stage has its own countdown layer,
/// independent of the segment's audience and broadcast output selection.
bool previewsCountdown(RenderOutput request, ScreenInfo screen, ScreenLookInfo? row) {
  if (screen.stage && request.segment.hasStageTimerSeconds()) return true;
  if (!request.segment.hasCountdown() || request.countdownFinished) return false;
  if (screen.stage) {
    final stage = _stageFor(request.preset.stage, screen.id);
    return stage.elements.indexed.any((e) => e.$2.link.hasCountdown() && !stage.layers.hidden.contains(e.$1));
  }
  if (row?.design.hideSegmentCountdown == true) return false;
  final positions = request.segment.countdown.positions;
  return positions.isEmpty ? row?.foreground != false : positions.any((p) => p.screenId == screen.id);
}

/// Resolve the same preset for the card inspector and the segment's output editor.
({LookInfo? assigned, LookInfo? inherited, LookInfo? look, String? name, String? automatic})
cardPreset(SetupController? setup, ContentKind kind, PresentationItem card, String? named, {bool plainByDefault = false}) {
  final looks = setup?.looks.value?.looks;
  final builtIn = switch (kind) {
    ContentKind.CONTENT_KIND_LYRICS => 'Lirik',
    ContentKind.CONTENT_KIND_SCRIPTURE => 'Ayat',
    ContentKind.CONTENT_KIND_FULL_PICTURE => 'Pengumuman',
    _ => 'Khotbah',
  };
  final fallback = setup?.displayRules != null || setup?.automaticDisplay == false ? null
      : looks?.where((l) => l.id == 'mypresenter-preset-$builtIn').firstOrNull?.name;
  final automatic = named ?? setup?.displayFor(kind) ?? fallback;
  final assigned = looks?.where((v) => !v.archived && v.id.isNotEmpty && v.id == card.displayPresetId).firstOrNull;
  final name = assigned?.name ?? automatic;
  final inherited = looks?.where((v) => v.name == name).firstOrNull;
  final plain = card.hasDisplayPresetId() ? card.displayPresetId.isEmpty : plainByDefault;
  var look = ownLayout(card) ? card.displayOverride.look : plain ? inherited?.deepCopy() : inherited;
  // Corresponds to Show::apply_item_preset. Plain text keeps the screen
  // routes and the original slide design, including the broadcast alpha.
  if (plain && !ownLayout(card) && look != null) {
    look..id = 'card-text:${look.id}'..clearName()..clearBackground();
    for (final row in look.screens) { row..clearTemplate()..themed = false..clearBand(); }
  }
  if (look != null && card.displayOverride.hasOwn()) look = cardOver(look, card.displayOverride);
  return (assigned: assigned, inherited: inherited, look: look, name: name, automatic: automatic);
}

/// The card has a whole layout of its own. A card that chose only a background or movement follows its preset.
bool ownLayout(PresentationItem? card) => card != null && card.hasDisplayOverride() && !card.displayOverride.hasOwn();

void _copyMovement(LookInfo from, LookInfo to) {
  for (final name in ['entrance', 'entranceDurationMs', 'revealDirection', 'afterMotion', 'motionAmount', 'aroundOpacity']) {
    final tag = from.getTagNumber(name)!;
    from.hasField(tag) ? to.setField(tag, from.getField(tag)) : to.clearField(tag);
  }
}

/// A card on its preset as it is now. The core shows it with the same rule: `over` in core/src/presets/card.rs.
LookInfo cardOver(LookInfo preset, DisplayPreset card) {
  final look = preset.deepCopy()..id = card.look.id..clearArchived();
  // Every song inherits the movement of the automatic song preset by itself.
  if (look.lyricDefault) {
    look..clearLyricDefault()..directions.clear();
    _copyMovement(LookInfo(), look);
    for (final row in look.screens) {
      if (row.design.hasMotion()) row.design.clearMotion();
    }
  }
  if (card.look.entrance != Entrance.ENTRANCE_NONE) _copyMovement(card.look, look);
  for (final row in card.look.screens) {
    var to = look.screens.where((r) => r.screenId == row.screenId).firstOrNull;
    if (to == null) look.screens.add(to = ScreenLookInfo(screenId: row.screenId, foreground: true, background: true));
    if (card.own.backgrounds.contains(row.screenId)) {
      to.background = row.background;
      if (to.hasDesign()) to.design..clearBackgroundPath()..backgroundColor.clear();
      if (row.design.backgroundPath.isNotEmpty) to.ensureDesign().backgroundPath = row.design.backgroundPath;
      if (row.design.backgroundColor.isNotEmpty) to.ensureDesign().backgroundColor.addAll(row.design.backgroundColor);
    }
    if (row.design.hasMotion()) to.ensureDesign().motion = row.design.motion.deepCopy();
    if (to.hasDesign() && to.design == ScreenDesign()) to.clearDesign();
  }
  // Each choice of the card wins by itself: a background leaves the mood of the preset.
  for (final d in card.look.directions) {
    final to = look.directions.where((p) => p.screenId == d.screenId && p.slideId == d.slideId && p.occurrence == d.occurrence).firstOrNull;
    if (to == null) { look.directions.add(d.deepCopy()); continue; }
    if (d.profile != 0) to.profile = d.profile;
    if (d.scene.isNotEmpty) to.scene = d.scene;
    if (d.phrase.isNotEmpty) to.phrase = d.phrase;
    if (d.hasAccent()) to.accent = d.accent;
    if (d.hasContinuity()) to.continuity = d.continuity;
    if (d.hasMotion()) to.motion = d.motion.deepCopy();
  }
  look.slideMotions..clear()..addAll(card.look.slideMotions.map((m) => m.deepCopy()));
  return look;
}

/// Resolve the slide that is actually selected, including per-screen stage
/// actions. A card assignment takes precedence over slide and automatic cues.
({LookInfo? look, StageLayoutInfo? stage}) slideOutput(
    SetupController setup, Presentation p, PresentationItem card, Slide slide, String screenId) {
  final kind = slideKind(p, slide);
  final named = slide.actions.where((a) => a.hasAudienceLook()).lastOrNull?.audienceLook;
  final resolved = cardPreset(setup, kind, card, named, plainByDefault: p.library.toLowerCase() == 'liturgi');
  if (card.displayOverride.hasStage()) return (look: resolved.look, stage: card.displayOverride.stage);
  final stages = setup.looks.value?.stageLayouts;
  final screens = setup.show.lib.value.screens.where((s) => s.stage);
  final id = (screens.where((s) => s.id == screenId).firstOrNull ?? screens.firstOrNull)?.id;
  final names = [
    resolved.assigned?.name,
    slide.actions.where((a) => a.hasStageLayout() && a.stageLayout.screenId == id).lastOrNull?.stageLayout.name,
    if (id != null) setup.displayFor(kind, screen: id),
    if (setup.displayRules == null && setup.automaticDisplay) resolved.name,
    setup.looks.value?.stageStart.where((s) => s.screenId == id).firstOrNull?.name,
    setup.info.value?.screensInUse.where((s) => s.id == id).firstOrNull?.stageLayout,
    'Lirik',
  ];
  for (final name in names) {
    if (name == null || name.isEmpty) continue;
    final stage = stages?.where((s) => s.name == name).firstOrNull;
    if (stage != null) return (look: resolved.look, stage: stage);
  }
  return (look: resolved.look, stage: null);
}

/// The look's text drawn on one screen for one sample slide, in slide pixels (1920 x 1080): what the
/// core draws there, without the moving background (a stand-in) and props.
List<Widget> screenLayers(LookInfo look, ScreenLookInfo row, Slide? sl,
    {bool keyed = false, Rect? mainTextRect, bool standIn = true}) {
  final out = <Widget>[if (keyed && !row.background) const Positioned.fill(child: Checker())];
  if (row.background && standIn) out.add(const Positioned.fill(child: BackgroundStandIn()));
  if (!row.foreground || sl == null) return out;
  final texts = [for (final e in sl.elements) if (e.hasText() && e.text.text.trim().isNotEmpty) e.text];
  final picture = texts.isEmpty && sl.elements.any((e) => e.hasImage() || e.hasVideo());
  if (picture) return out..addAll(sl.elements.map(positioned));
  final soften = look.textBackdrop == TextBackdrop.TEXT_BACKDROP_SOFTEN;
  if (row.hasTemplate()) {
    if (texts.isEmpty) return out;
    final els = row.template.elements;
    final main = mainText(els);
    if (row.band.kind == BandKind.BAND_KIND_SOFT && main >= 0) {
      out.add(softBand(mainTextRect ?? rectOf(els[main].text.rect), els[main].text.size, audience));
    }
    final contents = _templateWords(els, texts);
    for (final (i, e) in els.indexed) {
      if (row.design.layers.hidden.contains(i)) continue;
      if (e.hasText()) {
        final body = contents[i];
        if (sl.hasLyricLanguages() && e.text.name != _fixedText && body.isNotEmpty) {
          out.add(Positioned.fromRect(rect: rectOf(e.text.rect),
            child: LyricSample(ref: SlideRef(0, sl, Group()), design: row.design, frame: e.text, band: i == main ? row.band : null)));
          continue;
        }
        out.add(positioned(e, text: body, band: i == main ? row.band : null, at: i == main ? mainTextRect : null));
      } else {
        out.add(positioned(e));
      }
    }
    return out;
  }
  for (final e in sl.elements) {
    if (e.hasShape() && soften) continue;
    if (sl.hasLyricLanguages() && e.hasText() && e.text.name != _fixedText) {
      out.add(Positioned.fromRect(rect: rectOf(e.text.rect), child: LyricSample(ref: SlideRef(0, sl, Group()), frame: e.text)));
    } else {
      out.add(positioned(e));
    }
  }
  return out;
}

/// Screens, Looks: one look's layers per screen, its text style where the look restyles slides, its
/// options, and a preview of a real slide that never reaches the screens before Apply.
class LookEditor extends StatefulWidget {
  const LookEditor({super.key, required this.drafts, required this.lookId, required this.locked, required this.onOpenStage,
    this.previewScreen, this.onSelectScreen, this.sourceSlides, this.startSlide = 0, this.background = '',
    this.inspectText = false, this.backgroundSample, this.lyricCard = false,
    this.segment, this.media, this.upcoming, this.title, this.samplePlaylist, this.allowBreaks = false, this.breaksLocked = false});
  final Drafts drafts;
  final String lookId;
  final bool locked;
  final ValueChanged<String> onOpenStage;
  final String? previewScreen;
  final ValueChanged<String>? onSelectScreen;
  final List<SlideRef>? sourceSlides;
  final String? title, samplePlaylist;
  final int startSlide;
  final bool inspectText, lyricCard;
  final BackgroundSample? backgroundSample;
  final String background;
  final SegmentMedia? segment;
  final MediaItem? media;
  final OutputCue? upcoming;
  final bool allowBreaks, breaksLocked;

  @override
  State<LookEditor> createState() => LookEditorState();
}

class LookEditorState extends State<LookEditor> {
  var _output = GlobalKey<_OutputEditorState>();

  // Duplicating the design keeps the example private to this editor.
  PresetExample? exampleFor(String name) => _output.currentState?.exampleFor(name);
  String? _row; // 'wall', a screen id, or 'stage'
  var _tsel = -1;
  var _after = true;
  var _safe = true;
  String? _mask;
  var _pick = 'typical';
  var _sample = 0;
  TextFit? _fit;
  Timer? _fitTimer;
  String _fitFor = '';
  int _groupTab = 0;
  Slide? _lastStyle; // the one style a screen had, back when it is chosen again

  Drafts get d => widget.drafts;
  SetupController get setup => d.setup;

  @override
  void didUpdateWidget(LookEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.previewScreen != widget.previewScreen) _tsel = -1;
    if (oldWidget.lookId != widget.lookId) {
      _output = GlobalKey<_OutputEditorState>();
      _row = null;
      _tsel = -1;
      _pick = 'typical';
      _after = true;
      _sample = 0;
      _fit = null;
      _fitFor = '';
    }
  }

  @override
  void dispose() {
    _fitTimer?.cancel();
    super.dispose();
  }

  /// Flips the preview between on air now and with changes (Backslash).
  void previousVersions() => _output.currentState?._openHistory();
  bool closeComparison() {
    if (_after) return false;
    flipCompare();
    return true;
  }

  void flipCompare() => setState(() => _after = !_after);

  void _selectScreen(String id) {
    final select = widget.onSelectScreen;
    if (select != null) {
      select(id);
    } else {
      setState(() {
        _row = id;
        _tsel = -1;
      });
    }
  }

  List<OutputScreen> get _outputs => setup.info.value?.screensInUse.where((o) => o.name != 'BG Only').toList() ?? const [];

  ScreenLookInfo _rowOf(LookInfo l, String id) =>
      l.screens.where((x) => x.screenId == id).firstOrNull ?? ScreenLookInfo(screenId: id, foreground: true, background: true);

  void _editRow(LookInfo base, String screenId, void Function(ScreenLookInfo) f, {String? merge}) => d.editLook(base, (x) {
    var r = x.screens.where((y) => y.screenId == screenId).firstOrNull;
    if (r == null) {
      // Without a row a screen shows both. Changing one must not switch the other off.
      r = ScreenLookInfo(screenId: screenId, foreground: true, background: true);
      x.screens.add(r);
    }
    f(r);
  }, merge: merge);

  LookUsage? _usage(String name) => setup.usage.value?.looks.where((u) => u.name == name).firstOrNull;

  /// The sample slides the preview steps through: the look's own slides (a presentation that uses it),
  /// and for lyrics the longest line and the most lines in the library.
  List<(String, Slide)> _samples(LookUsage? u) {
    if (d.cardSample case final sample?) return [(sample.label, sample)];
    if (u == null) return const [];
    final doc = u.typical.isEmpty ? null : setup.show.doc(u.typical);
    final slides = [
      for (final r in doc?.order ?? const [])
        if (r.slide.elements.any((e) => (e.hasText() && e.text.text.trim().isNotEmpty) || e.hasImage() || e.hasVideo())) r.slide,
    ];
    Slide styled(String text) {
      final base = slides.where((x) => x.elements.any((e) => e.hasText())).firstOrNull;
      if (base == null) {
        return Slide(elements: [
          Element(shape: Shape(rect: [121.8, 62.6, 1676.4, 425.3], color: [0, 0, 0, 0.85])),
          Element(text: TextBox(rect: [188.1, 197.3, 1543.8, 157], font: 'GillSansMT-Bold', size: 60, allCaps: true, color: [1, 1, 1, 1], text: text)),
        ]);
      }
      final copy = base.deepCopy();
      final i = copy.elements.indexWhere((e) => e.hasText());
      copy.elements[i].text.text = text;
      return copy;
    }

    return switch (_pick) {
      'longest' when u.hasLongest() => [(u.longest.presentation, styled(u.longest.text))],
      'most' when u.hasMostLines() => [(u.mostLines.presentation, styled(u.mostLines.text))],
      _ => [for (final x in slides) (doc!.presentation.name, x)],
    };
  }

  void _askFit(String look, TextBox box) {
    if (d.cardLook != null || box.name == _fixedText) return;
    final key = '$look ${box.writeToJson()}';
    if (key == _fitFor) return;
    _fitFor = key;
    _fitTimer?.cancel();
    _fitTimer = Timer(const Duration(milliseconds: 250), () async {
      try {
        final r = await setup.core.request(Request(fitText: FitText(look: look, box: box)), timeout: const Duration(seconds: 20));
        if (mounted && r.hasTextFit() && _fitFor == key) setState(() => _fit = r.textFit);
      } on Object {
        // the line stays as it was; the next change asks again
      }
    });
  }

  Future<void> _addLayer(LookInfo base, String screenId, String kind, S s) async {
    if (kind.isEmpty) return;
    final rect = <double>[320, 300, 1280, 200];
    final Element layer;
    if (kind == 'image') {
      final source = await pickPicture(s.edChoosePicture);
      if (!mounted || widget.locked || source == null) return;
      try {
        final path = await setup.show.importMedia(source, background: true);
        if (!mounted || widget.locked) return;
        layer = Element(image: pb.Image(rect: [480, 270, 960, 540], path: path, opacity: 1));
      } on CoreError catch (e) {
        if (mounted) setup.show.say(StatusNote(Note.refused, arg: e.message));
        return;
      }
    } else if (kind == 'shape') {
      layer = Element(shape: Shape(rect: rect, color: [0.0, 0.0, 0.0, 0.7]));
    } else {
      layer = Element(text: TextBox(
        name: kind == 'fixed' ? _fixedText : '',
        rect: rect, text: kind == 'fixed' ? s.edNewText : '',
        font: 'Noto Sans', size: 56, color: [1, 1, 1, 1],
      ));
    }
    _editRow(base, screenId, (row) {
      if (!row.hasTemplate()) {
        row.template = (d.cardSample?.deepCopy() ?? oneStyle(base))..actions.clear();
        row.themed = true;
      }
      row.template.elements.add(layer);
      _tsel = row.template.elements.length - 1;
    });
  }

  @override
  Widget build(BuildContext context) => Watch([setup.looks, setup.usage, setup.info, setup.show.air, setup.show.docsVersion, d], (context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final lc = LayoutClass.current(context);
    final base = d.appliedLook(widget.lookId);
    if (base == null) return const SizedBox.shrink();
    final draft = d.look(widget.lookId)!;
    final shown = _after ? draft : base;
    final name = d.lookName(base);
    final u = _usage(base.name);
    final samples = _samples(u);
    if (setup.core.protocolMinor >= 23) {
      return _OutputEditor(
        key: _output, editor: widget, base: base, shown: shown, after: _after, compare: flipCompare,
        samples: samples, usage: u, pick: _pick, onPick: (v) => setState(() => _pick = v),
      );
    }
    final sample = samples.isEmpty ? null : samples[_sample.clamp(0, samples.length - 1)];
    final outs = _outputs;
    final broadcastId = broadcastOutputId(outs);
    bool isBroadcast(OutputScreen o) => !o.stage && (broadcastId == null ? lowerThird(_rowOf(base, o.id)) : o.id == broadcastId);
    final audienceOuts = [for (final o in outs) if (!o.stage && !isBroadcast(o)) o];
    final thirds = [for (final o in outs) if (isBroadcast(o)) o];
    final stages = [for (final o in outs) if (o.stage) o];
    final top = audienceOuts.where((o) => _rowOf(draft, o.id).foreground && !_rowOf(draft, o.id).background).firstOrNull;
    final below = audienceOuts.where((o) => _rowOf(draft, o.id).background && !_rowOf(draft, o.id).foreground).firstOrNull;
    final wall = top != null && below != null;
    final wanted = widget.previewScreen ?? _row;
    final row = wanted != null &&
            ((wanted == 'wall' && wall) || (wanted.startsWith('stage:') && stages.isNotEmpty) || outs.any((o) => o.id == wanted))
        ? wanted
        : (wall ? 'wall' : (audienceOuts.firstOrNull ?? thirds.firstOrNull)?.id);
    final masks = setup.usage.value?.masks ?? const <MaskInfo>[];
    final mask = masks.where((m) => m.name == _mask).firstOrNull ?? (_mask == null ? masks.firstOrNull : null);
    final maskLine = mask == null || mask.half.length != 4 ? null : (name: mask.name, half: Rect.fromLTRB(mask.half[0], mask.half[1], mask.half[2], mask.half[3]));

    final locked = widget.locked;
    bool lyricAtTop(ScreenLookInfo r) => r.hasTemplate() && r.template.elements.any((e) => e.hasText() && LyricPosition.top.matches(e.text));

    Widget picture(String which, LookInfo l, {bool thumb = false}) {
      final layers = which == 'wall'
          ? [...screenLayers(l, _rowOf(l, below!.id), sample?.$2), ...screenLayers(l, _rowOf(l, top!.id), sample?.$2)]
          : screenLayers(l, _rowOf(l, which), sample?.$2, keyed: outs.where((o) => o.id == which).firstOrNull?.alpha ?? false);
      final onMask = which == 'wall' || audienceOuts.any((o) => o.id == which);
      return CanvasFrame(
        size: audience,
        safe: !thumb && _safe,
        safeLabel: !lyricAtTop(_rowOf(l, which == 'wall' ? top!.id : which)),
        mask: thumb || !onMask ? null : maskLine,
        child: ColoredBox(color: const Color(0xFF000000), child: Stack(children: layers)),
      );
    }

    // ------------------------------------------------------------------ rows
    Widget chips(LookInfo l, String id) {
      final r = _rowOf(l, id);
      final o = outs.firstWhere((x) => x.id == id);
      return Wrap(
        spacing: MpSpace.s0,
        runSpacing: MpSpace.s0,
        children: [
          for (final (k, get) in layerFields)
            LayerChip(
              label: layerName(s, k),
              semanticLabel: '${screenLabel(s, o.name)}: ${layerName(s, k)}',
              on: get(r),
              onChanged: locked ? null : (v) => _editRow(base, id, (x) => setLayer(x, k, v)),
            ),
        ],
      );
    }

    Widget textLine(LookInfo l, String id) {
      final r = _rowOf(l, id);
      if (!r.foreground) return Text('—', style: t.caption);
      if (thirds.any((o) => o.id == id)) {
        final i = mainText(r.template.elements);
        final b = i < 0 ? null : r.template.elements[i].text;
        return Text(
          b == null
              ? s.edRestyled
              : '${s.edRestyled}: ${fontLabel(b.font)} ${b.size.round()}${b.allCaps ? ', ${s.edCaps.toLowerCase()}' : ''}${b.hasStroke() && b.stroke.width > 0 ? ', ${s.edOutline.toLowerCase()} ${b.stroke.width.round()}' : ''}',
          style: t.caption,
        );
      }
      return Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: MpSpace.s1,
        runSpacing: MpSpace.s0,
        children: [
          Text(s.edText, style: t.caption),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Segmented<bool>(
              values: [(false, s.edAsDesigned), (true, s.edOneStyle)],
              selected: r.hasTemplate(),
              onSelect: locked
                  ? null
                  : (one) => _editRow(base, id, (x) {
                      if (one) {
                        x.template = _lastStyle ?? oneStyle(base);
                        x.band = Band(kind: BandKind.BAND_KIND_SOLID, color: [0, 0, 0, 0.85]);
                        x.themed = true;
                      } else {
                        if (x.hasTemplate()) _lastStyle = x.template;
                        x.clearTemplate();
                        x.band = Band();
                        x.themed = false;
                      }
                    }),
            ),
          ),
          if (u != null && u.styles > 1) Text(s.edStylesToday(u.own + u.auto, u.styles, u.places), style: t.caption),
        ],
      );
    }

    Widget screenRow(String id, String sub) {
      final o = outs.firstWhere((x) => x.id == id);
      final sel = row == id;
      return _RowBox(
        selected: sel,
        thumb: Pressable(
          onPressed: () => _selectScreen(id),
          semanticLabel: screenLabel(s, o.name),
          selected: sel,
          builder: (context, st) => FocusRing(show: st.focused, child: SizedBox(width: EdLayout.thumb, child: picture(id, draft, thumb: true))),
        ),
        children: [
          Wrap(
            spacing: MpSpace.s1,
            children: [Text(screenLabel(s, o.name), style: t.bodyStrong), Text(sub, style: t.caption)],
          ),
          const SizedBox(height: MpSpace.s0),
          chips(draft, id),
          const SizedBox(height: MpSpace.s0),
          textLine(draft, id),
        ],
      );
    }

    final dest = {for (final o in outs) o.id: outputDestination(s, o)};
    final autoKind = u?.autoKind ?? ContentKind.CONTENT_KIND_UNSPECIFIED;
    final changes = d.lookChanges(base.id, (k, [a = '', b = '']) => draftWord(s, k, a, b));
    final screenGroups = <(int, String, List<Widget>)>[
      if (audienceOuts.isNotEmpty)
        (0, s.edAudience, [
          _GroupHead(
            icon: MpIcons.wall,
            title: s.edAudience,
            sub: wall ? s.edKeyedOver(top.name, below.name) : null,
            selected: row == 'wall',
            onPressed: wall ? () => _selectScreen('wall') : null,
          ),
          for (final o in audienceOuts) screenRow(o.id, dest[o.id]!),
        ]),
      if (thirds.isNotEmpty)
        (1, broadcastId == null ? s.edLowerThird : s.screenBroadcast, [
          _GroupHead(icon: MpIcons.broadcast, title: broadcastId == null ? s.edLowerThird : s.screenBroadcast, sub: s.edLowerThirdSub),
          for (final o in thirds) screenRow(o.id, dest[o.id]!),
        ]),
      if (stages.isNotEmpty)
        (2, s.edStageGroup, [
          _GroupHead(icon: MpIcons.stage, title: s.edStageGroup),
          for (final o in stages) _stageRow(context, o, autoKind, sample?.$2),
        ]),
    ];
    final activeGroup = screenGroups.any((g) => g.$1 == _groupTab) ? _groupTab : (screenGroups.firstOrNull?.$1 ?? 0);
    final rows = <Widget>[
      if (u != null || changes.isNotEmpty) ...[
        _UsageBlock(usage: u, name: name, changes: changes),
        const SizedBox(height: EdLayout.gap),
      ],
      if (screenGroups.length > 1) ...[
        Segmented<int>(
          values: [for (final g in screenGroups) (g.$1, g.$2)],
          selected: activeGroup,
          onSelect: (tab) {
            setState(() => _groupTab = tab);
            if (tab == 0 && audienceOuts.isNotEmpty) {
              _selectScreen(audienceOuts.first.id);
            } else if (tab == 1 && thirds.isNotEmpty) {
              _selectScreen(thirds.first.id);
            } else if (tab == 2 && stages.isNotEmpty) {
              final auto = setup.displayFor(autoKind, screen: stages.first.id);
              final layout = auto == null ? null : d.appliedStages.where((l) => l.name == auto).firstOrNull;
              if (layout != null) _selectScreen('stage:${layout.id}');
            }
          },
        ),
        const SizedBox(height: MpSpace.s2),
      ],
      for (final g in screenGroups)
        if (g.$1 == activeGroup) ...[
          ...g.$3,
          const SizedBox(height: EdLayout.gap),
        ],
      _options(context, base, draft, locked),
    ];

    // ------------------------------------------------------------------ preview
    final editRow = row != null && row != 'wall' && !row.startsWith('stage:') ? _rowOf(draft, row) : null;
    final editing = editRow != null && editRow.foreground && editRow.hasTemplate() && _after;
    final els = editRow != null && editRow.foreground && editRow.hasTemplate() ? editRow.template.elements : const <Element>[];
    final tsel = els.isEmpty ? -1 : (_tsel >= 0 && _tsel < els.length ? _tsel : mainText(els));
    final label = row == 'wall' ? s.edOver(screenLabel(s, top!.name), screenLabel(s, below!.name))
        : screenLabel(s, outs.where((o) => o.id == row).firstOrNull?.name ?? '');
    Widget canvas;
    if (row != null && row.startsWith('stage:')) {
      final layout = d.stage(row.substring(6));
      canvas = layout == null ? const SizedBox.shrink() : StagePicture(layout: layout, screen: stages.first,
          sample: sample?.$2, boothSecond: setup.show.boothSecond);
    } else if (editing) {
      final texts = [for (final e in sample?.$2.elements ?? const <Element>[]) if (e.hasText() && e.text.text.trim().isNotEmpty) e.text];
      final contents = _templateWords(els, texts);
      final o = outs.firstWhere((x) => x.id == row);
      canvas = EditCanvas(
        size: audience,
        label: s.edCanvasLabel(1920, 1080),
        editable: !locked,
        safe: _safe,
        safeLabel: !lyricAtTop(editRow),
        mask: audienceOuts.any((x) => x.id == row) ? maskLine : null,
        selected: tsel,
        under: [
          const Positioned.fill(child: ColoredBox(color: Color(0xFF000000))),
          if (o.alpha && !editRow.background) const Positioned.fill(child: Checker()),
          if (editRow.background) const Positioned.fill(child: BackgroundStandIn()),
          if (editRow.band.kind == BandKind.BAND_KIND_SOFT && mainText(els) >= 0)
            softBand(rectOf(els[mainText(els)].text.rect), els[mainText(els)].text.size, audience),
        ],
        items: [
          for (final (i, e) in els.indexed)
            CanvasItem(
              rect: _layerRect(e),
              label: e.hasText() ? s.edTextBox : e.hasImage() ? s.edPicture : shapeName(s, e.shape.style.form),
              child: e.hasText()
                  ? DrawText(e.text, text: contents[i], band: i == mainText(els) ? editRow.band : null)
                  : e.hasImage() ? DrawPicture(e.image.path, opacity: e.image.hasOpacity() ? e.image.opacity : 1)
                    : ColoredBox(color: modelColor(e.shape.color)),
            ),
        ],
        onSelect: (i) => setState(() => _tsel = i),
        onRect: (i, r, how) => _editRow(base, row!, (x) {
          final e = x.template.elements[i];
          (e.hasText() ? e.text.rect : e.hasImage() ? e.image.rect : e.shape.rect)
            ..clear()
            ..addAll(listOf(r));
        }, merge: how == CanvasChange.drop ? null : 'rect $i'),
      );
    } else {
      canvas = row == null ? const SizedBox.shrink() : picture(row, shown);
    }
    final preview = <Widget>[
      Wrap(
        spacing: MpSpace.s1,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [Text('${s.edPreview} · $label', style: t.bodyStrong),
          if (!serviceOn(setup.show.air.value)) Text(s.edPreviewOnly, style: t.caption)],
      ),
      const SizedBox(height: MpSpace.s1),
      if (editRow?.foreground == true && setup.core.protocolMinor >= 14)
        Align(alignment: Alignment.centerLeft, child: SizedBox(width: 210 * t.textScale, child: ChoiceMenu<String>(
          label: s.presetAddLayer,
          selected: '',
          values: [('', s.presetAddLayer), ('image', s.edPicture), ('dynamic', s.presetSlideText), ('fixed', s.presetFixedText), ('shape', s.shapeRectangle)],
          onSelect: locked ? null : (kind) => _addLayer(base, row!, kind, s),
        ))),
      canvas,
      const SizedBox(height: MpSpace.s1),
      Wrap(
        spacing: MpSpace.s1,
        runSpacing: MpSpace.s1,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 260,
            child: Segmented<bool>(values: [(false, s.edNow), (true, s.edWithChanges)], selected: _after, onSelect: (v) => setState(() => _after = v)),
          ),
          OverlayToggle(icon: MpIcons.safe, label: s.edSafe, on: _safe, onChanged: (v) => setState(() => _safe = v)),
          if (masks.isNotEmpty)
            SizedBox(
              width: 200,
              child: ChoiceMenu<String>(
                label: s.edMask,
                values: [('', s.edOff), for (final m in masks) (m.name, m.name)],
                selected: mask?.name ?? '',
                onSelect: (v) => setState(() => _mask = v),
              ),
            ),
        ],
      ),
      if (row != null && !row.startsWith('stage:')) ...[
        const SizedBox(height: MpSpace.s1),
        if (autoKind == ContentKind.CONTENT_KIND_LYRICS)
          Row(
            children: [
              Text(s.edSample, style: t.caption),
              const SizedBox(width: MpSpace.s1),
              Expanded(
                child: Segmented<String>(
                  values: [('typical', s.edTypical), ('longest', s.edLongest), ('most', s.edMost)],
                  selected: _pick,
                  onSelect: (v) => setState(() {
                    _pick = v;
                    _sample = 0;
                  }),
                ),
              ),
            ],
          ),
        const SizedBox(height: MpSpace.s0),
        Row(
          children: [
            MpButton(icon: MpIcons.left, tooltip: s.sampleBackTip, onPressed: _sample > 0 ? () => setState(() => _sample--) : null),
            const SizedBox(width: MpSpace.s1),
            Expanded(
              child: Text(
                sample == null
                    ? ''
                    : _pick == 'longest' && u!.hasLongest()
                    ? '${sample.$1} · ${s.edChars(u.longest.count)}'
                    : _pick == 'most' && u!.hasMostLines()
                    ? '${sample.$1} · ${s.edLinesN(u.mostLines.count)}'
                    : '${sample.$1} · ${s.edSlideOf(_sample + 1, samples.length)}',
                style: t.caption,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            MpButton(icon: MpIcons.right, tooltip: s.sampleNextTip, onPressed: _sample < samples.length - 1 ? () => setState(() => _sample++) : null),
          ],
        ),
      ],
      if (editRow != null && tsel >= 0) ...[
        const SizedBox(height: EdLayout.gap),
        _stylePanel(context, base, row!, editRow, tsel, name, locked),
      ],
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(right: EdLayout.gap, bottom: EdLayout.gap),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows),
          ),
        ),
        SizedBox(
          width: EdLayout.preview(lc),
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: EdLayout.gap),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: preview),
          ),
        ),
      ],
    );
  });

  Widget _stageRow(BuildContext context, OutputScreen o, ContentKind kind, Slide? sample) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final auto = setup.displayFor(kind, screen: o.id);
    final layout = auto == null ? null : d.appliedStages.where((l) => l.name == auto).firstOrNull;
    final sent = o.output != 'none';
    final key = layout == null ? null : 'stage:${layout.id}';
    return _RowBox(
      selected: key != null && (widget.previewScreen ?? _row) == key,
      thumb: Pressable(
        onPressed: key == null ? null : () => _selectScreen(key),
        semanticLabel: screenLabel(s, o.name),
        builder: (context, st) => FocusRing(
          show: st.focused,
          child: SizedBox(
            width: EdLayout.thumb,
            child: layout == null || !sent
                ? AspectRatio(aspectRatio: 4 / 3, child: ColoredBox(color: t.c.bgRaised))
                : StagePicture(layout: d.stage(layout.id)!, screen: o, thumb: true, sample: sample,
                    boothSecond: setup.show.boothSecond),
          ),
        ),
      ),
      children: [
        Wrap(spacing: MpSpace.s1, children: [Text(screenLabel(s, o.name), style: t.bodyStrong), Text(sent ? '${o.width} × ${o.height}' : s.scrNotSent, style: t.caption)]),
        const SizedBox(height: MpSpace.s0),
        if (!sent)
          Text(s.edKeepsOwn(o.stageLayout), style: t.caption)
        else if (layout == null)
          Text(s.edStageNone, style: t.body)
        else ...[
          Text(s.edStagePair(d.stageName(layout), kindName(s, kind)), style: t.body),
          const SizedBox(height: MpSpace.s0),
          Align(
            alignment: Alignment.centerLeft,
            child: MpButton(tooltip: s.editStageTip, label: s.edEditStage, icon: MpIcons.arrowRight, onPressed: () => widget.onOpenStage(layout.id)),
          ),
        ],
      ],
    );
  }

  Widget _options(BuildContext context, LookInfo base, LookInfo l, bool locked) {
    final s = S.of(context);
    Widget row(String label, Widget child) => Padding(
      padding: const EdgeInsets.only(bottom: MpSpace.s1),
      child: FieldRow(label: label, labelWidth: 240, maxWidth: 860, child: child),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        row(
          s.scrTextBehind,
          Segmented<TextBackdrop>(
            values: [(TextBackdrop.TEXT_BACKDROP_SLIDE, s.scrBackdropSlide), (TextBackdrop.TEXT_BACKDROP_SOFTEN, s.scrBackdropSoften)],
            selected: l.textBackdrop,
            onSelect: locked ? null : (v) => d.editLook(base, (x) => x.textBackdrop = v),
          ),
        ),
        row(
          s.scrEntrance,
          Segmented<Entrance>(
            values: [(Entrance.ENTRANCE_NONE, s.scrEntranceNone), (Entrance.ENTRANCE_FADE, s.scrEntranceFade), (Entrance.ENTRANCE_RISE, s.scrEntranceRise)],
            selected: l.entrance,
            onSelect: locked ? null : (v) => d.editLook(base, (x) => x.entrance = v),
          ),
        ),
        defaultBackgroundField(s, setup, l.background, locked ? null : (v) => d.editLook(base, (x) => x.background = v)),
        Padding(
          padding: const EdgeInsets.only(left: 252),
          child: Text(s.scrLookBackgroundHint, style: MpTheme.of(context).caption),
        ),
      ],
    );
  }

  Widget _stylePanel(BuildContext context, LookInfo base, String screenId, ScreenLookInfo r, int tsel, String look, bool locked) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final els = r.template.elements;
    final e = els[tsel];
    final screen = _outputs.firstWhere((o) => o.id == screenId).name;
    final lyric = base.name == 'Lirik' || _usage(base.name)?.autoKind == ContentKind.CONTENT_KIND_LYRICS;
    final fonts = setup.usage.value?.fonts ?? const <FontInfo>[];
    void edit(void Function(Element) f, {String? merge}) => _editRow(base, screenId, (x) => f(x.template.elements[tsel]), merge: merge);
    final texts = [for (final (i, x) in els.indexed) if (x.hasText()) i];
    String nameOf(int i) => els[i].hasImage()
        ? s.edPicture
        : els[i].hasShape() ? shapeName(s, els[i].shape.style.form)
        : els[i].text.name == _fixedText ? s.presetFixedText
        : texts.length < 2
        ? s.edElText
        : (els[i].text.align == pb.Align.ALIGN_RIGHT ? s.edElRef : s.edElVerse);
    final fields = <Widget>[];
    if (e.hasText()) {
      final b = e.text;
      final font = fonts.where((f) => f.name == b.font).firstOrNull;
      if (!locked) _askFit(look, b);
      final fit = _fit;
      fields.addAll([
        if (setup.core.protocolMinor >= 14) ...[
          PanelRow(label: s.presetTextSource, child: ChoiceMenu<String>(
            label: s.presetTextSource,
            values: [('', s.presetSlideText), ('Scripture verse', s.presetVerse), ('Scripture reference', s.presetReference), (_fixedText, s.presetFixedText)],
            selected: {'Scripture verse', 'Scripture reference', _fixedText}.contains(b.name) ? b.name : '',
            onSelect: locked ? null : (name) => edit((x) { x.text.name = name; if (name == _fixedText && x.text.text.isEmpty) x.text.text = s.edNewText; }),
          )),
          if (b.name == _fixedText) PanelRow(label: s.presetFixedText, child: locked ? Text(b.text, style: t.body) : CommitField(
            value: b.text, name: s.presetFixedText, onCommit: (v) { if (!locked) edit((x) => x.text.text = v); },
          )),
        ],
        PanelRow(
          label: s.edFont,
          child: FontPicker(
            core: setup.core, fonts: fonts, selected: b.font, sample: b.text, bold: b.bold, italic: b.italic, caps: b.allCaps,
            onSelect: locked ? null : (v) => edit((x) => x.text.font = v),
          ),
        ),
        if (font != null && !font.installed) WarnLine(s.edNotInstalled),
        PanelRow(
          label: s.edSize,
          child: Row(
            children: [
              NumberField(value: b.size, name: s.edSize, unit: 'px', min: 12, max: 300, onCommit: locked ? null : (v) => edit((x) => x.text.size = v)),
              const SizedBox(width: MpSpace.s3),
              Expanded(child: MpSwitch(value: b.allCaps, label: s.edCaps, onChanged: locked ? null : (v) => edit((x) => x.text.allCaps = v))),
            ],
          ),
        ),
        OutputColourWell(header: (well) => PanelRow(label: s.edColour, child: well), color: b.color, onChanged: locked ? null : (c) => edit((x) => x.text.color..clear()..addAll(c))),
        PanelRow(
          label: s.edOutline,
          child: NumberField(
            value: b.hasStroke() ? b.stroke.width : 0,
            name: s.edOutline,
            unit: 'px',
            min: 0,
            max: 12,
            onCommit: locked
                ? null
                : (v) => edit((x) {
                    if (v <= 0) {
                      x.text.clearStroke();
                    } else {
                      x.text.stroke = Stroke(width: v, color: x.text.hasStroke() && x.text.stroke.color.isNotEmpty ? x.text.stroke.color : [0, 0, 0, 1]);
                    }
                  }),
          ),
        ),
        if (tsel == mainText(els))
          PanelRow(
            label: s.edBand,
            child: Row(
              children: [
                Expanded(
                  child: Segmented<BandKind>(
                    values: [(BandKind.BAND_KIND_NONE, s.edBandNone), (BandKind.BAND_KIND_SOFT, s.edBandSoft), (BandKind.BAND_KIND_SOLID, s.edBandSolid),
                      if (setup.core.protocolMinor >= 77) ...[(BandKind.BAND_KIND_RIBBON, s.textBackgroundLines), (BandKind.BAND_KIND_GLASS, s.textBackgroundGlass)]],
                    selected: r.band.kind,
                    onSelect: locked
                        ? null
                        : (v) => _editRow(base, screenId, (x) => x.band = v == BandKind.BAND_KIND_SOLID
                            ? Band(kind: v, color: r.band.color.length == 4 ? r.band.color : [0, 0, 0, 0.8])
                            : defaultBand(v, els[tsel].text.size)),
                  ),
                ),
                if (r.band.kind == BandKind.BAND_KIND_SOLID || r.band.kind == BandKind.BAND_KIND_RIBBON || r.band.kind == BandKind.BAND_KIND_GLASS) ...[
                  const SizedBox(width: MpSpace.s1),
                  NumberField(
                    value: bandColour(r.band)[3] * 100,
                    name: s.edOpacity,
                    unit: '%',
                    min: 10,
                    max: 100,
                    onCommit: locked
                        ? null
                        : (v) => _editRow(base, screenId, (x) => x.band.color..replaceRange(0, x.band.color.length, [...bandColour(x.band).take(3), v / 100])),
                  ),
                ],
              ],
            ),
          ),
        PanelRow(
          label: s.edPosition,
          child: RectFields(rect: rectOf(b.rect), onChanged: locked ? null : (rc) => edit((x) => x.text.rect..clear()..addAll(listOf(rc)))),
        ),
        Padding(
          padding: const EdgeInsets.only(left: EdLayout.label),
          child: Wrap(
            spacing: MpSpace.s1,
            children: [
              for (final p in LyricPosition.values)
                MpButton(
                  tooltip: s.lyricPositionTip(lyric ? p.label(s) : (p == LyricPosition.bottom ? s.edPLower : p.label(s))),
                  label: lyric ? p.label(s) : (p == LyricPosition.bottom ? s.edPLower : p.label(s)),
                  onPressed: locked
                      ? null
                      : () => edit((x) {
                          if (lyric) {
                            p.apply(x.text);
                            return;
                          }
                          final rc = rectOf(x.text.rect);
                          final y = switch (p) {
                            LyricPosition.bottom => 833.0,
                            LyricPosition.middle => (1080 - rc.height) / 2,
                            LyricPosition.top => 54.0,
                          };
                          x.text.rect
                            ..clear()
                            ..addAll([rc.left, y, rc.width, rc.height]);
                        }),
                ),
            ],
          ),
        ),
        if (fit != null) ...[
          const SizedBox(height: MpSpace.s1),
          if (fit.cut > 0)
            WarnLine('${s.edCut(fit.cut, fit.slides, look)}${fit.wrap > 0 ? ' ${s.edWraps(fit.wrap)}' : ''}')
          else if (fit.wrap > 0)
            WarnLine(s.edWraps(fit.wrap))
          else
            Row(children: [MpIcon(MpIcons.check, color: t.c.text2), const SizedBox(width: MpSpace.s1), Text(s.edAllFit(look), style: t.body)]),
          Text('${s.edLinesFit(fit.lines)} · ${s.edFitNote}', style: t.caption),
        ],
      ]);
    } else if (e.hasImage()) {
      final name = e.image.path.isEmpty ? '—' : e.image.path.split(RegExp(r'[\\/]')).last;
      fields.addAll([
        PanelRow(label: s.edFile, child: MpTooltip(message: name, onlyWhenClipped: true,
          child: Text(name, style: t.body, maxLines: 1, overflow: TextOverflow.ellipsis))),
        if (!locked) Padding(
          padding: const EdgeInsets.only(left: EdLayout.label, bottom: MpSpace.s1),
          child: Wrap(spacing: MpSpace.s1, runSpacing: MpSpace.s1, children: [
            SizedBox(width: 260, child: CommitField(value: e.image.path, name: s.edChoosePicture,
              onCommit: (v) => edit((x) => x.image.path = v.trim()))),
            MpButton(
              tooltip: s.replaceTip,
              label: s.edReplace,
              onPressed: () async {
                final picked = await pickPicture(s.edReplace);
                if (mounted && !widget.locked && picked != null) edit((x) => x.image.path = picked);
              },
            ),
            MpButton(tooltip: s.removePictureTip, label: s.edRemove, destructive: true,
              onPressed: e.image.path.isEmpty ? null : () => edit((x) => x.image.path = '')),
          ]),
        ),
        PanelRow(
          label: s.edPosition,
          child: RectFields(rect: rectOf(e.image.rect), onChanged: locked ? null : (rc) => edit((x) => x.image.rect..clear()..addAll(listOf(rc)))),
        ),
        PanelRow(label: s.presetOpacity, child: NumberField(value: (e.image.hasOpacity() ? e.image.opacity : 1) * 100,
          name: s.presetOpacity, unit: '%', min: 0, max: 100, onCommit: locked ? null : (v) => edit((x) => x.image.opacity = v / 100))),
      ]);
    } else if (e.hasShape()) {
      final c = e.shape.color;
      fields.addAll([
        OutputColourWell(header: (well) => PanelRow(label: s.edColour, child: well), color: c, onChanged: locked ? null : (color) => edit((x) => x.shape.color..clear()..addAll(color))),
        PanelRow(label: s.presetOpacity, child: NumberField(value: (c.length > 3 ? c[3] : 1) * 100,
          name: s.presetOpacity, unit: '%', min: 0, max: 100, onCommit: locked ? null : (v) => edit((x) {
            final rgb = x.shape.color.length >= 3 ? x.shape.color.take(3).toList() : [0.0, 0.0, 0.0];
            x.shape.color..clear()..addAll([...rgb, v / 100]);
          }))),
        PanelRow(label: s.edPosition, child: RectFields(rect: _layerRect(e),
          onChanged: locked ? null : (rc) => edit((x) => x.shape.rect..clear()..addAll(listOf(rc))))),
      ]);
    }
    void move(int direction) {
      final to = tsel + direction;
      _editRow(base, screenId, (x) {
        final layer = x.template.elements.removeAt(tsel);
        x.template.elements.insert(to, layer);
      });
      setState(() => _tsel = to);
    }
    return Semantics(
      container: true,
      label: s.edStyleOn(screen),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionLabel(s.edStyleOn(screen)),
          if (els.length > 1) ...[
            if (setup.core.protocolMinor >= 14)
              Row(children: [
                Expanded(child: ChoiceMenu<int>(label: s.presetLayers,
                  values: [for (var i = 0; i < els.length; i++) (i, '${i + 1} · ${nameOf(i)}')],
                  selected: tsel, onSelect: (i) => setState(() => _tsel = i))),
                MpButton(icon: MpIcons.backward, tooltip: s.layerBackTip, onPressed: locked || tsel == 0 ? null : () => move(-1)),
                MpButton(icon: MpIcons.forward, tooltip: s.layerForwardTip, onPressed: locked || tsel + 1 >= els.length ? null : () => move(1)),
                MpButton(icon: MpIcons.trash, tooltip: s.removeLayerTip, onPressed: locked ? null : () {
                  _editRow(base, screenId, (x) => x.template.elements.removeAt(tsel));
                  setState(() => _tsel = (tsel - 1).clamp(0, els.length - 1));
                }),
              ])
            else Segmented<int>(values: [for (var i = 0; i < els.length; i++) (i, nameOf(i))], selected: tsel, onSelect: (i) => setState(() => _tsel = i)),
            const SizedBox(height: MpSpace.s1),
          ],
          ...fields,
        ],
      ),
    );
  }
}

String layerName(S s, String k) => switch (k) {
  'slides' => s.scrSlides,
  'background' => s.scrBackground,
  'props' => s.props,
  'messages' => s.scrMessages,
  'announcements' => s.scrAnnouncements,
  _ => s.scrLiveVideo,
};

String kindName(S s, ContentKind k) => switch (k) {
  ContentKind.CONTENT_KIND_LYRICS => s.kindLyrics,
  ContentKind.CONTENT_KIND_SCRIPTURE => s.kindScripture,
  ContentKind.CONTENT_KIND_FULL_PICTURE => s.kindFullPicture,
  ContentKind.CONTENT_KIND_PRESENTATION => s.kindPresentation,
  _ => '',
};

/// Where an output goes, in the editors' rows: NDI "VMix" · keyed, Monitor 3, Not sent.
String outputDestination(S s, OutputScreen o) {
  if (o.output.startsWith('ndi:')) return 'NDI “${o.output.substring(4)}”${o.alpha ? ' · ${s.edKeyed}' : ''}';
  if (o.output.startsWith('sdi:')) return 'SDI · ${o.width} × ${o.height}';
  if (o.output.startsWith('display:')) return '${o.width} × ${o.height}';
  return s.scrNotSent;
}

class _UsageBlock extends StatelessWidget {
  const _UsageBlock({required this.usage, required this.name, required this.changes});
  final LookUsage? usage;
  final String name;
  final List<String> changes;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final u = usage;
    final kind = u == null ? '' : kindName(s, u.autoKind);
    return Container(
      padding: const EdgeInsets.all(EdLayout.pad),
      decoration: BoxDecoration(
        color: t.c.bgRaised,
        border: Border.all(color: t.c.stroke),
        borderRadius: BorderRadius.circular(MpRadius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (u != null) ...[
            Row(
              children: [
                MpIcon(MpIcons.layers, color: t.c.text2),
                const SizedBox(width: MpSpace.s1),
                Expanded(child: Text(u.own + u.auto == 0 ? s.edArchivedNote :
                    s.edUsedBy(u.own + u.auto, u.presentations), style: t.bodyStrong)),
              ],
            ),
            if (u.auto > 0 && kind.isNotEmpty) ...[
              const SizedBox(height: MpSpace.s0),
              if (u.own > 0) Text(s.edOwn(u.own, name), style: t.body.copyWith(color: t.c.text2)),
              Text(s.edAuto(u.auto, kind), style: t.body.copyWith(color: t.c.text2)),
            ],
          ],
          if (changes.isNotEmpty) ...[
            if (u != null) const SizedBox(height: MpSpace.s1),
            ChangeList(changes),
          ],
        ],
      ),
    );
  }
}

/// The waiting changes, in words.
class ChangeList extends StatelessWidget {
  const ChangeList(this.changes, {super.key});
  final List<String> changes;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(MpSpace.s2),
      decoration: BoxDecoration(border: Border.all(color: t.c.strokeSubtle), borderRadius: BorderRadius.circular(MpRadius.control)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [MpIcon(MpIcons.dot, size: 10, color: t.c.text2), const SizedBox(width: MpSpace.s1), Text(S.of(context).edWaits, style: t.label)]),
          const SizedBox(height: MpSpace.s0),
          for (final c in changes) Text('• $c', style: t.caption.copyWith(color: t.c.text1)),
        ],
      ),
    );
  }
}

class _GroupHead extends StatelessWidget {
  const _GroupHead({required this.icon, required this.title, this.sub, this.selected = false, this.onPressed});
  final MpIcons icon;
  final String title;
  final String? sub;
  final bool selected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return Pressable(
      onPressed: onPressed,
      selected: onPressed == null ? null : selected,
      semanticLabel: onPressed == null ? null : title,
      cursor: onPressed == null ? MouseCursor.defer : SystemMouseCursors.click,
      builder: (context, st) => FocusRing(
        show: st.focused,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1, vertical: MpSpace.s1),
          decoration: BoxDecoration(
            color: selected ? t.c.bgControl : null,
            borderRadius: BorderRadius.circular(MpRadius.control),
          ),
          child: Row(
            children: [
              MpIcon(icon, color: t.c.text2),
              const SizedBox(width: MpSpace.s1),
              Text(title, style: t.bodyStrong),
              if (sub != null) ...[const SizedBox(width: MpSpace.s1), Flexible(child: Text(sub!, style: t.caption, maxLines: 1, overflow: TextOverflow.ellipsis))],
            ],
          ),
        ),
      ),
    );
  }
}

class _RowBox extends StatelessWidget {
  const _RowBox({required this.selected, required this.thumb, required this.children});
  final bool selected;
  final Widget thumb;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: MpSpace.s1),
      padding: const EdgeInsets.all(MpSpace.s1),
      decoration: BoxDecoration(
        color: selected ? t.c.bgControl : null,
        borderRadius: BorderRadius.circular(MpRadius.card),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          thumb,
          const SizedBox(width: MpSpace.s2),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children)),
        ],
      ),
    );
  }
}
String presetLabel(S s, String name) => switch (name) {
  'Lirik' => s.librarySongs,
  'Ayat' => s.libraryReadings,
  'Pengumuman' => s.libraryMediaStandalone,
  'Khotbah' => s.libraryDecks,
  'Tanpa Siaran' || 'Not Show Broadcast' => s.hideBroadcastContent,
  _ => name,
};
