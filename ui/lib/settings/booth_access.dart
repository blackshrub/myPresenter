import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import '../api/client.dart' show CoreError;
import '../api/pb/api.pb.dart' hide Align;
import '../design/dialog.dart';
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../state/show.dart';
import 'fields.dart';

class BoothAccessPanel extends StatefulWidget {
  const BoothAccessPanel({super.key, required this.core});
  final Core core;

  @override
  State<BoothAccessPanel> createState() => _BoothAccessPanelState();
}

class _BoothAccessPanelState extends State<BoothAccessPanel> {
  BoothAccess? _access;
  Timer? _poll;
  bool _busy = false;
  bool _failed = false;
  bool _showPasscode = false;
  bool? _disconnected;
  bool _history = false;
  bool _allHistory = false;
  bool _idCopied = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
    _poll = Timer.periodic(const Duration(seconds: 5), (_) => _refresh());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_busy) return;
    final generation = _generation;
    try {
      final response = await widget.core.request(Request(getBoothAccess: Empty()));
      if (!mounted || _busy || generation != _generation) return;
      if (!response.hasBoothAccess()) {
        if (!_failed) setState(() => _failed = true);
        return;
      }
      if (_access != response.boothAccess || _failed) {
        setState(() {
          _readAccess(response.boothAccess);
          _failed = false;
        });
      }
    } on CoreError {
      if (mounted && !_busy && generation == _generation && !_failed) setState(() => _failed = true);
    }
  }

  void _readAccess(BoothAccess access) {
    if (!access.enabled || _access?.passcode != access.passcode || _access?.accessId != access.accessId) {
      _showPasscode = false;
      _disconnected = null;
    }
    if (!access.enabled || _access?.accessId != access.accessId) _idCopied = false;
    _access = access;
  }

  void _changeFailed(SetBoothAccess change) {
    if (change.hasDisconnectDevice()) {
      _disconnected = false;
    } else {
      _failed = true;
    }
  }

  Future<void> _change(SetBoothAccess change) async {
    if (_busy) return;
    _generation++;
    setState(() { _busy = true; _failed = false; _disconnected = null; });
    try {
      final response = await widget.core.request(Request(setBoothAccess: change));
      if (!mounted) return;
      setState(() {
        if (!response.hasBoothAccess()) {
          _changeFailed(change);
          return;
        }
        _readAccess(response.boothAccess);
        if (change.hasDisconnectDevice()) {
          _disconnected = !response.boothAccess.devices.any((d) => d.id == change.disconnectDevice);
        }
      });
    } on CoreError {
      if (mounted) setState(() => _changeFailed(change));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _disconnect(BoothDevice device, String description) async {
    final s = S.of(context);
    final accepted = await confirm(Overlay.of(context), title: s.boothDisconnectTitle,
      body: s.boothDisconnectBody(description), keep: s.helpCancel, act: s.boothDisconnect, destructive: true);
    final current = _access;
    if (!mounted || !accepted || current == null || !current.enabled || !current.connected ||
        !current.devices.any((d) => d.id == device.id)) {
      return;
    }
    await _change(SetBoothAccess(disconnectDevice: device.id));
  }

  Widget _device(BoothDevice device) {
    final t = MpTheme.of(context), s = S.of(context);
    final mobile = const {'iOS', 'Android', 'myPlan'}.contains(device.device);
    final service = device.source == 'myplan' ? 'myPlan' : 'myPresenter Web';
    final label = device.name.isEmpty ? service : device.name;
    final detail = [
      if (device.name.isNotEmpty && device.device != service) service,
      if (device.device.isNotEmpty) device.device,
      DateFormat('dd/MM/yyyy HH:mm', 'en_US').format(DateTime.fromMillisecondsSinceEpoch(device.time.toInt() * 1000)),
    ].join(' · ');
    final description = '$label · $detail';
    return Container(
      key: ValueKey(device.id),
      padding: const EdgeInsets.symmetric(vertical: MpSpace.s1),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.c.stroke))),
      child: Row(children: [
        MpIcon(mobile ? MpIcons.phone : MpIcons.monitor, color: t.c.text2, size: 20),
        const SizedBox(width: MpSpace.s2),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: t.bodyStrong),
          Text(detail, style: t.caption),
        ])),
        const SizedBox(width: MpSpace.s1),
        MpButton(tooltip: s.boothDisconnectTip, label: s.boothDisconnect, semanticLabel: s.boothDisconnectDevice(description),
          destructive: true, kind: ButtonKind.ghost, onPressed: _busy ? null : () => _disconnect(device, description)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context), s = S.of(context);
    final access = _access;
    if (access == null) {
      return _failed ? MpBanner(text: s.boothAccessFailed) : Text(s.boothLoading, style: t.caption);
    }
    final shown = access.accessId.length == 6 ? access.accessId : access.accessId.replaceAllMapped(RegExp(r'.{4}(?!$)'), (m) => '${m[0]}-');
    final log = _allHistory ? access.entries : access.entries.take(6);
    final codeWidth = BoxConstraints(minWidth: 72 * t.textScale);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: DecoratedBox(
          decoration: BoxDecoration(color: t.c.bgRaised, borderRadius: BorderRadius.circular(MpRadius.card), border: Border.all(color: t.c.stroke)),
          child: Padding(
            padding: const EdgeInsets.all(MpSpace.s2),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              MpSwitch(value: access.enabled, label: s.boothEnable, onChanged: _busy ? null : (v) => _change(SetBoothAccess(enabled: v))),
              const SizedBox(height: MpSpace.s0),
              Semantics(liveRegion: true, child: Text(
                !access.enabled ? s.boothOff : access.connected ? s.boothOnline : s.boothWaiting,
                style: t.caption,
              )),
              if (widget.core.protocolMinor >= 16) MpReveal(visible: access.enabled, child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: MpSpace.s2),
                  MpSwitch(
                    value: access.browserControl,
                    label: s.boothAllowWebControl,
                    labelLines: 2,
                    minHeight: 44,
                    onChanged: _busy ? null : (v) => _change(SetBoothAccess(browserControl: v)),
                  ),
                  Semantics(liveRegion: true, child: Text(
                    access.browserOperating ? s.boothControlledFromWeb : s.boothAllowWebControlHint,
                    style: t.caption,
                  )),
                ],
              )),
            ]),
          ),
        ),
      ),
      if (_failed) ...[const SizedBox(height: MpSpace.s1), MpBanner(text: s.boothAccessFailed)],
      const SizedBox(height: MpSpace.s3),
      FieldRow(label: s.boothName, labelWidth: 128, child: CommitField(
        value: access.name, name: s.boothName,
        check: (name) => name.isEmpty || name.runes.length > 80 ? s.boothNameCheck : null,
        onCommit: (name) => _change(SetBoothAccess(name: name)),
      )),
      if (access.enabled && access.accessId.isNotEmpty) ...[
        const SizedBox(height: MpSpace.s1),
        FieldRow(label: s.webAccessId, labelWidth: 128, child: Wrap(
          spacing: MpSpace.s1, runSpacing: MpSpace.s0, crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ConstrainedBox(constraints: codeWidth, child: Text(shown,
              style: t.bodyStrong.copyWith(letterSpacing: access.accessId.length == 6 ? 1.4 : 0, fontFeatures: const [FontFeature.tabularFigures()]))),
            MpButton(tooltip: _idCopied ? s.boothCopiedIdTip : s.boothCopyIdTip, label: _idCopied ? s.boothIdCopied : s.setCopy, kind: ButtonKind.quiet, onPressed: _busy ? null : () async {
              await Clipboard.setData(ClipboardData(text: access.accessId));
              if (mounted && _access?.enabled == true) setState(() => _idCopied = true);
            }),
          ],
        )),
        const SizedBox(height: MpSpace.s1),
        FieldRow(label: s.webAccessPasscode, labelWidth: 128, child: Wrap(
          spacing: MpSpace.s1, runSpacing: MpSpace.s0, crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ConstrainedBox(constraints: codeWidth, child: Text(
              _showPasscode ? access.passcode : '•' * access.passcode.length,
              style: t.bodyStrong.copyWith(letterSpacing: 1.4, fontFeatures: const [FontFeature.tabularFigures()]))),
            MpButton(tooltip: _showPasscode ? s.boothHidePasscodeTip : s.boothShowPasscodeTip, label: _showPasscode ? s.setHideToken : s.setShowToken, kind: ButtonKind.quiet,
              onPressed: _busy ? null : () => setState(() => _showPasscode = !_showPasscode)),
          ],
        )),
      ],
      if (access.enabled && access.connected && widget.core.protocolMinor >= 67) ...[
        const SizedBox(height: MpSpace.s3),
        Semantics(header: true, child: Text(s.boothDevices, style: t.subtitle)),
        if (_disconnected case final result?)
          Padding(padding: const EdgeInsets.only(top: MpSpace.s1), child: Semantics(liveRegion: true,
            child: result ? Notice(s.boothDisconnected, icon: MpIcons.check) : MpBanner(text: s.boothDisconnectFailed))),
        if (access.devices.isEmpty)
          Padding(padding: const EdgeInsets.only(top: MpSpace.s1), child: Text(s.boothNoDevices, style: t.caption)),
        for (final device in access.devices) _device(device),
      ],
      const SizedBox(height: MpSpace.s3),
      MpDisclosureRow(label: s.boothHistory, icon: MpIcons.clock, open: _history,
        onPressed: () => setState(() => _history = !_history)),
      MpReveal(visible: _history, keepInView: true, child: Builder(builder: (_) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (access.entries.isEmpty) Text(s.boothNoHistory, style: t.caption),
          for (final entry in log)
            Container(
              padding: const EdgeInsets.symmetric(vertical: MpSpace.s0),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: t.c.strokeSubtle))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Wrap(spacing: MpSpace.s1, runSpacing: MpSpace.s0, children: [
                    Text(switch (entry.source) {
                      'myplan' => 'myPlan',
                      'mypresenter' => 'myPresenter',
                      _ => 'myPresenter Web',
                    }, style: t.bodyStrong),
                    if (entry.source == 'mypresenter_web_control') Text(s.boothControlSession, style: t.caption),
                    Text(entry.device, style: t.body),
                  ])),
                  const SizedBox(width: MpSpace.s1),
                  Text(DateFormat('dd/MM/yyyy HH:mm', 'en_US').format(
                    DateTime.fromMillisecondsSinceEpoch(entry.time.toInt() * 1000)),
                    style: t.caption.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
                ]),
                const SizedBox(height: MpSpace.s0),
                Text([entry.ip, entry.location.isEmpty ? s.boothUnknownLocation : s.boothLocation(entry.location)]
                  .where((value) => value.isNotEmpty).join(' · '), style: t.caption),
              ]),
            ),
          if (access.entries.length > 6)
            Padding(padding: const EdgeInsets.only(top: MpSpace.s0, bottom: MpSpace.s1),
              child: Align(alignment: Alignment.centerLeft, child: MpButton(
                tooltip: _allHistory ? s.boothLessHistoryTip : s.boothMoreHistoryTip,
                label: _allHistory ? s.boothLessHistory : s.boothMoreHistory,
                kind: ButtonKind.quiet, onPressed: () => setState(() => _allHistory = !_allHistory)))),
        ],
      ))),
    ]);
  }
}
