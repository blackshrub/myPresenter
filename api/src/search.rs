//! Library search for Plan and Ctrl+K: titles and every slide's text, with case, accents, apostrophes
//! and hyphens ignored ("sgala" finds "s'gala", "setia mu" finds "setia-Mu"), and the spaces between
//! words too where a word starts ("disiksa" finds "di siksa", "setiamu" finds "setia-Mu"). An elision
//! is also read with its apostrophe as a dropped "e", so the whole word finds it ("segala" finds
//! "s'gala", "kepada" finds "k'pada"; "'Kau" stays "kau"). Ranked: the
//! title is the query, starts with it, holds it, a slide holds it, every word is somewhere in the title
//! or one slide. Runs on a worker against the latest snapshot; the folded text is kept per
//! presentation revision, so after the first search only edited presentations are folded again.

use crate::library::Library;
use crate::pb;
use engine::model::{Element, Presentation};
use std::collections::HashMap;
use std::sync::{Arc, Mutex, Weak};

/// Default and largest number of hits.
const LIMIT: usize = 200;
const MAX_LIMIT: usize = 5000;

// U+00C0..=U+00FF and U+0100..=U+017F with their accents taken off (0: no single letter, kept).
const LATIN1: &[u8; 64] =
    b"aaaaaa\0ceeeeiiiidnooooo\0ouuuuy\0\0aaaaaa\0ceeeeiiiidnooooo\0ouuuuy\0y";
const LATIN_EXT_A: &[u8; 128] = b"aaaaaaccccccccddddeeeeeeeeeegggggggghhhhiiiiiiiiii\0\0jjkkkllllllllllnnnnnnnnnoooooo\0\0rrrrrrssssssssttttttuuuuuuuuuuuuwwyyyzzzzzzs";

/// Lowercase, accents off, apostrophes gone, hyphens and runs of space as one space.
/// shortcut: folds Latin-1 and Latin Extended-A (and combining accents) only; take the
/// unicode-normalization crate if lyrics in other scripts need folding.
pub fn fold(s: &str) -> String {
    fold_as(s, false)
}

/// [fold], with `elided_e` an apostrophe between two letters read as a dropped "e": the whole word
/// of an elision ("s'gala" as "segala", "dib'rikan" as "diberikan").
fn fold_as(s: &str, elided_e: bool) -> String {
    let mut out = String::with_capacity(s.len());
    let mut space = true; // no leading space
    let mut letter = false; // the character before was a letter
    let mut chars = s.chars().peekable();
    while let Some(c) = chars.next() {
        let c = match c as u32 {
            0x300..=0x36F => continue, // combining accents
            n @ 0xC0..=0xFF => latin(LATIN1[n as usize - 0xC0], c),
            n @ 0x100..=0x17F => latin(LATIN_EXT_A[n as usize - 0x100], c),
            _ => c,
        };
        let was_letter = std::mem::replace(&mut letter, c.is_alphabetic());
        match c {
            c if apostrophe(c) => {
                if elided_e && was_letter && chars.peek().is_some_and(|n| n.is_alphabetic()) {
                    out.push('e');
                    letter = true;
                }
            }
            '-' | '\u{2010}' | '\u{2011}' | '\u{2013}' | '\u{2014}' | '_' => {
                push_space(&mut out, &mut space)
            }
            c if c.is_whitespace() => push_space(&mut out, &mut space),
            c => {
                out.extend(c.to_lowercase());
                space = false;
            }
        }
    }
    if out.ends_with(' ') {
        out.pop();
    }
    out
}

fn apostrophe(c: char) -> bool {
    matches!(
        c,
        '\'' | '\u{2019}' | '\u{2018}' | '`' | '\u{B4}' | '\u{2BC}'
    )
}

fn latin(folded: u8, c: char) -> char {
    if folded == 0 { c } else { folded as char }
}

