import 'dart:convert';

import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/services.dart' show rootBundle;

import '../api/pb/api.pb.dart' show BackgroundChoice;
import '../l10n/strings.dart';
import '../state/show.dart' show operatorDate, operatorDay;

typedef Json = Map<String, dynamic>;

/// A background path that names a recipe, ready in the catalogue or made by the church (crate `background`).
const recipePath = 'latar:';
/// A camera of the settings: a background that the booth takes from an NDI source or a device.
const cameraPath = 'camera:';
bool isCamera(String path) => path.startsWith(cameraPath);
/// Chosen from the library, not a file.
bool inLibrary(String path) => path.startsWith(recipePath) || isCamera(path);
const maxLayers = 8, maxFilters = 6, maxPictures = 3;

/// The catalogue holds every name in both languages: [Indonesian, English].
String named(Json item, S s, [String key = 'name']) => (item[key] as List)[s.localeName.startsWith('id') ? 0 : 1] as String;

/// Patterns, objects, filters, palettes, moods and ready backgrounds: the file the renderer reads as well.
class BackgroundCatalog {
  BackgroundCatalog(this.json)
      : patterns = _keyed(json['patterns']), objects = _keyed(json['objects']), filters = _keyed(json['filters']),
        palettes = _keyed(json['palettes']), moods = _keyed(json['moods']), styles = _keyed(json['styles']),
        ready = _keyed(json['ready'], 'id'), groups = _keyed(json['groups']), seasons = _keyed(json['seasons']),
        artStyles = _keyed((json['art'] as Json)['styles']), artSymbols = _keyed((json['art'] as Json)['symbols']),
        artPalettes = _keyed((json['art'] as Json)['palettes']), artSettings = _keyed((json['art'] as Json)['settings'], 'set');

  final Json json;
  final Map<String, Json> patterns, objects, filters, palettes, moods, styles, ready, groups, seasons;
  /// For the pictures of the church year. One drawing fills such a background: it has a style and a symbol, no layers.
  final Map<String, Json> artStyles, artSymbols, artPalettes, artSettings;

  static Map<String, Json> _keyed(Object? list, [String key = 'key']) =>
      {for (final item in list! as List) (item as Json)[key] as String: item};

  static BackgroundCatalog? _now;
  static Future<BackgroundCatalog>? _loading;

  /// The catalogue once it is read. The app reads it right after its first frame.
  static BackgroundCatalog? get now => _now;
  static Future<BackgroundCatalog> load() => _now == null
      ? _loading ??= rootBundle.loadString('assets/backgrounds/catalog.json').then(read) : SynchronousFuture(_now!);
  static BackgroundCatalog read(String text) => _now = BackgroundCatalog(jsonDecode(text) as Json);

  /// Without what a booth of protocol 1.[minor] cannot draw: a style, symbol, colours or picture names the first one that can.
  BackgroundCatalog knownTo(int minor) {
    bool known(Object? item) => ((item! as Json)['since'] as int? ?? 0) <= minor;
    if ([...artStyles.values, ...artSymbols.values, ...artPalettes.values, ...ready.values].every(known)) return this;
    return _known[minor] ??= BackgroundCatalog({...json, 'ready': (json['ready'] as List).where(known).toList(), 'art': {...json['art'] as Json,
      for (final part in const ['styles', 'symbols', 'palettes']) part: ((json['art'] as Json)[part] as List).where(known).toList()}});
  }
  final _known = <int, BackgroundCatalog>{};

  /// Whether this style shows the symbol: around the lyrics only plants grow.
  bool shows(Object? style, Object? symbol) => !picks(style) || (artStyles[style]!['symbols'] as List).contains(symbol);
  bool picks(Object? style) => artStyles[style]?['symbols'] != null;

