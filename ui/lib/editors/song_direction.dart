part of 'look_editor.dart';

String songPresetName(SetupController setup) {
  const songs = ContentKind.CONTENT_KIND_LYRICS;
  return setup.displayFor(songs) ??
      setup.displayRules?.choices.where((v) => v.kind == songs && v.screenId.isEmpty).firstOrNull?.name ?? 'Lirik';
}

// Open a song on its first sung line. The intro and all cue positions stay
// in the arrangement, including when the operator goes back to slide one.
int songPreviewPage(List<SlideRef> order) {
  final lyric = order.indexWhere((ref) => ref.enabled && ref.text.trim().isNotEmpty);
  if (lyric >= 0) return lyric;
  final first = order.indexWhere((ref) => ref.enabled);
  return first < 0 ? 0 : first;
}

/// The song's own lyric for a verse, its chorus and its bridge, as [screen] writes it. A part that it lacks shows the first one.
List<RenderOutput>? songLyrics(SetupController setup, Presentation song, List<SlideRef> order, ScreenInfo screen, LookInfo? look) {
  final lyrics = [for (final (i, ref) in order.indexed) if (ref.enabled && ref.text.trim().isNotEmpty) i];
  if (lyrics.isEmpty) return null;
  return [for (final part in const [['verse', 'bait'], ['chorus', 'ref'], ['bridge']]) () {
    final page = lyrics.where((i) => part.any(order[i].group.name.trim().toLowerCase().startsWith)).firstOrNull ?? lyrics.first;
    return RenderOutput(screenId: screen.id, plan: songPreviewPlan(setup, song.library, order, page), title: song.name,
      slide: order[page].forScreen(screen).slide, section: order[page].group.name, preset: DisplayPreset(look: look));
  }()];
}

SongPlanRequest? songPreviewPlan(SetupController setup, String? library, List<SlideRef> order, int page) {
  if (setup.core.protocolMinor < 81 || !const {'Song', 'SING'}.contains(library) ||
      page < 0 || page >= order.length) { return null; }
  final inherited = setup.looks.value?.looks.where((l) => l.name == songPresetName(setup)).firstOrNull;
  return songStill(setup.show.lib.value, order, page, inherited);
}

/// The slide sung before [page]. The vertical scroll keeps it above the current one.
SlideRef? slideBefore(SetupController setup, List<SlideRef> order, int page) => setup.core.protocolMinor < 83 ? null
    : order.take(page).where((ref) => ref.enabled).lastOrNull;

// The draft renderer needs the arrangement even when the inspector is closed.
// It resolves the scene for the destination, including in the other thumbnails.
SongPlanRequest songStill(Lib lib, List<SlideRef> order, int page, LookInfo? inherited) {
  final id = order[page].slide.id;
  return SongPlanRequest(
    pages: [for (final (i, ref) in order.indexed)
      SongPage(section: ref.group.name, text: ref.enabled || i == page ? ref.text.replaceAll('\u2060', '') : '')],
    page: page, occurrence: order.take(page + 1).where((v) => v.slide.id == id).length,
    defaults: inherited?.directions.where((v) => v.slideId.isEmpty &&
        !lib.screens.any((out) => out.name == 'BG Only' && out.id == v.screenId)),
  );
}

// A card file can point to the very same file as an imported background.
// Keep it explicit in the draft, so only inherited slide files get a fallback.
Slide withCardBackground(Slide slide, String? path) {
  bool same(pb.Action a) => a.hasMedia() && !a.media.foreground && a.media.path == path;
  if (path == null || path.isEmpty || !slide.actions.any(same)) return slide;
  final sample = slide.deepCopy();
  sample.actions.removeWhere(same);
  return sample;
}

List<String> _profiles(S s) => [
  s.songAuto, s.songProfile1, s.songProfile2, s.songProfile3, s.songProfile4,
  s.songProfile5, s.songProfile6, s.songProfile7, s.songProfile8, s.songProfile9,
  s.songProfile10, s.songDisable,
];

