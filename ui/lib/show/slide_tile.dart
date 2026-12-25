import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../api/pb/api.pb.dart' show MediaAsset;
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../state/slides.dart';
import '../state/verse_pages.dart';
import 'media_preview.dart' show LibraryPosters, WithLibraryPoster, posterImage;
import 'slide_background.dart' show SlideBackdrop, SlideBackground;

/// Tally state of one tile. Live and next are product meaning: red 3 px frame with LIVE, green 2 px
/// frame with NEXT; "sent" is a grey 2 px frame while the core has not confirmed after 150 ms.
enum Tally { none, live, next, sent, cleared, revised }

/// What covers every screen but Stage (F7): "Black screen" or "Logo". Null while the screens show the cue.
class Standby extends InheritedWidget {
  const Standby({super.key, required this.cover, required super.child});
  final String? cover;
  static String? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<Standby>()?.cover;
  @override
  bool updateShouldNotify(Standby old) => old.cover != cover;
}

/// The mark of the cue on air. It never says "Live" while the logo or a black screen covers that cue.
class OnAirTag extends StatelessWidget {
  const OnAirTag({super.key});
  @override
  Widget build(BuildContext context) {
    final cover = Standby.of(context);
    return Tag(cover ?? S.of(context).live, kind: cover == null ? TagKind.live : TagKind.warn);
  }
}

/// A badge where the slide changes something (look, stage layout, background, prop).
typedef Badge = ({MpIcons icon, String text});

/// The words a tile shows. A verse keeps its reference in the caption, once. The slide itself and every other slide
/// with more than one box stay as they are, including imported readings.
String tileText(SlideRef slide, String heading) {
  final words = slide.text;
  return heading.isNotEmpty && words.endsWith('\n$heading') && VersePages.supported(slide.slide)
      ? words.substring(0, words.length - heading.length - 1) : words;
}

/// The one card of the app (layout v2): a 16:9 picture (a readable re-flow of the slide's words, not a
/// scaled-down render), the group colour bar, a caption with number and group name and change badges,
/// and the tally frame drawn outside. Live and Edit use it with a different verb.
class SlideTile extends StatelessWidget {
  const SlideTile({
    super.key,
    required this.slide,
    required this.count,
    this.tally = Tally.none,
    this.badges = const [],
    this.onPressed,
    this.focusNode,
    this.returns = false,
    this.nextTitle,
    this.icon,
    this.posters,
    this.background,
    this.pictureHeight,
    this.words,
    this.output,
    this.enlarge = false,
  });

  /// Drawn in place of the words of a picture slide (a film strip for a video).
  final MpIcons? icon;
  final LibraryPosters? posters;
  final SlideBackground? background;
  final double? pictureHeight;

  /// The size of the letters, when the grid has room for larger ones ([fitTiles]).
  final double? words;

  /// The picture of the audience screen, in place of the words.
  final Widget? output;
  final bool enlarge;

  /// Identify a different card at the end of the grid.
  final String? nextTitle;

  final SlideRef slide;
  final int count;
  final Tally tally;
  final List<Badge> badges;

