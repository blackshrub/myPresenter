import 'dart:ui' as ui show Shadow;
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import '../api/client.dart' show CoreError, Link;
import '../api/pb/api.pb.dart' hide Align, Image;
import '../design/dialog.dart' show confirm;
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../editors/canvas.dart';
import '../editors/draw.dart';
import '../editors/font_picker.dart';
import '../editors/look_editor.dart' show MediaAssetPicker, OutputBoxFields, OutputColourWell, audience,
    cardPreset, mediaStyle, mediaSlide, screenLayers, songPreviewPage, songPreviewPlan, withCardBackground;
import '../editors/output_picture.dart';
import '../show/air_pane.dart' show programScreen;
import '../show/output_status.dart' show screenLabel;
import '../state/slides.dart' show slideKind;
import '../l10n/strings.dart';
import '../plan/plan.dart' show isVideo;
import '../platform/windows.dart' show pickDeckFile;
import '../settings/fields.dart' show ChoiceMenu;
import '../settings/setup.dart' show SetupController;
import '../show/chrome.dart' show clockNow, clockReading;
import '../show/keys.dart';
import '../show/media_preview.dart';
import '../show/segment_status.dart';
import '../show/playlist_pane.dart' show MpActionMenu, Watch;
import '../state/show.dart';
import 'media_playback.dart';

enum _CountdownMode { duration, service, clock }

/// A private draft. The save button names any immediate effect on the
/// live countdown. All other media stay off air until the operator cues them.
class SegmentEditor extends StatefulWidget {
  const SegmentEditor({
    super.key,
    required this.show,
    this.setup,
    required this.original,
    required this.planId,
    required this.close,
    required this.save,
    this.initialPart = SegmentPart.sequence,
    this.repair,
    this.sampleId,
  });

  final ShowController show;
  final SetupController? setup;
  final Segment original;
  final String planId;
  final VoidCallback close;
  final Future<void> Function(SegmentMedia?, SegmentState?, Set<String> followTiming) save;
  final SegmentPart initialPart;
  final String? repair, sampleId;

  @override
  State<SegmentEditor> createState() => _SegmentEditorState();
}

/// A YouTube video, YouTube Music song or playlist link, as the booth accepts it.
bool isMusicLink(String text) {
  final u = Uri.tryParse(text);
  return u != null && u.scheme == 'https' && !u.hasPort && u.userInfo.isEmpty && !text.contains(RegExp(r'\s'))
      && const {'youtube.com', 'www.youtube.com', 'm.youtube.com', 'music.youtube.com', 'youtu.be'}.contains(u.host);
}

class _SegmentEditorState extends State<SegmentEditor> {
  final _seconds = TextEditingController();
  final _duration = TextEditingController();
  final _clock = TextEditingController();
  final _finish = TextEditingController();
  final _serviceTime = TextEditingController();
  var _mode = _CountdownMode.duration;
  bool get _byClock => _mode != _CountdownMode.duration;
  bool get _linked => _mode == _CountdownMode.service;
  bool get _template => widget.show.lib.value.template(widget.planId) != null;
  int? _startWhenOpened;
  bool _endMessage = false, _showEnd = false;
  bool _choosingArt = false;
  final _artButtons = {for (final p in [SegmentPart.logo, SegmentPart.background]) p: FocusNode()};
  // Deselecting a screen or briefly comparing a shared placement must
  // not throw away work on its individual position within this draft.
  final _omitted = <(SegmentPart, String), OverlayPlacement>{};
  final _individual = <SegmentPart, List<OverlayPlacement>>{};
  bool _useBackground = false, _endOptions = false, _backgroundOnly = false;
  final _caption = TextEditingController();
  final _volume = TextEditingController();
  final _crossfade = TextEditingController();
  final _link = TextEditingController();
  bool _inspecting = false, _allTracks = false;
  (String, bool)? _linkNote; // what the last link added, and whether it failed
  List<String> _removed = const []; // the tracks Remove all took out, until a new one comes in
  final _opacity = TextEditingController();
  final _nodes = <TextEditingController, FocusNode>{};
  final _canvas = GlobalKey<EditCanvasState>();
  late SegmentMedia _draft;
  late SegmentCountdown _timer;
  late SegmentLogo _logo;
  late bool _useTimer, _useLogo, _useMusic;
  bool _writing = false, _saving = false, _loading = false, _importing = false;
  bool _safe = false, _geometry = false, _style = false, _outputs = false;
  bool _confirmExit = false;
  final _followTiming = <String>{};
  bool get _timingChanged => _draft.advance && _followTiming.isNotEmpty;
  (SegmentPart, Rect)? _drag;
  int _retry = 0;
  SegmentMedia? _initial;
  int _sample = 0;
  String? _screenId, _error, _logoError;
  MemoryImage? _logoImage;
  int _logoTicket = 0;
  late SegmentPart _part = widget.initialPart;
  MediaShelf? _shelf;
  bool _shelfFailed = false;
  int _shelfTicket = 0;
  // Common fonts until the booth lists its own.
  final _fonts = [for (final f in ['Arial', 'Georgia', 'Noto Sans', 'Segoe UI', 'Verdana']) FontInfo(name: f, installed: true)];
  final _scroll = ScrollController();
  final _detailScroll = ScrollController();
  final _sampleScroll = ScrollController();

  Core get _core => widget.show.core;
  List<ScreenInfo> get _screens => widget.show.lib.value.contentScreens.where((s) => !s.stage).toList();
  ScreenInfo? get _screen => _screens.where((s) => s.id == _screenId).firstOrNull ?? programScreen(widget.show.lib.value);
  Size get _size {
    final screen = _screen;
    return screen == null || screen.width <= 0 || screen.height <= 0
        ? const Size(1920, 1080) : Size(screen.width.toDouble(), screen.height.toDouble());
  }
  List<Item> get _samples => widget.original.items.where((i) =>
      i.hasMedia() && i.media.standalone || i.hasPresentation() && i.presentation.hasPresentationId()).toList();
  bool get _visual => _part == SegmentPart.timer && _useTimer || _part == SegmentPart.logo && _useLogo;
  List<OverlayPlacement> _positions(SegmentPart part) => part == SegmentPart.timer ? _timer.positions : _logo.positions;
  OverlayFrame _base(SegmentPart part) => part == SegmentPart.timer ? _timer.frame : _logo.frame;
  OverlayFrame? _frame(SegmentPart part) {
    final positions = _positions(part);
    if (positions.isEmpty) return _base(part);
    return positions.where((v) => v.screenId == _screen?.id).firstOrNull?.frame;
  }
  OverlayFrame _default(SegmentPart part) => part == SegmentPart.timer
      ? defaultSegmentCountdown().frame
      : OverlayFrame(x: 7800, y: 500, width: 1700, height: 1500);

  @override
  void initState() {
    super.initState();
    final source = widget.original.media;
    _read(source);
    _initial = _value();
    if (widget.repair != null) {
      _part = widget.repair!.isEmpty && _linked ? SegmentPart.timer : widget.repair == _logo.path ? SegmentPart.logo :
          widget.repair == _draft.backgroundPath ? SegmentPart.background : SegmentPart.music;
    }
    for (final field in [_seconds, _duration, _caption, _opacity, _volume, _crossfade, _clock, _serviceTime, _finish]) {
      _nodes[field] = FocusNode();
      field.addListener(_change);
    }
    // A link is not part of the draft: typing it rebuilds the editor only to clear an old note.
    _nodes[_link] = FocusNode();
    _link.addListener(() { if (_linkNote != null && mounted) setState(() => _linkNote = null); });
    _sample = math.max(0, _samples.indexWhere((item) => item.id == widget.sampleId));
    widget.show.mediaVersion.addListener(_assets);
    unawaited(_assets());
    final fonts = widget.setup?.usage.value?.fonts;
    if (fonts == null) {
      unawaited(_loadFonts());
    } else {
      if (fonts.isNotEmpty) _fonts..clear()..addAll(fonts);
    }
  }

  void _read(SegmentMedia media) {
    _writing = true;
    _followTiming.clear();
    _omitted.clear();
    _individual.clear();
    _choosingArt = false;
    _draft = media.deepCopy();
    _useMusic = media.musicTracks.isNotEmpty;
    _useBackground = media.backgroundPath.isNotEmpty;
    _backgroundOnly = false;
    _useTimer = media.hasCountdown();
    _useLogo = media.hasLogo();
    _timer = _useTimer ? media.countdown.deepCopy() : defaultSegmentCountdown();
    _logo = _useLogo ? media.logo.deepCopy() : SegmentLogo(
      frame: _default(SegmentPart.logo), opacityPercent: 100,
    );
    _seconds.text = segmentSeconds(media).toString();
    _duration.text = clipTime(_timer.seconds * 1000);
    _caption.text = _timer.label;
    _mode = _timer.followServiceStart && _core.protocolMinor >= 27 ? _CountdownMode.service :
        _timer.hasTargetMinute() ? _CountdownMode.clock : _CountdownMode.duration;
    final r = widget.show.lib.value.rundown(widget.planId);
    _startWhenOpened = r?.hasStartMinute() == true ? r!.startMinute : null;
    String hhmm(int minutes) => '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';
    final target = _timer.hasTargetMinute() ? _timer.targetMinute : _startWhenOpened;
    _clock.text = target == null ? '' : hhmm(target);
    _serviceTime.text = _startWhenOpened == null ? '' : hhmm(_startWhenOpened!);
    _finish.text = _timer.finishText;
    _endMessage = _timer.finishText.isNotEmpty;
    _endOptions = _style = _outputs = false;
    _showEnd = false;
    _volume.text = (media.hasMusicVolumePercent() ? media.musicVolumePercent : 100).toString();
    _crossfade.text = ((media.hasMusicCrossfadeMs() ? media.musicCrossfadeMs : 3000) / 1000).round().toString();
    _linkNote = null;
    _removed = const [];
    _opacity.text = _logo.opacityPercent.toString();
    _error = null;
    _logoError = null;
    _writing = false;
    _loadLogo();
  }

