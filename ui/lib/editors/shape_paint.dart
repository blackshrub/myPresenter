import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../api/pb/api.pb.dart' as pb;
import '../api/pb/api.pbenum.dart';
import 'draw.dart' show modelColor;

/// The shapes the editors offer, in menu order.
const shapeForms = [
  ShapeForm.SHAPE_FORM_RECTANGLE, ShapeForm.SHAPE_FORM_ELLIPSE, ShapeForm.SHAPE_FORM_TRIANGLE,
  ShapeForm.SHAPE_FORM_RIGHT_TRIANGLE, ShapeForm.SHAPE_FORM_DIAMOND, ShapeForm.SHAPE_FORM_POLYGON,
  ShapeForm.SHAPE_FORM_STAR, ShapeForm.SHAPE_FORM_ARROW, ShapeForm.SHAPE_FORM_DOUBLE_ARROW,
  ShapeForm.SHAPE_FORM_CHEVRON, ShapeForm.SHAPE_FORM_CROSS, ShapeForm.SHAPE_FORM_HEART,
  ShapeForm.SHAPE_FORM_BUBBLE, ShapeForm.SHAPE_FORM_LINE,
];

/// The shapes Add element offers. The others are in each shape's Shape menu: the ready-made
/// elements replace most hand-drawn plates.
const addShapeForms = [ShapeForm.SHAPE_FORM_RECTANGLE, ShapeForm.SHAPE_FORM_ELLIPSE, ShapeForm.SHAPE_FORM_LINE, ShapeForm.SHAPE_FORM_ARROW];

int _sides(int points, int fallback) => points == 0 ? fallback : points.clamp(3, 12);

/// The form's outline in a box of [size]; a line runs across its middle. The core draws the same
/// geometry (core/src/shapes.rs): change both together.
Path shapePath(pb.ShapeStyle s, Size size) {
  final w = math.max(size.width, 1.0), h = math.max(size.height, 1.0);
  final path = Path();
  void poly(List<(double, double)> points) {
    path.moveTo(points.first.$1 * w, points.first.$2 * h);
    for (final p in points.skip(1)) { path.lineTo(p.$1 * w, p.$2 * h); }
    path.close();
  }
  final cx = w / 2, cy = h / 2;
  void ring(int n, double? inner) {
    final steps = inner == null ? n : n * 2;
    for (var i = 0; i < steps; i++) {
      final a = i / steps * math.pi * 2 - math.pi / 2;
      final r = i.isOdd ? (inner ?? 1) : 1.0;
      final x = cx + cx * r * math.cos(a), y = cy + cy * r * math.sin(a);
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    path.close();
  }
  switch (s.form) {
    case ShapeForm.SHAPE_FORM_ELLIPSE:
      path.addOval(Rect.fromLTWH(0, 0, w, h));
    case ShapeForm.SHAPE_FORM_TRIANGLE:
      poly([(.5, 0), (1, 1), (0, 1)]);
    case ShapeForm.SHAPE_FORM_RIGHT_TRIANGLE:
      poly([(0, 0), (1, 1), (0, 1)]);
    case ShapeForm.SHAPE_FORM_DIAMOND:
      poly([(.5, 0), (1, .5), (.5, 1), (0, .5)]);
    case ShapeForm.SHAPE_FORM_POLYGON:
      ring(_sides(s.points, 6), null);
    case ShapeForm.SHAPE_FORM_STAR:
      ring(_sides(s.points, 5), s.inner > 0 ? s.inner.clamp(.05, 1.0) : .45);
    case ShapeForm.SHAPE_FORM_ARROW:
      final head = math.min(.45 * w, h) / w;
      poly([(0, .25), (1 - head, .25), (1 - head, 0), (1, .5), (1 - head, 1), (1 - head, .75), (0, .75)]);
    case ShapeForm.SHAPE_FORM_DOUBLE_ARROW:
      final head = math.min(.3 * w, h) / w;
      poly([(0, .5), (head, 0), (head, .25), (1 - head, .25), (1 - head, 0), (1, .5), (1 - head, 1), (1 - head, .75),
        (head, .75), (head, 1)]);
    case ShapeForm.SHAPE_FORM_CHEVRON:
      final d = math.min(.4 * w, .5 * h) / w;
      poly([(0, 0), (1 - d, 0), (1, .5), (1 - d, 1), (0, 1), (d, .5)]);
    case ShapeForm.SHAPE_FORM_CROSS:
      final t = math.min(w, h) / 6;
      final a = (cx - t) / w, b = (cx + t) / w, c = (cy - t) / h, d = (cy + t) / h;
      poly([(a, 0), (b, 0), (b, c), (1, c), (1, d), (b, d), (b, 1), (a, 1), (a, d), (0, d), (0, c), (a, c)]);
    case ShapeForm.SHAPE_FORM_HEART:
      const curves = [
        [(.15, .75), (0.0, .55), (0.0, .3)], [(0.0, .1), (.15, 0.0), (.27, 0.0)],
        [(.4, 0.0), (.5, .1), (.5, .2)], [(.5, .1), (.6, 0.0), (.73, 0.0)],
        [(.85, 0.0), (1.0, .1), (1.0, .3)], [(1.0, .55), (.85, .75), (.5, 1.0)],
      ];
      path.moveTo(.5 * w, h);
      for (final [a, b, c] in curves) { path.cubicTo(a.$1 * w, a.$2 * h, b.$1 * w, b.$2 * h, c.$1 * w, c.$2 * h); }
      path.close();
    case ShapeForm.SHAPE_FORM_BUBBLE:
      _rounded(path, w, h, h * .8, s.radius);
    case ShapeForm.SHAPE_FORM_LINE:
      path..moveTo(0, cy)..lineTo(w, cy);
    default:
      _rounded(path, w, h, h, s.radius);
  }
  return path;
}

void _rounded(Path path, double w, double h, double body, double radius) {
  final tail = body < h;
  final r = [math.max(radius, 0.0), w / 2, body / 2, if (tail) w * .2].reduce(math.min);
  final k = r * .447715;
  path..moveTo(r, 0)..lineTo(w - r, 0)..cubicTo(w - k, 0, w, k, w, r)
    ..lineTo(w, body - r)..cubicTo(w, body - k, w - k, body, w - r, body);
  if (tail) path..lineTo(w * .35, body)..lineTo(w * .12, h)..lineTo(w * .2, body);
  path..lineTo(r, body)..cubicTo(k, body, 0, body - k, 0, body - r)..lineTo(0, r)..cubicTo(0, k, k, 0, r, 0)..close();
}

/// How far a shape element is turned about its middle, in radians. Text and pictures never turn.
double shapeTurn(pb.Element e) => e.hasShape() ? e.shape.style.rotation * math.pi / 180 : 0;

/// A styled shape filling its box: the editors' stand-in for the core's picture of it. Effects
/// that reach outside the box (outline, shadow, rotation) are drawn past its edges.
class DrawShape extends StatelessWidget {
  const DrawShape(this.shape, {super.key});
  final pb.Shape shape;

  @override
  Widget build(BuildContext context) {
    // a colour block without a style stays a plain box, as the booth draws it
    if (!shape.hasStyle()) return ColoredBox(color: modelColor(shape.color, const Color(0x00000000)));
    final s = shape.style;
    final opacity = s.hasOpacity() ? s.opacity.clamp(0.0, 1.0) : 1.0;
    Widget child = CustomPaint(painter: ShapePainter(shape), child: const SizedBox.expand());
    if (s.blur > 0) child = ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: s.blur, sigmaY: s.blur), child: child);
    if (opacity < 1) child = Opacity(opacity: opacity, child: child);
    return child;
  }
}

