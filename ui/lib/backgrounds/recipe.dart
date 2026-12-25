import 'dart:convert';
import 'dart:math' as math;

import '../l10n/strings.dart';
import 'catalog.dart';

/// A recipe is plain data, the same names as the crate `background`. Every setting left out has its
/// default there and here.
const _recipe = <String, Object?>{
  'palette': 'biru-terang', 'hue': 0, 'light': 1, 'contrast': .5, 'saturation': 1, 'warmth': 0, 'glow': .3, 'glowSize': .5,
  'grain': .25, 'edge': .45, 'speed': 1, 'protect': true, 'chorus': .6, 'bridge': .35, 'main': 0, 'moves': <String, Object?>{},
};
const layerDefaults = <String, Object?>{
  'opacity': 1, 'warp': 0, 'warpSize': .5, 'area': 0, 'scale': 1, 'turn': 0, 'x': 0, 'y': 0, 'light': 1, 'contrast': .5,
  'seed': 0, 'second': .45, 'speed': 1, 'on': true, 'lean': 0, 'tilt': 0, 'repeat': 1, 'part': 0, 'flip': false,
  'style': '', 'file': '', 'moves': <String, Object?>{},
};
const _filter = <String, Object?>{'speed': 1, 'on': true, 'moves': <String, Object?>{}};
/// A picture of the church year, as most of the ready ones have it.
const artDefaults = <String, Object?>{
  'symbol': '', 'others': <String>[], 'size': .5, 'light': .6, 'from': -.5, 'calm': .72, 'place': 0, 'grain': .45, 'kind': 0, 'rise': 0, 'seed': 3,
};

Json copyOf(Json v) => jsonDecode(jsonEncode(v)) as Json;

extension RecipeParts on Json {
  List<Json> get layers => (this['layers'] as List).cast<Json>();
  List<Json> get filters => (this['filters'] as List).cast<Json>();
  Json get moves => this['moves'] as Json;
  /// The picture of the church year under the layers. Null: this background is made of layers only.
  Json? get art => this['art'] as Json?;
  String get kind => this['kind'] as String;
  /// "scale", or "look1" for the second setting of a pattern.
  double number(String key) => (key.startsWith('look')
      ? (this['look'] as List)[int.parse(key.substring(4))] as num : this[key] as num).toDouble();
  void setNumber(String key, double v) {
    if (key.startsWith('look')) { (this['look'] as List)[int.parse(key.substring(4))] = v; } else { this[key] = v; }
  }
}

/// What a work of the church year gets from the glow, edge and grain of the whole until someone sets them: nothing.
/// Before 1.86 it did not use them, and it was kept with the values of a background with layers.
const _bare = <String, Object?>{'glow': 0, 'edge': 0, 'grain': 0};

/// The recipe with every setting written out, free to change.
Json complete(Json r) => copyOf({
  ..._recipe, ...r,
  if (r.art != null && !['layers', 'filters'].any((k) => (r[k] as List? ?? const []).isNotEmpty) && _bare.keys.every((k) => (r[k] ?? _recipe[k]) == _recipe[k]))
    ..._bare,
  'layers': [for (final l in r['layers'] as List? ?? const []) {...layerDefaults, ...l as Json}],
  'filters': [for (final f in r['filters'] as List? ?? const []) {..._filter, ...f as Json}],
  if (r.art case final art?) 'art': {...artDefaults, ...art},
});

final _random = math.Random();

class Recipes {
  Recipes(this.c, [math.Random? random]) : random = random ?? _random;
  final BackgroundCatalog c;
  final math.Random random;

  Json layer(String kind, [Json more = const {}]) => copyOf({
    ...layerDefaults, 'kind': kind, 'look': c.isObject(kind) ? c.json['objectLook'] : c.patterns[kind]!['look'],
    'blend': c.patterns[kind]?['blend'] ?? 0, ...more,
  });
  Json filter(String kind) => copyOf({..._filter, 'kind': kind, 'amount': c.filters[kind]!['amount'], 'size': c.filters[kind]!['size']});

  String styleOf(Json layer) => (layer['style'] as String).isEmpty ? c.objects[layer.kind]!['style'] as String : layer['style'] as String;

