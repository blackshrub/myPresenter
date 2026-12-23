import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:web/web.dart' as web;

@JS('globalThis.createImageBitmap')
external JSFunction? get _createImageBitmap;

/// The inline and detached monitors use the same decoder. A closed window
/// or a replaced canvas must not receive a frame that was still decoding.
class PreviewCanvas {
  PreviewCanvas(this.canvas) {
    if (_createImageBitmap != null) {
      _bitmap = canvas.getContext('bitmaprenderer') as web.ImageBitmapRenderingContext?;
    }
    if (_bitmap == null) _paint = canvas.getContext('2d') as web.CanvasRenderingContext2D?;
  }

  // Inline monitors share the Flutter scene. Read the small, rate-limited
  // Web preview in software instead of transferring a new texture to the
  // Skwasm worker for every JPEG. Other previews still use bitmap transfer.
  PreviewCanvas.readable() : canvas = web.HTMLCanvasElement() {
    _paint = canvas.getContext('2d', web.CanvasRenderingContext2DSettings(
      willReadFrequently: true,
    )) as web.CanvasRenderingContext2D?;
  }

  Future<ui.Image> snapshot() {
    final pixels = _paint!.getImageData(0, 0, canvas.width, canvas.height).data.toDart;
    final result = Completer<ui.Image>();
    ui.decodeImageFromPixels(Uint8List.sublistView(pixels), canvas.width, canvas.height,
        ui.PixelFormat.rgba8888, result.complete);
    return result.future;
  }

  final web.HTMLCanvasElement canvas;
  web.ImageBitmapRenderingContext? _bitmap;
  web.CanvasRenderingContext2D? _paint;

  void _size(int width, int height) {
    if (canvas.width != width) canvas.width = width;
    if (canvas.height != height) canvas.height = height;
  }

  Future<bool> draw(Uint8List bytes, bool Function() current) async {
    web.ImageBitmap? frame;
    try {
      final blob = web.Blob(<web.BlobPart>[bytes.toJS].toJS, web.BlobPropertyBag(type: 'image/jpeg'));
      if (_createImageBitmap == null) {
        final url = web.URL.createObjectURL(blob);
        try {
          final image = web.HTMLImageElement()..src = url;
          await image.decode().toDart;
          if (!current() || _paint == null) return false;
          _size(image.naturalWidth, image.naturalHeight);
          _paint!.drawImage(image, 0, 0);
          return true;
        } finally {
          web.URL.revokeObjectURL(url);
        }
      }
      frame = await web.window.createImageBitmap(blob).toDart;
      if (!current()) return false;
      _size(frame.width, frame.height);
      if (_bitmap case final surface?) {
        surface.transferFromImageBitmap(frame);
        frame = null;
      } else {
        _paint!.drawImage(frame, 0, 0);
      }
      return true;
    } catch (_) {
      // Keep the last complete picture and its timestamp on a decode failure.
      return false;
    } finally {
      frame?.close();
    }
  }
}
