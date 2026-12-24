//! Library search for Plan and Ctrl+K: titles and every slide's text, with case, accents, apostrophes
//! and hyphens ignored ("sgala" finds "s'gala", "setia mu" finds "setia-Mu"), and the spaces between
//! words too where a word starts ("disiksa" finds "di siksa", "setiamu" finds "setia-Mu"). An elision
//! is also read with its apostrophe as a dropped "e", so the whole word finds it ("segala" finds
//! "s'gala", "kepada" finds "k'pada"; "'Kau" stays "kau"). Ranked: the
//! title is the query, starts with it, holds it, a slide holds it, every word is somewhere in the title
//! or one slide. Runs on a worker against the latest snapshot; the folded text is kept per
//! presentation revision, so after the first search only edited presentations are folded again. The
//! songs of each word are kept ready ([`Words`]), so a search reads only the songs whose rank or line
//! it needs.

use crate::library::Library;
use crate::pb;
use engine::model::{Element, Presentation};
use memchr::memmem::Finder;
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
    fn find(&self, q: &Finder) -> Option<usize> {
        q.find_iter(self.text.as_bytes())
            .find(|at| self.starts.binary_search(at).is_ok())
    }
}

/// Where `w` starts a word of folded `text`.
fn word_at(text: &str, w: &Finder) -> Option<usize> {
    let text = text.as_bytes();
    w.find_iter(text).find(|at| *at == 0 || matches!(text[at - 1], b' ' | b'\n'))
}

/// A folded query, made ready once for all the texts it is looked for in.
struct Ask<'q> {
    query: &'q str,
    /// Without its spaces.
    tight: &'q str,
    words: Vec<&'q str>,
    find_query: Finder<'q>,
    find_tight: Finder<'q>,
    find_words: Vec<Finder<'q>>,
}

impl<'q> Ask<'q> {
    fn new(query: &'q str, tight: &'q str) -> Ask<'q> {
        let words: Vec<&str> = query.split(' ').filter(|w| !w.is_empty()).collect();
        Ask { query, tight, find_query: Finder::new(query), find_tight: Finder::new(tight),
            find_words: words.iter().map(|w| Finder::new(*w)).collect(), words }
    }
}

/// Which groups of three bytes a text holds, as one bit each. A query whose groups are not all here is
/// not in the text. Two groups can share a bit, so the text itself still decides.
#[derive(Clone, Copy)]
struct Marks([u64; 64]);

fn groups(text: &str) -> impl Iterator<Item = usize> {
    text.as_bytes().windows(3)
        .map(|b| (u32::from_le_bytes([b[0], b[1], b[2], 0]).wrapping_mul(0x9E37_79B1) >> 20) as usize)
}

impl Marks {
    fn of<'t>(texts: impl Iterator<Item = &'t str>) -> Marks {
        let mut bits = [0; 64];
        for g in texts.flat_map(groups) { bits[g >> 6] |= 1 << (g & 63); }
        Marks(bits)
    }

    fn may_hold(&self, wanted: &[usize]) -> bool {
        wanted.iter().all(|g| self.0[g >> 6] >> (g & 63) & 1 == 1)
    }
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
    marks: Marks,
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
    fn current(&self, doc: &Arc<Presentation>, revision: u64) -> bool {
        self.revision == revision && self.source.as_ptr() == Arc::as_ptr(doc)
    }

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
        marks: Marks::of(forms.iter().flat_map(|f| [f.title_tight.text.as_str(), f.tight.text.as_str()])),
        forms,
    }
}

/// Folds `docs` on every processor when there are many: the first search after a start or an import.
fn fold_all(docs: &[(Arc<Presentation>, u64)]) -> Vec<Arc<Folded>> {
    let one = |(p, revision): &(Arc<Presentation>, u64)| Arc::new(folded(p, *revision));
    let threads = std::thread::available_parallelism().map_or(1, |n| n.get().min(8));
    if docs.len() < 256 || threads < 2 { return docs.iter().map(one).collect(); }
    std::thread::scope(|s| {
        let parts: Vec<_> = docs.chunks(docs.len().div_ceil(threads))
            .map(|part| s.spawn(move || part.iter().map(one).collect::<Vec<_>>())).collect();
        parts.into_iter().flat_map(|part| part.join().expect("folding")).collect()
    })
}

