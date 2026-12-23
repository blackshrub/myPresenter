part of 'look_editor.dart';

/// One of the ready-made elements in assets/designs.json (tools/designs.py): ordinary elements in a
/// 1920 x 1080 frame whose parts share a group, with {keys} for the sample words of each language.
typedef _Design = ({String id, String category, List<Object?> elements});

final Future<({Map<String, Map<String, String>> samples, List<_Design> designs})> _designs = () async {
  final json = jsonDecode(await rootBundle.loadString('assets/designs.json')) as Map<String, Object?>;
  return (
    samples: {
      for (final MapEntry(:key, :value) in (json['samples'] as Map<String, Object?>).entries)
        key: (value as Map<String, Object?>).cast<String, String>(),
    },
    designs: [
      for (final d in (json['designs'] as List).cast<Map<String, Object?>>())
        (id: d['id'] as String, category: d['category'] as String, elements: d['elements'] as List<Object?>),
    ],
  );
}();

String designName(S s, String id) => switch (id) {
  'speaker-glass' => s.designGlass,
  'speaker-porcelain' => s.designPorcelain,
  'speaker-elegant' => s.designElegant,
  'speaker-underline' => s.designUnderline,
  'speaker-frame' => s.designFrame,
  'title-editorial' => s.designEditorial,
  'title-cinema' => s.designCinema,
  'title-lower' => s.designTitleLower,
  'verse-label' => s.designVerseLabel,
  'verse-center' => s.designVerseCenter,
  'verse-card' => s.designVerseCard,
  'quote' => s.designQuote,
  'song-tag' => s.designSongTag,
  'segment-tag' => s.designSegmentTag,
  'live-badge' => s.designLiveBadge,
  'ticker' => s.designTicker,
  'announcement' => s.designAnnouncement,
  'offering-qris' => s.designQris,
  'countdown' => s.designCountdown,
  'welcome' => s.designWelcome,
  _ => id,
};

String _groupOf(Element e) =>
    e.hasText() ? e.text.group : e.hasImage() ? e.image.group : e.hasShape() && e.shape.hasStyle() ? e.shape.style.group : '';

/// The ready-made elements as pictures in the properties pane: one click places one.
class _DesignGallery extends StatelessWidget {
  const _DesignGallery({required this.pick});
  final void Function(_Design design, Map<String, String> words)? pick;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context), t = MpTheme.of(context), c = t.c;
    final lang = s.localeName.startsWith('id') ? 'id' : 'en';
    return FutureBuilder(future: _designs, builder: (context, snap) {
      final data = snap.data;
      if (data == null) return const SizedBox.shrink();
      final words = data.samples[lang] ?? data.samples.values.first;
      return LayoutBuilder(builder: (context, bounds) {
        final cols = (bounds.maxWidth / (150 * t.textScale)).floor().clamp(1, 4);
        final width = (bounds.maxWidth - 2 * MpSpace.s2 - MpSpace.s1 * (cols - 1)) / cols;
        Widget tile(_Design d) {
          final name = designName(s, d.id);
          return MpTooltip(message: s.addItemTip(name), excludeFromSemantics: true, child: Pressable(
            onPressed: pick == null ? null : () => pick!(d, words), semanticLabel: name,
            builder: (context, st) => ExcludeSemantics(child: FocusRing(show: st.focused, child: Container(
              width: width, padding: const EdgeInsets.all(MpSpace.s0),
              decoration: BoxDecoration(color: st.hovered ? c.bgControlHover : c.bgControl,
                borderRadius: BorderRadius.circular(MpRadius.card), border: Border.all(color: c.strokeSubtle)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                ClipRRect(borderRadius: BorderRadius.circular(MpRadius.control), child: AspectRatio(aspectRatio: 16 / 9,
                  child: Image.asset('assets/designs/$lang/${d.id}.jpg', fit: BoxFit.cover, gaplessPlayback: true))),
                const SizedBox(height: MpSpace.s1),
                Text(name, style: t.body, maxLines: 1, overflow: TextOverflow.ellipsis),
              ]))))));
        }
        final groups = [('speaker', s.designsSpeaker), ('title', s.designsSermon), ('verse', s.designsVerse),
          ('song', s.designsSong), ('broadcast', s.designsBroadcast), ('notice', s.designsNotice), ('before', s.designsBefore)];
        return ListView(padding: const EdgeInsets.fromLTRB(MpSpace.s2, MpSpace.s1, MpSpace.s2, MpSpace.s6), children: [
          Text(s.designsHint, style: t.caption.copyWith(color: c.text2)),
          for (final (key, title) in groups) ...[
            Padding(padding: const EdgeInsets.only(top: MpSpace.s3, bottom: MpSpace.s1),
              child: Semantics(header: true, child: Text(title, style: t.label.copyWith(color: c.text3)))),
            Wrap(spacing: MpSpace.s1, runSpacing: MpSpace.s1, children: [
              for (final d in data.designs.where((d) => d.category == key)) tile(d),
            ]),
          ],
        ]);
      });
    });
  }
}

