import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter/widgets.dart';

import '../api/pb/api.pb.dart';
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../edit/media_playback.dart' show parseClipTime;
import '../editors/draw.dart' show Checker;
import '../editors/look_editor.dart' show mediaSlide, outputCue, presetLabel, slideBefore, songPreviewPlan;
import '../editors/output_picture.dart';
import '../l10n/strings.dart';
import '../settings/setup.dart';
import '../state/show.dart';
import 'air_pane.dart' show LevelMeter, liveOutputName, multiviewScreens;
import 'graphic.dart' show graphicScreens;
import 'keys.dart';
import 'live_media.dart';
import 'output_status.dart' show liveOutputs, screenLabel;
import 'playlist_pane.dart';
import 'stage_timer.dart';

/// The app's name for what a slide shows (never a preset's name: the church's full-picture preset is
/// called Khotbah).
String kindName(S s, ContentKind k) => switch (k) {
  ContentKind.CONTENT_KIND_FULL_PICTURE => s.kindFullPicture,
  ContentKind.CONTENT_KIND_LYRICS => s.kindLyrics,
  ContentKind.CONTENT_KIND_SCRIPTURE => s.kindScripture,
  ContentKind.CONTENT_KIND_PRESENTATION => s.kindPresentation,
  _ => '',
};

/// The display preset on air as the operator reads it: "Pengumuman → Pengumuman · auto" when it
/// follows what the slides show, else the preset's own name.
String lookLine(S s, Air a) {
  final look = a.look ?? '';
  final kind = kindName(s, a.kind);
  return a.lookAuto && kind.isNotEmpty ? '$kind → $look · ${s.autoTag}' : look;
}

/// Stage message presets in Indonesian, the stage team's language (docs/ui/copy.md, stage messages).
/// shortcut: fixed here until the core keeps editable presets in the library (with the church's saved
/// ProPresenter message); "Berikutnya: …" chips come from the rundown.
const stagePresets = ['5 menit lagi', 'Waktu habis, mohon diakhiri'];
const morePresets = [
  'Jangan lupa doa syafaat dan doa persembahan',
  '10 menit lagi',
  '1 menit lagi',
  'Mic belum menyala',
  'Lebih dekat ke mic',
  'Ganti mic',
  'Bicara lebih lambat',
  'Ulangi chorus',
  'Teruskan menyanyi',
  'Kami siap',
  'Tunggu aba-aba',
];

/// The service strip's parts, in order.
enum StripTool { display, message, timer, audio, prepareMedia }

String _mmss(int seconds) {
  final a = seconds.abs();
  return '${(a ~/ 60).toString().padLeft(2, '0')}:${(a % 60).toString().padLeft(2, '0')}';
}

/// These tools only open a panel. A command to the booth requires a separate
/// action inside that panel. Active audio and the stage clock keep direct access.
class LiveTools extends StatelessWidget {
  const LiveTools({super.key, required this.show, required this.setup, required this.onOpen, required this.onMenu, this.onGraphic});
  final SetupController setup;
  final VoidCallback? onGraphic;
  final ShowController show;
  final ValueChanged<StripTool> onOpen;
  final ValueChanged<bool> onMenu;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    return Watch([show.core.link, show.playlistId, show.lib, show.audio, setup.info], (_) {
      if (!show.liveControlsAvailable) return const SizedBox.shrink();
      final lib = show.lib.value;
      final tools = [
        if (show.core.protocolMinor >= 12 && lib.rundown(show.playlistId.value) != null)
          (StripTool.prepareMedia, MpIcons.film, s.livePrepareMedia, s.liveMediaToolTip),
        if (onGraphic != null && show.core.protocolMinor >= 49 && graphicScreens(show, setup).isNotEmpty)
          (null, MpIcons.layers, s.graphicTitle, s.propsToolTip),
        if (show.supportsStageTimer && lib.screens.any((screen) => screen.stage))
          (StripTool.timer, MpIcons.timer, s.liveStageTimer, s.liveStageTimerTip),
        if (show.audio.value.sounding || lib.audio.any((list) => list.items.isNotEmpty))
          (StripTool.audio, MpIcons.note, s.liveAudio, s.liveAudioTip),
      ];
      if (tools.isEmpty) return const SizedBox.shrink();
      final first = tools.first;
      void launch(StripTool? tool) => tool == null ? onGraphic?.call() : onOpen(tool);
      return Container(
        decoration: BoxDecoration(border: Border(top: BorderSide(color: t.c.strokeRegion))),
        padding: const EdgeInsets.all(MpSpace.s1),
        child: tools.length == 1
          ? MpButton(label: first.$3, tooltip: first.$4, icon: first.$2, kind: ButtonKind.quiet,
              large: true, wrapLabel: true, onPressed: () => launch(first.$1))
          : MpActionMenu(
              label: s.liveTools, icon: MpIcons.grid, large: true, matchTriggerWidth: true, onVisibilityChanged: onMenu,
              trigger: (focus, toggle) => MpButton(label: s.liveTools, tooltip: s.liveToolsTip, icon: MpIcons.grid, trailingIcon: MpIcons.chevron,
                kind: ButtonKind.quiet, expand: true, large: true, focusNode: focus, onPressed: toggle),
              items: (close) => [
                for (final (tool, icon, title, tip) in tools)
                  MpButton(label: title, tooltip: tip, icon: icon, expand: true, large: true, wrapLabel: true, autofocus: tool == first.$1,
                    kind: ButtonKind.ghost, onPressed: () {
                      close();
                      if (show.liveControlsAvailable) launch(tool);
                    }),
              ],
            ),
      );
    });
  }
}

// Private and plain layouts can be on air without a shared preset name.
// Use the booth tally here, even when a newer draft exists in the rundown.
String _unnamedLayout(S s, Air air) => air.look == null ? s.cardNoPreset : s.liveCardLayout;

