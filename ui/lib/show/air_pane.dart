import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter/foundation.dart' show Uint8List, ValueListenable, kIsWeb, defaultTargetPlatform, TargetPlatform;

import '../api/client.dart' show Link;
import '../api/pb/api.pb.dart' hide Align, Image;
import '../design/icons.dart';
import '../design/layout.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../platform/browser_picture_stub.dart' if (dart.library.js_interop) '../platform/browser_picture.dart';
import '../settings/setup.dart';
import '../state/show.dart';
import 'keys.dart';
import 'next_picture.dart';
import 'output_status.dart';
import 'playlist_pane.dart';
import 'previews.dart';
import 'service_map.dart';
import 'slide_tile.dart' show OnAirTag, Standby;
import 'stage_timer.dart' show stageTime;

export 'output_status.dart' show TallyLabel, liveOutputName;

/// The output the program monitor shows. shortcut: the core does not report output roles yet, so this
/// takes the screen named "Screen", else the first audience screen; switch to the role from settings
/// when the core sends it (docs/ui/ia.md, "Output list with roles").
ScreenInfo? programScreen(Lib lib) {
  final audience = lib.contentScreens.where((x) => !x.stage);
  return audience.where((x) => x.name == 'Screen').firstOrNull ??
      audience.where((x) => !x.alpha && x.name != 'Broadcast').firstOrNull ?? audience.firstOrNull;
}

/// The three screens of the multiview: Layar jemaat (the program screen), Broadcast (the screen named
/// so, else the next audience screen) and Layar stage (the first stage screen). shortcut: by name and
/// order until the core reports roles.
(ScreenInfo?, ScreenInfo?, ScreenInfo?) multiviewScreens(Lib lib) {
  final program = programScreen(lib);
  final audience = lib.contentScreens.where((x) => !x.stage && x.id != program?.id);
  final broadcast = audience.where((x) => x.name == 'Broadcast').firstOrNull ?? audience.firstOrNull;
  return (program, broadcast, lib.screens.where((x) => x.stage).firstOrNull);
}

/// A picture of an output: the core's preview as a texture ([Previews]) when there is one, else the
/// slide's words on the output's neutral mat (no texture yet, nothing drawn, connection lost).
class Monitor extends StatelessWidget {
  const Monitor({
    super.key,
    required this.text,
    this.hint,
    this.live = false,
    this.next = false,
    this.aspect = 16 / 9,
    this.lines,
    this.texture,
    this.picture,
    this.fallbackLabel,
  });
  final String text;
  final String? hint;
  final bool live, next;
  final double aspect;
  final int? lines;
  final int? texture;
  final ValueListenable<Uint8List>? picture;
  final String? fallbackLabel;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final tex = texture, jpeg = picture;
    return AspectRatio(
      aspectRatio: aspect,
      child: Container(
        decoration: BoxDecoration(
          color: t.c.bgMat,
          border: Border.all(color: live ? t.c.live : (next ? t.c.next : t.c.stroke), width: live || next ? 2 : 1),
          borderRadius: tex != null || jpeg != null ? null : BorderRadius.circular(MpRadius.card),
        ),
        clipBehavior: Clip.antiAlias,
        padding: EdgeInsets.all(tex != null || jpeg != null ? 0 : lines == 2 ? MpSpace.s0 : MpSpace.s1),
        alignment: Alignment.center,
        child: tex != null
            ? Texture(textureId: tex, filterQuality: FilterQuality.medium)
            : jpeg != null
              ? BrowserPicture.monitor(jpeg: jpeg, label: text.isEmpty ? hint : text)
              : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  if (fallbackLabel != null)
                    Flexible(flex: lines == 2 ? 1 : 2, child: Text(fallbackLabel!, style: t.caption.copyWith(color: t.c.text3),
                      textAlign: TextAlign.center, maxLines: lines == 2 ? 1 : 2, overflow: TextOverflow.ellipsis)),
                  if (text.isNotEmpty || hint != null)
                    Flexible(flex: lines ?? 4, child: LayoutBuilder(builder: (context, box) {
                      final compact = lines == 2 && box.maxWidth < 160;
                      final lineHeight = compact ? MpFont.lhCaption : MpFont.lhTile;
                      return previewText(text.isEmpty ? hint! : text, (line) => Text(line,
                        semanticsLabel: line == text || text.isEmpty ? null : text,
                        textAlign: TextAlign.center,
                        maxLines: text.isEmpty ? lines : math.max(lines ?? 1, (box.maxHeight / lineHeight).floor()),
                        textScaler: text.isEmpty ? null : TextScaler.noScaling,
                        overflow: TextOverflow.ellipsis,
                        style: text.isEmpty ? t.caption : (compact ? t.caption : t.tile).copyWith(color: t.c.text1),
                      ));
                    })),
                ]),
      ),
    );
  }
}

