import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart' show NumberFormat;

import '../api/client.dart' show Link;
import '../api/pb/api.pb.dart' show OutputState, ScreenInfo, SetupInfo;
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../state/show.dart';
import 'playlist_pane.dart' show Watch;

/// Live and Edit must describe the same cue even while the operator browses a
/// different card. A saved media replacement can differ from the file on air.
({String title, String? position, bool showTally})? confirmedCue(ShowController show, S s) {
  final a = show.air.value;
  if (!show.boothConnected || !a.active) return null;
  final service = show.onAirRundown;
  final source = service?.id ?? show.playlistId.value;
  final index = show.onAirItemFor(source);
  final card = index == null ? null : show.lib.value.playlist(source)?.items.elementAtOrNull(index);
  String scoped(String title) {
    final name = title.isEmpty ? s.onAir : title;
    return service != null && source != show.playlistId.value && service.name.trim().isNotEmpty
        ? '${service.name} · $name' : name;
  }
  final playing = a.playingMedia;
  final library = show.lib.value.presentations;
  // A background cue keeps the foreground. Its page number or latched clip
  // belongs to the previous card, not to the background just taken.
  if (card != null && card.hasMedia() && !card.media.standalone) {
    final name = itemLabel(card, library);
    return (title: scoped(name), position: s.background, showTally: true);
  }
  final title = card != null
      ? itemLabel(card.hasMedia() && playing != null ? playingItemOf(card, playing) : card, library)
      : playing != null ? playing.name
      : a.slide != null ? library[a.presentationId]?.name ?? ''
      : a.segmentOnAir ? s.segMedia : a.message != null ? s.message : a.background != null ? s.background
      : a.stageTimer ? s.liveStageTimer : a.stageAfterClear ? s.stageOnly : a.audio != null ? s.audio : s.props;
  // A laptop has no slides: its state shows beside its card.
  if (card != null && card.hasLaptop()) return (title: scoped(title), position: null, showTally: true);
  final number = a.slide;
  final ref = show.onAirSlide;
  final part = ref?.reading;
  final deck = show.deckPage.value;
  final local = ref?.deckPosition;
  final step = local?.step;
  // A single-page card or an automatic segment has no speaker remote,
  // but the projector still shows original page numbers, not cue indices.
  final remote = deck != null && deck.presentation == a.presentationId && deck.index == number;
  final page = remote ? deck.page : local?.page;
  final pages = remote ? deck.pages : local == null ? null : ref?.lastDeckPage;
  final position = number == null ? null
      : page != null
          ? [pages != null && pages >= page ? s.slideOf(page, pages) : s.slideNumber(page),
             if (step != null) '${s.deckStepName} $step'].join(' · ')
      : part != null
      ? s.readingPosition(part.page, part.part, ref!.group.slides.length)
      : a.slides > number ? s.slideOf(number + 1, a.slides) : s.slideNumber(number + 1);
  // Stage messages, segment music and timers can survive a slide clear.
  // Name the remaining layer without suggesting the card is still live.
  return (title: scoped(title), position: position,
      showTally: card != null || playing != null || number != null && a.presentationId.isNotEmpty);
}

/// Preview-only destinations have no output to hide.
List<ScreenInfo> liveOutputs(Lib lib, SetupInfo? setup) {
  final local = setup?.screensInUse.where((screen) => screen.output == 'none').map((screen) => screen.id).toSet() ?? const <String>{};
  return [for (final screen in lib.contentScreens) if (!local.contains(screen.id)) screen];
}

/// Match the booth's built-in preset for a stream, keeping the operator's spelling on screen.
bool isBroadcastOutput(String id, String name) => name.toLowerCase() == 'broadcast' || id.toLowerCase() == 'broadcast';

/// Use the same audience preference in the program monitor and the Stage editors.
ScreenInfo? preferredAudience(Iterable<ScreenInfo> screens) {
  final audience = screens.where((x) => !x.stage);
  return audience.where((x) => x.name == 'Screen').firstOrNull ??
      audience.where((x) => !x.alpha && !isBroadcastOutput(x.id, x.name)).firstOrNull ?? audience.firstOrNull;
}

String liveOutputName(S s, ScreenInfo screen) => screenLabel(s, screen.name);

