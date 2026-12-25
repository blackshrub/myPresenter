part of 'maker.dart';

/// Filters that move by themselves have a speed.
const _moving = {3, 5, 6, 17, 18, 20, 21, 22, 23, 24, 27, 28};

/// Every setting of the chosen part, at the right of the preview.
class _Panel extends StatelessWidget {
  const _Panel(this.m);
  final _BackgroundMakerState m;
  // Which sections are closed stays the same for the next layer and the next background.
  static final _closed = <String>{'light', 'motion', 'turn', 'look', 'colour', 'own', 'more'};

  S get s => m.s;
  MpTheme get t => m.t;
  BackgroundCatalog get c => m.c;
  Recipes get tools => m.tools;
  Json get r => m.r;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(controller: m._panelScroll,
    padding: const EdgeInsets.fromLTRB(MpSpace.s3, MpSpace.s3, MpSpace.s3, MpSpace.s5),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: switch (m.on) {
      _Part.work when r.art != null => _art(r.art!),
      _Part.layer when m.chosen != null => _layer(m.chosen!),
      _Part.filter when m.chosen != null => _filter(m.chosen!),
      _Part.whole => _whole(),
      _ => _colour(),
    }));

  Widget _title(String text) => Padding(padding: const EdgeInsets.only(bottom: MpSpace.s1),
    child: Semantics(container: true, header: true, child: Text(text, style: t.subtitle)));

  /// [now]: what is chosen, for pictures that do not carry their name.
  Widget _plain(String name, List<Widget> children, {String? now}) => Padding(padding: const EdgeInsets.only(top: MpSpace.s3), child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
        Semantics(container: true, header: true, child: Text(name, style: t.bodyStrong)),
        if (now != null) ...[const SizedBox(width: MpSpace.s2), Expanded(child: Text(now, style: t.caption, textAlign: TextAlign.right,
          maxLines: 1, overflow: TextOverflow.ellipsis))],
      ]), const SizedBox(height: MpSpace.s1), ...children]));

  Widget _block(String key, String name, List<Widget> children) {
    final open = !_closed.contains(key);
    return Padding(padding: const EdgeInsets.only(top: MpSpace.s1), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Pressable(semanticLabel: name, onPressed: () => m.touch(() => open ? _closed.add(key) : _closed.remove(key)), builder: (context, state) => Semantics(
        expanded: open, child: FocusRing(show: state.focused, reach: MpSpace.s0, child: ConstrainedBox(constraints: BoxConstraints(minHeight: t.height(36)),
          child: Row(children: [
            Expanded(child: Text(name, style: t.bodyStrong, semanticsLabel: '')),
            MpDisclosureIcon(open: open, color: state.hovered ? t.c.text1 : t.c.text3, vertical: true),
          ]))))),
      MpReveal(visible: open, keepInView: true, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [...children, const SizedBox(height: MpSpace.s1)])),
    ]));
  }

  String _percent(double v) => '${(v * 100).round()}';
  String _degrees(double v) => '${v.round()}°';
  String _times(double v) => '${v.toStringAsFixed(1).replaceAll('.', s.localeName.startsWith('id') ? ',' : '.')}×';

  /// One setting. With [of] it can also move by itself between two values while the background runs.
  Widget _set(String name, double Function() get, void Function(double) set, {Json? of, String? key, double sign = 1, double min = 0, double max = 1,
      double step = .01, double? start, String Function(double)? show, String? tip, Color? dot, int? part}) {
    final move = of == null ? null : of.moves[key] as Json?, circle = max == 180, text = show ?? _percent;
    void put(double v) => m.touch(() { set(v); if (part != null) m.part = part; });
    final row = _Slide(name: name, value: get(), min: min, max: max, step: step, start: start, show: text, tip: tip, dot: dot,
      to: move == null || move['round'] == true ? null : sign * (move['to'] as num).toDouble(), onChanged: put, onDone: m.commit,
      wave: of == null ? null : (on: move != null, onPressed: () => m.change(() {
        if (move != null) { of.moves.remove(key); return; }
        // Something large that moves far draws the eye from the lyric.
        final v = get(), far = switch (key) { 'scale' => v * .12, 'x' || 'y' => .08, _ => (max - min) * .35 };
        of.moves[key!] = <String, dynamic>{'to': sign * (v > (min + max) / 2 ? math.max(min, v - far) : math.min(max, v + far)), 'every': circle ? 40 : 16};
      }, fade: false)));
    if (move == null) return row;
    final round = move['round'] == true;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      row,
      Container(margin: const EdgeInsets.only(left: MpSpace.s0, bottom: MpSpace.s1), padding: const EdgeInsets.only(left: MpSpace.s2),
        decoration: BoxDecoration(border: Border(left: BorderSide(color: t.c.strokeStrong, width: 2))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (circle) Padding(padding: const EdgeInsets.symmetric(vertical: MpSpace.s0), child: Segmented<bool>(selected: round,
            values: [(false, s.bgMoveSwing), (true, s.bgMoveRound)], label: (v) => v ? s.bgMoveRoundTip : s.bgMoveSwingTip,
            onSelect: (v) => m.change(() { if (v) { move['round'] = true; } else { move.remove('round'); } }, fade: false))),
          if (!round) _Slide(name: s.bgMoveTo, value: sign * (move['to'] as num).toDouble(), min: min, max: max, step: step, show: text, tip: s.bgMoveToTip,
            onChanged: (v) => m.touch(() => move['to'] = sign * v), onDone: m.commit),
          _Slide(name: round ? s.bgMoveTurn : s.bgMoveEvery, value: (move['every'] as num).toDouble(), min: 2, max: 120, step: 1, start: 16,
            show: (v) => s.bgSeconds(v.round()), tip: s.bgMoveEveryTip, onChanged: (v) => m.touch(() => move['every'] = v), onDone: m.commit),
        ])),
    ]);
  }

  Widget _number(String name, Json of, String key, {double sign = 1, double min = 0, double max = 1, double step = .01, double? start,
      String Function(double)? show, String? tip, Color? dot, bool moves = true, int? part}) => _set(name, () => sign * of.number(key),
    (v) => of.setNumber(key, sign * v), of: moves ? of : null, key: key, sign: sign, min: min, max: max, step: step, start: start, show: show,
    tip: tip, dot: dot, part: part);

  Widget _menu<T>(String name, List<(T, String)> values, T selected, ValueChanged<T> put, String tip) => ChoiceMenu<T>(label: name, values: values,
    selected: selected, disclosure: true, flush: true, tooltip: tip, onSelect: (v) => m.change(() => put(v)));

  Widget _switch(String name, bool value, ValueChanged<bool> put, String tip) => MpTooltip(message: tip, excludeFromSemantics: true, child: MpSwitch(
    label: name, value: value, labelLines: 2, minHeight: t.height(36), onChanged: (v) => m.change(() => put(v))));

  String Function(double)? _count(List? counts, int knob) {
    final range = counts?.cast<List>().where((v) => v[0] == knob).firstOrNull;
    return range == null ? null : (v) => '${(range[1] + (range[2] - range[1]) * v).floor()}';
  }

  /// The head of a layer or a filter: what it is, and what can be done with it.
  List<Widget> _head(Json part, {required bool filter}) {
    final list = r[filter ? 'filters' : 'layers'] as List, at = m.at, on = part['on'] != false, name = m.nameOf(part, filter: filter);
    final under = m.r.art == null ? 0 : 1; // a work is the first layer
    final most = filter ? maxFilters : maxLayers, room = list.length < most && (filter || !c.isPicture(part.kind) || tools.pictures(r) < maxPictures);
    void move(int by) => m.arrange(() { list.insert(at + by, list.removeAt(at)); m.at = at + by; });
    return [
      Row(children: [
        ClipRRect(borderRadius: BorderRadius.circular(MpRadius.control), child: SizedBox(width: 72, height: 41,
          child: BackgroundStill(core: m.widget.setup.core, recipe: m.alone(part, layer: !filter), fallback: m.kindPicture(part.kind, filter: filter), blank: true))),
        const SizedBox(width: MpSpace.s2),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          MpTooltip(message: name, onlyWhenClipped: true, child: Semantics(container: true, header: true,
            child: Text(name, style: t.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis))),
          Text(filter ? s.bgFilterOf(at + 1, list.length) : s.bgLayerOf(at + under + 1, list.length + under), style: t.caption),
        ])),
      ]),
      const SizedBox(height: MpSpace.s1),
      Row(children: [
        MpButton(label: s.bgSwap, tooltip: filter ? s.bgSwapFilterTip : s.bgSwapLayerTip,
          onPressed: () => m.touch(() => m._open(filter ? _Shelf.filter : _Shelf.layer, replace: at,
            kind: filter ? '' : c.isObject(part.kind) ? '@objects' : c.patterns[part.kind]!['group'] as String))),
        const Spacer(),
        m._icon(on ? MpIcons.eye : MpIcons.eyeOff, on ? s.bgHide : s.bgShow, on ? s.bgHideTip : s.bgUnhideTip, () => m.change(() => part['on'] = !on)),
        m._icon(MpIcons.trash, s.bgRemove, s.bgRemoveTip, () => m.arrange(() { list.removeAt(at); m._settle(); })),
        // Used now and then, so these have their names in a menu.
        MpActionMenu(label: filter ? s.bgFilterMore : s.bgLayerMore, icon: MpIcons.more, alignRight: true, items: (close) {
          Widget row(MpIcons icon, String label, String tip, VoidCallback? run, {bool first = false}) => MpButton(icon: icon, label: label, tooltip: tip,
            kind: ButtonKind.ghost, expand: true, large: true, autofocus: first, onPressed: run == null ? null : () { close(); run(); });
          return [
            row(MpIcons.copy, s.bgCopy, s.bgCopyTip, first: true, !room ? null : () => m.arrange(() {
              list.insert(at + 1, copyOf(part)..addAll({if (!filter) 'seed': tools.random.nextDouble()}));
              m.at = at + 1;
            })),
            row(MpIcons.arrowLeft, s.bgEarlier, filter ? s.bgEarlierFilterTip : s.bgEarlierTip, at == 0 ? null : () => move(-1)),
            row(MpIcons.arrowRight, s.bgLater, filter ? s.bgLaterFilterTip : s.bgLaterTip, at == list.length - 1 ? null : () => move(1)),
            row(MpIcons.shuffle, s.bgShuffle, s.bgShuffleTip, () => m.change(() => tools.shuffle(part))),
            row(MpIcons.reset, s.bgReset, s.bgResetTip, () => m.change(() => list[at] = filter ? tools.filter(part.kind)
                : tools.layer(part.kind, {'file': part['file'], 'part': part['part']}))),
          ];
        }),
      ]),
    ];
  }

  Widget _grid(List<Widget> tiles, {int columns = 3}) => LayoutBuilder(builder: (context, box) {
    final width = (box.maxWidth - (columns - 1) * MpSpace.s1) / columns;
    return Wrap(spacing: MpSpace.s1, runSpacing: MpSpace.s1, children: [
      for (final tile in tiles) SizedBox(width: width - .01, height: BackgroundSetTile.lineHeight(t, width), child: tile)]);
  });

  /// The whole background with one thing changed, drawn small. Its picture follows the last finished change.
  Widget _tile(String name, bool selected, void Function(Json r) put) {
    final small = m.memo('style$name', () { final next = jsonDecode(m._last) as Json; put(next); return jsonEncode(next); });
    return BackgroundTile(name: name, selected: selected, onLeave: m.unlook,
      picture: BackgroundStill(core: m.widget.setup.core, recipe: small, fallback: m.waiting()),
      onLook: () => m.look(() => jsonDecode(small) as Json, name), onPressed: () => m.take(() => put(r)));
  }

  List<Widget> _styles(Json l) => [_grid([
    for (final g in c.styles.values) _tile(named(g, s), tools.styleOf(l) == g['key'],
      (r) => r.layers[m.at]['style'] = g['key'] == c.objects[l.kind]!['style'] ? '' : g['key'])])];

  List<Widget> _moods() {
    // One object sets the mood. Another one beside it changes neither the choice nor its order.
    final l = m.r.layers[tools.mainOf(m.r)], all = tools.moodsFor(l.kind), shown = m.allMoods ? all : all.take(9);
    return [
      _grid([for (final mood in shown) () {
        final dressed = m.memo('mood${mood['key']}', () => jsonEncode(tools.dress(jsonDecode(m._last) as Json, mood)));
        return BackgroundTile(name: named(mood, s), selected: dressed == m._last, onLeave: m.unlook,
          picture: BackgroundStill(core: m.widget.setup.core, recipe: dressed, fallback: m.waiting('$recipePath${l.kind}-${mood['key']}')),
          onLook: () => m.look(() => jsonDecode(dressed) as Json, named(mood, s)),
          onPressed: () => m.take(() { m.rename(_nameWith(l.kind, mood)); m.r = tools.dress(m.r, mood); m.at = tools.mainOf(m.r); }));
      }()]),
      const SizedBox(height: MpSpace.s1),
      Align(alignment: Alignment.centerLeft, child: MpButton(label: m.allMoods ? s.bgMoodsFewer : s.bgMoodsAll(all.length), kind: ButtonKind.quiet,
        tooltip: m.allMoods ? s.bgMoodsFewerTip : s.bgMoodsAllTip, onPressed: () => m.touch(() => m.allMoods = !m.allMoods))),
    ];
  }

  String _nameWith(String object, Json mood) {
    final ready = c.ready['$object-${mood['key']}'];
    return ready == null ? '${named(c.kind(object), s)}, ${named(mood, s).toLowerCase()}' : named(ready, s);
  }

  List<Widget> _places(Json l) {
    final a = c.objects[l.kind]!, names = [s.bgPlaceCentre, s.bgPlaceLeft, s.bgPlaceRight, s.bgPlaceLarge, s.bgPlaceBelow, s.bgPlaceAbove];
    return [
      LayoutBuilder(builder: (context, box) => Wrap(spacing: MpSpace.s1, runSpacing: MpSpace.s1, children: [
        for (final (i, name) in names.indexed) () {
          final p = tools.place(l.kind, i), high = (a['high'] as num) * p.scale, wide = high * (a['ratio'] as num) * 9 / 16;
          final here = (l.number('x') - p.x).abs() + (l.number('y') - p.y).abs() + (l.number('scale') - p.scale).abs() < .02;
          void put(Json r) => r.layers[m.at].addAll({'x': p.x, 'y': p.y, 'scale': p.scale});
          return SizedBox(width: (box.maxWidth - 2 * MpSpace.s1) / 3 - .01, child: _Choice(name: name, selected: here, height: 48,
            onLook: () => m.look(() { final next = copyOf(r); put(next); return next; }, name), onLeave: m.unlook, onPressed: () => m.take(() => put(r)),
            child: Center(child: AspectRatio(aspectRatio: 16 / 9, child: DecoratedBox(decoration: BoxDecoration(border: Border.all(color: t.c.strokeStrong)),
              child: CustomPaint(painter: _Spot(Rect.fromCenter(center: Offset(.5 + p.x * 9 / 16, .5 + p.y + (a['y'] as num)), width: wide, height: high),
                here ? t.c.text1 : t.c.text3)))))));
        }(),
      ])),
      const SizedBox(height: MpSpace.s1),
    ];
  }

  List<Widget> _layer(Json l) {
    final object = c.isObject(l.kind), a = c.objects[l.kind], d = c.patterns[l.kind], own = l['colors'] as List?;
    final knobs = c.knobs(l.kind), start = (object ? c.json['objectLook'] : d!['look']) as List;
    final lightTips = [s.bgLightFromTip, s.bgLightBehindTip, s.bgFollowTip];
    final where = _block('place', s.bgPlace, [
      if (object && a!['full'] != true) ..._places(l),
      // A pattern has a size of its own as well, such as that of the snowflakes.
      _number(object ? s.bgScale : s.bgScalePattern, l, 'scale', min: .2, max: 4, step: .02, start: 1, show: (v) => '${(v * 100).round()}%', tip: object ? s.bgScaleTip : s.bgScalePatternTip),
      _number(s.bgAcross, l, 'x', min: -1, start: 0, tip: s.bgDragTip),
      _number(s.bgUp, l, 'y', sign: -1, min: -.7, max: .7, start: 0, tip: s.bgDragTip),
    ]);
    final turned = _block('turn', s.bgTurnBlock, [
      if (object) _switch(s.bgFlip, l['flip'] == true, (v) => l['flip'] = v, s.bgFlipTip),
      if (d?['shader'] != 25) _number(s.bgTurn, l, 'turn', min: -180, max: 180, step: 1, start: 0, show: _degrees),
      _number(s.bgLean, l, 'lean', min: -75, max: 75, step: 1, start: 0, show: _degrees, tip: s.bgLeanTip),
      _number(s.bgTilt, l, 'tilt', min: -75, max: 75, step: 1, start: 0, show: _degrees, tip: s.bgTiltTip),
      _number(s.bgRepeat, l, 'repeat', min: 1, max: 8, step: 1, start: 1, show: (v) => '${v.round()}', tip: s.bgRepeatTip, moves: false),
      _menu(s.bgArea, [for (final (i, n) in [s.bgAreaAll, s.bgAreaTop, s.bgAreaBottom, s.bgAreaEdge, s.bgAreaMiddle].indexed) (i, n)],
        l['area'] as int, (v) => l['area'] = v, s.bgAreaTip),
    ]);
    return [
      ..._head(l, filter: false),
      if (l.kind == 'gambar') _plain(s.bgPicture, [_Pictures(m, l)]),
      // A mood is everything around an object. Over a picture of the church year that picture is it.
      if (object) ...[_block('style', s.bgStyle, _styles(l)), if (r.art == null) _block('mood', s.bgMoodWhole, _moods()), where],
      _block(object ? 'light' : 'shape', object ? s.bgLighting : s.bgShape, [
        for (final (i, k) in knobs.indexed) if (!object || i < 2 || tools.styleOf(l) == 'nyata')
          _number(named(k, s), l, 'look$i', start: (start[i] as num).toDouble(), tip: object ? lightTips[i] : null,
            show: object ? [(double v) => v < .4 ? s.bgFromLeft : v > .6 ? s.bgFromRight : s.bgFromAbove, (double v) => v > .6 ? s.bgSilhouette : _percent(v),
              _percent][i] : _count(d!['counts'] as List?, i)),
        if (!c.isPicture(l.kind)) Padding(padding: const EdgeInsets.only(top: MpSpace.s0), child: Align(alignment: Alignment.centerLeft, child: MpButton(
          label: s.bgArrange, icon: MpIcons.shuffle, tooltip: s.bgArrangeTip, onPressed: () => m.change(() => l['seed'] = tools.random.nextDouble())))),
      ]),
      if (!object) where,
      _block('motion', s.bgMotion, [
        _speed(l),
        _number(s.bgWarp, l, 'warp', start: 0, tip: s.bgWarpTip),
        MpReveal(visible: l.number('warp') > 0 || l.moves['warp'] != null, child: _number(s.bgWarpSize, l, 'warpSize', start: .5, tip: s.bgWarpSizeTip)),
      ]),
      _block('look', s.bgLook, [
        _number(s.bgLight, l, 'light', max: 2, start: 1),
        _number(s.bgContrast, l, 'contrast', start: .5),
        _number(s.bgOpacity, l, 'opacity', start: 1, tip: s.bgOpacityTip),
        _menu(s.bgBlend, [for (final (i, n) in [s.bgBlendCover, s.bgBlendAdd, s.bgBlendScreen, s.bgBlendDarken, s.bgBlendDifference, s.bgBlendContrast].indexed) (i, n)],
          l['blend'] as int, (v) => l['blend'] = v, s.bgBlendTip),
        _menu(s.bgShownIn, [(0, s.bgWholeSong), (1, s.bgVerse), (2, s.bgChorus), (3, s.bgBridge)], l['part'] as int,
          (v) { l['part'] = v; if (v > 0) m.part = v - 1; }, s.bgShownInTip),
      ]),
      turned,
      _block('colour', s.bgColours, [
        _number(s.bgSecond, l, 'second', start: .45, dot: _colour4(own == null ? tools.colors(r)[4] : own[3] as String), tip: s.bgSecondTip),
        _switch(s.bgOwn, own != null, (v) { if (v) { l['colors'] = tools.colors(r).sublist(1); } else { l.remove('colors'); } }, s.bgOwnTip),
        if (own != null) ..._swatches(_tones.sublist(1), own.cast<String>(), (i, v) => own[i] = v),
      ]),
    ];
  }

  /// A picture of the church year. What lies over it, its colours and the whole have their own parts, like in every background.
  List<Widget> _art(Json art) {
    final style = c.artStyles[art['style']]!, kinds = tools.artKinds(art), like = tools.artLike(art['style'] as String, art['symbol'] as String, m._season);
    // The names follow the pointer, like the preview.
    final shown = m.peek?.recipe.art ?? art;
    void Function() trial(void Function(Json art) put, String name) => () => m.look(() { final next = copyOf(r); put(next.art!); return next; }, name);
    Widget number(Json setting, String key, {String Function(double)? show, String? tip}) => _number(setting['name'] == null ? '' : named(setting, s), art, key,
      min: (setting['from'] as num).toDouble(), max: (setting['to'] as num).toDouble(), start: (like[key] as num).toDouble(), show: show, tip: tip, moves: false);
    final more = c.artSettings, side = [s.bgPlaceLeft, s.bgPlaceCentre, s.bgPlaceRight];
    return [
      _title(named(c.artStyles[shown['style']]!, s)),
      Text(named(c.artStyles[shown['style']]!, s, 'note'), style: t.caption),
      if (r.layers.isNotEmpty) const SizedBox(height: MpSpace.s1),
      if (r.layers.isNotEmpty) Align(alignment: Alignment.centerLeft, child: MpButton(label: s.bgRemove, icon: MpIcons.trash, tooltip: s.bgRemoveTip,
        onPressed: () => m.arrange(() {
          // The layers keep their colours.
          r..['colors'] = tools.colors(r)..['hue'] = 0..remove('art')..remove('chorusPalette');
          m._settle();
        }))),
      _block('style', s.bgStyle, [LayoutBuilder(builder: (context, box) => Wrap(spacing: MpSpace.s1, runSpacing: MpSpace.s1, children: [
        for (final v in c.artStyles.values) () {
          void put(Json art) => tools.restyle(art, v['key'] as String, symbol: m._symbol, season: m._season);
          return RestRegion(onRest: trial(put, named(v, s)), onLeave: m.unlook, child: m._node(m.stylePicture(v['key'] as String), named(v, s),
            v['key'] == art['style'], () => m.draw(put), width: (box.maxWidth - 3 * MpSpace.s1) / 4 - .01, lines: 2));
        }()]))]),
      if (kinds.isNotEmpty) _plain(named(style['kinds'] as Json, s), [LayoutBuilder(builder: (context, box) => Wrap(spacing: MpSpace.s1, runSpacing: MpSpace.s1, children: [
        for (final k in kinds) () {
          void put(Json art) => art.addAll(k['set'] as Json);
          return RestRegion(onRest: trial(put, named(k, s)), onLeave: m.unlook, child: m._node(
            appPicture('assets/backgrounds/ready/${tools.kindWork(art['style'] as String, k, m._season)}.webp'), named(k, s), k == tools.artKind(art), () => m.draw(put),
            width: (box.maxWidth - 3 * MpSpace.s1) / 4 - .01, lines: 3));
        }()]))]),
      if (style['symbol'] == true) _plain(s.bgSymbol, now: c.artSymbols[shown['symbol']] == null ? '' : named(c.artSymbols[shown['symbol']]!, s), [
        _tight(7, 1, [for (final v in c.artSymbols.values) if (c.shows(art['style'], v['key'])) () {
          void put(Json art) => tools.resymbol(art, v['key'] as String, season: m._season);
          return _Look(name: named(v, s), selected: v['key'] == art['symbol'], onLook: trial(put, named(v, s)), onLeave: m.unlook, onPressed: () => m.draw(put),
            child: Padding(padding: const EdgeInsets.all(MpSpace.s0), child: appPicture('assets/backgrounds/symbol/${v['key']}.webp', fit: BoxFit.contain,
              missing: Center(child: Text(named(v, s), style: t.caption, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis)))));
        }()])]),
      _plain(s.bgSettings, [
        _number(s.bgLight, art, 'light', start: .6, moves: false),
        if (style['size'] case final List name) number({'name': name, 'from': 0, 'to': 1}, 'size'),
        for (final k in tools.artKnobs(art)) number(k, k['set'] as String),
        number(more['from']!, 'from', show: (v) => side[v < -.33 ? 0 : v > .33 ? 2 : 1]),
      ]),
    ];
  }

  /// Small pictures side by side, [columns] in a row.
  Widget _tight(int columns, double shape, List<Widget> tiles) => LayoutBuilder(builder: (context, box) {
    final width = (box.maxWidth - (columns - 1) * MpSpace.s0) / columns;
    return Wrap(spacing: MpSpace.s0, runSpacing: MpSpace.s0, children: [for (final tile in tiles) SizedBox(width: width - .01, height: width * shape, child: tile)]);
  });

  Widget _speed(Json part) => _number(s.bgSpeed, part, 'speed', max: 3, step: .05, start: 1, show: _times, tip: s.bgSpeedTip);

  Color _colour4(String hex) => Color(0xff000000 | int.parse(hex.substring(1), radix: 16));

  List<Widget> _filter(Json f) {
    final d = c.filters[f.kind]!, knobs = d['knobs'] as List;
    return [
      ..._head(f, filter: true),
      _plain(s.bgSettings, [
        for (final (i, key) in const ['amount', 'size'].indexed) _number((knobs[i] as List)[s.localeName.startsWith('id') ? 0 : 1] as String, f, key,
          start: (d[key] as num).toDouble(), show: _count(d['counts'] as List?, i)),
      ]),
      if (_moving.contains(d['shader'])) _plain(s.bgMotion, [_speed(f)]),
    ];
  }

  List<String> get _tones => [s.bgToneGround, s.bgToneDark, s.bgToneMain, s.bgToneLight, s.bgToneSecond];

  List<Widget> _swatches(List<String> names, List<String> colours, void Function(int, String) put) => [
    for (final (i, name) in names.indexed) Padding(padding: const EdgeInsets.only(top: MpSpace.s1), child: OutputColourWell(
      swatches: false, color: colorOfHex(colours[i])!, onChanged: (v) => m.change(() => put(i, hexOf(v)), fade: false),
      header: (well) => Row(children: [Expanded(child: Text(name, style: t.body)), SizedBox(width: 128 * t.textScale, child: well)]))),
  ];

  List<Widget> _colour() {
    final art = r.art, shown = m.peek?.recipe ?? r;
    return [
      _title(s.bgColoursOf),
      if (art != null) _plain(s.bgPalette, now: shown.art?['colors'] != null || shown.number('hue') != 0 ? s.bgOwnColours : named(c.artPalettes[shown.art?['palette']]!, s), [
        _tight(6, .62, [for (final p in c.artPalettes.values) () {
          void put(Json r) { r['hue'] = 0; r.art!..['palette'] = p['key']..remove('colors'); }
          return _Look(name: named(p, s), selected: art['colors'] == null && r.number('hue') == 0 && p['key'] == art['palette'],
            onLook: () => m.look(() { final next = copyOf(r); put(next); return next; }, named(p, s)), onLeave: m.unlook, onPressed: () => m.take(() => put(r)),
            child: ClipRRect(borderRadius: BorderRadius.circular(4), child: _Ramp((p['colors'] as List).cast(), const [46, 32, 22])));
        }()])])
      else _plain(s.bgPalette, [LayoutBuilder(builder: (context, box) => Wrap(spacing: MpSpace.s1, runSpacing: MpSpace.s1, children: [
        for (final p in c.palettes.values) SizedBox(width: (box.maxWidth - 2 * MpSpace.s1) / 3 - .01, child: _Choice(name: named(p, s),
          height: 30, selected: r['colors'] == null && r.number('hue') == 0 && r['palette'] == p['key'],
          onLook: () => m.look(() => copyOf({...r, 'palette': p['key'], 'hue': 0})..remove('colors'), named(p, s)), onLeave: m.unlook,
          onPressed: () => m.take(() => r..addAll({'palette': p['key'], 'hue': 0})..remove('colors')),
          child: _Ramp((p['colors'] as List).cast())))]))]),
      _plain(s.bgAdjust, [
        _number(s.bgHue, r, 'hue', min: -180, max: 180, step: 1, start: 0, show: _degrees, tip: s.bgHueTip, moves: art == null),
        if (art != null) ..._swatches([s.bgToneGround, s.bgToneMain, s.bgToneLight], tools.inks(r), (i, v) { art['colors'] = tools.inks(r)..[i] = v; r['hue'] = 0; })
        else ..._swatches(_tones, tools.colors(r), (i, v) { r['colors'] = tools.colors(r)..[i] = v; r['hue'] = 0; }),
      ]),
    ];
  }

  List<Widget> _whole() {
    final art = r.art, more = c.artSettings;
    // A picture of the church year has none of these three until someone asks for them.
    final glow = art == null ? .3 : 0.0, edge = art == null ? .45 : 0.0;
    return [
      _title(s.bgWholeOf),
      _plain(s.bgLook, [
        _number(s.bgLight, r, 'light', max: 1.6, start: 1),
        _number(s.bgContrast, r, 'contrast', start: .5),
        _number(s.bgSaturation, r, 'saturation', max: 2, start: 1, tip: s.bgSaturationTip),
        _number(s.bgWarmth, r, 'warmth', min: -1, start: 0, tip: s.bgWarmthTip),
        _number(s.bgGlow, r, 'glow', start: glow, tip: s.bgGlowTip),
        _number(s.bgGlowSize, r, 'glowSize', start: .5),
        _number(s.bgEdge, r, 'edge', start: edge),
        art == null ? _number(s.bgGrain, r, 'grain', start: .25, tip: s.bgGrainTip, moves: false) : _number(s.bgGrain, art, 'grain', start: .45, tip: s.bgGrainTip, moves: false),
      ]),
      _plain(s.bgMotion, [_number(s.bgSpeedAll, r, 'speed', max: 3, step: .05, start: 1, show: _times, tip: s.bgSpeedAllTip, moves: false)]),
      _plain(s.bgSongParts, [
        Text(s.bgSongPartsHint, style: t.caption),
        const SizedBox(height: MpSpace.s1),
        _number(s.bgRiseChorus, r, 'chorus', start: .6, tip: s.bgRiseTip, moves: false, part: 1),
        _number(s.bgRiseBridge, r, 'bridge', start: .35, tip: s.bgRiseTip, moves: false, part: 2),
        _menu<String>(s.bgChorusColour, [('', s.bgChorusSame), for (final p in (art == null ? c.palettes : c.artPalettes).values) (p['key'] as String, named(p, s))],
          r['chorusPalette'] as String? ?? '', (v) { if (v.isEmpty) { r.remove('chorusPalette'); } else { r['chorusPalette'] = v; } m.part = 1; }, s.bgChorusColourTip),
      ]),
      _plain(s.bgLyrics, [art == null ? _switch(s.bgProtect, r['protect'] == true, (v) => r['protect'] = v, s.bgProtectTip)
        : _set(named(more['calm']!, s), () => r['protect'] == true ? art.number('calm') : 0, (v) { art['calm'] = v; r['protect'] = v > 0; }, start: .72, tip: s.bgShadeTip)]),
    ];
  }
}

