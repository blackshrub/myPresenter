//! A checker for the writing rules the help text follows: ASD-STE100 Simplified Technical English,
//! Issue 9 (January 2025) for English, and our Indonesian adaptation of the same rules
//! (docs/guide/ste-id.md). It reads markdown: numbered and bulleted lists, paragraphs, **bold** UI
//! names. Rule numbers are STE's (summaries: simplified-english.co.uk/rules-ste9.html).
//!
//! What it checks, each a hard rule (a page or an answer with an issue does not comply):
//! - 5.1 / 6: procedural sentences of 20 words or fewer, descriptive ones of 25 or fewer. A word
//!   counts as STE counts it: hyphenated words, key names (Ctrl+Shift+N) and text in parentheses are
//!   one word each (8.5, 8.7).
//! - 5.2: one instruction in each sentence.
//! - 4.3: steps in numbered lists, never two instructions in one paragraph.
//! - 3.6: active voice in procedures (Indonesian: no di- passive in an instruction).
//! - 1.1: words STE does not approve, with the approved word (a few, checked against the STE
//!   dictionary), and words the app's glossary rules out (docs/ui/copy.md).
//! - 1.11 / 9.4: a UI name in bold must be what the app shows (ui/lib/l10n/app_<lang>.arb).
//! - 9.3: no phrasal verbs (English).
//! - 6: paragraphs of six sentences or fewer.
//!
//! Text in quotation marks, backticks and bold is the app's or the church's own words: it counts
//! as one word and is not checked for verbs.

use std::collections::HashSet;
use std::sync::OnceLock;

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Lang {
    En,
    Id,
}

impl Lang {
    pub fn code(self) -> &'static str {
        match self {
            Lang::En => "en",
            Lang::Id => "id",
        }
    }
}

#[derive(Debug, Clone, PartialEq)]
pub struct Issue {
    pub rule: &'static str,
    /// The sentence or term, shortened.
    pub text: String,
}

impl std::fmt::Display for Issue {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "{}: {}", self.rule, self.text)
    }
}

pub const PROCEDURAL_MAX: usize = 20;
pub const DESCRIPTIVE_MAX: usize = 25;
pub const PARAGRAPH_MAX: usize = 6;

/// Instruction verbs as an imperative starts with them.
const VERBS_EN: &[&str] = &[
    "press",
    "click",
    "double-click",
    "right-click",
    "open",
    "choose",
    "select",
    "type",
    "drag",
    "hold",
    "use",
    "set",
    "put",
    "find",
    "check",
    "close",
    "start",
    "stop",
    "wait",
    "add",
    "remove",
    "move",
    "make",
    "give",
    "keep",
    "read",
    "ask",
    "look",
    "show",
    "clear",
    "send",
    "write",
    "change",
    "turn",
    "pick",
    "switch",
    "go",
    "paste",
    "copy",
    "save",
    "enter",
    "do",
    "let",
    "tell",
    "call",
    "restart",
    "reset",
    "play",
    "pause",
    "accept",
    "undo",
    "approve",
    "cancel",
    "run",
    "fix",
    "replace",
    "rename",
    "delete",
    "drop",
    "scroll",
    "connect",
    "plug",
    "install",
    "search",
    "edit",
    "come",
    "bring",
    "find",
    "see",
    "try",
    "listen",
];
const VERBS_ID: &[&str] = &[
    "tekan",
    "klik",
    "buka",
    "pilih",
    "ketik",
    "seret",
    "tahan",
    "pakai",
    "gunakan",
    "atur",
    "taruh",
    "cari",
    "periksa",
    "tutup",
    "mulai",
    "hentikan",
    "tunggu",
    "tambahkan",
    "hapus",
    "pindahkan",
    "buat",
    "berikan",
    "simpan",
    "baca",
    "tanyakan",
    "lihat",
    "tampilkan",
    "kosongkan",
    "kirim",
    "tulis",
    "ganti",
    "ubah",
    "isi",
    "salin",
    "tempel",
    "masukkan",
    "jalankan",
    "batalkan",
    "urungkan",
    "siapkan",
    "putar",
    "geser",
    "arahkan",
    "kembalikan",
    "sambungkan",
    "colokkan",
    "pasang",
    "matikan",
    "nyalakan",
    "terima",
    "sunting",
    "minta",
    "hubungi",
    "coba",
    "dengarkan",
    "pastikan",
    "aktifkan",
    "beri",
    "letakkan",
    "kembali",
    "perbaiki",
    "lewati",
];
const AND_EN: &[&str] = &["and", "then", "or", "also"];
const AND_ID: &[&str] = &["dan", "lalu", "kemudian", "atau", "serta", "juga"];

