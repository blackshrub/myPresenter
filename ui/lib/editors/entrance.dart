import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/widgets.dart';

import '../api/pb/api.pb.dart' show Entrance, LookInfo, RevealDirection, AfterMotion, MotionAmount, TextMotion;
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../settings/fields.dart';

String entranceName(S s, Entrance? effect) => switch (effect) {
  Entrance.ENTRANCE_FADE => s.scrEntranceFade,
  Entrance.ENTRANCE_RISE => s.scrEntranceRise,
  Entrance.ENTRANCE_LINES => s.scrEntranceLines,
  Entrance.ENTRANCE_WORDS => s.scrEntranceWords,
  Entrance.ENTRANCE_CHARACTERS => s.scrEntranceCharacters,
  Entrance.ENTRANCE_FOCUS_CHARACTERS => s.motionFocusLetters,
  Entrance.ENTRANCE_FOCUS_WORDS => s.motionFocusWords,
  Entrance.ENTRANCE_POP_WORDS => s.motionPopWords,
  Entrance.ENTRANCE_WAVE_CHARACTERS => s.motionWaveLetters,
  Entrance.ENTRANCE_SLIDE_LINES => s.motionSlideLines,
  Entrance.ENTRANCE_ZOOM_LINES => s.motionZoomLines,
  Entrance.ENTRANCE_LIGHT_SWEEP => s.motionLightSweep,
  Entrance.ENTRANCE_UNVEIL_LINES => s.motionUnveilLines,
  Entrance.ENTRANCE_CURTAIN_LINES => s.motionCurtainLines,
  Entrance.ENTRANCE_GATHER_LINES => s.motionGatherLines,
  Entrance.ENTRANCE_CASCADE_LETTERS => s.motionCascadeLetters,
  Entrance.ENTRANCE_SWING_WORDS => s.motionSwingWords,
  Entrance.ENTRANCE_BOUNCE_WORDS => s.motionBounceWords,
  Entrance.ENTRANCE_FOLD_WORDS => s.motionFoldWords,
  Entrance.ENTRANCE_SCATTER_LETTERS => s.motionScatterLetters,
  Entrance.ENTRANCE_ELASTIC_LINES => s.motionElasticLines,
  Entrance.ENTRANCE_CAROUSEL => s.motionCarousel,
  Entrance.ENTRANCE_OFF => s.scrEntranceOff,
  _ => s.scrEntranceNone,
};

String orderName(S s, RevealDirection v) => switch (v) {
  RevealDirection.REVEAL_DIRECTION_CENTER => s.scrEntranceCenter,
  RevealDirection.REVEAL_DIRECTION_END => s.scrEntranceEnd,
  _ => s.scrEntranceStart,
};

String motionName(S s, AfterMotion v) => switch (v) {
  AfterMotion.AFTER_MOTION_GROW => s.scrEntranceGrow,
  AfterMotion.AFTER_MOTION_SHRINK => s.scrEntranceShrink,
  AfterMotion.AFTER_MOTION_UP => s.scrEntranceUp,
  AfterMotion.AFTER_MOTION_DOWN => s.scrEntranceDown,
  _ => s.scrEntranceStill,
};

String amountName(S s, MotionAmount v) => switch (v) {
  MotionAmount.MOTION_AMOUNT_STANDARD => s.scrEntranceStandard,
  MotionAmount.MOTION_AMOUNT_DRAMATIC => s.scrEntranceDramatic,
  _ => s.scrEntranceSubtle,
};

const _effects = [
  Entrance.ENTRANCE_FOCUS_CHARACTERS,
  Entrance.ENTRANCE_FOCUS_WORDS,
  Entrance.ENTRANCE_POP_WORDS,
  Entrance.ENTRANCE_WAVE_CHARACTERS,
  Entrance.ENTRANCE_SLIDE_LINES,
  Entrance.ENTRANCE_ZOOM_LINES,
  Entrance.ENTRANCE_LIGHT_SWEEP,
  Entrance.ENTRANCE_UNVEIL_LINES,
  Entrance.ENTRANCE_CURTAIN_LINES,
  Entrance.ENTRANCE_GATHER_LINES,
  Entrance.ENTRANCE_CASCADE_LETTERS,
  Entrance.ENTRANCE_SWING_WORDS,
  Entrance.ENTRANCE_BOUNCE_WORDS,
  Entrance.ENTRANCE_FOLD_WORDS,
  Entrance.ENTRANCE_SCATTER_LETTERS,
  Entrance.ENTRANCE_ELASTIC_LINES,
];

bool _split(Entrance effect) =>
    _effects.contains(effect) ||
    effect == Entrance.ENTRANCE_LINES ||
    effect == Entrance.ENTRANCE_WORDS ||
    effect == Entrance.ENTRANCE_CHARACTERS;

// A mood is a shortcut, not a second setting that can go stale after manual edits.
typedef _Mood = (String, Entrance, int, RevealDirection);

