import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart' hide Element;

import '../api/pb/api.pb.dart' hide Align, Image;
import '../api/pb/api.pb.dart' as pb show Align;
import '../design/theme.dart';
import '../state/slides.dart';
import 'shape_paint.dart';

// Slide elements drawn by Flutter for the editors' canvases and thumbnails, as the renderer draws them
// (core/src/slides.rs): text in its box with shrink to fit, capitals, an outline outside the glyphs,
// the band of a restyled screen; pictures; shapes. Coordinates are slide pixels.

Rect rectOf(List<double> r) => r.length == 4 ? Rect.fromLTWH(r[0], r[1], r[2], r[3]) : Rect.zero;
List<double> listOf(Rect r) => [r.left, r.top, r.width, r.height];

/// A model colour (sRGB floats, RGBA).
Color modelColor(List<double> c, [Color fallback = const Color(0xFFFFFFFF)]) =>
    c.length >= 3 ? Color.from(alpha: c.length > 3 ? c[3] : 1, red: c[0], green: c[1], blue: c[2]) : fallback;
List<double> colorList(Color c) => [c.r, c.g, c.b, c.a];

/// "#ffe4c4" for a model colour, and back (null when not a 6-digit hex colour).
String hexOf(List<double> c) =>
    '#${[for (final v in c.take(3)) (v.clamp(0.0, 1.0) * 255).round().toRadixString(16).padLeft(2, '0')].join()}';
List<double>? colorOfHex(String s) {
  final m = RegExp(r'^#?([0-9a-fA-F]{6})$').firstMatch(s.trim());
  if (m == null) return null;
  final v = int.parse(m.group(1)!, radix: 16);
  return [(v >> 16 & 255) / 255, (v >> 8 & 255) / 255, (v & 255) / 255, 1];
}

/// ProPresenter stores a family ("Gill Sans MT") or a PostScript name ("GillSansMT-Bold"): the family,
/// and the bold and italic the name implies (core::slides::font_family).
({String family, bool bold, bool italic}) fontFamily(String name) {
  if (name.isEmpty || name.contains(' ')) return (family: name.split(',').first.trim(), bold: false, italic: false);
  final dash = name.indexOf('-');
  final base = dash < 0 ? name : name.substring(0, dash), style = dash < 0 ? '' : name.substring(dash + 1);
  final words = <String>[];
  bool up(String c) => c.toUpperCase() == c && c.toLowerCase() != c;
  bool low(String c) => c.toLowerCase() == c && c.toUpperCase() != c;
  for (var i = 0; i < base.length; i++) {
    final c = base[i];
    final starts = i > 0 && up(c) && (low(base[i - 1]) || (i + 1 < base.length && low(base[i + 1]) && up(base[i - 1])));
    if (i == 0 || starts) words.add('');
    words[words.length - 1] += c;
  }
  return (
    family: words.join(' '),
    bold: ['Bold', 'Black', 'Heavy', 'Semibold', 'Demi'].any(style.contains),
    italic: style.contains('Italic') || style.contains('Oblique'),
  );
}

/// A font as the editors list it: "Gill Sans MT Bold", "Segoe UI Variable Display".
String fontLabel(String name) {
  final f = fontFamily(name);
  // "Newsreader 72pt" is Newsreader drawn for large text and "Times New Roman PSMT" is a PostScript name of
  // Times New Roman: neither suffix is part of the name the operator knows.
  return [f.family.replaceFirst(RegExp(r' ?\d+pt$| ?PS ?MT$| PS$'), ''), if (f.bold) 'Bold', if (f.italic) 'Italic'].join(' ');
}

/// The main text box of a theme or slide: its largest text box.
int mainText(List<Element> els) {
  var best = -1;
  var area = -1.0;
  for (final (i, e) in els.indexed) {
    if (!e.hasText()) continue;
    final r = rectOf(e.text.rect);
    if (r.width * r.height > area) (best, area) = (i, r.width * r.height);
  }
  return best;
}

/// The family Flutter draws a slide font in. Tests point it at their loaded font (the church's fonts
/// are not on the build server).
String Function(String family) drawFamily = (f) {
  ensureCuratedFont(f);
  return f;
};

Alignment textAlignment(TextBox box) => Alignment(
  switch (box.align) {
    pb.Align.ALIGN_LEFT => -1.0,
    pb.Align.ALIGN_RIGHT => 1.0,
    _ => 0.0,
  },
  switch (box.valign) {
    VAlign.V_ALIGN_TOP => -1.0,
    VAlign.V_ALIGN_BOTTOM => 1.0,
    _ => 0.0,
  },
);

