import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'theme.dart';

/// Resize a single panel without carrying the old controls through the
/// transition. Bypass AnimatedSize entirely when motion is disabled. A
/// zero-duration controller can try to lay itself out during a resize.
class MpResize extends StatelessWidget {
  const MpResize({super.key, required this.child, this.alignment = Alignment.topLeft,
    this.duration = MpMotion.durMenu});
  final Widget child;
  final Alignment alignment;
  final Duration duration;

  @override
  Widget build(BuildContext context) => MpTheme.of(context).reducedMotion ? child
      : AnimatedSize(alignment: alignment, duration: duration, curve: MpMotion.easeOut, child: child);
}

/// A disclosure belongs directly below the control that opens it. Losing
/// access, focus and semantics is immediate, even during a closing motion.
/// A single tween can change direction without duplicating fields or keys.
class MpReveal extends StatelessWidget {
  const MpReveal({super.key, required this.visible, required this.child, this.keepInView = false});

  final bool keepInView;

  final bool visible;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: visible ? 1 : 0),
      duration: t.dur(visible ? MpMotion.durMove : MpMotion.durDialog),
      // Changing curves mid-flight re-evaluates the previous frame on the
      // new curve and makes the panel jump. Shorten the exit by duration only.
      curve: MpMotion.easeOut,
      onEnd: !keepInView || !visible ? null : () {
        // At the start of the animation the scrollable still has the old
        // extent. Only scroll the nearest pane, after it knows the new size.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!context.mounted) return;
          final scroll = Scrollable.maybeOf(context)?.position;
          final box = context.findRenderObject();
          if (scroll == null || scroll.isScrollingNotifier.value ||
              box is! RenderBox || !box.hasSize || box.size.height == 0) {
            return;
          }
          scroll.ensureVisible(box, duration: t.dur(MpMotion.durMenu), curve: MpMotion.easeOut,
            alignmentPolicy: box.size.height > scroll.viewportDimension
                ? ScrollPositionAlignmentPolicy.keepVisibleAtStart
                : ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
        });
      },
      child: ExcludeFocus(
        excluding: !visible,
        child: ExcludeSemantics(
          excluding: !visible,
          child: IgnorePointer(ignoring: !visible, child: child),
        ),
      ),
      builder: (context, progress, body) {
        if (!visible && progress == 0) return const SizedBox.shrink();
        return ClipRect(
          clipBehavior: progress == 1 ? Clip.none : Clip.hardEdge,
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: progress,
            child: Opacity(
              opacity: progress,
              child: Transform.translate(offset: Offset(0, -6 * (1 - progress)), child: body),
            ),
          ),
        );
      },
    );
  }
}

/// A new surface enters in its final layout. Menus and cues can be used on
/// the first frame. Never keep a duplicate focus scope alive for an exit.
class MpArrive extends StatelessWidget {
  const MpArrive({super.key, required this.child, this.origin = Alignment.topCenter, this.panel = false, this.animate = true});

  final Widget child;
  final Alignment origin;
  final bool panel, animate;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: animate && !t.reducedMotion ? 0 : 1, end: 1),
      duration: animate ? t.dur(panel ? MpMotion.durDialog : MpMotion.durMenu) : Duration.zero,
      curve: MpMotion.easeOut,
      child: child,
      // Keep menu text at native size and cover the labels underneath from frame one.
      builder: (context, value, child) => Opacity(
        opacity: 0.85 + 0.15 * value,
        child: Transform.translate(
          transformHitTests: false,
          offset: Offset(origin.x, origin.y) * (panel ? 7 : 5) * (1 - value),
          child: child,
        ),
      ),
    );
  }
}

/// The inspector keeps one subtree. A deeper page arrives from the right,
/// Back from the left. Changing cards at the same depth stays instantaneous.
class MpPaneChange extends StatefulWidget {
  const MpPaneChange({super.key, required this.depth, required this.child});
  final int depth;
  final Widget child;

  @override
  State<MpPaneChange> createState() => _MpPaneChangeState();
}

