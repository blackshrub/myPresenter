import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'brand.g.dart';
import 'icons.dart';
import 'theme.dart';

// The myPresenter mark (direction A, Cue: a play triangle cut into three lines of text) and its two
// motions. Storyboards, timings and reasons: docs/brand/README.md.

final _mark16 = [for (final d in MpBrand.mark16) svgPath(d)];
final _mark48 = [for (final d in MpBrand.mark48) svgPath(d)];
final _word = svgPath(MpBrand.word);

/// The brand page's curves: --move (Windows point to point) and --out (entrances).
const _move = Cubic(0.77, 0, 0.175, 1);
const _out = Cubic(0.32, 0.72, 0, 1);

/// Progress of a step that starts at [start] ms and lasts [length] ms, at [ms] into the timeline.
double _step(double ms, double start, double length) => ((ms - start) / length).clamp(0.0, 1.0);

/// [curve] at [x]; segment maths such as (0.7 - 0.3) / 0.4 can land a hair past 1, which curves reject.
double _ease(Curve curve, double x) => curve.transform(x.clamp(0.0, 1.0));

/// Title bar motion: 0 top line, 80 bottom line, 160 middle line each step 1.5 px forward and back
/// over 360 ms; rest at 520.
const titleMotion = Duration(milliseconds: 520);
const _titleDelays = [0.0, 160.0, 80.0]; // top, middle, bottom: the middle line, with the point, goes last

/// The mark at 16 epx and the wordmark at 14 px, both in text-1, on the title bar. Like icons they keep
/// their size at every Windows text size. When [ready] first turns true (the core's first snapshot) the
/// three lines step forward once; never again, and not at all when Windows animation effects are off.
class TitleLogo extends StatefulWidget {
  const TitleLogo({super.key, required this.ready, this.compact = false});
  final ValueListenable<bool> ready;
  final bool compact;

  /// Wordmark size: 14 px type, so the cap height is 14 × 0.7 px.
  static const wordScale = 14 / 1000;
  static double get wordWidth => (MpBrand.wordXMax - MpBrand.wordXMin) * wordScale;

  @override
  State<TitleLogo> createState() => _TitleLogoState();
}

class _TitleLogoState extends State<TitleLogo> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: titleMotion, value: 1);
  bool _played = false;

  @override
  void initState() {
    super.initState();
    _played = widget.ready.value; // already connected when built: rest on the final frame
    widget.ready.addListener(_onReady);
  }

  @override
  void dispose() {
    widget.ready.removeListener(_onReady);
    _c.dispose();
    super.dispose();
  }

  void _onReady() {
    if (_played || !widget.ready.value) return;
    _played = true;
    final d = MpTheme.of(context).dur(titleMotion);
    if (d == Duration.zero) return; // reduced motion: the final frame is already showing
    _c
      ..duration = d
      ..forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final color = MpTheme.of(context).c.text1;
    return Semantics(
      label: 'myPresenter',
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CustomPaint(size: const Size.square(16), painter: _TitleMark(_c, color)),
            if (!widget.compact) ...[
              const SizedBox(width: MpSpace.s1),
              CustomPaint(size: Size(TitleLogo.wordWidth, 16), painter: _Word(color, TitleLogo.wordScale, 8)),
            ],
          ],
        ),
      ),
    );
  }
}

class _TitleMark extends CustomPainter {
  _TitleMark(this.t, this.color) : super(repaint: t);
  final Animation<double> t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 16);
    final paint = Paint()..color = color;
    final dx = titleOffsets(t.value);
    for (var i = 0; i < 3; i++) {
      canvas.drawPath(_mark16[i].shift(Offset(dx[i], 0)), paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TitleMark old) => old.color != color;
}

class AccessLogo extends StatelessWidget {
  const AccessLogo({super.key});

  @override
  Widget build(BuildContext context) {
    final color = MpTheme.of(context).c.text1;
    const height = 32.0;
    const scale = 24 / 1000;
    return Semantics(label: 'myPresenter', excludeSemantics: true, child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CustomPaint(size: const Size.square(height), painter: _TitleMark(const AlwaysStoppedAnimation(1.0), color)),
        const SizedBox(width: MpSpace.s1),
        CustomPaint(size: Size((MpBrand.wordXMax - MpBrand.wordXMin) * scale, height),
          painter: _Word(color, scale, height / 2)),
      ],
    ));
  }
}

