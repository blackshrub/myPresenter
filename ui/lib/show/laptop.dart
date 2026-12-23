import 'dart:async';

import 'package:flutter/widgets.dart';

import '../api/client.dart' show CoreError;
import '../api/pb/api.pb.dart' show BoothAccess, Empty, LaptopState, LaptopStatus, Request;
import '../design/dialog.dart' show confirm;
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../state/show.dart';
import 'playlist_pane.dart' show Watch;

/// The address the speaker types: the gateway page without its scheme and code.
String laptopPage(LaptopStatus status) {
  final uri = Uri.tryParse(status.url);
  return uri == null || uri.host.isEmpty ? status.url : '${uri.host}${uri.path}';
}

/// The speaker's laptop in a few words ([ShowController.laptopLink]), for a rundown row or a card.
String laptopShort(S s, (String, LaptopState) link) => link.$1.isEmpty ? s.laptopNoCodeShort : switch (link.$2) {
  LaptopState.LAPTOP_STATE_CONNECTED => s.laptopConnected,
  LaptopState.LAPTOP_STATE_CONNECTING => s.laptopConnecting,
  _ => s.laptopWaiting,
};

/// What the booth receives from the speaker's laptop: its state, then picture and sound once connected.
(String, String?) laptopState(S s, LaptopStatus? status) {
  final state = laptopShort(s, (status?.code ?? '', status?.state ?? LaptopState.LAPTOP_STATE_WAITING));
  if (status == null || status.code.isEmpty || status.state != LaptopState.LAPTOP_STATE_CONNECTED) return (state, null);
  return (state, [
    if (status.width > 0) '${status.width}×${status.height}',
    // A still screen sends no new pictures: 0 fps is not a fault.
    if (status.fps >= 1) s.laptopFps(status.fps.round()),
    status.sound ? s.laptopSound : s.laptopNoSound,
  ].join(' · '));
}

/// The mark at the bottom right of the laptop's picture: "Connecting…" while the page connects,
/// then "Laptop connected" for a moment once it is back. A state that was there when the card
/// appeared shows nothing. The card's own label carries the state for a screen reader.
class LaptopLinkMark extends StatefulWidget {
  const LaptopLinkMark({super.key, required this.state});
  final LaptopState state;

  /// How long "Laptop connected" stays before the mark leaves.
  static const hold = Duration(milliseconds: 1600);

  @override
  State<LaptopLinkMark> createState() => _LaptopLinkMarkState();
}

class _LaptopLinkMarkState extends State<LaptopLinkMark> {
  /// What the mark says; null while it is away.
  late LaptopState? _says = widget.state == LaptopState.LAPTOP_STATE_CONNECTING ? widget.state : null;
  Timer? _leave;

  @override
  void didUpdateWidget(LaptopLinkMark old) {
    super.didUpdateWidget(old);
    if (widget.state == old.state) return;
    _leave?.cancel();
    _says = switch (widget.state) {
      LaptopState.LAPTOP_STATE_CONNECTING => widget.state,
      LaptopState.LAPTOP_STATE_CONNECTED when _says != null => widget.state,
      _ => null,
    };
    if (_says == LaptopState.LAPTOP_STATE_CONNECTED) {
      _leave = Timer(LaptopLinkMark.hold, () => mounted ? setState(() => _says = null) : null);
    }
  }

  @override
  void dispose() {
    _leave?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final says = _says;
    final connected = says == LaptopState.LAPTOP_STATE_CONNECTED;
    // The new icon and words fade in where the old ones fade out; the words in flow set the width.
    Widget swap(Widget child) => AnimatedSwitcher(
      duration: t.dur(MpMotion.durMenu),
      switchInCurve: MpMotion.easeOut,
      switchOutCurve: MpMotion.easeIn,
      layoutBuilder: (current, previous) => Stack(clipBehavior: Clip.none, alignment: Alignment.centerLeft,
        children: [for (final old in previous) Positioned(left: 0, child: old), ?current]),
      child: child,
    );
    final row = Row(mainAxisSize: MainAxisSize.min, children: [
      swap(connected
          ? MpTick(key: const ValueKey('tick'), checked: true, enter: true, color: t.c.ok, size: 14)
          : MpActivity(key: const ValueKey('spin'), color: t.c.accent, size: 14)),
      const SizedBox(width: MpSpace.s1),
      swap(Text(connected ? s.laptopConnected : s.laptopConnecting, key: ValueKey(connected),
        maxLines: 1, style: t.caption.copyWith(color: t.c.text1))),
    ]);
    return ExcludeSemantics(child: AnimatedSwitcher(
      duration: t.dur(MpMotion.durDialog),
      switchInCurve: MpMotion.easeOut,
      switchOutCurve: MpMotion.easeIn,
      transitionBuilder: (child, motion) => FadeTransition(opacity: motion, child: ScaleTransition(
        alignment: Alignment.bottomRight, scale: Tween(begin: .96, end: 1.0).animate(motion), child: child)),
      child: says == null ? const SizedBox.shrink() : DecoratedBox(
        key: const ValueKey('mark'),
        decoration: BoxDecoration(color: t.c.bgBase, borderRadius: BorderRadius.circular(MpRadius.control)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1, vertical: MpSpace.s0),
          // The words change width in place; without motion the mark takes its new width at once.
          child: t.reducedMotion ? row : AnimatedSize(duration: t.dur(MpMotion.durMove), curve: MpMotion.easeMove,
            alignment: Alignment.centerRight, child: row),
        ),
      ),
    ));
  }
}

/// How a speaker connects a laptop, and what the booth receives (core::laptop). One block for
/// Live and the Edit inspector: the page, the code, the state, Stage and Disconnect.
class LaptopConnect extends StatelessWidget {
  const LaptopConnect({super.key, required this.show, this.onBoothAccess});
  final ShowController show;
  final VoidCallback? onBoothAccess;