  bool isObject(Object? kind) => objects.containsKey(kind);
  /// Objects and own pictures: what a person chose to show. Three fit in one background.
  bool isPicture(Object? kind) => kind == 'gambar' || isObject(kind);
  Json kind(Object? key) => objects[key] ?? patterns[key]!;
  String pattern(int shader) => patterns.values.firstWhere((p) => p['shader'] == shader)['key'] as String;

  List<Json> knobs(Object? kind) => [
    for (final names in (isObject(kind) ? json['objectKnobs'] : patterns[kind]!['knobs']) as List) {'name': names}];
}

/// The words of a field: the background in use, also a file or one that was deleted.
String backgroundLabel(S s, String path, Iterable<BackgroundChoice> church) {
  final name = backgroundName(s, path, church);
  if (isCamera(path)) return name == null ? s.camGone : s.camNamed(name);
  return name ?? (path.startsWith(recipePath) ? s.bgGone : path.split(RegExp(r'[\\/]')).last);
}

String backgroundId(String path) => path.startsWith(recipePath) ? path.substring(recipePath.length) : '';

BackgroundChoice? churchBackground(String path, Iterable<BackgroundChoice> church) =>
    inLibrary(path) ? church.where((b) => b.path == path).firstOrNull : null;

/// What the person calls this background. Null: a file, or one that was deleted.
String? backgroundName(S s, String path, Iterable<BackgroundChoice> church) {
  final own = churchBackground(path, church);
  if (own != null) return own.name;
  final ready = BackgroundCatalog.now?.ready[backgroundId(path)];
  return ready == null ? null : named(ready, s);
}

/// The small picture of a ready background, drawn by our own renderer (tools/background-tiles.sh).
String? readyPicture(String path) {
  final id = backgroundId(path);
  return BackgroundCatalog.now?.ready.containsKey(id) == true ? 'assets/backgrounds/ready/$id.webp' : null;
}

DateTime _easter(int y) {
  final a = y % 19, b = y ~/ 100, c = y % 100, d = b ~/ 4, e = b % 4, g = (8 * b + 13) ~/ 25;
  final h = (19 * a + b - d - g + 15) % 30, i = c ~/ 4, k = c % 4, l = (32 + 2 * e + 2 * i - h - k) % 7;
  final m = (a + 11 * h + 22 * l) ~/ 451, n = h + l - 7 * m + 114;
  return DateTime(y, n ~/ 31, n % 31 + 1);
}

/// The fourth Sunday before Christmas.
DateTime _advent(int y) => DateTime(y, 12, 24 - DateTime(y, 12, 24).weekday % 7 - 21);

DateTime _after(DateTime d, int days) => DateTime(d.year, d.month, d.day + days);

(DateTime, DateTime) _season(String key, int y) {
  (DateTime, DateTime) easter(int from, [int long = 0]) => (_after(_easter(y), from), _after(_easter(y), from + long));
  return switch (key) {
    'adven' => (_advent(y), DateTime(y, 12, 24)),
    'natal' => (DateTime(y, 12, 25), DateTime(y, 12, 30)),
    'epifani' => (DateTime(y, 1, 6), DateTime(y, 1, 7)),
    'rabu-abu' => easter(-46, 38),
    'minggu-palma' => easter(-7),
    'kamis-putih' => easter(-3),
    'jumat-agung' => easter(-2),
    'paskah' => easter(0, 7),
    'kenaikan' => easter(39),
    'pentakosta' => easter(49, 1),
    'trinitas' => easter(56),
    'minggu-biasa' => (_after(_easter(y), 63), _after(_advent(y), -8)),
    'reformasi' => (DateTime(y, 10, 31), DateTime(y, 10, 31)),
    _ => (_after(_advent(y), -7), _after(_advent(y), -7)), // Christ the King
  };
}

/// The church year from today, nearest first.
List<({String key, DateTime start, bool now})> churchYear(Iterable<String> seasons, DateTime today) {
  final t = DateTime(today.year, today.month, today.day);
  return [
    for (final key in seasons)
      () {
        for (var y = t.year - 1;; y++) {
          final (start, end) = _season(key, y);
          if (!end.isBefore(t)) return (key: key, start: start, now: !start.isAfter(t));
        }
      }(),
  ]..sort((a, b) => a.start.compareTo(b.start));
}

