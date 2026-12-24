import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../api/client.dart';
import '../api/pb/api.pb.dart' hide Image;
import '../design/theme.dart';
import '../settings/setup.dart';
import '../state/show.dart' show Core;
import 'camera.dart';
import 'catalog.dart';

Future<ui.Image> _decode(List<int> jpeg) async {
  final codec = await ui.instantiateImageCodec(jpeg is Uint8List ? jpeg : Uint8List.fromList(jpeg));
  try {
    return (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
}

int _sessions = 0;

/// A background in motion, off air. The booth draws every frame with the renderer of the screens, so
/// what moves here is what the congregation gets. Frames are asked for one after another: a slow
/// computer shows fewer of them and never queues work.
class BackgroundMotion extends StatefulWidget {
  const BackgroundMotion({super.key, required this.core, this.recipe = '', this.path = '', this.words = '', this.card, this.part = 0,
    this.paused = false, this.width = 960, this.scene, this.still, this.onAvailable, this.onAir, this.onHard});
  final Core core;
  /// JSON of the background being made. Empty: the saved or ready one at [path].
  final String recipe, path, words;
  /// The card whose lyric stands over it, in place of [words].
  final RenderOutput? card;
  final int part, width;
  final bool paused;
  /// A new value is another background: the picture before fades out over it.
  final Object? scene;
  /// Shown until the first frame, and when the booth cannot draw one.
  final Widget? still;
  final ValueChanged<bool>? onAvailable;
  /// The background at [path] went on a screen, or left it.
  final ValueChanged<bool>? onAir;
  /// White lyrics became hard to read on it, or easy again.
  final ValueChanged<bool>? onHard;

  @override
  State<BackgroundMotion> createState() => _BackgroundMotionState();
}

class _BackgroundMotionState extends State<BackgroundMotion> with SingleTickerProviderStateMixin {
  final _session = 'maker-${identityHashCode(Object())}-${_sessions++}';
  late final _fade = AnimationController(vsync: this, value: 1)..addListener(() => setState(() {}));
  ui.Image? _image, _old;
  bool _live = false, _hard = false;
  RenderBackground? _shown;
  Timer? _next;
  bool _busy = false, _changed = false, _failed = false;

  RenderBackground get _wanted => RenderBackground(session: _session, recipe: widget.recipe, path: widget.path,
    words: widget.card == null ? widget.words : '', card: widget.card, part: widget.part, width: widget.width, paused: widget.paused);

  @override
  void initState() {
    super.initState();
    widget.core.link.addListener(_ask);
    _next = Timer(Duration.zero, _ask);
  }

  @override
  void didUpdateWidget(BackgroundMotion old) {
    super.didUpdateWidget(old);
    if (widget.scene != old.scene) _changed = true;
    if (widget.recipe.isEmpty && widget.path != old.path && widget.still != null) {
      // Another background: its still takes over at once, until the booth has drawn it.
      _changed = false;
      _turn();
    }
    if (_shown != _wanted) _ask();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (TickerMode.valuesOf(context).enabled) _ask();
  }

  void _turn() {
    if (_image == null) return;
    _old?.dispose();
    _old = _image;
    _image = null;
    _fade.duration = MpTheme.of(context).dur(const Duration(milliseconds: 260));
    _fade.forward(from: 0);
  }

  Future<void> _ask() async {
    if (_busy || !mounted || !TickerMode.valuesOf(context).enabled) return;
    _next?.cancel();
    _busy = true;
    final ask = _wanted, clock = Stopwatch()..start(), fresh = _changed;
    var again = 16;
    try {
      final picture = (await widget.core.request(Request(renderBackground: ask), timeout: const Duration(seconds: 8))).backgroundPicture;
      // While a pattern is made ready the booth sends the frame before. A still of the right background says more.
      final late = ask.path != widget.path || picture.pending && _image == null && widget.still != null;
      final image = picture.jpeg.isEmpty || late ? null : await _decode(picture.jpeg);
      if (!mounted) { image?.dispose(); return; }
      if (picture.onAir != _live) { _live = picture.onAir; widget.onAir?.call(_live); }
      if (!picture.pending && picture.hardToRead != _hard) { _hard = picture.hardToRead; widget.onHard?.call(_hard); }
      if (image != null) {
        setState(() {
          // The frame before stays while the new pattern is made ready, then gives way to it.
          if (fresh && _image != null && !picture.pending) {
            _changed = false;
            _turn();
          }
          if (fresh && _image == null && _old == null) _changed = false;
          _image?.dispose();
          _image = image;
        });
        _available(true);
      }
      _shown = picture.pending ? null : ask;
      again = picture.pending && image == null ? 60 : (33 - clock.elapsedMilliseconds).clamp(1, 33);
    } on Object {
      if (!mounted) return;
      _available(false);
      again = 2000;
    } finally {
      _busy = false;
    }
    // A held preview only draws again after a change.
    if (widget.paused && _shown == _wanted) {
      if (widget.onAir == null || widget.path.isEmpty) return;
      again = 1000; // it still tells when this background goes on a screen
    }
    _next = Timer(Duration(milliseconds: again), _ask);
  }

  void _available(bool on) {
    if (_failed == !on) return;
    _failed = !on;
    widget.onAvailable?.call(on);
  }

  @override
  void dispose() {
    widget.core.link.removeListener(_ask);
    _next?.cancel();
    _fade.dispose();
    _image?.dispose();
    _old?.dispose();
    super.dispose();
  }

  Widget _picture(ui.Image image) => RawImage(image: image, fit: BoxFit.cover, filterQuality: FilterQuality.medium);

  @override
  Widget build(BuildContext context) => RepaintBoundary(child: Stack(fit: StackFit.expand, children: [
    if (_image case final image?) _picture(image) else ?widget.still,
    if (_fade.value < 1) if (_old case final old?) Opacity(opacity: 1 - Curves.easeOut.transform(_fade.value), child: _picture(old)),
  ]));
}

/// Small pictures drawn by the booth, one at a time so the moving preview keeps its pace.
class BackgroundStills extends ChangeNotifier {
  BackgroundStills(this.core) {
    // What failed is asked for again once the booth is back.
    core.link.addListener(() => _done.removeWhere((_, picture) => picture == null));
  }
  final Core core;
  static final _of = Expando<BackgroundStills>();
  static BackgroundStills of(Core core) => _of[core] ??= BackgroundStills(core);

  final _done = <String, Uint8List?>{};
  final _waiting = <String, RenderBackground>{};
  bool _busy = false;

  Uint8List? operator [](String key) => _done[key];

  void ask(String key, RenderBackground request) {
    if (_done.containsKey(key) || _waiting.containsKey(key)) return;
    _waiting[key] = request;
    if (_waiting.length > 60) _waiting.remove(_waiting.keys.first);
    unawaited(_run());
  }

  void forget(String key) => _waiting.remove(key);

  Future<void> _run() async {
    if (_busy) return;
    _busy = true;
    while (_waiting.isNotEmpty) {
      var drawn = false;
      // The booth makes this many patterns ready at once. The rest wait here in their order.
      for (final key in _waiting.keys.take(6).toList()) {
        final request = _waiting[key];
        if (request == null) continue; // off the page since then
        try {
          final picture = (await core.request(Request(renderBackground: request), timeout: const Duration(seconds: 8))).backgroundPicture;
          if (picture.pending) continue;
          _done[key] = Uint8List.fromList(picture.jpeg);
          if (_done.length > 300) _done.remove(_done.keys.first);
          notifyListeners();
        } on CoreError {
          _done[key] = null;
        } on Object {
          _waiting.clear();
          break;
        }
        drawn = true;
        _waiting.remove(key);
      }
      if (!drawn && _waiting.isNotEmpty) await Future<void>.delayed(const Duration(milliseconds: 40));
    }
    _busy = false;
  }
}

/// One still of a recipe. The picture before stays until the new one is drawn.
class BackgroundStill extends StatefulWidget {
  const BackgroundStill({super.key, required this.core, this.recipe = '', this.path = '', this.version = '', this.width = 256, this.fallback, this.blank = false});
  final Core core;
  final String recipe, path;
  /// Tells an edited background of the church from its earlier picture.
  final String version;
  final int width;
  final Widget? fallback;
  /// The fallback has other colours, so it only stands in for a picture that the booth cannot draw.
  final bool blank;

  @override
  State<BackgroundStill> createState() => _BackgroundStillState();
}

class _BackgroundStillState extends State<BackgroundStill> {
  late BackgroundStills _stills = BackgroundStills.of(widget.core);
  Uint8List? _shown;
  String get _key => '${widget.width}${widget.recipe}${widget.path}${widget.version}';

  @override
  void initState() {
    super.initState();
    _stills.addListener(_check);
    _want();
  }

  void _want() {
    _shown = _stills[_key] ?? _shown;
    _stills.ask(_key, RenderBackground(recipe: widget.recipe, path: widget.path, width: widget.width));
  }

  void _check() {
    final next = _stills[_key];
    if (next != null && next != _shown) setState(() => _shown = next);
  }

  @override
  void didUpdateWidget(BackgroundStill old) {
    super.didUpdateWidget(old);
    final before = '${old.width}${old.recipe}${old.path}${old.version}';
    if (old.core != widget.core) {
      _stills.removeListener(_check);
      _stills = BackgroundStills.of(widget.core)..addListener(_check);
    }
    if (old.path != widget.path) _shown = null; // never the picture of one background under the name of another
    if (before != _key) { _stills.forget(before); _want(); }
  }

  @override
  void dispose() {
    _stills..removeListener(_check)..forget(_key);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _shown == null && widget.blank ? const SizedBox.expand() : _shown == null || _shown!.isEmpty ? widget.fallback ?? const SizedBox.expand()
      : Image.memory(_shown!, fit: BoxFit.cover, gaplessPlayback: true, excludeFromSemantics: true);
}

/// A picture that comes with the app. Without its file it shows [missing].
Widget appPicture(String file, {Key? key, BoxFit fit = BoxFit.cover, Widget missing = const SizedBox.expand()}) => Image.asset(file, key: key,
  fit: fit, excludeFromSemantics: true, gaplessPlayback: true, errorBuilder: (_, _, _) => missing);

/// The picture of a saved path: from the app for a ready background, from the booth for one of the church.
Widget backgroundPicture(SetupController setup, String path) {
  if (isCamera(path)) return CameraPicture(key: ValueKey(path), core: setup.core, path: path);
  final church = setup.looks.value?.backgrounds ?? const <BackgroundChoice>[];
  final own = churchBackground(path, church), ready = readyPicture(path);
  if (own != null) return BackgroundStill(core: setup.core, path: path, version: '${own.recipe.hashCode}', width: 320);
  return ready == null ? const SizedBox.expand() : appPicture(ready, key: ValueKey(ready));
}