  /// The verse on air goes back to this slide.
  final bool returns;
  final VoidCallback? onPressed;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final part = slide.reading;
    final path = (posters?.core.protocolMinor ?? 0) >= 21 ? slide.pageImage : null;
    final title = slide.slide.label;
    final position = slide.deckPosition;
    final grouped = position != null && slide.sourcePages == null;
    final pageNumber = position?.page ?? slide.index + 1;
    final step = position?.step;
    final pageTitle = !grouped && path != null && title.trim().isNotEmpty && title != '$pageNumber' ? title : null;
    // Imported PDF headings are usually also the first line of source text.
    final heading = grouped
        ? [if (step != null) '${s.deckStepName} $step',
           if (slide.slide.elements.any((e) => e.hasVideo())) s.canvaAnimation].join(' · ')
        : pageTitle ?? slide.partName;
    final titleIncludesHeading = nextTitle == heading || nextTitle?.startsWith('$heading (') == true;
    final text = nextTitle == null || titleIncludesHeading ? tileText(slide, heading) : slide.text;
    final repeatsHeading = heading.isNotEmpty && (text == heading || text.startsWith('$heading\n') || text.endsWith('\n$heading'));
    String effect(Badge b) => switch (b.icon) {
      MpIcons.layers => '${s.screenAudience} · ${b.text}',
      MpIcons.monitor => '${s.screenStage} · ${b.text}',
      MpIcons.film => s.background,
      _ => b.text,
    };
    final effects = badges.map(effect).toList();
    final label = [
      if (enlarge) s.liveEnlarge,
      ?nextTitle,
      if (grouped) '$pageNumber $heading' else if (part == null) s.slideOf(pageNumber, slide.sourcePages ?? count) else s.readingPosition(part.page, part.part, slide.group.slides.length),
      if (!grouped && !repeatsHeading && !titleIncludesHeading) heading,
      if (tally == Tally.live) Standby.of(context) ?? s.live,
      if (returns) s.returnHere else if (tally == Tally.next) s.next,
      if (tally == Tally.sent) s.liveSending,
      if (tally == Tally.cleared) s.cleared,
      if (tally == Tally.revised) s.slideNewPage,
      text.isEmpty ? (slide.picture ? s.pictureSlide : s.emptySlide) : text,
      ...effects,
    ].where((x) => x.isNotEmpty).join(', ');
    return MpCard(
      tally: tally, mark: returns ? s.returnHere : null,
      skipped: !slide.enabled,
      bar: slide.color,
      hoverAction: !enlarge ? null : IgnorePointer(child: DecoratedBox(
        decoration: BoxDecoration(color: t.c.bgPanel, borderRadius: BorderRadius.circular(MpRadius.control)),
        child: Padding(padding: const EdgeInsets.all(MpSpace.s0), child: MpIcon(MpIcons.enlarge, color: t.c.text1)),
      )),
      // Keep the audience page number in the same predictable position as a
      // normal slide. A long heading can hide the number on a narrow tile.
      title: part == null || nextTitle != null ? '$pageNumber' : '${part.page}',
      subtitle: nextTitle ?? (part == null ? heading : s.readingPart(part.part, slide.group.slides.length)),
      changes: badges.isEmpty ? null : MpTooltip(
        message: effects.join('\n'), excludeFromSemantics: true, child: _SlideChanges(badges),
      ),
      onPressed: onPressed,
      focusNode: focusNode,
      semanticLabel: label,
      picture: output != null ? output! : SlidePicture(slide: slide, text: text, posters: posters, background: background,
        words: words, icon: icon, enlarge: enlarge, muted: !slide.enabled && tally == Tally.none),
      pictureHeight: pictureHeight,
    );
  }
}

/// The words of a slide over its own background, or the page of an imported file. Live and Edit draw the same one.
class SlidePicture extends StatelessWidget {
  const SlidePicture({super.key, required this.slide, required this.text, this.posters, this.background, this.words,
    this.icon, this.enlarge = false, this.muted = false});
  final SlideRef slide;
  final String text;
  final LibraryPosters? posters;
  final SlideBackground? background;
  final double? words;
  final MpIcons? icon;
  final bool enlarge, muted;

