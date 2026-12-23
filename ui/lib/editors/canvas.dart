import 'dart:math' as math;

import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../design/theme.dart';
import '../l10n/strings.dart';

/// One thing on a canvas: its place in slide pixels, what draws it, and its name for screen readers.
class CanvasItem {
  const CanvasItem({required this.rect, required this.child, required this.label, this.locked = false, this.hidden = false,
    this.layoutRect, this.turn = 0});
  final bool locked, hidden;
  final Rect rect;
  /// Radians the drawing is turned about the middle of [rect]. The frame, its handles and the pointer follow it.
  final double turn;
  /// The numbers in the inspector when the projector scales a layout.
  final Rect? layoutRect;
  final Widget child;
  final String label;

  String description(S s) {
    final r = layoutRect ?? rect;
    return '$label, ${s.outputLeft} ${r.left.round()}, ${s.outputTop} ${r.top.round()}, '
        '${s.outputWidth} ${r.width.round()}, ${s.outputHeight} ${r.height.round()}';
  }
}

/// How a rect change came: a drag in progress, the drop that ends it, a nudge or align from the keys.
/// The slide on air takes drops and keys, never a drag in progress (decision E5).
enum CanvasChange { drag, drop, key }

/// An LED mask's half-dark line, in slide pixels, and its name.
typedef MaskLine = ({String name, Rect half});

/// Fractions of the output, in left/top/right/bottom order. Stored with
/// the screen design so the same margins apply to a scaled preview.
const defaultMargins = EdgeInsets.all(.05);

Rect safeFrame(Size size, EdgeInsets margins) => Rect.fromLTRB(
  size.width * margins.left, size.height * margins.top,
  size.width * (1 - margins.right), size.height * (1 - margins.bottom),
);

/// Lines stay one display pixel wide at any scale.
class CanvasFrame extends StatelessWidget {
  const CanvasFrame({super.key, required this.size, required this.child, this.safe = false, this.safeLabel = true, this.margins = defaultMargins, this.mask, this.over});
  final Size size;
  final Widget child;
  final bool safe;
  final bool safeLabel;
  final EdgeInsets margins;
  final MaskLine? mask;

  /// Painted over the frame in screen pixels (selection, guides), given the scale.
  final Widget Function(double scale)? over;

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: size.width / size.height,
    child: LayoutBuilder(
      builder: (context, c) {
        final k = c.maxWidth / size.width;
        return ClipRect(
          child: Stack(
            children: [
              Positioned.fill(
                child: FittedBox(
                  fit: BoxFit.fill,
                  // Only authored pixels are fixed. Toolbars, handles and labels
                  // around the slide keep the operator's accessibility settings.
                  child: SizedBox(width: size.width, height: size.height, child: MediaQuery.withNoTextScaling(child: child)),
                ),
              ),
              if (safe || mask != null)
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(painter: _OverlayPainter(size, k, margins, safe, safe && safeLabel ? S.of(context).edSafe : null, mask, MpTheme.of(context).c.text1)),
                  ),
                ),
              if (over != null) Positioned.fill(child: over!(k)),
            ],
          ),
        );
      },
    ),
  );
}

class _OverlayPainter extends CustomPainter {
  _OverlayPainter(this.frame, this.k, this.margins, this.safe, this.safeLabel, this.mask, this.ink);
  final Size frame;
  final EdgeInsets margins;
  final double k;
  final bool safe;
  final String? safeLabel;
  final MaskLine? mask;
  final Color ink;

  void _dashed(Canvas canvas, Path path, Paint p) {
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 6) {
        canvas.drawPath(m.extractPath(d, math.min(d + 3, m.length)), p);
      }
    }
  }

  void _label(Canvas canvas, String text, Offset at) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: TextStyle(fontSize: 11, color: ink, fontFamily: MpFont.text.first, fontFamilyFallback: MpFont.text)),
      textDirection: TextDirection.ltr,
    )..layout();
    canvas.drawRect((at & tp.size).inflate(2), Paint()..color = const Color(0x99000000));
    tp.paint(canvas, at);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = ink.withValues(alpha: 0.8);
    if (safe) {
      final r = safeFrame(frame * k, margins);
      _dashed(canvas, Path()..addRect(r), p);
      if (safeLabel != null) _label(canvas, margins == defaultMargins ? '$safeLabel 5 %' : safeLabel!, r.topLeft + const Offset(6, 6));
    }
    if (mask case final m?) {
      final r = Rect.fromLTRB(m.half.left * k, m.half.top * k, m.half.right * k, m.half.bottom * k);
      _dashed(canvas, Path()..addOval(r), p);
      _label(canvas, '${m.name} · 50 %', Offset(r.center.dx + r.width * 0.2, r.bottom - 16));
    }
  }

  @override
  bool shouldRepaint(_OverlayPainter old) => old.k != k || old.frame != frame || old.margins != margins || old.safe != safe || old.safeLabel != safeLabel || old.mask != mask || old.ink != ink;
}

