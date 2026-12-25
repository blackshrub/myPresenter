import 'package:flutter/widgets.dart';

import '../l10n/strings.dart';
import '../settings/setup.dart';
import '../state/show.dart';
import 'media_preview.dart';
import 'playlist_pane.dart' show Watch, itemMeta;
import 'previews.dart';
import 'slide_background.dart';
import 'slide_fit.dart';
import 'slide_tile.dart';

/// The next slide, under the screens: what Space puts on the audience screen. The booth draws the real picture. A Web
/// client shows the words over their background, as in the grid.
class NextPicture extends StatefulWidget {
  const NextPicture({super.key, required this.show, required this.previews, required this.width, required this.height, this.setup});
  final ShowController show;
  final Previews previews;
  final SetupController? setup;

  /// The room for the picture, without its caption.
  final double width, height;

  @override
  State<NextPicture> createState() => _NextPictureState();
}

class _NextPictureState extends State<NextPicture> {
  late final _posters = LibraryPosters(widget.show.core);
  late final _backgrounds = SlideBackgrounds(_posters);

  // The request goes out after this frame: the booth's answer rebuilds the column around it.
  void _want(Previews previews, bool on) => WidgetsBinding.instance.addPostFrameCallback((_) => previews.wantNext(this, on));

  @override
  void initState() {
    super.initState();
    _want(widget.previews, true);
  }

  @override
  void didUpdateWidget(NextPicture old) {
    super.didUpdateWidget(old);
    if (old.previews == widget.previews) return;
    _want(old.previews, false);
    _want(widget.previews, true);
  }

  @override
  void dispose() {
    _want(widget.previews, false);
    _posters.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.show;
    return Watch([...c.nextInputs, widget.previews.textures, ?widget.setup?.looks], (context) {
      final s = S.of(context);
      final target = c.next ?? c.afterBoundary;
      if (target == null || !c.boothConnected) return const SizedBox.shrink();
      final item = target.item == null ? null : c.playlist?.items.elementAtOrNull(target.item!);
      final texture = widget.previews.textures.value[Previews.next];
      final output = texture == null ? null : Texture(textureId: texture, filterQuality: FilterQuality.medium);
      final library = c.lib.value.presentations;
      final name = item == null ? library[target.presentationId]?.name ?? '' : itemLabel(item, library);
      if (target.presentationId.isEmpty) {
        if (item == null) return const SizedBox.shrink();
        return MpCard(
          tally: Tally.next, title: name, subtitle: itemMeta(s, item, c), pictureHeight: widget.height,
          semanticLabel: '${s.next}, $name',
          picture: output ?? (item.hasMedia() ? MediaPreview(core: c.core, path: item.media.path,
            at: item.media.playback.startMs, fill: item.media.playback.fill, label: name) : const SizedBox.shrink()),
        );
      }
      final order = c.orderOf(target.item, target.presentationId);
      final slide = order.elementAtOrNull(target.index);
      final doc = c.doc(target.presentationId);
      if (slide == null || doc == null) return const SizedBox.shrink();
      final same = target.item == c.air.value.item && target.presentationId == c.air.value.presentationId;
      return SlideTile(
        slide: slide, count: order.length, tally: Tally.next, posters: _posters, output: output,
        nextTitle: same || name.isEmpty ? null : name,
        background: _backgrounds.cards(c, widget.setup, target.item, doc, order)(target.index),
        words: largestWords(context, tileText(slide, slide.partName), widget.width, widget.height),
        pictureHeight: widget.height,
      );
    });
  }
}
