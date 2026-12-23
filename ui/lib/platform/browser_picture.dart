import 'dart:ui' as ui show Image;

import 'package:flutter/foundation.dart' show Uint8List, ValueListenable;
import 'package:flutter/rendering.dart' show PlatformViewHitTestBehavior;
import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

import 'preview_canvas.dart';

/// One canvas per stream, outside Flutter's image cache.
class BrowserPicture extends StatefulWidget {
  const BrowserPicture({super.key, required this.jpeg, this.label}) : _monitor = false;
  BrowserPicture.monitor({required this.jpeg, this.label}) : _monitor = true, super(key: ObjectKey(jpeg));
  final ValueListenable<Uint8List> jpeg;
  final String? label;
  final bool _monitor;

  @override
  State<BrowserPicture> createState() => _BrowserPictureState();
}

class _BrowserPictureState extends State<BrowserPicture> {
  PreviewCanvas? _surface;
  ui.Image? _frame;
  bool _decoding = false;

  @override
  void initState() {
    super.initState();
    widget.jpeg.addListener(_show);
    if (widget._monitor) {
      _surface = PreviewCanvas.readable();
      _show();
    }
  }

  @override
  void didUpdateWidget(BrowserPicture oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.jpeg != widget.jpeg) {
      oldWidget.jpeg.removeListener(_show);
      widget.jpeg.addListener(_show);
      _show();
    }
  }

  void _created(Object element) {
    if (!mounted) return;
    final canvas = element as web.HTMLCanvasElement;
    canvas.setAttribute('aria-hidden', 'true');
    canvas.style
      ..width = '100%'
      ..height = '100%'
      ..objectFit = 'contain'
      ..display = 'block'
      ..pointerEvents = 'none';
    _surface = PreviewCanvas(canvas);
    _show();
  }

  // A monitor has at most one decode in progress. A late decoder skips obsolete frames.
  Future<void> _show() async {
    final surface = _surface;
    if (surface == null || _decoding) return;
    _decoding = true;
    final bytes = widget.jpeg.value;
    try {
      final painted = await surface.draw(bytes, () => mounted && _surface == surface);
      if (painted && mounted && widget._monitor) {
        final next = await surface.snapshot();
        if (!mounted) {
          next.dispose();
          return;
        }
        _frame?.dispose();
        setState(() => _frame = next);
      }
    } finally {
      _decoding = false;
      if (mounted && (_surface != surface || !identical(widget.jpeg.value, bytes))) _show();
    }
  }

  @override
  void dispose() {
    widget.jpeg.removeListener(_show);
    _frame?.dispose();
    // Flutter may still be displaying the previous frame while the raster
    // worker draws the one without this platform view. Clearing an attached
    // canvas here would flash an empty monitor during dismissal.
    final canvas = _surface?.canvas;
    if (canvas != null && !canvas.isConnected) canvas.width = 0;
    _surface = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.label, image: true,
    // HTML views detach before the raster worker replaces Live on F12.
    // Paint the monitors and their labels in the same Flutter frame.
    child: widget._monitor
        ? RepaintBoundary(child: SizedBox.expand(child: RawImage(image: _frame, fit: BoxFit.contain)))
        : HtmlElementView.fromTagName(tagName: 'canvas', onElementCreated: _created,
            hitTestBehavior: PlatformViewHitTestBehavior.transparent),
  );
}