/// How `f` matches: its rank (LibraryHit.rank), whether the title matched, and the line to show.
/// The better of its forms counts.
fn matching<'f>(
    f: &'f Folded,
    ask: &Ask,
) -> Option<(u32, bool, &'f str)> {
    // A match the "e" reading adds covers one of its e's: a query without an "e" needs only the first.
    let forms = if ask.query.contains('e') {
        &f.forms[..]
    } else {
        &f.forms[..1]
    };
    forms
        .iter()
        .filter_map(|form| matching_form(f, form, ask))
        .min_by_key(|m| m.0)
}

fn matching_form<'f>(
    f: &'f Folded,
    form: &Form,
    ask: &Ask,
) -> Option<(u32, bool, &'f str)> {
    let (t, tt) = (&form.title, &form.title_tight);
    let (query, tight, words) = (ask.query, ask.tight, &ask.find_words);
    let title = if *t == query || tt.text == tight {
        Some(0)
    } else if t.starts_with(query) || tt.text.starts_with(tight) {
        Some(1)
    } else if ask.find_query.find(t.as_bytes()).is_some() || tt.find(&ask.find_tight).is_some() {
        Some(2)
    } else {
        None
    };
    if let Some(r) = title {
        return Some((r, true, f.first_line()));
    }
    // Any match leaves the query's letters in the text without spaces: one scan rules out most
    // presentations, which match nothing.
    if ask.find_tight.find(form.tight.text.as_bytes()).is_some() {
        if let Some(at) = ask.find_query.find(form.text.as_bytes()) {
            return Some((3, false, f.line(form, at, false)));
        }
        if let Some(at) = form.tight.find(&ask.find_tight) {
            return Some((3, false, f.line(form, at, true)));
        }
    }
    // every word, in any order, starting a word of the title or of one slide
    if words.len() < 2
        || !words
            .iter()
            .all(|w| word_at(&form.text, w).is_some() || word_at(t, w).is_some())
    {
        return None;
    }
    if words.iter().all(|w| word_at(t, w).is_some()) {
        return Some((4, true, f.first_line()));
    }
    let mut at = 0;
    for slide in form.text.split('\n') {
        if words.iter().all(|w| word_at(slide, w).is_some()) {
            let first = word_at(slide, &words[0]);
            return Some((4, false, f.line(form, at + first.unwrap_or(0), false)));
        }
        at += slide.len() + 1;
    }
    None
}

/// A set of songs, one bit each.
#[derive(Clone, Default)]
struct Bits(Vec<u64>);

impl Bits {
    fn new(len: usize) -> Bits { Bits(vec![0; len.div_ceil(64)]) }
    fn set(&mut self, n: usize) { self.0[n >> 6] |= 1 << (n & 63); }
    fn has(&self, n: usize) -> bool { self.0[n >> 6] >> (n & 63) & 1 == 1 }
    fn or(&mut self, other: &Bits) { self.0.iter_mut().zip(&other.0).for_each(|(a, b)| *a |= b); }
    fn and(&mut self, other: &Bits) { self.0.iter_mut().zip(&other.0).for_each(|(a, b)| *a &= b); }
    fn without(&mut self, other: &Bits) { self.0.iter_mut().zip(&other.0).for_each(|(a, b)| *a &= !b); }
    fn count(&self) -> usize { self.0.iter().map(|w| w.count_ones() as usize).sum() }

    fn each(&self) -> impl Iterator<Item = usize> {
        self.0.iter().enumerate().flat_map(|(i, w)| {
            std::iter::successors((*w != 0).then_some(*w), |w| Some(w & (w - 1)).filter(|w| *w != 0))
                .map(move |w| i << 6 | w.trailing_zeros() as usize)
        })
    }
}

/// The songs that hold a word: their numbers, or one bit for each song when that is shorter.
enum Songs {
    Few(Vec<u32>),
    Many(Bits),
}

impl Songs {
    fn mark(&self, found: &mut Bits) {
        match self {
            Songs::Few(songs) => songs.iter().for_each(|n| found.set(*n as usize)),
            Songs::Many(songs) => found.or(songs),
        }
    }
}

/// Every word of the library once, with its songs ready. The method is that of the word index of
/// Mailwoot (https://github.com/blackshrub/mailwoot, GPL-3.0): a search looks through the words, which
/// are few, and not through the songs.
#[derive(Default)]
struct Words {
    /// The words in order, each closed by a newline.
    text: String,
    /// Where each word starts in `text`, and its end after the last one.
    starts: Vec<usize>,
    songs: Vec<Songs>,
}