/// The pictures of the media library, for the layer that shows one.
class _Pictures extends StatefulWidget {
  const _Pictures(this.m, this.layer);
  final _BackgroundMakerState m;
  final Json layer;

  @override
  State<_Pictures> createState() => _PicturesState();
}

class _PicturesState extends State<_Pictures> {
  List<MediaAsset>? _assets;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    List<MediaAsset> found = const [];
    try {
      found = (await widget.m.widget.setup.core.request(Request(listMedia: ListMedia()))).mediaShelf.assets.where((a) => !a.video && !a.missing).toList();
    } on CoreError {
      // The empty text says where pictures come from.
    }
    if (mounted) setState(() => _assets = found);
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.m, s = m.s, t = m.t, list = _assets;
    if (list == null) return SizedBox(height: t.height(80));
    if (list.isEmpty) return Text(s.bgPicturesNone, style: t.body);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(s.bgPicturesHint, style: t.caption), const SizedBox(height: MpSpace.s1),
      LayoutBuilder(builder: (context, box) {
        final width = (box.maxWidth - MpSpace.s1) / 2, high = width * 9 / 16 + t.height(48), rows = (list.length / 2).ceil();
        return SizedBox(height: math.min(rows * high + (rows - 1) * MpSpace.s1, high * 2.5), child: GridView.builder(controller: _scroll, itemCount: list.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisExtent: high, mainAxisSpacing: MpSpace.s1, crossAxisSpacing: MpSpace.s1),
          itemBuilder: (context, i) => BackgroundTile(name: list[i].name, selected: widget.layer['file'] == list[i].path,
            onPressed: () => m.change(() => widget.layer['file'] = list[i].path),
            picture: WithLibraryPoster(cache: m.posters, media: list[i], builder: (context, poster) => poster == null ? ColoredBox(color: t.c.bgRaised)
              : posterImage(poster, fit: BoxFit.cover, fallback: ColoredBox(color: t.c.bgRaised))))));
      }),
    ]);
  }
}

