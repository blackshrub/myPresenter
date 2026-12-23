import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../api/client.dart';
import '../design/icons.dart';
import '../design/dialog.dart';
import '../design/layout.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../editors/look_editor.dart' show presetLabel;
import '../health/gauge.dart';
import '../health/health.dart';
import '../l10n/strings.dart';
import '../platform/window_frame.dart' show macDesktop, toolbarMaterial;
import '../settings/setup.dart' show SetupController, serviceOn;
import '../state/show.dart';
import 'playlist_pane.dart';
import 'keys.dart';
import 'web_access.dart' show BrowserLanguagePicker;

/// Live or Edit: the two main tabs (owner, layout v2). F12 switches.
enum Mode { live, edit }

/// A cell of the grid's fixed rows: a rail's width (or the flexible centre) with the region edge on
/// its inner side, so every row's edges line up with the rails below.
class GridCell extends StatelessWidget {
  const GridCell({super.key, this.width, this.left = false, this.right = false, this.padding = true, required this.child});
  final double? width;
  final bool left, right, padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final side = BorderSide(color: t.c.strokeRegion);
    final box = Container(
      width: width,
      padding: padding ? const EdgeInsets.symmetric(horizontal: MpSpace.s3) : null,
      decoration: BoxDecoration(border: Border(left: left ? side : BorderSide.none, right: right ? side : BorderSide.none)),
      child: child,
    );
    return width == null ? Expanded(child: box) : box;
  }
}

/// One fixed row of the grid: title bar (48), service map (40) or footer (56), on bg-base with the
/// region edge under it (or over it, for the footer).
class GridRow extends StatelessWidget {
  const GridRow({super.key, required this.height, required this.children, this.top = false, this.lines = 1});
  final double height;
  final bool top;

  /// Lines of text its cells stack (the footer's two: a label and a value); each grows with the
  /// Windows text size.
  final int lines;
  final List<Widget> children;

  static double heightOf(MpTheme t, double height, int lines) => height + (lines == 1 ? 20 : 36) * (t.textScale - 1) + 1;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final side = BorderSide(color: t.c.strokeRegion);
    return Container(
      height: heightOf(t, height, lines),
      decoration: BoxDecoration(color: t.c.bgBase, border: top ? Border(top: side) : Border(bottom: side)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }
}

/// A mode selector in the same place throughout the operator workspace.
class ModeTabs extends StatelessWidget {
  const ModeTabs({super.key, required this.mode, required this.onMode, this.canEdit = true, this.modeTab = false, this.animate = true, this.liveSeconds});
  final int? liveSeconds;
  final Mode mode;
  final ValueChanged<Mode> onMode;
  final bool canEdit, modeTab, animate;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final radius = macDesktop ? 40.0 : MpRadius.seg + 2;
    final shortcut = [if (modeTab) keyName(Keys.modeTab), keyName(Keys.mode)].join(' · ');
    Widget tab(Mode target, MpIcons icon, String label, String tip, {bool enabled = true}) {
      final selected = mode == target;
      final seconds = target == Mode.live ? liveSeconds : null;
      final elapsed = seconds == null ? null : seconds < 3600
          ? serviceDuration(seconds).padLeft(5, '0')
          : '${seconds ~/ 3600}:${serviceDuration(seconds % 3600).padLeft(5, '0')}';
      return Expanded(
        child: MpTooltip(
          message: enabled ? '$tip ($shortcut)' : s.webControlRequestHint,
          child: Pressable(
            onPressed: enabled ? () => onMode(target) : null,
            selected: selected,
            semanticLabel: elapsed == null ? label : '$label, ${s.liveDuration} $elapsed',
            builder: (context, st) {
              final ink = !enabled ? t.c.text4 : selected || st.hovered ? t.c.text1 : t.c.text3;
              final fill = st.pressed ? t.c.bgControlPress
                  : st.hovered && !selected ? t.c.bgRaised : const Color(0x00000000);
              return FocusRing(
                show: st.focused,
                radius: radius,
                child: AnimatedContainer(
                  duration: st.pressed ? Duration.zero : t.dur(MpMotion.durPress),
                  curve: MpMotion.easeOut,
                  decoration: BoxDecoration(
                    color: fill,
                    borderRadius: BorderRadius.circular(radius - 2),
                  ),
                  child: elapsed != null ? _LiveTab(label: label, elapsed: elapsed) : LayoutBuilder(builder: (_, box) => Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (t.textScale < 2 && box.maxWidth >= 74 * t.textScale) ...[
                        MpIcon(icon, color: ink, size: 18),
                        const SizedBox(width: MpSpace.s1),
                      ],
                      Flexible(child: ExcludeSemantics(child: Text(
                        label,
                        style: t.bodyStrong.copyWith(color: ink),
                        maxLines: 1,
                      ))),
                    ],
                  )),
                ),
              );
            },
          ),
        ),
      );
    }

    return Semantics(
      container: true,
      label: s.modeTabs,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1, vertical: 4),
        child: toolbarMaterial(context,
          fallback: BoxDecoration(color: t.c.bgBase, borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: t.highContrast ? t.c.selectStroke : t.c.strokeRegion)),
          child: Padding(padding: const EdgeInsets.all(MpSpace.sMinus1), child: MpSelectionTrack(
            count: 2, index: mode.index, gap: 0,
            duration: animate ? MpMotion.durMove : Duration.zero, curve: MpMotion.easeOut,
            decoration: BoxDecoration(
              color: macDesktop && !t.highContrast ? const Color(0x38ffffff) : t.c.select,
              border: t.highContrast ? Border.all(color: t.c.selectStroke) : null,
              borderRadius: BorderRadius.circular(radius - 2),
            ),
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              tab(Mode.live, MpIcons.broadcast, s.modeLive, s.modeLiveTip),
              tab(Mode.edit, MpIcons.pencil, s.modeEdit, s.modeEditTip, enabled: canEdit),
            ]),
          )),
        ),
      ),
    );
  }
}