/// Show the confirmed Live cue independently of the document being edited.
/// Narrow windows retain the same readout below the inspector.
class EditLiveCue extends StatelessWidget {
  const EditLiveCue({super.key, required this.show, required this.previews, this.inPanel = false});
  final ShowController show;
  final Previews previews;
  final bool inPanel;

  @override
  Widget build(BuildContext context) {
    final c = show;
    final s = S.of(context);
    final t = MpTheme.of(context);
    return Watch([c.air, c.lib, c.core.link, c.playlistId, c.docsVersion, c.deckPage, c.hiddenOutputs,
        previews.textures, previews.pictures], (context) {
      final cue = confirmedCue(c, s);
      if (cue == null) return const SizedBox.shrink();
      final a = c.air.value;
      final stageOnly = a.slide == null && !a.segmentOnAir && a.background == null &&
          (a.stageTimer || a.stageAfterClear || a.message != null);
      final screens = multiviewScreens(c.lib.value);
      final id = (stageOnly ? screens.$3 : screens.$1)?.id;
      final texture = previews.textures.value[id];
      final picture = previews.pictures.value[id];
      final hasFrame = !c.hiddenOutputs.value.contains(id) && (texture != null || picture != null);
      final description = [if (cue.showTally) Standby.of(context) ?? s.live, cue.title, ?cue.position].join(' · ');
      return MpTooltip(
        message: [if (hasFrame) stageOnly ? s.screenStage : s.readOnlyAudience, description, s.slidesSentInLive].join('\n'),
        excludeFromSemantics: true,
        child: Semantics(container: true, excludeSemantics: true, label: description, child: Container(
          decoration: inPanel ? BoxDecoration(color: t.c.bgBase, border: Border(top: BorderSide(color: t.c.stroke))) : null,
          padding: inPanel ? const EdgeInsets.symmetric(horizontal: MpSpace.s3, vertical: MpSpace.s1) : null,
          child: Row(children: [
            if (hasFrame) ...[
              SizedBox(width: 60, child: Monitor(text: '', texture: texture, picture: picture)),
              const SizedBox(width: MpSpace.s1),
            ],
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              if (cue.showTally || cue.position != null)
                Row(children: [
                  if (cue.showTally) const OnAirTag(),
                  if (cue.position != null) ...[
                    if (cue.showTally) const SizedBox(width: MpSpace.s1),
                    Expanded(child: Text(cue.position!, style: t.caption.copyWith(color: t.c.text2),
                      maxLines: 1, overflow: TextOverflow.ellipsis)),
                  ],
                ]),
              Text(cue.title, style: t.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
            ])),
          ]),
        )),
      );
    });
  }
}

/// The right rail in Live: the three screens as they are on air (Layar jemaat, Broadcast, Layar
/// stage), each named once with what its receiver reports, and what the item on air needs beside
/// them: the arrangement of a song, or the countdown of a slide that goes on by itself.
class MultiView extends StatelessWidget {
  const MultiView({super.key, required this.show, required this.previews, this.setup, this.looks, this.onInspect, this.onStageTimer, this.onEmergency,
    this.timerOpen = false, this.directInput = false});
  final VoidCallback? onStageTimer, onEmergency;
  final bool timerOpen, directInput;
  final ValueListenable<SetupInfo?>? setup;
  final SetupController? looks;
  final ValueChanged<String>? onInspect;
  final ShowController show;

  /// The monitors' pictures, shared with Edit (one SetPreviews per connection).
  final Previews previews;