/// Keep the next cue within reach. Show audio controls only during playback.
class ServiceStrip extends StatelessWidget {
  const ServiceStrip({super.key, required this.show, required this.open, required this.onOpen,
    required this.nextCue});
  final ShowController show;
  final ValueListenable<StripTool?> open;
  final ValueChanged<StripTool> onOpen;
  final Widget nextCue;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final c = show;
    return Watch([c.lib, c.air, c.audio, c.liveSegment, c.hiddenOutputs, open], (context) {
      final a = c.air.value;
      final av = c.audio.value;
      final stage = c.lib.value.screens.any((screen) => screen.stage);
      final look = presetLabel(s, a.look ?? '');
      final ids = c.hiddenOutputs.value;
      final hidden = ids.isNotEmpty;
      final names = hidden
          ? [for (final screen in c.lib.value.screens) if (ids.contains(screen.id)) liveOutputName(s, screen)]
          : const <String>[];
      final hiddenLabel = ids.length == 1 && names.isNotEmpty && names.first.isNotEmpty ? names.first : s.liveHiddenCount(ids.length);
      final keys = '${keyName(Keys.look.first)}–${keyName(Keys.look.last)}';
      final hasMessage = stage || a.message != null || open.value == StripTool.message;
      final noSound = av.sounding && (av.deviceMissing || av.unheard);
      final audioName = noSound ? s.deviceMissingShort
          : av.track != null ? c.trackName(av.track!) : av.laptop ? s.laptopCard : s.videoSoundShort;
      return Semantics(container: true, label: s.serviceStrip, child: LayoutBuilder(builder: (context, box) {
        final small = box.maxWidth < 610 * t.textScale;
        final tiny = box.maxWidth < 475 * t.textScale;
        final toolWidth = tiny ? 42.0 : small ? 70.0 : 116.0;
        final displayLabel = hidden ? hiddenLabel : look.isNotEmpty ? look
            : a.look == null && a.active ? s.cardNoPreset : s.autoTag;
        final inlineDisplay = !small && !av.sounding && box.maxWidth >= 780 * t.textScale;
        final displayWidth = tiny ? (80 < 61 * t.textScale ? toolWidth : 80.0) : !inlineDisplay ? (small ? 102.0 : 120.0)
            : math.min(210.0, math.max(160.0, _fit(context, t, '${s.display} · $displayLabel') + 18));
        return Padding(padding: const EdgeInsets.only(left: MpSpace.s0), child: Row(spacing: MpSpace.s0, children: [
          SizedBox(width: displayWidth, child: _Part(
            icon: hidden ? MpIcons.eyeOff : MpIcons.monitor, label: s.display,
            value: displayLabel,
            inline: inlineDisplay,
            shortValue: !hidden && a.look == 'Pengumuman' ? s.mediaItem : null,
            tooltip: hidden ? [s.liveHiddenCount(ids.length), ...names, s.liveScreensTip].join(' · ')
                : look.isEmpty ? '${_unnamedLayout(s, a)} ($keys)'
                : a.lookPicked ? s.displayTipPicked(look, keys) : s.displayTipAuto(look, keys),
            active: a.lookPicked, warn: hidden, open: open.value == StripTool.display,
            onPressed: () => onOpen(StripTool.display),
          )),
          if (hasMessage)
            SizedBox(width: toolWidth, child: _Part(
              icon: MpIcons.chat, label: s.messageShort, value: a.message,
              tooltip: a.message == null ? s.messageTipOff(keyName(Keys.message)) : s.messageTipOn(a.message!),
              active: a.message != null, warn: false, open: open.value == StripTool.message,
              onPressed: () => onOpen(StripTool.message),
            )),
          Row(mainAxisSize: MainAxisSize.min, children: [
            // Next comes first: it keeps its words and its key, and the name of the sound takes what is left.
            MpResize(alignment: Alignment.centerLeft, child: !av.sounding
                ? SizedBox(height: t.twoLines(48))
                : Padding(padding: const EdgeInsets.only(right: MpSpace.s0), child: SizedBox(
                    width: box.maxWidth < 740 * t.textScale ? 40
                        : (box.maxWidth - 705 * t.textScale).clamp(noSound ? 112 : 88, 200),
                    child: MpArrive(child: _Part(
                      icon: MpIcons.note, label: s.liveAudio, value: audioName,
                      tooltip: s.liveAudioNowTip(audioName),
                      active: true, warn: noSound,
                      open: open.value == StripTool.audio, level: c.meter,
                      onPressed: () => onOpen(StripTool.audio),
                    )),
                  ))),
            Container(height: t.height(28), width: 1, color: t.c.stroke, margin: const EdgeInsets.symmetric(horizontal: MpSpace.s0)),
          ]),
          Expanded(child: nextCue),
        ]));
      }));
    });
  }
}

/// The width a part needs to show [label] on one line: padding, border, icon and gap.
double _fit(BuildContext context, MpTheme t, String label) => 2 * MpSpace.s2 + 2 + 18 + MpSpace.s1 +
    TextPainter.computeWidth(text: TextSpan(text: label, style: t.body),
      textDirection: Directionality.of(context), textScaler: MediaQuery.textScalerOf(context)).ceilToDouble();

class _Part extends StatelessWidget {
  const _Part({
    required this.icon,
    required this.label,
    required this.value,
    this.shortValue,
    required this.active,
    required this.warn,
    required this.open,
    this.inline = false,
    required this.tooltip,
    required this.onPressed,
    this.level,
  });
  final MpIcons icon;
  final String label;
  final String? value, shortValue;
  final bool active, warn, open, inline;
  final String tooltip;
  final VoidCallback onPressed;

  /// The sound at the output, for a part whose [value] plays now: moving bars replace the icon and a long
  /// name runs, as on an audio player.
  final ValueListenable<(double, double)>? level;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return MpTooltip(
      message: tooltip,
      child: Pressable(
        onPressed: onPressed,
        selected: open,
        semanticLabel: warn && icon == MpIcons.monitor ? '$label · $tooltip' : [label, ?value].join(': '),
        builder: (context, st) => FocusRing(
          show: st.focused,
          child: LayoutBuilder(builder: (context, box) {
            final room = box.maxWidth / t.textScale;
            final playing = level != null && value != null && !warn;
            final compact = room < 114 || (warn || playing) && value != null && room < 160;
            // Move the monitor beside the heading when the preset needs the
            // full line. Keep Next and the other Live targets in place.
            final stackPreset = !compact && icon == MpIcons.monitor && value != null &&
                TextPainter.computeWidth(
                  text: TextSpan(text: value, style: active ? t.bodyStrong : t.body),
                  textDirection: Directionality.of(context), textScaler: MediaQuery.textScalerOf(context),
                ) > box.maxWidth - 2 * MpSpace.s2 - 2 - 18 - MpSpace.s1;
            final stacked = compact || stackPreset;
            final iconOnly = room < 61;
            final foreground = active || open ? t.c.text1 : t.c.text2;
            final glyph = playing ? _SoundBars(level!, color: foreground, size: stacked ? 16 : 18)
                : MpIcon(warn ? (icon == MpIcons.monitor ? MpIcons.eyeOff : MpIcons.warn) : icon, color: warn ? t.c.warn : foreground, size: stacked ? 16 : 18);
            // Preserve the full accessible name. Only the built-in media
            // preset has a short label, never abbreviate a custom preset.
            final short = stacked && shortValue != null;
            final valueStyle = (compact || short ? t.label : active || warn ? t.bodyStrong : t.body).copyWith(
              color: active || warn ? t.c.text1 : foreground, fontFeatures: const [FontFeature.tabularFigures()],
            );
            final valueLine = value == null ? null : playing ? _RunningText(value!, style: valueStyle)
                : Text(short && compact ? shortValue! : value!, style: valueStyle, maxLines: 1, overflow: TextOverflow.ellipsis);
            final heading = Text(label, style: (compact || valueLine != null ? t.caption : t.body).copyWith(color: foreground),
              maxLines: 1, overflow: TextOverflow.ellipsis);
            return AnimatedContainer(
              duration: st.pressed ? Duration.zero : t.dur(MpMotion.durPress),
              curve: MpMotion.easeOut,
              height: t.twoLines(48),
              padding: EdgeInsets.symmetric(horizontal: stacked ? MpSpace.s0 : MpSpace.s2),
              decoration: BoxDecoration(
                color: st.pressed ? t.c.bgControlPress : open ? t.c.select : (st.hovered ? t.c.bgControlHover : (active || warn ? t.c.bgControl : null)),
                border: Border.all(color: open ? t.c.selectStroke : active || warn ? t.c.stroke : const Color(0x00000000)),
                borderRadius: BorderRadius.circular(MpRadius.control),
              ),
              child: ExcludeSemantics(child: stacked
                  ? Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      if (iconOnly || valueLine == null) glyph
                      else Row(mainAxisSize: MainAxisSize.min, children: [
                        if (warn || stackPreset || playing) ...[glyph, const SizedBox(width: MpSpace.s0)],
                        Flexible(child: heading),
                      ]),
                      if (!iconOnly) valueLine ?? heading,
                    ])
                  : inline && room >= 140 && value != null && !playing
                  ? Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                      glyph,
                      const SizedBox(width: MpSpace.s1),
                      Text(label, style: t.body.copyWith(color: t.c.text2), maxLines: 1),
                      Text(' · ', style: t.body.copyWith(color: t.c.text4), maxLines: 1),
                      Flexible(child: Text(value!, style: (active || warn ? t.bodyStrong : t.body).copyWith(color: active || warn ? t.c.text1 : foreground),
                        maxLines: 1, overflow: TextOverflow.ellipsis)),
                    ])
                  : Row(mainAxisAlignment: level == null ? MainAxisAlignment.center : MainAxisAlignment.start, children: [
                      glyph,
                      const SizedBox(width: MpSpace.s1),
                      Flexible(child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [heading, ?valueLine],
                      )),
                    ])),
            );
          }),
        ),
      ),
    );
  }
}