impl Words {
    fn of<'t>(count: usize, texts: impl Iterator<Item = (usize, &'t str)>) -> Words {
        let mut lists: HashMap<&str, Vec<u32>> = HashMap::new();
        for (n, text) in texts {
            for word in text.split([' ', '\n']).filter(|w| !w.is_empty()) {
                let list = lists.entry(word).or_default();
                if list.last() != Some(&(n as u32)) { list.push(n as u32); }
            }
        }
        let mut lists: Vec<_> = lists.into_iter().collect();
        lists.sort_unstable_by_key(|(word, _)| *word);
        let mut words = Words { starts: vec![0], ..Words::default() };
        for (word, list) in lists {
            words.text.push_str(word);
            words.text.push('\n');
            words.starts.push(words.text.len());
            words.songs.push(if list.len() * 32 < count { Songs::Few(list) } else {
                let mut bits = Bits::new(count);
                list.iter().for_each(|n| bits.set(*n as usize));
                Songs::Many(bits)
            });
        }
        words
    }

    /// Marks the songs with a word that holds `part`, or that begins with it.
    fn holding(&self, part: &str, begins: bool, found: &mut Bits) {
        let (mut word, mut last) = (0, usize::MAX);
        for at in Finder::new(part).find_iter(self.text.as_bytes()) {
            while self.starts[word + 1] <= at { word += 1; }
            if word != last && (!begins || at == self.starts[word]) { self.songs[word].mark(found); }
            last = word;
        }
    }

    /// Marks the songs with a word that `query` starts with and goes on after.
    fn starting(&self, query: &str, found: &mut Bits) {
        for (end, _) in query.char_indices().skip(1) {
            let word = |i: usize| self.text[self.starts[i]..self.starts[i + 1] - 1].cmp(&query[..end]);
            let (mut from, mut to) = (0, self.songs.len());
            while from < to {
                let middle = (from + to) / 2;
                if word(middle).is_lt() { from = middle + 1 } else { to = middle }
            }
            if from < self.songs.len() && word(from).is_eq() { self.songs[from].mark(found); }
        }
    }
}

/// So many songs may be new or changed before the word lists are made again.
const LATE: usize = 256;

/// The folded library, kept between searches.
#[derive(Default)]
pub struct Index(Mutex<Shelf>);

#[derive(Default)]
struct Shelf {
    of: Library,
    /// The songs of the word lists, by title and then ID: a lower number stands higher in the answer.
    docs: Vec<Doc>,
    /// Those that are still in the library as they were.
    current: Bits,
    /// The marks lie side by side, because a query reads many of them.
    marks: Vec<Marks>,
    /// The first word of each title.
    firsts: Words,
    titles: Words,
    texts: Words,
    /// The songs that belong to a library, as asked for before.
    libraries: HashMap<String, Bits>,
    /// New and changed songs, not in the word lists yet. They are read one by one.
    late: Vec<Doc>,
}

type Doc = (Arc<str>, Arc<Folded>);

/// Rank, title and ID, whether the title matched, and the line to show.
type Hit<'s> = ((u32, &'s str, &'s str), bool, &'s str, &'s Folded);

impl Shelf {
    /// Folds what changed since the last search. The library shares its unchanged parts, so the same
    /// library is known at once.
    fn follow(&mut self, lib: &Library) {
        if self.of.same_presentations(lib) { return; }
        let mut cache: HashMap<Arc<str>, (Option<usize>, Arc<Folded>)> = self.docs.iter().enumerate()
            .filter(|(n, _)| self.current.has(*n)).map(|(n, (id, f))| (id.clone(), (Some(n), f.clone())))
            .chain(std::mem::take(&mut self.late).into_iter().map(|(id, f)| (id, (None, f)))).collect();
        let fresh: Vec<_> = lib.presentations()
            .filter(|e| !cache.get(e.doc.id.as_str()).is_some_and(|(_, f)| f.current(&e.doc, e.revision)))
            .map(|e| (e.doc.clone(), e.revision)).collect();
        for ((p, _), f) in fresh.iter().zip(fold_all(&fresh)) { cache.insert(Arc::from(p.id.as_str()), (None, f)); }
        self.current = Bits::new(self.docs.len());
        let mut kept = 0;
        let mut all = Vec::with_capacity(cache.len());
        for (id, (n, f)) in lib.presentations().filter_map(|e| cache.remove_entry(e.doc.id.as_str())) {
            match n {
                Some(n) => { self.current.set(n); kept += 1; }
                None => self.late.push((id.clone(), f.clone())),
            }
            all.push((id, f));
        }
        self.of = lib.clone();
        if self.late.len() > LATE || self.docs.len() - kept > LATE { self.arrange(all); }
    }