/// A small choice with its own drawing: a palette or a place on the screen.
class _Choice extends StatelessWidget {
  const _Choice({required this.name, required this.selected, required this.height, required this.child, required this.onPressed,
    required this.onLook, required this.onLeave});
  final String name;
  final bool selected;
  final double height;
  final Widget child;
  final VoidCallback onPressed, onLook, onLeave;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return RestRegion(onRest: onLook, onLeave: onLeave, child: Pressable(
      semanticLabel: name, selected: selected, onPressed: onPressed, builder: (context, state) => FocusRing(show: state.focused, child: AnimatedContainer(
        duration: state.pressed ? Duration.zero : t.dur(MpMotion.durPress), curve: MpMotion.easeOut, padding: const EdgeInsets.all(MpSpace.s0),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(MpRadius.control), color: selected ? t.c.select : state.hovered ? t.c.bgControlHover : null,
          border: Border.all(color: selected ? t.c.selectStroke : t.c.strokeSubtle)),
        child: Column(children: [
          SizedBox(height: height, child: ClipRRect(borderRadius: BorderRadius.circular(4), child: child)),
          const SizedBox(height: MpSpace.s0),
          Text(name, semanticsLabel: '', maxLines: 1, overflow: TextOverflow.ellipsis, style: t.caption.copyWith(color: selected || state.hovered ? t.c.text1 : t.c.text2)),
        ])))));
  }
}