const _solid = '@color', _file = '@file';

/// A file, solid fill and black screen override a scene in the renderer.
/// Replace the old choice in the same edit. Never change a different output.
void setSongBackground(LookInfo look, String id, String value, {String slide = ''}) {
  if (slide.isEmpty) {
    final row = _rowForEdit(look, id);
    row.background = value != 'off';
    if (row.hasDesign()) row.design..clearBackgroundPath()..backgroundColor.clear();
    if (value == _solid) row.ensureDesign().backgroundColor.addAll([.08, .15, .25, 1]);
    if (value.isNotEmpty && value != 'off' && value != _solid && !inLibrary(value)) {
      row.ensureDesign().backgroundPath = value;
    }
  }
  final scope = (slide.isEmpty ? _MotionLevel.card : _MotionLevel.slide, id);
  _SongOptions(look, null, slide, 0).change(look, scope, (d) {
    d.scene = inLibrary(value) || slide.isNotEmpty && value == 'off' ? value : '';
  });
}

/// The background of a card or slide on one screen, chosen from the library that every screen shares.
Widget songBackgroundMenu(S s, SetupController setup, {required LookInfo? look, required String screen, required String label,
    required ValueChanged<String>? onSelect, VoidCallback? onFile, bool direct = false, String slide = '',
    bool color = false, String? notice, bool alert = false, BackgroundCard? card, bool open = false, String file = '', Key? key}) {
  final row = look?.screens.where((v) => v.screenId == screen).firstOrNull;
  final scope = (slide.isEmpty ? _MotionLevel.card : _MotionLevel.slide, screen);
  final local = _SongOptions(look ?? LookInfo(), null, slide, 0).entry(scope)?.scene ?? '';
  final path = row?.design.backgroundPath ?? '';
  final selected = slide.isNotEmpty ? local : row?.background == false ? 'off' :
      row?.design.backgroundColor.isNotEmpty == true ? _solid :
      inLibrary(path) ? path : path.isNotEmpty ? _file :
      // A file on the card itself is in front of the choice below it.
      file.isEmpty ? local : inLibrary(file) ? file : _file;
  final rules = <BackgroundRule>[
    (value: '', label: slide.isEmpty ? s.songAuto : s.motionFollowCard, icon: MpIcons.sparkle,
      tip: slide.isEmpty ? s.bgAutoTip : s.bgFollowCardTip),
    (value: 'off', label: slide.isEmpty ? s.layoutUseBlack : s.edOff, icon: MpIcons.eyeOff, tip: s.bgOffTip),
    if (color) (value: _solid, label: s.edColour, icon: MpIcons.dot, tip: s.bgSolidTip),
    if (onFile != null) (value: _file, label: s.songFile, icon: MpIcons.doc, tip: s.songFileTip),
  ];
  final choose = onSelect == null ? null : (String v) {
    if (v == _file) { onFile?.call(); return; }
    if (v != selected) onSelect(v);
  };
  // Beside the slides in Live the library itself is the panel.
  if (open) return BackgroundBrowser(key: key, setup: setup, selected: selected, rules: rules, card: card, onSelect: choose ?? (_) {});
  return BackgroundField(key: key, setup: setup, label: s.background, summary: label, selected: selected, notice: notice, alert: alert,
    icon: direct ? MpIcons.image : null, flush: !direct, tooltip: s.songDraftTip, card: card, rules: rules, onSelect: choose);
}

/// The background of a preset, on the screens while nothing else brings one.
Widget defaultBackgroundField(S s, SetupController setup, String path, ValueChanged<String>? onSelect) => BackgroundField(
  setup: setup, label: s.scrLookBackground, selected: path,
  summary: path.isEmpty ? s.scrNone : backgroundLabel(s, path, setup.looks.value?.backgrounds ?? const []),
  rules: [(value: '', label: s.scrNone, icon: MpIcons.eyeOff, tip: s.bgNoDefaultTip)],
  onSelect: onSelect == null ? null : (v) { if (v != path) onSelect(v); });