/// The drawer over the strip: the one open tool, under a region header with a plain sentence and
/// Close (Esc). Nothing when no tool is open.
class ToolDrawer extends StatelessWidget {
  const ToolDrawer({
    super.key,
    required this.show,
    required this.setup,
    required this.tool,
    this.displayKey,
    required this.onClose,
    required this.messageFocus,
    required this.messageText,
    this.onMenu,
    this.onAudio,
  });
  final ValueChanged<bool>? onMenu;
  final VoidCallback? onAudio;
  final ShowController show;
  final SetupController setup;
  final ValueListenable<StripTool?> tool;
  final GlobalKey<LiveDisplayToolState>? displayKey;
  final VoidCallback onClose;
  final FocusNode messageFocus;
  final TextEditingController messageText;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([tool, show.core.link]),
      builder: (context, _) {
        final open = tool.value;
        if (open == null) return const SizedBox.shrink();
        final stage = multiviewScreens(show.lib.value).$3?.name ?? s.screenStage;
        final window = MediaQuery.sizeOf(context);
        final shortMessage = open == StripTool.message && window.height < t.height(640);
        final narrow = window.width < t.height(1080);
        final (title, meta, body) = switch (open) {
          StripTool.display => (s.display, s.displayMeta, LiveDisplayTool(key: displayKey, show: show, setup: setup, onMenu: onMenu, close: onClose)),
          StripTool.message => (s.messageShort, s.messageMeta, _MessageTool(show: show, focus: messageFocus, text: messageText)),
          StripTool.timer => show.supportsStageTimer
              ? (s.liveStageTimer, s.stageTimerHint, StageTimerTool(show: show, onClose: onClose))
              : (s.liveStageTimers, s.timerMeta, _TimerTool(show: show)),
          StripTool.audio => (s.audio, s.audioMeta, _AudioTool(show: show, onMenu: onMenu, onAudio: onAudio)),
          StripTool.prepareMedia => (s.livePrepareMedia, s.liveMediaMeta, LiveMediaPrep(show: show)),
        };
        final panel = Container(
          // On a short desktop the message suggestions wrap to a third row.
          constraints: open == StripTool.display ? null : BoxConstraints(
            maxHeight: window.height * (open == StripTool.message ? .45 : .38),
          ),
          decoration: BoxDecoration(
            color: t.c.bgRaised,
            border: Border.all(color: t.c.stroke),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(MpRadius.card)),
          ),
          child: open == StripTool.display ? body : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RegionHeader(
                title,
                meta: open == StripTool.message ? s.messageMetaOn(stage) : meta,
                trailing: [
                  if (open == StripTool.message && show.liveControlsAvailable)
                    MpActionMenu(
                      label: s.moreMessages, icon: MpIcons.chat, large: true, alignRight: true, onVisibilityChanged: onMenu,
                      trigger: (focus, toggle) => MpButton(
                        label: narrow ? s.moreMessagesShort : s.moreMessages,
                        tooltip: s.moreMessagesTip, trailingIcon: MpIcons.chevron, focusNode: focus,
                        kind: ButtonKind.ghost, large: true, onPressed: toggle,
                      ),
                      items: (close) => [
                        for (final (i, m) in morePresets.indexed)
                          MpButton(label: m, tooltip: s.stageChipTip(m), expand: true, large: true, wrapLabel: true,
                            kind: ButtonKind.ghost, autofocus: i == 0, selected: show.air.value.message == m,
                            onPressed: !show.liveControlsAvailable ? null : () {
                              close();
                              if (show.liveControlsAvailable) show.stageMessage(m);
                            }),
                      ],
                    ),
                  MpButton(icon: MpIcons.x, large: true, kind: ButtonKind.ghost, keys: 'Esc', tooltip: s.liveToolCloseTip, semanticLabel: s.close, onPressed: onClose),
                ],
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(MpSpace.s3, shortMessage ? 0 : MpSpace.s0, MpSpace.s3, shortMessage ? MpSpace.s1 : MpSpace.s3),
                  child: body,
                ),
              ),
            ],
          ),
        );
        // Start typing a Stage message immediately, without moving the caret.
        return ClipRect(child: MpArrive(
          key: ValueKey(open), origin: Alignment.bottomCenter,
          animate: open != StripTool.message, child: panel,
        ));
      },
    );
  }
}

/// Compare presets against the layers the booth is showing. In particular,
/// do not restart a hidden or paused timer from the saved segment duration.
(SegmentMedia?, bool) _previewLayers(SegmentState? state, ScreenInfo screen) {
  if (state == null || !state.hasMedia()) return (null, false);
  final media = state.media;
  final visible = SegmentMedia(
    logo: state.logoVisible && media.hasLogo() ? media.logo : null,
    backgroundPath: state.backgroundVisible ? media.backgroundPath : null,
  );
  var finished = false;
  // Stage can use both a countdown field and a copy of another screen.
  final positions = media.countdown.positions;
  if (state.countdownVisible && state.hasCountdown() && media.hasCountdown() &&
      (screen.stage || positions.isEmpty || positions.any((p) => p.screenId == screen.id))) {
    final seconds = state.countdown.remaining.ceil();
    finished = seconds <= 0;
    visible.countdown = media.countdown.deepCopy()
      ..clearTargetMinute()
      ..clearFollowServiceStart()
      ..seconds = seconds.clamp(1, 86400);
  }
  if (!visible.hasLogo() && visible.backgroundPath.isEmpty && !visible.hasCountdown()) return (null, false);
  return (visible, finished);
}

/// Live changes the current card. The saved design stays in Edit.
class LiveDisplayTool extends StatefulWidget {
  const LiveDisplayTool({super.key, required this.show, required this.setup, required this.close, this.onMenu});
  final VoidCallback close;
  final ValueChanged<bool>? onMenu;
  final ShowController show;
  final SetupController setup;

  @override
  State<LiveDisplayTool> createState() => LiveDisplayToolState();
}

class LiveDisplayToolState extends State<LiveDisplayTool> {
  String? _preview, _detail;
  // A visibility warning leads straight to the affected switches. Stay on
  // that page as confirmations arrive so a second press cannot hit a preset.
  late bool _outputs = widget.show.hiddenOutputs.value.isNotEmpty;
  bool _comparing = false;
  final _presetScroll = ScrollController();
  final _pictures = <String, FocusNode>{};
  final _compareButtons = <String, FocusNode>{};
  final _screens = FocusNode();