class ShapePainter extends CustomPainter {
  const ShapePainter(this.shape);
  final pb.Shape shape;

  @override
  void paint(Canvas canvas, Size size) {
    final s = shape.style;
    final line = s.form == ShapeForm.SHAPE_FORM_LINE;
    final path = shapePath(s, size);
    final box = Offset.zero & size;
    // turn and mirror about the centre, as the core does
    void place() => canvas
      ..translate(size.width / 2, size.height / 2)
      ..rotate(s.rotation * math.pi / 180)
      ..scale(s.flipX ? -1 : 1, s.flipY ? -1 : 1)
      ..translate(-size.width / 2, -size.height / 2);
    final color = modelColor(shape.color, const Color(0x00000000));
    Paint fill() {
      final paint = Paint()..color = color;
      if (!s.hasGradient()) return paint;
      final end = modelColor(s.gradient.color, color);
      if (s.gradient.radial) {
        final ellipse = Float64List.fromList([size.width / 2, 0, 0, 0, 0, size.height / 2, 0, 0, 0, 0, 1, 0,
          size.width / 2, size.height / 2, 0, 1]);
        return paint..shader = ui.Gradient.radial(Offset.zero, 1, [color, end], null, TileMode.clamp, ellipse);
      }
      final a = s.gradient.angle * math.pi / 180;
      final d = Offset(math.cos(a), math.sin(a));
      final half = (size.width * d.dx.abs() + size.height * d.dy.abs()) / 2;
      return paint..shader = ui.Gradient.linear(box.center - d * half, box.center + d * half, [color, end]);
    }
    final width = line ? size.height : s.hasOutline() ? s.outline.width : 0.0;
    Paint pen(Paint base) => base
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = s.dash == Dash.DASH_DOTTED ? StrokeCap.round : StrokeCap.butt;
    final outline = width <= 0 ? null : _dashed(path, s.dash, width);
    if (s.hasShadow()) {
      final shade = modelColor(s.shadow.color, const Color(0x80000000));
      final soft = s.shadow.blur > 0 ? MaskFilter.blur(BlurStyle.normal, s.shadow.blur / 2) : null;
      canvas.save();
      // the offset is on the screen, whatever the shape's turn
      canvas.translate(s.shadow.offset.elementAtOrNull(0) ?? 0, s.shadow.offset.elementAtOrNull(1) ?? 0);
      place();
      if (!s.noFill && !line) canvas.drawPath(path, Paint()..color = shade..maskFilter = soft);
      if (outline != null) canvas.drawPath(outline, pen(Paint()..color = shade..maskFilter = soft));
      canvas.restore();
    }
    canvas.save();
    place();
    if (!s.noFill && !line) canvas.drawPath(path, fill());
    if (outline != null) {
      canvas.drawPath(outline, pen(line ? fill() : (Paint()..color = modelColor(s.outline.color, const Color(0xff000000)))));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(ShapePainter old) => old.shape != shape;
}

/// The path cut into dashes (three widths on, two off) or dots (round caps two widths apart).
Path _dashed(Path path, Dash dash, double width) {
  if (dash == Dash.DASH_SOLID) return path;
  final (on, off) = dash == Dash.DASH_DOTTED ? (0.0, width * 2) : (width * 3, width * 2);
  final out = Path();
  for (final metric in path.computeMetrics()) {
    for (var at = 0.0; at < metric.length; at += on + off) {
      out.addPath(metric.extractPath(at, math.min(at + math.max(on, .01), metric.length)), Offset.zero);
    }
  }
  return out;
}
