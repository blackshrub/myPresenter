import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../api/client.dart' show Link;
import '../api/pb/api.pb.dart' hide Align, Image;
import '../design/theme.dart';
import '../state/show.dart';

/// A cached frame often arrives on the next paint. Avoid a flash of loading text.
class DraftWaiting extends StatelessWidget {
  const DraftWaiting({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1), duration: MpTheme.of(context).dur(MpMotion.durDialog),
    curve: const Interval(.6, 1, curve: Curves.easeOut),
    builder: (_, opacity, child) => Opacity(opacity: opacity, child: child),
    child: child,
  );
}

/// Coalesce edits while the booth is rendering. Moving to another slide or
/// output never shows an answer belonging to the previous selection.
class DraftPicture extends StatefulWidget {
  const DraftPicture({super.key, required this.core, required this.request, required this.builder,
    this.waiting, this.dragging = false, this.editingSlide = false, this.delay = const Duration(milliseconds: 60)});

  /// Suppress the approximate local typeface until the first booth frame.
  /// Older booths and failed renders can still use the local canvas.
  final Widget? waiting;

  // While a handle is held, render the latest geometry at most once per
  // interval. Rebuilding on every pointer move must not starve the preview.
  final bool dragging;
  /// Retain the last booth frame while the same slide is edited in place.
  final bool editingSlide;
  final Duration delay;
  final Core core;
  final RenderOutput? request;
  final Widget Function(BuildContext context, Widget? frame, OutputPicture? info, bool failed) builder;

  @override
  State<DraftPicture> createState() => _DraftPictureState();
}

class _DraftPictureState extends State<DraftPicture> {
  // The core uses one compositor with four waiting slots. Leave room for
  // other clients, and drop queued work when the operator moves to a new cue.
  static final _pending = <_DraftPictureState>{};
  static int _active = 0;

  static void _drain() {
    while (_active < 2 && _pending.isNotEmpty) {
      final next = _pending.first;
      _pending.remove(next);
      _active++;
      unawaited(next._render().whenComplete(() {
        _active--;
        _drain();
      }));
    }
  }

  // A transition from inspector to editor can reuse the exact same pixels
  // while the larger rendering is in flight. Do not retain a separate cache.
  static _DraftPictureState? _preview;

  static RenderOutput _appearance(RenderOutput request) {
    final copy = request.deepCopy()..clearWidth();
    // The editor assigns working IDs and names to the same preset.
    if (copy.preset.hasLook()) copy.preset.look..clearId()..clearName()..clearArchived();
    if (copy.preset.hasStage()) copy.preset.stage..clearId()..clearName();
    return copy;
  }

  ui.Image? _openingFrame() {
    final previous = _preview;
    final next = widget.request;
    if (widget.waiting == null || next == null || previous == null || previous == this ||
        !previous.mounted || previous._info == null || !identical(previous.widget.core, widget.core)) {
      return null;
    }
    final last = previous.widget.request;
    if (last == null || last.screenId != next.screenId || _appearance(last) != _appearance(next)) return null;
    return previous._image?.clone();
  }

  Timer? _wait;
  bool _busy = false, _failed = false;
  ui.Image? _image;
  OutputPicture? _info;
  var _generation = 0;

  @override
  void initState() {
    super.initState();
    widget.core.link.addListener(_connectionChanged);
    _schedule(initial: true);
  }

  bool get _offline => widget.core.link.value == Link.lost || widget.core.link.value == Link.connecting;

  void _connectionChanged() {
    if (widget.request == null || widget.core.protocolMinor < 23) return;
    // Slow is still the same connection. A lost session invalidates even
    // a matching preview: the booth may have changed while disconnected.
    if (_offline || _failed && widget.core.link.value == Link.ok) {
      setState(() => _schedule(immediate: true));
    }
  }

  @override
  void didUpdateWidget(DraftPicture oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.core != widget.core) {
      oldWidget.core.link.removeListener(_connectionChanged);
      widget.core.link.addListener(_connectionChanged);
    }
    if (oldWidget.request != widget.request || oldWidget.core != widget.core) {
      final a = oldWidget.request, b = widget.request;
      final same = a != null && b != null && a.screenId == b.screenId && a.playback == b.playback &&
          oldWidget.core == widget.core && (a.slide == b.slide && a.next == b.next ||
              widget.editingSlide && a.slide.id.isNotEmpty && a.slide.id == b.slide.id && a.next.id == b.next.id);
      if (same && oldWidget.dragging && widget.dragging &&
          (_busy || _wait?.isActive == true || _pending.contains(this))) {
        return;
      }
      _schedule(keep: same, immediate: oldWidget.dragging != widget.dragging);
    }
  }

  void _schedule({bool keep = false, bool initial = false, bool immediate = false}) {
    _generation++;
    _wait?.cancel();
    _pending.remove(this);
    if (!keep) {
      _image?.dispose();
      _image = initial ? _openingFrame() : null;
    }
    _info = null;
    _failed = widget.request != null && _offline;
    if (_failed || _busy || widget.request == null || widget.core.protocolMinor < 23) return;
    final interval = widget.dragging ? const Duration(milliseconds: 32) : widget.delay;
    _wait = Timer(immediate || initial && widget.waiting != null ? Duration.zero : interval, () {
      _pending.add(this);
      _drain();
    });
  }

  Future<void> _render() async {
    final n = _generation;
    final req = widget.request;
    if (req == null || _busy) return;
    _busy = true;
    ui.Image? image;
    try {
      final response = await widget.core.request(Request(renderOutput: req), timeout: const Duration(seconds: 8));
      if (!mounted || n != _generation) return;
      final info = response.outputPicture;
      if (info.png.isEmpty) throw const FormatException();
      final codec = await ui.instantiateImageCodec(Uint8List.fromList(info.png));
      try {
        image = (await codec.getNextFrame()).image;
      } finally {
        codec.dispose();
      }
      if (!mounted || n != _generation || !widget.dragging && req != widget.request) return;
      setState(() {
        if (widget.waiting != null) _preview = this;
        _info = info;
        _image?.dispose();
        _image = image;
        image = null;
      });
    } on Object {
      if (mounted && n == _generation && req == widget.request) {
        setState(() {
          _failed = true;
          _image?.dispose();
          _image = null;
        });
      }
    } finally {
      image?.dispose();
      _busy = false;
      if (mounted && (n != _generation || req != widget.request)) {
        _schedule(keep: true, immediate: !widget.dragging);
      }
    }
  }

  @override
  void dispose() {
    widget.core.link.removeListener(_connectionChanged);
    if (_preview == this) _preview = null;
    _wait?.cancel();
    _pending.remove(this);
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(
    context, _image != null
        ? RawImage(image: _image, fit: BoxFit.fill, filterQuality: FilterQuality.medium)
        : !_failed && widget.request != null && widget.core.protocolMinor >= 23 ? widget.waiting : null,
    _info, _failed,
  );
}
