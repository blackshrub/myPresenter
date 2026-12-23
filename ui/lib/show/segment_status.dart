import 'package:flutter/widgets.dart';

import '../api/client.dart' show Link;
import '../api/pb/api.pb.dart' hide Align, Image;
import '../design/icons.dart';
import '../design/theme.dart';
import '../l10n/strings.dart';
import '../state/show.dart';
import 'media_preview.dart';

enum SegmentPart {
  sequence(MpIcons.play), music(MpIcons.song), timer(MpIcons.timer),
  logo(MpIcons.image), background(MpIcons.layers);

  const SegmentPart(this.icon);
  final MpIcons icon;
}

typedef SegmentFeature = ({SegmentPart part, String label, bool warning});

String _musicStatus(S s, SegmentState state, {bool pausedOnCard = false}) {
  if (state.musicFailed) return s.segMusicError;
  if (!state.musicActive) return s.segMusicStopped;
  if (state.musicPaused) return pausedOnCard ? s.segPausedOnCard : s.segDucked;
  if (state.media.hasMusicVolumePercent() && state.media.musicVolumePercent == 0) return s.segMusicMuted;
  if (!state.musicReady) return s.segMusicStarting;
  final count = state.media.musicTracks.length;
  if (count > 1 && state.trackIndex < count) return '${s.segMusicPlaying} · ${state.trackIndex + 1}/$count';
  return s.segMusicPlaying;
}

String _filename(String path) => path.split(RegExp(r'[/\\]')).last;

/// A YouTube track shows the title saved with it, a file its name.
String trackName(SegmentMedia media, String path) => media.musicTitles[path] ?? _filename(path);

String? segmentTrackName(SegmentState state) {
  final path = state.media.musicTracks.elementAtOrNull(state.trackIndex);
  return path == null ? null : trackName(state.media, path);
}

List<SegmentFeature> segmentFeatures(S s, ShowController show, SegmentMedia saved,
    {SegmentState? live, bool editing = false, bool template = false}) {
  final media = live?.media ?? saved;
  final features = <SegmentFeature>[];
  void add(SegmentPart part, String label, {bool warning = false}) =>
      features.add((part: part, label: label, warning: warning));
  if (live != null && live.countdownVisible) {
    final timer = live.countdown;
    final remaining = timer.remaining.ceil();
    add(SegmentPart.timer, remaining <= 0 ? s.segTimerDone : clipTime(remaining * 1000).padLeft(5, '0'),
      warning: remaining > 0 && !timer.running);
  } else if (live != null && live.countdownHidden) {
    final left = live.countdown.remaining.ceil();
    final value = left <= 0 ? s.segTimerDone : clipTime(left * 1000).padLeft(5, '0');
    add(SegmentPart.timer, '${s.segHiddenTimer} · $value', warning: left > 0 && !live.countdown.running);
  } else if (live != null && !editing && media.countdown.followServiceStart && !media.countdown.hasTargetMinute()) {
    add(SegmentPart.timer, s.segClockMissing, warning: true);
  } else if ((live == null || editing) && saved.hasCountdown()) {
    final clock = saved.countdown;
    final missing = clock.followServiceStart && !clock.hasTargetMinute();
    if (missing) {
      add(SegmentPart.timer, template ? s.segServiceStart : s.segClockMissing, warning: !template);
    } else if (live?.media.hasCountdown() == true) {
      add(SegmentPart.timer, live!.hasCountdown() ? s.segTimerDone : s.segHiddenTimer);
    } else {
      add(SegmentPart.timer, segmentTimerLabel(s, clock));
    }
  }
  // A stored interval is not an active rule. A timed segment can be
  // holding one specific card, or waiting on its last slide.
  final rule = editing ? saved : media;
  final timing = [
    if (live?.paused == true) s.segAdvancePaused
    else if (live?.repeatingCard == true) s.segLoopCard
    else if (!editing && live?.advancing == true && !rule.advance)
      show.air.value.playingMedia != null ? s.segVideoNext : s.segAutoAdvance
    else if (rule.advance && live != null && !editing && !live.advancing && show.air.value.slide != null)
      s.segAutoHold
    else if (rule.advance && (editing || live == null || live.advancing)) ...[
      s.segAutoAdvance,
      if (editing) s.clipSeconds(segmentSeconds(rule).toString()),
    ],
    if (rule.advance && rule.repeat && (editing || live == null || show.air.value.slide != null)) s.segRepeating,
  ];
  if (timing.isNotEmpty) add(SegmentPart.sequence, timing.join(' · '), warning: live?.paused == true);
  if (live != null && (live.musicActive || live.musicFailed || media.musicTracks.isNotEmpty)) {
    add(SegmentPart.music, _musicStatus(s, live, pausedOnCard: show.air.value.playingMedia?.playback.pauseMusic == true),
      warning: live.musicFailed);
  } else if ((live == null || editing) && saved.musicTracks.isNotEmpty) {
    add(SegmentPart.music, saved.hasMusicVolumePercent() && saved.musicVolumePercent == 0
        ? s.segMusicMuted : saved.musicTracks.length == 1 ? s.segMusic : s.segMusicCount(saved.musicTracks.length));
  }
  if (live?.logoFailed == true) {
    add(SegmentPart.logo, s.segLogoError, warning: true);
  } else if (live?.logoVisible == true || (live == null || editing) && saved.hasLogo()) {
    add(SegmentPart.logo, s.segLogo);
  }
  if (live?.backgroundVisible == true || (live == null || editing) && saved.backgroundPath.isNotEmpty) {
    add(SegmentPart.background, s.background);
  }
  return features;
}