  /// The layer someone wants to change first: the one the recipe names, or its first object.
  int mainOf(Json r) {
    final main = r['main'] as int;
    if (main < r.layers.length) return main;
    return math.max(0, r.layers.indexWhere((l) => c.isObject(l.kind)));
  }

  int pictures(Json r) => r.layers.where((l) => c.isPicture(l.kind)).length;

  /// Five colours. Those of a church-year picture are made from its own three, as in the crate `background`.
  List<String> colors(Json r) {
    if (r.art == null) return _own(r);
    final [ground, main, light] = inks(r);
    return [ground, mixed(ground, main, .45), main, light, mixed(main, light, .5)];
  }
  List<String> _own(Json r) => [
    for (final v in (r['colors'] ?? c.palettes[r['palette']]!['colors']) as List) turned(v as String, r.number('hue'))];

  // The pictures of the church year.

  /// Base, main and light.
  List<String> artColors(Json art) =>
      ((art['colors'] ?? (c.artPalettes[art['palette']] ?? c.artPalettes.values.first)['colors']) as List).cast<String>();

  /// The same, with the colours of the whole background shifted.
  List<String> inks(Json r) => [for (final v in artColors(r.art!)) turned(v, r.number('hue'))];

  /// The settings that only some styles have, with their names and ends.
  List<Json> artKnobs(Json art) => ((c.artStyles[art['style']]!['knobs'] ?? const []) as List).cast<Json>();

  /// The kinds of a style, such as a round window, and which of them this picture is.
  List<Json> artKinds(Json art) => (((c.artStyles[art['style']]!['kinds'] as Json?)?['options'] ?? const []) as List).cast<Json>();
  Json? artKind(Json art) => artKinds(art).where((o) => _isKind(art, o)).firstOrNull;
  bool _isKind(Json art, Json kind) => (kind['set'] as Json).entries.every((e) => (art[e.key] as num).round() == e.value);

  late final _works = [for (final b in c.ready.values) if ((b['recipe'] as Json).art case final art?)
    (id: b['id'] as String, art: {...artDefaults, ...art}, season: b['group'] as String)];
  // The styles where the height goes with the symbol: it differs there, or too few symbols are shown to tell.
  late final _raised = {for (final style in c.artStyles.keys) if (_works.where((w) => w.art['style'] == style) case final there)
    if ({for (final w in there) w.art['rise']} case final heights when heights.length > 1
        || !heights.contains(0) && {for (final w in there) w.art['symbol']}.length < 3) style};

  /// The ready picture in this style that is closest: of the same symbol, or else of the same season. Another
  /// symbol takes its own size and height there, so that it is not cut off and its telling part stays above the words.
  Json artLike(String style, String symbol, String season) {
    int close(({String id, Json art, String season}) w) => (symbol.isNotEmpty && w.art['symbol'] == symbol ? 2 : 0) + (w.season == season ? 1 : 0);
    final there = _works.where((w) => w.art['style'] == style), same = _works.where((w) => w.art['symbol'] == symbol);
    final like = there.fold<({String id, Json art, String season})?>(null, (best, w) => best == null || close(w) > close(best) ? w : best)?.art ?? artDefaults;
    if (symbol.isEmpty || like['symbol'] == symbol) return like;
    return {...like, 'symbol': symbol, if (same.isNotEmpty) 'size': math.min(like.number('size'), same.map((w) => w.art.number('size')).reduce(math.max)),
      if (_raised.contains(style)) 'rise': same.where((w) => _raised.contains(w.art['style'])).firstOrNull?.art['rise'] ?? 0};
  }

  /// A ready picture that shows this kind of a style, of the same season when there is one.
  String? kindWork(String style, Json kind, String season) {
    final all = _works.where((w) => w.art['style'] == style && _isKind(w.art, kind));
    return (all.where((w) => w.season == season).firstOrNull ?? all.firstOrNull)?.id;
  }

