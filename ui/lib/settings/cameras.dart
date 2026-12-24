import 'dart:async';

import 'package:flutter/widgets.dart';

import '../api/client.dart';
import '../api/pb/api.pb.dart';
import '../backgrounds/camera.dart';
import '../backgrounds/catalog.dart' show cameraPath;
import '../design/dialog.dart';
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import 'fields.dart';
import 'setup.dart';

/// Cameras are chosen here once, on the booth computer. After that they are backgrounds like any other.
bool hasCameras(SetupController setup) => setup.canConfigureDevices && setup.core.protocolMinor >= 88 && (setup.info.value?.settings.hasCameras() ?? false);

/// "BOOTH-PC (Camera 1)" is a computer and what it sends. People know it by the second part.
String cameraName(FoundCamera found) => RegExp(r'\((.+)\)$').firstMatch(found.ndi ? found.name : '')?[1] ?? found.name;

/// A camera at 29.97 or 30 is measured as 29 to 31. The number stays still while someone looks at it.
int cameraRate(double fps) => const [24, 25, 30, 50, 60].where((r) => (fps - r).abs() <= r * .06)
    .fold<int?>(null, (best, r) => best == null || (fps - r).abs() < (fps - best).abs() ? r : best) ?? fps.round();

class CamerasPanel extends StatefulWidget {
  const CamerasPanel({super.key, required this.setup, required this.cameras, required this.onChange});
  final SetupController setup;
  final List<Camera> cameras;
  final Future<void> Function(void Function(Settings) edit) onChange;

  @override
  State<CamerasPanel> createState() => _CamerasPanelState();
}

class _CamerasPanelState extends State<CamerasPanel> {
  CameraList? _now;
  Timer? _next;
  int _request = 0;
  /// How often a camera had no picture in a row. A camera needs a few seconds to start.
  final _misses = <String, int>{};
  static const _patience = 3;
  static const double _width = 640;
  /// The source that a press adds now.
  String _adding = '';

  @override
  void initState() {
    super.initState();
    _look();
  }

  @override
  void dispose() {
    _next?.cancel();
    super.dispose();
  }

  /// A camera that starts while this page is open shows by itself.
  Future<void> _look() async {
    _next?.cancel();
    final request = ++_request;
    try {
      final r = await widget.setup.core.request(Request(findCameras: Empty()), timeout: const Duration(seconds: 10));
      if (!mounted || request != _request) return;
      setState(() {
        _now = r.cameras;
        for (final c in widget.cameras) {
          final key = _key(c);
          _misses[key] = r.cameras.states.any((v) => v.id == c.id) ? 0 : (_misses[key] ?? 0) + 1;
        }
      });
    } on CoreError {
      // The strip says that the booth is away. The next try follows.
    }
    if (mounted && request == _request) _next = Timer(const Duration(seconds: 2), _look);
  }

  static String _key(Camera c) => '${c.id} ${c.source}';

  Future<void> _change(void Function(List<Camera>) edit) async {
    await widget.onChange((st) => edit(st.ensureCameras().list));
    if (mounted) unawaited(_look());
    await widget.setup.loadLooks(); // the background library names them
  }

  Future<void> _add(FoundCamera found) async {
    if (_adding.isNotEmpty) return;
    setState(() => _adding = found.source);
    await _change((list) => list.add(Camera(name: cameraName(found), source: found.source)));
    if (mounted) setState(() => _adding = '');
  }

