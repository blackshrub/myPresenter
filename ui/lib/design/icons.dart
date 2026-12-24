import 'package:flutter/widgets.dart';
import 'package:path_parsing/path_parsing.dart';

import 'theme.dart';

/// 16 px outline icons on a 16 px grid, 1.6 px stroke, round caps (design-system.md, Iconography).
/// Icons are SVG path data, so the
/// Fluent UI System Icons the design recommends drop in the same way when we take them.
enum MpIcons {
  piano('M3 3.5h10a.5.5 0 0 1 .5.5v8a.5.5 0 0 1-.5.5H3a.5.5 0 0 1-.5-.5V4a.5.5 0 0 1 .5-.5z M5.2 3.5v5h2v-5 M8.8 3.5v5h2v-5 M6.2 8.5v4 M9.8 8.5v4'),
  song('M6 12.5V3.5l7-1.5v9 M3 12.5a1.5 1.5 0 1 0 3 0a1.5 1.5 0 1 0-3 0 M10 11a1.5 1.5 0 1 0 3 0a1.5 1.5 0 1 0-3 0'),
  book(
    'M2.5 3.5h4a1.5 1.5 0 0 1 1.5 1.5v8.5a1.5 1.5 0 0 0-1.5-1.5h-4zM13.5 3.5h-4A1.5 1.5 0 0 0 8 5v8.5A1.5 1.5 0 0 1 9.5 12h4z',
  ),
  image('M4 3h8a1.5 1.5 0 0 1 1.5 1.5v7a1.5 1.5 0 0 1-1.5 1.5h-8a1.5 1.5 0 0 1-1.5-1.5v-7a1.5 1.5 0 0 1 1.5-1.5z M5 6.5a1 1 0 1 0 2 0a1 1 0 1 0-2 0 M13.5 10.5l-3-3-6 5.5'),
  doc('M4 2.5h5l3 3v8H4z M9 2.5v3h3M6 8.5h4M6 11h4'),
  film('M4 3h8a1.5 1.5 0 0 1 1.5 1.5v7a1.5 1.5 0 0 1-1.5 1.5h-8a1.5 1.5 0 0 1-1.5-1.5v-7a1.5 1.5 0 0 1 1.5-1.5z M5 3v10M11 3v10'),
  camera('M3 4.5h6.5a1.5 1.5 0 0 1 1.5 1.5v4a1.5 1.5 0 0 1-1.5 1.5H3A1.5 1.5 0 0 1 1.5 10V6A1.5 1.5 0 0 1 3 4.5z M11 7.2l3.5-2v5.6l-3.5-2'),
  segmentMedia('M2.5 4.5h11M2.5 8h11M2.5 11.5h11 M5.5 3v3M10.5 6.5v3M7 10v3'),
  folder('M2 4.5a1 1 0 0 1 1-1h3.2l1.6 1.8H13a1 1 0 0 1 1 1v5.7a1 1 0 0 1-1 1H3a1 1 0 0 1-1-1z'),
  layers('M8 2.5l5.5 3L8 8.5l-5.5-3z M2.5 8.5L8 11.5l5.5-3'),
  pencil('M2.5 13.5l.7-3.6 7.4-7.4a1.55 1.55 0 0 1 2.2 0l.7.7a1.55 1.55 0 0 1 0 2.2l-7.4 7.4z M9.5 3.6l2.9 2.9'),
  link('M6 10l4-4 M5 7L3 9a2.83 2.83 0 0 0 4 4l2-2M7 5l2-2a2.83 2.83 0 0 1 4 4l-2 2'),
  phone('M5 1.5h6a1 1 0 0 1 1 1v11a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1v-11a1 1 0 0 1 1-1 M7 12.3h2'),
  clicker('M6 1.5h4a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2v-9a2 2 0 0 1 2-2 M6.5 6.5L8 5l1.5 1.5 M6.5 9.5L8 11l1.5-1.5'),
  remote('M6 12H3.5A1.5 1.5 0 0 1 2 10.5v-7A1.5 1.5 0 0 1 3.5 2H12a1.5 1.5 0 0 1 1.5 1.5v3 M7.5 7.5l6.5 2.7-2.8 1-1 2.8z'),
  release('M7 2.5H4a1.5 1.5 0 0 0-1.5 1.5v8A1.5 1.5 0 0 0 4 13.5h3 M6.5 8H14 M11 5l3 3-3 3'),
  monitor('M3.5 3h9a1 1 0 0 1 1 1v5.5a1 1 0 0 1-1 1h-9a1 1 0 0 1-1-1v-5.5a1 1 0 0 1 1-1z M6 13.5h4M8 10.5v3'),
  laptop('M4 3.5h8a1 1 0 0 1 1 1v6H3v-6a1 1 0 0 1 1-1z M1.5 12.5h13'),
  star('M8 2.5l1.7 3.6 3.8.4-2.9 2.6.9 3.8L8 11l-3.5 1.9.9-3.8-2.9-2.6 3.8-.4z'),
  sparkle('M7 2.5L8.4 6.6 12.5 8 8.4 9.4 7 13.5 5.6 9.4 1.5 8 5.6 6.6Z M12.5 2.5v4m-2-2h4'),
  play('M5 3.5l7 4.5-7 4.5z'),
  stop('M4.3 3h7.4A1.3 1.3 0 0 1 13 4.3v7.4a1.3 1.3 0 0 1-1.3 1.3H4.3A1.3 1.3 0 0 1 3 11.7V4.3A1.3 1.3 0 0 1 4.3 3Z'),
  pause('M5.5 3.5v9M10.5 3.5v9'),
  clipStart('M3 3.5v9 M12.5 3.5L6 8l6.5 4.5z'),
  clipEnd('M13 3.5v9 M3.5 3.5L10 8l-6.5 4.5z'),
  undo('M6 2.5L2 6l4 3.5 M2 6h7a5 5 0 0 1 5 5v2'),
  redo('M10 2.5L14 6l-4 3.5 M14 6H7a5 5 0 0 0-5 5v2'),
  eye('M1.3 8Q8 -2.5 14.7 8Q8 18.5 1.3 8Z M6 8a2 2 0 1 0 4 0a2 2 0 1 0-4 0'),
  eyeOff('M2 2l12 12 M5 4Q11 1 14.7 8l-2 2.5 M10 12Q5 14 1.3 8L3 5.7 M6 7.5a2 2 0 0 0 2.5 2.5'),
  compare('M8 1.5v13M6 3H2v10h4M10 3h4v10h-4'),
  reset('M3 8a5 5 0 1 0 1.5-3.5 M3 2.5v3h3'),
  x('M4 4l8 8M12 4l-8 8'),
  search('M2.5 7a4.5 4.5 0 1 0 9 0a4.5 4.5 0 1 0-9 0 M10.5 10.5l3 3'),
  zoomIn('M2 6.75a4.75 4.75 0 1 0 9.5 0a4.75 4.75 0 1 0-9.5 0 M10.25 10.25L14 14M4.75 6.75h4M6.75 4.75v4'),
  zoomOut('M2 6.75a4.75 4.75 0 1 0 9.5 0a4.75 4.75 0 1 0-9.5 0 M10.25 10.25L14 14M4.75 6.75h4'),
  enlarge('M9.5 2.5h4v4m0-4L9 7M6.5 13.5h-4v-4m0 4L7 9'),
  warn('M8 2.5l6 10.5H2z M8 6.5v3M8 11.5v.01'),
  err('M2.5 8a5.5 5.5 0 1 0 11 0a5.5 5.5 0 1 0-11 0 M6 6l4 4M10 6l-4 4'),
  check('M3.5 8.5l3 3 6-6.5'),
  box('M3 3h10v10H3z'),
  checkedBox('M3 3h10v10H3zM5 8l2 2 4-4'),
  header('M3 5h10M3 8h7M3 11h10'),
  chat('M3 3.5h10v7H7l-3 2.5v-2.5H3z'),
  gear(
    'M6.7 1.5h2.6l.4 1.8 1.5.9 1.8-.6 1.3 2.3-1.4 1.3v1.6l1.4 1.3-1.3 2.3-1.8-.6-1.5.9-.4 1.8H6.7l-.4-1.8-1.5-.9-1.8.6-1.3-2.3 1.4-1.3V7.2L1.7 5.9 3 3.6l1.8.6 1.5-.9z M5.8 8a2.2 2.2 0 1 0 4.4 0a2.2 2.2 0 1 0-4.4 0',
  ),
  keyboard('M3 4h10a1.5 1.5 0 0 1 1.5 1.5v5a1.5 1.5 0 0 1-1.5 1.5h-10a1.5 1.5 0 0 1-1.5-1.5v-5a1.5 1.5 0 0 1 1.5-1.5z M4 7h.01M6.5 7h.01M9 7h.01M11.5 7h.01M5 9.5h6'),
  list('M5.5 4h8M5.5 8h8M5.5 12h8M2.5 4h.01M2.5 8h.01M2.5 12h.01'),
  grid('M2.5 2.5h4v4h-4zM9.5 2.5h4v4h-4zM2.5 9.5h4v4h-4zM9.5 9.5h4v4h-4z'),
  more('M3 8h.01M8 8h.01M13 8h.01'),
  plus('M8 3v10M3 8h10'),
  left('M10 3.5L5.5 8l4.5 4.5'),
  right('M6 3.5L10.5 8 6 12.5'),
  grip('M6 4h.01M10 4h.01M6 8h.01M10 8h.01M6 12h.01M10 12h.01'),
  chevron('M4.5 6.5l3.5 3.5 3.5-3.5'),
  // the arrow keys in key caps: the UI fonts on some systems have no arrow glyphs
  arrowUp('M8 13V3.5M4.5 7l3.5-3.5L11.5 7'),
  upload('M8 10V2.8M5 5.8l3-3 3 3M3 10.5v2.7h10v-2.7'),
  download('M8 2v8M4.8 6.8L8 10l3.2-3.2M2 10v2.2c0 1 .8 1.8 1.8 1.8h8.4c1 0 1.8-.8 1.8-1.8V10'),
  arrowDown('M8 3v9.5M4.5 9l3.5 3.5L11.5 9'),
  arrowLeft('M13 8H3.5M7 4.5L3.5 8 7 11.5'),
  arrowRight('M3 8h9.5M9 4.5l3.5 3.5L9 11.5'),
  help('M2.5 8a5.5 5.5 0 1 0 11 0a5.5 5.5 0 1 0-11 0 M6.3 6.4a1.75 1.75 0 1 1 2.5 1.6c-.5.25-.8.6-.8 1.1v.4 M8 11.4v.01'),
  lock('M4.5 7.5h7v6h-7z M6 7.5V5.5a2 2 0 0 1 4 0v2'),
  dot('M5 8a3 3 0 1 0 6 0a3 3 0 1 0-6 0', fill: true),
  // the editors
  alignLeft('M2.5 2v12 M4.5 4h8v3h-8z M4.5 9h5v3h-5z'),
  alignCentre('M8 2v12 M3.5 4h9v3h-9z M5 9h6v3h-6z'),
  alignRight('M13.5 2v12 M3.5 4h8v3h-8z M6.5 9h5v3h-5z'),
  alignTop('M2 2.5h12 M4 4.5h3v8h-3z M9 4.5h3v5h-3z'),
  alignMiddle('M2 8h12 M4 3.5h3v9h-3z M9 5h3v6h-3z'),
  alignBottom('M2 13.5h12 M4 3.5h3v8h-3z M9 6.5h3v5h-3z'),
  forward('M2.5 2.5h7v7h-7z M6.5 9.5v4h7v-7h-4'),
  backward('M6.5 6.5h7v7h-7z M9.5 6.5v-4h-7v7h4'),
  trash('M3 4.5h10M6.5 4.5V3h3v1.5M4.5 4.5l.5 9h6l.5-9'),
  text('M3.5 4V3h9v1M8 3v10M6 13h4'),
  shuffle('M2.5 4.5h2c1.3 0 2.1.7 2.8 1.8l1.4 2.4c.7 1.1 1.5 1.8 2.8 1.8h2 M2.5 10.5h2c.9 0 1.6-.3 2.100-.9 M13.5 4.5h-2c-.9 0-1.6.4-2.1 1 M11.8 2.5l2 2-2 2 M11.8 8.5l2 2-2 2'),
  copy('M6 6h7.5v7.5H6z M3.5 10h-1V2.5H10v1'),
  sun('M5.5 8a2.5 2.5 0 1 0 5 0a2.5 2.5 0 1 0-5 0 M8 1.500v1.500 M8 13v1.500 M1.500 8H3 M13 8h1.500 M3.400 3.400l1 1 M11.600 11.600l1 1 M3.400 12.600l1-1 M11.600 4.400l1-1'),
  wave('M1.5 8c1.100-3.600 2.900-3.600 4.300 0s3.200 3.600 4.400 0 2.900-3.600 4.300 0'),
  safe('M3.5 3.5h9a1 1 0 0 1 1 1v7a1 1 0 0 1-1 1h-9a1 1 0 0 1-1-1v-7a1 1 0 0 1 1-1z M4.5 5.5h7v5h-7z'),
  mask('M3.5 3.5h9a1 1 0 0 1 1 1v7a1 1 0 0 1-1 1h-9a1 1 0 0 1-1-1v-7a1 1 0 0 1 1-1z M4.5 8a3.5 2.5 0 1 0 7 0a3.5 2.5 0 1 0-7 0'),
  broadcast('M6.5 8.5a1.5 1.5 0 1 0 3 0a1.5 1.5 0 1 0-3 0 M5 11.5a4.2 4.2 0 0 1 0-6M11 5.5a4.2 4.2 0 0 1 0 6M3 13.5a7 7 0 0 1 0-10M13 3.5a7 7 0 0 1 0 10'),
  stage('M3.5 3h9a1 1 0 0 1 1 1v6a1 1 0 0 1-1 1h-9a1 1 0 0 1-1-1v-6a1 1 0 0 1 1-1z M5 6h6M5 8.5h4M4.5 13.5h7'),
  wall('M2.5 3.5h11a1 1 0 0 1 1 1v6a1 1 0 0 1-1 1h-11a1 1 0 0 1-1-1v-6a1 1 0 0 1 1-1z M5.5 3.5v8M10.5 3.5v8M1.5 7.5h13'),
  timer('M3.5 9a4.5 4.5 0 1 0 9 0a4.5 4.5 0 1 0-9 0 M8 9V6.5M6.5 2.5h3'),
  clock('M2.5 8a5.5 5.5 0 1 0 11 0a5.5 5.5 0 1 0-11 0 M8 5v3l2 1.5'),
  standby('M3.5 3h9a1 1 0 0 1 1 1v5.5a1 1 0 0 1-1 1h-9a1 1 0 0 1-1-1v-5.5a1 1 0 0 1 1-1z M6 13.5h4M8 10.5v3 M9.6 6.75a1.6 1.6 0 1 1-3.2 0a1.6 1.6 0 1 1 3.2 0'),
  unlock('M4.5 7.5h7v6h-7z M6 7.5V5.5a2 2 0 0 1 3.8-.9'),
  flipH('M8 1.5v13 M6 4.5L2.5 12H6z M10 4.5l3.5 7.5H10z'),
  flipV('M1.5 8h13 M4.5 6L12 2.5V6z M4.5 10l7.5 3.5V10z');