Offset _spin(Offset v, double turn) => turn == 0 ? v
    : Offset(v.dx * math.cos(turn) - v.dy * math.sin(turn), v.dx * math.sin(turn) + v.dy * math.cos(turn));

/// [p] turned with the box [r] about its middle.
Offset _turned(Offset p, Rect r, double turn) => turn == 0 ? p : r.center + _spin(p - r.center, turn);

/// The upright box around [r] once it is turned.
Rect _bounds(Rect r, double turn) {
  if (turn == 0) return r;
  final c = math.cos(turn).abs(), s = math.sin(turn).abs();
  return Rect.fromCenter(center: r.center, width: r.width * c + r.height * s, height: r.width * s + r.height * c);
}

/// The editors' canvas (docs/ui/editors.md, The canvas): items in slide pixels on a scaled frame; a
/// selection frame with eight handles and a tag with x, y, w, h; move and resize with snapping to the
/// frame, the safe area and the other items, with guides (Alt turns snapping off, as in PowerPoint);
/// each item is a tab stop; arrows nudge 1 px (Shift 10), Ctrl+arrows resize, Alt+A/H/D/W/V/S align,
/// Ctrl+] and Ctrl+[ reorder, Delete removes, Esc gives the keys to the canvas.
class EditCanvas extends StatefulWidget {
  const EditCanvas({
    super.key,
    required this.size,
    required this.items,
    required this.label,
    this.under = const [],
    this.selected,
    this.editable = true,
    this.safe = false,
    this.safeLabel = true,
    this.margins = defaultMargins,
    this.mask,
    this.alignToSafe = true,
    this.onSelect,
    this.onDeselect,
    this.onCancelDrag,
    this.onRect,
    this.onReorder,
    this.onDelete,
    this.onEnter,
    this.onCanvasKey,
    this.lockAspect = false,
    this.clean = false,
    this.focusNode,
  });
  final Size size;
  final List<CanvasItem> items;
  final String label;

  /// Drawn under the items (a background, other layers), in slide pixels.
  final List<Widget> under;
  final int? selected;

  /// False: items can be selected and looked at, not changed (Screens locked during a service).
  final bool editable;
  final bool safe;
  final bool safeLabel;
  final EdgeInsets margins;
  final MaskLine? mask;

  /// Align left, right, top and bottom to the safe area (audience screens), not the frame's edge.
  final bool alignToSafe;
  /// Keep the item's current proportions when dragging a resize handle.
  final bool lockAspect;
  /// Hide the selection without losing focus or changing the selected layer.
  final bool clean;
  final ValueChanged<int>? onSelect;
  final VoidCallback? onDeselect, onCancelDrag;
  final void Function(int index, Rect rect, CanvasChange how)? onRect;
  final ValueChanged<int>? onReorder;
  final VoidCallback? onDelete, onEnter;

  /// Keys pressed while the canvas itself (no item) has the focus: T and P in the slide canvas.
  final KeyEventResult Function(KeyEvent e)? onCanvasKey;
  final FocusNode? focusNode;

  @override
  State<EditCanvas> createState() => EditCanvasState();
}

class EditCanvasState extends State<EditCanvas> {
  late final FocusNode _canvas = widget.focusNode ?? FocusNode(debugLabel: 'canvas');
  final _nodes = <FocusNode>[];
  Rect? _live; // the selected item's rect during a drag
  String? _handle;
  Offset? _start;
  Rect? _from;
  int? _grabbed, _pointer;
  var _moved = false;
  MouseCursor _cursor = MouseCursor.defer;
  int? _hovering;
  bool _movable(int i) => widget.editable && !widget.clean && i >= 0 && i < widget.items.length &&
      !widget.items[i].locked && !widget.items[i].hidden;

