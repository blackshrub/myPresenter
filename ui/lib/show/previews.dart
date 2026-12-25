import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener, AppLifecycleState, WidgetsBinding;

import '../api/client.dart' show CoreClient, Link;
import '../api/pb/api.pb.dart';
import '../state/show.dart';
import '../l10n/strings.dart';
import '../platform/monitor_native.dart' if (dart.library.js_interop) '../platform/monitor_web.dart';
import 'output_status.dart';
import 'air_pane.dart' show multiviewScreens;
import 'chrome.dart' show Mode;

/// The Windows and macOS runners register PreviewTextures. Each opens a preview's
/// shared memory and shows it as an external texture, so no pixel passes through Dart.
const previewChannel = MethodChannel('mypresenter/preview');

/// Whether this process has the desktop texture adapter.
final Future<bool> previewTexturesAvailable = kIsWeb ? Future.value(false) : previewChannel
    .invokeMethod<void>('frames', -1)
    .then((_) => true, onError: (Object e) => e is PlatformException);

/// The real pictures for the operator's monitors: the core draws the program screen, the Next (the
/// slide the NEXT tag shows, drawn offscreen) and each stage screen into shared memory, and each one
/// shows as a texture. [textures] maps a screen id, or [next], to its texture id; a monitor without
/// one keeps its text stand-in (no texture side, nothing drawn yet, connection lost).
class Previews {
  Previews(this.show, this.mode);
  final ShowController show;
  final ValueListenable<Mode> mode;

  MonitorWindow? _window;
  String? _detached;
  Timer? _monitorPoll;
  late final _monitorInputs = Listenable.merge([show.hiddenOutputs, show.lib, show.core.link, textures]);
  VoidCallback? _refreshMonitor;
  bool get supportsWindow => MonitorWindow.supported;

  Future<void> openWindow(ScreenInfo screen, S s) async {
    if (_disposed || !supportsWindow) return;
    _closeWindow();
    final window = _window = MonitorWindow();
    final name = liveOutputName(s, screen);
    try {
      if (!await window.open(name, s.monitorFull, s.monitorPinned, s.monitorReturn)) throw StateError('blocked');
      if (_disposed || _window != window) return;
      _detached = screen.id;
      final jpeg = pictures.value[screen.id]?.value;
      if (jpeg != null && !show.hiddenOutputs.value.contains(screen.id)) window.frame(jpeg);
      _update();
      var sending = false, pending = false;
      Future<void> status() async {
        if (_disposed || _window != window) return;
        if (sending) {
          pending = true;
          return;
        }
        sending = true;
        pending = false;
        final connected = show.boothConnected;
        final hidden = show.hiddenOutputs.value.contains(screen.id);
        final texture = textures.value[screen.id];
        final output = show.outputs.value.where((o) => o.screenId == screen.id).firstOrNull;
        // Only a frame actually copied or decoded in the popup counts.
        final at = window.lastFrame;
        final current = show.lib.value.screens.where((v) => v.id == screen.id).firstOrNull;
        final available = current != null;
        final String info;
        if (!connected || !available) {
          info = at == null ? s.webBoothLost : s.monitorClosed(at.toIso8601String().substring(11, 19));
        } else if (hidden) {
          info = s.liveOutputHidden;
        } else if (at == null || (texture == null && !pictures.value.containsKey(screen.id))) {
          info = s.monitorNoFrame;
        } else {
          info = output?.receiverText(s) ?? '';
        }
        var open = false;
        try {
          final title = current == null ? name : liveOutputName(s, current);
          open = await window.update(connected ? texture : null, [title, if (info.isNotEmpty) info].join(' · '), hidden || !available);
        } catch (_) {
          // A browser can navigate away or revoke access to the popup.
        }
        sending = false;
        if (!open && _window == window) {
          _closeWindow();
          _update();
        } else if (pending) {
          unawaited(status());
        }
      }
      _refreshMonitor = status;
      _monitorInputs.addListener(status);
      _monitorPoll = Timer.periodic(const Duration(milliseconds: 350), (_) => status());
      await status();
    } catch (_) {
      if (!_disposed && _window == window) {
        _closeWindow();
        show.say(StatusNote(Note.refused, arg: s.monitorBlocked));
      }
    }
  }