  const MpIcons(this.d, {this.fill = false});

  /// Audio and songs share one music note.
  static const note = song;

  final String d;
  final bool fill;
}

final _paths = <MpIcons, Path>{};

Path _path(MpIcons i) => _paths.putIfAbsent(i, () => svgPath(i.d));

/// A Flutter path from SVG path data (icons, and the brand mark in logo.dart).
Path svgPath(String d) {
  final proxy = _PathProxy();
  writeSvgPathDataToPath(d, proxy);
  return proxy.path;
}

class _PathProxy extends PathProxy {
  final path = Path();
  @override
  void close() => path.close();
  @override
  void cubicTo(double x1, double y1, double x2, double y2, double x3, double y3) => path.cubicTo(x1, y1, x2, y2, x3, y3);
  @override
  void lineTo(double x, double y) => path.lineTo(x, y);
  @override
  void moveTo(double x, double y) => path.moveTo(x, y);
}

/// Icons do not scale with Windows text size (Microsoft's text-scaling guidance); they keep 16 epx.
class MpIcon extends StatelessWidget {
  const MpIcon(this.icon, {super.key, this.color, this.size = 16});
  final MpIcons icon;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: Size.square(size),
      painter: _IconPainter(icon, color ?? DefaultTextStyle.of(context).style.color ?? const Color(0xFFEDEDED)),
    ),
  );
}