  void _hover(Offset p, double k) {
    if (_start != null) return;
    final item = widget.clean ? null : _hitItem(p / k);
    final handle = widget.editable && !widget.clean ? _hitHandle(p, k) : null;
    // the arrows point along the turned edge, in steps of 45 degrees
    final step = switch (handle) { 'w' || 'e' => 0, 'nw' || 'se' => 1, 'n' || 's' => 2, 'ne' || 'sw' => 3, _ => null };
    final next = switch (step == null ? null : (step + (_turn(widget.selected!) / (math.pi / 4)).round()) % 4) {
      0 => SystemMouseCursors.resizeLeftRight,
      1 => SystemMouseCursors.resizeUpLeftDownRight,
      2 => SystemMouseCursors.resizeUpDown,
      3 => SystemMouseCursors.resizeUpRightDownLeft,
      _ when item != null => _movable(item) ? SystemMouseCursors.move : SystemMouseCursors.click,
      _ => MouseCursor.defer,
    };
    if (next != _cursor || item != _hovering) setState(() { _cursor = next; _hovering = item; });
  }
  var _guides = <(bool, double)>[];
  var _gaps = <(Offset, Offset)>[];

  static const _snapPx = 6.0;

  @override
  void dispose() {
    if (widget.focusNode == null) _canvas.dispose();
    for (final n in _nodes) {
      n.dispose();
    }
    super.dispose();
  }

  /// Puts the keyboard focus on item [i] (after a move, the element keeps it).
  void focusItem(int i) {
    if (i >= 0 && i < _nodes.length) _nodes[i].requestFocus();
  }

  void focusCanvas() => _canvas.requestFocus();

  void _syncNodes() {
    while (_nodes.length < widget.items.length) {
      _nodes.add(FocusNode(debugLabel: 'canvas item ${_nodes.length}'));
    }
    while (_nodes.length > widget.items.length) {
      _nodes.removeLast().dispose();
    }
  }

  Rect _rect(int i) => i == widget.selected && _live != null ? _live! : widget.items[i].rect;

  double _turn(int i) => widget.items[i].turn;

  (List<double>, List<double>) _targets(int skip) {
    final W = widget.size.width, H = widget.size.height;
    final xs = [0.0, W / 2, W], ys = [0.0, H / 2, H];
    if (widget.safe) {
      final r = safeFrame(widget.size, widget.margins);
      xs.addAll([r.left, r.right]);
      ys.addAll([r.top, r.bottom]);
    }
    for (final (j, it) in widget.items.indexed) {
      final r = _bounds(it.rect, it.turn);
      if (it.hidden || j == skip || (r.width >= W - 1 && r.height >= H - 1)) continue;
      xs.addAll([r.left, r.center.dx, r.right]);
      ys.addAll([r.top, r.center.dy, r.bottom]);
    }
    return (xs, ys);
  }

  (double, double)? _snap(List<double> values, List<double> targets, double th) {
    (double, double)? best;
    for (final v in values) {
      for (final t in targets) {
        final d = t - v;
        if (d.abs() <= th && (best == null || d.abs() < best.$1.abs())) best = (d, t);
      }
    }
    return best;
  }

  // Equal gaps between neighbours on the same row or column. Restrict
  // candidates to overlapping footprints so distant layers cannot pull a
  // caption out of alignment. A full background is never a neighbour.
  ({double shift, List<(double, double)> gaps})? _equalGaps(int skip, Rect r, bool horizontal, double threshold) {
    double start(Rect box) => horizontal ? box.left : box.top;
    double end(Rect box) => horizontal ? box.right : box.bottom;
    final before = <Rect>[], after = <Rect>[];
    for (final (i, item) in widget.items.indexed) {
      if (i == skip || item.hidden) continue;
      final box = _bounds(item.rect, item.turn);
      if (box.isEmpty || box.width >= widget.size.width - 1 && box.height >= widget.size.height - 1) continue;
      final overlaps = horizontal
          ? math.min(box.bottom, r.bottom) - math.max(box.top, r.top)
          : math.min(box.right, r.right) - math.max(box.left, r.left);
      if (overlaps < 0.5 * (horizontal ? math.min(box.height, r.height) : math.min(box.width, r.width))) continue;
      if (end(box) < start(r)) before.add(box);
      if (start(box) > end(r)) after.add(box);
    }
    if (before.length + after.length < 2) return null;
    before.sort((a, b) => end(b).compareTo(end(a)));
    after.sort((a, b) => start(a).compareTo(start(b)));
    final a = start(r), b = end(r);
    if (before.isNotEmpty && after.isNotEmpty) {
      final x = end(before.first), y = start(after.first);
      final d = (x + y - a - b) / 2;
      if (d.abs() <= threshold) return (shift: d, gaps: [(x, a + d), (b + d, y)]);
    }
    if (before.length >= 2) {
      final x = end(before[1]), y = start(before.first), z = end(before.first);
      final d = z + y - x - a;
      if (y > x && d.abs() <= threshold) return (shift: d, gaps: [(x, y), (z, a + d)]);
    }
    if (after.length >= 2) {
      final x = start(after.first), y = end(after.first), z = start(after[1]);
      final d = x - (z - y) - b;
      if (z > y && d.abs() <= threshold) return (shift: d, gaps: [(b + d, x), (y, z)]);
    }
    return null;
  }