/// The outlined wordmark, its cap height centred on [centerY].
class _Word extends CustomPainter {
  _Word(this.color, this.scale, this.centerY, {this.reveal, this.dx = 0});
  final Color color;
  final double scale, centerY, dx;

  /// 0 to 1: how much of the word shows from the left (the splash wipe); null shows all of it.
  final double? reveal;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(dx, 0);
    if (reveal != null) canvas.clipRect(Rect.fromLTWH(0, 0, size.width * reveal!, size.height));
    canvas.translate(-MpBrand.wordXMin * scale, centerY + MpBrand.capHeight * scale / 2);
    canvas.scale(scale);
    canvas.drawPath(_word, Paint()..color = color);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Word old) => old.color != color || old.reveal != reveal || old.dx != dx || old.scale != scale;
}

/// Splash storyboard (ms): 0 top line wipes in, 90 bottom line, 180 middle line, its point lands last
/// at 740; 640 the mark pulls back and goes; 700 the name wipes in; rest 1340.
const splashMotion = Duration(milliseconds: 1340);

/// The brand animation in the slides pane while the app waits for the core's first snapshot at start.
/// It appears only after 300 ms of waiting, so a quick start never flashes it; it takes no input, and it
/// leaves on the frame the snapshot arrives (grid changes are instant), never holding the console back.
/// With Windows animation effects off it shows its final frame.
class WaitingSplash extends StatefulWidget {
  const WaitingSplash({super.key, required this.ready});
  final ValueListenable<bool> ready;

  @override
  State<WaitingSplash> createState() => _WaitingSplashState();
}

class _WaitingSplashState extends State<WaitingSplash> with SingleTickerProviderStateMixin {
  late final _play = AnimationController(vsync: this, duration: splashMotion);
  Timer? _delay;
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    if (widget.ready.value) return;
    widget.ready.addListener(_onReady);
    _delay = Timer(const Duration(milliseconds: 300), () {
      setState(() => _shown = true);
      _play
        ..duration = MpTheme.of(context).dur(splashMotion)
        ..forward();
    });
  }

  @override
  void dispose() {
    _delay?.cancel();
    widget.ready.removeListener(_onReady);
    _play.dispose();
    super.dispose();
  }

  void _onReady() {
    if (!widget.ready.value) return;
    widget.ready.removeListener(_onReady);
    _delay?.cancel();
    _play.stop();
    if (_shown) setState(() => _shown = false);
  }

  @override
  Widget build(BuildContext context) {
    if (!_shown) return const SizedBox.shrink();
    return IgnorePointer(
      child: ExcludeSemantics(
        child: Align(
          alignment: const Alignment(0, -0.3),
          child: CustomPaint(size: _Splash.size, painter: _Splash(_play, MpTheme.of(context).c.text1)),
        ),
      ),
    );
  }
}

/// Stacked lockup: the mark at 2.6 cap heights over the wordmark, cap height 24 epx.
class _Splash extends CustomPainter {
  _Splash(this.t, this.color, {this.step}) : super(repaint: t);
  final Animation<double> t;
  final Color color;
  final double? step;

  static const cap = 24.0, wordScale = cap / MpBrand.capHeight, markScale = 2.6 * cap / 36; // mark box is 36 tall
  static final wordWidth = (MpBrand.wordXMax - MpBrand.wordXMin) * wordScale;
  static final size = Size(wordWidth + 16, 2.6 * cap + 0.62 * cap + cap + MpBrand.wordYMax * wordScale + 4);