extension on _OutputEditorState {
  /// Places a ready-made element: its parts get one new group, are scaled into the screen and go
  /// under the look's own text, as a shape does.
  void _addDesign(String id, Slide source, _Design design, Map<String, String> words) {
    final size = source.size.length == 2 ? Size(source.size[0], source.size[1]) : audience;
    final unit = math.min(size.width / 1920, size.height / 1080);
    final origin = Offset((size.width - 1920 * unit) / 2, (size.height - 1080 * unit) / 2);
    final group = 'd${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';
    List<double> place(List<double> r) {
      final wide = r[0] <= 0 && r[2] >= 1920, tall = r[1] <= 0 && r[3] >= 1080;
      return [
        wide ? 0 : origin.dx + r[0] * unit, tall ? 0 : origin.dy + r[1] * unit,
        wide ? size.width : r[2] * unit, tall ? size.height : r[3] * unit,
      ];
    }
    final parts = [
      for (final json in design.elements)
        Element()..mergeFromProto3Json(jsonDecode(jsonEncode(json).replaceAllMapped(RegExp(r'\{(\w+)\}'),
            (m) => jsonEncode(words[m[1]] ?? m[0]).replaceAll(RegExp(r'^"|"$'), '')))),
    ];
    for (final e in parts) {
      if (e.hasText()) {
        final b = e.text;
        b..group = '$group-${b.group}'..size = b.size * unit;
        final r = place(b.rect);
        b.rect..clear()..addAll(r);
      } else if (e.hasShape()) {
        final st = e.shape.style;
        st..group = '$group-${st.group}'..radius = st.radius * unit;
        if (st.hasOutline()) st.outline.width *= unit;
        if (st.hasShadow()) {
          st.shadow.blur *= unit;
          for (var i = 0; i < st.shadow.offset.length; i++) { st.shadow.offset[i] *= unit; }
        }
        if (st.hasHug()) {
          for (var i = 0; i < st.hug.padding.length; i++) { st.hug.padding[i] *= unit; }
        }
        final r = place(e.shape.rect);
        e.shape.rect..clear()..addAll(r);
      } else if (e.hasImage()) {
        e.image.group = '$group-${e.image.group}';
        final r = place(e.image.rect);
        e.image.rect..clear()..addAll(r);
      }
    }
    // A picture the design leaves empty, such as the church's QR code, is chosen first.
    final picture = parts.indexWhere((e) => e.hasImage() && e.image.path.isEmpty);
    final bound = parts.indexWhere((e) => e.hasText() && e.text.field_16 != TextField.TEXT_FIELD_TYPED);
    final focus = picture >= 0 ? picture : bound;
    void ask() { if (picture >= 0) _openAssets(_AssetUse.replace); }
    if (_isArtwork(source)) {
      final at = source.elements.length;
      _edit(id, source, (els) { els.addAll(parts); _inspect(at + math.max(focus, 0)); });
      ask();
      return;
    }
    final firstText = source.elements.indexWhere((e) => e.hasText());
    final at = firstText < 0 ? source.elements.length : firstText;
    _change(id, (row) {
      _makeTemplate(row, id, source);
      final els = row.template.elements;
      for (final (i, e) in parts.indexed) {
        if (row.design.hasLayers()) _moveFlags(row.design.layers, els.length, at + i);
        els.insert(at + i, e);
      }
    });
    _closeAssets();
    _inspect(at + math.max(focus, 0));
    ask();
  }

