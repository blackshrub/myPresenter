import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/rendering.dart' show SliverConstraints, SliverGridGeometry, SliverGridLayout;
import 'package:flutter/widgets.dart';

import '../design/theme.dart';

/// Where the tiles of the slide grid stand: columns of one size, a gap between them, from the top left.
class TileGrid {
  const TileGrid({required this.cols, required this.width, required this.body, required this.caption, required this.gap, this.words = minWords, this.fits = true});

  /// The words of a slide in the grid are never smaller, and stop growing here: past it, more slides beside each
  /// other help more than larger letters.
  static const double minWords = 14, goodWords = 18, maxWords = 28, maxReading = 24;

  final int cols;

  /// [body] is the height of the picture, [caption] of the line under it, [words] the size of the letters.
  final double width, body, caption, gap, words;

  /// Every slide is in view without scrolling.
  final bool fits;

  double get height => body + caption;
  double get row => height + gap;

  /// One more slide after [count] stands in this height too.
  bool hasPlace(int count, double room) => (count + cols) ~/ cols * row - gap <= room + .5;

  @override
  bool operator ==(Object other) => other is TileGrid && other.cols == cols && other.width == width && other.body == body &&
      other.caption == caption && other.gap == gap && other.words == words;
  @override
  int get hashCode => Object.hash(cols, width, body, caption, gap, words);
}

/// The slides as the fit needs them: how wide and how many lines, at a letter size of 1.
class TileWords {
  const TileWords(this.slides, {required this.lineHeight, this.reading = false});

  /// One list for each slide, with the width of each of its lines.
  final List<List<double>> slides;
  final double lineHeight;

  /// Prose, such as a Bible verse: the lines may break anywhere. A lyric keeps the lines that are sung.
  final bool reading;

  double get longest => slides.fold(0, (w, s) => s.fold(w, math.max));
  int get most => slides.fold(1, (n, s) => math.max(n, s.length));

  /// The lines a slide takes in [width] when they may break. A word that does not fit leaves some room behind.
  int lines(List<double> slide, double size, double width) =>
      slide.fold(0, (n, line) => n + math.max(1, line * size <= width ? 1 : (line * size * 1.1 / width).ceil()));

  bool fit(double size, double width, double height) =>
      slides.every((s) => lines(s, size, width) * size * lineHeight <= height);
}

/// The largest letters for one slide in a picture of this size. A line breaks only when it would get too small.
double largestWords(BuildContext context, String text, double width, double height) {
  final t = MpTheme.of(context), scale = t.textScale;
  final room = width - 34 * scale, low = TileGrid.minWords * scale;
  final painter = TextPainter(textDirection: TextDirection.ltr, textAlign: TextAlign.center);
  double fit(bool whole, double from) {
    for (var size = from; size > low; size -= scale) {
      painter
        ..text = TextSpan(text: text, style: t.words(size / scale))
        ..layout(maxWidth: whole ? double.infinity : room);
      if (painter.height <= height - 18 * scale && painter.width <= room) return size;
    }
    return low;
  }
  final whole = fit(true, TileGrid.maxWords * scale);
  final size = whole >= TileGrid.goodWords * scale ? whole : math.max(whole, fit(false, TileGrid.maxReading * scale));
  painter.dispose();
  return size;
}

const _maxTile = 712.0; // the picture of one slide alone does not have to fill the centre

