import 'dart:async';
import 'dart:convert';
import 'dart:ui' show AppExitType;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import '../api/pb/api.pb.dart' hide Align;
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../platform/backup.dart';
import '../platform/window_frame.dart' show macDesktop, openLoginItems;
import '../state/show.dart' show operatorDate;
import 'fields.dart';

const _working = {
  'preparing',
  'pairing',
  'uploading',
  'copying',
  'sending',
  'downloading',
  'verifying',
  'waiting',
  'retrying',
};
const _full = ['lan', 'move', 'local'];

String _title(S s, String mode) => switch (mode) {
  'lan' => s.moveLan,
  'move' => s.moveCloud,
  'local' => s.moveLocal,
  'data' => s.moveText,
  _ => s.moveRoutine,
};

String _status(S s, String value) => switch (value) {
  '' || 'waiting' => s.moveWaiting,
  'preparing' => s.movePreparing,
  'copying' => s.moveCopy,
  'sending' => s.moveSend,
  'uploading' => s.moveUpload,
  'downloading' => s.moveDownload,
  'retrying' => s.moveRetrying,
  'cloudFull' => s.moveCloudFull,
  'diskFull' => s.moveDiskFull,
  'verifying' => s.moveVerify,
  'pairing' => s.movePair,
  'ready' => s.moveReady,
  'complete' => s.moveDone,
  'synced' => s.moveSynced,
  'paused' => s.movePaused,
  'broadcast' => s.moveBroadcast,
  'occupied' => s.moveOccupied,
  'folder' => s.moveFolderError,
  'denied' => s.moveDenied,
  'wrongCode' => s.moveBadCode,
  'pair' => s.moveBadPair,
  'expired' || 'unavailable' => s.moveUnavailable,
  'exists' => s.moveExists,
  'unconfigured' => s.moveUnconfigured,
  'network' => s.moveNetwork,
  'cancelled' => s.moveCancelled,
  'missing' => s.moveMissing,
  'stopped' => s.moveStopped,
  _ => s.moveError,
};

String _bytes(int count) {
  if (count < 1000) return '$count B';
  if (count < 1000000) return '${(count / 1000).toStringAsFixed(1)} KB';
  if (count < 1000000000) return '${(count / 1000000).toStringAsFixed(1)} MB';
  return '${(count / 1000000000).toStringAsFixed(2)} GB';
}

String _date(int seconds) {
  final when = DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
  return '${operatorDate(when)} · ${DateFormat('HH.mm', 'en_US').format(when)}';
}

bool cloudBackupFailed(BackupProgress p) => !_full.contains(p.mode) && const {
  'error', 'diskFull', 'cloudFull', 'missing', 'unconfigured', 'denied', 'stopped',
  'expired', 'unavailable', 'wrongCode', 'network', 'snapshot', 'changed',
}.contains(p.state);

class BackupStatus extends StatelessWidget {
  const BackupStatus(this.report, {super.key, this.receiving = false, this.canSync = false});
  final BackupProgress report;
  final bool receiving, canSync;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final p = report;
    final full = _full.contains(p.mode);
    final total = p.total.toInt();
    final done = p.done.toInt().clamp(0, total);
    final speed = p.speed.toInt();
    final progress = total == 0 ? 0.0 : done / total;
    final saved = p.saved.toInt(), text = p.dataSaved.toInt(), expiry = p.expires.toInt();
    final status = canSync && !full && p.state == 'error' ? s.moveSyncError : _status(s, p.state);
    final heading = receiving
        ? _title(s, p.mode)
        : full
        ? s.moveFull
        : s.moveSync;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: MpSpace.s1,
      children: [
        Semantics(liveRegion: true, child: Text('$heading · $status', style: t.bodyStrong)),
        if (p.rundown.isNotEmpty && !full) Text(p.rundown, style: t.body),
        if (p.state == 'synced' && p.rundown.isEmpty) Text(s.moveEmpty, style: t.caption),
        if (total > 0 && (_working.contains(p.state) || ['paused', 'broadcast'].contains(p.state))) ...[
          Semantics(
            label: heading,
            value: '${(progress * 100).floor()}%',
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: ColoredBox(
                color: t.c.stroke,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: progress,
                    child: Container(height: 6, color: t.c.accent),
                  ),
                ),
              ),
            ),
          ),
          Text(
            [
              '${(progress * 100).floor()}%',
              '${_bytes(done)} / ${_bytes(total)}',
              if (speed > 0) '${_bytes(speed)}/s',
            ].join(' · '),
            style: t.caption,
          ),
        ],
        if (!receiving) ...[
          if (saved > 0) Text('${s.moveSaved} · ${_date(saved)}', style: t.caption),
          if (text > saved) Text('${s.moveSavedText} · ${_date(text)}', style: t.caption),
        ],
        if ((!receiving || p.mode == 'move') && expiry * 1000 > DateTime.now().millisecondsSinceEpoch)
          Text('${s.moveExpires} ${_date(expiry)}', style: t.bodyStrong),
      ],
    );
  }
}