  @override
  void paint(Canvas canvas, Size size) {
    final ms = t.value * splashMotion.inMilliseconds;
    final paint = Paint()..color = color;

    // The cue: pull back 2.4 px, go 1.6 px past, settle (anticipation and follow-through).
    final c = _step(ms, 640, 520);
    final cue = c < 0.3
        ? -2.4 * _ease(_move, c / 0.3)
        : c < 0.7
        ? -2.4 + 4 * _ease(_move, (c - 0.3) / 0.4)
        : 1.6 * (1 - _ease(_move, (c - 0.7) / 0.3));
    canvas.save();
    // Mark box x 10-43 on the 48 grid, moved 2.75 units right so its visual centre sits over the word.
    canvas.translate((size.width - 33 * markScale) / 2 + (2.75 - 10) * markScale + cue, -6 * markScale);
    canvas.scale(markScale);
    for (final (i, start, length) in [(0, 0.0, 420.0), (2, 90.0, 420.0), (1, 180.0, 560.0)]) {
      final e = _ease(_out, _step(ms, start, length));
      if (e == 0) continue;
      final band = _mark48[i], b = band.getBounds();
      canvas.save();
      final offset = step == null ? 0.0 : titleOffsets(step!)[i];
      canvas.translate(-4 * (1 - e) + offset, 0);
      canvas.clipRect(Rect.fromLTRB(b.left, b.top, b.left + b.width * e, b.bottom));
      canvas.drawPath(band, paint);
      canvas.restore();
    }
    canvas.restore();

    final w = _ease(_out, _step(ms, 700, 640));
    if (w > 0) {
      final top = 2.6 * cap + 0.62 * cap;
      canvas.save();
      canvas.translate((size.width - wordWidth) / 2, top);
      _Word(color, wordScale, cap / 2, reveal: w, dx: -8 * (1 - w)).paint(canvas, Size(wordWidth, cap * 2));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Splash old) => old.color != color || old.step != step || old.t != t;
}

/// One short entrance on first setup. A step change never replays it.
class SetupBrand extends StatelessWidget {
  const SetupBrand({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = MpTheme.of(context);
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox(
          height: 112,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: theme.reducedMotion ? 1 : 0, end: 1),
            duration: theme.dur(splashMotion),
            builder: (_, value, _) => CustomPaint(
              painter: InstallerArt(theme.reducedMotion ? 1 : value, contrast: theme.highContrast, keepWord: true),
            ),
          ),
        ),
      ),
    );
  }
}

/// Keep the operator's own window during installation. The updater does not
/// report extraction progress, so the moving reflection never shows a percent.
class UpdateSurface extends StatefulWidget {
  const UpdateSurface({super.key, required this.version, required this.label});
  final String version, label;

  @override
  State<UpdateSurface> createState() => _UpdateSurfaceState();
}

class _UpdateSurfaceState extends State<UpdateSurface> with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MpTheme.of(context).reducedMotion) {
      _motion.stop();
    } else if (!_motion.isAnimating) {
      _motion.repeat();
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final version = widget.version;
    return Semantics(
      liveRegion: true,
      label: 'myPresenter ${widget.label} $version',
      excludeSemantics: true,
      child: ColoredBox(
        color: t.c.bgBase,
        child: Center(child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 480 + 120 * (t.textScale - 1), maxHeight: 314 + 100 * (t.textScale - 1)),
          child: LayoutBuilder(builder: (context, box) {
            final footer = math.min(box.maxHeight * .5, 92 + 50 * (t.textScale - 1));
            return Stack(fit: StackFit.expand, children: [
              RepaintBoundary(child: AnimatedBuilder(
                animation: _motion,
                builder: (_, _) => CustomPaint(painter: InstallerArt(
                  t.reducedMotion ? 0 : _motion.value, loop: true, contrast: t.highContrast,
                  footer: footer, moving: !t.reducedMotion,
                )),
              )),
              Positioned(bottom: 0, left: 16, right: 16, height: footer,
                child: Center(child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(widget.label, style: t.bodyStrong, textAlign: TextAlign.center),
                  if (version.isNotEmpty) ...[
                    const SizedBox(height: MpSpace.s0),
                    Text(version, style: t.caption.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                      textAlign: TextAlign.center),
                  ],
                ]))),
              ),
            ]);
          }),
        )),
      ),
    );
  }
}

