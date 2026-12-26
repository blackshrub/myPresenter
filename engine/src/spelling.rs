//! Indonesian spelling for slide text. Every text input (typed edits, paste, imports, API) passes through
//! [`House::correct`] before it is stored: rules that measured nearly never wrong apply at once and are
//! returned so the operator can undo them; the others come back as suggestions for one keystroke and the
//! pre-service check. The rules and their lists are data (data/spelling/house.json); this file only holds
//! the mechanics. Research, measurements and sources: docs/text/spelling.md.

use std::collections::{HashMap, HashSet};

pub mod net;

/// What a text box holds. Scripture is compared with the Bible instead of corrected word by word.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Kind {
    Lyric,
    Scripture,
    Other,
}

/// One correction: `before` at byte `at` of the text it was found in becomes `after`.
#[derive(Clone, Debug, PartialEq, Eq, serde::Serialize, serde::Deserialize)]
pub struct Change {
    pub rule: String,
    pub at: usize,
    pub before: String,
    pub after: String,
    /// Applied by itself; otherwise a suggestion.
    pub auto: bool,
}

/// What [`House::correct`] returns: the text with the automatic changes, those changes (offsets in the
/// input, for the log and Undo) and the suggestions left (offsets in `text`).
#[derive(Clone, Debug, Default)]
pub struct Outcome {
    pub text: String,
    pub applied: Vec<Change>,
    pub held: Vec<Change>,
}

/// Per-call context from the caller: what the rest of the song looks like, and what the operator undid.
#[derive(Default)]
pub struct Context<'a> {
    /// The library's lines, for words that differ from the same line elsewhere ("serial" for "setiap").
    pub index: Option<&'a LineIndex>,
    /// (rule, before) pairs the operator undid for this box: never applied again.
    pub rejected: &'a [(String, String)],
    /// The language of the whole song ([`House::song`]). None: the text alone decides.
    pub song: Option<Lang>,
}

#[derive(serde::Deserialize, Default)]
struct HouseFile {
    rules: HashMap<String, RuleSetting>,
    #[serde(default)]
    places: Vec<String>,
    #[serde(default)]
    ke_exclude: Vec<String>,
    #[serde(default)]
    di_apart: Vec<String>,
    #[serde(default)]
    nya_words: Vec<String>,
    #[serde(default)]
    phrases: Vec<Replace>,
    #[serde(default)]
    names: Vec<String>,
    #[serde(default)]
    names_held: Vec<String>,
    #[serde(default)]
    replace: Vec<Replace>,
    #[serde(default)]
    words: Vec<String>,
    #[serde(default)]
    protected_caps: Vec<String>,
    #[serde(default)]
    approved: Vec<Approved>,
    #[serde(default)]
    rejected: Vec<Rejected>,
    #[serde(default = "default_ellipsis")]
    ellipsis: String,
    /// The house apostrophe (owner, 2026-12-11: the typographic ’); elisions are read with any of them.
    #[serde(default = "default_apostrophe")]
    apostrophe: String,
    /// Opening and closing double quotes (owner: “ ”); two straight quotes keep them straight.
    #[serde(default = "default_quotes")]
    quotes: String,
    #[serde(default = "default_dash")]
    dash: String,
}

fn default_apostrophe() -> String {
    "'".into()
}
fn default_quotes() -> String {
    "\"\"".into()
}
fn default_ellipsis() -> String {
    "...".into()
}
fn default_dash() -> String {
    "—".into()
}

#[derive(serde::Deserialize, Clone)]
pub struct RuleSetting {
    pub auto: bool,
    #[serde(default)]
    pub note: String,
}

#[derive(serde::Deserialize, Clone)]
struct Replace {
    from: String,
    to: String,
    rule: String,
    /// "lyric" or "other": the entry applies to that kind of text only.
    #[serde(default)]
    only: String,
}

/// An owner-approved correction: `find` (exact, case-sensitive) becomes `replace` wherever it appears.
#[derive(serde::Deserialize, serde::Serialize, Clone, Debug)]
pub struct Approved {
    pub find: String,
    pub replace: String,
    #[serde(default)]
    pub by: String,
    #[serde(default)]
    pub date: String,
    #[serde(default)]
    pub note: String,
}

#[derive(serde::Deserialize, Clone)]
struct Rejected {
    rule: String,
    find: String,
}

/// The church's rules and word lists, loaded once.
pub struct House {
    rules: HashMap<String, RuleSetting>,
    places_di: HashSet<String>,
    places_ke: HashSet<String>,
    names: HashMap<String, String>,
    names_held: HashMap<String, String>,
    replace: HashMap<String, Vec<Replace>>,
    /// Fixed phrases, matched without regard to case: "tri tunggal" -> "Tritunggal".
    phrases: Vec<Replace>,
    /// Bases where -nya is no pronoun ("segalanya", "selamanya", "tiada taranya").
    nya_words: HashSet<String>,
    words: HashSet<String>,
    protected_caps: HashSet<String>,
    pub approved: Vec<Approved>,
    rejected: Vec<Rejected>,
    ellipsis: String,
    dash: String,
    apostrophe: char,
    quotes: (char, char),
    id: spellbook::Dictionary,
    en: Option<spellbook::Dictionary>,
    bible: HashMap<String, u32>,
    /// Words written after a separate "di" in the Bibles or the house list: places, never joined.
    di_apart: HashSet<String>,
    /// Words the library itself uses at least twice, learned by the caller.
    library: HashMap<String, u32>,
    /// How often the library writes "di X" apart and "diX" glued, per X.
    library_di: HashMap<String, (u32, u32)>,
}

/// Rules that may only point at something: `after == before` means "look at this", there is no fix.
/// Passes of the rules over a text until nothing changes: a fix can make another rule apply ("di brikan"
/// becomes "di b'rikan" in one pass and "dib'rikan" in the next). Measured on the library: no box needs
/// more than three.
pub const PASSES: usize = 4;

const FLAGS: [&str; 4] = ["typo.unknown", "typo.en", "elision.unknown", "punct.paren"];
const APOSTROPHES: [char; 6] = ['’', '‘', '`', '´', '′', 'ʼ'];
const CLITICS: [&str; 10] = ["nyalah", "mulah", "kulah", "lah", "kah", "pun", "tah", "nya", "ku", "mu"];
const PUN_JOINED: [&str; 14] = [
    "adapun", "andaipun", "ataupun", "bagaimanapun", "biarpun", "jikapun", "kalaupun", "kendatipun", "maupun", "meskipun",
    "sekalipun", "sementangpun", "sungguhpun", "walaupun",
];
const ID_FUNCTION: [&str; 34] = [
    "yang", "dan", "di", "ke", "dari", "aku", "kau", "engkau", "dia", "kita", "kami", "tak", "tidak", "akan", "dalam",
    "untuk", "bagi", "pada", "ini", "itu", "ku", "dengan", "hanya", "s'mua", "semua", "t'lah", "telah", "'kan", "'ku",
    "tuhan", "allah", "yesus", "hidupku", "kasih",
];
const EN_FUNCTION: [&str; 30] = [
    "the", "of", "and", "you", "is", "my", "all", "me", "to", "your", "our", "for", "he", "his", "will", "i", "we", "are",
    "be", "that", "it", "with", "thou", "thy", "who", "in", "on", "i'll", "i'm", "love",
];

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Lang {
    Indonesian,
    English,
    Foreign,
}

impl House {
    /// `house` is data/spelling/house.json; `id_aff`/`id_dic` the Hunspell id_ID dictionary; `bible_words`
    /// one word per line (data/spelling/bible-words.txt); `en` the English dictionary, if any.
    pub fn new(house: &str, id_aff: &str, id_dic: &str, bible_words: &str, bible_di_apart: &str, en: Option<(&str, &str)>) -> Result<House, String> {
        let f: HouseFile = serde_json::from_str(house).map_err(|e| format!("house.json: {e}"))?;
        let id = spellbook::Dictionary::new(id_aff, id_dic).map_err(|e| format!("id_ID: {e}"))?;
        let en = match en {
            Some((a, d)) => Some(spellbook::Dictionary::new(a, d).map_err(|e| format!("en_US: {e}"))?),
            None => None,
        };
        let bible: HashMap<String, u32> = bible_words
            .lines()
            .filter_map(|l| l.split_once('\t'))
            .map(|(w, n)| (w.to_owned(), n.trim().parse().unwrap_or(1)))
            .collect();
        let lower = |v: &[String]| v.iter().map(|s| s.to_lowercase()).collect::<HashSet<_>>();
        let mut h = House {
            rules: f.rules,
            places_di: HashSet::new(),
            places_ke: HashSet::new(),
            names: f.names.iter().map(|n| (n.to_lowercase(), n.clone())).collect(),
            names_held: f.names_held.iter().map(|n| (n.to_lowercase(), n.clone())).collect(),
            replace: f.replace.iter().fold(HashMap::new(), |mut m: HashMap<String, Vec<Replace>>, r| {
                m.entry(r.from.to_lowercase()).or_default().push(r.clone());
                m
            }),
            nya_words: lower(&f.nya_words),
            phrases: f.phrases,
            words: lower(&f.words),
            protected_caps: f.protected_caps.iter().cloned().collect(),
            approved: f.approved,
            rejected: f.rejected,
            ellipsis: f.ellipsis,
            apostrophe: f.apostrophe.chars().next().unwrap_or('\''),
            quotes: {
                let mut q = f.quotes.chars();
                let open = q.next().unwrap_or('"');
                (open, q.next().unwrap_or(open))
            },
            dash: f.dash,
            id,
            en,
            bible,
            di_apart: bible_di_apart.lines().map(|l| l.trim().to_owned()).chain(f.di_apart.iter().map(|w| w.to_lowercase())).collect(),
            library: HashMap::new(),
            library_di: HashMap::new(),
        };
        // A place word whose glued form is itself a word ("dibalik", "keluar", "kemari") is never split.
        let places = lower(&f.places);
        let ke_exclude = lower(&f.ke_exclude);
        h.places_di = places.iter().filter(|p| !h.attested(&format!("di{p}"))).cloned().collect();
        h.places_ke = places.iter().filter(|p| !ke_exclude.contains(*p) && !h.attested(&format!("ke{p}"))).cloned().collect();
        Ok(h)
    }

    /// Loads the files from a data directory laid out like the repo's data/ (spelling/ and spelling/hunspell/).
    pub fn load(data: &std::path::Path) -> Result<House, String> {
        let read = |p: &str| std::fs::read_to_string(data.join(p)).map_err(|e| format!("{p}: {e}"));
        let en = (read("spelling/hunspell/en_US.aff"), read("spelling/hunspell/en_US.dic"));
        let en = match (&en.0, &en.1) {
            (Ok(a), Ok(d)) => Some((a.as_str(), d.as_str())),
            _ => None,
        };
        House::new(
            &read("spelling/house.json")?,
            &read("spelling/hunspell/id_ID.aff")?,
            &read("spelling/hunspell/id_ID.dic")?,
            &read("spelling/bible-words.txt")?,
            &read("spelling/bible-di-apart.txt")?,
            en,
        )
    }