BackupProgress _read(BackupPort port, [String name = 'progress.json']) {
  try {
    final json = port.read(name);
    if (json != null) return BackupProgress()..mergeFromProto3Json(jsonDecode(json));
  } on Exception {
    return BackupProgress(state: 'error');
  }
  return BackupProgress();
}

class _Methods extends StatelessWidget {
  const _Methods(this.select, {required this.receive});
  final ValueChanged<String> select;
  final bool receive;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    Widget row(String mode, MpIcons icon, String summary) =>
        MpDisclosureRow(label: _title(s, mode), summary: summary, icon: icon, onPressed: () => select(mode));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: MpSpace.s1,
      children: [
        if (receive) ...[
          row('event', MpIcons.reset, s.moveBasic),
          Container(
            height: 1,
            color: t.c.strokeSubtle,
            margin: const EdgeInsets.symmetric(vertical: MpSpace.s1),
          ),
          Text(s.moveFull, style: t.bodyStrong),
        ],
        Para(s.moveFullInfo, hint: true),
        row('lan', MpIcons.link, s.moveLanInfo),
        row('move', MpIcons.clock, s.moveCloudInfo),
        row('local', MpIcons.monitor, s.moveLocalInfo),
      ],
    );
  }
}

/// The receiver exists only during initial setup and cannot replace an existing library.
class BoothTransfer extends StatefulWidget {
  const BoothTransfer({super.key, this.onBack, this.rundowns = const [], this.live = false, this.openDetails = false});
  final bool openDetails;
  final VoidCallback? onBack;
  final List<Rundown> rundowns;
  final bool live;
  @override
  State<BoothTransfer> createState() => _BoothTransferState();
}

class _BoothTransferState extends State<BoothTransfer> {
  final port = backupPort!;
  final field = TextEditingController();
  final focus = FocusNode();
  final statusKey = GlobalKey();
  late final Timer timer;
  bool get receive => widget.onBack != null;
  bool moving = false, details = false, showCode = false, copied = false, failed = false, submitted = false;
  String? mode;
  late BackupProgress p;
  late BackupProgress result;
  bool get busy => _working.contains(p.state) || port.read('command.json') != null;
  bool get ready => receive && (p.state == 'ready' || port.read('install') != null);
  bool get paused => port.read('paused') != null;
  bool get offline => port.read('heartbeat') == null;

  @override
  void initState() {
    super.initState();
    details = widget.openDetails;
    poll();
    if (receive && (busy || ready)) {
      mode = p.mode.isEmpty ? 'event' : p.mode;
      submitted = true;
    }
    timer = Timer.periodic(const Duration(milliseconds: 750), (_) => setState(poll));
  }

  void poll() {
    p = _read(port);
    result = _read(port, 'result.json');
    if (port.read('command.json') != null) p = BackupProgress(state: 'waiting', mode: mode);
    if (offline && !ready) p.state = 'stopped';
  }

  @override
  void dispose() {
    timer.cancel();
    field.dispose();
    focus.dispose();
    super.dispose();
  }

  void write(String name, String? value) {
    try {
      port.write(name, value);
      setState(() {
        failed = false;
        poll();
      });
    } on Exception {
      setState(() => failed = true);
    }
  }

