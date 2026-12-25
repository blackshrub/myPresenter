import 'package:flutter/foundation.dart' show mergeSort;

import 'catalog.dart';

/// Words that people type for a season, object or colour but that its name does not have, in both languages.
const _also = {
  // Seasons
  'adven': 'natal menanti penantian harapan lilin christmas waiting hope',
  'natal': 'kelahiran lahir yesus bayi betlehem desember christmas birth born jesus nativity',
  'epifani': 'majus bintang raja timur epiphany magi star kings',
  'rabu-abu': 'prapaskah puasa tobat pertobatan pengampunan ash lent repentance forgiveness',
  'minggu-palma': 'hosana yerusalem prapaskah palm hosanna jerusalem lent',
  'kamis-putih': 'perjamuan roti anggur cawan tubuh darah basuh kaki maundy communion supper bread wine cup',
  'jumat-agung': 'salib paskah kematian wafat sengsara penderitaan darah kurban pengorbanan domba tebus good friday cross death suffering blood sacrifice lamb',
  'paskah': 'bangkit kebangkitan hidup menang kemenangan sukacita easter risen resurrection alive victory joy',
  'kenaikan': 'surga naik awan langit ascension heaven sky clouds',
  'pentakosta': 'roh kudus api merpati kuasa holy spirit fire dove power',
  'trinitas': 'tritunggal bapa anak roh trinity father son spirit',
  'minggu-biasa': 'tenang damai syukur alam ordinary calm peace thanks nature',
  'reformasi': 'luther firman alkitab iman reformation word bible faith',
  'kristus-raja': 'raja mulia kemuliaan agung mahkota takhta pujian king glory majesty crown throne praise',
  'tema': 'pernikahan baptis janji persembahan wedding baptism promise offering theme',
  // Groups without an object
  'cahaya': 'terang sinar mulia pujian light shine glory praise',
  'ruang-3d': 'ruang dalam space depth',
  'asap-dan-cairan': 'asap air laut tenang doa smoke water sea calm prayer liquid',
  'nusantara': 'indonesia batik wayang jawa budaya culture',
  'bentuk': 'garis pola modern shape line pattern',
  'partikel': 'titik debu kilau dust sparkle particles',
  'angkasa': 'bintang langit malam ciptaan star sky night creation universe',
  'alam': 'gunung laut hutan ciptaan nature mountain sea forest creation',
  // Objects
  'gembalanyata': 'domba gembala kambing sheep lamb shepherd',
  'palungannyata': 'bayi yesus lahir kelahiran baby jesus born birth manger',
  'kandangnyata': 'bayi yesus lahir kelahiran baby jesus born birth stable', 'betlehemnyata': 'yesus lahir kelahiran jesus born birth',
  'bintang-betlehem': 'yesus lahir kelahiran jesus born birth',
  'merpatinyata': 'burung damai roh kudus bird dove peace',
  'cincinnyata': 'pernikahan nikah kasih cinta wedding love marriage',
  'kerangnyata': 'baptis air baptism water shell',
  'kuburkosong': 'bangkit batu tomb stone risen',
  'alkitabtua': 'firman buku kitab word book scripture',
  'gerejanyata': 'jemaat bangunan church building',
  'bahteranyata': 'kapal pelangi janji ship ark rainbow promise',
  'perahunyata': 'kapal laut danau ship sea lake',
  'mahkotaemas': 'raja king', 'mahkotaduri': 'thorns', 'mahkotadepan': 'thorns',
};

/// Colours of the palettes.
const _colours = {
  'biru-terang': 'biru blue', 'fajar': 'jingga oranye pagi orange dawn', 'emas': 'emas kuning gold yellow', 'ungu-adven': 'ungu purple violet',
  'zamrud': 'hijau green', 'laut-dalam': 'biru blue', 'jingga': 'jingga oranye orange', 'senja': 'jingga merah muda sunset',
  'perak': 'putih abu silver white grey', 'putih-paskah': 'putih emas white gold', 'merah-pentakosta': 'merah red',
  'hijau-minggu-biasa': 'hijau green', 'ungu-prapaskah': 'ungu purple violet', 'merah-muda-gaudete': 'merah muda pink',
  'sogan': 'cokelat coklat brown', 'indigo': 'nila ungu indigo purple', 'toska': 'hijau biru turquoise teal', 'neon': 'biru ungu neon',
  'pastel': 'lembut pastel soft', 'es': 'biru putih es ice blue', 'lumut': 'hijau green moss', 'anggur': 'merah red wine',
  'hitam-putih': 'hitam putih black white',
};

