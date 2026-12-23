import 'guide.g.dart';

/// One page of the user guide (docs/guide), built into the app so Help works without the internet.
class GuidePage {
  const GuidePage(this.lang, this.slug, this.markdown);
  final String lang, slug, markdown;

  /// The first heading.
  String get title => RegExp(r'^# (.+)$', multiLine: true).firstMatch(markdown)?.group(1) ?? slug;

  /// A page the lead fills when another branch merges: its first line is a stub comment.
  bool get later => markdown.startsWith('<!-- stub');

  /// The built-in pages are immutable. Fold each one once, when its language is searched.
  static final _index = <GuidePage, ({String text, List<String> headings})>{};
  ({String text, List<String> headings}) get _search => _index.putIfAbsent(this, () {
    final body = markdown.replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '').replaceAll(RegExp(r'[*`>\[\]]'), '');
    return (
      // Leave ordinary spaces alone instead of replacing every word boundary.
      text: fold(body.replaceAll('#', '')).replaceAll(RegExp(r'\s{2,}|[\t\r\n]'), ' '),
      headings: [for (final match in RegExp(r'^##+ (.+)$', multiLine: true).allMatches(body)) fold(match[1]!)],
    );
  });
}

/// The pages of one language, in order; the guide's own folder order.
List<GuidePage> guideIn(String lang) => [for (final p in guidePages) if (p.lang == lang) p];

/// The keys page, which the Keys tab shows.
GuidePage keysPage(String lang) => guideIn(lang).firstWhere((p) => p.slug.endsWith('-keys'));

/// Case, accents and apostrophes ignored, as the library search does ("s'gala" finds "sgala").
String fold(String s) {
  const from = 'àáâãäåèéêëìíîïòóôõöùúûüñç';
  const to = 'aaaaaaeeeeiiiiooooouuuunc';
  return s.toLowerCase().replaceAllMapped(RegExp("[$from'’]"), (match) {
    final i = from.indexOf(match[0]!);
    return i < 0 ? '' : to[i];
  });
}

/// Prefer matching titles, then section headings, then phrases in the body.
List<GuidePage> searchGuide(String lang, String query) {
  final words = fold(query).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  final pages = guideIn(lang).where((p) => !p.later).toList();
  if (words.isEmpty) return pages;
  final phrase = words.join(' ');
  int rank(GuidePage p) {
    if (words.every(fold(p.title).contains)) return 0;
    if (p._search.headings.any((h) => h.contains(phrase))) return 1;
    return p._search.text.contains(phrase) ? 2 : 3;
  }
  final hits = pages.where((p) => words.every(p._search.text.contains)).toList();
  final order = {for (final (i, p) in hits.indexed) p: rank(p) * 1000 + i};
  return hits..sort((a, b) => order[a]! - order[b]!);
}