/// The name that an operator reads. Setup names the first screens "Screen", "Stage Screen" and "Broadcast".
/// A name that the church typed stays as it is.
String screenLabel(S s, String name) => switch (name) {
  'Screen' => s.screenAudience,
  'Stage Screen' => s.screenStage,
  'Broadcast' => s.screenBroadcast,
  _ => name,
};

/// What an NDI screen reports, in one quiet line: "vMix PGM", "vMix PVW", "1 receiver", or "No
/// receiver". Preserve the receiver status during a sender warning. Display outputs report nothing.
class TallyLabel extends StatelessWidget {
  const TallyLabel(this.state, {super.key, this.compact = false});
  final OutputState? state;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final o = state;
    if (o == null) return const SizedBox.shrink();
    final missing = !o.receiving;
    final text = missing ? s.noReceiver : o.program ? s.vmixPgm : o.preview ? s.vmixPvw : s.receivers(o.receivers);
    final interrupted = o.interrupted;
    final warning = missing || interrupted;
    // The booth uses the mixer's PGM/PVW shorthand. Tally gives the bus,
    // not the identity of the receiving application.
    final status = o.receiverText(s);
    final details = !interrupted ? status : [
      o.receiverDetails(s),
      o.audioGap ? s.healthOutputGapHint : s.healthOutputVideoHint,
    ].join('\n');
    if (compact) {
      return MpTooltip(message: details, excludeFromSemantics: true, child: Semantics(label: details, child: ExcludeSemantics(child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          MpIcon(warning ? MpIcons.warn : MpIcons.broadcast, size: 12, color: warning ? t.c.warn : t.c.text2),
          // "0" next to a warning reads as nothing wrong. The tooltip names the problem.
          if (!missing) ...[
            const SizedBox(width: MpSpace.sMinus1),
            Flexible(child: Text(o.program ? 'PGM' : o.preview ? 'PVW' : '${o.receivers}', style: t.caption, maxLines: 1, overflow: TextOverflow.ellipsis)),
          ],
        ],
      ))));
    }
    if (warning) {
      final label = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          MpIcon(MpIcons.warn, color: t.c.warn),
          const SizedBox(width: MpSpace.s0),
          Flexible(child: Text(text, style: t.caption.copyWith(color: t.c.text1), maxLines: 1, overflow: TextOverflow.ellipsis)),
        ],
      );
      if (missing) return label;
      return MpTooltip(message: details, excludeFromSemantics: true, child: Semantics(label: details, excludeSemantics: true, child: label));
    }
    final label = Text(text, semanticsLabel: status, style: t.caption, maxLines: 1, overflow: TextOverflow.ellipsis);
    return o.program || o.preview ? MpTooltip(message: status, child: label) : label;
  }
}

extension ReceiverState on OutputState {
  bool get receiving => receivers > 0 || program || preview;
  String receiverName(S s, Lib library) {
    final screen = library.screens.where((x) => x.id == screenId).firstOrNull;
    return screen == null ? screenId : liveOutputName(s, screen);
  }
  bool get audioGap => receiving && recentAudioGap != 0;
  int get gapMillis => (recentAudioGap.toInt() + 47) ~/ 48;
  bool get videoDelay => receiving && videoOverrunPermille > 0;
  bool get interrupted => audioGap || videoDelay;

  String receiverText(S s) => !receiving ? s.noReceiver : program ? s.receiverLive : preview ? s.receiverPreview : s.receivers(receivers);

  String receiverDetails(S s) => [
    receiverText(s),
    if (audioGap) s.receiverGap(gapMillis.toString()),
    if (videoDelay) s.receiverVideoLoss(NumberFormat('0.#', s.localeName).format(videoOverrunPermille / 10)),
  ].join('\n');
}

/// The screens that a service uses. The BG Only output of an old import stays in telemetry only.
List<OutputState> outputsInUse(ShowController show) => [
  for (final o in show.outputs.value)
    if (show.lib.value.screens.where((x) => x.id == o.screenId).firstOrNull?.name != 'BG Only') o,
];

/// The same network status is available from a Live monitor and from Readiness.
/// An unused feed has no receiver. Only the core can tell if this affects the score.
class ReceiverStatus extends StatefulWidget {
  const ReceiverStatus({super.key, required this.show, this.screenId, this.steady = false});

