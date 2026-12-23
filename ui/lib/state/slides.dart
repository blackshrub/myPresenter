import 'dart:ui' show Color;

import '../api/pb/api.pb.dart';
import '../l10n/strings.dart';

String deckFormat(DeckImport? source) => switch (source?.pictures) {
  DeckPictures.DECK_PICTURES_PDF => 'PDF',
  DeckPictures.DECK_PICTURES_CANVA => 'Canva',
  DeckPictures.DECK_PICTURES_POWERPOINT || DeckPictures.DECK_PICTURES_RENDERER => 'PowerPoint',
  _ => '',
};

bool isPowerPointPage(Slide slide) =>
    (slide.id.startsWith('deck-') || slide.id.startsWith('plan-deck-')) &&
    slide.elements.isNotEmpty && slide.elements.first.hasImage() &&
    slide.elements.first.image.name == 'PowerPoint';

bool isPowerPointStep(Slide slide) => isPowerPointPage(slide) && slide.label.contains('.');

/// An animated page has several selectable cues, including its initial state.
int deckPageCount(List<SlideRef> order) {
  if (order.isEmpty || order.first.sourcePages != null || order.first.deckPosition == null) return order.length;
  return order.map((ref) => ref.pageNumber).toSet().length;
}

final _inWordHyphen = RegExp(r'(?<=[\p{L}\p{N}])-(?=[\p{L}\p{N}])', unicode: true);

/// The kind of a slide, as the core decides its automatic look (engine::kind).
ContentKind slideKind(Presentation p, Slide s) {
  final text = s.elements.any((e) => e.hasText() && e.text.text.trim().isNotEmpty);
  final picture = s.elements.any((e) => e.hasImage() || e.hasVideo()) || s.actions.any((a) => a.hasMedia() && !a.media.foreground);
  if (text && (p.library.toLowerCase() == 'ayat' || p.hasBibleReference())) return ContentKind.CONTENT_KIND_SCRIPTURE;
  if (text) return ContentKind.CONTENT_KIND_LYRICS;
  if (picture && (p.library.toLowerCase() == 'ppt' || s.hasSourceText())) return ContentKind.CONTENT_KIND_PRESENTATION;
  if (picture) return ContentKind.CONTENT_KIND_FULL_PICTURE;
  return ContentKind.CONTENT_KIND_UNSPECIFIED;
}

/// One slide in playing order, with its group.
class SlideRef {
  const SlideRef(this.index, this.slide, this.group, {this.reading, this.occurrence = 1, this.sourceIndex, this.sourcePages});
  final int occurrence;
  // A page range restarts the cue index at zero. Keep the source position
  // so step 1 still sees its following build in the original slide list.
  final int? sourceIndex;
  // Absolute page count for a PDF or picture sequence played in excerpts.
  final int? sourcePages;

  ({int page, int? step})? get deckPosition {
    if (sourcePages != null && sourceIndex != null) return (page: sourceIndex! + 1, step: null);
    if (!isPowerPointPage(slide) && !slide.id.startsWith('canva-')) return null;
    final label = slide.label.split('.');
    final page = int.tryParse(label.first);
    if (page == null || page < 1 || label.length > 2) return null;
    final click = label.length == 2 ? int.tryParse(label.last) : null;
    if (label.length == 2 && (click == null || click < 1)) return null;
    final hasBuild = click != null || group.slides.elementAtOrNull((sourceIndex ?? index) + 1)?.label == '$page.1';
    return (page: page, step: hasBuild ? (click ?? 0) + 1 : null);
  }

  int get pageNumber => deckPosition?.page ?? (sourceIndex ?? index) + 1;

  /// Use the same physical page count as the presenter remote, even if
  /// the current card contains only part of the deck.
  int? get lastDeckPage => sourcePages ?? int.tryParse(group.slides.lastOrNull?.label.split('.').first ?? '');

  /// Navigation only. A repeat must never rename the group on the outputs.
  String get partName => occurrence == 1 || group.name.isEmpty ? group.name : '${group.name} · $occurrence';

  /// Imported pages have a synthetic "Slides" group. The page itself has
  /// a title or searchable words, which are useful in the page picker.
  String get sectionLabel => group.name == 'Slides' && (slide.hasSourceText() || pageImage != null) ? '' : partName;
  /// Broadcast parts are ordinary playable cues. The audience page is built
  /// once from the same group and shared by all its parts.
  final ({String screen, int page, int part, Slide whole})? reading;