  void _closeWindow() {
    _monitorPoll?.cancel();
    if (_refreshMonitor case final refresh?) _monitorInputs.removeListener(refresh);
    _refreshMonitor = null;
    _detached = null;
    _window?.close();
    _window = null;
  }

  /// The key of the picture of the next slide in [textures]: the audience screen as Space would leave it.
  static const next = 'next';

  /// The pictures of the next slide that are in view: the column with the screens may have no room for one.
  final _nextIn = <Object>{};
  void wantNext(Object view, bool on) {
    if (on ? _nextIn.add(view) : _nextIn.remove(view)) _update();
  }

  /// The column with the screens has room for the next slide, so the grid of slides does not need to show it as well.
  final nextBeside = ValueNotifier<bool>(false);
  void setNextBeside(bool on) {
    if (nextBeside.value != on) WidgetsBinding.instance.addPostFrameCallback((_) => nextBeside.value = on);
  }

  final textures = ValueNotifier<Map<String, int>>(const {});
  // The grid listens for outputs being added and removed. Only the corresponding monitor
  // receives a frame, even when several outputs play motion backgrounds at once.
  final pictures = ValueNotifier<Map<String, ValueNotifier<Uint8List>>>(const {});
  final _streamKeys = <String, String>{};
  final _ratios = <String, double>{};

  /// Use the dimensions of the returned preview. Older booths do not report screen sizes.
  double aspect(String key, {double fallback = 16 / 9}) => _ratios[key] ?? fallback;
  StreamSubscription<WebPreviewFrame>? _web;
  AppLifecycleListener? _visibility;

  /// Set while another workspace is in front: only these pictures are drawn (the Edit workspace's
  /// slide preview), since the Show monitors are out of sight.
  final only = ValueNotifier<List<(String, PreviewRequest)>?>(null);

  /// The key of the speaker's laptop picture in [textures] and [pictures].
  static const laptopPreview = 'laptop';

  final _names = <String, String>{}; // monitor -> shared memory name, for the open textures
  List<(String, PreviewRequest)> _sent = const [];
  late final Listenable _inputs = Listenable.merge([
    show.lib,
    show.core.link,
    show.playlistId,
    show.laptop,
    if (!kIsWeb) ...[...show.nextInputs, show.backgroundOff],
    if (kIsWeb) show.hiddenOutputs,
    if (kIsWeb && show.core is CoreClient) (show.core as CoreClient).previewPacing,
    mode,
    only,
  ]);
  var _on = false, _busy = false, _again = false, _disposed = false;
  Timer? _retry;
  int _backoff = 1;

  Future<void> start() async {
    if (kIsWeb) {
      final core = show.core;
      if (core is! CoreClient || _disposed) return;
      _web = core.webPreviewFrames.listen(_webFrame);
      _visibility = AppLifecycleListener(onHide: _update, onShow: _update);
      show.hiddenOutputs.addListener(_dropHidden);
    } else if (!await previewTexturesAvailable || _disposed) {
      return;
    }
    _on = true;
    _inputs.addListener(_update);
    _update();
  }