  void _change() {
    if (!_writing && mounted) setState(() => _error = null);
  }

  Future<void> _loadFonts() async {
    try {
      final r = await _core.request(Request(getUsage: GetUsage()), timeout: const Duration(seconds: 30));
      if (mounted && r.usage.fonts.isNotEmpty) setState(() => _fonts..clear()..addAll(r.usage.fonts));
    } on CoreError {
      // A new library has no references yet. The bundled font remains available.
    }
  }

  Future<void> _assets() async {
    final ticket = ++_shelfTicket;
    _loading = true;
    try {
      final response = await _core.request(Request(listMedia: ListMedia()), timeout: const Duration(seconds: 20));
      if (mounted && ticket == _shelfTicket) {
        setState(() {
          _shelf = response.mediaShelf;
          _shelfFailed = false;
        });
      }
    } on CoreError {
      if (mounted && ticket == _shelfTicket) setState(() => _shelfFailed = true);
    } finally {
      if (mounted && ticket == _shelfTicket) setState(() => _loading = false);
    }
  }

  Future<void> _loadLogo() async {
    final ticket = ++_logoTicket;
    _logoImage = null;
    _logoError = null;
    if (_logo.path.isEmpty) return;
    try {
      final result = await _core.request(Request(mediaPoster: MediaPosterRequest(
        path: _logo.path, preserveAlpha: true,
      )), timeout: const Duration(seconds: 10));
      if (!mounted || ticket != _logoTicket) return;
      final p = result.mediaPoster;
      final bytes = p.png.isNotEmpty ? p.png : p.jpeg;
      setState(() {
        if (bytes.isNotEmpty) {
          _logoImage = MemoryImage(Uint8List.fromList(bytes));
        } else {
          _logoError = S.of(context).segAssetError;
        }
      });
    } on CoreError {
      if (mounted && ticket == _logoTicket) setState(() => _logoError = S.of(context).segAssetError);
    }
  }

  Future<void> _importMusic(S s) async {
    final path = await pickDeckFile(s.segImportMusic, filter: 'Audio\u0000*.wav;*.mp3;*.flac;*.aac;*.m4a;*.ogg;*.opus;*.aif;*.aiff;*.wma\u0000');
    if (path == null || !mounted) return;
    setState(() { _importing = true; _error = null; });
    try {
      final r = await _core.request(Request(importMedia: ImportMedia(path: path, music: true)), timeout: const Duration(minutes: 5));
      if (!mounted) return;
      _addTrack(r.done.id);
      await _assets();
    } on CoreError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  /// Lists the songs of a YouTube link on the booth and adds them with their titles.
  Future<void> _addLink(S s) async {
    final url = _link.text.trim();
    if (url.isEmpty || _inspecting) return;
    if (!isMusicLink(url)) {
      setState(() => _linkNote = (s.segMusicLinkInvalid, true));
      return;
    }
    setState(() { _inspecting = true; _linkNote = null; });
    try {
      final r = await _core.request(Request(inspectMusicLink: InspectMusicLink(url: url)), timeout: const Duration(minutes: 2));
      if (!mounted) return;
      final room = 256 - _draft.musicTracks.length;
      final added = r.musicLink.tracks.where((t) => !_draft.musicTracks.contains(t.url)).take(room).toList();
      setState(() {
        for (final track in added) {
          _draft.musicTracks.add(track.url);
          _draft.musicTitles[track.url] = track.title;
        }
        _error = null;
        _removed = const [];
        _link.clear();
        _linkNote = (s.segMusicLinkAdded(added.length), false);
      });
    } on CoreError {
      if (mounted) setState(() => _linkNote = (s.segMusicLinkFailed, true));
    } finally {
      if (mounted) setState(() => _inspecting = false);
    }
  }

  void _addTrack(String path) => setState(() {
    _error = null;
    _removed = const [];
    _draft.musicTracks.add(path);
  });

  /// Empties the music list. The usual reason is another link, so the next key goes to the link field.
  void _removeTracks() {
    setState(() {
      _removed = [..._draft.musicTracks];
      _draft.musicTracks.clear();
      _allTracks = false;
      _linkNote = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _core.protocolMinor >= 76) _nodes[_link]!.requestFocus();
    });
  }

  void _closePicker([String? path]) {
    if (_importing || !_choosingArt) return;
    final part = _part;
    setState(() {
      _choosingArt = false;
      if (path == null) return;
      _error = null;
      if (part == SegmentPart.background) {
        _draft.backgroundPath = path;
        _useBackground = true;
      } else {
        _logo.path = path;
        _useLogo = true;
        unawaited(_loadLogo());
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _part == part && !_choosingArt) _artButtons[part]?.requestFocus();
    });
  }

  void _select(SegmentPart part) {
    if (_saving || _importing || _confirmExit || part == _part) return;
    setState(() {
      _part = part;
      _choosingArt = false;
      _geometry = _outputs = false;
      _backgroundOnly = false;
      _error = null;
    });
    if (_detailScroll.hasClients) _detailScroll.jumpTo(0);
    if (_sampleScroll.hasClients) _sampleScroll.jumpTo(0);
  }

  int? get _targetMinute {
    final match = RegExp(r'^(\d{1,2})[:.](\d{2})$').firstMatch((_linked ? _serviceTime : _clock).text.trim());
    if (match == null) return null;
    final hour = int.parse(match[1]!), minute = int.parse(match[2]!);
    return hour <= 23 && minute <= 59 ? 60 * hour + minute : null;
  }

  int? get _untilClock {
    final target = _targetMinute;
    if (!_byClock || target == null || _linked && _template || !widget.show.boothConnected) return null;
    final second = widget.show.boothSecond;
    if (second != null) return math.max(0, target * 60 - second);
    // Older booths lack this reading. The browser may be in a different time zone.
    if (kIsWeb || _core.protocolMinor >= 45) return null;
    final now = clockNow();
    return math.max(0, target * 60 - (now.hour * 3600 + now.minute * 60 + now.second));
  }

  int? get _timerSeconds {
    final ms = parseClipTime(_duration.text);
    return ms != null && ms >= 1000 && ms <= 86400000 && ms % 1000 == 0 ? ms ~/ 1000 : null;
  }

  int? get _crossfadeMs {
    final n = int.tryParse(_crossfade.text.trim());
    return n != null && n >= 0 && n <= 20 ? n * 1000 : null;
  }

  int? _percent(TextEditingController field) {
    final n = int.tryParse(field.text.trim());
    return n != null && n >= 0 && n <= 100 ? n : null;
  }

  String? _issue(S s, SegmentPart part) {
    switch (part) {
      case SegmentPart.sequence:
        if (_draft.advance && validSeconds(_seconds.text) == null) return s.segInvalidSeconds;
      case SegmentPart.music:
        if (!_useMusic) return null;
        if (_draft.musicTracks.isEmpty) return s.segChooseMusic;
        if (_shelf?.music.any((v) => _draft.musicTracks.contains(v.path) && v.missing) == true) return s.segAssetError;
        if (_percent(_volume) == null) return s.segPercentError;
        if (_draft.musicTracks.length > 1 && _crossfadeMs == null) return s.segCrossfadeError;
      case SegmentPart.timer:
        if (!_useTimer) return null;
        if (_linked && !_template && _serviceTime.text.trim().isEmpty) return s.segClockNeeded;
        if (_byClock && !(_linked && _template) && _targetMinute == null) return s.segClockError;
        if (!_byClock && _timerSeconds == null) return s.segTimeError;
        if (_endMessage && _finish.text.trim().isEmpty) return s.segFinishText;
        if (_endMessage && _finish.text.runes.length > 120) return s.segCaptionError;
        if (_caption.text.runes.length > 120 || _caption.text.contains(RegExp(r'[\x00-\x1f]'))) return s.segCaptionError;
        if (_timer.positions.isNotEmpty && !_timer.positions.any((p) => _screens.any((v) => v.id == p.screenId))) return s.segOutputMissing;
      case SegmentPart.logo:
        if (!_useLogo) return null;
        if (_logo.path.isEmpty) return s.segChooseLogo;
        if (_percent(_opacity) == null) return s.segPercentError;
        if (_logo.positions.isNotEmpty && !_logo.positions.any((p) => _screens.any((v) => v.id == p.screenId))) return s.segOutputMissing;
        return _logoError;
      case SegmentPart.background:
        if (!_useBackground) return null;
        if (_draft.backgroundPath.isEmpty) return s.segChooseBackground;
        if (_shelf?.assets.any((a) => a.path == _draft.backgroundPath && a.missing) == true) return s.segAssetError;
    }
    return null;
  }