/// Words STE does not approve, with the approved one (STE dictionary entries; the glossary's).
const UNAPPROVED_EN: &[(&str, &str)] = &[
    ("utilize", "use"),
    ("utilise", "use"),
    ("ensure", "make sure"),
    ("prior to", "before"),
    ("via", "through"),
    ("commence", "start"),
    ("setlist", "rundown"),
    ("playlist", "rundown"), // layout v2: the owner's word for the service order
    ("in order to", "to"),
];
const UNAPPROVED_ID: &[(&str, &str)] = &[
    ("hapus semua", "Kosongkan semua"),
    ("hapus slide", "kosongkan slide"),
    ("hapus layar", "kosongkan layar"),
    ("bersihkan layar", "kosongkan layar"),
    ("setlist", "rundown"),
    ("daftar putar", "rundown"),
    ("playlist", "rundown"),
    ("pratinjau berikut", "Berikut"),
];

/// Phrasal verbs (9.3) as they appear in help text: verb forms and their particle.
const PHRASAL_EN: &[(&str, &str)] = &[
    ("set", "up"),
    ("turn", "on"),
    ("turn", "off"),
    ("turns", "on"),
    ("turns", "off"),
    ("switch", "on"),
    ("switch", "off"),
    ("go", "back"),
    ("goes", "back"),
    ("come", "back"),
    ("comes", "back"),
    ("bring", "back"),
    ("brings", "back"),
    ("put", "back"),
    ("puts", "back"),
    ("give", "back"),
    ("gives", "back"),
    ("pick", "up"),
    ("find", "out"),
    ("look", "up"),
    ("fill", "in"),
    ("log", "in"),
    ("shut", "down"),
    ("carry", "out"),
    ("start", "up"),
    ("take", "out"),
    ("figure", "out"),
    ("point", "out"),
];

const BE_EN: &[&str] = &[
    "is", "are", "was", "were", "be", "been", "being", "get", "gets", "got",
];
const PARTICIPLES_EN: &[&str] = &[
    "shown", "done", "made", "sent", "set", "put", "given", "kept", "taken", "written", "chosen",
    "seen", "known", "found", "held", "run", "cut", "shut", "hidden", "read", "brought", "left",
    "lost",
];
/// Words that start with "di" and are no passive verb.
const NOT_PASSIVE_ID: &[&str] = &[
    "dia",
    "diam",
    "diri",
    "dirinya",
    "dinding",
    "digital",
    "dialog",
    "dinamis",
    "direktori",
    "disk",
    "diagram",
    "dimensi",
    "dini",
    "dinas",
    "diet",
    "diskon",
    "display",
    "direksi",
    "diantara",
    "dimana",
    "disko",
];

/// The UI names the app shows, per language (from the l10n files the app is built with).
pub struct Vocabulary {
    en: HashSet<String>,
    id: HashSet<String>,
}

const ARB_EN: &str = include_str!("../../../ui/lib/l10n/app_en.arb");
const ARB_ID: &str = include_str!("../../../ui/lib/l10n/app_id.arb");
/// The backgrounds, with the names of their styles, symbols and settings as [Indonesian, English].
const CATALOGUE: &str = include_str!("../../../ui/assets/backgrounds/catalog.json");

/// Names the app shows that are not strings of their own: tally tags, keys and outputs.
const EXTRA: &[&str] = &[
    "LIVE",
    "NEXT",
    "BERIKUT",
    "Screen",
    "Broadcast",
    "BG Only",
    "Stage Screen",
    "myPresenter",
];