  String? _hitHandle(Offset p, double k) {
    final sel = widget.selected;
    if (sel == null || !_movable(sel)) return null;
    final r = _rect(sel);
    final s = Rect.fromLTRB(r.left * k, r.top * k, r.right * k, r.bottom * k);
    for (final (name, at) in _handles(s)) {
      if ((p - _turned(at, s, _turn(sel))).distance <= 9) return name;
    }
    return null;
  }

  int? _hitItem(Offset p) {
    for (var i = widget.items.length - 1; i >= 0; i--) {
      final item = widget.items[i];
      if (!item.hidden && item.rect.contains(_turned(p, item.rect, -item.turn))) return i;
    }
    return null;
  }

  void _down(PointerDownEvent e, double k) {
    if (_pointer != null || e.buttons != kPrimaryButton || widget.clean) return;
    final handle = _hitHandle(e.localPosition, k);
    final hit = handle == null ? _hitItem(e.localPosition / k) : widget.selected;
    if (hit == null) {
      widget.onDeselect?.call();
      _canvas.requestFocus();
      return;
    }
    if (hit != widget.selected) widget.onSelect?.call(hit);
    _nodes[hit].requestFocus();
    if (!_movable(hit)) return;
    // A quick drag can finish before the parent's selection rebuilds.
    // Keep the object and pointer that actually started this gesture.
    _grabbed = hit;
    _pointer = e.pointer;
    _handle = handle;
    _start = e.localPosition;
    _from = widget.items[hit].rect;
    _moved = false;
  }