  SlideRef forScreen(ScreenInfo screen) {
    final r = reading;
    if (r == null || screen.stage || r.screen == screen.id) return this;
    return SlideRef(index, r.whole, group, reading: r, occurrence: occurrence);
  }

  SlideRef atIndex(int index, {int? sourcePages}) => SlideRef(index, slide, group,
      reading: reading, occurrence: occurrence, sourceIndex: sourceIndex ?? this.index, sourcePages: sourcePages);
  final int index;
  final Slide slide;
  final Group group;

  bool get enabled => slide.enabled;

  Iterable<String> _words() sync* {
    for (final e in slide.elements.where((e) => e.hasText())) {
      final text = e.text.text.trim();
      if (!slide.hasLyricLanguages() || e.text.name == '@fixed-text' || text.isEmpty) {
        yield text;
        continue;
      }
      final pair = slide.lyricLanguages;
      final columns = [(pair.source, text.split('\n')), for (final tr in pair.translations) (tr.language, tr.text.split('\n'))];
      final i = columns.indexWhere((c) => c.$1 == pair.primary);
      if (i > 0) {
        final old = columns.first;
        columns[0] = columns[i];
        columns[i] = old;
      }
      for (var line = 0; line < columns.first.$2.length; line++) {
        for (final (role, column) in columns.indexed) {
          final words = column.$2.elementAtOrNull(line)?.trim() ?? '';
          if (words.isEmpty) continue;
          final wrapped = words.startsWith('(') && words.endsWith(')') || words.startsWith('（') && words.endsWith('）');
          yield role == 0 || wrapped ? words : '($words)';
        }
      }
    }
  }

  /// The slide's words as the tiles show them: every text box, top to bottom, then the text kept with
  /// a picture slide (an imported deck). A word joiner after a hyphen inside a word keeps "kasih-Mu"
  /// on one line, as on the outputs (renderer text.rs).
  String get text => [
    ..._words(),
    ...slide.sourceText.paragraphs.map((p) => p.trim()),
  ].where((t) => t.isNotEmpty).join('\n').replaceAll(_inWordHyphen, '-\u2060');

  /// The group colour, or null when the group has none.
  Color? get color => group.color.length == 4
      ? Color.from(alpha: group.color[3], red: group.color[0], green: group.color[1], blue: group.color[2])
      : null;

  // Imported PowerPoint and PDF pages keep searchable text beside a
  // full-slide image. The operator identifies the actual page by its artwork.
  String? get pageImage {
    final page = slide;
    final motion = page.id.startsWith('canva-') && page.elements.length == 2 && page.elements.last.hasVideo();
    if (page.elements.length != 1 && !motion) return null;
    final element = page.elements.first;
    if (!element.hasImage() || element.image.path.isEmpty || element.image.opacity <= 0) return null;
    final rect = element.image.rect;
    if (page.size.length != 2 || rect.length != 4 || rect[0] != 0 || rect[1] != 0 ||
        rect[2] != page.size.first || rect[3] != page.size.last) {
      return null;
    }
    return element.image.path;
  }

  /// Picture slides (PPT decks): an image and no text.
  bool get picture => text.isEmpty && slide.elements.any((e) => e.hasImage());
}

// The lyric editor generates Master, Master 2, etc. Imports can use the ID
// itself. Neither identifies a version that the operator named.
final _generatedOrder = RegExp(r'^Master(?: \d+)?$', caseSensitive: false);

String? arrangementTitle(Arrangement? a) {
  final name = a?.name.trim() ?? '';
  return name.isEmpty || name == a?.id || _generatedOrder.hasMatch(name) ? null : name;
}

String sectionTitle(S s, Presentation p, Group g) =>
    g.name.trim().isEmpty ? s.orderUntitled(p.groups.indexOf(g) + 1) : g.name.trim();

String songOrderSummary(S s, Presentation p, PresentationItem item) {
  final parts = groupsInOrder(p, item.hasArrangement() ? item.arrangement : null, item.groupOrder);
  return parts.map((g) => sectionTitle(s, p, g)).join(' → ');
}

