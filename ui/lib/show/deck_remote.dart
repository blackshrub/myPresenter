import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'package:qr/qr.dart';

import '../api/client.dart' show CoreError, Link;
import '../api/pb/api.pb.dart' show DeckPhone, Request;
import '../design/dialog.dart' show openReview;
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../state/show.dart';
import 'playlist_pane.dart' show MpActionMenu;

/// A keyboard clicker sends ordinary page keys. Reserve that pair independently
/// of the operator's shortcuts, including after the last page and while typing.
/// No global OS hook. The foreground app owns the keys only for this workspace.
class DeckRemote extends StatefulWidget {
  const DeckRemote({
    super.key, required this.show, required this.compact, required this.inLive, required this.testing,
  });

  final ShowController show;
  final bool compact;
  final bool Function() inLive;
  final ValueChanged<bool> testing;

  @override
  State<DeckRemote> createState() => _DeckRemoteState();
}

typedef _Probe = ({bool previous, bool next, bool other});
const _empty = (previous: false, next: false, other: false);

class _DeckRemoteState extends State<DeckRemote> {
  ShowController get show => widget.show;
  bool get _connected => show.liveControlsAvailable &&
      (show.core.link.value == Link.ok || show.core.link.value == Link.slow);
  DeckPage? get _page => _connected ? show.deckPage.value : null;
  final _probe = ValueNotifier<_Probe>(_empty);
  bool _testing = false;
  bool _tabbed = false;
  String? _enabled;
  DeckPage? _sent;
  Timer? _confirm;
  Timer? _bounce;
  bool? _lastDirection;
  StatusNote? _hint;

  void _clearHint() {
    if (_hint != null && identical(show.note.value, _hint)) show.note.value = null;
    _hint = null;
  }

  @override
  void initState() {
    super.initState();
    show.deckPage.addListener(_onPage);
    show.core.link.addListener(_changed);
    FocusManager.instance.addEarlyKeyEventHandler(_key);
  }

  @override
  void dispose() {
    FocusManager.instance.removeEarlyKeyEventHandler(_key);
    show.core.link.removeListener(_changed);
    show.deckPage.removeListener(_onPage);
    _reset();
    _probe.dispose();
    super.dispose();
  }

  void _reset() {
    _enabled = null;
    _sent = null;
    _confirm?.cancel();
    _bounce?.cancel();
    _lastDirection = null;
  }

  void _onPage() {
    _clearHint();
    _changed();
  }

  void _changed() {
    final page = _page;
    if (!_connected) _clearHint();
    if (page == null || _enabled != page.token) _reset();
    if (_sent?.token != page?.token || _sent?.index != page?.index ||
        _sent?.expected?.fromPosition != page?.expected?.fromPosition) {
      _sent = null;
      _confirm?.cancel();
    }
    setState(() {});
  }

  // A stale response cannot disable a new session. Never queue or replay a
  // press when the booth is busy, or when a new card is already on its way.
  void _step(DeckPage page, bool previous) {
    if (_sent != null || show.pending.value != null ||
        _lastDirection == previous && _bounce?.isActive == true) {
      return;
    }
    if ((previous ? page.previous : page.next) == null) {
      final s = S.of(context);
      _notice(previous ? s.deckRemoteFirst : s.deckRemoteLast);
      return;
    }
    _lastDirection = previous;
    _bounce?.cancel();
    _bounce = Timer(const Duration(milliseconds: 180), () => _lastDirection = null);
    _sent = page;
    void stop() {
      if (!mounted || _sent != page || _enabled != page.token) return;
      setState(_reset);
      _notice(S.of(context).deckRemoteUnconfirmed);
    }
    // An ACK is not evidence of a new image. Wait for a confirmed page.
    _confirm = Timer(const Duration(milliseconds: 1200), stop);
    final attempt = _confirm;
    unawaited(show.stepDeck(page, previous: previous).then((ok) {
      if (!ok && identical(_confirm, attempt)) stop();
    }));
  }

  void _notice(String message) {
    // Preserve Undo, including for an edit still being made in another pane.
    final note = show.note.value;
    if (note == null || note.note == Note.slideRemote) {
      final hint = StatusNote(Note.slideRemote, arg: message);
      _hint = hint;
      show.say(hint);
    }
  }