    /// Counts the words of existing text as known when they appear at least twice (names, lyric words the
    /// dictionaries lack). Call it with the library before checking new input.
    pub fn learn<'t>(&mut self, texts: impl IntoIterator<Item = &'t str>) {
        for t in texts {
            let toks: Vec<String> = words(t).map(|(_, w)| norm_apostrophe(&w.to_lowercase())).collect();
            for (k, w) in toks.iter().enumerate() {
                *self.library.entry(w.clone()).or_default() += 1;
                if w == "di" {
                    if let Some(next) = toks.get(k + 1) {
                        self.library_di.entry(next.clone()).or_default().0 += 1;
                    }
                } else if let Some(rest) = w.strip_prefix("di").filter(|r| r.chars().count() >= 3) {
                    self.library_di.entry(rest.to_owned()).or_default().1 += 1;
                }
            }
        }
    }

    pub fn auto(&self, rule: &str) -> bool {
        rule.split('+').all(|r| self.rules.get(r).is_some_and(|s| s.auto))
    }

    fn on(&self, rule: &str) -> bool {
        rule.split('+').all(|r| self.rules.contains_key(r))
    }

    /// The text with every automatic change applied (repeated until nothing changes), and what is left to
    /// suggest.
    pub fn correct(&self, text: &str, kind: Kind, cx: &Context) -> Outcome {
        let mut out = Outcome { text: text.to_owned(), ..Default::default() };
        for _ in 0..PASSES {
            let auto: Vec<Change> = self.findings(&out.text, kind, cx).into_iter().filter(|c| c.auto).collect();
            if auto.is_empty() {
                break;
            }
            // Offsets of a later pass refer to the text of that pass; the log keeps them as found.
            out.text = apply(&out.text, &auto);
            out.applied.extend(auto);
        }
        out.held = self.findings(&out.text, kind, cx).into_iter().filter(|c| !c.auto).collect();
        out
    }

    /// Every finding in `text`, automatic and suggested, non-overlapping within each group.
    pub fn findings(&self, text: &str, kind: Kind, cx: &Context) -> Vec<Change> {
        let mut out: Vec<(u8, Change)> = Vec::new();
        let apostrophe = self.apostrophe;
        let mut push = |prio: u8, rule: &str, at: usize, before: &str, after: String| {
            // rules work with ' inside; every fix is written with the house apostrophe
            let after = if apostrophe != '\'' && !FLAGS.contains(&rule) { after.replace('\'', &apostrophe.to_string()) } else { after };
            if (before != after || FLAGS.contains(&rule)) && self.on(rule) {
                let c = Change { rule: rule.to_owned(), at, before: before.to_owned(), after, auto: self.auto(rule) };
                out.push((prio, c));
            }
        };

        for a in &self.approved {
            for (at, _) in text.match_indices(&a.find) {
                push(0, "approved", at, &a.find, a.replace.clone());
            }
        }
        let song = self.box_lang(text, cx.song);
        if kind != Kind::Scripture && song == Lang::Indonesian {
            let lower = text.to_lowercase();
            for ph in &self.phrases {
                if ph.rule == "lyric_spelling" && kind != Kind::Lyric {
                    continue;
                }
                let rule = format!("phrase.{}", ph.rule);
                let from = ph.from.to_lowercase();
                // byte offsets agree between text and its lowercase form for these ASCII phrases
                if from.is_ascii() && lower.len() == text.len() {
                    for (at, _) in lower.match_indices(&from) {
                        let end = at + from.len();
                        let bounded = !text[..at].ends_with(char::is_alphabetic) && !text[end..].starts_with(char::is_alphabetic);
                        if bounded {
                            let found = &text[at..end];
                            let to = if ph.to.starts_with(char::is_uppercase) { ph.to.clone() } else { keep_case(found, &ph.to) };
                            push(0, &rule, at, found, to);
                        }
                    }
                }
            }
        }
        self.box_rules(text, &mut push);
        let mut base = 0;
        for line in text.split('\n') {
            self.line_rules(line, base, kind, cx, song, &mut push);
            base += line.len() + 1;
        }

        let rejected = |c: &Change| {
            cx.rejected.iter().any(|(r, b)| *r == c.rule && *b == c.before)
                || self.rejected.iter().any(|r| c.rule.contains(&r.rule) && (c.before == r.find || text[c.at..].starts_with(&r.find)))
        };
        out.retain(|(_, c)| !rejected(c));
        out.sort_by_key(|(p, c)| (c.at, *p));
        let mut kept: Vec<Change> = Vec::new();
        let (mut end_auto, mut end_held) = (0usize, 0usize);
        for (_, c) in out {
            let end = if c.auto { &mut end_auto } else { &mut end_held };
            if c.at >= *end {
                *end = c.at + c.before.len().max(1);
                kept.push(c);
            }
        }
        kept
    }

    /// Blank lines at the start or end of a box, and doubled blank lines.
    fn box_rules(&self, text: &str, push: &mut impl FnMut(u8, &str, usize, &str, String)) {
        let lead = text.len() - text.trim_start_matches(['\n', '\r', ' ', '\t']).len();
        if text[..lead].contains('\n') {
            let cut = text[..lead].rfind('\n').unwrap() + 1;
            push(1, "lines.blank", 0, &text[..cut], String::new());
        }
        let body = text.trim_end_matches([' ', '\t', '\r']);
        let trail = body.len() - body.trim_end_matches('\n').len();
        if trail > 0 && !body.trim().is_empty() {
            push(1, "lines.blank", body.len() - trail, &body[body.len() - trail..], String::new());
        }
        // Parentheses may span lines: count over the box.
        let (open, close) = (text.matches('(').count(), text.matches(')').count());
        if open != close {
            let mark = if open > close { "(" } else { ")" };
            let at = if open > close { text.rfind('(') } else { text.find(')') }.unwrap_or(0);
            push(9, "punct.paren", at, mark, mark.to_owned());
        }
        let mut i = 0;
        while let Some(p) = text[i..].find("\n\n\n") {
            let at = i + p;
            let run = text[at..].len() - text[at..].trim_start_matches('\n').len();
            push(1, "lines.blank", at, &text[at..at + run], "\n\n".into());
            i = at + run;
        }
    }

    fn line_rules(&self, line: &str, base: usize, kind: Kind, cx: &Context, song: Lang, push: &mut impl FnMut(u8, &str, usize, &str, String)) {
        let lang = match self.lang(line) {
            _ if !line.contains(char::is_alphabetic) => Lang::English, // no words: nobody's language
            Lang::Indonesian if song != Lang::Indonesian => Lang::Foreign,
            Lang::English if song == Lang::Foreign => Lang::Foreign,
            lang => lang,
        };
        // Whitespace and hidden characters: every kind. Another language keeps its own: French has a hard space
        // before "!", Persian and Hindi join letters with an invisible mark, Thai and Khmer part words with one.
        for (i, c) in line.char_indices() {
            match c {
                _ if lang == Lang::Foreign && c != '\t' && c != '\u{FEFF}' => {}
                '\u{00A0}' | '\u{202F}' | '\u{2000}'..='\u{200A}' | '\u{205F}' | '\u{3000}' => push(2, "char.hidden", base + i, &line[i..i + c.len_utf8()], " ".into()),
                '\u{200B}' | '\u{200C}' | '\u{200D}' | '\u{FEFF}' | '\u{2060}' => push(2, "char.hidden", base + i, &line[i..i + c.len_utf8()], String::new()),
                '\t' if line[..i].trim().is_empty() || line[i..].trim().is_empty() => {}
                '\t' => push(2, "char.hidden", base + i, "\t", " ".into()),
                _ => {}
            }
        }
        let trimmed = line.trim_matches([' ', '\t', '\r', '\u{00A0}']);
        if !trimmed.is_empty() {
            let lead = line.len() - line.trim_start_matches([' ', '\t', '\u{00A0}']).len();
            if lead > 0 {
                push(1, "space.edge", base, &line[..lead], String::new());
            }
            let end = line.trim_end_matches([' ', '\t', '\r', '\u{00A0}']).len();
            if end < line.len() && !line[end..].chars().all(|c| c == '\r') {
                let keep_cr = if line.ends_with('\r') { "\r" } else { "" };
                push(1, "space.edge", base + end, &line[end..], keep_cr.into());
            }
        }
        let body_start = line.len() - line.trim_start().len();
        let body = &line[..line.trim_end().len()];
        let b = body.as_bytes();
        let mut i = body_start;
        while i < b.len() {
            if b[i] == b' ' && b.get(i + 1) == Some(&b' ') {
                let run = body[i..].len() - body[i..].trim_start_matches(' ').len();
                push(2, "space.double", base + i, &body[i..i + run], " ".into());
                i += run;
                continue;
            }
            i += 1;
        }
        self.reference_case(body, base, push);
        if kind == Kind::Scripture {
            return; // compared literally with the Bible text instead (scripture_check)
        }
        if lang == Lang::Foreign {
            return; // the house rules know Indonesian and English only
        }
        self.punctuation(body, base, push);
        let toks: Vec<(usize, &str)> = words(line).collect();
        // One apostrophe everywhere. On Indonesian lines the word rules carry it, so it travels with their fix
        // ("dit'rimaNya" -> "dit’rima-Nya" in one pass).
        if lang == Lang::English {
            for &(at, w) in &toks {
                if self.other_apostrophe(w) {
                    push(3, "punct.apostrophe", base + at, w, norm_apostrophe(w));
                }
            }
        }
        // A capital at the start of every lyric line (owner, 2026-12-11), also after an elision mark.
        if kind == Kind::Lyric {
            for pair in toks.windows(2) {
                let [(start, stem), (at, suffix)] = pair else { continue; };
                if matches!(*suffix, "Mu" | "Nya" | "Mulah" | "Nyalah")
                    && stem.ends_with(char::is_alphabetic)
                    && !line[..*start].ends_with('-')
                    && line[*start + stem.len()..*at].chars().all(char::is_whitespace)
                    && *start + stem.len() < *at
                {
                    push(2, "god.separated", base + start, &line[*start..*at + suffix.len()], format!("{stem}-{suffix}"));
                }
            }
            if let Some(&(at, w)) = toks.first() {
                if at == body_start {
                    if let Some(up) = capital_first_letter(w) {
                        push(9, "line.caps", base + at, w, up);
                    }
                }
            }
        }
        if lang != Lang::Indonesian {
            if let Some(en) = &self.en {
                for &(at, w) in &toks {
                    let n = norm_apostrophe(w);
                    if !en.check(&n) && !en.check(&n.to_lowercase()) && !self.names.contains_key(&n.to_lowercase()) && !self.known(&n) {
                        push(8, "typo.en", base + at, w, w.to_owned());
                    }
                }
            }
            return;
        }
        let mixed_case = line.chars().any(|c| c.is_lowercase());
        if kind == Kind::Lyric {
            self.lyric_commas(line, base, &toks, push);
        }
        let mut consumed = HashSet::new();
        self.pair_rules(line, base, &toks, &mut consumed, push);
        for (k, &(at, w)) in toks.iter().enumerate() {
            if consumed.contains(&k) {
                continue;
            }
            self.word_rules(w, base + at, at == body_start, kind, mixed_case, push);
        }
        // In other text a word in capitals is an abbreviation ("ISO") or emphasis.
        if mixed_case && kind == Kind::Lyric {
            for &(at, w) in &toks {
                let letters: String = w.chars().filter(|c| c.is_alphabetic()).collect();
                if letters.chars().count() >= 3
                    && letters.chars().all(|c| c.is_uppercase())
                    && !self.protected_caps.contains(&letters)
                    && !line[at + w.len()..].trim_start().starts_with(':')
                {
                    push(9, "caps.word", base + at, w, capitalise_like(&w.to_lowercase(), false));
                }
            }
        }
        if let Some(ix) = cx.index {
            for (at, before, after) in ix.odd_words(line) {
                // A frequent spelling in old slides can itself be a typo.
                // Never suggest a form that the house dictionary replaces.
                if self.replacement(&after, kind).is_none() {
                    push(9, "realword.library", base + at, &before, after);
                }
            }
        }
    }

    fn lyric_commas(&self, line: &str, base: usize, tokens: &[(usize, &str)], push: &mut impl FnMut(u8, &str, usize, &str, String)) {
        let gap = |index: usize| {
            let (start, word) = tokens[index];
            &line[start + word.len()..tokens[index + 1].0]
        };
        let apart = |index| !gap(index).is_empty() && gap(index).chars().all(char::is_whitespace);
        let mut comma_after = |index: usize, rule| {
            let (start, word) = tokens[index];
            let span = &line[start..tokens[index + 1].0];
            push(4, rule, base + start, span, format!("{word},{}", gap(index)));
        };

        if let [(.., first), (.., second), (.., join), (.., third)] = tokens {
            if matches!(*join, "dan" | "atau") && gap(0).trim() == "," && apart(1) && apart(2) {
                let first = first.to_lowercase();
                let (root, particle) = split_clitic(&first);
                // A leading comma can also mark a name, a form of address, or a command.
                let address = matches!(first.as_str(), "bu" | "pak" | "bapak" | "ibu" | "nak" | "saudara"
                    | "ayo" | "mari" | "hei" | "hai" | "wah");
                let verb = men_forms(root).iter().any(|form| self.bible.contains_key(form));
                if !address && !verb && !matches!(particle, "lah" | "kah")
                    && !self.names.contains_key(&first) && !self.names_held.contains_key(&first)
                    && [first.as_str(), *second, *third].iter().all(|term| self.known_strict(term))
                {
                    comma_after(1, "punct.lyric_list");
                }
            }
            return;
        }

        if tokens.len() < 6 || tokens.len() % 3 != 0 { return; }
        let degree = tokens[1].1.to_lowercase();
        if !matches!(degree.as_str(), "amat" | "lebih" | "paling" | "sangat") { return; }
        let phrases = tokens.chunks_exact(3).enumerate();
        if phrases.clone().all(|(i, part)| {
            part[0].1.eq_ignore_ascii_case("yang")
                && part[1].1.eq_ignore_ascii_case(&degree) && apart(i * 3) && apart(i * 3 + 1)
                && (i == 0 || apart(i * 3 - 1) || gap(i * 3 - 1).trim() == ",")
        }) {
            for (i, _) in phrases.skip(1) {
                if apart(i * 3 - 1) { comma_after(i * 3 - 1, "punct.lyric_parallel"); }
            }
        }
    }

    /// A line that is only a Bible reference: the book with a capital, the translation in capitals.
    fn reference_case(&self, body: &str, base: usize, push: &mut impl FnMut(u8, &str, usize, &str, String)) {
        let t = body.trim();
        if t.len() > 40 || !t.contains(':') || !t.starts_with(|c: char| c.is_alphanumeric()) {
            return;
        }
        let trans = t.rsplit(' ').next().unwrap_or("");
        let has_trans = matches!(trans.to_lowercase().as_str(), "tb" | "tb2" | "tjb" | "bimk" | "ayt");
        let reference = if has_trans { t[..t.len() - trans.len()].trim() } else { t };
        if crate::bible::parse_reference(reference).map_or(true, |p| p.is_empty()) {
            return;
        }
        let start = body.len() - body.trim_start().len();
        for (at, w) in words(reference) {
            if w.chars().count() >= 2 && w.starts_with(char::is_lowercase) && crate::bible::find_book(w).is_ok() {
                push(4, "ref.case", base + start + at, w, capitalise_like(w, true));
            }
        }
        if has_trans && trans.chars().any(char::is_lowercase) {
            push(4, "ref.case", base + start + t.len() - trans.len(), trans, trans.to_uppercase());
        }
    }

    fn punctuation(&self, body: &str, base: usize, push: &mut impl FnMut(u8, &str, usize, &str, String)) {
        let ch: Vec<(usize, char)> = body.char_indices().collect();
        let at = |k: usize| ch.get(k).map(|x| x.1);
        for (k, &(i, c)) in ch.iter().enumerate() {
            let prev = if k > 0 { at(k - 1) } else { None };
            let next = at(k + 1);
            match c {
                ',' | '.' | '!' | '?' | ';' | ':' if prev == Some(' ') && k >= 2 && at(k - 2).is_some_and(|p| p.is_alphanumeric() || p == '"' || p == ')') => {
                    // "o ." but not a spaced ellipsis ("Glo ... ria")
                    if !(c == '.' && next == Some('.')) {
                        push(4, "space.before_punct", base + ch[k - 1].0, " ", String::new());
                    }
                }
                _ => {}
            }
            match c {
                ',' | ';' if prev.is_some_and(char::is_alphabetic) && next.is_some_and(char::is_alphabetic) => {
                    push(4, "space.after_comma", base + i, &c.to_string(), format!("{c} "));
                }
                '(' if next == Some(' ') => push(4, "space.paren", base + i + 1, " ", String::new()),
                ')' if prev == Some(' ') && k >= 2 => push(4, "space.paren", base + ch[k - 1].0, " ", String::new()),
                '…' if self.ellipsis != "…" => push(4, "punct.ellipsis", base + i, "…", self.ellipsis.clone()),
                '"' | '“' | '”' | '„' => {
                    // opening at a line start or after a space or bracket, closing otherwise
                    let opening = prev.is_none_or(|p| p.is_whitespace() || "([{—–-".contains(p));
                    let want = if opening { self.quotes.0 } else { self.quotes.1 };
                    if c != want {
                        push(4, "punct.quotes", base + i, &c.to_string(), want.to_string());
                    }
                }
                '–' | '—' if prev == Some(' ') && next == Some(' ') && self.dash != " – " => {
                    push(4, "punct.dash", base + ch[k - 1].0, &body[ch[k - 1].0..ch[k + 1].0 + 1], self.dash.clone());
                }
                '-' if prev == Some(' ') && next == Some(' ') && k >= 2 && at(k - 2).is_some_and(char::is_alphanumeric) && at(k + 2).is_some_and(char::is_alphanumeric) => {
                    push(4, "punct.dash", base + ch[k - 1].0, " - ", self.dash.clone());
                }
                _ => {}
            }
            // Doubled marks: ",," "!!" "??" and exactly two dots.
            if matches!(c, ',' | '!' | '?') && next == Some(c) && prev != Some(c) {
                let run = ch[k..].iter().take_while(|x| x.1 == c).count();
                push(5, "punct.double", base + i, &body[i..i + run], c.to_string());
            }
            if c == '.' && next == Some('.') && prev != Some('.') {
                let run = ch[k..].iter().take_while(|x| x.1 == '.').count();
                if run == 2 {
                    // mostly a sung pause ("Halleluya..", "Oh.."): the house ellipsis, as a suggestion
                    push(5, "punct.double", base + i, "..", self.ellipsis.clone());
                } else if run > 4 || run == 3 && self.ellipsis != "..." {
                    // three dots in the house form; four keep the sentence's full stop (EYD: "....")
                    push(5, "punct.ellipsis", base + i, &body[i..i + run], self.ellipsis.clone());
                } else if run == 4 && self.ellipsis != "..." {
                    push(5, "punct.ellipsis", base + i, "....", format!("{}.", self.ellipsis));
                }
            }
        }
        // List numbering without a space: "5.Memberikan"
        let digits = body.trim_start().chars().take_while(char::is_ascii_digit).count();
        let start = body.len() - body.trim_start().len();
        if digits > 0 && body[start + digits..].starts_with('.') && body[start + digits + 1..].starts_with(char::is_alphabetic) {
            push(4, "space.list_number", base + start + digits, ".", ". ".into());
        }
        // A number glued to its unit, and "hari2" for "hari-hari".
        let bb = body.as_bytes();
        let mut i = 0;
        while i < bb.len() {
            if bb[i].is_ascii_digit() && (i == 0 || !bb[i - 1].is_ascii_alphanumeric()) {
                let d = bb[i..].iter().take_while(|b| b.is_ascii_digit() || **b == b'.').count();
                let rest = &body[i + d..];
                let unit: String = rest.chars().take_while(|c| c.is_ascii_alphabetic()).collect();
                let full = match unit.to_lowercase().as_str() {
                    "rb" | "ribu" => Some("ribu"),
                    "jt" | "juta" => Some("juta"),
                    "rp" => None,
                    _ => None,
                };
                if let Some(f) = full {
                    push(4, "number.unit", base + i + d, &unit, format!(" {f}"));
                }
                i += d.max(1);
                continue;
            }
            i += 1;
        }
        for (at, w) in words(body) {
            let end = at + w.len();
            if bb.get(end) == Some(&b'2') && !bb.get(end + 1).is_some_and(|b| b.is_ascii_alphanumeric()) && w.chars().count() >= 2 && !w.contains('-') {
                push(4, "redup.digit", base + at, &body[at..end + 1], format!("{w}-{}", w.to_lowercase()));
            }
        }

    }

    /// Rules over two words: "di puji" -> "dipuji", "Dia lah" -> "Dialah", "walau pun" -> "walaupun",
    /// repeated words.
    fn pair_rules(&self, line: &str, base: usize, toks: &[(usize, &str)], consumed: &mut HashSet<usize>, push: &mut impl FnMut(u8, &str, usize, &str, String)) {
        for k in 0..toks.len().saturating_sub(1) {
            let (a_at, a) = toks[k];
            let (b_at, b) = toks[k + 1];
            let gap = &line[a_at + a.len()..b_at];
            // Match the whole verb before a shorter join can consume its root.
            // The ending can also be detached from an already prefixed word.
            if a.get(..2).is_some_and(|s| s.eq_ignore_ascii_case("di"))
                && !gap.is_empty() && gap.chars().all(char::is_whitespace)
            {
                let detached = a.len() == 2;
                let root = if detached { b } else { &a[2..] };
                let last = k + 1 + usize::from(detached);
                if let Some(&(at, ending)) = toks.get(last) {
                    let from = if detached { b_at + b.len() } else { a_at + a.len() };
                    let sep = &line[from..at];
                    if !sep.is_empty() && sep.chars().all(char::is_whitespace)
                        && let Some(joined) = self.detached_passive(root, ending, detached)
                    {
                        let span = &line[a_at..at + ending.len()];
                        push(5, "di.join.suffix", base + a_at, span, keep_case(span, &joined));
                        consumed.extend(k..=last);
                        continue;
                    }
                }
            }
            if gap != " " {
                continue;
            }
            let span = &line[a_at..b_at + b.len()];
            let bl = norm_apostrophe(&b.to_lowercase());
            if a.eq_ignore_ascii_case("di") {
                if let Some(rule) = self.di_join(b) {
                    let joined = if rule == "di.join.suffix" && b.starts_with(char::is_uppercase) {
                        let (verb, clitic) = split_clitic(b);
                        keep_case(span, &format!("di{}{clitic}", verb.to_lowercase()))
                    } else {
                        format!("{a}{b}")
                    };
                    push(6, rule, base + a_at, span, joined);
                    consumed.insert(k);
                    consumed.insert(k + 1);
                }
            }
            // ku-/kau- before a bare transitive verb are written joined (EYD: kujual, kaubaca); "Kau setia",
            // "ku tak", "ku menanti" keep the free pronoun. 'ku with an apostrophe is "aku": free.
            if matches!(a.to_lowercase().as_str(), "ku" | "kau") {
                if let Some(rule) = self.proclitic_join(&bl) {
                    push(6, rule, base + a_at, span, format!("{a}{b}"));
                    consumed.insert(k);
                    consumed.insert(k + 1);
                }
            }
            if matches!(bl.as_str(), "lah" | "kah") && !a.ends_with('\'') {
                push(6, "particle.join", base + a_at, span, format!("{a}{b}"));
            }
            if bl == "pun" && PUN_JOINED.contains(&format!("{}pun", a.to_lowercase()).as_str()) {
                push(6, "particle.join", base + a_at, span, format!("{a}{b}"));
            }
            if a.to_lowercase() == bl && a.chars().count() >= 3 && !self.names.contains_key(&bl) {
                push(9, "redup.space", base + a_at, span, format!("{a}-{b}"));
            }
        }
    }

    /// A free "kan" can mean "akan". Require evidence for the passive verb,
    /// and keep "di rumah kan ..." and "di salib kan ..." as separate words.
    fn detached_passive(&self, root: &str, ending: &str, separate_di: bool) -> Option<String> {
        let (suffix, clitic) = split_clitic(ending);
        if !(suffix.eq_ignore_ascii_case("kan") || suffix.eq_ignore_ascii_case("i")) {
            return None;
        }
        let root = root.to_lowercase();
        if root.chars().count() < 3 || self.names.contains_key(&root)
            || separate_di && (self.places_di.contains(&root) || self.di_apart.contains(&root))
        {
            return None;
        }
        let stem = format!("{root}{}", suffix.to_lowercase());
        if !self.strong_passive(&stem) {
            return None;
        }
        Some(format!("di{stem}{clitic}"))
    }

    /// A passive ending is strong evidence only with a known root and an
    /// attested word. Dictionary affix rules alone also admit place names.
    fn strong_passive(&self, word: &str) -> bool {
        let Some(root) = word.strip_suffix("kan").or_else(|| word.strip_suffix('i')) else { return false };
        if root.chars().count() < 3 || !self.known_strict(root) || self.di_apart.contains(word)
            || self.places_di.contains(word) || self.names.contains_key(word)
        {
            return false;
        }
        let passive = format!("di{word}");
        self.attested(&passive) || (self.id.check(&passive) && men_forms(word).iter().any(|m| self.attested(m)))
    }

    /// The join for "di" + `b` (as typed): a passive verb written apart. A -kan/-i verb joins when the
    /// glued form is a word; a bare root joins when it is a verb (its plain meN- form is in the Bibles or
    /// the library: menyiksa) and the glued form is attested too (disiksa), and never when the word is
    /// a place, time or position word, a name, capitalised, or carries a possessive ("di tangan-Mu").
    /// Measured on every "di X" in the library: 16 of 17 joins found, none of 1,091 prepositions joined.
    fn di_join(&self, b: &str) -> Option<&'static str> {
        let w = norm_apostrophe(&b.to_lowercase());
        let (stem, clitic) = split_clitic(&w);
        if matches!(clitic.trim_start_matches('-'), "ku" | "mu" | "kulah" | "mulah") {
            return None; // a possessive makes it a noun
        }
        let stem_full = if stem.contains('\'') { self.elision_full(stem).unwrap_or_else(|| stem.replace('\'', "")) } else { stem.to_owned() };
        if [stem, stem_full.as_str()].iter().any(|s| self.places_di.contains(*s) || self.di_apart.contains(*s) || self.names.contains_key(*s)) || stem.chars().count() < 3 {
            return None;
        }
        // Repeated errors in an imported chorus must not teach the net to
        // keep a well-attested passive verb apart.
        if self.strong_passive(&stem_full) {
            return Some("di.join.suffix");
        }
        if b.starts_with(char::is_uppercase) && b.chars().any(char::is_lowercase) {
            return None;
        }
        // The library writes it apart on purpose ("di salib", 23 times, "on the cross").
        let (apart, glued) = self.library_di.get(stem).copied().unwrap_or_default();
        if apart >= 3 && glued < apart {
            return None;
        }
        let suffixed = ["kan", "kannya", "i"].iter().any(|s| stem_full.ends_with(s) && self.known_strict(&stem_full[..stem_full.len() - s.len()]));
        let glued_word = format!("di{stem_full}");
        let used = |w: &str| self.bible.contains_key(w) || self.library.get(w).is_some_and(|n| *n >= 2);
        if suffixed && (stem_full.ends_with("kan") || !self.words_noun_i(&stem_full)) && (self.attested(&glued_word) || self.id.check(&glued_word)) {
            Some("di.join.suffix")
        } else if men_forms(&stem_full).iter().any(|m| used(m)) && (used(&glued_word) || glued > 0) {
            Some("di.join.root")
        } else if self.attested(&glued_word) || glued > 0 && self.di_split_noun(&glued_word).is_none() {
            Some("di.join.weak")
        } else {
            None
        }
    }

    /// Joining ku-/kau- with `w`: a -kan/-i verb whose root takes meN- ("berikan", "sediakan") is the
    /// strong case; a bare root that takes meN- ("sembah", "angkat") may also be intransitive or an
    /// auxiliary ("datang", "tahu"), so it is only suggested.
    fn proclitic_join(&self, w: &str) -> Option<&'static str> {
        let w = w.trim_start_matches('\'');
        if w.contains('\'') || w.chars().count() < 3 || self.names.contains_key(w) || matches!(w, "tak" | "kan" | "akan" | "mau" | "telah" | "dapat" | "ingin" | "rindu" | "yakin" | "tahu" | "hidup" | "datang" | "ada" | "pun" | "lah" | "yang" | "dan" | "di" | "ke") {
            return None;
        }
        let men = |r: &str| men_forms(r).iter().any(|m| [m.clone(), format!("{m}kan"), format!("{m}i")].iter().any(|f| self.bible.get(f).is_some_and(|n| *n >= 3)));
        for suf in ["kan", "i"] {
            if let Some(root) = w.strip_suffix(suf) {
                if root.chars().count() >= 3 && self.known_strict(root) && men(root) {
                    return Some("proclitic.join.suffix");
                }
            }
        }
        // A bare root needs its plain meN- form (menebus, memberi): adjectives only have causatives (merelakan).
        let plain_men = men_forms(w).iter().any(|m| self.bible.get(m).is_some_and(|n| *n >= 3));
        (self.known_strict(w) && plain_men && !self.known_strict(&format!("ber{w}"))).then_some("proclitic.join.root")
    }

    /// Written that way in the Bibles or the house list: stricter than the dictionary, whose affix rules
    /// also accept forms nobody writes ("dibawah").
    fn attested(&self, w: &str) -> bool {
        let l = w.to_lowercase();
        self.bible.get(&l).is_some_and(|n| *n >= 3) || self.words.contains(&l)
    }

    /// The root takes meN- ("cicip" -> "mencicip"), so "di" + root is a passive verb, not a place.
    fn verb_root(&self, w: &str) -> bool {
        let (stem, _) = split_clitic(w);
        let roots = [stem, stem.strip_suffix("kan").unwrap_or(stem), stem.strip_suffix('i').unwrap_or(stem)];
        let used = |m: &String| [m.clone(), format!("{m}kan"), format!("{m}i")].iter().any(|f| self.bible.contains_key(f) || self.library.get(f).is_some_and(|n| *n >= 2));
        roots.iter().any(|r| r.chars().count() >= 3 && men_forms(r).iter().any(used))
    }

    fn words_noun_i(&self, w: &str) -> bool {
        // Nouns ending in -i that would look like a suffix ("hati", "kali", "api", "pagi").
        self.places_di.contains(w) || matches!(w, "hati" | "kali" | "api" | "pagi" | "padi" | "kaki" | "bumi" | "sisi" | "tepi" | "abadi" | "suci" | "lagi" | "nyanyi" | "puji")
    }

    fn word_rules(&self, w: &str, at: usize, line_start: bool, kind: Kind, mixed_case: bool, push: &mut impl FnMut(u8, &str, usize, &str, String)) {
        let n = norm_apostrophe(w);
        // The automatic pipeline: each step sees the previous step's result.
        let mut cur = n.clone();
        let mut rules: Vec<&str> = Vec::new();
        if self.other_apostrophe(w) {
            rules.push("punct.apostrophe");
        }
        let step = |rule: &'static str, next: Option<String>, cur: &mut String, rules: &mut Vec<&str>| {
            if let Some(nx) = next.filter(|nx| nx != cur) {
                *cur = nx;
                rules.push(rule);
            }
        };
        if mixed_case {
            step("caps.slip", caps_slip(&cur), &mut cur, &mut rules);
        }
        step("di.split", self.di_ke_split(&cur), &mut cur, &mut rules);
        step("god.hyphen", god_hyphen(&cur).filter(|_| !self.nya_word(&cur)), &mut cur, &mut rules);
        if mixed_case {
            step("god.case", god_upper_clitic(&cur), &mut cur, &mut rules);
        }
        step("name.case", self.name_case(&cur, &self.names), &mut cur, &mut rules);
        if let Some((to, rule)) = self.replacement(&cur, kind) {
            let rule: &'static str = match rule.as_str() {
                "shorthand" => "replace.shorthand",
                "typo" => "replace.typo",
                "kbbi" => "replace.kbbi",
                "tb" => "replace.tb",
                _ => "replace.other",
            };
            step(rule, Some(to), &mut cur, &mut rules);
        }
        if cur.contains('\'') && !cur.contains(' ') {
            step("elision.misplaced", self.elision_fix(&cur), &mut cur, &mut rules);
        }
        if !cur.contains(' ') && !cur.contains('\'') && kind == Kind::Lyric && !self.known_dict(&cur) {
            step("elision.missing", self.elision_missing(&cur), &mut cur, &mut rules);
        }
        // rules work with ' inside: compare in the house form, or an apostrophe-only fix looks like none
        if !rules.is_empty() && cur.replace('\'', &self.apostrophe.to_string()) != w {
            // Split into the automatic part and the held part, so a held step never rides along.
            let (auto_rules, _held): (Vec<&str>, Vec<&str>) = rules.iter().partition(|r| self.auto(r));
            if auto_rules.len() == rules.len() {
                push(3, &rules.join("+"), at, w, cur.clone());
            } else {
                push(7, &rules.join("+"), at, w, cur.clone());
                let partial = self.apply_only(w, &auto_rules, kind, mixed_case);
                if partial != w {
                    push(3, &auto_rules.join("+"), at, w, partial);
                }
            }
        }
        // Suggestions only.
        let noun_split = if rules.is_empty() && !self.known(&cur) { self.di_split_noun(&cur) } else { None };
        if let Some(s) = &noun_split {
            push(8, "di.split.noun", at, w, s.clone());
        }
        if mixed_case {
            if let Some(s) = self.god_lower_clitic(&cur) {
                push(8, "god.lowercase", at, w, s);
            }
            if let Some(s) = self.not_pronoun(&cur) {
                push(8, "god.not_pronoun", at, w, s);
            }
        }
        if let Some(s) = self.name_case(&cur, &self.names_held) {
            push(8, "name.held", at, w, s);
        }
        // "kau" for God takes a capital (owner); a lyric reference decides, otherwise a suggestion
        if kind == Kind::Lyric && matches!(cur.as_str(), "kau" | "engkau" | "kaulah" | "engkaulah" | "'kau") {
            push(8, "god.kau", at, w, capital_first_letter(&cur).unwrap_or_else(|| cur.clone()));
        }
        // A capitalised word nobody knows is usually a name (Bangka, Pinang): only flagged at a line start,
        // where lyrics capitalise every word, and only with a likely fix.
        let english = self.en.as_ref().is_some_and(|en| en.check(&cur) || en.check(&cur.to_lowercase()));
        if noun_split.is_none() && !english && !sung(&cur) && !cur.contains(' ') && !self.known(&cur) && cur.chars().count() >= 3 && !cur.contains('\'') && rules.is_empty() {
            let fix = self.suggest(&cur);
            if !cur.starts_with(char::is_uppercase) || line_start && fix.is_some() {
                push(8, "typo.unknown", at, w, fix.unwrap_or_else(|| w.to_owned()));
            }
        }
        if cur.contains('\'') && self.elision_full(&cur).is_none() && self.elision_fix(&cur).is_none() && rules.is_empty() {
            push(8, "elision.unknown", at, w, w.to_owned());
        }
    }

    /// Re-runs the word pipeline with only the given rules (the automatic part of a mixed finding).
    fn apply_only(&self, w: &str, only: &[&str], kind: Kind, mixed_case: bool) -> String {
        let mut cur = norm_apostrophe(w);
        let has = |r: &str| only.contains(&r);
        if has("caps.slip") && mixed_case {
            cur = caps_slip(&cur).unwrap_or(cur);
        }
        if has("di.split") {
            cur = self.di_ke_split(&cur).unwrap_or(cur);
        }
        if has("god.hyphen") && !self.nya_word(&cur) {
            cur = god_hyphen(&cur).unwrap_or(cur);
        }
        if has("god.case") {
            cur = god_upper_clitic(&cur).unwrap_or(cur);
        }
        if has("name.case") {
            cur = self.name_case(&cur, &self.names).unwrap_or(cur);
        }
        if only.iter().any(|r| r.starts_with("replace.")) {
            if let Some((to, _)) = self.replacement(&cur, kind) {
                cur = to;
            }
        }
        if has("elision.misplaced") {
            cur = self.elision_fix(&cur).unwrap_or(cur);
        }
        if has("elision.missing") && kind == Kind::Lyric {
            cur = self.elision_missing(&cur).unwrap_or(cur);
        }
        cur
    }

    /// "dikalvari" -> "di Kalvari", "diatas" -> "di atas", "kemanapun" -> "ke mana pun".
    fn di_ke_split(&self, w: &str) -> Option<String> {
        let lower = w.to_lowercase();
        let (pre, places) = if lower.starts_with("di") {
            (&w[..2], &self.places_di)
        } else if lower.starts_with("ke") {
            (&w[..2], &self.places_ke)
        } else {
            return None;
        };
        let rest = &w[2..];
        if rest.is_empty() || self.attested(&lower) {
            return None;
        }
        let rl = rest.to_lowercase();
        let (stem, clitic) = split_clitic(&rl);
        let clitic_orig = &rest[stem.len()..];
        if let Some(name) = self.names.get(stem) {
            return Some(format!("{pre} {name}{clitic_orig}"));
        }
        if places.contains(stem) || places.contains(&rl) {
            let stem_orig = &rest[..stem.len()];
            let stem_out = if stem_orig.chars().all(char::is_uppercase) && stem_orig.chars().count() > 1 { stem_orig.to_owned() } else { stem_orig.to_lowercase() };
            let tail = if clitic == "pun" { " pun".to_owned() } else { clitic_orig.to_owned() };
            return Some(format!("{pre} {stem_out}{tail}"));
        }
        None
    }

    /// "dibangsa" -> "di bangsa": glued to a known word that takes no meN- (not a verb), outside the
    /// closed place list. A suggestion: the dictionaries miss some passives.
    fn di_split_noun(&self, w: &str) -> Option<String> {
        let lower = w.to_lowercase();
        if !(lower.starts_with("di") || lower.starts_with("ke")) || w.chars().count() < 6 || self.attested(&lower) {
            return None;
        }
        let rest = &w[2..];
        // A passive such as "dimampukan" may not be in the dictionary. A
        // known root with di- ... -kan is not evidence for a split noun.
        if lower.strip_prefix("di").and_then(|s| s.strip_suffix("kan"))
            .is_some_and(|root| root.chars().count() >= 3 && self.known_strict(root))
            || !self.known(rest) || self.verb_root(&rest.to_lowercase())
        {
            return None;
        }
        Some(format!("{} {}", &w[..2], rest))
    }

    /// An apostrophe in `w` other than the house one.
    fn other_apostrophe(&self, w: &str) -> bool {
        w.chars().any(|c| (c == '\'' || APOSTROPHES.contains(&c)) && c != self.apostrophe)
    }

    fn nya_word(&self, w: &str) -> bool {
        let l = w.to_lowercase();
        let base = l.trim_end_matches("lah").trim_end_matches("nya").trim_end_matches('-');
        self.nya_words.contains(base)
    }

    /// "kasih-mu" -> "kasih-Mu": a hyphen before a lowercase clitic is either God's pronoun or a slip.
    /// "-ku" is almost always "my" ("Raja-ku" -> "Rajaku"), and so is anything after "tuhan"; words where
    /// -nya is no pronoun lose the hyphen ("selama-nya" -> "selamanya"). A suggestion: context decides.
    fn god_lower_clitic(&self, w: &str) -> Option<String> {
        let h = w.rfind('-')?;
        let (base, tail) = (&w[..h], &w[h + 1..]);
        if base.chars().all(|c| c.is_uppercase() || !c.is_alphabetic()) || base.to_lowercase() == tail.to_lowercase() {
            return None;
        }
        if !matches!(tail, "mu" | "nya" | "ku" | "mulah" | "nyalah" | "kulah") {
            return None;
        }
        let glue = tail.starts_with("ku") || self.nya_word(w) || matches!(base.to_lowercase().as_str(), "tuhan" | "allah" | "raja" | "bapa" | "kekasih");
        Some(if glue { format!("{base}{tail}") } else { format!("{base}-{}", capitalise_like(tail, true)) })
    }

    /// "segalaNya" -> "segalanya": a capital on a -nya that is no pronoun.
    fn not_pronoun(&self, w: &str) -> Option<String> {
        (self.nya_word(w) && (w.contains("Nya") || w.contains("-nya"))).then(|| w.replace("-Nya", "nya").replace("Nya", "nya").replace("-nya", "nya"))
    }

    fn name_case(&self, w: &str, names: &HashMap<String, String>) -> Option<String> {
        if !w.starts_with(|c: char| c.is_lowercase()) {
            return None;
        }
        let (stem, clitic) = split_clitic(w);
        let name = names.get(stem).or_else(|| names.get(w))?;
        Some(if names.contains_key(w) { name.clone() } else { format!("{name}{clitic}") })
    }

    /// The replacement for `w` from the house list, when its rule is active and fits the kind of text.
    fn replacement(&self, w: &str, kind: Kind) -> Option<(String, String)> {
        let pick = |key: &str| {
            self.replace.get(&key.to_lowercase())?.iter().find(|r| {
                self.on(&format!("replace.{}", r.rule))
                    && match r.only.as_str() {
                        "lyric" => kind == Kind::Lyric,
                        "other" => kind != Kind::Lyric,
                        _ => true,
                    }
            })
        };
        if let Some(r) = pick(w) {
            return Some((keep_case(w, &r.to), r.rule.clone()));
        }
        let (stem, clitic) = split_clitic(w);
        let r = pick(stem)?;
        Some((format!("{}{clitic}", keep_case(stem, &r.to)), r.rule.clone()))
    }

    // ----- words -----

    /// In a dictionary, the Bibles or the house list: no guessing from parts.
    pub fn known_strict(&self, w: &str) -> bool {
        let l = w.to_lowercase();
        self.words.contains(&l) || self.bible.contains_key(&l) || self.names.contains_key(&l) || self.id.check(&l) || self.id.check(w)
    }

    /// Known, allowing clitics (-ku, -mu, -nya, -lah, -pun, ku-, kau-), God's hyphenated pronouns,
    /// reduplication, and words the library uses at least twice.
    pub fn known(&self, w: &str) -> bool {
        let l = norm_apostrophe(&w.to_lowercase());
        if self.known_strict(&l) || self.library.get(&l).is_some_and(|n| *n >= 3) {
            return true;
        }
        if l.contains('-') {
            return l.split('-').filter(|p| !p.is_empty()).all(|p| matches!(p, "mu" | "nya" | "ku" | "mulah" | "nyalah" | "kulah") || self.known_inner(p));
        }
        self.known_inner(&l)
    }

    /// Known without the library's own vocabulary: "slalu" typed often is still an elision without its
    /// apostrophe.
    fn known_dict(&self, w: &str) -> bool {
        let l = norm_apostrophe(&w.to_lowercase());
        if l.contains('-') {
            return l.split('-').filter(|p| !p.is_empty()).all(|p| matches!(p, "mu" | "nya" | "ku") || self.known_inner(p));
        }
        self.known_inner(&l)
    }

    fn known_inner(&self, l: &str) -> bool {
        if self.known_strict(l) {
            return true;
        }
        for s in CLITICS {
            if let Some(b) = l.strip_suffix(s) {
                if b.chars().count() >= 2 && (self.known_strict(b) || CLITICS.iter().any(|s2| b.strip_suffix(s2).is_some_and(|b2| self.known_strict(b2)))) {
                    return true;
                }
            }
        }
        if self.affixed(l) {
            return true;
        }
        for p in ["ku", "kau"] {
            if let Some(b) = l.strip_prefix(p) {
                if b.chars().count() >= 3 && (self.known_strict(b) || CLITICS.iter().any(|s| b.strip_suffix(s).is_some_and(|b2| self.known_strict(b2)))) {
                    return true;
                }
            }
        }
        l.contains('\'') && self.elision_full(l).is_some()
    }

    /// A regular affixed form of a known root that the dictionaries lack: "renungkan", "lunasi",
    /// "terajaib", "ketidakpastian", "berkomitmen", "sedetik".
    fn affixed(&self, l: &str) -> bool {
        // Dictionary roots only: a typo repeated in the library must not become a root.
        let root_ok = |r: &str| r.chars().count() >= 3 && self.known_strict(r);
        let mut stems = vec![l.to_owned()];
        for suf in ["kanlah", "ilah", "kannya", "kanku", "kanmu", "kan", "i", "an", "anku", "anmu", "annya", "lah", "nya", "ku", "mu"] {
            if let Some(b) = l.strip_suffix(suf) {
                stems.push(b.to_owned());
            }
        }
        for st in &stems {
            if st != l && root_ok(st) {
                return true;
            }
            for pre in ["ketidak", "keber", "keter", "ber", "ter", "per", "se", "ke", "di", "be", "te"] {
                if let Some(r) = st.strip_prefix(pre) {
                    // di- makes passives of verbs only ("dibangsa" is no word); ke- needs its -an ("kebaikan").
                    if pre == "di" && !self.verb_root(r) || pre.starts_with("ke") && st == l {
                        continue;
                    }
                    if root_ok(r) || men_forms(r).iter().any(|m| self.known_strict(m)) && r.chars().count() >= 3 {
                        return true;
                    }
                }
            }
        }
        false
    }

    /// The full word an elision stands for: "s'mua" -> "semua", "'kan" -> "akan", "k'rna" -> "karena".
    pub fn elision_full(&self, w: &str) -> Option<String> {
        let l = w.to_lowercase();
        if let Some(rest) = l.strip_prefix('\'') {
            if rest.contains('\'') {
                return None;
            }
            return ["", "a", "un", "eng", "se", "i"].iter().map(|p| format!("{p}{rest}")).find(|c| self.known_letters(c));
        }
        let i = l.find('\'')?;
        if l[i + 1..].contains('\'') || i == 0 || i + 1 == l.len() {
            return None;
        }
        let (a, b) = (&l[..i], &l[i + 1..]);
        for v in ["e", "a", "i", "u", "o"] {
            let c = format!("{a}{v}{b}");
            if self.known_letters(&c) {
                return Some(c);
            }
        }
        // Two letters dropped, the second elsewhere: "k'rna" -> "karena".
        for v in ["e", "a"] {
            let c = format!("{a}{v}{b}");
            for j in a.len() + 1..=c.len() {
                if !c.is_char_boundary(j) {
                    continue;
                }
                for v2 in ["e", "a"] {
                    let c2 = format!("{}{v2}{}", &c[..j], &c[j..]);
                    if self.known_letters(&c2) {
                        return Some(c2);
                    }
                }
            }
        }
        None
    }

    fn known_letters(&self, c: &str) -> bool {
        self.known_strict(c) || {
            let (stem, _) = split_clitic(c);
            stem != c && self.known_strict(stem)
        } || ["ku", "kau", "di"].iter().any(|p| c.strip_prefix(p).is_some_and(|b| b.chars().count() >= 3 && self.known_strict(b)))
    }

    /// Elisions this word could be with one vowel left out: "smua" -> {"s'mua"}.
    /// Lyric elisions drop the schwa between two consonants (s(e)mua, t(e)rima, k(e)s(e)lamatan).
    fn elision_forms(&self, letters: &str) -> Vec<String> {
        let mut out = Vec::new();
        let chars: Vec<(usize, char)> = letters.char_indices().collect();
        let consonant = |c: char| c.is_alphabetic() && !"aiueoAIUEO".contains(c);
        if self.en.as_ref().is_some_and(|en| en.check(letters)) {
            return out;
        }
        for k in 1..chars.len() {
            let p = chars[k].0;
            if !(consonant(chars[k - 1].1) && consonant(chars[k].1)) {
                continue;
            }
            let full = format!("{}e{}", &letters[..p], &letters[p..]);
            if self.known_letters(&full) {
                let form = format!("{}'{}", &letters[..p], &letters[p..]);
                if !out.contains(&form) {
                    out.push(form);
                }
            }
        }
        out
    }

    /// A misplaced apostrophe ("sm'ua" -> "s'mua", "Br'i" -> "B'ri") when exactly one placement works.
    fn elision_fix(&self, w: &str) -> Option<String> {
        if w.starts_with('\'') || self.elision_full(w).is_some() || w.matches('\'').count() != 1 {
            return None;
        }
        let letters = w.replace('\'', "");
        if self.known_strict(&letters) {
            // "‘tak" style: an apostrophe on a whole word.
            return None;
        }
        let forms = self.elision_forms(&letters.to_lowercase());
        match forms.as_slice() {
            [one] => Some(keep_case(w, one)),
            _ => None,
        }
    }

    /// An elision typed without its apostrophe ("trima" -> "t'rima", "slalu" -> "s'lalu").
    fn elision_missing(&self, w: &str) -> Option<String> {
        // part by part in a hyphenated word: "brikan-nya" -> "b'rikan-nya", "slama-lamanya" -> "s'lama-lamanya"
        if w.contains('-') {
            let mut changed = false;
            let parts: Vec<String> = w
                .split('-')
                .map(|p| match (p.chars().count() >= 4 && !self.known_dict(p)).then(|| self.elision_missing(p)).flatten() {
                    Some(f) => {
                        changed = true;
                        f
                    }
                    None => p.to_owned(),
                })
                .collect();
            return changed.then(|| parts.join("-"));
        }
        if w.chars().count() < 4 || !w.chars().all(char::is_alphabetic) {
            return None;
        }
        let forms = self.elision_forms(&w.to_lowercase());
        match forms.as_slice() {
            [one] => Some(keep_case(w, one)),
            _ => None,
        }
    }

    /// The likeliest known word one edit away, weighted by how often the library and the Bibles use it.
    pub fn suggest(&self, w: &str) -> Option<String> {
        let l = w.to_lowercase();
        let chars: Vec<char> = l.chars().collect();
        let mut cands: Vec<String> = Vec::new();
        let abc = "abcdefghijklmnopqrstuvwxyz";
        for i in 0..=chars.len() {
            if i < chars.len() {
                cands.push(chars[..i].iter().chain(&chars[i + 1..]).collect());
            }
            if i + 1 < chars.len() {
                let mut t = chars.clone();
                t.swap(i, i + 1);
                cands.push(t.into_iter().collect());
            }
            for c in abc.chars() {
                cands.push(chars[..i].iter().chain(std::iter::once(&c)).chain(&chars[i..]).collect());
                if i < chars.len() && chars[i] != c {
                    cands.push(chars[..i].iter().chain(std::iter::once(&c)).chain(&chars[i + 1..]).collect());
                }
            }
        }
        let score = |c: &String| self.library.get(c).copied().unwrap_or(0) + self.bible.get(c).copied().unwrap_or(0).min(50) + u32::from(self.id.check(c));
        cands.into_iter().filter(|c| c.chars().count() >= 2 && self.known_strict(c)).max_by_key(score).map(|c| keep_case(w, &c))
    }
}

