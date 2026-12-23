import 'package:flutter/widgets.dart';

enum WidthClass { compact, standard, wide, extraWide }

/// The layout classes of docs/ui/adaptive.md: decided on the window size divided by the Windows text
/// size, so larger text gets the roomier layout. Recomputed on every resize and DPI change.
@immutable
class LayoutClass {
  const LayoutClass(this.width, {required this.short});

  factory LayoutClass.of(Size window, double textScale) {
    final w = window.width / textScale, h = window.height / textScale;
    return LayoutClass(
      w >= 2200
          ? WidthClass.extraWide
          : w >= 1600
          ? WidthClass.wide
          : w >= 1280
          ? WidthClass.standard
          : WidthClass.compact,
      short: h < 950,
    );
  }

  static LayoutClass current(BuildContext context) {
    final mq = MediaQuery.of(context);
    return LayoutClass.of(mq.size, mq.textScaler.scale(14) / 14);
  }

  final WidthClass width;
  final bool short;

  bool get compact => width == WidthClass.compact;
  bool get wideOrMore => width == WidthClass.wide || width == WidthClass.extraWide;

  /// The one grid (layout v2): left rail, flexible centre, right rail, in epx. 288 / 480 from a
  /// 1920 window down to 1600, 232 / 384 below (1366 x 768); the rails line up with the title bar's
  /// Live | Edit tabs and the clears in every row.
  double get leftRail => wideOrMore ? 288.0 : 232.0;
  double get rightRail => wideOrMore ? 480.0 : 384.0;

  @override
  bool operator ==(Object other) => other is LayoutClass && other.width == width && other.short == short;
  @override
  int get hashCode => Object.hash(width, short);
  @override
  String toString() => '${width.name}${short ? ', short' : ''}';
}

/// Minimum window (adaptive.md): 1024 x 560 epx, enforced by the Windows runner.
const minWindow = Size(1024, 560);

/// A tiled browser can be narrower than the desktop minimum. Preserve 40 px
/// Live actions and pan the workspace once all three columns reach this width.
const minWorkspaceWidth = 800.0;