  KeyEventResult _key(KeyEvent event) {
    final key = event.logicalKey;
    final previous = key == LogicalKeyboardKey.pageUp;
    final pageKey = previous || key == LogicalKeyboardKey.pageDown;
    final keys = HardwareKeyboard.instance;
    if (keys.isControlPressed || keys.isMetaPressed || keys.isAltPressed) return KeyEventResult.ignored;
    final down = event is KeyDownEvent && !event.synthesized;
    if (_testing) {
      if (down && key == LogicalKeyboardKey.tab) _tabbed = true;
      // Some clickers send a slideshow shortcut, a blank-screen key or
      // Enter. None can reload the tab, start an action or enable itself.
      final other = key == LogicalKeyboardKey.f5 || key == LogicalKeyboardKey.space ||
          key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.arrowRight ||
          key == LogicalKeyboardKey.arrowUp || key == LogicalKeyboardKey.arrowDown ||
          key == LogicalKeyboardKey.keyB || key == LogicalKeyboardKey.keyW ||
          key == LogicalKeyboardKey.period || key == LogicalKeyboardKey.comma ||
          !_tabbed && (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.numpadEnter);
      if (pageKey || other) {
        if (down) {
          final was = _probe.value;
          final unsupported = other || keys.isShiftPressed;
          final up = !unsupported && (was.previous || previous);
          final next = !unsupported && (was.next || key == LogicalKeyboardKey.pageDown);
          _probe.value = (
            previous: up, next: next,
            other: unsupported || was.other && !(up && next),
          );
        }
        return KeyEventResult.handled;
      }
    }
    if (keys.isShiftPressed) return KeyEventResult.ignored;
    if (!pageKey) return KeyEventResult.ignored;
    final page = _page;
    if (page != null && page.token == _enabled) {
      if (down) _step(page, previous);
      return KeyEventResult.handled;
    }
    // Unarmed page keys can still scroll a list, editor or search results.
    // They can never become a generic Live next/previous command.
    if (!widget.inLive()) return KeyEventResult.ignored;
    if (down && _connected) {
      final s = S.of(context);
      final air = show.air.value;
      final single = air.slide != null && air.slides == 1 && show.isPresentationDeck(air.presentationId);
      _notice(show.core.protocolMinor < 35 ? s.deckRemoteUpdate :
          single && show.core.protocolMinor < 53 ? s.deckRemoteSingle : page == null ? s.deckRemoteIdle :
          single ? s.edSlideN(1, 1) : s.deckRemoteOff);
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    if (page == null) return const SizedBox.shrink();
    final s = S.of(context);
    final active = _enabled == page.token;
    final phone = show.core.protocolMinor >= 52;
    final count = '${page.page} / ${page.pages}';
    final showPosition = show.core.protocolMinor >= 53 || page.presentation.startsWith('canva-');
    final title = show.lib.value.presentations[page.presentation]?.name ?? '';
    final hint = [active && !phone ? s.deckStop : s.deckRemote, if (page.phoneConnected) s.phoneActive,
      if (title.isNotEmpty) title, s.edSlideN(page.page, page.pages)].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(left: MpSpace.s1),
      child: MpActionMenu(
        key: ValueKey(page.token),
        label: s.deckRemote, icon: MpIcons.clicker, large: true, alignRight: true,
        onVisibilityChanged: (open) {
          _testing = open && !active && (page.previous != null || page.next != null);
          _tabbed = false;
          if (open) {
            _clearHint();
            _probe.value = _empty;
          }
          widget.testing(open);
        },
        trigger: (focus, toggle) => MpButton(
          focusNode: focus, large: true, selected: active || page.phoneConnected,
          icon: active && !phone ? MpIcons.pause : page.phoneConnected ? MpIcons.phone : MpIcons.clicker,
          label: page.phoneConnected ? (widget.compact ? count : '${s.phoneActive} · $count')
              : showPosition && !active ? count : active ? (widget.compact ? count : '${s.deckRemoteActive} · $count')
              : widget.compact ? null : s.deckRemote,
          semanticLabel: hint, tooltip: hint,
          onPressed: active && !phone ? () {
            _clearHint();
            setState(_reset);
          } : toggle,
        ),
        items: (close) {
          if (page.previous == null && page.next == null) {
            return [_PhonePair(show: show, token: page.token)];
          }
          final clicker = active
            ? Padding(padding: const EdgeInsets.all(MpSpace.s2),
              child: MpButton(label: s.deckStop, icon: MpIcons.pause, large: true, expand: true, tooltip: s.deckStopTip,
                onPressed: () { close(); if (mounted) setState(_reset); }))
            : ValueListenableBuilder<_Probe>(
            valueListenable: _probe,
            builder: (context, test, _) => _RemoteCheck(
              name: title, test: test,
              onEnable: () {
                close();
                if (mounted && _page?.token == page.token) setState(() => _enabled = page.token);
              },
            ),
          );
          return [phone ? _PhonePair(show: show, token: page.token, clicker: clicker) : clicker];
        },
      ),
    );
  }
}

