//! A Bible translation from a file: OSIS, Zefania XML, OpenSong XML, USFM (one file or a folder with one file for
//! each book) and our own JSON. Notes, headings and cross references stay out. The church answers for its licence.

use super::songs::text;
use crate::bible::{Bible, Book, book_name, find_book};
use crate::book_names::NAMES;
use roxmltree::Node;
use std::path::Path;

const MOST_BYTES: u64 = 96 << 20;
/// Book codes in the order of [`crate::bible::BOOKS`]: OSIS, and USFM where it differs in more than the case.
const OSIS: [&str; 66] = [
    "gen", "exod", "lev", "num", "deut", "josh", "judg", "ruth", "1sam", "2sam", "1kgs", "2kgs", "1chr", "2chr", "ezra", "neh", "esth", "job",
    "ps", "prov", "eccl", "song", "isa", "jer", "lam", "ezek", "dan", "hos", "joel", "amos", "obad", "jonah", "mic", "nah", "hab", "zeph", "hag",
    "zech", "mal", "matt", "mark", "luke", "john", "acts", "rom", "1cor", "2cor", "gal", "eph", "phil", "col", "1thess", "2thess", "1tim", "2tim",
    "titus", "phlm", "heb", "jas", "1pet", "2pet", "1john", "2john", "3john", "jude", "rev",
];
const USFM: [&str; 66] = [
    "gen", "exo", "lev", "num", "deu", "jos", "jdg", "rut", "1sa", "2sa", "1ki", "2ki", "1ch", "2ch", "ezr", "neh", "est", "job", "psa", "pro",
    "ecc", "sng", "isa", "jer", "lam", "ezk", "dan", "hos", "jol", "amo", "oba", "jon", "mic", "nam", "hab", "zep", "hag", "zec", "mal", "mat",
    "mrk", "luk", "jhn", "act", "rom", "1co", "2co", "gal", "eph", "php", "col", "1th", "2th", "1ti", "2ti", "tit", "phm", "heb", "jas", "1pe",
    "2pe", "1jn", "2jn", "3jn", "jud", "rev",
];

/// Puts verses in their place. The deuterocanonical books have no place in the app and are left out.
#[derive(Default)]
struct Text { books: Vec<Book> }

impl Text {
    fn add(&mut self, book: u8, name: Option<&str>, chapter: usize, verse: usize, words: &str) {
        // The longest psalm has 176 verses; a number far above that is a mistake in the file
        if !(1..=66).contains(&book) || !(1..=150).contains(&chapter) || !(1..=200).contains(&verse) { return; }
        let i = self.books.iter().position(|b| b.number == book).unwrap_or_else(|| {
            self.books.push(Book { number: book, name: name.unwrap_or_default().trim().to_owned(), chapters: Vec::new() });
            self.books.len() - 1
        });
        let chapters = &mut self.books[i].chapters;
        if chapters.len() < chapter { chapters.resize(chapter, Vec::new()); }
        let verses = &mut chapters[chapter - 1];
        if verses.len() < verse { verses.resize(verse, String::new()); }
        verses[verse - 1].push_str(words);
    }
}