/// Keep the high-frequency updates inside the current header. A saved position
/// and the previous visit's media after Clear are not evidence of playback.
class EditSegmentStatus extends StatelessWidget {
  const EditSegmentStatus({super.key, required this.show, required this.segment, required this.current,
    required this.builder, required this.template});
  final ShowController show;
  final Segment? segment;
  final bool current, template;
  final Widget Function(List<SegmentFeature>, SegmentState?) builder;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final group = segment;
    if (group == null) return builder(const [], null);
    Widget header(SegmentState? live) =>
        builder(segmentFeatures(s, show, group.media, live: live, editing: true, template: template), live);
    final link = show.core.link.value;
    if (!current || link == Link.lost || link == Link.connecting ||
        show.air.value.slide == null && !show.air.value.segmentOnAir) {
      return header(null);
    }
    return ValueListenableBuilder(
      valueListenable: show.liveSegment,
      builder: (_, state, _) => header(state != null && state.rundownId == show.playlistId.value &&
          state.segmentId == group.id ? state : null),
    );
  }
}

/// Read-only details. Audio is never opened and posters are requested only
/// when the tooltip actually appears.
class SegmentPeek extends StatelessWidget {
  const SegmentPeek({super.key, required this.show, required this.saved, required this.feature, this.live});
  final ShowController show;
  final SegmentMedia saved;
  final SegmentFeature feature;
  final SegmentState? live;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final state = live;
    final part = feature.part;
    final active = switch (part) {
      SegmentPart.timer => state != null && (state.countdownVisible || state.countdownHidden),
      SegmentPart.music => state != null && state.media.musicTracks.isNotEmpty,
      SegmentPart.logo => state?.logoVisible == true,
      SegmentPart.background => state?.backgroundVisible == true,
      SegmentPart.sequence => state != null && (state.advancing || state.paused),
    };
    final media = active ? state!.media : saved;
    final path = switch (part) {
      SegmentPart.logo => media.logo.path,
      SegmentPart.background => media.backgroundPath,
      _ => '',
    };
    final index = active ? state!.trackIndex : 0;
    final tracks = media.musicTracks;
    final timer = media.countdown;
    final title = part == SegmentPart.timer && active && state!.countdown.remaining > 0
        ? '${state.countdown.running ? s.segTimer : s.segTimerStopped} · ${feature.label}' : feature.label;
    final details = switch (part) {
      SegmentPart.music => [
        if (tracks.elementAtOrNull(index) case final path?) trackName(media, path),
        if (tracks.isNotEmpty) [
          if (tracks.length > 1 && index < tracks.length) s.segTrackLabel(index + 1, tracks.length),
          s.segVolumeLabel(media.hasMusicVolumePercent() ? media.musicVolumePercent : 100),
        ].join(' · '),
        if (tracks.isNotEmpty && !media.playMusicOnce) s.segPlayTracks,
        if (tracks.length > 1 && media.musicShuffle) s.segMusicShuffle,
      ],
      SegmentPart.sequence => [
        if (media.advance) s.segSlideTimed(segmentSeconds(media).toString()),
        if (media.advance) media.repeat ? s.segWrapHint : s.segStopHint,
      ],
      SegmentPart.timer => [
        if (state != null && saved.hasCountdown()) '${s.segMediaSaved} · ${segmentTimerLabel(s, saved.countdown)}',
        if (timer.label.isNotEmpty) timer.label,
        if (timer.followServiceStart) s.segServiceStart
        else if (timer.hasTargetMinute()) s.segClockHelp
        else if (!active && timer.label.isEmpty) s.segFirstCard,
        if (timer.finishText.isNotEmpty) '${s.segAtZero} · ${timer.finishText}',
      ],
      _ => [if (path.isNotEmpty) _filename(path)],
    };
    return Container(
      width: 238 * t.textScale,
      padding: const EdgeInsets.symmetric(vertical: MpSpace.s0),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          MpIcon(part.icon, color: feature.warning ? t.c.warn : t.c.text2),
          const SizedBox(width: MpSpace.s1),
          Expanded(child: Text(title, style: t.bodyStrong, maxLines: 2, overflow: TextOverflow.ellipsis)),
        ]),
        if (path.isNotEmpty) Padding(
          padding: const EdgeInsets.only(top: MpSpace.s1),
          child: SizedBox(height: 122, width: double.infinity,
            child: MediaPreview(core: show.core, path: path, fill: false, label: title,
              retry: false, composite: part == SegmentPart.logo)),
        ),
        for (final line in details) Padding(
          padding: const EdgeInsets.only(top: MpSpace.s0),
          child: Text(line, style: t.caption.copyWith(color: t.c.text2), maxLines: 2, overflow: TextOverflow.ellipsis),
        ),
      ]),
    );
  }
}