  /// Keeps the room for the advice, so the actions below never move when a receiver comes or goes.
  final bool steady;
  final ShowController show;
  final String? screenId;

  @override
  State<ReceiverStatus> createState() => _ReceiverStatusState();
}

class _ReceiverStatusState extends State<ReceiverStatus> {
  late bool _expanded = widget.screenId != null;

  @override
  Widget build(BuildContext context) {
    final c = widget.show;
    final s = S.of(context);
    final t = MpTheme.of(context);
    return Watch([c.outputs, c.lib, c.core.link], (context) {
      final outputs = outputsInUse(c);
      if (outputs.isEmpty) return const SizedBox.shrink();
      final online = c.core.link.value == Link.ok || c.core.link.value == Link.slow;
      String name(OutputState o) => o.receiverName(s, c.lib.value);
      final missing = outputs.where((x) => !x.receiving);
      final audio = outputs.where((o) => o.audioGap);
      final video = outputs.where((o) => o.videoDelay);
      final warning = !online || audio.isNotEmpty || video.isNotEmpty || missing.isNotEmpty;
      final status = !online ? s.planNdiUnknown : [
        if (audio.isNotEmpty) s.healthOutputGap(audio.map(name).join(', ')),
        if (video.isNotEmpty) s.healthOutputVideo(video.map(name).join(', ')),
        if (missing.isNotEmpty) s.planNdiMissing(missing.map(name).join(', ')),
        if (!warning && missing.isEmpty) s.planNdiReady(outputs.length),
      ].join('\n');
      final row = Row(children: [
        MpIcon(warning ? MpIcons.warn : MpIcons.broadcast, color: warning ? t.c.warn : t.c.text2),
        const SizedBox(width: MpSpace.s1),
        Expanded(child: Text(_expanded && online ? s.receiverPanel : status, style: t.body,
          maxLines: online ? 3 : null, overflow: TextOverflow.ellipsis)),
        if (online) ...[
          const SizedBox(width: MpSpace.s1),
          MpDisclosureIcon(open: _expanded, color: t.c.text2),
        ],
      ]);
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: MpSpace.s2, vertical: MpSpace.s0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (!online) Padding(padding: const EdgeInsets.all(MpSpace.s1), child: row)
          else Semantics(
            expanded: _expanded,
            child: Pressable(
              onPressed: () => setState(() => _expanded = !_expanded),
              builder: (context, state) => FocusRing(
                show: state.focused,
                child: Container(
                  constraints: BoxConstraints(minHeight: t.height(40)),
                  padding: const EdgeInsets.all(MpSpace.s1),
                  decoration: BoxDecoration(
                    color: state.pressed ? t.c.bgControlPress : state.hovered ? t.c.bgControlHover : null,
                    borderRadius: BorderRadius.circular(MpRadius.control),
                  ),
                  child: row,
                ),
              ),
            ),
          ),
          if (online) MpReveal(visible: _expanded, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final o in [...outputs.where((x) => x.screenId == widget.screenId), ...outputs.where((x) => x.screenId != widget.screenId)])
              Container(
                padding: const EdgeInsets.all(MpSpace.s1),
                decoration: BoxDecoration(
                  color: o.screenId == widget.screenId ? t.c.select : null,
                  borderRadius: BorderRadius.circular(MpRadius.control),
                ),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (!o.receiving || o.interrupted) MpIcon(MpIcons.warn, color: t.c.warn)
                  else MpIcon(MpIcons.check, color: t.c.next),
                  const SizedBox(width: MpSpace.s1),
                  Expanded(child: Text(name(o), style: t.label)),
                  const SizedBox(width: MpSpace.s2),
                  Expanded(child: Semantics(liveRegion: !o.videoDelay, child: Text(
                    o.receiverDetails(s),
                    textAlign: TextAlign.right, style: t.body,
                  ))),
                ]),
              ),
          ])),
          if (online && (missing.isNotEmpty || widget.steady))
            Padding(
              padding: const EdgeInsets.fromLTRB(MpSpace.s5, 0, MpSpace.s1, MpSpace.s1),
              child: Visibility(visible: missing.isNotEmpty, maintainSize: true, maintainAnimation: true, maintainState: true,
                child: Text(s.receiverMissingHelp, style: t.caption)),
            ),
        ]),
      );
    });
  }
}