// Same line heights and inter-pair gap as the booth's lyric_rows.
double lyricBlockHeight(LyricStyle main, LyricStyle other, int translations, int pairs) {
  final gap = main.size * .22;
  return (main.size + other.size * translations) * 1.35 * pairs + gap * (pairs - 1);
}

/// A text background of [kind] with the colour and corners it starts with, for text of [size].
/// An unset colour is the booth's default (api/src/convert.rs band_back).
Band defaultBand(BandKind kind, double size) => switch (kind) {
  BandKind.BAND_KIND_SOLID => Band(kind: kind, color: const [0, 0, 0, .7]),
  BandKind.BAND_KIND_RIBBON => Band(kind: kind, color: const [0, 0, 0, .85], radius: (size * .2).roundToDouble()),
  BandKind.BAND_KIND_GLASS => Band(kind: kind, color: const [.063, .075, .11, .5], radius: (size * .45).roundToDouble()),
  _ => Band(kind: kind),
};

/// The colour the booth draws [b] in.
List<double> bandColour(Band b) => b.color.length == 4 ? b.color : switch (b.kind) {
  BandKind.BAND_KIND_SOLID => const [0, 0, 0, .85],
  BandKind.BAND_KIND_RIBBON => const [0, 0, 0, .85],
  BandKind.BAND_KIND_GLASS => const [.063, .075, .11, .5],
  _ => const [0, 0, 0, .55],
};

/// The booth's padding at the sides and at top and bottom when [b] sets none, in text sizes
/// (renderer BandMode::padding).
List<double> bandPadding(BandKind kind) => switch (kind) {
  BandKind.BAND_KIND_RIBBON => const [.4, .14],
  BandKind.BAND_KIND_GLASS => const [1, .6],
  _ => const [.6, .35],
};

/// [b] in another style: a colour or corner still at the old style's start takes the new
/// style's; one the operator changed stays.
Band switchBand(Band b, BandKind kind, double size) {
  final from = defaultBand(b.kind, size), to = defaultBand(kind, size);
  final next = b.deepCopy()..kind = kind;
  final colour = bandColour(b), start = bandColour(from);
  if (List.generate(4, (i) => (colour[i] - start[i]).abs() < 1e-3).every((same) => same)) {
    next.color..clear()..addAll(to.color);
  }
  if (b.radius == from.radius) next.radius = to.radius;
  return next;
}

/// These are the defaults used by core::slides::lyric_rows on older presets.
LyricStyle lyricStyleFor(ScreenDesign? design, bool translation) {
  if (translation) {
    return design?.hasLyricTranslation() == true ? design!.lyricTranslation :
        LyricStyle(font: 'Noto Sans', size: 70, color: [.95, .84, .62, 1]);
  }
  return design?.hasLyricMain() == true ? design!.lyricMain :
      LyricStyle(font: 'Noto Sans', size: 96, color: [1, 1, 1, 1], bold: true);
}

/// Local text fallback while the authoritative image from the booth is unavailable.
class LyricSample extends StatelessWidget {
  const LyricSample({super.key, required this.ref, this.design, this.frame, this.band});
  final SlideRef ref;
  final ScreenDesign? design;
  final TextBox? frame;
  /// The preset's text background, behind the lines.
  final Band? band;