/// One heading of the library with its backgrounds.
typedef BackgroundGroup = ({String key, String name, String? when, List<({String path, String name})> items});

/// The church's own backgrounds first, then the church year from today, then the ones without an object.
/// [art]: whether the booth draws the pictures of the church year (1.85).
List<BackgroundGroup> backgroundGroups(S s, BackgroundCatalog c, Iterable<BackgroundChoice> church, {DateTime? today, bool art = true}) {
  final now = today ?? DateTime.now(), day = DateTime(now.year, now.month, now.day);
  final by = <String, List<({String path, String name})>>{};
  for (final r in c.ready.values) {
    if (!art && (r['recipe'] as Json)['art'] != null) continue;
    (by[r['group'] as String] ??= []).add((path: '$recipePath${r['id']}', name: named(r, s)));
  }
  String when(DateTime start, bool on) {
    final days = (start.difference(day).inHours / 24).round();
    return on ? s.bgNow : days == 1 ? s.bgTomorrow : days < 22 ? s.bgInDays(days)
        : start.year == day.year || days < 270 ? operatorDay(start) : operatorDate(start);
  }
  return [
    for (final (key, name, items) in [('@camera', s.setCameras, church.where((b) => isCamera(b.path))), ('@church', s.bgChurch, church.where((b) => !isCamera(b.path)))])
      if (items.isNotEmpty) (key: key, name: name, when: null, items: [for (final b in items) (path: b.path, name: b.name)]),
    for (final e in churchYear(c.seasons.keys, now))
      if (by[e.key] case final items?) (key: e.key, name: named(c.seasons[e.key]!, s), when: when(e.start, e.now), items: items),
    for (final g in c.groups.values)
      if (!c.seasons.containsKey(g['key'])) if (by[g['key']] case final items?)
        (key: g['key'] as String, name: named(g, s), when: null, items: items),
  ];
}

/// The ready background that suits this part of the year: the library opens at it, and a new one starts from it.
Json firstReady(BackgroundCatalog c, {DateTime? today, bool art = true}) => [
  if (art) for (final e in churchYear(c.seasons.keys, today ?? DateTime.now())) ...c.ready.values.where((r) => r['group'] == e.key),
].firstOrNull ?? c.ready.values.firstWhere((r) => art || (r['recipe'] as Json)['art'] == null);

/// One thing to choose: an object with its moods, or a background that stands alone.
typedef BackgroundSet = ({String name, List<({String path, String name})> items});

/// The same object in four moods is one choice with four versions, not four choices.
List<BackgroundSet> backgroundSets(S s, BackgroundCatalog c, Iterable<({String path, String name})> items) {
  final by = <String, BackgroundSet>{};
  for (final item in items) {
    final recipe = c.ready[backgroundId(item.path)]?['recipe'] as Json?;
    // Every picture of the church year is a choice of its own.
    final object = recipe == null || recipe['art'] != null ? null
        : c.objects[((recipe['layers'] as List)[recipe['main'] as int? ?? 0] as Json)['kind']];
    (by[object?['key'] as String? ?? item.path] ??= (name: object == null ? item.name : named(object, s), items: [])).items.add(item);
  }
  return inWeeks([...by.values], (set) => set.name);
}

/// The weeks of a season stand side by side in their order, where the first of them was.
List<T> inWeeks<T>(List<T> items, String Function(T) name) {
  final week = RegExp(r' \d$'), first = items.indexWhere((v) => week.hasMatch(name(v)));
  if (first < 0) return items;
  final weeks = items.where((v) => week.hasMatch(name(v))).toList()..sort((a, b) => name(a).compareTo(name(b)));
  return [...items.take(first), ...weeks, ...items.skip(first).where((v) => !week.hasMatch(name(v)))];
}