  /// Both Esc and the back button return to the same preview. The close
  /// button dismisses the entire tool, even from a larger picture.
  bool back() {
    if (!_outputs && _detail == null && !_comparing) return false;
    final trigger = _outputs ? _screens : _detail != null ? _pictures[_detail] : _compareButtons[_preview];
    setState(() {
      if (_detail == null) _comparing = false;
      _outputs = false;
      _detail = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && trigger?.context != null) trigger?.requestFocus();
    });
    return true;
  }

  @override
  void dispose() {
    _screens.dispose();
    for (final node in [..._pictures.values, ..._compareButtons.values]) {
      node.dispose();
    }
    _presetScroll.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    if (widget.setup.looks.value == null) widget.setup.loadLooks();
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final c = widget.show;
    return Watch([c.lib, c.air, c.docsVersion, c.liveSegment, c.hiddenOutputs, c.changingOutputs, c.core.link, widget.setup.info, widget.setup.looks], (context) {
      final lib = c.lib.value;
      final a = c.air.value;
      final list = widget.setup.looks.value;
      final infos = {for (final l in list?.looks ?? const <LookInfo>[]) if (!l.archived) l.name: l};
      final modern = c.core.protocolMinor >= 14;
      String label(String name) => modern ? presetLabel(s, name) : name;
      final names = widget.setup.livePresets;
      final controls = liveOutputs(lib, widget.setup.info.value);
      final stages = {for (final l in list?.stageLayouts ?? const <StageLayoutInfo>[]) l.name: l};
      final (program, broadcast, stage) = multiviewScreens(lib);
      final screens = [?program, ?broadcast, ?stage];
      final media = a.playingMedia;
      final order = media != null || a.slide == null ? null : c.orderOf(c.liveItem, a.presentationId);
      final presentation = order == null ? null : c.doc(a.presentationId)?.presentation;
      final sample = media != null ? mediaSlide(media) : order?.elementAtOrNull(a.slide!);
      // Compare presets on the confirmed occurrence, even if a different cue is selected.
      late final plan = order == null || sample == null ? null :
          songPreviewPlan(widget.setup, presentation?.library, order, sample.index);
      // Stage follows the next playable slide at the booth. A cue selected
      // locally only overrides the operator's next press of Space.
      final next = c.automaticNext;
      final following = next == null ? null : c.orderOf(next.item, next.presentationId).elementAtOrNull(next.index);
      final nextItem = next?.item;
      final upcoming = nextItem != null && (nextItem != c.liveItem || next?.presentationId != a.presentationId)
          ? outputCue(widget.setup, c.playlist?.items.elementAtOrNull(nextItem))
          : null;
      final keys = Keys.look;
      final automatic = !a.lookPicked && a.stagePicked.isEmpty;
      final hasControls = modern && controls.isNotEmpty;
      final outputMode = _outputs && hasControls;
      final hidden = c.hiddenOutputs.value.length;
      if (a.look case final active? when a.lookPicked && modern && legacyBroadcastPreset(active)) names.add(active);
      final active = names.contains(a.look) ? a.look : names.firstOrNull;
      final preview = names.contains(_preview) ? _preview : active;
      final look = infos[preview];
      final canPreview = c.core.protocolMinor >= 23 && sample != null && screens.isNotEmpty && look != null;

      final heightLimit = MediaQuery.sizeOf(context).height;
      RenderOutput picture(ScreenInfo screen, {bool large = false}) {
        final (layers, finished) = _previewLayers(c.liveSegment.value, screen);
        return RenderOutput(
          screenId: screen.id, slide: sample!.slide, next: upcoming?.slide ?? following?.slide, playback: media?.playback,
          nextPreset: upcoming == null ? null : DisplayPreset(look: upcoming.look), nextPlayback: upcoming?.playback,
          title: media?.name ?? presentation?.name, section: sample.group.name, plan: plan,
          previous: plan == null ? null : slideBefore(widget.setup, order!, sample.index)?.slide,
          nextSection: upcoming?.section ?? following?.group.name, backgroundPath: a.background,
          segment: layers, countdownFinished: finished,
          preset: DisplayPreset(name: look!.name, look: look, stage: stages[look.name] ?? stages[a.stage[screen.id]]),
          width: large ? 960 : 384,
        );
      }
      final detail = screens.where((screen) => screen.id == _detail).firstOrNull;
      final close = MpButton(icon: MpIcons.x, large: true, kind: ButtonKind.ghost,
        tooltip: outputMode || (detail != null || _comparing) && canPreview ? s.close : '${s.close} (Esc)', onPressed: widget.close);
      Widget previewHeader(String previous) => Row(children: [
        MpButton(label: previous, icon: MpIcons.arrowLeft, large: true, autofocus: true,
          kind: ButtonKind.quiet, tooltip: '$previous (Esc)', onPressed: back),
        const SizedBox(width: MpSpace.s2),
        Expanded(child: Text('${s.edPreview} · ${label(look!.name)}', style: t.bodyStrong,
          maxLines: 2, overflow: TextOverflow.ellipsis)),
        close,
      ]);
      if (detail != null && canPreview) {
        return ConstrainedBox(constraints: BoxConstraints(maxHeight: heightLimit * .64), child: Padding(
          padding: const EdgeInsets.fromLTRB(MpSpace.s3, MpSpace.s1, MpSpace.s3, MpSpace.s2),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            previewHeader(s.outputOverview),
            const SizedBox(height: MpSpace.s1),
            Expanded(child: LayoutBuilder(builder: (context, box) => _PresetPicture(
              show: c, screen: detail, request: picture(detail, large: true), onPressed: back,
              height: (box.maxHeight - t.height(30)).clamp(0, box.maxHeight), large: true,
            ))),
          ]),
        ));
      }

      Widget thumbnails(double height) => Row(children: [
        for (final screen in screens) ...[
          if (screen != screens.first) const SizedBox(width: MpSpace.s1),
          Expanded(child: _PresetPicture(
            key: ValueKey((preview, screen.id)), show: c, screen: screen, height: height,
            focusNode: _pictures.putIfAbsent(screen.id, FocusNode.new),
            request: picture(screen),
            onPressed: () => setState(() => _detail = screen.id),
          )),
        ],
      ]);

      // A compact list used to put the comparison below a second scroll area.
      // Keep the pictures and the explicit Live action in view together.
      if (_comparing && canPreview && look.name == _preview) {
        return Padding(padding: const EdgeInsets.fromLTRB(MpSpace.s3, MpSpace.s1, MpSpace.s3, MpSpace.s2),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            previewHeader(s.livePresets),
            const SizedBox(height: MpSpace.s2),
            thumbnails((heightLimit * .19).clamp(t.height(76), t.height(156))),
            const SizedBox(height: MpSpace.s2),
            MpButton(label: s.presetTip(label(look.name)), tooltip: s.presetApplyTip(label(look.name)), large: true, wrapLabel: true, icon: MpIcons.monitor,
              onPressed: !c.liveControlsAvailable ? null : () {
                back();
                c.setLook(look.name);
              }),
          ]));
      }

      Widget card(String name, int index, bool compact) {
        final chosen = a.look == name;
        final key = index < keys.length - 1 && !(modern && legacyBroadcastPreset(name)) ? keyName(keys[index]) : null;
        final tip = s.presetTip(label(name));
        void previewHere() => setState(() {
          _preview = name;
          _comparing = compact;
        });
        return ObjectMenu(actions: [
          if (canPreview) ObjectAction(s.edPreview, MpIcons.compare, previewHere, tip: s.previewLookTip),
        ], child: Row(children: [
          Expanded(child: MpButton(
            label: label(name), keys: key, strong: true, selected: chosen, expand: true, large: true,
            icon: chosen ? MpIcons.check : null, semanticLabel: '${label(name)}. $tip', tooltip: tip,
            onPressed: !c.liveControlsAvailable ? null : () {
              setState(() => _preview = null);
              c.setLook(name);
            },
          )),
          if (canPreview) ...[
            const SizedBox(width: MpSpace.s0),
            MpButton(icon: MpIcons.compare, selected: name == preview && !compact, large: true, kind: ButtonKind.quiet,
              focusNode: _compareButtons.putIfAbsent(name, FocusNode.new),
              tooltip: s.presetPreviewTip(label(name)), onPressed: previewHere),
          ],
        ]));
      }

      // Keep the frequent action one click. Only the comparison button changes the local
      // preview. Render one preset regardless of the size of the library.
      Widget presets(BuildContext context, BoxConstraints box) {
        final compact = box.maxWidth < t.height(580);
        final cards = [for (final (i, n) in names.indexed) card(n, i, compact)];
        if (!canPreview) {
          final cols = (box.maxWidth / (232 * t.textScale)).floor().clamp(1, 4);
          final w = (box.maxWidth - (cols - 1) * MpSpace.s1) / cols;
          return Wrap(spacing: MpSpace.s1, runSpacing: MpSpace.s1,
            children: [for (final x in cards) SizedBox(width: w, child: x)]);
        }
        final height = (MediaQuery.sizeOf(context).height * 0.38 - t.height(93)).clamp(t.height(136), t.height(290));
        final list = SizedBox(height: height, child: RawScrollbar(
          controller: _presetScroll, thumbVisibility: true, thumbColor: t.c.text3, thickness: 5,
          radius: const Radius.circular(3),
          child: ListView.separated(
            key: const PageStorageKey('live-presets'), controller: _presetScroll, padding: const EdgeInsets.fromLTRB(2, 2, MpSpace.s1, 2),
            itemCount: cards.length, separatorBuilder: (_, _) => const SizedBox(height: MpSpace.s0),
            itemBuilder: (_, i) => cards[i],
          ),
        ));
        final choices = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(s.displayMeta, style: t.bodyStrong),
          const SizedBox(height: MpSpace.s0),
          list,
        ]);
        if (compact) return choices;
        final pictures = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            MpIcon(MpIcons.compare, color: t.c.text2),
            const SizedBox(width: MpSpace.s1),
            Expanded(child: Text('${s.edPreview} · ${label(look.name)}', style: t.bodyStrong,
              maxLines: 1, overflow: TextOverflow.ellipsis)),
          ]),
          const SizedBox(height: MpSpace.s0),
          thumbnails(height - t.height(30)),
        ]);
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: (box.maxWidth * 0.40).clamp(t.height(234), t.height(330)), child: choices),
          const SizedBox(width: MpSpace.s3), Expanded(child: pictures),
        ]);
      }
      final visibleControls = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(s.liveVisibility, style: t.bodyStrong),
          const SizedBox(height: MpSpace.s1),
            // Each switch sits right after its own screen name, with a wider gap to the next name.
            Padding(padding: const EdgeInsets.only(bottom: MpSpace.s2), child: Wrap(spacing: MpSpace.s6, children: [
              for (final out in controls)
                MpTooltip(message: c.hiddenOutputs.value.contains(out.id)
                    ? s.liveOutputResume : s.liveOutputHide, child: MpSwitch(
                  label: liveOutputName(s, out), labelLines: 2, minHeight: t.height(40), hug: true,
                  value: !c.hiddenOutputs.value.contains(out.id),
                  onChanged: c.canSetVisibility && !c.changingOutputs.value.contains(out.id)
                      ? (on) => c.setOutputVisible(out.id, on) : null,
                )),
            ])),
          Wrap(spacing: MpSpace.s1, runSpacing: MpSpace.s1, children: [
              for (final screen in controls.where((x) => x.stage))
                MpActionMenu(
                  icon: MpIcons.monitor, label: screenLabel(s, screen.name), large: true, onVisibilityChanged: widget.onMenu,
                  trigger: (focus, toggle) => MpButton(
                    label: '${liveOutputName(s, screen)} · ${a.stage[screen.id] ?? s.none}', large: true,
                    icon: MpIcons.chevron, tooltip: s.stageLayoutMenuTip,
                    kind: ButtonKind.quiet, focusNode: focus, onPressed: toggle,
                  ),
                  items: (close) => [
                    MpButton(
                      label: s.stageFollows, expand: true, large: true, tooltip: s.stageFollowsBtnTip,
                      kind: ButtonKind.ghost, autofocus: true, selected: !a.stagePicked.contains(screen.id),
                      onPressed: !c.liveControlsAvailable ? null : () { close(); c.autoStageLayout(screen.id); },
                    ),
                    for (final layout in lib.stageLayouts)
                      MpButton(
                        label: layout, expand: true, large: true, tooltip: s.stageLayoutPickTip(layout),
                        kind: ButtonKind.ghost, selected: a.stagePicked.contains(screen.id) && a.stage[screen.id] == layout,
                        onPressed: !c.liveControlsAvailable ? null : () { close(); c.setStageLayout(screen.id, layout); },
                      ),
                  ],
                ),
            ],
          ),
        ]);

      final screensButton = MpButton(
        focusNode: _screens,
        icon: outputMode ? MpIcons.arrowLeft : hidden > 0 ? MpIcons.eyeOff : MpIcons.monitor,
        label: outputMode ? s.livePresets : s.liveScreens,
        tooltip: outputMode ? '${s.livePresets} (Esc)' : hidden > 0 ? '${s.liveHiddenCount(hidden)} · ${s.liveScreensTip}' : s.liveScreensTip,
        large: true,
        kind: ButtonKind.quiet, selected: outputMode || hidden > 0,
        onPressed: outputMode ? back : () => setState(() => _outputs = true),
      );
      final current = (a.look ?? '').isEmpty ? _unnamedLayout(s, a) : s.livePresetActive(label(a.look!));
      return ConstrainedBox(constraints: BoxConstraints(maxHeight: heightLimit * .38), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.fromLTRB(MpSpace.s3, MpSpace.s1, MpSpace.s2, MpSpace.s1),
          child: LayoutBuilder(builder: (context, bounds) {
            final compact = bounds.maxWidth < t.height(550);
            return Row(children: [
              if (!compact) ...[
                Expanded(child: MpTooltip(message: current, onlyWhenClipped: true,
                  child: Text(current, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodyStrong))),
                const SizedBox(width: MpSpace.s1),
              ],
              Expanded(flex: outputMode ? 1 : 2, child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                if (!outputMode) Flexible(child: MpButton(
                  label: s.auto, selected: automatic, keys: compact ? null : keyName(keys.last), large: true,
                  icon: automatic ? MpIcons.check : MpIcons.undo, tooltip: s.presetAutoBtnTip,
                  onPressed: !c.liveControlsAvailable ? null : () {
                    setState(() => _preview = null);
                    c.autoLook();
                  },
                )),
                if (hasControls) ...[
                  const SizedBox(width: MpSpace.s1),
                  Flexible(child: screensButton),
                ],
                const SizedBox(width: MpSpace.s1),
              ])),
              close,
            ]);
          })),
        Flexible(child: SingleChildScrollView(
          key: ValueKey(outputMode),
          padding: const EdgeInsets.fromLTRB(MpSpace.s3, MpSpace.s0, MpSpace.s3, MpSpace.s2),
          child: outputMode ? visibleControls : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (!canPreview) ...[
              Text(s.displayMeta, style: t.bodyStrong),
              const SizedBox(height: MpSpace.s1),
            ],
            LayoutBuilder(builder: presets),
          ]),
        )),
      ]));
    });
  }
}

