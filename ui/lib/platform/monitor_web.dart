import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'preview_canvas.dart';

/// The opener owns the subscription. The window only receives the pixels,
/// never a session token, a booth connection, or an operator action.
class MonitorWindow {
  static bool get supported => true;
  web.Window? _window;
  PreviewCanvas? _surface;
  web.HTMLElement? _label;
  bool _decoding = false;
  bool _hidden = false;
  int _generation = 0;
  Uint8List? _queued;
  DateTime? lastFrame;

  Future<bool> open(String title, String full, String pin, String exit) async {
    final child =
        web.window.open('', '_blank', 'popup,width=800,height=494,resizable=yes') ?? web.window.open('', '_blank');
    if (child == null) return false;
    _window = child;
    final doc = child.document;
    doc.title = title;
    final body = doc.body!
      ..style.cssText =
          'margin:0;background:#090b0e;color:#eff3f7;font:500 14px system-ui;display:flex;flex-direction:column;height:100vh;overflow:hidden';
    final bar = doc.createElement('header') as web.HTMLElement
      ..style.cssText = 'display:flex;align-items:center;gap:16px;padding:6px 12px;background:#1a1e24';
    _label = doc.createElement('span') as web.HTMLElement
      ..setAttribute('role', 'status')
      ..style.cssText = 'flex:1;line-height:1.3;overflow-wrap:anywhere'
      ..textContent = title;
    void toggle() {
      if (doc.fullscreenElement != null) {
        doc.exitFullscreen().toDart.ignore();
      } else {
        body.requestFullscreen().toDart.ignore();
      }
    }

    final button = doc.createElement('button') as web.HTMLButtonElement
      ..style.cssText = 'border:0;border-radius:5px;background:#353d46;color:#fff;font:inherit;padding:7px 12px'
      ..textContent = full;
    doc.addEventListener(
      'fullscreenchange',
      ((web.Event _) {
        button.textContent = doc.fullscreenElement == null ? full : exit;
      }).toJS,
    );
    button.onClick.listen((_) => toggle());
    child.onKeyDown.listen((e) {
      if (e.key == 'Escape' && doc.fullscreenElement == null) child.close();
    });
    bar.appendChild(_label!);
    bar.appendChild(button);
    body.appendChild(bar);
    final canvas = doc.createElement('canvas') as web.HTMLCanvasElement
      ..setAttribute('aria-label', title)
      ..style.cssText = 'display:block;visibility:hidden;object-fit:contain;flex:1;min-height:0;width:100%;height:100%';
    canvas.onDoubleClick.listen((_) => toggle());
    body.appendChild(canvas);
    _surface = PreviewCanvas(canvas);
    return true;
  }

  Future<bool> update(int? texture, String title, bool hidden) async {
    final child = _window;
    if (child == null || child.closed || child.document.body != _surface?.canvas.parentNode) return false;
    if (_label!.textContent != title) {
      _label!.textContent = title;
      child.document.title = title;
    }
    // On a connection loss the last decoded frame stays, with its time.
    // Hiding a screen instead retires even a JPEG still being decoded.
    if (hidden && !_hidden) {
      _generation++;
      _queued = null;
      lastFrame = null;
      _surface!.canvas.style.visibility = 'hidden';
      _surface!.canvas.width = 0;
    }
    _hidden = hidden;
    return true;
  }

  void frame(Uint8List jpeg) {
    if (_hidden || _surface == null) return;
    _queued = jpeg;
    if (!_decoding) _paint();
  }

  Future<void> _paint() async {
    _decoding = true;
    while (_queued != null && _surface != null) {
      final surface = _surface!;
      final generation = _generation;
      bool current() => _surface == surface && generation == _generation && _window?.closed == false;
      final jpeg = _queued!;
      _queued = null;
      if (await surface.draw(jpeg, current) && current()) {
        if (lastFrame == null) surface.canvas.style.visibility = 'visible';
        lastFrame = DateTime.now();
      }
    }
    _decoding = false;
  }

  void close() {
    _hidden = false;
    lastFrame = null;
    _queued = null;
    _surface = null;
    _label = null;
    _window?.close();
    _window = null;
  }
}