  String _slideText(ScreenInfo screen) {
    final sl = show.onAirSlide?.forScreen(screen);
    return sl == null || sl.picture ? '' : sl.text;
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final c = show;
    return Watch([c.lib, c.playlistId, c.air, c.pending, c.outputs, c.hiddenOutputs, c.changingOutputs, c.docsVersion,
        c.run, c.core.link, c.deckPage, c.standby, c.standbyLogo, c.backgroundOff, c.note, previews.textures, previews.pictures, ?setup, if (!c.supportsStageTimer) c.timers], (context) {
      final lib = c.lib.value;
      final (program, broadcast, stage) = multiviewScreens(lib);
      final controls = c.core.protocolMinor < 14 ? const <ScreenInfo>[] : liveOutputs(lib, setup?.value);
      final main = {program?.id, broadcast?.id, stage?.id};
      final backgroundOff = c.backgroundOff.value && !c.standby.value;
      final others = controls.where((screen) => !main.contains(screen.id)).toList();
      final legacy = !c.supportsStageTimer && stage != null && onStageTimer != null &&
          (c.timers.value.isNotEmpty || lib.timers.isNotEmpty);
      final headerHeight = t.height(controls.isEmpty && !legacy ? 24 : 40);
      final gap = controls.isEmpty ? MpSpace.s3 : MpSpace.s1;
      OutputState? out(String? id) => c.outputs.value.where((o) => o.screenId == id).firstOrNull;
      final stageClock = stage != null && onStageTimer != null &&
          (c.supportsStageTimer ? controls.any((o) => o.stage) : legacy);
      // Stage can be a local display while Broadcast still needs a full
      // receiver warning. Leave the header free for the timer and the eye.
      final receiverHeight = stageClock && broadcast != null && (out(stage.id) != null || controls.isNotEmpty && out(broadcast.id) != null)
          ? t.height(24) : 0.0;
      final pictures = previews.textures.value;
      final disconnected = !c.boothConnected;
      final monitors = [?program, ?broadcast, ?stage];
      final textByScreen = {for (final screen in monitors)
        if (!c.hiddenOutputs.value.contains(screen.id) && (disconnected ||
            pictures[screen.id] == null && previews.pictures.value[screen.id] == null))
          screen.id: _slideText(screen)};
      Widget screen(ScreenInfo? sc, String role, double maxHeight, {bool mini = false, bool narrow = false}) {
        final id = sc?.id;
        final name = sc == null || sc.name.isEmpty ? role : liveOutputName(s, sc);
        final clock = sc?.stage == true && stageClock;
        final title = mini && sc?.name == 'Stage Screen' && (clock || t.textScale > 1.2) ? s.frRoleStage : name;
        final hidden = c.hiddenOutputs.value.contains(id);
        final output = disconnected ? null : out(id);
        final texture = hidden || disconnected ? null : pictures[id];
        final picture = hidden || disconnected ? null : previews.pictures.value[id];
        final frame = texture != null || picture != null;
        final text = textByScreen[id] ?? '';
        final fallback = disconnected ? s.monitorLastCue : hidden ? s.liveOutputHidden : text.isEmpty ? s.liveNoPreview : s.liveTextOnly;
        final source = frame ? s.asOnAir(name) : '$name · $fallback';
        // A picture replaces the visual fallback but its lyrics are still
        // useful to a screen reader. Never describe content on a hidden output.
        final description = frame && sc != null ? _slideText(sc) : text;
        final ratio = sc != null && sc.width > 0 && sc.height > 0 ? sc.width / sc.height :
            sc?.stage == true ? 4 / 3 : 16 / 9;
        final aspect = id == null ? ratio : previews.aspect(id, fallback: ratio);
        final controllable = id != null && controls.any((o) => o.id == id);
        // Keep controls in the title bar. Even on a small Stage monitor the
        // clock and the edges of the actual picture must stay unobstructed.
        final eye = controllable && (c.canSetVisibility || hidden || c.changingOutputs.value.contains(id));
        // A local cue does not change the slide on the confidence monitor.
        // In the stacked layout the Stage header has room for this note.
        final cueNote = !clock || hidden || disconnected || output != null ? null :
            Watch([c.cue, c.skipped, c.pending], (_) {
              final prepared = c.cue.value;
              if (prepared == null || c.air.value.slide == null || c.pending.value != null ||
                  c.next != prepared || c.naturalNext == prepared) {
                return const SizedBox.shrink();
              }
              return Text(s.stagePreparedLocal, style: t.caption, maxLines: mini ? 1 : 2, overflow: TextOverflow.ellipsis);
            });
        Widget tile = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(height: headerHeight, child: Row(children: [
              Expanded(child: MpTooltip(message: [role, if (name != role) name,
                  frame ? s.monitorFromBooth : fallback,
                  if (sc != null && previews.supportsWindow) '${s.monitorOpenWindow(name)} · Shift+F10'].join(' · '),
                excludeFromSemantics: true,
                child: ValueListenableBuilder<StageTimerState?>(
                  valueListenable: c.stageTimer,
                  child: Text(title, semanticsLabel: '', style: t.label, maxLines: 1, overflow: TextOverflow.ellipsis),
                  builder: (_, timer, label) => !clock || timer == null ? label! : Column(
                    mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Flexible(child: label!),
                      Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(stageTime(timer),
                        style: t.label.copyWith(color: timer.remaining.ceil() < 0 || !timer.running ? t.c.warn : t.c.text1,
                          fontFeatures: const [FontFeature.tabularFigures()])))),
                    ],
                  ),
                ))),
              if (backgroundOff && id == program?.id && !disconnected) MpButton(
                key: const ValueKey('background-off'), icon: MpIcons.image, iconColor: t.c.warn, kind: ButtonKind.quiet,
                label: narrow ? null : s.liveBackgroundOff, semanticLabel: s.liveBackgroundOff,
                tooltip: s.liveBackgroundOffTip,
                onPressed: c.liveControlsAvailable ? () => c.clear(Layer.LAYER_BACKGROUND) : null,
              ),
              if (output != null && (!mini || receiverHeight == 0)) ...[
                const SizedBox(width: MpSpace.s0),
                TallyLabel(output, compact: narrow || backgroundOff && id == program?.id || t.textScale > 1.4 ||
                    mini && (eye || !LayoutClass.current(context).wideOrMore || t.textScale > 1.05)),
              ],
              if (!mini && cueNote != null) Flexible(child: cueNote),
              if (clock) const SizedBox(width: 40),
              if (eye) const SizedBox(width: 40 + MpSpace.s0),
            ])),
            Semantics(
              // One description for the monitor. The fallback and the Web
              // canvas must not both announce the same output.
              container: true,
              label: description.isEmpty ? source : '$source\n$description',
              image: frame,
              excludeSemantics: true,
              child: ConstrainedBox(
                // Keep receiver status aligned under both pictures, even
                // when Broadcast is wider than Stage.
                constraints: BoxConstraints(maxHeight: maxHeight, minHeight: mini && receiverHeight > 0 ? maxHeight : 0),
                child: Align(heightFactor: 1, child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Monitor(text: text, aspect: aspect, lines: mini || narrow ? 2 : 4,
                      texture: texture, picture: picture, fallbackLabel: text.isNotEmpty && !disconnected ? fallback : null,
                      hint: !frame && text.isEmpty ? fallback : null),
                    if (c.standby.value && sc?.stage != true && !disconnected)
                      Positioned.fill(child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xB8000000),
                          borderRadius: BorderRadius.circular(MpRadius.card),
                          border: Border.all(color: t.c.warn.withValues(alpha: 0.75), width: 1.5),
                        ),
                        alignment: Alignment.center,
                        padding: const EdgeInsets.all(MpSpace.s1),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: MpSpace.s2, vertical: MpSpace.s0),
                          decoration: BoxDecoration(
                            color: Color.alphaBlend(t.c.warn.withValues(alpha: 0.16), t.c.bgBase),
                            borderRadius: BorderRadius.circular(MpRadius.control),
                            border: Border.all(color: t.c.warn.withValues(alpha: 0.65)),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            MpIcon(MpIcons.standby, size: 14, color: t.c.warn),
                            const SizedBox(width: MpSpace.s1),
                            Flexible(child: Text(
                              '${c.standbyLogo.value ? s.standbyLogo : s.standbyBlack} · ${keyName(Keys.standby)}',
                              style: t.caption.copyWith(color: t.c.text1, fontWeight: MpFont.wMedium),
                              maxLines: 1, overflow: TextOverflow.ellipsis,
                            )),
                          ]),
                        ),
                      )),
                  ],
                )),
              ),
            ),
            if (mini && receiverHeight > 0 && output != null)
              SizedBox(height: receiverHeight, child: Center(child: TallyLabel(output)))
            else if (mini && cueNote != null && receiverHeight > 0)
              SizedBox(height: receiverHeight, child: Center(child: cueNote)),
          ],
        );
        if (output != null && onInspect != null) tile = _receiver(s, t, output, name, tile);
        if (clock) {
          tile = Stack(children: [
            tile,
            Positioned(top: 0, right: eye ? 40 + MpSpace.s0 : 0,
              child: Semantics(container: true, child: SizedBox(width: 40, height: headerHeight, child: ValueListenableBuilder<StageTimerState?>(
                valueListenable: c.stageTimer,
                builder: (_, timer, _) => MpButton(
                  key: const ValueKey('stage-timer'), icon: timer?.running == false ? MpIcons.pause : MpIcons.timer,
                  kind: ButtonKind.ghost, selected: timerOpen || timer != null,
                  iconColor: timer != null && timer.remaining.ceil() < 0 ? t.c.warn : null,
                  tooltip: legacy ? s.liveStageTimers : s.liveStageTimer, onPressed: onStageTimer,
                ),
              )))),
          ]);
        }
        return ObjectMenu(key: ValueKey(('output', id)), actions: [
          if (sc != null && previews.supportsWindow)
            ObjectAction(s.monitorOpenWindow(name), MpIcons.enlarge, () => previews.openWindow(sc, s), tip: s.monitorOpenWindowTip(name)),
          if (output != null && onInspect != null)
            ObjectAction(s.openDetails, MpIcons.monitor, () => onInspect!(output.screenId), tip: s.openDetailsTip),
          if (clock && onStageTimer != null) ObjectAction(s.liveStageTimer, MpIcons.timer, onStageTimer!, tip: s.liveStageTimerTip),
          if (eye && c.canSetVisibility && !c.changingOutputs.value.contains(id))
            ObjectAction(hidden ? s.liveScreenShow(name) : s.liveScreenHide(name), hidden ? MpIcons.eye : MpIcons.eyeOff, () {
              if (c.canSetVisibility && c.hiddenOutputs.value.contains(id) == hidden) c.setOutputVisible(id, hidden);
            }, tip: hidden ? s.liveScreenShowTip(name) : s.liveScreenHideTip(name)),
        ], child: !eye ? tile : _OutputEye(key: ValueKey(id), show: c, id: id, name: name, directInput: directInput, child: tile));
      }
      final cue = confirmedCue(c, s);
      final source = c.onAirRundown;
      final session = c.playlist == null || source != null && source.id != c.playlistId.value ? null : s.serviceToday(c.run.value);
      final description = [
        if (cue?.position != null) cue!.position!,
        if (session != null && (c.run.value > 1 || cue?.position == null)) session,
      ].join(' · ');
      return MpTooltipBoundary(child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Keep output controls stationary across a clear, a new cue and loss of contact.
          Container(
            constraints: BoxConstraints(minHeight: t.twoLines(52)),
            foregroundDecoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.c.strokeRegion))),
            child: disconnected
            ? RegionHeader(s.monitorLastCue, icon: MpIcons.warn, trailing: [
              if (onEmergency != null)
                MpButton(label: s.helpEmergency, keys: keyName(Keys.emergency), tooltip: s.emergencyTip,
                  large: true, kind: ButtonKind.quiet, onPressed: onEmergency),
            ])
            : cue == null || !cue.showTally
            ? RegionHeader(cue?.title ?? (c.pending.value != null ? s.liveSending :
                Standby.of(context) ?? (c.nextRestores ? s.cleared : s.nothingLive)),
                meta: description, trailing: [
              if (c.playlist != null && c.liveControlsAvailable) ServiceSessionButton(show: c),
            ])
            : Padding(
              padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3, vertical: 6),
              child: Row(children: [
                const OnAirTag(),
                const SizedBox(width: MpSpace.s1),
                Expanded(child: Semantics(header: true, child: MpTooltip(
                  message: [cue.title, ?cue.position, ?session].join(' · '),
                  onlyWhenClipped: false, excludeFromSemantics: true,
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(cue.title, style: t.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
                    if (description.isNotEmpty)
                      Text(description, style: t.caption, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ]),
                ))),
                if (c.playlist != null && c.liveControlsAvailable) ...[
                  const SizedBox(width: MpSpace.s1),
                  ServiceSessionButton(show: c),
                ],
              ]),
            )),
          Expanded(child: LayoutBuilder(builder: (context, box) {
            // Reserve the controls first. Fit pictures inside what remains,
            // keeping their aspect ratios. A large rig can still scroll.
            final lower = broadcast != null || stage != null;
            final both = broadcast != null && stage != null;
            // The next slide stands under the screens when they keep the full width of the column.
            final nextWidth = box.maxWidth - 2 * MpSpace.s3, captionHeight = t.height(28) + 2;
            final screensHeight = nextWidth * 9 / 16 + (nextWidth - MpSpace.s2) / 2 * 3 / 4 + 2 * headerHeight +
                (stageClock && broadcast != null ? t.height(24) : 0) + 3 * MpSpace.s2 + MpSpace.s3;
            final nextRoom = others.isNotEmpty || !lower || box.maxWidth < 340 ? 0.0
                : math.min(nextWidth * 9 / 16, box.maxHeight - screensHeight - captionHeight - MpSpace.s2);
            final nextHeight = nextRoom >= 120 ? nextRoom.floorToDouble() : 0.0;
            previews.setNextBeside(nextHeight > 0);
            final stacked = both && nextHeight == 0 && (box.maxWidth < 295 || box.maxHeight >= 760 * t.textScale && others.isEmpty);
            final pair = both && !stacked;
            final short = box.maxHeight < 340 * t.textScale;
            final dividerGap = short ? MpSpace.s0 : MpSpace.s2;
            final bottom = short ? MpSpace.s1 : MpSpace.s3;
            final extra = others.isEmpty ? 0.0 : 2 * dividerGap + 1 + others.length * t.height(40);
            final available = box.maxHeight - gap - bottom - headerHeight - extra - (nextHeight == 0 ? 0 : nextHeight + captionHeight + MpSpace.s2) -
                (stacked ? 2 * (gap + headerHeight) : receiverHeight + (lower ? gap + headerHeight : 0));
            // Leave room for the Stage name between the clock and the eye.
            final equalWidths = stageClock;
            final tight = box.maxWidth < 350 && (stageClock || t.textScale > 1.05);
            final inset = tight ? MpSpace.s1 : MpSpace.s3;
            final between = tight ? MpSpace.s1 : MpSpace.s2;
            final pairWidth = box.maxWidth - 2 * inset - between;
            final naturalHeight = pairWidth * (equalWidths ? .5 * 3 / 4 : 4 / 7 * 9 / 16);
            final share = available * (pair ? 4 / 11 : stacked ? .30 : .5);
            // Fit four caption lines under the two small monitors' headings when space permits.
            final minimum = short && !(pair && available >= 72 + 76) ? 52.0 : 76.0;
            final lowerHeight = lower ? math.max(minimum, receiverHeight > 0 ? math.min(share, naturalHeight) : share) : 0.0;
            final mainHeight = math.max(short ? 72.0 : stacked ? 88.0 : 112.0, available - lowerHeight * (stacked ? 2 : 1));
            final isNarrow = box.maxWidth < 295;
            final bc = broadcast == null ? null : screen(broadcast, s.screenBroadcast, lowerHeight, mini: pair, narrow: isNarrow);
            final st = stage == null ? null : screen(stage, s.screenStage, lowerHeight, mini: pair, narrow: isNarrow);
            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(inset, gap, inset, bottom),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (c.core.link.value == Link.lost) ...[MpBanner(text: kIsWeb ? s.webLastData : s.lostBanner), const SizedBox(height: MpSpace.s2)],
                  screen(program, s.screenAudience, mainHeight, narrow: isNarrow),
                  if (bc != null || st != null) ...[
                    SizedBox(height: gap),
                    if (bc == null || st == null) bc ?? st! else if (stacked) ...[
                      bc, SizedBox(height: gap), st,
                    ] else Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 4, child: bc),
                        SizedBox(width: between),
                        Expanded(flex: equalWidths ? 4 : 3, child: st),
                      ],
                    ),
                  ],
                  if (nextHeight > 0) ...[
                    const SizedBox(height: MpSpace.s2),
                    Center(child: SizedBox(width: math.min(nextWidth, nextHeight * 16 / 9), child: NextPicture(
                      show: c, previews: previews, setup: looks, width: math.min(nextWidth, nextHeight * 16 / 9), height: nextHeight,
                    ))),
                  ],
                  if (others.isNotEmpty) ...[
                    Container(height: 1, color: t.c.strokeSubtle, margin: EdgeInsets.symmetric(vertical: dividerGap)),
                    for (final sc in others) _other(context, sc, disconnected ? null : out(sc.id),
                      compact: box.maxWidth - 2 * inset < 80 + 220 * t.textScale),
                  ],
                ],
              ),
            );
          })),
        ],
      ));
    });
  }

  Widget _other(BuildContext context, ScreenInfo screen, OutputState? output, {required bool compact}) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final name = liveOutputName(s, screen);
    final hidden = show.hiddenOutputs.value.contains(screen.id);
    Widget row = SizedBox(height: t.height(40), child: Row(children: [
      MpIcon(MpIcons.monitor, color: t.c.text2),
      const SizedBox(width: MpSpace.s1),
      Expanded(child: MpTooltip(message: name, onlyWhenClipped: true,
        child: Text(name, style: t.label.copyWith(color: hidden ? t.c.warn : t.c.text2), maxLines: 1, overflow: TextOverflow.ellipsis))),
      if (output != null) ...[
        const SizedBox(width: MpSpace.s1),
        TallyLabel(output, compact: compact),
      ],
    ]));
    if (output != null && onInspect != null) row = _receiver(s, t, output, name, row);
    return _OutputEye(key: ValueKey(screen.id), show: show, id: screen.id, name: name, inline: true, child: row);
  }

  Widget _receiver(S s, MpTheme t, OutputState output, String name, Widget child) {
    final action = s.receiverCheck(name);
    return MpTooltip(
      message: output.program || output.preview || output.interrupted ? '$action\n${output.receiverDetails(s)}' : action,
      child: Pressable(
        key: ValueKey('inspect-${output.screenId}'),
        semanticLabel: action,
        onPressed: () => onInspect!(output.screenId),
        builder: (context, state) => FocusRing(
          show: state.focused, reach: MpSpace.s1,
          // The frame goes around the name and the picture, which keep one left edge.
          child: Stack(clipBehavior: Clip.none, children: [
            child,
            Positioned(left: -MpSpace.s1, right: -MpSpace.s1, top: 0, bottom: -MpSpace.s0, child: IgnorePointer(child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(MpRadius.control),
                border: state.hovered || state.pressed ? Border.all(color: state.pressed ? t.c.text1 : t.c.selectStroke) : null,
              )))),
          ]),
        ),
      ),
    );
  }
}

