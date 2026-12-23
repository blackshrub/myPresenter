import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../api/client.dart' show CoreClient, CoreError, Link;
import '../api/pb/api.pb.dart' hide Align, Image;
import '../design/dialog.dart';
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../editors/draw.dart' show Checker;
import '../l10n/strings.dart';
import '../plan/plan.dart' show isVideo;
import '../platform/browser_picture_stub.dart' if (dart.library.js_interop) '../platform/browser_picture.dart';
import '../settings/fields.dart' show ChoiceMenu;
import '../show/keys.dart';
import '../show/media_preview.dart';
import '../show/output_status.dart' show screenLabel;
import '../state/show.dart';

part 'clip_preview.dart';

typedef SavePlayback = Future<void> Function(MediaItem original, MediaPlayback? settings);

String playbackTitle(S s, int protocol, bool video, bool autoplay) {
  if (video) return protocol >= 24 ? s.layoutMediaTrim : s.clipEdit;
  if (protocol < 24) return protocol >= 22 && autoplay ? s.segPictureEdit : s.clipFraming;
  return autoplay ? s.layoutCardDwell : s.segMusicOnCard;
}

/// Accept seconds, mm:ss and h:mm:ss. Fractions are milliseconds in either locale.
int? parseClipTime(String text) {
  final parts = text.trim().replaceFirst(',', '.').split(':');
  if (parts.isEmpty || parts.length > 3 || !RegExp(r'^\d{1,7}(\.\d{1,3})?$').hasMatch(parts.last)) return null;
  final seconds = parts.last.split('.');
  int total = int.parse(seconds.first);
  if (parts.length > 1 && total >= 60) return null;
  for (var i = 1; i < parts.length; i++) {
    final part = parts[parts.length - i - 1];
    if (!RegExp(r'^\d{1,6}$').hasMatch(part)) return null;
    final value = int.parse(part);
    if (i == 1 && parts.length == 3 && value >= 60) return null;
    total += value * (i == 1 ? 60 : 3600);
  }
  final ms = total * 1000 + (seconds.length == 2 ? int.parse(seconds.last.padRight(3, '0')) : 0);
  return ms <= 0xffffffff ? ms : null;
}

int? validSeconds(String text) {
  final value = int.tryParse(text.trim());
  return value == null || value < 1 || value > 86400 ? null : value;
}

String _time(int ms, S s) => clipTime(ms, precise: true, separator: s.localeName == 'id' ? ',' : '.');

/// A single entry point on the selected standalone card. Edits use a private draft
/// so a library refresh or a different operator cannot silently replace its source.
class MediaCard extends StatefulWidget {
  const MediaCard({
    super.key, required this.core, required this.media, required this.screens, this.segment, this.save, this.replace, this.returnFocus, this.fixTrim, this.previewInInspector = true,
    this.nextCard,
  });
  final Core core;
  final MediaItem media;
  final List<ScreenInfo> screens;
  final SegmentMedia? segment;
  final SavePlayback? save;
  final VoidCallback? replace;
  final FocusNode? returnFocus;
  final VoidCallback? fixTrim;
  final bool previewInInspector;
  final String? nextCard;

  @override
  State<MediaCard> createState() => MediaCardState();
}

class MediaCardState extends State<MediaCard> {
  final _dialog = OverlayPortalController();
  final _edit = FocusNode();
  MediaPoster? _poster;
  MediaItem? _original;
  bool _failed = false;
  Timer? _loadInfo;

  @override
  void initState() {
    super.initState();
    _checkTrim();
    _scheduleInfo();
  }

  // The output preview already draws the screen. Fetch just one poster
  // for the selected clip's duration and audio, shared with the trim sheet.
  void _scheduleInfo() {
    _loadInfo?.cancel();
    if (widget.previewInInspector || !isVideo(widget.media.path)) return;
    final path = widget.media.path;
    final start = widget.media.playback.startMs;
    _loadInfo = Timer(const Duration(milliseconds: 140), () async {
      final info = await loadPoster(widget.core, path, at: start);
      if (mounted && widget.media.path == path && widget.media.playback.startMs == start && info != null) {
        setState(() => _poster = info);
      }
    });
  }

  void _checkTrim() {
    if (widget.fixTrim == null || widget.save == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.fixTrim == null || widget.save == null) return;
      widget.fixTrim!();
      open();
    });
  }

  @override
  void didUpdateWidget(MediaCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _checkTrim();
    if (oldWidget.media.path != widget.media.path || oldWidget.media.playback.startMs != widget.media.playback.startMs ||
        oldWidget.previewInInspector != widget.previewInInspector) {
      _poster = null;
      _failed = false;
      _scheduleInfo();
    }
  }

  void open() {
    if (widget.save == null || _dialog.isShowing) return;
    _original = widget.media.deepCopy();
    _dialog.show();
  }

  void _close() {
    _dialog.hide();
    if (widget.save != null) _edit.requestFocus();
  }

  @override
  void dispose() {
    _loadInfo?.cancel();
    _edit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final item = widget.media;
    final output = widget.screens.firstOrNull;
    final video = isVideo(item.path);
    final p = item.playback;
    final autoplay = widget.segment?.advance == true;
    final musicOnly = !video && !autoplay && widget.core.protocolMinor >= 24;
    final music = widget.segment?.musicTracks.isNotEmpty == true;
    final end = p.hasEndMs() ? p.endMs : mediaDuration(_poster);
    final summary = [
      if (video && end != null && end > p.startMs) _time(end - p.startMs, s),
      if (musicOnly && music)
        p.pauseMusic ? s.pause : s.segKeepMusic
      else if (widget.core.protocolMinor >= 22 && (video || autoplay))
        mediaTiming(s, item, widget.segment, source: widget.previewInInspector, compact: !widget.previewInInspector,
          lastInSegment: widget.segment != null && widget.nextCard == null)
      else if (video) endLabel(s, p.onEnd),
      if (video && _poster?.hasAudioTrack == false) s.clipNoAudio
      else if (video && p.hasVolumePercent() && p.volumePercent == 0) s.clipMuted,
      if (p.fill && widget.previewInInspector) s.clipFill,
    ].join('  ·  ');
    final label = s.clipReviewOutput(screenLabel(s, output?.name ?? 'Screen'));
    return OverlayPortal(
      controller: _dialog,
      overlayChildBuilder: (context) => _PlaybackSheet(
        core: widget.core, original: _original!, screens: widget.screens, segment: widget.segment, nextCard: widget.nextCard,
        initial: widget.media == _original ? _poster : null,
        save: widget.save, close: _close,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (widget.previewInInspector) Center(child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: 206 * math.min(t.textScale, 1.4)),
          child: AspectRatio(aspectRatio: screenAspect(output), child: ClipRRect(
            borderRadius: BorderRadius.circular(MpRadius.card),
            child: MediaPreview(
              core: widget.core, path: item.path, label: label, fill: p.fill, at: p.startMs,
              onLoaded: (poster) => setState(() { _poster = poster; _failed = poster == null; }),
            ),
          )),
        )),
        if (_failed)
          Text(s.clipUnavailable, style: t.caption.copyWith(color: t.c.warn))
        else if (widget.previewInInspector && fileDetails(_poster).isNotEmpty)
          Text(fileDetails(_poster), style: t.caption),
        if (!musicOnly || music) MpDisclosureRow(
          label: playbackTitle(s, widget.core.protocolMinor, video, autoplay),
          icon: video ? MpIcons.film : musicOnly ? MpIcons.song : MpIcons.timer, summary: summary,
          focusNode: _edit, onPressed: widget.save == null ? null : open,
        ),
        if (widget.replace != null)
          MpButton(tooltip: s.clipReplaceTip, label: s.clipReplace, icon: MpIcons.doc, focusNode: widget.returnFocus,
            expand: true, kind: ButtonKind.ghost, onPressed: widget.replace),
      ]),
    );
  }
}

