import '../design/layout.dart';

/// The editors' column widths and gaps per layout class (docs/ui/editors.md, Adaptive), in one place:
/// the shared grid of the app's layout rework replaces these numbers, not the editors.
abstract final class EdLayout {
  /// Screens' navigation pane (Outputs, Looks, Stage layouts).
  static double nav(LayoutClass lc) => lc.compact ? 196 : 248;

  /// The look editor's preview column.
  static double preview(LayoutClass lc) => lc.compact ? 380 : (lc.wideOrMore ? 640 : 520);

  /// The stage layout editor's side column (elements and properties).
  static double stageSide(LayoutClass lc) => lc.compact ? 290 : 360;

  /// The slide canvas: slides strip and properties.
  static double slides(LayoutClass lc) => lc.compact ? 120 : 184;
  static double props(LayoutClass lc) => lc.compact ? 300 : 360;

  /// A row's live thumbnail in the look editor.
  static const thumb = 160.0;

  /// Field labels in the style panels.
  static const label = 96.0;

  /// Space between blocks and inside panes (8 px steps).
  static const gap = 16.0;
  static const pad = 16.0;
}