  Future<void> _remove(Camera camera) async {
    final s = S.of(context);
    if (CameraPicture.onAir(widget.setup.core, '$cameraPath${camera.id}') && !await confirm(Overlay.of(context),
        title: s.camRemoveLiveTitle(camera.name), body: s.camRemoveLiveBody, keep: s.editCancel, act: s.camRemove, destructive: true)) {
      return;
    }
    if (mounted) await _change((list) => list.removeWhere((c) => c.id == camera.id));
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context), t = MpTheme.of(context), now = _now;
    final found = [for (final f in now?.found ?? const <FoundCamera>[]) if (!widget.cameras.any((c) => c.source == f.source)) f]
      ..sort((a, b) => a.ndi == b.ndi ? cameraName(a).toLowerCase().compareTo(cameraName(b).toLowerCase()) : a.ndi ? 1 : -1);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Para(s.camLead),
      for (final camera in widget.cameras) Padding(key: ValueKey(camera.id), padding: const EdgeInsets.only(top: MpSpace.s3), child: _row(s, t, camera)),
      const SizedBox(height: MpSpace.s4),
      Semantics(header: true, child: Text(s.camAddTitle, style: t.subtitle)),
      const SizedBox(height: MpSpace.s1),
      for (final f in found) Padding(padding: const EdgeInsets.symmetric(vertical: MpSpace.s0), child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _width), child: Row(children: [
          MpIcon(MpIcons.camera, color: t.c.text2),
          const SizedBox(width: MpSpace.s2),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(f.name, style: t.body, maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(f.ndi ? s.camOnNetwork : s.camOnComputer, style: t.caption),
          ])),
          const SizedBox(width: MpSpace.s2),
          MpButton(label: s.camAdd, semanticLabel: '${s.camAdd} · ${f.name}', icon: MpIcons.plus, tooltip: s.camAddTip, busy: _adding == f.source,
            onPressed: _adding.isEmpty ? () => unawaited(_add(f)) : null),
        ]))),
      if (now == null) Notice(s.camLooking, icon: MpIcons.clock)
      else if (found.isEmpty) Para(widget.cameras.isNotEmpty ? s.camNoMore : now.ndiAvailable ? s.camNone : s.camNoneHere, hint: true),
      if (now != null && !now.ndiAvailable) ...[const SizedBox(height: MpSpace.s2), SiteLine(text: s.camNoNdi, link: 'ndi.video/tools', label: s.ndiWebsite, address: 'https://ndi.video/tools/', style: t.caption)],
    ]);
  }

  Widget _row(S s, MpTheme t, Camera camera) {
    final state = _now?.states.where((v) => v.id == camera.id).firstOrNull;
    final starting = state == null && (_misses[_key(camera)] ?? 0) < _patience;
    final ndi = camera.source.startsWith('ndi:'), source = camera.source.substring(camera.source.indexOf(':') + 1);
    final others = [for (final f in _now?.found ?? const <FoundCamera>[]) if (f.source != camera.source) (f.source, f.name)];
    Widget word(String label) => SizedBox(width: 64, child: ExcludeSemantics(child: Text(label, style: t.label)));
    final details = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        word(s.camNameLabel),
        Expanded(child: CommitField(value: camera.name, name: s.camName, check: (v) => v.isEmpty || v.length > 80 ? s.camNameNeeded : null,
          onCommit: (v) => unawaited(_change((list) { for (final c in list) { if (c.id == camera.id) c.name = v; } })))),
        const SizedBox(width: MpSpace.s1),
        MpButton(icon: MpIcons.trash, kind: ButtonKind.ghost, semanticLabel: '${s.camRemove} · ${camera.name}', tooltip: s.camRemoveTip,
          onPressed: () => unawaited(_remove(camera))),
      ]),
      const SizedBox(height: MpSpace.s1),
      Row(children: [word(s.camSource), Expanded(child: ChoiceMenu<String>(label: s.camSource, tooltip: s.camSourceTip, icon: MpIcons.camera, kind: ButtonKind.quiet,
        selected: camera.source, values: [
          (camera.source, _now?.found.where((f) => f.source == camera.source).firstOrNull?.name ?? source), ...others],
        onSelect: (v) => unawaited(_change((list) { for (final c in list) { if (c.id == camera.id) c.source = v; } }))))]),
      const SizedBox(height: MpSpace.s1),
      Semantics(liveRegion: true, child: Row(children: [
        MpIcon(state != null ? MpIcons.check : starting ? MpIcons.clock : MpIcons.warn,
          color: state != null ? t.c.text1 : starting ? t.c.text3 : t.c.warn),
        const SizedBox(width: MpSpace.s1),
        Expanded(child: Text(state == null ? starting ? s.camWaiting : ndi ? s.camCheckSource : s.camCheckCable
          : s.camShows('${state.width} × ${state.height}', '${cameraRate(state.fps)}'), style: t.caption)),
      ])),
    ]);
    return ConstrainedBox(constraints: const BoxConstraints(maxWidth: _width), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(width: 192, child: ClipRRect(borderRadius: BorderRadius.circular(MpRadius.card), child: AspectRatio(aspectRatio: 16 / 9,
        child: CameraPicture(key: ValueKey(camera.source), core: widget.setup.core, path: '$cameraPath${camera.id}', words: false)))),
      const SizedBox(width: MpSpace.s3),
      Expanded(child: details),
    ]));
  }
}