/// Applies changes found in `text` (offsets into `text`). Undo of one automatic change: apply all the
/// others to the original text.
pub fn apply(text: &str, changes: &[Change]) -> String {
    let mut sorted: Vec<&Change> = changes.iter().collect();
    sorted.sort_by_key(|c| c.at);
    let mut out = String::with_capacity(text.len());
    let mut pos = 0;
    for c in sorted {
        if c.at < pos || !text[c.at..].starts_with(&c.before) {
            continue;
        }
        out.push_str(&text[pos..c.at]);
        out.push_str(&c.after);
        pos = c.at + c.before.len();
    }
    out.push_str(&text[pos..]);
    out
}

// ----- small helpers -----

pub fn norm_apostrophe(w: &str) -> String {
    w.chars().map(|c| if APOSTROPHES.contains(&c) { '\'' } else { c }).collect()
}

/// Splits a trailing clitic or particle: "hadapanmu" -> ("hadapan", "mu"), "manapun" -> ("mana", "pun").
fn split_clitic(w: &str) -> (&str, &str) {
    let l = w.to_lowercase();
    if let Some(h) = w.find('-') {
        let tail = &l[h + 1..];
        if matches!(tail, "mu" | "nya" | "ku" | "mulah" | "nyalah" | "kulah") {
            return (&w[..h], &w[h..]);
        }
    }
    for s in CLITICS {
        if l.ends_with(s) && l.len() > s.len() + 2 && w.is_char_boundary(w.len() - s.len()) {
            return (&w[..w.len() - s.len()], &w[w.len() - s.len()..]);
        }
    }
    (w, "")
}

