//! Bibles: book names in Indonesian (LAI), English and the languages of `book_names.rs`, references parsed the way operators type
//! them ("yoh 3:16", "1 Kor 13:4-7", "Mzm 23", "Kej 1:1-2:3; 3:5"), verses looked up and searched,
//! and verses split into scripture slides like the ones ProPresenter's Bible tool made for the
//! church (one verse per slide, the reference on the last line).

use std::sync::LazyLock;

use serde::{Deserialize, Serialize};

use crate::book_names::NAMES;

/// A Bible as myPresenter keeps it (data/bibles/<abbreviation>.json).
#[derive(Serialize, Deserialize, Debug, Clone, Default)]
pub struct Bible {
    pub abbreviation: String,
    pub name: String,
    /// "id", "en", "zh", "es" and so on
    pub language: String,
    pub copyright: String,
    pub books: Vec<Book>,
}

#[derive(Serialize, Deserialize, Debug, Clone, Default)]
pub struct Book {
    /// 1 (Genesis) to 66 (Revelation)
    pub number: u8,
    pub name: String,
    /// chapters[c - 1][v - 1]; an empty string is a verse this translation leaves out, and "(1:6)" is
    /// a verse whose text stands with an earlier one, as in translations that print "6-7"
    pub chapters: Vec<Vec<String>>,
}

/// Indonesian name, LAI abbreviation, English name, English abbreviations.
pub const BOOKS: [(&str, &str, &str, &[&str]); 66] = [
    ("Kejadian", "Kej", "Genesis", &["Gen", "Gn"]),
    ("Keluaran", "Kel", "Exodus", &["Exo", "Ex"]),
    ("Imamat", "Im", "Leviticus", &["Lev", "Lv"]),
    ("Bilangan", "Bil", "Numbers", &["Num", "Nm"]),
    ("Ulangan", "Ul", "Deuteronomy", &["Deut", "Dt"]),
    ("Yosua", "Yos", "Joshua", &["Josh", "Jos"]),
    ("Hakim-hakim", "Hak", "Judges", &["Judg", "Jdg"]),
    ("Rut", "Rut", "Ruth", &["Rth"]),
    ("1 Samuel", "1Sam", "1 Samuel", &["1Sa"]),
    ("2 Samuel", "2Sam", "2 Samuel", &["2Sa"]),
    ("1 Raja-raja", "1Raj", "1 Kings", &["1Kgs", "1Ki"]),
    ("2 Raja-raja", "2Raj", "2 Kings", &["2Kgs", "2Ki"]),
    ("1 Tawarikh", "1Taw", "1 Chronicles", &["1Chr", "1Ch"]),
    ("2 Tawarikh", "2Taw", "2 Chronicles", &["2Chr", "2Ch"]),
    ("Ezra", "Ezr", "Ezra", &["Ezr"]),
    ("Nehemia", "Neh", "Nehemiah", &["Neh"]),
    ("Ester", "Est", "Esther", &["Esth"]),
    ("Ayub", "Ayb", "Job", &["Jb"]),
    ("Mazmur", "Mzm", "Psalms", &["Ps", "Psa", "Psalm"]),
    ("Amsal", "Ams", "Proverbs", &["Prov", "Pr"]),
    ("Pengkhotbah", "Pkh", "Ecclesiastes", &["Eccl", "Ecc"]),
    (
        "Kidung Agung",
        "Kid",
        "Song of Songs",
        &["Song", "SoS", "Song of Solomon"],
    ),
    ("Yesaya", "Yes", "Isaiah", &["Isa", "Is"]),
    ("Yeremia", "Yer", "Jeremiah", &["Jer"]),
    ("Ratapan", "Rat", "Lamentations", &["Lam"]),
    ("Yehezkiel", "Yeh", "Ezekiel", &["Ezek", "Eze"]),
    ("Daniel", "Dan", "Daniel", &["Dn"]),
    ("Hosea", "Hos", "Hosea", &["Ho"]),
    ("Yoel", "Yl", "Joel", &["Jl"]),
    ("Amos", "Am", "Amos", &["Amo"]),
    ("Obaja", "Ob", "Obadiah", &["Obad"]),
    ("Yunus", "Yun", "Jonah", &["Jon"]),
    ("Mikha", "Mi", "Micah", &["Mic"]),
    ("Nahum", "Nah", "Nahum", &["Na"]),
    ("Habakuk", "Hab", "Habakkuk", &["Hb"]),
    ("Zefanya", "Zef", "Zephaniah", &["Zeph"]),
    ("Hagai", "Hag", "Haggai", &["Hg"]),
    ("Zakharia", "Za", "Zechariah", &["Zech"]),
    ("Maleakhi", "Mal", "Malachi", &["Ml"]),
    ("Matius", "Mat", "Matthew", &["Matt", "Mt"]),
    ("Markus", "Mrk", "Mark", &["Mk", "Mar"]),
    ("Lukas", "Luk", "Luke", &["Lk"]),
    ("Yohanes", "Yoh", "John", &["Jn", "Jhn"]),
    ("Kisah Para Rasul", "Kis", "Acts", &["Ac"]),
    ("Roma", "Rm", "Romans", &["Rom"]),
    ("1 Korintus", "1Kor", "1 Corinthians", &["1Cor", "1Co"]),
    ("2 Korintus", "2Kor", "2 Corinthians", &["2Cor", "2Co"]),
    ("Galatia", "Gal", "Galatians", &["Ga"]),
    ("Efesus", "Ef", "Ephesians", &["Eph"]),
    ("Filipi", "Flp", "Philippians", &["Phil", "Php"]),
    ("Kolose", "Kol", "Colossians", &["Col"]),
    (
        "1 Tesalonika",
        "1Tes",
        "1 Thessalonians",
        &["1Thess", "1Th"],
    ),
    (
        "2 Tesalonika",
        "2Tes",
        "2 Thessalonians",
        &["2Thess", "2Th"],
    ),
    ("1 Timotius", "1Tim", "1 Timothy", &["1Ti"]),
    ("2 Timotius", "2Tim", "2 Timothy", &["2Ti"]),
    ("Titus", "Tit", "Titus", &["Ti"]),
    ("Filemon", "Flm", "Philemon", &["Phlm", "Phm"]),
    ("Ibrani", "Ibr", "Hebrews", &["Heb"]),
    ("Yakobus", "Yak", "James", &["Jas", "Jms"]),
    ("1 Petrus", "1Ptr", "1 Peter", &["1Pet", "1Pt"]),
    ("2 Petrus", "2Ptr", "2 Peter", &["2Pet", "2Pt"]),
    ("1 Yohanes", "1Yoh", "1 John", &["1Jn", "1Jhn"]),
    ("2 Yohanes", "2Yoh", "2 John", &["2Jn", "2Jhn"]),
    ("3 Yohanes", "3Yoh", "3 John", &["3Jn", "3Jhn"]),
    ("Yudas", "Yud", "Jude", &["Jud"]),
    ("Wahyu", "Why", "Revelation", &["Rev", "Rv"]),
];

