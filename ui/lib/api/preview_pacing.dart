import 'package:flutter/foundation.dart';

import 'pb/api.pb.dart';

/// The browser adapts its own monitors. The local output size, master clock
/// and other operators' previews are independent. No extra pings or timers.
enum PreviewSize {
  normal(416, 256, 8),
  reduced(320, 192, 4),
  small(256, 160, 2);

  const PreviewSize(this.width, this.height, this.fps);
  final int width, height;
  final double fps;

  PreviewRequest limit(PreviewRequest request) {
    final copy = request.deepCopy();
    if (copy.width > width) copy.width = width;
    if (copy.height > height) copy.height = height;
    if (copy.maxFps <= 0 || copy.maxFps > fps) copy.maxFps = fps;
    return copy;
  }

  /// Keep the separate monitor on air even if its opener is in another tab.
  /// Match the picture key, since an off-air draft can use the same screen.
  List<(String, PreviewRequest)> visible(
    Iterable<(String, PreviewRequest)> pictures, {
    required bool tabHidden,
    required String? detached,
    required Set<String> hiddenOutputs,
  }) => [
    for (final (key, request) in pictures)
      if (!hiddenOutputs.contains(key) && (!tabHidden || key == detached && request.next.isEmpty))
        (key, limit(request)),
  ];
}

/// Compare the passage of time at the two ends, not their wall clocks.
/// Repeated late telemetry catches congestion for view-only monitors too.
/// A slow file import or library query is not a network measurement.
class PreviewPacing extends ValueNotifier<PreviewSize> {
  PreviewPacing() : super(PreviewSize.normal);

  int? _offset;
  int _last = 0, _changed = -2000, _quiet = 0, _late = 0, _calibrated = 0;

  void reset() {
    _offset = null;
    _last = _quiet = _late = _calibrated = 0;
    _changed = -2000;
    value = PreviewSize.normal;
  }

  void _reduce(int now, {bool severe = false}) {
    // A persistent moderate delay calls for one step, even if it lasts
    // several minutes. A lower frame rate is reserved for worse conditions.
    if (!severe && value == PreviewSize.small) return;
    _quiet = now;
    final target = severe ? PreviewSize.small : PreviewSize.reduced;
    if (value == target || now - _changed < 1500) return;
    _changed = now;
    _late = 0;
    value = target;
  }

  void liveResponse(int now, Duration elapsed) {
    if (elapsed.inMilliseconds >= 180) _reduce(now, severe: elapsed.inMilliseconds >= 450);
  }

  void frame(int now, double boothSeconds) {
    if (!boothSeconds.isFinite) return;
    final offset = now - (boothSeconds * 1000).round();
    final gap = now - _last;
    _last = now;
    if (_offset == null || gap > 3000 || gap < 0) {
      _offset = offset;
      _quiet = _calibrated = now;
      _late = 0;
      return;
    }
    // Keep the fastest observed path across renegotiations. Otherwise the
    // first slow frame after a resize becomes the new "fast" baseline.
    // Allow independent clocks to drift by up to 1 ms every 4 seconds.
    final drift = (now - _calibrated) ~/ 4000;
    if (offset <= _offset! + drift) {
      _offset = offset;
      _calibrated = now;
    } else if (drift > 0) {
      _offset = _offset! + drift;
      _calibrated += 4000 * drift;
    }
    final lag = offset - _offset!;
    final severe = lag >= 450;
    if (severe || lag >= 150 && value == PreviewSize.normal) {
      _quiet = now;
      if (++_late >= 3) _reduce(now, severe: severe);
      return;
    }
    _late = 0;
    if (lag > (value == PreviewSize.small ? 300 : 80)) _quiet = now;
    if (value == PreviewSize.normal || now - _quiet < 10000) return;
    _quiet = _changed = now;
    value = value == PreviewSize.small ? PreviewSize.reduced : PreviewSize.normal;
  }
}