  /// Another style with the same symbol, colours and light. Its size, place and kind come from the closest ready picture.
  /// [symbol]: the one to bring back after a style without one, or with only some of them.
  void restyle(Json art, String style, {String symbol = '', String season = ''}) {
    if (art['symbol'] != '' && (symbol.isEmpty || !c.picks(art['style']))) symbol = art['symbol'] as String;
    if (symbol.isEmpty || !c.shows(style, symbol)) {
      final near = _works.where((w) => w.season == season && w.art['symbol'] != '' && c.shows(style, w.art['symbol']));
      symbol = (near.where((w) => w.art['style'] == style).followedBy(near).firstOrNull?.art ?? artLike(style, '', ''))['symbol'] as String;
    }
    final like = artLike(style, symbol, season);
    art.addAll({'style': style, for (final key in const ['size', 'place', 'rise', 'kind', 'from']) key: like[key]});
    if (c.artStyles[style]!['symbol'] == true) { resymbol(art, symbol, season: season); } else { art.addAll({'symbol': '', 'others': <String>[]}); }
  }

  /// Another symbol, with the ones that stand beside it in the ready pictures. A size or height that was set stays.
  void resymbol(Json art, String symbol, {String season = ''}) {
    final beside = _works.where((w) => w.art['symbol'] == symbol && (w.art['others'] as List).isNotEmpty);
    final before = artLike(art['style'] as String, art['symbol'] as String, season), now = artLike(art['style'] as String, symbol, season);
    for (final key in const ['size', 'rise']) { if (art[key] == before[key]) art[key] = now[key]; }
    art.addAll({'symbol': symbol, 'others': [for (final o in (beside.where((w) => w.season == season).followedBy(beside).firstOrNull?.art['others'] ?? const []) as List) if (c.shows(art['style'], o)) o]});
  }

  /// What a picture shows: "Crown, ribbed glass", or "Sunrise" for a style without a symbol.
  String artName(S s, Json art) {
    final style = c.artStyles[art['style']]!, symbol = c.artSymbols[art['symbol']];
    return symbol == null ? named(artKind(art) ?? style, s) : '${named(symbol, s)}, ${named(style, s).toLowerCase()}';
  }

  /// The background [r] with its objects and pictures kept, and everything around them from a mood.
  Json dress(Json r, Json mood) {
    final light = mood['light'] as List;
    final kept = [
      for (final l in r.layers) if (c.isPicture(l.kind) && l['scenery'] != true)
        c.isObject(l.kind) ? ({...l, 'look': [...light], 'opacity': 1, 'moves': <String, Object?>{}}..remove('colors')) : l,
    ];
    final season = kept.isEmpty ? null : c.objects[kept.first.kind]?['season'] as String?;
    // Days of mourning: no gold dust, only a little slow mist.
    final solemn = season == 'jumat-agung' || season == 'rabu-abu';
    List<Json> around(String side) => [
      for (final l in (mood[side] as List).cast<Json>()) if (!kept.any((k) => k.kind == l.kind))
        solemn && l.kind == 'debu-cahaya' ? {'kind': 'kabut-tipis', 'look': [.35, .35, .3], 'blend': 1, 'opacity': .16} : l,
    ];
    final back = around('back');
    return complete({
      for (final key in const ['edge', 'glow', 'contrast', 'saturation']) if (mood[key] != null) key: mood[key],
      for (final key in const ['protect', 'chorus', 'bridge']) key: r[key],
      'palette': mood['palette'] ?? ((c.json['seasonMoods'] as Json)[season] as Json?)?['palette'] ?? 'emas',
      'layers': [...back, ...kept, ...around('front')], 'main': back.length,
    });
  }

  /// The moods that suit the season of this object, then the others.
  List<Json> moodsFor(String kind) {
    final near = [for (final key in ((c.json['seasonMoods'] as Json)[c.objects[kind]!['season']] as Json?)?['moods'] as List? ?? const [])
      c.moods[key]!];
    return [...near, ...c.moods.values.where((m) => !near.contains(m))];
  }

  /// Where an object can stand: x and y in screen heights, and its size. Left and right stay whole.
  static const places = [(0.0, 0.0, 1.0), (-.5, .02, .85), (.5, .02, .85), (0.0, .1, 1.6), (0.0, .46, 1.35), (0.0, -.27, .44)];
  ({double x, double y, double scale}) place(String kind, int i) {
    final a = c.objects[kind]!;
    final ratio = (a['ratio'] as num).toDouble(), high = (a['high'] as num).toDouble(), own = (a['y'] as num).toDouble();
    var (x, y, scale) = places[i];
    if (i == 1 || i == 2) scale = math.min(scale, .82 / (ratio * high));
    if (i == 3) scale = math.min(scale, 1.7 / (ratio * high));
    // What hangs from the upper edge or stands on the lower one keeps touching it, whatever its size.
    final half = high * scale / 2, over = high / 2 - .5;
    if (own - over <= .01 && y + own - half > -.5) {
      y = half - .5 - own;
    } else if (own + over >= -.01 && a['ground'] != true && y >= 0 && y + own + half < .5 + (own + over) * scale) {
      y = .5 + (own + over) * scale - own - half;
    }
    return (x: x.sign * math.min(.52, .84 - ratio * high * scale / 2) + 0, y: (y * 100).round() / 100, scale: (scale * 50).round() / 50);
  }