  @override
  Widget build(BuildContext context) {
    final content = ref.text;
    ensureEditorFont(content);
    final words = content.split('\n');
    final count = ref.slide.lyricLanguages.translations.length + 1;
    final main = lyricStyleFor(design, false);
    final other = lyricStyleFor(design, true);
    final box = frame;
    final align = box == null ? Alignment.center : textAlignment(box);
    final native = box == null ? const Rect.fromLTWH(0, 0, 1860, 1000) : rectOf(box.rect);
    final side = Alignment(align.x, 0);
    final gap = main.size * .22;
    // the preset may put each main line under its translations
    int at(int j, int n) => design?.translationAbove == true ? (j + 1) % n : j;
    final height = lyricBlockHeight(main, other, count - 1, (words.length / count).ceil());
    final scale = height > 0 ? math.min(1.0, native.height / height) : 1.0;
    final ribbon = band?.kind == BandKind.BAND_KIND_RIBBON ? (Paint()..color = modelColor(bandColour(band!))) : null;
    Widget line(String words, LyricStyle style) {
      final family = fontFamily(style.font);
      // each line as wide as its words, so a text background hugs them
      return Padding(padding: EdgeInsets.symmetric(vertical: style.size * scale * .1),
        child: ConstrainedBox(constraints: BoxConstraints(maxWidth: native.width), child: FittedBox(fit: BoxFit.scaleDown, child: Text(
          style.allCaps ? words.toUpperCase() : words, softWrap: false, textScaler: TextScaler.noScaling,
          style: TextStyle(fontFamily: drawFamily(family.family), fontFamilyFallback: displayFontFallback,
            fontSize: style.size * scale, height: 1.15, color: modelColor(style.color), background: ribbon,
            fontWeight: style.bold || family.bold ? FontWeight.bold : FontWeight.normal,
            fontStyle: style.italic || family.italic ? FontStyle.italic : FontStyle.normal)))));
    }
    final rows = FittedBox(child: SizedBox(width: native.width, height: native.height,
      // the background's padding may need a little more room than the lines
      child: Align(alignment: align, child: FittedBox(fit: BoxFit.scaleDown, child: boxBand(band, main.size * scale, Column(mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: side.x < 0 ? CrossAxisAlignment.start : side.x > 0 ? CrossAxisAlignment.end : CrossAxisAlignment.center, children: [
        for (var g = 0; g < words.length; g += count) ...[
          if (g > 0) SizedBox(height: gap * scale),
          for (var j = 0, n = math.min(count, words.length - g); j < n; j++)
            line(words[g + at(j, n)], at(j, n) == 0 ? main : other),
        ],
      ]))))));
    return box != null ? rows : ClipRRect(borderRadius: BorderRadius.circular(MpRadius.control),
      child: ColoredBox(color: const Color(0xff17191d), child: Padding(padding: const EdgeInsets.all(MpSpace.s1), child: rows)));
  }
}

/// A box or glass text background around [lines] of [size], until the booth's picture comes; other
/// backgrounds leave [lines] as they are.
Widget boxBand(Band? b, double size, Widget lines) {
  if (b == null || (b.kind != BandKind.BAND_KIND_SOLID && b.kind != BandKind.BAND_KIND_GLASS)) return lines;
  // The booth pads the ink of the lines; a Flutter line box is about 0.15 sizes taller above and below.
  final start = bandPadding(b.kind);
  final pad = b.padding.length == 2 ? b.padding : [size * start[0], size * start[1]];
  return DecoratedBox(
    decoration: BoxDecoration(color: modelColor(bandColour(b)),
      border: b.kind == BandKind.BAND_KIND_GLASS ? Border.all(color: const Color(0x29FFFFFF)) : null,
      borderRadius: b.radius > 0 ? BorderRadius.circular(b.radius) : null),
    child: Padding(padding: EdgeInsets.symmetric(horizontal: pad[0], vertical: (pad[1] - size * 0.15).clamp(0.0, double.infinity)), child: lines),
  );
}

/// Text in its box, drawn as the renderer draws it.
class DrawText extends StatelessWidget {
  const DrawText(this.box, {super.key, this.text, this.band});
  final TextBox box;

  /// The text shown in place of the box's own (a theme box shows the slide's text).
  final String? text;

  /// The text background behind the lines (Band.color, alpha = opacity).
  final Band? band;

  @override
  Widget build(BuildContext context) {
    final f = fontFamily(box.font);
    final body = box.allCaps ? (text ?? box.text).toUpperCase() : (text ?? box.text);
    ensureEditorFont(body);
    final size = box.size > 0 ? box.size : 50.0;
    final align = switch (box.align) {
      pb.Align.ALIGN_LEFT => TextAlign.left,
      pb.Align.ALIGN_RIGHT => TextAlign.right,
      pb.Align.ALIGN_JUSTIFIED => TextAlign.justify,
      _ => TextAlign.center,
    };
    final style = TextStyle(
      fontFamily: drawFamily(f.family),
      fontFamilyFallback: displayFontFallback,
      fontSize: size,
      height: 1.15,
      fontWeight: box.bold || f.bold ? FontWeight.w700 : FontWeight.w400,
      fontStyle: box.italic || f.italic ? FontStyle.italic : FontStyle.normal,
      color: modelColor(box.color),
    );
    final stroke = box.hasStroke() && box.stroke.width > 0 ? box.stroke : null;
    final r = rectOf(box.rect);
    Widget lines = Text(body, textAlign: align, style: style);
    if (stroke != null) {
      // the outline is outside the glyphs: a stroke twice as wide under the fill
      lines = Stack(
        children: [
          Text(
            body,
            textAlign: align,
            style: style.copyWith(
              foreground: Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = stroke.width * 2
                ..strokeJoin = StrokeJoin.round
                ..color = modelColor(stroke.color, const Color(0xFF000000)),
            ),
          ),
          Text(body, textAlign: align, style: style),
        ],
      );
    }
    final b = band;
    if (b != null && b.kind == BandKind.BAND_KIND_RIBBON) {
      // until the booth's picture comes: Flutter's box behind each line, without the booth's padding
      lines = Text(body, textAlign: align, style: style.copyWith(background: Paint()..color = modelColor(bandColour(b))));
    } else {
      lines = boxBand(b, size, lines);
    }
    final alignment = textAlignment(box);
    final fixed = box.scale == TextScale.TEXT_SCALE_FIXED;
    return SizedBox(
      width: r.width,
      height: r.height,
      child: fixed
          ? OverflowBox(
              alignment: alignment,
              // Align the natural line height within the frame, even when the text is shorter.
              minHeight: 0,
              maxHeight: double.infinity,
              child: SizedBox(width: r.width, child: lines),
            )
          : FittedBox(
              fit: BoxFit.scaleDown,
              alignment: alignment,
              child: SizedBox(width: r.width, child: lines),
            ),
    );
  }
}

