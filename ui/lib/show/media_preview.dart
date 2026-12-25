import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../api/client.dart' show CoreError;
import '../api/pb/api.pb.dart' hide Align, Image;
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../plan/plan.dart' show isVideo;
import '../state/show.dart';

final _pathSeparator = RegExp(r'[/\\]');

String mediaFileName(String path) => path.split(_pathSeparator).last;

bool matchesMedia(MediaAsset asset, String query, String? detail) =>
    query.isEmpty || asset.name.toLowerCase().contains(query) ||
    asset.collection.toLowerCase().contains(query) ||
    (detail?.toLowerCase().contains(query) ?? false) ||
    mediaFileName(asset.path).toLowerCase().contains(query);

/// Keep names short, but distinguish homonyms even when filtering hides a sibling.
Map<String, String> mediaDisambiguation(Iterable<MediaAsset> assets) {
  final first = <String, MediaAsset>{};
  final duplicates = <String, Map<String, MediaAsset>>{};
  for (final asset in assets) {
    final key = asset.name.toLowerCase();
    final previous = first.putIfAbsent(key, () => asset);
    if (previous.path != asset.path) {
      (duplicates[key] ??= {previous.path: previous})[asset.path] = asset;
    }
  }
  final details = <String, String>{};
  for (final group in duplicates.values) {
    bool distinct(Map<String, String> labels, {bool exact = false}) {
      final keys = labels.values.map((v) => exact ? v : v.toLowerCase()).toSet();
      if (keys.contains('') || keys.length != group.length) return false;
      details.addAll(labels);
      return true;
    }
    if (distinct(group.map((path, a) => MapEntry(path, a.collection)))) continue;
    final parts = {for (final path in group.keys) path: path.split(_pathSeparator).reversed.toList()};
    final formats = parts.map((path, p) => MapEntry(path, p.first.split('.').last.toUpperCase()));
    if (distinct(formats)) continue;
    final filenames = parts.map((path, p) => MapEntry(path, p.first));
    if (distinct(filenames, exact: true)) continue;
    final mixed = formats.values.toSet().length > 1;
    for (var depth = 1; ; depth++) {
      final labels = parts.map((path, p) => MapEntry(path, [
        if (mixed) formats[path]!,
        p.skip(1).take(depth).toList().reversed.join('/'),
      ].join(' · ')));
      if (distinct(labels, exact: true)) break;
      // Use the shortest distinct suffix, including case on Linux. Avoid
      // showing the full path when e.g. a folder contains Logo.png and logo.png.
      if (distinct(parts.map((path, p) => MapEntry(path, p.take(depth + 1).toList().reversed.join('/'))), exact: true)) break;
      if (parts.values.every((p) => p.length <= depth + 1)) break;
    }
  }
  return details;
}

String clipTime(int ms, {bool precise = false, String separator = '.'}) {
  final seconds = ms ~/ 1000;
  String two(int n) => n.toString().padLeft(2, '0');
  final whole = seconds < 3600
      ? '${seconds ~/ 60}:${two(seconds % 60)}'
      : '${seconds ~/ 3600}:${two(seconds ~/ 60 % 60)}:${two(seconds % 60)}';
  if (!precise || ms % 1000 == 0) return whole;
  final fraction = (ms % 1000).toString().padLeft(3, '0').replaceFirst(RegExp(r'0+$'), '');
  return '$whole$separator$fraction';
}

String segmentTimerLabel(S s, SegmentCountdown timer) {
  if (timer.hasTargetMinute()) {
    final minute = timer.targetMinute;
    final time = '${(minute ~/ 60).toString().padLeft(2, '0')}:${(minute % 60).toString().padLeft(2, '0')}';
    return '${s.segTimer} → $time';
  }
  if (timer.followServiceStart) return s.segTimer;
  return '${s.segTimer} ${clipTime(timer.seconds * 1000).padLeft(5, '0')}';
}

int? mediaDuration(MediaPoster? poster) {
  if (poster == null || !poster.hasDuration() || !poster.duration.isFinite || poster.duration <= 0) return null;
  final ms = (poster.duration * 1000).round();
  return ms > 0 && ms <= 0xffffffff ? ms : null;
}