class _PresetPicture extends StatelessWidget {
  const _PresetPicture({super.key, required this.show, required this.screen, required this.request, required this.height,
    required this.onPressed, this.large = false, this.focusNode});
  final VoidCallback onPressed;
  final FocusNode? focusNode;
  final bool large;
  final ShowController show;
  final ScreenInfo screen;
  final RenderOutput request;
  final double height;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final name = liveOutputName(s, screen);
    return DraftPicture(core: show.core, request: request, builder: (context, frame, info, failed) {
      // DraftPicture keeps the last frame of this cue while the next
      // countdown second renders. Keep it on screen without a loading flash.
      final ratio = info != null && info.width > 0 && info.height > 0 ? info.width / info.height :
          screen.width > 0 && screen.height > 0 ? screen.width / screen.height : screen.stage ? 4 / 3 : 16 / 9;
      final hidden = show.hiddenOutputs.value.contains(screen.id);
      final warning = failed ? s.liveNoPreview : info?.mediaMissing == true ? s.layoutMissing :
          info?.textTooLarge == true ? s.layoutTextLarge : hidden ? s.liveOutputHidden : null;
      final label = warning == null ? name : '$name · $warning';
      final tip = '${large ? s.outputOverview : s.liveEnlarge} · $label';
      return Pressable(
        semanticLabel: tip, onPressed: onPressed, focusNode: focusNode,
        builder: (context, state) => FocusRing(show: state.focused, child: ExcludeSemantics(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: height),
            child: AspectRatio(
              aspectRatio: ratio,
              child: Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: t.c.bgMat,
                  borderRadius: BorderRadius.circular(MpRadius.control),
                  border: Border.all(color: state.hovered ? t.c.selectStroke : t.c.strokeSubtle),
                ),
                alignment: Alignment.center,
                child: frame == null
                    ? Padding(
                        padding: const EdgeInsets.all(MpSpace.s1),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          if (failed)
                            MpIcon(MpIcons.warn, size: 16, color: t.c.warn)
                          else
                            MpActivity(size: 14, color: t.c.text3),
                          const SizedBox(height: MpSpace.s0),
                          Text(failed ? s.liveNoPreview : s.outputLoading, style: t.caption, textAlign: TextAlign.center,
                              maxLines: 2, overflow: TextOverflow.ellipsis),
                        ]),
                      )
                    : Stack(fit: StackFit.expand, children: [if (screen.alpha) const Checker(), frame]),
              ),
            ),
          ),
          const SizedBox(height: MpSpace.s0),
          MpTooltip(message: tip, child: Row(children: [
            if (warning != null) ...[
              MpIcon(hidden ? MpIcons.eyeOff : MpIcons.warn, color: t.c.warn),
              const SizedBox(width: MpSpace.s0),
            ],
            Expanded(child: Text(large ? label : name, style: t.caption, maxLines: 1, overflow: TextOverflow.ellipsis)),
            const SizedBox(width: MpSpace.s0),
            MpIcon(large ? MpIcons.grid : MpIcons.search, color: t.c.text2, size: 14),
          ])),
        ]))),
      );
    });
  }
}