/// "kasihMu" -> "kasih-Mu", "padaNyalah" -> "pada-Nyalah"; in "di hadapanMu" only the last word.
fn god_hyphen(w: &str) -> Option<String> {
    if let Some(sp) = w.rfind(' ') {
        return god_hyphen(&w[sp + 1..]).map(|t| format!("{} {t}", &w[..sp]));
    }
    for c in ["Mu", "Nya", "Ku"] {
        for p in ["", "lah", "kah", "pun"] {
            let tail = format!("{c}{p}");
            if let Some(base) = w.strip_suffix(&tail) {
                let letters: Vec<char> = base.chars().filter(|c| c.is_alphabetic()).collect();
                if letters.len() >= 2 && letters[1..].iter().all(|c| c.is_lowercase()) && !base.ends_with('-') && !base.contains(' ') {
                    return Some(format!("{base}-{tail}"));
                }
            }
        }
    }
    None
}

/// "kepada-MU" -> "kepada-Mu" (caps slip on the clitic in mixed-case text).
fn god_upper_clitic(w: &str) -> Option<String> {
    for (up, fix) in [("-MU", "-Mu"), ("-NYA", "-Nya"), ("-KU", "-Ku")] {
        if let Some(base) = w.strip_suffix(up) {
            if base.chars().any(char::is_lowercase) {
                return Some(format!("{base}{fix}"));
            }
        }
    }
    None
}