String endLabel(S s, MediaEnd end) => switch (end) {
  MediaEnd.MEDIA_END_NEXT => s.clipNext,
  MediaEnd.MEDIA_END_LOOP => s.clipLoop,
  _ => s.clipHold,
};

int segmentSeconds(SegmentMedia? media) => media != null && media.seconds > 0 ? media.seconds : 10;

/// A draft render passes through the same frame validation as a saved segment.
SegmentCountdown defaultSegmentCountdown() => SegmentCountdown(
  seconds: 900,
  frame: OverlayFrame(x: 7100, y: 7900, width: 2400, height: 1600),
  font: 'Noto Sans',
  bold: true,
  backing: true,
  colorRgb: 0xffffff,
);

/// Stored intervals do not affect a segment that waits for the operator.
bool segmentTimingChanged(SegmentMedia saved, SegmentMedia live) =>
    saved.advance != live.advance ||
    saved.advance && (saved.repeat != live.repeat || segmentSeconds(saved) != segmentSeconds(live));

String segmentTiming(S s, SegmentMedia? media, {bool video = false, bool slides = false}) {
  if (media?.advance != true) return video ? s.segWaitVideo : s.segWait;
  if (video) return s.segVideoNext;
  final seconds = segmentSeconds(media).toString();
  return slides ? s.segSlideTimed(seconds) : s.segTimed(seconds);
}

String mediaTiming(S s, MediaItem item, SegmentMedia? segment, {bool source = false, bool compact = false, bool lastInSegment = false}) {
  final p = item.playback;
  final video = isVideo(item.path);
  if (!video && (segment?.advance != true || lastInSegment)) return s.segWait;
  if (video && lastInSegment && p.onEnd != MediaEnd.MEDIA_END_LOOP) return s.segWaitVideo;
  if (!item.hasPlayback() || p.onEnd == MediaEnd.MEDIA_END_INHERIT) {
    if (compact && !video) return s.clipSeconds(segmentSeconds(segment).toString());
    final rule = segmentTiming(s, segment, video: video);
    return source ? s.segRule(rule) : rule;
  }
  return switch (p.onEnd) {
    MediaEnd.MEDIA_END_NEXT => video ? s.segVideoNext :
        compact ? s.clipSeconds(p.imageSeconds.toString()) : s.segTimed(p.imageSeconds.toString()),
    MediaEnd.MEDIA_END_LOOP => s.segLoopClip,
    _ => video ? s.segWaitVideo : s.segWait,
  };
}

String slideTiming(S s, CardTiming timing) => switch (timing.onEnd) {
  MediaEnd.MEDIA_END_HOLD => s.segWait,
  MediaEnd.MEDIA_END_LOOP => '${s.segLoopCard} · ${s.segSlideTimed(timing.seconds.toString())}',
  _ => s.segSlideTimed(timing.seconds.toString()),
};

double screenAspect(ScreenInfo? output) =>
    output != null && output.width > 0 && output.height > 0 ? output.width / output.height : 16 / 9;

String fileDetails(MediaPoster? poster) {
  if (poster == null) return '';
  final bytes = poster.fileBytes.toDouble();
  return [
    if (poster.width > 0 && poster.height > 0) '${poster.width} × ${poster.height}',
    if (poster.codec.isNotEmpty) poster.codec.toUpperCase(),
    if (bytes > 0) bytes < 1e6 ? '${(bytes / 1000).ceil()} KB' : '${(bytes / 1e6).toStringAsFixed(1)} MB',
  ].join('  ·  ');
}

// One decode when the same file is visible in the grid, inspector and output editor.
typedef _PosterKey = (String, int, int?, bool, bool);
final _inFlight = Expando<Map<_PosterKey, Future<MediaPoster?>>>();

Future<MediaPoster?> loadPoster(Core core, String path, {int at = 0, int? end, bool motion = false, bool preserveAlpha = false}) {
  final requests = _inFlight[core] ??= {};
  final alpha = preserveAlpha && !isVideo(path);
  final key = (path, at, end, motion, alpha);
  return requests.putIfAbsent(key, () async {
    try {
      final response = await core.request(
        Request(mediaPoster: MediaPosterRequest(path: path, startMs: at, endMs: end, motion: motion, preserveAlpha: alpha)),
        timeout: const Duration(seconds: 8),
      );
      final poster = response.mediaPoster;
      return poster.jpeg.isEmpty && poster.png.isEmpty ? null : poster;
    } on CoreError {
      return null;
    } finally {
      requests.remove(key);
    }
  });
}