/// Books of one chapter: "Yud 3" is verse 3.
const ONE_CHAPTER: [u8; 5] = [31, 57, 63, 64, 65];

/// Verses `start` to `end` of a book, inclusive; verse 0 at the start means from the chapter's
/// first verse, `u32::MAX` at the end means to its last.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Passage {
    pub book: u8,
    pub start: (u32, u32),
    pub end: (u32, u32),
}

/// The verse whose text also holds this one: "(1:6)" is chapter 1, verse 6.
fn joined(text: &str) -> Option<(u32, u32)> {
    let (c, v) = text.strip_prefix('(')?.strip_suffix(')')?.split_once(':')?;
    Some((c.parse().ok()?, v.parse().ok()?))
}

fn norm(s: &str) -> String {
    s.chars()
        .filter_map(crate::fold::letter)
        .filter(|c| c.is_alphanumeric())
        .flat_map(char::to_lowercase)
        .collect()
}

/// Every name of every book, as [`norm`] writes it, per language; the names of this house (Indonesian and English)
/// stand first, without a language.
static KNOWN: LazyLock<Vec<(&str, Vec<Vec<String>>)>> = LazyLock::new(|| {
    let house = BOOKS.iter().map(|(id, abbr, en, ens)| [id, abbr, en].into_iter().chain(ens.iter()).map(|n| norm(n)).collect());
    let others = NAMES.iter().map(|(l, books)| (*l, books.split('|').map(|b| b.split('=').map(norm).collect()).collect()));
    std::iter::once(("", house.collect())).chain(others).collect()
});

/// The book an operator means: an exact name or abbreviation, else the one book whose name starts so ("yoh" is John
/// by its abbreviation; "kisah" is Acts). A name that fits more than one book is an error, never a guess.
pub fn find_book(name: &str) -> Result<u8, String> {
    find_book_in(name, "")
}

/// [`find_book`] for a Bible in `language`: its own names come first, then Indonesian and English, then the rest.
fn find_book_in(name: &str, language: &str) -> Result<u8, String> {
    let roman = ["III ", "II ", "I "].iter().find_map(|r| Some((r.len() - 1, name.trim().strip_prefix(r)?)));
    let n = norm(&roman.map_or_else(|| name.to_owned(), |(number, rest)| format!("{number}{rest}")));
    if n.is_empty() {
        return Err("no book named".into());
    }
    let own = |l: &str| !language.is_empty() && l.split('-').next() == Some(language);
    let steps: [&dyn Fn(&str) -> bool; 3] = [&own, &str::is_empty, &|l| !l.is_empty() && !own(l)];
    let fits: [fn(&str, &str) -> bool; 2] = [|x, n| x == n, |x, n| x.starts_with(n)];
    for step in steps {
        for fit in fits {
            let hits: Vec<usize> = (0..66)
                .filter(|&i| KNOWN.iter().any(|(l, books)| step(l) && books[i].iter().any(|x| fit(x, &n))))
                .collect();
            match hits.as_slice() {
                [] => {}
                [i] => return Ok(*i as u8 + 1),
                many => {
                    let shown = if language.is_empty() { "id" } else { language };
                    let names: Vec<_> = many.iter().map(|&i| book_name(i as u8 + 1, shown)).collect();
                    return Err(format!("\"{name}\" could be {}", names.join(", ")));
                }
            }
        }
    }
    Err(format!("no book \"{name}\""))
}

/// The name of book `n` (1 to 66) in `language`; English when we have none.
pub fn book_name(n: u8, language: &str) -> &'static str {
    let i = (n as usize).clamp(1, 66) - 1;
    match NAMES.iter().find(|(l, _)| *l == language) {
        Some((_, books)) => books.split('|').nth(i).and_then(|b| b.split('=').next()).unwrap_or(BOOKS[i].2),
        None if language == "id" => BOOKS[i].0,
        None => BOOKS[i].2,
    }
}

/// Parses "Yoh 3:16-18, 20; 4:1", "yoh 3 16", "1 Kor 13", "Kej 1:1-2:3", "mzm23", "約翰福音 3章16節". A part that starts with a
/// number keeps the book before it.
pub fn parse_reference(s: &str) -> Result<Vec<Passage>, String> {
    parse_reference_with(s, find_book)
}