/// The eye and receiver hit areas are siblings. Hiding a picture can never
/// open Readiness, and the monitor body never sends a visibility command.
class _OutputEye extends StatefulWidget {
  const _OutputEye({super.key, required this.show, required this.id, required this.name, required this.child,
    this.inline = false, this.directInput = false});
  final ShowController show;
  final String id, name;
  final Widget child;
  final bool inline, directInput;

  @override
  State<_OutputEye> createState() => _OutputEyeState();
}

class _OutputEyeState extends State<_OutputEye> {
  bool _over = false, _focus = false;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final show = widget.show;
    final id = widget.id;
    final hidden = show.hiddenOutputs.value.contains(id);
    final busy = show.changingOutputs.value.contains(id);
    final canChange = show.canSetVisibility && !busy;
    final touch = widget.directInput || defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.android;
    final reveal = widget.inline || hidden || busy || _over || _focus || touch || MediaQuery.accessibleNavigationOf(context);
    final label = hidden ? (show.canSetVisibility ? s.liveScreenShow(widget.name) : '${widget.name} · ${s.liveOutputHidden}')
        : s.liveScreenHide(widget.name);
    final action = canChange ? () => show.setOutputVisible(id, hidden) : null;
    final button = SizedBox.square(dimension: 40, child: Semantics(
      container: true,
      label: busy ? s.liveSending : label, button: true, enabled: canChange, onTap: action,
      child: ExcludeSemantics(child: Focus(
        canRequestFocus: false,
        onFocusChange: (v) => setState(() => _focus = v),
        // A first finger tap in the reserved slot can reveal the eyes. It
        // must not hide a screen or open receiver details through the slot.
        child: AbsorbPointer(absorbing: !reveal, child: Opacity(
          opacity: reveal ? 1 : 0,
          child: MpTooltip(
            message: busy ? s.liveSending : hidden ? label : '$label\n${s.livePictureOnly}',
            child: Pressable(
              key: ValueKey('visibility-$id'), onPressed: action,
              builder: (context, state) => FocusRing(
                show: state.focused, radius: 20,
                child: Center(child: Container(
                  width: 32, height: 32,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: state.pressed ? t.c.bgControlPress : state.hovered ? t.c.bgControlHover
                        : hidden ? t.c.warn.withValues(alpha: .10) : null,
                    border: hidden ? Border.all(color: t.c.warn) : null,
                  ),
                  alignment: Alignment.center,
                  child: MpIcon(busy ? MpIcons.clock : hidden ? MpIcons.eyeOff : MpIcons.eye,
                    color: hidden ? t.c.warn : canChange ? t.c.text1 : t.c.text3, size: 18),
                )),
              ),
            ),
          ),
        )),
      )),
    ));
    if (widget.inline) {
      return Row(children: [
        Expanded(child: widget.child), const SizedBox(width: MpSpace.s1),
        if (show.canSetVisibility || hidden) button,
      ]);
    }
    return MouseRegion(
      onEnter: (_) => setState(() => _over = true),
      onExit: (_) => setState(() => _over = false),
      child: Stack(children: [
        widget.child,
        Positioned(top: (t.height(40) - 40) / 2, right: 0, child: button),
      ]),
    );
  }
}