/// Message: a line for the stage team on Layar stage. Enter or Show sends it, Hide (F6) takes it
/// away; chips send the next items and the usual messages in one click.
class _MessageTool extends StatelessWidget {
  const _MessageTool({required this.show, required this.focus, required this.text});
  final ShowController show;
  final FocusNode focus;
  final TextEditingController text;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final short = MediaQuery.sizeOf(context).height < t.height(640);
    final c = show;
    return Watch([c.air, c.lib, c.playlistId, c.core.link, c.skipped, c.cue, c.docsVersion, c.liveSegment, c.pending], (context) {
      final a = c.air.value;
      if (!c.liveControlsAvailable) {
        if (focus.hasFocus) focus.unfocus();
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Semantics(liveRegion: true, child: Text(a.message == null ? s.msgOff : s.msgOn(a.message!), style: t.body)),
          const SizedBox(height: MpSpace.s1),
          _liveToolsUnavailable(c, s, t),
        ]);
      }
      final items = c.playlist?.items ?? const <PlaylistItem>[];
      // A deliberate jump changes the next card. Do not offer to announce
      // the cards in between, a skipped card or a background to the stage.
      final prepared = c.cue.value;
      final jump = prepared != null && c.canPrepare(prepared) && prepared.item != c.liveItem ? prepared.item : null;
      final upcoming = <String>{};
      for (final i in jump == null ? c.stagePositions : [jump]) {
        if (upcoming.length == 2 || i < 0 || i >= items.length) break;
        if (c.isSkipped(i) || !c.playable(i) || items[i].hasMedia() && !items[i].media.standalone) continue;
        final name = itemLabel(items[i], c.lib.value.presentations).trim();
        if (name.isNotEmpty) upcoming.add('Berikutnya: $name');
      }
      final notes = c.reachedNotes.toSet();
      final suggestions = {...upcoming, ...stagePresets}..removeAll(notes);
      void send(String text) {
        if (text.trim().isEmpty || !c.liveControlsAvailable) return;
        c.stageMessage(text.trim());
      }

      Widget chip(String m, {bool reached = false}) => ObjectMenu(key: ValueKey(m), actions: [
        if (c.liveControlsAvailable && (text.text.isEmpty || text.text == m))
          ObjectAction(s.editStageMessage, MpIcons.pencil, () {
            if (text.text.isNotEmpty && text.text != m) return;
            text.value = TextEditingValue(text: m, selection: TextSelection.collapsed(offset: m.length));
            focus.requestFocus();
          }, tip: s.editStageMessageTip),
        ObjectAction(s.copyContentText, MpIcons.doc, () => Clipboard.setData(ClipboardData(text: m)), tip: s.copyContentTip),
      ], child: MpButton(label: m, tooltip: s.stageChipTip(m), icon: reached ? MpIcons.chat : null, large: true, wrapLabel: true, selected: a.message == m,
        kind: reached ? ButtonKind.standard : ButtonKind.quiet, onPressed: !c.liveControlsAvailable ? null : () => c.stageMessage(m)));
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(builder: (context, box) {
            final narrow = box.maxWidth < 350 * t.textScale;
            final field = MpTextField(large: true, controller: text, focusNode: focus,
              name: s.message, hint: s.msgHint, onSubmitted: send);
            final actions = Wrap(spacing: MpSpace.s1, runSpacing: MpSpace.s1, children: [
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: text,
                builder: (context, value, _) => MpButton(label: s.showMsg, large: true, keys: 'Enter', tooltip: s.messageShowTip,
                  onPressed: !c.liveControlsAvailable || value.text.trim().isEmpty ? null : () => send(value.text)),
              ),
              if (a.message != null) MpButton(
                label: s.hideMsg, large: true,
                kind: ButtonKind.quiet,
                keys: keyName(Keys.clear[Layer.LAYER_MESSAGES]!),
                tooltip: s.messageHideTip,
                onPressed: !c.liveControlsAvailable ? null : () => c.stageMessage(null),
              ),
            ]);
            if (narrow) {
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [field, const SizedBox(height: MpSpace.s1), actions]);
            }
            return Row(children: [Expanded(child: field), const SizedBox(width: MpSpace.s1), actions]);
          }),
          if (a.message != null) ...[
            const SizedBox(height: MpSpace.s1),
            Semantics(liveRegion: true, child: MpTooltip(message: a.message!, onlyWhenClipped: true,
              child: Text(s.msgOn(a.message!), style: t.bodyStrong, maxLines: 2, overflow: TextOverflow.ellipsis))),
          ],
          SizedBox(height: short ? MpSpace.s1 : MpSpace.s2),
          Watch([text], (_) => Wrap(
            spacing: MpSpace.s1,
            runSpacing: short ? MpSpace.s0 : MpSpace.s1,
            children: [
              // stage notes the service has reached come first, marked; the operator still decides to send
              for (final m in notes) chip(m, reached: true),
              for (final m in suggestions) chip(m),
            ],
          )),
        ],
      );
    });
  }
}

Widget _liveToolsUnavailable(ShowController show, S s, MpTheme t) => Semantics(
  liveRegion: true,
  child: Text(show.remoteReadOnly ? s.webControlRequestHint : s.webLastData, style: t.caption),
);

