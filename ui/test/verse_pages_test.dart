import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart';
import 'package:mypresenter_ui/state/slides.dart';
import 'package:mypresenter_ui/state/verse_pages.dart';

void main() {
  final group = Group(id: 'reading');

  SlideRef line(String text, {int index = 0, int total = 1, String verse = 'Yohanes 3:16'}) => SlideRef(
    index,
    Slide(
      id: 'source-$index',
      enabled: true,
      label: total == 1 ? verse : '$verse · ${index + 1}/$total',
      elements: [
        Element(
          text: TextBox(name: 'Scripture verse', text: text),
        ),
        Element(
          text: TextBox(name: 'Scripture reference', text: verse),
        ),
      ],
    ),
    group,
  );

  String body(SlideRef r) => r.slide.elements.first.text.text;

  test('A card can move a break or rejoin the verse without changing its source, notes or next verse', () {
    final order = [
      line('Kasih 🌿 hadir,', total: 2),
      line('damai kembali.', index: 1, total: 2),
      line('Terang.', index: 2, verse: 'Yohanes 3:17'),
    ];
    order.first.slide
      ..notes = 'Read slowly'
      ..actions.add(Action());
    final verse = VersePages.at(order, 0)!;
    expect(verse.sources, order.take(2));
    expect(verse.original, [14]);
    final pages = VersePages.paginate(order, [
      verse.rule([7, 14]),
    ]);
    expect(pages.map(body), ['Kasih 🌿', 'hadir,', 'damai kembali.', 'Terang.']);
    expect(pages.map((r) => r.index), [0, 1, 2, 3]);
    expect(pages[1].slide.label, 'Yohanes 3:16 · 2/3');
    expect(pages.first.slide.notes, 'Read slowly');
    expect(pages[1].slide.notes, isEmpty);
    expect(pages[1].slide.actions, isEmpty);
    expect(pages.last.slide, same(order.last.slide));
    expect(body(order.first), 'Kasih 🌿 hadir,');
    expect(VersePages.paginate(order, [verse.rule([])]).map(body), ['Kasih 🌿 hadir, damai kembali.', 'Terang.']);
  });

  test('The display never splits a word, strands a verse number, or starts a page with punctuation', () {
    final verse = VersePages.at([line('16 Kasih hadir.')], 0)!;
    expect(verse.split(4), [8]);
    final chinese = VersePages.at([line('平安，喜樂。')], 0)!;
    expect(chinese.pages(chinese.split(2)).map((s) => s.elements.first.text.text), ['平安，', '喜樂。']);
    final short = VersePages.at([line('Damai')], 0)!;
    expect(short.split(12), isEmpty);
  });

  test('Invalid or stale breaks cannot remove scripture or move a cue to another slide', () {
    final order = [line('Kasih 🌿 hadir,'), line('damai kembali.', index: 1)];
    final verse = VersePages.at(order, 0)!;
    for (final cuts in [
      [0],
      [2],
      [7, 7],
      [14, 7],
      [999],
    ]) {
      expect(VersePages.paginate(order, [verse.rule(cuts)]), isEmpty);
    }
    final valid = verse.rule([7]);
    expect(VersePages.paginate(order, [valid, valid]), isEmpty);
    order[1].slide.notes = 'Pause';
    expect(VersePages.paginate(order, [verse.rule([])..sourceSlides = 2]), isEmpty);
    expect(VersePages.paginate(order, [valid..firstSlideId = 'missing']), isEmpty);
  });
}