/// Caps Lock and Shift slips: "TUhan" -> "Tuhan", "tUHAN" -> "Tuhan", "dipujI" -> "dipuji".
fn caps_slip(w: &str) -> Option<String> {
    if w.contains(['-', '\'']) {
        return None;
    }
    let c: Vec<char> = w.chars().collect();
    if c.len() < 4 || c.iter().all(|x| x.is_uppercase()) || c.iter().all(|x| x.is_lowercase()) {
        return None;
    }
    let ups = c.iter().take_while(|x| x.is_uppercase()).count();
    let rest_lower = c[ups..].iter().all(|x| x.is_lowercase());
    let tail: String = c[ups..].iter().collect();
    if ups == 2 && rest_lower && c.len() - ups >= 2 && !matches!(tail.as_str(), "nya" | "mu" | "ku" | "lah" | "an" | "kan") {
        return Some(std::iter::once(c[0]).chain(c[1..].iter().flat_map(|x| x.to_lowercase())).collect());
    }
    if c[0].is_lowercase() && c[1..].iter().all(|x| x.is_uppercase()) {
        return Some(c[0].to_uppercase().chain(c[1..].iter().flat_map(|x| x.to_lowercase())).collect());
    }
    let lows = c.iter().take_while(|x| x.is_lowercase()).count();
    if lows == c.len() - 1 && !w.ends_with(['M', 'N', 'K']) {
        return Some(w.to_lowercase());
    }
    None
}

/// Sung syllables and interjections: "ohhh", "Lalala", "Syalala", "na-na".
fn sung(w: &str) -> bool {
    let l = w.to_lowercase().replace('-', "");
    l.chars().all(|c| "oh".contains(c)) || ["la", "na", "syala", "lala", "wo", "uh", "yeah"].iter().any(|p| !l.is_empty() && l.trim_start_matches("sya").split(p).all(str::is_empty))
}

/// meN- forms of a root: "pukul" -> "memukul", "cicip" -> "mencicip", "sapa" -> "menyapa".
fn men_forms(r: &str) -> Vec<String> {
    let mut c = r.chars();
    let Some(f) = c.next() else { return Vec::new() };
    let tail = c.as_str();
    match f {
        'a' | 'i' | 'u' | 'e' | 'o' | 'g' | 'h' => vec![format!("meng{r}")],
        'k' => vec![format!("meng{tail}"), format!("meng{r}")],
        'b' | 'f' | 'v' => vec![format!("mem{r}")],
        'p' => vec![format!("mem{tail}"), format!("mem{r}")],
        'c' | 'd' | 'j' | 'z' => vec![format!("men{r}")],
        't' => vec![format!("men{tail}"), format!("men{r}")],
        's' => vec![format!("meny{tail}"), format!("men{r}")],
        _ => vec![format!("me{r}")],
    }
}

/// `w` with its first letter in capitals ("'ku" -> "'Ku"), or None when it has one already.
fn capital_first_letter(w: &str) -> Option<String> {
    let (i, c) = w.char_indices().find(|(_, c)| c.is_alphabetic())?;
    c.is_lowercase().then(|| format!("{}{}{}", &w[..i], c.to_uppercase(), &w[i + c.len_utf8()..]))
}

/// Applies the case pattern of `like` to `to`: "YG" -> "YANG", "Yg" -> "Yang".
fn keep_case(like: &str, to: &str) -> String {
    let letters: Vec<char> = like.chars().filter(|c| c.is_alphabetic()).collect();
    if letters.len() > 1 && letters.iter().all(|c| c.is_uppercase()) {
        return to.to_uppercase();
    }
    if letters.first().is_some_and(|c| c.is_uppercase()) {
        return capitalise_like(to, true);
    }
    to.to_owned()
}