/// A picture that is small enough to do without its name: a symbol or three colours. The heading above names it.
class _Look extends StatelessWidget {
  const _Look({required this.name, required this.selected, required this.child, required this.onPressed, required this.onLook, required this.onLeave});
  final String name;
  final bool selected;
  final Widget child;
  final VoidCallback onPressed, onLook, onLeave;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return RestRegion(onRest: onLook, onLeave: onLeave, child: Pressable(semanticLabel: name, selected: selected, onPressed: onPressed,
      builder: (context, state) => FocusRing(show: state.focused, child: AnimatedContainer(
        duration: state.pressed ? Duration.zero : t.dur(MpMotion.durPress), curve: MpMotion.easeOut, padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(MpRadius.control), color: selected ? t.c.select : state.hovered ? t.c.bgControlHover : t.c.bgRaised),
        foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(MpRadius.control),
          border: Border.all(width: selected ? 2 : 1, color: selected ? t.c.text1 : state.hovered ? t.c.strokeStrong : t.c.strokeSubtle)),
        child: child))));
  }
}

class _Spot extends CustomPainter {
  _Spot(this.place, this.color);
  final Rect place;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTRB(place.left * size.width, place.top * size.height, place.right * size.width, place.bottom * size.height),
      const Radius.circular(3)), Paint()..color = color);
  }

  @override
  bool shouldRepaint(_Spot old) => old.place != place || old.color != color;
}