fn push_space(out: &mut String, space: &mut bool) {
    if !*space {
        out.push(' ');
        *space = true;
    }
}

/// A folded text without its spaces, and where each word starts in it. Indonesian writes di- and -Mu
/// both ways ("di siksa", "disiksa"; "setia-Mu", "setiamu"), so a query matches across spaces too,
/// but only from the start of a word: "aku" must not find "bapa kudus". A newline (between slides)
/// stays in, so no match runs from one slide into the next.
struct Tight {
    text: String,
    starts: Vec<usize>,
}

impl Tight {
    fn new(folded: &str) -> Tight {
        let mut text = String::with_capacity(folded.len());
        let mut starts = Vec::new();
        let mut start = true;
        for c in folded.chars() {
            match c {
                ' ' => start = true,
                '\n' => {
                    text.push(c);
                    start = true;
                }
                c => {
                    if start {
                        starts.push(text.len());
                        start = false;
                    }
                    text.push(c);
                }
            }
        }
        Tight { text, starts }
    }

    /// Where `q` (folded, spaces out) starts at a word.
    fn find(&self, q: &str) -> Option<usize> {
        if q.is_empty() {
            return None;
        }
        self.text
            .match_indices(q)
            .map(|(at, _)| at)
            .find(|at| self.starts.binary_search(at).is_ok())
    }
}

/// Whether `w` starts a word of folded `text`.
fn has_word(text: &str, w: &str) -> bool {
    text.match_indices(w)
        .any(|(at, _)| at == 0 || matches!(text.as_bytes()[at - 1], b' ' | b'\n'))
}

/// One reading of a presentation's text: the apostrophes of elisions dropped ("sgala"), or read
/// as a dropped "e" ("segala").
struct Form {
    title: String,
    title_tight: Tight,
    /// Every slide's lines folded: a space between lines, a newline between slides. One string per
    /// presentation, so a search scans each presentation once.
    text: String,
    tight: Tight,
    /// Where each of Folded::lines starts in `text` and in `tight.text`.
    starts: Vec<(usize, usize)>,
}

/// One presentation, folded.
struct Folded {
    // Reloading a library can reuse both the ID and revision. Keep the
    // allocation identity without retaining the slide content after removal.
    source: Weak<Presentation>,
    revision: u64,
    name: String,
    library: String,
    slides: u32,
    /// Each line with text, as typed, and whether it starts a slide.
    lines: Vec<(bool, String)>,
    /// Apostrophes dropped; then, when the presentation has an elision, read as "e".
    forms: Vec<Form>,
}

pub(crate) fn liturgy_title(title: &str) -> bool {
    ["litani", "liturgi", "votum", "pengakuan iman", "doa bertanggapan"]
        .into_iter()
        .any(|label| {
            title == label
                || title
                    .strip_prefix(label)
                    .is_some_and(|rest| rest.starts_with(' '))
        })
}

impl Folded {
    fn in_library(&self, library: &str) -> bool {
        if library.is_empty() || self.library == library || matches!((library, self.library.as_str()),
            ("Song", "SING") | ("Liturgi", "Liturgy") | ("Ayat", "Ayat Alkitab" | "Bible passage")) {
            return true;
        }
        if library != "Liturgi" || !matches!(self.library.as_str(), "Ayat" | "Others") {
            return false;
        }
        // ProPresenter collections also kept reusable liturgy under Ayat or Others.
        // Keep the imported library and output behavior on the original document.
        let title = self.forms[0].title.as_str();
        liturgy_title(title)
    }

    fn first_line(&self) -> &str {
        self.lines.first().map_or("", |l| l.1.as_str())
    }

    /// The line a match at `at` of `form` starts in (`tight`: `at` is in the text without spaces).
    fn line(&self, form: &Form, at: usize, tight: bool) -> &str {
        let i = form
            .starts
            .partition_point(|l| (if tight { l.1 } else { l.0 }) <= at);
        i.checked_sub(1).map_or("", |i| self.lines[i].1.as_str())
    }
}