fn parse_reference_with(s: &str, find: impl Fn(&str) -> Result<u8, String>) -> Result<Vec<Passage>, String> {
    let normalized: String = s.chars().map(|c| match c {
        '：' => ':', '、' | '，' => ',', '；' => ';', '–' | '—' | '－' | '～' => '-',
        '０'..='９' => char::from_u32(c as u32 - '０' as u32 + '0' as u32).unwrap_or(c),
        _ => c,
    }).collect();
    let mut out = Vec::new();
    let mut book = None;
    for part in normalized.split(';').map(str::trim).filter(|p| !p.is_empty()) {
        // the book is everything before the first digit that follows a letter (a leading number is
        // part of the name: "1 Kor", "2yoh", "5. Mose")
        let chars: Vec<char> = part.chars().collect();
        let leading_number = chars.first().is_some_and(|c| ('1'..='5').contains(c))
            && chars
                .iter()
                .skip(if chars.get(1) == Some(&'.') { 2 } else { 1 })
                .find(|c| !c.is_whitespace())
                .is_some_and(|c| c.is_alphabetic() && !"章장篇편節节절".contains(*c));
        let names_a_book = leading_number || chars.first().is_some_and(|c| c.is_alphabetic());
        let mut i = if leading_number { 1 } else { 0 };
        let mut seen_letter = false;
        while names_a_book && i < chars.len() && !(chars[i].is_ascii_digit() && seen_letter) {
            seen_letter |= chars[i].is_alphabetic();
            i += 1;
        }
        let (name, spec): (String, String) =
            (chars[..i].iter().collect(), chars[i..].iter().collect());
        let b = if name.trim().is_empty() {
            book.ok_or_else(|| format!("\"{part}\": which book?"))?
        } else {
            find(name.trim())?
        };
        book = Some(b);
        // "3章16節", "3장 16절"
        let spec = spec.replace(['章', '장', '篇', '편'], ":").replace(['節', '节', '절'], "").replace(": ", ":");
        let spec = spec.trim_end_matches([':', ' ']).replace(":-", "-");
        // A space between two numbers is the fastest way to type a verse: "yoh 3 16-18".
        let spaced = spec.trim().split_once(char::is_whitespace)
            .filter(|(c, v)| !spec.contains([':', '.']) && !c.is_empty()
                && c.chars().all(|c| c.is_ascii_digit()) && v.trim_start().starts_with(|c: char| c.is_ascii_digit()))
            .map(|(c, v)| format!("{c}:{v}"));
        let spec: String = spaced.unwrap_or(spec)
            .chars()
            .filter(|c| !c.is_whitespace())
            .map(|c| if c == '.' { ':' } else { c })
            .collect();
        if spec.is_empty() {
            return Err(format!("\"{part}\": which chapter?"));
        }
        let num = |x: &str| {
            x.parse::<u32>()
                .map_err(|_| format!("\"{part}\": \"{x}\" is not a number"))
        };
        let mut chapter = None;
        for piece in spec.split(',').filter(|p| !p.is_empty()) {
            let (from, to) = piece
                .split_once('-')
                .map_or((piece, None), |(a, b)| (a, Some(b)));
            let one = ONE_CHAPTER.contains(&b);
            let start = match from.split_once(':') {
                Some((c, v)) => (num(c)?, num(v)?),
                None if chapter.is_some() => (chapter.unwrap_or(1), num(from)?), // "3:16,18": 18 is a verse
                None if one => (1, num(from)?),
                None => (num(from)?, 0),
            };
            let end = match to {
                Some(t) => match t.split_once(':') {
                    Some((c, v)) => (num(c)?, num(v)?),
                    None if start.1 == 0 => (num(t)?, u32::MAX), // "23-24": whole chapters
                    None => (start.0, num(t)?),
                },
                None if start.1 == 0 => (start.0, u32::MAX),
                None => start,
            };
            if start.0 == 0 || end < start {
                return Err(format!("\"{part}\": {piece} runs backwards"));
            }
            chapter = Some(end.0);
            out.push(Passage {
                book: b,
                start,
                end,
            });
        }
    }
    if out.is_empty() {
        return Err("no reference".into());
    }
    Ok(out)
}

/// "Yohanes 3:16-18", "Mazmur 23", "Kejadian 1:1-2:3", with the book name in `language`.
pub fn label(p: &Passage, language: &str) -> String {
    label_with(p, book_name(p.book, language))
}

/// [`label`] with a given book name (a Bible's own: 约翰福音 3:16).
pub fn label_with(p: &Passage, book: &str) -> String {
    let one = ONE_CHAPTER.contains(&p.book);
    let (s, e) = (p.start, p.end);
    let at = |c: u32, v: u32| {
        if one {
            v.to_string()
        } else {
            format!("{c}:{v}")
        }
    };
    if s.1 == 0 && e.1 == u32::MAX {
        return if s.0 == e.0 {
            format!("{book} {}", s.0)
        } else {
            format!("{book} {}-{}", s.0, e.0)
        };
    }
    if s == e {
        format!("{book} {}", at(s.0, s.1))
    } else if s.0 == e.0 {
        format!("{book} {}-{}", at(s.0, s.1), e.1)
    } else {
        format!("{book} {}-{}:{}", at(s.0, s.1), e.0, e.1)
    }
}

impl Bible {
    pub fn parse_reference(&self, input: &str) -> Result<Vec<Passage>, String> {
        parse_reference_with(input, |name| {
            let normalized = norm(name);
            self.books.iter().find(|b| norm(&b.name) == normalized)
                .map_or_else(|| find_book_in(name, &self.language), |b| Ok(b.number))
        })
    }
    pub fn book(&self, number: u8) -> Option<&Book> {
        self.books.iter().find(|b| b.number == number)
    }