impl Vocabulary {
    /// The app's vocabulary, read once.
    pub fn app() -> &'static Vocabulary {
        static V: OnceLock<Vocabulary> = OnceLock::new();
        V.get_or_init(|| {
            let mut v = Vocabulary {
                en: names(ARB_EN),
                id: names(ARB_ID),
            };
            v.add(&serde_json::from_str(CATALOGUE).expect("the catalogue is JSON"));
            v
        })
    }

    fn add(&mut self, catalogue: &serde_json::Value) {
        if let Some([serde_json::Value::String(id), serde_json::Value::String(en)]) =
            catalogue.get("name").and_then(|n| n.as_array()).map(Vec::as_slice)
        {
            self.id.insert(normalize(id));
            self.en.insert(normalize(en));
        }
        match catalogue {
            serde_json::Value::Object(o) => o.values().for_each(|v| self.add(v)),
            serde_json::Value::Array(a) => a.iter().for_each(|v| self.add(v)),
            _ => {}
        }
    }

    pub fn knows(&self, lang: Lang, term: &str) -> bool {
        let t = normalize(term);
        let set = match lang {
            Lang::En => &self.en,
            Lang::Id => &self.id,
        };
        set.contains(&t) || EXTRA.iter().any(|e| normalize(e) == t)
    }

    /// Short names (labels, buttons, tabs) for the assistant's instructions, sorted.
    pub fn labels(&self, lang: Lang) -> Vec<String> {
        let arb = match lang {
            Lang::En => ARB_EN,
            Lang::Id => ARB_ID,
        };
        let map: serde_json::Map<String, serde_json::Value> =
            serde_json::from_str(arb).unwrap_or_default();
        let mut out: Vec<String> = map
            .iter()
            .filter(|(k, _)| !k.starts_with('@'))
            .filter_map(|(_, v)| v.as_str())
            .filter(|v| !v.contains('{') && v.split_whitespace().count() <= 4 && !v.ends_with('.'))
            .map(str::to_owned)
            .collect();
        out.sort();
        out.dedup();
        out
    }
}

fn names(arb: &str) -> HashSet<String> {
    let map: serde_json::Map<String, serde_json::Value> =
        serde_json::from_str(arb).expect("an arb file is JSON");
    let mut out = HashSet::new();
    for (k, v) in &map {
        let Some(v) = v.as_str() else { continue };
        if k.starts_with('@') {
            continue;
        }
        // "Remove {name}" -> "remove"; "Play earlier (Alt+←)" -> also "play earlier"
        let plain: String = strip_braces(v);
        for part in [plain.as_str(), plain.split(" (").next().unwrap_or("")] {
            let n = normalize(part);
            if !n.is_empty() {
                out.insert(n);
            }
        }
    }
    out
}

/// Placeholders and ICU plurals out: "{n, plural, =1{1 slide} other{{n} slides}}" -> "1 slide".
fn strip_braces(v: &str) -> String {
    if let Some(i) = v.find("=1{") {
        let rest = &v[i + 3..];
        return strip_braces(&rest[..rest.find('}').unwrap_or(rest.len())]);
    }
    let mut out = String::new();
    let mut depth = 0;
    for c in v.chars() {
        match c {
            '{' => depth += 1,
            '}' => depth -= 1,
            _ if depth == 0 => out.push(c),
            _ => {}
        }
    }
    out
}

fn normalize(s: &str) -> String {
    let s = s.trim().trim_end_matches(['.', ':', ',', ';', '…']).trim();
    // a key cap after a name: "Clear all (F1)", "Back to Show (Ctrl+1)"
    let s = match s.rfind(" (") {
        Some(i) if s.ends_with(')') => &s[..i],
        _ => s,
    };
    s.split_whitespace()
        .collect::<Vec<_>>()
        .join(" ")
        .to_lowercase()
}

/// The language of a question or an answer: Indonesian when its common words outnumber English ones.
pub fn detect(text: &str, default: Lang) -> Lang {
    const ID: &[&str] = &[
        "yang",
        "di",
        "ke",
        "dan",
        "tidak",
        "ini",
        "itu",
        "bagaimana",
        "apa",
        "saya",
        "untuk",
        "dengan",
        "cara",
        "kenapa",
        "mengapa",
        "bisa",
        "tekan",
        "lagu",
        "layar",
        "kok",
        "gimana",
        "dari",
        "ada",
        "sudah",
        "belum",
        "mau",
        "ganti",
        "masukkan",
        "perbaiki",
        "setelah",
        "tidak",
        "muncul",
        "suara",
    ];
    const EN: &[&str] = &[
        "the", "how", "do", "i", "to", "is", "what", "why", "can", "a", "my", "it", "on", "of",
        "and", "does", "not", "with", "screen", "press",
    ];
    let words: Vec<String> = text
        .split(|c: char| !c.is_alphanumeric())
        .map(str::to_lowercase)
        .collect();
    let id = words.iter().filter(|w| ID.contains(&w.as_str())).count();
    let en = words.iter().filter(|w| EN.contains(&w.as_str())).count();
    match id.cmp(&en) {
        std::cmp::Ordering::Greater => Lang::Id,
        std::cmp::Ordering::Less => Lang::En,
        std::cmp::Ordering::Equal => default,
    }
}