/// The pictures of the church year have their style, symbol and colours by name, in both languages. These say more.
const _symbols = {
  'palungan': 'bayi yesus lahir kelahiran baby jesus born birth', 'bintang': 'yesus lahir kelahiran timur jesus born birth east',
  'malaikat': 'kabar gembira gloria good news', 'hiasan': 'pohon natal christmas', 'lonceng': 'gereja church',
  'mahkota': 'raja kemuliaan king glory', 'salib': 'golgota kayu golgotha wood', 'duri': 'sengsara suffering', 'paku': 'sengsara suffering',
  'palma': 'daun leaf leaves', 'cawan': 'perjamuan anggur communion supper wine cup', 'gandum': 'roti panen bread harvest',
  'anggur': 'pokok buah vine fruit', 'kubur': 'bangkit makam batu risen stone', 'bakung': 'lili bangkit risen',
  'merpati': 'burung damai roh kudus bird peace holy spirit', 'merpatiterbang': 'burung damai roh kudus bird peace holy spirit',
  'api': 'roh kudus holy spirit flame', 'triquetra': 'trinitas tiga three', 'mawar': 'bunga rose flower', 'kitab': 'alkitab firman buku bible word scripture',
  'kenaikan': 'langit sky', 'pohon': 'tumbuh grow', 'jangkar': 'laut iman sea faith', 'emaspersembahan': 'majus raja magi king',
  'kemenyan': 'majus magi', 'mur': 'majus magi',
  'zaitun': 'daun damai leaf leaves peace', 'padi': 'sawah panen beras harvest field', 'pakis': 'daun leaf leaves', 'eukaliptus': 'daun leaf leaves',
  'bungapadang': 'bunga flower lilies', 'perahu': 'kapal laut danau ship sea lake', 'mercusuar': 'laut terang pantai sea light shore',
  'bahtera': 'nuh kapal pelangi janji noah ship rainbow promise', 'gereja': 'jemaat bangunan building', 'domba': 'gembala anak shepherd lamb',
  'harpa': 'musik mazmur music psalm', 'sangkakala': 'musik music', 'pelita': 'lampu minyak api terang light', 'hati': 'kasih cinta love',
  'tempayan': 'air kana water', 'bumi': 'dunia bangsa misi world globe nations mission', 'kupukupu': 'baru new life', 'burung': 'terbang langit fly sky',
};
const _artColours = {
  'es': 'putih white', 'fajar': 'ungu oranye purple orange', 'nyala': 'oranye orange', 'tembaga': 'cokelat coklat oranye brown orange',
  'sepia': 'cokelat coklat brown', 'abu': 'grey gray', 'gading': 'krem kuning cream yellow', 'perak': 'abu putih grey white', 'api': 'merah red',
  'pagi': 'kuning yellow', 'senja': 'ungu merah muda purple pink', 'langit': 'biru blue', 'lembayung': 'ungu purple', 'jingga': 'oranye', 'daun': 'hijau green',
  'birumerah': 'oranye', 'toska': 'biru turquoise', 'cetakbiru': 'biru blue', 'papantulis': 'hijau green', 'kraft': 'cokelat coklat brown',
  'terakota': 'merah cokelat coklat red brown', 'nila': 'biru ungu blue purple',
};

/// These styles draw everything with lines.
const _lineArt = {'gravir', 'emas', 'pemandangan', 'relief', 'sketsa', 'satugaris', 'tanaman', 'pusaran', 'arsiran'};

final _words = <String, String>{};

/// Both names of a season, an object or a style.
String _both(Json? item) => (item?['name'] as List? ?? const []).join(' ');

/// The name with the words above for its objects and colours.
String _own(BackgroundCatalog c, ({String name, String path}) b) => '${b.name} ${_words[b.path] ??= () {
  final ready = c.ready[backgroundId(b.path)], recipe = ready?['recipe'] as Json?;
  if (recipe?['art'] case final Json art?) {
    return [_both(ready), _both(c.artStyles[art['style']]), if (_lineArt.contains(art['style'])) 'sketsa seni garis gambar line art sketch drawing', _both(c.artSymbols[art['symbol']]), _symbols[art['symbol']] ?? '',
      _both(c.artPalettes[art['palette']]), _artColours[art['palette']] ?? ''].join(' ');
  }
  final layers = (recipe?['layers'] as List? ?? const []).cast<Json>();
  return [_colours[recipe?['palette']] ?? '', for (final l in layers) _also[l['kind']] ?? ''].join(' ');
}()}'.toLowerCase();

/// The backgrounds that have every word, the closest first: a word of the name, the object or the colour
/// says more than one of the season.
List<BackgroundGroup> searchBackgrounds(BackgroundCatalog c, List<BackgroundGroup> groups, String find) {
  final words = find.trim().toLowerCase().split(RegExp(r'\s+'));
  if (words.first.isEmpty) return groups;
  // The words behind a picture are not in view, so they match from their first letter: "unta" is not in "mountain".
  bool begins(String text, String word) => text.startsWith(word) || text.contains(' $word');
  final out = <(int, BackgroundGroup)>[];
  for (final g in groups) {
    final season = '${g.name} ${_both(c.seasons[g.key] ?? c.groups[g.key])} ${_also[g.key] ?? ''}'.toLowerCase(), named = g.name.toLowerCase();
    final items = <(int, ({String name, String path}))>[];
    for (final item in g.items) {
      final own = _own(c, item), name = item.name.toLowerCase();
      bool mine(String w) => name.contains(w) || begins(own, w);
      if (words.every((w) => mine(w) || named.contains(w) || begins(season, w))) items.add((words.where(mine).length, item));
    }
    if (items.isEmpty) continue;
    mergeSort(items, compare: (a, b) => b.$1 - a.$1);
    out.add((items.first.$1, (key: g.key, name: g.name, when: g.when, items: [for (final (_, item) in items) item])));
  }
  mergeSort(out, compare: (a, b) => b.$1 - a.$1);
  return [for (final (_, g) in out) g];
}