  /// The monitors Live's multiview draws: the three screens on air. Sizes are the boxes the pictures
  /// fit in.
  List<(String, PreviewRequest)> _wanted() {
    final link = show.core.link.value;
    if (link == Link.lost || link == Link.connecting) return const [];
    if (kIsWeb && (show.core is! CoreClient || !(show.core as CoreClient).webPreviews)) return const [];
    // A preset or draft editor stays mounted behind Live. Its off-screen
    // preview request must never replace the monitors in the foreground.
    final wanted = mode.value == Mode.edit ? only.value : null;
    final lib = show.lib.value;
    final (program, broadcast, stage) = multiviewScreens(lib);
    // The footer of Edit shows what is on air, also beside an open editor.
    final requests = [...?wanted, if (wanted != null) ...[
      if (program != null && !wanted.any((r) => r.$1 == program.id))
        (program.id, PreviewRequest(screenId: program.id, width: 160, height: 90, maxFps: 5)),
    ] else ...[
      if (program != null) (program.id, PreviewRequest(screenId: program.id, width: 640, height: 360, maxFps: 30)),
      if (broadcast != null) (broadcast.id, PreviewRequest(screenId: broadcast.id, width: 640, height: 360, maxFps: 15)),
      if (stage != null) (stage.id, PreviewRequest(screenId: stage.id, width: 480, height: 360, maxFps: 15)),
    ]];
    // Never let an off-air draft replace the real, detached program.
    final pin = _detached;
    if (pin != null && lib.screens.any((screen) => screen.id == pin)) {
      final active = requests.indexWhere((r) => r.$1 == pin && r.$2.next.isEmpty);
      final entry = active >= 0 ? requests.removeAt(active) :
          (pin, PreviewRequest(screenId: pin, width: 640, height: 360, maxFps: 15));
      requests.insert(0, entry);
    }
    final laptop = wanted == null && program != null ? _laptop(program.id) : null;
    // A Web client draws the next slide itself. Each new request starts its pictures again, also the one on air.
    if (!kIsWeb) return [...requests, ?laptop, if (wanted == null && program != null) ?_next(program.id)];
    final pace = (show.core as CoreClient).previewPacing.value;
    // A booth before 1.78 refuses the whole request when the laptop is in it.
    final card = show.core.protocolMinor >= 78 ? laptop : null;
    return pace.visible([...requests.take(3), ?card],
      tabHidden: WidgetsBinding.instance.lifecycleState == AppLifecycleState.hidden,
      detached: pin,
      hiddenOutputs: show.hiddenOutputs.value,
    );
  }

  /// What Space puts on the audience screen, or the card that waits behind a presentation.
  (String, PreviewRequest)? _next(String screen) {
    final go = _nextIn.isEmpty ? null : (show.next ?? show.afterBoundary)?.commands;
    return go == null || go.isEmpty ? null : (next, PreviewRequest(screenId: screen, next: go, width: 640, height: 360, maxFps: 15));
  }

  /// The connected laptop as a laptop card puts it on air, so the operator sees it before taking it.
  /// Every laptop card shows the same input: one small Next serves them all. While a dropped laptop
  /// connects again the card keeps its last picture under "Connecting…" (LaptopLinkMark).
  (String, PreviewRequest)? _laptop(String screen) {
    final state = show.laptop.value?.state;
    final dropped = state == LaptopState.LAPTOP_STATE_CONNECTING && _sent.any((sent) => sent.$1 == laptopPreview);
    if (state != LaptopState.LAPTOP_STATE_CONNECTED && !dropped) return null;
    final card = show.playlist?.items.indexWhere((it) => it.hasLaptop()) ?? -1;
    final go = card < 0 ? null : show.itemTarget(card)?.commands;
    return go == null ? null : (laptopPreview, PreviewRequest(screenId: screen, next: go, width: 480, height: 270, maxFps: 15));
  }

  void _update() {
    if (_disposed) return;
    if (_busy) {
      _again = true; // one request at a time; the latest wish goes next
      return;
    }
    final want = _wanted();
    if (listEquals(want, _sent)) return;
    _retry?.cancel();
    _busy = true;
    _send(want).whenComplete(() {
      _busy = false;
      if (_again && !_disposed) {
        _again = false;
        _update();
      }
    });
  }