#[derive(PartialEq)]
enum Block {
    Numbered,
    Bullet,
    Paragraph,
}

/// Checks markdown text against the rules; no issues means it complies.
pub fn check(text: &str, lang: Lang, vocab: &Vocabulary) -> Vec<Issue> {
    let mut issues = Vec::new();
    for (kind, block) in blocks(text) {
        let masked = mask(&block, lang, vocab, &mut issues);
        unapproved(&masked, lang, &mut issues);
        let sentences = sentences(&masked);
        let mut procedural = 0;
        for s in &sentences {
            let tokens = words(s);
            if tokens.is_empty() {
                continue;
            }
            let proc = kind == Block::Numbered || instructions(&tokens, lang) > 0;
            procedural += usize::from(proc && kind == Block::Paragraph);
            let (n, max) = (
                tokens.len(),
                if proc {
                    PROCEDURAL_MAX
                } else {
                    DESCRIPTIVE_MAX
                },
            );
            if n > max {
                let rule = if proc {
                    "5.1 procedural sentence over 20 words"
                } else {
                    "6 descriptive sentence over 25 words"
                };
                issues.push(Issue {
                    rule,
                    text: format!("{n} words: {}", short(s)),
                });
            }
            // a descriptive sentence has no instruction ("Undo restores the last clear, look change …")
            if proc && instructions(&tokens, lang) > 1 {
                issues.push(Issue {
                    rule: "5.2 more than one instruction",
                    text: short(s),
                });
            }
            if proc && passive(&tokens, lang) {
                issues.push(Issue {
                    rule: "3.6 passive voice in a procedure",
                    text: short(s),
                });
            }
            if lang == Lang::En {
                phrasal(&tokens, &mut issues, s);
            }
        }
        if kind == Block::Paragraph && procedural > 1 {
            issues.push(Issue {
                rule: "4.3 steps without numbers",
                text: short(&block),
            });
        }
        if kind == Block::Paragraph && sentences.len() > PARAGRAPH_MAX {
            issues.push(Issue {
                rule: "6 paragraph over six sentences",
                text: short(&block),
            });
        }
    }
    issues
}

/// Lists and paragraphs, with headings, comments, code and tables left out.
fn blocks(text: &str) -> Vec<(Block, String)> {
    let mut out: Vec<(Block, String)> = Vec::new();
    let (mut comment, mut code, mut open) = (false, false, false);
    for line in text.lines() {
        let l = line.trim();
        if comment {
            comment = !l.contains("-->");
            continue;
        }
        if l.starts_with("<!--") {
            comment = !l.contains("-->");
            open = false;
            continue;
        }
        if l.starts_with("```") {
            code = !code;
            open = false;
            continue;
        }
        if code || l.is_empty() || l.starts_with('#') || l.starts_with('|') || l.starts_with('>') {
            open = false;
            continue;
        }
        let numbered = l
            .split_once(". ")
            .filter(|(n, _)| !n.is_empty() && n.chars().all(|c| c.is_ascii_digit()));
        if let Some((_, rest)) = numbered {
            out.push((Block::Numbered, rest.to_owned()));
        } else if let Some(rest) = l.strip_prefix("- ").or_else(|| l.strip_prefix("* ")) {
            out.push((Block::Bullet, rest.to_owned()));
        } else if open && let Some(last) = out.last_mut() {
            last.1.push(' ');
            last.1.push_str(l);
            continue;
        } else {
            out.push((Block::Paragraph, l.to_owned()));
        }
        open = true;
    }
    out
}