class _PlaybackSheet extends StatefulWidget {
  const _PlaybackSheet({
    required this.core, required this.original, required this.screens, required this.segment,
    required this.initial, required this.save, required this.close, required this.nextCard,
  });
  final Core core;
  final MediaItem original;
  final String? nextCard;
  bool get lastInSegment => segment != null && nextCard == null;
  final List<ScreenInfo> screens;
  final SegmentMedia? segment;
  final MediaPoster? initial;
  final SavePlayback? save;
  final VoidCallback close;

  @override
  State<_PlaybackSheet> createState() => _PlaybackSheetState();
}

class _PlaybackSheetState extends State<_PlaybackSheet> {
  final _seconds = TextEditingController();
  final _secondsNode = FocusNode();
  bool get _nativeTiming => widget.core.protocolMinor >= 22;
  bool get _showTiming => _video || _nativeTiming && widget.segment?.advance == true;
  bool get _showMusic => _nativeTiming && widget.segment?.musicTracks.isNotEmpty == true;
  final _start = TextEditingController(), _end = TextEditingController();
  final _volume = TextEditingController(), _fade = TextEditingController();
  final _startNode = FocusNode(), _endNode = FocusNode(), _volumeNode = FocusNode(), _fadeNode = FocusNode();
  final _trackNode = FocusNode(debugLabel: 'clip playhead');
  final _playbackScroll = ScrollController(keepScrollOffset: false);
  late final bool _video = isVideo(widget.original.path);
  late final _review = _ClipPreview(widget.core, widget.original.path);
  bool get _pictureSheet => !_video && widget.core.protocolMinor >= 24;
  late bool _fill;
  late MediaEnd _after;
  bool? _pauseMusic;
  bool _initialized = false, _writing = false, _audio = false;
  bool _saving = false, _loading = false, _unavailable = false, _confirming = false;
  String? _error, _screenId;
  MediaPoster? _meta;
  int? _length;
  ({int first, int last})? _zoom;
  int _ticket = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    _meta = widget.initial;
    _length = mediaDuration(_meta);
    _setDraft(widget.original.hasPlayback() ? widget.original.playback : null);
    for (final field in [_start, _end, _volume, _fade, _seconds]) {
      field.addListener(_changed);
    }
    _startNode.addListener(_focusTime);
    _endNode.addListener(_focusTime);
    if (_video) {
      _start.addListener(() => _inspectPoint(false));
      _end.addListener(() => _inspectPoint(true));
    }
    if (_meta == null) unawaited(_load());
  }

  Future<void> _load() async {
    final ticket = ++_ticket;
    _loading = true;
    final meta = await loadPoster(widget.core, widget.original.path);
    if (!mounted || _ticket != ticket) return;
    setState(() {
      _loading = false;
      _unavailable = meta == null;
      _meta = meta;
      _length = mediaDuration(meta);
      if (_length != null && _end.text.isEmpty) {
        _writing = true;
        _end.text = _time(_length!, S.of(context));
        _writing = false;
      }
    });
  }

  void _setDraft(MediaPlayback? original) {
    _zoom = null;
    final p = original ?? MediaPlayback();
    final s = S.of(context);
    _writing = true;
    // New booths edit framing in the screen layout. Reset only the controls shown here.
    _fill = widget.core.protocolMinor >= 24 ? widget.original.playback.fill : p.fill;
    _after = original == null && _nativeTiming ? MediaEnd.MEDIA_END_INHERIT : p.onEnd;
    final music = _showMusic ? p : widget.original.playback;
    _pauseMusic = music.hasPauseMusic() ? music.pauseMusic : null;
    _seconds.text = (p.hasImageSeconds() ? p.imageSeconds : segmentSeconds(widget.segment)).toString();
    _audio = p.hasVolumePercent() || p.hasAudioFadeMs();
    _start.text = _time(p.startMs, s);
    _end.text = p.hasEndMs() ? _time(p.endMs, s) : _length == null ? '' : _time(_length!, s);
    _volume.text = (p.hasVolumePercent() ? p.volumePercent : 100).toString();
    _fade.text = (p.hasAudioFadeMs() ? p.audioFadeMs : 150).toString();
    if (_video) _review.seek(p.startMs);
    _error = null;
    _writing = false;
  }

  void _changed() {
    if (!_writing) setState(() => _error = null);
  }

  void _focusTime() {
    if (_startNode.hasFocus || _endNode.hasFocus) _inspectPoint(_endNode.hasFocus);
  }

  void _inspectPoint(bool out) {
    if (_writing || !_video) return;
    final time = out ? _outMs : _inMs;
    _keepVisible(time);
    if (time == null || _length != null && time > _length!) {
      _review.pause();
      return;
    }
    _review.seek(time, end: out);
  }

  void _setPoint(bool out, int ms) {
    _trackNode.requestFocus();
    final field = out ? _end : _start;
    field.text = _time(ms, S.of(context));
    _inspectPoint(out);
  }

  void _mark(bool out) {
    if (out || !_review.playing) return _setPoint(out, _review.position);
    // Keep watching for the out point after marking the in point.
    _trackNode.requestFocus();
    _writing = true;
    _start.text = _time(_review.position, S.of(context));
    _writing = false;
    setState(() => _error = null);
  }

  void _seek(int ms) {
    _trackNode.requestFocus();
    final position = ms.clamp(0, _length!);
    _keepVisible(position);
    _review.seek(position, scrub: true, end: position == _length);
  }

  void _keepVisible(int? ms) {
    final zoom = _zoom;
    if (zoom != null && (ms == null || ms < zoom.first || ms > zoom.last)) _zoom = null;
  }

  void _toggleZoom(int start, int end, int length) {
    if (_zoom != null) {
      setState(() => _zoom = null);
      return;
    }
    // Freeze the scale until the operator leaves this part of the source.
    // Recomputing it while a handle moves would pull the cut under the pointer.
    final margin = math.max(1, (end - start) ~/ 2);
    final first = math.max(0, start - margin), last = math.min(length, end + margin);
    if (_review.position < first || _review.position > last || _review.playing && _review.position >= end) {
      _review.seek(start);
    }
    setState(() => _zoom = (first: first, last: last));
  }

  bool get _playable => _review.connected && _review.mayPlay && _length != null &&
      _inMs != null && _outMs != null && _outMs! <= _length! && _outMs! > _inMs!;

  void _togglePreview() {
    if (_review.playing) return _review.pause();
    if (!_playable) return;
    final fromHere = (_review.paused || _review.fromHere) && _review.position < _length!;
    final start = fromHere ? _review.position : _inMs!;
    final end = start >= _outMs! ? _length! : _outMs!;
    _keepVisible(end);
    unawaited(_review.play(start, end));
  }

  @override
  void dispose() {
    if (_video) _review.dispose();
    _trackNode.dispose();
    _playbackScroll.dispose();
    for (final controller in [_start, _end, _volume, _fade, _seconds]) {
      controller.dispose();
    }
    for (final node in [_startNode, _endNode, _volumeNode, _fadeNode, _secondsNode]) {
      node.dispose();
    }
    super.dispose();
  }

  int? get _inMs => parseClipTime(_start.text);
  int? get _outMs => _end.text.trim().isEmpty ? _length : parseClipTime(_end.text);
  int? _integer(TextEditingController c) => RegExp(r'^\d{1,4}$').hasMatch(c.text.trim()) ? int.tryParse(c.text.trim()) : null;
  bool get _hasAudio => _video && _meta?.hasAudioTrack == true;
  bool get _muted => _integer(_volume) == 0;
  int? get _fadeMs {
    final value = _integer(_fade);
    return value != null && value <= 5000 ? value : null;
  }
  bool get _invalidAudio => _hasAudio && ((_integer(_volume) ?? 151) > 150 || !_muted && _fadeMs == null);

  String? _validate(S s) {
    if (!_video) {
      if (_showTiming && _after == MediaEnd.MEDIA_END_NEXT && validSeconds(_seconds.text) == null) return s.segInvalidSeconds;
      return null;
    }
    final start = _inMs, end = _outMs;
    if (start == null || end == null && _end.text.trim().isNotEmpty) return s.clipFormat;
    if (end != null && end <= start || _length != null && (start >= _length! || end != null && end > _length!)) {
      return s.clipRangeError;
    }
    if (_invalidAudio) return s.clipAudioRange;
    return null;
  }

  MediaPlayback? _settings() {
    final saved = widget.original.playback;
    final p = MediaPlayback(fill: widget.core.protocolMinor >= 24 ? saved.fill : _fill, onEnd: _after);
    if (_showMusic && _pauseMusic != null) p.pauseMusic = _pauseMusic!;
    if (!_showMusic && saved.hasPauseMusic()) p.pauseMusic = saved.pauseMusic;
    if (!_showTiming) {
      p.onEnd = widget.original.hasPlayback() ? saved.onEnd : _nativeTiming ? MediaEnd.MEDIA_END_INHERIT : MediaEnd.MEDIA_END_HOLD;
      if (saved.hasImageSeconds()) p.imageSeconds = saved.imageSeconds;
    } else if (!_video && _after == MediaEnd.MEDIA_END_NEXT) {
      p.imageSeconds = validSeconds(_seconds.text)!;
    }
    if (_video) {
      p.startMs = _inMs!;
      if (_outMs != null && _outMs != _length) p.endMs = _outMs!;
      if (_hasAudio) {
        final volume = _integer(_volume)!;
        if (volume != 100) p.volumePercent = volume;
        // A muted clip can retain a valid fade for when the operator unmutes it.
        final fade = _fadeMs;
        if (fade != null && fade != 150) p.audioFadeMs = fade;
        if (fade == null && saved.hasAudioFadeMs()) p.audioFadeMs = saved.audioFadeMs;
      } else {
        if (saved.hasVolumePercent()) p.volumePercent = saved.volumePercent;
        if (saved.hasAudioFadeMs()) p.audioFadeMs = saved.audioFadeMs;
      }
    }
    return p.hasPauseMusic() || p.hasImageSeconds() || p.fill || p.startMs != 0 || p.hasEndMs() || p.onEnd != (_nativeTiming ? MediaEnd.MEDIA_END_INHERIT : MediaEnd.MEDIA_END_HOLD) ||
        p.hasVolumePercent() || p.hasAudioFadeMs() ? p : null;
  }

  bool _matches(MediaPlayback? original) {
    final p = original ?? MediaPlayback();
    final action = original == null && _nativeTiming ? MediaEnd.MEDIA_END_INHERIT : p.onEnd;
    if (widget.core.protocolMinor < 24 && _fill != p.fill || _showTiming && _after != action) return false;
    if (_showMusic && _pauseMusic != (p.hasPauseMusic() ? p.pauseMusic : null)) return false;
    if (!_video) return !_showTiming || _after != MediaEnd.MEDIA_END_NEXT || validSeconds(_seconds.text) == p.imageSeconds;
    if (_inMs != p.startMs || _outMs != (p.hasEndMs() ? p.endMs : _length) ||
        _outMs == null && _end.text.trim().isNotEmpty) {
      return false;
    }
    if (!_hasAudio) return true;
    if (_integer(_volume) != (p.hasVolumePercent() ? p.volumePercent : 100)) return false;
    final fade = _fadeMs;
    return _muted && fade == null || fade == (p.hasAudioFadeMs() ? p.audioFadeMs : 150);
  }

  bool get _changedPlayback => !_matches(widget.original.hasPlayback() ? widget.original.playback : null);

  Future<void> _cancel() async {
    if (_saving || _confirming) return;
    if (_video) _review.pause();
    if (_changedPlayback) {
      _confirming = true;
      final s = S.of(context);
      final discard = await confirm(Overlay.of(context), title: s.clipDiscardPrompt, body: s.clipDiscardBody,
        keep: s.segNotSaved, act: s.segDiscard, destructive: true);
      _confirming = false;
      if (!mounted || !discard) return;
    }
    widget.close();
  }

  void _selectTiming(MediaEnd value) {
    setState(() { _after = value; _error = null; });
    if (_video || value != MediaEnd.MEDIA_END_NEXT) return;
    _seconds.selection = TextSelection(baseOffset: 0, extentOffset: _seconds.text.length);
    _secondsNode.requestFocus();
  }

  bool _canApply(S s, Link link) => widget.save != null && (link == Link.ok || link == Link.slow) &&
      !_saving && !_loading && !_unavailable && !_confirming && _changedPlayback && _validate(s) == null;

  Future<void> _apply() async {
    final save = widget.save;
    if (save == null || !_canApply(S.of(context), widget.core.link.value)) return;
    if (_video) _review.pause();
    setState(() { _saving = true; _error = null; });
    try {
      await save(widget.original, _settings());
      if (mounted) widget.close();
    } on CoreError catch (e) {
      if (mounted) setState(() { _saving = false; _error = e.message; });
    }
  }

  Widget _field(S s, String label, TextEditingController value, FocusNode node, {bool time = false}) {
    final t = MpTheme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(label, style: t.label),
      const SizedBox(height: MpSpace.s0),
      MpTextField(
        name: label, controller: value, focusNode: node, onEscape: _cancel,
        hint: time ? '0:00' : null,
        keyboardType: time ? TextInputType.datetime : TextInputType.number,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) {
          if (_pictureSheet && node == _secondsNode) {
            if (_validate(s) != null) {
              node.requestFocus();
            } else {
              unawaited(_apply());
            }
            return;
          }
          final ms = time ? parseClipTime(value.text) : null;
          if (ms != null) value.text = _time(ms, s);
          node.unfocus();
        },
      ),
    ]);
  }

  bool _stackMarks(double width, MpTheme t) => width < 430 * t.textScale;

  Widget _trim(S s, MpTheme t) {
    final start = _inMs, end = _outMs;
    final length = _length;
    if (length == null && !widget.original.playback.hasEndMs() && widget.original.playback.startMs == 0) {
      return Text(s.clipUnknownLength, style: t.caption);
    }
    final valid = start != null && end != null && end > start && (length == null || end <= length);
    final zoom = _zoom;
    final zoomLabel = zoom == null ? s.clipZoomIn : s.clipZoomOut;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      LayoutBuilder(builder: (context, box) => ConstrainedBox(
        constraints: BoxConstraints(minHeight: t.height(MpHeight.control)),
        child: Row(children: [
          Expanded(child: Wrap(spacing: MpSpace.s2, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(s.clipTrim, style: t.bodyStrong),
            if (valid) Text('${s.clipLength}  ${_time(end - start, s)}',
              style: t.caption.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
          ])),
          if (length != null && valid && (zoom != null || (end - start) * 3 <= length))
            MpButton(
              icon: zoom == null ? MpIcons.zoomIn : MpIcons.zoomOut, kind: ButtonKind.ghost,
              label: box.maxWidth >= 462 * t.textScale ? zoomLabel : null,
              tooltip: zoomLabel,
              onPressed: () => _toggleZoom(start, end, length),
            ),
        ]),
      )),
      if (length != null) _RangeTrack(
        focus: _trackNode, position: _review.position.clamp(0, length), zoom: zoom,
        start: (start ?? 0).clamp(0, length - 1), end: (end ?? length).clamp(1, length), duration: length,
        onSeek: _seek, onEdit: _setPoint, onMark: _mark, onPlay: _togglePreview,
      ) else const SizedBox(height: MpSpace.s1),
      LayoutBuilder(builder: (context, box) {
        Widget mark(bool out) {
          final field = out ? _field(s, s.clipOut, _end, _endNode, time: true)
              : _field(s, s.clipIn, _start, _startNode, time: true);
          if (length == null) return field;
          final at = _review.position;
          final allowed = out ? at > (start ?? 0) && at <= length && at != end
              : at < (end ?? length) && at < length && at != start;
          final button = MpButton(
            label: out ? s.clipMarkEnd : s.clipMarkStart, kind: ButtonKind.quiet,
            tooltip: out ? '${s.clipMarkEnd} (O)' : '${s.clipMarkStart} (I)',
            onPressed: allowed ? () => _mark(out) : null,
          );
          if (_stackMarks(box.maxWidth, t)) {
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              field, const SizedBox(height: MpSpace.s0), button,
            ]);
          }
          return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(child: field), const SizedBox(width: MpSpace.s0), button,
          ]);
        }
        final first = mark(false);
        final last = mark(true);
        if (box.maxWidth < 208 * t.textScale) {
          return Column(children: [first, const SizedBox(height: MpSpace.s1), last]);
        }
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: first), const SizedBox(width: MpSpace.s2), Expanded(child: last),
        ]);
      }),
    ]);
  }

  Widget _inspector(S s, MpTheme t) {
    final next = widget.nextCard;
    final nextHint = !_nativeTiming ? s.clipAdvanceTip : widget.lastInSegment ? s.segVideoStopHint
        : next != null && next.isNotEmpty ? s.clipAutomaticTarget(next) : s.segPlayOnce;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (widget.core.protocolMinor < 24) ...[
        Text(s.clipFraming, style: t.bodyStrong),
        const SizedBox(height: MpSpace.s1),
        Segmented<bool>(
          values: [(false, s.clipFit), (true, s.clipFill)], selected: _fill,
          onSelect: (value) => setState(() => _fill = value),
        ),
        const SizedBox(height: MpSpace.s1),
        Text(_fill ? s.clipFillTip : s.clipFitTip, style: t.caption),
        const SizedBox(height: MpSpace.s3),
      ],
      if (_showTiming) ...[
        if (!_pictureSheet) ...[
          Text(_video ? s.clipAfter : s.segAdvance, style: t.bodyStrong),
          const SizedBox(height: MpSpace.s1),
        ],
        ChoiceMenu<MediaEnd>(
          label: _video ? s.clipAfter : s.layoutCardDwell,
          selectedLabel: !_video && _after == MediaEnd.MEDIA_END_INHERIT
              ? s.inspectorFollow(s.clipSeconds(segmentSeconds(widget.segment).toString())) : null,
          values: [
            if (_nativeTiming) (MediaEnd.MEDIA_END_INHERIT, s.segFollow),
            (MediaEnd.MEDIA_END_HOLD, !_nativeTiming ? s.clipHold : _video ? s.segWaitVideo : s.segWait),
            if (_video) (MediaEnd.MEDIA_END_LOOP, _nativeTiming ? s.segLoopClip : s.clipLoop),
            (MediaEnd.MEDIA_END_NEXT, !_nativeTiming ? s.clipNext : _video ? s.segVideoNext : s.segAfter),
          ],
          selected: _after, onSelect: _selectTiming,
        ),
        MpReveal(visible: _video && _after == MediaEnd.MEDIA_END_INHERIT,
          child: Padding(padding: const EdgeInsets.only(top: MpSpace.s1), child:
            Text(widget.segment?.advance == true ? nextHint : s.segRule(s.segWaitVideo), style: t.caption))),
        MpReveal(visible: _after == MediaEnd.MEDIA_END_NEXT,
          child: Padding(padding: const EdgeInsets.only(top: MpSpace.s1), child: _video
            ? Semantics(liveRegion: true, child: Text(nextHint,
                style: t.body.copyWith(color: t.c.warn)))
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _field(s, s.segPictureSeconds, _seconds, _secondsNode),
                if (_pictureSheet && validSeconds(_seconds.text) == null)
                  Semantics(liveRegion: true, child: Text(s.segInvalidSeconds, style: t.caption.copyWith(color: t.c.err))),
              ]))),
      ],
      if (_showMusic) ...[
        if (_showTiming || !_pictureSheet) ...[
          const SizedBox(height: MpSpace.s2),
          Text(s.segMusicOnCard, style: t.label),
          const SizedBox(height: MpSpace.s0),
        ],
        ChoiceMenu<int>(
          label: s.segMusicOnCard, selected: _pauseMusic == null ? 0 : _pauseMusic! ? 1 : 2,
          values: [
            (0, _video ? s.segFollowAudio : s.segFollowPicture),
            (1, s.segPauseMusic),
            if (_video || _pauseMusic == false) (2, s.segKeepMusic),
          ],
          onSelect: (v) => setState(() => _pauseMusic = v == 0 ? null : v == 1),
        ),
        MpReveal(visible: _pauseMusic == false && _hasAudio && !_muted,
          child: Padding(padding: const EdgeInsets.only(top: MpSpace.s1),
            child: Text(s.segMixWarning, style: t.caption.copyWith(color: t.c.warn)))),
      ],
      if (_video && _meta != null) ...[
        const SizedBox(height: MpSpace.s3),
        if (!_hasAudio)
          Text(s.clipNoAudio, style: t.caption)
        else ...[
          MpButton(
            tooltip: s.clipAudioTip,
            expanded: _audio, expand: true,
            label: '${s.audio}  ·  ${_muted ? s.clipMuted : '${_volume.text}%  ·  ${_fade.text} ms'}',
            kind: ButtonKind.quiet, onPressed: () => setState(() => _audio = !_audio),
          ),
          MpReveal(visible: _audio, child: Padding(padding: const EdgeInsets.only(top: MpSpace.s2), child:
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: _field(s, s.clipVolume, _volume, _volumeNode)),
              if (!_muted) ...[
                const SizedBox(width: MpSpace.s1),
                Expanded(child: _field(s, s.clipFade, _fade, _fadeNode)),
              ],
            ]))),
          if (_invalidAudio) ...[
            const SizedBox(height: MpSpace.s1),
            Semantics(liveRegion: true, child: Text(s.clipAudioRange, style: t.caption.copyWith(color: t.c.err))),
          ],
        ],
      ],
    ]);
  }

  Widget _transport(S s, MpTheme t) {
    final length = _length!;
    final play = _review.playing;
    final caption = play ? s.pause : _review.paused ? s.clipResume :
        _review.fromHere && _review.position < length ? s.clipPlayFromHere :
        _review.finished ? s.clipReplay : s.clipPlaySelection;
    final time = '${_time(_review.position, s)} / ${_time(length, s)}';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(spacing: MpSpace.s1, runSpacing: MpSpace.s0,
        alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Wrap(spacing: MpSpace.s0, runSpacing: MpSpace.s0, children: [
            MpButton(icon: MpIcons.clipStart, tooltip: s.clipGoStartTip, kind: ButtonKind.ghost,
              onPressed: _inMs == null || _inMs! >= length ? null : () {
                _trackNode.requestFocus();
                _inspectPoint(false);
              }),
            if (_review.mayPlay)
              SizedBox(width: 158 * t.textScale, child: MpButton(
                label: caption, icon: play ? MpIcons.pause : MpIcons.play,
                tooltip: play ? s.clipPauseTip : s.clipPlayTip(caption),
                onPressed: _playable || play ? () {
                  _trackNode.requestFocus();
                  _togglePreview();
                } : null,
              )),
            MpButton(icon: MpIcons.clipEnd, tooltip: s.clipGoEndTip, kind: ButtonKind.ghost,
              onPressed: _outMs == null || _outMs! > length ? null : () {
                _trackNode.requestFocus();
                _inspectPoint(true);
              }),
          ]),
          Text(time, style: t.caption.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
        ],
      ),
      if (kIsWeb && widget.core.protocolMinor < 34)
        Text(s.clipNeedsBooth, style: t.caption)
      else if (_review.failed)
        Semantics(liveRegion: true, child: Text(s.clipPreviewRetry, style: t.caption.copyWith(color: t.c.warn))),
    ]);
  }

  Widget _monitor(S s, MpTheme t, ScreenInfo? screen, {double videoHeight = 332}) {
    final output = screenLabel(s, screen?.name ?? 'Screen');
    final label = s.clipReviewOutput(output);
    final original = widget.original;
    final at = _video ? _review.still : 0;
    final seedAt = widget.initial == null ? 0 : original.playback.startMs;
    final modern = widget.core.protocolMinor >= 24;
    final frame = _video ? _review.image : null;
    final canInspect = _video && !_loading && !_unavailable && _length != null;
    final details = fileDetails(_meta);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (modern)
        Wrap(spacing: MpSpace.s1, runSpacing: MpSpace.s0, alignment: WrapAlignment.spaceBetween, children: [
          Text(canInspect ? s.clipPreviewSilent : s.layoutSourcePreview, style: t.label),
          if (details.isNotEmpty) Text(details, style: t.caption),
        ])
      else if (widget.screens.length > 1)
        ChoiceMenu<String>(
          label: s.clipScreen, selected: screen?.id,
          values: [for (final o in widget.screens) (o.id, '${screenLabel(s, o.name)}   ${o.width} × ${o.height}')],
          onSelect: (value) => setState(() => _screenId = value),
        )
      else Text(label, style: t.label, maxLines: 2, overflow: TextOverflow.ellipsis),
      const SizedBox(height: MpSpace.s1),
      Center(child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: modern ? videoHeight : math.min(videoHeight, 308)),
        child: AspectRatio(aspectRatio: modern ? 16 / 9 : screenAspect(screen), child: ClipRRect(
          borderRadius: BorderRadius.circular(MpRadius.control),
          child: ColoredBox(color: t.c.bgMat, child: Stack(fit: StackFit.expand, children: [
            if (_loading || _unavailable)
              Center(child: _loading ? Text(s.libraryLoading, style: t.caption) : MpButton(
                tooltip: s.clipRetryTip,
                label: s.clipRetry, icon: MpIcons.reset, onPressed: () => setState(() => unawaited(_load())),
              ))
            else if (frame != null)
              _review.picture(frame, fill: !modern && _fill)
            else MediaPreview(
              core: widget.core, path: original.path, label: canInspect ? s.clipPreviewSilent : label,
              fill: !modern && _fill, at: at, initial: at == seedAt ? _meta : null, debounce: true,
            ),
            if (canInspect && (_review.buffering || !modern))
              Positioned(left: MpSpace.s1, bottom: MpSpace.s1, right: MpSpace.s1, child: Align(
                alignment: Alignment.centerLeft,
                child: DecoratedBox(
                  decoration: BoxDecoration(color: t.c.bgMat, borderRadius: BorderRadius.circular(MpRadius.control)),
                  child: Padding(padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1, vertical: MpSpace.s0),
                    child: Text(_review.buffering ? s.libraryLoading : s.clipPreviewSilent, style: t.caption)),
                ),
              )),
          ])),
        )),
      )),
      if (canInspect) ...[
        const SizedBox(height: MpSpace.s1),
        _transport(s, t),
      ] else if (!modern && details.isNotEmpty) ...[
        const SizedBox(height: MpSpace.s1),
        Text(details, style: t.caption),
      ],
    ]);
  }

  Widget _body(S s, MpTheme t, bool wide, BoxConstraints slot) {
    if (_pictureSheet) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(MpSpace.s3),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (_unavailable) ...[
            MpButton(tooltip: s.clipRetryTip, label: s.clipRetry, icon: MpIcons.reset, onPressed: () => setState(() => unawaited(_load()))),
            const SizedBox(height: MpSpace.s2),
          ],
          _inspector(s, t),
        ]),
      );
    }
    final screen = widget.screens.where((o) => o.id == _screenId).firstOrNull ?? widget.screens.firstOrNull;
    // Keep the monitor, seek bar and both marks together above Apply. Shrink
    // the picture first, then let the panel scroll on very small windows.
    final viewerWidth = slot.maxWidth - 2 * MpSpace.s3 - (wide ? 278 * t.textScale + MpSpace.s4 : 0);
    final controls = 2 * MpSpace.s3 + 2 * MpSpace.s1 + 2 * MpSpace.s0 + _RangeTrack.height +
        2 * MpFont.lhCaption * t.textScale + 3 * t.height(MpHeight.control) +
        (_stackMarks(viewerWidth, t) ? MpSpace.s0 + t.height(MpHeight.control) : 0);
    final videoHeight = (slot.maxHeight - controls).clamp(138.0, 332.0);
    final viewer = !_video ? _monitor(s, t, screen) : ListenableBuilder(
      listenable: _review,
      builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _monitor(s, t, screen, videoHeight: videoHeight),
        if (!_loading && !_unavailable) ...[
          const SizedBox(height: MpSpace.s0),
          _trim(s, t),
        ],
      ]),
    );
    final inspector = _inspector(s, t);
    // At narrow widths the end action and audio follow the trim controls.
    // Keep a scroll indicator visible whenever those settings are below the fold.
    return RawScrollbar(
      controller: _playbackScroll, thumbVisibility: true, interactive: true,
      thickness: 6, thumbColor: t.c.text3, radius: const Radius.circular(3),
      child: ScrollConfiguration(behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: SingleChildScrollView(
          controller: _playbackScroll, padding: const EdgeInsets.all(MpSpace.s3),
          child: wide ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: viewer), const SizedBox(width: MpSpace.s4),
            SizedBox(width: 278 * t.textScale, child: inspector),
          ]) : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            viewer, const SizedBox(height: MpSpace.s3), inspector,
          ]),
        ),
      ),
    );
  }

  Widget _actions(S s, MpTheme t, bool compact) {
    final cancel = MpButton(
      tooltip: s.clipCancelTip,
      label: s.editCancel, autofocus: !_video || !_loading && _length == null,
      kind: ButtonKind.quiet, onPressed: _saving ? null : _cancel,
    );
    final defaults = !_showTiming && _showMusic ? s.segFollowPicture : s.clipDefaults;
    final reset = MpButton(
      label: compact ? null : defaults, tooltip: compact ? defaults : null, icon: MpIcons.reset, kind: ButtonKind.quiet,
      onPressed: _saving || _matches(null) ? null : () => setState(() => _setDraft(null)),
    );

    return ValueListenableBuilder(
      valueListenable: widget.core.link,
      builder: (context, link, _) {
        final connected = link == Link.ok || link == Link.slow;
        final validation = _validate(s);
        final warning = !connected || widget.save == null ? s.clipNoSave
            : (_pictureSheet || validation == s.clipAudioRange ? null : validation) ?? _error ?? (_unavailable ? s.clipLoadError : null);
        final apply = MpButton(
          tooltip: s.clipApplyTip,
          label: s.clipApply, kind: ButtonKind.primary, busy: _saving, strong: true,
          onPressed: _canApply(s, link) ? _apply : null,
        );
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3, vertical: MpSpace.s2),
          decoration: BoxDecoration(color: t.c.bgPanel, border: Border(top: BorderSide(color: t.c.stroke))),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (warning != null) Padding(
              padding: const EdgeInsets.only(bottom: MpSpace.s1),
              child: Semantics(liveRegion: true, child: Text(warning, style: t.body.copyWith(color: t.c.err), maxLines: 3, overflow: TextOverflow.ellipsis)),
            ),
            if (compact)
              Row(children: [
                reset, const SizedBox(width: MpSpace.s1),
                Expanded(child: Wrap(alignment: WrapAlignment.end, spacing: MpSpace.s1, runSpacing: MpSpace.s1, children: [cancel, apply])),
              ])
            else
              Row(children: [
                reset, const SizedBox(width: MpSpace.s3),
                Expanded(child: Text(s.clipScope, style: t.caption)), const SizedBox(width: MpSpace.s3),
                cancel, const SizedBox(width: MpSpace.s1), apply,
              ]),
          ]),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final title = playbackTitle(s, widget.core.protocolMinor, _video, widget.segment?.advance == true);
    return EditorWindow(
      child: CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): _cancel},
      child: FocusScope(autofocus: true, child: Semantics(
        scopesRoute: true, namesRoute: true, explicitChildNodes: true, label: title,
        child: Stack(fit: StackFit.expand, children: [
          GestureDetector(
            excludeFromSemantics: true, onTap: _cancel,
            child: const ColoredBox(color: Color(0x99000000)),
          ),
          SafeArea(child: Padding(
            padding: const EdgeInsets.all(MpSpace.s3),
            child: Center(child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: _pictureSheet ? 448 * t.textScale.clamp(1, 1.6) : math.min(1140, 924 * t.textScale)),
              child: LayoutBuilder(builder: (context, box) {
                final wide = box.maxWidth >= 740 * t.textScale;
                final compact = box.maxWidth < 620 * t.textScale;
                return MpArrive(panel: true, origin: Alignment.bottomCenter, child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(MpRadius.overlay), border: Border.all(color: t.c.strokeStrong),
                    color: t.c.bgBase, boxShadow: MpShadow.dialog,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Padding(padding: const EdgeInsets.fromLTRB(MpSpace.s3, MpSpace.s3, MpSpace.s2, 0),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                        Expanded(child: _pictureSheet ? Row(children: [
                          if (box.maxWidth >= 300 * t.textScale) ...[
                            ClipRRect(borderRadius: BorderRadius.circular(MpRadius.control), child: SizedBox(
                              width: 84, height: 50,
                              child: ColoredBox(color: t.c.bgMat, child: _meta == null ? const SizedBox.shrink() :
                                posterImage(_meta!, fit: BoxFit.contain, fallback: const SizedBox.shrink())),
                            )),
                            const SizedBox(width: MpSpace.s3),
                          ],
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(title, style: t.subtitle),
                            Text(widget.original.name, style: t.body.copyWith(color: t.c.text2), maxLines: 1, overflow: TextOverflow.ellipsis),
                          ])),
                        ]) : Wrap(spacing: MpSpace.s2, runSpacing: MpSpace.s0, crossAxisAlignment: WrapCrossAlignment.center, children: [
                          Text(title, style: t.subtitle),
                          Text(widget.original.name, style: t.body.copyWith(color: t.c.text2), maxLines: 1, overflow: TextOverflow.ellipsis),
                        ])),
                        const SizedBox(width: MpSpace.s1),
                        MpButton(
                          icon: MpIcons.x, kind: ButtonKind.ghost,
                          tooltip: s.closeTip, semanticLabel: s.close,
                          onPressed: _saving ? null : _cancel,
                        ),
                      ])),
                    if (compact) Padding(padding: const EdgeInsets.fromLTRB(MpSpace.s3, MpSpace.s1, MpSpace.s3, 0),
                      child: Text(!_video && widget.lastInSegment && widget.segment!.advance ? s.segStopHint : s.clipScope, style: t.caption)),
                    Flexible(child: AbsorbPointer(absorbing: _saving, child: ExcludeFocus(excluding: _saving,
                      child: LayoutBuilder(builder: (_, slot) => _body(s, t, wide, slot))))),
                    _actions(s, t, compact),
                  ]),
                ));
              }),
            )),
          )),
        ]),
      )),
    ));
  }
}