class _RemoteCheck extends StatelessWidget {
  const _RemoteCheck({required this.name, required this.test, required this.onEnable});
  final String name;
  final _Probe test;
  final VoidCallback onEnable;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    Widget key(String name, String action, bool detected, MpIcons icon) => DecoratedBox(
      decoration: BoxDecoration(
        color: detected ? t.c.accentTint : t.c.bgPanel,
        borderRadius: BorderRadius.circular(MpRadius.control),
      ),
      child: Padding(padding: const EdgeInsets.symmetric(vertical: MpSpace.s1), child: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          MpIcon(detected ? MpIcons.check : icon, color: detected ? t.c.accent : t.c.text2),
          const SizedBox(width: MpSpace.s0),
          Text(name, style: t.bodyStrong),
        ]),
        const SizedBox(height: MpSpace.s0),
        Semantics(liveRegion: true, child: Text(detected ? s.deckReceived : action,
            textAlign: TextAlign.center, style: t.caption)),
      ])),
    );
    return Padding(
      padding: const EdgeInsets.all(MpSpace.s2),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(name.isEmpty ? s.deckRemote : name, style: t.subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
        const SizedBox(height: MpSpace.s1),
        Text(s.deckRemoteCheck, style: t.body),
        const SizedBox(height: MpSpace.s2),
        Row(children: [
          Expanded(child: key('Page Up', s.deckPrevious, test.previous, MpIcons.arrowUp)),
          const SizedBox(width: MpSpace.s1),
          Expanded(child: key('Page Down', s.deckNext, test.next, MpIcons.arrowDown)),
        ]),
        const SizedBox(height: MpSpace.s2),
        Semantics(liveRegion: true, child: Text(test.other ? s.deckUnsupported : s.deckScope,
          style: test.other ? t.caption.copyWith(color: t.c.warn) : t.caption)),
        const SizedBox(height: MpSpace.s2),
        MpButton(label: s.deckEnable, icon: MpIcons.clicker, kind: ButtonKind.primary, large: true, tooltip: s.deckEnableTip,
          expand: true, wrapLabel: true, onPressed: test.other ? null : onEnable),
      ]),
    );
  }
}

/// The URL exists only in this operator popup. Never put it in a presentation,
/// clipboard, saved preference, Stage or the congregation's output.
class _PhonePair extends StatefulWidget {
  const _PhonePair({required this.show, required this.token, this.clicker});
  final Widget? clicker;
  final ShowController show;
  final String token;

  @override
  State<_PhonePair> createState() => _PhonePairState();
}

class _PhonePairState extends State<_PhonePair> {
  bool _busy = false;
  bool _failed = false;
  String? _code;
  bool get _persistent => _code != null && !Uri.parse(_code!).hasFragment;
  bool _sawWaiting = false;
  bool _expired = false;

  @override
  void initState() {
    super.initState();
    widget.show.deckPage.addListener(_status);
  }

  void _status() {
    final page = widget.show.deckPage.value;
    if (page == null || page.token != widget.token) return;
    if (page.phoneWaiting) _sawWaiting = true;
    if (!_persistent && (page.phoneConnected || _sawWaiting && !page.phoneWaiting)) {
      _code = null;
      _expired = !page.phoneConnected;
      _sawWaiting = false;
    }
    setState(() {});
  }

  @override
  void dispose() {
    widget.show.deckPage.removeListener(_status);
    // Dismissing an unscanned code revokes it. A paired device keeps working.
    if (_code != null && !_busy && !_persistent) unawaited(_pair(stop: true));
    super.dispose();
  }