    /// The reference with this Bible's own book name.
    pub fn label(&self, p: &Passage) -> String {
        match self.book(p.book) {
            Some(b) if !b.name.is_empty() => label_with(p, &b.name),
            _ => label(p, &self.language),
        }
    }

    /// The last verse whose text stands at this one: 7 for verse 6 of a translation that prints "6-7".
    fn last_joined(&self, book: u8, (c, v): (u32, u32)) -> (u32, u32) {
        let chapter = self.book(book).and_then(|b| b.chapters.get(c as usize - 1));
        let more = chapter.map_or(0, |ch| ch.iter().skip(v as usize).take_while(|t| joined(t) == Some((c, v))).count());
        (c, v + more as u32)
    }

    /// The verses of `p` as (chapter, verse, text), skipping verses this translation leaves out. A
    /// verse that stands with an earlier one brings that one, once.
    pub fn verses(&self, p: &Passage) -> Vec<(u32, u32, &str)> {
        let Some(book) = self.book(p.book) else {
            return Vec::new();
        };
        let mut out: Vec<(u32, u32, &str)> = Vec::new();
        for c in p.start.0..=p.end.0.min(book.chapters.len() as u32) {
            let Some(chapter) = book.chapters.get(c as usize - 1) else {
                break;
            };
            let first = if c == p.start.0 { p.start.1.max(1) } else { 1 };
            let last = if c == p.end.0 {
                p.end.1.min(chapter.len() as u32)
            } else {
                chapter.len() as u32
            };
            for v in first..=last {
                let Some(t) = chapter.get(v as usize - 1).filter(|t| !t.is_empty()) else { continue };
                let (c, v) = joined(t).unwrap_or((c, v));
                if out.last().is_some_and(|l| (l.0, l.1) == (c, v)) { continue; }
                if let Some(t) = book.chapters.get(c as usize - 1).and_then(|ch| ch.get(v as usize - 1)) {
                    out.push((c, v, t.as_str()));
                }
            }
        }
        out
    }

    /// Verses containing every word of `query` (accents and case ignored), in Bible order.
    pub fn search(&self, query: &str, limit: usize) -> Vec<(u8, u32, u32)> {
        let fold = |s: &str| {
            s.chars()
                .filter_map(crate::fold::letter)
                .filter(|c| c.is_alphanumeric() || c.is_whitespace())
                .flat_map(char::to_lowercase)
                .collect::<String>()
        };
        let words: Vec<String> = fold(query).split_whitespace().map(str::to_owned).collect();
        if words.is_empty() {
            return Vec::new();
        }
        let mut hits = Vec::new();
        for b in &self.books {
            for (c, chapter) in b.chapters.iter().enumerate() {
                for (v, t) in chapter.iter().enumerate() {
                    if joined(t).is_some() { continue; }
                    let t = fold(t);
                    if words.iter().all(|w| t.contains(w.as_str())) {
                        hits.push((b.number, c as u32 + 1, v as u32 + 1));
                        if hits.len() >= limit {
                            return hits;
                        }
                    }
                }
            }
        }
        hits
    }

    /// Reads the JSON files the church's FaithFlow system keeps: either {"metadata": {...},
    /// "verses": [{book, book_name, chapter, verse, text}]} or {"Genesis": {"1": {"1": text}}}.
    pub fn from_faithflow(
        json: &[u8],
        abbreviation: &str,
        language: &str,
    ) -> Result<Bible, String> {
        let v: serde_json::Value = serde_json::from_slice(json).map_err(|e| e.to_string())?;
        // footnote stars out, runs of spaces as one; Chinese has no spaces between characters (the
        // sources space every character) but keeps the ideographic space of respect before 神
        let clean = |t: &str| {
            let t = t.replace('*', "");
            if language == "zh" {
                t.replace(' ', "")
            } else {
                t.split_whitespace().collect::<Vec<_>>().join(" ")
            }
        };
        let mut books: Vec<Book> = Vec::new();
        let mut put = |number: u8, name: &str, c: usize, verse: usize, text: String| {
            if !(1..=66).contains(&number) || c == 0 || verse == 0 {
                return;
            }
            let i = match books.iter().position(|b| b.number == number) {
                Some(i) => i,
                None => {
                    books.push(Book {
                        number,
                        name: name.to_owned(),
                        chapters: Vec::new(),
                    });
                    books.len() - 1
                }
            };
            let b = &mut books[i];
            if b.chapters.len() < c {
                b.chapters.resize(c, Vec::new());
            }
            let ch = &mut b.chapters[c - 1];
            if ch.len() < verse {
                ch.resize(verse, String::new());
            }
            ch[verse - 1] = text;
        };
        let (name, copyright) = match &v["metadata"] {
            serde_json::Value::Object(m) => (
                m.get("name")
                    .and_then(|x| x.as_str())
                    .unwrap_or(abbreviation)
                    .to_owned(),
                m.get("owner")
                    .or_else(|| m.get("publisher"))
                    .and_then(|x| x.as_str())
                    .unwrap_or("")
                    .to_owned(),
            ),
            _ => (abbreviation.to_owned(), String::new()),
        };
        if let Some(verses) = v["verses"].as_array() {
            for x in verses {
                let n = x["book"].as_u64().unwrap_or(0) as u8;
                let book_name = x["book_name"]
                    .as_str()
                    .map(str::to_owned)
                    .unwrap_or_else(|| book_name(n, language).to_owned());
                put(
                    n,
                    &book_name,
                    x["chapter"].as_u64().unwrap_or(0) as usize,
                    x["verse"].as_u64().unwrap_or(0) as usize,
                    clean(x["text"].as_str().unwrap_or("")),
                );
            }
        } else if let Some(map) = v.as_object() {
            for (bk, chapters) in map {
                let n = find_book(bk)?;
                for (c, verses) in chapters.as_object().into_iter().flatten() {
                    for (verse, text) in verses.as_object().into_iter().flatten() {
                        put(
                            n,
                            &book_name(n, language).to_owned(),
                            c.parse().unwrap_or(0),
                            verse.parse().unwrap_or(0),
                            clean(text.as_str().unwrap_or("")),
                        );
                    }
                }
            }
        }
        books.sort_by_key(|b| b.number);
        if books.is_empty() {
            return Err("no verses found".into());
        }
        Ok(Bible {
            abbreviation: abbreviation.to_owned(),
            name,
            language: language.to_owned(),
            copyright,
            books,
        })
    }
}