/// The presentation's slides in the order the core plays them (core::show::playing_order): the
/// playlist item's [arrangement], else the selected one, else every group once. An arrangement that
/// no longer exists falls back the same way, as in ProPresenter.
List<Group> groupsInOrder(Presentation p, [String? arrangement, List<String> groupOrder = const []]) {
  final byId = {for (final g in p.groups) g.id: g};
  final chosen =
      p.arrangements.where((a) => a.id == arrangement).firstOrNull ??
      (p.hasSelectedArrangement() ? p.arrangements.where((a) => a.id == p.selectedArrangement).firstOrNull : null);
  final custom = groupOrder.map((id) => byId[id]).nonNulls.toList();
  return custom.isNotEmpty ? custom : chosen == null ? p.groups : chosen.groups.map((id) => byId[id]).nonNulls.toList();
}

List<SlideRef> slidesInOrder(Presentation p, [String? arrangement, List<String> groupOrder = const []]) {
  final groups = groupsInOrder(p, arrangement, groupOrder);
  var i = 0;
  final cues = <SlideRef>[];
  if (p.liturgyScreenId.isEmpty || p.library != 'Liturgi') {
    final seen = Map<Group, int>.identity();
    for (final g in groups) {
      final pass = seen.update(g, (n) => n + 1, ifAbsent: () => 1);
      for (final s in g.slides) {
        cues.add(SlideRef(i++, s, g, occurrence: pass));
      }
    }
    return cues;
  }
  for (final (index, g) in groups.indexed) {
    if (g.slides.isEmpty) continue;
    // Keep in step with Presentation::liturgy_pages. Neither a screen preview
    // nor a seek may borrow the first line of the following group.
    final whole = g.slides.first.deepCopy()..id = 'liturgy:${p.id}:${g.id}';
    if (whole.elements.length == 1 && whole.elements.first.hasText()) {
      final box = whole.elements.first.text;
      box..text = g.slides.map((s) => s.elements.firstOrNull?.text.text ?? '').join('\n')
        ..size = 64..clearShadow();
      box.rect..clear()..addAll([140, 110, 1640, 860]);
    }
    for (final (part, slide) in g.slides.indexed) {
      cues.add(SlideRef(i++, slide, g, reading: (screen: p.liturgyScreenId, page: index + 1, part: part + 1, whole: whole)));
    }
  }
  return cues;
}

/// The operator's setting (Settings, General): off, no group has a letter, key caps included.
var jumpLettersOn = true;

/// ProPresenter-style group jump letters (docs/ui/ia.md, keyboard map). Group names in the church's
/// library are "Verse 1", "Chorus", "Bridge", "PreChorus", "Ending", "Refrain", "Tag", "Outro".
String? jumpLetter(String groupName) {
  if (!jumpLettersOn) return null;
  final n = groupName.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
  for (final (prefix, letter) in const [
    ('prechorus', 'P'),
    ('chorus', 'C'),
    ('reff', 'C'),
    ('verse', 'V'),
    ('bridge', 'B'),
    ('ending', 'E'),
    ('tag', 'T'),
    ('outro', 'O'),
    ('refrain', 'R'),
  ]) {
    if (n.startsWith(prefix)) return letter;
  }
  return null;
}

typedef SongPart = ({SlideRef first, int? slide, bool active, String? key});

/// The section buttons and letter keys share a destination. Each letter
/// belongs to the next playable occurrence, wrapping after the last one.
List<SongPart> songParts(List<SlideRef> order, int? current, {int? jumpFrom}) {
  final after = jumpFrom ?? current;
  final starts = [
    for (final (i, ref) in order.indexed)
      if (i == 0 || identical(ref.slide, ref.group.slides.first)) i,
  ];
  final keys = <String, int>{};
  final parts = <SongPart>[];
  for (final (i, start) in starts.indexed) {
    final end = starts.elementAtOrNull(i + 1) ?? order.length;
    final first = order[start];
    final target = order.getRange(start, end).where((ref) => ref.enabled).firstOrNull;
    final letter = target == null ? null : jumpLetter(first.group.name);
    if (letter != null) {
      final previous = keys[letter];
      if (previous == null || after != null && starts[previous] <= after && start > after) {
        keys[letter] = i;
      }
    }
    parts.add((first: first, slide: target?.index, active: current != null && current >= start && current < end, key: null));
  }
  for (final entry in keys.entries) {
    final part = parts[entry.value];
    parts[entry.value] = (first: part.first, slide: part.slide, active: part.active, key: entry.key);
  }
  return parts;
}

int? groupJump(List<SlideRef> order, int? current, String letter) =>
    songParts(order, current).where((part) => part.key == letter).firstOrNull?.slide;