fn capitalise_like(w: &str, cap: bool) -> String {
    let mut c = w.chars();
    match c.next() {
        Some(f) if cap => f.to_uppercase().chain(c).collect(),
        Some(f) => {
            let first: String = f.to_uppercase().collect();
            first + c.as_str()
        }
        None => String::new(),
    }
}

/// Mandarin written in pinyin without tone marks ("wo men yiqi xiang shijie"): the word splits into one or
/// two pinyin syllables.
fn pinyin(w: &str) -> bool {
    const INITIALS: [&str; 23] = ["zh", "ch", "sh", "b", "p", "m", "f", "d", "t", "n", "l", "g", "k", "h", "j", "q", "x", "r", "z", "c", "s", "y", "w"];
    const FINALS: [&str; 35] = [
        "iang", "iong", "uang", "ang", "eng", "ing", "ong", "iao", "ian", "uai", "uan", "ai", "ei", "ui", "ao", "ou", "iu", "ie", "ue", "er",
        "an", "en", "in", "un", "ia", "ua", "uo", "a", "o", "e", "i", "u", "v", "ve", "vn",
    ];
    fn syllables(w: &str, left: u8) -> bool {
        if w.is_empty() {
            return true;
        }
        if left == 0 {
            return false;
        }
        let rest_after_initial: Vec<&str> = INITIALS.iter().filter_map(|i| w.strip_prefix(i)).chain(std::iter::once(w)).collect();
        rest_after_initial.iter().any(|r| FINALS.iter().any(|f| r.strip_prefix(f).is_some_and(|t| syllables(t, left - 1))))
    }
    let w = w.to_lowercase();
    w.len() >= 2 && w.chars().all(|c| c.is_ascii_lowercase()) && syllables(&w, 2)
}

impl House {
    /// The language of `texts`, the boxes of one song. Indonesian: the dictionaries know most words of the lines that
    /// are not plainly English, Mandarin or in another script. English: they know nearly every other word. Measured on
    /// 594 songs of the church and on 300 passages each in eleven other languages (docs/text/spelling.md).
    pub fn song<'t>(&self, texts: impl IntoIterator<Item = &'t str>) -> Lang {
        let (mut known, mut all, mut english, mut others) = (0, 0, 0, 0);
        for line in texts.into_iter().flat_map(str::lines) {
            let maybe = self.lang(line) == Lang::Indonesian;
            for w in words(line).map(|(_, w)| w).filter(|w| w.chars().count() > 2) {
                if maybe {
                    all += 1;
                    known += usize::from(self.known_dict(w) || self.place(w));
                } else {
                    others += 1;
                    english += usize::from(self.english(w));
                }
            }
        }
        // A few words can hold a typo or a name; a whole song needs a clear majority.
        if all > 0 && known * 10 >= all * if all < 20 { 5 } else { 6 } {
            Lang::Indonesian
        } else if english * 4 >= others * 3 {
            Lang::English
        } else {
            Lang::Foreign
        }
    }

    /// One box: the song decides, unless the box is Indonesian beyond doubt (a translation in a foreign song).
    fn box_lang(&self, text: &str, song: Option<Lang>) -> Lang {
        let song = song.unwrap_or_else(|| self.song([text]));
        if song != Lang::Indonesian {
            let toks: Vec<&str> = words(text).map(|(_, w)| w).filter(|w| w.chars().count() > 2).collect();
            if toks.len() >= 8 && toks.iter().filter(|w| self.known_dict(w)).count() * 4 >= toks.len() * 3 {
                return Lang::Indonesian;
            }
        }
        song
    }

    /// "dimana", "dikalvari": "di" or "ke" typed onto a place.
    fn place(&self, w: &str) -> bool {
        let w = w.to_lowercase();
        w.strip_prefix("di").is_some_and(|p| self.places_di.contains(p) || self.names.contains_key(p))
            || w.strip_prefix("ke").is_some_and(|p| self.places_ke.contains(p) || self.names.contains_key(p))
    }

    fn english(&self, w: &str) -> bool {
        w.starts_with(APOSTROPHES) || w.starts_with('\'') || self.en.as_ref().is_some_and(|en| en.check(w) || en.check(&w.to_lowercase()))
    }

    /// The language of a line: function words first, then the dictionaries for lines without them.
    fn lang(&self, line: &str) -> Lang {
        let base = detect(line);
        let toks: Vec<String> = words(line).map(|(_, w)| norm_apostrophe(w)).collect();
        if base == Lang::Foreign || toks.is_empty() {
            return base;
        }
        // "in", "is", "me", "will" are words of Dutch, German and Italian too.
        if base == Lang::English {
            let english = toks.iter().filter(|w| self.english(w)).count();
            if english * 4 < toks.len() * 3 {
                return Lang::Foreign;
            }
        }
        // Pinyin lines: most words are pinyin syllables and several of them are no Indonesian words.
        let py = toks.iter().filter(|w| pinyin(w)).count();
        let py_only = toks.iter().filter(|w| pinyin(w) && !self.known_strict(w)).count();
        if py_only >= 2 && py * 10 >= toks.len() * 7 {
            return Lang::Foreign;
        }
        if let Some(en) = &self.en {
            let english = toks.iter().filter(|w| w.chars().count() > 2 && (en.check(w) || en.check(&w.to_lowercase())) && !self.known_strict(w)).count();
            let indonesian = toks.iter().filter(|w| self.known(w) && !en.check(&w.to_lowercase())).count();
            if english >= 2 && english > indonesian {
                return Lang::English;
            }
        }
        base
    }
}

fn detect(line: &str) -> Lang {
    // Indonesian and English lyrics have the 26 letters; an accent or another script is another language.
    if line.chars().any(|c| c.is_alphabetic() && !c.is_ascii() && !APOSTROPHES.contains(&c)) {
        return Lang::Foreign;
    }
    let (mut id, mut en) = (0, 0);
    for (_, w) in words(line) {
        let l = norm_apostrophe(&w.to_lowercase());
        let contraction = ["'s", "'re", "'ve", "'ll", "'m", "n't", "'d"].iter().any(|s| l.ends_with(s)) || l == "'cause" || l == "o'er" || l == "e'er";
        if contraction || EN_FUNCTION.contains(&l.as_str()) {
            en += 1;
        } else if ID_FUNCTION.contains(&l.as_str()) || l.ends_with("ku") && l.len() > 4 || l.contains('\'') {
            id += 1;
        }
    }
    if en > id {
        Lang::English
    } else if id == 0 && en == 0 && words(line).count() > 0 && line.chars().filter(|c| c.is_alphabetic()).count() > 0 {
        // No function words either way: short lines ("Haleluya!", "Imanuel, Imanuel") are Indonesian.
        Lang::Indonesian
    } else if id == 0 {
        Lang::Foreign
    } else {
        Lang::Indonesian
    }
}

/// Words with their byte offsets: letters plus apostrophes and hyphens inside or before a word ("'kan",
/// "s'mua", "kasih-Mu"). Digits and other marks end a word.
pub fn words(text: &str) -> impl Iterator<Item = (usize, &str)> {
    let is_mark = |c: char| c == '\'' || c == '-' || APOSTROPHES.contains(&c);
    let mut out = Vec::new();
    let mut start: Option<usize> = None;
    let mut last_letter = 0;
    for (i, c) in text.char_indices() {
        if c.is_alphabetic() {
            start.get_or_insert(i);
            last_letter = i + c.len_utf8();
        } else if is_mark(c) && (start.is_some() || text[i + c.len_utf8()..].starts_with(char::is_alphabetic)) {
            start.get_or_insert(i);
        } else if let Some(s) = start.take() {
            out.push((s, &text[s..last_letter]));
        }
    }
    if let Some(s) = start {
        out.push((s, &text[s..last_letter]));
    }
    out.into_iter().filter(|(_, w)| !w.is_empty())
}

// ----- guarding verified songs -----

/// Pronoun suffixes and God-name capitals that changed between two versions of a text: "kasih-Mu" to
/// "kasihku" changes who is meant. Both forms are words, so no dictionary sees it; a song the church has
/// verified warns before such an edit is saved. Returns (before, after) word pairs.
pub fn pronoun_swaps(before: &str, after: &str) -> Vec<(String, String)> {
    const GOD: [&str; 9] = ["tuhan", "allah", "dia", "ia", "engkau", "kau", "bapa", "yesus", "roh"];
    let split = |w: &str| -> (String, String) {
        let n = norm_apostrophe(w);
        let bare = n.replace('-', "");
        for s in ["nya", "ku", "mu"] {
            if bare.to_lowercase().ends_with(s) && bare.chars().count() > s.len() + 2 {
                let cut = n.len() - s.len();
                return (n[..cut].trim_end_matches('-').to_lowercase(), n[cut..].to_owned());
            }
        }
        (n.to_lowercase(), String::new())
    };
    let a: Vec<&str> = words(before).map(|(_, w)| w).collect();
    let b: Vec<&str> = words(after).map(|(_, w)| w).collect();
    let (sa, sb): (Vec<_>, Vec<_>) = (a.iter().map(|w| split(w)).collect(), b.iter().map(|w| split(w)).collect());
    // Longest common subsequence on the stems, then compare the matched words.
    let (n, m) = (a.len(), b.len());
    let mut l = vec![vec![0u16; m + 1]; n + 1];
    for i in (0..n).rev() {
        for j in (0..m).rev() {
            l[i][j] = if sa[i].0 == sb[j].0 { l[i + 1][j + 1] + 1 } else { l[i + 1][j].max(l[i][j + 1]) };
        }
    }
    let (mut i, mut j, mut out) = (0, 0, Vec::new());
    while i < n && j < m {
        if sa[i].0 == sb[j].0 {
            let suffix_changed = sa[i].1 != sb[j].1 && !(sa[i].1.eq_ignore_ascii_case(&sb[j].1) && sa[i].1.chars().next().is_some_and(char::is_lowercase) == sb[j].1.chars().next().is_some_and(char::is_lowercase));
            let god_case = sa[i].1.is_empty() && GOD.contains(&sa[i].0.as_str()) && a[i].starts_with(char::is_uppercase) != b[j].starts_with(char::is_uppercase);
            if suffix_changed || god_case {
                out.push((a[i].to_owned(), b[j].to_owned()));
            }
            i += 1;
            j += 1;
        } else if l[i + 1][j] >= l[i][j + 1] {
            i += 1;
        } else {
            j += 1;
        }
    }
    out
}

// ----- the library's own lines -----

/// The library's lines with one word masked at a time, to spot a word that differs from the same line
/// elsewhere ("Biarlah serial hati" where another slide has "Biarlah setiap hati").
#[derive(Default)]
pub struct LineIndex {
    masked: HashMap<String, HashMap<String, u32>>,
    word_counts: HashMap<String, u32>,
}

impl LineIndex {
    pub fn add(&mut self, text: &str) {
        for line in text.split('\n') {
            let w: Vec<String> = words(line).map(|(_, w)| norm_apostrophe(&w.to_lowercase())).collect();
            for x in &w {
                *self.word_counts.entry(x.chars().filter(|c| c.is_alphabetic()).collect()).or_default() += 1;
            }
            if w.len() < 4 {
                continue;
            }
            for i in 0..w.len() {
                *self.masked.entry(mask(&w, i)).or_default().entry(w[i].clone()).or_default() += 1;
            }
        }
    }

    /// (offset in line, word, the other line's word) for words used once where the same line elsewhere
    /// has a similar word.
    pub fn odd_words(&self, line: &str) -> Vec<(usize, String, String)> {
        let toks: Vec<(usize, &str)> = words(line).collect();
        let w: Vec<String> = toks.iter().map(|(_, w)| norm_apostrophe(&w.to_lowercase())).collect();
        let mut out = Vec::new();
        if w.len() < 4 {
            return out;
        }
        for i in 0..w.len() {
            let Some(counts) = self.masked.get(&mask(&w, i)) else { continue };
            let mine = counts.get(&w[i]).copied().unwrap_or(0);
            if mine > 1 {
                continue;
            }
            let bare = |s: &str| s.chars().filter(|c| c.is_alphabetic()).collect::<String>();
            if let Some((other, n)) = counts.iter().filter(|(o, _)| bare(o) != bare(&w[i])).max_by_key(|(_, n)| **n) {
                let (a, b) = (bare(other), bare(&w[i]));
                // Elided and full forms of one word are a house-style matter, not a typo.
                let elided = a.len() + 1 == b.len() || b.len() + 1 == a.len() || other.contains('\'') && w[i].contains('\'');
                // Only a word the library uses once, where the other word is common ("serial" vs "setiap").
                let common = self.word_counts.get(&a).copied().unwrap_or(0);
                let rare = self.word_counts.get(&b).copied().unwrap_or(0);
                if *n >= 1 && !elided && rare <= 2 && common >= 5 * rare.max(1) && edit_distance(&a, &b) <= 2 && a.chars().count() >= 4 && b.chars().count() >= 4 {
                    out.push((toks[i].0, toks[i].1.to_owned(), keep_case(toks[i].1, other)));
                }
            }
        }
        out
    }
}

fn mask(w: &[String], i: usize) -> String {
    w.iter().enumerate().map(|(k, x)| if k == i { "\u{1}" } else { x.as_str() }).collect::<Vec<_>>().join(" ")
}

fn edit_distance(a: &str, b: &str) -> usize {
    let (a, b): (Vec<char>, Vec<char>) = (a.chars().collect(), b.chars().collect());
    let mut prev: Vec<usize> = (0..=b.len()).collect();
    for i in 1..=a.len() {
        let mut cur = vec![i; b.len() + 1];
        for j in 1..=b.len() {
            cur[j] = (prev[j] + 1).min(cur[j - 1] + 1).min(prev[j - 1] + usize::from(a[i - 1] != b[j - 1]));
        }
        prev = cur;
    }
    prev[b.len()]
}