  Future<void> _pair({bool stop = false, bool local = false}) async {
    final show = widget.show;
    final token = widget.token;
    final core = show.core;
    final cancel = Request(deckPhone: DeckPhone(token: token, stop: true));
    if (!stop) {
      setState(() {
        _busy = true;
        _failed = _expired = false;
      });
    }
    try {
      final response = await core.request(stop ? cancel : Request(deckPhone: DeckPhone(token: token, localOnly: local)));
      if (!mounted || show.deckPage.value?.token != token) {
        if (!stop && Uri.tryParse(response.done.id)?.hasFragment == true) await core.request(cancel);
        return;
      }
      if (stop) {
        _sawWaiting = _expired = _failed = false;
        _code = null;
      } else if (response.done.id.isEmpty) {
        _failed = true;
      } else {
        _code = response.done.id;
      }
    } on CoreError {
      _failed = true;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final paired = widget.show.deckPage.value?.phoneConnected == true;
    final code = _code;
    final stop = paired || code != null;
    final persistent = widget.show.core.protocolMinor >= 53;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (code == null) ?widget.clicker,
      Container(
      padding: const EdgeInsets.all(MpSpace.s2),
      decoration: code != null || widget.clicker == null ? null : BoxDecoration(border: Border(top: BorderSide(color: t.c.stroke))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (paired) Semantics(liveRegion: true, child: Text(s.phoneActive, style: t.bodyStrong)),
        if (paired && persistent && code == null)
          MpButton(label: s.phoneShow, icon: MpIcons.link, kind: ButtonKind.quiet, large: true, tooltip: s.phoneShowTip,
            expand: true, wrapLabel: true, onPressed: _busy ? null : () => _pair()),
        if (code != null) _PhoneCode(link: code),
        if (!paired && code != null && Uri.parse(code).path.length == 5)
          MpButton(label: s.phoneLocalOnly, icon: MpIcons.phone, kind: ButtonKind.quiet, large: true, tooltip: s.phoneLocalOnlyTip,
            expand: true, wrapLabel: true, onPressed: _busy ? null : () => _pair(local: true)),
        if (_expired || _failed)
          Semantics(liveRegion: true, child: Text(_expired ? s.phoneExpired : s.phoneProblem,
            style: t.body.copyWith(color: t.c.warn))),
        if (stop || _failed || _expired) const SizedBox(height: MpSpace.s1),
        MpButton(label: paired ? s.phoneStop : _persistent ? s.phoneHide :
            stop ? s.editCancel : persistent ? s.phoneShow : s.phonePair,
          icon: stop ? MpIcons.x : MpIcons.phone, destructive: paired, large: true, expand: true, wrapLabel: true,
          tooltip: paired ? s.phoneStopTip : _persistent ? s.phoneHideTip :
            stop ? s.phoneCancelTip : persistent ? s.phoneShowTip : s.phonePairTip,
          busy: _busy, onPressed: _busy ? null : () {
            if (_persistent && !paired) {
              setState(() => _code = null);
            } else {
              _pair(stop: stop);
            }
          }),
      ]),
    ),
    ]);
  }
}

class _CodePainter extends CustomPainter {
  const _CodePainter(this.image);
  final QrImage image;

  @override
  void paint(Canvas canvas, Size size) {
    final n = image.moduleCount;
    final unit = size.shortestSide / (n + 8);
    final paint = Paint()..isAntiAlias = false..color = const Color(0xffffffff);
    canvas.drawRect(Offset.zero & size, paint);
    paint.color = const Color(0xff000000);
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        if (image.isDark(y, x)) {
          canvas.drawRect(Rect.fromLTWH((x + 4) * unit, (y + 4) * unit, unit, unit), paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_CodePainter oldDelegate) => oldDelegate.image != image;
}

/// The same link works from the import result, the rundown and Live.
class SpeakerRemote extends StatefulWidget {
  const SpeakerRemote({super.key, required this.show, required this.id, this.inline = false});
  final bool inline;
  final ShowController show;
  final String id;

  @override
  State<SpeakerRemote> createState() => SpeakerRemoteState();
}

class SpeakerRemoteState extends State<SpeakerRemote> {
  final _launcher = FocusNode(debugLabel: 'Speaker remote');
  String? _link;
  bool _failed = false;
  bool _busy = false;

  @override
  void dispose() {
    _launcher.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(SpeakerRemote oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.id != oldWidget.id) {
      _link = null;
      _busy = _failed = false;
    }
  }

  void open() {
    if (_busy) return;
    if (_link == null) {
      unawaited(_load());
    } else {
      _showCode();
    }
  }

  Future<void> _load() async {
    final id = widget.id;
    setState(() { _busy = true; _failed = false; });
    // A just-imported deck can still be registering on the booth gateway.
    for (var i = 0; i < 7 && mounted && widget.id == id; i++) {
      try {
        final response = await widget.show.core.request(Request(deckPhone: DeckPhone(presentationId: id)));
        if (response.done.id.isNotEmpty) {
          if (mounted && widget.id == id) {
            setState(() {
              _link = response.done.id;
              _busy = false;
            });
            _showCode();
          }
          return;
        }
      } on CoreError {
        if (widget.show.core.link.value != Link.ok) break;
      }
      if (i < 6) await Future<void>.delayed(const Duration(seconds: 1));
    }
    if (mounted && widget.id == id) setState(() { _failed = true; _busy = false; });
  }

  void _showCode() {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final title = widget.show.lib.value.presentations[widget.id]?.name ?? '';
    final link = _link!;
    openReview(context, s.canvaAddress, (close) => MpArrive(panel: true, child: SingleChildScrollView(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Semantics(header: true, child: Text(s.canvaAddress, style: t.title)),
            if (title.isNotEmpty) ...[
              const SizedBox(height: MpSpace.s0),
              Text(title, style: t.body, maxLines: 2, overflow: TextOverflow.ellipsis),
            ],
          ])),
          const SizedBox(width: MpSpace.s2),
          MpButton(icon: MpIcons.x, tooltip: s.phoneHideDialogTip, kind: ButtonKind.ghost, large: true, autofocus: true, onPressed: close),
        ]),
        _PhoneCode(link: link, dialog: true),
      ]),
    )), width: 432 * t.textScale.clamp(1.0, 1.4), onClose: () {
      // The async lookup temporarily disabled the launcher. The previous
      // focus may belong to a different card when the link arrives.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _launcher.canRequestFocus) _launcher.requestFocus();
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Column(mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: widget.inline ? CrossAxisAlignment.start : CrossAxisAlignment.stretch, children: [
      MpButton(label: _failed ? s.phoneTry : s.canvaAddress, icon: MpIcons.phone, focusNode: _launcher,
        tooltip: _failed ? s.phonePending : s.phoneShow,
        expand: !widget.inline, large: !widget.inline, wrapLabel: true, busy: _busy,
        kind: widget.inline ? ButtonKind.quiet : ButtonKind.standard,
        onPressed: _busy ? null : open),
      if (_failed) ...[
        const SizedBox(height: MpSpace.s1),
        Semantics(liveRegion: true, child: Text(s.phonePending, style: MpTheme.of(context).caption)),
      ],
    ]);
  }
}