  /// White lyrics readable again: the usual shade first, then all of it, then less light.
  void clearer(Json r) {
    final art = r.art, off = r['protect'] != true, shade = off ? 0.0 : art?.number('calm') ?? 1.0;
    r['protect'] = true;
    if (art != null && shade < 1) {
      art['calm'] = shade < .72 ? .72 : 1.0;
    } else if (!off) {
      final of = art == null || r.layers.isNotEmpty ? r : art;
      of['light'] = of.number('light') * .7;
    }
  }

  T _any<T>(List<T> list) => list[random.nextInt(list.length)];

  /// The same layer with its settings thrown again.
  void shuffle(Json part) {
    if (part.containsKey('look')) {
      part['look'] = [for (final _ in part['look'] as List) random.nextDouble()];
      part['seed'] = random.nextDouble();
      part['second'] = random.nextDouble();
    } else {
      part['amount'] = .2 + random.nextDouble() * .7;
      part['size'] = random.nextDouble();
    }
  }

  /// Another background made from this one. [d]: from a small shift (0) to something else (1).
  Json vary(Json r, double d) {
    // A background with layers and a picture of the church year each stay what they are.
    final wild = d > .92, n = complete(wild ? _any([for (final b in c.ready.values)
      if (((b['recipe'] as Json).art == null) == (r.art == null)) b['recipe'] as Json]) : r);
    bool roll(double p) => random.nextDouble() < p;
    double off() => (random.nextDouble() - .5) * 2 * d;
    double near(num v, [double s = 1]) => (v + off() * s).clamp(0, 1).toDouble();
    if (n.art case final art?) {
      if (roll(d * .35)) restyle(art, _any(c.artStyles.keys.toList()));
      if (roll(.35 + d)) art..['palette'] = _any(c.artPalettes.keys.toList())..remove('colors');
      if (artKinds(art) case final kinds when kinds.isNotEmpty && roll(.2 + d * .6)) art.addAll(_any(kinds)['set'] as Json);
      if (c.artStyles[art['style']]!['size'] != null) art['size'] = near(art.number('size'), .6);
      for (final k in artKnobs(art)) {
        art[k['set'] as String] = (art.number(k['set'] as String) + off() * .5).clamp(k['from'] as num, k['to'] as num).toDouble();
      }
      art['light'] = math.max(.3, near(art.number('light'), .5));
      art['from'] = (art.number('from') + off() * 1.6).clamp(-1, 1).toDouble();
      art['seed'] = 1 + random.nextInt(99);
      if (n.layers.isEmpty && n.filters.isEmpty) return n;
    }
    double times(double v, double min, double max) => (v * math.pow(2, off())).clamp(min, max).toDouble();
    for (final l in n.layers) {
      final object = c.isObject(l.kind), own = c.isPicture(l.kind);
      if (!own && l['colors'] == null && d > .7 && roll(d - .55)) {
        final group = c.patterns[l.kind]!['group'];
        final kind = _any([for (final p in c.patterns.values) if (p['group'] == group && !c.isPicture(p['key'])) p['key'] as String]);
        l.addAll(layer(kind, {'part': l['part'], 'opacity': l['opacity']}));
      }
      if (l.kind != 'gambar') l['look'] = [for (final v in l['look'] as List) near(v as num, object ? .8 : .9)];
      if (roll(.3 + d)) l['seed'] = random.nextDouble();
      l['second'] = near(l.number('second'), 1.2);
      l['contrast'] = near(l.number('contrast'), .4);
      l['speed'] = times(l.number('speed'), .1, 3);
      if (roll(d * .6) && !own) l['warp'] = roll(.5) ? 0 : random.nextDouble() * d * .7;
      if (roll(d * .6) && c.objects[l.kind]?['full'] != true) l['scale'] = times(l.number('scale'), .4, 2.8);
      if (roll(d * .4) && !object && !const {'alam', 'simbol-dan-tema', 'milik-anda'}.contains(c.patterns[l.kind]!['group'])) {
        l['turn'] = (l.number('turn') + off() * 40).clamp(-180, 180);
      }
    }
    if (n.art != null) {
      // Its colours are thrown above.
    } else if (roll(d * 1.3) || wild) {
      n..['palette'] = _any(c.palettes.keys.toList())..remove('colors')..['hue'] = 0;
    } else if (roll(.7)) {
      n['hue'] = (n.number('hue') + off() * 70).clamp(-180, 180);
    }
    for (final f in n.filters) {
      f['amount'] = near(f.number('amount'), .7);
      f['size'] = near(f.number('size'), .8);
    }
    if (n.art != null) return n;
    if (n.filters.isNotEmpty && roll(d * .3)) n.filters.removeAt(random.nextInt(n.filters.length));
    if (n.filters.length < 3 && roll(d * .5)) {
      final soft = [for (final f in c.filters.values) if ((f['shader'] as int) >= 30 || d > .5 && roll(.4))
        if (!n.filters.any((v) => v.kind == f['key'])) f['key'] as String];
      if (soft.isNotEmpty) (n['filters'] as List).add(filter(_any(soft)));
    }
    if (n.layers.length < 4 && roll(d * .4)) {
      (n['layers'] as List).add(layer(_any(const ['pendar', 'asap', 'salju', 'bulatan-cahaya', 'bara', 'debu-cahaya', 'kilauan', 'kunang-kunang']),
        {'opacity': .6, 'seed': random.nextDouble()}));
    }
    n['glow'] = near(n.number('glow'), .5);
    return n;
  }
}