/// Show the source of the card background. The generated image itself is
/// chosen by the booth and can change between verses.
({String label, String? notice, bool gone}) songBackgroundState(S s, SetupController setup, ScreenInfo screen, LookInfo? look,
    PresentationItem item, SegmentMedia? segment, List<SlideRef> order, int page) {
  final row = look?.screens.where((r) => r.screenId == screen.id).firstOrNull;
  if (row?.background == false) return (label: s.layoutUseBlack, notice: null, gone: false);
  if (row?.design.backgroundColor.isNotEmpty == true) return (label: s.layoutUseSolid, notice: null, gone: false);
  final slide = order[page].slide;
  final file = [row?.design.backgroundPath, item.backgroundPath, segment?.backgroundPath,
    slide.actions.where((a) => a.hasMedia() && !a.media.foreground).lastOrNull?.media.path,
    look?.background].whereType<String>().where((p) => p.isNotEmpty).firstOrNull;
  final church = setup.looks.value?.backgrounds ?? const <BackgroundChoice>[];
  if (file != null) {
    final name = backgroundLabel(s, file, church);
    return (label: name, notice: row?.design.backgroundPath.isNotEmpty == true ? null : s.songFilePriority(name),
      gone: false);
  }
  final defaults = setup.looks.value?.looks.where((l) => l.name == songPresetName(setup)).firstOrNull;
  final occurrence = order.take(page + 1).where((v) => v.slide.id == slide.id).length;
  final result = songBackgroundChoice(look, defaults, screen.id, slide.id, occurrence);
  final choice = result.scene, scene = choice?.scene ?? '';
  if (setup.looks.value != null && BackgroundCatalog.now != null && inLibrary(scene) && backgroundName(s, scene, church) == null) {
    return (label: isCamera(scene) ? s.camGone : s.bgGone, notice: isCamera(scene) ? s.camGoneNotice : s.bgGoneNotice, gone: true);
  }
  return (label: switch (scene) {
      '' => s.songAuto, 'off' => s.edOff, final scene => backgroundLabel(s, scene, church) },
    notice: choice?.slideId.isNotEmpty == true ? s.songSlidePriority : null, gone: false);
}

/// Resolve the mood and the background independently, as Show::direct_song does. How the text moves,
/// also not at all, never takes the background away.
({int profile, SongDirection? scene}) songBackgroundChoice(
    LookInfo? look, LookInfo? defaults, String screen, String slide, int occurrence) {
  SongDirection? scene;
  var profile = 0;
  void consider(LookInfo? source, String id, String page, int repeat) {
    final d = source?.directions.where((d) => d.screenId == id && d.slideId == page && d.occurrence == repeat).firstOrNull;
    if (d == null) return;
    if (d.scene.isNotEmpty) scene ??= d;
    if (profile == 0) profile = d.profile;
  }
  for (final id in [screen, '']) {
    consider(look, id, slide, occurrence);
    consider(look, id, slide, 0);
    consider(look, id, '', 0);
    consider(defaults, id, '', 0);
  }
  // Without automatic motion the background is the one of the song itself.
  return (profile: profile > 10 ? 0 : profile, scene: scene);
}

/// First impression of the raw lyrics. A screen can still have its own
/// background or entrance once the full arrangement has been checked.
String songMotionSuggestion(S s, SongCue cue) {
  return [s.songMotionSuggestion, ?backgroundName(s, cue.scene, const []), entranceName(s, cue.motion.entrance)].join(' · ');
}

/// Only corrections travel with a card. Clearing a field immediately reveals
/// its inherited value, without copying the generated plan into the rundown.
class _SongOptions {
  _SongOptions(this.look, this.preset, this.slide, this.occurrence);
  final LookInfo look;
  final LookInfo? preset;
  final String slide;
  final int occurrence;