  /// A move of one part that keeps its size moves the rest of its ready-made element with it.
  void _moveGroup(List<Element> els, int index, Rect before, Rect after) {
    final group = _groupOf(els[index]);
    if (group.isEmpty || (before.width - after.width).abs() > .5 || (before.height - after.height).abs() > .5) return;
    final step = after.topLeft - before.topLeft;
    if (step == Offset.zero) return;
    for (final (i, e) in els.indexed) {
      if (i == index || _groupOf(e) != group) continue;
      final r = _layerRect(e).shift(step);
      _coordinates(e)..clear()..addAll(listOf(r));
    }
  }

  /// The look keeps one text for the slide's words, as [_canRemove] does for one element.
  bool _canRemoveGroup(List<Element> els, String group) {
    bool slot(Element e) => e.hasText() && e.text.name != _fixedText;
    return !els.any((e) => slot(e) && _groupOf(e) == group) || els.any((e) => slot(e) && _groupOf(e) != group);
  }

  void _removeGroup(String id, Slide source, String group) {
    final parts = [for (final (i, e) in source.elements.indexed) if (_groupOf(e) == group) i].reversed.toList();
    _edit(id, source, (els) { for (final i in parts) { els.removeAt(i); } },
      flags: (layers) { for (final i in parts) { _moveFlags(layers, i, null); } });
    _inspect(-1);
  }

  /// The parts of the selected ready-made element, to switch between them.
  List<Widget> _designParts(BuildContext context, Slide source, int sel) {
    final s = S.of(context);
    final group = _groupOf(source.elements[sel]);
    if (group.isEmpty) return const [];
    return [
      const SizedBox(height: MpSpace.s1),
      _field(context, s.designParts, Wrap(spacing: MpSpace.s0, runSpacing: MpSpace.s0, children: [
        for (final (i, e) in source.elements.indexed.where((p) => _groupOf(p.$2) == group))
          MpButton(label: _partName(s, e), selected: i == sel, kind: ButtonKind.quiet,
            tooltip: s.designPartTip(_partName(s, e)), onPressed: () => _inspect(i)),
      ]), wide: true),
    ];
  }

  /// Parts of one element often share a kind, so a text shows its words and a plate where it sits.
  String _partName(S s, Element e) {
    if (e.hasText() && e.text.text.trim().isNotEmpty) {
      final line = e.text.text.trim().split('\n').first;
      return line.length > 24 ? '${line.substring(0, 23)}…' : line;
    }
    if (e.hasShape() && e.shape.style.hasHug()) return _hugSides(s).firstWhere((x) => x.$1 == e.shape.style.hug.side).$2;
    return _name(s, e);
  }

  List<(HugSide, String)> _hugSides(S s) => [
    (HugSide.HUG_SIDE_FILL, s.hugFill), (HugSide.HUG_SIDE_LEFT, s.hugLeft), (HugSide.HUG_SIDE_RIGHT, s.hugRight),
    (HugSide.HUG_SIDE_TOP, s.hugTop), (HugSide.HUG_SIDE_BOTTOM, s.hugBottom), (HugSide.HUG_SIDE_TOP_LEFT, s.hugTopLeft),
    (HugSide.HUG_SIDE_TOP_RIGHT, s.hugTopRight), (HugSide.HUG_SIDE_HEIGHT, s.hugHeight),
  ];

  String _fieldName(S s, TextField f) => switch (f) {
    TextField.TEXT_FIELD_SPEAKER => s.designFieldSpeaker,
    TextField.TEXT_FIELD_TOPIC => s.designFieldTopic,
    TextField.TEXT_FIELD_SEGMENT => s.designFieldSegment,
    TextField.TEXT_FIELD_INITIALS => s.designFieldInitials,
    TextField.TEXT_FIELD_TITLE => s.designFieldTitle,
    TextField.TEXT_FIELD_SERVICE => s.designFieldService,
    TextField.TEXT_FIELD_CLOCK => s.designFieldClock,
    TextField.TEXT_FIELD_COUNTDOWN => s.designFieldCountdown,
    TextField.TEXT_FIELD_LINES => s.designFieldLines,
    _ => s.designFieldTyped,
  };