// ----- scripture -----

/// How a scripture slide compares with the Bibles we have.
#[derive(Debug, Clone, serde::Serialize)]
pub enum Scripture {
    /// Word for word the text of this translation (after whitespace, line breaks and verse numbers).
    Exact(String),
    /// Close to this translation; `fixed` is the slide with that translation's wording, `diffs` the
    /// (slide, Bible) word groups that differ.
    Differs { bible: String, fixed: String, diffs: Vec<(String, String)> },
    /// Not close enough to any verse we have: another translation or not a verse.
    Unknown,
}

/// Compares the body of a scripture slide with the verses of `passages` in each Bible, literally.
/// Speaker labels ("Pemimpin:", "JEMAAT:") and a leading verse number are layout, not text.
pub fn scripture_check(body: &str, bibles: &[&crate::bible::Bible], passages: &[crate::bible::Passage]) -> Scripture {
    let slide = scripture_tokens(body);
    if slide.len() < 3 {
        return Scripture::Unknown;
    }
    let mut best: Option<(f64, String, Vec<String>, usize, usize, Vec<(String, String)>)> = None;
    for b in bibles {
        for p in passages {
            // The whole chapters around the reference: slides often carry the range's first verse only.
            let whole = crate::bible::Passage { book: p.book, start: (p.start.0, 1), end: (p.end.0, u32::MAX) };
            let text: Vec<String> = b.verses(&whole).iter().flat_map(|(_, _, t)| scripture_tokens(t)).collect();
            if text.is_empty() {
                continue;
            }
            let (cost, s, e, diffs) = align(&slide, &text);
            let score = cost as f64 / slide.len() as f64;
            if best.as_ref().is_none_or(|x| score < x.0 || score == x.0 && b.abbreviation == "TB") {
                best = Some((score, b.abbreviation.clone(), text, s, e, diffs));
            }
        }
    }
    match best {
        Some((0.0, abbr, ..)) => Scripture::Exact(abbr),
        Some((score, abbr, text, s, e, diffs)) if score <= 0.2 => Scripture::Differs { bible: abbr, fixed: join_tokens(&text[s..e]), diffs },
        _ => Scripture::Unknown,
    }
}

/// Slide text as compared with the Bible: verse numbers (alone or glued to a word) and speaker labels
/// are layout; TB writes its numbers as words.
fn scripture_tokens(t: &str) -> Vec<String> {
    let mut out = Vec::new();
    for line in t.lines() {
        let l = line.trim();
        let label = l.trim_end_matches(':').trim();
        if matches!(label.to_lowercase().as_str(), "pemimpin" | "jemaat" | "bersama" | "semua" | "pria" | "wanita" | "liturgis" | "pendeta") {
            continue;
        }
        let mut cur = String::new();
        // Verse numbers glued to the next word ("10Tidak") anywhere in the line are layout.
        let strip = |w: String| -> String {
            let d = w.chars().take_while(char::is_ascii_digit).count();
            if d > 0 && w.chars().nth(d).is_some_and(char::is_alphabetic) { w.chars().skip(d).collect() } else { w }
        };
        for c in l.chars() {
            if c.is_alphanumeric() || c == '-' || c == '\'' {
                cur.push(c);
            } else {
                if !cur.is_empty() {
                    out.push(strip(std::mem::take(&mut cur)));
                }
                if !c.is_whitespace() {
                    out.push(c.to_string());
                }
            }
        }
        if !cur.is_empty() {
            out.push(strip(cur));
        }
    }
    out.retain(|w| !w.chars().all(|c| c.is_ascii_digit()));
    out
}

fn join_tokens(t: &[String]) -> String {
    let mut s = String::new();
    for (i, w) in t.iter().enumerate() {
        let punct = w.chars().all(|c| !c.is_alphanumeric());
        let glue_after_open = i > 0 && matches!(t[i - 1].as_str(), "(" | "\"" | "--");
        if i > 0 && !(punct && !matches!(w.as_str(), "(" | "--")) && !glue_after_open {
            s.push(' ');
        }
        s.push_str(w);
    }
    s
}

/// Slide tokens aligned against a free stretch of Bible tokens (edit distance, free start and end in the
/// Bible). Returns cost, the Bible span and the differing groups.
fn align(slide: &[String], text: &[String]) -> (usize, usize, usize, Vec<(String, String)>) {
    let (n, m) = (slide.len(), text.len());
    let mut d = vec![vec![0usize; m + 1]; n + 1];
    for (i, row) in d.iter_mut().enumerate().skip(1) {
        row[0] = i;
    }
    for i in 1..=n {
        for j in 1..=m {
            let sub = d[i - 1][j - 1] + usize::from(slide[i - 1] != text[j - 1]);
            d[i][j] = sub.min(d[i - 1][j] + 1).min(d[i][j - 1] + 1);
        }
    }
    let (mut j, cost) = (0..=m).map(|j| (j, d[n][j])).min_by_key(|x| x.1).unwrap();
    let end = j;
    let mut i = n;
    let mut ops: Vec<(Option<usize>, Option<usize>)> = Vec::new();
    while i > 0 {
        if j > 0 && d[i][j] == d[i - 1][j - 1] + usize::from(slide[i - 1] != text[j - 1]) {
            ops.push((Some(i - 1), Some(j - 1)));
            i -= 1;
            j -= 1;
        } else if d[i][j] == d[i - 1][j] + 1 {
            ops.push((Some(i - 1), None));
            i -= 1;
        } else {
            ops.push((None, Some(j - 1)));
            j -= 1;
        }
    }
    ops.reverse();
    let mut diffs = Vec::new();
    let (mut a, mut b) = (Vec::new(), Vec::new());
    for (si, ti) in ops {
        let same = matches!((si, ti), (Some(x), Some(y)) if slide[x] == text[y]);
        if same {
            if !a.is_empty() || !b.is_empty() {
                diffs.push((a.join(" "), b.join(" ")));
                a.clear();
                b.clear();
            }
        } else {
            if let Some(x) = si {
                a.push(slide[x].clone());
            }
            if let Some(y) = ti {
                b.push(text[y].clone());
            }
        }
    }
    if !a.is_empty() || !b.is_empty() {
        diffs.push((a.join(" "), b.join(" ")));
    }
    (cost, j, end, diffs)
}