/// The installer exports and the setup rail use the same paths. The three
/// graphite folds follow the angles of Cue. For a looping installer keep
/// the name readable throughout and repeat only the short title gesture.
class InstallerArt extends CustomPainter {
  const InstallerArt(this.value, {this.loop = false, this.contrast = false, this.footer = 0, this.moving = true, this.keepWord = false});
  final double value, footer;
  final bool loop, contrast, moving, keepWord;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final rect = Offset.zero & size;
    final edge = RRect.fromRectAndRadius(rect, Radius.circular(h * .08));
    final phase = loop ? (1 - math.cos(value * math.pi * 2)) * .5 : _ease(_out, value);
    canvas.save();
    canvas.clipRRect(edge);
    canvas.drawRect(rect, Paint()..color = const Color(0xff101113));
    if (!contrast) {
      final light = RadialGradient(
        center: Alignment(-.42 + phase * .68, -1.3),
        radius: .9,
        colors: const [Color(0xff4b4d51), Color(0xff1d1e21), Color(0xff101113)],
      );
      canvas.drawRect(rect, Paint()..shader = light.createShader(rect));
      for (var i = 0; i < 3; i++) {
        final x = w * (-.44 + .28 * i + .05 * phase);
        final fold = Path()
          ..moveTo(x, h)
          ..lineTo(x + h * 1.83, 0)
          ..lineTo(x + h * 2.34, 0)
          ..lineTo(x + h * .51, h)
          ..close();
        final sheen = LinearGradient(
          begin: const Alignment(-.24, -.8),
          end: const Alignment(.24, .8),
          colors: const [Color(0x03ffffff), Color(0x22ffffff), Color(0x00101113)],
          stops: [0, .18 + .52 * phase, 1],
        );
        canvas.drawPath(fold, Paint()..shader = sheen.createShader(rect));
        canvas.drawLine(Offset(x, h), Offset(x + h * 1.83, 0),
          Paint()..color = const Color(0x16ffffff)..strokeWidth = .75);
      }
    }
    final artHeight = h - footer;
    if (footer > 0 && moving) {
      final bar = Rect.fromCenter(center: Offset(w / 2, artHeight), width: w * .56, height: contrast ? 4 : 3);
      final radius = RRect.fromRectAndRadius(bar, const Radius.circular(3));
      canvas.drawRRect(radius, Paint()..color = const Color(0x35ffffff));
      canvas.save();
      canvas.clipRRect(radius);
      final light = bar.shift(Offset(bar.width * (value * 2 - 1), 0));
      canvas.drawRect(light, Paint()..shader = const LinearGradient(
        colors: [Color(0x00ffffff), Color(0xffffffff), Color(0x00ffffff)],
      ).createShader(light));
      canvas.restore();
    }
    final factor = math.min(w * .68 / _Splash.size.width, artHeight * .62 / _Splash.size.height);
    canvas.translate((w - _Splash.size.width * factor) / 2, (artHeight - _Splash.size.height * factor) / 2);
    canvas.scale(factor);
    _Splash(AlwaysStoppedAnimation(loop || keepWord ? 1 : value), const Color(0xfff2f2f2),
      step: loop ? (value * 3).clamp(0, 1) : keepWord ? (value * 2).clamp(0, 1) : null).paint(canvas, _Splash.size);
    canvas.restore();
    canvas.drawRRect(edge.deflate(.5), Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = contrast ? const Color(0xffffffff) : const Color(0x28ffffff));
  }

  @override
  bool shouldRepaint(InstallerArt old) => old.value != value || old.loop != loop || old.contrast != contrast ||
      old.footer != footer || old.moving != moving || old.keepWord != keepWord;
}

/// How far each line (top, middle, bottom) sits ahead of rest, in px, at [value] (0 to 1) of [titleMotion].
List<double> titleOffsets(double value) => [
  for (final delay in _titleDelays)
    () {
      final p = _step(value * titleMotion.inMilliseconds, delay, 360);
      return 1.5 * (p < 0.45 ? _ease(_move, p / 0.45) : 1 - _ease(_move, (p - 0.45) / 0.55));
    }(),
];