fn form(name: &str, lines: &[(bool, String)], elided_e: bool) -> Form {
    let mut text = String::new();
    let mut starts = Vec::with_capacity(lines.len());
    let mut tight_len = 0;
    for (slide, line) in lines {
        if !text.is_empty() {
            let c = if *slide { '\n' } else { ' ' };
            text.push(c);
            tight_len += usize::from(c == '\n');
        }
        let f = fold_as(line, elided_e);
        starts.push((text.len(), tight_len));
        text.push_str(&f);
        tight_len += f.bytes().filter(|b| *b != b' ').count();
    }
    let title = fold_as(name, elided_e);
    Form {
        title_tight: Tight::new(&title),
        title,
        tight: Tight::new(&text),
        text,
        starts,
    }
}

fn folded(p: &Arc<Presentation>, revision: u64) -> Folded {
    let mut lines: Vec<(bool, String)> = Vec::new();
    let slides = p.slides_in_order();
    let mut elisions = p.name.contains(apostrophe);
    for s in &slides {
        let mut slide = true;
        // text boxes, and the text kept with a picture slide (an imported deck)
        let boxes = s.elements.iter().filter_map(|e| match e {
            Element::Text(t) => Some(t.text.as_str()),
            _ => None,
        });
        let kept = s
            .source_text
            .iter()
            .flat_map(|k| k.paragraphs.iter().map(String::as_str));
        let translations = s.lyric_languages.iter().flat_map(|pair| {
            pair.translations.iter().map(|column| column.text.as_str())
        });
        for t in boxes.chain(kept).chain(translations) {
            for line in t.lines().map(str::trim) {
                if line.starts_with(|c: char| c.is_ascii_alphanumeric()) || !fold(line).is_empty() {
                    elisions = elisions || line.contains(apostrophe);
                    lines.push((slide, line.to_owned()));
                    slide = false;
                }
            }
        }
    }
    let mut forms = vec![form(&p.name, &lines, false)];
    if elisions {
        let with_e = form(&p.name, &lines, true);
        if with_e.text != forms[0].text || with_e.title != forms[0].title {
            forms.push(with_e);
        }
    }
    Folded {
        source: Arc::downgrade(p),
        revision,
        name: p.name.clone(),
        library: p.library.clone(),
        slides: slides.len() as u32,
        lines,
        forms,
    }
}

/// How `f` matches: its rank (LibraryHit.rank), whether the title matched, and the line to show.
/// The better of its forms counts.
fn matching<'f>(
    f: &'f Folded,
    query: &str,
    tight: &str,
    words: &[&str],
) -> Option<(u32, bool, &'f str)> {
    // A match the "e" reading adds covers one of its e's: a query without an "e" needs only the first.
    let forms = if query.contains('e') {
        &f.forms[..]
    } else {
        &f.forms[..1]
    };
    forms
        .iter()
        .filter_map(|form| matching_form(f, form, query, tight, words))
        .min_by_key(|m| m.0)
}

