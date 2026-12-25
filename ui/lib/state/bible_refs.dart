/// The Bible passages that a presentation names in its own text, for the panel beside a sermon. It reads
/// only the text of the file. The Bible in the booth then checks that a passage exists.
library;

/// Books in the form people write them on a slide, Indonesian and English. The short forms count only
/// with a verse, because words such as "Am" and "Is" also stand in plain sentences.
const _books = 'kejadian|keluaran|imamat|bilangan|ulangan|yosua|hakim-hakim|hakim|rut|samuel|raja-raja|tawarikh|ezra|nehemia|ester|ayub|'
    'mazmur|amsal|pengkhotbah|kidung agung|yesaya|yeremia|ratapan|yehezkiel|daniel|hosea|yoel|amos|obaja|yunus|mikha|nahum|habakuk|'
    'zefanya|hagai|zakharia|maleakhi|matius|markus|lukas|yohanes|kisah para rasul|kisah rasul|roma|korintus|galatia|efesus|filipi|kolose|'
    'tesalonika|timotius|titus|filemon|ibrani|yakobus|petrus|yudas|wahyu|'
    'genesis|exodus|leviticus|numbers|deuteronomy|joshua|judges|ruth|kings|chronicles|nehemiah|esther|job|psalms|psalm|proverbs|'
    'ecclesiastes|song of songs|song of solomon|isaiah|jeremiah|lamentations|ezekiel|joel|obadiah|jonah|micah|habakkuk|zephaniah|haggai|'
    'zechariah|malachi|matthew|mark|luke|john|acts|romans|corinthians|galatians|ephesians|philippians|colossians|thessalonians|timothy|'
    'philemon|hebrews|james|peter|jude|revelation';
const _short = 'kej|kel|im|bil|ul|yos|hak|rut|sam|raj|taw|ezr|neh|est|ayb|mzm|maz|ams|pkh|kid|yes|yer|rat|yeh|dan|hos|yl|am|ob|yun|mi|mik|'
    'nah|hab|zef|hag|za|zak|mal|mat|mrk|mar|luk|yoh|kis|rom|rm|kor|gal|ef|flp|fil|kol|tes|tim|tit|flm|ibr|yak|ptr|pet|yud|why|wah|'
    'gen|ex|exod|lev|num|deut|josh|judg|kgs|chr|ps|prov|eccl|isa|jer|lam|ezek|zech|matt|mk|lk|jn|cor|eph|phil|col|thess|heb|jas|rev';

/// Books that exist more than once: only these take the number before them.
const _numbered = {'samuel', 'raja-raja', 'tawarikh', 'korintus', 'tesalonika', 'timotius', 'petrus', 'yohanes', 'kings', 'chronicles',
  'corinthians', 'thessalonians', 'timothy', 'peter', 'john', 'sam', 'raj', 'taw', 'kor', 'tes', 'tim', 'ptr', 'pet', 'yoh', 'kgs', 'chr',
  'cor', 'thess', 'jn'};

const _verses = r'(\d{1,3})(?:\s*[:.]\s*|\s+(?:ayat|ay\.?|verses?)\s*)(\d{1,3}(?:\s*[-–—,]\s*\d{1,3}(?!\d|\s*[:.]\s*\d))*)';
final _withVerse = RegExp('(?<![\\p{L}\\d])(?:([1-3]|i{1,3})[ .]\\s*)?($_books|$_short)\\.?\\s+$_verses', caseSensitive: false, unicode: true);
final _chapter = RegExp('(?<![\\p{L}\\d])(?:([1-3]|i{1,3})[ .]\\s*)?($_books)\\s+(?:pasal\\s+|chapter\\s+)?(\\d{1,3})(?![\\d%]|\\s*[:.,]\\s*\\d|\\s*[\\p{L}])',
    caseSensitive: false, unicode: true);
final _han = RegExp(r'([\u4e00-\u9fff]{1,5})\s*(\d{1,3})\s*[:：]\s*(\d{1,3}(?:\s*[-–—,，]\s*\d{1,3})*)');

/// The passages in [texts], in the order of the slides, each once.
List<String> bibleReferences(Iterable<String> texts) {
  final found = <String>{};
  for (final text in texts) {
    final here = <(int, String)>[];
    String name(RegExpMatch m) {
      final book = m[2]!, number = m[1];
      if (number == null || !_numbered.contains(book.toLowerCase())) return book;
      return '${number.toLowerCase().startsWith('i') ? number.length : number} $book';
    }
    String verses(String raw) => raw.replaceAll(RegExp(r'\s+'), '').replaceAll(RegExp('[–—]'), '-').replaceAll('，', ',');
    for (final m in _withVerse.allMatches(text)) {
      here.add((m.start, '${name(m)} ${m[3]}:${verses(m[4]!)}'));
    }
    for (final m in _chapter.allMatches(text)) {
      here.add((m.start, '${name(m)} ${m[3]}'));
    }
    for (final m in _han.allMatches(text)) {
      here.add((m.start, '${m[1]}${m[2]}:${verses(m[3]!)}'));
    }
    here.sort((a, b) => a.$1.compareTo(b.$1));
    found.addAll(here.map((v) => v.$2));
  }
  return found.toList();
}