Widget posterImage(MediaPoster poster, {required BoxFit fit, required Widget fallback, ImageFrameBuilder? frameBuilder}) {
  final bytes = poster.png.isEmpty ? poster.jpeg : poster.png;
  return Image.memory(bytes is Uint8List ? bytes : Uint8List.fromList(bytes),
    fit: fit, gaplessPlayback: frameBuilder == null, frameBuilder: frameBuilder, excludeFromSemantics: true,
    errorBuilder: (context, error, stack) => fallback,
  );
}

class _PosterTicket {
  final result = Completer<MediaPoster?>();
  int viewers = 1;
}

/// One small decode at a time for mounted cards. Scrolling drops work before it reaches the core.
class LibraryPosters extends ChangeNotifier {
  LibraryPosters(this.core);
  final Core core;
  final _cache = <String, MediaPoster?>{};

  /// The last picture of each file. It stays in view while a changed library asks for the file again.
  static final _recent = Expando<Map<String, MediaPoster>>();
  Map<String, MediaPoster> get _last => _recent[core] ??= {};
  final _waiting = <String, _PosterTicket>{};
  String? _loading;
  bool _disposed = false;
  String? _invalidated;

  bool unavailable(String path) => _cache.containsKey(path) && _cache[path] == null;

  /// Re-read one file on demand. The gallery, its details and its action
  /// subscribe to the same new ticket, so a retry decodes only one frame.
  void retry(String path) {
    if (_disposed || _waiting.containsKey(path)) return;
    _cache.remove(path);
    _last.remove(path);
    _invalidated = path;
    notifyListeners();
    _invalidated = null;
  }

  _PosterTicket _attach(String path) {
    if (_cache.containsKey(path)) {
      final poster = _cache.remove(path);
      _cache[path] = poster;
      return _PosterTicket()..result.complete(poster);
    }
    if (_waiting[path] case final pending?) {
      pending.viewers++;
      return pending;
    }
    final ticket = _PosterTicket();
    _waiting[path] = ticket;
    scheduleMicrotask(_next);
    return ticket;
  }

  void _detach(String path, _PosterTicket ticket) {
    if (--ticket.viewers == 0 && _waiting[path] == ticket && _loading != path) {
      _waiting.remove(path);
      ticket.result.complete(null);
    }
  }

  Future<void> _next() async {
    if (_disposed || _loading != null || _waiting.isEmpty) return;
    final entry = _waiting.entries.first;
    _loading = entry.key;
    final poster = await loadPoster(core, entry.key);
    _last.remove(entry.key);
    if (poster != null) _last[entry.key] = poster;
    if (_last.length > 60) _last.remove(_last.keys.first);
    if (_disposed) return;
    _waiting.remove(entry.key);
    _cache[entry.key] = poster;
    if (_cache.length > 40) _cache.remove(_cache.keys.first);
    entry.value.result.complete(poster);
    _loading = null;
    unawaited(_next());
  }

  @override
  void dispose() {
    _disposed = true;
    for (final ticket in _waiting.values) {
      ticket.result.complete(null);
    }
    _waiting.clear();
    _cache.clear();
    super.dispose();
  }
}

class WithLibraryPoster extends StatefulWidget {
  const WithLibraryPoster({super.key, required this.cache, required this.media, required this.builder, this.loading, this.unavailable});
  final LibraryPosters cache;
  final MediaAsset media;
  final Widget? loading, unavailable;
  final Widget Function(BuildContext, MediaPoster?) builder;

  @override
  State<WithLibraryPoster> createState() => _WithLibraryPosterState();
}

class _WithLibraryPosterState extends State<WithLibraryPoster> {
  _PosterTicket? _ticket;
  bool _needsPoster(MediaAsset media) => !media.missing && (media.video || widget.cache.core.protocolMinor >= 21);

  @override
  void initState() {
    super.initState();
    widget.cache.addListener(_retry);
    _attach();
  }