/// The Bible in `path`, with the best guess for its name, short name and language. The operator can change these.
pub fn read(path: &Path) -> Result<Bible, String> {
    let load = |p: &Path| -> Result<Vec<u8>, String> {
        if std::fs::metadata(p).map_err(|e| e.to_string())?.len() > MOST_BYTES { return Err("the file is too large for a Bible".into()); }
        std::fs::read(p).map_err(|e| e.to_string())
    };
    let ext = |p: &Path| p.extension().unwrap_or_default().to_string_lossy().to_lowercase();
    let stem = path.file_stem().unwrap_or_default().to_string_lossy().into_owned();
    let mut bible = Bible { name: stem.clone(), ..empty() };
    let mut all = Text::default();
    if path.is_dir() || matches!(ext(path).as_str(), "usfm" | "sfm") {
        let mut files = if path.is_dir() {
            std::fs::read_dir(path).map_err(|e| e.to_string())?.flatten().map(|e| e.path()).filter(|p| matches!(ext(p).as_str(), "usfm" | "sfm")).collect()
        } else { vec![path.to_owned()] };
        files.sort();
        for file in files { usfm(&text(&load(&file)?), &mut all); }
    } else if ext(path) == "json" {
        let bytes = load(path)?;
        return serde_json::from_slice::<Bible>(&bytes).or_else(|_| Bible::from_faithflow(&bytes, &short(&stem), "")).ok()
            .filter(|b| !b.books.is_empty()).map(finish).ok_or_else(|| "there are no Bible verses in it".into());
    } else {
        let words = text(&load(path)?);
        let options = roxmltree::ParsingOptions { allow_dtd: false, ..Default::default() };
        let doc = roxmltree::Document::parse_with_options(&words, options).map_err(|_| "it is not a Bible file that we can read".to_owned())?;
        let root = doc.root_element();
        let info = |names: &[&str]| root.descendants().filter(|n| names.iter().any(|t| n.tag_name().name().eq_ignore_ascii_case(t)))
            .find_map(|n| n.text()).map(str::trim).filter(|t| !t.is_empty()).map(str::to_owned);
        match root.tag_name().name().to_lowercase().as_str() {
            "osis" => {
                osis(root, &mut None, &mut all);
                bible.language = root.descendants().find_map(|n| n.attribute(("http://www.w3.org/XML/1998/namespace", "lang"))).unwrap_or_default().to_owned();
                let work = root.descendants().find(|n| n.tag_name().name() == "work");
                bible.name = work.and_then(|w| w.children().find(|n| n.tag_name().name() == "title")).and_then(|n| n.text()).unwrap_or(&stem).trim().to_owned();
                bible.abbreviation = root.descendants().find_map(|n| n.attribute("osisIDWork")).unwrap_or_default().to_owned();
                bible.copyright = info(&["rights"]).unwrap_or_default();
            }
            "xmlbible" | "x" => {
                zefania(root, &mut all);
                bible.name = root.attribute("biblename").map(str::to_owned).or_else(|| info(&["title"])).unwrap_or(stem);
                bible.abbreviation = info(&["identifier"]).unwrap_or_default();
                bible.language = info(&["language"]).unwrap_or_default();
                bible.copyright = info(&["rights"]).unwrap_or_default();
            }
            "bible" => opensong(root, &mut all),
            _ => return Err("it is not a Bible file that we can read".into()),
        }
    }
    if all.books.is_empty() { return Err("there are no Bible verses in it".into()); }
    bible.books = all.books;
    Ok(finish(bible))
}

fn empty() -> Bible {
    Bible { abbreviation: String::new(), name: String::new(), language: String::new(), copyright: String::new(), books: Vec::new() }
}

/// "King James Version" -> "KJV", "kjv-osis" -> "KJVOSIS": a short name for the start.
fn short(name: &str) -> String {
    let words: Vec<&str> = name.split(|c: char| !c.is_alphanumeric()).filter(|w| !w.is_empty()).collect();
    let initials = words.len() > 2 && words.iter().all(|w| w.chars().count() > 1);
    let s: String = if initials { words.iter().filter_map(|w| w.chars().next()).collect() } else { words.concat() };
    s.to_uppercase().chars().take(8).collect()
}