  Widget _page(BuildContext context, String path, String text) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final fallback = Padding(
      padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Flexible(child: Text(s.libraryPosterUnavailable, style: t.caption.copyWith(color: t.c.warn),
          textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis)),
        if (text.isNotEmpty) Flexible(child: Text(text, style: t.tile, textAlign: TextAlign.center,
          maxLines: 2, overflow: TextOverflow.ellipsis)),
      ]),
    );
    final image = WithLibraryPoster(
      cache: posters!, media: MediaAsset(path: path),
      loading: Center(child: Text(s.outputLoading, style: t.caption, maxLines: 1, overflow: TextOverflow.ellipsis)),
      builder: (context, poster) => poster == null ? fallback : posterImage(poster, fit: BoxFit.contain, fallback: fallback),
    );
    return text.isEmpty || enlarge ? image : MpTooltip(message: text, child: image);
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final languages = slide.slide.lyricLanguages.translations.length + 1;
    final multi = languages > 1;
    final path = (posters?.core.protocolMinor ?? 0) >= 21 ? slide.pageImage : null;
    if (path != null) return _page(context, path, text);
    Widget content(SlideBackdrop backdrop) => text.isEmpty
          ? Center(child: MpIcon(icon ?? (slide.picture ? MpIcons.image : MpIcons.doc), color: t.c.text3))
          : ExcludeSemantics(child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: MpSpace.s2, vertical: MpSpace.s1),
              child: LayoutBuilder(builder: (context, box) {
                final hasBackground = backdrop != SlideBackdrop.none;
                final size = words ?? MpFont.fsTile * t.textScale;
                final style = t.words(size / t.textScale, strong: words != null && size > 16 * t.textScale).copyWith(
                  color: hasBackground ? const Color(0xffffffff) : muted ? t.c.text3 : t.c.text1,
                  shadows: !hasBackground ? null : const [Shadow(color: Color(0xff000000), blurRadius: 2)],
                );
                final line = MediaQuery.textScalerOf(context).scale(style.fontSize!) * style.height!;
                final lines = math.max(1, (box.maxHeight / line).floor());
                return previewText(text, (visible) {
                  final caption = MpTooltip(
                    onlyWhenClipped: true,
                    message: visible,
                    child: multi ? Text.rich(TextSpan(children: [
                      for (final (i, words) in visible.split('\n').indexed)
                        TextSpan(text: '${i == 0 ? '' : '\n'}$words', style: t.words(size / t.textScale, strong: i % languages == 0)
                            .copyWith(color: i % languages == 0 ? style.color : style.color!.withValues(alpha: .82))),
                    ]), textAlign: TextAlign.center, maxLines: lines, overflow: TextOverflow.ellipsis, style: style)
                        : Text(visible, textAlign: TextAlign.center, maxLines: lines, overflow: TextOverflow.ellipsis, style: style),
                  );
                  // Imported media can contain its own lettering. Shield only
                  // the operator's words without changing the line breaks.
                  return Center(child: backdrop != SlideBackdrop.media ? caption : DecoratedBox(
                    decoration: const BoxDecoration(
                      borderRadius: BorderRadius.all(Radius.circular(MpRadius.control)),
                      boxShadow: [BoxShadow(color: Color(0xe6000000), spreadRadius: 5, blurRadius: 4)],
                    ),
                    child: caption,
                  ));
                });
              }),
            ));
    return background?.call(content, text.isNotEmpty) ?? content(SlideBackdrop.none);
  }
}

/// The one card of the app (layout v2), in Live (a click puts it on air) and in Edit (a click opens it
/// in the inspector): a 16:9 picture with its LIVE or NEXT tag, an optional group colour bar, and a
/// caption, one line (number and group) or two (name and what it is). The tally frame is drawn
/// outside with a 2 px gap; selection is the grey fill with its border, never blue.
class MpCard extends StatelessWidget {
  const MpCard({
    super.key,
    required this.picture,
    required this.title,
    this.subtitle = '',
    this.bar,
    this.twoLines = false,
    this.subtitleLines = 2,
    this.tally = Tally.none,
    this.mark,
    this.selected = false,
    this.selecting = false,
    this.skipped = false,
    this.changes,
    this.corner,
    this.hoverAction,
    this.onPressed,
    this.focusNode,
    this.semanticLabel,
    this.pictureHeight,
  });

  final Widget picture;
  final double? pictureHeight;
  final String title, subtitle;

  /// The group colour under the picture (slides); none for item cards.
  final Color? bar;

  /// Name over a quiet line (Edit's item cards) instead of one caption line.
  final bool twoLines;
  final Tally tally;
  final bool selected, skipped, selecting;

  /// Small marks at the end of the caption (a slide's change badges).
  final Widget? changes;