  SegmentMedia? _value() {
    final value = _draft.deepCopy();
    // Keep a chosen interval even when automatic playback is off. Leave the
    // implicit default unset so opening the editor never creates a media rule.
    final seconds = validSeconds(_seconds.text) ?? segmentSeconds(_draft);
    // Older booths also check repeat on manual steps. Keep it local until automatic playback is enabled.
    if (!value.advance) value.clearRepeat();
    if (value.advance || _draft.seconds > 0 || seconds != segmentSeconds(null)) {
      value.seconds = seconds;
    } else {
      value.clearSeconds();
    }
    if (_useMusic) {
      value.musicVolumePercent = _percent(_volume) ?? 100;
      value.musicTitles.removeWhere((track, _) => !value.musicTracks.contains(track));
      final fade = _crossfadeMs;
      // Unchanged, the default stays implicit: opening the editor never adds a setting.
      if (value.musicTracks.length > 1 && fade != null && (fade != 3000 || value.hasMusicCrossfadeMs())) {
        value.musicCrossfadeMs = fade;
      }
    } else {
      value.musicTracks.clear();
      value.musicTitles.clear();
      value..clearMusicVolumePercent()..clearPlayMusicOnce()..clearMusicShuffle()..clearMusicCrossfadeMs();
    }
    if (!_useBackground) value.clearBackgroundPath();
    if (_useTimer) {
      value.countdown = _timer.deepCopy()
        ..seconds = _timerSeconds ?? _timer.seconds
        ..label = _caption.text.trim()
        ..finishText = _endMessage ? _finish.text.trim() : '';
      if (_linked) {
        value.countdown.followServiceStart = true;
      } else {
        value.countdown.clearFollowServiceStart();
      }
      final target = _targetMinute;
      if (_byClock && target != null) {
        value.countdown.targetMinute = target;
      } else {
        value.countdown.clearTargetMinute();
      }
    } else {
      value.clearCountdown();
    }
    if (_useLogo) {
      value.logo = _logo.deepCopy()..opacityPercent = _percent(_opacity) ?? 100;
    } else {
      value.clearLogo();
    }
    // Copying another segment's media must preserve this segment's Stage timer.
    final original = widget.original.media;
    if (original.hasStageTimerSeconds()) {
      value.stageTimerSeconds = original.stageTimerSeconds;
    } else {
      value.clearStageTimerSeconds();
    }
    return value.hasStageTimerSeconds() || value.hasAdvance() || value.seconds > 0 || value.repeat || _useTimer || _useLogo || _useMusic || _useBackground ? value : null;
  }

  Future<void> _save(SegmentState? countdown) async {
    if (_saving || _importing) return;
    final s = S.of(context);
    for (final part in SegmentPart.values) {
      if (_issue(s, part) != null) { _select(part); return; }
    }
    if (_useTimer && _linked && !_template) {
      final r = widget.show.lib.value.rundown(widget.planId);
      final current = r?.hasStartMinute() == true ? r!.startMinute : null;
      if (current != _startWhenOpened) {
        setState(() => _error = s.segClockChanged);
        return;
      }
    }
    setState(() { _saving = true; _error = null; });
    try {
      await widget.save(_value(), countdown, _timingChanged ? Set.of(_followTiming) : const {});
      if (mounted) widget.close();
    } on CoreError catch (e) {
      if (mounted) setState(() { _saving = false; _error = e.message; });
    }
  }

  void _cancel() {
    if (!_saving && !_importing) widget.close();
  }

  bool get _dirty => _timingChanged || _value() != _initial ||
      SegmentPart.values.any((v) => _issue(S.of(context), v) != null);

  Future<void> _replaceDraft([Segment? source]) async {
    if (_saving || _importing || _confirmExit) return;
    if (_dirty) {
      final s = S.of(context);
      final replace = await confirm(Overlay.of(context),
        title: source == null ? s.segResetDraft : s.segCopyDraft(source.name),
        body: s.segReplaceDraft, keep: s.segNotSaved, act: source == null ? s.segRestore : s.setCopy, destructive: true);
      if (!mounted || !replace) return;
    }
    setState(() => _read(source?.media ?? widget.original.media));
  }

  void _escape() {
    if (_saving || _importing) return;
    if (_choosingArt) {
      _closePicker();
    } else if (_confirmExit) {
      setState(() => _confirmExit = false);
    } else if (_dirty) {
      setState(() => _confirmExit = true);
    } else {
      _cancel();
    }
  }

  @override
  void dispose() {
    widget.show.mediaVersion.removeListener(_assets);
    for (final field in _nodes.keys) { field.dispose(); }
    for (final node in _nodes.values) { node.dispose(); }
    for (final node in _artButtons.values) { node.dispose(); }
    _scroll.dispose();
    _detailScroll.dispose();
    _sampleScroll.dispose();
    super.dispose();
  }

  Rect _rect(OverlayFrame f) => Rect.fromLTWH(
    f.x * _size.width / 10000, f.y * _size.height / 10000,
    f.width * _size.width / 10000, f.height * _size.height / 10000,
  );

  void _updateFrame(SegmentPart part, Rect value) {
    final current = _frame(part);
    if (current == null) return;
    setState(() {
      _drag = null;
      if (_positions(part).isEmpty) {
        _individual.remove(part);
        _omitted.removeWhere((key, _) => key.$1 == part);
      }
      _writeFrame(current, value);
    });
  }

  void _writeFrame(OverlayFrame current, Rect value) {
    final size = _size;
    final w = (value.width * 10000 / size.width).round().clamp(100, 10000);
    final h = (value.height * 10000 / size.height).round().clamp(100, 10000);
    current
      ..x = (value.left * 10000 / size.width).round().clamp(0, 10000 - w)
      ..y = (value.top * 10000 / size.height).round().clamp(0, 10000 - h)
      ..width = w
      ..height = h;
  }