/// Clear all (F1) is the one large button. Clear slide, the black screen or logo and the separate layers
/// are in the menu beside it, and Next brings the slide back.
class Clears extends StatelessWidget {
  const Clears({super.key, required this.show, this.onMenu});
  final ShowController show;
  final ValueChanged<bool>? onMenu;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    return Watch([show.air, show.core.link, show.standby, show.standbyLogo], (context) {
      final air = show.air.value;
      final available = show.boothConnected && show.liveControlsAvailable;
      final black = show.standby.value;
      final cover = show.standbyLogo.value ? s.standbyLogo : s.standbyBlack;
      final standbyKey = keyName(Keys.standby);
      String shortcut(Layer layer) => keyName(Keys.clear[layer]!);
      final layers = [
        (Layer.LAYER_SLIDE, s.clearSlideFull, MpIcons.eyeOff, s.clearSlideTip),
        (Layer.LAYER_BACKGROUND, s.clearMediaFull, MpIcons.image, s.clearBackgroundTip),
        (Layer.LAYER_PROPS, s.clearPropsFull, MpIcons.layers, s.clearPropsTip),
        (Layer.LAYER_AUDIO, s.clearAudioFull, MpIcons.note, s.clearAudioTip),
        (Layer.LAYER_MESSAGES, s.clearMsgFull, MpIcons.chat, s.clearMsgTip),
      ].where((layer) => air.has(layer.$1));
      final active = air.has(Layer.LAYER_ALL);
      // F1 also clears the standby clock before the first cue.
      final risk = air.active;
      final effect = !show.boothConnected ? s.coreLost : !active ? s.layerEmpty : risk ? s.clearAllEffect : null;
      final hint = ['${s.clearAll} (${shortcut(Layer.LAYER_ALL)})', ?effect].join(risk ? '\n' : '. ');
      Widget? standby(VoidCallback close) => !show.canStandby ? null : MpButton(
        key: const ValueKey('standby'), label: cover, icon: MpIcons.standby,
        keys: standbyKey, keyCap: true, trailingIcon: black ? MpIcons.check : null, selected: black,
        tooltip: black ? s.standbyTipOn(cover, standbyKey)
            : show.standbyLogo.value ? s.standbyTipLogo(standbyKey) : s.standbyTipBlack(standbyKey),
        kind: ButtonKind.ghost, large: true, expand: true, autofocus: !air.has(Layer.LAYER_SLIDE),
        onPressed: () { close(); show.setStandby(!black); },
      );
      return Semantics(
        container: true,
        label: s.clearTitle,
        child: Row(children: [
          Expanded(child: LayoutBuilder(builder: (context, box) => MpButton(
            // A press begun before a disconnect must not clear the new cue.
            key: ValueKey((Layer.LAYER_ALL, available)),
            label: s.clearAll, semanticLabel: hint, icon: MpIcons.x, tooltip: hint, destructive: risk,
            keys: box.maxWidth >= 200 * t.textScale ? shortcut(Layer.LAYER_ALL) : null, keyCap: true,
            strong: true, large: true, expand: true, wrapLabel: true,
            onPressed: active && available ? () => show.clear(Layer.LAYER_ALL) : null,
          ))),
          const SizedBox(width: MpSpace.s1),
          SizedBox(width: t.height(MpHeight.controlLg), child: available && (show.canStandby || layers.isNotEmpty)
            ? MpActionMenu(
                label: s.clearMore, icon: MpIcons.more, large: true, alignRight: true, onVisibilityChanged: onMenu,
                items: (close) => [
                  for (final (layer, label, icon, tip) in layers) ...[
                    if (layer != Layer.LAYER_SLIDE && layer == layers.first.$1) ?standby(close),
                    MpButton(
                      key: ValueKey(layer), label: label, icon: icon, keys: shortcut(layer), keyCap: true, tooltip: tip,
                      kind: ButtonKind.ghost, large: true, expand: true,
                      autofocus: layer == Layer.LAYER_SLIDE || !show.canStandby && layer == layers.first.$1,
                      onPressed: () { close(); show.clear(layer); },
                    ),
                    if (layer == Layer.LAYER_SLIDE) ?standby(close),
                  ],
                  if (layers.isEmpty) ?standby(close),
                ],
              )
            : null),
        ]),
      );
    });
  }
}

