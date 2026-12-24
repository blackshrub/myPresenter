import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb, setEquals;
import 'package:flutter/widgets.dart';

import '../api/client.dart';
import '../api/pb/api.pb.dart' hide Image;
import '../design/icons.dart';
import '../design/theme.dart';
import '../l10n/strings.dart';
import '../state/show.dart' show Core;

/// One request a second for each camera on view, whoever shows it.
class _Feed extends ChangeNotifier {
  _Feed(this.core, this.path) { _ask(); }
  static final _open = <(Core, String), _Feed>{};
  /// Cameras that sent nothing when they were last asked. A page that opens later says so at once.
  static final _quiet = <(Core, String)>{};
  final Core core;
  final String path;
  Uint8List? jpeg;
  late bool silent = _quiet.contains((core, path));
  bool onAir = false;
  int _users = 0, _empty = 0;
  /// Slides of a song that this camera stands behind.
  int _slides = 0;
  Timer? _next;

  /// After this frame, because a slide may come or go while the page is built.
  static void _tell() => scheduleMicrotask(() {
    final now = {for (final f in _open.values) if (f.silent && f.jpeg == null && f._slides > 0) (f.core, f.path)};
    if (!setEquals(now, CameraPicture.missing.value)) CameraPicture.missing.value = now;
  });

  static _Feed join(Core core, String path, {required bool slide}) {
    final feed = _open.putIfAbsent((core, path), () => _Feed(core, path));
    feed._users++;
    if (slide) feed._slides++;
    _tell();
    return feed;
  }
  void leave({required bool slide}) {
    if (slide) _slides--;
    _tell();
    if (--_users > 0) return;
    _open.remove((core, path));
    _next?.cancel();
    dispose();
  }

  Future<void> _ask() async {
    try {
      final picture = (await core.request(Request(renderBackground: RenderBackground(session: 'camera', path: path, width: 480)),
        timeout: const Duration(seconds: 8))).backgroundPicture;
      if (_users == 0) return;
      onAir = picture.onAir;
      if (picture.jpeg.isNotEmpty) {
        jpeg = Uint8List.fromList(picture.jpeg);
        silent = false;
      } else {
        silent |= ++_empty > 20; // about five seconds
      }
    } on CoreError catch (e) {
      if (_users == 0 || e.code == ErrorCode.ERROR_CODE_UNAUTHORIZED) return; // a browser: the icon and the name stay
      silent = jpeg == null;
    }
    silent ? _quiet.add((core, path)) : _quiet.remove((core, path));
    notifyListeners();
    _tell();
    _next = Timer(Duration(milliseconds: jpeg == null ? 250 : 1000), _ask);
  }
}

/// What a camera of the settings sends now. Until then its place says what it waits for.
class CameraPicture extends StatefulWidget {
  const CameraPicture({super.key, required this.core, required this.path, this.words = true, this.place, this.instead});
  final Core core;
  final String path;
  /// False on a small tile, where the icon says enough.
  final bool words;
  /// Puts the picture in its place, with words before it.
  final Widget Function(Widget picture)? place;
  /// What the screens show while this camera sends nothing.
  final Widget? instead;

  /// A screen shows this camera now, as far as an open picture of it knows.
  static bool onAir(Core core, String path) => _Feed._open[(core, path)]?.onAir ?? false;

  /// The cameras behind the slides on view that send nothing.
  static final missing = ValueNotifier<Set<(Core, String)>>(const {});

  @override
  State<CameraPicture> createState() => _CameraPictureState();
}

class _CameraPictureState extends State<CameraPicture> {
  _Feed? _feed;
  bool _slide = false;

  void _changed() { if (mounted) setState(() {}); }

  void _join(bool on) {
    if (on == (_feed != null) && (_feed == null || _feed!.core == widget.core && _feed!.path == widget.path)) return;
    _leave();
    if (on) _feed = _Feed.join(widget.core, widget.path, slide: _slide = widget.instead != null)..addListener(_changed);
  }

  void _leave() {
    _feed?..removeListener(_changed)..leave(slide: _slide);
    _feed = null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A page behind another one asks for nothing.
    _join(TickerMode.valuesOf(context).enabled);
  }

  @override
  void didUpdateWidget(CameraPicture old) {
    super.didUpdateWidget(old);
    _join(_feed != null);
  }

  @override
  void dispose() {
    _leave();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context), s = S.of(context), feed = _feed;
    final silent = feed?.silent == true, place = widget.place ?? (Widget picture) => picture;
    if (feed?.jpeg case final jpeg?) return place(Image.memory(jpeg, fit: BoxFit.cover, gaplessPlayback: true, excludeFromSemantics: true));
    if (widget.instead case final instead? when silent) return instead;
    return place(ColoredBox(color: t.c.bgBase, child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
      if (widget.instead == null) silent ? MpIcon(MpIcons.warn, color: t.c.warn) : MpIcon(MpIcons.camera, color: t.c.text3),
      if (widget.words) Padding(padding: const EdgeInsets.fromLTRB(MpSpace.s1, MpSpace.s0, MpSpace.s1, 0),
        child: Text(silent ? s.camNoPicture : kIsWeb ? '' : s.camWaiting, style: t.caption, textAlign: TextAlign.center)),
    ]))));
  }
}