  Future<void> _send(List<(String, PreviewRequest)> want) async {
    // Preserve the last confirmed picture during a resolution change.
    // A different screen, Next command or disconnected link always clears it.
    final keep = <String>{
      if (kIsWeb)
        for (final (key, request) in want)
          if (request.next.isEmpty && _sent.any((old) => old.$1 == key &&
              old.$2.screenId == request.screenId && old.$2.next.isEmpty)) key,
    };
    _sent = want;
    if (want.isEmpty) {
      _ratios.clear();
      // Lost: the core dropped this connection's previews; a reconnect asks again. Connected (an Edit
      // workspace with nothing open): the core stops drawing them.
      await _show(const {});
      if (show.core.link.value == Link.ok || show.core.link.value == Link.slow) {
        try {
          await show.core.request(Request(setPreviews: SetPreviews()));
        } catch (_) {
          // A closing connection already released this client's previews.
        }
      }
      return;
    }
    try {
      final r = await show.core.request(Request(setPreviews: SetPreviews(previews: [for (final w in want) w.$2])));
      _backoff = 1;
      final info = r.previews.previews;
      _ratios.clear();
      for (var i = 0; i < want.length && i < info.length; i++) {
        final p = info[i];
        if (p.width > 0 && p.height > 0) _ratios[want[i].$1] = p.width / p.height;
      }
      await _show({
        for (var i = 0; i < want.length && i < info.length; i++)
          if (info[i].name.isNotEmpty) want[i].$1: info[i].name,
      }, keep: keep);
    } catch (_) {
      _sent = const [];
      if (!_disposed && show.core.link.value == Link.ok) {
        _retry = Timer(Duration(seconds: _backoff), _update);
        if (_backoff < 8) _backoff *= 2;
      }
    }
  }

  /// Opens a texture per new name and closes the ones no longer named.
  Future<void> _show(Map<String, String> names, {Set<String> keep = const {}}) async {
    if (kIsWeb) {
      if (_disposed) return;
      final next = Map.of(pictures.value);
      for (final key in pictures.value.keys) {
        if (names[key] == null || names[key] != _names[key] && !keep.contains(key)) next.remove(key)?.dispose();
      }
      if (next.length != pictures.value.length) pictures.value = next;
      _names
        ..clear()
        ..addAll(names);
      _streamKeys
        ..clear()
        ..addEntries(names.entries.map((entry) => MapEntry(entry.value, entry.key)));
      return;
    }
    if (_disposed) return;
    final ids = Map.of(textures.value);
    final opening = <int>[];
    for (final key in [...ids.keys]) {
      if (names[key] != _names[key]) {
        previewChannel.invokeMethod<void>('close', ids.remove(key)).ignore();
        _names.remove(key);
      }
    }
    for (final MapEntry(:key, value: name) in names.entries) {
      if (ids.containsKey(key)) continue;
      try {
        final id = (await previewChannel.invokeMethod<int>('open', name))!;
        opening.add(id);
        if (_disposed) break;
        ids[key] = id;
        _names[key] = name;
      } on PlatformException {
        if (_disposed) break;
        // The next answer can bring a new name.
      }
    }
    if (_disposed) {
      for (final pending in opening) {
        previewChannel.invokeMethod<void>('close', pending).ignore();
      }
      return;
    }
    textures.value = ids;
  }

  void _dropHidden() {
    final hidden = show.hiddenOutputs.value;
    if (!pictures.value.keys.any(hidden.contains)) return;
    final next = Map.of(pictures.value);
    for (final key in hidden) {
      next.remove(key)?.dispose();
    }
    pictures.value = next;
  }

  void _webFrame(WebPreviewFrame frame) {
    if (_disposed || frame.jpeg.isEmpty || frame.jpeg.length > 128 * 1024) return;
    final link = show.core.link.value;
    final screen = _streamKeys[frame.name];
    if (screen == null || link == Link.lost || link == Link.connecting || show.hiddenOutputs.value.contains(screen)) return;
    final data = frame.jpeg;
    final jpeg = data is Uint8List ? data : Uint8List.fromList(data);
    if (screen == _detached) _window?.frame(jpeg);
    final monitor = pictures.value[screen];
    if (monitor != null) {
      monitor.value = jpeg;
    } else {
      pictures.value = {...pictures.value, screen: ValueNotifier(jpeg)};
    }
  }

  void dispose() {
    _disposed = true;
    _visibility?.dispose();
    _closeWindow();
    _retry?.cancel();
    if (_on) {
      _inputs.removeListener(_update);
      if (kIsWeb) show.hiddenOutputs.removeListener(_dropHidden);
      for (final id in textures.value.values) {
        previewChannel.invokeMethod<void>('close', id).ignore();
      }
      if (show.core.link.value == Link.ok) show.core.request(Request(setPreviews: SetPreviews())).ignore();
    }
    _web?.cancel();
    textures.dispose();
    for (final feed in pictures.value.values) {
      feed.dispose();
    }
    pictures.dispose();
    only.dispose();
  }
}