  void _move(PointerMoveEvent e, double k) {
    if (e.pointer != _pointer) return;
    final from = _from, start = _start, sel = _grabbed;
    if (from == null || start == null || sel == null || !_movable(sel)) return;
    final hd = _handle;
    final turn = _turn(sel);
    // a handle of a turned box pulls along the box, not along the screen
    final d = _spin((e.localPosition - start) / k, hd == null ? 0 : -turn);
    if (!_moved && d.distance * k < 1) return;
    _moved = true;
    var (x, y, w, h) = (from.left, from.top, from.width, from.height);
    if (hd == null) {
      x += d.dx;
      y += d.dy;
    } else {
      if (hd.contains('w')) {
        x += d.dx;
        w -= d.dx;
      }
      if (hd.contains('e')) w += d.dx;
      if (hd.contains('n')) {
        y += d.dy;
        h -= d.dy;
      }
      if (hd.contains('s')) h += d.dy;
      w = math.max(20, w);
      h = math.max(20, h);
    }
    final guides = <(bool, double)>[];
    final gaps = <(Offset, Offset)>[];
    // A turned edge has no straight line to snap to. Its middle and outer bounds do, while it moves.
    if (!HardwareKeyboard.instance.isAltPressed && (hd == null || turn == 0)) {
      final (xs, ys) = _targets(sel);
      final th = _snapPx / k; // 6 screen pixels, in slide pixels
      final candidate = _bounds(Rect.fromLTWH(x, y, w, h), turn);
      final vx = hd == null ? [candidate.left, candidate.center.dx, candidate.right] : [if (hd.contains('w')) x, if (hd.contains('e')) x + w];
      final vy = hd == null ? [candidate.top, candidate.center.dy, candidate.bottom] : [if (hd.contains('n')) y, if (hd.contains('s')) y + h];
      // Align centres to centres. An LED mask is oval. Its bounding box
      // would pull the corners of text into the dark part of the wall.
      final safe = widget.safe ? safeFrame(widget.size, widget.margins).center : null;
      final mask = widget.mask?.half.center;
      (double, double)? snap(List<double> values, List<double> targets, List<double> centres) {
        final normal = _snap(values, targets, th);
        if (hd != null || centres.isEmpty) return normal;
        final middle = _snap([values[1]], centres, th);
        return middle != null && (normal == null || middle.$1.abs() < normal.$1.abs()) ? middle : normal;
      }
      final sx = snap(vx, xs, [?safe?.dx, ?mask?.dx]), sy = snap(vy, ys, [?safe?.dy, ?mask?.dy]);
      final gx = hd == null && sx?.$1 != 0 ? _equalGaps(sel, candidate, true, th) : null;
      final gy = hd == null && sy?.$1 != 0 ? _equalGaps(sel, candidate, false, th) : null;
      if (gx != null && (sx == null || gx.shift.abs() < sx.$1.abs())) {
        x += gx.shift;
        for (final (a, b) in gx.gaps) {
          gaps.add((Offset(a, y + h / 2), Offset(b, y + h / 2)));
        }
      } else if (sx case (final dx, final at)
          when hd == null || (hd.contains('w') ? w - dx : w + dx) >= 20) {
        if (hd == null) {
          x += dx;
        } else if (hd.contains('w')) {
          x += dx;
          w -= dx;
        } else {
          w += dx;
        }
        guides.add((true, at));
      }
      if (gy != null && (sy == null || gy.shift.abs() < sy.$1.abs())) {
        y += gy.shift;
        for (final (a, b) in gy.gaps) {
          gaps.add((Offset(x + w / 2, a), Offset(x + w / 2, b)));
        }
      } else if (sy case (final dy, final at)
          when hd == null || (hd.contains('n') ? h - dy : h + dy) >= 20) {
        if (hd == null) {
          y += dy;
        } else if (hd.contains('n')) {
          y += dy;
          h -= dy;
        } else {
          h += dy;
        }
        guides.add((false, at));
      }
    }
    if (widget.lockAspect && hd != null && from.width > 0 && from.height > 0) {
      final fixHeight = hd == 'e' || hd == 'w' || hd.length == 2 &&
          (w / from.width - 1).abs() >= (h / from.height - 1).abs();
      final scale = math.max(fixHeight ? w / from.width : h / from.height, 10 / from.shortestSide);
      w = from.width * scale;
      h = from.height * scale;
      x = hd.contains('w') ? from.right - w : hd.contains('e') ? from.left : from.center.dx - w / 2;
      y = hd.contains('n') ? from.bottom - h : hd.contains('s') ? from.top : from.center.dy - h / 2;
      guides.removeWhere((g) => g.$1 != fixHeight);
    }
    if (turn != 0 && hd != null) {
      // the box turns about its new middle, so move that along to hold the opposite edge in place
      final middle = _turned(Rect.fromLTWH(x, y, w, h).center, from, turn);
      (x, y) = (middle.dx - w / 2, middle.dy - h / 2);
    }
    // Moving a box must not also resize it. A fractional change in width
    // can shift a word to the next line at the booth.
    final r = Rect.fromLTWH(x.roundToDouble(), y.roundToDouble(),
      w == from.width ? from.width : w.roundToDouble(), h == from.height ? from.height : h.roundToDouble());
    setState(() {
      _live = r;
      _guides = guides;
      _gaps = gaps;
    });
    widget.onRect?.call(sel, r, CanvasChange.drag);
  }

  void _up({bool cancel = false}) {
    final sel = _grabbed, live = _live;
    final moved = _moved;
    setState(() {
      _start = _from = null;
      _grabbed = _pointer = null;
      _handle = null;
      _live = null;
      _guides = const [];
      _gaps = const [];
    });
    if (cancel && live != null && widget.onCancelDrag != null) {
      widget.onCancelDrag!();
    } else if (moved && sel != null && live != null && _movable(sel)) {
      widget.onRect?.call(sel, live, CanvasChange.drop);
    }
  }

