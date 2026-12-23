import 'dart:math';

import '../api/id.dart';
import '../api/pb/api.pb.dart';

export '../api/id.dart' show newId;

/// The lyric text format of the Edit workspace (docs/ui/ia.md, Edit): `[Verse 1]` on its own line starts
/// a group, a blank line starts a new slide. Slides without text (the blank slide that sets the look)
/// are kept and not shown, and so are groups that have only such slides.

final _header = RegExp(r'^\s*\[(.*)\]\s*$');

/// Only these libraries keep song order, section markers and lyric review.
bool isSongLibrary(String? library) => library == 'Song' || library == 'SING';

/// The core keeps template captions separate from the song's source column.
bool lyricBox(Element e) => e.hasText() && e.text.name != '@fixed-text' && e.text.text.trim().isNotEmpty;

int textBox(Slide s) => s.elements.indexWhere(lyricBox);

/// A box's text as the editor shows it: no blank lines inside (they would start a new slide), no
/// trailing space.
String shown(String text) => text.split('\n').where((l) => l.trim().isNotEmpty).join('\n').trimRight();

/// The lyric text of [p], groups in the order they are defined.
String lyricsOf(Presentation p) {
  final out = StringBuffer();
  for (final g in p.groups) {
    final texts = [
      for (final s in g.slides)
        if (textBox(s) >= 0) shown(s.elements[textBox(s)].text.text),
    ];
    if (texts.isEmpty) continue;
    if (out.isNotEmpty) out.write('\n\n');
    out.write('[${g.name}]\n${texts.join('\n\n')}');
  }
  return out.toString();
}

/// One slide's words in the field: [start] to [end] in the text.
class Part {
  Part(this.text, this.start, this.end);
  final String text;
  final int start, end;
}

/// A group in the field: its name (null for words before the first `[Name]` line) and slides.
class Section {
  Section(this.name, this.at);
  final String? name;

  /// Where its `[Name]` line starts (0 for words before any).
  final int at;
  final slides = <Part>[];
}

List<Section> parseLyrics(String text) {
  final out = <Section>[];
  var start = -1, end = 0, at = 0;
  void flush() {
    if (start < 0) return;
    if (out.isEmpty) out.add(Section(null, 0));
    out.last.slides.add(Part(text.substring(start, end), start, end));
    start = -1;
  }

  for (final line in text.split('\n')) {
    final m = _header.firstMatch(line);
    if (m != null) {
      flush();
      out.add(Section(m[1]!.trim(), at));
    } else if (line.trim().isEmpty) {
      flush();
    } else {
      if (start < 0) start = at;
      end = at + line.length;
    }
    at += line.length + 1;
  }
  flush();
  return out;
}

/// The groups the field shows, in order: the groups of [p] with at least one slide with text.
List<Group> shownGroups(Presentation p) => [
  for (final g in p.groups)
    if (g.slides.any((s) => textBox(s) >= 0)) g,
];

/// True when [sections] has the groups and slide counts of [p]: then each slide maps to its own text
/// box and typing needs no structural edit.
bool sameShape(Presentation p, List<Section> sections) {
  final gs = shownGroups(p);
  if (gs.length != sections.length) return false;
  for (var i = 0; i < gs.length; i++) {
    final texts = gs[i].slides.where((s) => textBox(s) >= 0).length;
    if (sections[i].name != gs[i].name && sections[i].name != null) return false;
    if (sections[i].slides.length != texts) return false;
  }
  return true;
}

/// The slides with text of [g], in order.
List<Slide> textSlides(Group g) => [
  for (final s in g.slides)
    if (textBox(s) >= 0) s,
];

/// A new slide like [template] (its text box style, its look and stage layout actions) with [text].
/// Other actions (a background video, a clear) are not copied: they belong to that one slide.
Slide _like(Slide template, String text) {
  final s = template.deepCopy()
    ..id = newId()
    ..label = ''
    ..notes = '';
  final i = textBox(s) >= 0 ? textBox(s) : s.elements.indexWhere((e) => e.hasText() && e.text.name != '@fixed-text');
  if (i >= 0) {
    s.elements[i].text.text = text;
  } else {
    s.elements.add(Element(text: TextBox(text: text)));
  }
  s.actions.retainWhere((a) => a.hasAudienceLook() || a.hasStageLayout());
  return s;
}