/// A seek changes only the view. A drag must start on a trim handle to
/// change its boundary, and cannot switch handles as they approach each other.
class _RangeTrack extends StatefulWidget {
  static const height = 44.0;
  const _RangeTrack({
    required this.start, required this.end, required this.duration, required this.position,
    required this.focus, this.onEdit, this.onMark, this.zoom, required this.onSeek, required this.onPlay,
  });
  final int start, end, duration, position;
  final ({int first, int last})? zoom;
  final FocusNode focus;
  final void Function(bool out, int value)? onEdit;
  final ValueChanged<bool>? onMark;
  final ValueChanged<int> onSeek;
  final VoidCallback onPlay;

  @override
  State<_RangeTrack> createState() => _RangeTrackState();
}

class _RangeTrackState extends State<_RangeTrack> {
  bool? _out;

  void _step(int delta) => widget.onSeek((widget.position + delta).clamp(0, widget.duration));

  @override
  Widget build(BuildContext context) {
    final c = MpTheme.of(context).c;
    final s = S.of(context);
    final trim = widget.onEdit != null && widget.onMark != null;
    final first = widget.zoom?.first ?? 0, last = widget.zoom?.last ?? widget.duration;
    final span = last - first;
    final step = widget.zoom == null ? 100 : (span ~/ 100).clamp(1, 100);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _step(-step),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => _step(step),
        const SingleActivator(LogicalKeyboardKey.arrowLeft, shift: true): () => _step(-step * 10),
        const SingleActivator(LogicalKeyboardKey.arrowRight, shift: true): () => _step(step * 10),
        const SingleActivator(LogicalKeyboardKey.home): () => widget.onSeek(widget.start),
        const SingleActivator(LogicalKeyboardKey.end): () => widget.onSeek(trim ? widget.end - 1 : widget.end),
        const SingleActivator(LogicalKeyboardKey.space, includeRepeats: false): widget.onPlay,
        if (trim && widget.position < widget.end)
          const SingleActivator(LogicalKeyboardKey.keyI, includeRepeats: false): () => widget.onMark!(false),
        if (trim && widget.position > widget.start)
          const SingleActivator(LogicalKeyboardKey.keyO, includeRepeats: false): () => widget.onMark!(true),
      },
      child: Semantics(
        label: s.clipPosition, value: _time(widget.position, s), hint: trim ? s.clipSeekHint : s.librarySeekHint, slider: true,
        increasedValue: widget.position < widget.duration ? _time(math.min(widget.duration, widget.position + step), s) : null,
        decreasedValue: widget.position > 0 ? _time(math.max(0, widget.position - step), s) : null,
        onIncrease: widget.position < widget.duration ? () => _step(step) : null,
        onDecrease: widget.position > 0 ? () => _step(-step) : null,
        child: Focus(focusNode: widget.focus, autofocus: true, child: Builder(builder: (context) =>
          FocusRing(show: Focus.of(context).hasPrimaryFocus && FocusManager.instance.highlightMode == FocusHighlightMode.traditional,
            child: LayoutBuilder(builder: (context, box) {
              final width = math.max(1.0, box.maxWidth - 24);
              double x(int ms) => 12 + width * (ms.clamp(first, last) - first) / span;
              final left = x(widget.start), right = x(widget.end);
              final head = x(widget.position);
              int time(double dx) => first + ((dx - 12) * span / width).round().clamp(0, span);
              void begin(Offset point) {
                final dx = point.dx;
                // The white head can sit directly above either trim handle.
                // Dragging its cap must only seek, even on the first frame.
                if (!trim || point.dy <= 11 && (dx - head).abs() <= 13) {
                  _out = null;
                  return;
                }
                final dl = (dx - left).abs(), dr = (dx - right).abs();
                _out = math.min(dl, dr) <= 13 ? dr < dl : null;
              }
              void move(double dx) {
                final out = _out, ms = time(dx);
                if (out == null) return widget.onSeek(ms);
                widget.onEdit!(out, out ? ms.clamp(widget.start + 1, widget.duration) : ms.clamp(0, widget.end - 1));
              }
              Widget handle(double edge) => Positioned(left: edge - 6, top: 10, bottom: 6, width: 12,
                child: MouseRegion(cursor: SystemMouseCursors.resizeColumn, child: DecoratedBox(
                  decoration: BoxDecoration(color: c.accent, borderRadius: BorderRadius.circular(4)),
                  child: Center(child: Container(width: 2, height: 10, color: c.onAccent)),
                )));
              return MouseRegion(cursor: SystemMouseCursors.click, child: GestureDetector(
                key: const ValueKey('clip-timeline'),
                behavior: HitTestBehavior.opaque, excludeFromSemantics: true,
                onHorizontalDragDown: (e) => begin(e.localPosition),
                onHorizontalDragUpdate: (e) => move(e.localPosition.dx),
                onHorizontalDragCancel: () => _out = null,
                onHorizontalDragEnd: (_) => _out = null,
                onTapUp: (e) => widget.onSeek(time(e.localPosition.dx)),
                child: SizedBox(height: _RangeTrack.height, child: Stack(children: [
                  Positioned(left: 12, right: 12, top: 15, bottom: 11, child: DecoratedBox(
                    decoration: BoxDecoration(color: c.bgControl, borderRadius: BorderRadius.circular(3)),
                    child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      for (int i = 0; i <= 30; i++) Container(width: 1, height: i % 5 == 0 ? 10 : 4, color: c.strokeStrong),
                    ]),
                  )),
                  if (trim && right > left) Positioned(left: left, width: right - left, top: 14, bottom: 10,
                    child: DecoratedBox(decoration: BoxDecoration(
                      color: c.accentTint, border: Border.symmetric(horizontal: BorderSide(color: c.accent, width: 2))),
                    )),
                  if (trim) ...[handle(left), handle(right)]
                  else if (head > left) Positioned(left: left, width: head - left, top: 15, bottom: 11,
                    child: DecoratedBox(decoration: BoxDecoration(color: c.accent, borderRadius: BorderRadius.circular(3)))),
                  Positioned(left: head - 2, width: 4, top: 6, bottom: 4, child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: c.text1,
                      border: Border.symmetric(vertical: BorderSide(color: c.bgBase, width: 1)),
                    ),
                  )),
                  Positioned(left: head - 6, width: 12, top: 1, height: 10,
                    child: MouseRegion(cursor: SystemMouseCursors.grab, child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: c.text1,
                        borderRadius: BorderRadius.circular(2),
                        border: Border.all(color: c.bgBase, width: 1),
                      ),
                    ))),
                ])),
              ));
            }),
          ),
        )),
      ),
    );
  }
}

