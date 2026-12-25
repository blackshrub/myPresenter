import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/state/bible_refs.dart';

void main() {
  test('Passages in the text of a file are found in both languages, in order and once', () {
    expect(bibleReferences(['Kabar baik untuk semua orang\nLukas 2:8-14', 'Lihat juga 1 Kor. 13:4–7, dan Yoh 3.16', 'Lukas 2:8-14']),
        ['Lukas 2:8-14', '1 Kor 13:4-7', 'Yoh 3:16']);
    expect(bibleReferences(['II Timothy 1:7 and Psalm 23', 'Roma 8 ayat 28', 'Filipi 4:4,6-7']),
        ['2 Timothy 1:7', 'Psalm 23', 'Roma 8:28', 'Filipi 4:4,6-7']);
    expect(bibleReferences(['约翰福音 3:16']), ['约翰福音3:16']);
  });

  test('Times, dates and plain sentences are not passages', () {
    expect(bibleReferences(['Kamis pukul 19.00', 'Minggu, 3 Januari 2027', 'I am 5 years old', 'Slide 1 Lukas menulis 24 pasal',
      'Persembahan 2.500.000', 'Yohanes 3 orang', 'Matius 100%']), isEmpty);
  });

  test('A number belongs only to a book that has one', () {
    expect(bibleReferences(['Bagian 2 Lukas 2:10', '3 Yohanes 1:4']), ['Lukas 2:10', '3 Yohanes 1:4']);
  });
}