  SongDirection _key(_MotionScope scope) => SongDirection(
    screenId: scope.$2,
    slideId: switch (scope.$1) {
      _MotionLevel.slide || _MotionLevel.repeat => slide,
      _ => '',
    },
    occurrence: scope.$1 == _MotionLevel.repeat ? occurrence : 0,
  );

  SongDirection? entry(_MotionScope scope, [LookInfo? draft]) {
    final source = draft ?? (scope.$1 == _MotionLevel.preset ? preset : look);
    final key = _key(scope);
    return source?.directions.where((v) => v.screenId == key.screenId &&
        v.slideId == key.slideId && v.occurrence == key.occurrence).firstOrNull;
  }

  void change(LookInfo draft, _MotionScope scope, void Function(SongDirection) edit) {
    final current = entry(scope, draft);
    final next = current ?? _key(scope);
    edit(next);
    if (next.profile == 0 && next.scene.isEmpty && next.phrase.isEmpty &&
        !next.hasAccent() && !next.hasContinuity() && !next.hasMotion()) {
      if (current != null) draft.directions.remove(current);
    } else if (current == null) {
      draft.directions.add(next);
    }
  }
}

/// Short examples for effects that require two slides or a specific word.
/// The first line stays the same so a transition can show what it keeps.
Widget _wordExample(MpTheme t, S s, int effect, bool transition, double progress) {
  final p = Curves.easeInOut.transform(progress);
  final pulse = 4 * p * (1 - p);
  final style = t.bodyStrong;
  Widget line(String text) => Text(text, style: style);
  Widget incoming(Widget child) {
    return switch (effect) {
      4 => Transform.scale(scale: .76 + .24 * p, child: child),
      6 => Transform.translate(offset: Offset(0, 16 * (1 - p)), child: child),
      _ => child,
    };
  }
  Widget words() {
    final first = line(s.songSampleStart);
    final word = line(s.songSampleWord);
    if (transition) {
      if (effect == 0) return Column(mainAxisSize: MainAxisSize.min, children: [first, word]);
      final old = line(s.songSampleOld);
      // Keep the outgoing word legible, including in a stationary thumbnail.
      final cut = effect == 5 ? .64 : .42;
      final change = ((p - cut) / .20).clamp(0.0, 1.0);
      final changing = Stack(alignment: Alignment.center, children: [
        Opacity(opacity: 1 - change, child: old),
        Opacity(opacity: change, child: incoming(word)),
      ]);
      if (effect == 1) {
        return Row(mainAxisSize: MainAxisSize.min, children: [
          Transform.translate(offset: Offset(-12 * (1 - p), 0), child: first), const SizedBox(width: 5), changing,
        ]);
      }
      return Column(mainAxisSize: MainAxisSize.min, children: [
        if (effect == 2) first else Opacity(opacity: (2 * p - 1).abs(), child: first),
        changing,
      ]);
    }
    final accent = switch (effect) {
      1 => Text(s.songSampleWord, style: style.copyWith(shadows: [
        ui.Shadow(blurRadius: 8 * pulse, color: t.c.text1.withValues(alpha: pulse)),
      ])),
      2 => ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: 2 * (1 - p), sigmaY: 2 * (1 - p)), child: word),
      3 => Transform.scale(scale: 1 + .18 * pulse, child: word),
      4 => ShaderMask(blendMode: BlendMode.srcIn,
        shaderCallback: (box) => LinearGradient(colors: [t.c.text1, const Color(0xffffc350), t.c.text1],
          stops: [math.max(0, p - .32), p, math.min(1, p + .32)]).createShader(box), child: word),
      6 => Transform.translate(offset: Offset(0, -4 * pulse), child: word),
      _ => word,
    };
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Opacity(opacity: effect == 5 ? p : 1, child: first), accent,
    ]);
  }
  return ColoredBox(color: t.c.bgBase, child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: words())));
}