  /// Persistent information such as the selection state or a template lock.
  final Widget? corner;
  final Widget? hoverAction;
  final VoidCallback? onPressed;
  final FocusNode? focusNode;
  final int subtitleLines;
  /// What the tag says in place of the state of the card.
  final String? mark;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final covered = tally == Tally.live && Standby.of(context) != null;
    final (frame, width) = switch (tally) {
      Tally.live => (covered ? t.c.warn : t.c.live, 3.0),
      Tally.next => (t.c.next, 2.0),
      Tally.sent => (t.c.text2, 2.0),
      Tally.revised => (t.c.warn, 2.0),
      _ => (null, 0.0),
    };
    final tag = switch (tally) {
      Tally.live => const OnAirTag(),
      Tally.next => Tag(mark ?? s.next, kind: TagKind.next),
      Tally.sent => Tag(s.liveSending),
      Tally.cleared => Tag(s.cleared),
      Tally.revised => Tag(s.slideNewPage, kind: TagKind.warn),
      Tally.none => mark == null ? null : Tag(mark!),
    };
    // Pressable already announces the caption. Keep the tooltip visual and
    // leave any independent actions in the same row accessible.
    final number = ExcludeSemantics(child: MpTooltip(message: title, onlyWhenClipped: true, child: Text(
      title, maxLines: 1, overflow: TextOverflow.ellipsis,
      style: t.label.copyWith(color: t.c.text1, fontFeatures: const [FontFeature.tabularFigures()]),
    )));
    Widget image(PressState state) => Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: skipped && tally == Tally.none ? t.c.bgPanel : t.c.bgMat),
        Opacity(opacity: skipped && tally == Tally.none ? 0.56 : 1.0, child: picture),
        if (bar != null && !twoLines && !t.highContrast)
          Positioned(
            left: 0, right: 0, top: 0,
            child: Container(height: 2.5, color: bar!.withValues(alpha: skipped ? 0.35 : 0.78)),
          ),
        if (covered || tally == Tally.cleared) CustomPaint(painter: _Hatch(t.c.text4)),
        if (tag != null && twoLines)
          Positioned(
            left: MpSpace.s0,
            top: MpSpace.s0,
            child: tag,
          ),
        if (corner != null) Positioned(right: MpSpace.s0, top: MpSpace.s0, child: corner!),
        if (hoverAction != null && state.revealsActions(selected))
          Positioned(right: MpSpace.s0, top: MpSpace.s0, child: hoverAction!),
      ],
    );
    final label = semanticLabel ?? [title, subtitle].where((x) => x.isNotEmpty).join(', ');
    final numericSub = bar == null && subtitle.isNotEmpty && RegExp(r'^\d').hasMatch(subtitle);
    return Pressable(
      onPressed: onPressed,
      focusNode: focusNode,
      revealOnHover: twoLines,
      semanticLabel: skipped ? '$label. ${s.slideSkipped}' : label,
      selected: selected || !selecting && tally == Tally.live,
      builder: (context, st) => FocusRing(
        show: st.focused,
        radius: MpRadius.card,
        gap: frame != null ? 0 : 1,
        child: CustomPaint(
          foregroundPainter: frame == null ? null : _FramePainter(frame, width),
          child: AnimatedContainer(
            // Only pointer feedback interpolates. The tally frame and tag are immediate.
            duration: st.pressed ? Duration.zero : t.dur(MpMotion.durPress),
            curve: MpMotion.easeOut,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: st.pressed ? t.c.bgControlPress : bar != null && !t.highContrast
                  ? MpPartMark.fill(bar!, selected ? t.c.select : t.c.bgRaised, hovered: st.hovered)
                  : selected ? t.c.select : st.hovered ? t.rowHover : t.c.bgRaised,
              border: Border.all(color: st.pressed ? t.c.text2 : selected || st.hovered ? t.c.selectStroke
                  : skipped && tally == Tally.none ? t.c.strokeSubtle
                  : t.highContrast ? t.c.stroke : const Color(0x00000000)),
              borderRadius: BorderRadius.circular(MpRadius.card),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if ((twoLines, pictureHeight) case (true, final height?))
                  // A fixed grid cell can need a second line for both the file
                  // name and status. Give the caption room before sizing its art.
                  Flexible(child: SizedBox(height: height, width: double.infinity, child: image(st)))
                else if (pictureHeight case final height?) SizedBox(height: height, width: double.infinity, child: image(st))
                else AspectRatio(aspectRatio: 16 / 9, child: image(st)),
                SizedBox(
                  height: twoLines ? null : t.height(28),
                  child: Padding(
                    padding: twoLines
                        ? const EdgeInsets.fromLTRB(MpSpace.s1, MpSpace.s0, MpSpace.s1, 6)
                        : const EdgeInsets.symmetric(horizontal: MpSpace.s1),
                    child: twoLines
                        // Pressable already names the card and its subtitle.
                        ? ExcludeSemantics(child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              MpTooltip(onlyWhenClipped: true, message: title, child: Text(title, style: selected ? t.bodyStrong : t.body, maxLines: 2, overflow: TextOverflow.ellipsis)),
                              MpTooltip(onlyWhenClipped: true, message: subtitle, child: Text(subtitle, style: t.caption, maxLines: subtitleLines, overflow: TextOverflow.ellipsis)),
                            ],
                          ))
                        : Row(
                            children: [
                              if (title.length <= 4) number else Expanded(flex: 2, child: number),
                              const SizedBox(width: MpSpace.s1),
                              if (bar != null) ...[
                                MpPartMark(bar!),
                                const SizedBox(width: MpSpace.s0),
                              ] else if (numericSub) ...[
                                Text('·', style: t.caption.copyWith(color: t.c.text4)),
                                const SizedBox(width: MpSpace.s0),
                              ],
                              Expanded(flex: 4, child: ExcludeSemantics(child:
                                MpTooltip(message: subtitle, onlyWhenClipped: true, child:
                                  Text(subtitle, style: t.caption, maxLines: 1, overflow: TextOverflow.ellipsis)))),
                              if (changes != null)
                                Expanded(flex: 3, child: Padding(padding: const EdgeInsets.only(left: MpSpace.s0),
                                  child: Align(alignment: Alignment.centerRight, child: changes))),
                              if (skipped && tag == null) ...[
                                const SizedBox(width: MpSpace.s0),
                                MpTooltip(message: s.slideSkipped, excludeFromSemantics: true,
                                  child: MpIcon(MpIcons.eyeOff, size: 16, color: t.c.text2)),
                              ],
                              if (tag != null) ...[const SizedBox(width: MpSpace.s0), ExcludeSemantics(child: tag)],
                            ],
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Keep the tally and cue name readable. A narrow caption still shows which
/// screens change. The tooltip and the slide's accessible name list every effect.
class _SlideChanges extends StatelessWidget {
  const _SlideChanges(this.badges);
  final List<Badge> badges;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return LayoutBuilder(builder: (context, box) {
      final first = badges.first;
      final pair = badges.length == 2;
      final shared = pair && first.text == badges.last.text;
      final words = badges.length == 1 || shared ? first.text : badges.length > 2 ? '+${badges.length - 1}' : '';
      final icons = pair && box.maxWidth >= 32 ? 2 : 1;
      return Row(mainAxisSize: MainAxisSize.min, children: [
        if (box.maxWidth >= 14)
          MpIcon(first.icon, size: 14, color: first.icon == MpIcons.warn ? t.c.warn : t.c.text2),
        if (icons == 2) ...[
          const SizedBox(width: MpSpace.s0),
          MpIcon(badges.last.icon, size: 14, color: t.c.text2),
        ],
        if (words.isNotEmpty && box.maxWidth >= icons * 18 + 20 * t.textScale) ...[
          const SizedBox(width: MpSpace.s0),
          Flexible(child: Text(words, style: t.caption, maxLines: 1, overflow: TextOverflow.ellipsis, semanticsLabel: '')),
        ],
      ]);
    });
  }
}

/// The tally frame, outside the tile with a 2 px gap in the panel colour, so its contrast is measured
/// against the pane, never against the slide picture.
class _FramePainter extends CustomPainter {
  _FramePainter(this.color, this.width);
  final Color color;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    final out = 2 + width / 2;
    canvas.drawRRect(
      RRect.fromRectAndRadius((Offset.zero & size).inflate(out), Radius.circular(MpRadius.card + out)),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width,
    );
  }

  @override
  bool shouldRepaint(_FramePainter old) => old.color != color || old.width != width;
}

class _Hatch extends CustomPainter {
  _Hatch(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color.withValues(alpha: 0.5)
      ..strokeWidth = 1;
    for (var x = -size.height; x < size.width; x += 10) {
      canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), p);
    }
  }

  @override
  bool shouldRepaint(_Hatch old) => old.color != color;
}

/// Badges for slides that change the look, stage layout or background, or switch on a prop, compared
/// with the state the slides before it leave (the church's slides nearly all carry a look action, so
/// only changes are worth a badge: dark cockpit).
/// A stage-only slide (shows on stage screens while the audience keeps its slide) and a slide that runs
/// a clear group ("Clear All": background, props and audio) always get a badge.
List<List<Badge>> badgesFor(List<SlideRef> order, {required String stageOnly}) {
  String? look;
  final stage = <String, String>{};
  return [
    for (final s in order)
      [
        for (final a in s.slide.actions)
          if (a.hasAudienceLook() && a.audienceLook != look) (icon: MpIcons.layers, text: look = a.audienceLook)
          else if (a.hasStageLayout() && stage[a.stageLayout.screenId] != a.stageLayout.name)
            (icon: MpIcons.monitor, text: stage[a.stageLayout.screenId] = a.stageLayout.name)
          else if (a.hasMedia() && !a.media.foreground)
            (icon: MpIcons.film, text: '')
          else if (a.hasProp())
            (icon: MpIcons.star, text: a.prop)
          else if (a.hasStageOnly() && a.stageOnly)
            (icon: MpIcons.monitor, text: stageOnly)
          else if (a.hasClearGroup())
            (icon: MpIcons.x, text: a.clearGroup),
      ],
  ];
}