  void _align(int i, String how) {
    final r = widget.items[i].rect;
    final anchor = switch (how) {
      'l' => Alignment.centerLeft, 'r' => Alignment.centerRight,
      't' => Alignment.topCenter, 'b' => Alignment.bottomCenter,
      _ => Alignment.center,
    };
    final at = _position(r, anchor, _turn(i));
    final next = 'lcr'.contains(how) ? at.translate(0, r.top - at.top) : at.translate(r.left - at.left, 0);
    if (next != r) widget.onRect?.call(i, next, CanvasChange.key);
  }

  /// A corner or centre is a single reversible edit. Do not move a full
  /// width or full height box past the edge just to include a safe margin.
  void place(Alignment anchor) {
    final i = widget.selected;
    if (i == null || !_movable(i)) return;
    final r = widget.items[i].rect;
    final next = _position(r, anchor, _turn(i));
    if (next != r) widget.onRect?.call(i, next, CanvasChange.drop);
  }

  Rect _position(Rect r, Alignment anchor, double turn) {
    final outer = _bounds(r, turn);
    final size = widget.size;
    final box = safeFrame(size, widget.alignToSafe ? widget.margins : EdgeInsets.zero);
    double at(double start, double span, double length, double extent, double fraction) {
      final slack = extent - length;
      if (slack <= 0) return slack / 2;
      if (length > span) return (start + (span - length) / 2).clamp(0.0, slack);
      return start + (span - length) * (fraction + 1) / 2;
    }
    return Rect.fromLTWH(
      (at(box.left, box.width, outer.width, size.width, anchor.x) + r.left - outer.left).roundToDouble(),
      (at(box.top, box.height, outer.height, size.height, anchor.y) + r.top - outer.top).roundToDouble(), r.width, r.height);
  }

  /// Align the selected item: l, c, r (across), t, m, b (down).
  void align(String how) {
    final i = widget.selected;
    if (i != null && _movable(i)) _align(i, how);
  }