/// Splits a verse longer than `max` characters into parts of similar length, at the punctuation
/// nearest each cut, else at a space.
pub fn split_for_slides(text: &str, max: usize) -> Vec<String> {
    let len = text.chars().count();
    if len <= max || max == 0 {
        return vec![text.to_owned()];
    }
    split_into_slides(text, len.div_ceil(max))
}

fn cjk(ch: char) -> bool {
    ('\u{3400}'..='\u{9fff}').contains(&ch) || "。！？，；、：".contains(ch)
}

fn verse_boundary(prev: char, ch: char) -> bool {
    (!prev.is_whitespace() && ch.is_whitespace())
        || (cjk(prev) && ('\u{3400}'..='\u{9fff}').contains(&ch))
}

/// Break at words, preferring the end of a sentence. Keep the same scoring as
/// VersePages in the card editor. A short verse can have fewer parts than
/// requested, but will never turn a single word into several fragments.
pub fn split_into_slides(text: &str, parts: usize) -> Vec<String> {
    let chars: Vec<char> = text.trim().chars().collect();
    let len = chars.len();
    if parts <= 1 || len <= 1 { return vec![text.to_owned()]; }
    // Match VersePages. Never put just "16" on the first page of John 3:16.
    let number = chars.iter().take_while(|ch| ch.is_ascii_digit()).count();
    let cuts: Vec<usize> = (1..len).filter(|&i| (i != number || !chars[i].is_whitespace())
        && verse_boundary(chars[i - 1], chars[i])).collect();
    let count = parts.min(cuts.len() + 1);
    let mut out = Vec::with_capacity(count);
    let mut from = 0;
    for i in 1..count {
        let score = |offset: usize| {
            let weight = match chars[offset - 1] {
                '.' | '!' | '?' | '。' | '！' | '？' => 25,
                ',' | ';' | ':' | '，' | '；' | '、' | '：' => 16,
                _ => 0,
            };
            (offset * count).abs_diff(len * i) as i64 * 100 - weight * len as i64
        };
        let stop = cuts.len() - (count - i - 1);
        let Some(cut) = cuts[..stop].iter().copied().filter(|&x| x > from).min_by_key(|&x| score(x))
            else { break; };
        out.push(chars[from..cut].iter().collect::<String>().trim().to_owned());
        from = cut;
    }
    out.push(chars[from..].iter().collect::<String>().trim().to_owned());
    out
}

/// How scripture slides are made (the church's ProPresenter Bible settings: a new slide per verse,
/// the reference on the last line, no translation name in it).
#[derive(Debug, Clone)]
pub struct SlideOptions {
    pub verse_numbers: bool,
    /// Longer verses are split over slides.
    pub max_chars: usize,
    /// Add the translation to the reference line ("Yohanes 3:16 (TB)").
    pub translation_in_reference: bool,
    pub slide_parts: usize,
}

pub const VERSE_BOX: &str = "Scripture verse";
pub const REFERENCE_BOX: &str = "Scripture reference";