/// Bold, quoted and parenthesized text becomes one placeholder word; bold UI names are checked
/// against the vocabulary first.
fn mask(block: &str, lang: Lang, vocab: &Vocabulary, issues: &mut Vec<Issue>) -> String {
    let mut out = String::with_capacity(block.len());
    let mut rest = block;
    loop {
        let next = [
            ("**", "**", 'B'),
            ("“", "”", 'Q'),
            ("\"", "\"", 'Q'),
            ("`", "`", 'Q'),
            ("(", ")", 'P'),
        ]
        .into_iter()
        .filter_map(|(open, close, kind)| rest.find(open).map(|i| (i, open, close, kind)))
        .min_by_key(|x| x.0);
        let Some((i, open, close, kind)) = next else {
            out.push_str(rest);
            return out;
        };
        let after = &rest[i + open.len()..];
        let Some(j) = after.find(close) else {
            out.push_str(rest);
            return out;
        };
        out.push_str(&rest[..i]);
        let inner = &after[..j];
        if kind == 'B' && !vocab.knows(lang, inner) {
            issues.push(Issue {
                rule: "1.11 UI name not as the app shows it",
                text: inner.to_owned(),
            });
        }
        // a sentence end inside the span ("Slide cleared. Space shows it again.") stays out of the count
        out.push_str(match kind {
            'B' => "Name",
            'P' => "(P)",
            _ => "Quote",
        });
        rest = &after[j + close.len()..];
    }
}

fn unapproved(text: &str, lang: Lang, issues: &mut Vec<Issue>) {
    let lower = format!(
        " {} ",
        text.to_lowercase()
            .replace(|c: char| !c.is_alphanumeric() && c != '-', " ")
    );
    let list = match lang {
        Lang::En => UNAPPROVED_EN,
        Lang::Id => UNAPPROVED_ID,
    };
    for (bad, good) in list {
        if lower.contains(&format!(" {bad} ")) {
            issues.push(Issue {
                rule: "1.1 unapproved word",
                text: format!("“{bad}”: write “{good}”"),
            });
        }
    }
}

fn sentences(text: &str) -> Vec<String> {
    let mut out = Vec::new();
    let mut cur = String::new();
    let chars: Vec<char> = text.chars().collect();
    for (i, &c) in chars.iter().enumerate() {
        cur.push(c);
        let end =
            matches!(c, '.' | '?' | '!') && chars.get(i + 1).is_none_or(|n| n.is_whitespace());
        if end {
            out.push(std::mem::take(&mut cur).trim().to_owned());
        }
    }
    if !cur.trim().is_empty() {
        out.push(cur.trim().to_owned());
    }
    out
}

/// The words of a sentence as STE counts them.
fn words(s: &str) -> Vec<String> {
    s.split_whitespace()
        .filter(|w| w.chars().any(|c| c.is_alphanumeric()))
        .map(str::to_owned)
        .collect()
}

fn bare(w: &str) -> String {
    w.trim_matches(|c: char| !c.is_alphanumeric() && c != '-')
        .to_lowercase()
}

/// Instruction verbs where an instruction starts: the sentence start, after a comma, after "and".
fn instructions(tokens: &[String], lang: Lang) -> usize {
    let (verbs, ands) = match lang {
        Lang::En => (VERBS_EN, AND_EN),
        Lang::Id => (VERBS_ID, AND_ID),
    };
    let mut n = 0;
    for (i, t) in tokens.iter().enumerate() {
        // not after a colon: in "Delete: remove the item" the key names the instruction
        let at_start =
            i == 0 || tokens[i - 1].ends_with(',') || ands.contains(&bare(&tokens[i - 1]).as_str());
        // "To clear the slide, press F2": the infinitive after "to" is no instruction
        let infinitive = lang == Lang::En && i > 0 && bare(&tokens[i - 1]) == "to";
        if at_start && !infinitive && verbs.contains(&bare(t).as_str()) {
            // an English verb after "and" in a descriptive list ("the look and stage") is rare; a
            // capital after a comma is a name ("Screen, Broadcast")
            let capital_mid =
                i > 0 && t.chars().next().is_some_and(char::is_uppercase) && lang == Lang::En;
            if !capital_mid {
                n += 1;
            }
        }
    }
    n
}

fn passive(tokens: &[String], lang: Lang) -> bool {
    match lang {
        Lang::En => tokens.windows(2).any(|w| {
            let (a, b) = (bare(&w[0]), bare(&w[1]));
            BE_EN.contains(&a.as_str())
                && (b.ends_with("ed") && b.len() > 3 || PARTICIPLES_EN.contains(&b.as_str()))
        }),
        Lang::Id => tokens.iter().any(|t| {
            let w = bare(t);
            w.starts_with("di")
                && w.chars().count() >= 5
                && !w.contains('-')
                && !NOT_PASSIVE_ID.contains(&w.as_str())
        }),
    }
}