fn finish(mut bible: Bible) -> Bible {
    let code = bible.language.split(['-', '_']).next().unwrap_or_default().to_lowercase();
    // three-letter codes, as OSIS and Zefania files have them
    bible.language = match code.as_str() {
        "ind" | "may" | "ms" => "id",
        "eng" => "en",
        "zho" | "chi" | "cmn" => "zh",
        "spa" => "es",
        "por" => "pt",
        "fra" | "fre" => "fr",
        "deu" | "ger" => "de",
        "nld" | "dut" => "nl",
        "ita" => "it",
        "kor" => "ko",
        "jpn" => "ja",
        "vie" => "vi",
        "tl" | "tgl" => "fil",
        "rus" => "ru",
        "swa" | "swh" => "sw",
        c => c,
    }
    .to_owned();
    let language = bible.language.clone();
    let made = short(if bible.abbreviation.trim().is_empty() || bible.abbreviation.len() > 12 { &bible.name } else { &bible.abbreviation });
    bible.abbreviation = made;
    bible.books.sort_by_key(|b| b.number);
    for verse in bible.books.iter_mut().flat_map(|b| &mut b.chapters).flatten() {
        *verse = verse.replace(['*', '¶'], "").split_whitespace().collect::<Vec<_>>().join(" ");
    }
    bible.speak(&language);
    bible
}

impl Bible {
    /// Sets the language, and what depends on it: the names of the books, and no spaces in Chinese and Japanese.
    pub fn speak(&mut self, language: &str) {
        self.language = language.to_owned();
        for book in &mut self.books {
            // a name of the file itself stays, one that we gave changes with the language
            let ours = |name: &str| name.is_empty() || ["id", "en"].iter().chain(NAMES.iter().map(|(l, _)| l)).any(|l| book_name(book.number, l) == name);
            if matches!(language, "id" | "en") || ours(&book.name) {
                let traditional = language == "zh" && book.chapters.iter().flatten().any(|v| v.contains(['說', '為', '來', '們', '華']));
                book.name = book_name(book.number, if traditional { "zh-Hant" } else { language }).to_owned();
            }
            if matches!(language, "zh" | "ja") { book.chapters.iter_mut().flatten().for_each(|v| *v = v.replace(' ', "")); }
        }
    }
}

fn code(list: &[&str; 66], code: &str) -> Option<u8> {
    list.iter().position(|c| code.eq_ignore_ascii_case(c)).map(|i| i as u8 + 1)
}

fn osis(node: Node, at: &mut Option<(u8, usize, usize)>, out: &mut Text) {
    let place = |id: &str| -> Option<(u8, usize, usize)> {
        let mut parts = id.split_whitespace().next()?.split('!').next()?.rsplitn(3, '.');
        let (verse, chapter, book) = (parts.next()?.parse().ok()?, parts.next()?.parse().ok()?, parts.next()?);
        Some((code(&OSIS, book.rsplit([':', '.']).next()?)?, chapter, verse))
    };
    for n in node.children() {
        if n.is_text() {
            if let Some((book, chapter, verse)) = *at { out.add(book, None, chapter, verse, n.text().unwrap_or_default()); }
            continue;
        }
        match n.tag_name().name() {
            "note" | "title" | "reference" | "header" | "rdg" | "figure" => {}
            "verse" if n.attribute("eID").is_some() => *at = None,
            "verse" => {
                *at = n.attribute("osisID").or(n.attribute("sID")).and_then(place);
                if n.has_children() { osis(n, at, out); *at = None; }
            }
            // The space between lines of poetry
            "l" | "lb" | "p" | "lg" | "q" => {
                if let Some((book, chapter, verse)) = *at { out.add(book, None, chapter, verse, " "); }
                osis(n, at, out);
            }
            _ => osis(n, at, out),
        }
    }
}

fn plain(node: Node, out: &mut String) {
    for n in node.children() {
        if n.is_text() { out.push_str(n.text().unwrap_or_default()); }
        else if n.tag_name().name().eq_ignore_ascii_case("br") { out.push(' '); }
        else if !["note", "caption", "xref", "remark"].iter().any(|t| n.tag_name().name().eq_ignore_ascii_case(t)) { plain(n, out); }
    }
}

fn number(n: Node, name: &str) -> usize { n.attribute(name).and_then(|v| v.trim().split('-').next()?.parse().ok()).unwrap_or(0) }