/// Per-card timing for native text, songs, readings and decks. Each slide
/// inherits the segment interval unless this card has its own explicit rule.
class SlideTiming extends StatefulWidget {
  const SlideTiming({
    super.key, required this.item, required this.segment, required this.save,
  });

  final PresentationItem item;
  final SegmentMedia? segment;
  final Future<void> Function(CardTiming?)? save;

  @override
  State<SlideTiming> createState() => SlideTimingState();
}

class SlideTimingState extends State<SlideTiming> {
  final _edit = FocusNode();
  final _number = FocusNode();
  final _seconds = TextEditingController();
  bool _open = false, _saving = false;
  String? _error;
  MediaEnd _end = MediaEnd.MEDIA_END_INHERIT;
  CardTiming? _original;

  void open() {
    if (_saving || widget.save == null) return;
    if (_open) {
      _edit.requestFocus();
      return;
    }
    _original = widget.item.hasTiming() ? widget.item.timing.deepCopy() : null;
    _end = _original?.onEnd ?? MediaEnd.MEDIA_END_INHERIT;
    final duration = _original?.seconds ?? 0;
    _seconds.text = (duration > 0 ? duration : segmentSeconds(widget.segment)).toString();
    setState(() { _open = true; _error = null; });
  }

  void _close() {
    setState(() { _open = false; _error = null; });
    _edit.requestFocus();
  }

