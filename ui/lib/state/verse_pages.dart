import '../api/pb/api.pb.dart';
import 'slides.dart';

/// One verse can already span several slides in the Library. Store only
/// boundaries in the card. Each screen and Stage take the words from the source.
class VersePages {
  VersePages._(this.sources, this.text, this.original);
  final List<SlideRef> sources;
  final String text;
  final List<int> original;
  String get id => sources.first.slide.id;
  String get reference => sources.first.slide.elements[1].text.text;
  late final _characters = text.runes.toList();

  static const _marks = '。！？，；、：';
  static bool _cjk(int ch) => ch >= 0x3400 && ch <= 0x9fff || _marks.runes.contains(ch);

  static bool supported(Slide s) => s.elements.length == 2 &&
      s.elements.first.hasText() && s.elements.first.text.name == 'Scripture verse' &&
      s.elements.last.hasText() && s.elements.last.text.name == 'Scripture reference';

  static VersePages? at(List<SlideRef> order, int at, {int? count}) {
    final first = order.elementAtOrNull(at);
    if (first == null || !supported(first.slide)) return null;
    final reference = first.slide.elements[1].text.text;
    final slides = <SlideRef>[];
    final breaks = <int>[];
    var text = '';
    final n = first.slide.label.split('/').last;
    for (var i = at; i < order.length && slides.length < (count ?? 256); i++) {
      final entry = order[i], s = entry.slide;
      if (entry.group.id != first.group.id || !supported(s) || s.elements[1].text.text != reference ||
          i > at && (s.actions.isNotEmpty || s.notes.isNotEmpty || s.enabled != first.slide.enabled ||
              count == null && s.label != '$reference · ${slides.length + 1}/$n')) {
        break;
      }
      final more = s.elements.first.text.text.trim();
      if (more.isEmpty) break;
      if (text.isNotEmpty) {
        breaks.add(text.runes.length);
        if (!(_cjk(text.runes.last) && _cjk(more.runes.first))) text += ' ';
      }
      text += more;
      slides.add(entry);
    }
    if (slides.isEmpty || count != null && slides.length != count) return null;
    return VersePages._(slides, text, breaks);
  }

  // Keep verse numbers with the first word. Old saved cuts can be before it.
  late final _number = RegExp(r'^\d+(?=\s)').firstMatch(text)?.end;
  bool _canBreak(int i) =>
      _cjk(_characters[i - 1]) && _cjk(_characters[i]) && !_marks.runes.contains(_characters[i]) ||
      String.fromCharCode(_characters[i]).trim().isEmpty && String.fromCharCode(_characters[i - 1]).trim().isNotEmpty;

  /// Word boundaries, including translations without spaces.
  late final boundaries = [
    for (var i = 1; i < _characters.length; i++)
      if (i != _number && _canBreak(i)) i,
  ];

  List<int> split(int n) {
    final count = n.clamp(1, (boundaries.length + 1).clamp(1, 64));
    final cuts = <int>[];
    for (var i = 1; i < count; i++) {
      // Keep this integer score identical to engine::bible::split_into_slides.
      int cost(int offset) {
        final ch = String.fromCharCode(_characters[offset - 1]);
        final weight = '.!?。！？'.contains(ch) ? 25 : ',;:，；、：'.contains(ch) ? 16 : 0;
        return (offset * count - _characters.length * i).abs() * 100 - weight * _characters.length;
      }
      final candidates = boundaries.take(boundaries.length - (count - i - 1)).where((x) => cuts.isEmpty || x > cuts.last);
      cuts.add(candidates.reduce((a, b) => cost(a) <= cost(b) ? a : b));
    }
    return cuts;
  }

  String portion(int start, int? end) => String.fromCharCodes(_characters, start, end).trim();
  VerseBreaks rule(List<int> cuts) => VerseBreaks(firstSlideId: id, sourceSlides: sources.length, afterCharacters: cuts);

  List<Slide> pages(List<int> cuts) {
    final slides = <Slide>[];
    var start = 0;
    for (final end in [...cuts, _characters.length]) {
      if (end <= start || end > _characters.length || end < _characters.length && !_canBreak(end)) return const [];
      final text = portion(start, end);
      if (text.isEmpty) return const [];
      final slide = sources.first.slide.deepCopy();
      if (slides.isNotEmpty) {
        slide..id = '$id~page-${slides.length + 1}'..actions.clear()..clearNotes();
      }
      slide.label = cuts.isEmpty ? reference : '$reference · ${slides.length + 1}/${cuts.length + 1}';
      slide.elements.first.text.text = text;
      slides.add(slide);
      start = end;
    }
    return slides;
  }

  static List<SlideRef> paginate(List<SlideRef> order, List<VerseBreaks> rules) {
    if (rules.isEmpty) return order;
    final byId = {for (final v in rules) v.firstSlideId: v};
    if (byId.length != rules.length || rules.any((r) => r.sourceSlides < 1 || r.sourceSlides > 256 || r.afterCharacters.length >= 64)) {
      return const [];
    }
    final result = <SlideRef>[];
    for (var i = 0; i < order.length; i++) {
      final entry = order[i];
      final rule = byId.remove(entry.slide.id);
      if (rule == null) {
        result.add(entry.atIndex(result.length));
        continue;
      }
      final verse = at(order, i, count: rule.sourceSlides);
      if (verse == null) return const [];
      final pages = verse.pages(rule.afterCharacters);
      if (pages.isEmpty) return const [];
      for (final s in pages) { result.add(SlideRef(result.length, s, entry.group)); }
      i += verse.sources.length - 1;
    }
    return byId.isEmpty ? result : const [];
  }
}