fn zefania(root: Node, out: &mut Text) {
    let is = |n: &Node, t: &str| n.tag_name().name().eq_ignore_ascii_case(t);
    for book in root.children().filter(|n| is(n, "BIBLEBOOK")) {
        for chapter in book.children().filter(|n| is(n, "CHAPTER")) {
            for verse in chapter.children().filter(|n| is(n, "VERS")) {
                let mut words = String::new();
                plain(verse, &mut words);
                out.add(number(book, "bnumber") as u8, book.attribute("bname"), number(chapter, "cnumber"), number(verse, "vnumber"), &words);
            }
        }
    }
}

fn opensong(root: Node, out: &mut Text) {
    let is = |t: &'static str| move |n: &Node| n.tag_name().name() == t;
    for (i, book) in root.children().filter(is("b")).enumerate() {
        let name = book.attribute("n").unwrap_or_default();
        let at = find_book(name).unwrap_or(i as u8 + 1);
        for chapter in book.children().filter(is("c")) {
            for verse in chapter.children().filter(is("v")) {
                let mut words = String::new();
                plain(verse, &mut words);
                out.add(at, Some(name), number(chapter, "n"), number(verse, "n"), &words);
            }
        }
    }
}

fn usfm(words: &str, out: &mut Text) {
    let (mut book, mut name, mut chapter, mut verse, mut keep) = (0, String::new(), 0, 0, false);
    // "\" starts a marker; what follows it up to the next marker belongs to it
    let mut until: Option<String> = None;
    for piece in words.split('\\').skip(1) {
        // A closing marker ends at its star: in "\\w tha\\w*t" the "t" is part of the word
        let end = piece.find(|c: char| !(c.is_ascii_alphanumeric() || c == '+')).map_or(piece.len(), |i| i + usize::from(piece[i..].starts_with('*')));
        let (marker, body) = piece.split_at(end);
        let marker = marker.trim_start_matches('+');
        // A note ends with its own marker, and holds others
        if let Some(close) = &until {
            if marker == close { until = None; if keep { out.add(book, Some(&name), chapter, verse, body); } }
            continue;
        }
        let kind = marker.trim_end_matches(|c: char| c.is_ascii_digit());
        match kind {
            "id" => { book = body.split_whitespace().next().and_then(|c| code(&USFM, c)).unwrap_or(0); (chapter, verse, keep) = (0, 0, false); name.clear(); }
            "h" => name = body.trim().to_owned(),
            "c" => { chapter = body.trim().split(|c: char| !c.is_ascii_digit()).next().and_then(|n| n.parse().ok()).unwrap_or(0); verse = 0; keep = false; }
            "v" => {
                let body = body.trim_start();
                let (n, rest) = body.split_once(char::is_whitespace).unwrap_or((body, ""));
                verse = n.split(|c: char| !c.is_ascii_digit()).next().and_then(|n| n.parse().ok()).unwrap_or(0);
                keep = verse > 0;
                out.add(book, Some(&name), chapter, verse, rest);
            }
            "f" | "x" | "fe" | "ef" | "ex" | "fig" | "rq" | "va" | "vp" => until = Some(format!("{marker}*")),
            // Headings and notes about the file are not part of a verse
            "s" | "r" | "d" | "sp" | "ms" | "mr" | "sr" | "sd" | "mt" | "mte" | "cl" | "cp" | "cd" | "qa" | "toc" | "toca" | "rem" | "ide" | "sts" | "usfm" | "is" | "ip" | "iot" | "io" => keep = false,
            "p" | "m" | "pi" | "mi" | "nb" | "pc" | "pr" | "po" | "pm" | "pmo" | "pmc" | "pmr" | "li" | "lim" | "lh" | "lf" | "q" | "qr" | "qc" | "qm" | "qd" | "b" | "tr" => {
                keep = verse > 0;
                if keep { out.add(book, Some(&name), chapter, verse, " "); out.add(book, Some(&name), chapter, verse, body); }
            }
            // "\w word|strong="H1"\w*": the word without its attributes
            _ if keep => {
                let body = if marker.ends_with('*') { body } else { body.strip_prefix(' ').unwrap_or(body).split('|').next().unwrap_or_default() };
                out.add(book, Some(&name), chapter, verse, body);
            }
            _ => {}
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn file(name: &str, words: &str) -> Result<Bible, String> {
        let path = std::env::temp_dir().join(format!("mp-bible-{}-{name}", std::process::id()));
        std::fs::write(&path, words).unwrap();
        let bible = read(&path);
        std::fs::remove_file(&path).unwrap();
        bible
    }
    fn verse(b: &Bible, book: u8, chapter: usize, verse: usize) -> &str { &b.book(book).unwrap().chapters[chapter - 1][verse - 1] }

    #[test]
    fn osis_with_verses_as_containers_or_as_marks() {
        let b = file("a.xml", r#"<osis xmlns="http://www.bibletechnologies.net/2003/OSIS/namespace"><osisText osisIDWork="KJV" xml:lang="en"><header><work osisWork="KJV"><title>King James Version</title></work></header>
<div type="book" osisID="Gen"><chapter osisID="Gen.1"><title>Creation</title><verse osisID="Gen.1.1">In the <w>beginning</w> God<note>or gods</note> created.</verse></chapter></div>
<div type="book" osisID="Ps"><chapter sID="Ps.23"/><lg><l><verse sID="Ps.23.1" osisID="Ps.23.1"/>The LORD is my shepherd;</l><l>I shall not want.<verse eID="Ps.23.1"/></l></lg> loose</div></osisText></osis>"#).unwrap();
        assert_eq!((b.abbreviation.as_str(), b.name.as_str(), b.language.as_str()), ("KJV", "King James Version", "en"));
        assert_eq!(verse(&b, 1, 1, 1), "In the beginning God created.");
        assert_eq!(verse(&b, 19, 23, 1), "The LORD is my shepherd; I shall not want.");
        assert_eq!(b.books[1].name, "Psalms");
    }

    #[test]
    fn zefania_opensong_and_json() {
        let z = file("z.xml", r#"<?xml version="1.0"?><XMLBIBLE biblename="Alkitab Contoh"><INFORMATION><language>IND</language><identifier>ALC</identifier></INFORMATION><BIBLEBOOK bnumber="43" bname="Yoh"><CHAPTER cnumber="3"><VERS vnumber="16">Karena <gr str="1">begitu</gr><NOTE>x</NOTE> besar</VERS></CHAPTER></BIBLEBOOK></XMLBIBLE>"#).unwrap();
        assert_eq!((z.abbreviation.as_str(), z.language.as_str(), z.books[0].name.as_str()), ("ALC", "id", "Yohanes"));
        assert_eq!(verse(&z, 43, 3, 16), "Karena begitu besar");
        let o = file("My Bible.xml", r#"<bible><b n="Genesis"><c n="1"><v n="1">In the beginning</v></c></b></bible>"#).unwrap();
        assert_eq!(verse(&o, 1, 1, 1), "In the beginning");
        let j = file("j.json", &serde_json::to_string(&o).unwrap()).unwrap();
        assert_eq!(j.books.len(), 1);
    }

    #[test]
    fn usfm_leaves_notes_and_headings_out() {
        let b = file("43JHN.usfm", "\\id JHN test\n\\h John\n\\mt1 John\n\\c 3\n\\s1 The new birth\n\\p\n\\v 16 For \\w Go|strong=\"G2316\"\\w*d so\\f + \\fr 3:16 \\ft a note\\f* loved\n\\q1 the \\add whole\\add* world\n\\s1 A heading\n\\p\n\\v 17-18 Next\n\\id TOB\n\\c 1\n\\v 1 Out").unwrap();
        assert_eq!(b.books.len(), 1);
        assert_eq!(verse(&b, 43, 3, 16), "For God so loved the whole world");
        assert_eq!(verse(&b, 43, 3, 17), "Next");
    }

    #[test]
    fn other_files_are_refused() {
        assert!(file("x.xml", "<settings/>").is_err() && file("y.xml", "no").is_err() && file("w.usfm", "nothing").is_err() && file("v.json", "{}").is_err());
    }
}