/// A setting on a line: drag, click, arrow keys. A double click brings back the value it started with.
class _Slide extends StatefulWidget {
  const _Slide({required this.name, required this.value, this.min = 0, this.max = 1, this.step = .01, this.start, this.show, this.tip, this.dot, this.to,
    this.wave, required this.onChanged, required this.onDone});
  final String name;
  final double value, min, max, step;
  final double? start, to;
  final String Function(double)? show;
  final String? tip;
  final Color? dot;
  /// Lets the value move by itself.
  final ({bool on, VoidCallback onPressed})? wave;
  final ValueChanged<double> onChanged;
  final VoidCallback onDone;

  @override
  State<_Slide> createState() => _SlideState();
}

class _SlideState extends State<_Slide> {
  bool _focus = false, _hover = false, _drag = false;
  DateTime _tapped = DateTime(2000);
  late final _node = FocusNode(debugLabel: widget.name);

  String _text(double v) => widget.show?.call(v) ?? '${(v * 100).round()}';
  double _fit(double v) => ((v / widget.step).round() * widget.step).clamp(widget.min, widget.max).toDouble();
  void _at(double x, double width) {
    final v = _fit(widget.min + ((x - 8) / (width - 16)).clamp(0.0, 1.0) * (widget.max - widget.min));
    if (v != widget.value) widget.onChanged(v);
  }
  void _by(double steps) {
    widget.onChanged(_fit(widget.value + steps * math.max(widget.step, (widget.max - widget.min) / 50)));
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) widget.onDone(); });
  }

  KeyEventResult _key(FocusNode node, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    switch (e.logicalKey) {
      case LogicalKeyboardKey.arrowRight || LogicalKeyboardKey.arrowUp: _by(1);
      case LogicalKeyboardKey.arrowLeft || LogicalKeyboardKey.arrowDown: _by(-1);
      case LogicalKeyboardKey.pageUp: _by(10);
      case LogicalKeyboardKey.pageDown: _by(-10);
      case LogicalKeyboardKey.home: _by(-50);
      case LogicalKeyboardKey.end: _by(50);
      default: return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context), s = S.of(context), span = widget.max - widget.min;
    double part(double v) => ((v - widget.min) / span).clamp(0.0, 1.0);
    final value = _text(widget.value), step = math.max(widget.step, span / 50);
    final track = Semantics(slider: true, label: widget.name, value: value, focusable: true, focused: _focus, enabled: true,
      increasedValue: _text(_fit(widget.value + step)), decreasedValue: _text(_fit(widget.value - step)), onIncrease: () => _by(1), onDecrease: () => _by(-1),
      child: Focus(focusNode: _node, onKeyEvent: _key, onFocusChange: (v) => setState(() => _focus = v), child: MouseRegion(cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true), onExit: (_) => setState(() => _hover = false),
        child: LayoutBuilder(builder: (context, box) => GestureDetector(behavior: HitTestBehavior.opaque, excludeFromSemantics: true,
          onTapDown: (e) => _at(e.localPosition.dx, box.maxWidth),
          onTapUp: (e) {
            final now = DateTime.now(), twice = now.difference(_tapped) < const Duration(milliseconds: 350);
            _tapped = now;
            if (twice && widget.start != null) widget.onChanged(widget.start!);
            WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) widget.onDone(); });
          },
          onHorizontalDragStart: (e) { setState(() => _drag = true); _at(e.localPosition.dx, box.maxWidth); },
          onHorizontalDragUpdate: (e) => _at(e.localPosition.dx, box.maxWidth),
          onHorizontalDragEnd: (_) { setState(() => _drag = false); widget.onDone(); },
          onHorizontalDragCancel: () => _drag ? setState(() => _drag = false) : null,
          child: SizedBox(height: t.height(28), child: CustomPaint(painter: _Track(part(widget.value), widget.start == null ? null : part(widget.start!),
            widget.to == null ? null : part(widget.to!), t.c.bgControlPress, _hover || _drag ? t.c.text1 : t.c.text2, t.c.strokeStrong,
            _drag ? 8 : _hover ? 7.5 : 7))))))));
    return Row(children: [
      // A row without the wave button has room for its name on one line.
      SizedBox(width: (widget.wave == null ? 164 : 120) * t.textScale, child: MpTooltip(message: [widget.tip ?? '${widget.name}.', if (widget.start != null) s.bgSliderReset].join(' '),
        excludeFromSemantics: true, child: Row(children: [
          // Keeps a name of two lines apart from the next one.
          Flexible(child: Padding(padding: const EdgeInsets.symmetric(vertical: MpSpace.s0),
            child: Text(widget.name, style: t.body, semanticsLabel: '', maxLines: 2, overflow: TextOverflow.ellipsis))),
          if (widget.dot != null) Padding(padding: const EdgeInsets.only(left: MpSpace.s1), child: Container(width: 10, height: 10,
            decoration: BoxDecoration(color: widget.dot, shape: BoxShape.circle, border: Border.all(color: t.c.strokeStrong)))),
        ]))),
      Expanded(child: FocusRing(show: _focus && FocusManager.instance.highlightMode == FocusHighlightMode.traditional && !_drag, child: track)),
      SizedBox(width: 50 * t.textScale, child: Padding(padding: const EdgeInsets.only(left: MpSpace.s0), child: ExcludeSemantics(child: Text(value,
        style: t.caption.copyWith(color: t.c.text1, fontFeatures: const [FontFeature.tabularFigures()]), textAlign: TextAlign.right, maxLines: 1, overflow: TextOverflow.fade, softWrap: false)))),
      if (widget.wave case final wave?) Padding(padding: const EdgeInsets.only(left: MpSpace.s0), child: MpButton(icon: MpIcons.wave, kind: ButtonKind.ghost, selected: wave.on, semanticLabel: '${s.bgMoveItself}: ${widget.name}',
        tooltip: wave.on ? s.bgMoveOffTip : s.bgMoveOnTip, onPressed: wave.onPressed)),
    ]);
  }
}