/// A steady signal beside the elapsed time. The operator needs no continuous animation here.
class _LiveTab extends StatelessWidget {
  const _LiveTab({required this.label, required this.elapsed});
  final String label, elapsed;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final red = Color.lerp(t.c.err, t.c.text1, .25)!;
    return ExcludeSemantics(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 5),
      child: FittedBox(fit: BoxFit.scaleDown, child: Row(mainAxisSize: MainAxisSize.min, children: [
        DecoratedBox(decoration: BoxDecoration(color: red, shape: BoxShape.circle),
          child: const SizedBox.square(dimension: 7)),
        const SizedBox(width: 6),
        Text(label, style: t.bodyStrong.copyWith(color: red)),
        const SizedBox(width: 6),
        Text(elapsed, style: t.bodyStrong.copyWith(color: t.c.text1,
          fontFeatures: const [FontFeature.tabularFigures()])),
      ])),
    ));
  }
}

/// The search field in the title bar: opens the Ctrl+K palette (songs, readings, the rundown, actions).
class SearchField extends StatelessWidget {
  const SearchField({super.key, required this.onPressed});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    return MpTooltip(
      message: '${s.searchTip} (${keyName(Keys.search)})',
      child: Pressable(
        onPressed: onPressed,
        semanticLabel: s.search,
        cursor: SystemMouseCursors.text,
        builder: (context, st) => FocusRing(
          show: st.focused,
          radius: macDesktop ? 40 : MpRadius.control,
          child: AnimatedContainer(
            duration: st.pressed ? Duration.zero : t.dur(MpMotion.durPress),
            curve: MpMotion.easeOut,
            height: t.height(MpHeight.control),
            padding: EdgeInsets.symmetric(horizontal: macDesktop ? MpSpace.s3 : MpSpace.s1),
            decoration: BoxDecoration(
              color: st.pressed ? t.c.bgControlPress : st.hovered ? t.c.bgControl : t.c.bgRaised,
              border: Border.all(color: st.hovered || st.focused || t.highContrast ? t.c.strokeStrong : const Color(0x00000000)),
              borderRadius: BorderRadius.circular(macDesktop ? 40 : MpRadius.control),
            ),
            child: Row(
              children: [
                MpIcon(MpIcons.search, color: t.c.text3),
                const SizedBox(width: MpSpace.s1),
                Expanded(child: ExcludeSemantics(child: LayoutBuilder(builder: (_, box) {
                  final room = box.maxWidth / t.textScale;
                  return Row(children: [
                    Expanded(child: Text(room >= 270 ? s.searchHint : s.search,
                      style: t.body.copyWith(color: t.c.text3), maxLines: 1, overflow: TextOverflow.ellipsis)),
                    if (room >= 310 || room >= 164 && room < 270) KeyCap(keyName(Keys.search)),
                  ]);
                }))),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The dot stays until the package is no longer ready. Its entrance never
/// loops or changes the button's size while someone is operating Live.
class UpdateIcon extends StatelessWidget {
  const UpdateIcon({super.key});
  static const size = 24.0;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return SizedBox.square(dimension: size, child: Stack(alignment: Alignment.center, children: [
      MpIcon(MpIcons.download, size: 20, color: t.c.text1),
      Positioned(top: 0, right: 0, child: TweenAnimationBuilder<double>(
        duration: t.dur(MpMotion.durDialog), curve: MpMotion.easeOut,
        tween: Tween(begin: t.reducedMotion ? 1 : 0, end: 1),
        builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
        child: Container(width: 11, height: 11, decoration: BoxDecoration(
          color: t.c.accent, shape: BoxShape.circle,
          border: Border.all(color: t.c.bgBase, width: 1.5),
        )),
      )),
    ]));
  }
}

/// The title bar's right cell over the right rail: the PC's clock, system health, a pending update,
/// Help and Settings.
class TitleTools extends StatelessWidget {
  const TitleTools({super.key, required this.show, required this.health, required this.onHelp, required this.onSettings,
    this.readiness, this.onControlMenu, this.setup, this.onUpdates});
  final ShowController show;
  final HealthController health;
  final VoidCallback onHelp, onSettings;
  final SetupController? setup;
  final VoidCallback? onUpdates;
  final Widget? readiness;
  final ValueChanged<bool>? onControlMenu;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final lc = LayoutClass.current(context);
    final local = !kIsWeb && show.onUpdateAccepted != null ? setup?.info : null;
    return Watch([show.updateReady, show.core.link, ?local, show.updateChecking, show.updatePercent], (context) {
      final update = show.updateReady.value;
      final status = local?.value?.update;
      final ready = !kIsWeb && update.isNotEmpty;
      final checking = local != null && (show.updateChecking.value ?? status?.checking ?? false);
      final percent = checking ? show.updatePercent.value : null;
      final failed = status != null && status.version.isNotEmpty && status.error.isNotEmpty;
      final visible = ready || (onUpdates != null && (checking || failed));
      final label = ready ? s.restartToUpdate : checking ? updateStatus(s, percent) : s.updateCheckFailed;
      final hint = ready ? '${s.restartToUpdate} · ${s.updateReady(update)}' : '${s.setUpdates} · $label';
      final browser = kIsWeb && show.core is CoreClient;
      return Row(
        children: [
          if (browser)
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: t.textScale >= 1.65 ? 160 : 200),
              child: _BoothLink(show.core as CoreClient, onVisibilityChanged: onControlMenu),
            )
          else
            _Clock(compact: t.textScale >= 1.75, show: show),
          const SizedBox(width: MpSpace.s1),
          Expanded(child: LayoutBuilder(builder: (context, box) {
            // Fit the whole action beside the two Readiness indicators. A 50/50
            // split can truncate the label while leaving space next to Readiness.
            final available = (box.maxWidth - 48).clamp(MpHeight.controlLg, double.infinity);
            const buttonInsets = 2 * MpSpace.s2 + 2 + UpdateIcon.size + MpSpace.s1;
            final labeled = visible && lc.wideOrMore &&
                TextPainter.computeWidth(
                  text: TextSpan(text: label, style: t.body),
                  textDirection: Directionality.of(context), textScaler: MediaQuery.textScalerOf(context),
                ).ceilToDouble() + buttonInsets <= available;
            return Row(children: [
              Expanded(child: Align(
                alignment: Alignment.centerLeft,
                child: readiness ?? HealthGauge(health: health),
              )),
              if (visible) ConstrainedBox(
                constraints: BoxConstraints(maxWidth: available),
                child: MpButton(
                  key: ValueKey(ready),
                  label: labeled ? label : null,
                  leading: ready ? const UpdateIcon() : percent != null
                      ? (labeled ? MpIcon(MpIcons.download, size: 20, color: t.c.accent)
                          : Text('$percent%', style: t.label, maxLines: 1))
                      : checking
                      ? MpActivity(color: t.c.accent, size: 20)
                      : MpIcon(MpIcons.warn, size: 20, color: t.c.warn),
                  large: true,
                  kind: ButtonKind.ghost,
                  tooltip: hint,
                  semanticLabel: hint,
                  onPressed: ready ? () => restartToUpdate(context, show) : onUpdates,
                ),
              ),
            ]);
          })),
          if (browser) const SizedBox(width: MpSpace.s0),
          MpButton(
            label: lc.wideOrMore && !browser && !visible ? s.helpTitle : null,
            icon: MpIcons.help,
            kind: ButtonKind.ghost,
            tooltip: '${s.helpTitle} (${keyName(Keys.help)}) · ${s.helpEmergency} (${keyName(Keys.emergency)})',
            semanticLabel: s.helpTitle,
            onPressed: onHelp,
          ),
          if (!kIsWeb) MpButton(icon: MpIcons.gear, kind: ButtonKind.ghost, keys: keyName(Keys.settings),
            tooltip: s.settingsTip, semanticLabel: s.settings, onPressed: onSettings),
        ],
      );
    });
  }
}

class _BoothLink extends StatefulWidget {
  const _BoothLink(this.core, {this.onVisibilityChanged});
  final CoreClient core;
  final ValueChanged<bool>? onVisibilityChanged;

  @override
  State<_BoothLink> createState() => _BoothLinkState();
}

enum _BoothError { access, control }

class _BoothLinkState extends State<_BoothLink> {
  bool busy = false;
  _BoothError? error;

  Future<void> disconnect() async {
    final core = widget.core;
    setState(() { busy = true; error = null; });
    try {
      final result = await http.delete(Uri.base.resolve('/access/session')).timeout(const Duration(seconds: 8));
      if (result.statusCode == 204) {
        core.endBrowserAccess();
      } else {
        error = _BoothError.access;
      }
    } on Exception {
      error = _BoothError.access;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> handover() async {
    final s = S.of(context);
    final take = widget.core.readOnly;
    if (take) {
      final accepted = await confirm(Overlay.of(context), title: s.webTakeControl,
        body: s.webTakeControlHint, keep: s.editCancel, act: s.webTakeControl, destructive: true);
      if (!accepted) return;
    }
    if (!mounted) return;
    setState(() { busy = true; error = null; });
    try {
      final reply = await http.post(Uri.base.resolve('/access/control'),
        headers: {'Content-Type': 'application/json'}, body: take ? '{"take":true}' : '{"take":false}')
        .timeout(const Duration(seconds: 10));
      if (reply.statusCode != 200) error = _BoothError.control;
    } on Exception {
      error = _BoothError.access;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final core = widget.core;
    return ValueListenableBuilder<Link>(
      valueListenable: core.link,
      builder: (context, link, _) {
        final text = switch (link) {
          Link.ok => core.readOnly ? s.boothMonitor : s.webOperating,
          Link.slow => s.coreSlow,
          Link.connecting => s.webAccessConnecting,
          Link.lost => s.webBoothLost,
        };
        final last = core.lastContact;
        final connected = link == Link.ok;
        final readOnly = core.readOnly;
        final transferred = connected && core.webControlTaken;
        final detail = switch (link) {
          _ when error != null => error == _BoothError.control ? s.webControlUnavailable : s.webAccessUnavailable,
          Link.ok when transferred => s.webControlTaken,
          Link.ok => readOnly ? s.webMonitorHint : s.webOperatingHint,
          _ when last != null => s.webLastContact(DateFormat('HH:mm:ss', 'en_US').format(last)),
          _ => text,
        };
        final older = connected && core.protocolMinor < 69;
        final warning = link == Link.lost || link == Link.slow || error != null || transferred || older;
        final action = readOnly ? s.webTakeControl : s.webReleaseControl;
        final icon = warning ? MpIcons.warn : readOnly ? MpIcons.monitor : MpIcons.remote;
        final state = text == detail ? text : '$text. $detail';
        final label = older ? '$state. ${s.olderBoothHint}' : state;
        // Keep the menu name in sync with the disabled Edit button. A
        // transfer still has a warning icon, border, live label and detail.
        final brief = older && !transferred && error == null ? s.olderBooth :
            connected && !readOnly ? s.webControlBrief : text;
        return Semantics(
          liveRegion: true,
          child: MpActionMenu(
            label: label,
            icon: icon,
            alignRight: true,
            onVisibilityChanged: widget.onVisibilityChanged,
            trigger: (focus, toggle) => MpTooltip(
              message: label,
              child: Pressable(
                focusNode: focus,
                semanticLabel: label,
                onPressed: busy ? null : toggle,
                builder: (context, st) => FocusRing(
                  show: st.focused,
                  child: AnimatedContainer(
                    duration: t.dur(MpMotion.durPress),
                    curve: MpMotion.easeOut,
                    constraints: BoxConstraints(minHeight: t.height(MpHeight.controlLg)),
                    padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1),
                    decoration: BoxDecoration(
                      color: st.pressed || busy ? t.c.bgControlPress : st.hovered ? t.c.bgControlHover : t.c.bgPanel,
                      borderRadius: BorderRadius.circular(MpRadius.button),
                      border: Border.all(color: warning ? t.c.warn : st.hovered ? t.c.stroke : t.c.bgPanel),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      MpIcon(icon, size: 18, color: warning ? t.c.warn : t.c.text2),
                      const SizedBox(width: MpSpace.s1),
                      if (t.textScale < 1.65) ...[
                        Flexible(child: ExcludeSemantics(child: Text(
                          brief, style: t.label.copyWith(color: warning ? t.c.warn : st.hovered ? t.c.text1 : t.c.text2),
                          maxLines: 2, overflow: TextOverflow.ellipsis,
                        ))),
                        const SizedBox(width: MpSpace.s1),
                      ],
                      MpIcon(MpIcons.chevron, color: t.c.text3),
                    ]),
                  ),
                ),
              ),
            ),
            items: (close) => [
              Padding(
                padding: const EdgeInsets.all(MpSpace.s2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(text, style: t.bodyStrong),
                    if (text != detail) ...[
                      const SizedBox(height: MpSpace.s0),
                      Text(detail, style: t.body.copyWith(color: t.c.text2)),
                    ],
                    if (older) ...[
                      const SizedBox(height: MpSpace.s2),
                      Text(s.olderBoothHint, style: t.body.copyWith(color: t.c.warn)),
                    ],
                  ],
                ),
              ),
              if (connected)
                MpButton(
                  label: action, wrapLabel: true,
                  icon: readOnly ? MpIcons.remote : MpIcons.monitor,
                  tooltip: readOnly ? s.webTakeControlHint : s.webReleaseControlHint,
                  large: true,
                  expand: true,
                  kind: ButtonKind.quiet,
                  onPressed: busy ? null : () {
                    close();
                    handover();
                  },
                ),
              Padding(
                padding: const EdgeInsets.all(MpSpace.s1),
                child: BrowserLanguagePicker(onSelected: close),
              ),
              MpButton(
                label: s.webDisconnect, wrapLabel: true,
                tooltip: s.webDisconnectHint,
                icon: MpIcons.release,
                large: true,
                expand: true,
                kind: ButtonKind.ghost,
                onPressed: busy ? null : () {
                  close();
                  disconnect();
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

/// The footer's left cell: what the app just did (with Undo), a connection problem, or where the
/// keys go. One line; the full text is in the tooltip. Grey when all is well.
class FooterStatus extends StatelessWidget {
  const FooterStatus({super.key, required this.show, required this.typingIn, required this.mode,
    required this.closeHint, required this.sheetOpen, required this.helpOpen, this.editUndo});
  final ShowController show;
  final StatusNote? Function()? editUndo;
  final ValueListenable<String?> typingIn;
  final ValueListenable<Mode> mode;
  final bool closeHint, sheetOpen, helpOpen;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final c = show;
    return Watch([
      c.core.link, c.note, c.cue, c.skipped, c.air, c.pending, c.viewed, c.liveSegment, c.playlistId,
      c.lib, c.docsVersion, c.standby, typingIn, mode,
    ], (context) {
      final link = c.core.link.value;
      final inRundown = link == Link.ok && c.liveControlsAvailable && mode.value == Mode.edit &&
          typingIn.value == null && !closeHint && !sheetOpen && !helpOpen;
      final n = c.note.value ?? (inRundown ? editUndo?.call() : null);
      if (n == null && !c.liveControlsAvailable) return const SizedBox.shrink();
      // what the app just did comes first (its Undo is here), then a connection problem, then the keys
      final (MpIcons icon, Color color, String text, bool undo) = switch (link) {
        // Show again does the same. After Clear all, Undo also restores the music, message, timer and graphics.
        _ when n?.note == Note.slideCleared && c.nextRestores => (MpIcons.check, t.c.text2, s.noteSlide, false),
        _ when n?.note == Note.slideRemote => (MpIcons.clicker, t.c.text2, n!.arg, false),
        // The grid names the page to take. Keep just the receipt and Undo here.
        _ when n != null && c.showingTakeHint && mode.value == Mode.live && c.viewingLive &&
            c.air.value.slide != null && c.air.value.revisedSlide != null =>
          (MpIcons.check, t.c.text2, s.cardPresetSaved, n.undo),
        _ when n != null => (n.error ? MpIcons.err : MpIcons.check, n.error ? t.c.err : t.c.text2, noteText(s, n), n.undo),
        Link.slow => (MpIcons.warn, t.c.warn, s.coreSlow, false),
        Link.lost => (MpIcons.err, t.c.err, s.coreLost, false),
        Link.connecting => (MpIcons.dot, t.c.text3, s.coreConnecting, false),
        Link.ok when typingIn.value == '' => (MpIcons.keyboard, t.c.text2, s.keysTypeShort, false),
        Link.ok when typingIn.value != null => (MpIcons.keyboard, t.c.text2, s.keysType(typingIn.value!), false),
        Link.ok when closeHint => (MpIcons.keyboard, t.c.text2, 'Esc · ${s.close}', false),
        Link.ok when sheetOpen => (MpIcons.keyboard, t.c.text2, 'Esc · ${s.close}', false),
        Link.ok when helpOpen => (MpIcons.keyboard, t.c.text2, s.helpOutputKeys, false),
        Link.ok when mode.value != Mode.live && !kIsWeb =>
            (MpIcons.keyboard, t.c.text2, '${keyName(Keys.workspace.first)} · ${s.modeLive}', false),
        Link.ok when mode.value == Mode.live && c.afterBoundary != null => (MpIcons.lock, t.c.text2, s.deckEnd, false),
        Link.ok when mode.value != Mode.live || c.next == null => (MpIcons.keyboard, t.c.text2, '${keyName(Keys.search)} · ${s.search}', false),
        Link.ok when c.cachedDoc(c.next!.presentationId)?.presentation.liturgyScreenId.isNotEmpty == true =>
            (MpIcons.keyboard, t.c.text2, s.readingStep, false),
        Link.ok when c.nextRestores => (MpIcons.keyboard, t.c.text2, '${s.spaceKey} · ${s.cueRestoreStep}', false),
        Link.ok => (MpIcons.keyboard, t.c.text2, s.keysShow, false),
      };
      final short = n == null && link == Link.ok && typingIn.value != null && t.textScale >= 1.65;
      final action = switch (n?.note) {
        Note.planRemoved => '${s.editUndoRemove} · ${n!.arg}',
        Note.lookChanged || Note.lookAuto => s.editUndoDisplay,
        Note.timerReset => s.editUndoTimer,
        Note.slideCleared || Note.mediaCleared || Note.propsCleared || Note.audioStopped ||
        Note.messageHidden => s.editUndoClear,
        Note.allCleared => s.editUndoClearAll,
        _ => '${s.undo} · $text',
      };
      final passiveHint = n == null && link == Link.ok && typingIn.value == null && !closeHint && !sheetOpen && !helpOpen;
      return MpTooltip(
        message: text,
        excludeFromSemantics: !short,
        child: Semantics(
          liveRegion: true,
          child: Row(
            children: [
              if (n != null && !n.error)
                MpTick(key: ObjectKey(n), checked: true, color: color, enter: true)
              else
                MpIcon(icon, size: icon == MpIcons.dot ? 10 : 16, color: passiveHint ? t.c.text3 : color),
              const SizedBox(width: MpSpace.s1),
              Expanded(
                child: Text(
                  short ? s.keysTypeShort : text,
                  semanticsLabel: short ? text : null,
                  style: t.caption.copyWith(color: n != null || link != Link.ok ? t.c.text1 : passiveHint ? t.c.text3 : t.c.text2),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (undo && c.liveControlsAvailable) MpButton(
                label: s.undo, kind: ButtonKind.quiet, tooltip: '$action (${keyName(Keys.undo)})',
                semanticLabel: action, onPressed: () {
                  if (n == null || !c.liveControlsAvailable) return;
                  if (n == c.note.value) {
                    unawaited(c.undo());
                  } else if (inRundown && n == editUndo?.call() && c.note.value == null) {
                    unawaited(n.onUndo!());
                  }
                },
              ),
            ],
          ),
        ),
      );
    });
  }
}

/// The time the title bar shows; golden tests pin it.
DateTime Function() clockNow = DateTime.now;

/// Time-of-day samples for the title and Stage use the same booth reading.
DateTime clockReading(int? second) => second == null ? clockNow() : DateTime.utc(2000, 1, 1, 0, 0, second);

/// The PC's clock, rebuilt once a second on its own.
class _Clock extends StatefulWidget {
  const _Clock({required this.compact, required this.show});
  final ShowController show;
  final bool compact;
  @override
  State<_Clock> createState() => _ClockState();
}

class _ClockState extends State<_Clock> {
  late final Timer _timer;
  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (widget.show.boothSecond == null) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    // The church writes times as 09.41 in both languages (copy.md).
    return ValueListenableBuilder(valueListenable: widget.show.boothClock, builder: (_, _, _) {
      final now = clockReading(widget.show.boothSecond);
      final full = DateFormat('HH.mm.ss').format(now);
      final text = Text(widget.compact ? DateFormat('HH.mm').format(now) : full,
        style: t.body.copyWith(fontFeatures: const [FontFeature.tabularFigures()]));
      return widget.compact ? MpTooltip(message: full, child: Semantics(label: full, excludeSemantics: true, child: text)) : text;
    });
  }
}

String updateStatus(S s, int? percent) => switch (percent) {
  null => s.setChecking,
  100 => s.updateVerifying,
  _ => s.updateDownloading(percent),
};

/// "Restart to update": at once when nothing is on air; otherwise after one question that says what
/// the audience sees (docs/ui/copy.md, Dialogs).
Future<void> restartToUpdate(BuildContext context, ShowController c) =>
  c.restartToUpdate(() async {
    if (!context.mounted) return false;
    if (!serviceOn(c.air.value)) return true;
    final s = S.of(context);
    return confirm(
      Overlay.of(context),
      title: s.restartTitle,
      body: c.air.value.sessionLive ? s.restartLiveBody : s.restartBody,
      keep: s.keepRunning,
      act: s.restartNow, destructive: true,
    );
  });

String noteText(S s, StatusNote n) => switch (n.note) {
  Note.slideCleared => s.noteSlide,
  Note.mediaCleared => s.noteMedia,
  Note.propsCleared => s.noteProps,
  Note.audioStopped => s.noteAudio,
  Note.messageHidden => s.noteMessage,
  Note.allCleared => s.noteAll,
  Note.lookChanged => s.noteLook(presetLabel(s, n.arg)),
  Note.lookAuto => s.liveCardLayout,
  Note.timerReset => s.noteReset(n.arg),
  Note.nothingToUndo => s.nothingToUndo,
  Note.notSent => s.notSent,
  Note.updateChanged => s.updateChanged,
  Note.editUnconfirmed => s.editSaveUnconfirmed,
  Note.refused => s.refused(n.arg),
  Note.waiting => s.coreSlow,
  Note.scriptureAdded => s.scriptureAdded(n.arg),
  Note.corrected => s.noteCorrected(n.count, n.arg),
  Note.songSaved => s.editSongSaved(n.arg),
  Note.planAdded => s.planAdded(n.arg),
  Note.planRemoved => s.planRemoved(n.arg, keyName(Keys.undo)),
  Note.planLiveItem => s.planLiveItem,
  Note.planChanged => s.planChanged,
  Note.fileSyncReserved => s.fileSyncReserved,
  Note.graphicChanged => s.graphicChanged,
  Note.planRestoreGone => s.planRestoreGone,
  Note.planAlreadyRestored => s.planAlreadyRestored,
  Note.planRestored => s.planRestored(n.arg),
  Note.helpDone => s.helpRan(n.arg),
  Note.editor || Note.slideRemote => n.arg,
};