    /// Makes the word lists again.
    fn arrange(&mut self, mut docs: Vec<Doc>) {
        docs.sort_unstable_by(|(a, f), (b, g)| (&f.forms[0].title, a).cmp(&(&g.forms[0].title, b)));
        fn forms(docs: &[Doc]) -> impl Iterator<Item = (usize, &Form)> {
            docs.iter().enumerate().flat_map(|(n, (_, f))| f.forms.iter().map(move |form| (n, form)))
        }
        self.firsts = Words::of(docs.len(), forms(&docs).map(|(n, form)| (n, form.title.split(' ').next().unwrap_or(""))));
        self.titles = Words::of(docs.len(), forms(&docs).map(|(n, form)| (n, form.title.as_str())));
        self.texts = Words::of(docs.len(), forms(&docs).map(|(n, form)| (n, form.text.as_str())));
        self.marks = docs.iter().map(|(_, f)| f.marks).collect();
        self.current = Bits::new(docs.len());
        (0..docs.len()).for_each(|n| self.current.set(n));
        self.libraries.clear();
        self.late.clear();
        self.docs = docs;
    }

    /// The songs that must be read to know whether and how they answer, and those that answer for
    /// sure: with the title, and with the text only.
    fn candidates(&self, ask: &Ask, may_hold: impl Fn(&Marks) -> bool) -> [Bits; 3] {
        let (query, words) = (ask.query, &ask.words);
        let none = Bits::new(self.docs.len());
        let (mut read, mut title, mut text) = (none.clone(), none.clone(), none.clone());
        if query.is_empty() {
            text.clone_from(&self.current);
        } else if words.len() == 1 {
            // A text holds a word when one of its words does. A query that runs over several words of the
            // text ("setiamu") starts with a whole one. A title that starts with the query ranks higher.
            let mut over = none;
            self.titles.starting(query, &mut over);
            self.texts.starting(query, &mut over);
            over.each().filter(|n| may_hold(&self.marks[*n])).for_each(|n| read.set(n));
            self.firsts.holding(query, true, &mut read);
            self.titles.holding(query, false, &mut title);
            self.texts.holding(query, false, &mut text);
            text.without(&title);
            title.without(&read);
            text.without(&read);
        } else {
            read.clone_from(&self.current);
            for word in words {
                let mut one = none.clone();
                self.titles.holding(word, false, &mut one);
                self.texts.holding(word, false, &mut one);
                read.and(&one);
            }
            // Or its letters stand there with the spaces elsewhere.
            let whole: Vec<usize> = groups(ask.tight).collect();
            self.marks.iter().enumerate().filter(|(_, m)| m.may_hold(&whole)).for_each(|(n, _)| read.set(n));
        }
        [read, title, text]
    }
}

impl Index {
    /// Searches `lib`; presentations not folded at their current revision are folded first.
    pub fn search(&self, lib: &Library, q: &pb::SearchLibrary) -> pb::LibraryHits {
        let query = fold(&q.query);
        let limit = match q.limit as usize {
            0 => LIMIT,
            n => n.min(MAX_LIMIT),
        };
        let mut shelf = self.0.lock().expect("search index");
        shelf.follow(lib);
        let belongs = |f: &Folded| (f.library != "Teks rundown" || q.library == "Teks rundown") && f.in_library(&q.library);
        if !shelf.libraries.contains_key(&q.library) {
            let mut own = Bits::new(shelf.docs.len());
            shelf.docs.iter().enumerate().filter(|(_, (_, f))| belongs(f)).for_each(|(n, _)| own.set(n));
            if shelf.libraries.len() >= 32 { shelf.libraries.clear(); }
            shelf.libraries.insert(q.library.clone(), own);
        }
        let shelf = &*shelf;
        let tight = query.replace(' ', "");
        let ask = Ask::new(&query, &tight);
        // Every kind of match has the letters of each word, and with one word also of the whole
        let letters: Vec<usize> = ask.words.iter().flat_map(|w| groups(w)).collect();
        let may_hold = |marks: &Marks| marks.may_hold(&letters);
        let [unsure, title, text] = shelf.candidates(&ask, may_hold).map(|mut bits| {
            bits.and(&shelf.current);
            bits.and(&shelf.libraries[&q.library]);
            bits
        });
        let late = shelf.late.iter().filter(|(_, f)| belongs(f) && may_hold(&f.marks));
        let mut hits: Vec<Hit> = unsure.each().map(|n| &shelf.docs[n]).chain(late)
            .filter_map(|doc| hit(doc, &ask)).collect();
        let total = (hits.len() + title.count() + text.count()) as u32;
        // Each kind has one rank and stands in order: only the page is read
        for n in title.each().chain(text.each()).take(limit) { hits.extend(hit(&shelf.docs[n], &ask)); }
        if hits.len() > limit {
            hits.select_nth_unstable_by_key(limit, |h| h.0);
            hits.truncate(limit);
        }
        hits.sort_unstable_by_key(|h| h.0);
        let hits = hits
            .into_iter()
            .map(|((rank, _, id), title, line, f)| pb::LibraryHit {
                id: id.to_owned(),
                name: f.name.clone(),
                library: f.library.clone(),
                slides: f.slides,
                line: line.to_owned(),
                title,
                rank,
            })
            .collect();
        pb::LibraryHits { hits, total }
    }
}