/// Timer: one card per timer of the library: name, readout (tabular), what it is doing, Start or
/// Pause and Reset (undoable). Amber triangle in the last 2 minutes; "+mm:ss" with a crossed circle
/// when over.
class _TimerTool extends StatelessWidget {
  const _TimerTool({required this.show});
  final ShowController show;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    return Watch([show.timers, show.lib, show.core.link], (context) {
      final timers = show.timers.value;
      final enabled = show.liveControlsAvailable;
      final all = [
        ...timers,
        for (final n in show.lib.value.timers)
          if (!timers.any((x) => x.name == n)) TimerView(n, 0, false),
      ];
      if (all.isEmpty) return Text(s.liveNoTimers, style: t.caption);
      Widget card(TimerView x) {
        final over = x.seconds < 0;
        final readout = over ? '+${_mmss(x.seconds)}' : _mmss(x.seconds);
        return Semantics(
          key: ValueKey(x.name),
          label: '${x.name} $readout',
          child: Container(
            padding: const EdgeInsets.all(MpSpace.s2),
            decoration: BoxDecoration(
              color: t.c.bgRaised,
              border: Border.all(color: t.c.stroke),
              borderRadius: BorderRadius.circular(MpRadius.control),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(x.name, style: t.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                _TimerReadout(show: show, timer: x, readout: readout),
                Text(x.running ? (over ? s.timerOver : s.timerRunning) : s.timerReady, style: t.caption, maxLines: 1),
                if (enabled) ...[
                  const SizedBox(height: MpSpace.s1),
                  Row(
                    children: [
                      MpButton(
                        label: x.running ? s.pause : s.start, large: true,
                        tooltip: x.running ? s.timerPauseTip(x.name) : s.timerStartTip(x.name),
                        strong: true,
                        onPressed: () => show.timer(x.name, x.running ? TimerOp.TIMER_OP_STOP : TimerOp.TIMER_OP_START),
                      ),
                      const SizedBox(width: MpSpace.s1),
                      MpButton(
                        label: s.reset, large: true,
                        kind: ButtonKind.quiet,
                        tooltip: s.timerResetTip(x.name),
                        onPressed: () => show.timer(x.name, TimerOp.TIMER_OP_RESET),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      }

      return LayoutBuilder(
        builder: (context, box) {
          final cols = (box.maxWidth / (228 * t.textScale)).floor().clamp(1, all.length);
          final w = ((box.maxWidth - (cols - 1) * MpSpace.s3) / cols).clamp(0.0, 320 * t.textScale);
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (!enabled) ...[_liveToolsUnavailable(show, s, t), const SizedBox(height: MpSpace.s1)],
            Wrap(spacing: MpSpace.s3, runSpacing: MpSpace.s3, children: [for (final x in all) SizedBox(width: w, child: card(x))]),
          ]);
        },
      );
    });
  }
}

class _TimerReadout extends StatefulWidget {
  const _TimerReadout({required this.show, required this.timer, required this.readout});
  final ShowController show;
  final TimerView timer;
  final String readout;
  @override
  State<_TimerReadout> createState() => _TimerReadoutState();
}

class _TimerReadoutState extends State<_TimerReadout> {
  final _text = TextEditingController();
  final _field = FocusNode();
  final _button = FocusNode();
  bool _editing = false, _saving = false, _invalid = false;

  @override
  void dispose() {
    _text.dispose();
    _field.dispose();
    _button.dispose();
    super.dispose();
  }

  void _edit() {
    _text.text = widget.timer.seconds <= 0 ? '' : widget.readout;
    _text.selection = TextSelection(baseOffset: 0, extentOffset: _text.text.length);
    setState(() { _editing = true; _invalid = false; });
    _field.requestFocus();
  }

  void _cancel() {
    if (_saving) return;
    setState(() => _editing = false);
    _button.requestFocus();
  }

  Future<void> _apply() async {
    if (_saving || !widget.show.liveControlsAvailable) return;
    final input = _text.text.trim();
    final ms = parseClipTime(input.contains(':') ? input : '$input:00');
    if (ms == null || ms < 1000 || ms > 86400000 || ms % 1000 != 0) {
      setState(() => _invalid = true);
      _field.requestFocus();
      return;
    }
    final name = widget.timer.name;
    final seconds = ms ~/ 1000;
    setState(() { _saving = true; _invalid = false; });
    final show = widget.show;
    final ok = await show.setTimeLeft(name, seconds);
    if (ok) show.say(StatusNote(Note.editor, arg: '$name · ${_mmss(seconds)}', undo: true));
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) _cancel();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final enabled = widget.show.liveControlsAvailable;
    final x = widget.timer;
    final over = x.seconds < 0;
    final soon = x.seconds > 0 && x.seconds <= 120;
    if (!enabled && _field.hasFocus) _field.unfocus();
    if (_editing && enabled) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(s.liveTimerInput, style: t.caption),
        Row(children: [
          Expanded(child: MpTextField(
            controller: _text, focusNode: _field, name: s.liveTimerInput, large: true,
            hint: '25:00', onEscape: _cancel, onSubmitted: (_) => _apply(),
          )),
          const SizedBox(width: MpSpace.s0),
          MpButton(icon: MpIcons.check, tooltip: s.timeLeftApplyTip, semanticLabel: s.setApply, large: true, busy: _saving,
            onPressed: enabled && !_saving ? _apply : null),
          MpButton(icon: MpIcons.x, tooltip: s.cancelTip, semanticLabel: s.editCancel, large: true, kind: ButtonKind.quiet,
            onPressed: _saving ? null : _cancel),
        ]),
        if (_invalid) Semantics(liveRegion: true, child: Text(s.segTimeError, style: t.caption.copyWith(color: t.c.warn))),
      ]);
    }
    final readout = Row(children: [
      if (over || soon) ...[
        MpIcon(over ? MpIcons.err : MpIcons.warn, color: over ? t.c.err : t.c.warn),
        const SizedBox(width: MpSpace.s1),
      ],
      Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(widget.readout, style: t.readout))),
      if (enabled) ...[const SizedBox(width: MpSpace.s1), MpIcon(MpIcons.pencil, color: t.c.text2)],
    ]);
    final constraints = BoxConstraints(minHeight: t.height(40));
    if (!enabled) return ConstrainedBox(constraints: constraints, child: readout);
    return MpTooltip(message: s.liveTimerSet, child: Pressable(
      focusNode: _button, onPressed: _edit,
      semanticLabel: '${s.liveTimerSet} · ${x.name}',
      builder: (context, st) => FocusRing(show: st.focused, child: Container(
        constraints: constraints,
        color: st.pressed ? t.c.bgControlPress : st.hovered ? t.c.bgControlHover : null,
        child: readout,
      )),
    ));
  }
}

/// The sound at the output as four bars. They move while something is heard and rest flat in silence, so a
/// silent file does not look like music. With reduced motion they keep one shape and follow the level alone.
class _SoundBars extends StatefulWidget {
  const _SoundBars(this.level, {required this.color, required this.size});
  final ValueListenable<(double, double)> level;
  final Color color;
  final double size;

  @override
  State<_SoundBars> createState() => _SoundBarsState();
}

class _SoundBarsState extends State<_SoundBars> with TickerProviderStateMixin {
  late final _swing = AnimationController(vsync: this, duration: const Duration(seconds: 4));
  late final _loud = AnimationController(vsync: this);
  var _reduced = false;

  /// Up fast and down slowly, like a level meter.
  void _follow() {
    final loud = ((math.max(widget.level.value.$1, widget.level.value.$2) + 60) / 60).clamp(0.0, 1.0);
    if (_reduced) {
      _swing.stop();
      _loud.value = loud;
      return;
    }
    if (loud > 0 && !_swing.isAnimating) _swing.repeat();
    _loud.animateTo(loud, duration: Duration(milliseconds: loud > _loud.value ? 80 : 400)).whenComplete(() {
      if (_loud.value == 0) _swing.stop();
    });
  }

  @override
  void initState() {
    super.initState();
    widget.level.addListener(_follow);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MpTheme.of(context).reducedMotion;
    _follow();
  }

  @override
  void dispose() {
    widget.level.removeListener(_follow);
    _swing.dispose();
    _loud.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(child: CustomPaint(
    size: Size.square(widget.size), painter: _SoundBarsPainter(_swing, _loud, widget.color)));
}

class _SoundBarsPainter extends CustomPainter {
  _SoundBarsPainter(this.swing, this.loud, this.color) : super(repaint: Listenable.merge([swing, loud]));
  final AnimationController swing, loud;
  final Color color;

  /// Whole turns in each round of [swing], so the round has no seam.
  static const _turns = [5, 7, 4, 6];
  static const _still = [.5, 1.0, .7, .4];