class _SongControls extends StatelessWidget {
  const _SongControls({super.key, required this.scopeLabel, required this.current, required this.values,
    required this.profile, required this.cue, required this.sample, required this.effects, required this.manual,
    required this.broadcast, required this.text, required this.onChange, required this.onMood, required this.entrance});

  final String scopeLabel;
  final SongDirection? current;
  final List<SongDirection> values;
  final int profile;
  final SongCue? cue;
  final String? text;
  final String sample;
  final bool effects, manual, broadcast;
  final ValueChanged<void Function(SongDirection)>? onChange;
  final ValueChanged<int> onMood;
  final Widget Function(ChoiceMenu<int>) entrance;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final profiles = _profiles(s);
    final v = current ?? SongDirection();
    final resolved = profile == 0 ? cue?.profile ?? 0 : profile;
    final accents = [s.edOff, s.songAccent1, s.songAccent2, s.songAccent3, s.songAccent4, s.songAccent5, s.songAccent6];
    final flow = [s.edOff, s.songFlow1, s.songFlow2, s.songFlow3, s.songFlow4, s.songFlow5, s.songFlow6];
    final phrase = values.where((d) => d.phrase.isNotEmpty).firstOrNull?.phrase;
    final automatic = !manual && !broadcast;
    final accent = values.where((d) => d.hasAccent()).firstOrNull?.accent ??
        (phrase != null ? 1 : automatic ? cue?.accent ?? 0 : 0);
    final continuity = values.where((d) => d.hasContinuity()).firstOrNull?.continuity ??
        (automatic ? cue?.continuity ?? 0 : 0);
    final words = accent > 0 ? phrase ?? cue?.phrase ?? '' : '';
    final edit = onChange;
    Widget choice(String label, String tip, List<String> names, int local, int effective, void Function(SongDirection, int) set) {
      final reset = text != null ? s.motionFollowCard : s.songAuto;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(label, style: t.label),
        const SizedBox(height: MpSpace.s0),
        ChoiceMenu<int>(label: label, selected: local, beside: true, tooltip: tip,
          previewLabel: s.songEffectHint,
          tileBuilder: (i, name, highlighted, choose) => VisualChoice(
            name: name, selected: local == i, highlighted: highlighted,
            duration: const Duration(milliseconds: 1200), onPressed: choose,
            picture: (p) => _wordExample(t, s, i < 0 ? effective : i, label == s.songFlow, p),
          ),
          selectedLabel: local < 0 ? names[effective] : null,
          values: [(-1, reset), for (final (i, name) in names.indexed) (i, name)],
          onSelect: edit == null ? null : (i) => edit((d) => set(d, i))),
        const SizedBox(height: MpSpace.s1),
      ]);
    }
    final adjusted = v.hasAccent() || v.hasContinuity() || v.phrase.isNotEmpty;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      entrance(ChoiceMenu<int>(
        label: s.songByMood, selected: v.profile,
        tileBuilder: (i, name, highlighted, choose) {
          // Representative examples from the palettes in engine/src/song_motion.rs.
          // The booth resolves the actual cue from the song and arrangement.
          const scenes = ['', 'langit-malam', 'lorong-katedral', 'cahaya-miring', 'kaca-patri',
            'garis-fajar', 'aurora', 'api-roh', 'sutra-senja', 'air-hidup', 'samudra-fajar', ''];
          final entrances = [cue?.motion.entrance ?? Entrance.ENTRANCE_FADE,
            Entrance.ENTRANCE_FOCUS_WORDS, Entrance.ENTRANCE_WORDS, Entrance.ENTRANCE_ZOOM_LINES,
            Entrance.ENTRANCE_FADE, Entrance.ENTRANCE_POP_WORDS, Entrance.ENTRANCE_BOUNCE_WORDS,
            Entrance.ENTRANCE_ELASTIC_LINES, Entrance.ENTRANCE_RISE, Entrance.ENTRANCE_FOCUS_CHARACTERS,
            Entrance.ENTRANCE_UNVEIL_LINES, Entrance.ENTRANCE_OFF];
          final scene = scenes[i].isEmpty ? cue?.scene ?? '' : '$recipePath${scenes[i]}';
          return entranceTile(t, s, name, sample, entrances[i], !manual && v.profile == i, highlighted, choose,
            background: broadcast ? null : readyPicture(scene));
        },
        selectedLabel: v.profile == 0 && resolved > 0
            ? profile == 0 ? '${s.songAuto} · ${profiles[resolved]}' : profiles[resolved] : null,
        values: [for (final (i, label) in profiles.indexed) (i, i == 0 && text != null ? s.motionFollowCard : label)],
        onSelect: edit == null ? null : onMood,
      )),
      if (effects) ...[
        const SizedBox(height: MpSpace.s1),
        choice(s.songAccent, s.songAccentTip, accents, v.hasAccent() ? v.accent : -1, accent,
          (d, i) { if (i < 0) { d.clearAccent(); } else { d.accent = i; } }),
        if (text != null && accent > 0)
          _PhraseWords(text: text!, selected: words, onSelect: edit == null ? null :
            (word) => edit((d) {
              d.phrase = word;
            }))
        else if (text == null && accent > 0)
          Padding(padding: const EdgeInsets.only(bottom: MpSpace.s1), child: Text(s.songGuide(scopeLabel), style: t.caption)),
        choice(s.songFlow, s.songFlowTip, flow, v.hasContinuity() ? v.continuity : -1, continuity,
          (d, i) { if (i < 0) { d.clearContinuity(); } else { d.continuity = i; } }),
        if (adjusted)
          MpButton(label: s.songReset, tooltip: s.songResetTip, icon: MpIcons.reset, kind: ButtonKind.ghost,
            onPressed: edit == null ? null : () => edit((d) => d..clearPhrase()..clearAccent()..clearContinuity())),
      ],
    ]);
  }
}