fn hit<'s>((id, f): &'s Doc, ask: &Ask) -> Option<Hit<'s>> {
    let (rank, title, line) =
        if ask.query.is_empty() { (1, false, f.first_line()) } else { matching(f, ask)? };
    Some(((rank, f.forms[0].title.as_str(), id), title, line, f))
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

    /// A large library is searched through its word lists. Reading every song gives the same answers,
    /// also after songs were changed, added and removed.
    #[test]
    fn the_word_lists_answer_like_reading_every_song() {
        let parts = ["s'gala puji", "Setia-Mu besar", "di siksa", "k'pada Tuhan", "Yésus, kasih", "a men",
            "se tiamu", "haleluya", "kau b'ri", "Raja segala raja", "kasihNya kekal", "o"];
        let made = |n: usize, turn: usize| {
            let part = |k: usize| parts[(n * 7 + k * 5 + turn + n / 11 * k) % parts.len()];
            let slides = [format!("{}\n{}", part(1), part(2)), format!("{} {}", part(3), part(4))];
            let slides: Vec<&str> = slides.iter().map(String::as_str).collect();
            let mut p = song(&format!("p{n:03}"), &format!("{} {}", part(0), n % 9), &slides);
            p.library = ["Song", "Liturgi", "Teks rundown"][n % 3].into();
            p
        };
        let library = |songs: Vec<m::Presentation>| Library::from_model(&m::Library { presentations: songs, ..Default::default() });
        let first = library((0..400).map(|n| made(n, 0)).collect());
        let mut edited = first.clone();
        for n in (0..400).step_by(40).chain(400..420) { edited.add(made(n, 1)); }
        let gone = pb::EditPresentation { id: "p007".into(), base_revision: first.presentation("p007").unwrap().revision,
            ops: vec![pb::PresentationOp { op: Some(pb::presentation_op::Op::Delete(pb::Empty {})) }], ..Default::default() };
        edited.apply_presentation(&gone).unwrap();
        let index = Index::default();
        let queries = ["", "a", "o", "ka", "kasih", "segala", "sgala", "setiamu", "setia mu", "disiksa", "di siksa", "kepada",
            "men", "amen", "raja raja", "kasih tuhan", "puji setia", "yesus,", "gala puji", "tiamu", "0", "siksa 3", "zz"];
        for lib in [&first, &edited] {
            let docs: Vec<_> = lib.presentations().map(|e| (e.doc.clone(), e.revision)).collect();
            let late = fold_all(&docs).into_iter().zip(&docs).map(|(f, (p, _))| (Arc::from(p.id.as_str()), f)).collect();
            let plain = Index(Mutex::new(Shelf { of: lib.clone(), late, ..Shelf::default() }));
            for (query, library) in queries.iter().flat_map(|q| ["", "Liturgi", "Teks rundown"].map(|l| (*q, l))) {
                for limit in [3, 5000] {
                    let q = pb::SearchLibrary { query: query.into(), library: library.into(), limit };
                    assert_eq!(index.search(lib, &q), plain.search(lib, &q), "{query:?} in {library:?}");
                }
            }
            let shelf = index.0.lock().unwrap();
            assert!(shelf.docs.len() == 400 && shelf.late.len() < LATE, "the lists were not used");
        }
        assert!(!index.0.lock().unwrap().late.is_empty(), "the changed songs stand apart");
    }
}