  String? _fieldHint(S s, TextField f) => switch (f) {
    TextField.TEXT_FIELD_TYPED => null,
    TextField.TEXT_FIELD_SERVICE => s.designFillServiceHint,
    TextField.TEXT_FIELD_CLOCK => s.designFillClockHint,
    TextField.TEXT_FIELD_COUNTDOWN => s.designFillCountdownHint,
    TextField.TEXT_FIELD_LINES => s.designFillLinesHint,
    _ => s.designFillHint,
  };

  /// Where a fixed text takes its words on the screens: as typed, or from the live card.
  Widget _textFieldChoice(BuildContext context, TextBox b, void Function(void Function(TextBox)) set) {
    final s = S.of(context), t = MpTheme.of(context);
    return _field(context, s.designFill, Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ChoiceMenu<TextField>(label: s.designFill, selected: b.field_16,
        values: [for (final f in TextField.values) (f, _fieldName(s, f))],
        onSelect: locked ? null : (f) => set((x) => x.field_16 = f)),
      if (_fieldHint(s, b.field_16) case final hint?) Padding(padding: const EdgeInsets.only(top: MpSpace.s0),
        child: Text(hint, style: t.caption.copyWith(color: t.c.text2))),
    ]), wide: true);
  }

  /// A shape of a ready-made element can follow the length of its text, as a text background does.
  List<Widget> _hugFields(BuildContext context, Shape shape, void Function(void Function(Shape)) set) {
    final s = S.of(context);
    final st = shape.style;
    if (st.group.isEmpty) return const [];
    final on = st.hasHug();
    final edit = !locked;
    void hug(void Function(Hug) change) => set((x) => change(x.style.hug));
    final sides = _hugSides(s);
    final pad = st.hug.padding.length == 4 ? st.hug.padding : const [0.0, 0.0, 0.0, 0.0];
    return [
      const SizedBox(height: MpSpace.s1),
      MpSwitch(label: s.hugFollow, value: on, onChanged: edit ? (v) => set((x) {
        if (v) {
          x.style.hug = Hug(padding: [24, 16, 24, 16]);
        } else {
          x.style.clearHug();
        }
      }) : null),
      MpReveal(visible: on, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (on) ...[
          _field(context, s.hugTarget, ChoiceMenu<TextField?>(label: s.hugTarget, selected: st.hug.hasTarget() ? st.hug.target : null,
            values: [(null, s.hugAllText), for (final f in TextField.values) (f, _fieldName(s, f))],
            onSelect: edit ? (f) => hug((h) => f == null ? h.clearTarget() : h.target = f) : null), wide: true),
          _field(context, s.hugSide, ChoiceMenu<HugSide>(label: s.hugSide, selected: st.hug.side, values: sides,
            onSelect: edit ? (v) => hug((h) => h.side = v) : null), wide: true),
          _field(context, s.hugSpace, LayoutBuilder(builder: (context, box) {
            final t = MpTheme.of(context);
            final width = box.maxWidth >= 170 * t.textScale ? (box.maxWidth - MpSpace.s2) / 2 : box.maxWidth;
            return Wrap(spacing: MpSpace.s2, runSpacing: MpSpace.s1, children: [
              for (final (i, name) in [s.edLeft, s.edTop, s.edRight, s.edBottom].indexed)
                SizedBox(width: width, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(name, style: t.caption.copyWith(color: t.c.text2)),
                  const SizedBox(height: MpSpace.s0),
                  NumberField(name: name, value: pad[i], min: -1080, max: 1080, width: width, onCommit: edit ? (v) => hug((h) {
                    final next = [...pad]..[i] = v;
                    h.padding..clear()..addAll(next);
                  }) : null),
                ])),
            ]);
          }), wide: true),
        ],
      ])),
    ];
  }
}