/// A picture file on this computer; its name in a dark box when the file is not here.
class DrawPicture extends StatelessWidget {
  const DrawPicture(this.path, {super.key, this.opacity = 1});
  final String path;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final fallback = ColoredBox(
      color: const Color(0xFF26262B),
      child: Center(child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          path.split(RegExp(r'[\\/]')).last,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 40, color: const Color(0xFF9A9AA0), fontFamily: MpFont.text.first, fontFamilyFallback: MpFont.text),
        ),
      )),
    );
    return Opacity(
      opacity: opacity.clamp(0.0, 1.0),
      child: kIsWeb || path.isEmpty ? fallback : Image.file(File(path), fit: BoxFit.fill, gaplessPlayback: true,
          errorBuilder: (_, _, _) => fallback),
    );
  }
}

/// One element positioned in slide pixels.
Widget positioned(Element e, {String? text, Band? band, Rect? at}) {
  final (r, child) = switch (e.whichKind()) {
    Element_Kind.text => (rectOf(e.text.rect), DrawText(e.text, text: text, band: band) as Widget),
    Element_Kind.image => (rectOf(e.image.rect), DrawPicture(e.image.path, opacity: e.image.hasOpacity() ? e.image.opacity : 1)),
    Element_Kind.video => (rectOf(e.video.rect), const ColoredBox(color: Color(0xff000000))),
    Element_Kind.shape => (rectOf(e.shape.rect), DrawShape(e.shape)),
    Element_Kind.notSet => (Rect.zero, const SizedBox.shrink()),
  };
  return Positioned.fromRect(rect: at ?? r, child: child);
}

/// A stand-in for a moving background (the renderer draws the real one): dark, a soft glow.
class BackgroundStandIn extends StatelessWidget {
  const BackgroundStandIn({super.key});

  @override
  Widget build(BuildContext context) => const DecoratedBox(
    decoration: BoxDecoration(
      gradient: RadialGradient(
        center: Alignment(-0.1, 0.1),
        radius: 0.9,
        colors: [Color(0xFF3B2E5A), Color(0xFF141226), Color(0xFF07070C)],
        stops: [0, 0.55, 1],
      ),
    ),
  );
}

/// The checkerboard of a keyed output (transparent where nothing is drawn).
class Checker extends StatelessWidget {
  const Checker({super.key});

  @override
  Widget build(BuildContext context) => const CustomPaint(painter: _CheckerPainter(), child: SizedBox.expand());
}

class _CheckerPainter extends CustomPainter {
  const _CheckerPainter();

  @override
  void paint(Canvas canvas, Size size) {
    // A partial cell belongs to the preview, never to the surrounding controls.
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF1C1C20));
    final p = Paint()..color = const Color(0xFF26262B);
    final cell = math.max(size.width / 48, 8.0);
    for (var y = 0; y * cell < size.height; y++) {
      for (var x = y.isEven ? 0 : 1; x * cell < size.width; x += 2) {
        canvas.drawRect(Rect.fromLTWH(x * cell, y * cell, cell, cell), p);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CheckerPainter old) => false;
}

/// The soft band of a lower third (decision E3): dark from above the text to the bottom edge.
Widget softBand(Rect text, double size, Size frame) {
  final top = math.max(0.0, text.top - size * 0.7);
  return Positioned(
    left: 0,
    top: top,
    width: frame.width,
    height: frame.height - top,
    child: const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x00000000), Color(0x9E000000), Color(0xB8000000)],
          stops: [0, 0.4, 1],
        ),
      ),
    ),
  );
}