  Widget _timerView(Rect area) {
    final color = Color(0xff000000 | _timer.colorRgb);
    final contrast = color.computeLuminance() < .23 ? const Color(0xffffffff) : const Color(0xff000000);
    final finish = _useTimer && _showEnd && _endMessage && _finish.text.trim().isNotEmpty;
    final caption = finish ? '' : _caption.text.trim();
    final seconds = _untilClock ?? _timerSeconds ?? _timer.seconds;
    final time = finish ? _finish.text.trim() : clipTime(seconds * 1000).padLeft(5, '0');
    final inset = area.shortestSide * (_timer.backing ? .1 : 0);
    Widget text(String value, double top, double height, bool bold) => Positioned(
      top: area.height * top, left: inset, right: inset, height: area.height * height,
      child: FittedBox(fit: BoxFit.scaleDown, child: Text(
        value, maxLines: 1, textScaler: TextScaler.noScaling,
        style: TextStyle(
          fontFamily: drawFamily(fontFamily(_timer.font).family), fontFamilyFallback: displayFontFallback,
          fontSize: area.height * height * .8, height: 1.12, color: color,
          fontWeight: bold ? FontWeight.w700 : FontWeight.normal,
          fontFeatures: const [FontFeature.tabularFigures()],
          shadows: _timer.backing ? null : [ui.Shadow(color: contrast, blurRadius: area.height * .04)],
        ),
      )),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: _timer.backing ? contrast.withValues(alpha: .74) : null,
        borderRadius: BorderRadius.circular(area.shortestSide * .16),
      ),
      child: Stack(children: [
        if (caption.isNotEmpty) text(caption, .06, .29, false),
        text(time, caption.isEmpty ? .04 : .33, caption.isEmpty ? .92 : .63, _timer.bold),
      ]),
    );
  }

  Widget _logoView() {
    if (_logoImage == null) {
      return const ColoredBox(color: Color(0x30000000), child: Center(child: MpIcon(MpIcons.image, size: 48)));
    }
    return Image(
      image: _logoImage!, fit: BoxFit.contain, filterQuality: FilterQuality.medium,
      opacity: AlwaysStoppedAnimation((_percent(_opacity) ?? 100) / 100),
      errorBuilder: (_, _, _) => const Center(child: MpIcon(MpIcons.err, size: 48)),
    );
  }

  Widget _sampleView(Item item, Slide? first, LookInfo? look, ScreenLookInfo? row) {
    if (row?.foreground == false) return const SizedBox.shrink();
    if (item.hasMedia()) {
      final m = item.media;
      return MediaPreview(
        core: _core, path: m.path, fill: m.playback.fill, label: m.name,
        at: m.playback.startMs, retry: false, composite: true,
      );
    }
    if (first == null) return const SizedBox.shrink();
    if (look != null && row != null && row.hasTemplate()) {
      return FittedBox(fit: BoxFit.contain, child: SizedBox.fromSize(
        size: audience, child: Stack(children: screenLayers(look, row, first, standIn: false)),
      ));
    }
    final size = first.size.length == 2 && first.size.every((n) => n > 0) ? Size(first.size[0], first.size[1]) : audience;
    return FittedBox(fit: BoxFit.contain, child: SizedBox.fromSize(size: size, child: Stack(children: [
      for (final e in first.elements)
        if (e.hasText() && e.text.rect.length != 4)
          Center(child: Text(e.text.text, textAlign: TextAlign.center, textScaler: TextScaler.noScaling,
            style: TextStyle(fontFamily: MpFont.display.first, fontSize: 62, color: const Color(0xffffffff))))
        else positioned(e),
    ])));
  }

  ({Widget preview, Widget? placement}) _output(S s, MpTheme t, {double? availableHeight}) {
    final screen = _screen;
    final size = _size;
    final samples = _samples;
    final solo = _backgroundOnly && _useBackground && _part == SegmentPart.background;
    final sample = solo ? null : samples.elementAtOrNull(_sample);
    final media = sample != null && sample.hasMedia() ? sample.media : null;
    final p = media == null ? sample?.presentation : mediaStyle(media);
    final doc = p == null || p.presentationId.isEmpty ? null : widget.show.doc(p.presentationId);
    final order = doc?.orderForItem(p!);
    final setup = widget.setup;
    final song = setup != null && _core.protocolMinor >= 81 && doc != null && const {'Song', 'SING'}.contains(doc.presentation.library) &&
        order != null && order.any((v) => v.enabled);
    final ref = song ? order[songPreviewPage(order)] : order?.where((v) => v.enabled).firstOrNull;
    final first = media == null ? ref?.slide : mediaSlide(media).slide;
    final kind = doc != null && first != null ? slideKind(doc.presentation, first)
        : media != null ? ContentKind.CONTENT_KIND_FULL_PICTURE : ContentKind.CONTENT_KIND_PRESENTATION;
    final named = first?.actions.where((a) => a.hasAudienceLook()).lastOrNull?.audienceLook;
    final look = p == null ? null : cardPreset(widget.setup, kind, p, named,
        plainByDefault: doc?.presentation.library.toLowerCase() == 'liturgi').look;
    final row = look?.screens.where((v) => v.screenId == screen?.id).firstOrNull;
    final own = p?.backgroundPath ?? '';
    final authored = first?.actions.where((a) => a.hasMedia() && !a.media.foreground).lastOrNull?.media.path;
    final background = own.isNotEmpty ? own : _useBackground ? _draft.backgroundPath : authored ?? '';
    bool hidden(SegmentPart part) => part == SegmentPart.timer ? row?.design.hideSegmentCountdown == true : row?.design.hideSegmentLogo == true;
    bool visible(SegmentPart part) => !hidden(part) && _frame(part) != null && (_positions(part).isNotEmpty || row?.foreground != false);
    final parts = [
      if (!solo && _useLogo && _logo.path.isNotEmpty && visible(SegmentPart.logo)) SegmentPart.logo,
      if (!solo && _useTimer && visible(SegmentPart.timer)) SegmentPart.timer,
    ];
    final active = parts.indexOf(_part);
    final name = sample == null ? s.segBlank : itemLabel(playlistItemOf(sample), widget.show.lib.value.presentations);
    final screenName = screenLabel(s, screen?.name ?? 'Screen');
    // A private still uses the same renderer and layer visibility as Live. No
    // music is needed and an unfinished file choice must not block the preview.
    final segment = _value()?..musicTracks.clear()..musicTitles.clear()..clearMusicVolumePercent()..clearPlayMusicOnce()
      ..clearMusicShuffle()..clearMusicCrossfadeMs();
    if (solo) segment?..clearLogo()..clearCountdown();
    if (segment?.logo.path.isEmpty == true) segment?.clearLogo();
    // A template has no date or time. Show its sample, never start a live timer.
    if (segment?.countdown.followServiceStart == true && !segment!.countdown.hasTargetMinute()) {
      segment.countdown.clearFollowServiceStart();
    }
    if (_drag case (final part, final rect) when segment != null) {
      final timer = part == SegmentPart.timer;
      final positions = timer ? segment.countdown.positions : segment.logo.positions;
      final frame = positions.isEmpty ? (timer ? segment.countdown.frame : segment.logo.frame)
          : positions.where((v) => v.screenId == screen?.id).firstOrNull?.frame;
      if (frame != null) _writeFrame(frame, rect);
    }
    final request = screen == null || _core.protocolMinor < 23 ? null : RenderOutput(
      screenId: screen.id, width: 1280, title: song ? doc.presentation.name : name, preset: DisplayPreset(look: look),
      plan: song ? songPreviewPlan(setup, doc.presentation.library, order, ref!.index) : null,
      section: song ? ref!.group.name : null,
      slide: first == null ? Slide(id: 'empty', enabled: true, size: [1920, 1080]) : withCardBackground(first, own),
      playback: media?.playback, segment: segment, countdownFinished: _useTimer && _showEnd && _endMessage,
      backgroundPath: own.isNotEmpty ? own : _useBackground ? null : authored,
    );
    final rows = 1 + (sample == null ? 0 : 1);
    final height = availableHeight == null ? MediaQuery.sizeOf(context).height * .44
        : availableHeight - 2 * MpSpace.s3 - rows * (t.height(MpHeight.control) + MpSpace.s1) - MpSpace.s2
            - (active >= 0 ? t.height(28) : 0);
    final preview = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
          child: _screens.length > 1 ? ChoiceMenu<String>(
            label: s.segOutput,
            selected: screen?.id,
            values: [for (final o in _screens) (o.id, screenLabel(s, o.name))],
            onSelect: (id) => setState(() => _screenId = id),
          ) : Text(screenName, style: t.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        const SizedBox(width: MpSpace.s1),
        if (t.textScale <= 1.3) ...[
          Text(_useTimer && !_showEnd ? s.segStartView : '${size.width.round()} × ${size.height.round()}',
            style: t.caption.copyWith(color: t.c.text3)),
          const SizedBox(width: MpSpace.s1),
        ],
        if (_visual || sample != null || background.isNotEmpty)
          MpButton(
            icon: MpIcons.safe, tooltip: s.segSafeTip, selected: _safe, kind: ButtonKind.quiet,
            onPressed: () => setState(() => _safe = !_safe),
          ),
      ]),
      const SizedBox(height: MpSpace.s2),
      DraftPicture(
        key: ValueKey(_retry), core: _core, request: request, dragging: _drag != null,
        waiting: Center(child: Text(s.outputLoading, style: t.caption)),
        builder: (context, frame, result, failed) {
          final issue = failed ? s.layoutFailed : result?.mediaMissing == true ? s.layoutMissing
              : result == null || result.missingFonts.isEmpty ? null
              : result.missingFonts.contains(_timer.font) ? s.segOverlayFont : s.layoutFontMissing(result.missingFonts.first);
          final blankCanvas = sample == null && background.isEmpty && parts.isEmpty;
          return Column(children: [
            Center(child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: math.max(170, height)),
              child: ClipRRect(borderRadius: BorderRadius.circular(MpRadius.control), child: ColoredBox(
                color: const Color(0xff000000),
                child: Stack(alignment: Alignment.center, children: [
                  EditCanvas(
                    key: _canvas, size: size, safe: _safe, safeLabel: false,
                    label: '${s.segOutput} · $screenName', selected: active < 0 ? null : active,
                    under: [
                      if (screen?.alpha == true) const Positioned.fill(child: Checker()),
                      if (frame != null) Positioned.fill(child: frame)
                      else ...[
                        if (background.isNotEmpty && row?.background != false)
                          Positioned.fill(child: MediaPreview(
                            core: _core, label: s.background, path: background, fill: true, retry: false, composite: true,
                          )),
                        if (sample != null) Positioned.fill(child: _sampleView(sample, first, look, row)),
                      ],
                    ],
                    items: [
                      for (final layer in parts)
                        CanvasItem(
                          label: layer == SegmentPart.timer ? s.segTimer : s.segLogo,
                          rect: _rect(_frame(layer)!),
                          child: frame != null && sample != null ? const SizedBox.shrink()
                              : layer == SegmentPart.timer ? _timerView(_rect(_frame(layer)!)) : _logoView(),
                        ),
                    ],
                    onSelect: (index) => _select(parts[index]),
                    onCancelDrag: () => setState(() => _drag = null),
                    onRect: (index, rect, change) {
                      if (change == CanvasChange.drag) {
                        setState(() => _drag = (parts[index], rect));
                      } else {
                        _updateFrame(parts[index], rect);
                      }
                    },
                  ),
                  if (blankCanvas)
                    IgnorePointer(
                      child: Padding(
                        padding: const EdgeInsets.all(MpSpace.s4),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          MpIcon(_part.icon, size: 28, color: t.c.text4),
                          const SizedBox(height: MpSpace.s1),
                          Text(s.segBlank, style: t.caption.copyWith(color: t.c.text3), textAlign: TextAlign.center),
                        ]),
                      ),
                    ),
                ]),
              )),
            )),
            if (issue != null) Row(children: [
              Expanded(child: Semantics(liveRegion: true, child: Text(issue, style: t.caption.copyWith(color: t.c.warn)))),
              if (failed) MpButton(icon: MpIcons.reset, kind: ButtonKind.ghost, tooltip: s.previewRetryTip,
                onPressed: () => setState(() => _retry++)),
            ]),
          ]);
        },
      ),
      if (sample != null) ...[
        const SizedBox(height: MpSpace.s1),
        Row(children: [
          if (samples.length > 1) MpButton(
            icon: MpIcons.left, kind: ButtonKind.ghost, tooltip: s.segSamplePrevTip,
            onPressed: _sample == 0 ? null : () => setState(() => _sample--),
          ),
          Expanded(child: Text(name, style: t.bodyStrong, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis)),
          if (samples.length > 1) ...[
            Text('${_sample + 1} / ${samples.length}', style: t.caption),
            MpButton(icon: MpIcons.right, kind: ButtonKind.ghost, tooltip: s.segSampleNextTip,
              onPressed: _sample + 1 == samples.length ? null : () => setState(() => _sample++)),
          ],
        ]),
      ],
      const SizedBox(height: MpSpace.s1),
      if (_visual && !visible(_part))
        Text(hidden(_part) ? s.segExcludedByLayout : _positions(_part).isEmpty ? s.segOutputBackground : s.segOutputExcluded, style: t.caption),
      if (active >= 0)
        Text(s.segDrag, style: t.caption.copyWith(color: t.c.text3), textAlign: TextAlign.center),
    ]);
    if (active < 0) return (preview: preview, placement: null);
    // Keep the selected screen and the entire canvas in sight while typing coordinates.
    final rect = _rect(_frame(_part)!);
    final placement = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      MpDisclosureRow(
        label: s.segPosition, open: _geometry,
        summary: _geometry ? null : '${rect.width.round()} × ${rect.height.round()} px',
        onPressed: () => setState(() => _geometry = !_geometry),
      ),
      MpReveal(visible: _geometry, keepInView: true, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: MpSpace.s1),
        OutputBoxFields(canvas: _canvas, rect: rect, onChanged: (v) => _updateFrame(_part, v)),
        const SizedBox(height: MpSpace.s1),
        Text(s.segKeys, style: t.caption.copyWith(color: t.c.text2)),
        const SizedBox(height: MpSpace.s1),
        Align(alignment: Alignment.centerLeft, child: MpButton(
          tooltip: s.segPositionResetTip,
          label: s.segPositionReset, icon: MpIcons.reset, kind: ButtonKind.ghost, wrapLabel: true,
          onPressed: () => _updateFrame(_part, _rect(_default(_part))),
        )),
      ])),
    ]);
    return (preview: preview, placement: placement);
  }

  Widget _number(String name, TextEditingController field, MpTheme t) => Padding(
    padding: const EdgeInsets.symmetric(vertical: MpSpace.s0),
    child: Row(children: [
      Expanded(child: Text(name, style: t.body)),
      const SizedBox(width: MpSpace.s1),
      SizedBox(width: t.height(88), child: MpTextField(
        controller: field, focusNode: _nodes[field]!, name: name,
        keyboardType: TextInputType.number,
        onEscape: () => _nodes[field]!.unfocus(),
        onSubmitted: (_) => _nodes[field]!.unfocus(),
      )),
    ]),
  );

  Widget _field(S s, MpTheme t, String label, TextEditingController value, {TextInputType type = TextInputType.number, String? hint}) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(label, style: t.label),
        const SizedBox(height: MpSpace.s0),
        MpTextField(
          controller: value, focusNode: _nodes[value]!, name: label, hint: hint,
          keyboardType: type, onEscape: () => _nodes[value]!.unfocus(),
          onSubmitted: (_) => _nodes[value]!.unfocus(),
        ),
      ]);

  Widget _artChoice(S s, SegmentPart part) {
    final background = part == SegmentPart.background;
    final path = background ? _draft.backgroundPath : _logo.path;
    final assets = _shelf?.assets.where((a) => background || !a.video) ?? const <MediaAsset>[];
    final name = assets.where((a) => a.path == path).firstOrNull?.name;
    final detail = name == null ? null : mediaDisambiguation(assets)[path];
    return MpDisclosureRow(
      icon: background ? MpIcons.layers : MpIcons.image,
      label: path.isEmpty ? (background ? s.segChooseBackground : s.segChooseLogo) : s.clipReplace,
      summary: [name ?? mediaFileName(path), ?detail].join(' · '),
      onPressed: () => setState(() => _choosingArt = true),
    );
  }

  Widget _artPicker(S s, MpTheme t) {
    final background = _part == SegmentPart.background;
    final back = s.outputBackTo(background ? s.background : s.segLogo);
    final title = background ? s.segChooseBackground : s.segChooseLogo;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.fromLTRB(MpSpace.s1, MpSpace.s1, MpSpace.s2, 0), child: Row(children: [
        MpButton(icon: MpIcons.arrowLeft, tooltip: back, kind: ButtonKind.ghost, onPressed: _closePicker),
        const SizedBox(width: MpSpace.s1),
        Expanded(child: Semantics(header: true, child: Text(title, style: t.bodyStrong))),
      ])),
      Expanded(child: MediaAssetPicker(
        core: _core, withVideo: background, assets: _shelf?.assets, loadFailed: _shelfFailed,
        selected: background ? _draft.backgroundPath : _logo.path,
        cancel: _closePicker, reload: _assets,
        choose: (path) async => _closePicker(path),
        importFile: (path) async {
          setState(() { _importing = true; _error = null; });
          try {
            return await widget.show.importMedia(path, background: background);
          } finally {
            if (mounted) setState(() => _importing = false);
          }
        },
      )),
    ]);
  }

  Widget _trackPicker(S s, MpTheme t, Map<String, MediaAsset> assets, Map<String, String> details) {
    final label = _draft.musicTracks.isEmpty ? s.segChooseMusic : s.segMusicAdd;
    final values = {
      for (final asset in assets.values)
        if (!asset.missing) asset.path: [asset.name, ?details[asset.path]].join(' · '),
    };
    if (!_loading && values.isEmpty) {
      if (_shelfFailed || kIsWeb) {
        return Row(children: [
          Expanded(child: Text(_shelfFailed ? s.mediaLoadFailed : s.segUseLibrary, style: t.caption)),
          MpButton(icon: MpIcons.reset, tooltip: s.segReloadTip, kind: ButtonKind.ghost, onPressed: _assets),
        ]);
      }
      return MpButton(tooltip: s.segImportMusicTip, icon: MpIcons.plus, label: s.segImportMusic, kind: ButtonKind.quiet, expand: true,
        busy: _importing, onPressed: _importing ? null : () => _importMusic(s));
    }
    return Row(children: [
      Expanded(child: ChoiceMenu<String>(
        label: label, placeholder: _loading ? '…' : label,
        values: [for (final e in values.entries) (e.key, e.value)],
        selected: null, onSelect: values.isEmpty ? null : _addTrack,
        details: values.length <= 8 ? null : mediaFileName,
        searchHint: s.segFindFile, emptySearch: s.segFileNoMatch,
      )),
      if (!kIsWeb) ...[
        const SizedBox(width: MpSpace.s1),
        MpButton(icon: MpIcons.plus, tooltip: s.segImportMusicTip,
          busy: _importing, onPressed: _importing ? null : () => _importMusic(s)),
      ],
    ]);
  }

  Widget _destinations(S s, MpTheme t) {
    final screen = _screen;
    if (!_visual || screen == null || _screens.length < 2 && _positions(_part).isEmpty) {
      return const SizedBox.shrink();
    }
    final positions = _positions(_part);
    final shared = positions.isEmpty;
    final destinations = _screens.map((o) => o.id).toSet();
    final enabled = positions.where((p) => destinations.contains(p.screenId)).toList();
    final current = _frame(_part);
    final open = _outputs || _issue(s, _part) == s.segOutputMissing;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      MpDisclosureRow(
        label: s.segOutput, open: open,
        summary: open ? null : shared ? s.screenAudience : s.segScreens(enabled.length),
        onPressed: () => setState(() => _outputs = !_outputs),
      ),
      MpReveal(visible: open, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ChoiceMenu<bool>(
            label: s.segOutput, selected: shared,
            values: [(true, s.segAll), (false, s.segIndividual)],
            onSelect: (all) {
              if (all == shared) return;
              setState(() {
                if (all) {
                  _individual[_part] = positions.toList();
                  final frame = current ?? positions.first.frame;
                  _base(_part)..x = frame.x..y = frame.y..width = frame.width..height = frame.height;
                  positions.clear();
                } else {
                  // Split placements with the same visibility and geometry.
                  // The operator decides which destinations to remove.
                  positions.addAll(_individual.remove(_part) ?? [
                    for (final output in _screens)
                      OverlayPlacement(screenId: output.id, frame: _base(_part).deepCopy()),
                  ]);
                }
              });
            },
          ),
          const SizedBox(height: MpSpace.s1),
          MpReveal(visible: !shared, child: Column(children: [
            for (final output in _screens)
              Builder(builder: (context) {
                final entry = positions.where((p) => p.screenId == output.id).firstOrNull;
                return MpSwitch(
                  label: screenLabel(s, output.name), labelLines: 2, minHeight: t.height(34), value: entry != null,
                  onChanged: entry != null && enabled.length == 1 ? null : (on) => setState(() {
                    if (on) {
                      positions.add(_omitted.remove((_part, output.id)) ??
                          OverlayPlacement(screenId: output.id, frame: (current ?? _base(_part)).deepCopy()));
                      _screenId = output.id;
                    } else {
                      if (entry != null) _omitted[(_part, output.id)] = entry;
                      positions.remove(entry);
                      if (screen.id == output.id) {
                        _screenId = enabled.firstWhere((p) => p.screenId != output.id).screenId;
                      }
                    }
                  }),
                );
              }),
          ])),
          Text(shared ? s.segLinked : [s.segPerOutput, if (enabled.length == 1) s.segOneOutput].join(' '), style: t.caption),
      ])),
    ]);
  }

  Widget _sequence(S s, MpTheme t) {
    final samples = _samples;
    final cards = samples.map(playlistItemOf).toList();
    bool last(int i) => widget.show.followingCard(cards, i, _draft, withinSegment: true) == null;
    final overrides = <(int, String, String)>[
      for (final (i, card) in samples.indexed)
        if (card.hasMedia() && card.media.hasPlayback() && card.media.playback.onEnd != MediaEnd.MEDIA_END_INHERIT &&
            (_draft.advance || isVideo(card.media.path) && card.media.playback.onEnd != MediaEnd.MEDIA_END_HOLD))
          (i, itemLabel(playlistItemOf(card), widget.show.lib.value.presentations), mediaTiming(s, card.media, _draft, lastInSegment: last(i)))
        else if (_draft.advance && card.hasPresentation() && card.presentation.hasTiming())
          (i, itemLabel(playlistItemOf(card), widget.show.lib.value.presentations), slideTiming(s, card.presentation.timing)),
    ];
    bool blocks(int i) {
      if (!_draft.advance) return false;
      final card = samples[i];
      final action = card.hasMedia() ? card.media.playback.onEnd : card.presentation.timing.onEnd;
      return action == MediaEnd.MEDIA_END_LOOP ||
          action == MediaEnd.MEDIA_END_HOLD && (_draft.repeat || !last(i));
    }
    final blocked = {for (final (i, _, _) in overrides) if (blocks(i)) i};
    final interrupted = blocked.any((i) => !_followTiming.contains(samples[i].id));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      MpSwitch(
        label: s.segAutoAdvance, minHeight: t.height(40), labelLines: 2,
        value: _draft.advance,
        onChanged: (on) => setState(() {
          // Returning to the initial off state must not create a segment edit.
          if (!on && !widget.original.media.hasAdvance()) {
            _draft.clearAdvance();
          } else {
            _draft.advance = on;
          }
        }),
      ),
      if (!_draft.advance) Text(s.segSpaceHint, style: t.caption),
      MpReveal(visible: _draft.advance, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _number(s.segDuration, _seconds, t),
        if (samples.any((card) => card.hasMedia() && !isVideo(card.media.path)))
          Text(s.segPictureTimeHint, style: t.caption),
        MpSwitch(
          label: s.segRepeat, minHeight: t.height(40), labelLines: 2,
          value: _draft.repeat, onChanged: (v) => setState(() {
            if (!v && !widget.original.media.repeat) {
              _draft.clearRepeat();
            } else {
              _draft.repeat = v;
            }
          }),
        ),
        if (samples.any((card) => card.hasMedia() && isVideo(card.media.path))) ...[
          const SizedBox(height: MpSpace.s0),
          Text(s.segMediaTiming, style: t.caption),
        ],

        if (!interrupted) ...[
          const SizedBox(height: MpSpace.s0),
          Text(_draft.repeat ? s.segWrapHint : s.segStopHint, style: t.caption),
        ],
      ])),
      if (overrides.isNotEmpty) ...[
        Container(height: 1, color: t.c.stroke, margin: const EdgeInsets.symmetric(vertical: MpSpace.s2)),
        Text(s.segOverrideCount('${overrides.length}'), style: t.label),
        const SizedBox(height: MpSpace.s1),
        for (final (i, name, rule) in overrides) ...[
          Pressable(
            selected: i == _sample, semanticLabel: '$name · $rule',
            onPressed: () => setState(() => _sample = i),
            builder: (context, state) => FocusRing(show: state.focused, child: Container(
              padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1, vertical: MpSpace.s1),
              decoration: BoxDecoration(
                color: i == _sample || state.hovered ? t.c.bgRaised : null,
                borderRadius: BorderRadius.circular(MpRadius.control),
              ),
              child: Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(name, style: t.bodyStrong, maxLines: 2, overflow: TextOverflow.ellipsis),
                  Text(_draft.advance && _followTiming.contains(samples[i].id) ? s.segFollow : rule, style: t.caption),
                ])),
                if (i == _sample) const MpIcon(MpIcons.eye),
              ]),
            )),
          ),
          if (blocked.contains(i) || _draft.advance && _followTiming.contains(samples[i].id))
            _timingAction(s, t, samples[i], name),
        ],
      ],
    ]);
  }

  Widget _timingAction(S s, MpTheme t, Item card, String name) {
    final changed = _followTiming.contains(card.id);
    final locked = card.id.isEmpty || !_template && card.level == ItemLevel.ITEM_LEVEL_TEMPLATE;
    final action = changed ? s.undo : s.segFollow;
    return Padding(
      padding: const EdgeInsets.fromLTRB(MpSpace.s1, MpSpace.s0, MpSpace.s1, MpSpace.s2),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (!changed) Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          MpIcon(MpIcons.warn, color: t.c.warn),
          const SizedBox(width: MpSpace.s1),
          Expanded(child: Text(s.segBlocksAdvance, style: t.caption.copyWith(color: t.c.warn))),
        ]),
        if (locked) Text(s.segTemplateTiming, style: t.caption)
        else Padding(padding: const EdgeInsets.only(top: MpSpace.s0), child: MpButton(
          tooltip: changed ? s.segFollowUndoTip(name) : s.segFollowTip(name),
          label: action, semanticLabel: '$action · $name', wrapLabel: true,
          kind: changed ? ButtonKind.quiet : ButtonKind.standard,
          onPressed: () => setState(() {
            if (changed) {
              _followTiming.remove(card.id);
            } else {
              _followTiming.add(card.id);
            }
          }),
        )),
      ]),
    );
  }

  Widget _background(S s, MpTheme t) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    MpSwitch(label: s.segPictureBackground, value: _useBackground, labelLines: 2, minHeight: t.height(34),
      focusNode: _artButtons[SegmentPart.background],
      onChanged: (value) => setState(() {
        if (value && _draft.backgroundPath.isEmpty) {
          _choosingArt = true;
        } else {
          _useBackground = value;
        }
      })),
    MpReveal(visible: _useBackground, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: MpSpace.s1),
        Text(s.segBackgroundHelp, style: t.caption),
        const SizedBox(height: MpSpace.s3),
        _artChoice(s, SegmentPart.background),
        MpReveal(visible: _draft.backgroundPath.isNotEmpty && _samples.isNotEmpty, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SizedBox(height: MpSpace.s2),
            MpSwitch(label: s.segBackgroundOnly, value: _backgroundOnly, labelLines: 2,
              onChanged: (on) => setState(() => _backgroundOnly = on)),
        ])),
    ])),
  ]);

  Widget _tracks(S s, MpTheme t) {
    final tracks = _draft.musicTracks;
    final assets = {for (final m in _shelf?.music ?? const <MediaAsset>[]) m.path: m};
    final details = mediaDisambiguation(assets.values);
    void move(int from, int to) => setState(() => tracks.insert(to, tracks.removeAt(from)));
    // A playlist can bring hundreds of songs: show the start until the operator asks for all.
    final shown = tracks.length > 10 && !_allTracks ? 8 : tracks.length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (tracks.isNotEmpty || _removed.isNotEmpty) Row(children: [
        Expanded(child: tracks.isNotEmpty ? Text(s.segTracks, style: t.label)
            : Semantics(liveRegion: true, child: Text(s.segTracksRemoved(_removed.length), style: t.caption))),
        if (tracks.isEmpty)
          MpButton(label: s.undo, icon: MpIcons.undo, tooltip: s.segRemoveTracksUndoTip, kind: ButtonKind.ghost,
            onPressed: () => setState(() {
              tracks.addAll(_removed);
              _removed = const [];
            }))
        else
          MpButton(label: s.segRemoveTracks, icon: MpIcons.trash, tooltip: s.segRemoveTracksTip, kind: ButtonKind.ghost,
            onPressed: _removeTracks),
      ]),
      for (final (i, path) in tracks.take(shown).indexed)
        Builder(builder: (context) {
          final asset = assets[path];
          final name = [_draft.musicTitles[path] ?? asset?.name ?? mediaFileName(path), ?details[path]].join(' · ');
          return Row(children: [
            Text('${i + 1}', style: t.caption.copyWith(color: t.c.text3, fontFeatures: const [FontFeature.tabularFigures()])),
            const SizedBox(width: MpSpace.s1),
            Expanded(child: MpTooltip(message: path, child: Text(
              asset?.missing == true ? s.segMissingFile(name) : name,
              maxLines: 2, overflow: TextOverflow.ellipsis,
              style: t.body.copyWith(color: asset?.missing == true ? t.c.warn : t.c.text1),
            ))),
            if (tracks.length > 1)
              MpActionMenu(
                icon: MpIcons.more, label: s.segmentActions(name), alignRight: true,
                items: (close) {
                  Widget action(MpIcons icon, String label, String tip, VoidCallback apply, {bool first = false}) =>
                      MpButton(tooltip: tip, icon: icon, label: label, kind: ButtonKind.ghost, expand: true,
                        autofocus: first, onPressed: () { close(); apply(); });
                  return [
                    if (i > 0) action(MpIcons.arrowUp, s.segTrackUp(name), s.segTrackUpTip(name), () => move(i, i - 1), first: true),
                    if (i + 1 < tracks.length)
                      action(MpIcons.arrowDown, s.segTrackDown(name), s.segTrackDownTip(name), () => move(i, i + 1), first: i == 0),
                    action(MpIcons.trash, s.removeNamed(name), s.removeTrackTip(name), () => setState(() => tracks.removeAt(i))),
                  ];
                },
              )
            else
              MpButton(icon: MpIcons.trash, tooltip: s.removeTrackTip(name), kind: ButtonKind.ghost,
                onPressed: () => setState(() => tracks.removeAt(i))),
          ]);
        }),
      if (tracks.length > 10)
        Align(alignment: Alignment.centerLeft, child: MpButton(
          label: _allTracks ? s.segFewerTracks : s.segAllTracks(tracks.length), kind: ButtonKind.ghost,
          tooltip: _allTracks ? s.segFewerTracksTip : s.segAllTracksTip(tracks.length),
          onPressed: () => setState(() => _allTracks = !_allTracks))),
      if (tracks.isNotEmpty) const SizedBox(height: MpSpace.s1),
      if (tracks.length < 256) ...[
        _trackPicker(s, t, assets, details),
        if (_core.protocolMinor >= 76) ...[
          const SizedBox(height: MpSpace.s1),
          _linkField(s, t),
        ],
      ] else Text(s.segTrackLimit, style: t.caption),
    ]);
  }

  Widget _linkField(S s, MpTheme t) {
    final note = _linkNote;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: MpTextField(
          controller: _link, focusNode: _nodes[_link]!, name: s.segMusicLink, hint: s.segMusicLinkHint,
          keyboardType: TextInputType.url, readOnly: _inspecting,
          onEscape: () => _nodes[_link]!.unfocus(),
          onSubmitted: (_) => _addLink(s),
        )),
        const SizedBox(width: MpSpace.s1),
        MpButton(icon: MpIcons.plus, semanticLabel: s.segMusicLinkAdd, tooltip: s.segMusicLinkAddTip, busy: _inspecting,
          onPressed: _inspecting ? null : () => _addLink(s)),
      ]),
      const SizedBox(height: MpSpace.s0),
      Text(note?.$1 ?? s.segMusicLinkTip, style: t.caption.copyWith(color: note?.$2 == true ? t.c.warn : null)),
    ]);
  }

  Widget _music(S s, MpTheme t) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    MpSwitch(label: s.segWithMusic, value: _useMusic, labelLines: 2, minHeight: t.height(34),
      onChanged: (value) => setState(() => _useMusic = value)),
    Text(s.segMusicAcross, style: t.caption),
    MpReveal(visible: _useMusic, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: MpSpace.s1),
        Builder(builder: (_) => _tracks(s, t)),
        const SizedBox(height: MpSpace.s2),
        MpReveal(visible: _draft.musicTracks.isNotEmpty, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _number(s.segMusicVolume, _volume, t),
            MpSwitch(label: s.segPlayTracks, value: !_draft.playMusicOnce, labelLines: 2, minHeight: t.height(40),
              onChanged: (value) => setState(() => _draft.playMusicOnce = !value)),
            if (_core.protocolMinor >= 76 && _draft.musicTracks.length > 1) ...[
              MpSwitch(label: s.segMusicShuffle, value: _draft.musicShuffle, labelLines: 2, minHeight: t.height(40),
                onChanged: (value) => setState(() => _draft.musicShuffle = value)),
              _number(s.segMusicCrossfade, _crossfade, t),
            ],
            if (_samples.any((item) => item.hasMedia() && isVideo(item.media.path))) Text(s.segMusicTip, style: t.caption),
        ])),
    ])),
  ]);

  Widget _logoSettings(S s, MpTheme t, Widget? placement) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    MpSwitch(label: s.segWithLogo, value: _useLogo, labelLines: 2, minHeight: t.height(34),
      focusNode: _artButtons[SegmentPart.logo],
      onChanged: (value) => setState(() {
        if (value && _logo.path.isEmpty) {
          _choosingArt = true;
        } else {
          _useLogo = value;
        }
      })),
    MpReveal(visible: _useLogo, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: MpSpace.s1),
        Text(s.segLogoTip, style: t.caption),
        const SizedBox(height: MpSpace.s3),
        _artChoice(s, SegmentPart.logo),
        const SizedBox(height: MpSpace.s2),
        MpReveal(visible: _logo.path.isNotEmpty, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _number(s.segOpacity, _opacity, t),
            _destinations(s, t),
            ?placement,
        ])),
    ])),
  ]);

  Widget _timerMode(S s, MpTheme t) {
    final mode = ChoiceMenu<_CountdownMode>(
      label: s.segTimeMode, selected: _mode,
      values: [
        (_CountdownMode.duration, s.segFromDuration),
        if (_core.protocolMinor >= 27) (_CountdownMode.service, s.segServiceStart),
        (_CountdownMode.clock, s.segUntilClock),
      ],
      onSelect: (v) {
        // Without a schedule, suggest the equivalent of the chosen duration.
        // Never wrap to an elapsed time or overwrite an operator's fixed time.
        final now = widget.show.boothSecond;
        final seconds = _timerSeconds;
        if (v == _CountdownMode.clock && !_template && _clock.text.isEmpty && now != null && seconds != null) {
          final minute = (now + seconds + 59) ~/ 60;
          if (minute < 1440) _clock.text = DateFormat('HH:mm').format(clockReading(minute * 60));
        }
        setState(() => _mode = v);
      },
    );
    if (_linked && _template) return mode;
    final field = _linked ? _serviceTime : _byClock ? _clock : _duration;
    final label = _linked ? s.segServiceClock : _byClock ? s.segEndClock : s.segTimerLength;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: mode),
        const SizedBox(width: MpSpace.s1),
        SizedBox(width: t.height(94), child: MpTextField(
          controller: field, name: label, focusNode: _nodes[field]!,
          hint: _byClock ? '--:--' : '15:00', keyboardType: TextInputType.datetime,
          onEscape: () => _nodes[field]!.unfocus(),
          onSubmitted: (_) => _nodes[field]!.unfocus(),
        )),
      ]),
      const SizedBox(height: MpSpace.s0),
      Text(label, style: t.caption.copyWith(color: t.c.text3)),
    ]);
  }

  bool get _endExpanded => _endOptions || (_endMessage && (_finish.text.trim().isEmpty || _finish.text.runes.length > 120));

  Widget _timerSettings(S s, MpTheme t, Widget? placement) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    MpSwitch(label: s.segWithTimer, value: _useTimer, labelLines: 2, minHeight: t.height(34),
      onChanged: (value) => setState(() => _useTimer = value)),

    MpReveal(visible: _useTimer, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: MpSpace.s1),
        _timerMode(s, t),
        if (!_byClock) ...[
          const SizedBox(height: MpSpace.s0),
          Text(s.segFirstCard, style: t.caption),
        ],
        if (_byClock) ...[
          const SizedBox(height: MpSpace.s1),
          if (_linked && _template) Text(s.segTemplateClock, style: t.caption)
          else Watch([widget.show.boothClock, _core.link], (_) {
            final now = widget.show.boothSecond;
            final passed = _untilClock == 0;
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (now != null) Text(s.segBoothNow(DateFormat('HH.mm').format(clockReading(now))), style: t.caption),
              if (_linked) Text(s.segServiceHelp, style: t.caption)
              else if (now == null && !passed) Text(s.segClockHelp, style: t.caption),
              if (passed)
                Semantics(liveRegion: true, child: Text(s.segNoTimerToday, style: t.caption.copyWith(color: t.c.warn))),
            ]);
          }),
        ],
        if (_linked && !_template && _targetMinute != null && _targetMinute != _startWhenOpened)
          Semantics(liveRegion: true, child: Text(s.segServiceUpdate, style: t.caption.copyWith(color: t.c.warn))),
        const SizedBox(height: MpSpace.s2),
        _field(s, t, s.segTimerLabel, _caption, type: TextInputType.text, hint: s.segTimerExample),
        const SizedBox(height: MpSpace.s2),
        Container(height: 1, color: t.c.stroke),
        MpDisclosureRow(
          label: s.segTextStyle, summary: _style ? null : fontLabel(_timer.font), open: _style,
          onPressed: () => setState(() => _style = !_style),
        ),
        MpReveal(visible: _style, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SizedBox(height: MpSpace.s2),
            Text(s.edFont, style: t.label),
            const SizedBox(height: MpSpace.s0),
            FontPicker(
              core: _core, fonts: _fonts, selected: _timer.font, sample: _duration.text, bold: _timer.bold,
              onSelect: (v) => setState(() => _timer.font = v),
            ),
            const SizedBox(height: MpSpace.s2),
            Text(s.segTextColor, style: t.label),
            const SizedBox(height: MpSpace.s1),
            OutputColourWell(
              color: colorList(Color(0xff000000 | _timer.colorRgb)),
              onChanged: (value) => setState(() => _timer.colorRgb = modelColor(value).toARGB32() & 0xffffff),
            ),
            MpSwitch(label: s.segBold, value: _timer.bold, minHeight: t.height(34), labelLines: 2,
              onChanged: (v) => setState(() => _timer.bold = v)),
            MpSwitch(label: s.segBacking, value: _timer.backing, minHeight: t.height(34), labelLines: 2,
              onChanged: (v) => setState(() => _timer.backing = v)),
        ])),
        MpDisclosureRow(
          label: s.segAtZero, summary: _endExpanded ? null : _endMessage ? s.segAtZeroLabel : s.segHideAtEnd,
          open: _endExpanded, onPressed: () => setState(() => _endOptions = !_endExpanded),
        ),
        MpReveal(visible: _endExpanded, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SizedBox(height: MpSpace.s1),
            ChoiceMenu<bool>(
              label: s.segAtZero, selected: _endMessage,
              values: [(false, s.segAtZeroHide), (true, s.segAtZeroLabel)],
              onSelect: (v) => setState(() {
                _endMessage = _showEnd = v;
                if (v && _finish.text.isEmpty) _finish.text = s.segFinishExample;
              }),
            ),
            MpReveal(visible: _endMessage, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const SizedBox(height: MpSpace.s1),
                _field(s, t, s.segFinishText, _finish, type: TextInputType.text, hint: s.segFinishExample),
                MpButton(tooltip: _showEnd ? s.segReviewTimeTip : s.segReviewEndTip, label: _showEnd ? s.segReviewTime : s.segReviewEnd,
                  icon: MpIcons.monitor, kind: ButtonKind.ghost,
                  onPressed: () => setState(() => _showEnd = !_showEnd)),
            ])),
            Text(s.segTimerEndHint, style: t.caption),
        ])),
        _destinations(s, t),
        ?placement,
    ])),
  ]);

  Widget _panels(S s, MpTheme t, bool wide) => LayoutBuilder(builder: (_, box) {
    if (_choosingArt && !wide) return _artPicker(s, t);
    final output = _output(s, t, availableHeight: wide ? box.maxHeight : null);
    final detail = switch (_part) {
      SegmentPart.sequence => _sequence(s, t),
      SegmentPart.music => _music(s, t),
      SegmentPart.logo => _logoSettings(s, t, output.placement),
      SegmentPart.background => _background(s, t),
      SegmentPart.timer => _timerSettings(s, t, output.placement),
    };
    final inspector = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      MpPaneChange(depth: _part.index, child: KeyedSubtree(key: ValueKey(_part), child: detail)),
      if (_issue(s, _part) case final String note when note != s.segChooseMusic && note != s.segChooseLogo && note != s.segChooseBackground) ...[
        const SizedBox(height: MpSpace.s1),
        Semantics(liveRegion: true, child: Text(note, style: t.body.copyWith(color: t.c.warn))),
      ],
    ]);
    const padding = EdgeInsets.all(MpSpace.s3);
    if (!wide) {
      return SingleChildScrollView(
        controller: _scroll, padding: padding,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          output.preview, const SizedBox(height: MpSpace.s3), inspector,
        ]),
      );
    }
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(child: ColoredBox(color: t.c.bgMat, child: SingleChildScrollView(
        controller: _sampleScroll, padding: padding, child: output.preview,
      ))),
      Container(width: 1, color: t.c.stroke),
      SizedBox(width: math.min(620, 360 * t.textScale), child: _choosingArt ? _artPicker(s, t) : SingleChildScrollView(
        controller: _detailScroll, padding: padding, child: inspector,
      )),
    ]);
  });

  Widget _footer(S s, MpTheme t, bool compact) {
    final linked = _core.link.value == Link.ok || _core.link.value == Link.slow;
    final current = widget.show.liveSegment.value;
    final onAir = current != null && current.rundownId == widget.planId && current.segmentId == widget.original.id &&
        (widget.show.air.value.slide != null || widget.show.air.value.segmentOnAir);
    final warning = linked ? _error : s.clipNoSave;
    final busy = _saving || _importing;
    final invalid = SegmentPart.values.where((p) => _issue(s, p) != null).firstOrNull;
    final draft = _value();
    final changed = invalid != null || draft != _initial || _timingChanged;
    final hasContent = widget.original.items.any((i) => i.hasPresentation() || i.hasMedia());
    final hasLayers = _useTimer || _useLogo || _useMusic || _useBackground;
    final next = draft ?? SegmentMedia.getDefault();
    final before = _initial ?? SegmentMedia.getDefault();
    final editTimer = before.hasCountdown() != next.hasCountdown() || before.countdown != next.countdown;
    // Text controls materialize empty/default protobuf fields. Compare
    // the saved clock until there is an actual edit to avoid a false Update.
    final timer = editTimer ? next : widget.original.media;
    final applyTimer = onAir && invalid == null && (editTimer || !changed && _part == SegmentPart.timer) &&
        (timer.hasCountdown() != current.media.hasCountdown() || timer.countdown != current.media.countdown) &&
        widget.original.items.any((i) => i.id == current.itemId) &&
        (_core.protocolMinor >= 30 || _core.protocolMinor >= 28 && !otherSegmentLayersChanged(next, current.media));
    final saveLabel = !applyTimer ? s.segSave : !next.hasCountdown() ? s.segSaveStop
        : current.media.hasCountdown() ? s.segSaveUpdate : s.segSaveStart;
    // Compare unchanged layers with the original protobuf. Text fields can
    // materialize an empty caption even when only the interval was edited.
    final layers = segmentLayersChanged(next, before) ? next : widget.original.media;
    final hint = !hasContent && hasLayers ? s.segNeedsCard : !onAir ? s.segScope
        : applyTimer ? s.segLiveTimerHint
        : _timingChanged || segmentTimingChanged(next, current.media)
            ? (_core.protocolMinor >= 50 ? s.segTimingAtTake : s.segTimingHint)
        : !segmentLayersChanged(layers, current.media) ? s.segCurrent
        : _core.protocolMinor >= 50 ? s.segMediaNext
        : _core.protocolMinor >= 28 ? s.segApplyHint : s.segNextCard;
    if (_choosingArt) return const SizedBox.shrink();
    final actions = Wrap(spacing: MpSpace.s1, runSpacing: MpSpace.s0, alignment: WrapAlignment.end, children: _confirmExit ? [
      MpButton(tooltip: s.segDiscardTip, label: s.segDiscard, destructive: true, kind: ButtonKind.quiet, onPressed: _cancel),
      MpButton(tooltip: s.segKeepTip, label: s.segNotSaved, autofocus: true, kind: ButtonKind.primary, onPressed: _escape),
    ] : [
      if (changed) MpButton(icon: MpIcons.reset, tooltip: s.segRestoreTip, kind: ButtonKind.ghost,
        onPressed: busy ? null : _replaceDraft),
      MpButton(tooltip: s.segCancelTip, label: s.editCancel, autofocus: true, kind: ButtonKind.quiet, onPressed: busy ? null : _escape),
      MpButton(tooltip: !applyTimer ? s.segSaveTip : !next.hasCountdown() ? s.segSaveStopTip : current.media.hasCountdown() ? s.segSaveUpdateTip : s.segSaveStartTip, label: saveLabel, kind: ButtonKind.primary, strong: true, busy: _saving,
        onPressed: !changed && !applyTimer || busy || !linked || invalid == _part || _useLogo && _logoImage == null && invalid == null
            ? null : () => _save(applyTimer ? current : null)),
    ]);
    final note = Semantics(liveRegion: warning != null || _confirmExit, child: Text(
      _confirmExit ? s.segDiscardPrompt : warning ?? hint,
      style: t.caption.copyWith(color: warning == null ? t.c.text2 : t.c.warn),
    ));
    return Container(
      decoration: BoxDecoration(border: Border(top: BorderSide(color: t.c.stroke))),
      padding: const EdgeInsets.symmetric(vertical: MpSpace.s2, horizontal: MpSpace.s3),
      child: compact || applyTimer && MediaQuery.sizeOf(context).width < 860 * t.textScale
          ? Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
        if (warning != null || onAir || _confirmExit || !hasContent && hasLayers) ...[
          Align(alignment: Alignment.centerLeft, child: note),
          const SizedBox(height: MpSpace.s1),
        ],
        actions,
      ]) : Row(children: [Expanded(child: note), const SizedBox(width: MpSpace.s2), actions]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final plans = widget.show.lib.value;
    final segments = plans.rundown(widget.planId)?.segments ?? plans.template(widget.planId)?.segments;
    final templates = segments?.where((g) => g.id != widget.original.id && g.hasMedia() &&
        (g.media.advance || g.media.hasCountdown() || g.media.hasLogo() ||
            g.media.musicTracks.isNotEmpty || g.media.backgroundPath.isNotEmpty)).toList() ?? [];
    const labels = SegmentPart.values;
    final names = [s.segSequence, s.segMusic, s.segTimer, s.segLogo, s.background];
    final enabled = [_draft.advance, _useMusic, _useTimer, _useLogo, _useBackground];
    final issues = [for (final p in labels) _issue(s, p)];
    String tabLabel(int index) => !enabled[index] ? names[index] : '${names[index]} · ${issues[index] ?? s.segActive}';
    return EditorWindow(
      child: CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): _escape},
        child: FocusScope(autofocus: true, child: Semantics(
          scopesRoute: true, namesRoute: true, explicitChildNodes: true, label: s.segMedia,
          child: ColoredBox(color: const Color(0xa0000000), child: SafeArea(
            child: Padding(padding: const EdgeInsets.all(MpSpace.s3), child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: math.min(1320, 1050 * t.textScale),
                  maxHeight: 704 * math.min(1.5, t.textScale),
                ),
                child: LayoutBuilder(builder: (context, box) {
                  final wide = box.maxWidth >= 450 + math.min(620, 336 * t.textScale);
                  final compact = box.maxWidth < 550 * t.textScale;
                  return MpArrive(panel: true, origin: Alignment.bottomCenter, child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(MpRadius.overlay),
                      border: Border.all(color: t.c.strokeStrong),
                      color: t.c.bgPanel, boxShadow: MpShadow.dialog,
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Padding(padding: const EdgeInsets.fromLTRB(MpSpace.s3, MpSpace.s2, MpSpace.s2, MpSpace.s2),
                        child: Row(children: [
                          Expanded(child: Row(children: [
                            Flexible(child: Text(s.segMedia, style: t.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis)),
                            const SizedBox(width: MpSpace.s2),
                            Flexible(child: Text(widget.original.name, style: t.body.copyWith(color: t.c.text2),
                              maxLines: 1, overflow: TextOverflow.ellipsis)),
                            ListenableBuilder(
                              listenable: Listenable.merge([widget.show.liveSegment, _core.link]),
                              builder: (_, _) {
                                final current = widget.show.liveSegment.value;
                                if (current == null || !current.countdownVisible || current.countdown.remaining <= 0 ||
                                    current.rundownId != widget.planId || current.segmentId != widget.original.id ||
                                    (_core.link.value != Link.ok && _core.link.value != Link.slow)) {
                                  return const SizedBox.shrink();
                                }
                                final timer = current.countdown;
                                final color = timer.running ? t.c.text1 : t.c.warn;
                                return Row(mainAxisSize: MainAxisSize.min, children: [
                                  const SizedBox(width: MpSpace.s2),
                                  MpIcon(timer.running ? MpIcons.timer : MpIcons.pause, color: color),
                                  const SizedBox(width: MpSpace.s0),
                                  Text(clipTime(timer.remaining.ceil() * 1000).padLeft(5, '0'),
                                    style: t.subtitle.copyWith(color: color, fontFeatures: const [FontFeature.tabularFigures()])),
                                ]);
                              },
                            ),
                            if (templates.isNotEmpty) ...[
                              const SizedBox(width: MpSpace.s2),
                              SizedBox(width: math.min(204 * t.textScale, box.maxWidth * .4),
                                child: ChoiceMenu<String>(
                                  label: s.segCopy, placeholder: s.segCopy, selected: null,
                                  values: [for (final seg in templates) (seg.id, seg.name)],
                                  onSelect: _saving || _importing || _confirmExit ? null
                                      : (id) => _replaceDraft(templates.firstWhere((v) => v.id == id)),
                                )),
                            ],
                          ])),
                          const SizedBox(width: MpSpace.s1),
                          MpButton(
                            icon: MpIcons.x, kind: ButtonKind.ghost,
                            tooltip: s.closeTip, semanticLabel: s.close,
                            onPressed: _saving || _importing ? null : _escape,
                          ),
                        ])),
                      Padding(padding: const EdgeInsets.fromLTRB(MpSpace.s3, 0, MpSpace.s3, MpSpace.s2),
                        child: compact ? ChoiceMenu<SegmentPart>(
                          label: s.segMedia, selected: _part,
                          values: [for (final (i, p) in labels.indexed) (p, tabLabel(i))],
                          onSelect: _saving || _importing || _confirmExit ? null : _select,
                        ) : Wrap(spacing: MpSpace.s1, runSpacing: MpSpace.s1, children: [
                          for (final (i, p) in labels.indexed) MpButton(
                            icon: p.icon, label: names[i],
                            trailingIcon: issues[i] != null ? MpIcons.warn : enabled[i] ? MpIcons.check : null,
                            tooltip: issues[i], semanticLabel: tabLabel(i),
                            selected: _part == p, kind: _part == p ? ButtonKind.standard : ButtonKind.ghost,
                            onPressed: _saving || _importing || _confirmExit ? null : () => _select(p),
                          ),
                        ])),
                      Container(height: 1, color: t.c.stroke),
                      Expanded(child: AbsorbPointer(absorbing: _saving || _importing || _confirmExit, child: ExcludeFocus(
                        excluding: _saving || _importing || _confirmExit,
                        child: ListenableBuilder(
                          listenable: Listenable.merge([widget.show.lib, widget.show.docsVersion, widget.setup?.looks, widget.setup?.info]),
                          builder: (_, _) => _panels(s, t, wide),
                        ),
                      ))),
                      ListenableBuilder(listenable: Listenable.merge([widget.show.liveSegment, widget.show.air, _core.link]),
                        builder: (_, _) => _footer(s, t, compact)),
                    ]),
                  ));
                }),
              ),
            )),
          )),
        )),
      ),
    );
  }
}