fn matching_form<'f>(
    f: &'f Folded,
    form: &Form,
    query: &str,
    tight: &str,
    words: &[&str],
) -> Option<(u32, bool, &'f str)> {
    let (t, tt) = (&form.title, &form.title_tight);
    let title = if *t == query || tt.text == tight {
        Some(0)
    } else if t.starts_with(query) || tt.text.starts_with(tight) {
        Some(1)
    } else if t.contains(query) || tt.find(tight).is_some() {
        Some(2)
    } else {
        None
    };
    if let Some(r) = title {
        return Some((r, true, f.first_line()));
    }
    // Any match leaves the query's letters in the text without spaces: one scan rules out most
    // presentations, which match nothing.
    if form.tight.text.contains(tight) {
        if let Some(at) = form.text.find(query) {
            return Some((3, false, f.line(form, at, false)));
        }
        if let Some(at) = form.tight.find(tight) {
            return Some((3, false, f.line(form, at, true)));
        }
    }
    // every word, in any order, starting a word of the title or of one slide
    if words.len() < 2
        || !words
            .iter()
            .all(|w| has_word(&form.text, w) || has_word(t, w))
    {
        return None;
    }
    if words.iter().all(|w| has_word(t, w)) {
        return Some((4, true, f.first_line()));
    }
    let mut at = 0;
    for slide in form.text.split('\n') {
        if words.iter().all(|w| has_word(slide, w)) {
            let first = slide
                .match_indices(words[0])
                .map(|(i, _)| i)
                .find(|&i| i == 0 || slide.as_bytes()[i - 1] == b' ');
            return Some((4, false, f.line(form, at + first.unwrap_or(0), false)));
        }
        at += slide.len() + 1;
    }
    None
}

/// Folded presentations by id, kept between searches.
#[derive(Default)]
pub struct Index(Mutex<HashMap<Arc<str>, Arc<Folded>>>);