class _IconPainter extends CustomPainter {
  _IconPainter(this.icon, this.color, [this.progress = 1]);
  final double progress;
  final MpIcons icon;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 16);
    var path = _path(icon);
    if (progress < 1) {
      final stroke = path.computeMetrics().first;
      path = stroke.extractPath(0, stroke.length * progress);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = icon.fill ? PaintingStyle.fill : PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..isAntiAlias = true,
    );
  }

  @override
  bool shouldRepaint(_IconPainter old) => old.icon != icon || old.color != color || old.progress != progress;
}

/// Both ends use the existing icons. The two connected strokes pivot around
/// their shared corner, so an interrupted disclosure can reverse in place.
class MpDisclosureIcon extends StatelessWidget {
  const MpDisclosureIcon({super.key, required this.open, required this.color, this.vertical = false});
  // Inline panels point down/up. A right arrow always navigates in these rows.
  final bool vertical;
  final bool open;
  final Color color;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: open ? 1 : 0),
    duration: MpTheme.of(context).dur(open ? MpMotion.durMove : MpMotion.durDialog),
    curve: const Cubic(.2, .76, .2, 1),
    builder: (_, value, _) {
      if (vertical) {
        return Transform.flip(flipY: value > .5, child: Transform.scale(scaleY: (1 - value * 2).abs(),
          child: MpIcon(MpIcons.chevron, color: color)));
      }
      if (value == 0 || value == 1) return MpIcon(value == 1 ? MpIcons.chevron : MpIcons.right, color: color);
      return CustomPaint(size: const Size.square(16), painter: _Chevron(value, color));
    },
  );
}

class _Chevron extends CustomPainter {
  const _Chevron(this.progress, this.color);
  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final v = progress;
    final path = Path()
      ..moveTo(6 + 5.5 * v, 3.5 + 3 * v)
      ..lineTo(10.5 - 2.5 * v, 8 + 2 * v)
      ..lineTo(6 - 1.5 * v, 12.5 - 6 * v);
    canvas.drawPath(path, Paint()..color = color..style = PaintingStyle.stroke
      ..strokeWidth = 1.6..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(_Chevron oldDelegate) => progress != oldDelegate.progress || color != oldDelegate.color;
}

/// Draw the same tick as the rest of the interface. A stable slot keeps
/// adjacent text still, including during a quick check and uncheck.
class MpTick extends StatelessWidget {
  const MpTick({super.key, required this.checked, required this.color, this.size = 16, this.enter = false});
  final bool checked, enter;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: enter ? 0 : null, end: checked ? 1 : 0),
      duration: MpTheme.of(context).dur(checked ? MpMotion.durMenu : MpMotion.durPress),
      curve: Curves.easeOut,
      builder: (_, value, _) => CustomPaint(
        size: Size.square(size),
        painter: value == 0 ? null : _IconPainter(MpIcons.check, color, value),
      ),
    ),
  );
}