double _lin(int v) => v <= 10.31475 ? v / 255 / 12.92 : math.pow((v / 255 + .055) / 1.055, 2.4).toDouble();
String _hex2(double v) => (255 * (v <= .0031308 ? 12.92 * math.max(v, 0) : 1.055 * math.pow(math.min(v, 1), 1 / 2.4) - .055))
    .round().toRadixString(16).padLeft(2, '0');

/// Between two colours, mixed as light.
String mixed(String from, String to, double part) => ['#', for (final i in const [1, 3, 5]) () {
  double of(String hex) => _lin(int.parse(hex.substring(i, i + 2), radix: 16));
  return _hex2(of(from) + (of(to) - of(from)) * part);
}()].join();

/// One hue setting turns every colour of the palette together, at equal lightness (OKLab), as in the shader's table.
String turned(String hex, double degrees) {
  if (degrees == 0) return hex;
  final r = _lin(int.parse(hex.substring(1, 3), radix: 16)), g = _lin(int.parse(hex.substring(3, 5), radix: 16)),
      b = _lin(int.parse(hex.substring(5, 7), radix: 16));
  final a = degrees * math.pi / 180, cos = math.cos(a), sin = math.sin(a);
  double root(double v) => math.pow(v, 1 / 3).toDouble();
  final l = root(.4122214708 * r + .5363325363 * g + .0514459929 * b), m = root(.2119034982 * r + .6806995451 * g + .1073969566 * b),
      s = root(.0883024619 * r + .2817188376 * g + .6299787005 * b);
  final light = .2104542553 * l + .793617785 * m - .0040720468 * s, p = 1.9779984951 * l - 2.428592205 * m + .4505937099 * s,
      q = .0259040371 * l + .7827717662 * m - .808675766 * s;
  final x = p * cos - q * sin, y = p * sin + q * cos;
  double cube(double v) => v * v * v;
  final u = cube(light + .3963377774 * x + .2158037573 * y), v = cube(light - .1055613458 * x - .0638541728 * y),
      w = cube(light - .0894841775 * x - 1.291485548 * y);
  return '#${_hex2(4.0767416621 * u - 3.3077115913 * v + .2309699292 * w)}'
      '${_hex2(-1.2684380046 * u + 2.6097574011 * v - .3413193965 * w)}${_hex2(-.0041960863 * u - .7034186147 * v + 1.707614701 * w)}';
}