List<_Mood> _moods(S s) {
  const start = RevealDirection.REVEAL_DIRECTION_START;
  const center = RevealDirection.REVEAL_DIRECTION_CENTER;
  return [
    (s.motionReflective, Entrance.ENTRANCE_FOCUS_CHARACTERS, 1800, start),
    (s.motionPeaceful, Entrance.ENTRANCE_FOCUS_WORDS, 1280, start),
    (s.motionReverent, Entrance.ENTRANCE_ZOOM_LINES, 1100, start),
    (s.motionGentle, Entrance.ENTRANCE_FADE, 650, start),
    (s.motionMajestic, Entrance.ENTRANCE_RISE, 950, start),
    (s.motionPrayer, Entrance.ENTRANCE_WORDS, 1440, start),
    (s.motionRadiant, Entrance.ENTRANCE_LIGHT_SWEEP, 1640, start),
    (s.motionHopeful, Entrance.ENTRANCE_UNVEIL_LINES, 1220, start),
    (s.motionDawn, Entrance.ENTRANCE_CURTAIN_LINES, 1050, start),
    (s.motionSpacious, Entrance.ENTRANCE_GATHER_LINES, 1480, start),
    (s.motionRain, Entrance.ENTRANCE_CASCADE_LETTERS, 1350, start),
    (s.motionJoyful, Entrance.ENTRANCE_POP_WORDS, 480, start),
    (s.motionCelebration, Entrance.ENTRANCE_WAVE_CHARACTERS, 620, center),
    (s.motionDynamic, Entrance.ENTRANCE_SLIDE_LINES, 440, start),
    (s.motionBold, Entrance.ENTRANCE_LINES, 340, start),
    (s.motionBright, Entrance.ENTRANCE_CHARACTERS, 540, center),
    (s.motionPlayful, Entrance.ENTRANCE_SWING_WORDS, 660, start),
    (s.motionGroove, Entrance.ENTRANCE_BOUNCE_WORDS, 580, start),
    (s.motionConfident, Entrance.ENTRANCE_FOLD_WORDS, 530, center),
    (s.motionSparkle, Entrance.ENTRANCE_SCATTER_LETTERS, 760, center),
    (s.motionTriumphant, Entrance.ENTRANCE_ELASTIC_LINES, 520, start),
  ];
}

int _duration(LookInfo look) => look.entranceDurationMs > 0
    ? look.entranceDurationMs.clamp(100, 10000)
    : _split(look.entrance)
    ? 1440
    : look.entrance == Entrance.ENTRANCE_CAROUSEL
    ? 900 // ROLL_SECS in core/src/show/carousel.rs
    : 250;

/// Percent, for the lyrics above and below. The default is AROUND in core/src/show/carousel.rs.
int _around(LookInfo look) => look.hasAroundOpacity() ? look.aroundOpacity.clamp(0, 100) : 35;

String entranceSeconds(S s, int ms) {
  final value = (ms / 1000).toString().replaceFirst(RegExp(r'\.0$'), '');
  return s.localeName.startsWith('id') ? value.replaceFirst('.', ',') : value;
}

TextMotion screenMotion(LookInfo shared, {bool adaptive = false}) => TextMotion(
  entrance: shared.entrance,
  durationMs: shared.entranceDurationMs,
  direction: shared.revealDirection,
  after: shared.afterMotion,
  amount: shared.motionAmount,
  adaptive: adaptive,
  aroundOpacity: shared.hasAroundOpacity() ? shared.aroundOpacity : null,
);

LookInfo motionSample(TextMotion m) => LookInfo(
  entrance: m.entrance,
  entranceDurationMs: m.durationMs,
  revealDirection: m.direction,
  afterMotion: m.after,
  motionAmount: m.amount,
  aroundOpacity: m.hasAroundOpacity() ? m.aroundOpacity : null,
);

/// A local sample of the timing, using the current words. The canvas stays at the
/// final frame for positioning. Previewing never sends a cue or saves a draft.
class EntranceField extends StatefulWidget {
  const EntranceField({
    super.key,
    required this.look,
    required this.onChanged,
    required this.grouped,
    required this.sample,
    this.moods = false,
    this.dynamicSong = false,
    this.stage = false,
    this.carousel = false,
    this.alone = false,
    this.around,
    this.follow,
    this.fromMood = false,
    this.songMoods,
    this.fixedParent,
    this.lyricPreset = false,
    this.lyricCard = false,
    this.inherited,
    this.compare,
    this.adaptive = false,
    this.onAdaptive,
  });

  final LookInfo look;
  final LookInfo? inherited;
  final LookInfo? compare;
  final bool adaptive;
  final ValueChanged<bool>? onAdaptive;
  final ValueChanged<void Function(LookInfo)>? onChanged;
  final bool grouped, lyricPreset, lyricCard, moods, stage, dynamicSong;
  /// The booth can scroll lyrics on this screen. [alone]: a camera feed, one lyric at a time.
  final bool carousel, alone;
  /// The last line sung before [sample] and the first line after it, for the vertical scroll.
  final (String, String)? around;
  final String? follow;
  final bool fromMood;
  final LookInfo? fixedParent;
  final ChoiceMenu<int>? songMoods;
  final String sample;