/// Lay out an individual card without changing its Library source. A split can
/// move a boundary, but cannot replace a word, drop a verse, or run a cue twice.
pub fn paginate(
    mut doc: std::sync::Arc<crate::model::Presentation>,
    range: Option<&crate::model::SlideRange>,
) -> Result<std::sync::Arc<crate::model::Presentation>, &'static str> {
    use crate::model::{Element, Slide};
    let Some(range) = range.filter(|r| !r.verses.is_empty()) else { return Ok(doc); };
    let invalid = "The verse has changed. Reopen the card to choose the slide breaks.";
    if range.first_slide_id.is_some() || range.last_slide_id.is_some() || doc.bible_reference.is_none() {
        return Err(invalid);
    }
    let mut rules = std::collections::HashMap::new();
    for rule in &range.verses {
        if !(1..=256).contains(&rule.source_slides) || rule.after_characters.len() >= 64
            || rules.insert(rule.first_slide_id.as_str(), rule).is_some()
        {
            return Err(invalid);
        }
    }
    fn parts(slide: &Slide) -> Option<(&str, &str)> {
        let [Element::Text(text), Element::Text(reference)] = slide.elements.as_slice() else { return None; };
        (text.name == VERSE_BOX && reference.name == REFERENCE_BOX)
            .then_some((text.text.trim(), reference.text.as_str()))
    }
    for group in &mut std::sync::Arc::make_mut(&mut doc).groups {
        let mut source = std::mem::take(&mut group.slides).into_iter();
        while let Some(first) = source.next() {
            let Some(rule) = rules.remove(first.id.as_str()) else {
                group.slides.push(first);
                continue;
            };
            let (body, reference) = parts(&first).ok_or(invalid)?;
            let mut full = body.to_owned();
            for _ in 1..rule.source_slides {
                let slide = source.next().ok_or(invalid)?;
                let (more, address) = parts(&slide).ok_or(invalid)?;
                if address != reference || !slide.actions.is_empty() || !slide.notes.is_empty() || slide.enabled != first.enabled {
                    return Err(invalid);
                }
                if !(full.ends_with(cjk) && more.starts_with(cjk)) { full.push(' '); }
                full.push_str(more);
            }
            let chars: Vec<_> = full.char_indices().map(|(i, _)| i).chain([full.len()]).collect();
            let n = rule.after_characters.len() + 1;
            let mut start = 0;
            for (i, end) in rule.after_characters.iter().copied().chain([(chars.len() - 1) as u32]).enumerate() {
                let end = *chars.get(end as usize).ok_or(invalid)?;
                let body = full.get(start..end).ok_or(invalid)?.trim();
                if body.is_empty() { return Err(invalid); }
                if let Some(ch) = full[end..].chars().next()
                    && !verse_boundary(full[..end].chars().next_back().ok_or(invalid)?, ch)
                {
                    return Err(invalid);
                }
                let mut page = first.clone();
                if i != 0 {
                    page.id = format!("{}~page-{}", first.id, i + 1);
                    page.actions.clear();
                    page.notes.clear();
                }
                page.label = if n > 1 { format!("{reference} · {}/{n}", i + 1) } else { reference.to_owned() };
                if let Element::Text(t) = &mut page.elements[0] { t.text = body.to_owned(); }
                group.slides.push(page);
                start = end;
            }
        }
    }
    if !rules.is_empty() { return Err(invalid); }
    Ok(doc)
}

impl Default for SlideOptions {
    fn default() -> Self {
        SlideOptions {
            verse_numbers: false,
            max_chars: 260,
            translation_in_reference: false,
            slide_parts: 0,
        }
    }
}