  KeyEventResult _key(int i, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final k = HardwareKeyboard.instance;
    final key = e.logicalKey;
    final arrows = {
      LogicalKeyboardKey.arrowLeft: const Offset(-1, 0),
      LogicalKeyboardKey.arrowRight: const Offset(1, 0),
      LogicalKeyboardKey.arrowUp: const Offset(0, -1),
      LogicalKeyboardKey.arrowDown: const Offset(0, 1),
    };
    if (key == LogicalKeyboardKey.escape) {
      if (_from != null) {
        _up(cancel: true);
        return KeyEventResult.handled;
      }
      widget.onDeselect?.call();
      _canvas.requestFocus();
      return KeyEventResult.handled;
    }
    if (arrows[key] case final d? when !k.isAltPressed) {
      if (!_movable(i)) return KeyEventResult.handled;
      final step = k.isShiftPressed ? 10.0 : 1.0;
      final r = widget.items[i].rect;
      var next = k.isControlPressed
          ? Rect.fromLTWH(r.left, r.top, math.max(10, r.width + d.dx * step), math.max(10, r.height + d.dy * step))
          : r.shift(d * step);
      if (widget.lockAspect && k.isControlPressed && r.width > 0 && r.height > 0) {
        final scale = d.dx == 0 ? next.height / r.height : next.width / r.width;
        next = Rect.fromLTWH(r.left, r.top, r.width * scale, r.height * scale);
      }
      widget.onRect?.call(i, next, CanvasChange.key);
      return KeyEventResult.handled;
    }
    if (e is KeyRepeatEvent) return KeyEventResult.ignored;
    if (k.isAltPressed && !k.isControlPressed) {
      final how = {
        LogicalKeyboardKey.keyA: 'l',
        LogicalKeyboardKey.keyH: 'c',
        LogicalKeyboardKey.keyD: 'r',
        LogicalKeyboardKey.keyW: 't',
        LogicalKeyboardKey.keyV: 'm',
        LogicalKeyboardKey.keyS: 'b',
      }[key];
      if (how != null) {
        if (_movable(i)) _align(i, how);
        return KeyEventResult.handled;
      }
    }
    if ((k.isControlPressed || k.isMetaPressed) && (key == LogicalKeyboardKey.bracketRight || key == LogicalKeyboardKey.bracketLeft)) {
      if (_movable(i)) widget.onReorder?.call(key == LogicalKeyboardKey.bracketRight ? 1 : -1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.delete && widget.onDelete != null) {
      if (_movable(i)) widget.onDelete!();
      return KeyEventResult.handled;
    }
    if ((key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.numpadEnter) && widget.onEnter != null) {
      widget.onEnter!();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    _syncNodes();
    final c = MpTheme.of(context).c;
    final sel = widget.selected;
    return Semantics(
      container: true,
      label: widget.label,
      child: Focus(
        focusNode: _canvas,
        onKeyEvent: (n, e) => n.hasPrimaryFocus && widget.onCanvasKey != null ? widget.onCanvasKey!(e) : KeyEventResult.ignored,
        child: CanvasFrame(
          size: widget.size,
          safe: widget.safe,
          safeLabel: widget.safeLabel,
          margins: widget.margins,
          mask: widget.mask,
          child: FocusTraversalGroup(
            policy: OrderedTraversalPolicy(),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                ...widget.under,
                for (final (i, it) in widget.items.indexed)
                  if (!it.hidden) Positioned.fromRect(
                    rect: _rect(i),
                    child: FocusTraversalOrder(
                      order: NumericFocusOrder(i.toDouble()),
                      child: Focus(
                        focusNode: _nodes[i],
                        canRequestFocus: !widget.clean,
                        onFocusChange: (f) {
                          if (f && widget.selected != i) widget.onSelect?.call(i);
                        },
                        onKeyEvent: (_, e) => _key(i, e),
                        child: Semantics(
                          button: true,
                          selected: i == sel,
                          label: it.description(S.of(context)),
                          child: it.child,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          over: (k) => MouseRegion(
            cursor: widget.clean ? MouseCursor.defer : _cursor,
            onHover: (e) => _hover(e.localPosition, k),
            onExit: (_) { if (mounted && _hovering != null) setState(() => _hovering = null); },
            child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (e) => _down(e, k),
            onPointerMove: (e) => _move(e, k),
            onPointerUp: (e) { if (_pointer == e.pointer) _up(); },
            onPointerCancel: (e) { if (_pointer == e.pointer) _up(cancel: true); },
            child: CustomPaint(
              painter: _SelectionPainter(
                rect: !widget.clean && sel != null && sel < widget.items.length && !widget.items[sel].hidden ? _rect(sel) : null,
                hover: !widget.clean && _live == null && _hovering != null && _hovering != sel && _hovering! < widget.items.length
                    && !widget.items[_hovering!].hidden ? widget.items[_hovering!].rect : null,
                turn: sel != null && sel < widget.items.length ? _turn(sel) : 0,
                hoverTurn: _hovering != null && _hovering! < widget.items.length ? _turn(_hovering!) : 0,
                dragging: _live != null,
                k: k,
                guides: _guides,
                gaps: _gaps,
                accent: c.text1,
                onAccent: c.bgBase,
                editable: sel != null && _movable(sel),
              ),
              child: const SizedBox.expand(),
            ),
          )),
        ),
      ),
    );
  }
}

List<(String, Offset)> _handles(Rect s) => [
  ('nw', s.topLeft),
  ('n', s.topCenter),
  ('ne', s.topRight),
  ('e', s.centerRight),
  ('se', s.bottomRight),
  ('s', s.bottomCenter),
  ('sw', s.bottomLeft),
  ('w', s.centerLeft),
];

/// A 2 px frame with a 1 px black edge, resize handles, the x, y, w, h tag, and the guides found
/// while snapping (1 px white with a black edge), all in screen pixels: blue is kept for keyboard focus.
class _SelectionPainter extends CustomPainter {
  _SelectionPainter({required this.dragging, required this.rect, required this.hover, required this.turn, required this.hoverTurn, required this.k, required this.guides, required this.gaps, required this.accent, required this.onAccent, required this.editable});
  final bool dragging;
  final Rect? rect, hover;
  final double turn, hoverTurn, k;
  final List<(bool, double)> guides;
  final List<(Offset, Offset)> gaps;
  final Color accent, onAccent;
  final bool editable;

  /// Draws what belongs to a turned box as if it were upright.
  void _upright(Canvas canvas, Offset centre, double turn, void Function() draw) {
    canvas
      ..save()
      ..translate(centre.dx, centre.dy)
      ..rotate(turn)
      ..translate(-centre.dx, -centre.dy);
    draw();
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final black = Paint()
      ..style = PaintingStyle.stroke
      ..color = const Color(0xFF000000);
    final acc = Paint()
      ..style = PaintingStyle.stroke
      ..color = accent;
    for (final (vertical, at) in guides) {
      final a = vertical ? Offset(at * k, 0) : Offset(0, at * k), b = vertical ? Offset(at * k, size.height) : Offset(size.width, at * k);
      canvas.drawLine(a, b, black..strokeWidth = 3);
      canvas.drawLine(a, b, acc..strokeWidth = 1);
    }
    for (final (start, end) in gaps) {
      final a = start * k, b = end * k;
      final mark = a.dx == b.dx ? const Offset(4, 0) : const Offset(0, 4);
      for (final paint in [black..strokeWidth = 3, acc..strokeWidth = 1]) {
        canvas.drawLine(a, b, paint);
        canvas.drawLine(a - mark, a + mark, paint);
        canvas.drawLine(b - mark, b + mark, paint);
      }
    }
    if (hover case final hit?) {
      final outline = Rect.fromLTRB(hit.left * k, hit.top * k, hit.right * k, hit.bottom * k);
      _upright(canvas, outline.center, hoverTurn, () => canvas
        ..drawRect(outline, black..strokeWidth = 2)
        ..drawRect(outline, acc..strokeWidth = 1));
    }
    final r = rect;
    if (r == null) return;
    final s = Rect.fromLTRB(r.left * k, r.top * k, r.right * k, r.bottom * k);
    _upright(canvas, s.center, turn, () => canvas
      ..drawRect(s.inflate(1), black..strokeWidth = 4)
      ..drawRect(s.inflate(1), acc..strokeWidth = 2));
    if (editable) {
      for (final (edge, corner) in _handles(s)) {
        final at = _turned(corner, s, turn);
        if (at.dx < -1 || at.dy < -1 || at.dx > size.width + 1 || at.dy > size.height + 1) continue;
        // Sit the side grips outside the text. Keep the full pointer target on the edge.
        final vertical = edge == 'w' || edge == 'e';
        final horizontal = edge == 'n' || edge == 's';
        final w = vertical ? 4.0 : horizontal ? 12.0 : 9.0;
        final hgt = horizontal ? 4.0 : vertical ? 12.0 : 9.0;
        double fit(double point, double extent, double grip) {
          final inset = (grip + 1) / 2;
          return point.clamp(inset, math.max(inset, extent - inset));
        }
        final out = _spin(Offset(edge == 'w' ? -2 : edge == 'e' ? 2 : 0, edge == 'n' ? -2 : edge == 's' ? 2 : 0), turn);
        final center = Offset(fit(at.dx + out.dx, size.width, w), fit(at.dy + out.dy, size.height, hgt));
        final h = RRect.fromRectAndRadius(Rect.fromCenter(center: center, width: w, height: hgt), const Radius.circular(2));
        _upright(canvas, center, turn, () => canvas
          ..drawRRect(h, Paint()..color = const Color(0xFFFFFFFF))
          ..drawRRect(h, black..strokeWidth = 1));
      }
    }
    if (!dragging) return;
    final tag = TextPainter(
      text: TextSpan(
        text: [r.left, r.top, r.width, r.height].map((v) => v.round()).join(', '),
        style: TextStyle(fontSize: 11, color: onAccent, fontFamily: MpFont.text.first, fontFamilyFallback: MpFont.text, fontFeatures: const [FontFeature.tabularFigures()]),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final outer = _bounds(s, turn);
    var at = outer.bottomLeft + const Offset(0, 8);
    if (at.dy + tag.height + 4 > size.height) at = outer.topLeft - Offset(0, tag.height + 10);
    at = Offset(at.dx.clamp(3.0, math.max(3.0, size.width - tag.width - 3)),
        at.dy.clamp(3.0, math.max(3.0, size.height - tag.height - 3)));
    canvas.drawRect((at & tag.size).inflate(3), Paint()..color = accent);
    tag.paint(canvas, at);
  }

  @override
  bool shouldRepaint(_SelectionPainter old) =>
      old.dragging != dragging || old.hover != hover || old.rect != rect || old.turn != turn || old.hoverTurn != hoverTurn || old.k != k || old.guides != guides || old.gaps != gaps || old.accent != accent || old.editable != editable;
}