class _Track extends CustomPainter {
  _Track(this.at, this.start, this.to, this.empty, this.fill, this.mark, this.thumb);
  final double at, thumb;
  final double? start, to;
  final Color empty, fill, mark;

  @override
  void paint(Canvas canvas, Size size) {
    double x(double v) => 8 + v * (size.width - 16);
    final y = size.height / 2;
    void bar(double a, double b, Color color) => canvas.drawRRect(RRect.fromRectAndRadius(
      Rect.fromLTRB(math.min(a, b), y - 2, math.max(a, b), y + 2), const Radius.circular(2)), Paint()..color = color);
    bar(x(0), x(1), empty);
    if (start case final v?) canvas.drawRect(Rect.fromCenter(center: Offset(x(v), y), width: 2, height: 10), Paint()..color = mark);
    // A value that moves by itself shows the way it goes. Otherwise the bar grows from the left.
    if (to case final v?) {
      bar(x(at), x(v), fill.withValues(alpha: .55));
      canvas.drawCircle(Offset(x(v), y), 4, Paint()..color = fill);
    } else {
      bar(x(0), x(at), fill);
    }
    canvas.drawCircle(Offset(x(at), y), thumb, Paint()..color = fill);
  }

  @override
  bool shouldRepaint(_Track old) => old.at != at || old.start != start || old.to != to || old.fill != fill || old.empty != empty || old.thumb != thumb;
}