/// A presentation of `passages`: one group per passage, one slide per verse (split when long), each
/// a copy of `style` (a text box from an existing scripture slide, so new slides look like the old
/// ones) carrying the verse and its reference. Use the reader-facing reference, e.g. "Yohanes 3:16-18 (TB)".
pub fn scripture_presentation(
    bible: &Bible,
    passages: &[Passage],
    id: &str,
    library: &str,
    style: &crate::model::TextBox,
    opts: &SlideOptions,
) -> crate::model::Presentation {
    use crate::model::{Element, Group, Presentation, Slide};
    let lang = bible.language.as_str();
    let tag = |s: String| {
        if opts.translation_in_reference {
            format!("{s} ({})", bible.abbreviation)
        } else {
            s
        }
    };
    let mut groups = Vec::new();
    for (g, p) in passages.iter().enumerate() {
        let mut slides = Vec::new();
        let verses = bible.verses(p);
        let forced_parts = opts.slide_parts > 0 && verses.len() == 1 && passages.len() == 1;
        for (c, v, text) in verses {
            let reference = tag(bible.label(
                &Passage {
                    book: p.book,
                    start: (c, v),
                    end: bible.last_joined(p.book, (c, v)),
                },
            ));
            let parts = if forced_parts {
                split_into_slides(text, opts.slide_parts)
            } else {
                split_for_slides(text, opts.max_chars)
            };
            let count = parts.len();
            for (k, part) in parts.into_iter().enumerate() {
                let number = if opts.verse_numbers && k == 0 {
                    format!("{v} ")
                } else {
                    String::new()
                };
                let mut verse = style.clone();
                verse.name = VERSE_BOX.into();
                verse.text = format!("{number}{part}");
                let mut citation = style.clone();
                citation.name = REFERENCE_BOX.into();
                citation.text.clone_from(&reference);
                let footer = (style.size * 1.1).min(style.rect[3] * 0.26);
                verse.rect[3] -= footer;
                citation.rect[1] += verse.rect[3];
                citation.rect[3] = footer;
                citation.size *= 0.65;
                slides.push(Slide {
                    id: format!("{id}-{g}-{c}-{v}-{k}"),
                    label: if count > 1 { format!("{reference} · {}/{}", k + 1, count) } else { reference.clone() },
                    enabled: true,
                    size: [1920.0, 1080.0],
                    background: None,
                    elements: vec![Element::Text(verse), Element::Text(citation)],
                    actions: Vec::new(),
                    notes: String::new(),
                    transition: None,
                    completion: None,
                    source_text: None,
                    lyric_languages: None,
                    pptx_phases: Vec::new(),
                    pptx_alpha: false,
                    pptx_audio: Vec::new(),
                    pptx_track: Vec::new(),
                    playback: None,
                });
            }
        }
        groups.push(Group {
            id: format!("{id}-g{g}"),
            name: bible.label(p),
            color: None,
            slides,
        });
    }
    let first = passages.first().map(|p| bible.label(p)).unwrap_or_default();
    let more = if passages.len() > 1 { " dst" } else { "" };
    Presentation {
        id: id.to_owned(),
        name: format!("{first}{more} ({})", bible.abbreviation),
        library: library.to_owned(),
        groups,
        // marks the presentation as the Bible's own wording: the spelling net never corrects it
        bible_reference: Some(format!("{} {}", passages.iter().map(|p| label(p, lang)).collect::<Vec<_>>().join("; "), bible.abbreviation)),
        ..Default::default()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    // Operators type references many ways; each must reach the verses they mean, and a wrong one
    // must say why instead of showing the wrong verse.
    #[test]
    fn references_parse_the_way_operators_type_them() {
        let p = |s: &str| parse_reference(s).unwrap();
        let one = |b, s, e| Passage {
            book: b,
            start: s,
            end: e,
        };
        assert_eq!(p("Yoh 3:16"), [one(43, (3, 16), (3, 16))]);
        assert_eq!(p("yoh3:16-18"), [one(43, (3, 16), (3, 18))]);
        assert_eq!(p("yoh 3 16"), [one(43, (3, 16), (3, 16))]);
        assert_eq!(p("1 kor 13 4 - 7"), [one(46, (13, 4), (13, 7))]);
        assert_eq!(p("yoh 3 16, 18"), [one(43, (3, 16), (3, 16)), one(43, (3, 18), (3, 18))]);
        assert_eq!(p("Mazmur 23 - 24"), [one(19, (23, 0), (24, u32::MAX))]);
        assert_eq!(p("1 Kor 13:4-7"), [one(46, (13, 4), (13, 7))]);
        assert_eq!(p("1kor 13"), [one(46, (13, 0), (13, u32::MAX))]);
        assert_eq!(p("Mazmur 23"), [one(19, (23, 0), (23, u32::MAX))]);
        assert_eq!(p("Kej 1:1-2:3"), [one(1, (1, 1), (2, 3))]);
        assert_eq!(
            p("Yoh 3:16,18-19; 4:1"),
            [
                one(43, (3, 16), (3, 16)),
                one(43, (3, 18), (3, 19)),
                one(43, (4, 1), (4, 1))
            ]
        );
        assert_eq!(p("Kisah Para Rasul 2:1"), [one(44, (2, 1), (2, 1))]);
        assert_eq!(p("Yud 3"), [one(65, (1, 3), (1, 3))]);
        assert_eq!(p("John 1:1"), [one(43, (1, 1), (1, 1))]);
        assert_eq!(p("1 Petrus 1:3-4"), [one(60, (1, 3), (1, 4))]);
        assert_eq!(p("Ibrani 4.15-16"), [one(58, (4, 15), (4, 16))]);
        assert!(parse_reference("Y 3:16").unwrap_err().contains("could be"));
        assert!(parse_reference("Yoh 3:18-16").is_err());
        assert!(parse_reference("Zzz 1:1").is_err());
        assert_eq!(label(&p("1 kor 13:4-7")[0], "id"), "1 Korintus 13:4-7");
        assert_eq!(label(&p("kej 1:1-2:3")[0], "id"), "Kejadian 1:1-2:3");
        assert_eq!(label(&p("mzm 23")[0], "en"), "Psalms 23");
    }

    #[test]
    fn a_book_is_found_by_its_name_in_other_languages() {
        for (typed, book, start) in [
            ("Juan 3:16", 43, (3, 16)), ("Génesis 1.1", 1, (1, 1)), ("genesis 1:1", 1, (1, 1)), ("João 3:16", 43, (3, 16)), ("joao 3:16", 43, (3, 16)),
            ("1 Coríntios 13:4", 46, (13, 4)), ("Jean 3:16", 43, (3, 16)), ("1. Mose 1,1", 1, (1, 0)), ("5. Mose 6:4", 5, (6, 4)), ("Römer 8:28", 45, (8, 28)),
            ("1. Korinther 13:4", 46, (13, 4)), ("Openbaring 1:8", 66, (1, 8)), ("Giovanni 3:16", 43, (3, 16)),
            ("約翰福音 3:16", 43, (3, 16)), ("约 3:16", 43, (3, 16)), ("約3：16", 43, (3, 16)), ("詩篇 23:1", 19, (23, 1)), ("林前 13章4節", 46, (13, 4)),
            ("太 5章3节", 40, (5, 3)), ("요한복음 3장 16절", 43, (3, 16)), ("고전 13:4", 46, (13, 4)), ("시편 23편", 19, (23, 0)),
            ("ヨハネの福音書 3:16", 43, (3, 16)), ("黙示録 1:8", 66, (1, 8)), ("Giăng 3:16", 43, (3, 16)), ("giang 3:16", 43, (3, 16)),
            ("I Cô-rinh-tô 13:4", 46, (13, 4)), ("Thi thiên 23:1", 19, (23, 1)), ("Mga Awit 23:1", 19, (23, 1)), ("От Иоанна 3:16", 43, (3, 16)),
            ("Ин 3:16", 43, (3, 16)), ("1 Царств 3:1", 9, (3, 1)), ("Yohana 3:16", 43, (3, 16)), ("II Kor 5:17", 47, (5, 17)),
        ] {
            let found = parse_reference(typed).unwrap_or_else(|e| panic!("{typed}: {e}"));
            assert_eq!((found[0].book, found[0].start), (book, start), "{typed}");
        }
        assert_eq!(parse_reference("요 3장 16절; 4장 1절").unwrap()[1].start, (4, 1));
        // A short form that is open in the languages of this house stays an error; a Bible knows its own.
        assert!(parse_reference("ez 1:1").unwrap_err().contains("could be"));
        let bible = |language: &str| Bible { language: language.into(), ..Default::default() };
        assert_eq!(bible("es").parse_reference("Ez 1:1").unwrap()[0].book, 26);
        assert_eq!(bible("pt").parse_reference("Jo 3:16").unwrap_or_default().first().map(|p| p.book), Some(18), "Jó");
        assert_eq!(label(&parse_reference("yoh 3:16").unwrap()[0], "es"), "Juan 3:16");
        assert_eq!(label(&parse_reference("yoh 3:16").unwrap()[0], "zh-Hant"), "約翰福音 3:16");
        assert_eq!(label(&parse_reference("yoh 3:16").unwrap()[0], "xx"), "John 3:16");
    }

    #[test]
    fn every_language_names_66_books_without_two_of_one_name() {
        for (language, books) in KNOWN.iter() {
            assert_eq!(books.len(), 66, "{language}");
            let mut seen = std::collections::HashMap::new();
            for (i, name) in books.iter().enumerate().flat_map(|(i, names)| names.iter().map(move |n| (i, n))) {
                assert!(!name.is_empty(), "{language} {i}");
                assert_eq!(*seen.entry(name).or_insert(i), i, "{language} {name}");
            }
        }
    }

    #[test]
    fn verses_and_long_verse_splits() {
        assert_eq!(split_into_slides("16 Karena begitu besar", 8), ["16 Karena", "begitu", "besar"]);
        let bible = Bible {
            abbreviation: "T".into(),
            language: "en".into(),
            books: vec![Book {
                number: 43,
                name: "John".into(),
                chapters: vec![vec!["a".into(), "".into(), "c".into()]],
            }],
            ..Default::default()
        };
        let got = bible.verses(&parse_reference("Jn 1").unwrap()[0]);
        assert_eq!(got, [(1, 1, "a"), (1, 3, "c")]); // a verse the translation leaves out is skipped
        // "2-3" of a translation that joins verses: verse 3 brings the joined text, once, under both numbers
        let joined = Bible { books: vec![Book { number: 43, name: "John".into(),
            chapters: vec![vec!["a".into(), "b and c".into(), "(1:2)".into(), "d".into()]] }], ..bible.clone() };
        let ask = |r: &str| joined.verses(&parse_reference(r).unwrap()[0]);
        assert_eq!(ask("Jn 1"), [(1, 1, "a"), (1, 2, "b and c"), (1, 4, "d")]);
        assert_eq!(ask("Jn 1:3"), [(1, 2, "b and c")]);
        assert_eq!(ask("Jn 1:3-4"), [(1, 2, "b and c"), (1, 4, "d")]);
        assert!(joined.search("2", 9).is_empty());
        let slides = scripture_presentation(&joined, &parse_reference("Jn 1:3-4").unwrap(), "t", "Ayat",
            &Default::default(), &SlideOptions::default());
        let labels: Vec<_> = slides.groups[0].slides.iter().map(|s| s.label.as_str()).collect();
        assert!(labels[0].starts_with("John 1:2-3") && labels[1].starts_with("John 1:4"), "{labels:?}");
        let long = "One two three four five, six seven eight nine ten. Eleven twelve thirteen fourteen fifteen sixteen.";
        let parts = split_for_slides(long, 60);
        assert_eq!(parts.len(), 2);
        assert!(parts[0].ends_with("ten."), "{parts:?}");
    }

    #[test]
    fn only_the_card_changes_when_a_verse_is_repaginated() {
        use crate::model::{Element, SlideRange, VerseBreaks};
        use std::sync::Arc;
        let bible = Bible {
            language: "id".into(),
            books: vec![Book {
                number: 43, name: "Yohanes".into(),
                chapters: vec![vec!["Kasih 🌿 hadir, damai kembali.".into(), "Terang.".into()]],
            }],
            ..Default::default()
        };
        let mut doc = scripture_presentation(
            &bible, &parse_reference("Yoh 1:1-2").unwrap(), "id", "Ayat", &Default::default(),
            &SlideOptions { max_chars: 17, ..Default::default() },
        );
        let source = &mut doc.groups[0].slides;
        assert_eq!(source.len(), 3);
        source[0].notes = "Read slowly".into();
        let first = source[0].id.clone();
        let source = Arc::new(doc);
        let range = |after: &[u32]| SlideRange {
            verses: vec![VerseBreaks {
                first_slide_id: first.clone(), source_slides: 2, after_characters: after.to_vec(),
            }],
            ..Default::default()
        };
        let body = |page: &crate::model::Slide| match &page.elements[0] {
            Element::Text(t) => t.text.clone(),
            _ => panic!("expected the verse text"),
        };
        let edited = paginate(source.clone(), Some(&range(&[7, 14]))).unwrap();
        let pages = &edited.groups[0].slides;
        assert_eq!(pages.iter().map(body).collect::<Vec<_>>(), ["Kasih 🌿", "hadir,", "damai kembali.", "Terang."]);
        assert_eq!(pages[0].notes, "Read slowly");
        assert!(pages[1].notes.is_empty() && pages[2].notes.is_empty());
        assert!(pages[1].label.ends_with("2/3"));
        assert_eq!(pages[3].id, source.groups[0].slides[2].id);
        assert_eq!(source.groups[0].slides.len(), 3);
        let merged = paginate(source.clone(), Some(&range(&[]))).unwrap();
        assert_eq!(body(&merged.groups[0].slides[0]), "Kasih 🌿 hadir, damai kembali.");
        for invalid in [&[0][..], &[2], &[7, 7], &[14, 7], &[999]] {
            assert!(paginate(source.clone(), Some(&range(invalid))).is_err());
        }
        let mut changed = range(&[]);
        changed.verses[0].source_slides = 3;
        assert!(paginate(source.clone(), Some(&changed)).is_err());
        let mut duplicate = range(&[7]);
        duplicate.verses.push(duplicate.verses[0].clone());
        assert!(paginate(source.clone(), Some(&duplicate)).is_err());
        assert_eq!(split_into_slides("平安，喜樂。", 2), ["平安，", "喜樂。"]);
        assert_eq!(split_into_slides("Damai", 5), ["Damai"]);
    }
}