  void select(String? choice) {
    setState(() {
      if (!(choice == 'data' || mode == 'data' && choice == 'event')) field.clear();
      mode = choice;
      submitted = failed = copied = showCode = false;
    });
    if (choice != null && (receive || choice == 'local')) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) focus.requestFocus();
      });
    }
  }

  void start() {
    submitted = true;
    write('command.json', jsonEncode({'mode': mode ?? 'data', 'receive': receive, 'value': field.text.trim()}));
    if (!receive) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final status = statusKey.currentContext;
        if (status != null) {
          Scrollable.ensureVisible(status, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart);
        }
      });
    }
  }

  Widget secret(S s, String code, {bool hide = true}) {
    return Wrap(
      spacing: MpSpace.s1,
      runSpacing: MpSpace.s1,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(hide ? s.moveCode : s.moveAddress, style: MpTheme.of(context).bodyStrong),
        if (!hide || showCode) Text(code, style: MpTheme.of(context).body),
        if (hide)
          MpButton(
            tooltip: showCode ? s.moveHideTip : s.moveShowTip,
            label: showCode ? s.setHideToken : s.setShowToken,
            icon: showCode ? MpIcons.eyeOff : MpIcons.eye,
            kind: ButtonKind.ghost,
            onPressed: () => setState(() => showCode = !showCode),
          ),
        MpButton(
          tooltip: copied ? s.moveCopiedTip : s.moveCopyTip,
          label: copied ? s.moveCopied : s.setCopy,
          kind: ButtonKind.quiet,
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: code));
            if (mounted) setState(() => copied = true);
          },
        ),
      ],
    );
  }

  List<Widget> controls(S s) {
    final t = MpTheme.of(context);
    final selected = port.read('selected') ?? '';
    final options = [
      ('', s.moveAuto),
      for (final r in widget.rundowns)
        if (!r.archived) (r.id, [r.date, r.name].where((v) => v.isNotEmpty).join(' · ')),
    ];
    final code = port.read('code');
    final canSync = !paused && !busy && !offline;
    return [
      Padding(
        key: statusKey,
        padding: const EdgeInsets.only(top: MpSpace.s1),
        child: BackupStatus(p, canSync: details && canSync),
      ),
      if (p.state == 'missing')
        if (port.read('missing.json') case final String paths)
          Text((jsonDecode(paths) as List).take(3).join('\n'), style: t.caption),
      MpDisclosureRow(
        label: s.moveDetails,
        open: details,
        onPressed: () => setState(() {
          details = !details;
          showCode = copied = false;
          moving = false;
          mode = null;
        }),
      ),
      if (details) ...[
        Para(s.moveScope, hint: true),
        // A saved service may have been archived. Keep the menu to clear it.
        if (options.length == 1 && selected.isEmpty)
          MergeSemantics(child: FieldRow(label: s.moveActive, child: Text(s.moveAuto, style: t.body)))
        else
          FieldRow(
            label: s.moveActive,
            child: ChoiceMenu<String>(
              label: s.moveActive,
              values: options,
              selected: options.any((v) => v.$1 == selected) ? selected : '',
              onSelect: widget.live ? null : (v) => write('selected', v.isEmpty ? null : v),
            ),
          ),
        Text('${s.moveBooth} · ${port.read("booth") ?? "—"}', style: t.caption),
        Text('${s.moveMachine} · ${port.read("machine") ?? "—"}', style: t.caption),
        if (code != null) secret(s, code),
        Wrap(
          spacing: MpSpace.s1,
          runSpacing: MpSpace.s1,
          children: [
            MpButton(
              tooltip: paused ? s.moveResumeTip : s.movePauseTip,
              label: paused ? s.moveResume : s.pause,
              icon: paused ? MpIcons.play : MpIcons.pause,
              onPressed: () => write('paused', paused ? null : ''),
            ),
            if (macDesktop && offline)
              MpButton(tooltip: s.moveLoginTip, label: s.moveLoginItems, onPressed: openLoginItems)
            else
              MpButton(tooltip: s.moveSyncTip, label: s.moveSyncNow, onPressed: canSync ? start : null),
          ],
        ),
      ],
      Container(height: 1, color: t.c.strokeSubtle),
      MpDisclosureRow(
        label: s.moveTitle,
        icon: MpIcons.monitor,
        open: moving,
        onPressed: () => setState(() {
          moving = !moving;
          details = showCode = copied = false;
          mode = null;
          submitted = false;
          field.clear();
        }),
      ),
      if (moving && mode == null && !(_full.contains(p.mode) && busy)) _Methods(select, receive: false),
      if (_full.contains(p.mode) && busy) ...[
        if (p.state == 'pairing' || p.state == 'retrying' && p.mode == 'lan')
          if (port.read('pair') case final String invitation) secret(s, invitation, hide: false),
        if (!moving || mode == null) MpButton(tooltip: s.moveCancelTip, label: s.editCancel, onPressed: () => write('cancel', '')),
      ] else if (result.state.isNotEmpty && p.mode != result.mode)
        Text('${_title(s, result.mode)} · ${_status(s, result.state)}', style: t.body),
    ];
  }

  List<Widget> method(S s, String choice) {
    final t = MpTheme.of(context);
    final local = choice == 'local', lan = choice == 'lan', text = choice == 'data';
    final input = local || receive;
    final code = port.read('code');
    final label = local
        ? s.setBackupFolder
        : lan
        ? s.moveAddress
        : s.moveCode;
    final block =
        busy ||
        widget.live ||
        paused ||
        offline ||
        input && field.text.trim().isEmpty ||
        !receive && choice == 'move' && p.expires.toInt() * 1000 > DateTime.now().millisecondsSinceEpoch;
    return [
      if (!receive) Text(_title(s, choice), style: t.bodyStrong),
      Para(
        local
            ? (receive ? s.moveFolderIn : s.moveFolderOut)
            : lan
            ? (receive ? s.moveReceiveLan : s.moveSendLan)
            : receive
            ? s.moveReceiveCloud
            : s.moveSendCloud,
      ),
      if (receive && !lan && !local)
        Para(
          choice == 'move'
              ? s.moveCloudInfo
              : text
              ? s.moveTextHint
              : s.moveBasic,
          hint: true,
        ),
      if (!receive && choice == 'move' && code != null) secret(s, code),
      if (input) ...[
        Text(label, style: t.bodyStrong),
        Row(
          children: [
            Expanded(
              child: MpTextField(
                controller: field,
                focusNode: focus,
                name: label,
                disableAutofill: true,
                readOnly: busy,
                onEscape: busy ? null : () => select(null),
                obscureText: !showCode && !local && !lan,
                onChanged: (_) => setState(() {}),
              ),
            ),
            if (local) ...[
              const SizedBox(width: MpSpace.s1),
              MpButton(
                tooltip: s.moveBrowseTip,
                label: s.moveBrowse,
                onPressed: busy
                    ? null
                    : () async {
                        final folder = await port.folder(s.setBackupFolder);
                        if (mounted && folder != null) setState(() => field.text = folder);
                      },
              ),
            ] else if (!lan)
              MpButton(
                icon: showCode ? MpIcons.eyeOff : MpIcons.eye,
                tooltip: showCode ? s.setHideToken : s.setShowToken,
                kind: ButtonKind.ghost,
                onPressed: () => setState(() => showCode = !showCode),
              ),
          ],
        ),
      ],
      if (receive) Para(s.moveConfirm, hint: true),
      if (receive && (submitted || offline)) BackupStatus(p, receiving: true),
      if (receive && paused) MpButton(tooltip: s.moveResumeTip, label: s.moveResume, onPressed: () => write('paused', null)),
      if (!busy)
        Wrap(
          spacing: MpSpace.s2,
          runSpacing: MpSpace.s1,
          children: [
            MpButton(tooltip: s.moveBackTip, label: s.moveBack, icon: MpIcons.arrowLeft, onPressed: () => select(null)),
            MpButton(
              tooltip: receive ? s.moveAcceptTip : s.moveBeginTip,
              label: receive ? s.moveAccept : s.moveBegin,
              kind: ButtonKind.primary,
              strong: true,
              onPressed: block ? null : start,
            ),
          ],
        )
      else if (receive || _full.contains(p.mode))
        MpButton(tooltip: s.moveCancelTip, label: s.editCancel, onPressed: () => write('cancel', '')),
      if (receive && !busy && (choice == 'event' || text))
        MpButton(
          tooltip: text ? s.moveRoutineTip : s.moveTextTip,
          label: text ? s.moveRoutine : s.moveText,
          kind: ButtonKind.quiet,
          wrapLabel: true,
          onPressed: () => select(text ? 'event' : 'data'),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    if (receive) {
      void back() => mode == null ? widget.onBack!() : select(null);
      return Sheet(
        label: s.moveRestore,
        page: mode == null ? 0 : 1,
        onClose: busy || ready ? null : back,
        nav: ListView(
          children: [
            NavGroup(s.frTitle),
            MpButton(
              tooltip: s.moveLanguageTip,
              kind: ButtonKind.ghost,
              wrapLabel: true,
              icon: MpIcons.arrowLeft,
              label: s.frStepLanguage,
              onPressed: busy || ready ? null : widget.onBack,
            ),
          ],
        ),
        body: SheetPage(
          title: mode == null ? s.moveRestore : _title(s, mode!),
          children: [
            if (ready) ...[
              Notice(s.moveReady, icon: MpIcons.check, boxed: true),
              MpButton(
                tooltip: s.moveRestartTip,
                label: s.moveInstalled,
                kind: ButtonKind.primary,
                onPressed: () => ServicesBinding.instance.exitApplication(AppExitType.cancelable),
              ),
            ] else if (mode == null)
              _Methods(select, receive: true)
            else
              ...method(s, mode!),
            if (failed) MpBanner(text: s.moveError),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: MpSpace.s1,
      children: [
        ...controls(s),
        if (moving && mode != null) ...method(s, mode!),
        if (failed) MpBanner(text: s.moveError),
      ],
    );
  }
}