/// Words that start an object between a verb and its particle: "brings it back".
const OBJECT_EN: &[&str] = &[
    "it", "them", "this", "that", "these", "those", "the", "a", "an", "your", "its", "their", "all", "every",
];

fn phrasal(tokens: &[String], issues: &mut Vec<Issue>, s: &str) {
    let words: Vec<String> = tokens.iter().map(|t| bare(t)).collect();
    for (i, verb) in words.iter().enumerate() {
        // The particle follows the verb or ends a short object: "brings the old picture back".
        let reach = if words.get(i + 1).is_some_and(|w| OBJECT_EN.contains(&w.as_str())) { 4 } else { 1 };
        let particle = words[i + 1..].iter().take(reach).find(|p| {
            PHRASAL_EN.iter().any(|(v, q)| verb == v && p == q)
        });
        if let Some(particle) = particle {
            issues.push(Issue {
                rule: "9.3 phrasal verb",
                text: format!("“{verb} {particle}” in: {}", short(s)),
            });
        }
    }
}

fn short(s: &str) -> String {
    let mut t: String = s.chars().take(90).collect();
    if s.chars().count() > 90 {
        t.push('…');
    }
    t
}

#[cfg(test)]
mod tests {
    use super::*;

    fn issues(text: &str, lang: Lang) -> Vec<&'static str> {
        check(text, lang, Vocabulary::app())
            .into_iter()
            .map(|i| i.rule)
            .collect()
    }

    #[test]
    fn plain_steps_comply() {
        let en = "To show a verse:\n\n1. Press Ctrl+K.\n2. Type the reference, for example Yoh 3:16.\n3. Press Enter.\n\nThe passage goes into the rundown after the live item.";
        assert_eq!(issues(en, Lang::En), Vec::<&str>::new());
        let id = "1. Tekan Ctrl+K.\n2. Ketik referensinya, misalnya Yoh 3:16.\n3. Tekan Enter.\n\nBacaan masuk ke rundown setelah item yang tayang.";
        assert_eq!(issues(id, Lang::Id), Vec::<&str>::new());
    }

    #[test]
    fn each_rule_is_found() {
        assert!(
            issues("1. Press Ctrl+K and type the reference.", Lang::En)
                .contains(&"5.2 more than one instruction")
        );
        assert!(
            issues("1. Tekan Ctrl+K lalu ketik referensinya.", Lang::Id)
                .contains(&"5.2 more than one instruction")
        );
        assert!(
            issues("Press Ctrl+K. Type the reference.", Lang::En)
                .contains(&"4.3 steps without numbers")
        );
        assert!(
            issues("1. The slide is cleared by F2.", Lang::En)
                .contains(&"3.6 passive voice in a procedure")
        );
        assert!(
            issues("1. Slide dikosongkan dengan F2.", Lang::Id)
                .contains(&"3.6 passive voice in a procedure")
        );
        assert!(
            issues("1. Tekan **Hapus semua**.", Lang::Id)
                .contains(&"1.11 UI name not as the app shows it")
        );
        assert!(issues("1. Tekan **Kosongkan semua**.", Lang::Id).is_empty());
        assert!(issues("1. Press **Clear all (F1)**.", Lang::En).is_empty());
        assert!(
            issues("Use the look to ensure the slide shows.", Lang::En)
                .contains(&"1.1 unapproved word")
        );
        assert!(
            issues("1. Set up the audio device in Settings.", Lang::En)
                .contains(&"9.3 phrasal verb")
        );
        let long = format!("1. Press {}.", vec!["Space"; 21].join(" "));
        assert!(issues(&long, Lang::En).contains(&"5.1 procedural sentence over 20 words"));
        let desc = format!("The {} shows.", vec!["slide"; 24].join(" "));
        assert!(issues(&desc, Lang::En).contains(&"6 descriptive sentence over 25 words"));
        let para = "One. Two. Three. Four. Five. Six. Seven.";
        assert!(issues(para, Lang::En).contains(&"6 paragraph over six sentences"));
    }

    #[test]
    fn counting_follows_ste() {
        // hyphenated words, keys and a parenthesis count as one word each
        assert_eq!(
            words("Press Ctrl+Shift+N (P) on the first-run page.").len(),
            7
        );
        assert_eq!(
            detect("Bagaimana cara menayangkan ayat?", Lang::En),
            Lang::Id
        );
        assert_eq!(
            detect("How do I put a verse on screen?", Lang::Id),
            Lang::En
        );
    }
}