class _MpPaneChangeState extends State<MpPaneChange> with SingleTickerProviderStateMixin {
  late final _progress = AnimationController(vsync: this, duration: MpMotion.durDialog, value: 1);
  double _distance = 0;
  bool _reduced = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MpTheme.of(context).reducedMotion;
    if (_reduced && _progress.isAnimating) _progress.value = 1;
  }

  @override
  void didUpdateWidget(MpPaneChange oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.depth == oldWidget.depth) return;
    if (_reduced || HardwareKeyboard.instance.logicalKeysPressed.isNotEmpty) {
      _progress.value = 1;
      return;
    }
    _distance = widget.depth > oldWidget.depth ? 14 : -10;
    _progress.forward(from: 0);
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _progress,
    child: widget.child,
    builder: (context, child) {
      final rest = 1 - MpMotion.easeOut.transform(_progress.value);
      return ClipRect(
        clipBehavior: rest == 0 ? Clip.none : Clip.hardEdge,
        child: Transform.translate(
          offset: Offset(_distance * rest, 0), transformHitTests: false,
          child: Opacity(opacity: 1 - .42 * rest, child: child),
        ),
      );
    },
  );
}

/// The leading edge starts first and the trailing edge catches up. Keep
/// the bounds in tab units so a window resize never moves the selection.
class _SelectionBounds extends Tween<Rect> {
  _SelectionBounds(int index) : super(end: Rect.fromLTWH(index.toDouble(), 0, 1, 1));

  @override
  Rect lerp(double t) {
    final rect = Rect.lerp(begin, end, t)!;
    final travel = math.min(1.0, (end!.left - begin!.left).abs());
    final stretch = .08 * t * (1 - t) * travel;
    return Rect.fromLTRB(rect.left - stretch, 0, rect.right + stretch, 1);
  }
}

/// The selected surface travels independently of the label and hit targets.
/// Positioned children never participate in the intrinsic width of the row.
class MpSelectionTrack extends StatelessWidget {
  const MpSelectionTrack({super.key, required this.count, required this.index, required this.gap,
    this.duration = MpMotion.durDialog, this.curve = MpMotion.easeOut,
    required this.decoration, required this.child});
  final int count, index;
  final Duration duration;
  final Curve curve;
  final double gap;
  final BoxDecoration decoration;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return Stack(children: [
      if (index >= 0 && index < count)
        Positioned.fill(child: IgnorePointer(child: LayoutBuilder(builder: (_, box) {
          final width = math.max(0.0, (box.maxWidth - gap * (count - 1)) / count);
          return TweenAnimationBuilder<Rect>(
            key: ValueKey(count),
            tween: _SelectionBounds(index),
            curve: curve, duration: t.dur(duration),
            child: DecoratedBox(key: const ValueKey('selection-plate'), decoration:
              t.highContrast || decoration.color != t.c.select ? decoration : decoration.copyWith(
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
                  colors: [t.c.bgControlPress, t.c.select]),
              )),
            builder: (context, rect, plate) => Stack(children: [
              PositionedDirectional(start: rect.left * (width + gap), top: 0, bottom: 0,
                width: math.max(0, rect.width * (width + gap) - gap), child: plate!),
            ]),
          );
        }))),
      child,
    ]);
  }
}

/// Indeterminate work has no invented percentage. Only paint the small arc
/// while a request is outstanding. The same shape is static in reduced motion.
class MpActivity extends StatefulWidget {
  const MpActivity({super.key, required this.color, this.size = 16});
  final Color color;
  final double size;

  @override
  State<MpActivity> createState() => _MpActivityState();
}

class _MpActivityState extends State<MpActivity> with SingleTickerProviderStateMixin {
  late final _spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 920));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MpTheme.of(context).reducedMotion) {
      _spin.stop();
    } else if (!_spin.isAnimating) {
      _spin.repeat();
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(child: RotationTransition(
    turns: _spin,
    child: CustomPaint(size: Size.square(widget.size), painter: _ProgressArc(widget.color)),
  ));
}

class _ProgressArc extends CustomPainter {
  const _ProgressArc(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(1.5);
    final pen = Paint()..style = PaintingStyle.stroke..strokeWidth = 2..strokeCap = StrokeCap.round;
    canvas.drawOval(rect, pen..color = color.withValues(alpha: .23));
    canvas.drawArc(rect, -math.pi / 2, 1.35 * math.pi, false, pen..color = color);
  }

  @override
  bool shouldRepaint(_ProgressArc oldDelegate) => color != oldDelegate.color;
}
