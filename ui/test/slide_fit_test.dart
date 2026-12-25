import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/show/slide_fit.dart';

TileWords song(int slides, {int lines = 2, double width = 13}) =>
    TileWords([for (var i = 0; i < slides; i++) [for (var n = 0; n < lines; n++) width]], lineHeight: 1.4);

TileGrid fit(int count, TileWords? words, {double width = 1090, double height = 720}) =>
    fitTiles(count, width, height, words: words, caption: 30, gap: 12);

void main() {
  test('A song fills the panel with the largest words that keep their lines', () {
    for (final count in [1, 4, 8, 12, 17, 24]) {
      final grid = fit(count, song(count));
      final rows = (count / grid.cols).ceil();
      expect(grid.fits, isTrue, reason: '$count slides');
      expect(rows * grid.row - grid.gap, lessThanOrEqualTo(720.01));
      expect(grid.cols * (grid.width + grid.gap) - grid.gap, lessThanOrEqualTo(1090.01));
      expect(13 * grid.words + 34, lessThanOrEqualTo(grid.width + .01), reason: 'no line breaks');
      expect(grid.words, inInclusiveRange(14, 28));
    }
    expect(fit(8, song(8)).words, 28);
    expect(fit(24, song(24)).words, greaterThan(17));
  });

  test('The next card gets a place in a small window while the slides stay large', () {
    const width = 718.0, height = 519.0;
    for (final words in [null, 13.0]) {
      for (var count = 1; count <= 16; count++) {
        final own = fit(count, words == null ? null : song(count, width: words), width: width, height: height);
        final grid = fitWithNext(count, width, height, words: words == null ? null : song(count, width: words), caption: 30, gap: 12);
        expect(grid == own || grid.hasPlace(count, height), isTrue, reason: '$count slides got smaller for nothing');
        expect(grid.width * grid.body, greaterThanOrEqualTo(own.width * own.body * .6), reason: '$count slides');
      }
    }
    expect(fitWithNext(4, width, height, caption: 30, gap: 12), fit(4, null, width: width, height: height));
    expect(fitWithNext(9, width, height, words: song(9), caption: 30, gap: 12).hasPlace(9, height), isTrue);
    expect(fit(4, song(4)).hasPlace(4, 720), isFalse);
  });

  test('A short song fills the width: nearly the largest words with larger pictures', () {
    final grid = fit(4, song(4, width: 19.4));
    expect((grid.cols, grid.fits), (2, true));
    expect(grid.words, greaterThan(25));
    final long = fit(4, song(4, width: 27)); // one line of 54 letters
    expect((long.cols, long.fits), (2, true));
    expect(long.words, greaterThan(18));
  });

  test('Too many slides scroll with words that stay readable', () {
    final grid = fit(70, song(70, lines: 4));
    expect(grid.fits, isFalse);
    expect(grid.words, 14);
    expect(grid.body, greaterThanOrEqualTo(4 * 14 * 1.4));
  });

  test('Verses break their lines and keep every word in the tile', () {
    final words = TileWords([for (var i = 0; i < 6; i++) [110]], lineHeight: 1.4, reading: true);
    final grid = fit(6, words);
    expect(grid.fits, isTrue);
    expect(grid.words, inInclusiveRange(14, 24));
    expect(words.fit(grid.words, grid.width - 34, grid.body - 18), isTrue);
  });

  test('The pages of a presentation keep their shape and take the room', () {
    final few = fit(6, null), many = fit(80, null);
    expect(few.fits, isTrue);
    expect(few.width, greaterThan(300));
    expect(few.width / few.body, closeTo(16 / 9, .01));
    expect(many.fits, isFalse);
    expect(many.width, greaterThanOrEqualTo(200));
  });

  test('The grid moves from one layout to the other without losing a tile', () {
    final from = fit(12, song(12)), to = fit(12, song(12), width: 680);
    final delegate = TileGridDelegate(to, from: from, t: .5);
    expect(delegate.shouldRelayout(TileGridDelegate(to, from: from, t: .4)), isTrue);
    expect(delegate.shouldRelayout(TileGridDelegate(to, from: from, t: .5)), isFalse);
  });

  test('Beside a panel in a small window every page of a short presentation stays in view', () {
    final grid = fit(5, null, width: 391, height: 560);
    expect((grid.fits, grid.cols), (true, 2));
    final long = fit(30, null, width: 391, height: 560);
    expect((long.fits, long.cols), (false, 2), reason: 'two small pages beside each other, not one large page');
  });
}