  /// Bars of 2 px with gaps of 2 px, in the same inset as an icon.
  @override
  void paint(Canvas canvas, Size size) {
    final left = size.width / 2 - 7, inset = size.height / 8, tall = size.height - 2 * inset;
    for (final (i, turns) in _turns.indexed) {
      final reach = swing.isAnimating ? .6 + .4 * math.sin(2 * math.pi * turns * swing.value + 1.9 * i) : _still[i];
      final bottom = size.height - inset, x = left + 4 * i;
      canvas.drawRRect(
        RRect.fromLTRBR(x, bottom - 2 - (tall - 2) * loud.value * reach, x + 2, bottom, const Radius.circular(1)),
        Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_SoundBarsPainter old) => old.color != color;
}

/// One line that runs when it does not fit. With reduced motion it ends in an ellipsis.
class _RunningText extends StatelessWidget {
  const _RunningText(this.text, {required this.style});
  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
    final line = Text(text, style: style, maxLines: 1, overflow: TextOverflow.ellipsis);
    final width = TextPainter.computeWidth(text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context), textScaler: MediaQuery.textScalerOf(context)).ceilToDouble();
    return MpTheme.of(context).reducedMotion || width <= box.maxWidth ? line
        : _Run(key: ValueKey((text, width)), width: width, child: line);
  });
}

/// A line wider than its place: it rests, runs to its end and starts again.
class _Run extends StatefulWidget {
  const _Run({super.key, required this.width, required this.child});
  final double width;
  final Widget child;

  @override
  State<_Run> createState() => _RunState();
}

class _RunState extends State<_Run> with SingleTickerProviderStateMixin {
  static const _gap = 32.0, _speed = 30.0, _rest = 2.5; // pixels, pixels a second, seconds
  late final _round = widget.width + _gap;
  late final _seconds = _rest + _round / _speed;
  late final _clock = AnimationController(vsync: this, duration: Duration(milliseconds: (_seconds * 1000).round()))..repeat();

  double get _gone => math.max(0, _clock.value * _seconds - _rest) * _speed;

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(child: ShaderMask(
    blendMode: BlendMode.dstIn,
    // The edges fade, so the name looks longer than its place and not cut off.
    shaderCallback: (rect) {
      final cut = math.min(1.0, math.min(_gone, _round - _gone) / 8);
      return LinearGradient(stops: [0, 8 / rect.width, 1 - 12 / rect.width, 1], colors: [
        Color.fromRGBO(0, 0, 0, 1 - cut), const Color(0xFF000000), const Color(0xFF000000), const Color(0x00000000),
      ]).createShader(rect);
    },
    child: ClipRect(child: OverflowBox(
      fit: OverflowBoxFit.deferToChild, alignment: Alignment.centerLeft, maxWidth: double.infinity,
      child: AnimatedBuilder(
        animation: _clock,
        builder: (_, names) => Transform.translate(offset: Offset(-_gone, 0), child: names),
        child: Row(mainAxisSize: MainAxisSize.min, children: [widget.child, const SizedBox(width: _gap), widget.child]),
      ),
    )),
  ));
}

/// Audio: what sounds on air (a track with its times, Next track and Stop; video sound) or the music
/// lists with Play; the level meter while sound is on air. The device shows only when it is missing.
class _AudioTool extends StatefulWidget {
  const _AudioTool({required this.show, this.onMenu, this.onAudio});
  final ShowController show;
  final ValueChanged<bool>? onMenu;
  final VoidCallback? onAudio;

  @override
  State<_AudioTool> createState() => _AudioToolState();
}

class _AudioToolState extends State<_AudioTool> {
  String? _list;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final c = widget.show;
    return Watch([c.audio, c.liveSegment, c.lib, c.core.link], (context) {
      final av = c.audio.value;
      final lists = c.lib.value.audio.where((p) => p.items.isNotEmpty).toList();
      final chosen = lists.where((p) => p.id == _list).firstOrNull ?? lists.firstOrNull;
      final title = av.sounding || chosen == null ? '' : s.musicList(chosen.name, chosen.items.length);
      String file(String p) => p.split(RegExp(r'[\\/]')).last;
      final times = av.duration > 0 ? '${_mmss(av.elapsed)} / −${_mmss(av.duration - av.elapsed)}' : _mmss(av.elapsed);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (av.deviceMissing || av.unheard)
            Padding(
              padding: const EdgeInsets.only(bottom: MpSpace.s2),
              child: Row(children: [
                Expanded(child: MpBanner(icon: MpIcons.warn, text: av.deviceMissing
                    ? s.deviceMissing(av.device == 'default' ? s.defaultDevice : av.device)
                    : '${s.healthUnheard}. ${s.healthUnheardEffect}')),
                if (widget.onAudio != null) ...[
                  const SizedBox(width: MpSpace.s2),
                  MpButton(label: s.audioSettings, icon: MpIcons.gear, large: true, kind: ButtonKind.quiet,
                    tooltip: s.audioSettingsTip, onPressed: widget.onAudio),
                ],
              ]),
            ),
          if (av.sounding) ...[
            Row(children: [
              MpIcon(av.track != null ? MpIcons.note : av.laptop ? MpIcons.laptop : MpIcons.film, color: t.c.text2),
              const SizedBox(width: MpSpace.s1),
              Expanded(child: Text(av.track != null ? c.trackName(av.track!)
                  : av.laptop ? s.laptopCard : s.videoSound(file(av.videos.first)),
                style: t.bodyStrong, maxLines: 2, overflow: TextOverflow.ellipsis)),
              if (av.track != null)
                Text(times, style: t.caption.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
            ]),
            const SizedBox(height: MpSpace.s1),
            Wrap(spacing: MpSpace.s1, runSpacing: MpSpace.s1, crossAxisAlignment: WrapCrossAlignment.center, children: [
              if (c.nextTrack?.playAudio case final next?)
                MpButton(label: s.nextTrack, tooltip: s.nextTrackTip, kind: ButtonKind.quiet, large: true,
                  onPressed: c.liveControlsAvailable ? () => c.playAudio(next.playlistId, next.index) : null),
              if (av.track != null)
                MpButton(label: s.stop, keys: keyName(Keys.clear[Layer.LAYER_AUDIO]!), tooltip: s.audioStopTip, large: true,
                  onPressed: c.liveControlsAvailable ? () => c.clear(Layer.LAYER_AUDIO) : null),
              SizedBox(width: 260, child: Row(children: [
                Text(s.level, style: t.caption),
                const SizedBox(width: MpSpace.s1),
                Expanded(child: LevelMeter(show: c)),
              ])),
            ]),
          ] else if (chosen != null)
            Row(children: [
              Flexible(child: lists.length == 1
                  ? MpTooltip(message: title, onlyWhenClipped: true, child: Text(title, style: t.body,
                      maxLines: 2, overflow: TextOverflow.ellipsis))
                  : MpActionMenu(
                icon: MpIcons.note, large: true, onVisibilityChanged: widget.onMenu, label: s.chooseMusic,
                trigger: (focus, toggle) => MpButton(
                  label: title, large: true, trailingIcon: MpIcons.chevron,
                  kind: ButtonKind.quiet, tooltip: s.chooseMusicTip, focusNode: focus, onPressed: toggle,
                ),
                items: (close) => [
                  for (final p in lists)
                    MpButton(
                      label: p.name, tooltip: s.musicPickTip(p.name), kind: ButtonKind.ghost, expand: true, large: true,
                      selected: p.id == chosen.id, autofocus: p.id == chosen.id,
                      onPressed: () { close(); setState(() => _list = p.id); },
                    ),
                ],
              )),
              const SizedBox(width: MpSpace.s1),
              MpButton(label: s.play, strong: true, large: true, tooltip: s.audioPlayTip,
                onPressed: c.liveControlsAvailable ? () => c.playAudio(chosen.id, 0) : null),
            ])
          else Text(s.liveNoTracks, style: t.caption),
        ],
      );
    });
  }
}