/// Pairs old texts with new ones: equal texts by longest common subsequence, then in each gap the
/// remaining ones in order (an edited slide). Returns, per new text, the old index or null (a new slide).
List<int?> _align(List<String> old, List<String> now) {
  final n = old.length, m = now.length;
  final l = List.generate(n + 1, (_) => List.filled(m + 1, 0));
  for (var i = n - 1; i >= 0; i--) {
    for (var j = m - 1; j >= 0; j--) {
      l[i][j] = old[i].trim() == now[j].trim() ? l[i + 1][j + 1] + 1 : max(l[i + 1][j], l[i][j + 1]);
    }
  }
  final out = List<int?>.filled(m, null);
  var i = 0, j = 0;
  final gapOld = <int>[], gapNew = <int>[];
  void closeGap() {
    for (var k = 0; k < min(gapOld.length, gapNew.length); k++) {
      out[gapNew[k]] = gapOld[k];
    }
    gapOld.clear();
    gapNew.clear();
  }

  while (i < n && j < m) {
    if (old[i].trim() == now[j].trim()) {
      closeGap();
      out[j++] = i++;
    } else if (l[i + 1][j] >= l[i][j + 1]) {
      gapOld.add(i++);
    } else {
      gapNew.add(j++);
    }
  }
  while (i < n) {
    gapOld.add(i++);
  }
  while (j < m) {
    gapNew.add(j++);
  }
  closeGap();
  return out;
}

/// [p] rebuilt from [sections]: groups matched by name (else by position, a rename), slides matched by
/// text (else by position, an edit), so ids, styles and actions stay with what did not change. Slides
/// without text and groups without text are kept. A deleted group leaves the arrangements; a new one
/// joins the end of the arrangement that plays, so what is typed is also shown.
Presentation rebuild(Presentation p, List<Section> sections) {
  final shown = shownGroups(p);
  final match = List<Group?>.filled(sections.length, null);
  final used = <Group>{};
  for (var i = 0; i < sections.length; i++) {
    final g = shown.where((g) => !used.contains(g) && g.name == sections[i].name).firstOrNull;
    if (g != null) used.add(match[i] = g);
  }
  for (var i = 0; i < sections.length; i++) {
    if (match[i] == null && i < shown.length && !used.contains(shown[i])) used.add(match[i] = shown[i]);
  }
  final anyText = p.groups.expand(textSlides).firstOrNull;
  final groups = <Group>[];
  final added = <String>[];
  for (var i = 0; i < sections.length; i++) {
    final sec = sections[i];
    final old = match[i];
    final texts = [for (final s in sec.slides) s.text];
    if (old == null) {
      final g = Group(id: newId(), name: sec.name ?? 'Group');
      final kin = p.groups
          .where((x) => x.name.split(' ').first == g.name.split(' ').first && x.color.length == 4)
          .firstOrNull;
      if (kin != null) g.color.addAll(kin.color);
      final template = anyText ?? Slide(id: '', enabled: true, size: [1920, 1080]);
      g.slides.addAll([for (final t in texts) _like(template, t)]);
      groups.add(g);
      added.add(g.id);
      continue;
    }
    final g = old.deepCopy()..name = sec.name ?? old.name;
    final olds = textSlides(old);
    final pair = _align([for (final s in olds) s.elements[textBox(s)].text.text], texts);
    final slides = <Slide>[];
    var next = 0; // the next of the old group's slides not yet placed
    Slide? last = olds.firstOrNull ?? anyText;
    void keepUntil(int until) {
      // slides without text stay where they were; text slides nobody took are deleted
      for (; next < until; next++) {
        if (textBox(old.slides[next]) < 0) slides.add(old.slides[next].deepCopy());
      }
    }

    for (var j = 0; j < texts.length; j++) {
      final k = pair[j];
      if (k == null) {
        slides.add(_like(last ?? Slide(id: '', enabled: true), texts[j]));
        continue;
      }
      final at = old.slides.indexOf(olds[k]);
      keepUntil(at);
      final s = olds[k].deepCopy();
      s.elements[textBox(s)].text.text = texts[j];
      slides.add(s);
      last = olds[k];
      next = at + 1;
    }
    keepUntil(old.slides.length);
    g.slides
      ..clear()
      ..addAll(slides);
    groups.add(g);
  }
  // groups with no text keep their place among the others
  for (final (i, g) in p.groups.indexed) {
    if (!shown.contains(g)) groups.insert(min(i, groups.length), g.deepCopy());
  }
  final ids = {for (final g in groups) g.id};
  final out = p.deepCopy()
    ..groups.clear()
    ..groups.addAll(groups);
  for (final a in out.arrangements) {
    a.groups.retainWhere(ids.contains);
    if (a.id == p.selectedArrangement) a.groups.addAll(added);
  }
  return out;
}

/// Change the chosen library arrangement, or create one on the first reorder.
void setSongOrder(Presentation next, List<String> groupIds) {
  var a = next.arrangements.where((x) => x.id == next.selectedArrangement).firstOrNull;
  if (a == null) {
    var name = 'Master';
    for (var n = 2; next.arrangements.any((x) => x.name == name); n++) {
      name = 'Master $n';
    }
    a = Arrangement(id: newId(), name: name);
    next.arrangements.add(a);
    next.selectedArrangement = a.id;
  }
  a.groups
    ..clear()
    ..addAll(groupIds);
}