/// The grid that shows every slide with the largest words, or with the largest pictures when [words] is null (the
/// pages of a presentation). When the slides do not fit at the smallest size, the grid scrolls.
TileGrid fitTiles(int count, double width, double height, {TileWords? words, required double caption, required double gap,
    double ratio = 16 / 9, double scale = 1, double minPicture = 176}) {
  // The letters stay clear of the edges of the tile.
  final padX = 34.0 * scale, padY = 18.0 * scale;
  final low = TileGrid.minWords * scale, high = (words?.reading == true ? TileGrid.maxReading : TileGrid.maxWords) * scale;
  count = math.max(1, count);

  (double, double) tile(int cols) {
    final rows = (count / cols).ceil();
    final w = math.min(_maxTile, (width - (cols - 1) * gap) / cols);
    return (w, math.min(w / ratio, (height - (rows - 1) * gap) / rows - caption));
  }

  final offers = <TileGrid>[];
  void offer(int cols, double w, double body, double size) =>
      offers.add(TileGrid(cols: cols, width: w, body: body, caption: caption, gap: gap, words: size));

  for (var cols = 1; cols <= 12; cols++) {
    var (w, body) = tile(cols);
    if (w <= padX || body < 40) continue;
    if (words == null) {
      // A page keeps its shape, so a tile is as wide as its picture.
      w = math.min(w, body * ratio);
      body = w / ratio;
      if (w >= minPicture || count == 1) offer(cols, w, body, low);
      continue;
    }
    var size = 0.0;
    if (!words.reading) {
      size = math.min(high, math.min((body - padY) / (words.most * words.lineHeight), (w - padX) / math.max(1, words.longest)));
    }
    if (size < low) {
      // Break the lines before the letters get too small.
      size = 0;
      for (var s = high; s >= low; s -= scale) {
        if (words.fit(s, w - padX, body - padY)) {
          size = s;
          break;
        }
      }
      if (size == 0) continue;
      if (!words.reading) size = math.min(size, low); // a broken line is worse than a smaller one
    }
    offer(cols, w, body, size);
  }
  if (offers.isNotEmpty) {
    // Larger letters are no reason to leave a part of the centre empty: of the grids whose letters are large enough,
    // or nearly the largest that fit, the one with the largest pictures wins.
    final enough = math.min(TileGrid.goodWords * scale, offers.fold(0.0, (n, g) => math.max(n, g.words)) * .88);
    return offers.where((g) => g.words >= enough).reduce((a, b) => b.width * b.body > a.width * a.body ? b : a);
  }

  // Too much for one view: the smallest letters, as many slides beside each other as keep their lines.
  if (words == null) {
    // Beside a panel two smaller pages are more use than one large page that hides the next one.
    final cols = math.max(width >= 2 * minPicture + gap ? 2 : 1, ((width + gap) / (250 + gap)).floor());
    final w = (width - (cols - 1) * gap) / cols;
    return TileGrid(cols: cols, width: w, body: w / ratio, caption: caption, gap: gap, fits: false);
  }
  final line = words.reading ? 420.0 * scale : math.min(words.longest * low + padX, 420.0 * scale);
  final cols = math.max(1, ((width + gap) / (math.max(150.0 * scale, line) + gap)).floor());
  final w = (width - (cols - 1) * gap) / cols;
  final most = words.slides.fold(1, (n, s) => math.max(n, words.lines(s, low, w - padX)));
  return TileGrid(cols: cols, width: w, body: math.max(52.0 * scale, most * low * words.lineHeight + padY), caption: caption, gap: gap,
    words: low, fits: false);
}

/// [fitTiles] with a place after the last slide for the first slide of the next card, while the slides stay large.
TileGrid fitWithNext(int count, double width, double height, {TileWords? words, required double caption, required double gap,
    double scale = 1}) {
  TileGrid fit(int n) => fitTiles(n, width, height, words: words, caption: caption, gap: gap, scale: scale);
  final own = fit(count);
  if (!own.fits || own.hasPlace(count, height)) return own;
  final more = fit(count + 1);
  return more.fits && more.width * more.body >= own.width * own.body * .6 && more.words >= own.words * .85 ? more : own;
}

/// Places the tiles of a [TileGrid]. While a panel opens beside the grid, [t] moves them from the places of [from].
class TileGridDelegate extends SliverGridDelegate {
  const TileGridDelegate(this.grid, {this.from, this.t = 1});
  final TileGrid grid;
  final TileGrid? from;
  final double t;

  @override
  SliverGridLayout getLayout(SliverConstraints constraints) => _TileLayout(grid, from == null || t >= 1 ? grid : from!, t);

  @override
  bool shouldRelayout(TileGridDelegate old) => old.grid != grid || old.from != from || old.t != t;
}

class _TileLayout extends SliverGridLayout {
  const _TileLayout(this.to, this.from, this.t);
  final TileGrid from, to;
  final double t;

  @override
  double computeMaxScrollOffset(int childCount) {
    double end(TileGrid g) => childCount == 0 ? 0 : ((childCount - 1) ~/ g.cols + 1) * g.row - g.gap;
    return lerpDouble(end(from), end(to), t)!;
  }

  @override
  SliverGridGeometry getGeometryForChildIndex(int index) {
    double at(double Function(TileGrid) of) => lerpDouble(of(from), of(to), t)!;
    return SliverGridGeometry(
      scrollOffset: at((g) => index ~/ g.cols * g.row), crossAxisOffset: at((g) => index % g.cols * (g.width + g.gap)),
      mainAxisExtent: at((g) => g.height), crossAxisExtent: at((g) => g.width),
    );
  }

  @override
  int getMinChildIndexForScrollOffset(double scrollOffset) {
    int first(TileGrid g) => math.max(0, scrollOffset ~/ g.row) * g.cols;
    return math.min(first(from), first(to));
  }

  @override
  int getMaxChildIndexForScrollOffset(double scrollOffset) {
    int last(TileGrid g) => math.max(0, (scrollOffset / g.row).ceil() * g.cols - 1);
    return math.max(last(from), last(to));
  }
}