class _PhoneCode extends StatefulWidget {
  const _PhoneCode({required this.link, this.dialog = false});
  final bool dialog;
  final String link;

  @override
  State<_PhoneCode> createState() => _PhoneCodeState();
}

class _PhoneCodeState extends State<_PhoneCode> {
  bool? _copied;
  late QrImage _image;

  @override
  void initState() {
    super.initState();
    _image = _encode();
  }

  QrImage _encode() => QrImage(QrCode(payload: QrPayload.fromString(widget.link), errorCorrectLevel: QrErrorCorrectLevel.medium));

  @override
  void didUpdateWidget(_PhoneCode oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.link != oldWidget.link) {
      _image = _encode();
      _copied = null;
    }
  }

  Future<void> _copy() async {
    final link = widget.link;
    try {
      await Clipboard.setData(ClipboardData(text: link));
      if (mounted && widget.link == link) setState(() => _copied = true);
    } on PlatformException {
      if (mounted && widget.link == link) setState(() => _copied = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final url = Uri.parse(widget.link);
    final short = url.path.length == 5 && RegExp(r'^/[a-z][0-9]{3}$').hasMatch(url.path);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (!short) ...[
        Semantics(liveRegion: true, child: Text(s.phoneScan, style: t.body)),
        const SizedBox(height: MpSpace.s1),
      ],
      SizedBox(height: widget.dialog ? MpSpace.s4 : MpSpace.s2),
      Center(child: Semantics(image: true, label: s.phoneQr, child: ClipRRect(
        borderRadius: BorderRadius.circular(MpRadius.card),
        child: CustomPaint(size: Size.square(widget.dialog ? 222 : 185), painter: _CodePainter(_image))))),
      if (short) ...[
        const SizedBox(height: MpSpace.s3),
        Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center,
          spacing: MpSpace.s2, runSpacing: MpSpace.s1, children: [
          Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(url.authority, style: t.bodyStrong),
            Text(url.path, style: t.title.copyWith(color: t.c.accent)),
          ]),
          Semantics(liveRegion: true, child: MpButton(
            label: _copied == true ? s.phoneCopied : s.phoneCopy,
            icon: _copied == true ? MpIcons.check : MpIcons.link,
            kind: ButtonKind.ghost, wrapLabel: true, tooltip: _copied == true ? s.phoneCopiedTip : s.phoneCopyTip, onPressed: _copy)),
        ]),
        const SizedBox(height: MpSpace.s2),
        if (_copied == false) Semantics(liveRegion: true, child: Text(s.phoneCopyFailed, style: t.caption, textAlign: TextAlign.center)),
        Text(url.hasFragment ? s.phoneShort : s.phoneStable, style: t.caption, textAlign: TextAlign.center),
        if (!widget.dialog) const SizedBox(height: MpSpace.s2),
      ],
    ]);
  }
}