impl Index {
    /// Searches `lib`; presentations not folded at their current revision are folded first.
    pub fn search(&self, lib: &Library, q: &pb::SearchLibrary) -> pb::LibraryHits {
        let query = fold(&q.query);
        let limit = match q.limit as usize {
            0 => LIMIT,
            n => n.min(MAX_LIMIT),
        };
        let mut docs = Vec::new();
        {
            let mut cache = self.0.lock().expect("search index");
            let mut seen = 0;
            for e in lib.presentations() {
                seen += 1;
                if e.doc.library == "Teks rundown" && q.library != "Teks rundown" { continue; }
                let id: &str = &e.doc.id;
                let f = match cache.get(id) {
                    Some(f) if f.revision == e.revision && f.source.as_ptr() == Arc::as_ptr(&e.doc) => f.clone(),
                    _ => {
                        let f = Arc::new(folded(&e.doc, e.revision));
                        cache.insert(Arc::from(id), f.clone());
                        f
                    }
                };
                if f.in_library(&q.library) {
                    docs.push((id, f));
                }
            }
            if cache.len() > seen {
                let live: std::collections::HashSet<&str> =
                    lib.presentations().map(|e| e.doc.id.as_str()).collect();
                cache.retain(|id, _| live.contains(&**id));
            }
        }
        let tight = query.replace(' ', "");
        let words: Vec<&str> = query.split(' ').filter(|w| !w.is_empty()).collect();
        // Order by ID on ties, as in the library. Sort references and copy
        // strings only for the page the operator will actually receive.
        let mut hits = Vec::new();
        for (i, (_, f)) in docs.iter().enumerate() {
            let (rank, title, line) = if query.is_empty() {
                (1, false, f.first_line())
            } else {
                match matching(f, &query, &tight, &words) {
                    Some(m) => m,
                    None => continue,
                }
            };
            hits.push(((rank, f.forms[0].title.as_str(), i), title, line));
        }
        let total = hits.len() as u32;
        if hits.len() > limit {
            hits.select_nth_unstable_by_key(limit, |h| h.0);
            hits.truncate(limit);
        }
        hits.sort_unstable_by_key(|h| h.0);
        let hits = hits
            .into_iter()
            .map(|((rank, _, i), title, line)| {
                let (id, f) = &docs[i];
                pb::LibraryHit {
                    id: (*id).to_owned(),
                    name: f.name.clone(),
                    library: f.library.clone(),
                    slides: f.slides,
                    line: line.to_owned(),
                    title,
                    rank,
                }
            })
            .collect();
        pb::LibraryHits { hits, total }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use engine::model as m;

    #[test]
    fn folding_ignores_case_accents_apostrophes_and_hyphens() {
        assert_eq!(fold("S'gala"), "sgala");
        assert_eq!(fold("s’gala  puji"), "sgala puji");
        assert_eq!(fold("Besar Setia-Mu"), "besar setia mu");
        assert_eq!(fold("  Café — Noël "), "cafe noel");
        assert_eq!(fold("Ŝtupo Łódź"), "stupo lodz");
        assert_eq!(fold("e\u{301}"), "e"); // a decomposed accent
        assert_eq!(fold("Straße"), "straße"); // ß has no single-letter fold; it stays
        assert_eq!(fold("约翰福音"), "约翰福音");
    }

    fn song(id: &str, name: &str, lines: &[&str]) -> m::Presentation {
        let slides = lines
            .iter()
            .enumerate()
            .map(|(i, t)| m::Slide {
                id: format!("{id}-{i}"),
                enabled: true,
                elements: vec![m::Element::Text(m::TextBox {
                    text: (*t).into(),
                    ..Default::default()
                })],
                ..Default::default()
            })
            .collect();
        m::Presentation {
            id: id.into(),
            name: name.into(),
            library: "Song".into(),
            groups: vec![m::Group {
                id: format!("{id}-g"),
                name: "Verse 1".into(),
                slides,
                ..Default::default()
            }],
            ..Default::default()
        }
    }

    #[test]
    fn translated_lines_find_the_same_song() {
        let mut item = song("light", "Light", &["Shine", "In the dark"]);
        item.groups[0].slides[1].lyric_languages = Some(Box::new(m::LyricLanguages {
            source: "en".into(),
            primary: "en".into(),
            translations: vec![m::LyricTranslation {
                language: "id".into(),
                text: "Dalam gelap".into(),
            }],
            ..Default::default()
        }));
        let lib = Library::from_model(&m::Library {
            presentations: vec![item],
            ..Default::default()
        });
        let hits = Index::default().search(
            &lib,
            &pb::SearchLibrary {
                query: "dalam gelap".into(),
                limit: 10,
                ..Default::default()
            },
        );
        assert_eq!(hits.total, 1);
        assert_eq!(hits.hits[0].id, "light");
    }

    #[test]
    fn a_small_page_preserves_total_rank_and_order_for_identical_titles() {
        let mut songs = (0..72)
            .rev()
            .map(|i| song(&format!("song-{i:02}"), "Kasih", &["Kasih-Mu"]))
            .collect::<Vec<_>>();
        songs.push(song("a", "Kasih setia", &["Kasih-Mu"]));
        songs.push(song("b", "Pengharapan", &["Kasih-Mu"]));
        let lib = Library::from_model(&m::Library {
            presentations: songs,
            ..Default::default()
        });
        let index = Index::default();
        for query in ["", "kasih", "kasih mu"] {
            let run = |limit| {
                index.search(
                    &lib,
                    &pb::SearchLibrary {
                        query: query.into(),
                        limit,
                        ..Default::default()
                    },
                )
            };
            let full = run(100);
            let page = run(12);
            assert_eq!(page.total, 74);
            assert_eq!(page.hits, full.hits[..12]);
            assert_eq!(page.hits[0].id, "song-00");
            assert_eq!(page.hits[11].id, "song-11");
        }
    }

    #[test]
    fn finds_imported_liturgy_without_changing_its_library() {
        let item = |id: &str, title: &str, library: &str| m::Presentation {
            library: library.into(),
            ..song(id, title, &["Teks"])
        };
        let lib = Library::from_model(&m::Library {
            presentations: vec![
                item("creed", "Pengakuan Iman Rasuli", "Others"),
                item("responsive", "Litani Doa Ketaatan", "Ayat"),
                item("verse", "Yohanes 3:16", "Ayat"),
                item("song", "Liturgi Kami", "Song"),
                item("other", "Votumku", "Others"),
                item("new", "Pembuka", "Liturgi"),
                item("old-song", "Bersyukur", "SING"),
                item("text", "Selamat datang", "Teks rundown"),
            ],
            ..Default::default()
        });
        let index = Index::default();
        let search = |library: &str| {
            index.search(
                &lib,
                &pb::SearchLibrary {
                    library: library.into(),
                    ..Default::default()
                },
            )
        };
        let liturgy = search("Liturgi");
        assert_eq!(liturgy.total, 3);
        assert_eq!(
            liturgy
                .hits
                .iter()
                .map(|hit| (hit.id.as_str(), hit.library.as_str()))
                .collect::<Vec<_>>(),
            [("responsive", "Ayat"), ("new", "Liturgi"), ("creed", "Others")]
        );
        assert_eq!(search("Ayat").total, 2);
        assert_eq!(search("Song").total, 2);
        assert_eq!(search("Teks rundown").hits[0].id, "text");
        assert_eq!(search("").total, 7);
    }

    #[test]
    fn elided_spelling_finds_the_line_and_titles_rank_first() {
        let lib = Library::from_model(&m::Library {
            presentations: vec![
                song(
                    "a",
                    "Bapa Engkau Sungguh Baik",
                    &["Bapa Engkau sungguh baik", "S'gala puji bagi-Mu"],
                ),
                song("b", "Sgala Puji", &["Hanya bagi-Mu"]),
                song("c", "Kasih Setia-Mu", &["Besar setia-Mu Tuhan\nTiap pagi"]),
            ],
            ..Default::default()
        });
        let index = Index::default();
        let find = |q: &str| {
            index.search(
                &lib,
                &pb::SearchLibrary {
                    query: q.into(),
                    ..Default::default()
                },
            )
        };
        let r = find("sgala");
        assert_eq!(
            r.hits
                .iter()
                .map(|h| (h.id.as_str(), h.title))
                .collect::<Vec<_>>(),
            [("b", true), ("a", false)]
        );
        assert_eq!(r.hits[1].line, "S'gala puji bagi-Mu");
        // across the line break of one slide, and the line where the match starts
        let r = find("setia mu tuhan tiap");
        assert_eq!(r.hits[0].line, "Besar setia-Mu Tuhan");
        assert_eq!(find("").total, 3);
        assert_eq!(
            index
                .search(
                    &lib,
                    &pb::SearchLibrary {
                        library: "Ayat".into(),
                        ..Default::default()
                    }
                )
                .total,
            0
        );
        assert_eq!(find("tidak ada").total, 0);
    }

    #[test]
    fn ranks_exact_title_prefix_contains_lyric_then_every_word() {
        let lib = Library::from_model(&m::Library {
            presentations: vec![
                song("lyric", "Lagu Pagi", &["Besar kasih-Mu, Tuhan"]),
                song("contains", "Besar Kasih-Nya", &["Satu"]),
                song("prefix", "Kasih Setia-Mu", &["Dua"]),
                song("exact", "Kasih", &["Tiga"]),
                song("words", "Pujian", &["Setia Engkau, Tuhan\nkasih-Mu kekal"]),
                song("di", "Salib", &["Ia di siksa bagiku", "disalib bagiku"]),
                song("aku", "Bapa", &["Bapa kudus"]),
            ],
            ..Default::default()
        });
        let index = Index::default();
        let find = |q: &str| {
            let r = index.search(
                &lib,
                &pb::SearchLibrary {
                    query: q.into(),
                    ..Default::default()
                },
            );
            r.hits
                .into_iter()
                .map(|h| (h.id, h.rank, h.line))
                .collect::<Vec<_>>()
        };
        let ids = |q: &str| find(q).into_iter().map(|h| (h.0, h.1)).collect::<Vec<_>>();
        let ranked = |v: &[(&str, u32)]| {
            v.iter()
                .map(|(a, b)| (a.to_string(), *b))
                .collect::<Vec<_>>()
        };
        assert_eq!(
            ids("kasih"),
            ranked(&[
                ("exact", 0),
                ("prefix", 1),
                ("contains", 2),
                ("lyric", 3),
                ("words", 3)
            ])
        );
        // without the hyphen, and the words in another order
        assert_eq!(ids("kasihmu"), ranked(&[("lyric", 3), ("words", 3)]));
        let w = find("tuhan setia");
        assert_eq!(
            (w[0].0.as_str(), w[0].1, w[0].2.as_str()),
            ("words", 4, "Setia Engkau, Tuhan")
        );
        // di- written apart or joined finds the other spelling, from the start of a word only
        assert_eq!(find("disiksa")[0].2, "Ia di siksa bagiku");
        assert_eq!(find("di salib")[0].2, "disalib bagiku");
        assert!(ids("aku").iter().all(|h| h.0 != "aku"), "aku in bapa kudus");
        assert_eq!(ids("kasih setiamu"), ranked(&[("prefix", 0)]));
    }

    #[test]
    fn the_whole_word_finds_an_elision() {
        assert_eq!(fold_as("S'gala puji bagi-Mu", true), "segala puji bagi mu");
        assert_eq!(
            fold_as("dib\u{2019}rikan k'pada 'Kau", true),
            "diberikan kepada kau"
        );
        assert_eq!(fold("dib'rikan k'pada 'Kau"), "dibrikan kpada kau");
        let lib = Library::from_model(&m::Library {
            presentations: vec![
                song(
                    "e",
                    "S'gala Puji",
                    &["Hanya bagi-Mu", "Kasih-Mu dib'rikan\nk'pada kami"],
                ),
                song("k", "Pujian", &["Ku memuji 'Kau", "Ku b'ri hatiku"]),
            ],
            ..Default::default()
        });
        let index = Index::default();
        let find = |q: &str| {
            let r = index.search(
                &lib,
                &pb::SearchLibrary {
                    query: q.into(),
                    ..Default::default()
                },
            );
            r.hits
                .into_iter()
                .map(|h| (h.id, h.rank, h.line))
                .collect::<Vec<_>>()
        };
        let one = |id: &str, rank: u32, line: &str| vec![(id.to_string(), rank, line.to_string())];
        assert_eq!(find("segala puji"), one("e", 0, "Hanya bagi-Mu"));
        assert_eq!(find("sgala"), one("e", 1, "Hanya bagi-Mu"));
        assert_eq!(find("diberikan"), one("e", 3, "Kasih-Mu dib'rikan"));
        assert_eq!(find("beri hati"), one("k", 3, "Ku b'ri hatiku"));
        assert_eq!(find("kepada kami"), one("e", 3, "k'pada kami"));
        assert_eq!(find("memuji kau"), one("k", 3, "Ku memuji 'Kau"));
        assert_eq!(
            find("memuji ekau"),
            Vec::new(),
            "a leading apostrophe is no dropped e"
        );
    }

    #[test]
    fn a_picture_slides_kept_text_is_found() {
        let deck = m::Presentation {
            id: "d".into(),
            name: "Khotbah".into(),
            library: "PPT".into(),
            groups: vec![m::Group {
                slides: vec![m::Slide {
                    id: "d-1".into(),
                    enabled: true,
                    source_text: Some(m::SourceText {
                        paragraphs: vec!["Rancangan damai sejahtera".into()],
                        clicks: Vec::new(),
                    }),
                    ..Default::default()
                }],
                ..Default::default()
            }],
            ..Default::default()
        };
        let lib = Library::from_model(&m::Library {
            presentations: vec![deck],
            ..Default::default()
        });
        let r = Index::default().search(
            &lib,
            &pb::SearchLibrary {
                query: "damai sejahtera".into(),
                ..Default::default()
            },
        );
        assert_eq!(
            (r.hits[0].id.as_str(), r.hits[0].line.as_str()),
            ("d", "Rancangan damai sejahtera")
        );
    }
}