  Future<void> _disconnect(BuildContext context, S s) async {
    final position = show.onAirItem;
    final card = position == null ? null : show.playlist?.items.elementAtOrNull(position);
    if (card != null && card.hasLaptop()) {
      final sure = await confirm(Overlay.of(context), title: s.laptopDisconnectTitle, body: s.laptopDisconnectLive,
          keep: s.editCancel, act: s.laptopDisconnect, destructive: true);
      if (!sure) return;
    }
    await show.disconnectLaptop();
  }

  @override
  Widget build(BuildContext context) => Watch([show.laptop, show.air, show.lib, show.core.link], (context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final status = show.laptop.value;
    final code = status?.code ?? '';
    final state = status?.state ?? LaptopState.LAPTOP_STATE_WAITING;
    final line = laptopState(s, status);
    final dot = switch (state) {
      LaptopState.LAPTOP_STATE_CONNECTED => t.c.ok,
      LaptopState.LAPTOP_STATE_CONNECTING => t.c.accent,
      _ => t.c.text3,
    };
    final controls = show.liveControlsAvailable && show.boothConnected;
    if (code.isEmpty) return _NoCode(show: show, onBoothAccess: onBoothAccess);
    final page = laptopPage(status!);
    final stageText = s.laptopStageText(page, code);
    final onStage = show.air.value.message == stageText;
    final stage = show.lib.value.screens.any((screen) => screen.stage);
    final connected = state == LaptopState.LAPTOP_STATE_CONNECTED;
    // Connected, the state and its controls lead. The page and the code stay for a reconnect.
    final address = connected ? [Text(stageText, style: t.caption)] : [
      Text(s.laptopOpen, style: t.label),
      Text(page, style: t.subtitle),
      const SizedBox(height: MpSpace.s2),
      Text(s.laptopCode, style: t.label),
      Semantics(label: '${s.laptopCode} ${code.split('').join(' ')}', excludeSemantics: true,
        child: Text(code, style: t.readout.copyWith(fontSize: 32, height: 40 / 32, letterSpacing: 6))),
    ];
    final now = [
      Semantics(liveRegion: true, child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: EdgeInsets.only(top: 6 * t.textScale),
          child: DecoratedBox(decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
            child: const SizedBox.square(dimension: 8)),
        ),
        const SizedBox(width: MpSpace.s1),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(line.$1, style: t.body),
          if (line.$2 case final details?) Text(details, style: t.caption),
        ])),
      ])),
      if (controls && (stage || onStage || state != LaptopState.LAPTOP_STATE_WAITING)) ...[
        const SizedBox(height: MpSpace.s2),
        Wrap(spacing: MpSpace.s1, runSpacing: MpSpace.s1, children: [
          if (stage || onStage)
            MpButton(label: onStage ? s.laptopStageOff : s.laptopStageOn, icon: MpIcons.chat, kind: ButtonKind.quiet,
              tooltip: onStage ? s.laptopStageOffTip : s.laptopStageOnTip, selected: onStage, wrapLabel: true, onPressed: () => show.stageMessage(onStage ? null : stageText)),
          if (state != LaptopState.LAPTOP_STATE_WAITING)
            MpButton(label: s.laptopDisconnect, icon: MpIcons.x, kind: ButtonKind.quiet, tooltip: s.laptopDisconnectBtnTip,
              wrapLabel: true, onPressed: () => _disconnect(context, s)),
        ]),
      ],
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ...connected ? now : address,
      const SizedBox(height: MpSpace.s2),
      ...connected ? address : now,
    ]);
  });
}

/// Why the booth has no code yet. The gateway gives the code over Booth access (core::laptop),
/// so its state names the one thing to fix.
class _NoCode extends StatefulWidget {
  const _NoCode({required this.show, this.onBoothAccess});
  final ShowController show;
  final VoidCallback? onBoothAccess;

  @override
  State<_NoCode> createState() => _NoCodeState();
}

class _NoCodeState extends State<_NoCode> {
  BoothAccess? _access;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _read();
    // As Booth access itself does: the operator may turn it on there and come back.
    _poll = Timer.periodic(const Duration(seconds: 5), (_) => _read());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _read() async {
    try {
      final r = await widget.show.core.request(Request(getBoothAccess: Empty()));
      if (mounted && r.hasBoothAccess() && r.boothAccess != _access) setState(() => _access = r.boothAccess);
    } on CoreError {
      // Unknown: the general reason stays.
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final access = _access;
    // Online: the code is on its way, nothing to fix.
    final online = access != null && access.enabled && access.connected;
    final reason = access == null ? s.laptopNoCode
        : !access.enabled ? s.laptopNoAccess
        : !access.connected ? s.laptopNoGateway
        : s.laptopGettingCode;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Semantics(liveRegion: true, child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (online)
          Padding(padding: EdgeInsets.only(top: 6 * t.textScale), child: DecoratedBox(
            decoration: BoxDecoration(color: t.c.accent, shape: BoxShape.circle), child: const SizedBox.square(dimension: 8)))
        else
          MpIcon(MpIcons.warn, color: t.c.warn),
        const SizedBox(width: MpSpace.s1),
        Expanded(child: Text(reason, style: t.body)),
      ])),
      if (widget.onBoothAccess != null && !online) ...[
        const SizedBox(height: MpSpace.s2),
        Align(alignment: Alignment.centerLeft,
          child: MpButton(label: s.boothAccess, icon: MpIcons.link, kind: ButtonKind.quiet, tooltip: s.boothAccessTip, onPressed: widget.onBoothAccess)),
      ],
    ]);
  }
}