/// Selecting one word is sufficient. A second endpoint extends the phrase.
/// Keep literal punctuation and line breaks between the two endpoints.
class _PhraseWords extends StatefulWidget {
  const _PhraseWords({required this.text, required this.selected, required this.onSelect});
  final String text, selected;
  final ValueChanged<String>? onSelect;
  @override
  State<_PhraseWords> createState() => _PhraseWordsState();
}

class _PhraseWordsState extends State<_PhraseWords> {
  int? anchor;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final text = widget.text;
    final start = widget.selected.isEmpty ? -1 : text.indexOf(widget.selected);
    final words = RegExp(r'\S+').allMatches(text).toList();
    bool selected(RegExpMatch word) => start >= 0 && word.start < start + widget.selected.length && word.end > start;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(s.songPhrase, style: t.caption),
      const SizedBox(height: MpSpace.s0),
      Wrap(spacing: 3, runSpacing: 3, children: [
        for (final (i, word) in words.indexed)
          Stack(children: [
            MpButton(label: word[0], tooltip: s.songWordTip, selected: selected(word),
              onPressed: widget.onSelect == null ? null : () {
                final previous = anchor;
                final phrase = previous == null ? word[0]! : previous == i ? '' :
                    text.substring(words[math.min(i, previous)].start, words[math.max(i, previous)].end);
                setState(() => anchor = previous == null ? i : null);
                widget.onSelect!(phrase);
              }),
            if (selected(word))
              Positioned(left: 6, right: 6, bottom: 2, height: 3,
                child: IgnorePointer(child: ColoredBox(color: t.c.text1))),
          ]),
      ]),
      const SizedBox(height: MpSpace.s1),
    ]);
  }
}