  bool get inherits => lyricCard && look.entrance == Entrance.ENTRANCE_NONE;
  LookInfo get resolved => inherits ? inherited ?? look : look;
  Entrance get effect => resolved.entrance;
  bool get enabled => effect != Entrance.ENTRANCE_NONE && effect != Entrance.ENTRANCE_OFF;
  // The column moves as one: no order, no later movement, the same time for every lyric.
  bool get scrolls => effect == Entrance.ENTRANCE_CAROUSEL;
  bool get drifts => enabled && !stage && !scrolls && resolved.afterMotion != AfterMotion.AFTER_MOTION_NONE;
  int get duration => adaptive && !scrolls
      ? _duration(resolved).clamp(100, (1800 - 12 * sample.runes.take(96).length).clamp(480, 1440))
      : _duration(resolved);
  int get total => duration + (drifts ? 8000 : 0);
  Object get timing => (effect, duration, resolved.revealDirection, resolved.afterMotion, resolved.motionAmount);

  @override
  State<EntranceField> createState() => _EntranceFieldState();
}

class _EntranceFieldState extends State<EntranceField> with SingleTickerProviderStateMixin {
  late final _animation = AnimationController(vsync: this, value: 1, animationBehavior: AnimationBehavior.preserve);
  bool _more = false;
  // Reveal new controls without moving a panel that already has room for them.
  void _revealOptions() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.enabled) return;
      Scrollable.ensureVisible(context, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
    });
  }

  void _play() {
    final other = widget.compare;
    final shared = other == null
        ? 0
        : _duration(other) + (other.afterMotion == AfterMotion.AFTER_MOTION_NONE ? 0 : 8000);
    final total = widget.total;
    _animation.duration = Duration(milliseconds: shared > total ? shared : total);
    _animation.forward(from: 0);
  }

  @override
  void didUpdateWidget(EntranceField oldWidget) {
    super.didUpdateWidget(oldWidget);
    final changed = oldWidget.timing != widget.timing;
    if (changed || oldWidget.sample != widget.sample) {
      _animation.value = 1;
      if (changed && widget.enabled && widget.onChanged != null && !MpTheme.of(context).reducedMotion) _play();
    }
    if (!widget.enabled || widget.inherits || widget.scrolls) _more = false;
    if (!widget.dynamicSong && (!oldWidget.enabled && widget.enabled || !oldWidget.drifts && widget.drifts && _more) &&
        widget.onChanged != null) {
      _revealOptions();
    }
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  // Older booths store the timing of a preset, without a song profile.
  ChoiceMenu<int> _presets(MpTheme t, S s) {
    final values = _moods(s);
    final current = values.indexWhere((m) => m.$2 == widget.effect && m.$3 == _duration(widget.resolved) &&
        m.$4 == widget.resolved.revealDirection && !widget.drifts);
    return ChoiceMenu<int>(
      label: s.songByMood,
      selected: current < 0 ? null : current,
      values: [for (final (i, m) in values.indexed) (i, m.$1)],
      tileBuilder: (i, name, highlighted, choose) {
        final m = values[i];
        return entranceTile(t, s, name, widget.sample, m.$2, i == current, highlighted, choose,
          timing: LookInfo(entrance: m.$2, entranceDurationMs: m.$3, revealDirection: m.$4));
      },
      onSelect: (i) => widget.onChanged?.call((l) {
        final m = values[i];
        l
          ..entrance = m.$2
          ..entranceDurationMs = m.$3
          ..revealDirection = m.$4
          ..clearAfterMotion()
          ..clearMotionAmount();
      }),
    );
  }

  Widget _songPicker(MpTheme t, S s, ChoiceMenu<Entrance> animations) {
    final moods = widget.songMoods ?? _presets(t, s);
    final byMood = widget.dynamicSong ? widget.fromMood : moods.selected != null;
    // Keep a single way back to the parent. A fixed parent belongs with the animations.
    final followFixed = widget.songMoods != null && widget.fixedParent != null;
    final profiles = [for (final entry in moods.values) if (!followFixed || entry.$1 != 0) entry];
    final selected = byMood ? moods.selected : animations.selected;
    final fixed = [for (final entry in animations.values)
      if (entry.$1 != Entrance.ENTRANCE_NONE || widget.songMoods == null || followFixed) entry];
    return ChoiceMenu<Object>(
      label: s.songChangeEntry,
      tooltip: s.songEntryTip,
      beside: true,
      selected: selected,
      selectedLabel: byMood ? moods.selectedLabel : animations.selectedLabel,
      values: [...profiles, ...fixed],
      group: (v) => v is int ? s.songByMood : s.songByAnimation,
      previewLabel: (name) {
        if (name == s.motionCarousel) return widget.alone ? s.motionCarouselAloneHint : s.motionCarouselHint;
        if (widget.songMoods != null && name != s.songDisable && profiles.any((e) => e.$2 == name)) {
          return s.songMoodHint(name);
        }
        return s.songEffectHint(name);
      },
      tileBuilder: (v, name, highlighted, choose) => v is int
          ? moods.tileBuilder!(v, name, highlighted, choose)
          : animations.tileBuilder!(v as Entrance, name, highlighted, choose),
      onSelect: widget.onChanged == null ? null : (v) {
        if (v is int) {
          moods.onSelect!(v);
        } else {
          animations.onSelect!(v as Entrance);
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final edit = widget.onChanged;
    final look = widget.look;
    final split = _split(widget.effect);
    final canInherit = widget.grouped && widget.lyricCard;
    final choice = ChoiceMenu<Entrance>(
      label: widget.dynamicSong ? s.songChangeEntry : widget.moods ? s.motionEffect : s.scrEntrance,
      tooltip: widget.dynamicSong ? s.songEntryTip : null,
      previewLabel: !widget.dynamicSong ? null : (name) => name != s.motionCarousel ? s.songEffectHint(name)
          : widget.alone ? s.motionCarouselAloneHint : s.motionCarouselHint,
      tileBuilder: !widget.moods ? null : (value, name, highlighted, choose) {
        final current = value == look.entrance && !widget.fromMood;
        final inherited = value == Entrance.ENTRANCE_NONE ? widget.fixedParent ?? widget.inherited : null;
        return entranceTile(t, s, name, widget.sample, inherited?.entrance ?? value, current,
          highlighted, choose, timing: current ? widget.resolved : inherited, alone: widget.alone, around: widget.around);
      },
      selected: look.entrance,
      searchable: widget.moods,
      beside: widget.moods,
      selectedLabel: !widget.inherits || !widget.enabled
          ? null
          : widget.fromMood
          ? '${s.songAuto} · ${entranceName(s, widget.effect)}'
          : widget.dynamicSong || widget.moods
          ? entranceName(s, widget.effect)
          : '${s.scrEntranceInherit} · ${entranceName(s, widget.effect)}',
      onSelect: edit == null
          ? null
          : (v) {
              if (v == look.entrance && !widget.fromMood) return;
              edit((l) {
                l.entrance = v;
                final scrolls = v == Entrance.ENTRANCE_CAROUSEL;
                if (scrolls || widget.scrolls) {
                  l..clearEntranceDurationMs()..clearRevealDirection()..clearAfterMotion()..clearMotionAmount()..clearAroundOpacity();
                }
                if (widget.dynamicSong && !scrolls && (!widget.enabled || widget.inherits || widget.scrolls)) {
                  final preset = _moods(s).where((m) => m.$2 == v).firstOrNull;
                  if (preset != null) l..entranceDurationMs = preset.$3..revealDirection = preset.$4;
                }
                // No animation can be the default for all lyrics too. Only no choice at all cannot.
                if (v == Entrance.ENTRANCE_NONE && !l.screens.any((row) => row.design.hasMotion())) l.clearLyricDefault();
              });
            },
      values: [
        (
          Entrance.ENTRANCE_NONE,
          canInherit
              ? widget.follow ?? s.scrEntranceInherit
              : widget.stage
              ? s.motionImmediate
              : s.scrEntranceNone,
        ),
        if (canInherit || look.entrance == Entrance.ENTRANCE_OFF) (Entrance.ENTRANCE_OFF, s.scrEntranceOff),
        for (final v in [
          if (widget.carousel || look.entrance == Entrance.ENTRANCE_CAROUSEL) Entrance.ENTRANCE_CAROUSEL,
          if (widget.moods) ..._effects,
          Entrance.ENTRANCE_FADE,
          Entrance.ENTRANCE_RISE,
          if (widget.grouped) ...[Entrance.ENTRANCE_LINES, Entrance.ENTRANCE_WORDS, Entrance.ENTRANCE_CHARACTERS],
        ])
          (v, entranceName(s, v)),
      ],
    );
    final seconds = entranceSeconds(s, _duration(widget.resolved));
    final menu = !widget.moods ? choice : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(s.songChangeEntry, style: t.label),
      const SizedBox(height: MpSpace.s0),
      if (widget.dynamicSong && widget.songMoods == null) choice else _songPicker(t, s, choice),
    ]);
    if (!widget.grouped) return menu;
    // Keep the menu mounted while a preview appears for a previously static lyric.
    if (!widget.enabled) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          menu,
          if (widget.compare != null) ...[
            const SizedBox(height: MpSpace.s0),
            _sample(t, s),
          ],
        ],
      );
    }
    final custom =
        look.entranceDurationMs != 0 ||
        look.revealDirection != RevealDirection.REVEAL_DIRECTION_START ||
        widget.drifts ||
        look.motionAmount != MotionAmount.MOTION_AMOUNT_SUBTLE;
    Widget detail(String label, String value) => Text.rich(TextSpan(
      text: '$label ',
      style: t.caption,
      children: [TextSpan(text: value, style: t.caption.copyWith(color: t.c.text1, fontWeight: FontWeight.w600))],
    ));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        menu,
        const SizedBox(height: MpSpace.s0),
        _sample(t, s),
        const SizedBox(height: MpSpace.s1),
        if (widget.inherits)
          Wrap(spacing: MpSpace.s2, runSpacing: MpSpace.s0, children: [
            detail(s.segFromDuration, s.clipSeconds(seconds)),
            if (widget.scrolls && !widget.alone) detail(s.motionAround, '${_around(widget.resolved)}%'),
            if (split) detail(s.scrEntranceOrder, orderName(s, widget.resolved.revealDirection)),
            if (widget.drifts) Text(motionName(s, widget.resolved.afterMotion), style: t.caption),
          ])
        else ...[
          Row(
            children: [
              Expanded(child: Text(s.scrEntranceDuration, style: t.body)),
              if (edit == null)
                Text(seconds, style: t.bodyStrong)
              else
                SizedBox(
                  width: 92,
                  child: CommitField(
                    name: s.scrEntranceDuration,
                    value: seconds,
                    check: numberIn(context, 0.1, 10),
                    onCommit: (v) {
                      final ms = (parseNumber(v) * 1000).round();
                      if (ms != _duration(look)) edit((l) => l.entranceDurationMs = ms);
                    },
                  ),
                ),
              const SizedBox(width: MpSpace.s0),
              MpButton(
                icon: MpIcons.reset,
                kind: ButtonKind.ghost,
                tooltip: s.entranceResetTip,
                onPressed: edit == null || !custom
                    ? null
                    : () => edit((l) {
                        l
                          ..clearEntranceDurationMs()
                          ..clearRevealDirection()
                          ..clearAfterMotion()
                          ..clearMotionAmount();
                      }),
              ),
            ],
          ),
          if (widget.scrolls && !widget.alone) ...[
            const SizedBox(height: MpSpace.s1),
            Row(children: [
              Expanded(child: Text('${s.motionAround} (%)', style: t.body)),
              const SizedBox(width: MpSpace.s1),
              if (edit == null)
                Text('${_around(look)}', style: t.bodyStrong)
              else
                SizedBox(width: 92, child: CommitField(
                  name: '${s.motionAround} (%)',
                  value: '${_around(look)}',
                  check: numberIn(context, 0, 100),
                  onCommit: (v) {
                    final percent = parseNumber(v).round();
                    if (percent != _around(look)) edit((l) => l.aroundOpacity = percent);
                  },
                )),
              const SizedBox(width: MpSpace.s0),
              MpButton(
                icon: MpIcons.reset,
                kind: ButtonKind.ghost,
                tooltip: s.motionAroundResetTip,
                onPressed: edit == null || !look.hasAroundOpacity() ? null : () => edit((l) => l.clearAroundOpacity()),
              ),
            ]),
          ],
          if (widget.lyricPreset)
            Padding(
              padding: const EdgeInsets.only(top: MpSpace.s0),
              child: MpSwitch(
                label: s.scrEntranceDefault,
                labelLines: 2,
                minHeight: 32,
                value: look.lyricDefault,
                onChanged: edit == null ? null : (v) => edit((l) => l.lyricDefault = v),
              ),
            ),
          if (!widget.scrolls && (!widget.stage || split || widget.onAdaptive != null))
            MpDisclosureRow(
              label: widget.stage
                  ? s.scrEntranceOrder
                  : split
                  ? s.scrEntranceMore
                  : s.scrEntranceAfter,
              open: _more,
              summary: !_more && widget.drifts ? motionName(s, look.afterMotion) : null,
              onPressed: () {
                setState(() => _more = !_more);
                if (_more) _revealOptions();
              },
            ),
          if (_more) ...[
            if (widget.compare != null) ...[
              ChoiceMenu<int>(
                label: s.motionStyle,
                selected: null,
                placeholder: s.motionStyle,
                values: const [
                  (0, 'Gentle'),
                  (1, 'Worship'),
                  (2, 'Contemporary'),
                  (3, 'Cinematic'),
                  (4, 'Celebration'),
                ],
                onSelect: edit == null
                    ? null
                    : (i) => edit((l) {
                        l
                          ..entrance = [
                            Entrance.ENTRANCE_FADE,
                            Entrance.ENTRANCE_WORDS,
                            Entrance.ENTRANCE_LINES,
                            Entrance.ENTRANCE_RISE,
                            Entrance.ENTRANCE_CHARACTERS,
                          ][i]
                          ..entranceDurationMs = [250, 1440, 560, 950, 1250][i]
                          ..afterMotion = i == 3 ? AfterMotion.AFTER_MOTION_GROW : AfterMotion.AFTER_MOTION_NONE
                          ..revealDirection = i == 4
                              ? RevealDirection.REVEAL_DIRECTION_CENTER
                              : RevealDirection.REVEAL_DIRECTION_START
                          ..clearMotionAmount();
                      }),
              ),
            ],
            if (widget.compare != null || widget.onAdaptive != null)
              MpSwitch(label: s.motionAdaptive, value: widget.adaptive, labelLines: 2, onChanged: widget.onAdaptive),
            if (split)
              _choice(t, s.scrEntranceOrder, look.revealDirection, [
                for (final v in RevealDirection.values) (v, orderName(s, v)),
              ], (l, v) => l.revealDirection = v),
            if (!widget.stage)
              _choice(t, s.scrEntranceAfter, look.afterMotion, [
                for (final v in AfterMotion.values) (v, motionName(s, v)),
              ], (l, v) => l.afterMotion = v),
            if (widget.drifts)
              _choice(t, s.scrEntranceAmount, look.motionAmount, [
                for (final v in MotionAmount.values) (v, amountName(s, v)),
              ], (l, v) => l.motionAmount = v),
          ],
        ],
      ],
    );
  }

  Widget _choice<T>(MpTheme t, String label, T selected, List<(T, String)> values, void Function(LookInfo, T) set) {
    final edit = widget.onChanged;
    return Padding(
      padding: const EdgeInsets.only(bottom: MpSpace.s0),
      child: Row(
        children: [
          Expanded(flex: 2, child: Text(label, style: t.caption)),
          const SizedBox(width: MpSpace.s1),
          Expanded(
            flex: 3,
            child: ChoiceMenu<T>(
              label: label,
              selected: selected,
              values: values,
              searchable: false,
              onSelect: edit == null
                  ? null
                  : (v) {
                      if (v != selected) edit((l) => set(l, v));
                    },
            ),
          ),
        ],
      ),
    );
  }

  Widget _sample(MpTheme t, S s) {
    final text = widget.sample.trim().isEmpty ? s.outputDefaultLine : widget.sample;
    final lines = text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).take(2);
    final second = widget.compare == null
        ? null
        : EntranceField(look: widget.compare!, onChanged: null, grouped: true, sample: text);
    final model = widget;
    final previewLength = second != null && second.total > model.total ? second.total : model.total;
    Widget preview(EntranceField model) {
      final units = [for (final line in lines) _units(line.characters.take(32).toString(), model.effect)];
      final count = units.expand((line) => line).where((part) => part.trim().isNotEmpty).length;
      return Expanded(
        child: ExcludeSemantics(
          child: RepaintBoundary(
            child: AnimatedBuilder(
              animation: _animation,
              builder: (context, _) {
                final elapsed = _animation.value * previewLength;
                final progress = !model.enabled ? 1.0 : (elapsed / model.duration).clamp(0.0, 1.0);
                final sample = _lines(t, units, count, progress, model);
                if (!model.drifts || progress < 1) return sample;
                final v = ((elapsed - model.duration) / 8000).clamp(0.0, 1.0);
                final amount = v * v * (3 - 2 * v) * [0.02, 0.04, 0.07][model.resolved.motionAmount.value];
                return switch (model.resolved.afterMotion) {
                  AfterMotion.AFTER_MOTION_GROW => Transform.scale(scale: 1 + amount, child: sample),
                  AfterMotion.AFTER_MOTION_SHRINK => Transform.scale(scale: 1 - amount, child: sample),
                  AfterMotion.AFTER_MOTION_UP => Transform.translate(offset: Offset(0, -100 * amount), child: sample),
                  AfterMotion.AFTER_MOTION_DOWN => Transform.translate(offset: Offset(0, 100 * amount), child: sample),
                  _ => sample,
                };
              },
            ),
          ),
        ),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(color: t.c.bgBase, borderRadius: BorderRadius.circular(MpRadius.control)),
      child: Padding(
        padding: const EdgeInsets.all(MpSpace.s1),
        child: Row(
          children: [
            if (second != null) ...[
              Expanded(
                child: Column(
                  children: [
                    Text(s.motionSharedPreview, style: t.caption),
                    Row(children: [preview(second)]),
                  ],
                ),
              ),
              const SizedBox(width: MpSpace.s1),
              Expanded(
                child: Column(
                  children: [
                    Text(s.motionHere, style: t.caption),
                    Row(children: [preview(widget)]),
                  ],
                ),
              ),
            ] else
              preview(model),
            const SizedBox(width: MpSpace.s1),
            MpButton(icon: MpIcons.play, tooltip: s.entrancePreviewTip, kind: ButtonKind.ghost, onPressed: _play),
          ],
        ),
      ),
    );
  }

  // The same spring, sizes and places as core/src/show/carousel.rs.
  static Widget _column(MpTheme t, List<List<String>> units, double progress, EntranceField model) {
    final x = 9.2 * progress;
    final at = progress >= 1 ? 2.0 : 2 - (1 + x) * math.exp(-x);
    final em = t.bodyStrong.fontSize ?? 14;
    final dim = _around(model.resolved) / 100;
    String short(String line) => line.trim().characters.take(32).toString();
    final lines = switch (model.around) {
      (final before, final after) => ['', short(before), units.first.join(), short(after)],
      null => [for (var i = 0; i < 4; i++) units[i % units.length].join()],
    };
    return SizedBox(height: 4 * em, child: ClipRect(child: Stack(alignment: Alignment.center, children: [
      for (var i = 0; i < 4; i++)
        if ((i - at).abs() case final away when away < (model.alone ? 1 : 1.6))
          Transform.translate(offset: Offset(0, (i - at) * 1.45 * em), child: Transform.scale(
            scale: model.alone ? 1 : 1 - .35 * math.min(away, 1),
            child: FittedBox(fit: BoxFit.scaleDown, child: Text(lines[i], style: t.bodyStrong.copyWith(
              color: t.c.text1.withValues(alpha: model.alone ? 1 - away : away < 1 ? 1 - (1 - dim) * away : dim * (1.6 - away) / .6)))))),
    ])));
  }

  static Widget _lines(MpTheme t, List<List<String>> units, int count, double progress, EntranceField model) {
    if (model.scrolls && units.isNotEmpty) return _column(t, units, progress, model);
    var index = 0;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (final line in units)
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final part in line)
                  _unit(t, part, part.trim().isEmpty ? 0 : index++, count, progress, model),
              ],
            ),
          ),
      ],
    );
  }

  static List<String> _units(String line, Entrance effect) => switch (effect) {
    Entrance.ENTRANCE_CHARACTERS ||
    Entrance.ENTRANCE_FOCUS_CHARACTERS ||
    Entrance.ENTRANCE_LIGHT_SWEEP ||
    Entrance.ENTRANCE_CASCADE_LETTERS ||
    Entrance.ENTRANCE_SCATTER_LETTERS ||
    Entrance.ENTRANCE_WAVE_CHARACTERS => line.characters.toList(),
    Entrance.ENTRANCE_WORDS ||
    Entrance.ENTRANCE_FOCUS_WORDS ||
    Entrance.ENTRANCE_BOUNCE_WORDS ||
    Entrance.ENTRANCE_SWING_WORDS ||
    Entrance.ENTRANCE_FOLD_WORDS ||
    Entrance.ENTRANCE_POP_WORDS => RegExp(r'\S+\s*').allMatches(line).map((m) => m[0]!).toList(),
    _ => [line],
  };

  // The same clock and group order as renderer/src/reveal.rs.
  static Widget _unit(MpTheme theme, String part, int index, int count, double progress, EntranceField model) {
    final effect = model.effect;
    final split = _split(effect);
    final last = count - 1;
    var order = last <= 0
        ? 0.0
        : switch (model.resolved.revealDirection) {
            RevealDirection.REVEAL_DIRECTION_END => (last - index) / last,
            RevealDirection.REVEAL_DIRECTION_CENTER => last < 2 ? 0.0 : ((2 * index - last).abs() ~/ 2) / (last ~/ 2),
            _ => index / last,
          };
    final focus = effect == Entrance.ENTRANCE_FOCUS_CHARACTERS || effect == Entrance.ENTRANCE_FOCUS_WORDS;
    if (effect == Entrance.ENTRANCE_SCATTER_LETTERS && count > 1) {
      order = 0.35 * order + 0.65 * ((index * 37 + 19) % 97) / 96;
    }
    final spread = focus ? 0.56 : 0.40;
    final start = split ? 0.12 + spread * order : 0.30;
    final t = ((progress - start) / (split ? 0.88 - spread : 0.70)).clamp(0.0, 1.0);
    final u = 1 - t;
    final em = theme.bodyStrong.fontSize ?? 14;
    double smooth(double x) => x <= 0
        ? 0
        : x >= 1
        ? 1
        : x * x * (3 - 2 * x);
    final sweep = effect == Entrance.ENTRANCE_LIGHT_SWEEP;
    final opacity = sweep
        ? smooth((progress - 0.12) / 0.12) * (0.38 + 0.62 * smooth(t / 0.6))
        : smooth(
            t /
                (focus
                    ? 0.68
                    : switch (effect) {
                        Entrance.ENTRANCE_UNVEIL_LINES => 0.22,
                        Entrance.ENTRANCE_CURTAIN_LINES => 0.38,
                        Entrance.ENTRANCE_CASCADE_LETTERS => 0.78,
                        Entrance.ENTRANCE_SWING_WORDS => 0.50,
                        Entrance.ENTRANCE_BOUNCE_WORDS => 0.28,
                        Entrance.ENTRANCE_FOLD_WORDS => 0.40,
                        Entrance.ENTRANCE_SCATTER_LETTERS => 0.72,
                        Entrance.ENTRANCE_ELASTIC_LINES => 0.45,
                        Entrance.ENTRANCE_POP_WORDS => 0.48,
                        Entrance.ENTRANCE_WAVE_CHARACTERS => 0.56,
                        _ => 1.0,
                      }),
          );
    Widget child = Text(
      part,
      style: theme.bodyStrong.copyWith(color: theme.c.text1.withValues(alpha: opacity)),
    );
    if (t == 0 || t == 1) return child;
    if (focus || sweep) {
      final blur = sweep ? 0.045 * em * 4 * smooth(t) * (1 - smooth(t)) : 0.16 * em * (1 - smooth(t));
      return ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: child,
      );
    }
    if (effect == Entrance.ENTRANCE_UNVEIL_LINES) {
      return ClipRect(clipper: _Unveil(smooth(t)), child: child);
    }
    if (effect == Entrance.ENTRANCE_CURTAIN_LINES) {
      return ClipRect(
        child: Transform.translate(offset: Offset(0, 1.6 * em * u * u * u), child: child),
      );
    }
    if (effect == Entrance.ENTRANCE_FOLD_WORDS) {
      return Transform.scale(scaleY: 1 - u * u * (1 - 1.8 * t), alignment: Alignment.bottomCenter, child: child);
    }
    if (effect == Entrance.ENTRANCE_ELASTIC_LINES) {
      return Transform.scale(scaleX: 1 - 0.45 * u * u * (1 - 3 * t), child: child);
    }
    if (effect == Entrance.ENTRANCE_GATHER_LINES) {
      return Text(
        part,
        style: theme.bodyStrong.copyWith(
          letterSpacing: em * 0.1 * u * u,
          color: theme.c.text1.withValues(alpha: opacity),
        ),
      );
    }
    if (effect == Entrance.ENTRANCE_SWING_WORDS) {
      child = Transform.rotate(angle: (index.isOdd ? 0.24 : -0.24) * u * u * (1 - 2 * t), child: child);
    }
    final dy = switch (effect) {
      Entrance.ENTRANCE_CASCADE_LETTERS => -em * 0.72 * u * u,
      Entrance.ENTRANCE_SWING_WORDS => em * 0.28 * u * u,
      Entrance.ENTRANCE_BOUNCE_WORDS => -em * 0.52 * math.sin(t * 2 * math.pi).abs() * u * u,
      Entrance.ENTRANCE_SCATTER_LETTERS => (index.isOdd ? 0.35 : -0.35) * em * u * u,
      Entrance.ENTRANCE_RISE || Entrance.ENTRANCE_LINES => 3.0 * u * u * u,
      Entrance.ENTRANCE_WORDS => 1.5 * u * u * u,
      Entrance.ENTRANCE_WAVE_CHARACTERS => em * u * u * (0.42 - 1.6 * t),
      _ => 0.0,
    };
    if (effect == Entrance.ENTRANCE_POP_WORDS || effect == Entrance.ENTRANCE_ZOOM_LINES) {
      final factor = effect == Entrance.ENTRANCE_POP_WORDS ? 0.32 * (1 - 2.4 * t) * (1 - 2.4 * t) : 0.12;
      child = Transform.scale(scale: 1 - factor * u * u, child: child);
    }
    final dx = effect == Entrance.ENTRANCE_SLIDE_LINES ? (index.isOdd ? 0.9 : -0.9) * em * u * u : 0.0;
    return Transform.translate(offset: Offset(dx, dy), child: child);
  }
}

