import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../api/pb/api.pb.dart' show Group, MediaAsset, PlaylistItem, Segment;
import '../design/theme.dart';
import '../editors/look_editor.dart' show songPreviewPage;
import '../settings/setup.dart';
import '../show/media_preview.dart';
import '../show/slide_background.dart';
import '../show/slide_fit.dart' show largestWords;
import '../show/slide_tile.dart' show SlidePicture;
import '../state/show.dart';
import '../state/slides.dart';

/// The pictures of the cards of a rundown share one queue for files and one memory for the backgrounds of songs.
class StoryPictures {
  StoryPictures(this.core) : posters = LibraryPosters(core) {
    backgrounds = SlideBackgrounds(posters);
  }
  final Core core;
  final LibraryPosters posters;
  late final SlideBackgrounds backgrounds;
  void dispose() => posters.dispose();
}

/// The widest pictures with which the whole service fits in [height]. Segments stand side by side while there is
/// room, and a long segment breaks inside its own block. With very many cards the page scrolls.
({double card, List<double> blocks}) fitStory(List<int> cards, double width, double height,
    {required double heading, required double caption, required double scale}) {
  const min = 148.0, max = 320.0, gap = StoryGaps.card;
  final narrowest = math.min(width, StoryGaps.block * scale);
  ({double card, List<double> blocks}) at(double card, void Function(double) used) {
    final per = math.max(1, ((width + gap) / (card + gap)).floor());
    final picture = card * 9 / 16 + caption + 2;
    var x = 0.0, y = 0.0, row = 0.0;
    final blocks = <double>[];
    for (final n in cards) {
      final columns = n.clamp(1, per);
      final w = math.max(narrowest, columns * card + (columns - 1) * gap);
      final h = heading + (n == 0 ? 0 : (n / columns).ceil() * (picture + gap) - gap);
      if (x > 0 && x + w > width) {
        y += row + StoryGaps.row;
        x = row = 0;
      }
      blocks.add(w);
      x += w + StoryGaps.segment;
      row = math.max(row, h);
    }
    used(y + row);
    return (card: card, blocks: blocks);
  }

  for (var card = math.min(max, width / scale) * scale; card > min * scale; card -= 4) {
    var used = 0.0;
    final fit = at(card, (h) => used = h);
    if (used <= height) return fit;
  }
  return at(math.min(width, 208 * scale), (_) {}); // it scrolls anyway, so the pictures keep a good size
}

abstract final class StoryGaps {
  static const card = MpSpace.s2, segment = MpSpace.s4, row = MpSpace.s3, block = 232.0;
}

/// The first slide of a card as the congregation sees it. Moving the pointer across the picture goes through all
/// slides of the card, and the screens do not change.
class StoryPicture extends StatefulWidget {
  const StoryPicture({super.key, required this.show, required this.setup, required this.pictures, required this.item,
    required this.segment, required this.fallback});
  final ShowController show;
  final SetupController? setup;
  final StoryPictures pictures;
  final PlaylistItem item;
  final Segment? segment;

  /// For a card without a slide to draw.
  final Widget fallback;

  @override
  State<StoryPicture> createState() => _StoryPictureState();
}

class _StoryPictureState extends State<StoryPicture> {
  int? _page;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context), c = widget.show, item = widget.item;
    if (item.hasMedia()) {
      final path = item.media.path;
      if (path.isEmpty || c.core.protocolMinor < 21) return widget.fallback;
      return WithLibraryPoster(cache: widget.pictures.posters, media: MediaAsset(path: path), builder: (_, poster) =>
          poster == null ? widget.fallback : posterImage(poster, fit: BoxFit.cover, fallback: widget.fallback));
    }
    if (!item.hasPresentation()) return widget.fallback;
    final doc = c.doc(item.presentation.presentationId);
    final order = [...?doc?.orderForItem(item.presentation).where((x) => x.enabled)];
    if (doc == null || order.isEmpty) return widget.fallback;
    final first = const {'Song', 'SING'}.contains(doc.presentation.library)
        ? songPreviewPage(order).clamp(0, order.length - 1) : 0;
    final page = (_page ?? first).clamp(0, order.length - 1), ref = order[page];
    final text = SlideRef(0, ref.slide, Group()).text;
    return LayoutBuilder(builder: (context, box) => MouseRegion(
      opaque: false,
      onHover: order.length < 2 ? null : (e) {
        final next = (e.localPosition.dx / box.maxWidth * order.length).floor().clamp(0, order.length - 1);
        if (next != _page) setState(() => _page = next);
      },
      onExit: (_) => setState(() => _page = null),
      child: Stack(fit: StackFit.expand, children: [
        SlidePicture(slide: ref, text: text, posters: widget.pictures.posters,
          background: widget.pictures.backgrounds.cards(c, widget.setup, null, doc, order,
            planned: (card: item.presentation, segment: widget.segment?.media.backgroundPath))(page),
          words: text.isEmpty ? null : math.min(22 * t.textScale, largestWords(context, text, box.maxWidth, box.maxHeight))),
        if (_page != null) Positioned(left: 0, right: 0, bottom: 0, height: 4, child: CustomPaint(
          painter: _Place(page, order.length, t.c.text1, const Color(0x99000000)))),
      ]),
    ));
  }
}

/// Where in the card the picture is.
class _Place extends CustomPainter {
  const _Place(this.page, this.count, this.color, this.track);
  final int page, count;
  final Color color, track;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = track);
    final width = math.max(12.0, size.width / count);
    canvas.drawRect(Rect.fromLTWH(count < 2 ? 0 : (size.width - width) * page / (count - 1), 0, width, size.height), Paint()..color = color);
  }

  @override
  bool shouldRepaint(_Place old) => old.page != page || old.count != count || old.color != color;
}