  bool get _timed => _end == MediaEnd.MEDIA_END_NEXT || _end == MediaEnd.MEDIA_END_LOOP;
  bool get _changed => _end != (_original?.onEnd ?? MediaEnd.MEDIA_END_INHERIT) ||
      _timed && validSeconds(_seconds.text) != _original?.seconds;

  Future<void> _save() async {
    if (_saving || widget.save == null || !_changed) return;
    final s = S.of(context);
    if (widget.item.hasTiming() != (_original != null) || _original != null && _original != widget.item.timing) {
      setState(() => _error = s.clipChanged);
      return;
    }
    final seconds = validSeconds(_seconds.text);
    if (_timed && seconds == null) {
      setState(() => _error = s.segInvalidSeconds);
      _number.requestFocus();
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.save!(_end == MediaEnd.MEDIA_END_INHERIT ? null :
          CardTiming(onEnd: _end, seconds: _timed ? seconds : 0));
      if (mounted) _close();
    } on CoreError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _edit.dispose();
    _number.dispose();
    _seconds.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final inherited = segmentTiming(s, widget.segment, slides: true);
    final label = widget.item.hasTiming() ? slideTiming(s, widget.item.timing) : inherited;
    return CallbackShortcuts(
      bindings: {if (_open && !_saving) const SingleActivator(LogicalKeyboardKey.escape): _close},
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        MpDisclosureRow(
          label: s.inspectorTiming, summary: _open ? null : label,
          icon: MpIcons.timer, open: _open, focusNode: _edit,
          onPressed: widget.save == null || _saving ? null : _open ? _close : open,
        ),
        MpReveal(visible: _open, keepInView: true, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ChoiceMenu<MediaEnd>(
            label: s.inspectorTiming, selected: _end,
            selectedLabel: _end == MediaEnd.MEDIA_END_INHERIT ? s.inspectorFollow(inherited) : null,
            values: [
              (MediaEnd.MEDIA_END_INHERIT, s.segFollow),
              (MediaEnd.MEDIA_END_HOLD, s.segWait),
              (MediaEnd.MEDIA_END_NEXT, s.segAfter),
              (MediaEnd.MEDIA_END_LOOP, s.segLoopCard),
            ],
            onSelect: _saving ? null : (v) {
              setState(() { _end = v; _error = null; });
              if (_timed) {
                _seconds.selection = TextSelection(baseOffset: 0, extentOffset: _seconds.text.length);
                _number.requestFocus();
              }
            },
          ),
          const SizedBox(height: MpSpace.s1),
          MpReveal(visible: _timed, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(s.segPerSlide, style: t.caption),
            const SizedBox(height: MpSpace.s0),
            MpTextField(name: s.segPerSlide, controller: _seconds, focusNode: _number, onEscape: _close,
              keyboardType: TextInputType.number, onSubmitted: (_) => _save()),
          ])),
          if (_error != null) Semantics(liveRegion: true, child: Text(_error!, style: t.caption.copyWith(color: t.c.warn))),
          ValueListenableBuilder(valueListenable: _seconds, builder: (context, _, _) {
            if (!_changed) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(top: MpSpace.s1),
              child: Wrap(alignment: WrapAlignment.end, spacing: MpSpace.s1, runSpacing: MpSpace.s1, children: [
                MpButton(tooltip: s.clipTimingCancelTip, label: s.editCancel, kind: ButtonKind.quiet, onPressed: _saving ? null : _close),
                MpButton(tooltip: s.clipTimingApplyTip, label: s.clipApply, kind: ButtonKind.primary, busy: _saving,
                  onPressed: widget.save == null || _saving ? null : _save),
              ]),
            );
          }),
          const SizedBox(height: MpSpace.s2),
        ])),
      ]),
    );
  }
}