/// Use the same word grouping and reveal geometry as the replay control.
Widget entranceTile(MpTheme t, S s, String name, String sample, Entrance effect,
    bool selected, bool highlighted, VoidCallback choose, {String? background, LookInfo? timing, bool alone = false, (String, String)? around}) {
  final preset = _moods(s).where((m) => m.$2 == effect).firstOrNull;
  final look = timing ?? LookInfo(entrance: effect, entranceDurationMs: preset?.$3, revealDirection: preset?.$4);
  final model = EntranceField(look: look, sample: sample, grouped: true, onChanged: null, alone: alone, around: around);
  final text = sample.trim().isEmpty ? s.outputDefaultLine : sample;
  final lines = text.trim().split('\n').where((line) => line.trim().isNotEmpty).take(2);
  final units = [for (final line in lines)
    _EntranceFieldState._units(line.trim().characters.take(28).toString(), model.effect)];
  final count = units.expand((line) => line).where((part) => part.trim().isNotEmpty).length;
  return VisualChoice(name: name, selected: selected, highlighted: highlighted, onPressed: choose,
    duration: model.enabled ? Duration(milliseconds: model.duration) : null,
    picture: (p) => Stack(fit: StackFit.expand, children: [
      if (background != null)
        Image.asset(background, fit: BoxFit.cover, color: const Color(0x66000000), colorBlendMode: BlendMode.darken)
      else ColoredBox(color: t.c.bgBase),
      Padding(padding: const EdgeInsets.symmetric(horizontal: MpSpace.s2),
        child: _EntranceFieldState._lines(t, units, count, model.enabled ? p : 1, model)),
    ]));
}

class _Unveil extends CustomClipper<Rect> {
  const _Unveil(this.fraction);
  final double fraction;

  @override
  Rect getClip(Size size) => Rect.fromCenter(
    center: size.center(Offset.zero),
    width: (size.width + 2 * size.height) * fraction,
    height: size.height,
  );

  @override
  bool shouldReclip(_Unveil oldClipper) => oldClipper.fraction != fraction;
}