/// Two thin bars (left, right) of the output level after gain, −60 to 0 dBFS: neutral grey up to
/// −6 dBFS, amber above it behind a 2 px gap and a tick at −6; a clip shows a crossed circle and "Clip"
/// until clicked. Green and red are taken (next, on air). Data, not decoration: it updates with reduced
/// motion too.
class LevelMeter extends StatelessWidget {
  const LevelMeter({super.key, required this.show});
  final ShowController show;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    return LayoutBuilder(builder: (context, box) => Row(
      children: [
        Expanded(
          child: ValueListenableBuilder<(double, double)>(
            valueListenable: show.meter,
            builder: (context, m, _) => Semantics(
              label: s.level,
              value: '${m.$1.round()} dBFS, ${m.$2.round()} dBFS',
              child: CustomPaint(
                size: const Size.fromHeight(10),
                painter: _MeterPainter(m.$1, m.$2, t.c.meter, t.c.meterHot, t.c.meterTrack, t.c.text3),
              ),
            ),
          ),
        ),
        ValueListenableBuilder<bool>(
          valueListenable: show.clip,
          builder: (context, clip, _) => !clip
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(left: MpSpace.s1),
                  child: MpButton(
                    icon: MpIcons.err, iconColor: t.c.err, large: true,
                    label: box.maxWidth < 144 * t.textScale ? null : s.clip,
                    kind: ButtonKind.quiet, tooltip: s.clipReset, semanticLabel: s.clipReset,
                    onPressed: () => show.clip.value = false,
                  ),
                ),
        ),
      ],
    ));
  }
}

class _MeterPainter extends CustomPainter {
  _MeterPainter(this.left, this.right, this.normal, this.hot, this.track, this.tick);
  final double left, right;
  final Color normal, hot, track, tick;

  static double at(double db) => ((db + 60) / 60).clamp(0.0, 1.0);

  @override
  void paint(Canvas canvas, Size size) {
    final split = at(-6) * size.width;
    if (split <= 1) return;
    const bar = 4.0;
    for (final (row, db) in [(0, left), (1, right)]) {
      final y = row * (bar + 2);
      final level = at(db) * size.width;
      canvas.drawRect(Rect.fromLTWH(0, y, size.width, bar), Paint()..color = track);
      canvas.drawRect(Rect.fromLTWH(0, y, level.clamp(0, split - 1), bar), Paint()..color = normal);
      if (level > split + 1) canvas.drawRect(Rect.fromLTWH(split + 1, y, level - split - 1, bar), Paint()..color = hot);
    }
    canvas.drawRect(Rect.fromLTWH(split - 0.5, 0, 1, size.height), Paint()..color = tick);
  }

  @override
  bool shouldRepaint(_MeterPainter old) => old.left != left || old.right != right ||
      old.normal != normal || old.hot != hot || old.track != track || old.tick != tick;
}