  void _retry() {
    if (widget.cache._invalidated != widget.media.path) return;
    if (_ticket case final ticket?) widget.cache._detach(widget.media.path, ticket);
    setState(_attach);
  }

  void _attach() {
    _ticket = _needsPoster(widget.media) ? widget.cache._attach(widget.media.path) : null;
  }

  @override
  void didUpdateWidget(covariant WithLibraryPoster old) {
    super.didUpdateWidget(old);
    if (old.cache != widget.cache) {
      old.cache.removeListener(_retry);
      widget.cache.addListener(_retry);
    }
    if (old.media.path != widget.media.path || old.cache != widget.cache || _needsPoster(old.media) != _needsPoster(widget.media)) {
      if (_ticket case final ticket?) old.cache._detach(old.media.path, ticket);
      _attach();
    }
  }

  @override
  void dispose() {
    widget.cache.removeListener(_retry);
    if (_ticket case final ticket?) widget.cache._detach(widget.media.path, ticket);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _ticket == null
      ? widget.builder(context, null)
      : FutureBuilder<MediaPoster?>(
          key: ValueKey(_ticket),
          future: _ticket!.result.future,
          // A cached page is already visible in the grid. Opening it at
          // full size must not flash a loading screen for a completed future.
          initialData: widget.cache._cache[widget.media.path] ?? widget.cache._last[widget.media.path],
          builder: (context, state) {
            if (state.connectionState == ConnectionState.waiting && !state.hasData && widget.loading != null) return widget.loading!;
            if (state.connectionState == ConnectionState.done && state.data == null && widget.unavailable != null) {
              return widget.unavailable!;
            }
            return widget.builder(context, state.data);
          },
        );
}

/// The same preview on the card and in Live. A file request never starts a player.
/// Scrubbing coalesces changes and late replies cannot replace a newer selection.
class MediaPreview extends StatefulWidget {
  const MediaPreview({
    super.key, required this.core, required this.path, required this.fill, required this.label,
    this.at = 0, this.initial, this.onLoaded, this.retry = true, this.debounce = false, this.composite = false,
  });
  final Core core;
  final String path, label;
  final int at;
  final bool fill, retry, debounce, composite;
  final MediaPoster? initial;
  final ValueChanged<MediaPoster?>? onLoaded;

  @override
  State<MediaPreview> createState() => _MediaPreviewState();
}

class _MediaPreviewState extends State<MediaPreview> {
  MediaPoster? _poster;
  int _request = 0;
  Timer? _wait;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(MediaPreview old) {
    super.didUpdateWidget(old);
    if (old.core != widget.core || old.path != widget.path || old.at != widget.at || old.composite != widget.composite) {
      if (old.path != widget.path || old.core != widget.core) _poster = null;
      _schedule();
    }
  }

  void _schedule({bool retry = false}) {
    _wait?.cancel();
    final request = ++_request;
    if (widget.initial != null && !retry) {
      _poster = widget.initial;
      _busy = false;
      return;
    }
    _busy = true;
    _wait = Timer(widget.debounce && !retry ? const Duration(milliseconds: 160) : Duration.zero, () async {
      final result = await loadPoster(widget.core, widget.path, at: widget.at, preserveAlpha: widget.composite);
      if (!mounted || request != _request) return;
      setState(() {
        _busy = false;
        _poster = result;
      });
      widget.onLoaded?.call(result);
    });
  }

  @override
  void dispose() {
    _wait?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final fallback = Center(child: Padding(
      padding: const EdgeInsets.all(MpSpace.s1),
      child: _busy ? Text(s.libraryLoading, style: t.caption, overflow: TextOverflow.ellipsis)
          : widget.retry ? MpButton(label: s.clipRetry, icon: MpIcons.reset, tooltip: s.clipRetryTip, onPressed: () => setState(() => _schedule(retry: true)))
          : Text(s.clipUnavailable, style: t.caption, overflow: TextOverflow.ellipsis),
    ));
    return Semantics(image: true, label: widget.label, child: ColoredBox(
      color: widget.composite ? const Color(0x00000000) : t.c.bgMat,
      child: _poster == null ? fallback : posterImage(_poster!, fit: widget.fill ? BoxFit.cover : BoxFit.contain, fallback: fallback),
    ));
  }
}