#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::OnceLock;

    fn house() -> &'static House {
        static H: OnceLock<House> = OnceLock::new();
        H.get_or_init(|| House::load(&std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("../data")).expect("data/spelling"))
    }

    fn fix(text: &str, kind: Kind) -> String {
        house().correct(text, kind, &Context::default()).text
    }

    fn held(text: &str, kind: Kind) -> Vec<(String, String, String)> {
        house().correct(text, kind, &Context::default()).held.into_iter().map(|c| (c.rule, c.before, c.after)).collect()
    }

    // Cases are lines from the church's library (short excerpts).

    #[test]
    fn god_pronouns_take_the_church_form() {
        assert_eq!(fix("Indah rencanaMu Tuhan", Kind::Lyric), "Indah rencana-Mu Tuhan");
        assert_eq!(fix("DitunjukkanNya kasih setiaNya", Kind::Lyric), "Ditunjukkan-Nya kasih setia-Nya");
        assert_eq!(fix("yang hidupnya berkenan kepada-MU", Kind::Lyric), "Yang hidupnya berkenan kepada-Mu");
        // lowercase after a hyphen: God, or a slip for "memanggilmu"; only suggested
        assert_eq!(fix("yang memanggil-mu", Kind::Lyric), "Yang memanggil-mu");
        assert!(held("yang memanggil-mu", Kind::Lyric).iter().any(|h| h.0 == "god.lowercase" && h.2 == "memanggil-Mu"));
    }

    /// Churches abroad sing in their own language: no hint, no capital, no other space or mark.
    #[test]
    fn songs_in_another_language_are_left_alone() {
        for song in [
            "Santo, santo, santo, Señor omnipotente\nSiempre el labio mío loores te dará\ncantad alegres a Dios",
            "Castelo forte é nosso Deus\nespada e bom escudo\nDeus de amor, eu te adoro",
            "Ein feste Burg ist unser Gott\nHerr, wir preisen deine Stärke\nwir loben dich",
            "Minuit, chrétiens !\nC'est l'heure solennelle\nQu'il est grand ton amour\u{202F}!",
            "Tu scendi dalle stelle, o Re del cielo\ndi te ha sete l'anima mia",
            "Bwana Mungu nashangaa kabisa\nyesu kwetu ni rafiki",
            "Тихая ночь, дивная ночь\nсвят, свят, свят Господь",
            "나 같은 죄인 살리신\n주 은혜 놀라워",
            "यीशु मसीह मेरा\nक्\u{200d}षमा",
            "خدا را می\u{200c}پرستیم",
            "Đêm thánh vô cùng\nChúa ở cùng con",
        ] {
            for kind in [Kind::Lyric, Kind::Other] {
                assert_eq!(house().findings(song, kind, &Context::default()), [], "{song}");
            }
            // Also one slide at a time, when the song is known.
            for line in song.lines() {
                let cx = Context { song: Some(house().song([song])), ..Default::default() };
                assert_eq!(house().findings(line, Kind::Lyric, &cx), [], "{line}");
            }
        }
        // A misspelled line of an Indonesian song is still Indonesian, also beside a translation.
        let song = "Tuhan Yesus baik\nkasihNya besar\nGod is good\nYeus baek";
        assert_eq!(house().song([song]), Lang::Indonesian);
        assert!(!house().findings("Yeus baek", Kind::Lyric, &Context { song: Some(Lang::Indonesian), ..Default::default() }).is_empty());
        assert_eq!(house().song(["Amazing grace, how sweet the sound", "12345", ""]), Lang::English);
    }

    #[test]
    fn di_and_ke_as_prepositions_are_written_apart() {
        assert_eq!(fix("Haleluya! Maut dimana sengatmu?", Kind::Lyric), "Haleluya! Maut di mana sengatmu?");
        assert_eq!(fix("Kau buatku hidup dihadapanMu", Kind::Lyric), "Kau buatku hidup di hadapan-Mu");
        assert_eq!(fix("Disitu tanganMu bekerja", Kind::Lyric), "Di situ tangan-Mu bekerja");
        assert_eq!(fix("Kemanapun ku bawa", Kind::Lyric), "Ke mana pun ku bawa");
        assert_eq!(fix("berlaku untuk jemaat usia 60 tahun keatas", Kind::Other), "berlaku untuk jemaat usia 60 tahun ke atas");
        assert_eq!(fix("dikalvari", Kind::Lyric), "Di Kalvari");
        // real words stay: dibalik (turned over), keluar (go out), diam, dian, dikau
        assert_eq!(fix("Ia keluar dari rumah, diam dan dikau", Kind::Other), "Ia keluar dari rumah, diam dan dikau");
        assert_eq!(fix("Disalib gantikanku", Kind::Lyric), "Disalib gantikanku");
    }

    #[test]
    fn di_as_prefix_is_joined() {
        assert_eq!(fix("Rajaku di tinggikan", Kind::Lyric), "Rajaku ditinggikan");
        assert_eq!(fix("Outing usinda akan di adakan pada", Kind::Other), "Outing usinda akan diadakan pada");
        // owner, 2026-12-11: a verb root joins by itself (menyiksa and disiksa are attested)
        assert_eq!(fix("Dia di siksa", Kind::Lyric), "Dia disiksa");
        assert_eq!(fix("Hanya Dia layak di puji", Kind::Lyric), "Hanya Dia layak dipuji");
        assert_eq!(fix("Dia di sesah, walau tak salah", Kind::Lyric), "Dia disesah, walau tak salah");
        assert_eq!(fix("AKU DI ANGKAT JADI ANAKNYA", Kind::Lyric), "AKU DIANGKAT JADI ANAKNYA");
        assert_eq!(fix("Dari Allah di b'ri Almasih", Kind::Lyric), "Dari Allah dib’ri Almasih");
        // a chain: the elision gets its apostrophe, then the di- rule joins ("Natal yang Indah")
        assert_eq!(fix("di brikan-nya bagi kita", Kind::Lyric), "Dib’rikan-nya bagi kita");
        assert!(held("di brikan-nya bagi kita", Kind::Lyric).iter().any(|h| h.0 == "god.lowercase" && h.2 == "Dib’rikan-Nya"));
        assert_eq!(fix("Ku mau sperti-Mu Yesus, untuk slama-lamanya", Kind::Lyric), "Ku mau s’perti-Mu Yesus, untuk s’lama-lamanya");
        // places, times, names and possessed nouns keep the preposition
        for line in [
            "Sampai Dia mati di salib",
            "Berjalan di jalan-Mu",
            "Di tempat Maha tinggi",
            "Duduk di sisiku",
            "Bersinar di Kalvari",
            "Nyanyianku di gelap malam",
            "Ku berharap di keg'lapan",
            "di tangan-Mu",
            "Tenang di badai",
            "Di suka dukaku",
            "Bukan di kuat gagahku",
            "di minggu ini",
        ] {
            let all = house().findings(line, Kind::Lyric, &Context::default());
            assert!(all.iter().all(|h| !h.rule.contains("di.join")), "{line}: {all:?}");
        }
    }

    #[test]
    fn passive_endings_are_repaired_together_without_swallowing_a_place_or_a_pause() {
        for (before, after) in [
            ("di bangkit kan", "Dibangkitkan"),
            ("di bebaskan", "Dibebaskan"),
            ("Aku di bebaskan, di bangkit kan", "Aku dibebaskan, dibangkitkan"),
            ("Di Bebaskan dan Di Bangkit Kan", "Dibebaskan dan Dibangkitkan"),
            ("DI BANGKIT KAN", "DIBANGKITKAN"),
            ("Di bebas kan oleh kasih Mu", "Dibebaskan oleh kasih-Mu"),
            ("Dibangkit kan dan di pulih kan", "Dibangkitkan dan dipulihkan"),
            ("Di\u{a0}bangkit\tkan", "Dibangkitkan"),
            ("Di sembuh kan, di selamat kan", "Disembuhkan, diselamatkan"),
            ("Telah di bebas kan-Nya", "Telah dibebaskan-Nya"),
            ("Aku di ampun i", "Aku diampuni"),
        ] {
            let actual = fix(before, Kind::Lyric);
            assert_eq!(actual, after, "{before}");
            assert_eq!(fix(&actual, Kind::Lyric), actual, "second run: {before}");
        }
        for line in ["Di rumah kan", "Di salib kan", "Di taman kan", "Di tangan-Mu", "Di Kalvari", "Di jalan kan",
            "Aku di bangkit, kan", "Aku di bangkit ’kan", "Aku di bangkit\nKan"] {
            assert_eq!(fix(line, Kind::Lyric), line);
        }
        let mut h = House::load(&std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("../data")).unwrap();
        h.learn(["di bebaskan"; 6]);
        assert_eq!(h.correct("Aku di bebaskan", Kind::Lyric, &Context::default()).text, "Aku dibebaskan");
    }

    #[test]
    fn elisions_are_kept_and_repaired() {
        assert_eq!(fix("Ku mau s'mua", Kind::Lyric), "Ku mau s’mua");
        assert_eq!(fix("Ku mau sm'ua", Kind::Lyric), "Ku mau s’mua");
        assert_eq!(fix("Dia Br'i kasih", Kind::Lyric), "Dia B’ri kasih");
        assert_eq!(fix("Ke sana tlah diprintahkan Tuhan", Kind::Lyric), "Ke sana t’lah dip’rintahkan Tuhan");
        assert_eq!(fix("Untuk s’lamanya ‘ku kan muliakan-Mu", Kind::Lyric), "Untuk s’lamanya ’ku kan muliakan-Mu");
        // owner, 2026-12-11: every line starts with a capital, after an elision mark too
        assert_eq!(fix("'ku pasti menang", Kind::Lyric), "’Ku pasti menang");
        assert_eq!(house().elision_full("k'rna").as_deref(), Some("karena"));
    }

    #[test]
    fn capitals_and_caps_lock() {
        assert_eq!(fix("pujilah TUhan", Kind::Lyric), "Pujilah Tuhan");
        assert_eq!(fix("patut dipujI", Kind::Lyric), "Patut dipuji");
        assert_eq!(fix("Berkat yesus, raja natal", Kind::Lyric), "Berkat Yesus, raja Natal");
        // TB writes "allah" for other gods: never touched; TUHAN in capitals is TB's
        assert_eq!(fix("allah lain dan TUHAN", Kind::Other), "allah lain dan TUHAN");
        assert!(held("Ku telah mati dan tinggalkan\nCARA hidupku yg lama", Kind::Lyric).iter().any(|h| h.0 == "caps.word"));
    }

    #[test]
    fn typography() {
        assert_eq!(fix(" Facing a task unfinished \n(Menghadapi tugas)", Kind::Lyric), "Facing a task unfinished\n(Menghadapi tugas)");
        assert_eq!(fix("Free ( Tidak ada biaya,hanya untuk jemaat )", Kind::Other), "Free (Tidak ada biaya, hanya untuk jemaat)");
        assert_eq!(fix("5.Memberikan persembahan", Kind::Other), "5. Memberikan persembahan");
        assert_eq!(fix("Biaya 150ribu atau 200rb", Kind::Other), "Biaya 150 ribu atau 200 ribu");
        assert_eq!(fix("kasih\u{200B}Mu \"Salibkan Dia!\"", Kind::Lyric), "Kasih-Mu “Salibkan Dia!”");
        assert_eq!(fix("”Salam, hai engkau", Kind::Other), "“Salam, hai engkau");
        assert_eq!(fix("GKBJ Taman Kencana - melalui kesetiaan", Kind::Other), "GKBJ Taman Kencana—melalui kesetiaan");
        assert_eq!(fix("Halleluya... Amin....", Kind::Other), "Halleluya… Amin….");
        assert_eq!(fix("Haleluya !", Kind::Lyric), "Haleluya!");
        assert_eq!(fix("Glo ... ria", Kind::Lyric), "Glo … ria");
    }

    #[test]
    fn words_and_approved_corrections() {
        assert_eq!(fix("(Biarlah serial hati menyiapkan tempat bagi-Nya)", Kind::Lyric), "(Biarlah setiap hati menyiapkan tempat bagi-Nya)");
        assert_eq!(fix("Dia berserta kita, Mujikzat", Kind::Lyric), "Dia beserta kita, Mukjizat");
        assert_eq!(fix("Sujud di depan tahta-Mu", Kind::Lyric), "Sujud di depan takhta-Mu");
        assert_eq!(fix("JEMAAT DIPERSILAHKAN UNTUK SAAT TEDUH", Kind::Other), "JEMAAT DIPERSILAKAN UNTUK SAAT TEDUH");
        assert_eq!(fix("hidupku yg lama", Kind::Lyric), "Hidupku yang lama");
        // owner, 2026-12-11: KBBI's form outside scripture unless the song's reference says otherwise
        assert_eq!(fix("Bapa di sorga, mujizat-Mu", Kind::Lyric), "Bapa di surga, mukjizat-Mu");
        assert_eq!(fix("Dia lah Raja", Kind::Lyric), "Dialah Raja");
    }

    #[test]
    fn english_and_scripture_get_their_own_path() {
        // no Indonesian word rules on English lines
        assert_eq!(fix("I raise a hallelujah dimana", Kind::Lyric), "I raise a hallelujah dimana");
        // scripture keeps TB's spelling (kemegahannyapun, --) and only loses stray spaces
        assert_eq!(fix("Salomo dalam segala kemegahannyapun --firman TUHAN-- ", Kind::Scripture), "Salomo dalam segala kemegahannyapun --firman TUHAN--");
    }

    #[test]
    fn pinyin_lines_are_left_alone() {
        assert!(pinyin("shengming") && pinyin("xiang") && pinyin("zhufu") && pinyin("yiqi"));
        assert!(!pinyin("kasih") && !pinyin("bersama") && !pinyin("hidupku"));
        assert_eq!(house().lang("wo men yiqi xiang shijie huo chu ai"), Lang::Foreign);
        assert_eq!(house().lang("yang ada di kota Pangkal Pinang, yang belum percaya disana"), Lang::Indonesian);
    }

    #[test]
    fn pronoun_swaps_in_verified_songs_are_caught() {
        assert_eq!(pronoun_swaps("Sangat besar anug'rah-Mu", "Sangat besar anug'rahku"), vec![("anug'rah-Mu".to_owned(), "anug'rahku".to_owned())]);
        assert_eq!(pronoun_swaps("Dia baik bagiku", "Dia baik bagimu"), vec![("bagiku".to_owned(), "bagimu".to_owned())]);
        assert_eq!(pronoun_swaps("Hanya Dia layak", "Hanya dia layak"), vec![("Dia".to_owned(), "dia".to_owned())]);
        // the church form for the same pronoun is no swap; other edits are none of its business
        assert!(pronoun_swaps("kasihMu besar", "kasih-Mu besar").is_empty());
        assert!(pronoun_swaps("Ku mau s'mua", "Aku mau semua").is_empty());
    }

    #[test]
    fn ku_and_kau_before_a_verb() {
        // EYD and the owner: bound ku-/kau- join a -kan/-i verb by themselves (111 of 111 right)
        assert_eq!(fix("Kau berikan hidup yang baru", Kind::Lyric), "Kauberikan hidup yang baru");
        assert_eq!(fix("DALAM-MU KU TEMUKAN SUKACITA", Kind::Lyric), "DALAM-MU KUTEMUKAN SUKACITA");
        // a bare root is only suggested (72 % right): "Kau tetap", "ku jadi" are no bound forms
        assert!(held("Kau tebus kami", Kind::Lyric).iter().any(|h| h.0 == "proclitic.join.root" && h.2 == "Kautebus"));
        // the free pronoun stays: Kau setia, ku tak, ku menanti, 'ku with an apostrophe
        for line in ["Dalam gelap Kau setia", "Ku tak dapat lupakan", "Ku menanti-Mu", "Di salib 'ku melihat", "Kau rela disiksa"] {
            let all = house().findings(line, Kind::Lyric, &Context::default());
            assert!(all.iter().all(|h| !h.rule.contains("proclitic")), "{line}");
        }
        // lowercase "kau" for God: a suggestion, the lyric reference decides
        assert!(held("Ku ingin kau Tuhan", Kind::Lyric).iter().any(|h| h.0 == "god.kau" && h.2 == "Kau"));
    }

    #[test]
    fn house_phrases_and_reference_lines() {
        assert_eq!(fix("Di tempat Maha tinggi", Kind::Lyric), "Di tempat Mahatinggi");
        assert_eq!(fix("tri tunggal yang kudus", Kind::Lyric), "Tritunggal yang kudus");
        assert_eq!(fix("yesaya 9:1-6 tb", Kind::Scripture), "Yesaya 9:1-6 TB");
        assert_eq!(fix("di tempat\u{2005}ini", Kind::Lyric), "Di tempat ini");
        assert_eq!(fix("Ku slalu memuji Dia", Kind::Lyric), "Ku s’lalu memuji Dia");
    }

    #[test]
    fn lyric_elision_and_reviewed_phrasing_are_idempotent() {
        let before = "Kau layakkanku tuk terima\nSiapakah aku Kau jadikan aku\nYang paling berharga yang paling mulia";
        let after = "Kau layakkanku ’tuk terima\nSiapakah aku, Kaujadikan aku\nYang paling berharga, yang paling mulia";
        assert_eq!(fix(before, Kind::Lyric), after);
        assert_eq!(fix(after, Kind::Lyric), after);
        assert_eq!(fix("Kau layakkanku 'tuk terima", Kind::Lyric), "Kau layakkanku ’tuk terima");
        assert_eq!(fix("Anugrah kasih dan keslamatan", Kind::Lyric), "Anugerah, kasih, dan keselamatan");
    }

    #[test]
    fn lyric_patterns_generalize_without_reinterpreting_sapaan_or_word_groups() {
        assert_eq!(fix("Ku datang tuk bersyukur", Kind::Lyric), "Ku datang ’tuk bersyukur");
        assert_eq!(fix("Yang paling setia yang paling tulus", Kind::Lyric), "Yang paling setia, yang paling tulus");
        assert_eq!(fix("Yang lebih dekat, yang lebih erat yang lebih kuat", Kind::Lyric), "Yang lebih dekat, yang lebih erat, yang lebih kuat");
        assert_eq!(fix("Damai, sukacita dan pengharapan", Kind::Lyric), "Damai, sukacita, dan pengharapan");
        for line in [
            "Kasih setia dan kebaikan",
            "Tuhan, puji dan sembah",
            "Lihat, patung dan lukisan",
            "Damai, sukacita, dan pengharapan",
        ] {
            assert_eq!(fix(line, Kind::Lyric), line);
        }
        assert_eq!(fix("Damai, sukacita dan pengharapan", Kind::Other), "Damai, sukacita dan pengharapan");
    }

    #[test]
    fn undo_is_a_rejection() {
        let h = house();
        let out = h.correct("Rajaku di tinggikan, kasihMu", Kind::Lyric, &Context::default());
        assert_eq!(out.text, "Rajaku ditinggikan, kasih-Mu");
        // the operator undoes the hyphen: the next pass leaves it alone
        let undone = [("god.hyphen".to_owned(), "kasihMu".to_owned())];
        let again = h.correct("Rajaku di tinggikan, kasihMu", Kind::Lyric, &Context { rejected: &undone, ..Default::default() });
        assert_eq!(again.text, "Rajaku ditinggikan, kasihMu");
        assert_eq!(apply("abc", &[Change { rule: "x".into(), at: 1, before: "b".into(), after: "B".into(), auto: true }]), "aBc");
    }

    #[test]
    fn library_lines_catch_real_word_typos() {
        let mut ix = LineIndex::default();
        ix.add("(Biarlah setiap hati menyiapkan tempat bagi-Nya)");
        // "setiap" is common in the library; "serial" appears once
        ix.add("Di setiap langkahku\nSetiap hari kasih-Nya\nsetiap saat\nsetiap waktu");
        ix.add("(Biarlah serial hati menyiapkan tempat bagi-Nya)");
        assert!(ix.odd_words("(Biarlah setiap hati menyiapkan tempat bagi-Nya)").is_empty());
        let odd = ix.odd_words("(Biarlah serial hati menyiapkan tempat bagi-Nya)");
        assert_eq!(odd, vec![(9, "serial".to_owned(), "setiap".to_owned())]);
    }

    #[test]
    fn scripture_is_compared_literally() {
        let tb: crate::bible::Bible = serde_json::from_str(&std::fs::read_to_string(std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/data/bible-id.json")).unwrap()).unwrap();
        let p = crate::bible::parse_reference("Roma 5:8").unwrap();
        let exact = "Allah menunjukkan kasih-Nya kepada kita: Kristus mati untuk kita ketika kita masih jauh dari-Nya.";
        assert!(matches!(scripture_check(exact, &[&tb], &p), Scripture::Exact(ref b) if b == "UJI"));
        let typo = "Allah menunjukan kasih-Nya kepada kita: Kristus mati untuk kita ketika kita masih jauh dari-Nya.";
        match scripture_check(typo, &[&tb], &p) {
            Scripture::Differs { bible, fixed, diffs } => {
                assert_eq!(bible, "UJI");
                assert_eq!(fixed, exact);
                assert_eq!(diffs, vec![("menunjukan".to_owned(), "menunjukkan".to_owned())]);
            }
            other => panic!("{other:?}"),
        }
    }
}
